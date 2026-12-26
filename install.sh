#!/usr/bin/env bash
set -euo pipefail

repositoryDirectory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
backupDirectory="$HOME/.dotfiles_backup/$(date +%Y%m%d-%H%M%S)"

for extraPath in \
  "$HOME/.local/share/mise/shims" \
  "$HOME/.local/bin" \
  /opt/homebrew/opt/llvm/bin \
  /usr/local/opt/llvm/bin; do
  if [[ -d "$extraPath" ]]; then
    PATH="$PATH:$extraPath"
  fi
done
export PATH

case "$(uname -s)" in
  Darwin)
    vscodeUserDirectory="$HOME/Library/Application Support/Code/User"
    sublimeDirectory="$HOME/Library/Application Support/Sublime Text"
    ;;
  *)
    vscodeUserDirectory="$HOME/.config/Code/User"
    sublimeDirectory="$HOME/.config/sublime-text"
    ;;
esac

manifest=(
  "shell/bashrc:.bashrc"
  "shell/bash_profile:.bash_profile"
  "shell/inputrc:.inputrc"
  "shell/profile:.profile"
  "shell/starship.toml:.config/starship.toml"
  "shell/zshenv:.zshenv"
  "shell/zshrc:.zshrc"
  "git/gitconfig:.gitconfig"
  "git/gitignore_global:.gitignore_global"
  "git/gh/config.yml:.config/gh/config.yml"
  "editor/nvim:.config/nvim"
  "editor/vim/vimrc:.vimrc"
  "editor/vscode/settings.json:__vscode__/settings.json"
  "editor/vscode/keybindings.json:__vscode__/keybindings.json"
  "editor/sublime/Packages/User/Preferences.sublime-settings:__sublime__/Packages/User/Preferences.sublime-settings"
  "editor/sublime/Packages/User/Package Control.sublime-settings:__sublime__/Packages/User/Package Control.sublime-settings"
  "editor/sublime/Packages/User/prettierd_format.sublime-settings:__sublime__/Packages/User/prettierd_format.sublime-settings"
  "editor/sublime/Packages/User/Terminus/Terminus.hidden-color-scheme:__sublime__/Packages/User/Terminus/Terminus.hidden-color-scheme"
  "editor/zed/settings.json:.config/zed/settings.json"
  "editor/zed/keymap.json:.config/zed/keymap.json"
  "editor/zed/themes/omazed.json:.config/zed/themes/omazed.json"
  "editor/editorconfig/editorconfig:.editorconfig"
  "shell/prettier/prettierrc.json:.prettierrc"
  "shell/prettier/prettierignore:.prettierignore"
  "lang/npm/npmrc:.npmrc"
  "lang/pip/pip.conf:.config/pip/pip.conf"
  "lang/clang/clang-format:.clang-format"
  "lang/clang/clang-tidy:.clang-tidy"
  "lang/gradle/gradle.properties:.gradle/gradle.properties"
  "lang/maven/settings.xml:.m2/settings.xml"
  "docker/config.json:.docker/config.json"
  "db/mariadb/my.cnf:.my.cnf"
  "db/postgresql/psqlrc:.psqlrc"
  "terminal/tmux.conf:.config/tmux/tmux.conf"
  "terminal/ghostty.config:.config/ghostty/config"
  "git/lazygit/config.yml:.config/lazygit/config.yml"
  "shell/mise/config.toml:.config/mise/config.toml"
  "tools/downloads-sorter:.local/bin/downloads-sorter"
)

