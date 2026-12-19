"""Exercise rendered chezmoi GitHub signing config through Git's SSH signing path."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest

SOURCE = Path(__file__).resolve().parents[1]
PUBLIC_KEY = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA test"


def run(*args, cwd=None, env=None, input=None):
    result = subprocess.run(args, cwd=cwd, env=env, input=input, text=True, capture_output=True)
    if result.returncode:
        raise AssertionError(f"{args}: {result.stderr.strip()}")
    return result.stdout.strip()


class GitSigningTest(unittest.TestCase):
    def test_github_key_is_fetched_when_signing_without_persistent_key_file(self):
        # Removing defaultKeyCommand or selecting the wrong vault/item/field must fail.
        rendered = run("chezmoi", "execute-template", "--file",
                       str(SOURCE / "private_dot_config/git/config-github.tmpl"))
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "github.config").write_text(rendered)
            bin_dir = root / "bin"
            bin_dir.mkdir()
            op = bin_dir / "op"
            op.write_text("#!/bin/sh\n"
                          "[ \"$*\" = 'item get id_ed25519 --vault Work --fields label=public_key' ] || exit 2\n"
                          f"printf '%s\\n' '{PUBLIC_KEY}'\n")
            op.chmod(0o755)
            signer = root / "signer"
            signer.write_text("#!/bin/sh\n"
                              "[ \"$1 $2 $3 $4 $5\" = '-Y sign -n git -f' ] || { echo bad-arguments >&2; exit 3; }\n"
                              "[ \"$7\" = '-U' ] || { echo missing-agent-option >&2; exit 4; }\n"
                              f"[ \"$(cat \"$6\")\" = '{PUBLIC_KEY}' ] || {{ echo wrong-key >&2; exit 5; }}\n"
                              "printf '%s\\n' '-----BEGIN SSH SIGNATURE-----' 'fixture' '-----END SSH SIGNATURE-----' > \"$8.sig\"\n")
            signer.chmod(0o755)
            env = {**os.environ, "PATH": f"{bin_dir}:{os.environ['PATH']}",
                   "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"}
            run("git", "init", "-q", str(root / "repo"), env=env)
            repo = root / "repo"
            run("git", "config", "--local", "include.path", str(root / "github.config"), cwd=repo, env=env)
            run("git", "config", "--local", "gpg.format", "ssh", cwd=repo, env=env)
            run("git", "config", "--local", "gpg.ssh.program", str(signer), cwd=repo, env=env)
            run("git", "config", "--local", "user.name", "Fixture", cwd=repo, env=env)
            run("git", "config", "--local", "user.email", "fixture@example.invalid", cwd=repo, env=env)
            self.assertNotEqual(0, subprocess.run(["git", "config", "--get", "user.signingkey"],
                                                   cwd=repo, env=env, capture_output=True).returncode)
            tree = run("git", "hash-object", "-t", "tree", "-w", "--stdin", cwd=repo, env=env, input="")
            commit = run("git", "commit-tree", "-S", tree, cwd=repo, env=env, input="fixture\n")
            self.assertIn("gpgsig -----BEGIN SSH SIGNATURE-----", run("git", "cat-file", "-p", commit,
                                                                          cwd=repo, env=env))


if __name__ == "__main__":
    unittest.main()
