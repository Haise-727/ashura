#!/usr/bin/env python3
"""Paint other apps with the wallpaper palette (generated/colors.json).

Writes, each only if the app is present:
  Luciole  ~/.config/luciole/colors.toml        (live reload)
  Firefox  userChrome.css / userContent.css     (marked block, rest of the file kept)
  VS Code  settings.json workbench.colorCustomizations (applies live)
  Spotify  spicetify theme "ashura"             (needs `spicetify apply` once; --spicetify)

Run: app_colors.py [--spicetify]. Called from applycolor.sh.
"""
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

HOME = Path.home()
STATE = Path(os.environ.get("XDG_STATE_HOME", HOME / ".local/state"))
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config"))
COLORS = STATE / "quickshell/user/generated/colors.json"

BEGIN = "/* ashura-colors begin */"
END = "/* ashura-colors end */"


def load():
    with open(COLORS) as f:
        return json.load(f)


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def alpha(h, a):
    r, g, b = rgb(h)
    return f"#{r:02x}{g:02x}{b:02x}{round(a * 255):02x}"


# How much of the wallpaper's main colour the backgrounds of Spotify, Firefox and
# Luciole take (0 = Material's neutral greys, 0.3 = loud). VS Code keeps the plain palette.
TINT = 0.18


def mix(a, b, t):
    """Give colour `a` the hue of `b`, keeping a's lightness (t = how much saturation to add)."""
    import colorsys
    ha, la, sa = colorsys.rgb_to_hls(*[x / 255 for x in rgb(a)])
    hb, _, sb = colorsys.rgb_to_hls(*[x / 255 for x in rgb(b)])
    r, g, bl = colorsys.hls_to_rgb(hb, la, sa + (min(sb, 0.7) - sa) * t * 2.2)
    return "#%02x%02x%02x" % (round(r * 255), round(g * 255), round(bl * 255))


def tinted(c):
    out = dict(c)
    for k in ("surface", "background", "surface_dim", "surface_bright", "surface_container_lowest",
              "surface_container_low", "surface_container", "surface_container_high",
              "surface_container_highest", "surface_variant"):
        if k in c:
            out[k] = mix(c[k], c["primary"], TINT)
    out["outline_variant"] = mix(c["outline_variant"], c["primary"], TINT * 1.2)
    return out


def write_if_changed(path, text):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists() and path.read_text() == text:
        return False
    path.write_text(text)
    return True


def replace_block(path, block):
    """Keep the user's own CSS; swap only our marked block."""
    path = Path(path)
    old = path.read_text() if path.exists() else ""
    pattern = re.compile(re.escape(BEGIN) + r".*?" + re.escape(END) + r"\n?", re.S)
    new_block = f"{BEGIN}\n{block}\n{END}\n"
    new = pattern.sub(lambda _: new_block, old) if pattern.search(old) else new_block + "\n" + old
    return write_if_changed(path, new)


# ---------------------------------------------------------------- Luciole
LUCIOLE_ROLES = [
    "primary", "on_primary", "primary_container", "on_primary_container",
    "secondary", "on_secondary", "secondary_container", "on_secondary_container",
    "tertiary", "on_tertiary", "tertiary_container", "on_tertiary_container",
    "error", "on_error", "error_container", "on_error_container",
    "surface", "surface_container_low", "surface_container",
    "surface_container_high", "surface_container_highest",
    "on_surface", "on_surface_variant", "outline_variant",
]


def luciole(c):
    if not shutil.which("luciole") and not (CONFIG / "luciole").exists():
        return
    lines = ["# written by ashura scripts/colors/app_colors.py", "[colors]"]
    for k in LUCIOLE_ROLES:
        lines.append(f'{k} = "{c[k]}"')
    lines += [
        f'hover = "{c["primary_container"]}"',
        f'on_hover = "{c["on_primary_container"]}"',
        'shadow = "#000000"',
        'scrim = "#000000"',
    ]
    write_if_changed(CONFIG / "luciole/colors.toml", "\n".join(lines) + "\n")
    cfg = CONFIG / "luciole/config.toml"
    if not cfg.exists():
        write_if_changed(cfg, 'schema_version = 1\n\n[browser]\ncolor_scheme = "auto"\n')


