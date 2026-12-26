#!/usr/bin/env bash
set -euo pipefail

repositoryDirectory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export PATH="$HOME/.local/bin:$HOME/.local/share/mise/shims:$HOME/go/bin:$PATH"

usage() {
  cat <<'USAGE'
Install packages, apply system updates, and configure services on macOS, Arch/Omarchy,
Ubuntu, Debian, Mint, Fedora and other Fedora/RHEL-based distributions.

  ./packages.sh                upgrade packages, install packages and configure services
  ./packages.sh --dry-run      show what would be done without making changes
  ./packages.sh --no-upgrade   skip the package upgrade before installing
  ./packages.sh --upgrade      upgrade installed packages only
  ./packages.sh --upgrade-os   upgrade the OS/distribution release where supported
  ./packages.sh --upgrade-all  upgrade installed packages and the OS/distribution
  ./packages.sh --dump         refresh packages/Brewfile on macOS or packages/linux.txt on Arch
  ./packages.sh --defaults     apply default application handlers only
  ./packages.sh --sync-neovim  sync Neovim LazyVim plugins only
  ./packages.sh --help

Windows: use packages/windows/winget.json (winget import) or the PowerShell bootstrap in README.
USAGE
}

mode="install"
dryRun=0
skipUpgrade=0
packageIndexFile=""
packageIndexReady=0
for argument in "$@"; do
  case "$argument" in
    --dump|--update)            mode="dump" ;;
    --dry-run)                  dryRun=1 ;;
    --no-upgrade|--skip-upgrade) skipUpgrade=1 ;;
    --upgrade)                  mode="upgrade" ;;
    --upgrade-os|--distro-upgrade) mode="upgrade-os" ;;
    --upgrade-all)              mode="upgrade-all" ;;
    --defaults)                 mode="defaults" ;;
    --sync-neovim)              mode="sync" ;;
    -h|--help)
      usage
      exit 0
      ;;
    "")
      ;;
    *)
      echo "Unknown option: $argument (try --help)" >&2
      exit 1
      ;;
  esac
done

coreTools=(
  "git|git|git|git"
  "gh|github-cli|gh|gh"
  "neovim|neovim|neovim|neovim"
  "xdg-utils|xdg-utils|xdg-utils|xdg-utils"
  "tmux|tmux|tmux|tmux"
  "starship|starship||starship"
  "zoxide|zoxide|zoxide|zoxide"
  "fzf|fzf|fzf|fzf"
  "ripgrep|ripgrep|ripgrep|ripgrep"
  "fd|fd|fd-find|fd-find"
  "bat|bat|bat|bat"
  "eza|eza|eza|eza"
  "jq|jq|jq|jq"
  "lazygit|lazygit|lazygit|lazygit"
  "mise|mise-bin||"
  "node|nodejs|nodejs|nodejs"
  "npm|npm|nodejs-npm|npm"
  "typescript|typescript|typescript|node-typescript"
  "vim|vim|vim-enhanced|vim"
  "python|python|python3|python3"
  "pip|python-pip|python3-pip|python3-pip"
  "pipx|python-pipx|pipx|pipx"
  "uv|uv|uv|"
  "bun|bun||"
  "go|go|golang|golang-go"
  "rustup|rustup|rustup|rustup"
  "tree-sitter|tree-sitter-cli|tree-sitter-cli|tree-sitter-cli"
  "zsh|zsh|zsh|zsh"
  "wget|wget|wget2-wget,wget1-wget|wget"
  "prettier|prettier||"
  "cmake|cmake|cmake|cmake"
  "make|make|make|make"
  "automake|automake|automake|automake"
  "gcc|gcc|gcc|gcc"
  "g++|gcc|gcc-c++|g++"
  "clang|clang|clang|clang"
  "clang-format|clang|clang-tools-extra|clang-format"
  "clang-tidy|clang|clang-tools-extra|clang-tidy"
  "bison|bison|bison|bison"
  "boost|boost|boost-devel|libboost-all-dev"
  "bazelisk|bazelisk||"
  "gdbm|gdbm|gdbm-devel|libgdbm-dev"
  "libffi|libffi|libffi-devel|libffi-dev"
  "libyaml|libyaml|libyaml-devel|libyaml-dev"
  "xz|xz|xz|xz-utils"
  "openssl|openssl|openssl-devel|libssl-dev"
  "ruby|ruby|ruby|ruby"
  "chruby|chruby||"
  "ruby-install|ruby-install||"
  "unbound|unbound|unbound|unbound"
  "gnutls|gnutls|gnutls-devel|libgnutls28-dev"
  "gnupg|gnupg|gnupg2|gnupg"
  "mariadb|mariadb|mariadb-server|mariadb-server"
  "postgresql|postgresql|postgresql-server|postgresql"
  "docker|docker|moby-engine|docker.io"
  "docker-compose|docker-compose|docker-compose|docker-compose-v2,docker-compose"
  "docker-buildx|docker-buildx|docker-buildx|docker-buildx"
  "jdk|jdk-openjdk|java-latest-openjdk-devel,java-21-openjdk-devel|openjdk-21-jdk,openjdk-17-jdk"
  "maven|maven|maven|maven"
  "gradle|gradle||gradle"
  "kotlin|kotlin||kotlin"
  "gopls|gopls|gopls|gopls"
  "delve|delve|delve|delve"
  "golangci-lint|golangci-lint|golangci-lint|golangci-lint"
  "gofumpt|gofumpt|gofumpt|gofumpt"
  "staticcheck|staticcheck|staticcheck|staticcheck"
  "govulncheck|govulncheck|govulncheck|govulncheck"
  "pnpm|pnpm|pnpm|pnpm"
  "yarn|yarn|yarnpkg|yarnpkg"
  "eslint|eslint||eslint"
  "eslint_d|eslint_d||"
  "ruff|ruff|ruff|"
  "mypy|mypy|python3-mypy|python3-mypy"
  "black|python-black|black|black"
  "pytest|python-pytest|python3-pytest|python3-pytest"
  "poetry|python-poetry|poetry|python3-poetry,poetry"
  "pyright|pyright||"
)

hasAnyCommand() {
  local commandName
  for commandName in $1; do
    if command -v "$commandName" >/dev/null 2>&1; then
      return 0
    fi
  done
  return 1
}

loadOSRelease() {
  distributionId="unknown"
  distributionLike=""
  distributionVersion=""
  distributionCodename=""
  distributionName="$(uname -s)"
  local osReleaseFile="${DOTFILES_OS_RELEASE:-/etc/os-release}"
  if [[ -r "$osReleaseFile" ]]; then
    local key value
    while IFS='=' read -r key value || [[ -n "$key" ]]; do
      value="${value%\"}"
      value="${value#\"}"
      value="${value%\'}"
      value="${value#\'}"
      case "$key" in
        ID)             distributionId="$value" ;;
        ID_LIKE)        distributionLike="$value" ;;
        VERSION_ID)     distributionVersion="$value" ;;
        VERSION_CODENAME) distributionCodename="$value" ;;
        PRETTY_NAME)    distributionName="$value" ;;
      esac
    done < "$osReleaseFile"
  fi
}

isUbuntuDistribution() {
  case " $distributionId $distributionLike " in
    *" ubuntu "*|*" linuxmint "*|*" pop "*|*" elementary "*|*" zorin "*|*" neon "*) return 0 ;;
  esac
  return 1
}

isDebianDistribution() {
  case " $distributionId $distributionLike " in
    *" debian "*) return 0 ;;
  esac
  return 1
}

isFedoraDistribution() {
  case " $distributionId " in
    *" fedora "*) return 0 ;;
    *" rhel "*|*" centos "*|*" rocky "*|*" almalinux "*|*" ol "*|*" amzn "*) return 1 ;;
  esac
  case " $distributionLike " in
    *" rhel "*|*" centos "*|*" rocky "*|*" almalinux "*|*" amzn "*) return 1 ;;
    *" fedora "*) return 0 ;;
  esac
  return 1
}

