#!/bin/sh
# Install Session Auto Name as a background listener.
# Safe to run again after moving the folder or updating the plugin.
set -eu

dir=$(cd "$(dirname "$0")" && pwd)
rex=$(command -v rex) || { echo "rex isn't on your PATH" >&2; exit 1; }
config="$HOME/.config/rex/session-auto-name.lua"

mkdir -p "$HOME/.config/rex"
if [ ! -e "$config" ]; then
  cp "$dir/session-auto-name.example.lua" "$config"
  echo "Wrote default settings: $config"
fi

case "$(uname -s)" in
Darwin)
  label=rex-session-auto-name
  plist="$HOME/Library/LaunchAgents/$label.plist"
  log="$HOME/Library/Logs/$label.log"
  mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"

  tmp=$(mktemp)
  plutil -create xml1 "$tmp"
  plutil -insert Label -string "$label" "$tmp"
  plutil -insert ProgramArguments -array "$tmp"
  for arg in "$rex" do "$dir/listener.lua" --all; do
    plutil -insert ProgramArguments -string "$arg" -append "$tmp"
  done
  plutil -insert RunAtLoad -bool true "$tmp"
  plutil -insert KeepAlive -bool true "$tmp"
  plutil -insert ThrottleInterval -integer 10 "$tmp"
  plutil -insert StandardOutPath -string "$log" "$tmp"
  plutil -insert StandardErrorPath -string "$log" "$tmp"
  chmod 644 "$tmp"
  mv "$tmp" "$plist"

  if launchctl print "gui/$(id -u)/$label" >/dev/null 2>&1; then
    launchctl bootout "gui/$(id -u)/$label"
    while launchctl print "gui/$(id -u)/$label" >/dev/null 2>&1; do sleep 0.2; done
  fi
  launchctl bootstrap "gui/$(id -u)" "$plist"
  echo "Running. Settings: $config  Log: $log"
  ;;
Linux)
  unit_dir="$HOME/.config/systemd/user"
  unit="$unit_dir/rex-session-auto-name.service"
  mkdir -p "$unit_dir"
  cat >"$unit" <<EOF
[Unit]
Description=Session Auto Name for Rex
After=rex.service

[Service]
ExecStart="$rex" do "$dir/listener.lua" --all
Restart=always
RestartSec=10

[Install]
WantedBy=default.target
EOF
  systemctl --user daemon-reload
  systemctl --user enable --now rex-session-auto-name.service
  echo "Running. Settings: $config  Log: journalctl --user -u rex-session-auto-name"
  ;;
*)
  echo "Unsupported platform: $(uname -s). Run it by hand with:" >&2
  echo "  rex \"$dir/listener.lua\" --all" >&2
  exit 1
  ;;
esac
