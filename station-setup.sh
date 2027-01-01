#!/usr/bin/env bash
# station-setup.sh: set up a ham radio station on Linux, in one script: the Arch,
# Debian and Fedora families, including Ubuntu, Mint and Raspberry Pi OS.
#
# Installs and sets up xara, the VARA-compatible modem, Pat for Winlink
# email, hamlib rig control, WSJT-X, JS8Call, fldigi, Direwolf and more,
# from one station profile. The first run asks what you want and all the
# questions, then installs. Run it again to change any setting.
#
# Usage: ./station-setup.sh [--plain] [--dry-run] [--session] [--help]
#   --plain    plain text questions, no menus or art; best with a screen reader
#   --dry-run  show every command instead of running it; changes nothing
#   --session  open the station session in tmux, or go back to it
#   --session-close  close the station session; services keep running
#
# Nothing here runs as root. sudo is used only for pacman, the AUR helper,
# joining the uucp group for serial ports and turning on clock sync, and each
# sudo command is shown before it runs. Your Winlink password is typed into
# Pat itself; this script never sees it.

# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Jon, KD7SWH. See LICENSE.

set -Eeuo pipefail

VERSION="0.1.0"
APP_NAME="Station setup"
REPO_URL="${XARA_REPO:-https://github.com/NR5P/xara}"
SRC_DIR="${XARA_SRC:-$HOME/src/xara-nr5p}"
PAT_VERSION="${PAT_VERSION:-1.0.1}"
BIN_DIR="$HOME/.local/bin"
MAN_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/man/man1"
CFG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
UNIT_DIR="$CFG_HOME/systemd/user"
CONF_DIR="$CFG_HOME/xara"
XARA_CONF="$CONF_DIR/xara.conf"
PAT_CONF="$CFG_HOME/pat/config.json"
STATION_CONF="$CFG_HOME/station-setup/station.conf"
LOG_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/station-setup"
LOG="$LOG_DIR/setup-$(date +%Y%m%d-%H%M%S).log"

PLAIN=0
DRY_RUN=0
UI=plain
TMP_DIR=""
PAT=""
WITH_XARA=0
XARA_CALL=""
MISSING_PKGS=()

# The answers. The call sign is shared by both parts.
A_CALL=""
A_REGISTERED="no" A_MODE_KEY="" A_MODE_VAL="" A_CAPTURE="" A_PLAYBACK=""
A_PTT="" A_DRIVE="-10" A_UI_PORT="" A_AUDIO="" A_CARD_DESC=""
A_GRID="" A_MODEM="" A_ADDR="" A_GATEWAY="" A_WEB_PORT=""

# The station profile, shared by every program.
P_CALL="" P_NAME="" P_GRID="" P_RIG_MODEL="" P_RIG_NAME="" P_RIG_DEVICE="" P_RIG_BAUD="" P_RIG_PORT="4532"
P_CAPTURE="" P_PLAYBACK="" P_CARD="" P_AUDIO="" P_ALSA_CARD="" P_PTT="" P_DRIVE="-10" P_SSID=""

TIPS=(
  "Listen before you transmit."
  "Identify every ten minutes, and at the end of a contact."
  "Send yourself a test message first."
  "Set the drive low. More power is not more copy."
  "Keep messages short over the air."
  "73 means best regards."
  "Ask your ARES unit or club which gateway they use."
)

C_CYAN="" C_YEL="" C_GRN="" C_RED="" C_MAG="" C_BOLD="" C_OFF=""

# ---------------------------------------------------------------- basics, art and menus

usage() {
  sed -n '2,/^$/p' "$0" | sed -e '/^$/d' -e 's/^# \{0,1\}//'
}

cleanup() { [[ -n "$TMP_DIR" && -d "$TMP_DIR" ]] && rm -r -- "$TMP_DIR"; }

log() { printf '%s %s\n' "$(date +%H:%M:%S)" "$*" >>"$LOG"; }

tip() { printf '%s' "${TIPS[RANDOM % ${#TIPS[@]}]}"; }

have() { command -v "$1" >/dev/null 2>&1; }

say() { printf '%s\n' "$*"; log "$*"; }

pass() { printf '%sPass:%s %s\n' "$C_GRN$C_BOLD" "$C_OFF" "$*"; log "Pass: $*"; }

fail() { printf '%sFail:%s %s\n' "$C_RED$C_BOLD" "$C_OFF" "$*"; log "Fail: $*"; }

note() { printf '%sNote:%s %s\n' "$C_YEL$C_BOLD" "$C_OFF" "$*"; log "Note: $*"; }

pause() {
  [[ $PLAIN -eq 1 ]] && return 0
  read -r -p "Press Enter to go on. " _ || true
}

# Run a command, or show it in a dry run.
run() {
  log "run: $*"
  if [[ $DRY_RUN -eq 1 ]]; then
    printf '%sWould run:%s %s\n' "$C_MAG" "$C_OFF" "$*"
    return 0
  fi
  "$@"
}

# Run a command with sudo, after showing it and asking.
run_sudo() {
  # The question itself shows the command, so it is only logged here.
  log "sudo asked: $*"
  if ! ask_yesno "Run it now?" "This step needs sudo:\n\n  sudo $*\n\nRun it now?" yes; then
    note "Skipped: sudo $*"
    return 1
  fi
  if [[ $DRY_RUN -eq 1 ]]; then
    printf '%sWould run:%s sudo %s\n' "$C_MAG" "$C_OFF" "$*"
    return 0
  fi
  [[ $UI != plain ]] && clear
  sudo "$@"
}

# A second of falling-noise waterfall, just for fun. Skipped in plain mode.
waterfall() {
  [[ $PLAIN -eq 1 || -n "${NO_COLOR:-}" || ! -t 1 ]] && return 0
  local cols rows chars=" .:-=+*#%@" i j line c
  cols=$(( $(tput cols 2>/dev/null || echo 60) - 4 ))
  (( cols > 64 )) && cols=64
  rows=8
  for (( i = 0; i < rows; i++ )); do
    line=""
    for (( j = 0; j < cols; j++ )); do
      c=$(( RANDOM % 10 ))
      # A strong carrier down the middle, like a signal on the waterfall.
      (( j > cols / 2 - 3 && j < cols / 2 + 3 )) && c=$(( 7 + RANDOM % 3 ))
      line+="${chars:c:1}"
    done
    printf '  %s%s%s\n' "$C_CYAN" "$line" "$C_OFF"
    sleep 0.08
  done
  printf '\n'
}

banner() {
  [[ $PLAIN -eq 1 ]] && { say "Station setup $VERSION: a ham radio station for Linux."; return; }
  printf '%s' "$C_CYAN$C_BOLD"
  cat <<'ART'
          \ | /              ________________
        -- (O) --           |\              /|
          / | \     ~~~>    | \            / |
           /|\              |  \__________/  |
          / | \             |                |
         /  |  \            |________________|
        /___|___\
ART
  printf '%s' "$C_OFF$C_YEL"
  cat <<'ART'
   ~~~^~~~^~~~^~~~  station setup: xara + Pat  ~~~^~~~^~~~^~~~
ART
  printf '%s   version %s  -  a ham radio station for Linux%s\n\n' "$C_MAG" "$VERSION" "$C_OFF"
}

goodbye() {
  if [[ $PLAIN -eq 1 ]]; then
    say "73. Log: $LOG"
    return
  fi
  [[ $UI != plain ]] && clear
  printf '%s' "$C_YEL$C_BOLD"
  cat <<'ART'
     _____ _____
    |___  |___ /    de station setup
       / /  |_ \
      / /  ___) |   see you on the air
     /_/  |____/
ART
  printf '%s\n  Log: %s\n\n' "$C_OFF" "$LOG"
}

pick_ui() {
  if [[ $PLAIN -eq 1 || ! -t 0 || ! -t 1 ]]; then UI=plain
  elif have dialog; then UI=dialog
  elif have whiptail; then UI=whiptail
  else UI=plain; fi
  if [[ $UI == dialog ]]; then
    export DIALOGRC="$TMP_DIR/dialogrc"
    cat >"$DIALOGRC" <<'RC'
use_shadow = ON
use_colors = ON
screen_color = (CYAN,BLACK,ON)
shadow_color = (BLACK,BLACK,ON)
dialog_color = (WHITE,BLUE,OFF)
title_color = (YELLOW,BLUE,ON)
border_color = (CYAN,BLUE,ON)
border2_color = (CYAN,BLUE,ON)
button_active_color = (BLACK,CYAN,ON)
button_inactive_color = (WHITE,BLUE,OFF)
button_key_active_color = (BLACK,CYAN,ON)
button_key_inactive_color = (YELLOW,BLUE,ON)
button_label_active_color = (BLACK,CYAN,ON)
button_label_inactive_color = (WHITE,BLUE,ON)
inputbox_color = (WHITE,BLACK,OFF)
inputbox_border_color = (CYAN,BLUE,ON)
inputbox_border2_color = (CYAN,BLUE,ON)
menubox_color = (WHITE,BLUE,OFF)
menubox_border_color = (CYAN,BLUE,ON)
menubox_border2_color = (CYAN,BLUE,ON)
item_color = (WHITE,BLUE,OFF)
item_selected_color = (BLACK,CYAN,ON)
tag_color = (YELLOW,BLUE,ON)
tag_selected_color = (BLACK,CYAN,ON)
tag_key_color = (YELLOW,BLUE,ON)
tag_key_selected_color = (BLACK,CYAN,ON)
gauge_color = (CYAN,BLUE,ON)
RC
  elif [[ $UI == whiptail ]]; then
    export NEWT_COLORS='root=cyan,black window=white,blue border=cyan,blue shadow=black,black
title=yellow,blue button=black,cyan actbutton=black,cyan compactbutton=white,blue
listbox=white,blue actlistbox=black,cyan actsellistbox=black,cyan sellistbox=yellow,blue
entry=white,black textbox=white,blue acttextbox=black,cyan roottext=cyan,black
helpline=yellow,black emptyscale=blue,blue fullscale=cyan,cyan'
  fi
}

backtitle() { printf '%s %s   |   tip: %s' "$APP_NAME" "$VERSION" "$(tip)"; }

# Box sizes that fit the terminal.
box() {
  local lines cols
  lines=$(tput lines 2>/dev/null || echo 24)
  cols=$(tput cols 2>/dev/null || echo 80)
  BOX_H=$(( lines - 4 )); (( BOX_H > 22 )) && BOX_H=22
  BOX_W=$(( cols - 6 )); (( BOX_W > 76 )) && BOX_W=76
}

# show_msg TITLE TEXT
show_msg() {
  local title=$1 text=$2
  case $UI in
    plain) printf '\n%s\n%b\n' "$title" "$text" ;;
    *) box; "$UI" --backtitle "$(backtitle)" --title " $title " --msgbox "$text" "$BOX_H" "$BOX_W" || true ;;
  esac
}

# show_file TITLE FILE
show_file() {
  local title=$1 file=$2
  case $UI in
    plain) printf '\n%s\n' "$title"; cat -- "$file" ;;
    dialog) box; dialog --backtitle "$(backtitle)" --title " $title " --textbox "$file" "$BOX_H" "$BOX_W" || true ;;
    # whiptail's text box needs Tab before Enter, so a message box, which closes with Enter.
    whiptail) box; whiptail --backtitle "$(backtitle)" --title " $title " --msgbox "$(cat -- "$file")" "$BOX_H" "$BOX_W" || true ;;
  esac
}

# ask_yesno SHORT_QUESTION LONG_TEXT DEFAULT(yes|no). Returns 0 for yes.
ask_yesno() {
  local short=$1 text=$2 def=${3:-no} reply
  case $UI in
    plain)
      local hint="y or n, Enter for ${def}"
      [[ $text != "$short" ]] && printf '\n%b\n' "$text" >&2
      while true; do
        read -r -p "$short ($hint): " reply || return 2
        reply=${reply:-$def}
        case ${reply,,} in
          y | yes) return 0 ;;
          n | no) return 1 ;;
          *) echo "Type y or n." ;;
        esac
      done ;;
    *)
      box
      local extra=()
      [[ $def == no ]] && extra=(--defaultno)
      "$UI" --backtitle "$(backtitle)" --title " Question " "${extra[@]}" --yesno "$text" "$BOX_H" "$BOX_W" ;;
  esac
}

# ask_input TITLE TEXT DEFAULT -> prints the answer. Returns 1 on cancel.
ask_input() {
  local title=$1 text=$2 def=${3:-} reply
  case $UI in
    plain)
      printf '\n%b\n' "$text" >&2
      read -r -p "${title}${def:+ [$def]}: " reply || return 1
      printf '%s' "${reply:-$def}" ;;
    *)
      box
      "$UI" --backtitle "$(backtitle)" --title " $title " --inputbox "$text" "$BOX_H" "$BOX_W" "$def" 3>&1 1>&2 2>&3 ;;
  esac
}

# ask_menu TITLE TEXT TAG ITEM [TAG ITEM ...] -> prints the chosen tag.
ask_menu() {
  local title=$1 text=$2; shift 2
  case $UI in
    plain)
      local tags=() items=() i=1 reply
      printf '\n%s\n%b\n' "$title" "$text" >&2
      while (( $# )); do tags+=("$1"); items+=("$2"); shift 2; done
      for (( i = 0; i < ${#tags[@]}; i++ )); do
        printf '%d. %s\n' "$(( i + 1 ))" "${items[i]}" >&2
      done
      while true; do
        read -r -p "Choose a number from 1 to ${#tags[@]}: " reply || return 1
        if [[ $reply =~ ^[0-9]+$ ]] && (( reply >= 1 && reply <= ${#tags[@]} )); then
          printf '%s' "${tags[reply - 1]}"
          return 0
        fi
        echo "That is not one of the numbers." >&2
      done ;;
    *)
      box
      local n=$(( $# / 2 )); (( n > BOX_H - 8 )) && n=$(( BOX_H - 8 ))
      # Show only the words, not the internal tags.
      local notags=--no-tags; [[ $UI == whiptail ]] && notags=--notags
      "$UI" --backtitle "$(backtitle)" --title " $title " "$notags" --menu "$text" "$BOX_H" "$BOX_W" "$n" "$@" 3>&1 1>&2 2>&3 ;;
  esac
}

# gauge TITLE TEXT: reads percentages, one per line, from stdin.
gauge() {
  local title=$1 text=$2 pct last=-10
  case $UI in
    plain)
      while read -r pct; do
        if (( pct >= last + 10 || pct == 100 )); then
          printf '%s: %d percent\n' "$title" "$pct"
          last=$pct
        fi
      done ;;
    *) box; "$UI" --backtitle "$(backtitle)" --title " $title " --gauge "$text" 8 "$BOX_W" 0 ;;
  esac
}

# ask_checklist TITLE TEXT TAG ITEM ON|OFF [...] -> prints the chosen tags, one per line.
ask_checklist() {
  local title=$1 text=$2; shift 2
  case $UI in
    plain)
      printf '\n%s\n%b\n' "$title" "$text" >&2
      while (( $# )); do
        local def=no; [[ $3 == ON ]] && def=yes
        if ask_yesno "$2?" "$2?" "$def"; then printf '%s\n' "$1"; fi
        shift 3
      done ;;
    *)
      box
      local n=$(( $# / 3 ))
      "$UI" --backtitle "$(backtitle)" --title " $title " --separate-output --checklist "$text" "$BOX_H" "$BOX_W" "$n" "$@" 3>&1 1>&2 2>&3 ;;
  esac
}

xara_status() {
  if [[ ! -f $XARA_CONF ]]; then echo "not set up"; return; fi
  local mode
  mode=$(xara_value fm); if [[ -n $mode ]]; then mode="FM ${mode^}"; else mode="HF $(xara_value hf) Hz"; fi
  if [[ ! -x $BIN_DIR/xara ]] && ! have xara; then echo "set up, not installed yet"; return; fi
  if systemctl --user is-active --quiet xara 2>/dev/null; then echo "$mode, running"
  else echo "$mode, stopped"; fi
}

pat_installed() { have pat || [[ -x $BIN_DIR/pat ]]; }

pat_status() {
  if [[ ! -f $PAT_CONF ]]; then echo "not set up"; return; fi
  pat_installed || { echo "set up, not installed yet"; return; }
  python3 -I -c '
import json, sys
c = json.load(open(sys.argv[1]))
gw = c.get("connect_aliases", {}).get("gateway", "")
gw = gw.split(":///", 1)[-1] if gw else ""
words = ["gateway " + gw if gw else "no gateway yet"]
if not c.get("secure_login_password"):
    words.append("password not set")
print(", ".join(words))
' "$PAT_CONF" 2>/dev/null || echo "set up"
}

status_box() {
  local out="$TMP_DIR/status.txt" id
  {
    echo "Call sign: ${P_CALL:-not set}${P_GRID:+, grid $P_GRID}"
    echo "Sound card: ${P_CARD:-${P_CAPTURE:-not set}}"
    echo "xara: $(xara_status)"
    echo "Pat: $(pat_status)"
    echo "Rig control: $(rig_status)"
    echo "Clock: $(clock_status)"
    for id in "${PROGRAMS[@]}"; do echo "$(prog_name "$id"): $(prog_status "$id")"; done
    echo "Station session: $(session_status)"
    case ":$PATH:" in *":$BIN_DIR:"*) echo "PATH: includes $BIN_DIR" ;; *) echo "PATH: $BIN_DIR is not on it; open a new terminal after setup" ;; esac
    [[ -f $STATION_CONF ]] && echo "Station profile: $STATION_CONF"
  } >"$out"
  show_file "Station status" "$out"
}

# ---------------------------------------------------------------- the system: Arch, Debian or Fedora families

OS_FAMILY="" OS_ID="" OS_NAME="" OS_VERSION=""

detect_os() {
  local id="" like="" ver="" name=""
  if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    id=$(. /etc/os-release && echo "${ID:-}")
    # shellcheck disable=SC1091
    like=$(. /etc/os-release && echo "${ID_LIKE:-}")
    # shellcheck disable=SC1091
    ver=$(. /etc/os-release && echo "${VERSION_ID:-}")
    # shellcheck disable=SC1091
    name=$(. /etc/os-release && echo "${PRETTY_NAME:-}")
  fi
  OS_ID=$id OS_VERSION=$ver OS_NAME=${name:-this Linux system}
  case " $id $like " in
    *" arch "* | *" archlinux "*) OS_FAMILY=arch ;;
    *" debian "* | *" ubuntu "* | *" raspbian "*) OS_FAMILY=debian ;;
    *" fedora "*)
      # Red Hat's own family packages ham software differently, so only Fedora and its spins.
      case $id in rhel | centos | rocky | almalinux | ol) OS_FAMILY=unknown ;; *) OS_FAMILY=fedora ;; esac ;;
    *) OS_FAMILY=unknown ;;
  esac
}

os_family_words() {
  case $OS_FAMILY in
    arch) echo "the Arch family" ;; debian) echo "the Debian family" ;; fedora) echo "the Fedora family" ;;
    *) echo "a system station setup does not know" ;;
  esac
}

