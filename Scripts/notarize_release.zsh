#!/bin/zsh
# MARK: - notarize_release.zsh
# Full pipeline: validate release refs → version stamp → clean Release build
# with Developer ID signing → hardened runtime → DMG → notarize → staple
# → optionally publish branch/tag and upload to GitHub release.
#
# Usage:  zsh Scripts/notarize_release.zsh <version>
# Example: zsh Scripts/notarize_release.zsh 0.9.1.2
# Set MIMI_RELEASE_LOCAL_ONLY=1 to stop after notarization without pushing refs.
# Set MIMI_RELEASE_LOCAL_KITS=1 with local-only mode to build against the
# verified local XCFrameworks before their public release assets are uploaded.
#
# Prerequisites:
#   brew install gh && gh auth login
#   Developer ID Application certificate in Keychain
#   MiMiNotary profile in the login keychain

set -euo pipefail

# ── Credentials ───────────────────────────────────────────────────────────────
TEAM_ID="G2V9T9AD95"
SIGN_IDENTITY="Developer ID Application: Iakov Senatov (${TEAM_ID})"
KEYCHAIN_PROFILE="MiMiNotary"
KEYCHAIN_PATH="${HOME}/Library/Keychains/login.keychain-db"

# ── Args ──────────────────────────────────────────────────────────────────────
if [[ $# -lt 1 ]]; then
    print -u2 "Usage: $0 <version>   e.g. $0 0.9.1.2"
    exit 1
fi

VERSION="$1"
TAG="v${VERSION}"
if [[ ! "${VERSION}" =~ '^[0-9]+\.[0-9]\.[0-9]\.[0-9]$' ]]; then
    print -u2 "Invalid version '${VERSION}'. Expected four components with digits 0-9 after the major version."
    exit 1
fi

# ── Paths ─────────────────────────────────────────────────────────────────────
PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT_FILE="${PROJECT_DIR}/MiMiNavigator.xcodeproj"
SCHEME="MiMiNavigator"
CONFIG="Release"
BUILD_DIR=""
BUILD_LOG="/tmp/mimi_notarize_build.log"
PACKAGE_LOG="/tmp/mimi_package_resolution.log"
DMG="/tmp/MiMiNavigator-${VERSION}.dmg"
DMG_STAGE=""
NOTES_FILE="${PROJECT_DIR}/RELEASE_NOTES.md"
TEMP_DMG_DEVICE=""
DMG_IMAGE_BACKEND=""
ACTIVE_CHILD_PID=""
STAMP_BACKUP_DIR=""
RELEASE_SUCCEEDED=false
PACKAGE_IDLE_TIMEOUT=300
PACKAGE_MAX_ATTEMPTS=2

cleanup_dmg_mount() {
    if [[ -n "${TEMP_DMG_DEVICE}" ]]; then
        dmg_image_detach "${TEMP_DMG_DEVICE}" >/dev/null 2>&1 || true
        TEMP_DMG_DEVICE=""
    fi
}

source "${PROJECT_DIR}/Scripts/dmg_image_commands.zsh"
source "${PROJECT_DIR}/Scripts/release_process_guard.zsh"

verify_dmg_volume_icon() {
    local dmg_path="$1"
    local attach_output
    local device
    local mount_point
    local attributes
    local verification_failed=0
    attach_output="$(dmg_image_attach "${dmg_path}" readonly)"
    device="$(print -r -- "${attach_output}" | awk '/\/Volumes\// {print $1; exit}')"
    mount_point="$(print -r -- "${attach_output}" | sed -n 's|.*\(/Volumes/.*\)|\1|p' | head -1)"
    if [[ ! -f "${mount_point}/.VolumeIcon.icns" ]]; then
        echo "❌ DMG volume icon file is missing after remount"
        verification_failed=1
    fi
    attributes="$(xcrun GetFileInfo -a "${mount_point}" 2>/dev/null || true)"
    if [[ "${attributes}" != *C* ]]; then
        echo "❌ DMG volume custom-icon attribute is missing after remount"
        verification_failed=1
    fi
    dmg_image_detach "${device}" >/dev/null
    if [[ ${verification_failed} -ne 0 ]]; then
        return 1
    fi
    echo "   ✅ DMG volume icon verified"
}

apply_dmg_volume_icon() {
    local mount_point="$1"
    local icon_path="$2"
    local attributes
    cp "${icon_path}" "${mount_point}/.VolumeIcon.icns"
    xcrun SetFile -a V "${mount_point}/.VolumeIcon.icns"
    xcrun SetFile -a C "${mount_point}"
    touch "${mount_point}"
    sync
    if [[ ! -f "${mount_point}/.VolumeIcon.icns" ]]; then
        echo "❌ DMG volume icon file could not be installed"
        return 1
    fi
    attributes="$(xcrun GetFileInfo -a "${mount_point}" 2>/dev/null || true)"
    if [[ "${attributes}" != *C* ]]; then
        echo "❌ DMG volume custom-icon attribute could not be set"
        return 1
    fi
    echo "   ✅ DMG volume icon applied"
}

echo "═══════════════════════════════════════════"
echo "  MiMiNavigator Notarized Release ${TAG}"
echo "═══════════════════════════════════════════"
cd "${PROJECT_DIR}"

# ── Pre-flight checks ────────────────────────────────────────────────────────
if ! command -v gh &>/dev/null; then
    echo "❌ gh not found. Install: brew install gh && gh auth login"
    exit 1
fi
if ! gh auth status &>/dev/null; then
    echo "❌ gh not authenticated. Run: gh auth login"
    exit 1
fi
# Packages is an optional independent checkout, invisible to git submodule status.
zsh Scripts/check_repositories.zsh --repair || {
    if (( $? != 3 )); then exit 1; fi
    print -u2 "[Git] Release uses checked-in binary wrappers. Local kit changes are excluded."
}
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
if [[ "${MIMI_RELEASE_LOCAL_KITS:-0}" == "1" && "${MIMI_RELEASE_LOCAL_ONLY:-0}" != "1" ]]; then
    echo "❌ Local MiMiKits artifacts require MIMI_RELEASE_LOCAL_ONLY=1."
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
REPUBLISH_EXISTING_RELEASE_REFS=false
if gh release view "${TAG}" &>/dev/null; then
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
    if [[ "${VERSION}" != "${EXPECTED_VERSION}" ]]; then
        echo "❌ ${TAG} does not follow ${PREVIOUS_TAG}; expected v${EXPECTED_VERSION}."
        exit 1
    fi
    echo "   GitHub release ${TAG} not found; refs will be published after notarization."
fi

# ── Step 1: Version stamp ─────────────────────────────────────────────────────
echo "[1/10] Updating version stamp..."
STAMP_BACKUP_DIR="$(mktemp -d /tmp/mimi_release_stamp.XXXXXX)"
cp "${PROJECT_DIR}/GUI/Resources/curr_version.asc" "${STAMP_BACKUP_DIR}/curr_version.asc"
cp "${PROJECT_DIR}/GUI/Resources/release_date.asc" "${STAMP_BACKUP_DIR}/release_date.asc"
cp "${PROJECT_FILE}/project.pbxproj" "${STAMP_BACKUP_DIR}/project.pbxproj"
RELEASE_BUILD="$(zsh Scripts/reserve_release_build.zsh "${PROJECT_FILE}/project.pbxproj")"
echo "   Release ${VERSION} (build ${RELEASE_BUILD})"
RELEASE_VERSION="${VERSION}" RELEASE_BUILD="${RELEASE_BUILD}" Scripts/refreshVersionFile.zsh
if ! grep -Fq "MARKETING_VERSION = ${VERSION};" "${PROJECT_FILE}/project.pbxproj"; then
    echo "❌ MARKETING_VERSION was not updated to ${VERSION}."
    exit 1
fi
if [[ "${MIMI_RELEASE_LOCAL_KITS:-0}" == "1" ]]; then
    echo "   Configuring source-free checkout with local MiMiKits artifacts..."
    python3 "${PROJECT_DIR}/Scripts/BinaryPackages/configure.py" --verify
    PROJECT_FILE="${PROJECT_DIR}/build/binary-packages/verification/MiMiNavigator.xcodeproj"
    cp "${PROJECT_DIR}/GUI/Resources/curr_version.asc" "${PROJECT_DIR}/build/binary-packages/verification/GUI/Resources/curr_version.asc"
    cp "${PROJECT_DIR}/GUI/Resources/release_date.asc" "${PROJECT_DIR}/build/binary-packages/verification/GUI/Resources/release_date.asc"
    cp "${PROJECT_DIR}/MiMiNavigator.xcodeproj/project.pbxproj" "${PROJECT_FILE}/project.pbxproj"
fi

# ── Step 2: Isolated build workspace ─────────────────────────────────────────
echo "[2/10] Preparing isolated release workspace; preserving Xcode and developer caches..."
BUILD_DIR="$(mktemp -d /tmp/mimi_notarize_build.XXXXXX)"
echo "   Build directory: ${BUILD_DIR}"

# ── Step 2.5: Unlock keychain for codesign ────────────────────────────────────
if security show-keychain-info "${KEYCHAIN_PATH}" 2>/dev/null; then
    echo "[2.5/10] Keychain already unlocked — skipping"
else
    echo "[2.5/10] Unlocking login keychain (enter your Mac login password)..."
    security unlock-keychain "${KEYCHAIN_PATH}"
fi

# ── Steps 3–4: Preserve shared build state ────────────────────────────────────
echo "[3/10] Fresh DerivedData allocated for this release"
echo "[4/10] Reusing pinned package checkouts without deleting shared SwiftPM caches"

# ── Step 5: Resolve packages ─────────────────────────────────────────────────
echo "[5/10] Resolving packages..."
if ! resolve_release_packages; then
    exit 1
fi

# ── Step 6: Clean Release build with Developer ID + hardened runtime ─────────
echo "[6/10] Building ${SCHEME} (${CONFIG}) with Developer ID signing..."
zsh "${PROJECT_DIR}/Scripts/preserve_tmp_log.zsh" "${BUILD_LOG}"
xcodebuild clean build \
    -jobs 1 \
    -skipPackageUpdates \
    -project "${PROJECT_FILE}" \
    -scheme "${SCHEME}" \
    -configuration "${CONFIG}" \
    -destination "platform=macOS" \
    -derivedDataPath "${BUILD_DIR}" \
    -clonedSourcePackagesDirPath "${PROJECT_DIR}/.spm-checkouts" \
    ARCHS=arm64 \
    CURRENT_PROJECT_VERSION="${RELEASE_BUILD}" \
    CODE_SIGN_IDENTITY="${SIGN_IDENTITY}" \
    CODE_SIGN_STYLE=Manual \
    DEVELOPMENT_TEAM="${TEAM_ID}" \
    OTHER_CODE_SIGN_FLAGS="--timestamp --options runtime" \
    CODE_SIGNING_ALLOWED=YES \
    2>&1 | tee "${BUILD_LOG}" | grep -E "(error:|warning:|BUILD|CLEAN|Signing|CompileSwift)"

BUILD_EXIT=${pipestatus[1]}
if [[ ${BUILD_EXIT} -ne 0 ]]; then
    echo ""
    echo "=== ❌ BUILD FAILED ==="
    echo "Log: ${BUILD_LOG}"
    grep "error:" "${BUILD_LOG}" | tail -10
    exit 1
fi

# ── Step 7: Verify signature + strip quarantine ──────────────────────────────
APP="${BUILD_DIR}/Build/Products/${CONFIG}/MiMiNavigator.app"
if [[ ! -d "${APP}" ]]; then
    echo "❌ .app not found at ${APP}"
    exit 1
fi
APP_ARCHS=$(lipo -archs "${APP}/Contents/MacOS/MiMiNavigator")
if [[ "${APP_ARCHS}" != "arm64" ]]; then
    echo "❌ Unexpected app architectures: ${APP_ARCHS}"
    exit 1
fi
echo "   Architecture: ${APP_ARCHS}"
echo "[7/10] Verifying code signature..."
codesign --verify --deep --strict "${APP}" 2>&1 && echo "   ✅ Signature valid" || {
    echo "❌ Signature verification failed!"
    exit 1
}
zsh "${PROJECT_DIR}/Scripts/verify_release_bundle.zsh" "${APP}" "${VERSION}" "${RELEASE_BUILD}"
xattr -cr "${APP}"

# ── Step 8: Create fancy DMG with background + Applications symlink ──────────
echo "[8/10] Creating fancy DMG installer..."
DMG_BG="${PROJECT_DIR}/Scripts/dmg_background.png"
DMG_VOL="MiMiNavigator"
dmg_image_select_backend
# diskutil creates writable folder images as sparse bundles, then converts them to UDZO.
if [[ "${DMG_IMAGE_BACKEND}" == diskutil ]]; then
    DMG_RW="/tmp/MiMiNavigator-${VERSION}-rw.sparsebundle"
else
    DMG_RW="/tmp/MiMiNavigator-${VERSION}-rw.dmg"
fi
echo "   Disk image backend: ${DMG_IMAGE_BACKEND}"
DMG_WINDOW_LEFT=200
DMG_WINDOW_TOP=120
DMG_WINDOW_WIDTH=660
DMG_WINDOW_HEIGHT=400
DMG_WINDOW_RIGHT=$((DMG_WINDOW_LEFT + DMG_WINDOW_WIDTH))
DMG_WINDOW_BOTTOM=$((DMG_WINDOW_TOP + DMG_WINDOW_HEIGHT))
DMG_APP_X=170
DMG_APP_Y=190
DMG_APPS_X=490
DMG_APPS_Y=190
DMG_HIDDEN_X=120
DMG_HIDDEN_Y=540

# generate background if missing
if [[ ! -f "${DMG_BG}" ]]; then
    echo "   Generating DMG background..."
    zsh "${PROJECT_DIR}/Scripts/generate_dmg_background.zsh"
fi

# prepare staging folder
DMG_STAGE="$(mktemp -d /tmp/mimi_dmg_notarize.XXXXXX)"
cp -R "${APP}" "${DMG_STAGE}/"
xattr -cr "${DMG_STAGE}/MiMiNavigator.app"
ln -s /Applications "${DMG_STAGE}/Applications"
DMG_VOLUME_ICON="${APP}/Contents/Resources/AppIcon.icns"
if [[ ! -f "${DMG_VOLUME_ICON}" ]]; then
    echo "❌ Application icon not found: ${DMG_VOLUME_ICON}"
    exit 1
fi
cp "${DMG_VOLUME_ICON}" "${DMG_STAGE}/.VolumeIcon.icns"

# create read-write DMG first
dmg_image_remove_rw "${DMG_RW}"
rm -f "${DMG}"
dmg_image_create_rw "${DMG_STAGE}" "${DMG_VOL}" "${DMG_RW}"

# mount r/w, style with AppleScript
MOUNT_OUT=$(dmg_image_attach "${DMG_RW}" readwrite | grep '/Volumes/')
DEVICE=$(echo "${MOUNT_OUT}" | head -1 | awk '{print $1}')
MOUNT_PT=$(echo "${MOUNT_OUT}" | head -1 | sed 's|.*\(/Volumes/.*\)|\1|')
TEMP_DMG_DEVICE="${DEVICE}"
sleep 2

# copy background into hidden .background dir
mkdir -p "${MOUNT_PT}/.background"
cp "${DMG_BG}" "${MOUNT_PT}/.background/background.png"

# style the Finder window via AppleScript
echo "   Styling DMG window..."
osascript << APPLESCRIPT
tell application "Finder"
    set dmgDisk to POSIX file "${MOUNT_PT}" as alias
    -- Create an explicit Finder window for the image mounted with nobrowse.
    set dmgWindow to make new Finder window to dmgDisk
    set current view of dmgWindow to icon view
    set toolbar visible of dmgWindow to false
    set statusbar visible of dmgWindow to false
    set bounds of dmgWindow to {${DMG_WINDOW_LEFT}, ${DMG_WINDOW_TOP}, ${DMG_WINDOW_RIGHT}, ${DMG_WINDOW_BOTTOM}}
    set viewOptions to the icon view options of dmgWindow
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 128
    set background picture of viewOptions to (POSIX file "${MOUNT_PT}/.background/background.png" as alias)
    repeat with positionAttempt from 1 to 3
        try
            set position of item "MiMiNavigator.app" of dmgDisk to {${DMG_APP_X}, ${DMG_APP_Y}}
            set position of item "Applications" of dmgDisk to {${DMG_APPS_X}, ${DMG_APPS_Y}}
            exit repeat
        on error positionError number positionErrorNumber
            if positionAttempt is 3 then error positionError number positionErrorNumber
            delay 1
            update dmgDisk without registering applications
        end try
    end repeat
    set hiddenItemX to ${DMG_HIDDEN_X}
    repeat with hiddenItemName in {".background", ".DS_Store", ".fseventsd", ".Trashes", ".VolumeIcon.icns"}
        try
            set position of item (hiddenItemName as text) of dmgDisk to {hiddenItemX, ${DMG_HIDDEN_Y}}
        end try
        set hiddenItemX to hiddenItemX + 180
    end repeat
    close dmgWindow
    open dmgDisk
    update dmgDisk without registering applications
    delay 2
end tell
APPLESCRIPT

apply_dmg_volume_icon "${MOUNT_PT}" "${DMG_VOLUME_ICON}"
sleep 2
dmg_image_detach "${DEVICE}"
TEMP_DMG_DEVICE=""
sleep 1

# convert to compressed read-only DMG
dmg_image_convert "${DMG_RW}" "${DMG}"
dmg_image_remove_rw "${DMG_RW}"
verify_dmg_volume_icon "${DMG}"
echo "   DMG: ${DMG} ($(du -sh "${DMG}" | cut -f1))"
echo "   Signing DMG container..."
codesign \
    --force \
    --sign "${SIGN_IDENTITY}" \
    --timestamp \
    --identifier "Senatov.MiMiNavigator.dmg" \
    "${DMG}"
codesign --verify --verbose=2 "${DMG}"

# ── Step 9: Notarize ─────────────────────────────────────────────────────────
echo "[9/10] Using ${KEYCHAIN_PROFILE} credentials from the login keychain..."

echo "   Submitting to Apple notary service (this may take 5-15 min)..."
zsh "${PROJECT_DIR}/Scripts/preserve_tmp_log.zsh" "/tmp/mimi_notarize_result.log"
xcrun notarytool submit "${DMG}" \
    --keychain-profile "${KEYCHAIN_PROFILE}" \
    --keychain "${KEYCHAIN_PATH}" \
    --wait 2>&1 | tee /tmp/mimi_notarize_result.log

NOTARY_EXIT=$?
if [[ ${NOTARY_EXIT} -ne 0 ]]; then
    echo "❌ Notarization failed! Check /tmp/mimi_notarize_result.log"
    echo "   Run: xcrun notarytool log <submission-id> --keychain-profile ${KEYCHAIN_PROFILE}"
    exit 1
fi

if ! grep -q "status: Accepted" /tmp/mimi_notarize_result.log; then
    echo "⚠️  Notarization did not return 'Accepted'. Check the log."
    cat /tmp/mimi_notarize_result.log
    exit 1
fi

echo "   ✅ Notarization accepted!"
echo "   Stapling ticket to DMG..."
xcrun stapler staple "${DMG}"
verify_dmg_volume_icon "${DMG}"
echo "   Validating stapled ticket..."
xcrun stapler validate "${DMG}"
echo "   Running Gatekeeper assessment..."
spctl --assess --type open --context context:primary-signature --verbose=2 "${DMG}"

# ── Step 10: Upload to GitHub ─────────────────────────────────────────────────
if [[ "${MIMI_RELEASE_LOCAL_ONLY:-0}" == "1" ]]; then
    echo "[10/10] Local release is ready; publishing was skipped."
    echo "   App: ${APP}"
    echo "   DMG: ${DMG}"
    RELEASE_SUCCEEDED=true
    exit 0
fi
echo "[10/10] Uploading to GitHub release ${TAG}..."
PUBLISHED_NOTES_FILE="${BUILD_DIR}/release-notes.md"
print -r -- "${RELEASE_NOTES}" > "${PUBLISHED_NOTES_FILE}"

if gh release view "${TAG}" &>/dev/null; then
    if [[ "${REPUBLISH_EXISTING_RELEASE_REFS}" == "true" ]]; then
        echo "   Publishing ${CURRENT_BRANCH} before moving the release tag..."
        git push origin "${CURRENT_BRANCH}"
        if [[ "$(git rev-list -n 1 "${TAG}")" != "${HEAD_SHA}" ]]; then
            echo "   Moving local ${TAG} to the notarized rebuild commit..."
            git tag -fa "${TAG}" -m "release ${VERSION}"
        fi
        echo "   Publishing ${TAG} for the notarized rebuild commit..."
        git push origin "refs/tags/${TAG}" --force
    fi
    echo "   Release ${TAG} exists, attempting upload..."
    if ! gh release upload "${TAG}" "${DMG}" --clobber; then
        echo "   ❌ Upload failed after notarization. Inspect the existing release before retrying."
        echo "      Check whether the release is immutable or the asset is locked:"
        echo "      https://github.com/senatov/MiMiNavigator/releases/tag/${TAG}"
        exit 1
    fi
    gh release edit "${TAG}" \
        --title "${TAG} — MiMiNavigator (notarized)" \
        --notes-file "${PUBLISHED_NOTES_FILE}"
else
    echo "   Publishing ${CURRENT_BRANCH} and ${TAG} after successful notarization..."
    git push origin "${CURRENT_BRANCH}"
    git push origin "refs/tags/${TAG}"
    if ! git ls-remote --exit-code --tags origin "refs/tags/${TAG}" &>/dev/null; then
        echo "   ❌ Remote tag ${TAG} is missing after push."
        exit 1
    fi
    echo "   Creating release ${TAG} for existing remote tag..."
    gh release create "${TAG}" "${DMG}" \
        --target "${CURRENT_BRANCH}" \
        --title "${TAG} — MiMiNavigator (notarized)" \
        --notes-file "${PUBLISHED_NOTES_FILE}"
fi

assert_editable_uploaded_release

echo ""
echo "═══════════════════════════════════════════"
echo "  ✅ NOTARIZED RELEASE COMPLETE"
echo "═══════════════════════════════════════════"
echo "  Version: ${VERSION} (build ${RELEASE_BUILD})"
echo "  App:     ${APP} ($(du -sh "${APP}" | cut -f1))"
echo "  DMG:     ${DMG} ($(du -sh "${DMG}" | cut -f1))"
echo "  GitHub:  https://github.com/senatov/MiMiNavigator/releases/tag/${TAG}"
echo ""
echo "  Notarized — no xattr -cr needed! 🎉"
echo "═══════════════════════════════════════════"
RELEASE_SUCCEEDED=true
