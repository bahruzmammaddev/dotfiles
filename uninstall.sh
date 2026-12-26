#!/usr/bin/env bash
set -euo pipefail

repositoryDirectory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
backupRootDirectory="$HOME/.dotfiles_backup"

usage() {
  cat <<'USAGE'
Remove managed config links and restore backups.

  ./uninstall.sh             remove every managed link
  ./uninstall.sh <config>    remove one config by repo path or installed path
USAGE
}

case "${1:-}" in
  -h|--help)
    usage
    exit 0
    ;;
  -*)
    echo "Unknown option: $1 (try --help)" >&2
    exit 1
    ;;
esac

if [[ $# -gt 1 ]]; then
  usage >&2
  exit 1
fi

filter="${1:-}"

case "$(uname -s)" in
  Darwin)
    vscodeUserDirectory="$HOME/Library/Application Support/Code/User"
    sublimeDirectory="$HOME/Library/Application Support/Sublime Text"
    zedDirectory="$HOME/.config/zed"
    goConfigDirectory="$HOME/Library/Application Support/go"
    pipConfigDirectory="$HOME/Library/Application Support/pip"
    poetryConfigDirectory="$HOME/Library/Application Support/pypoetry"
    ruffConfigDirectory="$HOME/.config/ruff"
    ;;
  MINGW*|MSYS*|CYGWIN*)
    appDataDirectory="${APPDATA:-$HOME/AppData/Roaming}"
    if command -v cygpath >/dev/null 2>&1; then
      appDataDirectory="$(cygpath -u "$appDataDirectory")"
    fi
    vscodeUserDirectory="$appDataDirectory/Code/User"
    sublimeDirectory="$appDataDirectory/Sublime Text"
    zedDirectory="$appDataDirectory/Zed"
    goConfigDirectory="$appDataDirectory/go"
    pipConfigDirectory="$appDataDirectory/pip"
    poetryConfigDirectory="$appDataDirectory/pypoetry"
    ruffConfigDirectory="$appDataDirectory/ruff"
    ;;
  *)
    configHomeDirectory="${XDG_CONFIG_HOME:-$HOME/.config}"
    vscodeUserDirectory="$configHomeDirectory/Code/User"
    sublimeDirectory="$configHomeDirectory/sublime-text"
    zedDirectory="$configHomeDirectory/zed"
    goConfigDirectory="$configHomeDirectory/go"
    pipConfigDirectory="$configHomeDirectory/pip"
    poetryConfigDirectory="$configHomeDirectory/pypoetry"
    ruffConfigDirectory="$configHomeDirectory/ruff"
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
  "editor/zed/settings.json:__zed__/settings.json"
  "editor/zed/keymap.json:__zed__/keymap.json"
  "editor/zed/themes/omazed.json:__zed__/themes/omazed.json"
  "editor/editorconfig/editorconfig:.editorconfig"
  "shell/prettier/prettierrc.json:.prettierrc"
  "shell/prettier/prettierignore:.prettierignore"
  "lang/npm/npmrc:.npmrc"
  "lang/pip/pip.conf:__pip__/pip.conf"
  "lang/clang/clang-format:.clang-format"
  "lang/clang/clang-tidy:.clang-tidy"
  "lang/gradle/gradle.properties:.gradle/gradle.properties"
  "lang/maven/settings.xml:.m2/settings.xml"
  "lang/go/env:__go__/env"
  "lang/python/ruff.toml:__ruff__/ruff.toml"
  "lang/python/poetry-config.toml:__poetry__/config.toml"
  "docker/config.json:.docker/config.json"
  "db/mariadb/my.cnf:.my.cnf"
  "db/postgresql/psqlrc:.psqlrc"
  "terminal/tmux.conf:.config/tmux/tmux.conf"
  "terminal/ghostty.config:.config/ghostty/config"
  "git/lazygit/config.yml:.config/lazygit/config.yml"
  "shell/mise/config.toml:.config/mise/config.toml"
  "tools/downloads-sorter:.local/bin/downloads-sorter"
)

