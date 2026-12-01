#!/usr/bin/env bash
check_work_is_writable() {
  in_container 'touch /work/probe' >/dev/null 2>&1 \
    || { echo "/work is not writable by the container user" >&2; return 1; }
}

check_work_files_are_owned_by_host_user() {
  local drive
  drive=$(mktemp -d)
  docker run --rm --network "$NETWORK" --user "$(id -u):$(id -g)" \
    -v "$drive:/work" --entrypoint sh "$TEST_IMAGE" -c 'touch /work/probe' >/dev/null 2>&1 \
    || { rm -rf "$drive"; echo "could not write under the mounted /work" >&2; return 1; }
  local owner
  owner=$(stat -c %u "$drive/probe")
  rm -rf "$drive"
  [[ "$owner" == "$(id -u)" ]] \
    || { echo "file under /work is owned by uid $owner, expected $(id -u)" >&2; return 1; }
}

check_core_config_is_read_only() {
  local out
  out=$(docker run --rm --network "$NETWORK" --user 1000:1000 \
    --entrypoint sh "$TEST_IMAGE" -c \
    'touch /home/dev/.config/nvim/probe 2>&1 && echo WRITABLE; touch /home/dev/.config/nvim/pack/vendor/start/probe 2>&1 && echo WRITABLE; echo checked' 2>&1)
  [[ "$out" != *WRITABLE* && "$out" == *checked* ]] \
    || { echo "core config is writable by the container user: $out" >&2; return 1; }
}

check_yank_sends_osc52() {
  local out
  out=$( (sleep 3; printf 'ihello\033'; sleep 1; printf 'yy'; sleep 1; printf ':qa!\r'; sleep 1) \
    | timeout 60 docker run --rm -i --network "$NETWORK" --user "$(id -u):$(id -g)" \
        -e TERM=xterm-256color --entrypoint sh "$TEST_IMAGE" \
        -c "script -qec 'nvim' /dev/null" 2>&1)
  [[ "$out" == *']52;c;aGVsbG8K'* ]] \
    || { echo "yank did not send an OSC 52 sequence for hello" >&2; return 1; }
}
