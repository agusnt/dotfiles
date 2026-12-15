#!/usr/bin/python3
"""Peek at the conky panels: move the windows off them, or hide them.

conky sits on the desktop, under the windows (a layer-shell surface on the
bottom layer, which conky does not let change). Run once, this clears the
panels and waits: the tiled windows make room beside them (outer gaps on
the left and the right as wide as the panels, so the apps stay in sight and
show the mode is on), and a window still over a panel (floating, or
fullscreen) becomes fully transparent (sway's opacity). Everything comes back
when it is run again, or as soon as anything changes in sway: the focus, the
workspace, a window opened, closed, moved or made fullscreen. So a window is
never left hidden by mistake.

The gaps are set for all workspaces (sway can only set them by name for the
focused one, and the focus may have moved when they are put back), and
smart_gaps, which drops them on a lone window, is off meanwhile; on exit
the outer gaps go back to 0 and smart_gaps on, as in 10-looks.conf.

Where the panels are comes from conky itself: each writes
$XDG_RUNTIME_DIR/conky-panel-NAME ("ANCHOR GAP_X GAP_Y WIDTH HEIGHT [OUTPUT]",
ANCHOR top_left or top_right; see conky/conky.lua). OUTPUT is there when
conky/panels.sh started the panel; without it the panel is looked for on
every output. Without those files (conky not running) nothing happens.

Bound to $mod+Shift+i (config.d/30-keys.conf).
"""

import glob
import os
import signal
import sys
import time

import i3ipc

RUN = os.environ.get('XDG_RUNTIME_DIR', '/tmp')
PANELS = os.path.join(RUN, 'conky-panel-*')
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


def panels():
    """[(anchor, gap_x, gap_y, width, height, output or None)] of the panels"""
    found = []
    for path in glob.glob(PANELS):
        try:
            with open(path) as f:
                anchor, *rest = f.read().split()
            gap_x, gap_y, w, h = (int(n) for n in rest[:4])
            output = rest[4] if len(rest) > 4 else None
        except (OSError, ValueError):
            continue
        if anchor in ('top_left', 'top_right') and h > 0:
            found.append((anchor, gap_x, gap_y, w, h, output))
    return found


def sides(ipc, geoms):
    """outer gaps (left, right) that keep the tiling clear of the panels:
    each panel's width and twice its gap from the edge, so a window stands
    as far from it as the panel from the edge"""
    names = {o.name for o in ipc.get_outputs() if o.active}
    left = right = 0
    for anchor, gap_x, _gap_y, w, _h, output in geoms:
        if output and output not in names:
            continue
        if anchor == 'top_left':
            left = max(left, w + 2 * gap_x)
        else:
            right = max(right, w + 2 * gap_x)
    return left, right


def overlaps(a, b):
    ax, ay, aw, ah = a
    bx, by, bw, bh = b
    return ax < bx + bw and bx < ax + aw and ay < by + bh and by < ay + ah


def windows(con):
    """every window (view) under con, tiled or floating"""
    for child in con.nodes + con.floating_nodes:
        if child.nodes or child.floating_nodes:
            yield from windows(child)
        elif child.type in ('con', 'floating_con') and (child.pid or child.window):
            yield child


def covering(ipc, geoms):
    """visible windows over a panel, on any output"""
    areas = []
    for out in ipc.get_outputs():
        if not out.active:
            continue
        r = out.rect
        for anchor, gap_x, gap_y, w, h, output in geoms:
            if output and output != out.name:
                continue
            x = r.x + gap_x if anchor == 'top_left' else r.x + r.width - gap_x - w
            areas.append((x, r.y + gap_y, w, h))
    visible = {ws.name for ws in ipc.get_workspaces() if ws.visible}
    found = []
    for ws in ipc.get_tree().workspaces():
        if ws.name not in visible:
            continue
        for win in windows(ws):
            r = win.rect
            if getattr(win, 'visible', True) and any(overlaps((r.x, r.y, r.width, r.height), a) for a in areas):
                found.append(win.id)
    return found


def main():
    pid = running()
    if pid:  # peeking already: the other instance puts the windows back
        os.kill(pid, signal.SIGTERM)
        return
    geoms = panels()
    if not geoms:
        return

    ipc = i3ipc.Connection()
    if not covering(ipc, geoms):
        return
    left, right = sides(ipc, geoms)
    ipc.command(f'smart_gaps off, gaps left all set {left}, gaps right all set {right}')
    time.sleep(0.15)  # let the windows take their new size
    hidden = covering(ipc, geoms)
    for con_id in hidden:
        ipc.command(f'[con_id={con_id}] opacity 0')
    with open(PIDFILE, 'w') as f:
        f.write(str(os.getpid()))

    done = []

    def restore(*_):
        if done:
            sys.exit(0)
        done.append(True)
        for con_id in hidden:
            ipc.command(f'[con_id={con_id}] opacity 1')  # a closed window just fails
        ipc.command('gaps left all set 0, gaps right all set 0, smart_gaps on')
        try:
            os.remove(PIDFILE)
        except OSError:
            pass
        sys.exit(0)

    signal.signal(signal.SIGTERM, restore)
    signal.signal(signal.SIGINT, restore)
    # A second connection for events: the first one is used to restore
    events = i3ipc.Connection()
    events.on(i3ipc.Event.WINDOW_FOCUS, restore)
    events.on(i3ipc.Event.WINDOW_NEW, restore)
    events.on(i3ipc.Event.WINDOW_CLOSE, restore)
    events.on(i3ipc.Event.WINDOW_MOVE, restore)
    events.on(i3ipc.Event.WINDOW_FLOATING, restore)
    events.on(i3ipc.Event.WINDOW_FULLSCREEN_MODE, restore)
    events.on(i3ipc.Event.WORKSPACE_FOCUS, restore)
    events.on(i3ipc.Event.SHUTDOWN, restore)
    try:
        events.main()
    finally:
        restore()


if __name__ == '__main__':
    main()