# ---------------------------------------------------------------- Firefox
def firefox(c):
    root = HOME / ".mozilla/firefox"
    ini = root / "profiles.ini"
    if not ini.exists():
        return
    # the profile the install actually opens (Install...Default=), else Profile0
    text = ini.read_text()
    m = re.search(r"^\[Install[^\]]*\]\s*\nDefault=(.+)$", text, re.M)
    prof = root / (m.group(1).strip() if m else "")
    if not m or not prof.is_dir():
        return
    css_vars = f"""
:root {{
  --ash-bg: {c['surface_container_low']};
  --ash-bar: {c['surface']};
  --ash-field: {c['surface_container_high']};
  --ash-fg: {c['on_surface']};
  --ash-fg2: {c['on_surface_variant']};
  --ash-accent: {c['primary']};
  --ash-on-accent: {c['on_primary']};
  --ash-line: {c['outline_variant']};
  --ash-sel: {c['secondary_container']};
  --ash-on-sel: {c['on_secondary_container']};
}}"""
    chrome = css_vars + """
:root {
  --toolbar-bgcolor: var(--ash-bar) !important;
  --toolbar-color: var(--ash-fg) !important;
  --toolbar-field-background-color: var(--ash-field) !important;
  --toolbar-field-color: var(--ash-fg) !important;
  --toolbar-field-focus-background-color: var(--ash-field) !important;
  --toolbar-field-focus-color: var(--ash-fg) !important;
  --toolbar-field-border-color: transparent !important;
  --toolbar-field-focus-border-color: var(--ash-accent) !important;
  --lwt-accent-color: var(--ash-bg) !important;
  --lwt-text-color: var(--ash-fg) !important;
  --tab-selected-bgcolor: var(--ash-field) !important;
  --tab-selected-textcolor: var(--ash-fg) !important;
  --tab-loading-fill: var(--ash-accent) !important;
  --sidebar-background-color: var(--ash-bg) !important;
  --sidebar-text-color: var(--ash-fg) !important;
  --arrowpanel-background: var(--ash-field) !important;
  --arrowpanel-color: var(--ash-fg) !important;
  --arrowpanel-border-color: var(--ash-line) !important;
  --urlbar-box-bgcolor: var(--ash-field) !important;
  --urlbar-box-text-color: var(--ash-fg) !important;
  --focus-outline-color: var(--ash-accent) !important;
  --button-primary-bgcolor: var(--ash-accent) !important;
  --button-primary-color: var(--ash-on-accent) !important;
}
#navigator-toolbox, #nav-bar, #TabsToolbar, #PersonalToolbar, #sidebar-box {
  background-color: var(--ash-bar) !important;
  border-color: var(--ash-line) !important;
}
.tab-background[selected] { background-color: var(--ash-field) !important; }
#urlbar[breakout][breakout-extend] > #urlbar-background {
  background-color: var(--ash-field) !important;
}
.urlbarView-row[selected], .urlbarView-row:hover {
  background-color: var(--ash-sel) !important;
  color: var(--ash-on-sel) !important;
}"""
    content = css_vars + """
@-moz-document url-prefix("about:") {
  :root {
    --in-content-page-background: var(--ash-bar) !important;
    --in-content-page-color: var(--ash-fg) !important;
    --in-content-box-background: var(--ash-field) !important;
    --in-content-primary-button-background: var(--ash-accent) !important;
    --in-content-primary-button-text-color: var(--ash-on-accent) !important;
    --in-content-accent-color: var(--ash-accent) !important;
    --in-content-border-color: var(--ash-line) !important;
    --newtab-background-color: var(--ash-bar) !important;
    --newtab-text-primary-color: var(--ash-fg) !important;
  }
}"""
    # Live browser colours: the Dynamic Theme add-on reads this file through
    # ~/.local/bin/ashura-firefox-theme-host and calls browser.theme.update().
    theme = {"colors": {
        "frame": c["surface"], "toolbar": c["surface"], "toolbar_text": c["on_surface"],
        "toolbar_field": c["surface_container_high"], "toolbar_field_text": c["on_surface"],
        "toolbar_field_highlight": "rgba(%d,%d,%d,0.35)" % rgb(c["primary"]), "toolbar_field_highlight_text": c["on_surface"],
        "toolbar_field_focus": c["surface_container_high"], "toolbar_field_text_focus": c["on_surface"],
        "toolbar_field_border": c["outline_variant"], "toolbar_field_border_focus": c["primary"],
        "toolbar_field_separator": c["outline_variant"], "toolbar_top_separator": c["surface"],
        "toolbar_bottom_separator": c["outline_variant"], "toolbar_vertical_separator": c["outline_variant"],
        "tab_selected": c["surface_container_high"], "tab_text": c["on_surface"],
        "tab_background_text": c["on_surface_variant"], "tab_line": c["primary"], "tab_loading": c["primary"],
        "icons": c["on_surface_variant"], "icons_attention": c["primary"],
        "button_background_hover": c["surface_container_highest"],
        "button_background_active": c["secondary_container"],
        "popup": c["surface_container_high"], "popup_text": c["on_surface"],
        "popup_border": c["outline_variant"], "popup_highlight": c["secondary_container"],
        "popup_highlight_text": c["on_secondary_container"],
        "sidebar": c["surface_container_low"], "sidebar_text": c["on_surface"],
        "sidebar_border": c["outline_variant"], "sidebar_highlight": c["secondary_container"],
        "sidebar_highlight_text": c["on_secondary_container"],
        "ntp_background": c["surface"], "ntp_text": c["on_surface"],
    }}
    write_if_changed(STATE / "quickshell/user/generated/firefox_theme.json", json.dumps(theme, indent=2) + "\n")
    a = replace_block(prof / "chrome/userChrome.css", chrome)
    b = replace_block(prof / "chrome/userContent.css", content)
    if a or b:
        print("firefox: userChrome shape tweaks need a restart; colours are live via Dynamic Theme", file=sys.stderr)


