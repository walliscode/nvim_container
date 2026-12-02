#!/usr/bin/env bash
# Tests for bin/nvim-container. Each test checks the docker command printed by --print.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

failures=0
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
mkdir -p "$fixture/drive/.nvim" "$fixture/bin"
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

reset() {
  rm -f "$fixture/config" "$fixture/drive/.nvim/tools.conf"
  printf 'DRIVE=%s\n' "$fixture/drive" > "$fixture/config"
}

write_tools() {
  printf '%s\n' "$1" > "$fixture/drive/.nvim/tools.conf"
}

run_print() {
  NVIM_CONTAINER_CONFIG="$fixture/config" bin/nvim-container --print "$@" 2>&1
}

test_drive_from_host_config_is_mounted() {
  local out ok=no
  reset
  out=$(run_print)
  [[ "$out" == *"-v $fixture/drive:/work"* ]] && ok=yes
  report "DRIVE from the host config is mounted at /work" "$ok"
}

test_drive_tools_file_mounts_git_read_only() {
  local out ok=no
  reset
  write_tools "GIT=$fixture/bin/git"
  out=$(run_print)
  [[ "$out" == *"-v $fixture/bin/git:/opt/tools/git:ro"* && "$out" == *"-e GIT_BINARY_PATH=/opt/tools/git"* ]] && ok=yes
  report "GIT in the drive's tools.conf mounts the binary read-only" "$ok"
}

test_empty_tool_value_is_ignored() {
  local out ok=no
  reset
  write_tools "CLANGD="
  out=$(run_print)
  [[ "$out" == "docker run"* && "$out" != *CLANGD_BINARY_PATH* ]] && ok=yes
  report "an empty CLANGD value mounts nothing" "$ok"
}

test_command_line_overrides_tools_file() {
  local out ok=no
  reset
  write_tools "CLANGD=$fixture/bin/git"
  out=$(run_print --clangd "$fixture/bin/clangd")
  [[ "$out" == *"-v $fixture/bin/clangd:/opt/tools/clangd:ro"* && "$out" != *"/opt/tools/git"* ]] && ok=yes
  report "--clangd overrides CLANGD in tools.conf" "$ok"
}

test_tool_path_in_host_config_is_rejected() {
  local status ok=no
  reset
  printf 'GIT=%s\n' "$fixture/bin/git" >> "$fixture/config"
  run_print >/dev/null; status=$?
  [[ $status -ne 0 ]] && ok=yes
  report "a tool path in the host config is rejected" "$ok"
}

test_unknown_tool_key_is_rejected() {
  local status ok=no
  reset
  write_tools "GITT=$fixture/bin/git"
  run_print >/dev/null; status=$?
  [[ $status -ne 0 ]] && ok=yes
  report "an unknown key in tools.conf exits non-zero" "$ok"
}

test_missing_tool_is_rejected() {
  local status ok=no
  reset
  write_tools "GIT=$fixture/bin/nothere"
  run_print >/dev/null; status=$?
  [[ $status -ne 0 ]] && ok=yes
  report "a tool path that is not an executable exits non-zero" "$ok"
}

test_drive_from_host_config_is_mounted
test_drive_tools_file_mounts_git_read_only
test_empty_tool_value_is_ignored
test_command_line_overrides_tools_file
test_tool_path_in_host_config_is_rejected
test_unknown_tool_key_is_rejected
test_missing_tool_is_rejected

exit "$failures"
