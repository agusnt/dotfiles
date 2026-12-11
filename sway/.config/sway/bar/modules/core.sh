#!/usr/bin/env bash
# Core helpers (sourced by ../bar.sh)

# & in replacement strings must be literal (bash 5.2 patsub_replacement)
shopt -u patsub_replacement 2>/dev/null

# Read the last available line from an fd without blocking and store it in $2
drain() {
  local -n _out=$2
  local _l
  while read -t 0 -u "$1"; do
    read -r -u "$1" _l || return
    _out=$_l
  done
}

# Spacing: between chips a gap of CHIP_GAP px (bar background, no text); inside
# a chip one space before each block and one at the end of the chip. Groups
# that are not chips end in a swaybar separator: GROUP_GAP px with the
# separator_symbol (50-bar.conf) centred in it, in the bar's separator colour.
CHIP_GAP=4
GROUP_GAP=24

# Icons outside chips: ICON_FG (bar.sh: the dimmed text colour), so the values
# read first and the icons work as labels. A block in an alert colour takes it
# for its icon too.
ICON_FG=${ICON_FG:-}

# Text needs at least this contrast with its background (WCAG ratio; 4.5 = AA
# for normal text). See readable.
MIN_CONTRAST=4.5

# readable FG BG: FG, moved towards black (on a light BG) or white (on a dark
# one) just enough to reach MIN_CONTRAST against BG; FG itself when it already
# does. Result in REPLY. Cached per pair: awk only runs the first time a pair
# shows up (the colours change only when the bar restarts).
declare -A readable_cache=()
readable() {
  REPLY=$1
  [[ $1 == '#'?????? && $2 == '#'?????? ]] || return 0
  local key=$1$2
  if [[ -z ${readable_cache[$key]:-} ]]; then
    readable_cache[$key]=$(awk -v fg="${1#\#}" -v bg="${2#\#}" -v min="$MIN_CONTRAST" '
      function hex(s, i) { return index("0123456789abcdef", substr(tolower(s), i, 1)) - 1 }
      function byte(s, i) { return hex(s, i) * 16 + hex(s, i + 1) }
      function lin(c) { c /= 255; return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ^ 2.4 }
      function lum(r, g, b) { return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b) }
      function ratio(a, b) { return a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05) }
      BEGIN {
        r = byte(fg, 1); g = byte(fg, 3); b = byte(fg, 5)
        lb = lum(byte(bg, 1), byte(bg, 3), byte(bg, 5))
        to = ratio(0, lb) > ratio(1, lb) ? 0 : 255 # black or white: whichever contrasts more
        for (s = 0; s <= 40; s++) {
          k = s / 40
          nr = int(r + (to - r) * k + 0.5); ng = int(g + (to - g) * k + 0.5); nb = int(b + (to - b) * k + 0.5)
          if (ratio(lum(nr, ng, nb), lb) >= min) break
        }
        printf "#%02x%02x%02x", nr, ng, nb
      }')
  fi
  REPLY=${readable_cache[$key]}
}

# Start a new group: group [BACKGROUND FOREGROUND]. With colours the group is a
# chip: every block of it on BACKGROUND, text and icons in FOREGROUND, a space
# at its end and a CHIP_GAP px gap after it (see bar.sh: a different colour per
# group). Without them: the bar's own colours, after a separator. chip_end
# closes the last chip of a frame.
group_start=0
group_bg=""
group_fg=""
chip_open=0
group() {
  chip_end
  group_start=1
  group_bg=${1:-}
  group_fg=${2:-}
}

chip_end() {
  ((chip_open)) || return 0
  blocks+=',{"name":"pad","full_text":" ","separator":false,"separator_block_width":'$CHIP_GAP',"background":"'$group_bg'"}'
  chip_open=0
}

