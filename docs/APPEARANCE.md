# Appearance-aware Rosé Pine

Light appearance uses Rosé Pine Dawn. Existing dark themes are retained.

| App | Selection | Activation |
| --- | --- | --- |
| Rex | Native system appearance with imported Dawn light palette | Already configured; macOS changes apply live |
| Ghostty | `light:Rose Pine Dawn,dark:Rose Pine Moon` | Reload Ghostty configuration |
| Neovim / LazyVim | `rose-pine`, auto variant, Moon dark variant | Restart Neovim; follows macOS appearance notifications live, even without focus; follows terminal background on other platforms |
| Lazygit | Dawn / Moon for the UI and Hunk diff pane | Reopen Lazygit; follows terminal background |
| Hunk | `theme = "terminal"` | Reopen once; follows palette changes reported by the terminal |
| Starship | Dawn on light macOS, Moon on dark macOS | Open a new shell; switches on the next prompt; custom `STARSHIP_CONFIG` overrides are preserved |
| Pi | Local `rose-pine-dawn-contrast` (stronger rose accent for autocomplete) / package `rose-pine` | `/reload` or restart; native terminal appearance notifications |
| Zen Browser | Conditional Dawn/Moon CSS imports; system theme | Restart Zen once, then follows system appearance |

Zen files are managed for this machine's existing `lejql8ey.Default (release)`
profile under `~/Library/Application Support/zen/Profiles/`. Its existing CSS
customizations are preserved. For another profile, install the same chrome files
and `user.js` there. Web pages retain their own styling; they receive the system
light/dark preference, not a forced Rosé Pine page palette.

Rex's settings live in its native preferences rather than `init.lua`. The chezmoi
`run_onchange_after_configure-rex-appearance.sh.tmpl` script imports the palette
and selects automatic appearance, without changing its dark palette. Rex must
be running. If it was unavailable during apply, run:

```sh
rex do client.theme.import path="$HOME/.config/rex/rose-pine-dawn.ghostty"
rex do client.setting.interface.appearance.scheme value=auto
```

Other configurations (including Zellij and Herdr) are not changed by
this setup. Terminal-following applications inherit the new terminal palette,
but applications with fixed RGB themes need their own configuration.

## Global appearance shortcuts

Hammerspoon runs `~/.local/bin/appearance` with the same keys AeroSpace used:

| Shortcut | Mode |
| --- | --- |
| Control + Option + D | Dark |
| Control + Option + L | Light |
| Control + Option + A | Automatic via DarkModeBuddy (ambient light) |

On a new Mac, install Hammerspoon, apply the config, and open the app:

```sh
brew install --cask hammerspoon
chezmoi apply "$HOME/.hammerspoon"
open -a Hammerspoon
```

Grant Hammerspoon Accessibility access when prompted and enable **Launch Hammerspoon at login** in its preferences. If macOS asks to let Hammerspoon control System Events when you first switch to light or dark, allow it.

Validation:

```sh
python3 -m unittest discover -s tests -p test_appearance.py
python3 -m unittest discover -s tests -p test_rex_scrollback.py
```
