#!/bin/zsh
# MARK: - Check independent repositories before stamping or signing
set -euo pipefail
cd "${0:A:h:h}"
result=0
zsh Scripts/check_repositories.zsh --repair || result=$?
if (( result )); then
    if (( result != 3 )); then exit "$result"; fi
    print -u2 '[MiMiKits] Inspect git -C Packages status --short and git status --short.'
    print -u2 'Review private changes, run zsh Scripts/git_cleanup.zsh, then commit only intended paths in Packages.'
    print -u2 'Once Packages HEAD is the intended revision, run from the project root:'
    print -u2 '  git -C Packages rev-parse HEAD > Scripts/BinaryPackages/MiMiKits.revision'
    print -u2 '  zsh Scripts/rebuild_private_kits.zsh'
    print -u2 '  zsh Scripts/git_cleanup.zsh && git commit -m "update: pin verified private kits" -- Scripts/BinaryPackages/MiMiKits.revision'
    exit 1
fi
python3 Scripts/BinaryPackages/check_release.py
if [[ "${1:-}" == --prepare ]] && { [[ "${MIMI_RELEASE_LOCAL_KITS:-0}" == 1 ]] || ! cmp -s Scripts/BinaryPackages/MiMiKits.revision BinaryPackages/MiMiKits.revision; }; then
    python3 Scripts/BinaryPackages/configure.py --release
    python3 Scripts/BinaryPackages/check_release.py --prepared
fi
