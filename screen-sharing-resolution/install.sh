#!/bin/zsh
#
# install.sh
#
# Installs hp-resolution on the Mac you share the screen OF (the remote):
#   1. Compiles hp-resolution.swift into ~/bin/hp-resolution
#   2. Writes a LaunchAgent that runs `hp-resolution watch <RESOLUTION>`
#   3. Bootstraps the agent into your GUI session
#
# From then on, every High Performance screen sharing session opens its
# virtual display at RESOLUTION instead of the default 1920x1080 HiDPI.
#
# Usage:
#   ./install.sh                      install with the default 2880x1620
#   ./install.sh 2560x1440 --1x       install with another mode and scale
#   ./install.sh --uninstall          remove the agent and the binary
#
# Re-running is safe: it rebuilds the binary and reloads the agent.
# Requires the Xcode Command Line Tools (xcode-select --install).

set -euo pipefail

RESOLUTION="2880x1620"
SCALE_FLAG=""

SOURCE="${0:A:h}/hp-resolution.swift"
BIN_DIR="${HOME}/bin"
BINARY="${BIN_DIR}/hp-resolution"

LABEL="com.ezi.hp-resolution"
PLIST="${HOME}/Library/LaunchAgents/${LABEL}.plist"
LOG="${HOME}/Library/Logs/hp-resolution.log"
DOMAIN="gui/$(id -u)"

autoload -U colors && colors

info() { print -P "%F{cyan}==>%f $1" }
ok()   { print -P "%F{green}✔%f $1" }
fail() { print -P "%F{red}✘%f $1" >&2; exit 1 }

unload_agent() {
  launchctl bootout "${DOMAIN}/${LABEL}" 2>/dev/null || true
}

if [[ "${1:-}" == "--uninstall" ]]; then
  info "Removing ${LABEL}"
  unload_agent
  rm -f "${PLIST}" "${BINARY}"
  ok "Uninstalled. The log stays at ${LOG}."
  exit 0
fi

for arg in "$@"; do
  case "${arg}" in
    --hidpi|--1x) SCALE_FLAG="${arg}" ;;
    <->x<->)      RESOLUTION="${arg}" ;;
    *)            fail "Unknown argument: ${arg}" ;;
  esac
done

[[ -f "${SOURCE}" ]] || fail "Cannot find ${SOURCE}"
command -v swiftc >/dev/null || fail "swiftc not found, install the Command Line Tools with: xcode-select --install"

info "Compiling ${SOURCE:t} into ${BINARY}"
mkdir -p "${BIN_DIR}" "${PLIST:h}" "${LOG:h}"
swiftc -O -o "${BINARY}" "${SOURCE}"
ok "Built ${BINARY}"

info "Writing ${PLIST}"
scale_arg=""
[[ -n "${SCALE_FLAG}" ]] && scale_arg="
        <string>${SCALE_FLAG}</string>"
cat > "${PLIST}" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>${LABEL}</string>
    <key>ProgramArguments</key>
    <array>
        <string>${BINARY}</string>
        <string>watch</string>
        <string>${RESOLUTION}</string>${scale_arg}
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>ProcessType</key>
    <string>Background</string>
    <key>StandardOutPath</key>
    <string>${LOG}</string>
    <key>StandardErrorPath</key>
    <string>${LOG}</string>
</dict>
</plist>
EOF
plutil -lint "${PLIST}" >/dev/null || fail "Generated plist is invalid"

info "Loading the agent into ${DOMAIN}"
unload_agent
launchctl bootstrap "${DOMAIN}" "${PLIST}"
ok "Installed. Virtual displays will open at ${RESOLUTION}${SCALE_FLAG:+ ${SCALE_FLAG}}."
print "   Log: ${LOG}"
