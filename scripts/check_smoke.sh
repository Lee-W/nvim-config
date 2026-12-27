#!/usr/bin/env bash
# Neovim can report callback errors on stderr while returning exit status 0.
set -eu
log=$(mktemp)
trap 'rm -f "$log"' EXIT
status=0
nvim --headless -i NONE "$@" \
  "+lua local ok, err = pcall(dofile, 'scripts/check_config.lua'); if not ok then vim.api.nvim_err_writeln(err); vim.cmd('cquit 1') end" \
  +qa >"$log" 2>&1 || status=$?
cat "$log"
if [ "$status" -ne 0 ]; then exit "$status"; fi
if grep -Eq 'Error (in|detected|executing)|Lua callback:|E[0-9]+: |stack traceback:' "$log"; then
  echo "Unexpected Neovim error during smoke checks" >&2
  exit 1
fi
grep -q 'Configuration smoke checks: ok' "$log"
