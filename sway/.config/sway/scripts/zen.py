#!/usr/bin/python3
"""Zen mode: the lone window of the workspace, centred at two thirds of the width.

Like zen mode in tmux (.tmux/zen.sh) or Neovim: with a single tiled window
on the focused workspace, it floats in the middle of the workspace, two thirds
as wide and as tall as it (the bar stays clear). Run again to put it back in
the tiling. It also goes back on its own as soon as the workspace stops
having that one window: another window opens or is moved there, or this one
is closed, moved away or made tiled by hand.

Why floating and not gaps: smart_gaps (10-looks.conf) drops every gap on a
lone window, and it can only be changed for all workspaces at once.

While on, the window carries the hidden mark _zen and this script waits for
sway events; its pid is in $XDG_RUNTIME_DIR/sway-zen-<con_id>.pid.

Bound to $mod+Shift+f (config.d/30-keys.conf).
"""

import os
import signal
import subprocess
import sys
import time

import i3ipc

RUN = os.environ.get('XDG_RUNTIME_DIR', '/tmp')
MARK = '_zen'
WIDTH = 0.66  # of the workspace
MARGIN = 12  # px above and below the window, inside the workspace


def pidfile(con_id):
    return os.path.join(RUN, f'sway-zen-{con_id}.pid')


def notify(text):
    try:
        subprocess.run(['notify-send', '-u', 'low', '-a', 'sway', 'Zen', text], check=False)
    except OSError:
        pass


def views(con):
    """every window (view) under con, tiled or floating"""
    for child in con.nodes + con.floating_nodes:
        if child.nodes or child.floating_nodes:
            yield from views(child)
        elif child.type in ('con', 'floating_con') and (child.pid or child.window):
            yield child


def tiled(ws):
    return [v for v in views(ws) if v.type == 'con']


def stop(con_id):
    """ask the instance that keeps con_id centred to put it back"""
    try:
        with open(pidfile(con_id)) as f:
            os.kill(int(f.read().strip()), signal.SIGTERM)
        return True
    except (OSError, ValueError):
        return False


def main():
    ipc = i3ipc.Connection()
    tree = ipc.get_tree()
    focused = tree.find_focused()
    ws = focused.workspace() if focused else None
    if ws is None:
        return

    # On already: the same key puts the window back
    zen = [v for v in views(ws) if MARK in v.marks]
    if zen:
        if not stop(zen[0].id):  # its instance is gone: undo by hand
            ipc.command(f'[con_id={zen[0].id}] unmark {MARK}, floating disable')
        return

    windows = tiled(ws)
    if len(windows) != 1:
        notify('Only with a single tiled window on the workspace')
        return
    win, ws_id, r = windows[0], ws.id, ws.rect
    # The same space above and below as between tiled windows (gaps inner)
    h = r.height - 2 * MARGIN
    ipc.command(f'[con_id={win.id}] mark --add {MARK}, floating enable, '
                f'resize set width {int(r.width * WIDTH)} px height {h} px, move position center')
    # Terminals round their size to whole cells after the resize: centre again
    time.sleep(0.15)
    ipc.command(f'[con_id={win.id}] move position center')
    with open(pidfile(win.id), 'w') as f:
        f.write(str(os.getpid()))

    done = []

    def restore(*_):
        if done:
            sys.exit(0)
        done.append(True)
        # A closed window just makes these fail
        ipc.command(f'[con_id={win.id}] unmark {MARK}, floating disable')
        try:
            os.remove(pidfile(win.id))
        except OSError:
            pass
        sys.exit(0)

    def check(*_):
        """still a lone window, floating, on its workspace? if not, back"""
        tree = ipc.get_tree()
        con = tree.find_by_id(win.id)
        if con is None or con.type != 'floating_con' or MARK not in con.marks:
            restore()
        w = con.workspace()
        if w is None or w.id != ws_id or tiled(w):
            restore()

    signal.signal(signal.SIGTERM, restore)
    signal.signal(signal.SIGINT, restore)
    events = i3ipc.Connection()
    for ev in (i3ipc.Event.WINDOW_NEW, i3ipc.Event.WINDOW_CLOSE, i3ipc.Event.WINDOW_MOVE,
               i3ipc.Event.WINDOW_FLOATING, i3ipc.Event.WINDOW_MARK):
        events.on(ev, check)
    events.on(i3ipc.Event.SHUTDOWN, restore)
    try:
        events.main()
    finally:
        restore()


if __name__ == '__main__':
    main()