# Package names for each family. Several names may come back, space separated.
sys_pkgs() {
  case "$OS_FAMILY:$1" in
    *:dialog) echo dialog ;;
    arch:pactl) echo libpulse ;;
    *:pactl) echo pulseaudio-utils ;;
    arch:python3) echo python ;;
    *:python3) echo python3 ;;
    *:curl) echo curl ;;
    *:tar) echo tar ;;
    *:git) echo git ;;
    *:arecord) echo alsa-utils ;;
    arch:build) echo base-devel pkgconf ;;
    debian:build) echo build-essential pkg-config ;;
    fedora:build) echo gcc gcc-c++ make pkgconf-pkg-config ;;
    arch:alsa-dev) echo alsa-lib ;;
    debian:alsa-dev) echo libasound2-dev ;;
    fedora:alsa-dev) echo alsa-lib-devel ;;
    arch:pulse-dev) echo libpulse ;;
    debian:pulse-dev) echo libpulse-dev ;;
    fedora:pulse-dev) echo pulseaudio-libs-devel ;;
    arch:rust) echo rust ;;
    debian:rust) echo rustc cargo ;;
    fedora:rust) echo rust cargo ;;
    arch:hamlib | fedora:hamlib) echo hamlib ;;
    debian:hamlib) echo libhamlib-utils ;;
    *:tmux) echo tmux ;;
  esac
}

# The group that owns serial ports: uucp on Arch, dialout elsewhere.
serial_group() { [[ $OS_FAMILY == arch ]] && echo uucp || echo dialout; }
in_group() { id -nG | tr ' ' '\n' | grep -qx "$1"; }

apt_has() {
  local c
  c=$(apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ {print $2}')
  [[ -n $c && $c != "(none)" ]]
}

# Install system packages with the system's own package manager, after showing
# the commands and asking once.
pkg_install() {
  (( $# )) || return 0
  case $OS_FAMILY in
    arch) run_sudo pacman -S --needed --noconfirm "$@" ;;
    fedora) run_sudo dnf install -y --skip-unavailable "$@" ;;
    debian)
      log "sudo asked: apt-get update; apt-get install -y $*"
      if ! ask_yesno "Run it now?" "This step needs sudo:\n\n  sudo apt-get update\n  sudo apt-get install -y $*\n\nRun it now?" yes; then
        note "Skipped installing: $*"
        return 1
      fi
      if [[ $DRY_RUN -eq 1 ]]; then
        printf '%sWould run:%s sudo apt-get update\n%sWould run:%s sudo apt-get install -y %s\n' "$C_MAG" "$C_OFF" "$C_MAG" "$C_OFF" "$*"
        return 0
      fi
      [[ $UI != plain ]] && clear
      sudo apt-get update -qq || note "apt-get update reported a problem; carrying on with what is known."
      local avail=() p
      for p in "$@"; do
        if apt_has "$p"; then avail+=("$p"); else note "$p is not packaged on $OS_NAME, so it is skipped."; fi
      done
      (( ${#avail[@]} )) || return 1
      sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "${avail[@]}" ;;
    *)
      fail "station setup cannot install packages on $OS_NAME. Install these by hand: $*"
      return 1 ;;
  esac
}

pkg_remove() {
  case $OS_FAMILY in
    arch) run_sudo pacman -Rns --noconfirm "$@" ;;
    debian) run_sudo apt-get remove -y "$@" ;;
    fedora) run_sudo dnf remove -y "$@" ;;
  esac
}

# ---------------------------------------------------------------- Rust, for building xara

RUST_MIN="1.85"
NEED_RUSTUP=0

ver_ge() { [[ $(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n 1) == "$2" ]]; }
rust_version() { cargo --version 2>/dev/null | awk '/^cargo / {print $2; exit}'; }
rust_ok() { have cargo && ver_ge "$(rust_version)" "$RUST_MIN"; }

# Whether the system's own Rust is new enough to install from packages.
system_rust_ok() {
  case $OS_FAMILY in
    arch | fedora) return 0 ;;
    debian)
      local c
      c=$(apt-cache policy rustc 2>/dev/null | awk '/Candidate:/ {print $2}')
      c=${c#*:}; c=${c%%[+~-]*}
      [[ -n $c && $c != "(none)" ]] && ver_ge "$c" "$RUST_MIN" ;;
    *) return 1 ;;
  esac
}

# rustup puts current Rust in the user's own home, with no sudo.
install_rustup() {
  if [[ -x $HOME/.cargo/bin/cargo ]]; then
    PATH="$HOME/.cargo/bin:$PATH"
    if rust_ok; then pass "Rust $(rust_version) from rustup is here."; return 0; fi
    run "$HOME/.cargo/bin/rustup" update stable
    return 0
  fi
  ask_yesno "Install Rust with rustup?" "xara needs Rust $RUST_MIN or newer, and $OS_NAME has an older one. Install current Rust with rustup, Rust's own installer, into your home folder? It needs no sudo, and uses about 1 GB." yes || {
    note "Without Rust $RUST_MIN, xara cannot be built."
    return 1
  }
  run curl --proto '=https' --tlsv1.2 -sSf -o "$TMP_DIR/rustup-init.sh" https://sh.rustup.rs || { fail "rustup could not be downloaded."; return 1; }
  run sh "$TMP_DIR/rustup-init.sh" -y --profile minimal --no-modify-path || { fail "rustup did not finish."; return 1; }
  PATH="$HOME/.cargo/bin:$PATH"
  [[ $DRY_RUN -eq 1 ]] || pass "Rust $(rust_version) is installed in ~/.cargo."
}

# ---------------------------------------------------------------- known clashes with radio cables

brltty_rules() {
  local f
  for f in /etc/udev/rules.d/85-brltty.rules /usr/lib/udev/rules.d/85-brltty.rules /lib/udev/rules.d/85-brltty.rules; do
    [[ -f $f ]] && { echo "$f"; return 0; }
  done
  return 1
}

# brltty claims the CH340 chip (1a86:7523) that many radio cables use.
brltty_claims_ch340() {
  local f
  f=$(brltty_rules) || return 1
  grep -v -E '^\s*#' "$f" | grep -q -i '1a86/7523'
}

