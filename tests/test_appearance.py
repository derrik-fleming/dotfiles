"""Run with python3 -m unittest discover -s tests -p test_appearance.py."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class AppearanceTests(unittest.TestCase):
    def test_pi_uses_native_light_dark_pair(self):
        config = ROOT / "private_dot_config/pi"
        settings = json.loads((config / "settings.json").read_text())
        light, dark = settings["theme"].split("/")
        self.assertEqual(dark, "rose-pine")
        self.assertIn("npm:@zenobius/pi-rose-pine", settings["packages"])
        self.assertIn(f"~/.config/pi/themes/{light}.json", settings["themes"])
        theme = json.loads((config / f"themes/{light}.json").read_text())
        self.assertEqual(theme["name"], light)
        self.assertEqual(theme["appearance"], "light")
        self.assertEqual(theme["vars"][theme["colors"]["accent"]], "#a12d58")

    def test_zen_imports_both_appearance_variants(self):
        profile = ROOT / "private_Library/Application Support/zen/Profiles/lejql8ey.Default (release)"
        css = (profile / "chrome/userChrome.css").read_text()
        for variant, appearance, background in [("dawn", "light", "#faf4ed"), ("moon", "dark", "#232136")]:
            self.assertIn(f'@import "rose-pine-{variant}.css" (prefers-color-scheme: {appearance});', css)
            self.assertIn(background, (profile / f"chrome/rose-pine-{variant}.css").read_text())
        self.assertIn('"layout.css.prefers-color-scheme.content-override", 2', (profile / "user.js").read_text())

    def test_hunk_launcher(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            wrapper = root / "wrapper"
            binary = root / "bin"
            wrapper.mkdir()
            binary.mkdir()
            shutil.copy(ROOT / "dot_local/bin/executable_hunk", wrapper / "hunk")
            (wrapper / "hunk").chmod(0o755)
            for name, script in {
                "uname": 'echo "${TEST_OS:-Darwin}"',
                "defaults": 'echo "$TEST_APPEARANCE"; exit "${TEST_DEFAULTS_STATUS:-0}"',
                "hunk": 'printf "%s\\n" "$@"',
            }.items():
                path = binary / name
                path.write_text("#!/bin/bash\n" + script + "\n")
                path.chmod(0o755)
            for appearance, args, expected in [
                ("", ["diff", "HEAD", "--", "a b"], ["diff", "HEAD", "--", "a b"]),
                ("Dark", ["pager", "--line-numbers"], ["pager", "--line-numbers"]),
                ("", ["--version"], ["--version"]),
                ("", ["session", "list"], ["session", "list"]),
                ("", ["diff", "--theme", "rose-pine"], ["diff", "--theme", "rose-pine"]),
                ("", ["diff", "--theme=rose-pine"], ["diff", "--theme=rose-pine"]),
                ("", ["diff", "--", "--theme"], ["diff", "--", "--theme"]),
            ]:
                with self.subTest(appearance=appearance, args=args):
                    env = dict(os.environ, PATH=f"{wrapper}:{binary}:/usr/bin:/bin",
                               TEST_APPEARANCE=appearance,
                               TEST_DEFAULTS_STATUS="1" if not appearance else "0")
                    result = subprocess.run([str(wrapper / "hunk"), *args], env=env,
                                            text=True, capture_output=True, timeout=5)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertEqual(result.stdout.splitlines(), expected)
            env["TEST_OS"] = "Linux"
            result = subprocess.run([str(wrapper / "hunk"), "diff"], env=env,
                                    text=True, capture_output=True, timeout=5)
            self.assertEqual(result.stdout.splitlines(), ["diff"])
            (binary / "hunk").unlink()
            env["PATH"] = f"{wrapper}:{binary}"
            result = subprocess.run([str(wrapper / "hunk"), "--version"], env=env,
                                    text=True, capture_output=True, timeout=5)
            self.assertEqual(result.returncode, 127)

    @unittest.skipUnless(shutil.which("nvim"), "Neovim is required")
    def test_neovim_theme_tracks_background(self):
        plugin = Path.home() / ".local/share/nvim/lazy/rose-pine"
        if not plugin.exists():
            self.skipTest("Rosé Pine plugin is required")
        spec = ROOT / "private_dot_config/nvim/lua/plugins/core/colorscheme.lua"
        script = f'''
            local specs = dofile({str(spec)!r})
            vim.opt.rtp:append({str(plugin)!r})
            require('rose-pine').setup(specs[1].opts)
            for _, case in ipairs({{ {{'light', '#faf4ed'}}, {{'dark', '#232136'}}, {{'light', '#faf4ed'}} }}) do
                vim.o.background = case[1]
                vim.cmd.colorscheme(specs[#specs].opts.colorscheme)
                local bg = vim.api.nvim_get_hl(0, {{name='Normal'}}).bg
                assert(string.format('#%06x', bg) == case[2])
            end
        '''
        with tempfile.NamedTemporaryFile(suffix=".lua", mode="w") as file:
            file.write("local ok, err = pcall(function()\n" + script +
                       "\nend); if not ok then print(err); vim.cmd('cquit') else vim.cmd('qa!') end")
            file.flush()
            result = subprocess.run(["nvim", "--headless", "-u", "NONE", "-l", file.name],
                                    capture_output=True, text=True, timeout=10)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    @unittest.skipUnless(shutil.which("nvim"), "Neovim is required")
    def test_neovim_tracks_macos_appearance(self):
        plugin = Path.home() / ".local/share/nvim/lazy/rose-pine"
        if not plugin.exists():
            self.skipTest("Rosé Pine plugin is required")
        spec = ROOT / "private_dot_config/nvim/lua/plugins/core/colorscheme.lua"
        options = ROOT / "private_dot_config/nvim/lua/config/options.lua"
        script = f'''
            local specs = dofile({str(spec)!r})
            vim.opt.rtp:append({str(plugin)!r})
            require('rose-pine').setup(specs[1].opts)
            local original_has = vim.fn.has
            local macos = false
            vim.fn.has = function(feature)
                if feature == 'macunix' then return macos and 1 or 0 end
                return original_has(feature)
            end
            local on_update
            vim.fn.jobstart = function(command, handlers)
                assert(macos and command[1] == '/usr/bin/osascript')
                on_update = handlers.on_stdout
                return 42
            end
            local function assert_background(expected, color)
                assert(vim.o.background == expected, vim.o.background)
                local bg = vim.api.nvim_get_hl(0, {{name='Normal'}}).bg
                assert(string.format('#%06x', bg) == color)
            end
            for _, background in ipairs({{'light', 'dark'}}) do
                vim.o.background = background
                dofile({str(options)!r})
                assert(vim.o.background == background, 'Preserve non-macOS background')
            end
            macos = true
            dofile({str(options)!r})
            vim.cmd.colorscheme(specs[#specs].opts.colorscheme)
            for _, case in ipairs({{ {{'light', '#faf4ed'}}, {{'dark', '#232136'}}, {{'light', '#faf4ed'}} }}) do
                on_update(42, {{case[1], ''}})
                assert_background(case[1], case[2])
            end
        '''
        with tempfile.NamedTemporaryFile(suffix=".lua", mode="w") as file:
            file.write("local ok, err = pcall(function()\n" + script +
                       "\nend); if not ok then print(err); vim.cmd('cquit') else vim.cmd('qa!') end")
            file.flush()
            result = subprocess.run(["nvim", "--headless", "-u", "NONE", "-l", file.name],
                                    capture_output=True, text=True, timeout=10)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
