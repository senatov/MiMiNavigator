#!/bin/zsh
# MARK: - Committed public release inputs with local file restoration

RELEASE_PROJECT_REL="MiMiNavigator.xcodeproj/project.pbxproj"
RELEASE_RESOLVED_REL="MiMiNavigator.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
RELEASE_PROJECT_PATH="${PROJECT_DIR}/${RELEASE_PROJECT_REL}"
RELEASE_RESOLVED_PATH="${PROJECT_DIR}/${RELEASE_RESOLVED_REL}"
RELEASE_CURR_VERSION_PATH="${PROJECT_DIR}/GUI/Resources/curr_version.asc"
RELEASE_DATE_PATH="${PROJECT_DIR}/GUI/Resources/release_date.asc"
RELEASE_INPUT_BACKUP_DIR=""

preserve_release_inputs() {
    if [[ -n "${RELEASE_INPUT_BACKUP_DIR}" ]]; then return
    fi
    RELEASE_INPUT_BACKUP_DIR="$(mktemp -d /tmp/mimi_release_inputs.XXXXXX)"
    cp "${RELEASE_PROJECT_PATH}" "${RELEASE_INPUT_BACKUP_DIR}/project.pbxproj"
    cp "${RELEASE_RESOLVED_PATH}" "${RELEASE_INPUT_BACKUP_DIR}/Package.resolved"
    cp "${RELEASE_CURR_VERSION_PATH}" "${RELEASE_INPUT_BACKUP_DIR}/curr_version.asc"
    cp "${RELEASE_DATE_PATH}" "${RELEASE_INPUT_BACKUP_DIR}/release_date.asc"
    print "   Local release inputs preserved in ${RELEASE_INPUT_BACKUP_DIR}"
}

use_committed_release_inputs() {
    local revision="${1:-HEAD}"
    git -C "${PROJECT_DIR}" show "${revision}:${RELEASE_PROJECT_REL}" > "${RELEASE_PROJECT_PATH}"
    git -C "${PROJECT_DIR}" show "${revision}:${RELEASE_RESOLVED_REL}" > "${RELEASE_RESOLVED_PATH}"
    print "   Using committed public release inputs from ${revision}"
}

restore_input_file() {
    local backup="$1"
    local target="$2"
    if [[ -f "${backup}" ]]; then
        cp "${backup}" "${target}" || print -u2 "   Warning: failed to restore ${target}"
    fi
}

restore_release_inputs() {
    if [[ -z "${RELEASE_INPUT_BACKUP_DIR}" || ! -d "${RELEASE_INPUT_BACKUP_DIR}" ]]; then return
    fi
    restore_input_file "${RELEASE_INPUT_BACKUP_DIR}/project.pbxproj" "${RELEASE_PROJECT_PATH}"
    restore_input_file "${RELEASE_INPUT_BACKUP_DIR}/Package.resolved" "${RELEASE_RESOLVED_PATH}"
    restore_input_file "${RELEASE_INPUT_BACKUP_DIR}/curr_version.asc" "${RELEASE_CURR_VERSION_PATH}"
    restore_input_file "${RELEASE_INPUT_BACKUP_DIR}/release_date.asc" "${RELEASE_DATE_PATH}"
    rm -rf "${RELEASE_INPUT_BACKUP_DIR}"
    RELEASE_INPUT_BACKUP_DIR=""
    print "   Local release inputs restored"
}

# Compatibility entry point for the existing cleanup traps.
restore_version_stamp() {
    restore_release_inputs
}