ch340_plugged_in() {
  local d
  for d in /sys/bus/usb/devices/*; do
    [[ -r $d/idVendor && -r $d/idProduct ]] || continue
    [[ $(cat "$d/idVendor") == 1a86 && $(cat "$d/idProduct") == 7523 ]] && return 0
  done
  return 1
}

brltty_fix() {
  brltty_claims_ch340 || return 0
  local f tmp="$TMP_DIR/85-brltty.rules"
  f=$(brltty_rules)
  ask_yesno "Stop brltty taking CH340 radio cables?" "brltty, the Braille display service, claims USB serial adapters with the CH340 chip, which many radio cables use, so the radio's port disappears.

The fix stops brltty claiming only that one chip. brltty keeps running, and Braille displays keep working, unless a display itself uses a CH340 adapter.

It copies brltty's rule file to /etc/udev/rules.d with that one line turned into a comment. Make that change?" "$(ch340_plugged_in && echo yes || echo no)" || return 0
  sed -E 's|^([^#].*1a86/7523.*)$|# Turned off by station-setup.sh: CH340 radio cables are not Braille displays.\n# \1|' "$f" >"$tmp"
  run_sudo install -m 644 "$tmp" /etc/udev/rules.d/85-brltty.rules || return 0
  run_sudo udevadm control --reload-rules || true
  pass "brltty now leaves CH340 radio cables alone. Unplug the radio's cable and plug it back in."
}

# ModemManager probes new serial ports, which can confuse radios and TNCs.
modemmanager_check() {
  systemctl is-active --quiet ModemManager 2>/dev/null || return 0
  ask_yesno "Stop ModemManager?" "ModemManager is running. It probes new serial ports for a mobile modem, which can confuse radio cables, TNCs and rig control for half a minute after they are plugged in.

If this computer uses a mobile broadband modem, keep it. Otherwise, stopping it helps. Stop it and keep it off?" no || return 0
  run_sudo systemctl disable --now ModemManager && pass "ModemManager is stopped and stays off."
}

raspberry_pi() { grep -q -s -i "raspberry pi" /proc/device-tree/model; }

# ---------------------------------------------------------------- the small tools the setup itself uses

# dialog for menus, pactl for sound cards and python3 for settings files,
# installed first so the questions look and work right.
bootstrap_tools() {
  [[ $OS_FAMILY == unknown ]] && return 0
  local need=()
  have dialog || need+=("$(sys_pkgs dialog)")
  have python3 || need+=("$(sys_pkgs python3)")
  if ! have pactl && { have pipewire || have pulseaudio; }; then need+=("$(sys_pkgs pactl)"); fi
  (( ${#need[@]} )) || return 0
  show_msg "First, a few small tools" "First, a few small tools station setup itself uses: ${need[*]}. They make the menus and the sound card question work."
  # shellcheck disable=SC2068
  pkg_install ${need[@]} || note "Carrying on without them."
  [[ $PLAIN -eq 0 ]] && pick_ui
  return 0
}

# ---------------------------------------------------------------- a report for helpers

report_save() {
  local out log_tail
  out="$HOME/station-setup-report-$(date +%Y%m%d-%H%M%S).txt"
  {
    echo "Station setup $VERSION report, $(date '+%A, %B %-d, %Y, %H:%M')"
    echo "System: $OS_NAME, ID $OS_ID${OS_VERSION:+ version $OS_VERSION}, $(os_family_words), $(uname -m), kernel $(uname -r)"
    raspberry_pi && echo "Hardware: $(tr -d '\0' </proc/device-tree/model)"
    echo "Sound server: $(pactl info 2>/dev/null | awk -F': ' '/Server Name/ {print $2}' || true)"
    echo "Rust: $(rust_version || true)"
    echo "Serial group $(serial_group): $(in_group "$(serial_group)" && echo member || echo "not a member")"
    brltty_claims_ch340 && echo "brltty: claims CH340 cables"
    systemctl is-active --quiet ModemManager 2>/dev/null && echo "ModemManager: running"
    echo
    echo "xara: $(xara_status)"
    echo "Pat: $(pat_status)"
    echo "Rig control: $(rig_status)"
    echo "Clock: $(clock_status)"
    local id
    for id in "${PROGRAMS[@]}"; do echo "$(prog_short "$id"): $(prog_status "$id")"; done
    echo "Station session: $(session_status); $(tmux -V 2>/dev/null || echo "no tmux")"
    echo
    echo "The last 60 lines of the newest log:"
    # The run before this one, where a problem most likely happened.
    log_tail=$(find "$LOG_DIR" -maxdepth 1 -name 'setup-*.log' -printf '%T@ %p\n' 2>/dev/null | sort -rn | sed -n 2p | cut -d' ' -f2-)
    [[ -n $log_tail ]] && tail -n 60 "$log_tail"
  } >"$out" 2>/dev/null
  # Call signs and grid squares are personal, so the report leaves them out.
  local c
  for c in "$P_CALL" "$A_CALL" "$P_GRID" "$A_GRID"; do
    [[ -n $c ]] && sed -i "s|$c|(removed)|g" "$out"
  done
  show_msg "Report saved" "The report is in $out.

Your call sign and grid square are replaced with (removed). Read it over, then attach it to a problem report."
}

# ---------------------------------------------------------------- shared questions and the system check


# The call sign, used by xara on the air and by Pat for Winlink.
q_call() {
  local reply
  [[ -z $A_CALL ]] && A_CALL=$(xara_value call)
  while true; do
    reply=$(ask_input "Call sign" "Your call sign. xara sends it on the air, and your Winlink address is this call sign at winlink.org." "$A_CALL") || return 1
    reply=${reply^^}
    reply=${reply//[[:space:]]/}
    if valid_call "$reply"; then A_CALL=$reply; return 0; fi
    show_msg "Call sign" "\"$reply\" does not look like a call sign. Try again."
  done
}

# Add a tool's packages, by this system's names, to the list to install.
add_pkgs() {
  local p=()
  read -r -a p <<<"$(sys_pkgs "$1")"
  MISSING_PKGS+=("${p[@]}")
}

# check_system [xara 1|0] [pat 1|0]: what is here, and which packages are missing.
check_system() {
  local want_x=${1:-1} want_p=${2:-1}
  local out="$TMP_DIR/check.txt" ok=1 mem_kb disk_kb cores t group
  : >"$out"
  MISSING_PKGS=()
  NEED_RUSTUP=0
  {
    if [[ $OS_FAMILY == unknown ]]; then
      echo "Fail: $OS_NAME is not a system station setup supports yet. It supports the Arch, Debian and Fedora families: Arch, CachyOS, Manjaro, Debian, Ubuntu, Mint, Raspberry Pi OS and Fedora."
      ok=0
    else
      echo "Pass: $OS_NAME, in $(os_family_words)."
    fi
    if have sudo; then echo "Pass: sudo is here."
    else echo "Fail: sudo is missing. Install it as root, and add yourself to the sudo group (wheel on Arch and Fedora)."; ok=0; fi
    raspberry_pi && echo "Note: $(tr -d '\0' </proc/device-tree/model). The xara build takes a long time here; 2 GB of memory or more helps."
    if have curl; then
      if curl -s -m 8 -o /dev/null https://github.com; then echo "Pass: the internet is reachable."
      else echo "Fail: the internet is not reachable. The setup needs it to download programs."; ok=0; fi
    fi
    cores=$(nproc 2>/dev/null || echo 1)
    mem_kb=$(awk '/MemAvailable/ {print $2}' /proc/meminfo 2>/dev/null || echo 0)
    disk_kb=$(df -Pk "$HOME" | awk 'NR==2 {print $4}')
    echo "Note: $cores CPU cores, $(( mem_kb / 1024 )) MB of memory free, $(( disk_kb / 1024 / 1024 )) GB of disk free."
    if [[ $want_x -eq 1 ]]; then
      (( mem_kb < 1500000 )) && echo "Note: under 1.5 GB free. The xara build may be slow; close other programs."
      (( disk_kb < 3000000 )) && { echo "Fail: under 3 GB of disk free. The xara build needs about 2 GB."; ok=0; }
      for t in git cc pkg-config make; do
        if have "$t"; then echo "Pass: $t is installed."; else echo "Missing: $t."; fi
      done
      have git || add_pkgs git
      { have cc && have make && have pkg-config; } || add_pkgs build
      if have pkg-config && pkg-config --exists alsa; then echo "Pass: ALSA headers."
      else echo "Missing: ALSA headers."; add_pkgs alsa-dev; fi
      if have pkg-config && pkg-config --exists libpulse; then echo "Pass: PulseAudio headers."
      else echo "Missing: PulseAudio headers."; add_pkgs pulse-dev; fi
      if rust_ok; then echo "Pass: Rust $(rust_version)."
      elif system_rust_ok; then echo "Missing: Rust $RUST_MIN or newer."; add_pkgs rust
      else echo "Note: $OS_NAME's own Rust is older than $RUST_MIN, so setup offers rustup."; NEED_RUSTUP=1; fi
      have arecord || add_pkgs arecord
      if have pactl && pactl info >/dev/null 2>&1; then
        echo "Pass: sound server: $(pactl info 2>/dev/null | awk -F': ' '/Server Name/ {print $2}')."
      else
        echo "Note: no PipeWire or PulseAudio found. ALSA sound cards still work."
      fi
      group=$(serial_group)
      if in_group "$group"; then echo "Pass: you are in the $group group, for serial ports."
      else echo "Note: you are not in the $group group. Serial ports need it; setup offers it when needed."; fi
      brltty_claims_ch340 && echo "Note: brltty claims CH340 USB serial adapters, which many radio cables use. Setup offers a narrow fix."
      systemctl is-active --quiet ModemManager 2>/dev/null && echo "Note: ModemManager is running; it can disturb radio cables. Setup offers to stop it."
    fi
    if [[ $want_p -eq 1 ]]; then
      for t in python3 curl tar; do
        if have "$t"; then echo "Pass: $t is installed."; else echo "Missing: $t."; add_pkgs "$t"; fi
      done
    fi
    have dialog || add_pkgs dialog
    if (( ${#MISSING_PKGS[@]} )); then
      mapfile -t MISSING_PKGS < <(printf '%s\n' "${MISSING_PKGS[@]}" | awk 'NF && !seen[$0]++')
      echo "To install: ${MISSING_PKGS[*]}"
    fi
  } >>"$out"
  log "$(cat "$out")"
  show_file "System check" "$out"
  [[ $ok -eq 1 ]]
}

# One call sign for the station: after changing it in one part, offer it to the other.
sync_call_to_pat() {
  [[ -f $PAT_CONF ]] || return 0
  local cur
  cur=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1])).get("mycall", ""))' "$PAT_CONF" 2>/dev/null || true)
  [[ -n $cur && $cur != "$A_CALL" ]] || return 0
  ask_yesno "Use $A_CALL in Pat too?" "Pat still uses $cur. Change Pat's call sign to $A_CALL too? Your Winlink account must be for $A_CALL." yes || return 0
  if [[ $DRY_RUN -eq 1 ]]; then say "Would set Pat's call sign to $A_CALL."; return 0; fi
  python3 -I - "$PAT_CONF" "$A_CALL" <<'PY'
import json, os, sys
p, call = sys.argv[1], sys.argv[2]
c = json.load(open(p))
c["mycall"] = call
tmp = p + ".tmp"
fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
with os.fdopen(fd, "w") as f:
    json.dump(c, f, indent=2); f.write("\n")
os.replace(tmp, p)
PY
  pass "Pat now uses $A_CALL."
}

sync_call_to_xara() {
  [[ -f $XARA_CONF ]] || return 0
  local cur
  cur=$(xara_value call); cur=${cur^^}
  [[ -n $cur && $cur != "$A_CALL" ]] || return 0
  ask_yesno "Use $A_CALL in xara too?" "xara still sends $cur on the air. Change xara's call sign to $A_CALL too?" yes || return 0
  if [[ $DRY_RUN -eq 1 ]]; then say "Would set xara's call sign to $A_CALL."; return 0; fi
  sed -i "s|^call = .*|call = $A_CALL|" "$XARA_CONF"
  pass "xara now uses $A_CALL."
  if [[ -x $BIN_DIR/xara ]]; then run systemctl --user restart xara || true; fi
}

# install_tools XARA PAT: install the missing packages, after showing the check.
install_tools() {
  check_system "$@" || { ask_yesno "Carry on anyway?" "The system check found a problem. Carry on anyway?" no || return 1; }
  if (( ${#MISSING_PKGS[@]} )); then
    pkg_install "${MISSING_PKGS[@]}" || return 1
  else
    pass "Everything needed is already installed."
  fi
  if [[ ${1:-1} -eq 1 ]] && ! rust_ok; then
    if [[ $NEED_RUSTUP -eq 0 ]] && have rustup; then
      run rustup default stable
    else
      install_rustup || return 1
    fi
  fi
  brltty_fix
  modemmanager_check
  # The menus may look better now that dialog is here.
  [[ $PLAIN -eq 0 ]] && pick_ui
  return 0
}

# ---------------------------------------------------------------- xara, the modem

RADIO_RE='radio|tm-?d[0-9]|th-?d[0-9]|ic-?[0-9]|icom|kenwood|yaesu|ft-?[0-9]|ftdx|digirig|signalink|aioc|allinone|all-in-one|usb audio codec|pcm29|cm1(08|19)|c-media|pnp sound|trusdx|xiegu|elecraft|lab599|rigblaster|tigertronics|masters comm|west mountain'
CARD_KEY=() CARD_DESC=() CARD_CAP=() CARD_PLAY=() CARD_RANK=()
SOUND_BACKEND=""

# Offer to put ~/.local/bin on the PATH, in the user's own shell's startup file.
ensure_path() {
  case ":$PATH:" in *":$BIN_DIR:"*) return 0 ;; esac
  local sh rc line
  sh=$(basename "${SHELL:-bash}")
  case $sh in
    fish) rc="$CFG_HOME/fish/config.fish"; line="fish_add_path $BIN_DIR" ;;
    zsh) rc="$HOME/.zshrc"; line="export PATH=\"$BIN_DIR:\$PATH\"" ;;
    *) rc="$HOME/.bashrc"; line="export PATH=\"$BIN_DIR:\$PATH\"" ;;
  esac
  if [[ -f $rc ]] && grep -qF "$BIN_DIR" "$rc"; then
    note "$BIN_DIR is already in $rc. Open a new terminal to use it."
    return 0
  fi
  if ask_yesno "Add $BIN_DIR to your PATH?" "Programs installed for your user are in $BIN_DIR, which is not on your PATH yet. Add it to $rc, so you can run them by name?" yes; then
    if [[ $DRY_RUN -eq 1 ]]; then
      say "Would add to $rc: $line"
    else
      mkdir -p "$(dirname "$rc")"
      printf '\n# Added by %s\n%s\n' "$APP_NAME" "$line" >>"$rc"
      pass "Added $BIN_DIR to $rc. Open a new terminal for it to take effect."
    fi
  else
    note "To run them by name later, add $BIN_DIR to your PATH."
  fi
}

sound_backend() {
  if [[ ${XARA_SOUND:-} != alsa ]] && have pactl && pactl info >/dev/null 2>&1; then echo pulse
  elif [[ -r /proc/asound/cards ]] && grep -q -E '^ *[0-9]+ \[' /proc/asound/cards; then echo alsa
  else echo none; fi
}

rank_card() {
  local text=${1,,} bus=$2
  if [[ $text =~ $RADIO_RE ]]; then echo 0
  elif [[ $bus == usb ]]; then echo 1
  else echo 2; fi
}

list_cards() {
  CARD_KEY=() CARD_DESC=() CARD_CAP=() CARD_PLAY=() CARD_RANK=()
  SOUND_BACKEND=$(sound_backend)
  local name desc bus key cap play n id
  case $SOUND_BACKEND in
    pulse)
      local sources sinks
      sources=$(pactl list short sources 2>/dev/null | cut -f2 | grep -v '\.monitor$' || true)
      sinks=$(pactl list short sinks 2>/dev/null | cut -f2 || true)
      while IFS=$'\t' read -r name desc bus; do
        [[ -n $name ]] || continue
        key=${name#alsa_card.}
        cap=$(grep -m1 -F "alsa_input.$key." <<<"$sources" || true)
        play=$(grep -m1 -F "alsa_output.$key." <<<"$sinks" || true)
        [[ -n $cap || -n $play ]] || continue
        CARD_KEY+=("$name"); CARD_DESC+=("${desc:-$key}"); CARD_CAP+=("$cap"); CARD_PLAY+=("$play")
        CARD_RANK+=("$(rank_card "$desc $key" "$bus")")
      done < <(pactl list cards 2>/dev/null | awk '
        /^Card #/ { if (n != "") print n "\t" d "\t" b; n = d = b = "" }
        /^[ \t]*Name: / && n == "" { s = $0; sub(/^[ \t]*Name: /, "", s); n = s }
        /^[ \t]*device\.description = / { s = $0; sub(/^[ \t]*device\.description = "/, "", s); sub(/"$/, "", s); d = s }
        /^[ \t]*device\.bus = / { s = $0; sub(/^[ \t]*device\.bus = "/, "", s); sub(/"$/, "", s); b = s }
        END { if (n != "") print n "\t" d "\t" b }') ;;
    alsa)
      while read -r n id desc; do
        bus=other; [[ $desc == USB-Audio* ]] && bus=usb
        desc=${desc#* - }
        cap="" play=""
        [[ -e /proc/asound/card$n/pcm0c ]] && cap="plughw:CARD=$id,DEV=0"
        [[ -e /proc/asound/card$n/pcm0p ]] && play="plughw:CARD=$id,DEV=0"
        CARD_KEY+=("$id"); CARD_DESC+=("$desc"); CARD_CAP+=("$cap"); CARD_PLAY+=("$play")
        CARD_RANK+=("$(rank_card "$desc $id" "$bus")")
      done < <(sed -n -E 's/^ *([0-9]+) \[([^] ]+) *\]: (.*)$/\1 \2 \3/p' /proc/asound/cards) ;;
  esac
}

card_note() {
  case $1 in
    0) echo "looks like a radio or radio interface" ;;
    1) echo "USB sound card" ;;
    *) echo "built in, probably not the radio" ;;
  esac
}

# In plain mode a message does not wait, so wait for Enter before going on.
wait_enter() {
  [[ $UI == plain ]] || return 0
  read -r -p "Press Enter when you have done that. " _ || true
}

# Wait for a sound card that was not there before. Prints its key.
find_new_card() {
  local before=() k i
  list_cards; before=("${CARD_KEY[@]}")
  # This runs inside $( ), so its messages go to the terminal, not the result.
  show_msg "Find the radio" "Plug the radio's USB cable back in now, wait a few seconds, then choose OK." >&2
  wait_enter
  for (( i = 0; i < 15; i++ )); do
    list_cards
    for k in "${CARD_KEY[@]}"; do
      [[ " ${before[*]} " == *" $k "* ]] || { printf '%s' "$k"; return 0; }
    done
    sleep 1
  done
  return 1
}

# Listen to the capture device for 3 seconds and say how loud it was.
listen_check() {
  local peak="" raw="$TMP_DIR/listen.raw"
  if [[ $A_AUDIO == alsa ]]; then
    have arecord || { note "arecord is not installed (alsa-utils), so the listen check is skipped."; return 0; }
    timeout 5 arecord -q -D "$A_CAPTURE" -d 3 -f S16_LE -c 1 -r 16000 -t raw "$raw" 2>/dev/null || true
  else
    have parec || { note "parec is not installed, so the listen check is skipped."; return 0; }
    timeout 3 parec --raw --format=s16le --channels=1 --rate=16000 -d "$A_CAPTURE" >"$raw" 2>/dev/null || true
  fi
  if [[ ! -s $raw ]]; then
    show_msg "Listen check" "No sound could be read from that card. It may be busy in another program; that is fine if xara is the one using it."
    return 0
  fi
  # The level 99.5 percent of samples stay under, skipping the first fifth of a
  # second, so one click at the start is not mistaken for clipping.
  peak=$(od -An -t d2 -v "$raw" | awk '
    {for (i = 1; i <= NF; i++) {if (++k <= 3200) continue; v = $i < 0 ? -$i : $i; h[int(v * 100 / 32768)]++; n++}}
    END {if (!n) {print 0; exit}; c = 0; for (b = 0; b <= 100; b++) {c += h[b]; if (c >= n * 0.995) {print b; exit}}; print 100}')
  if (( peak == 0 )); then
    show_msg "Listen check" "Silent: nothing came in.

Is the radio on, with its squelch open or a busy frequency tuned? Some radios also need their data or USB audio output turned up in a menu."
  elif (( peak < 3 )); then
    show_msg "Listen check" "Very quiet: the sound peaks around $peak percent. Turn up the radio's data or USB audio output, or the capture level in your sound settings."
  elif (( peak > 95 )); then
    show_msg "Listen check" "Too loud: the sound peaks around $peak percent and is clipping. Turn the radio's output, or the capture level, down a little."
  else
    show_msg "Listen check" "Pass: sound is coming in from the radio, peaking around $peak percent."
  fi
  log "listen check: peak $peak percent"
}

ask_sound() {
  local items=() order=() i r pick k
  while true; do
    list_cards
    items=() order=()
    for r in 0 1 2; do
      for i in "${!CARD_KEY[@]}"; do
        [[ ${CARD_RANK[i]} == "$r" ]] && order+=("$i")
      done
    done
    for i in "${order[@]}"; do items+=("c$i" "${CARD_DESC[i]}: $(card_note "${CARD_RANK[i]}")"); done
    items+=(find "Not sure? Find it by unplugging the radio's cable")
    items+=(manual "Type the device names myself")
    local text="Which sound card is your radio connected to? Radio interfaces are listed first."
    (( ${#order[@]} == 0 )) && text="No sound cards were found. Is the radio's USB cable plugged in?"
    pick=$(ask_menu "Sound card" "$text" "${items[@]}") || return 1
    case $pick in
      c*) i=${pick#c} ;;
      find)
        show_msg "Find the radio" "Unplug the radio's USB cable now, wait a few seconds, then choose OK."
        wait_enter
        k=$(find_new_card) || { show_msg "Find the radio" "No new sound card appeared. Check the cable, then try again."; continue; }
        list_cards
        for i in "${!CARD_KEY[@]}"; do [[ ${CARD_KEY[i]} == "$k" ]] && break; done
        show_msg "Found it" "Found: ${CARD_DESC[i]}." ;;
      manual)
        A_AUDIO=""
        [[ $(sound_backend) == alsa ]] && A_AUDIO=alsa
        local c="" pl=""
        while [[ -z $c ]]; do
          c=$(ask_input "Capture" "The capture device: where xara hears the radio. PipeWire names look like alsa_input.usb-...; ALSA names like plughw:CARD=Device,DEV=0." "$A_CAPTURE") || return 1
          c=${c//[[:space:]]/}
          [[ -n $c ]] || show_msg "Capture" "xara needs a capture device. Type its name, or go back and choose Find it."
        done
        while [[ -z $pl ]]; do
          pl=$(ask_input "Playback" "The playback device: where xara talks to the radio. PipeWire names look like alsa_output.usb-...; ALSA names like plughw:CARD=Device,DEV=0." "${A_PLAYBACK:-$c}") || return 1
          pl=${pl//[[:space:]]/}
          [[ -n $pl ]] || show_msg "Playback" "xara needs a playback device. Type its name."
        done
        A_CAPTURE=$c A_PLAYBACK=$pl A_CARD_DESC=""
        if [[ $A_CAPTURE == plughw:* || $A_CAPTURE == hw:* ]]; then A_AUDIO=alsa; fi
        return 0 ;;
    esac
    if [[ -z ${CARD_CAP[i]} || -z ${CARD_PLAY[i]} ]]; then
      show_msg "Sound card" "${CARD_DESC[i]} has no $([[ -z ${CARD_CAP[i]} ]] && echo input || echo output). A radio needs both. Choose another card, or type the names yourself."
      continue
    fi
    A_CAPTURE=${CARD_CAP[i]} A_PLAYBACK=${CARD_PLAY[i]} A_CARD_DESC=${CARD_DESC[i]}
    A_AUDIO=""; [[ $SOUND_BACKEND == alsa ]] && A_AUDIO=alsa
    break
  done
  if ask_yesno "Check that sound comes in from the radio?" "Listen to ${A_CARD_DESC:-the radio} for 3 seconds, to check sound comes in?

Turn the radio on first, and open its squelch or tune to a busy frequency. Nothing is transmitted." yes; then
    listen_check
  fi
  return 0
}

# The serial ports and HID devices, with readable names.
hid_name() { awk -F= '/^HID_NAME=/ {print $2; exit}' "/sys/class/hidraw/$(basename "$1")/device/uevent" 2>/dev/null; }

ask_keying() {
  local reply d devs=() suggest="" text
  local card=${A_CARD_DESC,,}
  [[ $card =~ aioc|allinone|all-in-one|cm1(08|19)|c-media|pnp\ sound ]] && suggest=cm108
  text="How should xara key the radio's transmitter?

Not sure? An AIOC or other CM108-based cable: CM108. A radio with its own USB port and CAT, such as an IC-7300 or FT-991A: rigctld, or RTS on the radio's USB serial port. A Digirig: RTS on its serial port. VOX works with anything, but is the least reliable."
  devs=()
  [[ $suggest == cm108 ]] && devs+=(cm108 "CM108 or AIOC sound card GPIO (suggested for this card)")
  if [[ -n $P_RIG_MODEL ]]; then devs+=(rigctld "Rig control, through rigctld (suggested: it is set up)")
  else devs+=(rigctld "hamlib rigctld over the network (CAT)"); fi
  devs+=(rts "Serial port, RTS line")
  devs+=(dtr "Serial port, DTR line")
  [[ $suggest == cm108 ]] || devs+=(cm108 "CM108 or AIOC sound card GPIO")
  devs+=(vox "VOX on the radio (least reliable)")
  reply=$(ask_menu "Keying" "$text" "${devs[@]}") || return 1
  case $reply in
    rigctld)
      d=$(ask_input "rigctld" "rigctld's host and port." "localhost:${P_RIG_PORT:-4532}") || return 1
      A_PTT="rigctld:$d" ;;
    rts | dtr)
      devs=()
      for d in /dev/serial/by-id/*; do [[ -e $d ]] && devs+=("$d" "$(basename "$d")"); done
      devs+=(other "Type it in myself")
      d=$(ask_menu "Serial port" "Which serial port keys the radio? The names come from the USB devices." "${devs[@]}") || return 1
      [[ $d == other ]] && { d=$(ask_input "Serial port" "The serial device, such as /dev/ttyUSB0." "") || return 1; }
      A_PTT="$reply:$d" ;;
    cm108)
      devs=()
      for d in /dev/hidraw*; do [[ -e $d ]] && devs+=("$d" "$(hid_name "$d"): $d"); done
      devs+=(other "Type it in myself")
      d=$(ask_menu "CM108" "Which device keys the radio? Pick the one named like your cable. The numbers can change between boots." "${devs[@]}") || return 1
      [[ $d == other ]] && { d=$(ask_input "CM108" "The hidraw device, such as /dev/hidraw0." "") || return 1; }
      A_PTT="cm108:$d" ;;
    vox) A_PTT="vox" ;;
  esac

  while true; do
    reply=$(ask_input "Drive" "Transmit drive in dB, 0 or less. Start low; -10 is a safe start." "$A_DRIVE") || return 1
    [[ $reply =~ ^-?[0-9]+(\.[0-9]+)?$ ]] && awk -v v="$reply" 'BEGIN {exit !(v <= 0)}' && { A_DRIVE=$reply; break; }
    show_msg "Drive" "Use a number of 0 or less, such as -10."
  done
}

valid_call() { [[ $1 =~ ^[A-Z0-9/]{3,12}$ && $1 =~ [0-9] && $1 =~ [A-Z] ]]; }

q_registered() {
  local def=no
  [[ $A_REGISTERED == yes ]] && def=yes
  if ask_yesno "Run xara as a registered VARA user?" \
"Registered or not?

Registered speeds are much faster: on FM Wide, up to about 25,000 bits per second instead of about 1,200.

xara does not check a licence key. Choosing registered tells every station and gateway you connect to that you hold a VARA licence for this call sign.

Choose Yes only if you have bought a VARA licence. Not sure? Choose No. You can change it later by running this script again.

Run as a registered user?" "$def"; then
    A_REGISTERED=yes
  else
    A_REGISTERED=no
  fi
}

q_mode() {
  local reply
  reply=$(ask_menu "Mode" "HF or FM, and how wide? Now: $(mode_words)." \
    fm-wide "FM Wide: VHF or UHF, needs a 9600 data port" \
    fm-narrow "FM Narrow: VHF or UHF, any FM radio" \
    hf-2300 "HF 2300 Hz: the usual HF setting" \
    hf-500 "HF 500 Hz: narrow, for crowded bands" \
    hf-2750 "HF 2750 Hz: wide HF") || return 1
  case $reply in
    fm-wide) A_MODE_KEY=fm A_MODE_VAL=wide ;;
    fm-narrow) A_MODE_KEY=fm A_MODE_VAL=narrow ;;
    hf-*) A_MODE_KEY=hf A_MODE_VAL=${reply#hf-} ;;
  esac
}

xara_q_web() {
  local def=no
  [[ -n $A_UI_PORT ]] && def=yes
  if ask_yesno "Turn on xara's web page, on this computer only?" \
"xara has a web page for its settings and status. Turn it on, on this computer only, at port 8080?" "$def"; then
    A_UI_PORT=8080
  else
    A_UI_PORT=""
  fi
}

xara_ask_questions() {
  q_call || return 1
  q_registered
  q_mode || return 1
  # xara needs a keying method before it will use a real sound card.
  ask_sound || return 1
  ask_keying || return 1
  xara_q_web
}

# Settings in words, for the menu.
mode_words() {
  case "$A_MODE_KEY $A_MODE_VAL" in
    "fm wide") echo "FM Wide" ;;
    "fm narrow") echo "FM Narrow" ;;
    hf\ *) echo "HF $A_MODE_VAL Hz" ;;
    *) echo "not set" ;;
  esac
}

ptt_words() {
  case $A_PTT in
    rigctld:*) echo "rigctld at ${A_PTT#rigctld:}" ;;
    rts:*) echo "serial RTS on $(basename "${A_PTT#rts:}")" ;;
    dtr:*) echo "serial DTR on $(basename "${A_PTT#dtr:}")" ;;
    cm108:*) echo "CM108 on ${A_PTT#cm108:}" ;;
    vox) echo "VOX" ;;
    *) echo "not set" ;;
  esac
}

xara_write_conf() {
  local out="$TMP_DIR/xara.conf"
  {
    echo "# xara settings, written by station-setup.sh $VERSION on $(date +%Y-%m-%d)."
    echo "# Run the script again to change them, or edit this file and restart:"
    echo "#   systemctl --user restart xara"
    echo
    echo "call = $A_CALL"
    echo "$A_MODE_KEY = $A_MODE_VAL"
    echo
    [[ -n $A_CARD_DESC ]] && echo "# The radio's sound card: $A_CARD_DESC"
    [[ $A_AUDIO == alsa ]] && echo "audio = alsa"
    echo "capture = $A_CAPTURE"
    echo "playback = $A_PLAYBACK"
    echo
    echo "radio = on"
    echo "ptt = $A_PTT"
    echo "drive-db = $A_DRIVE"
    echo
    echo "# Registered VARA speeds. Yes only with a VARA licence for this call sign:"
    echo "# it tells other stations and gateways that you hold one."
    echo "registered = $A_REGISTERED"
    if [[ -n $A_UI_PORT ]]; then
      echo
      echo "ui-port = $A_UI_PORT"
      echo "ui-addr = 127.0.0.1"
    fi
  } >"$out"

  # The first line holds the date written, so it is left out of the comparison.
  if [[ -f $XARA_CONF ]] && cmp -s <(tail -n +2 "$out") <(tail -n +2 "$XARA_CONF"); then
    note "No change to the settings."
    return 0
  fi
  show_file "Your settings" "$out"
  ask_yesno "Save these settings?" "Save these settings to $XARA_CONF?" yes || { note "Settings not saved."; return 1; }

  if [[ $DRY_RUN -eq 1 ]]; then
    say "Would save the settings to $XARA_CONF."
    return 0
  fi
  mkdir -p "$CONF_DIR"
  if [[ -f $XARA_CONF ]]; then
    cp -p -- "$XARA_CONF" "$XARA_CONF.bak-$(date +%Y%m%d-%H%M%S)"
    note "The old settings were kept as a .bak file beside it."
  fi
  install -m 600 "$out" "$XARA_CONF"
  pass "Settings saved to $XARA_CONF."
}

# Read the saved settings back, so the questions offer them as defaults.
xara_load_conf() {
  [[ -f $XARA_CONF ]] || return 0
  local k v
  A_REGISTERED=no A_PTT="" A_UI_PORT="" A_AUDIO="" A_DRIVE="-10"
  A_CARD_DESC=$(sed -n "s/^# The radio's sound card: //p" "$XARA_CONF" | head -n 1)
  while IFS='=' read -r k v; do
    k=${k//[[:space:]]/}; v=${v#"${v%%[![:space:]]*}"}; v=${v%"${v##*[![:space:]]}"}
    case $k in
      call) A_CALL=$v ;; registered) A_REGISTERED=$v ;;
      fm | hf) A_MODE_KEY=$k A_MODE_VAL=$v ;;
      capture) A_CAPTURE=$v ;; playback) A_PLAYBACK=$v ;;
      ptt) A_PTT=$v ;; drive-db) A_DRIVE=$v ;; ui-port) A_UI_PORT=$v ;; audio) A_AUDIO=$v ;;
    esac
  done < <(grep -v -E '^\s*(#|$)' "$XARA_CONF")
}

get_source() {
  if [[ -d $SRC_DIR/.git ]]; then
    say "Updating the source in $SRC_DIR."
    run git -C "$SRC_DIR" pull --ff-only
  else
    say "Downloading NR5P's xara into $SRC_DIR."
    run mkdir -p "$(dirname "$SRC_DIR")"
    run git clone "$REPO_URL" "$SRC_DIR"
  fi
  [[ $DRY_RUN -eq 1 ]] || say "Source: $(git -C "$SRC_DIR" log -1 --format='%h, %ad, %s' --date=short)"
}

build_xara() {
  local jobs cores reply total pid rc=0 done_n pct
  cores=$(nproc 2>/dev/null || echo 2)
  reply=$(ask_menu "Build" "How hard should the build work your CPU? This takes a few minutes." \
    full "Full speed: all $cores cores" \
    gentle "Gentle: half the cores, so the computer stays usable") || return 1
  jobs=$cores
  [[ $reply == gentle ]] && jobs=$(( cores > 1 ? cores / 2 : 1 ))

  if [[ $DRY_RUN -eq 1 ]]; then
    run cargo build --release --locked -p xara -j "$jobs"
    return 0
  fi

  # The progress bar counts crates compiled against the crates in Cargo.lock.
  total=$(grep -c '^\[\[package\]\]' "$SRC_DIR/Cargo.lock" 2>/dev/null || echo 200)
  local blog
  blog="$LOG_DIR/build-$(date +%Y%m%d-%H%M%S).log"
  log "build: cargo build --release --locked -p xara -j $jobs, log $blog"
  ( cd "$SRC_DIR" && exec cargo build --release --locked -p xara -j "$jobs" ) >"$blog" 2>&1 &
  pid=$!
  {
    while kill -0 "$pid" 2>/dev/null; do
      done_n=$(grep -c -E '^\s+(Compiling|Fresh) ' "$blog" || true)
      pct=$(( done_n * 100 / total )); (( pct > 99 )) && pct=99
      echo "$pct"
      sleep 1
    done
    echo 100
  } | gauge "Building xara" "Compiling xara with $jobs jobs. The full log is in $blog"
  wait "$pid" || rc=$?
  if (( rc != 0 )); then
    tail -n 40 "$blog" >"$TMP_DIR/build-tail.txt"
    show_file "Build failed" "$TMP_DIR/build-tail.txt"
    fail "The build failed. Full log: $blog"
    return 1
  fi
  pass "xara is built."
}

xara_install_files() {
  local rel="$SRC_DIR/target/release"
  run install -Dm755 "$rel/xara" "$BIN_DIR/xara"
  run install -Dm755 "$rel/xara-monitor" "$BIN_DIR/xara-monitor"
  run install -Dm644 "$SRC_DIR/dist/man/xara.1" "$MAN_DIR/xara.1"
  run install -Dm644 "$SRC_DIR/dist/man/xara-monitor.1" "$MAN_DIR/xara-monitor.1"
  if [[ $DRY_RUN -eq 1 ]]; then
    say "Would write the user service to $UNIT_DIR/xara.service."
  else
    mkdir -p "$UNIT_DIR"
    sed "s#/usr/bin/xara#$BIN_DIR/xara#" "$SRC_DIR/dist/systemd/xara.service" >"$UNIT_DIR/xara.service"
    pass "Installed xara and xara-monitor in $BIN_DIR, and the user service."
  fi
  ensure_path
  [[ -x /usr/bin/xara ]] && note "A system-wide xara is also installed in /usr/bin. The user service uses the one in $BIN_DIR."
  return 0
}

xara_check_conf() {
  [[ $DRY_RUN -eq 1 ]] && return 0
  [[ -x $BIN_DIR/xara ]] || return 0
  local out
  out=$("$BIN_DIR/xara" --config "$XARA_CONF" --list-devices 2>&1 || true)
  if grep -q -E 'line [0-9]+:' <<<"$out"; then
    fail "xara does not accept the settings: $(grep -m1 -E 'line [0-9]+:' <<<"$out")"
    return 1
  fi
  pass "xara accepts the settings."
}

xara_permissions() {
  case $A_PTT in
    rts:* | dtr:*)
      if ! in_group "$(serial_group)"; then
        note "Serial PTT needs the $(serial_group) group, which owns serial ports on $OS_NAME."
        run_sudo usermod -aG "$(serial_group)" "$USER" && note "Log out and back in for the group to take effect."
      fi ;;
    cm108:*)
      note "CM108 PTT: logged-in users get the device through its uaccess rule, once the rule is installed."
      run_sudo install -Dm644 "$SRC_DIR/dist/udev/60-xara-ptt.rules" /etc/udev/rules.d/60-xara-ptt.rules &&
        run_sudo udevadm control --reload &&
        run_sudo udevadm trigger --subsystem-match=hidraw ;;
  esac
  return 0
}

# Whether this session has systemd user services. Containers and WSL often do not.
USER_SERVICES=""
user_services_ok() {
  if [[ -z $USER_SERVICES ]]; then
    if systemctl --user show-environment >/dev/null 2>&1; then USER_SERVICES=yes; else USER_SERVICES=no; fi
  fi
  [[ $USER_SERVICES == yes || $DRY_RUN -eq 1 ]]
}

# Say once, plainly, how to start a program by hand when user services are missing.
no_user_services() {
  note "This session has no systemd user services, so $1 is not set to start by itself. Start it by hand: $2"
}

xara_start_service() {
  user_services_ok || { no_user_services xara "$BIN_DIR/xara --config $XARA_CONF"; return 0; }
  run systemctl --user daemon-reload || true
  run systemctl --user enable xara || true
  run systemctl --user restart xara || true
  [[ $DRY_RUN -eq 1 ]] && return 0
  sleep 3
  if systemctl --user is-active --quiet xara; then
    pass "The xara service is running."
  else
    fail "The xara service is not running. Look at the log from the menu."
    return 1
  fi
  if ss -ltn 2>/dev/null | grep -q ':8300 '; then
    pass "xara answers on port 8300, ready for Pat, VarAC or another VARA program."
  else
    note "Port 8300 is not open yet. xara may still be starting."
  fi
}

xara_show_log() {
  journalctl --user -u xara -n 60 --no-pager >"$TMP_DIR/journal.txt" 2>&1 || true
  show_file "The xara service's log" "$TMP_DIR/journal.txt"
}

xara_uninstall() {
  ask_yesno "Remove xara?" "Stop the service and remove xara, xara-monitor, the man pages and the user service? Your settings and the source are kept." no || return 0
  run systemctl --user disable --now xara || true
  run rm -f -- "$BIN_DIR/xara" "$BIN_DIR/xara-monitor" "$MAN_DIR/xara.1" "$MAN_DIR/xara-monitor.1" "$UNIT_DIR/xara.service"
  run systemctl --user daemon-reload || true
  pass "xara is removed. Settings kept in $XARA_CONF; source kept in $SRC_DIR."
}

# The questions, saved to the settings file.
xara_ask_phase() {
  xara_load_conf
  xara_ask_questions || { note "Setup stopped. Run the script again to start over."; return 1; }
  xara_write_conf
}

# Everything after the questions, from the saved settings.
xara_install_phase() {
  xara_load_conf
  get_source || return 1
  build_xara || return 1
  xara_install_files
  xara_check_conf || true
  xara_permissions
  xara_start_service || true
  local done_what="xara is installed and set up for $A_CALL."
  [[ $DRY_RUN -eq 1 ]] && done_what="Dry run finished for $A_CALL. Nothing was changed."
  show_msg "xara is ready" "$done_what

Settings: $XARA_CONF
Run the setup again to change a setting, update, start, stop or remove xara.

$(tip)"
}

# Save the settings, check them, and restart xara if it is installed.
xara_apply() {
  xara_write_conf || return 1
  xara_check_conf || true
  xara_permissions
  if [[ -x $BIN_DIR/xara || $DRY_RUN -eq 1 ]]; then
    xara_start_service || true
  else
    note "xara is not installed yet. Choose Update or reinstall to build it."
  fi
  profile_from_answers
}

# Ask one part again and save it; on cancel, go back to the saved settings.
xara_change() {
  if "$@" && xara_apply; then return 0; fi
  xara_load_conf
  note "Nothing changed."
}

xara_menu() {
  local choice web
  while true; do
    web=off; [[ -n $A_UI_PORT ]] && web="on, port $A_UI_PORT"
    choice=$(ask_menu "xara for $A_CALL" "Choose a setting to change it, or an action. A change is saved and xara restarts." \
      call "Call sign: $A_CALL" \
      registered "Registered VARA speeds: $A_REGISTERED" \
      mode "Mode: $(mode_words)" \
      sound "Sound card: ${A_CARD_DESC:-$A_CAPTURE}" \
      keying "Keying: $(ptt_words), drive $A_DRIVE dB" \
      web "xara's web page: $web" \
      all "Ask all the questions again" \
      update "Update or reinstall: download, rebuild, restart" \
      start "Start or restart xara" \
      stop "Stop xara" \
      status "Check the system" \
      log "Show xara's log" \
      remove "Remove xara" \
      back "Back to the main menu") || break
    case $choice in
      call) xara_change q_call && sync_call_to_pat; pause ;;
      registered) xara_change q_registered; pause ;;
      mode) xara_change q_mode; pause ;;
      sound) xara_change ask_sound; pause ;;
      keying) xara_change ask_keying; pause ;;
      web) xara_change xara_q_web; pause ;;
      all) xara_change xara_ask_questions; pause ;;
      update) [[ $UI != plain ]] && clear; install_tools 1 0 && get_source && build_xara && xara_install_files && { xara_start_service || true; }; pause ;;
      start) [[ $UI != plain ]] && clear; xara_start_service || true; pause ;;
      stop) run systemctl --user stop xara && pass "Stopped."; pause ;;
      status) check_system 1 0 || true ;;
      log) xara_show_log ;;
      remove) xara_uninstall; pause ;;
      back) break ;;
    esac
  done
}

# ---------------------------------------------------------------- Pat, Winlink email

find_pat() {
  PAT=""
  if have pat; then PAT=$(command -v pat)
  elif [[ -x $BIN_DIR/pat ]]; then PAT=$BIN_DIR/pat
  fi
}

pat_arch() {
  case $(uname -m) in
    x86_64) echo amd64 ;;
    aarch64) echo arm64 ;;
    i?86) echo i386 ;;
    *) echo "" ;;
  esac
}

install_pat() {
  find_pat
  if [[ -n $PAT ]]; then
    pass "Pat is already installed at $PAT."
    return 0
  fi
  local how="release" aur="" arch url file
  arch=$(pat_arch)
  case $OS_FAMILY in
    arch)
      have paru && aur=paru
      [[ -z $aur ]] && have yay && aur=yay
      local items=()
      [[ -n $aur ]] && items+=(aur "From the AUR with $aur: pat-bin, updated with the system")
      [[ -n $arch ]] && items+=(release "Pat's own release, into $BIN_DIR, no sudo")
      if (( ${#items[@]} == 0 )); then
        fail "No AUR helper and no Pat release for $(uname -m). Install pat-bin from the AUR by hand."
        return 1
      fi
      how=$(ask_menu "Install Pat" "How should Pat be installed?" "${items[@]}") || return 1 ;;
    debian) how=deb ;;
  esac
  case $how in
    aur)
      [[ $UI != plain ]] && clear
      say "Installing pat-bin with $aur. It may ask for your password."
      run "$aur" -S --needed pat-bin || { fail "The AUR install did not finish."; return 1; } ;;
    deb)
      # Pat publishes a .deb for each Debian architecture, so apt keeps track of it.
      local darch
      darch=$(dpkg --print-architecture 2>/dev/null || echo amd64)
      url="https://github.com/la5nta/pat/releases/download/v${PAT_VERSION}/pat_${PAT_VERSION}_linux_${darch}.deb"
      file="$TMP_DIR/pat_${PAT_VERSION}_linux_${darch}.deb"
      say "Downloading Pat $PAT_VERSION for $darch."
      run curl -fL --progress-bar -o "$file" "$url" || { fail "The download failed: $url"; return 1; }
      chmod 644 "$file" 2>/dev/null || true
      run_sudo apt-get install -y "$file" || { fail "Pat's package did not install."; return 1; } ;;
    release)
      [[ -n $arch ]] || { fail "Pat has no release for $(uname -m)."; return 1; }
      url="https://github.com/la5nta/pat/releases/download/v${PAT_VERSION}/pat_${PAT_VERSION}_linux_${arch}.tar.gz"
      file="$TMP_DIR/pat.tar.gz"
      say "Downloading Pat $PAT_VERSION."
      run curl -fL --progress-bar -o "$file" "$url" || { fail "The download failed: $url"; return 1; }
      if [[ $DRY_RUN -eq 0 ]]; then
        tar -xzf "$file" -C "$TMP_DIR" --no-same-owner "pat_${PAT_VERSION}_linux_${arch}/pat" 2>/dev/null ||
          { fail "The download did not contain Pat."; return 1; }
        install -Dm755 "$TMP_DIR/pat_${PAT_VERSION}_linux_${arch}/pat" "$BIN_DIR/pat"
      else
        run install -Dm755 "pat_${PAT_VERSION}_linux_${arch}/pat" "$BIN_DIR/pat"
      fi
      ensure_path ;;
  esac
  find_pat
  [[ $DRY_RUN -eq 1 && -z $PAT ]] && PAT=pat
  [[ -n $PAT ]] && pass "Pat is installed: $("$PAT" version 2>/dev/null | head -1 || echo "$PAT")."
  return 0
}

valid_grid() { [[ $1 =~ ^[A-Ra-r]{2}[0-9]{2}([A-Xa-x]{2})?$ ]]; }

# Read a "key = value" line from xara's settings.
xara_value() {
  [[ -f $XARA_CONF ]] || return 0
  awk -F'=' -v k="$1" '$1 ~ "^[ \t]*"k"[ \t]*$" {v=$2; gsub(/^[ \t]+|[ \t]+$/, "", v); print v; exit}' "$XARA_CONF"
}

q_grid() {
  local reply
  while true; do
    reply=$(ask_input "Grid" "Your Maidenhead grid square, 4 or 6 characters, such as FN31 or FN31pr. It sorts the gateway list by distance." "$A_GRID") || return 1
    reply=${reply//[[:space:]]/}
    if valid_grid "$reply"; then
      reply=${reply^^}
      A_GRID=${reply:0:4}
      if (( ${#reply} == 6 )); then local sub=${reply:4:2}; A_GRID+=${sub,,}; fi
      break
    fi
    show_msg "Grid" "\"$reply\" is not a grid square. Use 4 or 6 characters, such as FN31 or FN31pr."
  done

}

pat_q_modem() {
  local reply xport xmode
  xport=$(xara_value port); xport=${xport:-8300}
  xmode=$(xara_value fm)
  if [[ -n $xmode ]]; then xmode="FM $xmode"
  else
    xmode=$(xara_value hf)
    if [[ -n $xmode ]]; then xmode="HF $xmode Hz"; fi
  fi
  local items=()
  if [[ -f $XARA_CONF ]]; then
    items+=(xara-fm "VARA FM through xara on this computer${xmode:+ ($xmode)}, port $xport")
    items+=(xara-hf "VARA HF through xara on this computer, port $xport")
  fi
  items+=(remote-fm "VARA FM on another computer")
  items+=(remote-hf "VARA HF on another computer")
  items+=(internet "Internet only for now: mail over telnet, no radio")
  reply=$(ask_menu "Modem" "Which modem should Pat use for radio mail? Now: $(modem_words)." "${items[@]}") || return 1
  case $reply in
    xara-fm) A_MODEM=varafm A_ADDR="localhost:$xport" ;;
    xara-hf) A_MODEM=varahf A_ADDR="localhost:$xport" ;;
    remote-fm | remote-hf)
      A_MODEM=vara${reply#remote-}
      A_ADDR=$(ask_input "VARA address" "The other computer's address and VARA command port, such as 192.168.1.20:8300." "${A_ADDR:-}") || return 1 ;;
    internet) A_MODEM=telnet A_ADDR="" ;;
  esac

}

pat_q_web() {
  local free_port=8080
  if ss -ltn 2>/dev/null | grep -q ':8080 ' || [[ $(xara_value ui-port) == 8080 ]]; then free_port=8090; fi
  local def=yes
  [[ -f $PAT_CONF && -z $A_WEB_PORT ]] && def=no
  [[ -n $A_WEB_PORT ]] && free_port=$A_WEB_PORT
  if ask_yesno "Run Pat's web page on this computer?" \
"Pat has a web page for writing and reading mail, with forms such as the ICS-213. Run it as a service, on this computer only, at http://localhost:$free_port ?" "$def"; then
    A_WEB_PORT=$free_port
  else
    A_WEB_PORT=""
  fi
}

q_call_grid() { q_call && q_grid; }

# Set up together with xara: Pat uses xara on this computer, in xara's mode.
modem_from_xara() {
  local port mode
  port=$(xara_value port); port=${port:-8300}
  # xara's answers from this run, or its saved settings.
  mode=${A_MODE_KEY:-}
  [[ -n $mode ]] || { [[ -n $(xara_value hf) ]] && mode=hf; }
  if [[ $mode == hf ]]; then A_MODEM=varahf; else A_MODEM=varafm; fi
  A_ADDR="localhost:$port"
}

pat_ask_questions() {
  if [[ $WITH_XARA -eq 1 && -n ${XARA_CALL:-$(xara_value call)} ]]; then
    A_CALL=${XARA_CALL:-$(xara_value call)}
    A_CALL=${A_CALL^^}
  else
    q_call || return 1
  fi
  q_grid || return 1
  if [[ $WITH_XARA -eq 1 ]]; then
    modem_from_xara
  else
    pat_q_modem || return 1
  fi
  pat_q_web
}

modem_words() {
  case $A_MODEM in
    varafm) echo "VARA FM at $A_ADDR" ;;
    varahf) echo "VARA HF at $A_ADDR" ;;
    telnet) echo "internet only" ;;
    *) echo "not set" ;;
  esac
}

pat_write_conf() {
  local tmp="$TMP_DIR/config.json"
  if [[ $DRY_RUN -eq 1 ]]; then
    say "Would write Pat's settings to $PAT_CONF: call $A_CALL, grid $A_GRID, ${A_MODEM} ${A_ADDR}."
    return 0
  fi
  mkdir -p "$(dirname "$PAT_CONF")"
  if [[ -f $PAT_CONF ]]; then
    A_CALL="$A_CALL" A_GRID="$A_GRID" A_MODEM="$A_MODEM" A_ADDR="$A_ADDR" A_WEB_PORT="$A_WEB_PORT" \
      python3 -I - "$PAT_CONF" <<'PY2' && { note "No change to Pat's settings."; return 0; }
import json, os, sys
e = os.environ
c = json.load(open(sys.argv[1]))
same = (c.get("mycall") == e["A_CALL"] and c.get("locator") == e["A_GRID"]
        and (e["A_MODEM"] not in ("varafm", "varahf") or c.get(e["A_MODEM"], {}).get("addr") == e["A_ADDR"])
        and (not e["A_WEB_PORT"] or c.get("http_addr") == "localhost:" + e["A_WEB_PORT"]))
sys.exit(0 if same else 1)
PY2
    cp -p -- "$PAT_CONF" "$PAT_CONF.bak-$(date +%Y%m%d-%H%M%S)"
    note "Pat's old settings were kept as a .bak file beside them."
  fi
  A_CALL="$A_CALL" A_GRID="$A_GRID" A_MODEM="$A_MODEM" A_ADDR="$A_ADDR" A_WEB_PORT="$A_WEB_PORT" \
  python3 -I - "$PAT_CONF" "$tmp" <<'PY'
import json, os, sys
src, out = sys.argv[1], sys.argv[2]
cfg = {}
if os.path.exists(src):
    with open(src) as f:
        cfg = json.load(f)
e = os.environ
cfg["mycall"] = e["A_CALL"]
cfg["locator"] = e["A_GRID"]
if e["A_MODEM"] in ("varafm", "varahf"):
    # The modem keys the radio itself, so Pat neither keys nor tunes.
    cfg[e["A_MODEM"]] = {**cfg.get(e["A_MODEM"], {}), "addr": e["A_ADDR"], "rig": "", "ptt_ctrl": False}
if e["A_WEB_PORT"]:
    cfg["http_addr"] = "localhost:" + e["A_WEB_PORT"]
with open(out, "w") as f:
    json.dump(cfg, f, indent=2)
    f.write("\n")
PY
  install -m 600 "$tmp" "$PAT_CONF"
  pass "Pat's settings saved to $PAT_CONF."
}

pat_load_conf() {
  [[ -f $PAT_CONF ]] || return 0
  local line
  line=$(python3 -I -c '
import json, sys
c = json.load(open(sys.argv[1]))
modem, addr = "telnet", ""
for m in ("varafm", "varahf"):
    if c.get(m, {}).get("addr"):
        modem, addr = m, c[m]["addr"]
        break
gw = c.get("connect_aliases", {}).get("gateway", "")
web = c.get("http_addr", "")
print("\x1f".join([c.get("mycall", ""), c.get("locator", ""), modem, addr, gw, web.rsplit(":", 1)[-1] if web else ""]))
' "$PAT_CONF" 2>/dev/null) || return 0
  IFS=$'\x1f' read -r A_CALL A_GRID A_MODEM A_ADDR A_GATEWAY A_WEB_PORT <<<"$line"
}

run_pat_init() {
  show_msg "Your Winlink password" "Next, Pat asks for your Winlink password itself. The typing is hidden, and this script never sees it.

Pat first shows your call sign and grid: press Enter at each to keep them.

If you have no Winlink account yet, Pat offers to create one."
  [[ $UI != plain ]] && clear
  if [[ $DRY_RUN -eq 1 ]]; then run "$PAT" init; return 0; fi
  "$PAT" init || {
    fail "Pat's password step did not finish."
    show_msg "Password not set" "Pat's password step did not finish, so mail cannot be sent or fetched yet.

If you have no Winlink account, Pat can create one. Either way, run the setup again and choose Winlink password."
    return 1
  }
  pass "Pat has your password."
}

choose_gateway() {
  [[ $A_MODEM == varafm || $A_MODEM == varahf ]] || { note "Internet only: no radio gateway to choose."; return 0; }
  local list="$TMP_DIR/gateways.txt" items=() call dist az freq url n=0
  if [[ $DRY_RUN -eq 1 ]]; then run "$PAT" rmslist -s -m "$A_MODEM"; return 0; fi
  say "Getting the gateway list from winlink.org."
  "$PAT" rmslist -s -d -m "$A_MODEM" >"$list" 2>/dev/null || "$PAT" rmslist -s -m "$A_MODEM" >"$list" 2>/dev/null || true
  # Columns: callsign [grid] dist az mode... dial-freq MHz center MHz qual url
  while read -r call _ dist az rest; do
    [[ $call == callsign || -z $call ]] && continue
    url=$(awk '{print $NF}' <<<"$rest")
    freq=$(grep -o -E '[0-9]+\.[0-9]{3}\.[0-9]{2} MHz' <<<"$rest" | head -1 | sed -E 's/\.([0-9]{2}) MHz$/ MHz/')
    items+=("$url" "$call, $dist km, $(az_words "$az"), $freq")
    (( ++n >= 15 )) && break
  done <"$list"
  if (( n == 0 )); then
    note "No gateways came back. Check the internet connection and try Gateways from the menu."
    return 0
  fi
  items+=(none "None for now")
  local pick
  pick=$(ask_menu "Your gateway" "The nearest gateways for ${A_MODEM}. Which one should \"gateway\" connect to? Ask your ARES unit or local club which one they use." "${items[@]}") || return 0
  [[ $pick == none ]] && return 0
  pick=${pick%%\?*}
  A_GATEWAY=$pick
  python3 -I - "$PAT_CONF" "$pick" <<'PY'
import json, os, sys
p, url = sys.argv[1], sys.argv[2]
c = json.load(open(p))
c.setdefault("connect_aliases", {})["gateway"] = url
tmp = p + ".tmp"
fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
with os.fdopen(fd, "w") as f:
    json.dump(c, f, indent=2); f.write("\n")
os.replace(tmp, p)
PY
  pass "\"pat connect gateway\" now reaches ${pick#*:///}. Tune the radio to its frequency first."
}

az_words() {
  local a=${1:-0} dirs=(north northeast east southeast south southwest west northwest)
  [[ $a =~ ^[0-9]+$ ]] || { echo "direction unknown"; return; }
  echo "${dirs[$(( ((a + 22) % 360) / 45 ))]}"
}

update_forms() {
  if ask_yesno "Download the Winlink forms?" "Download the standard Winlink forms, such as the ICS-213, for writing form messages in Pat's web page?" yes; then
    run "$PAT" templates update && [[ $DRY_RUN -eq 0 ]] && pass "Forms downloaded."
  fi
  return 0
}

pat_web_service() {
  if [[ -n $A_WEB_PORT ]] && ! user_services_ok; then no_user_services "Pat's web page" "pat http --addr localhost:$A_WEB_PORT"; return 0; fi
  local unit="$UNIT_DIR/pat-web.service"
  if [[ -z $A_WEB_PORT ]]; then
    if [[ -f $unit ]]; then
      run systemctl --user disable --now pat-web || true
      run rm -f -- "$unit"
      note "Pat's web page is turned off."
    fi
    return 0
  fi
  if [[ $DRY_RUN -eq 1 ]]; then
    say "Would write $unit for http://localhost:$A_WEB_PORT"
  else
    mkdir -p "$UNIT_DIR"
    cat >"$unit" <<UNIT
[Unit]
Description=Pat, the Winlink email program, web page on localhost:$A_WEB_PORT
After=network-online.target

[Service]
ExecStart=$PAT http --addr localhost:$A_WEB_PORT
Restart=on-failure
RestartSec=10s

[Install]
WantedBy=default.target
UNIT
  fi
  run systemctl --user daemon-reload || true
  run systemctl --user enable pat-web || true
  run systemctl --user restart pat-web || true
  [[ $DRY_RUN -eq 1 ]] && return 0
  sleep 2
  if systemctl --user is-active --quiet pat-web; then
    pass "Pat's web page is at http://localhost:$A_WEB_PORT"
  else
    fail "Pat's web page did not start. See: journalctl --user -u pat-web"
  fi
}

test_internet() {
  ask_yesno "Send yourself a test message over the internet?" \
"Check that everything works, with no radio: send a test message to yourself through the internet (Winlink's telnet service), then fetch your mail.

Send the test now?" yes || return 0
  [[ $UI != plain ]] && clear
  if [[ $DRY_RUN -eq 1 ]]; then
    run "$PAT" compose -s "Test from Pat on Linux" "$A_CALL"
    run "$PAT" connect telnet
    return 0
  fi
  printf 'Test message from Pat on %s, sent by station setup on %s.\n' "$(uname -n)" "$(date '+%A, %B %-d, %Y')" |
    "$PAT" compose -s "Test from Pat on Linux" "$A_CALL" && pass "Test message written."
  if "$PAT" connect telnet; then
    pass "Connected over the internet. The test comes back on your next connection."
  else
    fail "The telnet connection failed. Check the password: choose Winlink password in Pat's menu."
  fi
  pause
}

connect_radio() {
  local target=${A_GATEWAY:+gateway}
  if [[ -z $target ]]; then
    show_msg "Connect" "No gateway is chosen yet. Choose one from Gateways in the menu."
    return 0
  fi
  ask_yesno "Connect by radio now?" "This transmits.

Before you go on:
- the radio is on and tuned to ${A_GATEWAY#*:///}'s frequency;
- the modem (xara or VARA) is running;
- you have listened, and the frequency is quiet.

Connect now?" no || return 0
  [[ $UI != plain ]] && clear
  run "$PAT" connect gateway || fail "The connection did not complete."
  pause
}

write_message() {
  local editor=${EDITOR:-}
  if [[ -z $editor ]]; then
    editor=$(ask_menu "Editor" "Which editor for the message body?" \
      nano "nano: simple, with its keys listed at the bottom" \
      vim "vim" \
      micro "micro: keys like a desktop editor") || return 0
  fi
  [[ $UI != plain ]] && clear
  say "Pat asks for the recipient and subject, then opens $editor for the body. Save and close it to finish."
  EDITOR=$editor run "$PAT" compose || true
  pause
}

read_mail() {
  [[ $UI != plain ]] && clear
  run "$PAT" read || true
  pause
}

# The questions, saved to Pat's settings file.
pat_ask_phase() {
  pat_load_conf
  pat_ask_questions || { note "Setup stopped. Run the script again to start over."; return 1; }
  pat_write_conf
}

# Everything after the questions: Pat itself, the password, gateway, forms, web page.
pat_install_phase() {
  pat_load_conf
  [[ $UI != plain ]] && clear
  install_pat || return 1
  run_pat_init || true
  choose_gateway || true
  update_forms
  pat_web_service || true
  test_internet || true
  local done_what="Pat is set up for $A_CALL."
  [[ $DRY_RUN -eq 1 ]] && done_what="Dry run finished for $A_CALL. Nothing was changed."
  show_msg "Pat is ready" "$done_what

Your mail: pat read, or Pat's web page${A_WEB_PORT:+ at http://localhost:$A_WEB_PORT}.
By radio: tune to your gateway, listen, then: pat connect gateway
Run the setup again for the menu.

$(tip)"
}

# Save the settings and restart the web page to match.
pat_apply() {
  pat_write_conf || return 1
  pat_web_service || true
  profile_from_answers
}

# Ask one part again and save it; on cancel, go back to the saved settings.
pat_change() {
  if "$@" && pat_apply; then return 0; fi
  pat_load_conf
  note "Nothing changed."
}

pat_menu() {
  local choice web gw old_modem
  while true; do
    web=off; [[ -n $A_WEB_PORT ]] && web="on at http://localhost:$A_WEB_PORT"
    gw=${A_GATEWAY#*:///}; gw=${gw:-none yet}
    choice=$(ask_menu "Pat for $A_CALL" "Choose an action, or a setting to change it." \
      connect "Connect by radio to $gw" \
      internet "Check mail over the internet" \
      write "Write a message" \
      read "Read mail" \
      callgrid "Call sign and grid: $A_CALL, $A_GRID" \
      modem "Modem: $(modem_words)" \
      gateway "Gateway: $gw" \
      web "Pat's web page: $web" \
      password "Winlink password: Pat's own setup" \
      forms "Download the Winlink forms" \
      all "Ask all the questions again" \
      back "Back to the main menu") || break
    case $choice in
      connect) connect_radio ;;
      internet) [[ $UI != plain ]] && clear; run "$PAT" connect telnet || fail "The telnet connection failed."; pause ;;
      write) write_message ;;
      read) read_mail ;;
      callgrid) pat_change q_call_grid && sync_call_to_xara; pause ;;
      modem)
        old_modem=$A_MODEM
        pat_change pat_q_modem
        # A gateway is for one mode; offer a new one when the mode changed.
        if [[ $A_MODEM != "$old_modem" ]]; then choose_gateway || true; fi
        pause ;;
      gateway) choose_gateway; pause ;;
      web) pat_change pat_q_web; pause ;;
      password) run_pat_init || true; pause ;;
      forms) update_forms; pause ;;
      all) pat_change pat_ask_questions; choose_gateway || true; pause ;;
      back) break ;;
    esac
  done
}

# ---------------------------------------------------------------- the station profile
# One set of answers for every program: call sign, name, grid, rig, sound
# card and keying. Change it once, and the setup updates each program.

profile_load() {
  [[ -f $STATION_CONF ]] || return 0
  local k v
  while IFS='=' read -r k v; do
    k=${k//[[:space:]]/}; v=${v#"${v%%[![:space:]]*}"}; v=${v%"${v##*[![:space:]]}"}
    case $k in
      call) P_CALL=$v ;; name) P_NAME=$v ;; grid) P_GRID=$v ;;
      rig_model) P_RIG_MODEL=$v ;; rig_name) P_RIG_NAME=$v ;; rig_device) P_RIG_DEVICE=$v ;;
      rig_baud) P_RIG_BAUD=$v ;; rig_port) P_RIG_PORT=$v ;;
      capture) P_CAPTURE=$v ;; playback) P_PLAYBACK=$v ;; card) P_CARD=$v ;;
      audio) P_AUDIO=$v ;; alsa_card) P_ALSA_CARD=$v ;; ptt) P_PTT=$v ;; drive) P_DRIVE=$v ;; ssid) P_SSID=$v ;;
    esac
  done < <(grep -v -E '^\s*(#|$)' "$STATION_CONF")
}

profile_save() {
  if [[ $DRY_RUN -eq 1 ]]; then say "Would save the station profile to $STATION_CONF."; return 0; fi
  mkdir -p "$(dirname "$STATION_CONF")"
  local tmp="$TMP_DIR/station.conf"
  {
    echo "# The station profile, written by station-setup.sh. Run it again to change these."
    echo "call = $P_CALL"
    echo "name = $P_NAME"
    echo "grid = $P_GRID"
    echo "rig_model = $P_RIG_MODEL"
    echo "rig_name = $P_RIG_NAME"
    echo "rig_device = $P_RIG_DEVICE"
    echo "rig_baud = $P_RIG_BAUD"
    echo "rig_port = $P_RIG_PORT"
    echo "capture = $P_CAPTURE"
    echo "playback = $P_PLAYBACK"
    echo "card = $P_CARD"
    echo "audio = $P_AUDIO"
    echo "alsa_card = $P_ALSA_CARD"
    echo "ptt = $P_PTT"
    echo "drive = $P_DRIVE"
    echo "ssid = $P_SSID"
  } >"$tmp"
  install -m 600 "$tmp" "$STATION_CONF"
}

# The ALSA card id behind a capture device, for programs that use ALSA directly.
alsa_card_of() {
  local cap=$1 key n
  case $cap in
    plughw:CARD=* | hw:CARD=*) key=${cap#*CARD=}; echo "${key%%,*}"; return ;;
    alsa_input.*)
      key=${cap#alsa_input.}; key=${key%.*}
      n=$(pactl list cards 2>/dev/null | awk -v want="alsa_card.$key" '
        /^Card #/ {hit = 0}
        /^[ \t]*Name: / {hit = ($2 == want)}
        hit && /alsa\.card = / {gsub(/"/, "", $3); print $3; exit}')
      [[ -n $n && -r /proc/asound/card$n/id ]] && cat "/proc/asound/card$n/id" ;;
  esac
}

# Take the answers xara and Pat just used into the profile.
profile_from_answers() {
  [[ -n $A_CALL ]] && P_CALL=$A_CALL
  [[ -n $A_GRID ]] && P_GRID=$A_GRID
  if [[ -n $A_CAPTURE ]]; then
    P_CAPTURE=$A_CAPTURE P_PLAYBACK=$A_PLAYBACK P_CARD=$A_CARD_DESC P_AUDIO=$A_AUDIO
    P_ALSA_CARD=$(alsa_card_of "$P_CAPTURE")
  fi
  [[ -n $A_PTT ]] && P_PTT=$A_PTT
  [[ -n $A_DRIVE ]] && P_DRIVE=$A_DRIVE
  profile_save
}

q_name() {
  local reply
  reply=$(ask_input "Name" "Your first name, for programs that send it, such as fldigi's macros." "$P_NAME") || return 1
  P_NAME=$reply
}

q_ssid() {
  local reply
  while true; do
    reply=$(ask_input "SSID" "Direwolf's SSID, added to your call sign: -1 to -15, such as -10 for an iGate. Leave it blank for none." "$P_SSID") || return 1
    reply=${reply//[[:space:]]/}
    [[ -z $reply || $reply =~ ^-([1-9]|1[0-5])$ ]] && { P_SSID=$reply; return 0; }
    show_msg "SSID" "Use -1 to -15, or leave it blank."
  done
}

# The profile's questions, through the same questions xara and Pat use.
p_call() { A_CALL=$P_CALL; q_call || return 1; P_CALL=$A_CALL; }
p_grid() { A_GRID=$P_GRID; q_grid || return 1; P_GRID=$A_GRID; }
p_sound() {
  A_CAPTURE=$P_CAPTURE A_PLAYBACK=$P_PLAYBACK A_CARD_DESC=$P_CARD A_AUDIO=$P_AUDIO
  ask_sound || return 1
  P_CAPTURE=$A_CAPTURE P_PLAYBACK=$A_PLAYBACK P_CARD=$A_CARD_DESC P_AUDIO=$A_AUDIO
  P_ALSA_CARD=$(alsa_card_of "$P_CAPTURE")
}
p_keying() {
  A_PTT=$P_PTT A_DRIVE=$P_DRIVE A_CARD_DESC=$P_CARD
  ask_keying || return 1
  P_PTT=$A_PTT P_DRIVE=$A_DRIVE
}

# Ask only what the chosen programs need and the profile does not have yet.
profile_fill() {
  local need_grid=$1 need_name=$2 need_sound=$3 need_ssid=$4
  [[ -n $P_CALL ]] || { p_call || return 1; }
  if [[ $need_grid -eq 1 && -z $P_GRID ]]; then p_grid || return 1; fi
  if [[ $need_name -eq 1 && -z $P_NAME ]]; then q_name || return 1; fi
  if [[ $need_sound -eq 1 && -z $P_CAPTURE ]]; then p_sound || return 1; fi
  if [[ $need_sound -eq 1 && -z $P_PTT ]]; then p_keying || return 1; fi
  if [[ $need_ssid -eq 1 ]]; then q_ssid || return 1; fi
  return 0
}

# ---------------------------------------------------------------- rig control with hamlib

# hamlib's radios, one per line: number, maker, model, separated by tabs.
rig_list() {
  rigctl -l 2>/dev/null | awk '
    NR == 1 {m = index($0, "Mfg"); d = index($0, "Model"); v = index($0, "Version"); next}
    {num = substr($0, 1, m - 1); gsub(/ /, "", num)
     mfg = substr($0, m, d - m); sub(/[ \t]+$/, "", mfg)
     model = substr($0, d, v - d); sub(/[ \t]+$/, "", model)
     if (num != "") print num "\t" mfg "\t" model}'
}

q_rig() {
  have rigctl || { show_msg "Rig control" "hamlib is not installed yet, so its list of radios is not here."; return 1; }
  local makers=() models=() m num mfg model pick d
  while IFS= read -r m; do makers+=("$m" "$m"); done < <(rig_list | cut -f2 | sort -u)
  m=$(ask_menu "Radio maker" "Who made your radio? This is for CAT control: the computer reading and setting the radio's frequency." none "My radio has no CAT control: skip" "${makers[@]}") || return 1
  if [[ $m == none ]]; then
    P_RIG_MODEL="" P_RIG_NAME="" P_RIG_DEVICE="" P_RIG_BAUD=""
    return 0
  fi
  while IFS=$'\t' read -r num mfg model; do
    [[ $mfg == "$m" ]] && models+=("$num" "$model")
  done < <(rig_list)
  pick=$(ask_menu "Radio model" "Which $m radio?" "${models[@]}") || return 1
  P_RIG_MODEL=$pick
  P_RIG_NAME="$m $(rig_list | awk -F'\t' -v n="$pick" '$1 == n {print $3; exit}')"
  if [[ $pick == 2 || $pick == 4 ]]; then
    P_RIG_DEVICE=$(ask_input "Address" "The address and port of the rig control program, such as localhost:12345 for flrig." "${P_RIG_DEVICE:-localhost:12345}") || return 1
    P_RIG_BAUD=""
  else
    local devs=()
    for d in /dev/serial/by-id/*; do [[ -e $d ]] && devs+=("$d" "$(basename "$d")"); done
    devs+=(other "Type it in myself")
    d=$(ask_menu "CAT port" "Which serial port is the radio's CAT control? Radios with USB often show two; CAT is usually the first." "${devs[@]}") || return 1
    [[ $d == other ]] && { d=$(ask_input "CAT port" "The serial device, such as /dev/ttyUSB0." "$P_RIG_DEVICE") || return 1; }
    P_RIG_DEVICE=$d
    d=$(ask_menu "Speed" "The CAT speed set in the radio's menu. Not sure? Choose the default." \
      default "hamlib's default for this radio" 4800 "4800" 9600 "9600" 19200 "19200" 38400 "38400" 57600 "57600" 115200 "115200") || return 1
    P_RIG_BAUD=""; [[ $d == default ]] || P_RIG_BAUD=$d
  fi
  rig_test
}

# Read the radio's frequency through hamlib directly. Nothing is transmitted.
rig_test() {
  [[ -n $P_RIG_MODEL ]] || return 0
  local args=(-m "$P_RIG_MODEL" -r "$P_RIG_DEVICE") hz
  [[ -n $P_RIG_BAUD ]] && args+=(-s "$P_RIG_BAUD")
  if systemctl --user is-active --quiet rigctld 2>/dev/null; then
    args=(-m 2 -r "localhost:$P_RIG_PORT")
  fi
  if [[ $DRY_RUN -eq 1 ]]; then run rigctl "${args[@]}" f; return 0; fi
  hz=$(timeout 8 rigctl "${args[@]}" f 2>/dev/null | head -n 1 || true)
  if [[ $hz =~ ^[0-9]+$ ]]; then
    show_msg "Rig control" "Pass: the radio answered. Its frequency is $(awk -v h="$hz" 'BEGIN {printf "%.4f", h / 1e6}') MHz."
  else
    show_msg "Rig control" "No answer from the radio. Check that it is on, the cable is in, and the CAT speed matches the radio's menu."
  fi
}

rig_status() {
  [[ -n $P_RIG_MODEL ]] || { echo "not set up"; return; }
  if systemctl --user is-active --quiet rigctld 2>/dev/null; then echo "$P_RIG_NAME, running on port $P_RIG_PORT"
  else echo "$P_RIG_NAME, stopped"; fi
}

# rigctld as a user service, so every program shares one rig control.
rig_service() {
  [[ -n $P_RIG_MODEL ]] || { note "No radio is chosen for rig control."; return 0; }
  local unit="$UNIT_DIR/rigctld.service" bin
  bin=$(command -v rigctld || echo /usr/bin/rigctld)
  if ! systemctl --user is-active --quiet rigctld 2>/dev/null && ss -ltn 2>/dev/null | grep -q ":$P_RIG_PORT "; then
    note "Port $P_RIG_PORT is already in use by another program, so rig control uses 4534."
    P_RIG_PORT=4534
    profile_save
  fi
  local exec_line="$bin -m $P_RIG_MODEL -r $P_RIG_DEVICE -t $P_RIG_PORT -T 127.0.0.1"
  [[ -n $P_RIG_BAUD ]] && exec_line+=" -s $P_RIG_BAUD"
  if [[ $DRY_RUN -eq 1 ]]; then
    say "Would write $unit: $exec_line"
  else
    mkdir -p "$UNIT_DIR"
    cat >"$unit" <<UNIT
[Unit]
Description=hamlib rigctld for $P_RIG_NAME

[Service]
ExecStart=$exec_line
Restart=on-failure
RestartSec=5s

[Install]
WantedBy=default.target
UNIT
  fi
  if ! user_services_ok; then no_user_services "rig control" "$exec_line"; return 0; fi
  run systemctl --user daemon-reload || true
  run systemctl --user enable rigctld || true
  run systemctl --user restart rigctld || true
  [[ $DRY_RUN -eq 1 ]] && return 0
  sleep 2
  if systemctl --user is-active --quiet rigctld; then
    pass "Rig control is running on port $P_RIG_PORT. Programs reach the radio at localhost:$P_RIG_PORT."
  else
    fail "Rig control did not start. See: journalctl --user -u rigctld"
  fi
}

# ---------------------------------------------------------------- the clock
# FT8 and JS8 need the clock within about a second.

clock_status() {
  case $(timedatectl show -p NTPSynchronized --value 2>/dev/null || echo unknown) in
    yes) echo "synchronized" ;;
    no) echo "not synchronized" ;;
    *) echo "unknown" ;;
  esac
}

clock_check() {
  if [[ $(clock_status) == synchronized ]]; then
    pass "The clock is synchronized, as FT8 and JS8 need."
    return 0
  fi
  note "The clock is $(clock_status). FT8 and JS8 need it within about a second."
  run_sudo timedatectl set-ntp true || return 0
  [[ $DRY_RUN -eq 1 ]] && return 0
  sleep 5
  say "The clock is now $(clock_status)."
}

# ---------------------------------------------------------------- more programs

PROGRAMS=(wsjtx js8call fldigi direwolf chirp cqrlog gpredict qsstv)

prog_name() {
  case $1 in
    wsjtx) echo "WSJT-X, for FT8 and FT4" ;;
    js8call) echo "JS8Call, keyboard chat on FT8 signals" ;;
    fldigi) echo "fldigi, flrig and flmsg, for keyboard modes" ;;
    direwolf) echo "Direwolf, for APRS and packet" ;;
    chirp) echo "CHIRP, for programming radios" ;;
    cqrlog) echo "CQRLog, for logging contacts" ;;
    gpredict) echo "gpredict, for tracking satellites" ;;
    qsstv) echo "QSSTV, for slow-scan TV" ;;
  esac
}
prog_short() {
  case $1 in
    wsjtx) echo "WSJT-X" ;; js8call) echo "JS8Call" ;; fldigi) echo "fldigi" ;; direwolf) echo "Direwolf" ;;
    chirp) echo "CHIRP" ;; cqrlog) echo "CQRLog" ;; gpredict) echo "gpredict" ;; qsstv) echo "QSSTV" ;;
  esac
}
prog_pkgs() {
  case "$OS_FAMILY:$1" in
    *:wsjtx) echo wsjtx ;;
    *:js8call) echo js8call ;;
    *:fldigi) echo "fldigi flrig flmsg" ;;
    *:direwolf) echo direwolf ;;
    arch:chirp) echo chirp-next ;;
    *:chirp) echo chirp ;;
    arch:cqrlog) echo cqrlog-bin ;;
    *:cqrlog) echo cqrlog ;;
    *:gpredict) echo gpredict ;;
    *:qsstv) echo qsstv ;;
  esac
}
prog_cmd() {
  case $1 in chirp) echo chirp ;; *) echo "$1" ;; esac
}
prog_installed() { have "$(prog_cmd "$1")"; }
prog_writes() { case $1 in wsjtx | js8call | fldigi | direwolf) return 0 ;; *) return 1 ;; esac; }
prog_conf() {
  case $1 in
    wsjtx) echo "$CFG_HOME/WSJT-X.ini" ;;
    js8call) echo "$CFG_HOME/JS8Call.ini" ;;
    fldigi) echo "$HOME/.fldigi/fldigi_def.xml" ;;
    direwolf) echo "$CFG_HOME/direwolf/direwolf.conf" ;;
  esac
}

prog_status() {
  local s="not installed"
  prog_installed "$1" && s="installed"
  if prog_writes "$1" && [[ -f $(prog_conf "$1") ]]; then s+=", settings written"; fi
  if [[ $1 == direwolf ]] && systemctl --user is-active --quiet direwolf 2>/dev/null; then s+=", running"; fi
  echo "$s"
}

# The AUR helper, which builds community packages. CachyOS includes paru.
AUR=""
ensure_aur() {
  if have paru; then AUR=paru; return 0; fi
  if have yay; then AUR=yay; return 0; fi
  ask_yesno "Install paru?" "On Arch, most ham radio programs come from the AUR, the Arch User Repository, which needs a helper program. Install paru, the helper CachyOS uses?" yes || return 1
  if ! { have git && have makepkg; }; then fail "git and base-devel are needed first."; return 1; fi
  run git clone https://aur.archlinux.org/paru-bin.git "$TMP_DIR/paru-bin" || return 1
  if [[ $DRY_RUN -eq 1 ]]; then run makepkg -si --noconfirm; AUR=paru; return 0; fi
  ( cd "$TMP_DIR/paru-bin" && makepkg -si --noconfirm ) || { fail "paru did not install."; return 1; }
  AUR=paru
}

aur_install() {
  ensure_aur || return 1
  local opts=(-S --needed --noconfirm)
  [[ $AUR == paru ]] && opts+=(--skipreview)
  [[ $AUR == yay ]] && opts+=(--answerdiff None --answerclean None)
  [[ $UI != plain ]] && clear
  say "Installing $*. AUR programs are built on this computer from community build scripts; some take many minutes, and sudo may ask for your password again."
  run "$AUR" "${opts[@]}" "$@"
}

prog_install() {
  local pkgs=() id p=()
  for id in "$@"; do read -r -a p <<<"$(prog_pkgs "$id")"; pkgs+=("${p[@]}"); done
  (( ${#pkgs[@]} )) || return 0
  if [[ $OS_FAMILY == arch ]]; then
    aur_install "${pkgs[@]}" || { fail "Not all of these installed: ${pkgs[*]}."; return 1; }
  else
    pkg_install "${pkgs[@]}" || { fail "Not all of these installed: ${pkgs[*]}."; return 1; }
  fi
  for id in "$@"; do
    if prog_installed "$id" || [[ $DRY_RUN -eq 1 ]]; then pass "$(prog_short "$id") is installed."
    else fail "$(prog_short "$id") did not install."; fi
  done
  if [[ " $* " == *" chirp "* ]] && ! in_group "$(serial_group)"; then
    note "CHIRP talks to radios over serial ports, which need the $(serial_group) group."
    run_sudo usermod -aG "$(serial_group)" "$USER" && note "Log out and back in for the group to take effect."
  fi
  return 0
}

prog_remove() {
  local pkgs
  read -r -a pkgs <<<"$(prog_pkgs "$1")"
  ask_yesno "Remove $(prog_short "$1")?" "Remove $(prog_name "$1")? Its settings files are kept." no || return 0
  pkg_remove "${pkgs[@]}" || true
}

# Set keys in one section of an ini file, keeping everything else as it is.
ini_set() {
  local file=$1 section=$2; shift 2
  python3 -I - "$file" "$section" "$@" <<'PY'
import os, sys
path, section, pairs = sys.argv[1], sys.argv[2], sys.argv[3:]
want = dict(p.split("=", 1) for p in pairs)
lines = open(path).read().splitlines() if os.path.exists(path) else []
out, i, inside, seen, found = [], 0, False, set(), False
for line in lines:
    s = line.strip()
    if s.startswith("[") and s.endswith("]"):
        if inside:
            out += [f"{k}={v}" for k, v in want.items() if k not in seen]
        inside = s[1:-1] == section
        found = found or inside
        out.append(line)
        continue
    if inside and "=" in line and line.split("=", 1)[0].strip() in want:
        k = line.split("=", 1)[0].strip()
        out.append(f"{k}={want[k]}")
        seen.add(k)
        continue
    out.append(line)
if inside:
    out += [f"{k}={v}" for k, v in want.items() if k not in seen]
if not found:
    if out and out[-1] != "":
        out.append("")
    out.append(f"[{section}]")
    out += [f"{k}={v}" for k, v in want.items()]
os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
with open(path + ".tmp", "w") as f:
    f.write("\n".join(out) + "\n")
os.replace(path + ".tmp", path)
PY
}

backup_file() {
  [[ -f $1 ]] || return 0
  [[ $DRY_RUN -eq 1 ]] && return 0
  cp -p -- "$1" "$1.bak-$(date +%Y%m%d-%H%M%S)"
}

# WSJT-X and JS8Call share a settings format: call, grid, rig control and sound.
wsjt_write() {
  local id=$1 file pairs=()
  file=$(prog_conf "$id")
  pairs+=("MyCall=$P_CALL" "MyGrid=$P_GRID")
  if [[ -n $P_RIG_MODEL ]]; then
    pairs+=("Rig=Hamlib NET rigctl" "CATNetworkPort=localhost:$P_RIG_PORT" "PTTMethod=PTT_method_CAT")
  fi
  if [[ $P_AUDIO != alsa && -n $P_CAPTURE ]]; then
    pairs+=("SoundInName=$P_CAPTURE" "SoundOutName=$P_PLAYBACK")
  fi
  if [[ $DRY_RUN -eq 1 ]]; then say "Would set in $file: ${pairs[*]}"; return 0; fi
  backup_file "$file"
  ini_set "$file" Configuration "${pairs[@]}"
  pass "$(prog_short "$id"): call sign, grid$([[ -n $P_RIG_MODEL ]] && echo ", rig control")$([[ $P_AUDIO != alsa && -n $P_CAPTURE ]] && echo " and sound card") written."
  note "Check them once in its settings: File, Settings, the Radio and Audio tabs."
}

fldigi_write() {
  local file
  file=$(prog_conf fldigi)
  local pairs=("MYCALL=$P_CALL" "MYNAME=$P_NAME" "MYLOC=$P_GRID")
  [[ $P_AUDIO != alsa ]] && pairs+=("AUDIOIO=2")
  if [[ -n $P_RIG_MODEL ]]; then
    pairs+=("CHKUSEHAMLIBIS=1" "CHKUSERIGCATIS=0" "CHKUSEXMLRPCIS=0" "HAMRIGNAME=NET rigctl" "HAMRIGMODEL=2" "HAMRIGDEVICE=localhost:$P_RIG_PORT")
    [[ $P_PTT == rigctld:* ]] && pairs+=("HAMLIBCMDPTT=1")
  fi
  if [[ $DRY_RUN -eq 1 ]]; then say "Would set in $file: ${pairs[*]}"; return 0; fi
  backup_file "$file"
  python3 -I - "$file" "${pairs[@]}" <<'PY'
import os, re, sys
from xml.sax.saxutils import escape
path, pairs = sys.argv[1], sys.argv[2:]
text = open(path).read() if os.path.exists(path) else '<?xml version="1.0"?>\n<FLDIGI_DEFS>\n</FLDIGI_DEFS>\n'
for p in pairs:
    tag, value = p.split("=", 1)
    new = f"<{tag}>{escape(value)}</{tag}>"
    text, n = re.subn(rf"<{tag}>.*?</{tag}>", lambda m: new, text, count=1, flags=re.S)
    if n == 0:
        text = text.replace("</FLDIGI_DEFS>", new + "\n</FLDIGI_DEFS>", 1)
os.makedirs(os.path.dirname(path), exist_ok=True)
open(path, "w").write(text)
PY
  pass "fldigi: call sign, name, grid$([[ -n $P_RIG_MODEL ]] && echo " and rig control") written."
  # PulseAudio picks fldigi's sound card from these two settings, so its menu entry sets them.
  if [[ $P_AUDIO != alsa && -n $P_CAPTURE && -f /usr/share/applications/fldigi.desktop ]]; then
    local apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
    mkdir -p "$apps"
    sed "s|^Exec=fldigi|Exec=env PULSE_SOURCE=$P_CAPTURE PULSE_SINK=$P_PLAYBACK fldigi|" /usr/share/applications/fldigi.desktop >"$apps/fldigi.desktop"
    pass "fldigi's menu entry now uses ${P_CARD:-the radio sound card}."
  fi
}

direwolf_write() {
  local file ptt="" host
  file=$(prog_conf direwolf)
  case $P_PTT in
    rigctld:*) host=${P_PTT#rigctld:}; ptt="PTT RIG 2 $host" ;;
    rts:*) ptt="PTT ${P_PTT#rts:} RTS" ;;
    dtr:*) ptt="PTT ${P_PTT#dtr:} DTR" ;;
    cm108:*) ptt="PTT CM108 ${P_PTT#cm108:}" ;;
  esac
  if [[ -z $ptt && -n $P_RIG_MODEL ]]; then ptt="PTT RIG 2 localhost:$P_RIG_PORT"; fi
  local adevice="default"
  [[ -n $P_ALSA_CARD ]] && adevice="plughw:CARD=$P_ALSA_CARD,DEV=0"
  if [[ $DRY_RUN -eq 1 ]]; then say "Would write $file for $P_CALL$P_SSID on $adevice${ptt:+, $ptt}."; return 0; fi
  backup_file "$file"
  mkdir -p "$(dirname "$file")"
  {
    echo "# Direwolf settings, written by station-setup.sh from the station profile."
    echo "# Sound card: ${P_CARD:-$adevice}. Only one program can use it at a time."
    echo "ADEVICE $adevice"
    echo "CHANNEL 0"
    echo "MYCALL $P_CALL$P_SSID"
    echo "MODEM 1200"
    if [[ -n $ptt ]]; then echo "$ptt"; else echo "# No PTT line: the radio keys by VOX."; fi
    echo "AGWPORT 8000"
    echo "KISSPORT 8001"
  } >"$file"
  local unit="$UNIT_DIR/direwolf.service"
  mkdir -p "$UNIT_DIR"
  cat >"$unit" <<UNIT
[Unit]
Description=Direwolf, the sound card TNC, for $P_CALL$P_SSID

[Service]
ExecStart=$(command -v direwolf || echo /usr/bin/direwolf) -c $file -t 0
Restart=on-failure
RestartSec=10s

[Install]
WantedBy=default.target
UNIT
  if user_services_ok; then run systemctl --user daemon-reload || true; fi
  pass "Direwolf: $P_CALL$P_SSID on $adevice${ptt:+, $ptt}, KISS on port 8001 and AGW on 8000."
  note "Direwolf does not start by itself, since it shares the sound card. Start it from its menu."
}

prog_write() {
  case $1 in
    wsjtx | js8call) wsjt_write "$1" ;;
    fldigi) fldigi_write ;;
    direwolf) direwolf_write ;;
  esac
}

prog_menu() {
  local id=$1 choice items
  while true; do
    items=(install "Install or update")
    prog_writes "$id" && items+=(write "Write its settings from the station profile")
    if [[ $id == direwolf ]]; then items+=(start "Start Direwolf" stop "Stop Direwolf"); fi
    items+=(remove "Remove it" back "Back")
    choice=$(ask_menu "$(prog_name "$id")" "Now: $(prog_status "$id")." "${items[@]}") || break
    case $choice in
      install) prog_install "$id" || true; pause ;;
      write) prog_write "$id"; pause ;;
      start) run systemctl --user start direwolf && pass "Direwolf started."; pause ;;
      stop) run systemctl --user stop direwolf && pass "Direwolf stopped."; pause ;;
      remove) prog_remove "$id"; pause ;;
      back) break ;;
    esac
  done
}

programs_menu() {
  local choice items id
  while true; do
    items=()
    for id in "${PROGRAMS[@]}"; do items+=("$id" "$(prog_name "$id"): $(prog_status "$id")"); done
    items+=(back "Back to the main menu")
    choice=$(ask_menu "More programs" "Choose a program to install it, write its settings, or remove it." "${items[@]}") || break
    [[ $choice == back ]] && break
    prog_menu "$choice"
  done
}

# Write the profile into every program that is set up from it.
apply_profile_all() {
  local id
  if [[ -f $XARA_CONF ]]; then
    xara_load_conf
    A_CALL=$P_CALL
    if [[ -n $P_CAPTURE ]]; then
      A_CAPTURE=$P_CAPTURE A_PLAYBACK=$P_PLAYBACK A_CARD_DESC=$P_CARD A_AUDIO=$P_AUDIO
    fi
    [[ -n $P_PTT ]] && A_PTT=$P_PTT
    A_DRIVE=$P_DRIVE
    xara_apply || true
  fi
  if [[ -f $PAT_CONF ]]; then
    pat_load_conf
    A_CALL=$P_CALL A_GRID=$P_GRID
    pat_apply || true
  fi
  for id in "${PROGRAMS[@]}"; do
    if prog_writes "$id" && [[ -f $(prog_conf "$id") ]]; then prog_write "$id"; fi
  done
  if [[ -f $UNIT_DIR/rigctld.service ]]; then rig_service; fi
}

profile_menu() {
  local choice ptt
  while true; do
    ptt=$(A_PTT=$P_PTT ptt_words)
    choice=$(ask_menu "Station profile" "Every program set up from the profile uses these. Choose one to change it." \
      call "Call sign: ${P_CALL:-not set}" \
      name "Name: ${P_NAME:-not set}" \
      grid "Grid square: ${P_GRID:-not set}" \
      rig "Radio for rig control: ${P_RIG_NAME:-none}" \
      sound "Sound card: ${P_CARD:-${P_CAPTURE:-not set}}" \
      keying "Keying: $ptt, drive $P_DRIVE dB" \
      ssid "Direwolf SSID: ${P_SSID:-none}" \
      apply "Update every program from the profile" \
      back "Back to the main menu") || break
    case $choice in
      call) p_call && profile_save && profile_changed ;;
      name) q_name && profile_save && profile_changed ;;
      grid) p_grid && profile_save && profile_changed ;;
      rig) q_rig && profile_save && { [[ -n $P_RIG_MODEL ]] && rig_service; profile_changed; } ;;
      sound) p_sound && profile_save && profile_changed ;;
      keying) p_keying && profile_save && profile_changed ;;
      ssid) q_ssid && profile_save && profile_changed ;;
      apply) apply_profile_all; pause ;;
      back) break ;;
    esac
  done
}

profile_changed() {
  if ask_yesno "Update the programs now?" "The station profile is saved. Update every program that is set up from it now?" yes; then
    apply_profile_all
  fi
  pause
}

rig_menu() {
  local choice
  while true; do
    choice=$(ask_menu "Rig control and clock" "Rig control: $(rig_status). Clock: $(clock_status)." \
      choose "Choose the radio again" \
      test "Test: read the radio's frequency" \
      restart "Start or restart rig control" \
      stop "Stop rig control" \
      clock "Check the clock" \
      back "Back to the main menu") || break
    case $choice in
      choose) q_rig && profile_save && rig_service; pause ;;
      test) rig_test ;;
      restart) rig_service; pause ;;
      stop) run systemctl --user stop rigctld && pass "Rig control stopped."; pause ;;
      clock) clock_check; pause ;;
      back) break ;;
    esac
  done
}

# ---------------------------------------------------------------- the station session, in tmux
# One tmux session for the station: a window for each program set up here,
# and a plain shell. Every key is Ctrl+B and then one letter, bound to a
# window's name, never to its place. The session never keys a radio and never
# connects to a rig control port: on some daemons, leaving the port unkeys the
# radio. It reads state only from the service manager, the process list and
# the socket table. Lines it prints are 40 characters or fewer.

SESSION_SOCKET="station-setup"
SESSION_TMUX_MIN="3.2"
SESSION_WINDOWS=(shell rig xara pat wsjtx js8call fldigi direwolf)
SESSION_MADE="@station_made"
SELF=""

# tmux on the session's own server. -f /dev/null: no tmux settings file is read,
# so your own tmux settings do not apply here, and your own tmux is not touched.
tmx() { tmux -L "$SESSION_SOCKET" -f /dev/null "$@"; }
# The same, for a call that changes something: a dry run shows it instead.
trun() { run tmux -L "$SESSION_SOCKET" -f /dev/null "$@"; }

# The fixed key for each window, after Ctrl+B.
session_key() {
  case $1 in
    shell) echo s ;; rig) echo r ;; xara) echo x ;; pat) echo m ;;
    wsjtx) echo w ;; js8call) echo j ;; fldigi) echo f ;; direwolf) echo a ;;
  esac
}

# What each window is, in a few words.
session_what() {
  case $1 in
    shell) echo "the shell window" ;; rig) echo "rig control" ;; xara) echo "xara, the modem" ;;
    pat) echo "Pat, Winlink email" ;; wsjtx) echo "WSJT-X, for FT8" ;; js8call) echo "JS8Call" ;;
    fldigi) echo "fldigi" ;; direwolf) echo "Direwolf, for APRS" ;;
  esac
}

# The user service behind a window, if it has one.
session_unit() {
  case $1 in rig) echo rigctld ;; xara) echo xara ;; pat) echo pat-web ;; direwolf) echo direwolf ;; esac
}

# The session is named for the station: the call sign in small letters.
session_name() {
  local n=${P_CALL,,}
  n=${n//[^a-z0-9]/-}
  printf '%s' "${n:-station}"
}

# Whether a window belongs in the session: the program was set up here.
session_wanted() {
  case $1 in
    shell) return 0 ;;
    rig) [[ -n $P_RIG_MODEL ]] ;;
    xara) [[ -f $XARA_CONF ]] && { [[ -x $BIN_DIR/xara ]] || have xara; } ;;
    pat) [[ -f $PAT_CONF ]] && pat_installed ;;
    wsjtx | js8call | fldigi | direwolf) prog_installed "$1" && [[ -f $(prog_conf "$1") ]] ;;
    *) return 1 ;;
  esac
}

session_windows_wanted() {
  local w
  for w in "${SESSION_WINDOWS[@]}"; do session_wanted "$w" && printf '%s\n' "$w"; done
  return 0
}

# The keys, one a line, key first. The same words are the notes tmux lists.
session_keys_text() {
  local w
  for w in "${SESSION_WINDOWS[@]}"; do echo "Ctrl+B then $(session_key "$w"): $(session_what "$w")."; done
  echo "Ctrl+B then l: list the windows."
  echo "Ctrl+B then k: list the keys."
  echo "Ctrl+B then n: the next window."
  echo "Ctrl+B then p: the previous window."
  echo "Ctrl+B then d: leave. It runs on."
  echo "Ctrl+B then [: read back. q ends it."
  echo "Ctrl+B twice: send Ctrl+B on."
}

session_status() {
  have tmux || { echo "tmux not installed"; return; }
  local name n
  name=$(session_name)
  if tmx has-session -t "=$name" 2>/dev/null; then
    n=$(tmx list-windows -t "=$name" -F x 2>/dev/null | wc -l)
    echo "running, $n windows"
  else
    echo "not running"
  fi
}

session_tmux_version() { tmux -V 2>/dev/null | grep -oE '[0-9]+\.[0-9]+' | head -n 1; }

# tmux-256color when this system knows it, else screen, which every system knows.
session_term() {
  if have infocmp && infocmp tmux-256color >/dev/null 2>&1; then echo tmux-256color; else echo screen; fi
}

# The bindings for one window's key. A window that is not set up still has its
# key, which says so, so the keys are the same on every station.
session_bind_window() {
  local w=$1 k
  k=$(session_key "$w")
  if session_wanted "$w"; then
    S_CMD+=(";" bind-key -N "$(session_what "$w")." -T prefix "$k" select-window -t ":=$w" '\;' display-message "Window: $w")
  else
    S_CMD+=(";" bind-key -N "$w: not set up." -T prefix "$k" display-message "No $w window. Not set up.")
  fi
}

# One window: its program is this script, showing that window.
session_add_window() {
  local name=$1 w=$2
  S_CMD+=(";" new-window -d -t "=$name:" -n "$w" bash "$SELF" "--window=$w")
  S_CMD+=(";" set-option -w -t "=$name:=$w" @station_key "$(session_key "$w")")
}

# The whole opening, as one tmux call. The session is made first, holding a
# stand-in window, so a second start is refused before anything is set. Then
# the options and keys, then the windows, which get the options. Last, a mark
# that the opening is whole.
session_opening() {
  local name=$1 w
  S_CMD=(new-session -d -s "$name" -n opening -x 80 -y 24 sleep 86400)
  local opt
  for opt in "status off" "monitor-activity off" "monitor-bell off" "monitor-silence 0" \
    "activity-action none" "bell-action none" "visual-activity off" "visual-bell off" \
    "history-limit 20000" "focus-events on" "mouse off" "escape-time 25" "remain-on-exit on" \
    "allow-rename off" "automatic-rename off" "set-titles off" "display-time 4000" "mode-keys emacs" \
    "default-terminal $(session_term)"; do
    # shellcheck disable=SC2086
    S_CMD+=(";" set-option -g $opt)
  done
  S_CMD+=(";" unbind-key -a -T root ";" unbind-key -a -T prefix)
  for w in "${SESSION_WINDOWS[@]}"; do session_bind_window "$w"; done
  S_CMD+=(";" bind-key -N "list the windows." -T prefix l list-windows -F "#{window_name}: Ctrl+B then #{@station_key}#{?window_active,. You are here,}.")
  S_CMD+=(";" bind-key -N "list the keys." -T prefix k list-keys -N -T prefix -P "Ctrl+B then ")
  S_CMD+=(";" bind-key -N "the next window." -T prefix n next-window '\;' display-message "Window: #{window_name}")
  S_CMD+=(";" bind-key -N "the previous window." -T prefix p previous-window '\;' display-message "Window: #{window_name}")
  S_CMD+=(";" bind-key -N "leave. It runs on." -T prefix d detach-client)
  S_CMD+=(";" bind-key -N "read back. q ends it." -T prefix "[" copy-mode)
  S_CMD+=(";" bind-key -N "send Ctrl+B on." -T prefix C-b send-prefix)
  while IFS= read -r w; do session_add_window "$name" "$w"; done < <(session_windows_wanted)
  S_CMD+=(";" kill-window -t "=$name:=opening")
  S_CMD+=(";" select-window -t "=$name:=shell")
  S_CMD+=(";" set-option -t "=$name" "$SESSION_MADE" 1)
}

# What keeps running outside the session: services and programs. Says nothing
# about what it cannot read.
session_running_report() {
  local w unit p any=0
  for w in rig xara pat direwolf; do
    unit=$(session_unit "$w")
    if systemctl --user is-active --quiet "$unit" 2>/dev/null; then
      any=1
      case $w in
        xara | direwolf) say "Running: $unit. It can transmit." ;;
        *) say "Running: $unit." ;;
      esac
    fi
  done
  for p in wsjtx js8call fldigi; do
    if session_proc_running "$p"; then any=1; say "Running: $(prog_short "$p"). It can transmit."; fi
  done
  [[ $any -eq 1 ]] || say "No radio program is running."
  return 0
}

# Ask tmux whether a session is whole. A session without the mark was left half made.
session_made() { [[ $(tmx show-options -q -v -t "=$1" "$SESSION_MADE" 2>/dev/null) == 1 ]]; }

# On going back to a session: start again any window whose program ended, and
# add a window for a program set up since the session started.
session_refresh() {
  local name=$1 w dead have_w=" "
  while read -r w dead; do
    [[ -n $w ]] || continue
    have_w+="$w "
    if [[ $dead == 1 ]]; then
      trun respawn-window -t "=$name:=$w" && pass "The $w window started again."
    fi
  done < <(tmx list-panes -s -t "=$name" -F '#{window_name} #{pane_dead}' 2>/dev/null)
  while IFS= read -r w; do
    [[ $have_w == *" $w "* ]] && continue
    S_CMD=()
    session_add_window "$name" "$w"
    session_bind_window "$w"
    trun "${S_CMD[@]:1}" && pass "The $w window is added."
  done < <(session_windows_wanted)
  return 0
}

# Start the station session, or go back to it.
session_open() {
  local name ver w out
  if [[ -n ${TMUX:-} ]]; then
    if [[ ${TMUX%%,*} == */$SESSION_SOCKET ]]; then note "You are in the station session."
    else fail "Inside tmux. Leave it first."; fi
    return 1
  fi
  if ! have tmux; then
    fail "tmux is not installed."
    say "The session needs tmux. Install it?"
    # shellcheck disable=SC2046
    pkg_install $(sys_pkgs tmux) || true
    if ! have tmux; then
      [[ $DRY_RUN -eq 1 ]] || return 1
      note "A dry run goes on without tmux."
    fi
  fi
  if have tmux; then
    ver=$(session_tmux_version)
    if [[ -z $ver ]]; then note "tmux version not understood."
    elif ! ver_ge "$ver" "$SESSION_TMUX_MIN"; then fail "tmux $ver is too old. It needs $SESSION_TMUX_MIN."; return 1
    fi
  fi
  name=$(session_name)
  if have tmux && tmx has-session -t "=$name" 2>/dev/null; then
    note "The session was up already."
    if ! session_made "$name"; then
      fail "The session is half made."
      say "Close it with --session-close."
      return 1
    fi
    session_refresh "$name"
  else
    session_opening "$name"
    if [[ $DRY_RUN -eq 1 ]]; then
      trun "${S_CMD[@]}"
    elif ! out=$(tmx "${S_CMD[@]}" 2>&1); then
      if [[ $out == *"duplicate session"* ]]; then
        note "The session was up already."
      else
        fail "The session did not start."
        [[ -n $out ]] && say40 "tmux said: $out"
        return 1
      fi
    else
      log "run: tmux -L $SESSION_SOCKET -f /dev/null ${S_CMD[*]}"
      # The line a window shows when its program ends. tmux 3.4 and newer know it;
      # an older tmux shows its own line instead.
      tmx set-option -g remain-on-exit-format "Note: #{window_name} window ended." 2>/dev/null || true
      pass "The session started."
      say "Its name is $name."
    fi
    while IFS= read -r w; do say "$w: Ctrl+B then $(session_key "$w")."; done < <(session_windows_wanted)
  fi
  if [[ ! -t 0 || ! -t 1 ]]; then
    note "No terminal here to join it."
    return 0
  fi
  say "Ctrl+B then k lists the keys."
  say "Ctrl+B then d leaves. It runs on."
  trun attach-session -t "=$name" || true
  [[ $DRY_RUN -eq 1 ]] && return 0
  session_left "$name"
}

