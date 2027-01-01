#!/bin/zsh
# MARK: - Re-sync and publish public MiMiKits wrappers after private kit changes.
# Called manually or automatically by the Packages post-commit hook
# (install once with Scripts/install_kit_sync_hook.zsh). Rebuilds kit artifacts
# when stale, publishes the kits-<id> GitHub release, updates the committed
# BinaryPackages/ wrappers and pins, then restores the local source override.
# Log (hook runs): build/kits-sync.log. A macOS notification reports the result.
set -euo pipefail
cd "${0:A:h:h}"
ROOT="$PWD"
# Re-entrancy guard: the sync itself may commit inside Packages (hook skips).
export MIMI_KITS_SYNC_RUNNING=1

mkdir -p "$ROOT/build"
LOCK="$ROOT/build/kits-sync.lock"
if ! mkdir "$LOCK" 2>/dev/null; then
    print -u2 '[kits-sync] Another sync is already running; skipping.'
    exit 0
fi

restore_dev_mode() {
    rmdir "$LOCK" 2>/dev/null || true
    zsh Scripts/use_source_packages.zsh >/dev/null 2>&1 || true
    git update-index --skip-worktree MiMiNavigator.xcodeproj/project.pbxproj 2>/dev/null || true
    git update-index --skip-worktree MiMiNavigator.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved 2>/dev/null || true
}
trap restore_dev_mode EXIT

notify() {
    osascript -e "display notification \"$1\" with title \"MiMiKits sync\"" >/dev/null 2>&1 || true
}

# Precondition: no unrelated uncommitted changes. pbxproj/Package.resolved are
# machine-managed in this workflow and hidden by skip-worktree.
if [[ -n "$(git status --porcelain | grep -vE 'project\.pbxproj|Package\.resolved')" ]]; then
    print -u2 '[kits-sync] Uncommitted changes outside the project files; commit them first.'
    notify 'Sync aborted: uncommitted changes in the app repo'
    exit 1
fi

head=$(git rev-parse HEAD)
branch=$(git branch --show-current)

# The release gate requires public (binary) package references in the project.
python3 - <<'PY'
import re
from pathlib import Path
kits = sorted(p.parent.name for p in Path('Packages').glob('*/Package.swift'))
project = Path('MiMiNavigator.xcodeproj/project.pbxproj')
text = project.read_text()
text = re.sub(r'(?<!Binary)Packages/(' + '|'.join(kits) + r')\b', r'BinaryPackages/\1', text)
project.write_text(text)
PY

print '[kits-sync] Running public release sync (artifacts, publish, wrappers)...'
if python3 Scripts/BinaryPackages/public_release.py sync "$head" "$branch"; then
    print '[kits-sync] Public wrappers synchronized and published.'
    notify 'Kits re-synced and published successfully'
else
    status=$?
    print -u2 "[kits-sync] Sync failed (exit $status)."
    notify 'Kits sync FAILED — inspect build/kits-sync.log'
    exit "$status"
fi
