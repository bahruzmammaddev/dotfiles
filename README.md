# dotfiles

Personal dotfiles and environment configuration.

## Layout

The repository keeps tracked configuration files grouped by application domain and links them into the home directory as symlinks. Each tracked path is registered in the `manifest` array in `install.sh` and `uninstall.sh`, where the value before the colon is the repository path and the value after it is the destination. Special prefixes resolve platform-specific destinations on Linux, macOS and Windows: `__vscode__`, `__sublime__`, `__zed__`, `__go__`, `__pip__`, `__poetry__` and `__ruff__`. Existing destination files are moved into `~/.dotfiles_backup/<timestamp>` before a link is created.

```text
dotfiles/
├── shell/        shell startup, starship, mise, prettier
├── git/          git, gh, lazygit configs
├── editor/       Neovim, Vim, VS Code, Sublime Text, Zed, EditorConfig
├── terminal/     tmux, ghostty
├── lang/         npm, pip, Go, Python, clang, gradle, maven
├── db/           MariaDB, PostgreSQL
├── docker/       Docker client and daemon example
├── packages/     Homebrew Brewfile, Arch list, Debian/Ubuntu and Fedora lists, Windows winget manifest
├── tools/        cross-platform Downloads sorter + setup (Linux/WSL systemd, macOS LaunchAgent)
├── archive/      disabled Atom configuration
├── .github/      CI and test workflows
├── install.sh    install packages and link configs into $HOME
├── uninstall.sh  remove managed links and restore backups
├── packages.sh   install packages and configure runtime services
└── README.md
```

### Root files

`install.sh` is the main entry point. It runs `packages.sh` when package installation is enabled, migrates an existing Git identity, creates `~/.gitconfig.local` when needed, links every available tracked config, installs configured editor extensions and packages, and syncs Neovim plugins. `uninstall.sh` removes managed symlinks and restores the newest matching backup, for either every tracked config or a single selected config. `packages.sh` upgrades and installs packages for Arch/Omarchy, Debian/Ubuntu/Mint/Pop!_OS, Fedora/RHEL-like distributions, macOS and Windows, applies runtime and default-application settings, syncs Neovim plugins, and can dump the current package state on Homebrew/Arch. `README.md` documents setup and daily workflows. `.gitignore` excludes local secrets and editor clutter, while `.gitattributes` normalizes text files to LF line endings.

### shell

This folder holds interactive shell configuration. `bashrc`, `bash_profile`, `profile`, `zshenv` and `zshrc` set history, completion, aliases, PATH entries, tool initialization for starship, zoxide, fzf and mise, and default `EDITOR`, `VISUAL`, `PAGER`, `BROWSER` and `TERMINAL` values. `inputrc` configures readline history search and word movement. `starship.toml` defines the minimal prompt. `mise/config.toml` declares the shared Node.js, Prettier and TypeScript tools, and `prettier/` holds the Prettier formatting options and ignore rules linked to `~/.prettierrc` and `~/.prettierignore`.

### git

`gitconfig` defines Git defaults such as branch naming, rebasing, merge display, aliases and the global ignore file. It includes `~/.gitconfig.local` for machine-specific values. `gitignore_global` excludes common build and system artifacts, and `gitconfig.local.example` shows the expected local identity and credential format. `gh/config.yml` stores non-secret GitHub CLI preferences, and `lazygit/config.yml` configures the terminal Git interface.

### editor

`nvim/` is a LazyVim configuration linked as a full directory to `~/.config/nvim`. Its `init.lua` loads LazyVim, `lua/config/` contains options, keymaps, autocmds, the lazy plugin manager setup and the remote clipboard module, and `lua/plugins/` defines themes and small plugin tweaks. `lazy-lock.json` pins plugin revisions, `lazyvim.json` records enabled extras, `stylua.toml` formats Lua, and `plugin/after/transparency.lua` adjusts highlight transparency. `vim/vimrc` provides the plain Vim configuration. `vscode/` holds settings, keybindings and `extensions.txt` for reproducible VS Code-compatible extensions. `sublime/` holds preferences, Package Control configuration, Prettier and hidden color scheme files, and `zed/` holds settings, keymap, the `omazed` theme and `extensions.txt` for Zed auto-install entries. `editorconfig/editorconfig` provides shared whitespace rules.

