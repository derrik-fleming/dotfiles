# Native mobile agent tooling

Checked 2026-11-19 against installed Xcode 27.1 and Apple/Google primary sources.

## Apple: installed and connected

Xcode ships agent skills that can be exported for external agents. The installed
binary documents the export command in `xcrun mcpbridge --help`:

```sh
xcrun agent skills export ~/.agents/skills
```

This exported 10 skills (84 files) into the shared Agent Skills directory:

- `device-interaction`
- `swiftui-specialist`
- `swiftui-whats-new-27`
- `app-intents-specialist`
- `app-intents-whats-new-27`
- `app-resizability`
- `audit-xcode-security-settings`
- `building-document-based-swiftui-applications`
- `modernize-tests`
- `adopt-c-bounds-safety`

The installed files were verified against a separate export. Xcode varies YAML
frontmatter key ordering between exports; content otherwise matched. These are
local exports, not vendored copies in this repository. On another Mac, repeat the
export after installing a compatible Xcode. For updates, the exporter supports
`--replace-existing`; review any name collisions before using it.

Skills are instructions, not the device-control implementation. Apple's native
MCP bridge supplies the actual tools:

```json
{
  "command": "/usr/bin/xcrun",
  "args": ["mcpbridge"],
  "exposure": "deferred"
}
```

The `xcode` server is configured in the live
`~/.config/pi/agent/mcp.json` (also reached through
`~/.pi/agent/mcp.json`). Its persistent source is
`private_dot_config/pi/agent/mcp.json.tmpl`, gated to macOS. The rendered template
was checked against the live configuration.

In **Xcode → Settings → Intelligence → Model Context Protocol**, enable
**Allow External Agents to Use Xcode Tools → While Xcode is Open**. This was
enabled manually during setup. Keep the relevant project open in Xcode for
project-backed workflows. See Apple's [external-agent setup][apple-external].

After enabling access, a direct MCP initialization and `tools/list` succeeded,
returning **53 tools**, including:

- `DeviceInteractionStartWorkspaceSession`
- `DeviceInteractionStartSession`
- `DeviceInteractionInstallAndRun`
- `DeviceInteractionSynthesize`
- `DeviceInteractionEndSession`

The bundled `device-interaction` skill describes screenshots, UI hierarchies,
taps, swipes, typing, hardware buttons, and physical-device/simulator sessions.
Its text calls the synthesis tool `DeviceEventSynthesize`, but this installation
actually advertises **`DeviceInteractionSynthesize`**. Discover the live tool
schema rather than assuming the skill's spelling. Its subagent example also
uses another host's `Agent` API; Pi must use its own authorized delegation
mechanism. The Apple-exported skill was left unmodified.

**Verification boundary:** skills and tool discovery are verified; no simulator
was booted and no physical device or application was controlled. Restart Pi or
run `/reload` to discover the new skills and MCP configuration; use `/mcp` to
inspect the connection. Pi's installed `docs/skills.md` confirms discovery of
`~/.agents/skills`; `docs/mcp.md` documents MCP reload and deferred exposure.

Apple describes built-in expertise and plug-ins in [customizing agents][apple-skills]
and [Xcode 27 release notes][apple-release]. The exact export command and installed
skill inventory above were verified from the local Apple-supplied executable.

## Removed third-party artifacts

Removed the installed Homebrew `mobilebuildmcp` 2.7.1 package and
`getsentry/xcodebuildmcp` tap. Removed their entries from
`.chezmoidata/darwin.toml` so dotfiles setup will not reinstall them.

Removed `mobilebuildmcp/SKILL.md` from both `~/.agents/skills` and this repository's
`private_dot_agents/skills`. The user identified XcodeBuildMCP as the other tool;
no separate XcodeBuildMCP skill or MCP configuration was found in the agent
locations checked. Unrelated tools such as `xcode-build-server` were retained.

## Android: installed and managed by chezmoi

Google now provides an official [Android CLI][android-cli] and
[`android-cli` agent skill][android-skill]. This is a separate `android`
executable, not the old SDK Tools `android` utility and not an adb subcommand.

