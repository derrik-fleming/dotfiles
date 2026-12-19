import os
from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
TEMPLATE = ROOT / '.chezmoiscripts/run_after_link-pi-agent-xdg.sh.tmpl'


class PiLinksTest(unittest.TestCase):
    def test_prompt_and_instruction_links_preserve_config_and_are_idempotent(self):
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory).resolve()
            config = home / 'config'
            agent = config / 'pi/agent'
            prompts = agent / 'prompts'
            prompts.mkdir(parents=True)
            (prompts / 'review.md').write_text('Review this change.\n')
            (agent / 'APPEND_SYSTEM.md').write_text('Personal instructions.\n')
            keybindings = (ROOT / 'private_dot_config/pi/agent/keybindings.json').read_text()
            (agent / 'keybindings.json').write_text(keybindings)
            extension = Path('project-extensions/provider-allowlist.ts')
            extension_source = (ROOT / 'private_dot_config/pi/agent' / extension).read_text()
            (agent / extension).parent.mkdir(parents=True)
            (agent / extension).write_text(extension_source)
            script = TEMPLATE.read_text().replace(
                '{{ .chezmoi.homeDir | quote }}', f'"{home}"'
            )
            env = dict(os.environ, XDG_CONFIG_HOME=str(config),
                       XDG_CACHE_HOME=str(home / 'cache'),
                       XDG_STATE_HOME=str(home / 'state'))
            for _ in range(2):
                subprocess.run(['sh', '-eu', '-c', script], env=env, check=True)
                legacy = home / '.pi/agent'
                for name in ('prompts', 'APPEND_SYSTEM.md', 'keybindings.json', extension):
                    self.assertTrue((legacy / name).is_symlink())
                    self.assertEqual((legacy / name).resolve(), agent / name)
                self.assertEqual((legacy / 'prompts/review.md').read_text(),
                                 'Review this change.\n')
                self.assertEqual((legacy / 'APPEND_SYSTEM.md').read_text(),
                                 'Personal instructions.\n')
                self.assertEqual((legacy / 'keybindings.json').read_text(), keybindings)
                self.assertEqual((legacy / extension).read_text(), extension_source)
            self.assertEqual(list(home.rglob('*.chezmoi-backup-*')), [])


if __name__ == '__main__':
    unittest.main()
