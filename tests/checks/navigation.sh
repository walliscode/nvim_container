#!/usr/bin/env bash
fixture_repo() {
  local dir
  dir=$(mktemp -d)
  echo hi > "$dir/README.md"
  echo x > "$dir/main.c"
  git -C "$dir" init -q
  git -C "$dir" add .
  git -C "$dir" -c user.name=test -c user.email=test@example.com commit -qm init
  echo changed > "$dir/README.md"
  echo "$dir"
}

project_in_container() {
  docker run --rm --network "$NETWORK" -v "$1:/work" --entrypoint sh "$TEST_IMAGE" -c "$2"
}

git_test_image() {
  local tag="$TEST_IMAGE-git"
  docker build -q -t "$tag" - >/dev/null 2>&1 <<DOCKERFILE
FROM $TEST_IMAGE
USER root
RUN apt-get update && apt-get install -y --no-install-recommends git && rm -rf /var/lib/apt/lists/*
USER dev
DOCKERFILE
  echo "$tag"
}

check_telescope_finds_project_files_offline() {
  local dir out
  dir=$(fixture_repo)
  out=$(project_in_container "$dir" "nvim --headless -c \"lua require('telescope.builtin').find_files({ cwd = '/work' }); vim.wait(3000); local st = require('telescope.state'); local p = st.get_status(st.get_existing_prompt_bufnrs()[1]).picker; local names = {}; for e in p.manager:iter() do table.insert(names, e.value) end; io.write(table.concat(names, ' '))\" -c 'qa!' 2>&1")
  rm -rf "$dir"
  [[ "$out" == *main.c* ]] \
    || { echo "Telescope find_files did not list the fixture file: $out" >&2; return 1; }
}

check_gitsigns_shows_changed_line_offline() {
  local dir out tag
  tag=$(git_test_image) || { echo "could not build the git test image" >&2; return 1; }
  dir=$(fixture_repo)
  out=$(docker run --rm --network "$NETWORK" -v "$dir:/work" --entrypoint sh "$tag" -c "nvim --headless -c 'edit /work/README.md' -c \"lua vim.wait(10000, function() local d = vim.b.gitsigns_status_dict; return d ~= nil and (d.changed or 0) > 0 end); io.write(tostring((vim.b.gitsigns_status_dict or {}).changed or 0))\" -c 'qa!' 2>&1")
  rm -rf "$dir"
  docker rmi -f "$tag" >/dev/null 2>&1
  [[ "$out" == "1" ]] \
    || { echo "gitsigns did not report the changed line, got: $out" >&2; return 1; }
}

check_gitsigns_is_detached_when_git_is_missing() {
  local dir out
  dir=$(fixture_repo)
  out=$(project_in_container "$dir" "GIT_BINARY_PATH=/nonexistent/git nvim --headless -c 'edit /work/README.md' -c \"lua vim.wait(3000); io.write(vim.b.gitsigns_status_dict and 'attached' or 'detached')\" -c 'qa!' 2>&1")
  rm -rf "$dir"
  [[ "$out" == *detached* ]] \
    || { echo "gitsigns attached although git is missing: $out" >&2; return 1; }
  [[ "$out" == *"git not found"* ]] \
    || { echo "the notice does not name git: $out" >&2; return 1; }
}