requiredCommandsFor() {
  case "$1" in
    shell/starship.toml)            echo "starship" ;;
    shell/mise/config.toml)         echo "mise" ;;
    shell/prettier/*)               echo "prettier" ;;
    git/gh/config.yml)              echo "gh" ;;
    git/lazygit/config.yml)         echo "lazygit" ;;
    editor/nvim)                    echo "nvim" ;;
    editor/vim/vimrc)               echo "vim" ;;
    editor/vscode/*)                echo "code" ;;
    editor/sublime/*)               echo "subl" ;;
    editor/zed/*)                   echo "zed zeditor" ;;
    terminal/tmux.conf)             echo "tmux" ;;
    terminal/ghostty.config)        echo "ghostty" ;;
    lang/npm/npmrc)                 echo "npm" ;;
    lang/pip/pip.conf)              echo "pip pip3" ;;
    lang/clang/clang-format)        echo "clang-format" ;;
    lang/clang/clang-tidy)          echo "clang-tidy" ;;
    lang/gradle/gradle.properties)  echo "gradle" ;;
    lang/maven/settings.xml)        echo "mvn" ;;
    docker/config.json)             echo "docker" ;;
    db/mariadb/my.cnf)              echo "mariadb mysql" ;;
    db/postgresql/psqlrc)           echo "psql" ;;
    *)                              echo "" ;;
  esac
}

hasAnyCommand() {
  local commandName
  for commandName in $1; do
    if command -v "$commandName" >/dev/null 2>&1; then
      return 0
    fi
  done
  return 1
}

resolveTarget() {
  case "$1" in
    __vscode__/*)  printf '%s/%s\n' "$vscodeUserDirectory" "${1#__vscode__/}" ;;
    __sublime__/*) printf '%s/%s\n' "$sublimeDirectory" "${1#__sublime__/}" ;;
    *)             printf '%s/%s\n' "$HOME" "$1" ;;
  esac
}

migrateGitIdentity() {
  local configPath="$HOME/.gitconfig"
  local localConfigPath="$HOME/.gitconfig.local"
  [[ -f "$configPath" && ! -L "$configPath" ]] || return 0
  [[ -e "$localConfigPath" ]] && return 0

  local userName userEmail signingKey
  userName="$(git config --file "$configPath" --get user.name 2>/dev/null || true)"
  userEmail="$(git config --file "$configPath" --get user.email 2>/dev/null || true)"
  signingKey="$(git config --file "$configPath" --get user.signingkey 2>/dev/null || true)"
  if [[ -z "$userName" && -z "$userEmail" && -z "$signingKey" ]]; then
    return 0
  fi

  {
    echo "[user]"
    if [[ -n "$userName" ]]; then printf '\tname = %s\n' "$userName"; fi
    if [[ -n "$userEmail" ]]; then printf '\temail = %s\n' "$userEmail"; fi
    if [[ -n "$signingKey" ]]; then printf '\tsigningkey = %s\n' "$signingKey"; fi
  } > "$localConfigPath"
  chmod 600 "$localConfigPath"
  printf 'MIGRATED  ~/.gitconfig [user] -> ~/.gitconfig.local\n'
}

createDefaultGitIdentity() {
  local localConfigPath="$HOME/.gitconfig.local"
  [[ -e "$localConfigPath" ]] && return 0
  local defaultName="${DOTFILES_GIT_NAME:-Bahruz Mammadov}"
  local defaultEmail="${DOTFILES_GIT_EMAIL:-bahruzmammadov.dev@gmail.com}"
  {
    echo "[user]"
    printf '\tname = %s\n' "$defaultName"
    printf '\temail = %s\n' "$defaultEmail"
    echo
    echo '[credential "https://github.com"]'
    printf '\thelper =\n'
    printf '\thelper = !gh auth git-credential\n'
    echo
    echo '[credential "https://gist.github.com"]'
    printf '\thelper =\n'
    printf '\thelper = !gh auth git-credential\n'
  } > "$localConfigPath"
  chmod 600 "$localConfigPath"
  printf 'CREATED   ~/.gitconfig.local (default identity)\n'
}

linkedCount=0
alreadyLinkedCount=0
skippedCount=0

linkConfig() {
  local entry="$1"
  local sourcePath="$repositoryDirectory/${entry%%:*}"
  local targetPath
  targetPath="$(resolveTarget "${entry#*:}")"

  if [[ ! -e "$sourcePath" ]]; then
    printf 'SKIP      %s (missing in repo)\n' "${entry%%:*}"
    skippedCount=$((skippedCount + 1))
    return 0
  fi

  local requiredCommands
  requiredCommands="$(requiredCommandsFor "${entry%%:*}")"
  if [[ -n "$requiredCommands" ]] && ! hasAnyCommand "$requiredCommands"; then
    printf 'SKIP      %s (requires %s)\n' "${entry%%:*}" "${requiredCommands// / or }"
    skippedCount=$((skippedCount + 1))
    return 0
  fi

  if [[ -L "$targetPath" && "$(readlink "$targetPath")" == "$sourcePath" ]]; then
    printf 'OK        %s\n' "${targetPath#"$HOME"/}"
    alreadyLinkedCount=$((alreadyLinkedCount + 1))
    return 0
  fi

  mkdir -p "$(dirname "$targetPath")"

  if [[ -e "$targetPath" || -L "$targetPath" ]]; then
    local relativePath="${targetPath#"$HOME"/}"
    local backupPath="$backupDirectory/$relativePath"
    mkdir -p "$(dirname "$backupPath")"
    mv "$targetPath" "$backupPath"
    printf 'BACKUP    %s -> %s\n' "$relativePath" "${backupPath#"$HOME"/}"
  fi

  ln -s "$sourcePath" "$targetPath"
  printf 'LINKED    %s -> %s\n' "${targetPath#"$HOME"/}" "$sourcePath"
  linkedCount=$((linkedCount + 1))
}

syncEditorExtensions() {
  local extensionList="$repositoryDirectory/editor/vscode/extensions.txt"
  local vscodeCommand=""

  for candidate in code code-insiders codium; do
    if command -v "$candidate" >/dev/null 2>&1; then
      vscodeCommand="$candidate"
      break
    fi
  done

  if [[ -n "$vscodeCommand" && -f "$extensionList" ]]; then
    local installedExtensions
    installedExtensions="$($vscodeCommand --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]')"
    local extension
    while IFS= read -r extension; do
      extension="${extension%%#*}"
      extension="$(printf '%s' "$extension" | xargs)"
      [[ -n "$extension" ]] || continue
      if ! printf '%s\n' "$installedExtensions" | grep -Fxqi "$extension"; then
        echo "==> Installing $vscodeCommand extension: $extension"
        $vscodeCommand --install-extension "$extension" --force >/dev/null 2>&1 \
          || echo "  could not install $extension"
      fi
    done < "$extensionList"
  fi

  if command -v subl >/dev/null 2>&1; then
    local sublimeInstalledDirectory=""
    case "$(uname -s)" in
      Darwin)
        sublimeInstalledDirectory="$HOME/Library/Application Support/Sublime Text/Installed Packages"
        ;;
      MINGW*|MSYS*|CYGWIN*)
        sublimeInstalledDirectory="${APPDATA:-$HOME/AppData/Roaming}/Sublime Text/Installed Packages"
        ;;
      *)
        sublimeInstalledDirectory="$HOME/.config/sublime-text/Installed Packages"
        ;;
    esac

    mkdir -p "$sublimeInstalledDirectory"
    local sublimePackagesDirectory=""
    case "$(uname -s)" in
      Darwin)
        sublimePackagesDirectory="$HOME/Library/Application Support/Sublime Text/Packages"
        ;;
      MINGW*|MSYS*|CYGWIN*)
        sublimePackagesDirectory="${APPDATA:-$HOME/AppData/Roaming}/Sublime Text/Packages"
        ;;
      *)
        sublimePackagesDirectory="$HOME/.config/sublime-text/Packages"
        ;;
    esac

    local packageControlFile="$sublimeInstalledDirectory/Package Control.sublime-package"
    if [[ ! -f "$packageControlFile" ]]; then
      echo "==> Bootstrapping Sublime Text Package Control"
      if command -v curl >/dev/null 2>&1; then
        curl -fsSL https://packagecontrol.io/Package%20Control.sublime-package -o "$packageControlFile" \
          || curl -fkSL https://packagecontrol.io/Package%20Control.sublime-package -o "$packageControlFile" \
          || rm -f "$packageControlFile"
      elif command -v wget >/dev/null 2>&1; then
        wget -qO "$packageControlFile" https://packagecontrol.io/Package%20Control.sublime-package \
          || rm -f "$packageControlFile"
      fi
    fi

    if command -v git >/dev/null 2>&1; then
      local githubThemeDirectory="$sublimePackagesDirectory/GitHub Theme"
      if [[ ! -d "$githubThemeDirectory" ]]; then
        echo "==> Installing Sublime Text GitHub Theme"
        mkdir -p "$sublimePackagesDirectory"
        git clone --depth=1 https://github.com/mauroreisvieira/github-sublime-theme.git "$githubThemeDirectory" >/dev/null 2>&1 \
          || true
        rm -rf "$githubThemeDirectory/.git" 2>/dev/null || true
      fi
    fi

    echo "==> Opening Sublime Text to restore Package Control packages"
    subl --background >/dev/null 2>&1 || true
  fi

  local zedExtensionsList="$repositoryDirectory/editor/zed/extensions.txt"
  if [[ -f "$zedExtensionsList" ]] && [[ -n "$(grep -Ev '^\s*(#|$)' "$zedExtensionsList" 2>/dev/null)" ]]; then
    local zedSettings=""
    case "$(uname -s)" in
      Darwin)
        zedSettings="$HOME/.config/zed/settings.json"
        ;;
      MINGW*|MSYS*|CYGWIN*)
        zedSettings="${APPDATA:-$HOME/AppData/Roaming}/Zed/settings.json"
        ;;
      *)
        zedSettings="${XDG_CONFIG_HOME:-$HOME/.config}/zed/settings.json"
        ;;
    esac

    mkdir -p "$(dirname "$zedSettings")"
    [[ -f "$zedSettings" ]] || printf '{}\n' > "$zedSettings"

    if command -v python3 >/dev/null 2>&1; then
      python3 - "$zedSettings" "$zedExtensionsList" <<'PYTHON'
import json
import sys
from pathlib import Path

settings_path = Path(sys.argv[1])
extensions_path = Path(sys.argv[2])

ids = []
for line in extensions_path.read_text(encoding="utf-8").splitlines():
    line = line.strip()
    if line and not line.startswith("#"):
        ids.append(line)

text = settings_path.read_text(encoding="utf-8") if settings_path.exists() else "{}"
if '"auto_install_extensions"' not in text:
    entries = ",\n".join(f'    {json.dumps(extension)}: true' for extension in ids)
    key = '\n  "auto_install_extensions": {\n' + entries + '\n  }'
    closing = text.rfind("}")
    if closing >= 0:
        prefix = text[:closing].rstrip()
        separator = "," if prefix.strip() not in ("", "{") else ""
        text = prefix + separator + key + "\n" + text[closing:]
        settings_path.write_text(text, encoding="utf-8")
PYTHON
      echo "==> Configured Zed auto-install extensions"
    fi
  fi
}

usage() {
  cat <<'USAGE'
Install packages and link tracked configs from this repository into $HOME.

  ./install.sh                install packages, then link configs
  ./install.sh --no-packages  link configs only
  ./install.sh --packages     same as default
USAGE
}

doPackages=1
case "${1:-}" in
  --packages) doPackages=1 ;;
  --no-packages|--links-only) doPackages=0 ;;
  -h|--help)
    usage
    exit 0
    ;;
  "")
    ;;
  *)
    echo "Unknown option: $1 (try --help)" >&2
    exit 1
    ;;
esac

if [[ "$doPackages" -eq 1 ]]; then
  echo "==> Installing packages first (use --no-packages to skip)"
  "$repositoryDirectory/packages.sh"
  echo
fi

migrateGitIdentity
createDefaultGitIdentity

for entry in "${manifest[@]}"; do
  linkConfig "$entry"
done

"$repositoryDirectory/tools/downloads-setup.sh"

syncEditorExtensions

if [[ "$doPackages" -eq 1 ]]; then
  "$repositoryDirectory/packages.sh" --sync-neovim
fi

echo
echo "==> Summary"
echo "  Configs: $linkedCount linked, $alreadyLinkedCount already linked, $skippedCount skipped"
if [[ "$doPackages" -eq 1 ]]; then
  echo "  Packages/defaults: installed/configured by packages.sh (summary above)"
else
  echo "  Packages/defaults: skipped (--no-packages)"
fi
echo "  Default apps: browser=Google Chrome, editor=nvim/VS Code, terminal=Ghostty"
echo
echo "Done. Restart your shell or run: source ~/.bashrc"
