"""Check Android SDK selection and tool paths without touching installed SDKs."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

SOURCE = Path(__file__).resolve().parents[1]


class AndroidShellTest(unittest.TestCase):
    def run_config(self, homebrew=False, studio=False, explicit=False):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            brew_sdk = root / "homebrew-sdk"
            studio_sdk = root / "Library/Android/sdk"
            custom_sdk = root / "custom-sdk"
            for sdk, enabled in ((brew_sdk, homebrew), (studio_sdk, studio), (custom_sdk, explicit)):
                if enabled:
                    for tool_dir, tool in (("emulator", "emulator"), ("platform-tools", "adb")):
                        target = sdk / tool_dir / tool
                        target.parent.mkdir(parents=True, exist_ok=True)
                        target.write_text("#!/bin/sh\nexit 0\n")
                        target.chmod(0o755)
            template = (SOURCE / "dot_zshrc.tmpl").read_text()
            # Isolate Android setup from interactive plugins and secret-bearing templates.
            start = template.index('if [[ -z "$ANDROID_HOME"')
            end = template.index("export ANDROID_AVD_HOME", start)
            config = template[start:end].replace(
                "/opt/homebrew/share/android-commandlinetools", str(brew_sdk)
            )
            env = {**os.environ, "HOME": str(root), "PATH": "/usr/bin:/bin"}
            env.pop("ANDROID_HOME", None)
            env.pop("ANDROID_SDK_ROOT", None)
            if explicit:
                env["ANDROID_HOME"] = str(custom_sdk)
            result = subprocess.run(
                [shutil.which("zsh"), "-f"],
                input='typeset -U path\n' + config + config +
                '\nprintf "%s\\n" "$ANDROID_HOME"\n'
                'command -v emulator || true\ncommand -v adb || true\n',
                env=env, capture_output=True, text=True,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            selected = custom_sdk if explicit else brew_sdk if homebrew else studio_sdk if studio else None
            expected = [str(selected), str(selected / "emulator/emulator"), str(selected / "platform-tools/adb")] if selected else [""]
            self.assertEqual(result.stdout.splitlines(), expected)

    def test_prefers_homebrew_sdk(self):
        self.run_config(homebrew=True, studio=True)

    def test_preserves_explicit_sdk(self):
        self.run_config(homebrew=True, studio=True, explicit=True)

    def test_falls_back_to_android_studio_sdk(self):
        self.run_config(studio=True)

    def test_leaves_unconfigured_hosts_alone(self):
        self.run_config()


if __name__ == "__main__":
    unittest.main()
