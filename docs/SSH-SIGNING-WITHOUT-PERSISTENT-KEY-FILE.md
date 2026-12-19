# SSH commit signing without a persistent public-key file

Git supports SSH signing without a persistent `*.pub` file. On trusted macOS workstations, this repository configures `gpg.format = ssh` and the 1Password `op-ssh-sign` signer. Its GitHub include uses `gpg.ssh.defaultKeyCommand` to fetch `Work/id_ed25519/public_key` from 1Password at signing time. `user.signingkey` is intentionally unset; setting it globally would bypass this lookup. Azure DevOps has a separate include that disables commit signing.

## Options

1. Set `user.signingkey` to `key::ssh-ed25519 …` (the public key from 1Password). This does not require a separate public-key file, but **the public key is stored in the Git configuration file**. 1Password's documented Git integration sets `user.signingkey` to the selected public key. The private key remains in 1Password. Sources: [Git user.signingKey documentation](https://git-scm.com/docs/git-config#Documentation/git-config.txt-usersigningKey), [1Password Git signing guide](https://www.1password.dev/ssh/git-commit-signing).
2. For no persistent local copy of the public key, leave `user.signingkey` unset and set `gpg.ssh.defaultKeyCommand` to a program which retrieves the `Work/id_ed25519/public_key` field and prints one first line beginning `key::ssh-ed25519 …`. Git calls this command when a signature is requested. The program may need interactive 1Password authorization, and signing will fail if 1Password is unavailable. Do not simply use `ssh-add -L` if choosing a specific key matters: Git uses the first key returned, and the agent currently lists multiple keys. Sources: [Git defaultKeyCommand documentation](https://git-scm.com/docs/git-config#Documentation/git-config.txt-gpgsshdefaultKeyCommand), [Git implementation](https://github.com/git/git/blob/master/gpg-interface.c), [1Password SSH agent](https://www.1password.dev/ssh/agent).

`user.signingkey` does **not** execute shell substitutions; use `gpg.ssh.defaultKeyCommand` for dynamic lookup. Git's SSH signing implementation creates a temporary file containing a literal key and passes its path to the signer with `-f -U`, then deletes it after signing. Thus the second option avoids a *persistent* local key file, not all transient disk writes. Source: [Git sign_buffer_ssh implementation](https://github.com/git/git/blob/master/gpg-interface.c).

## GitHub account setup and verification

Add the public key from `Work/id_ed25519/public_key` to [GitHub SSH keys](https://github.com/settings/keys) as a **Signing Key**, even if it is already registered as an authentication key. This account-level registration is not managed by chezmoi. To register via `gh`, first grant the `admin:ssh_signing_key` scope with `gh auth refresh -h github.com -s admin:ssh_signing_key` and complete browser authorization.

Run `python3 -m unittest discover -s tests -p 'test_git_signing.py'` from the source directory to exercise the rendered GitHub config through Git's signing path with fixture commands. This checks dynamic key selection, not the real 1Password signer or GitHub verification. Test an actual signed commit before claiming the setup works end to end.
