#!/bin/bash

# Open a service page as a TAB in Safari's current window (not a new window).
# If Safari has no window open, a new window is created for the page.
# Falls back to plain `open` if the AppleScript route fails.
open_in_safari_tab() {
  local url="$1"
  if [ -d "/Applications/Safari.app" ]; then
    if osascript - "$url" <<'APPLESCRIPT'
on run argv
  set targetURL to item 1 of argv
  tell application "Safari"
    if (count of windows) > 0 then
      tell front window
        set current tab to (make new tab with properties {URL:targetURL})
      end tell
    else
      make new document with properties {URL:targetURL}
    end if
    activate
  end tell
end run
APPLESCRIPT
    then
      return 0
    fi
  fi
  open "$url"
}
# Local Instrument-ify Studio Launcher
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
cd "$HOME/src/instrumentify" || exit 1

PORT="${PORT:-8585}"
CERT_FILE="$HOME/.mkcert/localhost.pem"
KEY_FILE="$HOME/.mkcert/localhost-key.pem"
if [ -f "$CERT_FILE" ] && [ -f "$KEY_FILE" ]; then
  LOCAL_URL="https://localhost:$PORT"
  IP_SCHEME="https"
else
  LOCAL_URL="http://localhost:$PORT"
  IP_SCHEME="http"
fi

# Check if already running on port $PORT
if nc -z 127.0.0.1 "$PORT" 2>/dev/null; then
  echo "======================================================================"
  echo "  🎸 Instrument-ify is ALREADY RUNNING on port $PORT!"
  echo "======================================================================"
  echo " • Local URL:           $LOCAL_URL"
  TS_HOST=$(tailscale status --json 2>/dev/null | grep -o '"DNSName": "[^"]*' | cut -d'"' -f4 | sed 's/\.$//')
  if [ -n "$TS_HOST" ]; then
    echo " • Tailscale HTTPS URL: https://${TS_HOST}/"
  fi
  TS_IP=$(tailscale ip -4 2>/dev/null | head -n1)
  if [ -n "$TS_IP" ]; then
    echo " • Direct Tailscale IP: ${IP_SCHEME}://${TS_IP}:$PORT"
  fi
  echo "----------------------------------------------------------------------"
  echo "To stop/restart: lsof -ti:$PORT | xargs kill -9"
  # Stats sync runs on every launch, including an already-running one.
  if [ -x "$HOME/src/instrumentify/scripts/sync-portfolio-stats.sh" ]; then
    "$HOME/src/instrumentify/scripts/sync-portfolio-stats.sh" || true
  fi
  echo "======================================================================"
  open_in_safari_tab "$LOCAL_URL"
  exit 0
fi

# Activate Python environment
source "$HOME/src/instrumentify/venv/bin/activate"

# Launch-time portfolio stats sync (prints its check + outcome in this window)
if [ -x "$HOME/src/instrumentify/scripts/sync-portfolio-stats.sh" ]; then
  "$HOME/src/instrumentify/scripts/sync-portfolio-stats.sh" &
fi

# Launch service
PORT="$PORT" python launch.py
