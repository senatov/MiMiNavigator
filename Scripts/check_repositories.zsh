#!/bin/zsh
# Check both worktrees without fetching or changing their indexes.
set -euo pipefail
root=${0:A:h:h}
repair=false
quick=false
for option in "$@"; do
    case "$option" in
        --repair) repair=true ;;
        --quick) quick=true ;;
        *) print -u2 "Usage: $0 [--repair] [--quick]"; exit 2 ;;
    esac
done
# Never redirect checks to an inherited worktree, index or object store.
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
export GIT_OPTIONAL_LOCKS=0
issues=0
package_warning=0
removed=0

# MARK: - Only remove genuine Finder databases, never AppleDouble resource forks
check_finder_file() {
    local entry=$1
    if $repair && [[ -f "$entry" && ! -L "$entry" ]] &&
        [[ $(LC_ALL=C od -An -N8 -tx1 "$entry" | tr -d '[:space:]') == 0000000142756431 ]]; then
        if unlink "$entry"; then
            (( removed += 1 ))
        else
            issues=1
        fi
    else
        print -u2 "[Git] Review $entry (use --repair for Finder databases)."
        issues=1
    fi
}

# MARK: - Visit source folders without entering linked or nested checkouts
check_source_tree() {
    local base=$1 folder=$2 child entry="$2/.DS_Store" result
    if [[ -f "$entry" && ! -L "$entry" ]]; then
        if git -C "$base" ls-files --error-unmatch -- ":(literal)${entry#$base/}" &>/dev/null; then
            print -u2 "[Git] Preserving tracked file $entry"
        else
            result=$?
            if (( result == 1 )); then
                check_finder_file "$entry"
            else
                print -u2 "[Git] Cannot verify tracking for $entry"
                issues=1
            fi
        fi
    fi
    for child in "$folder"/*(DN/); do
        case ${child:t} in
            .git|.build|build|.spm-checkouts|DerivedData|.swiftpm|*.app|*.bundle|*.framework|*.xcframework) continue ;;
        esac
        if [[ "$child" != "$root/Packages" && ! -e "$child/.git" && ! -L "$child/.git" ]]; then
            check_source_tree "$base" "$child"
        fi
    done
}

# MARK: - Verify repository boundaries before touching any Git metadata
check_checkout() {
    local repo=$1 label=$2 top common entry lock changes head pin
    top=$(git -C "$repo" rev-parse --show-toplevel 2>/dev/null) || top=''
    if [[ -z "$top" || ${top:A} != ${repo:A} ]]; then
        print -u2 "[Git] $label is not an independent Git checkout. Check $repo/.git."
        issues=1
        return
    fi
    common=$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir)
    lock=$(git -C "$repo" rev-parse --path-format=absolute --git-path index.lock)
    if [[ -e "$lock" || -L "$lock" ]]; then
        print -u2 "[Git] $label index lock present: $lock. Check active Git operations before recovery."
        issues=1
    fi
    if [[ -d "$common/refs" && ! -L "$common/refs" ]]; then
        for entry in "$common"/refs/**/.DS_Store(DN); do
            check_finder_file "$entry"
        done
    fi
    if [[ -f "$common/.DS_Store" ]]; then
        check_finder_file "$common/.DS_Store"
    fi
    check_source_tree "$repo" "$repo"
    if ! $quick; then
        git -C "$repo" fsck --connectivity-only --no-dangling || issues=1
    fi
    if [[ "$label" == Packages ]]; then
        pin=$(<"$root/Scripts/BinaryPackages/MiMiKits.revision")
        head=$(git -C "$repo" rev-parse --verify HEAD) || head=unborn
        if [[ "$head" != "$pin" ]]; then
            print -u2 "[Git] Packages HEAD $head differs from MiMiKits.revision $pin. Binary builds use the pin."
            package_warning=1
        fi
        if ! changes=$(git -C "$repo" status --porcelain=v1 --untracked-files=all); then
            print -u2 "[Git] Cannot read Packages status."
            issues=1
        elif [[ -n "$changes" ]]; then
            print -u2 "[Git] Packages changes are excluded from pinned builds. Review with git -C Packages status:"
            print -ru2 -- "$changes"
            package_warning=1
        fi
    fi
}

check_checkout "$root" MiMiNavigator
if [[ -e "$root/Packages" || -L "$root/Packages" ]]; then
    if [[ -L "$root/Packages" ]]; then
        print -u2 "[Git] Skipping symlinked Packages checkout."
        issues=1
    else
        check_checkout "$root/Packages" Packages
    fi
fi
if (( removed )); then
    print "[Git] Removed $removed Finder metadata file(s)."
fi
# Local kit edits are expected before a private commit.
if (( issues )); then exit 1; fi
if (( package_warning )); then exit 3; fi
if ! $quick; then
    print "[Git] Repository checks passed."
fi
exit 0
