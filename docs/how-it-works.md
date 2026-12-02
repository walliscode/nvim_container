# How it works

A short guide to the design and the test harness, with pseudocode and flow diagrams.
Source of truth for requirements: spec #2 and its child tickets.

## Layers

The container is built from three layers. Each one is mounted or baked in separately.

```mermaid
flowchart TB
    subgraph Image["Image (built on build host, read-only)"]
        Core["Core config and plugins<br/>/home/dev/.config/nvim"]
        Nvim["Neovim v0.12.6"]
    end
    subgraph Drive["Personal drive (host: user/COMPANY_USER_NAME)"]
        Work["/work  (read-write)"]
        Personal["/work/.nvim/  personal config and plugins"]
    end
    Core --> Run["Running container"]
    Nvim --> Run
    Work --> Run
    Personal -. "loaded after core" .-> Run
```

## Network

The container runs on an internal-only Docker network. Internal hosts are reachable, the internet is not.

```mermaid
flowchart LR
    C["nvim container"] -->|"allowed"| I["internal host<br/>(e.g. GitLab)"]
    C -.->|"blocked: no route"| N["public internet"]
```

## Start-up

```text
function start_container(user):
    drive  = "user/" + env.COMPANY_USER_NAME
    run nvim with:
        network  = nvim-internal            # internal-only, no default route
        user     = host uid:gid             # so files on the drive are owned by the user
        mount    = drive -> /work           # the only writable location
    nvim loads:
        1. core init.lua                    # baked into the image
        2. /work/.nvim/init.lua if present  # personal overrides, loaded last
    then checks requirements:
        for each entry in the requirements table:
            if the executable or plugin is missing:
                report it in the start-up notice and in :checkhealth, with its fix step
                disable the features that need it
        each required executable NAME is found in this order:
            1. env NAME_BINARY_PATH, if set (a full path; if it is missing, the executable is missing)
            2. each search directory in the personal config, in order
            3. PATH
        if found: run NAME --version (failure = "found but will not run")
        prepend the resolved directory to vim.env.PATH
        :checkhealth reports NAME, its version, and where it was found
```

```mermaid
flowchart TD
    A([start container]) --> B[core init.lua]
    B --> C{"/work/.nvim/init.lua exists?"}
    C -- yes --> D[load personal init.lua<br/>overrides core]
    C -- no --> E[core config only]
    D --> F([Neovim ready])
    E --> F
```

## Test harness

`tests/build-and-test.sh` builds the image as a candidate, runs every check against it, then either keeps it or removes it. `tests/run.sh` runs the checks against an image it is given and never builds or deletes one.

```text
function build_and_test(name = "nvim-container", context = "."):
    CANDIDATE = name + ":candidate"
    fail if the git tree has uncommitted changes            # tagged builds must be reproducible
    VERSIONED = name + ":" + nvim_version + "-" + git_sha
    build CANDIDATE from context             # fail (and remove candidate) if the build fails
    build GIT_TEST = CANDIDATE + git        # adds git, used only by the gitsigns check; fail if the build fails
    if run(image = CANDIDATE) passes:
        tag CANDIDATE as name:latest and VERSIONED
        remove CANDIDATE tag
        print total image size and layer sizes
        exit 0
    else:
        remove CANDIDATE tag                 # no passing tag is written
        exit 1

function run(image, checks_dir = tests/checks):
    NETWORK = "nvim-container-test-" + pid
    on exit:
        remove NETWORK
    create NETWORK with --internal           # fail the run if it cannot be created
    failed = false
    for each file in checks_dir/*.sh:
        source file
        for each function named check_*:
            if function succeeds:
                print PASS: name
            else:
                print FAIL: name              # to stderr
                failed = true
            unset function
    exit non-zero if failed
```

```mermaid
flowchart TD
    S([build-and-test.sh]) --> Build[build nvim-container:candidate]
    Build -->|fail| X1([remove candidate, exit 1])
    Build --> Run[run.sh against candidate]
    Run --> Done{all checks pass?}
    Done -- yes --> Tag[tag latest and version-sha<br/>print sizes, remove candidate]
    Tag --> OK([exit 0])
    Done -- no --> Bad([remove candidate, exit 1])
```

## Checks

Each check is a function named `check_*` in `tests/checks/`. It returns 0 for pass and non-zero for fail. Checks test behaviour from outside the container.

| File | Check | Behaviour |
| --- | --- | --- |
| `startup.sh` | `check_nvim_starts_on_internal_network` | Neovim starts and reports v0.12.6 |
| `plugins.sh` | `check_<plugin>_loads`, `check_<plugin>_is_pinned` (one pair per plugin) | each vendored plugin loads from `pack/vendor/start` and is pinned to a full commit in the Dockerfile |
| `plugins.sh` | `check_only_the_five_plugins_are_vendored`, `check_no_plugin_manager_runs_at_startup` | exactly the reviewed five are vendored, and no plugin manager loads |
| `plugins.sh` | `check_git_is_not_bundled_by_default`, `check_startup_reports_only_the_git_and_clangd_notices` | git is not on PATH in the default image, and headless start-up prints nothing but the git and clangd notices |
| `mounts.sh` | `check_work_is_writable` | the container user can write to `/work` |
| `navigation.sh` | `check_telescope_finds_project_files_offline`, `check_gitsigns_shows_changed_line_offline`, `check_gitsigns_is_detached_when_git_is_missing` | Telescope lists a fixture file in `/work`, gitsigns reports a changed line offline, and gitsigns stays detached with git missing |
| `network.sh` | `check_internet_is_unreachable` | a public IP cannot be reached |

```text
function check_internet_is_unreachable():
    result = run container on NETWORK:
        bash: connect to 1.1.1.1:443 with a 5 second timeout
    if result succeeded:
        print "container reached the internet"
        return failure
    return success
```

## Harness tests

`tests/run_test.sh` tests the harness itself with fixture images and fixture checks, so the harness is driven by tests too.

```text
function test(name, fixture checks, expectation):
    dir = write fixture checks
    output, status = run tests/run.sh with NVIM_TEST_CHECKS_DIR = dir
    assert expectation(output, status)

tests:
    passing check   -> exit 0, "PASS: check_..." printed
    failing check   -> exit non-zero, "FAIL: check_..." printed
    check runs      -> NETWORK is an internal network
    check runs      -> TEST_IMAGE exists while checks run
    after the run   -> TEST_IMAGE and NETWORK are gone
```

## Status

| Ticket | Issue | State |
| --- | --- | --- |
| 01 minimal image | #3 | done, closed |
| 13 test harness | #17 | PR #20 |
| 12 internal reachability | #16 | not started |
| 02 vendored plugins | #4 | not started |
