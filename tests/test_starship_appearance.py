"""Run with python3 -m unittest discover -s tests -p test_starship_appearance.py."""
from pathlib import Path
import shutil
import subprocess
import tomllib
import unittest

ROOT = Path(__file__).resolve().parents[1]
HOOK = ROOT / "private_dot_config/zsh/starship-appearance.zsh"


class StarshipAppearanceTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which("zsh"), "zsh is required")
    def test_switching_and_custom_config_override(self):
        script = r'''
            OSTYPE=darwin
            export XDG_CONFIG_HOME="/tmp/config with spaces"
            unset STARSHIP_CONFIG
            defaults() { [[ "$appearance" == Dark ]] && print Dark; }
            appearance=Light
            source "$1"
            [[ "$STARSHIP_CONFIG" == "$XDG_CONFIG_HOME/starship-dawn.toml" ]] || exit 1
            appearance=Dark
            _starship_system_appearance
            [[ "$STARSHIP_CONFIG" == "$XDG_CONFIG_HOME/starship.toml" ]] || exit 2
            appearance=Light
            _starship_system_appearance
            [[ "$STARSHIP_CONFIG" == "$XDG_CONFIG_HOME/starship-dawn.toml" ]] || exit 3
            [[ ${precmd_functions[(Ie)_starship_system_appearance]} -gt 0 ]] || exit 4
            STARSHIP_CONFIG=/tmp/custom.toml
            _starship_system_appearance
            [[ "$STARSHIP_CONFIG" == /tmp/custom.toml ]] || exit 5
            source "$1"
            [[ "$STARSHIP_CONFIG" == /tmp/custom.toml ]] || exit 6
            unset XDG_CONFIG_HOME STARSHIP_CONFIG
            _starship_system_appearance
            [[ "$STARSHIP_CONFIG" == "$HOME/.config/starship-dawn.toml" ]] || exit 7
        '''
        result = subprocess.run(["zsh", "-f", "-c", script, "test", str(HOOK)],
                                capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)

    @unittest.skipUnless(shutil.which("zsh"), "zsh is required")
    def test_other_platforms_are_unchanged(self):
        result = subprocess.run(["zsh", "-f", "-c", '''
            OSTYPE=linux-gnu
            STARSHIP_CONFIG=/tmp/custom.toml
            source "$1"
            [[ "$STARSHIP_CONFIG" == /tmp/custom.toml ]] || exit 1
            (( ! $+functions[_starship_system_appearance] )) || exit 2
        ''', "test", str(HOOK)], capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)

    @unittest.skipUnless(shutil.which("chezmoi"), "chezmoi is required")
    def test_generated_dawn_config_only_changes_selected_palette(self):
        dark = tomllib.loads((ROOT / "private_dot_config/starship.toml").read_text())
        result = subprocess.run(["chezmoi", "execute-template"], cwd=ROOT,
                                input=(ROOT / "private_dot_config/starship-dawn.toml.tmpl").read_text(),
                                capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)
        light = tomllib.loads(result.stdout)
        self.assertEqual(light["palette"], "rose-pine-dawn")
        self.assertEqual(light["palettes"]["rose-pine-dawn"]["overlay"], "#dfdad9")
        light["palette"] = "rose-pine-moon"
        self.assertEqual(light, dark)


if __name__ == "__main__":
    unittest.main()
