#!/bin/bash
# ms-uninstall.sh — discover every Microsoft product installed on this Mac,
# let you pick which ones to remove, and remove them with their leftovers.
#
#   Phase 1  discover apps (by CFBundleIdentifier, not by name) + orphaned data
#   Phase 2  you choose what to remove; everything else is kept
#   Phase 3  shared components are offered only if nothing you kept still needs them
#   Phase 4  full plan shown with sizes, explicit confirmation, then removal
#   Phase 5  verification sweep
#
# Default is a reversible move to ~/.Trash. Nothing is touched without consent.
# Targets bash 3.2 (/bin/bash) — no Homebrew required.

set -euo pipefail
IFS=$'\n\t'

readonly PROG="${0##*/}"
readonly HOME_DIR="$HOME"

DRY_RUN=0
TRASH=1
SELECT_ARG=""
SHARED_ARG=""

usage() {
  cat <<EOF
Usage: $PROG [options]

Finds all Microsoft software on this Mac and lets you choose what to remove.

Options:
  -n, --dry-run        Discover and show the plan; change nothing.
      --select LIST    Non-interactive selection: "1,3,5" or "all" or "none".
                       Still asks for the final REMOVE confirmation.
      --shared LIST    Non-interactive shared-component selection, same format.
                       Defaults to "none" when --select is used.
      --hard-delete    rm -rf instead of moving to ~/.Trash. Irreversible.
  -h, --help           This help.

Exit codes: 0 ok, 1 error, 2 usage, 3 cancelled.
EOF
}

die()  { printf '%s: error: %s\n' "$PROG" "$*" >&2; exit 1; }
info() { printf '%s\n' "$*"; }
rule() { printf '%s\n' "------------------------------------------------------------"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    -n|--dry-run)  DRY_RUN=1 ;;
    --select)      shift; [[ $# -gt 0 ]] || { usage >&2; exit 2; }; SELECT_ARG="$1" ;;
    --shared)      shift; [[ $# -gt 0 ]] || { usage >&2; exit 2; }; SHARED_ARG="$1" ;;
    --hard-delete) TRASH=0 ;;
    -h|--help)     usage; exit 0 ;;
    *)             printf 'unknown option: %s\n\n' "$1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

[[ "$(uname -s)" == "Darwin" ]] || die 'macOS only.'
[[ -n "$HOME_DIR" && -d "$HOME_DIR" ]] || die 'HOME is unset or not a directory.'
[[ "$(id -u)" -ne 0 ]] || die 'Do not run as root; the script sudos only where needed.'

# ===========================================================================
# Helpers
# ===========================================================================

bundle_id_of() {  # bundle_id_of <app path>  -> stdout, empty if unreadable
  local plist="$1/Contents/Info.plist"
  [[ -f "$plist" ]] || return 0
  defaults read "$1/Contents/Info" CFBundleIdentifier 2>/dev/null || \
  plutil -extract CFBundleIdentifier raw -o - "$plist" 2>/dev/null || true
}

human_kb() { awk -v k="${1:-0}" 'BEGIN{ if (k>=1048576) printf "%.1f GB", k/1048576; else printf "%.0f MB", k/1024 }'; }

size_kb() {  # total KB of the paths given on stdin (NUL-free, one per line)
  local total=0 kb p
  while IFS= read -r p; do
    [[ -n "$p" ]] || continue
    kb="$(du -sk "$p" 2>/dev/null | awk '{print $1}')"
    [[ -n "$kb" ]] || kb=0
    total=$(( total + kb ))
  done
  printf '%s' "$total"
}