currentPackageManager() {
  if command -v pacman >/dev/null 2>&1; then
    echo "pacman"
  elif command -v dnf >/dev/null 2>&1 || command -v dnf5 >/dev/null 2>&1; then
    echo "dnf"
  elif command -v apt-get >/dev/null 2>&1; then
    echo "apt"
  else
    echo "unknown"
  fi
}

upgradeSystemPackages() {
  local packageManager="$1" sudoCommand=""
  if [[ $EUID -ne 0 ]]; then sudoCommand="sudo"; fi
  case "$packageManager" in
    pacman)
      if [[ "$dryRun" -eq 1 ]]; then
        echo "==> pacman: would upgrade installed packages (pacman -Syu)"
        return 0
      fi
      echo "==> pacman: upgrading installed packages"
      $sudoCommand pacman -Syu --noconfirm
      ;;
    apt)
      if [[ "$dryRun" -eq 1 ]]; then
        echo "==> apt: would upgrade installed packages (apt-get update && apt-get upgrade)"
        return 0
      fi
      echo "==> apt: upgrading installed packages"
      $sudoCommand env DEBIAN_FRONTEND=noninteractive UCF_FORCE_CONFFOLD=1 apt-get update
      $sudoCommand env DEBIAN_FRONTEND=noninteractive UCF_FORCE_CONFFOLD=1 apt-get upgrade -y \
        -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold
      ;;
    dnf)
      if [[ "$dryRun" -eq 1 ]]; then
        echo "==> $dnfCommand: would upgrade installed packages ($dnfCommand upgrade)"
        return 0
      fi
      echo "==> $dnfCommand: upgrading installed packages"
      $sudoCommand $dnfCommand -q makecache
      $sudoCommand $dnfCommand upgrade -y
      ;;
    brew)
      if [[ "$dryRun" -eq 1 ]]; then
        echo "==> brew: would upgrade installed packages (brew update && brew upgrade)"
        return 0
      fi
      echo "==> brew: upgrading installed packages"
      brew update
      brew upgrade
      ;;
  esac
}

upgradeDebianRelease() {
  local sudoCommand="$1"
  local currentCodename="$distributionCodename"
  if [[ -z "$currentCodename" && -r /etc/os-release ]]; then
    currentCodename="$(. /etc/os-release 2>/dev/null; printf '%s' "${VERSION_CODENAME:-}")"
  fi
  local nextCodename=""
  if [[ ! -r /usr/share/distro-info/debian.csv ]]; then
    $sudoCommand env DEBIAN_FRONTEND=noninteractive apt-get update
    $sudoCommand env DEBIAN_FRONTEND=noninteractive apt-get install -y distro-info
  fi
  if [[ -n "$currentCodename" && -r /usr/share/distro-info/debian.csv ]]; then
    nextCodename="$(awk -F, -v c="$currentCodename" -v today="$(date +%F)" \
      'found && $1 ~ /^[0-9]+$/ && $5 != "" && $5 <= today { print $3; exit } $3 == c { found=1 }' \
      /usr/share/distro-info/debian.csv 2>/dev/null || true)"
  fi
  if [[ -n "$nextCodename" && "$nextCodename" != "$currentCodename" ]]; then
    echo "==> Debian: upgrading release $currentCodename -> $nextCodename"
    local backupDirectory
    backupDirectory="/var/backups/dotfiles-apt-sources-$(date +%Y%m%d-%H%M%S)"
    $sudoCommand mkdir -p "$backupDirectory"
    local sourceFile
    for sourceFile in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
      [[ -f "$sourceFile" ]] || continue
      if grep -q "$currentCodename" "$sourceFile" 2>/dev/null; then
        $sudoCommand cp -a "$sourceFile" "$backupDirectory/$(basename "$sourceFile")"
        $sudoCommand sed -i "s/$currentCodename/$nextCodename/g" "$sourceFile"
      fi
    done
  else
    echo "==> Debian: no newer stable release available; running full-upgrade on $distributionName"
  fi
  $sudoCommand env DEBIAN_FRONTEND=noninteractive UCF_FORCE_CONFFOLD=1 apt-get update
  $sudoCommand env DEBIAN_FRONTEND=noninteractive UCF_FORCE_CONFFOLD=1 apt-get full-upgrade -y \
    -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold
  $sudoCommand env DEBIAN_FRONTEND=noninteractive UCF_FORCE_CONFFOLD=1 apt-get autoremove -y
}

upgradeOperatingSystem() {
  local packageManager="$1" sudoCommand=""
  if [[ $EUID -ne 0 ]]; then sudoCommand="sudo"; fi
  case "$packageManager" in
    pacman)
      if [[ "$dryRun" -eq 1 ]]; then
        echo "==> pacman: Arch is rolling; would upgrade OS with pacman -Syu"
        return 0
      fi
      echo "==> pacman: Arch is rolling; upgrading OS packages"
      $sudoCommand pacman -Syu --noconfirm
      ;;
    apt)
      if isUbuntuDistribution; then
        if [[ "$dryRun" -eq 1 ]]; then
          echo "==> apt: would upgrade Ubuntu release with do-release-upgrade"
          return 0
        fi
        echo "==> apt: upgrading Ubuntu release with do-release-upgrade"
        if ! command -v do-release-upgrade >/dev/null 2>&1; then
          $sudoCommand env DEBIAN_FRONTEND=noninteractive apt-get update
          $sudoCommand env DEBIAN_FRONTEND=noninteractive apt-get install -y update-manager-core
        fi
        if ! command -v do-release-upgrade >/dev/null 2>&1; then
          echo "  do-release-upgrade is unavailable; install update-manager-core and retry" >&2
          return 0
        fi
        if ! $sudoCommand env DEBIAN_FRONTEND=noninteractive RELEASE_UPGRADER_NO_SCREEN=1 \
          do-release-upgrade -f DistUpgradeViewNonInteractive; then
          echo "  do-release-upgrade did not complete; finish with: sudo do-release-upgrade"
        fi
      elif isDebianDistribution; then
        if [[ "$dryRun" -eq 1 ]]; then
          echo "==> apt: would upgrade Debian release and run apt-get full-upgrade"
          return 0
        fi
        upgradeDebianRelease "$sudoCommand"
      else
        if [[ "$dryRun" -eq 1 ]]; then
          echo "==> apt: would run full-upgrade for $distributionName"
          return 0
        fi
        echo "==> apt: running full-upgrade for $distributionName"
        $sudoCommand env DEBIAN_FRONTEND=noninteractive UCF_FORCE_CONFFOLD=1 apt-get update
        $sudoCommand env DEBIAN_FRONTEND=noninteractive UCF_FORCE_CONFFOLD=1 apt-get full-upgrade -y
      fi
      ;;
    dnf)
      if isFedoraDistribution; then
        local releaseVersion="${distributionVersion%%.*}"
        if [[ ! "$releaseVersion" =~ ^[0-9]+$ ]]; then
          echo "  Fedora release version not found; run: sudo $dnfCommand upgrade --refresh" >&2
          return 0
        fi
        local nextVersion=$((releaseVersion + 1))
        if [[ "$dryRun" -eq 1 ]]; then
          echo "==> $dnfCommand: would download Fedora $nextVersion with dnf system-upgrade"
          return 0
        fi
        echo "==> $dnfCommand: downloading Fedora $nextVersion system upgrade"
        if $sudoCommand $dnfCommand system-upgrade download --releasever="$nextVersion" --assumeyes; then
          echo "==> Fedora $nextVersion packages downloaded. Apply with: sudo $dnfCommand system-upgrade reboot"
        else
          echo "  Fedora system-upgrade download failed; check the dnf system-upgrade plugin and repositories" >&2
        fi
      else
        if [[ "$dryRun" -eq 1 ]]; then
          echo "==> $dnfCommand: would refresh and distro-sync $distributionName"
          return 0
        fi
        echo "==> $dnfCommand: refreshing and distro-syncing $distributionName"
        $sudoCommand $dnfCommand -q makecache
        $sudoCommand $dnfCommand upgrade -y
        $sudoCommand $dnfCommand distro-sync -y
        echo "  Major RHEL-derived upgrades require leapp or the distribution's documented procedure."
      fi
      ;;
    brew)
      if [[ "$dryRun" -eq 1 ]]; then
        echo "==> softwareupdate: would install macOS system updates"
        return 0
      fi
      echo "==> softwareupdate: installing macOS system updates"
      $sudoCommand softwareupdate --install --all --agree-to-license \
        || echo "  softwareupdate did not complete; finish in System Settings"
      ;;
  esac
}

