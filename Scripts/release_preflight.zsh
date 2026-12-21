#!/bin/zsh
# Sourced by notarize_release.zsh before package synchronization.
# ── Pre-flight checks ────────────────────────────────────────────────────────
if ! command -v gh &>/dev/null; then
    echo "❌ gh not found. Install: brew install gh && gh auth login"
    exit 1
fi
if ! gh auth status &>/dev/null; then
    echo "❌ gh not authenticated. Run: gh auth login"
    exit 1
fi
if [[ -n "$(git status --porcelain)" ]]; then
    echo "❌ Working tree is not clean. Commit release preparation changes first."
    git status --short
    exit 1
fi
SUBMODULE_STATUS="$(git submodule status --recursive)"
if print -r -- "${SUBMODULE_STATUS}" | grep -Eq '^[+-U]'; then
    echo "❌ Submodule checkout does not match the recorded commit."
    print -r -- "${SUBMODULE_STATUS}"
    exit 1
fi
if [[ -f .gitmodules ]]; then
    while IFS= read -r submodule_path; do
        [[ -z "${submodule_path}" ]] && continue
        if [[ -n "$(git -C "${submodule_path}" status --porcelain)" ]]; then
            echo "❌ Submodule has uncommitted changes: ${submodule_path}"
            git -C "${submodule_path}" status --short
            exit 1
        fi
        submodule_sha="$(git rev-parse "HEAD:${submodule_path}")"
        git -C "${submodule_path}" fetch --quiet origin
        if [[ -z "$(git -C "${submodule_path}" branch -r --contains "${submodule_sha}")" ]]; then
            echo "❌ Submodule commit is not available on origin: ${submodule_path} ${submodule_sha}"
            echo "   Push the submodule branch before creating the release."
            exit 1
        fi
    done < <(git config --file .gitmodules --get-regexp path | awk '{print $2}')
fi
if [[ ! -f "${NOTES_FILE}" ]]; then
    echo "❌ Release notes not found: ${NOTES_FILE}"
    exit 1
fi
# Keep the history in the repository and publish only the requested version.
if ! RELEASE_NOTES="$(awk -v heading="# MiMiNavigator ${TAG}" '
    { sub(/\r$/, "") }
    $0 == heading { found = 1; active = 1 }
    active && $0 == "---" { active = 0 }
    active { print }
    END { if (!found) exit 1 }
' "${NOTES_FILE}")"; then
    echo "❌ ${NOTES_FILE} does not describe ${TAG}."
    exit 1
fi
assert_editable_uploaded_release() {
    local immutable
    local asset_name
    local asset_state

    immutable="$(gh release view "${TAG}" --json isImmutable --jq '.isImmutable')"
    if [[ "${immutable}" == "true" ]]; then
        echo "❌ GitHub release ${TAG} became immutable after upload."
        echo "   Release assets may be locked; create a new editable release instead."
        exit 1
    fi

    asset_name="$(basename "${DMG}")"
    asset_state="$(gh release view "${TAG}" --json assets --jq ".assets[] | select(.name == \"${asset_name}\") | .state" | head -1)"
    if [[ -z "${asset_state}" ]]; then
        echo "❌ Uploaded asset not found on release ${TAG}: ${asset_name}"
        exit 1
    fi
    if [[ "${asset_state}" != "uploaded" ]]; then
        echo "❌ Uploaded asset is not ready: ${asset_name} state=${asset_state}"
        exit 1
    fi
    echo "   Release ${TAG} is editable and asset ${asset_name} is uploaded."
}

# ── Step 0: Validate release refs ─────────────────────────────────────────────
echo "[0/10] Checking release refs..."
CURRENT_BRANCH="$(git branch --show-current)"
if [[ -z "${CURRENT_BRANCH}" ]]; then
    echo "❌ Detached HEAD. Checkout a branch before releasing."
    exit 1
fi
if ! git rev-parse -q --verify "refs/tags/${TAG}" &>/dev/null; then
    echo "❌ Local tag ${TAG} is missing. Create the release tag before running this script."
    exit 1
fi
TAG_TARGET="$(git rev-list -n 1 "${TAG}")"
HEAD_SHA="$(git rev-parse HEAD)"
EXISTING_APP_RELEASE=false
REPUBLISH_EXISTING_RELEASE_REFS=false
if gh release view "${TAG}" &>/dev/null; then
    EXISTING_APP_RELEASE=true
    echo "   Existing GitHub release ${TAG} found."
    RELEASE_IMMUTABLE="$(gh release view "${TAG}" --json isImmutable --jq '.isImmutable')"
    if [[ "${RELEASE_IMMUTABLE}" == "true" ]]; then
        echo "❌ GitHub release ${TAG} is immutable."
        echo "   GitHub will not allow replacing or deleting release assets."
        echo "   Create a new version/tag instead, then run this script for that version."
        exit 1
    fi
    if [[ "${TAG_TARGET}" != "${HEAD_SHA}" ]]; then
        REPUBLISH_EXISTING_RELEASE_REFS=true
        echo "   Rebuild commit differs from the existing tag."
        echo "   Tag will move after successful notarization:"
        echo "     ${TAG_TARGET} -> ${HEAD_SHA}"
    else
        REMOTE_TAG_TARGET="$(git ls-remote origin "refs/tags/${TAG}^{}" | awk '{print $1}')"
        if [[ -z "${REMOTE_TAG_TARGET}" ]]; then
            REMOTE_TAG_TARGET="$(git ls-remote origin "refs/tags/${TAG}" | awk '{print $1}')"
        fi
        if [[ "${REMOTE_TAG_TARGET}" != "${HEAD_SHA}" ]]; then
            REPUBLISH_EXISTING_RELEASE_REFS=true
            echo "   Remote release tag differs from the rebuild commit."
            echo "   Remote tag will move after successful notarization:"
            echo "     ${REMOTE_TAG_TARGET:-missing} -> ${HEAD_SHA}"
        fi
    fi
    echo "   Rebuild mode: will replace the DMG asset and move the tag only if needed."
else
    if [[ "${TAG_TARGET}" != "${HEAD_SHA}" ]]; then
        echo "❌ Local tag ${TAG} does not point to HEAD."
        echo "   Tag:  ${TAG_TARGET}"
        echo "   HEAD: ${HEAD_SHA}"
        exit 1
    fi
    PREVIOUS_TAG="$(git describe --tags --match 'v[0-9]*' --exclude="${TAG}" --abbrev=0 HEAD 2>/dev/null || true)"
    if [[ -z "${PREVIOUS_TAG}" ]]; then
        echo "❌ Cannot find the previous app release tag for ${TAG}."
        exit 1
    fi
    EXPECTED_VERSION="$(zsh "${PROJECT_DIR}/Scripts/next_release_version.zsh" "${PREVIOUS_TAG}")"
    # Preserve historical tags from earlier numbering schemes.
    while [[ "${EXPECTED_VERSION}" != "${VERSION}" ]] && git show-ref --verify --quiet "refs/tags/v${EXPECTED_VERSION}"; do
        echo "   Skipping existing tag v${EXPECTED_VERSION}"
        EXPECTED_VERSION="$(zsh "${PROJECT_DIR}/Scripts/next_release_version.zsh" "${EXPECTED_VERSION}")"
    done
    if [[ "${VERSION}" != "${EXPECTED_VERSION}" ]]; then
        echo "❌ ${TAG} does not follow ${PREVIOUS_TAG}; expected v${EXPECTED_VERSION}."
        exit 1
    fi
    echo "   GitHub release ${TAG} not found; refs will be published after notarization."
fi
