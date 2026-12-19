# Switching from AeroSpace to Spaceman

1. On Apple silicon, install and apply just the new config (back up an existing Spaceman config first):

   ```sh
   brew install --cask anomaly-spaceman
   chezmoi apply "$HOME/Library/Application Support/Spaceman"
   spaceman config-check "$HOME/Library/Application Support/Spaceman/config.toml"
   ```

   Target the directory so chezmoi creates it on a fresh install. Keep the quotes around the path in fish or zsh.

2. Turn off AeroSpace's launch-at-login setting and quit AeroSpace or AeroSpace-edge from its menu bar. Stop any other tiling window manager too. If the old border watcher is loaded, stop it with `launchctl bootout "gui/$(id -u)/local.aerospace-border"`. Chezmoi no longer deploys the old config or watcher, but does not erase installed copies.
3. Run `open /Applications/Spaceman.app`, grant Accessibility access, and use **Skip** in the setup tour to start tiling without applying its suggested workspace arrangement. Enable **Launch at Login** from Spaceman's menu when ready. Check the shortcuts and open a new Ghostty window to test routing to **T**; existing windows are not guaranteed to move automatically.

## What changed

- **Displays:** `1–5` target `Built-in Retina Display`; `B/P/S/T/Z` target `S34J55x`. These are the names reported at the current desk. Spaceman falls back to the main display when a named display is absent. It cannot express AeroSpace's regexes or ordered fallbacks. Use `spaceman displays` to find an exact name or UUID for another desk.
- **Layouts:** `⌥/` flips the root split, `⌥,` toggles Spaceman's fullscreen stack (not a padded accordion), and `⌥⇧Space` toggles floating. The Labs focus ring replaces the theme-aware border; its color and radius aren't configurable.
- **Shortcuts:** There is no AeroSpace-style service mode or arbitrary command execution in Spaceman bindings. [Hammerspoon preserves the appearance shortcuts](APPEARANCE.md#global-appearance-shortcuts). The volume, join, flatten, and close-other-windows bindings were not migrated.
- **Rules:** A route can't also force a window to tile. Device Hub and other routed windows may still float if Spaceman classifies them as dialogs or utilities. The 1Password rule uses a literal title substring, `— 1Password`, rather than AeroSpace's regex. Standalone Android Emulator windows are configured to tile via the `Android Emulator - ` title substring, replacing the old AeroSpace rule that floated QEMU by process name. Headless emulators have no window to manage.

To roll back, disable **Launch at Login** in Spaceman, run `spaceman ctl pause`, then use `spaceman ctl status` to confirm `mode: paused` and `busy: false` and check that parked windows are back. Run `spaceman ctl quit` before reopening AeroSpace. Leave Spaceman's state directory intact until all parked windows have been restored.

[Upstream configuration reference](https://github.com/anomalyco/spaceman/blob/HEAD/docs/configuration.md)
