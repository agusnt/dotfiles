#!/usr/bin/python3
"""Thunderbird's coming events, for the conky panel (conky.lua: conky_events).

Reads the calendars of the Thunderbird profile in use (the one whose calendar
data changed last): the local ones (local.sqlite) and the offline copies of
the network ones (cache.sqlite, kept while "Offline support" is on).
Thunderbird keeps those files locked while it runs, so they are read from a
copy.

Prints one event per line, by start time: START END ALLDAY TITLE, tab
separated (START and END in seconds since the epoch, ALLDAY 1 or 0), for the
events not over yet that start before the end of DAYS days from today, at
most MAX. Repeating events are expanded (RRULE, RDATE, EXDATE, and moved or
cancelled occurrences). Calendars disabled or hidden in Thunderbird are left
out, and so are those named with --skip.

Usage: calendar.py [--days N] [--max N] [--skip NAME]...
Needs python3-dateutil.
"""

import argparse
import glob
import json
import os
import re
import shutil
import sqlite3
import tempfile
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo

from dateutil.rrule import rrulestr

ALLDAY, RECURS = 8, 16   # cal_events.flags
DELETED = 4              # cal_events.offline_journal: deleted while offline
DBS = ('local.sqlite', 'cache.sqlite')


def local_zone():
    try:
        return ZoneInfo(os.readlink('/etc/localtime').split('zoneinfo/', 1)[1])
    except (OSError, IndexError, ValueError, KeyError):
        return datetime.now().astimezone().tzinfo


LOCAL = local_zone()


def zone(name):
    """the zone of an event time; floating times (and unknown zones, such as
    Windows names) follow the local one"""
    if name == 'UTC':
        return timezone.utc
    try:
        return ZoneInfo(name) if name and name != 'floating' else LOCAL
    except (ValueError, KeyError, OSError):
        return LOCAL


def wall(us, tz_name):
    """a stored time (microseconds; UTC, or the wall clock itself when
    floating) as a naive wall-clock time in its zone"""
    t = datetime.fromtimestamp(us / 1e6, timezone.utc)
    if not tz_name or tz_name == 'floating':
        return t.replace(tzinfo=None)
    return t.astimezone(zone(tz_name)).replace(tzinfo=None)


def epoch(naive, tz):
    return int(naive.replace(tzinfo=tz).timestamp())


def profile():
    files = [f for d in DBS for f in glob.glob(os.path.expanduser(f'~/.thunderbird/*/calendar-data/{d}*'))]
    if not files:
        return None
    return os.path.dirname(os.path.dirname(max(files, key=os.path.getmtime)))


def calendars(prof):
    """{id: name} of every calendar, and the ids of those that are off"""
    names, prefs = {}, {}
    try:
        with open(os.path.join(prof, 'prefs.js'), encoding='utf-8', errors='replace') as f:
            text = f.read()
    except OSError:
        return names, set()
    for cid, key, value in re.findall(r'user_pref\("calendar\.registry\.([^."]+)\.([^"]+)", (.*)\);', text):
        prefs.setdefault(cid, {})[key] = value
    off = set()
    for cid, p in prefs.items():
        try:
            names[cid] = json.loads(p.get('name', '""'))
        except ValueError:
            names[cid] = ''
        if p.get('disabled') == 'true' or p.get('calendar-main-in-composite') == 'false':
            off.add(cid)
    return names, off


def dates(line, tz):
    """RDATE / EXDATE values as naive wall-clock times in the event's zone"""
    head, _, values = line.partition(':')
    m = re.search(r';TZID=([^;:]+)', head)
    out = []
    for v in values.split(','):
        v = v.strip()
        if re.fullmatch(r'\d{8}', v):
            out.append(datetime.strptime(v, '%Y%m%d'))
            continue
        d = datetime.strptime(v[:15], '%Y%m%dT%H%M%S')
        if v.endswith('Z'):
            d = d.replace(tzinfo=timezone.utc)
        elif m:
            d = d.replace(tzinfo=zone(m.group(1)))
        else:
            out.append(d)  # floating
            continue
        out.append(d.astimezone(tz).replace(tzinfo=None))
    return out


def rule(line, tz):
    """an RRULE line with its UTC UNTIL moved to the event's wall clock (the
    expansion is done on naive times)"""
    def until(m):
        d = datetime.strptime(m.group(1), '%Y%m%dT%H%M%S').replace(tzinfo=timezone.utc)
        return 'UNTIL=' + d.astimezone(tz).strftime('%Y%m%dT%H%M%S')
    return re.sub(r'UNTIL=(\d{8}T\d{6})Z', until, line)