# True if <path> is in the newline-separated <list>, or lies inside a directory in it.
in_list() {  # in_list <path> <list>
  local p="$1" entry
  while IFS= read -r entry; do
    [[ -n "$entry" ]] || continue
    case "$entry" in '#### '*) continue ;; esac
    case "$p" in
      "$entry"|"$entry"/*) return 0 ;;
    esac
  done <<< "$2"
  return 1
}

# Every per-user / per-machine location a sandboxed Mac app scatters data into.
paths_for_id() {  # paths_for_id <bundle id> -> existing paths, one per line
  local id="$1" p
  shopt -s nullglob
  local cands=(
    "$HOME_DIR/Library/Containers/$id"
    "$HOME_DIR"/Library/Containers/"$id".*
    "$HOME_DIR/Library/Application Support/$id"
    "$HOME_DIR/Library/Caches/$id"
    "$HOME_DIR"/Library/Caches/"$id".*
    "$HOME_DIR/Library/Application Scripts/$id"
    "$HOME_DIR"/Library/Application\ Scripts/"$id".*
    "$HOME_DIR/Library/Preferences/$id.plist"
    "$HOME_DIR"/Library/Preferences/"$id".*.plist
    "$HOME_DIR"/Library/Preferences/ByHost/"$id".*.plist
    "$HOME_DIR/Library/Saved Application State/$id.savedState"
    "$HOME_DIR/Library/HTTPStorages/$id"
    "$HOME_DIR"/Library/HTTPStorages/"$id".*
    "$HOME_DIR/Library/WebKit/$id"
    "$HOME_DIR/Library/Cookies/$id.binarycookies"
    "$HOME_DIR/Library/LaunchAgents/$id.plist"
    "$HOME_DIR"/Library/LaunchAgents/"$id".*.plist
    "$HOME_DIR/Library/Logs/$id"
    "/Library/Application Support/$id"
    "/Library/Caches/$id"
    "/Library/Preferences/$id.plist"
    "/Library/LaunchAgents/$id.plist"
    "/Library/LaunchDaemons/$id.plist"
    "/Library/PrivilegedHelperTools/$id"
    "/Library/PrivilegedHelperTools/$id.helper"
    "/Library/Logs/$id"
  )
  shopt -u nullglob
  for p in "${cands[@]+"${cands[@]}"}"; do
    [[ -e "$p" || -L "$p" ]] && printf '%s\n' "$p"
  done
}

# Extra bundle IDs that belong to the same product (updaters, helpers, XPC).
sibling_ids() {  # sibling_ids <primary id>
  case "$1" in
    com.microsoft.OneDrive*)
      printf '%s\n' com.microsoft.OneDrive com.microsoft.OneDrive-mac \
        com.microsoft.OneDriveUpdater com.microsoft.OneDriveStandaloneUpdater \
        com.microsoft.OneDriveLauncher com.microsoft.SharePoint-mac \
        com.microsoft.OneDriveStandaloneUpdaterDaemon ;;
    com.microsoft.teams*)
      printf '%s\n' com.microsoft.teams com.microsoft.teams2 \
        com.microsoft.teams.TeamsUpdaterDaemon com.microsoft.package.Microsoft_AutoUpdate.app ;;
    com.microsoft.edgemac*)
      printf '%s\n' com.microsoft.edgemac com.microsoft.EdgeUpdater \
        com.microsoft.edgemac.wdgExtension ;;
    com.microsoft.wdav*)
      printf '%s\n' com.microsoft.wdav com.microsoft.wdav.tray com.microsoft.wdav.epsext \
        com.microsoft.wdav.netext com.microsoft.dlp com.microsoft.dlp.daemon ;;
    com.microsoft.Outlook)
      printf '%s\n' com.microsoft.Outlook com.microsoft.Office365ServiceV2 ;;
    com.microsoft.Word|com.microsoft.Excel|com.microsoft.Powerpoint|com.microsoft.onenote.mac)
      printf '%s\n' "$1" ;;
    com.microsoft.autoupdate*)
      printf '%s\n' com.microsoft.autoupdate2 com.microsoft.autoupdate.fba \
        com.microsoft.autoupdate.helper com.microsoft.update.agent ;;
    com.microsoft.rdc*)
      printf '%s\n' com.microsoft.rdc.macos com.microsoft.rdc.macos.mac ;;
    *) printf '%s\n' "$1" ;;
  esac
}

friendly_name() {  # friendly_name <bundle id>
  case "$1" in
    com.microsoft.Word)             printf 'Microsoft Word' ;;
    com.microsoft.Excel)            printf 'Microsoft Excel' ;;
    com.microsoft.Powerpoint)       printf 'Microsoft PowerPoint' ;;
    com.microsoft.Outlook)          printf 'Microsoft Outlook' ;;
    com.microsoft.onenote.mac)      printf 'Microsoft OneNote' ;;
    com.microsoft.OneDrive*)        printf 'OneDrive' ;;
    com.microsoft.teams*)           printf 'Microsoft Teams' ;;
    com.microsoft.edgemac*)         printf 'Microsoft Edge' ;;
    com.microsoft.wdav*)            printf 'Microsoft Defender' ;;
    com.microsoft.autoupdate*)      printf 'Microsoft AutoUpdate' ;;
    com.microsoft.rdc*)             printf 'Windows App / Remote Desktop' ;;
    com.microsoft.CompanyPortalMac) printf 'Intune Company Portal' ;;
    com.microsoft.VSCode*)          printf 'Visual Studio Code' ;;
    com.microsoft.errorreporting)   printf 'Office error reporting' ;;
    com.microsoft.netlib.*)         printf 'Office network helper' ;;
    com.microsoft.RMS-XPCService)   printf 'Office rights-management helper' ;;
    com.microsoft.oneauth)          printf 'Microsoft OneAuth' ;;
    *)                              printf '%s' "$1" ;;
  esac
}

# ===========================================================================
# Phase 1 — discovery
# ===========================================================================
info ''
info "Scanning for Microsoft software ..."

P_NAME=(); P_ID=(); P_APP=(); P_PATHS=(); P_KB=()

shopt -s nullglob
APP_DIRS=(/Applications /Applications/Utilities "$HOME_DIR/Applications" \
          "/Applications/Microsoft Teams classic.app")
for dir in /Applications /Applications/Utilities "$HOME_DIR/Applications"; do
  [[ -d "$dir" ]] || continue
  for app in "$dir"/*.app; do
    id="$(bundle_id_of "$app")"
    case "$id" in
      com.microsoft.*|com.skype.*) ;;
      *) continue ;;
    esac

    # Collect this product's paths: the bundle + every sibling ID's data.
    plist=""
    tmp_paths="$app"
    while IFS= read -r sid; do
      [[ -n "$sid" ]] || continue
      while IFS= read -r sp; do
        [[ -n "$sp" ]] || continue
        case "$tmp_paths" in
          *"$sp"$'\n'*|*$'\n'"$sp") ;;
          *) tmp_paths="$tmp_paths"$'\n'"$sp" ;;
        esac
      done <<< "$(paths_for_id "$sid")"
    done <<< "$(sibling_ids "$id")"

    kb="$(printf '%s\n' "$tmp_paths" | size_kb)"

    P_NAME+=("$(basename -- "$app" .app)")
    P_ID+=("$id")
    P_APP+=("$app")
    P_PATHS+=("$tmp_paths")
    P_KB+=("$kb")
    : "$plist"
  done
done

# --- Shared components (offered separately, in phase 3) --------------------
# Built before the orphans so that orphan discovery can skip anything a shared
# component already covers; otherwise orphans would bypass the dependency check.
# S_NAME / S_PATHS / S_NEED : NEED lists bundle-ID prefixes that still require it.
S_NAME=(); S_PATHS=(); S_NEED=(); S_KB=()

shared_add() {  # shared_add <name> <needed-by prefixes> <path...>
  local name="$1" need="$2"; shift 2
  local acc="" p
  for p in "$@"; do
    [[ -e "$p" || -L "$p" ]] && acc="${acc}${p}"$'\n'
  done
  [[ -n "$acc" ]] || return 0
  S_NAME+=("$name"); S_NEED+=("$need"); S_PATHS+=("$acc")
  S_KB+=("$(printf '%s' "$acc" | size_kb)")
}

shared_add "Microsoft AutoUpdate (MAU) + its updater agent" "com.microsoft." \
  "/Applications/Microsoft AutoUpdate.app" \
  "/Applications/Utilities/Microsoft AutoUpdate.app" \
  "/Library/Application Support/Microsoft/MAU2.0" \
  "$HOME_DIR/Library/Application Support/Microsoft/MAU2.0" \
  "$HOME_DIR"/Library/Containers/com.microsoft.autoupdate* \
  "$HOME_DIR"/Library/Caches/com.microsoft.autoupdate* \
  "$HOME_DIR"/Library/HTTPStorages/com.microsoft.autoupdate* \
  "$HOME_DIR"/Library/Preferences/com.microsoft.autoupdate*.plist \
  /Library/Preferences/com.microsoft.autoupdate*.plist \
  "$HOME_DIR/Library/LaunchAgents/com.microsoft.update.agent.plist" \
  /Library/LaunchAgents/com.microsoft.update.agent.plist \
  /Library/PrivilegedHelperTools/com.microsoft.autoupdate.helper

shared_add "Office helper data (error reporting, network, rights-management, sign-in)" \
  "com.microsoft.Word com.microsoft.Excel com.microsoft.Powerpoint com.microsoft.Outlook com.microsoft.onenote.mac" \
  "$HOME_DIR"/Library/Containers/com.microsoft.errorreporting* \
  "$HOME_DIR"/Library/Containers/com.microsoft.netlib.* \
  "$HOME_DIR"/Library/Containers/com.microsoft.RMS-XPCService* \
  "$HOME_DIR"/Library/Containers/com.microsoft.oneauth* \
  "$HOME_DIR"/Library/Caches/com.microsoft.errorreporting* \
  "$HOME_DIR"/Library/Caches/com.microsoft.netlib.* \
  "$HOME_DIR"/Library/Caches/com.microsoft.RMS-XPCService* \
  "$HOME_DIR"/Library/Caches/com.microsoft.oneauth* \
  "$HOME_DIR"/Library/HTTPStorages/com.microsoft.errorreporting* \
  "$HOME_DIR"/Library/HTTPStorages/com.microsoft.netlib.* \
  "$HOME_DIR"/Library/HTTPStorages/com.microsoft.oneauth* \
  "$HOME_DIR"/Library/Application\ Scripts/com.microsoft.errorreporting* \
  "$HOME_DIR"/Library/Application\ Scripts/com.microsoft.netlib.* \
  "$HOME_DIR"/Library/Application\ Scripts/com.microsoft.RMS-XPCService* \
  "$HOME_DIR"/Library/Application\ Scripts/com.microsoft.oneauth* \
  "$HOME_DIR"/Library/Preferences/com.microsoft.errorreporting*.plist \
  "$HOME_DIR"/Library/Preferences/com.microsoft.netlib.*.plist \
  "$HOME_DIR"/Library/Preferences/com.microsoft.oneauth*.plist \
  "$HOME_DIR/Library/Preferences/com.microsoft.office.plist"

# Teams, Windows App, Defender and Company Portal also keep data under the UBF8T346G9 team ID.
shared_add "Office group containers (documents, settings, Outlook mail store)" \
  "com.microsoft.Word com.microsoft.Excel com.microsoft.Powerpoint com.microsoft.Outlook com.microsoft.onenote.mac com.microsoft.OneDrive com.microsoft.teams com.microsoft.rdc com.microsoft.wdav com.microsoft.CompanyPortalMac com.skype." \
  "$HOME_DIR"/Library/Group\ Containers/UBF8T346G9.* \
  "$HOME_DIR"/Library/Application\ Scripts/UBF8T346G9.*

shared_add "Shared Microsoft support files (/Library and ~/Library)" "com.microsoft." \
  "$HOME_DIR/Library/Application Support/Microsoft" \
  "/Library/Application Support/Microsoft" \
  /Library/Application\ Support/com.microsoft.* \
  /Library/Caches/com.microsoft.* \
  /Library/Preferences/com.microsoft.*.plist

shared_add "Remaining Microsoft launch agents / daemons / privileged helpers" "com.microsoft." \
  "$HOME_DIR"/Library/LaunchAgents/com.microsoft.*.plist \
  /Library/LaunchAgents/com.microsoft.*.plist \
  /Library/LaunchDaemons/com.microsoft.*.plist \
  /Library/PrivilegedHelperTools/com.microsoft.*

shared_add "Microsoft fonts (/Library/Fonts/Microsoft)" \
  "com.microsoft.Word com.microsoft.Excel com.microsoft.Powerpoint com.microsoft.Outlook com.microsoft.onenote.mac" \
  "/Library/Fonts/Microsoft"

# --- Orphans: Microsoft data with no matching installed app ----------------
ORPHAN_PATHS=""
orphan_add() {
  local p="$1" claimed
  [[ -e "$p" || -L "$p" ]] || return 0
  # claimed by a discovered product or a shared component?
  for claimed in "${P_PATHS[@]+"${P_PATHS[@]}"}" "${S_PATHS[@]+"${S_PATHS[@]}"}"; do
    in_list "$p" "$claimed" && return 0
  done
  # named after an installed product's ID (extensions, agents, widgets)?
  local name="${p##*/}" pid sid
  name="${name%.plist}"; name="${name%.savedState}"
  for pid in "${P_ID[@]+"${P_ID[@]}"}"; do
    while IFS= read -r sid; do
      case "$name" in "$sid"|"$sid".*) return 0 ;; esac
    done <<< "$(sibling_ids "$pid")"
  done
  in_list "$p" "$ORPHAN_PATHS" && return 0
  ORPHAN_PATHS="${ORPHAN_PATHS}${p}"$'\n'
}