installMacOSPackages() {
  local brewfile="$repositoryDirectory/packages/Brewfile"
  if ! command -v brew >/dev/null 2>&1; then
    if [[ "$dryRun" -eq 1 ]]; then
      echo "==> macOS: Homebrew missing; would install Homebrew then packages"
      return 0
    fi
    echo "==> macOS: Homebrew not found, installing it first"
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    if [[ -x /opt/homebrew/bin/brew ]]; then
      eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [[ -x /usr/local/bin/brew ]]; then
      eval "$(/usr/local/bin/brew shellenv)"
    fi
    if ! command -v brew >/dev/null 2>&1; then
      echo "Homebrew install failed. See https://brew.sh" >&2
      exit 1
    fi
  fi
  # Third-party Homebrew taps must be trusted before loading on newer versions.
  if [[ "$dryRun" -ne 1 ]]; then
    local tapName
    while IFS= read -r tapName; do
      [[ -n "$tapName" ]] || continue
      brew tap "$tapName" >/dev/null 2>&1 || true
      if brew trust --help >/dev/null 2>&1; then
        brew trust "$tapName" >/dev/null 2>&1 || true
      fi
    done < <(sed -n 's/^tap "\([^"]*\)".*/\1/p' "$brewfile")
  fi
  if [[ "$mode" == "dump" ]]; then
    brew bundle dump --file="$brewfile" --force
  elif [[ "$dryRun" -eq 1 ]]; then
    echo "==> macOS: brew bundle would install:"
    brew bundle list --file="$brewfile" --brews | sed 's/^/  brew /'
    brew bundle list --file="$brewfile" --casks | sed 's/^/  cask /'
  else
    echo "==> macOS: brew bundle"
    brew bundle --file="$brewfile"
  fi
}

archDumpExtras=(
  automake
  bison
  gcc
  gdbm
  gnupg
  gnutls
  libffi
  make
  nodejs
  npm
  openssl
  python
  python-pip
  typescript
  vim
  xdg-utils
  xz
)

archDump() {
  local foreignPackagesFile
  foreignPackagesFile="$(mktemp)"
  trap "rm -f '$foreignPackagesFile'" EXIT
  pacman -Qqm | LC_ALL=C sort > "$foreignPackagesFile"
  {
    echo "@pacman"
    {
      LC_ALL=C comm -23 <(pacman -Qqe | LC_ALL=C sort) "$foreignPackagesFile"
      printf '%s\n' "${archDumpExtras[@]}"
    } | LC_ALL=C sort -u
    echo "@aur"
    cat "$foreignPackagesFile"
  } > "$repositoryDirectory/packages/linux.txt"
  echo "Wrote packages/linux.txt ($(grep -vc '^@\|^$' "$repositoryDirectory/packages/linux.txt") packages)"
}

archInstall() {
  local packageList="$repositoryDirectory/packages/linux.txt"
  if [[ ! -f "$packageList" ]]; then
    echo "Missing $packageList" >&2
    exit 1
  fi

  local section="" line aurHelper="" sudoCommand=""
  local repositoryPackages=() aurPackages=()
  while IFS= read -r line; do
    case "$line" in
      "@pacman") section="pacman"; continue ;;
      "@aur")    section="aur"; continue ;;
      "#"*|"")    continue ;;
    esac
    if [[ "$section" == "pacman" ]]; then repositoryPackages+=("$line"); fi
    if [[ "$section" == "aur" ]]; then aurPackages+=("$line"); fi
  done < "$packageList"

  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> pacman: would install ${#repositoryPackages[@]} official packages"
    echo "==> AUR: would install ${#aurPackages[@]} packages"
    return 0
  fi

  if [[ $EUID -ne 0 ]]; then sudoCommand="sudo"; fi

  if [[ ${#repositoryPackages[@]} -gt 0 ]]; then
    local pacmanSyncFlag="-S"
    if [[ "$skipUpgrade" -eq 1 ]]; then pacmanSyncFlag="-Sy"; fi
    echo "==> pacman: installing ${#repositoryPackages[@]} official packages"
    printf '%s\n' "${repositoryPackages[@]}" | $sudoCommand pacman "$pacmanSyncFlag" --needed --noconfirm -
  fi

  if [[ ${#aurPackages[@]} -gt 0 ]]; then
    for candidate in yay paru; do
      if command -v "$candidate" >/dev/null 2>&1; then aurHelper="$candidate"; break; fi
    done
    if [[ -z "$aurHelper" ]]; then ensureAurHelper; fi
    for candidate in yay paru; do
      if command -v "$candidate" >/dev/null 2>&1; then aurHelper="$candidate"; break; fi
    done
    if [[ -n "$aurHelper" ]]; then
      echo "==> $aurHelper (AUR): installing ${#aurPackages[@]} packages"
      printf '%s\n' "${aurPackages[@]}" | "$aurHelper" -S --needed --noconfirm -
    else
      echo "==> AUR packages skipped (no yay/paru). Install manually: ${aurPackages[*]}"
    fi
  fi
}

ensureAurHelper() {
  if command -v yay >/dev/null 2>&1 || command -v paru >/dev/null 2>&1; then return 0; fi
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> AUR: would install yay-bin helper"
    return 0
  fi
  if ! command -v git >/dev/null 2>&1 || ! command -v makepkg >/dev/null 2>&1; then
    echo "  AUR helper install skipped (git or makepkg missing)"
    return 0
  fi
  local temporaryDirectory
  temporaryDirectory="$(mktemp -d)"
  echo "==> installing yay-bin AUR helper"
  if git clone --depth=1 https://aur.archlinux.org/yay-bin.git "$temporaryDirectory/yay-bin" >/dev/null 2>&1 \
    && (cd "$temporaryDirectory/yay-bin" && makepkg -si --noconfirm >/dev/null 2>&1); then
    echo "==> yay installed"
  else
    echo "  yay-bin install failed; AUR packages will be skipped"
  fi
  rm -rf "$temporaryDirectory"
}

packageAvailable() {
  local packageManager="$1" packageName="$2"
  if [[ "$packageIndexReady" -eq 1 && -n "$packageIndexFile" ]]; then
    grep -qxF -- "$packageName" "$packageIndexFile"
    return
  fi
  case "$packageManager" in
    apt)
      if dpkg-query -W -f='${Status}' "$packageName" 2>/dev/null | grep -q "install ok installed"; then
        return 0
      fi
      apt-cache show "$packageName" >/dev/null 2>&1
      ;;
    dnf)
      if rpm -q "$packageName" >/dev/null 2>&1; then
        return 0
      fi
      $dnfCommand --cacheonly list --available "$packageName" >/dev/null 2>&1
      ;;
  esac
}

packageMetadataCached() {
  local packageManager="$1"
  case "$packageManager" in
    apt)
      compgen -G "/var/lib/apt/lists/*Packages*" >/dev/null 2>&1
      ;;
    dnf)
      compgen -G "/var/cache/libdnf5/*/repodata/repomd.xml" >/dev/null 2>&1 \
        || compgen -G "/var/cache/dnf/*/repodata/repomd.xml" >/dev/null 2>&1
      ;;
    *)
      return 1
      ;;
  esac
}

preparePackageIndex() {
  local packageManager="$1"
  packageIndexFile=""
  packageIndexReady=0
  if [[ "$dryRun" -eq 1 ]] && ! packageMetadataCached "$packageManager"; then
    return 0
  fi
  packageIndexFile="$(mktemp)"
  trap 'rm -f "$packageIndexFile"' EXIT
  case "$packageManager" in
    apt)
      {
        dpkg-query -W -f='${Package}\n' 2>/dev/null || true
        apt-cache pkgnames 2>/dev/null || true
      } | LC_ALL=C sort -u > "$packageIndexFile"
      ;;
    dnf)
      {
        rpm -qa --qf '%{NAME}\n' 2>/dev/null || true
        if ! $dnfCommand --cacheonly -q repoquery --available --queryformat '%{name}\n' 2>/dev/null; then
          $dnfCommand --cacheonly -q list --available 2>/dev/null \
            | awk 'NR > 1 && NF { sub(/\..*/, "", $1); print $1 }' || true
        fi
      } | LC_ALL=C sort -u > "$packageIndexFile"
      ;;
  esac
  if [[ -s "$packageIndexFile" ]]; then
    packageIndexReady=1
  else
    rm -f "$packageIndexFile"
    packageIndexFile=""
  fi
}