### terminal

`tmux.conf` configures terminal multiplexing and clipboard integration, while `ghostty.config` configures the Ghostty terminal and its appearance. They are linked to `~/.config/tmux/tmux.conf` and `~/.config/ghostty/config`.

### lang

This folder holds language and build-tool configuration. `npm/npmrc` sets npm defaults, `pip/pip.conf` sets Python package behavior, `go/env` configures Go modules and toolchains, `python/ruff.toml` configures Ruff linting/formatting, `python/poetry-config.toml` enables in-project Poetry virtualenvs, `clang/` holds `clang-format` and `clang-tidy` styles, `gradle/gradle.properties` sets Gradle defaults, and `maven/settings.xml` configures Maven settings. Destinations follow each tool's OS conventions: XDG paths on Linux, Library/Application Support on macOS for Go/pip/Poetry, and APPDATA on Windows for VS Code, Sublime Text, Zed, Go, pip, Poetry and Ruff.

### db

`mariadb/my.cnf` configures local MariaDB or MySQL clients and is linked to `~/.my.cnf`. `postgresql/psqlrc` configures the interactive PostgreSQL client and is linked to `~/.psqlrc`. The scripts initialize and start database services, but they do not create databases, roles or passwords.

### docker

`config.json` contains the Docker client configuration linked to `~/.docker/config.json`. `daemon.json.example` is a reference daemon configuration that is not linked automatically and can be copied manually when needed.

### packages

`packages/linux.txt` is the reproducible Arch/Omarchy package list, with official packages under `@pacman` and foreign/AUR packages under `@aur`. `packages/Brewfile` lists macOS Homebrew formulae, taps and casks. `packages/debian.txt` lists additional apt packages for Debian, Ubuntu, Linux Mint and Pop!_OS, and `packages/fedora.txt` lists additional dnf packages for Fedora/RHEL-like systems. `packages/windows/winget.json` lists Windows applications installed by winget. The manifests and `packages.sh` core mappings cover Java/JVM tooling, Go and Go analysis tools, JavaScript package managers/linters and Python tooling (JDK/Kotlin, Maven/Gradle, Go/gopls/delve/golangci-lint/gofumpt/govulncheck/staticcheck, Node/npm/pnpm/yarn/bun/TypeScript/Prettier/ESLint, Python/uv/pipx/Ruff/mypy/Black/pytest/Poetry, plus desktop apps). Packages unavailable in a distro's default repositories are installed by `packages.sh` fallbacks (npm/pipx/go install or official upstream binaries) or skipped when no mapping exists. Running `./packages.sh --dump` refreshes Homebrew or Arch package lists from the current machine; Debian/Fedora manifests are curated and can be refreshed with `./packages.sh`. When `chruby` or `ruby-install` packages are unavailable, `packages.sh` builds them from source into `~/.local`, and `shell/zshrc` loads chruby from both system and user-local paths. Windows winget imports the same core toolchains where packages exist (Temurin JDK, Go, Node LTS, pnpm, Yarn, Bun, Python 3.13, uv, Ruff, golangci-lint and mise); install Maven, Gradle, Kotlin and remaining Go/Python tools with mise or the package's own manager after import.

### tools

