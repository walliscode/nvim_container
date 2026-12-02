# Air-Gapped Neovim Container

A Neovim environment packaged as a container image that runs with no internet access. It is built on a connected machine and loaded into an air-gapped host.

## Language

**Air gap**:
A network with no route to the internet. The container must work fully inside it.
_Avoid_: Offline, isolated network

**Internal network**:
The air-gapped network the container joins. Other internal hosts are reachable from it, but nothing on the internet is.
_Avoid_: No network, offline network

**Personal drive**:
The per-user host directory mounted read-write at `/work`. It holds the user's projects and personal config, and is the only place the container can write.
_Avoid_: Home, workspace, user volume

**Core config**:
The Neovim config and plugins baked into the image. It is read-only and cannot be changed at run time.
_Avoid_: Default config, base config

**Personal config**:
The user's own Neovim config and plugins, kept inside the personal drive. It loads after core config and can override it.
_Avoid_: User config, dotfiles

**Build host**:
The connected machine where the image is built and the tarball is exported.
_Avoid_: CI, builder

**Target host**:
The air-gapped machine where the image tarball is loaded and the container runs.
_Avoid_: Production, server

**Image tarball**:
The exported container image file that moves from the build host to the target host.
_Avoid_: Artifact, bundle

**Vendored plugin**:
A plugin's source, pinned to a specific commit, copied into the image at build time. Nothing is fetched at runtime.
_Avoid_: Installed plugin, managed plugin

**Pinned version**:
A specific commit or release that a vendored plugin, language server, or parser is locked to.
_Avoid_: Latest, floating version

**Expansion candidate**:
A plugin on the reviewed list that is not in the image yet and would be added through a rebuild.
_Avoid_: Optional plugin, future plugin

**Language package**:
The Treesitter parser set for one language, baked into the image. Its language server is an external executable.
_Avoid_: Language support, LSP bundle

**Bundled executable**:
An executable included in the image at build time. It is opted in by a line in the Dockerfile, and is off by default.
_Avoid_: Built-in executable, shipped executable

**External executable**:
An executable not included in the image. The container finds it at run time, from a path override, a search directory, or PATH.
_Avoid_: Host executable, mounted executable

**Requirement**:
An executable or plugin Neovim needs for a feature. Missing requirements are reported at start-up, and the feature stays disabled.
_Avoid_: Dependency check, prerequisite

**Search directory**:
A directory listed in the personal config that Neovim checks for required executables, in order. It is a container path, so it must be mounted to be useful.
_Avoid_: Bin path, lookup path

**Path override**:
An environment variable, `<NAME>_BINARY_PATH`, that gives the full path to one required executable. If set, it is the only source checked for that executable.
_Avoid_: Binary override, path variable