resolvePackageForManager() {
  local packageManager="$1" candidateList="$2" candidate
  local -a candidates=()
  IFS=',' read -r -a candidates <<< "$candidateList"
  for candidate in "${candidates[@]}"; do
    [[ -n "$candidate" ]] || continue
    if [[ "$dryRun" -eq 1 && "$packageIndexReady" -eq 0 ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
    if packageAvailable "$packageManager" "$candidate"; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

refreshPackageMetadata() {
  local packageManager="$1" sudoCommand=""
  if [[ "$dryRun" -eq 1 ]]; then return 0; fi
  if [[ $EUID -ne 0 ]]; then sudoCommand="sudo"; fi
  case "$packageManager" in
    apt)
      $sudoCommand env DEBIAN_FRONTEND=noninteractive apt-get update
      ;;
    dnf)
      if [[ -n "${dnfCommand:-}" ]]; then
        $sudoCommand $dnfCommand -q makecache
      fi
      ;;
  esac
}

addPackageCandidate() {
  local packageName="$1" existing
  [[ -n "$packageName" ]] || return 0
  for existing in "${packagesToInstall[@]}"; do
    [[ "$existing" == "$packageName" ]] && return 0
  done
  packagesToInstall+=("$packageName")
}

installMappedPackages() {
  local packageManager="$1" sudoCommand=""
  if [[ $EUID -ne 0 ]]; then sudoCommand="sudo"; fi
  local toolEntry fedoraPackage debianPackage packageSpec packageName manifestFile manifestLine
  local packagesToInstall=()
  refreshPackageMetadata "$packageManager"
  preparePackageIndex "$packageManager"
  for toolEntry in "${coreTools[@]}"; do
    IFS='|' read -r _ _ fedoraPackage debianPackage <<< "$toolEntry"
    if [[ "$packageManager" == "dnf" ]]; then packageSpec="$fedoraPackage"; else packageSpec="$debianPackage"; fi
    [[ -n "$packageSpec" ]] || continue
    if packageName="$(resolvePackageForManager "$packageManager" "$packageSpec")"; then
      addPackageCandidate "$packageName"
    fi
  done
  if [[ "$packageManager" == "apt" ]]; then
    manifestFile="$repositoryDirectory/packages/debian.txt"
  else
    manifestFile="$repositoryDirectory/packages/fedora.txt"
  fi
  if [[ -f "$manifestFile" ]]; then
    while IFS= read -r manifestLine || [[ -n "$manifestLine" ]]; do
      manifestLine="${manifestLine%%#*}"
      manifestLine="$(printf '%s' "$manifestLine" | xargs)"
      [[ -n "$manifestLine" ]] || continue
      if packageName="$(resolvePackageForManager "$packageManager" "$manifestLine")"; then
        addPackageCandidate "$packageName"
      fi
    done < "$manifestFile"
  fi
  if [[ ${#packagesToInstall[@]} -eq 0 ]]; then
    echo "No packages to install."
    return 0
  fi
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> $packageManager: would install ${#packagesToInstall[@]} packages: ${packagesToInstall[*]}"
    return 0
  fi
  if [[ "$packageManager" == "dnf" ]]; then
    echo "==> $dnfCommand: installing ${#packagesToInstall[@]} packages"
    $sudoCommand $dnfCommand install -y --skip-broken "${packagesToInstall[@]}"
  else
    echo "==> apt: installing ${#packagesToInstall[@]} packages"
    $sudoCommand env DEBIAN_FRONTEND=noninteractive UCF_FORCE_CONFFOLD=1 apt-get install -y \
      -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "${packagesToInstall[@]}"
  fi
}

installBazeliskBinary() {
  if hasAnyCommand "bazelisk bazel"; then return 0; fi
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> bazelisk: would download latest Linux binary"
    return 0
  fi
  local binaryAsset temporaryFile sudoCommand=""
  case "$(uname -m)" in
    x86_64|amd64)  binaryAsset="bazelisk-linux-amd64" ;;
    aarch64|arm64) binaryAsset="bazelisk-linux-arm64" ;;
    *) echo "  bazelisk: unsupported architecture $(uname -m), skipping"; return 0 ;;
  esac
  temporaryFile="$(mktemp)"
  trap 'rm -f "$temporaryFile"' RETURN
  if command -v curl >/dev/null 2>&1; then
    if ! curl -fsSL "https://github.com/bazelbuild/bazelisk/releases/latest/download/$binaryAsset" -o "$temporaryFile"; then
      echo "  bazelisk: download failed, skipping"; return 0
    fi
  elif command -v wget >/dev/null 2>&1; then
    if ! wget -qO "$temporaryFile" "https://github.com/bazelbuild/bazelisk/releases/latest/download/$binaryAsset"; then
      echo "  bazelisk: download failed, skipping"; return 0
    fi
  else
    echo "  bazelisk: curl and wget not found, skipping"; return 0
  fi
  chmod +x "$temporaryFile"
  if [[ $EUID -ne 0 ]]; then sudoCommand="sudo"; fi
  if $sudoCommand install -m 755 "$temporaryFile" /usr/local/bin/bazelisk 2>/dev/null; then
    echo "==> bazelisk installed to /usr/local/bin"
  else
    echo "  bazelisk: install to /usr/local/bin failed, skipping"
  fi
}

installNpmTool() {
  local commandSpec="$1" packageName="${2:-$1}" displayName
  hasAnyCommand "$commandSpec" && return 0
  displayName="${commandSpec%% *}"
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> $displayName: would install via npm"
    return 0
  fi
  if ! command -v npm >/dev/null 2>&1; then
    echo "  $displayName: npm not available, skipping fallback"
    return 0
  fi
  echo "==> installing $displayName via npm"
  if npm install -g --prefix "$HOME/.local" "$packageName" >/dev/null 2>&1; then
    echo "==> $displayName installed"
  else
    echo "  $displayName: npm install failed, skipping"
  fi
}

installPipxTool() {
  local commandSpec="$1" packageName="${2:-$1}" displayName
  hasAnyCommand "$commandSpec" && return 0
  displayName="${commandSpec%% *}"
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> $displayName: would install via pipx"
    return 0
  fi
  if ! command -v pipx >/dev/null 2>&1; then
    echo "  $displayName: pipx not available, skipping fallback"
    return 0
  fi
  echo "==> installing $displayName via pipx"
  if PIPX_BIN_DIR="$HOME/.local/bin" pipx install "$packageName" >/dev/null 2>&1; then
    echo "==> $displayName installed"
  else
    echo "  $displayName: pipx install failed, skipping"
  fi
}

installGoTool() {
  local commandSpec="$1" packagePath="$2" displayName
  hasAnyCommand "$commandSpec" && return 0
  displayName="${commandSpec%% *}"
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> $displayName: would install via go install"
    return 0
  fi
  if ! command -v go >/dev/null 2>&1; then
    echo "  $displayName: go not available, skipping fallback"
    return 0
  fi
  echo "==> installing $displayName via go install"
  mkdir -p "$HOME/.local/bin"
  if GOBIN="$HOME/.local/bin" GOTOOLCHAIN="${GOTOOLCHAIN:-auto}" go install "$packagePath@latest" >/dev/null 2>&1; then
    echo "==> $displayName installed"
  else
    echo "  $displayName: go install failed, skipping"
  fi
}

installGolangciLint() {
  hasAnyCommand "golangci-lint" && return 0
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> golangci-lint: would install official binary"
    return 0
  fi
  if ! command -v curl >/dev/null 2>&1; then
    echo "  golangci-lint: curl not available, skipping fallback"
    return 0
  fi
  echo "==> installing golangci-lint via official installer"
  mkdir -p "$HOME/.local/bin"
  if curl -fsSL https://raw.githubusercontent.com/golangci/golangci-lint/master/install.sh \
    | sh -s -- -b "$HOME/.local/bin" >/dev/null 2>&1; then
    echo "==> golangci-lint installed"
  else
    echo "  golangci-lint: official installer failed, skipping"
  fi
}

githubLatestReleaseTag() {
  local repository="$1" effectiveUrl=""
  effectiveUrl="$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$repository/releases/latest" 2>/dev/null || true)"
  effectiveUrl="${effectiveUrl##*/}"
  case "$effectiveUrl" in
    v[0-9]*) printf '%s\n' "$effectiveUrl" ;;
  esac
}

