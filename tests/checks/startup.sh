#!/usr/bin/env bash
check_nvim_starts_on_internal_network() {
  local version
  local errfile
  errfile=$(mktemp)
  version=$(docker run --rm --network "$NETWORK" "$TEST_IMAGE" \
    nvim --headless -c "lua local v = vim.version(); io.write(v.major .. '.' .. v.minor .. '.' .. v.patch)" -c 'qa!' 2>"$errfile") \
    || { echo "nvim did not start: $(cat "$errfile")" >&2; rm -f "$errfile"; return 1; }
  rm -f "$errfile"
  [[ "$version" == "$NVIM_VERSION" ]] \
    || { echo "expected Neovim v$NVIM_VERSION, got: $version" >&2; return 1; }
}
