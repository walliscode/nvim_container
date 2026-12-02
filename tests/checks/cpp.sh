#!/usr/bin/env bash
# C/C++ language support. clangd is an external executable, so these checks mount one in.
# NVIM_TEST_CLANGD must point at a real clangd binary on the build host for the diagnostic check.

cpp_fixture() {
  local dir
  dir=$(mktemp -d)
  printf 'int main(void) { return undefined_name; }\n' > "$dir/bad.c"
  printf 'int main(void) { return 0; }\n' > "$dir/good.c"
  printf '%s' "$1" > "$dir/probe.lua"
  echo "$dir"
}

check_clangd_is_not_in_image() {
  in_container 'command -v clangd' >/dev/null 2>&1 \
    && { echo "clangd is baked into the image; it must be provided at run time" >&2; return 1; }
  return 0
}

check_missing_clangd_is_reported_and_nvim_starts() {
  local out
  out=$(in_container "nvim --headless -c 'qa!' 2>&1") || { echo "nvim failed at startup" >&2; return 1; }
  [[ "$out" == *clangd* && "$out" == *CLANGD_BINARY_PATH* ]] \
    || { echo "missing clangd was not reported with its fix: $out" >&2; return 1; }
}

check_clangd_found_in_search_directory_is_reported() {
  local fx out
  fx=$(mktemp -d)
  printf '#!/bin/sh\necho clangd version 23.1.5\n' > "$fx/clangd"
  chmod +x "$fx/clangd"
  out=$(docker run --rm --network "$NETWORK" --user "$(id -u):$(id -g)" -v "$fx:/fx:ro" \
    --entrypoint sh "$TEST_IMAGE" -c \
    "nvim --headless -c \"lua vim.g.executable_search_dirs = {'/fx'}\" -c \"lua vim.cmd('checkhealth requirements'); vim.fn.writefile(vim.api.nvim_buf_get_lines(0, 0, -1, false), '/tmp/health.txt')\" -c 'qa!' >/dev/null 2>&1; cat /tmp/health.txt" 2>&1)
  rm -rf "$fx"
  [[ "$out" == *"clangd version 23.1.5"* && "$out" == *"search directory"* ]] \
    || { echo "clangd in a search directory was not reported in :checkhealth: $out" >&2; return 1; }
}

check_clangd_reports_diagnostic_for_c_error() {
  local clangd="${NVIM_TEST_CLANGD:-}" fx out
  [[ -n "$clangd" && -x "$clangd" ]] \
    || { echo "set NVIM_TEST_CLANGD to a clangd binary on the build host" >&2; return 1; }
  fx=$(cpp_fixture "local req = require('requirements')
local buf = vim.fn.bufadd('/fx/bad.c')
vim.fn.bufload(buf)
vim.bo[buf].filetype = 'c'
vim.lsp.start({ name = 'clangd', cmd = { req.find('clangd').path }, root_dir = '/fx' }, { bufnr = buf })
local ok = vim.wait(30000, function() return #vim.diagnostic.get(buf) > 0 end, 100)
io.write(ok and 'DIAGNOSTIC' or 'NO DIAGNOSTIC')")
  out=$(docker run --rm --network "$NETWORK" --user "$(id -u):$(id -g)" \
    -v "$fx:/fx" -v "$clangd:/opt/tools/clangd:ro" -e CLANGD_BINARY_PATH=/opt/tools/clangd \
    --entrypoint sh "$TEST_IMAGE" -c "nvim --headless -c 'luafile /fx/probe.lua' -c 'qa!' 2>&1")
  rm -rf "$fx"
  [[ "$out" == *DIAGNOSTIC* && "$out" != *"NO DIAGNOSTIC"* ]] \
    || { echo "clangd did not report a diagnostic for the C error: $out" >&2; return 1; }
}

parser_highlights() {
  local lang=$1 sample=$2 fx out
  fx=$(cpp_fixture "local buf = vim.api.nvim_create_buf(false, true)
vim.api.nvim_buf_set_lines(buf, 0, -1, false, { '$sample' })
local root = vim.treesitter.get_parser(buf, '$lang'):parse()[1]:root()
local query = vim.treesitter.query.get('$lang', 'highlights')
local n = 0
for _ in query:iter_captures(root, buf) do n = n + 1 end
io.write('captures=' .. n)")
  out=$(docker run --rm --network "$NETWORK" --user "$(id -u):$(id -g)" -v "$fx:/fx" \
    --entrypoint sh "$TEST_IMAGE" -c "nvim --headless -c 'luafile /fx/probe.lua' -c 'qa!' 2>&1")
  rm -rf "$fx"
  local count
  count=$(sed -n 's/.*captures=\([0-9]*\).*/\1/p' <<<"$out")
  [[ -n "$count" && "$count" -gt 0 ]]
}

check_c_parser_highlights() {
  parser_highlights c 'int main(void) { return 0; }' \
    || { echo "the C parser returned no highlight captures" >&2; return 1; }
}

check_cpp_parser_highlights() {
  parser_highlights cpp 'class Foo { public: int bar() const; };' \
    || { echo "the C++ parser returned no highlight captures" >&2; return 1; }
}

check_parser_versions_are_pinned() {
  grep -qE '^ARG TS_C_REV=[0-9a-f]{40}$' Dockerfile \
    && grep -qE '^ARG TS_CPP_REV=[0-9a-f]{40}$' Dockerfile \
    || { echo "C or C++ parser is not pinned to a full commit in Dockerfile" >&2; return 1; }
}
