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
        f'hover = "{c["secondary_container"]}"',
        f'on_hover = "{c["on_secondary_container"]}"',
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
    a = replace_block(prof / "chrome/userChrome.css", chrome)
    b = replace_block(prof / "chrome/userContent.css", content)
    if a or b:
        print("firefox: restart Firefox to see the new colours", file=sys.stderr)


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
    if not apply:
        if changed:
            print("spotify: run `app_colors.py --spicetify` to apply", file=sys.stderr)
        return
    subprocess.run(["spicetify", "config", "current_theme", "ashura", "color_scheme", "ashura"], check=False)
    subprocess.run(["spicetify", "apply"], check=False)


def main():
    c = load()
    for fn in (luciole, firefox, vscode):
        try:
            fn(c)
        except Exception as e:  # one app failing must not stop the others
            print(f"{fn.__name__}: {e}", file=sys.stderr)
    try:
        spicetify(c, "--spicetify" in sys.argv)
    except Exception as e:
        print(f"spicetify: {e}", file=sys.stderr)


if __name__ == "__main__":
    main()
