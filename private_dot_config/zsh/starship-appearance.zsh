# Starship has one palette per config. Select before its precmd hook renders.
[[ "$OSTYPE" == darwin* ]] || return 0

_starship_system_appearance() {
  local config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
  local dark="$config_home/starship.toml"
  local light="$config_home/starship-dawn.toml"

  # Leave explicit, unrelated STARSHIP_CONFIG overrides alone.
  [[ -z "${STARSHIP_CONFIG:-}" || "$STARSHIP_CONFIG" == "$dark" ||
     "$STARSHIP_CONFIG" == "$light" ]] || return 0

  if [[ "$(defaults read -g AppleInterfaceStyle 2>/dev/null)" == Dark ]]; then
    export STARSHIP_CONFIG="$dark"
  else
    export STARSHIP_CONFIG="$light"
  fi
}

autoload -Uz add-zsh-hook
add-zsh-hook precmd _starship_system_appearance
_starship_system_appearance
