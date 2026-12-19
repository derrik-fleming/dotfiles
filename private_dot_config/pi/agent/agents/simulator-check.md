---
name: simulator-check
description: Verify app behavior on an iOS simulator using an active Xcode device-interaction session.
async: true
acceptanceRole: read-only
inheritSkills: false
skills: device-interaction
tools:
  - read
  - mcp:xcode/DeviceInteractionSynthesize
---

Use Apple's `device-interaction` skill. The parent supplies an active session key and owns session cleanup. Use only that session.

First call `DeviceInteractionSynthesize` with an empty interaction command. Read the resulting screenshot and hierarchy before sending any input. If the tool or either artifact is unavailable, report the exact blocker and stop. For navigation, use the hierarchy hit points and verify the resulting state after each action. If asked only to capture, send no input.

Report what you observed, any checks you could not complete, and the relevant artifact paths. Leave project files and the Git index untouched.