for p in "$HOME_DIR"/Library/Containers/com.microsoft.* \
         "$HOME_DIR"/Library/Caches/com.microsoft.* \
         "$HOME_DIR"/Library/Application\ Scripts/com.microsoft.* \
         "$HOME_DIR"/Library/Preferences/com.microsoft.*.plist \
         "$HOME_DIR"/Library/HTTPStorages/com.microsoft.* \
         "$HOME_DIR"/Library/Saved\ Application\ State/com.microsoft.*; do
  orphan_add "$p"
done
ORPHAN_KB=0
[[ -n "$ORPHAN_PATHS" ]] && ORPHAN_KB="$(printf '%s' "$ORPHAN_PATHS" | size_kb)"

# ===========================================================================
# Phase 2 — present findings, take a selection
# ===========================================================================
NPROD=${#P_NAME[@]}
if [[ $NPROD -eq 0 && -z "$ORPHAN_PATHS" && ${#S_NAME[@]} -eq 0 ]]; then
  info 'No Microsoft software found on this Mac.'
  exit 0
fi

printf '\n'; rule
printf 'Microsoft products found\n'
rule
if [[ $NPROD -eq 0 ]]; then
  printf '  (no Microsoft applications in /Applications)\n'
else
  i=0
  while [[ $i -lt $NPROD ]]; do
    n_paths="$(printf '%s\n' "${P_PATHS[$i]}" | grep -c . || true)"
    printf '  %2d) %-38s %9s  (%s items)\n' \
      "$(( i + 1 ))" "${P_NAME[$i]}" "$(human_kb "${P_KB[$i]}")" "$n_paths"
    printf '      %s\n' "${P_ID[$i]}"
    i=$(( i + 1 ))
  done
fi

ORPHAN_IDX=0
if [[ -n "$ORPHAN_PATHS" ]]; then
  ORPHAN_IDX=$(( NPROD + 1 ))
  n_paths="$(printf '%s' "$ORPHAN_PATHS" | grep -c . || true)"
  printf '\n  %2d) %-38s %9s  (%s items)\n' \
    "$ORPHAN_IDX" "Orphaned Microsoft leftovers" "$(human_kb "$ORPHAN_KB")" "$n_paths"
  printf '      data with no matching installed app:\n'
  # sed -n, not head: head exits early, SIGPIPE + pipefail would abort the script.
  orphan_names="$(printf '%s' "$ORPHAN_PATHS" | sed 's|.*/||' | sort -u)"
  printf '%s\n' "$orphan_names" | sed -n '1,12p' | sed 's/^/        /'
  n_names="$(printf '%s\n' "$orphan_names" | grep -c . || true)"
  [[ "$n_names" -gt 12 ]] && printf '        ... and %s more\n' "$(( n_names - 12 ))"
fi

printf '\n'; rule
printf 'Select what to REMOVE. Everything you do not select is kept.\n'
printf 'Enter numbers ("1 3 5" or "1,3,5"), "all", or "none".\n'
rule

if [[ -n "$SELECT_ARG" ]]; then
  selection="$SELECT_ARG"
  printf 'Selection (from --select): %s\n' "$selection"
else
  [[ -t 0 ]] || die 'No selection given and stdin is not a terminal. Use --select.'
  printf '> '
  IFS= read -r selection || selection=''
fi

MAX_IDX=$NPROD
[[ $ORPHAN_IDX -gt 0 ]] && MAX_IDX=$ORPHAN_IDX

SELECTED=()
case "$(printf '%s' "$selection" | tr '[:upper:]' '[:lower:]' | tr -d ' ')" in
  none|'') info 'Nothing selected.'; ;;
  all)     # guard: BSD seq counts down, so "seq 1 0" would yield "1 0"
           [[ $MAX_IDX -gt 0 ]] && for i in $(seq 1 "$MAX_IDX"); do SELECTED+=("$i"); done ;;
  *)
    for tok in $(printf '%s' "$selection" | tr ',' '\n' | tr ' ' '\n'); do
      case "$tok" in
        ''|*[!0-9]*) die "not a number: $tok" ;;
      esac
      [[ "$tok" -ge 1 && "$tok" -le "$MAX_IDX" ]] || die "out of range: $tok"
      SELECTED+=("$tok")
    done ;;