# icons TEXT [COLOUR]: TEXT with every icon (private-use character: Nerd Font)
# in the icon font and size of icons.sh, so all icons are the same size
# whatever font the text falls back to, and in COLOUR. Icons listed in
# ICON_SMALL (glyphs that fill their whole cell and look bigger than the rest)
# take ICON_FONT_SMALL instead. Result in REPLY.
icons() {
  local t=$1 col=${2:-} out="" run="" font="" f c n i
  for ((i = 0; i < ${#t}; i++)); do
    c=${t:i:1}
    printf -v n '%d' "'$c"
    f=""
    if ((n >= 0xE000 && n <= 0xF8FF || n >= 0xF0000)); then
      f=normal
      [[ -n ${ICON_SMALL:-} && $ICON_SMALL == *"$c"* ]] && f=small
    fi
    if [[ $f != "$font" && -n $run ]]; then
      icon_span "$font" "$run" "$col"
      out+=$REPLY
      run=""
    fi
    font=$f
    if [[ -n $f ]]; then run+=$c; else out+=$c; fi
  done
  if [[ -n $run ]]; then
    icon_span "$font" "$run" "$col"
    out+=$REPLY
  fi
  REPLY=$out
}

# icon_span normal|small TEXT [COLOUR]: TEXT in the matching icon font. Result
# in REPLY.
icon_span() {
  if [[ $1 == small ]]; then
    REPLY="<span font='$ICON_FONT_SMALL' rise='$ICON_RISE_SMALL'${3:+ foreground='$3'}>$2</span>"
  else
    REPLY="<span font='$ICON_FONT' rise='$ICON_RISE'${3:+ foreground='$3'}>$2</span>"
  fi
}

# Append a block: add NAME TEXT [BLOCK_COLOR] [ICON_COLOR]
# The icons take ICON_COLOR, else BLOCK_COLOR, else the group's foreground
# (chips) or ICON_FG. BLOCK_COLOR (yellow, red) is only for a measurement that
# needs attention: it replaces the group's foreground for the whole block.
# WEIGHT=bold before the call sets the weight of the whole block. TIGHT=PX
# joins the block to the previous one of its group: a gap of PX px instead of
# the leading space. A block with a percentage keeps the width it has at 100%
# (the extra room after its text, so the icon stays next to what comes before)
# and the bar does not shift when a value gains or loses a digit.
blocks=""
add() {
  [[ -n $2 ]] || return
  local t=${2//[[:cntrl:]]/ }
  t=${t//&/&amp;}
  t=${t//</&lt;}
  t=${t//>/&gt;}
  # Colours of the text and the icons, readable on the chip whatever they are
  local fg=${3:-$group_fg} ic=${4:-${3:-${group_fg:-$ICON_FG}}}
  if [[ -n $group_bg ]]; then
    readable "$fg" "$group_bg"; fg=$REPLY
    readable "$ic" "$group_bg"; ic=$REPLY
  fi
  icons "$t" "$ic"
  t=$REPLY
  [[ -n ${WEIGHT:-} ]] && t="<span weight='$WEIGHT'>$t</span>"
  t=${t//\\/\\\\}
  t=${t//\"/\\\"}
  # Width at 100%: the same text with the first percentage set to 100
  local mw=""
  [[ $t =~ (^|[^0-9])([0-9]{1,2})% ]] && mw=${t/"${BASH_REMATCH[0]}"/"${BASH_REMATCH[1]}100%"}
  if ((group_start)); then
    if [[ -n $group_bg ]]; then
      chip_open=1
    elif [[ -n $blocks ]]; then
      # The separator goes after the last block of the previous group
      local sep='"separator":false,"separator_block_width":0'
      blocks=${blocks%"$sep"*}'"separator":true,"separator_block_width":'$GROUP_GAP${blocks##*"$sep"}
    fi
  fi
  local lead=" "
  if [[ -n ${TIGHT:-} ]] && ((!group_start)) && [[ -n $blocks ]]; then
    blocks=${blocks%'"separator_block_width":0'*}'"separator_block_width":'$TIGHT${blocks##*'"separator_block_width":0'}
    lead=""
  fi
  group_start=0
  blocks+=${blocks:+,}'{"name":"'$1'","full_text":"'$lead$t'","markup":"pango","separator":false,"separator_block_width":0'
  [[ -n $fg ]] && blocks+=',"color":"'$fg'"'
  [[ -n $mw ]] && blocks+=',"min_width":"'$lead$mw'"'
  ((chip_open)) && blocks+=',"background":"'$group_bg'"'
  blocks+='}'
}

# Colour for a value: heat VALUE [WARN] [CRIT] -> REPLY = none, yellow (>= WARN)
# or red (>= CRIT). Defaults to LOAD_WARN/LOAD_CRIT.
heat() {
  if (($1 >= ${3:-$LOAD_CRIT})); then
    REPLY=$RED
  elif (($1 >= ${2:-$LOAD_WARN})); then
    REPLY=$YEL
  else
    REPLY=""
  fi
}

# Same for values where low is bad (battery, signal): red at or below CRIT,
# yellow at or below WARN
heat_low() {
  if (($1 <= $3)); then
    REPLY=$RED
  elif (($1 <= $2)); then
    REPLY=$YEL
  else
    REPLY=""
  fi
}

# Optional tools, looked up once: have[NAME] is set when NAME is installed
declare -A have
for _c in notify-send pavucontrol pactl nm-connection-editor bluetoothctl makoctl fuser; do
  command -v "$_c" >/dev/null && have[$_c]=1
done
unset _c

# Desktop notification (needs libnotify-bin; silently skipped otherwise)
notify() {
  [[ -v have[notify-send] ]] && notify-send -e "$@"
}

# Track a state across calls: track KEY VALUE -> REPLY=1 if VALUE changed since
# the previous call. The first observation never counts as a change.
declare -A _state
track() {
  REPLY=0
  [[ -v _state[$1] && ${_state[$1]} != "$2" ]] && REPLY=1
  _state[$1]=$2
}

# Pick an icon by percentage: level PCT ICON... -> REPLY (icons ordered low to high)
level() {
  local p=$1
  shift
  local -a i=("$@")
  ((p < 0)) && p=0
  ((p > 100)) && p=100
  REPLY=${i[p * ${#i[@]} / 101]}
}
