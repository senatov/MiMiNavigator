#!/bin/zsh
# MARK: - Exercise repository checks in disposable worktrees
set -euo pipefail
fixture=$(mktemp -d "${TMPDIR:-/tmp}/mimi-git.XXXXXXXX")
trap 'find "$fixture" -depth -delete' EXIT
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
mkdir -p "$fixture/Scripts/BinaryPackages" "$fixture/source dir"
cp "${0:A:h}/check_repositories.zsh" "$fixture/Scripts/"
cd "$fixture"
check=(zsh Scripts/check_repositories.zsh)

# MARK: - Require diagnostics for unsafe or inconsistent states
expect_issue() {
    if "${check[@]}" "$@" > report 2>&1; then
        print -u2 "Expected an issue, got success"
        exit 1
    fi
}

git init -q
git -c user.name=test -c user.email=test@example.invalid commit --allow-empty -qm initial
"${check[@]}"
mkdir Packages
expect_issue
grep -q 'not an independent' report
git init -q --separate-git-dir="$fixture/.git/private" Packages
git -C Packages -c user.name=test -c user.email=test@example.invalid commit --allow-empty -qm initial
pin=Scripts/BinaryPackages/MiMiKits.revision
git -C Packages rev-parse HEAD > "$pin"
printf '\000\000\000\001Bud1data' > .DS_Store
git add -f .DS_Store
cp .DS_Store "source dir/.DS_Store"
cp .DS_Store .git/refs/.DS_Store
cp .DS_Store .git/private/refs/.DS_Store
cp .DS_Store Packages/.DS_Store
cp .DS_Store ._example
git init -q nested
cp .DS_Store nested/.DS_Store
ln -s nested link
expect_issue --quick
[[ -f "source dir/.DS_Store" ]]
"${check[@]}" --repair
[[ ! -e "source dir/.DS_Store" && ! -e Packages/.DS_Store ]]
[[ ! -e .git/refs/.DS_Store && ! -e .git/private/refs/.DS_Store ]]
[[ -f .DS_Store && -f ._example && -f nested/.DS_Store ]]
touch Packages/Package.resolved
result=0
"${check[@]}" --quick > report 2>&1 || result=$?
[[ $result == 3 ]]
print 'user data' > "source dir/.DS_Store"
touch .git/private/index.lock
print invalid > "$pin"
expect_issue --repair
grep -q 'index lock' report
grep -q 'Package.resolved' report
grep -q 'differs' report
[[ -f .git/private/index.lock && -f Packages/Package.resolved && $(<"source dir/.DS_Store") == 'user data' ]]
print 'Repository regression checks passed.'
