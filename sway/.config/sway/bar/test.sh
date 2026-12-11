#!/usr/bin/env bash
# Tests for the bar: syntax, module logic with fake sysfs/state, and a smoke run
# of `bar.sh --once` with stubbed commands. Usage: bar/test.sh
dir=$(dirname "$(readlink -f "$0")")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0

check() { # check DESCRIPTION ACTUAL EXPECTED
  if [[ $2 == "$3" ]]; then
    printf 'ok    %s\n' "$1"
  else
    printf 'FAIL  %s\n      got:      %q\n      expected: %q\n' "$1" "$2" "$3"
    fail=1
  fi
}

# --- Syntax -------------------------------------------------------------
for f in "$dir"/bar.sh "$dir"/icons.sh "$dir"/modules/*.sh "$dir"/../dashboard/*.sh \
  "$dir"/../dashboard/sections/*.sh "$dir"/../lib/*.sh "$dir"/../scripts/*.sh; do
  [[ $(head -n 1 "$f") == *python* ]] && continue
  bash -n "$f" 2>"$tmp/err"
  check "syntax ${f#"$dir"/}" "$(<"$tmp/err")" ""
done

# --- Modules (run in a subshell so test state does not leak) -----------------
(
  export LC_NUMERIC=C LC_CTYPE=C.UTF-8 # as bar.sh: characters, not bytes
  RED=r GRN=g BLU=b YEL=y DIM=d
  notified=""
  . "$dir/../lib/settings.sh"
  . "$dir/icons.sh"
  for f in "$dir"/modules/*.sh; do . "$f"; done
  notify() { notified+="$*;"; }

  # add(): escaping, icons in their own font, chips
  blocks=""
  add t 'a&b "q"' ""
  check "add escapes & and quotes" "$blocks" '{"name":"t","full_text":" a&amp;b \"q\"","markup":"pango","separator":false,"separator_block_width":0}'
  blocks=""
  add t "$ICON_ETH x" "" "#f00"
  [[ $blocks == *"<span font='$ICON_FONT' rise='$ICON_RISE' foreground='#f00'>$ICON_ETH</span> x"* ]] && r=ok || r=$blocks
  check "add colours and sizes the icon" "$r" ok
  blocks=""
  group "#123456" "#0a0"
  add t "a $ICON_ETH$ICON_VPN_UP b $ICON_BT" "" ""
  [[ $blocks == *'"color":"#0a0","background":"#123456"}' ]] && r=ok || r=$blocks
  check "add: the group's chip colours" "$r" ok
  [[ $blocks == *"a <span font='$ICON_FONT' rise='$ICON_RISE' foreground='#0a0'>$ICON_ETH$ICON_VPN_UP</span> b <span font='$ICON_FONT' rise='$ICON_RISE' foreground='#0a0'>$ICON_BT</span>"* ]] && r=ok || r=$blocks
  check "add: every icon in the same font and size" "$r" ok
  ICON_SMALL=$ICON_VPN_UP icons "$ICON_ETH${ICON_VPN_UP}x"
  check "icons: ICON_SMALL glyphs in the small icon font" "$REPLY" "<span font='$ICON_FONT' rise='$ICON_RISE'>$ICON_ETH</span><span font='$ICON_FONT_SMALL' rise='$ICON_RISE_SMALL'>$ICON_VPN_UP</span>x"
  blocks="" group_start=0 group_bg="" group_fg="" chip_open=0
  group "#111111" "#222222"
  add a "x"
  add b "y"
  group "#444444" "#555555"
  add c "z"
  chip_end
  r=$(jq -c '[.[] | [.name, .full_text, .background, .separator_block_width]]' <<<"[$blocks]" 2>&1)
  check "chips: one space per block, a gap between" "$r" "[[\"a\",\" x\",\"#111111\",0],[\"b\",\" y\",\"#111111\",0],[\"pad\",\" \",\"#111111\",$CHIP_GAP],[\"c\",\" z\",\"#444444\",0],[\"pad\",\" \",\"#444444\",$CHIP_GAP]]"
  blocks="" group_start=0 group_bg="" group_fg="" chip_open=0

  # Groups without chips: swaybar's separator after the last block of a group; icons in ICON_FG unless the block has an alert colour
  ICON_FG="#888888"
  group
  add a "$ICON_ETH x"
  add b "y"
  group
  add c "$ICON_BT z" "#ff0000"
  r=$(jq -c '[.[] | [.name, .separator, .separator_block_width]]' <<<"[$blocks]" 2>&1)
  check "groups: a separator after the group, no extra block" "$r" "[[\"a\",false,0],[\"b\",true,$GROUP_GAP],[\"c\",false,0]]"
  [[ $blocks == *"foreground='#888888'>$ICON_ETH<"* && $blocks == *"foreground='#ff0000'>$ICON_BT<"* ]] && r=ok || r=$blocks
  check "groups: icons dimmed, alert colour on the whole block" "$r" ok
  blocks="" group_start=0
  # Percentages keep their width at 100%; WEIGHT sets the weight of a block
  add v "$ICON_ETH 7%"
  r=$(jq -r '.min_width, .align' <<<"$blocks" 2>&1)
  check "add: width of a percentage at 100%" "$r" " <span font='$ICON_FONT' rise='$ICON_RISE' foreground='#888888'>$ICON_ETH</span> 100%
null"
  blocks=""
  add v "x 100%"
  check "add: no min_width at 100%" "$(jq -r '.min_width' <<<"$blocks")" null
  blocks=""
  WEIGHT=bold add t "12:00"
  check "add: WEIGHT" "$(jq -r '.full_text' <<<"$blocks")" " <span weight='bold'>12:00</span>"
  # TIGHT joins a block to the previous one of its group, not across groups
  blocks="" group_start=0
  group
  add a "x"
  TIGHT=4 add b "y"
  group
  TIGHT=4 add c "z"
  r=$(jq -c '[.[] | [.name, .full_text, .separator_block_width]]' <<<"[$blocks]" 2>&1)
  check "add: TIGHT" "$r" "[[\"a\",\" x\",4],[\"b\",\"y\",$GROUP_GAP],[\"c\",\" z\",0]]"
  blocks="" group_start=0 ICON_FG=""

  # readable(): contrast of text on chips
  contrast() { awk -v a="${1#\#}" -v b="${2#\#}" 'function h(s,i){return index("0123456789abcdef",substr(s,i,1))-1} function y(s,i){return h(s,i)*16+h(s,i+1)} function l(c){c/=255; return c<=0.04045?c/12.92:((c+0.055)/1.055)^2.4} function L(s){return 0.2126*l(y(s,1))+0.7152*l(y(s,3))+0.0722*l(y(s,5))} BEGIN{x=L(a);z=L(b); r=x>z?(x+0.05)/(z+0.05):(z+0.05)/(x+0.05); print (r>=4.5)?"ok":r}'; }
  readable "#282828" "#d8a657"
  check "readable keeps a readable pair" "$REPLY" "#282828"
  for p in "#d8a657 #e78a4e" "#ea6962 #ea6962" "#ea6962 #7daea3" "#d8a657 #a9b665" "#282828 #282828"; do
    readable $p
    check "readable $p" "$(contrast "$REPLY" "${p#* }")" ok
  done

  # level()
  level 0 a b c
  check "level 0" "$REPLY" a
  level 100 a b c
  check "level 100" "$REPLY" c

  # mod_vol: icon by output device (wpctl and pactl as functions)
  declare -A have=([pactl]=1)
  sink_info="" sink_port=""
  wpctl() { case "$1" in get-volume) echo "Volume: 0.50 $muted_flag" ;; inspect) echo "$sink_info" ;; esac; }
  pactl() {
    case "$1" in
    get-default-sink) echo out1 ;;
    list) printf 'Sink #1\n\tName: out0\n\tActive Port: analog-output-headphones\nSink #2\n\tName: out1\n\tActive Port: %s\n' "$sink_port" ;;
    esac
  }
  muted_flag="" sink_port=analog-output-speaker
  mod_vol
  check "vol: speakers" "${vol%% *}" "$ICON_VOL_SPEAKER"
  sink_port=analog-output-headphones
  mod_vol
  check "vol: headphones (active port)" "${vol%% *}" "$ICON_VOL_HEADPHONES"
  muted_flag="[MUTED]"
  mod_vol
  check "vol: headphones muted" "${vol%% *}" "$ICON_VOL_HEADPHONES_MUTE"
  muted_flag="" sink_port="" sink_info='api.bluez5.address = "x" device.form-factor = "headset"'
  mod_vol
  check "vol: Bluetooth headphones" "${vol%% *}" "$ICON_VOL_HEADPHONES"
  sink_info='api.bluez5.address = "x" device.form-factor = "speaker"'
  mod_vol
  check "vol: Bluetooth speaker" "${vol%% *}" "$ICON_VOL_SPEAKER"
  unset -f wpctl pactl
  unset have

  # heat / heat_low
  heat 95
  check "heat crit" "$REPLY" "$RED"
  heat_low 20 30 15
  check "heat_low warn" "$REPLY" "$YEL"

  # mod_net from a probe line
  net_raw="1||72|enp3|Wired|no|My|SSID"
  mod_net
  check "net wifi text" "$wifi_s" "${ICON_WIFI[3]} My|SSID"
  check "net wifi info" "$wifi_info" $'My|SSID\nSignal: 72%'
  check "net eth" "$eth_s" "$ICON_ETH"
  net_raw="||0|usb0|Phone|yes|"
  mod_net
  check "net tethering" "$phone_s/$eth_s" "$ICON_PHONE/"
  net_raw="|1|0|||"
  mod_net
  check "net wifi off" "$wifi_s" "$ICON_WIFI_OFF"

  # Battery: time left / until full, full notice
  d=$tmp/bat
  mkdir "$d"
  echo 50 >"$d/capacity"
  echo Charging >"$d/status"
  echo 50000000 >"$d/energy_now"
  echo 100000000 >"$d/energy_full"
  echo 25000000 >"$d/power_now"
  bat=("$d")
  mod_battery
  check "battery until full" "$battery_info" "Charging, 50%, 2h00m until full"
  echo Discharging >"$d/status"
  mod_battery
  check "battery time left" "$battery_info" "Discharging, 50%, 2h00m left"
  echo "Not charging" >"$d/status"
  mod_battery
  check "battery plugged icon (level + bolt)" "${battery%% *}" "${ICON_BAT_CHARGING[5]}"
  echo Discharging >"$d/status"
  mod_battery
  check "battery unplugged icon" "${battery%% *}" "${ICON_BAT[5]}"
  echo "Not charging" >"$d/status"
  echo 99 >"$d/capacity"
  echo Charging >"$d/status"
  mod_battery
  echo 100 >"$d/capacity"
  echo Full >"$d/status"
  notified=""
  mod_battery
  check "battery full notice" "$notified" "Battery full You can unplug the charger;"

  # Brightness
  d=$tmp/bl
  mkdir "$d"
  echo 50 >"$d/brightness"
  echo 200 >"$d/max_brightness"
  backlights=("$d")
  mod_bright
  check "brightness" "$bright" "${ICON_BRIGHT[0]}"

  # Layout icons
  layout_raw="tabbed|splitv"
  mod_layout
  check "layout tabbed + split" "$layout" "$ICON_LAYOUT_TABS $ICON_LAYOUT_SPLITV"
  layout_raw="splith|splith"
  mod_layout
  check "layout splith" "$layout" "$ICON_LAYOUT_SPLITH"
  layout_raw="none|"
  mod_layout
  check "layout none" "$layout" ""

  # layout_probe against a fake tree: tabbed inside a vertical split
  swaymsg() {
    echo '{"layout":"splith","nodes":[{"layout":"output","nodes":[{"layout":"splitv","nodes":[{"layout":"tabbed","nodes":[{"layout":"none","focused":false,"nodes":[]},{"layout":"none","focused":true,"nodes":[]}]}]}]}]}'
  }
  check "layout_probe" "$(layout_probe)" "tabbed|splitv|0"
  unset -f swaymsg

  # Temperature notice fires once
  t_file=$tmp/temp
  temp_f=$t_file
  echo 90000 >"$t_file"
  notified=""
  mod_temp
  mod_temp
  check "temp notice once" "$notified" "-u critical High temperature CPU at 90°C;"

  # Failed units: first check is silent, a new unit notifies
  systemctl() { [[ $1 == --user ]] || printf '%s\n' "${FAILED_UNITS:-}"; }
  FAILED_UNITS=""
  notified=""
  mod_failed
  FAILED_UNITS="foo.service loaded failed failed Foo"
  mod_failed
  check "failed unit notice" "$notified" "-u critical Unit failed foo.service;"
  mod_failed
  check "failed unit not repeated" "$notified" "-u critical Unit failed foo.service;"

  # Governor
  prof_file=$tmp/profile
  echo balanced >"$prof_file"
  gov_name
  check "gov balanced" "$REPLY" balanced
  exit "$fail" # the failures recorded inside this subshell
) || fail=1

# --- Smoke test: bar.sh --once with stubbed commands -------------------------
stubs=$tmp/stubs
mkdir "$stubs"
stub() { printf '#!/bin/sh\n%s\n' "$2" >"$stubs/$1" && chmod +x "$stubs/$1"; }
stub swaymsg 'case "$*" in *subscribe*) exit 0 ;; *get_inputs*) echo "[{\"type\":\"keyboard\",\"xkb_active_layout_name\":\"English (US)\",\"xkb_layout_names\":[\"English (US)\",\"Spanish\"]}]" ;; *) echo "{\"nodes\":[]}" ;; esac'
stub nmcli 'case "$*" in *monitor*) sleep 1 ;; *"connection show"*) echo "802-11-wireless:wlan0:Home" ;; *"wifi list"*) echo "*:Home:80" ;; esac'
stub wpctl 'echo "Volume: 0.40"'
stub makoctl 'echo default'
out=$(PATH="$stubs:$PATH" XDG_RUNTIME_DIR=$tmp timeout 30 bash "$dir/bar.sh" --once 2>"$tmp/bar.err")
check "smoke: exit status" "$?" 0
check "smoke: valid JSON" "$(sed 's/,$//' <<<"$out" | jq -e 'length > 0' 2>&1)" true
check "smoke: wifi block" "$([[ $out == *'"name":"wifi"'*Home* ]] && echo yes)" yes
check "smoke: volume block" "$([[ $out == *'"name":"vol"'*40%* ]] && echo yes)" yes
check "smoke: one space between icon and percentage" "$([[ $out == *'</span> 40%'* ]] && echo yes)" yes
check "smoke: keyboard block" "$([[ $out == *'"name":"kbd"'* ]] && echo yes)" yes
check "smoke: no errors logged" "$(<"$tmp/bar.log")" ""

# --- Clicks: swaybar writes JSON with spaces after the colons ---------------
stub notify-send 'echo "$*" >>"$XDG_RUNTIME_DIR/calls"'
(
  sleep 2
  echo '['
  echo '{ "name": "battery", "button": 1, "x": 5 },'
  sleep 2
) | PATH="$stubs:$PATH" XDG_RUNTIME_DIR=$tmp timeout 5 bash "$dir/bar.sh" >/dev/null 2>&1
check "click: battery notification" "$(grep -c '^-e Battery' "$tmp/calls" 2>/dev/null)" 1

exit $fail
