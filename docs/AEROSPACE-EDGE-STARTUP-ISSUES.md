# AeroSpace-edge 1.18 startup crash: GitHub search

Checked 2026-11-12 using the GitHub API directly. No issues, comments, or PRs were published.

## Finding

No matching issue or fix PR was found for the locally reproduced `AppBundle/Config.swift:8 getDefaultConfigUrlFromProject()` startup assertion. This is a search finding, not proof nobody has encountered it.

The fork had **0 open issues and 2 open PRs**. All 97 issue/PR records (open and closed), the repository's 3 issue/PR comments, and the changed-file lists for both open PRs were checked. Targeted upstream searches covered `getDefaultConfigUrlFromProject`, `_isUnitTest`, `SettingsModel`, startup/crash, Config.swift/crash, and default-config/crash. Upstream was searched, not exhaustively audited. Discussions and review-thread comments were not exhaustively searched.

## Relevant records

- [Fork PR #96: Full resync with upstream main](https://github.com/vitorebatista/AeroSpace-edge/pull/96), merged 2026-11-10. This is the relevant integration change, **not a documented fix for this crash**. Its diff adds `_isUnitTest = false` inside the asynchronous startup task; its description says the old fork `isUnitTest` cache was dropped. It does not report the early settings-initialization failure.
- [Fork PR #97: record v1.18 release](https://github.com/vitorebatista/AeroSpace-edge/pull/97), merged, documentation only. No startup fix.
- [Fork PR #64: two crashes on display reconfiguration and Settings](https://github.com/vitorebatista/AeroSpace-edge/pull/64), merged 2026-08-30. Different failures: monitor recursion and TOMLDecoder handling of NSString-backed text. Neither matches this assertion.
- Open [fork PR #75](https://github.com/vitorebatista/AeroSpace-edge/pull/75) concerns wake-time layout performance; open [fork PR #76](https://github.com/vitorebatista/AeroSpace-edge/pull/76) adds Sketchybar settings. Neither changes the relevant initialization files or provides this fix.
- [Upstream issue #1885](https://github.com/nikitabobko/AeroSpace/issues/1885), closed, describes a default-config startup crash caused by duplicate user configs. Its fix shipped in 0.20.2-Beta, but the cause and stack location differ from ours.
- [Upstream issue #1881](https://github.com/nikitabobko/AeroSpace/issues/1881), closed, reports `checkServerIsEnabledOrDie` / “server is disabled,” also a different startup failure.

## Source evidence for the local diagnosis

At installed v1.18 commit `9a86f309894fdcfde8bbf49bb570d67eb13f1a7c`:

- [`Common/model/Init.swift`](https://github.com/vitorebatista/AeroSpace-edge/blob/9a86f309894fdcfde8bbf49bb570d67eb13f1a7c/Sources/Common/model/Init.swift) initializes `_isUnitTest` to true.
- [`initAppBundle.swift`](https://github.com/vitorebatista/AeroSpace-edge/blob/9a86f309894fdcfde8bbf49bb570d67eb13f1a7c/Sources/AppBundle/initAppBundle.swift) clears it inside an asynchronous task.
- [`SettingsModel.swift`](https://github.com/vitorebatista/AeroSpace-edge/blob/9a86f309894fdcfde8bbf49bb570d67eb13f1a7c/Sources/AppBundle/ui/settings/SettingsModel.swift) initializes its shared instance with `defaultConfigUrl`.
- [`config/Config.swift`](https://github.com/vitorebatista/AeroSpace-edge/blob/9a86f309894fdcfde8bbf49bb570d67eb13f1a7c/Sources/AppBundle/config/Config.swift) selects developer source-tree lookup while `isUnitTest` is true and asserts that the compiled-in source path exists.
- [v1.17's earlier test detection](https://github.com/vitorebatista/AeroSpace-edge/blob/v1.17/Sources/Common/util/commonUtil.swift) uses cached XCTestCase class detection instead. The published v1.17 binary successfully starts locally with the existing config; matching CLI/server versions and monitor/window queries were verified. The Homebrew cask is pinned to 1.17 as a workaround.

Conclusion: the integration that explains the regression is public, but no matching public issue or pending fix was found in the checked records. Keep 1.17 pinned until a fix is verified.
