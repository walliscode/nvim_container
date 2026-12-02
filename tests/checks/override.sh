#!/usr/bin/env bash
# Personal config in /work/.nvim/ overrides and extends the core config.

override_drive() {
  local drive
  drive=$(mktemp -d)
  mkdir -p "$drive/.nvim"
  [[ -n "${1:-}" ]] && printf '%s\n' "$1" > "$drive/.nvim/init.lua"
  echo "$drive"
}

override_run() {
  local drive=$1 lua=$2 out
  out=$(docker run --rm --network "$NETWORK" --user "$(id -u):$(id -g)" -v "$drive:/work" \
    --entrypoint sh "$TEST_IMAGE" -c "nvim --headless -c \"lua $lua\" -c 'qa!' 2>&1")
  printf '%s' "$out"
}

check_no_personal_config_starts_with_core() {
  local drive out
  drive=$(override_drive)
  out=$(override_run "$drive" "io.write('SW=' .. vim.o.shiftwidth)")
  rm -rf "$drive"
  [[ "$out" == *SW=4* ]] \
    || { echo "core setup did not run with no personal config: $out" >&2; return 1; }
}

check_personal_setting_overrides_core() {
  local drive out
  drive=$(override_drive "vim.opt.shiftwidth = 2")
  out=$(override_run "$drive" "io.write('SW=' .. vim.o.shiftwidth)")
  rm -rf "$drive"
  [[ "$out" == *SW=2* ]] \
    || { echo "personal shiftwidth did not override the core value: $out" >&2; return 1; }
}

check_personal_plugin_loads_after_core() {
  local drive out
  drive=$(override_drive)
  mkdir -p "$drive/.nvim/pack/personal/start/probe/plugin"
  printf "vim.g.probe_saw_telescope = vim.fn.exists(':Telescope') == 2 and 'yes' or 'no'\n" \
    > "$drive/.nvim/pack/personal/start/probe/plugin/probe.lua"
  out=$(override_run "$drive" "io.write('PROBE=' .. (vim.g.probe_saw_telescope or 'unset'))")
  rm -rf "$drive"
  [[ "$out" == *PROBE=yes* ]] \
    || { echo "personal plugin did not load after core plugins: $out" >&2; return 1; }
}

check_personal_search_dir_is_used_by_requirements() {
  local drive out
  drive=$(override_drive 'vim.g.executable_search_dirs = { "/work/tools" }')
  mkdir -p "$drive/tools"
  printf '#!/bin/sh\necho git version 2.39.5\n' > "$drive/tools/git"
  chmod +x "$drive/tools/git"
  out=$(override_run "$drive" "local r = require('requirements').find('git'); io.write('FOUND=' .. r.path .. ' ' .. r.source)")
  rm -rf "$drive"
  [[ "$out" == *"FOUND=/work/tools/git search"* ]] \
    || { echo "personal search directory was not used by the requirements check: $out" >&2; return 1; }
}
