#!/usr/bin/env python3
"""Native messaging host of the wallpaper-colors extension (Firefox and
Thunderbird): sends theme.json, beside this file and written by
colors/apply.sh, when the extension connects and whenever the file changes.

It looks at the file every two seconds and exits when the browser closes its
end (stdin). Messages are JSON, each after its length (4 bytes, native byte
order), as native messaging wants.
"""

import json
import os
import struct
import sys
import threading
import time

THEME = os.path.join(os.path.dirname(os.path.realpath(__file__)), 'theme.json')


def send(obj):
    data = json.dumps(obj).encode()
    sys.stdout.buffer.write(struct.pack('=I', len(data)) + data)
    sys.stdout.buffer.flush()


def watch_stdin():
    """Exit when the browser closes the connection (stdin at its end)."""
    while sys.stdin.buffer.read(4096):
        pass
    os._exit(0)


def main():
    threading.Thread(target=watch_stdin, daemon=True).start()
    last = None
    while True:
        try:
            mtime = os.stat(THEME).st_mtime_ns
            if mtime != last:
                with open(THEME) as f:
                    theme = json.load(f)
                last = mtime
                send(theme)
        except (OSError, ValueError):
            pass  # not there yet, or half written: next time
        time.sleep(2)


if __name__ == '__main__':
    main()
