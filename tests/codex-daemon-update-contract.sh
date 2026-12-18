#!/usr/bin/env bash
set -euo pipefail
repo_root=$(git rev-parse --show-toplevel)
task_tmp=$(mktemp -d)
trap 'rm -rf "$task_tmp"' EXIT
mkdir -p "$task_tmp/bin"
cp "$repo_root/.zsh/bin/"{shell-update,refresh-completions}.zsh "$task_tmp/bin/"
printf 'zsh "${0:A:h}/refresh-completions.zsh"\n' > "$task_tmp/bin/shell-bootstrap.zsh"
cat > "$task_tmp/bin/codex" <<'MOCK'
#!/bin/sh
printf '%s\n' "$*" >> "$TASK_LOG"
case "$1" in
  --version)
    if [ -e "$TASK_STATE" ]; then
      [ "$SCENARIO" != version-failure ] || exit 1
      printf 'codex-cli %s\n' "$AFTER_VERSION"
    else
      printf 'codex-cli 0.179.0\n'
    fi ;;
  update)
    touch "$TASK_STATE"
    printf 'Checking for updates\n'
    printf 'Update diagnostic\n' >&2
    printf '\033[32m🎉 Update ran successfully! Please restart Codex.\033[0m\n'
    exit "$CLI_EXIT" ;;
  completion)
    [ "$SCENARIO" != completion-failure ] || exit 1
    printf '# Codex completion\n' ;;
esac
MOCK
cat > "$task_tmp/bin/mise" <<'MOCK'
#!/bin/sh
[ "$1" != completion ] || printf '# mise completion\n'
exit 0
MOCK
chmod +x "$task_tmp/bin/codex" "$task_tmp/bin/mise"
for scenario in changed unchanged cli-failure daemon-failure version-failure completion-failure; do
  cli_exit=0 expected_exit=0 after_version=0.180.0
  case "$scenario" in
    unchanged) after_version=0.179.0 ;;
    cli-failure) after_version=0.179.0; cli_exit=1; expected_exit=1 ;;
    daemon-failure) cli_exit=1; expected_exit=1 ;;
    version-failure|completion-failure) expected_exit=1 ;;
  esac
  : > "$task_tmp/log"
  rm -f "$task_tmp/state"
  mkdir -p "$task_tmp/cache-root/zsh/completions"
  printf '# old completion\n' > "$task_tmp/cache-root/zsh/completions/_codex"
  actual_exit=0
  PATH="$task_tmp/bin:/usr/bin:/bin" TASK_LOG="$task_tmp/log" TASK_STATE="$task_tmp/state" \
    CLI_EXIT="$cli_exit" SCENARIO="$scenario" \
    AFTER_VERSION="$after_version" XDG_CACHE_HOME="$task_tmp/cache-root" TMPDIR=/tmp \
    zsh "$task_tmp/bin/shell-update.zsh" > "$task_tmp/output" 2>&1 || actual_exit=$?
  [[ "$actual_exit" == "$expected_exit" ]]
  grep -Fxq 'Checking for updates' "$task_tmp/output"
  grep -Fxq 'Update diagnostic' "$task_tmp/output"
  case "$scenario" in
    changed|daemon-failure|completion-failure)
      [[ $(grep -Fc 'Update ran successfully! Please restart Codex.' "$task_tmp/output") == 1 ]]
      grep -Fxq '🎉 Update ran successfully! Please restart Codex.' "$task_tmp/output" ;;
    *) ! grep -Fq 'Update ran successfully! Please restart Codex.' "$task_tmp/output" ;;
  esac
  if [[ "$scenario" == changed || "$scenario" == daemon-failure ]]; then
    grep -Fxq '# Codex completion' "$task_tmp/cache-root/zsh/completions/_codex"
  else
    grep -Fxq '# old completion' "$task_tmp/cache-root/zsh/completions/_codex"
  fi
  case "$scenario" in
    cli-failure|unchanged|version-failure)
      diff -u <(printf '%s\n' --version update --version) "$task_tmp/log" ;;
    *)
      expected=(--version update --version 'completion zsh')
      [[ "$scenario" == completion-failure ]] || expected+=(--version)
      diff -u <(printf '%s\n' "${expected[@]}") "$task_tmp/log" ;;
  esac
done
echo 'codex-daemon-update-contract: passed'
