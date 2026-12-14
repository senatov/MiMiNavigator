#!/bin/zsh
# MARK: - Repeated release builds without signing or publishing
set -euo pipefail
scripts="${0:A:h}"
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
git init -q "$root"
mkdir -p "$root/Scripts" "$root/MiMiNavigator.xcodeproj"
cp "$scripts/refreshVersionFile.zsh" "$root/Scripts/"
print 'exit 0' > "$root/Scripts/check_repositories.zsh"
print '## [0.9.2.9] - 2026-12-14' > "$root/CHANGELOG.md"
project="$root/MiMiNavigator.xcodeproj/project.pbxproj"
unset RELEASE_BUILD
for expected in 158 159; do
    # The release cleanup restores these values after each run.
    print 'CURRENT_PROJECT_VERSION = 157;' > "$project"
    print 'MARKETING_VERSION = 0.9.2.9;' >> "$project"
    build=$(zsh "$scripts/reserve_release_build.zsh" "$project")
    [[ "$build" == "$expected" ]] || exit 1
    RELEASE_VERSION=0.9.2.9 RELEASE_BUILD="$build" zsh "$root/Scripts/refreshVersionFile.zsh" >/dev/null
    grep -Fxq "CURRENT_PROJECT_VERSION = $expected;" "$project"
    grep -Fxq 'MARKETING_VERSION = 0.9.2.9;' "$project"
done
[[ "$(RELEASE_BUILD=165 zsh "$scripts/reserve_release_build.zsh" "$project")" == 165 ]] || exit 1
[[ "$(RELEASE_BUILD=157 zsh "$scripts/reserve_release_build.zsh" "$project")" == 166 ]] || exit 1
print 'Release build checks passed'
