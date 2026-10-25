# Sourced by every zsh (login, interactive, scripts). Keep it fast and silent.
typeset -U path fpath

export EDITOR="micro"
export VISUAL="$EDITOR"

# Keep toolchains and caches out of ~ (the installer uses the same paths)
export CARGO_HOME="$HOME/.local/share/cargo"
export RUSTUP_HOME="$HOME/.local/share/rustup"
export NVM_DIR="$HOME/.local/share/nvm"
export npm_config_cache="$HOME/.cache/npm"

# History next to the rest of the config; OMZ's lib/history.zsh would fall back to ~/.zsh_history
HISTFILE="$ZDOTDIR/.zsh_history"

path=("$CARGO_HOME/bin" $path)
[[ -r "$HOME/.local/bin/env" ]] && . "$HOME/.local/bin/env"
