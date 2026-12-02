#!/usr/bin/env bash
startup_output() {
  in_container "${1:+$1 }nvim --headless -c 'qa!' 2>&1"
}

health_output() {
  in_container "${1:+$1 }nvim --headless -c \"lua vim.cmd('checkhealth requirements'); vim.fn.writefile(vim.api.nvim_buf_get_lines(0, 0, -1, false), '/tmp/health.txt')\" -c 'qa!' >/dev/null 2>&1; cat /tmp/health.txt"
}

git_fixture() {
  echo "mkdir -p $1 && printf '#!/bin/sh\necho git version 2.39.5\n' > $1/git && chmod +x $1/git"
}

check_missing_executable_is_reported_and_nvim_starts() {
  local out
  out=$(startup_output GIT_BINARY_PATH=/nonexistent/git) || { echo "nvim did not start with git missing: $out" >&2; return 1; }
  [[ "$out" == *git* && "$out" == *GIT_BINARY_PATH* ]] \
    || { echo "missing git was not reported with a fix step: $out" >&2; return 1; }
}

check_missing_executable_lists_searched_paths() {
  local out
  out=$(in_container "PATH=/nowhere /opt/nvim/bin/nvim --headless -c 'qa!' 2>&1")
  [[ "$out" == *"/nowhere/git"* ]] \
    || { echo "missing git did not list the PATH locations searched: $out" >&2; return 1; }
}

check_override_to_missing_file_has_no_fallback() {
  local out
  out=$(in_container "$(git_fixture /tmp/fxa) && GIT_BINARY_PATH=/nonexistent/git nvim --headless -c \"lua io.write(require('requirements').find('git').path and 'found' or 'missing')\" -c 'qa!' 2>&1")
  [[ "$out" == *missing* ]] \
    || { echo "a missing override fell back to another source: $out" >&2; return 1; }
}

check_valid_override_is_found_silently() {
  local out
  out=$(in_container "$(git_fixture /tmp/fxb) && GIT_BINARY_PATH=/tmp/fxb/git nvim --headless -c 'qa!' 2>&1") \
    || { echo "nvim did not start with a valid override: $out" >&2; return 1; }
  [[ "$out" != *GIT_BINARY_PATH* ]] || { echo "a valid override still reported git: $out" >&2; return 1; }
}

check_executable_that_will_not_run_is_reported() {
  local out
  out=$(startup_output GIT_BINARY_PATH=/bin/false)
  [[ "$out" == *"will not run"* ]] \
    || { echo "an executable that fails --version was not reported: $out" >&2; return 1; }
}

check_search_directory_is_checked_before_path() {
  local out
  out=$(in_container "$(git_fixture /tmp/fx) && $(git_fixture /tmp/fxp) && PATH=/tmp/fxp:/opt/nvim/bin:/usr/bin:/bin nvim --headless --cmd \"lua vim.notify = function() end\" -c \"lua vim.g.executable_search_dirs = {'/tmp/fx'}; local r = require('requirements').find('git'); io.write(r.path .. ' ' .. r.source)\" -c 'qa!' 2>&1")
  [[ "$out" == "/tmp/fx/git search" ]] \
    || { echo "expected the search directory to win over PATH, got: $out" >&2; return 1; }
}

check_path_is_the_final_fallback() {
  local out
  out=$(in_container "$(git_fixture /tmp/fxq) && PATH=/tmp/fxq:/opt/nvim/bin:/usr/bin:/bin nvim --headless --cmd \"lua vim.notify = function() end\" -c \"lua local r = require('requirements').find('git'); io.write(r.path .. ' ' .. r.source)\" -c 'qa!' 2>&1")
  [[ "$out" == "/tmp/fxq/git path" ]] \
    || { echo "expected PATH as the final fallback, got: $out" >&2; return 1; }
}

check_found_executable_directory_is_on_path() {
  local out
  out=$(in_container "$(git_fixture /tmp/fx2) && GIT_BINARY_PATH=/tmp/fx2/git nvim --headless --cmd \"lua vim.notify = function() end\" -c \"lua io.write(vim.fn.exepath('git'))\" -c 'qa!' 2>&1")
  [[ "$out" == "/tmp/fx2/git" ]] \
    || { echo "a found executable's directory is not on PATH, exepath gave: $out" >&2; return 1; }
}

check_missing_plugin_is_reported() {
  local out
  out=$(in_container "nvim --headless --cmd \"lua package.preload.gitsigns = function() error('boom') end\" -c 'qa!' 2>&1")
  [[ "$out" == *"gitsigns.nvim did not load"* ]] \
    || { echo "a plugin that fails to load was not reported: $out" >&2; return 1; }
}

check_checkhealth_reports_version_and_source() {
  local out
  out=$(in_container "$(git_fixture /tmp/fxh) && PATH=/tmp/fxh:/opt/nvim/bin:/usr/bin:/bin nvim --headless -c \"lua vim.cmd('checkhealth requirements'); vim.fn.writefile(vim.api.nvim_buf_get_lines(0, 0, -1, false), '/tmp/health.txt')\" -c 'qa!' >/dev/null 2>&1; cat /tmp/health.txt")
  [[ "$out" == *"git version"*"PATH"* && "$out" == *"gitsigns.nvim loaded"* ]] \
    || { echo ":checkhealth requirements does not show the executable, its source, and the plugins: $out" >&2; return 1; }
}

check_checkhealth_reports_missing_executable_with_fix() {
  local out
  out=$(health_output GIT_BINARY_PATH=/nonexistent/git)
  [[ "$out" == *"GIT_BINARY_PATH"* ]] \
    || { echo ":checkhealth does not show the fix for missing git: $out" >&2; return 1; }
}
