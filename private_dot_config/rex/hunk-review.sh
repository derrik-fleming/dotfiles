#!/bin/sh
# Rex may retain a PATH from before the appearance-aware launcher was installed.
export PATH="$HOME/.local/bin:$PATH"
# Remember a PR base per branch in this repository's local Git config.
review() {
  branch=$(git symbolic-ref --quiet --short HEAD) || {
    printf 'Check out a branch before reviewing.\n' >&2
    return 1
  }
  key="branch.$branch.hunkBase"
  base=$(git config --local --get "$key") || base=
  if [ -z "$base" ]; then
    printf 'Available base branches:\n'
    git for-each-ref --format='  %(refname:short)' refs/heads refs/remotes || return 1
    printf '\nBase branch for %s (e.g. origin/main): ' "$branch"
    IFS= read -r base || return 1
    [ -n "$base" ] || return 1
    if [ "$base" = "$branch" ] || [ "$base" = "refs/heads/$branch" ]; then
      printf 'Choose a base other than the current branch.\n' >&2
      return 1
    fi
    git show-ref --verify --quiet "refs/heads/$base" ||
      git show-ref --verify --quiet "refs/remotes/$base" || {
        printf 'Unknown local or remote-tracking branch: %s\n' "$base" >&2
        return 1
      }
    merge_base=$(git merge-base "$base" HEAD) || return 1
    git config --local "$key" "$base" || return 1
  else
    merge_base=$(git merge-base "$base" HEAD) || return 1
  fi
  printf 'Reviewing %s against %s.\n' "$branch" "$base"
  printf 'To choose another base: git config --local --unset %s\n' "$key"
  hunk diff "$merge_base" HEAD
}

review || {
  printf '\nReview failed. Press Enter to close.\n' >&2
  IFS= read -r ignored
  exit 1
}