# Said after you leave the session, so nothing runs on unseen.
session_left() {
  local name=$1
  if tmx has-session -t "=$1" 2>/dev/null; then
    note "You left. The session runs on."
  else
    note "The session is closed."
  fi
  session_running_report
  say "Back in: station-setup.sh --session"
}

# A program in a window that is not a shell, or this script showing a window.
session_busy() {
  local name=$1 w cmd dead sh
  sh=$(basename "${SHELL:-bash}")
  while read -r w cmd dead; do
    [[ $dead == 1 || $w == opening ]] && continue
    case $cmd in bash | sh | dash | zsh | fish | "$sh") ;; *) printf '%s %s\n' "$w" "$cmd" ;; esac
  done < <(tmx list-panes -s -t "=$name" -F '#{window_name} #{pane_current_command} #{pane_dead}' 2>/dev/null)
}

# Close the session. Refused while a window runs a program other than a shell,
# since closing would hang it up. Services and programs started from a window
# run on, and are named.
session_close() {
  local name busy w cmd
  have tmux || { note "tmux is not installed. No session."; return 0; }
  name=$(session_name)
  if ! tmx has-session -t "=$name" 2>/dev/null; then
    note "No station session is running."
    return 0
  fi
  busy=$(session_busy "$name")
  if [[ -n $busy ]]; then
    while read -r w cmd; do fail "$w window runs ${cmd:0:10}."; done <<<"$busy"
    note "Nothing was closed. End it first."
    return 1
  fi
  trun kill-session -t "=$name" || { fail "The session did not close."; return 1; }
  pass "The station session is closed."
  session_running_report
}