`tools/downloads-sorter` sorts new top-level files in `~/Downloads` into `apps`, `archives`, `audio`, `configs`, `desktop`, `documents`, `images`, `others`, `public`, `templates` and `videos`. It skips hidden files, symlinks, partial downloads and files younger than 3 seconds, never overwrites (adds ` (1)` suffixes), and is linked to `~/.local/bin/downloads-sorter`. `tools/downloads-setup.sh` creates that folder layout, points XDG user folders into the Downloads categories on Linux/WSL, installs the systemd --user path/timer units from `tools/systemd/` on Linux/WSL, and installs/loads a LaunchAgent (`WatchPaths` + `StartInterval`) on macOS. `install.sh` calls this setup automatically after linking configs. The sorter can also be run manually with `~/.local/bin/downloads-sorter --dry-run`.

### archive

`archive/` keeps disabled configurations for reference. It contains the discontinued Atom configuration, and the installer never links anything from this folder. `archive/README.md` explains that status.

### .github

`workflows/ci.yml` runs syntax checks, shellcheck, manifest consistency checks and configuration format validation. `workflows/test.yml` tests installation, single-config removal and full uninstallation in sandbox homes on Linux and macOS, then verifies WSL installation, removal and package dry-run output, and previews package/OS upgrade plans inside Debian, Ubuntu and Fedora containers.

## Bootstrap on a new machine

The shell bootstrap is the shortest path on a fresh Unix-like machine. It installs Git when missing, clones the repository to `~/Projects/dotfiles` or updates it with a fast-forward pull when it already exists, and runs `./install.sh`.

```sh
curl -fsSL https://gist.githubusercontent.com/bahruzmammaddev/c871894b5743b48bdc72a842068fbd70/raw/dotfiles-bootstrap.sh | bash
```

To clone and install manually, run the same two steps yourself:

```sh
git clone https://github.com/bahruzmammaddev/dotfiles.git ~/Projects/dotfiles && cd ~/Projects/dotfiles && ./install.sh
```

On Windows, the PowerShell bootstrap requests administrator access, installs the Windows application and toolchain packages from the same winget list (Git, Chrome, VS Code, Windows Terminal, PowerShell 7, 7-Zip, Ghostty, Temurin JDK, Go, golangci-lint, Node.js, pnpm, Yarn, Bun, Python, uv, Ruff and mise), sets Windows Terminal as the default terminal, opens the default apps page for Chrome, enables systemd in the Ubuntu WSL distribution, installs curl and Git inside it, and then runs the shell bootstrap there.

Windows git-bash/MSYS linking resolves `APPDATA` and `LOCALAPPDATA` through `cygpath`, uses native symlinks when available, and falls back to directory junctions/file hardlinks or a content-matching copy. The same link and uninstall behavior applies on macOS and Linux, with XDG paths on Linux, `Library/Application Support` on macOS, and roaming APPDATA paths on Windows.

```powershell
winget import --import-file packages\windows\winget.json --accept-package-agreements --accept-source-agreements
mise use -g maven@latest gradle@latest kotlin@latest
go install golang.org/x/tools/gopls@latest
go install github.com/go-delve/delve/cmd/dlv@latest
go install github.com/golangci/golangci-lint/cmd/golangci-lint@latest
go install mvdan.cc/gofumpt@latest
go install golang.org/x/vuln/cmd/govulncheck@latest
go install honnef.co/go/tools/cmd/staticcheck@latest
npm install -g typescript prettier eslint pnpm yarn
uv tool install ruff
uv tool install mypy
uv tool install black
uv tool install pytest
uv tool install poetry
```

```powershell
irm https://gist.githubusercontent.com/bahruzmammaddev/c871894b5743b48bdc72a842068fbd70/raw/dotfiles-bootstrap.ps1 | iex
```

