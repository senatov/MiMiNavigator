#!/bin/zsh
# MARK: - Reserve a build across release stamp restores and linked worktrees
set -euo pipefail
zmodload zsh/system
project="$1"
counter="$(git -C "${project:h:h}" rev-parse --path-format=absolute --git-common-dir)/mimi-release-build"
touch "$counter.lock"
zsystem flock -t 10 "$counter.lock"
current=$(awk '$1 == "CURRENT_PROJECT_VERSION" && $2 == "=" {
    if ($3 !~ /^[0-9]+;$/) exit 1
    if ($3 + 0 > high) high = $3 + 0
    found = 1
} END { if (!found) exit 1; print high + 0 }' "$project") || {
    print -u2 "Cannot determine CURRENT_PROJECT_VERSION in $project"
    exit 1
}
last=0
if [[ -f "$counter" ]]; then
    last=$(<"$counter")
fi
requested=${RELEASE_BUILD:-0}
if [[ "$last" != <-> || "$requested" != <-> ]]; then
    print -u2 "Invalid release build counter or RELEASE_BUILD"
    exit 1
fi
# A manually requested higher build is a floor. Never reuse an earlier number.
next=$(( (current > last ? current : last) + 1 ))
if (( requested > next )); then
    next=$requested
fi
print -r -- "$next" > "$counter.tmp"
mv -f "$counter.tmp" "$counter"
print -r -- "$next"