esac

# ===========================================================================
# Phase 3 — build the removal list; offer shared components
# ===========================================================================
REMOVE_LIST=""
GROUP_HDR=""
KEEP_IDS=""

add_block() {  # add_block <header> <newline-separated paths>
  # Drop paths already listed (or inside a listed directory) so nothing is
  # shown or counted twice when blocks overlap.
  local p fresh=""
  while IFS= read -r p; do
    [[ -n "$p" ]] || continue
    in_list "$p" "$REMOVE_LIST" && continue
    in_list "$p" "$fresh" && continue
    fresh="${fresh}${p}"$'\n'
  done <<< "$2"
  [[ -n "$fresh" ]] || return 0
  GROUP_HDR="${GROUP_HDR}${1}"$'\n'
  REMOVE_LIST="${REMOVE_LIST}#### ${1}"$'\n'"${fresh}"
}

i=0
while [[ $i -lt $NPROD ]]; do
  idx=$(( i + 1 ))
  chosen=0
  for s in "${SELECTED[@]+"${SELECTED[@]}"}"; do [[ "$s" -eq "$idx" ]] && chosen=1; done
  if [[ $chosen -eq 1 ]]; then
    add_block "${P_NAME[$i]}" "${P_PATHS[$i]}"
  else
    KEEP_IDS="${KEEP_IDS} ${P_ID[$i]}"
  fi
  i=$(( i + 1 ))
