"""Run with: python3 -m unittest discover -s tests -p test_rex_scrollback.py"""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "private_dot_config/rex/scrollback.sh"
VIEWER = SCRIPT.with_suffix(".lua")


class ScrollbackTests(unittest.TestCase):
    def test_capture_and_cleanup(self):
        for capture_status, editor_status, focus_status in [(0, 0, 0), (1, 0, 0), (0, 1, 0), (0, 0, 1)]:
            with self.subTest(capture=capture_status, editor=editor_status, focus=focus_status):
                with tempfile.TemporaryDirectory(prefix="rex viewer test ") as directory:
                    root = Path(directory)
                    binary = root / "bin"
                    binary.mkdir()
                    snapshot_dir = root / "snapshots"
                    snapshot_dir.mkdir()
                    capture_args = root / "capture-args"
                    focus_args = root / "focus-args"
                    editor_args = root / "editor-args"
                    contents = root / "contents"
                    for name, body in {
                        "rex": 'case "$1" in\n'
                        'capture) printf "%s\\n" "$@" > "$CAPTURE_ARGS"\n'
                        'printf "first line\\nneedle to copy\\n"\nexit "$CAPTURE_STATUS";;\n'
                        'focus) printf "%s\\n" "$@" > "$FOCUS_ARGS"\nexit "$FOCUS_STATUS";;\n'
                        '*) exit 2;;\nesac\n',
                        "nvim": 'printf "%s\\n" "$@" > "$EDITOR_ARGS"\n'
                        'for arg do snapshot=$arg; done\n'
                        'test "$(stat -f %Lp "$snapshot" 2>/dev/null || stat -c %a "$snapshot")" = 600 || exit 99\n'
                        'cat "$snapshot" > "$CONTENTS"\nexit "$EDITOR_STATUS"\n',
                    }.items():
                        path = binary / name
                        path.write_text("#!/bin/sh\n" + body)
                        path.chmod(0o755)
                    env = dict(os.environ, PATH=str(binary) + os.pathsep + os.environ["PATH"],
                               TMPDIR=str(snapshot_dir), CAPTURE_ARGS=str(capture_args),
                               FOCUS_ARGS=str(focus_args), FOCUS_STATUS=str(focus_status),
                               EDITOR_ARGS=str(editor_args), CONTENTS=str(contents),
                               CAPTURE_STATUS=str(capture_status), EDITOR_STATUS=str(editor_status))
                    result = subprocess.run(["/bin/sh", str(SCRIPT), "session with spaces", "source;pane"],
                                            env=env, capture_output=True, text=True)
                    self.assertEqual(result.returncode, capture_status or editor_status, result.stderr)
                    self.assertEqual(capture_args.read_text().splitlines(),
                                     ["capture", "-s", "session with spaces", "-b", "source;pane", "--trim", "--unwrap"])
                    self.assertEqual(list(snapshot_dir.iterdir()), [])
                    self.assertEqual(focus_args.read_text().splitlines(),
                                     ["focus", "-s", "session with spaces", "source;pane"])
                    if capture_status:
                        self.assertFalse(editor_args.exists())
                    else:
                        self.assertEqual(contents.read_text(), "first line\nneedle to copy\n")
                        args = editor_args.read_text().splitlines()
                        self.assertEqual(args[:-1], ["-u", str(VIEWER), "-i", "NONE", "-n", "-R", "-M", "+normal! G", "--"])

    @unittest.skipUnless(shutil.which("nvim"), "Neovim is required")
    def test_keyboard_search_selection_and_clipboard(self):
        with tempfile.TemporaryDirectory() as directory:
            snapshot = Path(directory) / "snapshot"
            snapshot.write_text("first line\nneedle to copy\nlast line\n")
            setup = '''lua vim.g.clipboard = {
                name = "test", cache_enabled = 0,
                copy = { ["+"] = function(lines) vim.g.copied = lines end,
                         ["*"] = function(lines) vim.g.copied = lines end },
                paste = { ["+"] = function() return {{}, "v"} end,
                          ["*"] = function() return {{}, "v"} end },
            }'''
            checks = '''lua
                assert(vim.fn.line(".") == 3, "Viewer must start at the bottom")
                assert(not vim.o.modeline and not vim.o.loadplugins)
                assert(not vim.o.swapfile and not vim.o.undofile)
                assert(not vim.bo.modifiable and vim.bo.readonly)
                assert(vim.o.clipboard == "unnamedplus")
                vim.cmd("normal! gg")
                assert(vim.fn.search("needle") == 2)
                vim.cmd("normal! V")
                local keys = vim.api.nvim_replace_termcodes("y", true, false, true)
                vim.api.nvim_feedkeys(keys, "xt", false)
                assert(vim.g.copied[1] == "needle to copy", "Visual yank must use system clipboard")
                local mapping = vim.fn.maparg("q", "n", false, true)
                assert(mapping.rhs:lower() == "<cmd>qa!<cr>")
                vim.cmd("qa!")
            '''
            # Errors must exit nonzero instead of leaving headless Neovim running.
            checks = "lua local ok, err = pcall(function() " + checks.removeprefix("lua") + " end); if not ok then print(err); vim.cmd('cquit') end"
            result = subprocess.run(["nvim", "--headless", "--cmd", setup, "-u", str(VIEWER),
                                     "-i", "NONE", "-n", "-R", "-M", "+normal! G", "-c", checks, str(snapshot)],
                                    capture_output=True, text=True, timeout=15)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
