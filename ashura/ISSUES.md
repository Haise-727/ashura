# Known issues

## Bugs

- Holding Super, dragging a window with the mouse, then releasing Super can
  still open search: mouse drag binds cannot cancel the tap.
- The cheatsheet's rightmost column is clipped at 1920 px wide, and it shows
  Ctrl+Super+F1 as "F&lt;Number&gt;" because it groups function keys.
- Esc does not close the cheatsheet; Super+/ or a click outside does.
- A live lofi stream shows a meaningless track length (mpv reports its buffer).
- After a crash while locked, the lock guard brings back only the focused
  monitor's workspace.

## Limits

- **Cockpit status** (CI, pull requests) needs `gh` logged in and a GitHub
  remote; other repos show only their git state. Agents are found by process
  name (claude, codex, aider, gemini, opencode and a few more) and working
  directory.
- **Dashboard calendar** is scaled down to fit beside the agenda; it is small
  at 1080p.
- **Frosted glass** measures only the first screen's wallpaper to pick how
  strong the bar's tint must be. With a second screen and a very different
  wallpaper there, its bar may be tinted more or less than it needs.
- **Music fades.** The fade before an auto-pause and after the resume uses the
  player's own volume over MPRIS. A player that does not offer it pauses and
  plays without fading.
- **Song times.** A player that reports no length (Firefox on many sites) gets
  no times and no progress in the music bars.

- **Outline transition.** It needs the BiRefNet model, downloaded on first use
  (Settings, Wallpapers, "Prepare transitions now"). Until then every change
  uses the pixel colonies.
- **Cockpit window claiming.** When a cockpit first launches and you leave it
  before a window appears, only windows that can be identified are pulled back
  into the cockpit (within 30 s):
  - `kitty-cockpit` terminals and VS Code windows whose title contains the
    repo's folder name (when that folder name is unique). With a changed
    `window.title` setting, or two repos sharing a folder name, VS Code is not
    claimed from outside the cockpit.
  - Firefox is never claimed from outside the cockpit (so a restored session or
    your own browsing is never pulled in); if you leave workspaces 101–110
    before it opens, move it in with `Ctrl+Super+Shift+D` or the overview.
- **Docker** deletes nothing (images, volumes, containers) on purpose.
- **Booru.** Danbooru answers 403 to non browser clients. Gelbooru needs an API
  key. The blacklist matches whole space separated tags, so Zerochan's multi
  word tags cannot be blocked exactly.
- **No keyboard TTY** when the keyboard has no Alt key (Ctrl+Alt+Fn cannot be
  typed). Use `sudo chvt 3` from a terminal.
- **Login picker.** qylock's `clockwork` is a folder of three themes, so the
  picker does not list it; `ninesols` has no preview image.
- **Live wallpapers** use the GPU continuously (mpvpaper or a full screen
  shader). They pause while every screen shows a fullscreen or maximized window.
- **Lyrics** depend on LRCLIB having the song; odd video titles may not match.
  They only toggle over IPC for now: `qs -c ashura ipc call lyrics toggle`.
- **Depth parallax** is switched off: the filled in background shows as smudges
  round characters. The code and `scripts/ashura/depthlayers` stay.
- **Automatic suspend** is off in `hypridle.conf` because resume hangs on the
  laptop this was built on (an NVIDIA wake bug). Turn the listener back on if
  suspend works on yours.