resolveTarget() {
  case "$1" in
    __vscode__/*)  printf '%s/%s\n' "$vscodeUserDirectory" "${1#__vscode__/}" ;;
    __sublime__/*) printf '%s/%s\n' "$sublimeDirectory" "${1#__sublime__/}" ;;
    __zed__/*)     printf '%s/%s\n' "$zedDirectory" "${1#__zed__/}" ;;
    __go__/*)      printf '%s/%s\n' "$goConfigDirectory" "${1#__go__/}" ;;
    __pip__/*)
      local pipConfigRelativePath="${1#__pip__/}"
      if isWindowsPlatform && [[ "$pipConfigRelativePath" == "pip.conf" ]]; then
        pipConfigRelativePath="pip.ini"
      fi
      printf '%s/%s\n' "$pipConfigDirectory" "$pipConfigRelativePath"
      ;;
    __poetry__/*)  printf '%s/%s\n' "$poetryConfigDirectory" "${1#__poetry__/}" ;;
    __ruff__/*)    printf '%s/%s\n' "$ruffConfigDirectory" "${1#__ruff__/}" ;;
    *)             printf '%s/%s\n' "$HOME" "$1" ;;
  esac
}

isWindowsPlatform() {
  case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*) return 0 ;;
    *) return 1 ;;
  esac
}

isManagedConfig() {
  local sourcePath="$1" targetPath="$2"
  if [[ -L "$targetPath" ]]; then
    local linkTarget
    linkTarget="$(readlink "$targetPath")"
    [[ "$linkTarget" == "$sourcePath" ]] && return 0
    if isWindowsPlatform && command -v cygpath >/dev/null 2>&1; then
      [[ "$(cygpath -u "$linkTarget" 2>/dev/null || printf '%s' "$linkTarget")" == "$sourcePath" ]] && return 0
    fi
    return 1
  fi
  if isWindowsPlatform && [[ -e "$targetPath" ]]; then
    if [[ -f "$sourcePath" && -f "$targetPath" ]] && cmp -s "$sourcePath" "$targetPath"; then
      return 0
    fi
    if [[ -d "$sourcePath" && -d "$targetPath" ]] && diff -rq "$sourcePath" "$targetPath" >/dev/null 2>&1; then
      return 0
    fi
  fi
  return 1
}

matchesFilter() {
  local sourceRelativePath="$1" targetPath="$2" relativePath="$3"
  [[ -z "$filter" ]] && return 0
  local normalizedFilter="${filter#"$HOME"/}"
  normalizedFilter="${normalizedFilter#./}"
  [[ "$normalizedFilter" == "$sourceRelativePath" ]] && return 0
  [[ "$normalizedFilter" == "$relativePath" ]] && return 0
  [[ "$filter" == "$targetPath" ]] && return 0
  return 1
}

restoreLatestBackup() {
  local relativePath="$1" targetPath="$2"
  [[ -d "$backupRootDirectory" ]] || return 0
  local backupDirectory
  while IFS= read -r backupDirectory; do
    if [[ -e "$backupDirectory/$relativePath" || -L "$backupDirectory/$relativePath" ]]; then
      mkdir -p "$(dirname "$targetPath")"
      mv "$backupDirectory/$relativePath" "$targetPath"
      printf 'RESTORED  %s (from %s)\n' "$relativePath" "${backupDirectory#"$HOME"/}"
      return 0
    fi
  done < <(find "$backupRootDirectory" -mindepth 1 -maxdepth 1 -type d | LC_ALL=C sort -r)
  return 0
}

matchedCount=0

for entry in "${manifest[@]}"; do
  sourceRelativePath="${entry%%:*}"
  sourcePath="$repositoryDirectory/$sourceRelativePath"
  targetPath="$(resolveTarget "${entry#*:}")"
  relativePath="${targetPath#"$HOME"/}"

  if ! matchesFilter "$sourceRelativePath" "$targetPath" "$relativePath"; then
    continue
  fi
  matchedCount=$((matchedCount + 1))

  if isManagedConfig "$sourcePath" "$targetPath"; then
    rm -rf "$targetPath"
    printf 'REMOVED   %s\n' "$relativePath"
    restoreLatestBackup "$relativePath" "$targetPath"
  else
    printf 'SKIP      %s (not a symlink into this repo)\n' "$relativePath"
  fi
done

if [[ -n "$filter" && "$matchedCount" -eq 0 ]]; then
  echo "No tracked config matches: $filter" >&2
  exit 1
fi

echo
echo "Finished. Open a new shell to pick up the restored files."