# ---------------------------------------------------------------- VS Code
def strip_jsonc(s):
    out, i, n, in_str = [], 0, len(s), False
    while i < n:
        ch = s[i]
        if in_str:
            out.append(ch)
            if ch == "\\":
                out.append(s[i + 1])
                i += 1
            elif ch == '"':
                in_str = False
        elif ch == '"':
            in_str = True
            out.append(ch)
        elif s.startswith("//", i):
            while i < n and s[i] != "\n":
                i += 1
            continue
        elif s.startswith("/*", i):
            i = s.index("*/", i) + 2
            continue
        else:
            out.append(ch)
        i += 1
    return re.sub(r",(\s*[}\]])", r"\1", "".join(out))


def vscode(c):
    settings = CONFIG / "Code/User/settings.json"
    if not settings.exists():
        return
    bg, bar, field = c["surface"], c["surface_container_low"], c["surface_container_high"]
    fg, fg2, acc = c["on_surface"], c["on_surface_variant"], c["primary"]
    line, sel = c["outline_variant"], c["secondary_container"]
    cust = {
        "editor.background": bg, "editor.foreground": fg,
        "editorLineNumber.foreground": c["outline"], "editorLineNumber.activeForeground": acc,
        "editorCursor.foreground": acc,
        "editor.selectionBackground": alpha(acc, 0.28),
        "editor.inactiveSelectionBackground": alpha(acc, 0.14),
        "editor.lineHighlightBackground": alpha(c["surface_container"], 0.7),
        "editorIndentGuide.background1": alpha(line, 0.6),
        "editorWidget.background": field, "editorSuggestWidget.background": field,
        "editorSuggestWidget.selectedBackground": sel,
        "activityBar.background": bar, "activityBar.foreground": acc,
        "activityBar.inactiveForeground": fg2, "activityBar.border": line,
        "activityBarBadge.background": acc, "activityBarBadge.foreground": c["on_primary"],
        "sideBar.background": bar, "sideBar.foreground": fg2, "sideBar.border": line,
        "sideBarTitle.foreground": fg, "sideBarSectionHeader.background": bar,
        "list.activeSelectionBackground": sel, "list.activeSelectionForeground": c["on_secondary_container"],
        "list.inactiveSelectionBackground": c["surface_container"],
        "list.hoverBackground": c["surface_container"], "list.focusBackground": sel,
        "titleBar.activeBackground": bar, "titleBar.activeForeground": fg,
        "titleBar.inactiveBackground": bar, "titleBar.border": line,
        "tab.activeBackground": bg, "tab.activeForeground": fg,
        "tab.inactiveBackground": bar, "tab.inactiveForeground": fg2,
        "tab.border": line, "tab.activeBorderTop": acc,
        "editorGroupHeader.tabsBackground": bar,
        "panel.background": bar, "panel.border": line,
        "panelTitle.activeForeground": fg, "panelTitle.activeBorder": acc,
        "statusBar.background": bar, "statusBar.foreground": fg2, "statusBar.border": line,
        "statusBar.noFolderBackground": bar,
        "terminal.background": bar, "terminal.foreground": fg,
        "input.background": field, "input.foreground": fg, "input.border": line,
        "inputOption.activeBorder": acc, "focusBorder": acc,
        "button.background": acc, "button.foreground": c["on_primary"],
        "button.hoverBackground": c["primary_container"],
        "badge.background": acc, "badge.foreground": c["on_primary"],
        "dropdown.background": field, "dropdown.border": line,
        "scrollbarSlider.background": alpha(c["outline"], 0.3),
        "scrollbarSlider.hoverBackground": alpha(c["outline"], 0.5),
        "progressBar.background": acc, "textLink.foreground": acc,
        "widget.shadow": "#00000066", "menu.background": field,
        "menu.selectionBackground": sel, "menu.foreground": fg,
        "peekViewEditor.background": field, "peekViewResult.background": bar,
        "breadcrumb.foreground": fg2, "breadcrumb.focusForeground": fg,
    }
    raw = settings.read_text()
    try:
        data = json.loads(strip_jsonc(raw))
    except json.JSONDecodeError:
        print("vscode: settings.json not parseable, left alone", file=sys.stderr)
        return
    if data.get("workbench.colorCustomizations") == cust and data.get("workbench.colorTheme") == "Default Dark Modern":
        return
    # Edit the text in place so comments and layout of the rest survive.
    new_val = json.dumps(cust, indent=4).replace("\n", "\n    ")
    key = re.compile(r'("workbench\.colorCustomizations"\s*:\s*)\{.*?\n    \}', re.S)
    if key.search(raw):
        raw = key.sub(lambda m: m.group(1) + new_val, raw, count=1)
    else:
        raw = re.sub(r"\{", '{\n    "workbench.colorCustomizations": ' + new_val + ",", raw, count=1)
    if "workbench.colorTheme" not in data:
        raw = re.sub(r"\{", '{\n    "workbench.colorTheme": "Default Dark Modern",', raw, count=1)
    settings.write_text(raw)


