#!/bin/sh
# Keep the installer-generated action, but supply the Android paths that the
# GUI launch doesn't inherit from .zshrc. /usr/bin/env execs rexsim in place.
sed 's|command = { BIN,|command = { "/usr/bin/env", "ANDROID_HOME=" .. (os.getenv("ANDROID_HOME") or "/opt/homebrew/share/android-commandlinetools"), "ANDROID_AVD_HOME=" .. (os.getenv("ANDROID_AVD_HOME") or ((os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/.android/avd")), BIN,|'
