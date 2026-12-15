#!/usr/bin/env bash
# Check that the backups (backup.service: borgmatic, daily) are being made, and
# warn when they are not. Run by backup-check.timer (15 min after boot, then
# every 6 h).
#
# Problems looked for:
#   - no successful backup for BACKUP_WARN_H hours (the stamp backup.service
#     touches on success, the one the bar and the dashboard read);
#   - the last run of backup.service failed;
#   - a backup running for more than RUNNING_MAX_H hours (stuck);
#   - the repository cannot be read, or its newest archive is older than
#     BACKUP_WARN_H hours (in case the stamp lies);
#   - the newest archive holds fewer than MIN_FILES files (an empty backup).
# The repository is not opened while a backup runs (borg's lock).
#
# Warnings go to the desktop (notify-send) and to the apprise services of the
# borgmatic config (Telegram), only when the problems change or once a day
# while they last; a quiet note when all is well again. The result is kept in
# ~/.local/state/backup-check (first line OK or FAIL, then the problems).
#
# Usage: check.sh [-n]   (-n: print the result, warn nobody)

set -u
BACKUP_WARN_H=${BACKUP_WARN_H:-48}
RUNNING_MAX_H=${RUNNING_MAX_H:-6}
MIN_FILES=${MIN_FILES:-1000}
REMIND_H=24
state_dir=${XDG_STATE_HOME:-$HOME/.local/state}
stamp=$state_dir/backup-last-success
result=$state_dir/backup-check
config=${XDG_CONFIG_HOME:-$HOME/.config}/borgmatic/config.yaml
quiet=0
[[ ${1:-} == -n ]] && quiet=1

problems=()
now=$(date +%s)
hours() { echo $(((now - $1) / 3600)); }

# 1. The stamp
if [[ -e $stamp ]]; then
  h=$(hours "$(stat -c %Y "$stamp")")
  ((h >= BACKUP_WARN_H)) && problems+=("no successful backup for $((h / 24)) d $((h % 24)) h")
else
  problems+=("no successful backup recorded ($stamp missing)")
fi

# 2. The last run
res=$(systemctl --user show backup.service -p Result --value 2>/dev/null)
if [[ -n $res && $res != success ]]; then
  err=$(journalctl --user -u backup.service -n 200 --no-pager -o cat 2>/dev/null |
    grep -iE 'error|failed|timeout' | grep -v '^backup.service' | tail -1)
  problems+=("last backup run: $res${err:+ ($err)}")
fi

# 3. A run in progress: stuck if too long, else leave the repository alone
pid=$(pgrep -o -x borgmatic || pgrep -o -f '/usr/bin/borgmatic')
if [[ -n $pid ]]; then
  h=$(( $(ps -o etimes= -p "$pid" 2>/dev/null || echo 0) / 3600 ))
  ((h >= RUNNING_MAX_H)) && problems+=("a backup has been running for $h h")
else
  # 4. The repository: newest archive, its age and size. SIGINT, not TERM, so
  # borg lets go of the lock; stdin closed so a prompt fails instead of hanging.
  if last=$(timeout -s INT -k 10 180 borgmatic repo-list --last 1 --json </dev/null 2>/dev/null); then
    name=$(jq -r '.[0].archives[-1].name // empty' <<<"$last")
    when=$(jq -r '.[0].archives[-1].time // empty' <<<"$last")
    if [[ -z $name ]]; then
      problems+=("the repository holds no archive")
    else
      h=$(hours "$(date -d "$when" +%s)")
      ((h >= BACKUP_WARN_H)) && problems+=("newest archive ($name) is $((h / 24)) d $((h % 24)) h old")
      if info=$(timeout -s INT -k 10 300 borgmatic info --archive "$name" --json </dev/null 2>/dev/null); then
        files=$(jq -r '.[0].archives[0].stats.nfiles // 0' <<<"$info")
        ((files < MIN_FILES)) && problems+=("newest archive ($name) holds only $files files")
      else
        problems+=("could not read the newest archive ($name)")
      fi
    fi
  else
    problems+=("could not read the repository (NAS unreachable, or locked?)")
  fi
fi

# Result and warnings
if ((${#problems[@]})); then
  status=FAIL body=$(printf '%s\n' "${problems[@]}")
else
  status=OK body=""
fi
if ((quiet)); then
  echo "$status"
  [[ -n $body ]] && echo "$body"
  exit 0
fi

prev_status=OK prev_body="" prev_time=0
if [[ -r $result ]]; then
  prev_status=$(head -1 "$result")
  prev_body=$(tail -n +2 "$result")
  prev_time=$(stat -c %Y "$result")
fi

# apprise: the services of the borgmatic config (its apprise.services[].url)
apprise_urls() {
  [[ -r $config ]] || return
  python3 -I -c 'import sys, yaml
c = yaml.safe_load(open(sys.argv[1])) or {}
for s in (c.get("apprise") or {}).get("services") or []:
    if s.get("url"): print(s["url"])' "$config" 2>/dev/null
}
warn() {  # warn URGENCY TITLE BODY
  notify-send -u "$1" -a backup "$2" "$3" 2>/dev/null
  command -v apprise >/dev/null || return 0
  mapfile -t urls < <(apprise_urls)
  ((${#urls[@]})) && apprise -t "$2" -b "$3 ($(hostname))" "${urls[@]}" >/dev/null 2>&1
  return 0
}

host=$(hostname)
if [[ $status == FAIL ]]; then
  # Again only when the problems change, or once a day while they last
  if [[ $prev_status != FAIL || $body != "$prev_body" ]] || ((now - prev_time >= REMIND_H * 3600)); then
    warn critical "Backup check: problems on $host" "$body"
    printf '%s\n%s\n' "$status" "$body" >"$result"
  fi
else
  [[ $prev_status == FAIL ]] && warn low "Backup check: all well again on $host" "The backups are up to date."
  printf 'OK\n' >"$result"
fi
