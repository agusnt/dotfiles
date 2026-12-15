#!/usr/bin/python3
"""Peek at the conky panels: hide every window while the keys are held.

conky sits on the desktop, under the windows (a layer-shell surface on the
bottom layer, which conky does not let change). `conky-peek.py start` makes
every window on the visible workspaces fully transparent (sway's opacity), so
only the desktop and its panels are seen, and waits; `conky-peek.py stop`
brings them back. sway runs start when $mod+Shift+i is pressed and stop when
it is released (config.d/30-keys.conf), so the windows are hidden only while
the keys are held. Without an argument it toggles.

As a safety net they also come back as soon as anything changes in sway:
the focus, the workspace, a window opened, closed, moved or made fullscreen.
So a window is never left hidden by mistake (if the release were missed).
"""

import os
import signal
import sys

import i3ipc

RUN = os.environ.get('XDG_RUNTIME_DIR', '/tmp')
PIDFILE = os.path.join(RUN, 'conky-peek.pid')


def running():
    """pid of the instance that is peeking now, if any"""
    try:
        with open(PIDFILE) as f:
            pid = int(f.read().strip())
        os.kill(pid, 0)
        return pid
    except (OSError, ValueError):
        return None


def windows(con):
    """every window (view) under con, tiled or floating"""
    for child in con.nodes + con.floating_nodes:
        if child.nodes or child.floating_nodes:
            yield from windows(child)
        elif child.type in ('con', 'floating_con') and (child.pid or child.window):
            yield child


def visible_windows(ipc):
    visible = {ws.name for ws in ipc.get_workspaces() if ws.visible}
    return [win.id for ws in ipc.get_tree().workspaces() if ws.name in visible
            for win in windows(ws)]


def start():
    if running():
        return
    ipc = i3ipc.Connection()
    hidden = visible_windows(ipc)
    if not hidden:
        return
    with open(PIDFILE, 'w') as f:
        f.write(str(os.getpid()))
    for con_id in hidden:
        ipc.command(f'[con_id={con_id}] opacity 0')

    done = []

    def restore(*_):
        if done:
            sys.exit(0)
        done.append(True)
        for con_id in hidden:
            ipc.command(f'[con_id={con_id}] opacity 1')  # a closed window just fails
        try:
            os.remove(PIDFILE)
        except OSError:
            pass
        sys.exit(0)

    signal.signal(signal.SIGTERM, restore)
    signal.signal(signal.SIGINT, restore)
    # A second connection for events: the first one is used to restore
    events = i3ipc.Connection()
    for ev in (i3ipc.Event.WINDOW_FOCUS, i3ipc.Event.WINDOW_NEW, i3ipc.Event.WINDOW_CLOSE,
               i3ipc.Event.WINDOW_MOVE, i3ipc.Event.WINDOW_FLOATING,
               i3ipc.Event.WINDOW_FULLSCREEN_MODE, i3ipc.Event.WORKSPACE_FOCUS,
               i3ipc.Event.SHUTDOWN):
        events.on(ev, restore)
    try:
        events.main()
    finally:
        restore()


def stop():
    pid = running()
    if pid:
        os.kill(pid, signal.SIGTERM)


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else ('stop' if running() else 'start')
    {'start': start, 'stop': stop}.get(what, start)()


if __name__ == '__main__':
    main()