The current bootstrap scripts are hosted in public Gist [`c871894b5743b48bdc72a842068fbd70`](https://gist.github.com/bahruzmammaddev/c871894b5743b48bdc72a842068fbd70). They upgrade and install supported packages and run the dotfiles installer for Linux, macOS, WSL and Windows bootstrap flows.

## Usage

Run `./install.sh` to install packages and link configurations, `./install.sh --no-packages` to refresh links without touching packages, and `./packages.sh` to install packages and configure runtime services and default applications without linking files.

The installer is cross-platform and performs these editor-addon tasks when supported:

- VS Code, VS Code Insiders and VSCodium install missing IDs from `editor/vscode/extensions.txt`.
- Sublime Text bootstraps Package Control, restores `installed_packages`, and falls back to cloning the GitHub Theme package.
- Zed adds IDs from `editor/zed/extensions.txt` to `auto_install_extensions` in settings.
- LazyVim/Lazy.nvim syncs plugins from the tracked lock and extra configuration.

`./packages.sh --dry-run` previews package actions, `./packages.sh --defaults` applies default application handlers, `./packages.sh --sync-neovim` syncs Neovim only, and `./packages.sh --dump` refreshes a platform package list. Configurations are skipped when their required application command is unavailable, and existing destination files are backed up before replacement.

### Upgrades

`./packages.sh` upgrades installed packages before installing new ones by default. Use `./packages.sh --no-upgrade` to skip that step, `./packages.sh --upgrade` to upgrade installed packages only, `./packages.sh --upgrade-os` (or `--distro-upgrade`) to run the distribution/OS release upgrade flow, and `./packages.sh --upgrade-all` to run both. Combine any mode with `--dry-run` to print the planned commands without making changes.

- Arch/Omarchy: `pacman -Syu` for packages and rolling release updates.
- Debian/Ubuntu/Mint/Pop!_OS: `apt-get update` and `apt-get upgrade` for packages; `--upgrade-os` updates Debian apt sources to the next stable codename from `distro-info` before `apt-get full-upgrade`, or runs `do-release-upgrade` on Ubuntu and Ubuntu derivatives.
- Fedora: `dnf makecache` and `dnf upgrade` for packages; `--upgrade-os` downloads the next Fedora release with `dnf system-upgrade download` and prints the reboot command to apply it. Other RHEL-like systems run `dnf upgrade` and `dnf distro-sync`; major RHEL upgrades still follow the vendor procedure.
- macOS: `brew update && brew upgrade` for packages and `softwareupdate --install --all` for OS updates.
- Windows: `winget upgrade --all` for packages; Windows Update/Settings remains the OS update path.

## Packages

The package lists are not symlinked, so package operations run from inside the repository. On macOS, `brew bundle --file=packages/Brewfile` installs the listed formulae and casks, `brew bundle cleanup --file=packages/Brewfile --force` removes items not in the list, and `brew bundle dump --file=packages/Brewfile --force` refreshes the list from the current system. On Arch, `./packages.sh` installs `packages/linux.txt` through pacman and an available AUR helper, and `./packages.sh --dump` regenerates `packages/linux.txt`. On Debian/Ubuntu/Mint/Pop!_OS, `./packages.sh` uses apt with `packages/debian.txt` plus the core tool mappings, then installs missing language tools through npm, pipx, Go or upstream binaries. On Fedora and RHEL-like distributions, it uses `dnf`/`dnf5` with `packages/fedora.txt` plus the same mappings and fallbacks. On Windows, `winget import --import-file packages/windows/winget.json --accept-package-agreements --accept-source-agreements` installs the manifest (or use the PowerShell bootstrap); `./packages.sh --upgrade` runs `winget upgrade --all` from git-bash/MSYS. `packages/Brewfile` and `packages/windows/winget.json` are kept aligned with the Linux app list, and Windows setup runs inside WSL via the PowerShell bootstrap. Use `./packages.sh --dry-run` to review the selected package names and planned upgrade actions before applying them.

## Machine-specific git identity

Git identity and GitHub credential helpers live in `~/.gitconfig.local`, which is untracked and included by `git/gitconfig`. On first install, an existing identity in a non-symlinked `~/.gitconfig` is migrated into `~/.gitconfig.local` without overwriting an existing local file. When no local file exists, the installer creates one with default name and email values, GitHub and Gist credential helpers backed by `gh auth git-credential`, and private permissions. Set `DOTFILES_GIT_NAME` and `DOTFILES_GIT_EMAIL` before the first install to override those defaults, and use `git/gitconfig.local.example` as a reference for manual editing.

## Adding a new config

Place the new file in the folder that matches its purpose. Add a `source:target` entry to the `manifest` array in both `install.sh` and `uninstall.sh`, using a target relative to the home directory or a special `__vscode__`, `__sublime__`, `__zed__`, `__go__`, `__pip__`, `__poetry__` or `__ruff__` prefix. If the config requires an application command before linking, also add a matching case in `requiredCommandsFor` in `install.sh`. Run `./install.sh --no-packages` to create the link. The installer reports whether the file was linked, already linked or skipped, backs up an existing destination first, and leaves the change visible in both the install and uninstall flows. On Windows/MSYS, linking prefers native symlinks, then junctions/hardlinks, and falls back to a tracked copy when symlink privileges are unavailable; uninstall removes only links/copies that still match the repository. For example, a new prompt config is placed at `shell/example.toml`, registered as `shell/example.toml:.config/example.toml`, linked with `./install.sh --no-packages`, and then committed with the manifest updates.

## Removing a single tracked config

Run `./uninstall.sh <path>` to remove one managed symlink without touching the rest. The path can be the repository path such as `editor/vim/vimrc`, the installed path relative to home such as `.vimrc`, or an absolute destination path. The script only removes a symlink that points into this repository, restores the newest backup for that destination when one exists, and exits with an error when the path matches no manifest entry. To retire a config permanently instead of only unlinking it, also delete its file from the repository and remove its entry from the `manifest` arrays in `install.sh` and `uninstall.sh`.

## Uninstalling everything

Run `./uninstall.sh` without arguments to remove every managed symlink and restore the newest backup for each destination. Destinations that are not symlinks into this repository are skipped, so unrelated files are left untouched, and installed packages, services and runtime settings remain in place. The repository itself is untouched, so delete the clone manually if you want it gone. Open a new shell after uninstalling to pick up restored configuration files.

## What is intentionally not tracked

Sensitive material stays outside the repository, including SSH keys, GPG keys, authentication tokens, secret environment files and the machine-local `~/.gitconfig.local`. Shell history, completion caches, editor swap files and language toolchains or caches are also excluded, along with framework installs such as Oh My Zsh and language runtime directories. The root `.gitignore` ignores local overrides, environment files, backups, swap files and common system clutter, and the bootstrap creates machine-specific files separately.

## Manual steps

Run `gh auth login` once to authenticate and enable the Git credential helper, then sign out and back in to apply the zsh login shell and docker group; if the shell did not change, run `chsh -s "$(command -v zsh)"`.

Create database users, databases and passwords for MariaDB/MySQL, PostgreSQL and MongoDB yourself, because the scripts only initialize and start the services. On WSL, keep systemd enabled in `/etc/wsl.conf` if services do not start.

If mise reports an untrusted configuration, run `mise trust ~/.config/mise/config.toml`. Open Neovim and run `:Lazy sync` if plugins did not finish syncing during setup.

On macOS, accept interactive Homebrew and Xcode Command Line Tools prompts, then choose GUI default applications in System Settings.

On Windows, approve the administrator prompt, keep App Installer available for winget, reboot if WSL requests it, finish the Ubuntu user creation, and select Google Chrome in Default Apps because Windows cannot script that choice.

Package coverage is platform-aware: Arch/Omarchy installs `packages/linux.txt`, macOS uses `packages/Brewfile`, Windows uses winget, Debian/Ubuntu/Mint/Pop!_OS use apt with `packages/debian.txt`, and Fedora/RHEL-like systems use dnf with `packages/fedora.txt`; all Unix package flows share the core tool mappings and upstream fallbacks. AUR packages require `yay` or `paru`. Run `./packages.sh --dry-run` to review Linux package and upgrade actions before installing, and run the explicit `--upgrade-os` flow separately when you are ready to change distribution releases.