def events(db, names, off, skip, start, end):
    """(start, end, allday, title) of the events of db between start and end
    (aware datetimes)"""
    rows = db.execute(
        'SELECT cal_id, id, title, flags, ical_status, event_start, event_end, event_start_tz,'
        ' recurrence_id, recurrence_id_tz, offline_journal FROM cal_events')
    masters, moved = [], {}
    for r in rows:
        cal, item, status, journal = r[0], r[1], r[4], r[10]
        if cal in off or names.get(cal) in skip or journal == DELETED or r[5] is None:
            continue
        if r[8] is not None:  # one occurrence of a repeating event, changed
            moved.setdefault((cal, item), []).append(r)
        else:
            masters.append(r)

    recur = {}
    for cal, item, line in db.execute('SELECT cal_id, item_id, icalString FROM cal_recurrence'):
        recur.setdefault((cal, item), []).append(line.strip())

    out = []

    def keep(s, e, allday, title, status):
        if status != 'CANCELLED' and e > start.timestamp() and s < end.timestamp():
            out.append((s, max(e, s), allday, title or '(no title)'))

    for cal, item, title, flags, status, s_us, e_us, tz_name, *_ in masters:
        allday = bool((flags or 0) & ALLDAY)
        tz = LOCAL if allday else zone(tz_name)
        s, e = wall(s_us, tz_name), wall(e_us or s_us, tz_name)
        if not (flags or 0) & RECURS:
            keep(epoch(s, tz), epoch(e, tz), allday, title, status)
            continue
        # Repeating: every occurrence in the window, but those moved or removed
        lasts = e - s
        rules, extra, skipped = [], [], set()
        for line in recur.get((cal, item), []):
            kind = line.split(':', 1)[0].split(';', 1)[0]
            if kind == 'RRULE':
                rules.append(rule(line, tz))
            elif kind == 'RDATE':
                extra += dates(line, tz)
            elif kind == 'EXDATE':
                skipped.update(dates(line, tz))
        for r in moved.get((cal, item), []):
            skipped.add(wall(r[8], r[9]) if not allday else wall(r[8], 'floating'))
        lo = start.astimezone(tz).replace(tzinfo=None) - lasts - timedelta(days=1)
        hi = end.astimezone(tz).replace(tzinfo=None)
        when = list(extra)
        for text in rules:
            try:
                when += rrulestr(text, dtstart=s).between(lo, hi, inc=True)
            except (ValueError, TypeError):
                pass
        if not rules and not extra:
            when.append(s)
        for w in set(when):
            if w in skipped or w.replace(hour=0, minute=0, second=0) in skipped and allday:
                continue
            keep(epoch(w, tz), epoch(w + lasts, tz), allday, title, status)

    # The changed occurrences, as they are now
    for rs in moved.values():
        for r in rs:
            allday = bool((r[3] or 0) & ALLDAY)
            tz = LOCAL if allday else zone(r[7])
            keep(epoch(wall(r[5], r[7]), tz), epoch(wall(r[6] or r[5], r[7]), tz), allday, r[2], r[4])
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--days', type=int, default=7)
    ap.add_argument('--max', type=int, default=5)
    ap.add_argument('--skip', action='append', default=[])
    a = ap.parse_args()

    prof = profile()
    if not prof:
        return
    names, off = calendars(prof)
    now = datetime.now(LOCAL)
    start = now
    end = now.replace(hour=0, minute=0, second=0, microsecond=0) + timedelta(days=a.days)

    found = set()
    with tempfile.TemporaryDirectory(prefix='conky-calendar.') as tmp:
        for name in DBS:
            src = os.path.join(prof, 'calendar-data', name)
            if not os.path.exists(src):
                continue
            dst = os.path.join(tmp, name)
            try:
                shutil.copyfile(src, dst)
                if os.path.exists(src + '-wal'):
                    shutil.copyfile(src + '-wal', dst + '-wal')
                db = sqlite3.connect(dst)
                found.update(events(db, names, off, set(a.skip), start, end))
                db.close()
            except (OSError, sqlite3.Error):
                continue

    for s, e, allday, title in sorted(found)[:a.max]:
        title = ' '.join(title.split())
        print(f'{s}\t{e}\t{int(allday)}\t{title}')


if __name__ == '__main__':
    main()
