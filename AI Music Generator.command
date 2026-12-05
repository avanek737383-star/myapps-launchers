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

# --- reo: type r-e-o (any case, no Enter) in this tab to re-open the page ---
# Keystroke-level watcher: reads one character at a time and keeps a rolling
# 3-character buffer; the moment it spells "reo" the page tab is re-opened.
# The server keeps running. Ctrl+C / Ctrl+D / closing the tab still stop it.
reo_watch() {
  local url="$1" srv="$2"
  local tty_in=0 p1="" p2="" ch="" cand=""
  [ -t 0 ] && tty_in=1
  echo "💡 Just type reo here anytime to re-open the page tab — no Enter needed."
  while kill -0 "$srv" 2>/dev/null; do
    ch=""
    if IFS= read -r -n 1 -t 1 ch; then
      if [ "$ch" = $'\004' ]; then
        break  # Ctrl+D
      fi
      cand="${p2}${p1}${ch}"
      case "$cand" in
        [rR][eE][oO]) open_in_safari_tab "$url"; p1=""; p2="" ;;
        *) p2="$p1"; p1="$ch" ;;
      esac
    elif [ "$tty_in" -eq 0 ]; then
      break  # stdin reached EOF (not a terminal)
    fi
    # on a terminal a failed read is just the 1-second timeout — loop again
  done
}
# Local AI Music Studio Launcher
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
cd "$HOME/ai-music-generator" || exit 1

# Load environment variables from .env if present (e.g. HF_TOKEN)
if [ -f "$HOME/ai-music-generator/.env" ]; then
  set -a
  source "$HOME/ai-music-generator/.env"
  set +a
fi

PORT="${PORT:-7861}"
TS_PORT="${TS_PORT:-7860}"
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
  echo "  🎵 Local AI Music Generator is ALREADY RUNNING on port $PORT!"
  echo "======================================================================"
  echo " • Local URL:           $LOCAL_URL"
  TS_HOST=$(tailscale status --json 2>/dev/null | grep -o '"DNSName": "[^"]*' | cut -d'"' -f4 | sed 's/\.$//')
  if [ -n "$TS_HOST" ]; then
    echo " • Tailscale HTTPS URL: https://${TS_HOST}:${TS_PORT}/"
  fi
  TS_IP=$(tailscale ip -4 2>/dev/null | head -n1)
  if [ -n "$TS_IP" ]; then
    echo " • Direct Tailscale IP: ${IP_SCHEME}://${TS_IP}:$PORT"
  fi
  echo "----------------------------------------------------------------------"
  echo "To restart, stop the running instance first: lsof -ti:$PORT | xargs kill -9"
  # Stats sync runs on every launch, including an already-running one.
  if [ -x "$HOME/ai-music-generator/scripts/sync-portfolio-stats.sh" ]; then
    "$HOME/ai-music-generator/scripts/sync-portfolio-stats.sh" || true
  fi
  echo "======================================================================"
  open_in_safari_tab "$LOCAL_URL"
  exit 0
fi

# Activate environment
source "$HOME/ai-music-generator/venv/bin/activate"

# Launch-time portfolio stats sync (prints its check + outcome in this window)
if [ -x "$HOME/ai-music-generator/scripts/sync-portfolio-stats.sh" ]; then
  "$HOME/ai-music-generator/scripts/sync-portfolio-stats.sh" &
fi

# Launch generator service with Tailscale HTTPS support.
# Backgrounded so this tab can watch for "reo"; the memory guard forwards
# the kill to the server it supervises, and Ctrl+C still stops everything.
PORT="$PORT" TS_PORT="$TS_PORT" python -u memory_guard.py &
SERVER_PID=$!
trap 'kill $SERVER_PID 2>/dev/null; exit 0' INT TERM HUP
reo_watch "$LOCAL_URL" "$SERVER_PID"
kill $SERVER_PID 2>/dev/null
wait $SERVER_PID 2>/dev/null
