#!/bin/zsh
# MARK: - notarize_release.zsh
# Full pipeline: validate release refs → version stamp → clean Release build
# with Developer ID signing → hardened runtime → DMG → notarize → staple
# → optionally publish branch/tag and upload to GitHub release.
#
# Usage:  zsh Scripts/notarize_release.zsh <version>
# Example: zsh Scripts/notarize_release.zsh 0.9.1.2
# Set MIMI_RELEASE_LOCAL_ONLY=1 to stop after notarization without pushing refs.
# Public releases synchronize and verify both repositories and all public assets.
#
# Prerequisites:
#   brew install gh && gh auth login
#   Developer ID Application certificate in Keychain
#   MiMiNotary profile in the login keychain

set -euo pipefail

# ── Credentials (from environment, with defaults) ─────────────────────────────
TEAM_ID="${MIMI_TEAM_ID:-G2V9T9AD95}"
SIGN_IDENTITY="${MIMI_SIGN_IDENTITY:-Developer ID Application: Iakov Senatov (${TEAM_ID})}"
KEYCHAIN_PROFILE="${MIMI_KEYCHAIN_PROFILE:-MiMiNotary}"
KEYCHAIN_PATH="${HOME}/Library/Keychains/login.keychain-db"

# ── Args ──────────────────────────────────────────────────────────────────────
if [[ $# -lt 1 ]]; then
    print -u2 "Usage: $0 <version>   e.g. $0 0.9.1.2"
    exit 1
fi

if [[ "$1" == "--check-packages" ]]; then
    cd "${0:A:h:h}"
    if [[ "${MIMI_RELEASE_LOCAL_ONLY:-0}" == 1 ]]; then
        zsh Scripts/check_release_packages.zsh --prepare
    else
        zsh Scripts/check_repositories.zsh
        python3 Scripts/BinaryPackages/public_release.py verify "$(git rev-parse HEAD)" "$(git branch --show-current)"
    fi
    exit 0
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

echo "═══════════════════════════════════════════"
echo "  MiMiNavigator Notarized Release ${TAG}"
echo "═══════════════════════════════════════════"
cd "${PROJECT_DIR}"
export GH_REPO=senatov/MiMiNavigator
source "${PROJECT_DIR}/Scripts/release_preflight.zsh"
source "${PROJECT_DIR}/Scripts/release_kits.zsh"
prepare_release_kits

# ── Step 1: Version stamp ─────────────────────────────────────────────────────
echo "[1/10] Updating version stamp..."
STAMP_BACKUP_DIR="$(mktemp -d /tmp/mimi_release_stamp.XXXXXX)"
cp "${PROJECT_DIR}/GUI/Resources/curr_version.asc" "${STAMP_BACKUP_DIR}/curr_version.asc"
cp "${PROJECT_DIR}/GUI/Resources/release_date.asc" "${STAMP_BACKUP_DIR}/release_date.asc"
cp "${PROJECT_FILE}/project.pbxproj" "${STAMP_BACKUP_DIR}/project.pbxproj"

# Restore version files on any failure before release succeeds
restore_version_stamp() {
    if [[ "${RELEASE_SUCCEEDED}" != "true" && -n "${STAMP_BACKUP_DIR}" && -d "${STAMP_BACKUP_DIR}" ]]; then
        echo "   Restoring version files from backup..."
        cp "${STAMP_BACKUP_DIR}/curr_version.asc" "${PROJECT_DIR}/GUI/Resources/curr_version.asc" 2>/dev/null || true
        cp "${STAMP_BACKUP_DIR}/release_date.asc" "${PROJECT_DIR}/GUI/Resources/release_date.asc" 2>/dev/null || true
        cp "${STAMP_BACKUP_DIR}/project.pbxproj" "${PROJECT_FILE}" 2>/dev/null || true
        rm -rf "${STAMP_BACKUP_DIR}"
    fi
}
trap restore_version_stamp EXIT

RELEASE_BUILD="$(zsh Scripts/reserve_release_build.zsh "${PROJECT_FILE}/project.pbxproj")"
echo "   Release ${VERSION} (build ${RELEASE_BUILD})"
RELEASE_VERSION="${VERSION}" RELEASE_BUILD="${RELEASE_BUILD}" Scripts/refreshVersionFile.zsh
if ! grep -Fq "MARKETING_VERSION = ${VERSION};" "${PROJECT_FILE}/project.pbxproj"; then
    echo "❌ MARKETING_VERSION was not updated to ${VERSION}."
    exit 1
fi
echo "   MiMiKits revision $(<Scripts/BinaryPackages/MiMiKits.revision)"
if [[ "${MIMI_RELEASE_LOCAL_ONLY:-0}" == 1 ]] && { [[ "${MIMI_RELEASE_LOCAL_KITS:-0}" == 1 ]] || ! cmp -s Scripts/BinaryPackages/MiMiKits.revision BinaryPackages/MiMiKits.revision; }; then
    echo "   Configuring isolated release with verified local MiMiKits archives..."
    zsh Scripts/check_release_packages.zsh --prepare
    PROJECT_FILE="${PROJECT_DIR}/build/binary-packages/release/MiMiNavigator.xcodeproj"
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
    -disableAutomaticPackageResolution \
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
verify_public_kits
echo "[10/10] Uploading to GitHub release ${TAG}..."
PUBLISHED_NOTES_FILE="${BUILD_DIR}/release-notes.md"
print -r -- "${RELEASE_NOTES}" > "${PUBLISHED_NOTES_FILE}"

# Git refs are never pushed automatically. Set MIMI_PUBLISH_REFS=1 to enable.
if [[ "${MIMI_PUBLISH_REFS:-0}" == "1" ]]; then
    if gh release view "${TAG}" &>/dev/null; then
        if [[ "${REPUBLISH_EXISTING_RELEASE_REFS}" == "true" ]]; then
            echo "   Publishing ${CURRENT_BRANCH} before moving the release tag..."
            git push origin "${HEAD_SHA}:refs/heads/${CURRENT_BRANCH}"
            if [[ "$(git rev-list -n 1 "${TAG}")" != "${HEAD_SHA}" ]]; then
                echo "   Moving local ${TAG} to the notarized rebuild commit..."
                git tag -fa "${TAG}" -m "release ${VERSION}"
            fi
            echo "   Publishing ${TAG} for the notarized rebuild commit..."
            git push origin "refs/tags/${TAG}" "--force-with-lease=refs/tags/${TAG}:${ORIGINAL_REMOTE_TAG}"
        fi
    else
        echo "   Publishing ${CURRENT_BRANCH} and ${TAG} after successful notarization..."
        git push origin "${HEAD_SHA}:refs/heads/${CURRENT_BRANCH}"
        git push origin "refs/tags/${TAG}"
    fi
else
    echo "   Skipping git push (set MIMI_PUBLISH_REFS=1 to enable)."
fi
verify_published_source

if gh release view "${TAG}" &>/dev/null; then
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
    echo "   Creating release ${TAG}..."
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
