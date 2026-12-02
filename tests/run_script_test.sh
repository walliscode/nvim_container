#!/usr/bin/env bash
# Tests for bin/nvim-container. Each test checks the docker command printed by --print.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

failures=0
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
mkdir -p "$fixture/drive" "$fixture/bin"
printf '#!/bin/sh\necho fake\n' > "$fixture/bin/git"
chmod +x "$fixture/bin/git"
printf '#!/bin/sh\necho fake clangd\n' > "$fixture/bin/clangd"
chmod +x "$fixture/bin/clangd"

report() {
  local name=$1 ok=$2
  if [[ "$ok" == yes ]]; then
    echo "PASS: $name"
  else
    echo "FAIL: $name" >&2
    failures=$((failures + 1))
  fi
}

write_config() {
  printf '%s\n' "$1" > "$fixture/config"
}

run_print() {
  NVIM_CONTAINER_CONFIG="$fixture/config" bin/nvim-container --print "$@" 2>&1
}

test_config_mounts_git_binary_read_only() {
  local out ok=no
  write_config "DRIVE=$fixture/drive
GIT=$fixture/bin/git"
  out=$(run_print)
  [[ "$out" == *"-v $fixture/bin/git:/opt/tools/git:ro"* && "$out" == *"-e GIT_BINARY_PATH=/opt/tools/git"* ]] && ok=yes
  report "config GIT mounts the binary read-only and sets GIT_BINARY_PATH" "$ok"
}

test_empty_value_is_ignored() {
  local out ok=no
  write_config "DRIVE=$fixture/drive
CLANGD="
  out=$(run_print)
  [[ "$out" == "docker run"* && "$out" != *CLANGD_BINARY_PATH* && "$out" != *"/opt/tools/clangd"* ]] && ok=yes
  report "an empty CLANGD value mounts nothing" "$ok"
}

test_config_drive_is_used() {
  local out ok=no
  write_config "DRIVE=$fixture/drive"
  out=$(run_print)
  [[ "$out" == *"-v $fixture/drive:/work"* ]] && ok=yes
  report "DRIVE from the config is mounted at /work" "$ok"
}

test_command_line_overrides_config() {
  local out ok=no
  write_config "DRIVE=$fixture/drive
CLANGD=$fixture/bin/git"
  out=$(run_print --clangd "$fixture/bin/clangd")
  [[ "$out" == *"-v $fixture/bin/clangd:/opt/tools/clangd:ro"* && "$out" != *"/opt/tools/git"* ]] && ok=yes
  report "--clangd overrides the CLANGD value in the config" "$ok"
}

test_unknown_config_key_is_rejected() {
  local status ok=no
  write_config "DRIVE=$fixture/drive
GITT=$fixture/bin/git"
  run_print >/dev/null; status=$?
  [[ $status -ne 0 ]] && ok=yes
  report "an unknown config key exits non-zero" "$ok"
}

test_missing_tool_is_rejected() {
  local status ok=no
  write_config "DRIVE=$fixture/drive
GIT=$fixture/bin/nothere"
  run_print >/dev/null; status=$?
  [[ $status -ne 0 ]] && ok=yes
  report "a tool path that is not an executable exits non-zero" "$ok"
}

test_config_drive_is_used
test_config_mounts_git_binary_read_only
test_empty_value_is_ignored
test_command_line_overrides_config
test_unknown_config_key_is_rejected
test_missing_tool_is_rejected

exit "$failures"