installLazygitBinary() {
  hasAnyCommand "lazygit" && return 0
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> lazygit: would install official binary"
    return 0
  fi
  if ! command -v curl >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
    echo "  lazygit: curl and python3 required, skipping fallback"
    return 0
  fi
  local arch metadata downloadUrl temporaryDirectory
  case "$(uname -m)" in
    x86_64|amd64)  arch="x86_64" ;;
    aarch64|arm64) arch="arm64" ;;
    armv7l|armhf|armv6l) arch="armv6" ;;
    i386|i686)     arch="32-bit" ;;
    *) echo "  lazygit: unsupported architecture $(uname -m), skipping"; return 0 ;;
  esac
  echo "==> installing lazygit"
  local releaseTag
  releaseTag="$(githubLatestReleaseTag "jesseduffield/lazygit")"
  if [[ -n "$releaseTag" ]]; then
    downloadUrl="https://github.com/jesseduffield/lazygit/releases/download/$releaseTag/lazygit_${releaseTag#v}_linux_${arch}.tar.gz"
  fi
  if [[ -z "$downloadUrl" ]]; then
    metadata="$(curl -fsSL --retry 2 --retry-delay 1 https://api.github.com/repos/jesseduffield/lazygit/releases/latest 2>/dev/null || true)"
    downloadUrl="$(printf '%s' "$metadata" | LAZYGIT_ARCH="$arch" python3 -c 'import json,os,sys
d=json.load(sys.stdin)
arch=os.environ["LAZYGIT_ARCH"]
print(next((a["browser_download_url"] for a in d.get("assets",[]) if a["name"].startswith("lazygit_") and "_linux_" in a["name"].lower() and a["name"].endswith("_" + arch + ".tar.gz")), ""))' 2>/dev/null || true)"
  fi
  if [[ -z "$downloadUrl" ]]; then
    echo "  lazygit: release lookup failed, skipping"
    return 0
  fi
  temporaryDirectory="$(mktemp -d)"
  if curl -fsSL "$downloadUrl" -o "$temporaryDirectory/lazygit.tar.gz"; then
    rm -rf "$HOME/.local/share/lazygit"
    mkdir -p "$HOME/.local/share/lazygit" "$HOME/.local/bin"
    if tar -xzf "$temporaryDirectory/lazygit.tar.gz" -C "$HOME/.local/share/lazygit" lazygit; then
      ln -sf "$HOME/.local/share/lazygit/lazygit" "$HOME/.local/bin/lazygit"
      echo "==> lazygit installed"
    else
      echo "  lazygit: extraction failed, skipping"
    fi
  else
    echo "  lazygit: download failed, skipping"
  fi
  rm -rf "$temporaryDirectory"
}

installPrettierWithNpm() {
  installNpmTool "prettier" "prettier"
}

installStarship() {
  hasAnyCommand "starship" && return 0
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> starship: would install via official installer"
    return 0
  fi
  if ! command -v curl >/dev/null 2>&1; then
    echo "  starship: curl not available, skipping fallback"
    return 0
  fi
  echo "==> installing starship"
  mkdir -p "$HOME/.local/bin"
  if curl -fsSL https://starship.rs/install.sh | sh -s -- -y --bin-dir "$HOME/.local/bin" >/dev/null 2>&1; then
    echo "==> starship installed"
  else
    echo "  starship: official installer failed, skipping"
  fi
}

installBun() {
  hasAnyCommand "bun" && return 0
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> bun: would install via official installer"
    return 0
  fi
  echo "==> installing bun"
  mkdir -p "$HOME/.local/bin"
  if command -v curl >/dev/null 2>&1; then
    if curl -fsSL https://bun.sh/install | BUN_INSTALL="$HOME/.local" bash >/dev/null 2>&1; then
      echo "==> bun installed"
    else
      echo "  bun: official installer failed, skipping"
    fi
  elif command -v wget >/dev/null 2>&1; then
    if wget -qO- https://bun.sh/install | BUN_INSTALL="$HOME/.local" bash >/dev/null 2>&1; then
      echo "==> bun installed"
    else
      echo "  bun: official installer failed, skipping"
    fi
  else
    echo "  bun: curl and wget not found, skipping"
  fi
}

installGradle() {
  hasAnyCommand "gradle" && return 0
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> gradle: would install official distribution"
    return 0
  fi
  if ! command -v curl >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
    echo "  gradle: curl and python3 required, skipping fallback"
    return 0
  fi
  echo "==> installing gradle"
  local metadata version downloadUrl temporaryDirectory
  metadata="$(curl -fsSL https://services.gradle.org/versions/current 2>/dev/null || true)"
  if [[ -z "$metadata" ]]; then
    echo "  gradle: version lookup failed, skipping"
    return 0
  fi
  version="$(printf '%s' "$metadata" | python3 -c 'import json,sys; print(json.load(sys.stdin)["version"])' 2>/dev/null || true)"
  downloadUrl="$(printf '%s' "$metadata" | python3 -c 'import json,sys; print(json.load(sys.stdin)["downloadUrl"])' 2>/dev/null || true)"
  if [[ -z "$downloadUrl" ]]; then
    echo "  gradle: download URL not found, skipping"
    return 0
  fi
  temporaryDirectory="$(mktemp -d)"
  if curl -fsSL "$downloadUrl" -o "$temporaryDirectory/gradle.zip"; then
    mkdir -p "$HOME/.local/share/gradle" "$HOME/.local/bin"
    if python3 -m zipfile -e "$temporaryDirectory/gradle.zip" "$HOME/.local/share/gradle"; then
      ln -sf "$HOME/.local/share/gradle/gradle-$version/bin/gradle" "$HOME/.local/bin/gradle"
      echo "==> gradle installed"
    else
      echo "  gradle: extraction failed, skipping"
    fi
  else
    echo "  gradle: download failed, skipping"
  fi
  rm -rf "$temporaryDirectory"
}

