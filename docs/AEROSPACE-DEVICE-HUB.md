# AeroSpace and Xcode Device Hub detection

Researched 2026-10-16. No application binaries or live settings changed during research.

## Conclusion

Device Hub is affected by a known AeroSpace app-discovery problem: AppKit reports its process identifier as `-1`. The current installed release uses that value to create Accessibility objects and subscriptions, preventing registration before `on-window-detected` can run. A configuration-only fix is not supported by the evidence; upstream code patches exist but remain unmerged.

## Local evidence

- macOS 27.0.1 (26A434), Xcode 27.0, AeroSpace client/server 0.21.3-Beta (`d56e1637c3a1ed660d0cadd7534e94fb3218d1c3`).
- The installed configuration contains the `com.apple.dt.Devices` rule: `layout tiling`, then `move-node-to-workspace t`. `reload-config --dry-run` succeeds.
- Device Hub is running but absent from `aerospace list-apps` and `list-windows`.
- Restarting Device Hub changes the real PID but does not fix AppKit's `-1` result.
- Its bundle Info.plist names `DevicesTrampoline` as `CFBundleExecutable`; the running process is `DeviceHub`.
- A read-only Swift probe returned AppKit PID `-1`, CoreGraphics window-owner PID `34850`, and Accessibility success (`0`) with one window using that real PID.
- Earlier direct Accessibility inspection identified an `AXWindow` / `AXStandardWindow`; this is not evidence of a missing Accessibility permission or an inherently inaccessible window.

These are local observations, not claims that the patches have been built or validated here.

## Primary sources

1. [Installed-version MacApp.swift](https://github.com/nikitabobko/AeroSpace/blob/v0.21.3-Beta/Sources/AppBundle/tree/MacApp.swift): `getOrRegister` uses `nsApp.processIdentifier` and passes it to `AXUIElementCreateApplication`; failed subscriptions prevent app registration.
2. [PR #2272: Fix window detection for apps reported with invalid PID (-1)](https://github.com/nikitabobko/AeroSpace/pull/2272): proposes executable-path-based process lookup using libproc, propagating the resolved PID through registration, AX subscriptions and app-map keys. Open and unmerged when checked.
   - [Independent test report](https://github.com/nikitabobko/AeroSpace/pull/2272#issuecomment-5952593718): reports applying the patch to 0.21.3-Beta on macOS 27.0.1 / Xcode 27.0, passing 384 tests, and moving Device Hub across three monitors. This report tested floating mode, not tiling/compact mode. It is contributor-reported evidence, not our own validation.
3. [PR #2283: handle Device Hub with unavailable process identifier](https://github.com/nikitabobko/AeroSpace/pull/2283): proposes resolving the PID from CoreGraphics ownership with executable-URL matching. Open and unmerged when checked.
4. [PR #2316: Fix detection of apps that NSWorkspace reports with pid -1](https://github.com/nikitabobko/AeroSpace/pull/2316): documents the exact missing-app/missing-window symptom and proposes CoreGraphics owner-PID lookup matched by bundle identifier, propagating that PID through AX operations. Author reports workspace callback and focus working and 387 tests passing. Open and unmerged when checked.
5. [Release list](https://github.com/nikitabobko/AeroSpace/releases): newest listed release was [v0.21.3-Beta](https://github.com/nikitabobko/AeroSpace/releases/tag/v0.21.3-Beta), already installed. A normal release upgrade therefore does not currently supply these fixes. GitHub's `/releases/latest` endpoint returns 404 because releases are prereleases; `/releases` supplies the list.
6. [PR #2167: Device Hub compact-view flicker when tiled](https://github.com/nikitabobko/AeroSpace/pull/2167): a distinct proposed fix for repeated frame writes when a window rejects its imposed tiled size. Open and unmerged when checked. Detection fixes do not necessarily solve this separate sizing problem.

## Options

- **Lowest maintenance:** keep the existing workspace rule and wait for a release containing a PID-resolution fix. Track the PRs above; their state can change.
- **Immediate experimental workaround:** review and build a separate AeroSpace app with a PID-resolution patch, with #2272 offering a reported test on this exact OS/Xcode combination. Keep the installed app available for rollback; do not run competing window-manager instances. A separately signed build may need its own Accessibility permission. This is a custom-build experiment, not a supported released fix.
- **After detection works:** test moving the actual window to `t`, then tiling and compact mode. If compact mode flickers, temporarily float Device Hub while retaining `move-node-to-workspace t`; this avoids requiring it to accept a tiled frame but is not a proven cure for every sizing issue.

Do not modify Xcode's signed bundle or disable SIP to address this. Neither is established as necessary by the evidence. Do not treat direct AX window movement as equivalent to AeroSpace workspace membership.

## Read-only reproduction

```sh
aerospace list-apps | grep -iE 'device|xcode'
aerospace list-windows --all --format '%{window-id} | %{app-bundle-id} | %{workspace} | %{window-title}' | grep 'com.apple.dt.Devices'
```

With Device Hub open, the current failure is no matching output. After a patched build is installed, a meaningful pass requires its window to appear and be assigned to workspace `t`; merely parsing the configuration is insufficient.