# ---------------------------------------------------------------- inside the session's windows

session_proc_running() { pgrep -x -u "$(id -u)" -- "$1" >/dev/null 2>&1; }

# Say a line from outside, such as a log line, in pieces of 40 or fewer.
say40() { printf '%s\n' "$*" | fold -s -w 40 | sed -e 's/ *$//'; log "$*"; }

# A port this computer listens on, read from the socket table. Nothing connects to it.
session_listening() { ss -ltn 2>/dev/null | awk '{print $4}' | grep -qE "[:.]$1\$"; }

# Programs that use the radio's sound card, other than the one named.
session_sound_users() {
  local self=$1 p
  for p in xara direwolf; do
    [[ $p == "$self" ]] && continue
    systemctl --user is-active --quiet "$p" 2>/dev/null && echo "$p"
  done
  for p in wsjtx js8call fldigi; do
    [[ $p == "$self" ]] && continue
    session_proc_running "$p" && prog_short "$p"
  done
  return 0
}

session_window_head() {
  [[ -t 1 ]] && have clear && clear
  say "$1 window: $(session_what "$1")."
  say "Checked at $(date +%H:%M)."
}

session_window_foot() {
  say "Enter: check again."
  say "Ctrl+B then l: the windows."
}

# A window for a service: its state from the service manager, and its log.
session_show_service() {
  local w=$1 unit state port
  unit=$(session_unit "$w")
  session_window_head "$w"
  if ! user_services_ok; then
    note "No user services here."
    say "Its state cannot be read."
  else
    state=$(systemctl --user is-active "$unit" 2>/dev/null || true)
    case $state in
      active) pass "$unit is running." ;;
      inactive) note "$unit is stopped." ;;
      failed) fail "$unit has failed." ;;
      activating | reloading) note "$unit is starting." ;;
      *) note "$unit: state not known." ;;
    esac
  fi
  case $w in
    rig)
      say40 "Radio: ${P_RIG_NAME:-not chosen}"
      if session_listening "$P_RIG_PORT"; then say "Port $P_RIG_PORT is open."; else say "Port $P_RIG_PORT is not open."; fi
      say "It never transmits by itself." ;;
    xara)
      say40 "xara: $(xara_status)"
      if session_listening 8300; then say "Port 8300 is open."; else say "Port 8300 is not open."; fi
      [[ $state == active ]] && note "xara can transmit while it runs." ;;
    pat)
      port=$(grep -oE 'localhost:[0-9]+' "$UNIT_DIR/pat-web.service" 2>/dev/null | head -n 1 || true)
      if [[ -n $port ]]; then say "Web page: http://$port"; else say "Pat's web page is off."; fi
      say40 "Pat: $(pat_status)"
      say "Pat sends only when you connect." ;;
    direwolf)
      if session_listening 8001; then say "KISS port 8001 is open."; else say "KISS port 8001 is not open."; fi
      if [[ $state == active ]]; then note "Direwolf can transmit."
      else say "To start it, use the setup's menu."; fi ;;
  esac
  if user_services_ok; then
    say "Its log, newest last:"
    local line n=0
    while IFS= read -r line; do say40 "$line"; n=$((n + 1)); done < <(journalctl --user -u "$unit" -n 4 --no-pager -o cat 2>/dev/null || true)
    [[ $n -gt 0 ]] || say "Nothing in its log."
  fi
  session_window_foot
}