# ---------------------------------------------------------------- Spotify
def spotify_live(css):
    """Push colours into a running Spotify. Needs its debug port (127.0.0.1:9222,
    set with extra_arguments in ~/.config/spotify-launcher.conf); silently skipped if closed."""
    import base64, socket, struct, urllib.request
    try:
        pages = json.load(urllib.request.urlopen("http://127.0.0.1:9222/json", timeout=1))
        page = next(p for p in pages if p.get("type") == "page")
    except Exception:
        return
    host_path = "/" + page["webSocketDebuggerUrl"].split("/", 3)[3]
    expr = ("(()=>{let s=document.getElementById('ashura-live');if(!s){s=document.createElement('style');"
            "s.id='ashura-live';document.head.appendChild(s)}s.textContent=" + json.dumps(css.replace(";", " !important;")) + "})()")
    msg = json.dumps({"id": 1, "method": "Runtime.evaluate", "params": {"expression": expr}}).encode()
    sock = socket.create_connection(("127.0.0.1", 9222), timeout=2)
    key = base64.b64encode(os.urandom(16)).decode()
    sock.sendall((f"GET {host_path} HTTP/1.1\r\nHost: 127.0.0.1:9222\r\nUpgrade: websocket\r\n"
                  f"Connection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n").encode())
    sock.recv(4096)
    mask = os.urandom(4)
    n = len(msg)
    head = b"\x81" + (bytes([0x80 | n]) if n < 126 else b"\xfe" + struct.pack(">H", n) if n < 65536
                      else b"\xff" + struct.pack(">Q", n))
    sock.sendall(head + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(msg)))
    sock.recv(4096)
    sock.close()


