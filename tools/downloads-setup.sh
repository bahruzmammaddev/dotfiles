#!/usr/bin/env bash
# Create the shared Downloads layout and install the auto-sorter watcher.
# Linux/WSL: XDG user dirs + systemd --user (path + timer).
# macOS: LaunchAgent (WatchPaths + StartInterval).
set -euo pipefail

repositoryDirectory="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
downloadsDirectory="$HOME/Downloads"
categories=(apps archives audio configs desktop documents images others public templates videos)

for category in "${categories[@]}"; do
  mkdir -p "$downloadsDirectory/$category"
done

# Linux/WSL: point XDG user folders into Downloads categories
if [[ "$(uname -s)" != "Darwin" ]] && command -v xdg-user-dirs-update >/dev/null 2>&1; then
  xdg-user-dirs-update --set DOWNLOAD "$downloadsDirectory" || true
  xdg-user-dirs-update --set DESKTOP "$downloadsDirectory/desktop" || true
  xdg-user-dirs-update --set DOCUMENTS "$downloadsDirectory/documents" || true
  xdg-user-dirs-update --set MUSIC "$downloadsDirectory/audio" || true
  xdg-user-dirs-update --set PICTURES "$downloadsDirectory/images" || true
  xdg-user-dirs-update --set VIDEOS "$downloadsDirectory/videos" || true
  xdg-user-dirs-update --set TEMPLATES "$downloadsDirectory/templates" || true
  xdg-user-dirs-update --set PUBLICSHARE "$downloadsDirectory/public" || true
fi

# Activate background services only for the real login user (not CI/sandbox HOME)
actualHome="$HOME"
if command -v getent >/dev/null 2>&1; then
  actualHome="$(getent passwd "$(id -u)" | cut -d: -f6 || true)"
elif command -v dscl >/dev/null 2>&1; then
  actualHome="$(dscl . -read "/Users/$(id -un)" NFSHomeDirectory 2>/dev/null | awk '{print $2}' || true)"
fi
[[ -n "$actualHome" ]] || actualHome="$HOME"

case "$(uname -s)" in
  Darwin)
    plistDirectory="$HOME/Library/LaunchAgents"
    plistFile="$plistDirectory/com.bahruzmammad.downloads-sorter.plist"
    mkdir -p "$plistDirectory" "$HOME/.local/state"
    cat > "$plistFile" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>com.bahruzmammad.downloads-sorter</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/env</string>
    <string>python3</string>
    <string>$HOME/.local/bin/downloads-sorter</string>
  </array>
  <key>WatchPaths</key><array><string>$HOME/Downloads</string></array>
  <key>StartInterval</key><integer>15</integer>
  <key>RunAtLoad</key><true/>
  <key>StandardOutPath</key><string>$HOME/.local/state/downloads-sorter.launchd.log</string>
  <key>StandardErrorPath</key><string>$HOME/.local/state/downloads-sorter.launchd.log</string>
</dict>
</plist>
EOF
    if [[ "$HOME" == "$actualHome" ]] && command -v launchctl >/dev/null 2>&1; then
      launchctl bootout "gui/$(id -u)" "$plistFile" >/dev/null 2>&1 || true
      launchctl bootstrap "gui/$(id -u)" "$plistFile" >/dev/null 2>&1 || true
    fi
    ;;
  *)
    unitDirectory="$HOME/.config/systemd/user"
    mkdir -p "$unitDirectory"
    cp "$repositoryDirectory/tools/systemd/downloads-sorter.service" "$unitDirectory/"
    cp "$repositoryDirectory/tools/systemd/downloads-sorter.path" "$unitDirectory/"
    cp "$repositoryDirectory/tools/systemd/downloads-sorter.timer" "$unitDirectory/"
    if [[ "$HOME" == "$actualHome" ]] && command -v systemctl >/dev/null 2>&1; then
      systemctl --user daemon-reload >/dev/null 2>&1 || true
      systemctl --user enable --now downloads-sorter.path downloads-sorter.timer >/dev/null 2>&1 || true
    fi
    ;;
esac

printf 'Downloads setup: categories ready, sorter watcher configured\n'
