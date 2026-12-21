#!/bin/zsh
# MARK: - Build distributable private libraries on the maintainer's Mac
set -euo pipefail
cd "${0:A:h:h}"
# Release synchronization precedes the app stamp and must keep the app checkout clean.
if [[ "${1:-}" != --release-sync ]]; then
    zsh Scripts/stamp_version.zsh
fi
python3 Scripts/BinaryPackages/build.py prepare
swift build --build-system native --package-path build/binary-packages/work -c release --arch arm64
python3 Scripts/BinaryPackages/build.py package
