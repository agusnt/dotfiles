// The theme from the native host (host.py): it sends theme.json, written by
// colors/apply.sh, when it connects and again whenever the file changes.
//
// Firefox and Thunderbird do not know the same theme keys, and an unknown one
// makes theme.update() refuse the whole theme: such a key is dropped and the
// rest tried again.

const HOST = "dotfiles_colors";

async function apply(theme) {
  for (let i = 0; i < 50; i++) {
    try {
      await browser.theme.update(theme);
      return;
    } catch (e) {
      const key = /Unexpected property "(\w+)"/.exec(String(e && e.message))?.[1];
      if (!key) {
        console.error("wallpaper-colors:", e);
        return;
      }
      for (const part of Object.values(theme)) {
        if (part && typeof part === "object") delete part[key];
      }
    }
  }
}

// Connect, and again a while after the host goes away (it exits when it
// cannot read the file, or a new apply.sh is half way through writing it)
function connect() {
  const port = browser.runtime.connectNative(HOST);
  port.onMessage.addListener((theme) => apply(theme));
  port.onDisconnect.addListener(() => setTimeout(connect, 30000));
}

connect();
