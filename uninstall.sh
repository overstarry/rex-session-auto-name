#!/bin/sh
# Stop the background listener. Settings are left in place.
set -eu

case "$(uname -s)" in
Darwin)
  label=rex-session-auto-name
  plist="$HOME/Library/LaunchAgents/$label.plist"
  if launchctl print "gui/$(id -u)/$label" >/dev/null 2>&1; then
    launchctl bootout "gui/$(id -u)/$label"
  fi
  rm -f "$plist"
  echo "Stopped. Settings kept at ~/.config/rex/session-auto-name.lua"
  ;;
Linux)
  systemctl --user disable --now rex-session-auto-name.service 2>/dev/null || true
  rm -f "$HOME/.config/systemd/user/rex-session-auto-name.service"
  systemctl --user daemon-reload 2>/dev/null || true
  echo "Stopped. Settings kept at ~/.config/rex/session-auto-name.lua"
  ;;
*)
  echo "Nothing to stop on $(uname -s)" >&2
  ;;
esac