# A window for a desktop program: whether it runs, and a way to start it.
session_show_gui() {
  local w=$1
  session_window_head "$w"
  if ! prog_installed "$w"; then
    note "$(prog_short "$w") is not installed."
  elif session_proc_running "$w"; then
    pass "$(prog_short "$w") is running."
    say "Use it in its own desktop window."
    say "Close it there, not from here."
  else
    note "$(prog_short "$w") is not running."
    say "s, then Enter: start it."
  fi
  if [[ -n $P_RIG_MODEL ]] && user_services_ok && ! systemctl --user is-active --quiet rigctld 2>/dev/null; then
    note "Rig control is stopped."
  fi
  session_window_foot
}

# Start a desktop program, detached, so it runs on when the session closes.
session_start_gui() {
  local w=$1 users u envs=() logf
  prog_installed "$w" || { note "$(prog_short "$w") is not installed."; return 0; }
  if session_proc_running "$w"; then note "$(prog_short "$w") is running already."; return 0; fi
  if [[ -z ${DISPLAY:-} && -z ${WAYLAND_DISPLAY:-} ]]; then
    fail "No desktop here to show it."
    say "Start it from the desktop instead."
    return 0
  fi
  users=$(session_sound_users "$w")
  if [[ -n $users ]]; then
    while IFS= read -r u; do note "$u may hold the sound card."; done <<<"$users"
    ask_yesno "Start anyway?" "Start anyway?" no || { say "Not started."; return 0; }
  fi
  if [[ $w == fldigi && $P_AUDIO != alsa && -n $P_CAPTURE ]]; then
    envs=(env "PULSE_SOURCE=$P_CAPTURE" "PULSE_SINK=$P_PLAYBACK")
  fi
  logf="$LOG_DIR/$w-$(date +%Y%m%d-%H%M%S).log"
  log "start: ${envs[*]} $w"
  if have setsid; then
    setsid -f "${envs[@]}" "$w" >"$logf" 2>&1 </dev/null
  else
    nohup "${envs[@]}" "$w" >"$logf" 2>&1 </dev/null &
    disown || true
  fi
  sleep 2
  if session_proc_running "$w"; then pass "$(prog_short "$w") started."
  else fail "$(prog_short "$w") did not start."; say40 "Its log is in $LOG_DIR."; fi
  return 0
}