def spicetify(c, apply):
    if not shutil.which("spicetify"):
        return
    d = CONFIG / "spicetify/Themes/ashura"
    key = {
        "text": c["on_surface"], "subtext": c["on_surface_variant"],
        "main": c["surface"], "main-elevated": c["surface_container_high"],
        "highlight": c["surface_container_high"], "highlight-elevated": c["surface_container_highest"],
        "sidebar": c["surface_container_low"], "player": c["surface_container_low"],
        "card": c["surface_container"], "shadow": c["surface_container_lowest"],
        "selected-row": c["on_surface"], "button": c["primary"], "button-active": c["primary"],
        "button-disabled": c["outline"], "tab-active": c["surface_container_high"],
        "notification": c["secondary_container"], "notification-error": c["error"],
        "misc": c["outline_variant"],
    }
    ini = "[ashura]\n" + "\n".join(f"{k:<20} = {v.lstrip('#')}" for k, v in key.items()) + "\n"
    changed = write_if_changed(d / "color.ini", ini)
    css = """/* Ashura: palette only, no animations (keeps Spotify fast) */
.main-trackList-selected, .main-trackList-trackListRow:hover { border-radius: 8px; }
.main-yourLibraryX-libraryItemContainer, .main-card-card, .main-entityHeader-image { border-radius: 12px; }
.Root__main-view, .Root__nav-bar, .Root__now-playing-bar { border-radius: 12px; }
"""
    changed |= write_if_changed(d / "user.css", css)
    # No `spicetify apply` needed for a colour change: write the patched file and
    # push the same variables into a running Spotify (see spotify_live).
    vars_css = ":root {\n" + "".join(
        f"    --spice-{k}: #{v.lstrip('#')};\n    --spice-rgb-{k}: {','.join(map(str, rgb(v)))};\n"
        for k, v in key.items()) + "}\n"
    m = re.search(r"^spotify_path\s*=\s*(.+)$", (CONFIG / "spicetify/config-xpui.ini").read_text(), re.M)
    if m and (Path(m.group(1).strip()) / "Apps/xpui").is_dir():
        write_if_changed(Path(m.group(1).strip()) / "Apps/xpui/colors.css", vars_css)
    spotify_live(vars_css)
    if not apply:
        if changed:
            print("spotify: run `app_colors.py --spicetify` to apply", file=sys.stderr)
        return
    subprocess.run(["spicetify", "config", "current_theme", "ashura", "color_scheme", "ashura"], check=False)
    subprocess.run(["spicetify", "apply"], check=False)


def main():
    c = load()
    t = tinted(c)
    for fn, pal in ((luciole, t), (firefox, t), (vscode, c)):
        try:
            fn(pal)
        except Exception as e:  # one app failing must not stop the others
            print(f"{fn.__name__}: {e}", file=sys.stderr)
    try:
        spicetify(t, "--spicetify" in sys.argv)
    except Exception as e:
        print(f"spicetify: {e}", file=sys.stderr)


if __name__ == "__main__":
    main()
