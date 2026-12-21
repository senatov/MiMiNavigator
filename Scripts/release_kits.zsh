#!/bin/zsh
# MARK: - Public package gates for notarize_release.zsh

verify_public_kits() {
    python3 Scripts/BinaryPackages/public_release.py verify "$HEAD_SHA" "$CURRENT_BRANCH"
}

prepare_release_kits() {
    if [[ "${MIMI_RELEASE_LOCAL_ONLY:-0}" == 1 ]]; then
        zsh Scripts/check_release_packages.zsh
        return
    fi
    local result=0
    zsh Scripts/check_repositories.zsh --repair || result=$?
    # Code 3 means the private HEAD or staged input needs synchronization.
    if (( result != 0 && result != 3 )); then return "$result"; fi
    ORIGINAL_REMOTE_TAG=$(git ls-remote origin "refs/tags/$TAG" | awk '{print $1}')
    if [[ "$EXISTING_APP_RELEASE" == false ]]; then
        if [[ -n "$ORIGINAL_REMOTE_TAG" ]]; then
            print -u2 "Remote tag $TAG already exists without a confirmed release. Inspect it before retrying."
            return 1
        fi
    fi
    python3 Scripts/BinaryPackages/public_release.py sync "$HEAD_SHA" "$CURRENT_BRANCH"
    if [[ "$(git rev-parse HEAD)" != "$HEAD_SHA" ]]; then
        HEAD_SHA=$(git rev-parse HEAD)
        if [[ "$EXISTING_APP_RELEASE" == true ]]; then
            REPUBLISH_EXISTING_RELEASE_REFS=true
        else
            # This tag is local only. It must include the newly generated manifests.
            git tag -fa "$TAG" "$HEAD_SHA" -m "release $VERSION"
        fi
    fi
    zsh Scripts/check_repositories.zsh --quick
    cmp Scripts/BinaryPackages/MiMiKits.revision BinaryPackages/MiMiKits.revision
    if [[ -n "$(git status --porcelain)" ]]; then
        print -u2 'Package synchronization left uncommitted changes.'
        return 1
    fi
    git push origin "${HEAD_SHA}:refs/heads/${CURRENT_BRANCH}"
}

# MARK: - Refuse a DMG whose remote source tag differs from the verified build
verify_published_source() {
    local commit
    commit=$(git ls-remote origin "refs/tags/$TAG" "refs/tags/$TAG^{}" |
        awk '/\^\{\}$/ { peeled=$1 } !/\^\{\}$/ { direct=$1 } END {print peeled ? peeled : direct}')
    if [[ "$commit" != "$HEAD_SHA" || "$(git rev-parse HEAD)" != "$HEAD_SHA" ]]; then
        print -u2 "Release tag $TAG does not match the verified app commit $HEAD_SHA."
        return 1
    fi
}