session_window_shell() {
  say "The shell window: a plain shell."
  say "Ctrl+B then l: the windows."
  say "Ctrl+B then k: the keys."
  exec "${SHELL:-/bin/bash}"
}

# The program of each window but the shell. It prints only when it starts and
# when you press Enter, so nothing speaks by itself.
session_window() {
  local w=$1 kind reply rc
  case $w in
    shell) session_window_shell ;;
    rig | xara | pat | direwolf) kind=service ;;
    wsjtx | js8call | fldigi) kind=gui ;;
    *) fail "No window is called ${w:0:12}."; return 2 ;;
  esac
  # Ctrl+C here only draws the window again.
  trap ':' INT
  while true; do
    "session_show_$kind" "$w"
    reply=""
    read -r -p "Choice, then Enter: " reply || { rc=$?; (( rc > 128 )) && continue; return 0; }
    case ${reply,,} in
      s) [[ $kind == gui ]] && session_start_gui "$w" && read -r -p "Enter: go on. " _ || true ;;
    esac
  done
}

session_menu() {
  local choice
  while true; do
    choice=$(ask_menu "Station session" "One tmux session, with a window for each program set up here. Ctrl+B then a letter moves between them. Now: $(session_status)." \
      open "Open the session, or go back to it" \
      keys "Show the keys" \
      close "Close the session" \
      back "Back to the main menu") || break
    case $choice in
      open) [[ $UI != plain ]] && clear; session_open || true; pause ;;
      keys) session_keys_text >"$TMP_DIR/keys.txt"; show_file "The session's keys" "$TMP_DIR/keys.txt" ;;
      close)
        if ask_yesno "Close the station session?" "Close the station session? It ends the shell and the status windows. Services, and programs you started from it, keep running." no; then
          [[ $UI != plain ]] && clear
          session_close || true
          pause
        fi ;;
      back) break ;;
    esac
  done
}

