#!/usr/bin/python3
"""Zen mode: what the workspace shows, centred at two thirds of the width.

Like zen mode in tmux (.tmux/zen.sh) or Neovim: when the focused workspace
shows a single pane, it floats in the middle of the workspace, two thirds as
wide and as tall as it (the bar stays clear). A pane is a lone window, or a
tabbed or stacked group whose tabs are each one window (the whole group
floats, tabs and all). Run again to put it back in the tiling.

It also goes back on its own as soon as two windows are shown side by side
or one above the other: a window tiled on the workspace beside it (opened,
or moved there), or a split inside it (a tab split in two, the group made
splith or splitv). Tabs opened, closed or switched in the group, or a change
between tabbed and stacked, leave it on; so does closing all but one window.

Why floating and not gaps: smart_gaps (10-looks.conf) drops every gap on a
lone window, and it can only be changed for all workspaces at once.

While on, the floating container carries the hidden mark _zen and this
script waits for sway events; its pid is in
$XDG_RUNTIME_DIR/sway-zen-<con_id>.pid.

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


def tiled(con):
    """the windows tiled under con (a floating group's windows are not)"""
    out = []
    for child in con.nodes:
        out += [child] if is_view(child) else tiled(child)
    return out


def is_view(con):
    return not con.nodes and bool(con.pid or con.window)


def single(con):
    """one window, maybe wrapped in containers of a single child"""
    if is_view(con):
        return True
    return len(con.nodes) == 1 and single(con.nodes[0])


def is_pane(con):
    """one window, or a tabbed/stacked group of single windows"""
    if single(con):
        return True
    if len(con.nodes) == 1:
        return is_pane(con.nodes[0])
    return con.layout in ('tabbed', 'stacked') and all(single(c) for c in con.nodes)


def pane(ws):
    """what to centre on WS: a container or window, the workspace itself when
    it is tabbed or stacked (sway wraps its children to float them), or None
    when it shows more than one pane"""
    if len(ws.nodes) == 1 and is_pane(ws.nodes[0]):
        return ws.nodes[0]
    if len(ws.nodes) > 1 and is_pane(ws):
        return ws
    return None


def marked(tree):
    found = tree.find_marked(MARK)
    return found[0] if found else None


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

    # On already: the same key puts it back
    zen = marked(tree)
    if zen and zen.workspace() and zen.workspace().id == ws.id:
        if not stop(zen.id):  # its instance is gone: undo by hand
            ipc.command(f'[con_mark="{MARK}"] unmark {MARK}, floating disable')
        return

    unit = pane(ws)
    if unit is None:
        notify('Only with a single window, or a tabbed or stacked group, on the workspace')
        return
    # Focus a window of it (the focused one when it is inside), then its
    # parents up to the pane, and float that
    leaves = [unit] if is_view(unit) else tiled(unit)
    win = focused if any(v.id == focused.id for v in leaves) else leaves[0]
    ups, con = 0, win
    while con.id != unit.id:
        con, ups = con.parent, ups + 1
    ws_id, r = ws.id, ws.rect
    # The same space above and below as between tiled windows (gaps inner)
    h = r.height - 2 * MARGIN
    # ";" and not ",": after a criteria, commands joined by "," still act on
    # the window it matched, not on the focus
    ipc.command(f'[con_id={win.id}] focus' + '; focus parent' * ups
                + f'; mark --add {MARK}, floating enable, '
                f'resize set width {int(r.width * WIDTH)} px height {h} px, move position center')
    # Terminals round their size to whole cells after the resize: centre again
    time.sleep(0.15)
    ipc.command(f'[con_mark="{MARK}"] move position center')
    # Back to the window that had the focus (focus parent left it on the group)
    ipc.command(f'[con_id={win.id}] focus')
    zen = marked(ipc.get_tree())
    if zen is None:
        return
    zen_id = zen.id
    with open(pidfile(zen_id), 'w') as f:
        f.write(str(os.getpid()))

    done = []

    def restore(*_):
        if done:
            sys.exit(0)
        done.append(True)
        # Gone already: this just fails
        ipc.command(f'[con_mark="{MARK}"] unmark {MARK}, floating disable')
        try:
            os.remove(pidfile(zen_id))
        except OSError:
            pass
        sys.exit(0)

    def check(*_):
        """still one pane, floating, alone on its workspace? if not, back"""
        con = marked(ipc.get_tree())
        if con is None or con.type != 'floating_con':
            restore()
        w = con.workspace()
        if w is None or w.id != ws_id or tiled(w) or not is_pane(con):
            restore()

    signal.signal(signal.SIGTERM, restore)
    signal.signal(signal.SIGINT, restore)
    events = i3ipc.Connection()
    for ev in (i3ipc.Event.WINDOW_NEW, i3ipc.Event.WINDOW_CLOSE, i3ipc.Event.WINDOW_MOVE,
               i3ipc.Event.WINDOW_FLOATING, i3ipc.Event.WINDOW_MARK):
        events.on(ev, check)
    # Splits and layouts change from key bindings, with no window event; the
    # binding event comes before sway runs the command: let it finish
    events.on(i3ipc.Event.BINDING, lambda *_: (time.sleep(0.05), check()))
    events.on(i3ipc.Event.SHUTDOWN, restore)
    try:
        events.main()
    finally:
        restore()


if __name__ == '__main__':
    main()