Installed Google's Android CLI **1.1.16919734** through the official
`android/tap/android-cli` Homebrew cask. The executable is
`/opt/homebrew/bin/android`; `android --no-metrics info` detects the existing SDK
at `~/Library/Android/sdk`. `/opt/homebrew/bin/adb` is also installed
(Platform Tools 37.0.1).

Installed the complete official `android-cli` skill (including `LICENSE.txt`)
into `~/.agents/skills/android-cli`, unchanged from Google's plug-in repository
at commit `b11f9c13414db53cc328530d14968e2fad726fb7`.
The skill is vendored in `private_dot_agents/skills/android-cli/`, so chezmoi
restores it without relying on an agent-specific installer. No `android init`
was needed, and no extra Android skills were installed.

The CLI supplies device/emulator workflows, UI hierarchy inspection,
screenshots, and [selector-based input][android-input]. Examples documented by
Google include:

```sh
android layout --pretty
android input tap 'text=Submit'
```

String selectors are case-insensitive substring matches by default; use the
reference's exact-match regex syntax when needed. The current skill still
illustrates coordinate-based `adb shell input`; the newer input reference
also documents semantic selectors.

[adb][adb] remains the low-level device bridge for installation, shell access,
logs and screenshots. `adb shell input tap X Y` works with coordinates; it is not
a semantic UI automation interface. For instrumented, repeatable UI tests,
Google also provides [UI Automator][uiautomator].

### Reproduction and updates

`.chezmoidata/darwin.toml` includes the `android/tap` tap and `android-cli` cask;
the existing Brewfile template renders both. Google's
[download page][android-download] documents the equivalent commands for
Apple Silicon and Intel Macs:

```sh
brew tap android/tap
brew install android-cli
```

The existing macOS Homebrew setup script is `run_once`; on an already-provisioned
Mac, a changed Brewfile does not rerun it automatically. After applying chezmoi,
use `brew bundle install --file=~/.config/homebrew/Brewfile` to reconcile packages,
or install only this cask with the commands above.

Use Homebrew to update the CLI. To update the vendored skill deliberately, review
the official [CLI plug-in][android-plugin], copy its complete skill directory,
and capture the result with `chezmoi add ~/.agents/skills/android-cli`.
The plug-in repository contains skill content, not the CLI binary. The official
[skill collection][android-skills] contains additional skills that were not
included in this installation.

Verified CLI version, SDK discovery, and the live `input tap --help` selector
interface. No emulator was started and no application or device was controlled.
Run `/reload` or restart Pi to discover the new shared skill.

The CLI documents telemetry and the `--no-metrics` flag in its [overview][android-cli].
Physical devices require Developer Options, USB debugging and authorization;
emulators require the SDK, emulator, a compatible system image and an AVD.
Having adb installed does not prove any device is authorized or any AVD exists.

[Android Studio Agent Mode][studio-agent] also controls devices, but its
[documented MCP integration][studio-mcp] makes Studio a client of external
servers. It does not establish that Studio exports its built-in device tools to
Pi. No official Google device-control MCP server was identified in the sources
checked. For Pi, the official Android CLI plus skill is the closest native match.

[apple-external]: https://developer.apple.com/documentation/xcode/giving-external-agents-access-to-xcode
[apple-skills]: https://developer.apple.com/documentation/xcode/extending-and-customizing-agents
[apple-release]: https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes
[android-cli]: https://developer.android.com/tools/agents/android-cli
[android-download]: https://developer.android.com/tools/agents/android-cli/download
[android-input]: https://developer.android.com/tools/agents/android-cli/commands/input
[android-skill]: https://github.com/android/skills/blob/main/devtools/android-cli/SKILL.md
[android-skills]: https://developer.android.com/tools/agents/android-skills
[android-plugin]: https://github.com/android/android-cli-plugin
[adb]: https://developer.android.com/tools/adb
[uiautomator]: https://developer.android.com/training/testing/other-components/ui-automator
[studio-agent]: https://developer.android.com/studio/gemini/agent-mode
[studio-mcp]: https://developer.android.com/studio/gemini/add-mcp-server