installKotlinCompiler() {
  hasAnyCommand "kotlinc" && return 0
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> kotlinc: would install Kotlin compiler from official release"
    return 0
  fi
  if ! command -v curl >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
    echo "  kotlinc: curl and python3 required, skipping fallback"
    return 0
  fi
  echo "==> installing Kotlin compiler"
  local metadata downloadUrl temporaryDirectory releaseTag
  releaseTag="$(githubLatestReleaseTag "JetBrains/kotlin")"
  if [[ -n "$releaseTag" ]]; then
    downloadUrl="https://github.com/JetBrains/kotlin/releases/download/$releaseTag/kotlin-compiler-${releaseTag#v}.zip"
  fi
  if [[ -z "$downloadUrl" ]]; then
    metadata="$(curl -fsSL --retry 2 --retry-delay 1 https://api.github.com/repos/JetBrains/kotlin/releases/latest 2>/dev/null || true)"
    downloadUrl="$(printf '%s' "$metadata" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(next((a["browser_download_url"] for a in d.get("assets",[]) if a["name"].startswith("kotlin-compiler-") and a["name"][16:17].isdigit() and a["name"].endswith(".zip")), ""))' 2>/dev/null || true)"
  fi
  if [[ -z "$downloadUrl" ]]; then
    echo "  kotlinc: release lookup failed, skipping"
    return 0
  fi
  temporaryDirectory="$(mktemp -d)"
  if curl -fsSL "$downloadUrl" -o "$temporaryDirectory/kotlin.zip"; then
    rm -rf "$HOME/.local/share/kotlinc"
    mkdir -p "$HOME/.local/share" "$HOME/.local/bin"
    if python3 -m zipfile -e "$temporaryDirectory/kotlin.zip" "$HOME/.local/share"; then
      ln -sf "$HOME/.local/share/kotlinc/bin/kotlinc" "$HOME/.local/bin/kotlinc"
      ln -sf "$HOME/.local/share/kotlinc/bin/kotlin" "$HOME/.local/bin/kotlin"
      echo "==> Kotlin compiler installed"
    else
      echo "  kotlinc: extraction failed, skipping"
    fi
  else
    echo "  kotlinc: download failed, skipping"
  fi
  rm -rf "$temporaryDirectory"
}


chrubyInstalled() {
  local scriptPath
  for scriptPath in \
    /usr/share/chruby/chruby.sh \
    "$HOME/.local/share/chruby/chruby.sh" \
    /opt/homebrew/opt/chruby/share/chruby/chruby.sh \
    /usr/local/opt/chruby/share/chruby/chruby.sh; do
    [[ -r "$scriptPath" ]] && return 0
  done
  return 1
}

installChruby() {
  chrubyInstalled && return 0
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> chruby: would install from source"
    return 0
  fi
  if ! command -v git >/dev/null 2>&1 || ! command -v make >/dev/null 2>&1; then
    echo "  chruby: git and make required, skipping fallback"
    return 0
  fi
  echo "==> installing chruby from source"
  local temporaryDirectory
  temporaryDirectory="$(mktemp -d)"
  if git clone --depth=1 https://github.com/postmodern/chruby.git "$temporaryDirectory/chruby" >/dev/null 2>&1 \
    && make -C "$temporaryDirectory/chruby" PREFIX="$HOME/.local" install >/dev/null 2>&1; then
    echo "==> chruby installed"
  else
    echo "  chruby: source install failed, skipping"
  fi
  rm -rf "$temporaryDirectory"
}

installRubyInstall() {
  hasAnyCommand "ruby-install" && return 0
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> ruby-install: would install from source"
    return 0
  fi
  if ! command -v git >/dev/null 2>&1 || ! command -v make >/dev/null 2>&1; then
    echo "  ruby-install: git and make required, skipping fallback"
    return 0
  fi
  echo "==> installing ruby-install from source"
  local temporaryDirectory
  temporaryDirectory="$(mktemp -d)"
  if git clone --depth=1 https://github.com/postmodern/ruby-install.git "$temporaryDirectory/ruby-install" >/dev/null 2>&1 \
    && make -C "$temporaryDirectory/ruby-install" PREFIX="$HOME/.local" install >/dev/null 2>&1; then
    echo "==> ruby-install installed"
  else
    echo "  ruby-install: source install failed, skipping"
  fi
  rm -rf "$temporaryDirectory"
}

installLanguageToolFallbacks() {
  installNpmTool "typescript tsc" "typescript"
  installPrettierWithNpm
  installNpmTool "eslint" "eslint"
  installNpmTool "eslint_d" "eslint_d"
  installNpmTool "pnpm" "pnpm"
  installNpmTool "yarn yarnpkg" "yarn"
  installNpmTool "pyright" "pyright"
  installPipxTool "uv" "uv"
  installPipxTool "ruff" "ruff"
  installPipxTool "mypy" "mypy"
  installPipxTool "black" "black"
  installPipxTool "pytest" "pytest"
  installPipxTool "poetry" "poetry"
  installGoTool "gopls" "golang.org/x/tools/gopls"
  installGoTool "dlv" "github.com/go-delve/delve/cmd/dlv"
  installGoTool "gofumpt" "mvdan.cc/gofumpt"
  installGoTool "staticcheck" "honnef.co/go/tools/cmd/staticcheck"
  installGoTool "govulncheck" "golang.org/x/vuln/cmd/govulncheck"
  installGolangciLint
  installLazygitBinary
  installStarship
  installBun
  installChruby
  installRubyInstall
  installGradle
  installKotlinCompiler
}

ensureRustupCommand() {
  hasAnyCommand "rustup" && return 0
  local rustupInitPath=""
  if command -v rustup-init >/dev/null 2>&1; then
    rustupInitPath="$(command -v rustup-init)"
  elif [[ -x /usr/bin/rustup-init ]]; then
    rustupInitPath="/usr/bin/rustup-init"
  fi
  [[ -n "$rustupInitPath" ]] || return 0
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> rustup: would link rustup to $rustupInitPath"
    return 0
  fi
  mkdir -p "$HOME/.local/bin"
  if ln -sf "$rustupInitPath" "$HOME/.local/bin/rustup"; then
    echo "==> rustup command linked to $rustupInitPath"
  else
    echo "  rustup: could not link $rustupInitPath to ~/.local/bin/rustup"
  fi
}

installMiseBinary() {
  if command -v mise >/dev/null 2>&1 || [[ -x "$HOME/.local/bin/mise" ]]; then return 0; fi
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> mise: would install via https://mise.run"
    return 0
  fi
  echo "==> installing mise"
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL https://mise.run | sh >/dev/null 2>&1 || echo "  mise install failed"
  elif command -v wget >/dev/null 2>&1; then
    wget -qO- https://mise.run | sh >/dev/null 2>&1 || echo "  mise install failed"
  fi
}

installMiseTools() {
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> would run mise install (Java, Node, Python, Prettier, TypeScript)"
    return 0
  fi
  local miseExecutable=""
  miseExecutable="$(command -v mise 2>/dev/null || true)"
  if [[ -z "$miseExecutable" && -x "$HOME/.local/bin/mise" ]]; then miseExecutable="$HOME/.local/bin/mise"; fi
  if [[ -z "$miseExecutable" ]]; then
    echo "  mise not found, skipping toolchain install"
    return 0
  fi
  local miseConfigPath="$repositoryDirectory/shell/mise/config.toml"
  if [[ -f "$HOME/.config/mise/config.toml" || ! -f "$miseConfigPath" ]]; then
    if "$miseExecutable" install >/dev/null 2>&1; then echo "==> mise tools installed"; else echo "  mise install failed"; fi
  else
    if MISE_CONFIG_FILE="$miseConfigPath" "$miseExecutable" install >/dev/null 2>&1; then echo "==> mise tools installed"; else echo "  mise install failed"; fi
  fi
}

ensureZshShell() {
  local zshExecutable sudoCommand="" currentUser
  currentUser="${USER:-$(id -un)}"
  zshExecutable="$(command -v zsh 2>/dev/null || true)"
  [[ -n "$zshExecutable" ]] || return 0
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> would set login shell to zsh ($zshExecutable)"
    return 0
  fi
  if [[ "${SHELL:-}" == */zsh ]]; then return 0; fi
  if [[ $EUID -ne 0 ]]; then sudoCommand="sudo"; fi
  if [[ -r /etc/shells ]] && ! grep -qx "$zshExecutable" /etc/shells; then
    printf '%s\n' "$zshExecutable" | $sudoCommand tee -a /etc/shells >/dev/null 2>&1 || true
  fi
  if command -v chsh >/dev/null 2>&1; then
    if $sudoCommand chsh -s "$zshExecutable" "$currentUser" >/dev/null 2>&1; then
      echo "==> login shell set to $zshExecutable"
    else
      echo "  could not change login shell; run: chsh -s $zshExecutable"
    fi
  fi
}

