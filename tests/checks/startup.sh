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

check_image_base_is_arch_linux() {
  in_container 'test -f /etc/arch-release' >/dev/null 2>&1 \
    || { echo "the image base is not Arch Linux" >&2; return 1; }
}

check_image_provides_libraries_for_host_git() {
  in_container 'test -e /usr/lib/libz-ng.so.2 && test -e /usr/lib/libpcre2-8.so.0' >/dev/null 2>&1 \
    || { echo "the image is missing libraries that a host git needs (libz-ng, libpcre2)" >&2; return 1; }
}
