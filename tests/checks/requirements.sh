#!/usr/bin/env bash
check_missing_executable_is_reported_and_nvim_starts() {
  local out
  out=$(docker run --rm --network "$NETWORK" -e GIT_BINARY_PATH=/nonexistent/git "$TEST_IMAGE" --headless -c 'qa!' 2>&1) \
    || { echo "nvim did not start with git missing: $out" >&2; return 1; }
  [[ "$out" == *git* && "$out" == *GIT_BINARY_PATH* ]] \
    || { echo "missing git was not reported with a fix step: $out" >&2; return 1; }
}

check_override_to_missing_file_has_no_fallback() {
  local out
  out=$(docker run --rm --network "$NETWORK" -e GIT_BINARY_PATH=/nonexistent/git "$TEST_IMAGE" --headless -c 'lua io.write(require("requirements").find("git") and "found" or "missing")' -c 'qa!' 2>&1)
  [[ "$out" == *missing* ]] \
    || { echo "a missing override fell back to another source: $out" >&2; return 1; }
}

check_valid_override_is_found_silently() {
  local out
  out=$(docker run --rm --network "$NETWORK" -e GIT_BINARY_PATH=/usr/bin/git "$TEST_IMAGE" --headless -c 'qa!' 2>&1) \
    || { echo "nvim did not start with a valid override: $out" >&2; return 1; }
  [[ -z "$out" ]] || { echo "a valid override still printed: $out" >&2; return 1; }
}

check_executable_that_will_not_run_is_reported() {
  local out
  out=$(docker run --rm --network "$NETWORK" -e GIT_BINARY_PATH=/bin/false "$TEST_IMAGE" --headless -c 'qa!' 2>&1)
  [[ "$out" == *"will not run"* ]] \
    || { echo "an executable that fails --version was not reported: $out" >&2; return 1; }
}

check_search_directory_is_checked_before_path() {
  local out
  out=$(in_container "mkdir -p /tmp/fx && printf '#!/bin/sh\necho fixture\n' > /tmp/fx/git && chmod +x /tmp/fx/git && nvim --headless -c \"lua vim.g.executable_search_dirs = {'/tmp/fx'}; local p, s = require('requirements').find('git'); io.write(p .. ' ' .. s)\" -c 'qa!' 2>&1")
  [[ "$out" == "/tmp/fx/git search directory" ]] \
    || { echo "expected the search directory to win over PATH, got: $out" >&2; return 1; }
}

check_path_is_the_final_fallback() {
  local out
  out=$(in_container "nvim --headless -c \"lua local p, s = require('requirements').find('git'); io.write(p .. ' ' .. s)\" -c 'qa!' 2>&1")
  [[ "$out" == "/usr/bin/git PATH" ]] \
    || { echo "expected PATH as the final fallback, got: $out" >&2; return 1; }
}

check_checkhealth_reports_version_and_source() {
  local out
  out=$(in_container "nvim --headless -c \"lua vim.cmd('checkhealth requirements'); vim.fn.writefile(vim.api.nvim_buf_get_lines(0, 0, -1, false), '/tmp/health.txt')\" -c 'qa!' >/dev/null 2>&1; cat /tmp/health.txt")
  [[ "$out" == *"git"*"PATH"* ]] \
    || { echo ":checkhealth requirements does not show git and its source: $out" >&2; return 1; }
}

check_checkhealth_reports_missing_executable_with_fix() {
  local out
  out=$(docker run --rm --network "$NETWORK" -e GIT_BINARY_PATH=/nonexistent/git --entrypoint sh "$TEST_IMAGE" -c "nvim --headless -c \"lua vim.cmd('checkhealth requirements'); vim.fn.writefile(vim.api.nvim_buf_get_lines(0, 0, -1, false), '/tmp/health.txt')\" -c 'qa!' >/dev/null 2>&1; cat /tmp/health.txt")
  [[ "$out" == *"GIT_BINARY_PATH"* ]] \
    || { echo ":checkhealth does not show the fix for missing git: $out" >&2; return 1; }
}