syncNeovimPlugins() {
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> would sync Neovim LazyVim plugins"
    return 0
  fi
  if [[ -f "$HOME/.config/nvim/init.lua" ]] && command -v nvim >/dev/null 2>&1; then
    echo "==> syncing Neovim plugins (first run may take a minute)"
    nvim --headless "+Lazy! sync" +qa >/dev/null 2>&1 || true
  fi
}

enableService() {
  local serviceName="$1" sudoCommand=""
  if [[ $EUID -ne 0 ]]; then sudoCommand="sudo"; fi
  if command -v systemctl >/dev/null 2>&1 && [[ -d /run/systemd/system ]]; then
    if systemctl list-unit-files --type=service 2>/dev/null | grep -q "^${serviceName}\.service"; then
      $sudoCommand systemctl enable --now "$serviceName" >/dev/null 2>&1 || echo "  $serviceName service not started"
    fi
  elif command -v service >/dev/null 2>&1; then
    $sudoCommand service "$serviceName" start >/dev/null 2>&1 || true
  elif [[ -x /usr/sbin/service ]]; then
    $sudoCommand /usr/sbin/service "$serviceName" start >/dev/null 2>&1 || true
  fi
}

setupLinuxRuntime() {
  local sudoCommand=""
  if [[ $EUID -ne 0 ]]; then sudoCommand="sudo"; fi

  if command -v docker >/dev/null 2>&1; then
    enableService docker
    enableService moby-engine
    local currentUser="${USER:-$(id -un)}"
    if command -v usermod >/dev/null 2>&1; then
      if ! id -nG "$currentUser" 2>/dev/null | tr ' ' '\n' | grep -qx docker; then
        $sudoCommand groupadd -f docker >/dev/null 2>&1 || true
        $sudoCommand usermod -aG docker "$currentUser" >/dev/null 2>&1 || true
        echo "==> added $currentUser to docker group (active in new shells)"
      fi
    fi
  fi

  if command -v mariadbd >/dev/null 2>&1 || command -v mysqld >/dev/null 2>&1 \
    || [[ -x /usr/sbin/mariadbd || -x /usr/sbin/mysqld ]]; then
    if ! $sudoCommand test -d /var/lib/mysql/mysql 2>/dev/null; then
      if command -v mariadb-install-db >/dev/null 2>&1; then
        $sudoCommand mariadb-install-db --user=mysql --datadir=/var/lib/mysql >/dev/null 2>&1 || true
      fi
    fi
    enableService mariadb
    enableService mysql
  fi

  if command -v psql >/dev/null 2>&1 || command -v postgres >/dev/null 2>&1 \
    || [[ -x /usr/bin/psql ]]; then
    if [[ -d /var/lib/postgres || -d /var/lib/postgresql || -d /var/lib/pgsql ]]; then
      local postgresDataDirectory="/var/lib/postgres/data"
      if [[ ! -d /var/lib/postgres && -d /var/lib/pgsql ]]; then postgresDataDirectory="/var/lib/pgsql/data"; fi
      if [[ ! -d /var/lib/postgresql && ! -d /var/lib/postgres && ! -d /var/lib/pgsql ]]; then
        :
      elif ! $sudoCommand test -f "$postgresDataDirectory/PG_VERSION" 2>/dev/null \
        && [[ ! -d /var/lib/postgresql ]]; then
        if command -v postgresql-setup >/dev/null 2>&1; then
          $sudoCommand postgresql-setup --initdb >/dev/null 2>&1 || true
        elif command -v initdb >/dev/null 2>&1 || [[ -x /usr/bin/initdb ]]; then
          $sudoCommand install -d -o postgres -g postgres "$postgresDataDirectory" >/dev/null 2>&1 || true
          if command -v initdb >/dev/null 2>&1; then
            $sudoCommand -u postgres initdb -D "$postgresDataDirectory" >/dev/null 2>&1 || true
          else
            $sudoCommand -u postgres /usr/bin/initdb -D "$postgresDataDirectory" >/dev/null 2>&1 || true
          fi
        fi
      fi
    fi
    enableService postgresql
  fi

  if command -v mongod >/dev/null 2>&1; then
    enableService mongodb
    enableService mongod
  fi
}

setupMacOSRuntime() {
  if command -v brew >/dev/null 2>&1; then
    brew services start mysql >/dev/null 2>&1 || true
    brew services start postgresql@14 >/dev/null 2>&1 || true
    brew services start mongodb/brew/mongodb-community >/dev/null 2>&1 || true
  fi
  if command -v colima >/dev/null 2>&1; then
    if ! colima status >/dev/null 2>&1; then
      echo "==> starting colima (Docker runtime)"
      colima start >/dev/null 2>&1 || echo "  colima start failed; run 'colima start' manually"
    fi
  fi
}

findDesktopEntry() {
  local desktopFileId applicationDirectory
  for desktopFileId in "$@"; do
    for applicationDirectory in \
      /usr/share/applications \
      /usr/local/share/applications \
      "$HOME/.local/share/applications"; do
      if [[ -e "$applicationDirectory/$desktopFileId" ]]; then
        printf '%s\n' "$desktopFileId"
        return 0
      fi
    done
  done
  return 1
}

setupDefaultApps() {
  local browserId="" terminalId="" editorId="" fileManagerId="" mediaPlayerId=""
  if [[ "$(uname -s)" == "Darwin" ]]; then
    echo "==> default apps: shell exports BROWSER/EDITOR/TERMINAL; set GUI defaults in System Settings"
    return 0
  fi

  if command -v xdg-mime >/dev/null 2>&1 || command -v xdg-settings >/dev/null 2>&1; then
    browserId="$(findDesktopEntry com.google.Chrome.desktop google-chrome.desktop || true)"
    terminalId="$(findDesktopEntry com.mitchellh.ghostty.desktop ghostty.desktop xdg-terminal-exec.desktop || true)"
    editorId="$(findDesktopEntry com.microsoft.VSCode.desktop code.desktop sublime_text.desktop dev.zed.Zed.desktop || true)"
    fileManagerId="$(findDesktopEntry folio.desktop org.gnome.Nautilus.desktop org.gnome.nautilus.desktop thunar.desktop org.kde.dolphin.desktop || true)"
    mediaPlayerId="$(findDesktopEntry mpv.desktop vlc.desktop org.gnome.Totem.desktop || true)"
  fi

  if { [[ -z "$browserId" && -z "$terminalId" && -z "$editorId" && -z "$fileManagerId" && -z "$mediaPlayerId" ]]; } \
    || ! command -v xdg-mime >/dev/null 2>&1; then
    echo "  xdg-utils not available; skipped default application handlers"
    return 0
  fi

  if command -v omarchy >/dev/null 2>&1; then
    if [[ -n "$browserId" ]] && command -v google-chrome >/dev/null 2>&1; then
      omarchy default browser chrome >/dev/null 2>&1 || true
    fi
    if [[ -n "$terminalId" ]] && command -v ghostty >/dev/null 2>&1; then
      omarchy default terminal ghostty >/dev/null 2>&1 || true
    fi
    local currentEditor=""
    currentEditor="$(omarchy default editor 2>/dev/null | tail -n 1 || true)"
    if [[ -n "$editorId" ]] && command -v code >/dev/null 2>&1 \
      && { [[ -z "$currentEditor" ]] || [[ "$currentEditor" == "plain" ]]; }; then
      omarchy default editor code >/dev/null 2>&1 || true
    fi
  fi

  if [[ -n "$browserId" ]]; then
    if command -v xdg-settings >/dev/null 2>&1; then
      xdg-settings set default-web-browser "$browserId" >/dev/null 2>&1 || true
    fi
    xdg-mime default "$browserId" x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml >/dev/null 2>&1 || true
    echo "==> default browser: $browserId"
  fi
  if [[ -n "$terminalId" ]]; then
    xdg-mime default "$terminalId" x-scheme-handler/terminal >/dev/null 2>&1 || true
    echo "==> default terminal: $terminalId"
  fi
  if [[ -n "$editorId" ]]; then
    xdg-mime default "$editorId" text/plain text/markdown application/json >/dev/null 2>&1 || true
    echo "==> default editor: $editorId"
  fi
  if [[ -n "$fileManagerId" ]]; then
    xdg-mime default "$fileManagerId" inode/directory >/dev/null 2>&1 || true
    echo "==> default file manager: $fileManagerId"
  fi
  if [[ -n "$mediaPlayerId" ]]; then
    xdg-mime default "$mediaPlayerId" video/mp4 video/webm video/x-matroska audio/mpeg audio/flac audio/ogg >/dev/null 2>&1 || true
    echo "==> default media player: $mediaPlayerId"
  fi
}

