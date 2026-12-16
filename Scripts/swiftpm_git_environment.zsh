#!/bin/zsh
# Source in the build script or resolver function to scope the override to its children.
# A detached Git fsmonitor can inherit SwiftPM pipes and prevent EOF after git exits.
local config_index="${GIT_CONFIG_COUNT:-0}"
local -x "GIT_CONFIG_KEY_${config_index}=core.fsmonitor" "GIT_CONFIG_VALUE_${config_index}=false"
local -x GIT_CONFIG_COUNT=$((config_index + 1))
