#!/bin/zsh
# MARK: - Install automatic MiMiKits re-sync on every private kit commit.
# Creates Packages/.git/hooks/post-commit, which runs Scripts/sync_public_kits.zsh
# in the background after each commit in the private kits repo. Also protects the
# local source-mode project override with skip-worktree so git operations never
# resurrect the stale binary mode. Run once per clone; safe to re-run.
set -euo pipefail
cd "${0:A:h:h}"

# Packages may be a submodule (.git is a gitfile), so resolve the real git dir.
GIT_DIR="$(git -C Packages rev-parse --absolute-git-dir 2>/dev/null)" || {
    print -u2 'Private Packages checkout not found.'
    exit 1
}
HOOK="$GIT_DIR/hooks/post-commit"
mkdir -p "$(dirname "$HOOK")"
cat > "$HOOK" <<'EOF'
#!/bin/zsh
# Auto re-sync + publish public MiMiKits wrappers after every private kit commit.
[[ "${MIMI_KITS_SYNC_RUNNING:-0}" == "1" ]] && exit 0
# Skip commits that change no files (empty/test commits): nothing to re-sync.
git diff-tree --root --no-commit-id --name-only -r HEAD -z 2>/dev/null | grep -q . || exit 0
PRIVATE_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0
APP_ROOT="$(dirname "$PRIVATE_ROOT")"
[[ -f "$APP_ROOT/Scripts/sync_public_kits.zsh" ]] || exit 0
mkdir -p "$APP_ROOT/build"
nohup zsh "$APP_ROOT/Scripts/sync_public_kits.zsh" --from-hook \
    >> "$APP_ROOT/build/kits-sync.log" 2>&1 < /dev/null &
disown
EOF
chmod +x "$HOOK"
print "Installed post-commit hook: $HOOK"

# Protect the local dev override from git resets (source mode stays put).
git update-index --skip-worktree MiMiNavigator.xcodeproj/project.pbxproj 2>/dev/null || true
git update-index --skip-worktree MiMiNavigator.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved 2>/dev/null || true
print 'Dev override protected with skip-worktree (project.pbxproj, Package.resolved).'
print 'Kit changes now re-sync and publish automatically on every Packages commit.'
print 'Log: build/kits-sync.log — do not commit in Packages while a sync runs.'