printSummary() {
  local packageManagerSummary="unknown"
  if [[ "$(uname -s)" == "Darwin" ]]; then
    packageManagerSummary="Homebrew (packages/Brewfile)"
  elif command -v pacman >/dev/null 2>&1; then
    packageManagerSummary="pacman + yay/paru (packages/linux.txt)"
  elif [[ -n "${dnfCommand:-}" ]]; then
    packageManagerSummary="$dnfCommand ($distributionName; packages/fedora.txt + core mappings)"
  elif command -v apt-get >/dev/null 2>&1; then
    packageManagerSummary="apt ($distributionName; packages/debian.txt + core mappings)"
  fi
  echo
  echo "==> Summary"
  echo "  Package manager: $packageManagerSummary"
  echo "  Default apps: browser=Google Chrome, terminal=Ghostty, editor=VS Code/Sublime/Zed"
  echo "  Shell defaults: BROWSER=google-chrome, EDITOR=nvim, VISUAL=nvim, TERMINAL=ghostty/xdg-terminal-exec"
  echo "  Config apps covered: nvim, vim, VS Code, Sublime Text, Zed, Ghostty, tmux, lazygit, gh,"
  echo "    starship, mise, prettier, npm, pip, go, ruff, poetry, clang-format, clang-tidy,"
  echo "    gradle, maven, docker, MariaDB, PostgreSQL"
  echo "  Upgrades: package upgrade runs during install unless --no-upgrade; use --upgrade-os for release upgrades"
  if [[ "$dryRun" -eq 1 ]]; then
    echo "  Dry-run: no changes were made"
  else
    echo "  Configs are linked by install.sh only when their app command is present"
  fi
}

setupMachine() {
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> would configure shell, mise tools, Neovim plugins and services"
    if [[ "$(uname -s)" == "Darwin" ]]; then
      echo "==> would start brew services (mysql, postgresql@14, mongodb-community) and colima"
    else
      echo "==> would add user to docker group and start docker/mariadb/postgresql/mongodb"
    fi
    echo "==> would set default apps: browser=Google Chrome, terminal=Ghostty, editor=VS Code/Sublime/Zed, media player=mpv/VLC"
    return 0
  fi

  if [[ "$(uname -s)" == "Darwin" ]]; then
    setupMacOSRuntime
  else
    setupLinuxRuntime
  fi
  ensureZshShell
  installMiseBinary
  ensureRustupCommand
  installMiseTools
  syncNeovimPlugins
  setupDefaultApps
}

if [[ "$mode" == "sync" ]]; then
  syncNeovimPlugins
  exit 0
fi

if [[ "$mode" == "defaults" ]]; then
  if [[ "$dryRun" -eq 1 ]]; then
    echo "==> would set default apps: browser=Google Chrome, terminal=Ghostty, editor=VS Code/Sublime/Zed, media player=mpv/VLC"
  else
    setupDefaultApps
  fi
  exit 0
fi

case "$(uname -s)" in
  Darwin)
    packageManager="brew"
    if [[ "$mode" == "dump" ]]; then
      if [[ "$dryRun" -eq 1 ]]; then
        echo "==> macOS: would refresh packages/Brewfile"
        exit 0
      fi
      installMacOSPackages
      exit 0
    fi
    if [[ "$mode" == "upgrade" ]]; then
      upgradeSystemPackages "$packageManager"
      exit 0
    fi
    if [[ "$mode" == "upgrade-os" ]]; then
      upgradeOperatingSystem "$packageManager"
      exit 0
    fi
    if [[ "$mode" == "upgrade-all" ]]; then
      upgradeSystemPackages "$packageManager"
      upgradeOperatingSystem "$packageManager"
      exit 0
    fi
    if [[ "$skipUpgrade" -eq 0 ]]; then
      upgradeSystemPackages "$packageManager"
    fi
    installMacOSPackages
    setupMachine
    printSummary
    exit 0
    ;;
  MINGW*|MSYS*|CYGWIN*)
    case "$mode" in
      upgrade|upgrade-all)
        if command -v winget.exe >/dev/null 2>&1; then
          if [[ "$dryRun" -eq 1 ]]; then
            echo "==> winget: would upgrade all installed packages"
          else
            echo "==> winget: upgrading all installed packages"
            winget.exe upgrade --all --accept-package-agreements --accept-source-agreements
          fi
        else
          echo "Windows detected. Update packages with winget: winget upgrade --all" >&2
        fi
        if [[ "$mode" == "upgrade-all" ]]; then
          echo "Windows OS updates are managed from Windows Update or Settings." >&2
        fi
        exit 0
        ;;
      upgrade-os)
        echo "Windows OS updates are managed from Windows Update or Settings." >&2
        exit 0
        ;;
      dump)
        echo "Windows uses packages/windows/winget.json; dump is only supported for Homebrew and Arch." >&2
        exit 0
        ;;
    esac
    echo "Windows detected. Use the PowerShell bootstrap from README or install from packages/windows/winget.json:" >&2
    echo "  winget import --import-file packages/windows/winget.json --accept-package-agreements --accept-source-agreements" >&2
    echo "  Then install remaining Go/npm/uv language tools from the README Windows commands." >&2
    exit 0
    ;;
esac

if [[ "$(uname -s)" != "Linux" ]]; then
  echo "Unsupported OS: $(uname -s). See packages/Brewfile, packages/linux.txt, or packages/windows/winget.json." >&2
  exit 1
fi

loadOSRelease
if command -v dnf >/dev/null 2>&1; then
  dnfCommand="dnf"
elif command -v dnf5 >/dev/null 2>&1; then
  dnfCommand="dnf5"
else
  dnfCommand=""
fi

if [[ -n "${WSL_DISTRO_NAME:-}" ]] || grep -qi microsoft /proc/version 2>/dev/null; then
  echo "==> Linux detected: $distributionName (WSL: ${WSL_DISTRO_NAME:-unknown})"
else
  echo "==> Linux detected: $distributionName"
fi

packageManager="$(currentPackageManager)"
if [[ "$packageManager" == "unknown" ]]; then
  echo "No supported package manager found (pacman/dnf/apt)." >&2
  echo "Use packages/Brewfile, packages/linux.txt, packages/debian.txt or packages/fedora.txt manually." >&2
  exit 1
fi

if [[ "$mode" == "dump" ]]; then
  case "$packageManager" in
    pacman)
      if [[ "$dryRun" -eq 1 ]]; then
        echo "==> pacman: would refresh packages/linux.txt"
      else
        archDump
      fi
      ;;
    *) echo "dump is only supported for Homebrew and Arch." >&2 ;;
  esac
  exit 0
fi

if [[ "$mode" == "upgrade" ]]; then
  upgradeSystemPackages "$packageManager"
  exit 0
fi

if [[ "$mode" == "upgrade-os" ]]; then
  upgradeOperatingSystem "$packageManager"
  exit 0
fi

if [[ "$mode" == "upgrade-all" ]]; then
  upgradeSystemPackages "$packageManager"
  upgradeOperatingSystem "$packageManager"
  exit 0
fi

if [[ "$skipUpgrade" -eq 0 ]]; then
  upgradeSystemPackages "$packageManager"
fi

case "$packageManager" in
  pacman)
    archInstall
    ;;
  dnf|apt)
    installMappedPackages "$packageManager"
    installBazeliskBinary
    installLanguageToolFallbacks
    ;;
esac

setupMachine
printSummary
