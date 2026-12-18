#!/usr/bin/env zsh
set -euo pipefail

typeset -gr ZSH_CONFIG_DIR=${0:A:h:h}

case ${1:-} in
  '') ;;
  --dry-run)
    print -- 'shell-update: would update Codex; on version change, refresh Codex completion; then upgrade Zimfw, Zimfw modules, Starship, and mise'
    print -- 'shell-update: would update mise-managed tools and refresh completions'
    exit 0
    ;;
  -h|--help)
    print -- "Usage: ${0:t} [--dry-run]"
    print -- 'Upgrade shell tools explicitly; bootstrap remains install-only unless --update is passed.'
    exit 0
    ;;
  *)
    print -u2 -- "${0:t}: unknown option: $1"
    exit 2
    ;;
esac

typeset -a failures=()
typeset -i codex_updated=0
if (( $+commands[codex] )); then
  if codex_before=$(command codex --version); then
    command codex update | sed '/🎉 Update ran successfully! Please restart Codex\./d' || failures+=(codex)
    hash -r
    if codex_after=$(command codex --version); then
      if [[ $codex_before != $codex_after ]]; then
        codex_updated=1
        print -- '🎉 Update ran successfully! Please restart Codex.'
      else
        print -- 'shell-update: Codex unchanged; skipping Codex completion refresh'
      fi
    else
      failures+=(codex-version)
    fi
  else
    failures+=(codex)
  fi
fi

hash -r
DOTFILES_CODEX_UPDATED=$codex_updated zsh "$ZSH_CONFIG_DIR/bin/shell-bootstrap.zsh" --update || failures+=(shell)

if (( $+commands[mise] )); then
  command mise up || failures+=(mise)
elif [[ -x "$HOME/.local/bin/mise" ]]; then
  command "$HOME/.local/bin/mise" up || failures+=(mise)
fi

if (( ${#failures} )); then
  print -u2 -- "shell-update: failed: ${failures[*]}"
  exit 1
fi
print -- 'shell-update: complete'
