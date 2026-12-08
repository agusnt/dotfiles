#!/usr/bin/python3
"""Dim unfocused tiling windows.

The focused window and every floating window stay opaque; all other windows
get DIM_OPACITY. The tree is recomputed on the window events that can change
that, and only the windows whose opacity differs from the last value sent get
a command. Opacity is restored on exit.
"""

import signal
import sys

import i3ipc

DIM_OPACITY = 0.90

# Window events that can change which windows are dimmed. Others (above all
# "title", sent by terminals on every prompt) are ignored.
CHANGES = ('focus', 'new', 'close', 'move', 'floating', 'fullscreen_mode')

# Last opacity sent to each window, by container id
sent = {}


def is_floating(con):
    """Return True for floating windows (automatic or user-made)."""
    return con.floating in ('auto_on', 'user_on')


def apply_opacity(ipc):
    """Set the opacity of every window according to the current focus."""
    tree = ipc.get_tree()
    focused = tree.find_focused()
    alive = set()
    for con in tree.leaves():
        keep = is_floating(con) or (focused is not None and con.id == focused.id)
        value = 1 if keep else DIM_OPACITY
        alive.add(con.id)
        if sent.get(con.id) != value:
            con.command('opacity %s' % value)
            sent[con.id] = value
    for con_id in set(sent) - alive:
        del sent[con_id]


def restore_opacity(ipc):
    """Make every window fully opaque again."""
    for con in ipc.get_tree().leaves():
        con.command('opacity 1')


def on_window(ipc, event):
    """Recompute on the events that matter."""
    if event.change in CHANGES:
        apply_opacity(ipc)


def main():
    ipc = i3ipc.Connection()

    def on_exit(*_):
        try:
            restore_opacity(ipc)
        finally:
            sys.exit(0)

    signal.signal(signal.SIGTERM, on_exit)
    signal.signal(signal.SIGINT, on_exit)

    apply_opacity(ipc)
    ipc.on(i3ipc.Event.WINDOW, on_window)
    ipc.main()  # returns when sway exits


if __name__ == '__main__':
    main()
