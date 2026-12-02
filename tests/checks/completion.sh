#!/usr/bin/env bash
# LSP attach and completion through clangd, using Neovim's built-in LSP completion.
# NVIM_TEST_CLANGD must point at a real clangd binary on the build host.

completion_probe() {
  local fx
  fx=$(mktemp -d)
  printf 'int helper_value = 1;\nint main(void) {\n  return helper_v;\n}\n' > "$fx/complete.c"
  cat > "$fx/probe.lua" <<'EOF'
local buf = vim.fn.bufadd('/fx/complete.c')
vim.fn.bufload(buf)
vim.bo[buf].filetype = 'c'
local attached = vim.wait(30000, function()
  return #vim.lsp.get_clients({ name = 'clangd', bufnr = buf }) > 0
end, 100)
if not attached then
  io.write('NOT ATTACHED')
  return
end
local client = vim.lsp.get_clients({ name = 'clangd', bufnr = buf })[1]
local res = client:request_sync('textDocument/completion', {
  textDocument = { uri = vim.uri_from_bufnr(buf) },
  position = { line = 2, character = 17 },
}, 10000, buf)
local items = res and res.result and (res.result.items or res.result) or {}
local found = false
for _, item in ipairs(items) do
  if vim.trim(item.label) == 'helper_value' then found = true end
end
io.write(found and 'COMPLETION OK' or 'NO COMPLETION')
EOF
  echo "$fx"
}

completion_run() {
  local clangd="${NVIM_TEST_CLANGD:-}" fx out
  [[ -n "$clangd" && -x "$clangd" ]] \
    || { echo "set NVIM_TEST_CLANGD to a clangd binary on the build host" >&2; return 1; }
  fx=$(completion_probe)
  out=$(docker run --rm --network "$NETWORK" --user "$(id -u):$(id -g)" \
    -v "$fx:/fx" -v "$clangd:/opt/tools/clangd:ro" -e CLANGD_BINARY_PATH=/opt/tools/clangd \
    --entrypoint sh "$TEST_IMAGE" -c "nvim --headless -c 'luafile /fx/probe.lua' -c 'qa!' 2>&1")
  rm -rf "$fx"
  printf '%s' "$out"
}

check_clangd_attaches_to_c_buffer_offline() {
  local out
  out=$(completion_run) || return 1
  [[ "$out" != *"NOT ATTACHED"* && "$out" == *COMPLETION* ]] \
    || { echo "clangd did not attach to a C buffer offline: $out" >&2; return 1; }
}

check_completion_returns_expected_item() {
  local out
  out=$(completion_run) || return 1
  [[ "$out" == *"COMPLETION OK"* ]] \
    || { echo "completion did not return helper_value at the known position: $out" >&2; return 1; }
}