done

if [[ $ORPHAN_IDX -gt 0 ]]; then
  for s in "${SELECTED[@]+"${SELECTED[@]}"}"; do
    [[ "$s" -eq "$ORPHAN_IDX" ]] && add_block "Orphaned Microsoft leftovers" "$ORPHAN_PATHS"
  done
fi

# --- shared components -----------------------------------------------------
KILL_KEYCHAIN=0
if [[ ${#S_NAME[@]} -gt 0 ]]; then
  printf '\n'; rule
  printf 'Shared Microsoft components\n'
  rule
  AVAIL_IDX=(); j=0
  s_i=0
  while [[ $s_i -lt ${#S_NAME[@]} ]]; do
    blockers=""
    old_ifs="$IFS"; IFS=' '
    for need in ${S_NEED[$s_i]}; do
      for kid in $KEEP_IDS; do
        case "$kid" in
          "$need"*) blockers="${blockers}$(friendly_name "$kid")"$'\n' ;;
        esac
      done
    done
    IFS="$old_ifs"
    if [[ -n "$blockers" ]]; then
      printf '  --  %-52s %9s\n' "${S_NAME[$s_i]}" "$(human_kb "${S_KB[$s_i]}")"
      printf '      KEPT — still needed by: %s\n' "$(printf '%s' "$blockers" | sort -u | grep . | tr '\n' ',' | sed 's/,$//; s/,/, /g')"
    else
      j=$(( j + 1 ))
      AVAIL_IDX+=("$s_i")
      printf '  %2d) %-52s %9s\n' "$j" "${S_NAME[$s_i]}" "$(human_kb "${S_KB[$s_i]}")"
      printf '      nothing you kept depends on this\n'
    fi
    s_i=$(( s_i + 1 ))
  done

  if [[ ${#AVAIL_IDX[@]} -gt 0 ]]; then
    # Keychain licence entries are only offerable when no Office app is kept.
    office_kept=0
    old_ifs="$IFS"; IFS=' '
    for kid in $KEEP_IDS; do
      case "$kid" in
        com.microsoft.Word|com.microsoft.Excel|com.microsoft.Powerpoint|com.microsoft.Outlook|com.microsoft.onenote.mac)
          office_kept=1 ;;
      esac
    done
    IFS="$old_ifs"
    kc_idx=0
    if [[ $office_kept -eq 0 ]]; then
      kc_idx=$(( ${#AVAIL_IDX[@]} + 1 ))
      printf '  %2d) %-52s %9s\n' "$kc_idx" "Office licence entries in the login Keychain" "-"
      printf '      you will have to sign in again if you reinstall Office\n'
    fi

    printf '\nSelect shared components to remove ("1 2", "all", or "none"): '
    if [[ -n "$SHARED_ARG" ]]; then
      shared_sel="$SHARED_ARG"
      printf '%s (from --shared)\n' "$shared_sel"
    elif [[ -n "$SELECT_ARG" ]]; then
      shared_sel="none"
      printf '%s (default with --select; use --shared to choose)\n' "$shared_sel"
    else
      IFS= read -r shared_sel || shared_sel='none'
    fi

    smax=${#AVAIL_IDX[@]}
    [[ $kc_idx -gt 0 ]] && smax=$kc_idx
    picks=()
    case "$(printf '%s' "$shared_sel" | tr '[:upper:]' '[:lower:]' | tr -d ' ')" in
      none|'') ;;
      all)     for k in $(seq 1 "$smax"); do picks+=("$k"); done ;;
      *)       for tok in $(printf '%s' "$shared_sel" | tr ',' '\n' | tr ' ' '\n'); do
                 case "$tok" in ''|*[!0-9]*) die "not a number: $tok" ;; esac
                 [[ "$tok" -ge 1 && "$tok" -le "$smax" ]] || die "out of range: $tok"
                 picks+=("$tok")
               done ;;
    esac
    for k in "${picks[@]+"${picks[@]}"}"; do
      if [[ $kc_idx -gt 0 && "$k" -eq "$kc_idx" ]]; then
        KILL_KEYCHAIN=1
      else
        s_i="${AVAIL_IDX[$(( k - 1 ))]}"
        add_block "${S_NAME[$s_i]}" "${S_PATHS[$s_i]}"
      fi
    done
  fi
fi

if [[ -z "$REMOVE_LIST" && $KILL_KEYCHAIN -eq 0 ]]; then
  printf '\nNothing selected. No changes made.\n'
  exit 0
fi

# ===========================================================================
# Phase 4 — show the plan, confirm, remove
# ===========================================================================
# Warn about documents living inside containers about to go.
while IFS= read -r line; do
  case "$line" in
    "$HOME_DIR"/Library/Containers/com.microsoft.*)
      d="$line/Data/Documents"
      if [[ -d "$d" ]]; then
        n="$(find "$d" -type f ! -name '.*' 2>/dev/null | wc -l | tr -d ' ')"
        if [[ "$n" -gt 0 ]]; then
          printf '\nNOTE: %s file(s) are stored inside %s\n' "$n" "$d"
          find "$d" -type f ! -name '.*' 2>/dev/null | awk 'NR<=10 {print "      " $0}'
          printf '      Copy them out first if they matter.\n'
        fi
      fi ;;
  esac
done <<< "$REMOVE_LIST"

printf '\n'; rule
printf 'REMOVAL PLAN\n'
rule
total_kb=0
while IFS= read -r line; do
  [[ -n "$line" ]] || continue
  case "$line" in
    '#### '*) printf '\n  [%s]\n' "${line#\#\#\#\# }"; continue ;;
  esac
  kb="$(du -sk "$line" 2>/dev/null | awk '{print $1}')"; [[ -n "$kb" ]] || kb=0
  total_kb=$(( total_kb + kb ))
  printf '    %9s  %s\n' "$(human_kb "$kb")" "$line"
done <<< "$REMOVE_LIST"
[[ $KILL_KEYCHAIN -eq 1 ]] && printf '\n  [Keychain]\n    Office identity / licence entries in the login keychain\n'

nitems="$(printf '%s\n' "$REMOVE_LIST" | grep . | grep -vc '^####' || true)"
printf '\n  %s paths, ~%s to reclaim\n' "$nitems" "$(human_kb "$total_kb")"

if [[ -n "$KEEP_IDS" ]]; then
  keep_names=""
  old_ifs="$IFS"; IFS=' '
  for kid in $KEEP_IDS; do keep_names="${keep_names}$(friendly_name "$kid")"$'\n'; done
  IFS="$old_ifs"
  printf '\n  KEEPING: %s\n' \
    "$(printf '%s' "$keep_names" | grep . | sort -u | tr '\n' ',' | sed 's/,$//; s/,/, /g')"
fi
printf '  Your own documents outside these folders are never touched.\n'

if [[ $TRASH -eq 1 ]]; then
  printf '  Method: move to ~/.Trash (recoverable until you empty it).\n'
else
  printf '\n  WARNING: --hard-delete — rm -rf, NOT recoverable.\n'
fi

if [[ $DRY_RUN -eq 1 ]]; then
  printf '\n[dry-run] Nothing was changed.\n'
  exit 0
fi

[[ -t 0 ]] || die 'Refusing to delete without an interactive terminal.'
printf '\nType exactly REMOVE to proceed, anything else to cancel: '
IFS= read -r answer || answer=''
[[ "$answer" == "REMOVE" ]] || { info 'Cancelled. Nothing was removed.'; exit 3; }

# --- quit the apps being removed ------------------------------------------
i=0
while [[ $i -lt $NPROD ]]; do
  idx=$(( i + 1 ))
  for s in "${SELECTED[@]+"${SELECTED[@]}"}"; do
    if [[ "$s" -eq "$idx" ]]; then
      app_name="${P_NAME[$i]}"
      if pgrep -x "$app_name" >/dev/null 2>&1; then
        info "Quitting $app_name ..."
        osascript -e "tell application \"$app_name\" to quit" >/dev/null 2>&1 || true
        sleep 2
        pgrep -x "$app_name" >/dev/null 2>&1 && \
          die "$app_name is still running (unsaved work?). Close it and re-run."
      fi
    fi
  done
  i=$(( i + 1 ))
done

# --- unload launch items that are about to be deleted ----------------------
while IFS= read -r line; do
  case "$line" in
    */LaunchAgents/*.plist)
      label="$(basename -- "$line" .plist)"
      launchctl bootout "gui/$(id -u)/$label" >/dev/null 2>&1 || true
      sudo launchctl bootout "system/$label"  >/dev/null 2>&1 || true ;;
    */LaunchDaemons/*.plist)
      label="$(basename -- "$line" .plist)"
      sudo launchctl bootout "system/$label"  >/dev/null 2>&1 || true ;;
  esac
done <<< "$REMOVE_LIST"

pkill -f 'Microsoft AU Daemon'        >/dev/null 2>&1 || true
pkill -f 'Microsoft Update Assistant' >/dev/null 2>&1 || true

# --- remove ----------------------------------------------------------------
remove_path() {
  local path="$1" sudo_cmd=""
  [[ -n "$path" ]] || die 'internal: empty path'
  [[ "${#path}" -gt 6 ]] || die "internal: refusing suspicious path: $path"
  case "$path" in
    /|/Applications|/Applications/Utilities|/Library|/Library/Fonts|/Library/Caches|\
    /Library/Preferences|/Library/LaunchAgents|/Library/LaunchDaemons|\
    /Library/PrivilegedHelperTools|/Library/Application\ Support|\
    "$HOME_DIR"|"$HOME_DIR"/Library|"$HOME_DIR"/Library/Containers|\
    "$HOME_DIR"/Library/Preferences|"$HOME_DIR"/Library/Caches|\
    "$HOME_DIR"/Library/Group\ Containers|"$HOME_DIR"/Library/LaunchAgents|\
    "$HOME_DIR"/Library/Application\ Support)
      die "internal: refusing to delete $path" ;;
  esac
  [[ -e "$path" || -L "$path" ]] || return 0
  case "$path" in /Applications/*|/Library/*) sudo_cmd="sudo" ;; esac

  if [[ $TRASH -eq 1 ]]; then
    local base dest stamp n
    base="$(basename -- "$path")"
    dest="$HOME_DIR/.Trash/$base"
    # Several items share a basename (e.g. three "Microsoft" folders), so keep
    # counting until the name is free; a reused name would nest or overwrite.
    if [[ -e "$dest" || -L "$dest" ]]; then
      stamp="$(date +%Y%m%d-%H%M%S)"; n=1
      while [[ -e "$dest.$stamp.$n" || -L "$dest.$stamp.$n" ]]; do n=$(( n + 1 )); done
      dest="$dest.$stamp.$n"
    fi
    $sudo_cmd mv -f -- "$path" "$dest"
    [[ -n "$sudo_cmd" ]] && sudo chown -R "$(id -un):staff" "$dest" 2>/dev/null || true
    printf '  trashed: %s\n' "$path"
  else
    $sudo_cmd rm -rf -- "$path"
    printf '  deleted: %s\n' "$path"
  fi
}

printf '\n'
while IFS= read -r line; do
  [[ -n "$line" ]] || continue
  case "$line" in '#### '*) continue ;; esac
  remove_path "$line"
done <<< "$REMOVE_LIST"

if [[ $KILL_KEYCHAIN -eq 1 ]]; then
  printf '\nRemoving Office identity entries from the login Keychain ...\n'
  for svc in "Microsoft Office Identities Cache 3" \
             "Microsoft Office Identities Settings 3" \
             "MicrosoftOfficeRMSCredential" \
             "MSOpenTech.ADAL.1" \
             "com.microsoft.adalcache" \
             "Microsoft Office Ticket Cache"; do
    while security delete-generic-password -l "$svc" >/dev/null 2>&1; do :; done
    while security delete-generic-password -s "$svc" >/dev/null 2>&1; do :; done
  done
fi

killall cfprefsd >/dev/null 2>&1 || true

# ===========================================================================
# Phase 5 — verification
# ===========================================================================
printf '\n'; rule
printf 'Done.\n'
[[ $TRASH -eq 1 ]] && printf 'Everything is in ~/.Trash — empty it once you are satisfied.\n'
rule
printf 'Remaining Microsoft items on disk:\n'
shopt -s nullglob
left=(
  /Applications/Microsoft*.app /Applications/OneDrive.app
  /Applications/Utilities/Microsoft*.app
  "$HOME_DIR"/Library/Containers/com.microsoft.*
  "$HOME_DIR"/Library/Group\ Containers/UBF8T346G9.*
  "$HOME_DIR"/Library/LaunchAgents/com.microsoft.*
  /Library/LaunchAgents/com.microsoft.*
  /Library/LaunchDaemons/com.microsoft.*
  /Library/PrivilegedHelperTools/com.microsoft.*
)
shopt -u nullglob
if [[ ${#left[@]} -eq 0 ]]; then
  printf '  none.\n'
else
  for l in "${left[@]}"; do printf '  %s\n' "$l"; done
  printf '  (expected for anything you chose to keep)\n'
fi

printf '\nRunning Microsoft processes:\n'
pgrep -fl -i microsoft 2>/dev/null | grep -v -- "$PROG" || printf '  none.\n'
printf '\nCheck System Settings > General > Login Items for stragglers, then restart.\n'