# ---------------------------------------------------------------- the main flow

# Questions for every chosen part first, then the installs, with the long
# xara build last so the rest can run unattended. Parts: xara pat rig ft8
# keyboard aprs tools.
setup_parts() {
  local parts=" $* " want_x=0 want_p=0 want_rig=0 want_session=0 progs=() id
  [[ $parts == *" session "* ]] && want_session=1
  [[ $parts == *" xara "* ]] && want_x=1
  [[ $parts == *" pat "* ]] && want_p=1
  [[ $parts == *" rig "* ]] && want_rig=1
  [[ $parts == *" ft8 "* ]] && progs+=(wsjtx js8call)
  [[ $parts == *" keyboard "* ]] && progs+=(fldigi)
  [[ $parts == *" aprs "* ]] && progs+=(direwolf)
  [[ $parts == *" tools "* ]] && progs+=(chirp cqrlog gpredict qsstv)
  local need_grid=0 need_name=0 need_sound=0 need_ssid=0
  [[ " ${progs[*]} " == *" wsjtx "* || " ${progs[*]} " == *" fldigi "* ]] && need_grid=1
  [[ " ${progs[*]} " == *" fldigi "* ]] && need_name=1
  [[ " ${progs[*]} " =~ \ (wsjtx|fldigi|direwolf)\  ]] && need_sound=1
  [[ " ${progs[*]} " == *" direwolf "* ]] && need_ssid=1

  bootstrap_tools

  # hamlib's list of radios is needed for the rig question.
  if [[ $want_rig -eq 1 ]] && ! have rigctl; then
    show_msg "Rig control" "First, hamlib, the rig control library, so its list of radios is here for the questions."
    # shellcheck disable=SC2046
    pkg_install $(sys_pkgs hamlib) || want_rig=0
    if [[ $want_rig -eq 1 ]] && ! have rigctl; then
      note "hamlib's list of radios is not here, so rig control is skipped for now. Choose it from the menu later."
      want_rig=0
    fi
  fi

  # The questions.
  XARA_CALL=""
  WITH_XARA=$want_x
  if [[ $want_x -eq 1 ]]; then
    xara_ask_phase || { WITH_XARA=0; note "Setup stopped at xara's questions."; return 1; }
    XARA_CALL=$A_CALL
    profile_from_answers
  fi
  if [[ $want_p -eq 1 ]]; then
    pat_ask_phase || { WITH_XARA=0; note "Setup stopped at Pat's questions."; return 1; }
    profile_from_answers
  fi
  WITH_XARA=0
  if [[ $want_rig -eq 1 ]]; then q_rig || { note "Setup stopped at the rig question."; return 1; }; fi
  if (( ${#progs[@]} )); then
    profile_fill "$need_grid" "$need_name" "$need_sound" "$need_ssid" || { note "Setup stopped at the station questions."; return 1; }
  fi
  profile_save

  # The installs.
  [[ $UI != plain ]] && clear
  install_tools "$want_x" "$want_p" || { note "The tools were not installed."; return 1; }
  if [[ $want_rig -eq 1 ]]; then rig_service; fi
  if [[ $want_p -eq 1 ]]; then pat_install_phase || note "Pat's part did not finish. Run the setup again and choose Pat."; fi
  if (( ${#progs[@]} )); then
    prog_install "${progs[@]}" || true
    for id in "${progs[@]}"; do
      if prog_writes "$id" && { prog_installed "$id" || [[ $DRY_RUN -eq 1 ]]; }; then prog_write "$id"; fi
    done
  fi
  if [[ " ${progs[*]} " == *" wsjtx "* ]]; then clock_check; fi
  if [[ $want_session -eq 1 ]]; then
    if have tmux; then pass "tmux is installed, for the station session."
    else
      # shellcheck disable=SC2046
      pkg_install $(sys_pkgs tmux) || note "tmux did not install. The session needs it."
    fi
    note "To open the session: station-setup.sh --session, or the menu."
  fi
  if [[ $want_x -eq 1 ]]; then
    show_msg "Building xara" "Now the long part: downloading and building xara. It takes several minutes, and needs nothing from you until it is done."
    xara_install_phase || note "xara's part did not finish. Run the setup again and choose xara."
  fi
  return 0
}

choose_parts() {
  local picks parts
  picks=$(ask_checklist "What to set up" "Choose what to install and set up. Space ticks or unticks; Enter goes on." \
    xara "xara, the VARA-compatible modem" ON \
    pat "Pat, the Winlink email program" ON \
    rig "Rig control with hamlib, for CAT" OFF \
    ft8 "WSJT-X and JS8Call, for FT8 and JS8" OFF \
    keyboard "fldigi, flrig and flmsg, for keyboard modes" OFF \
    aprs "Direwolf, for APRS and packet" OFF \
    tools "CHIRP, CQRLog, gpredict and QSSTV" OFF \
    session "The station session, in tmux" OFF) || return 1
  parts=$(tr '\n' ' ' <<<"$picks")
  if [[ -z ${parts// /} ]]; then
    note "Nothing chosen."
    return 1
  fi
  # shellcheck disable=SC2086
  setup_parts $parts
}

first_run() {
  show_msg "Welcome" "Welcome to station setup.

It installs and sets up ham radio programs on this computer:
- xara, a modem that sends data over your radio, compatible with VARA;
- Pat, the Winlink email program, which uses xara to send and fetch mail;
- if you want them: rig control, WSJT-X and JS8Call, fldigi, Direwolf, CHIRP, CQRLog, gpredict and QSSTV;
- the station session: one tmux session with a window for each program, and fixed keys to move between them.

They all share one station profile: your call sign, grid, radio and sound card, asked once.

First you choose what you want. Then it asks all its questions in one go: your call sign, your sound card, how to key the radio, your grid square. Then it installs everything. Pat asks for your Winlink password, and you pick your nearest gateway. The xara build comes last, and takes a few minutes on its own.

Have the radio plugged in and turned on. Nothing transmits until you connect by radio yourself."
  choose_parts
}

main_menu() {
  local choice xs ps n id
  while true; do
    xs=$(xara_status); ps=$(pat_status)
    n=0; for id in "${PROGRAMS[@]}"; do prog_installed "$id" && n=$((n + 1)); done
    choice=$(ask_menu "Station setup" "Choose a part to change its settings, update, start or stop it." \
      profile "Station profile: ${P_CALL:-not set}${P_GRID:+, $P_GRID}${P_CARD:+, $P_CARD}" \
      xara "xara, the modem: $xs" \
      pat "Pat, Winlink email: $ps" \
      rig "Rig control and clock: $(rig_status); clock $(clock_status)" \
      programs "More programs: $n of ${#PROGRAMS[@]} installed" \
      session "Station session in tmux: $(session_status)" \
      setup "Set up again: choose parts, all questions" \
      status "Station status" \
      report "Save a report for helpers" \
      quit "Quit") || choice=cancel
    case $choice in
      cancel)
        # Escape on the main menu asks first, so a stray key press does not end the setup.
        # Yes quits, and so does the end of plain input; No and Escape stay.
        local r=0
        ask_yesno "Quit station setup?" "Quit station setup?" yes || r=$?
        if (( r == 0 || r == 2 )); then break; fi ;;
      xara)
        if [[ -f $XARA_CONF ]]; then xara_load_conf; xara_menu
        else setup_parts xara || true; pause; fi ;;
      pat)
        find_pat
        if [[ -f $PAT_CONF && -n $PAT ]]; then pat_load_conf; pat_menu
        else setup_parts pat || true; pause; fi ;;
      profile) profile_menu ;;
      rig)
        if [[ -n $P_RIG_MODEL ]]; then rig_menu
        else setup_parts rig || true; pause; fi ;;
      programs) programs_menu ;;
      session) session_menu ;;
      setup) choose_parts || true; pause ;;
      status) status_box ;;
      report) report_save ;;
      quit) break ;;
    esac
  done
}

# ---------------------------------------------------------------- go

MODE=menu
WINDOW_NAME=""
for arg in "$@"; do
  case "$arg" in
    --plain) PLAIN=1 ;;
    --dry-run) DRY_RUN=1 ;;
    --session) MODE=session ;;
    --session-close) MODE=close ;;
    # The program of a window inside the station session; not typed by hand.
    --window=*) MODE=window WINDOW_NAME=${arg#--window=} ;;
    -h | --help) usage; exit 0 ;;
    --version) echo "$APP_NAME $VERSION"; exit 0 ;;
    *) echo "Unknown option: $arg. Try --help." >&2; exit 2 ;;
  esac
done

# The session's runs keep a log of their own, apart from the setup's logs.
if [[ $MODE != menu ]]; then
  LOG="$LOG_DIR/session-$(date +%Y%m%d).log"
  SELF=$(readlink -f -- "$0" 2>/dev/null || printf '%s' "$0")
fi
# Inside a window: plain words, no colors, nothing to choose from a menu.
[[ $MODE == window ]] && PLAIN=1

if [[ $EUID -eq 0 ]]; then
  echo "Run this as your normal user, not root. It asks for sudo when it needs it." >&2
  exit 1
fi

detect_os
[[ -d $HOME/.cargo/bin ]] && PATH="$HOME/.cargo/bin:$PATH"

mkdir -p "$LOG_DIR"
TMP_DIR="$(mktemp -d)"
trap cleanup EXIT

# Colors for the terminal parts, off with --plain, NO_COLOR or a non-terminal.
if [[ $PLAIN -eq 0 && -z "${NO_COLOR:-}" && -t 1 ]] && have tput && [[ $(tput colors 2>/dev/null || echo 0) -ge 8 ]]; then
  C_CYAN="$(tput setaf 6)" C_YEL="$(tput setaf 3)" C_GRN="$(tput setaf 2)"
  C_RED="$(tput setaf 1)" C_MAG="$(tput setaf 5)" C_BOLD="$(tput bold)" C_OFF="$(tput sgr0)"
fi

log "station-setup $VERSION on $OS_NAME ($OS_FAMILY), plain=$PLAIN dry_run=$DRY_RUN mode=$MODE"
profile_load

case $MODE in
  session) pick_ui; find_pat; [[ $DRY_RUN -eq 1 ]] && note "Dry run: nothing is changed."; session_open || exit 1; exit 0 ;;
  close) pick_ui; session_close || exit 1; exit 0 ;;
  window) UI=plain; find_pat; session_window "$WINDOW_NAME" || exit 1; exit 0 ;;
esac

pick_ui
[[ $UI != plain ]] && clear
banner
waterfall
[[ $DRY_RUN -eq 1 ]] && note "Dry run: nothing is changed."
pause

find_pat
if [[ -f $XARA_CONF || -f $PAT_CONF || -f $STATION_CONF ]]; then
  main_menu
else
  first_run || true
  [[ -f $XARA_CONF || -f $PAT_CONF || -f $STATION_CONF ]] && main_menu
fi
goodbye
