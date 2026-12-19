"""Check that Homebrew setup trusts Tinycast before loading its tap packages."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SOURCE = Path(__file__).resolve().parents[1]


class HomebrewTrustTest(unittest.TestCase):
    def test_setup_trusts_tinycast_before_bundle_install(self):
        # Missing or late trust must prevent the bundle from loading third-party code.
        rendered = subprocess.run(
            ["chezmoi", "execute-template", "--file", str(SOURCE / ".chezmoiscripts/darwin/run_once_before_install-homebrew.sh.tmpl")],
            check=True, capture_output=True, text=True,
        ).stdout
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            bundle = root / ".config/homebrew/Brewfile"
            bundle.parent.mkdir(parents=True)
            bundle.write_text(subprocess.run(
                ["chezmoi", "execute-template", "--file", str(SOURCE / "private_dot_config/homebrew/Brewfile.tmpl")],
                check=True, capture_output=True, text=True,
            ).stdout)
            bin_dir = root / "bin"
            bin_dir.mkdir()
            brew = bin_dir / "brew"
            brew.write_text('''#!/bin/bash
set -eu
case "$*" in
  --version) echo 'Homebrew fixture' ;;
  'trust --tap abue-ammar/tinycast') touch "$HOME/trusted" ;;
  "bundle install --file=$HOME/.config/homebrew/Brewfile")
    test -f "$HOME/trusted"
    grep -Fx 'tap "abue-ammar/tinycast"' "$HOME/.config/homebrew/Brewfile"
    grep -Fx 'cask "abue-ammar/tinycast/tinycast"' "$HOME/.config/homebrew/Brewfile"
    ! grep -Fx 'cask "raycast"' "$HOME/.config/homebrew/Brewfile"
    touch "$HOME/installed"
    ;;
  *) exit 2 ;;
esac
''')
            brew.chmod(0o755)
            result = subprocess.run(
                ["bash"], input=rendered, text=True, capture_output=True,
                env={**os.environ, "HOME": str(root), "PATH": f"{bin_dir}:{os.environ['PATH']}"},
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertTrue((root / "installed").exists(), result.stderr)


if __name__ == "__main__":
    unittest.main()
