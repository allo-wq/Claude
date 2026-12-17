#!/usr/bin/env bash
# Type-check and lint every Luau file against Roblox's API.
# Usage: tools/check.sh            (whole project)
#        tools/check.sh src/server (one folder)
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${LUAU_BIN:-/tmp/claude-0/s/593245723663/scratchpad/luau}"
cd "$ROOT"
"$BIN/rojo" sourcemap default.project.json -o sourcemap.json >/dev/null || { echo "rojo sourcemap failed"; exit 2; }
TARGET="${1:-src}"
"$BIN/luau-lsp" analyze \
  --sourcemap=sourcemap.json \
  --definitions="$BIN/globalTypes.d.luau" \
  --base-luaurc=.luaurc \
  --flag:LuauSolverV2=false \
  "$TARGET" 2>&1 | grep -v -e '^$' -e '^\[INFO\]' -e 'didChangeWatchedFiles'
status=${PIPESTATUS[0]}
# Also make sure every file compiles (syntax).
fail=0
while IFS= read -r f; do
  if ! "$BIN/luau-compile" --text "$f" >/dev/null 2>"${TMPDIR:-/tmp}/luau_compile_err_$$"; then
    echo "SYNTAX: $f"; cat "${TMPDIR:-/tmp}/luau_compile_err_$$"; fail=1
  fi
done < <(find "$TARGET" -name '*.luau' -o -name '*.lua' | sort)
if [ $status -eq 0 ] && [ $fail -eq 0 ]; then echo "CHECK OK"; else echo "CHECK FAILED"; exit 1; fi
