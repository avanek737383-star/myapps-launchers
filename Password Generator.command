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

clear

APP_DIR="$HOME/src/password-generator"
PORT="${PORT:-8642}"
TS_PORT="${TS_PORT:-8643}"
CERT_FILE="$HOME/.mkcert/localhost.pem"
KEY_FILE="$HOME/.mkcert/localhost-key.pem"

if [ -f "$CERT_FILE" ] && [ -f "$KEY_FILE" ]; then
  SCHEME="https"
else
  SCHEME="http"
fi
LOCAL_URL="${SCHEME}://localhost:$PORT"

export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

if [ ! -d "$APP_DIR" ]; then
  echo "❌ Error: App directory not found at $APP_DIR"
  exit 1
fi

cd "$APP_DIR" || exit 1

# If already running, print active URLs and open browser without starting a duplicate
if nc -z 127.0.0.1 "$PORT" 2>/dev/null; then
  echo "============================================================"
  echo "  🔐 PASSWORD STUDIO IS ALREADY RUNNING ON PORT $PORT"
  echo "============================================================"
  echo "  • Local URL:           $LOCAL_URL"
  TS_HOST=$(tailscale status --json 2>/dev/null | grep -o '"DNSName": "[^"]*' | head -n1 | cut -d'"' -f4 | sed 's/\.$//')
  if [ -n "$TS_HOST" ]; then
    echo "  • Tailnet HTTPS URL:   https://${TS_HOST}:${TS_PORT}/"
  fi
  TS_IP=$(tailscale ip -4 2>/dev/null | head -n1)
  if [ -n "$TS_IP" ]; then
    echo "  • Direct Tailscale IP: ${SCHEME}://${TS_IP}:${PORT}/"
  fi
  echo "------------------------------------------------------------"
  echo "  To stop the running server: lsof -ti:$PORT | xargs kill"
  echo "============================================================"
  open_in_safari_tab "$LOCAL_URL"
  exit 0
fi

PYTHON_BIN="/usr/bin/python3"
if [ -x "/opt/homebrew/bin/python3" ]; then
  PYTHON_BIN="/opt/homebrew/bin/python3"
fi

SERVER_PID=""
CLEANED=""
cleanup() {
  # One shutdown only: ignore further Ctrl+C / signals while cleaning up,
  # and make repeat calls (INT trap, then EXIT trap) a no-op.
  trap '' INT TERM HUP
  if [ -n "$CLEANED" ]; then
    return 0
  fi
  CLEANED=1
  if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
    kill -TERM "$SERVER_PID" 2>/dev/null
    # Give the server up to ~5 seconds to stop on its own, then force it:
    # a plain `wait` here can block forever if the server is wedged.
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      kill -0 "$SERVER_PID" 2>/dev/null || break
      sleep 0.5
    done
    if kill -0 "$SERVER_PID" 2>/dev/null; then
      kill -KILL "$SERVER_PID" 2>/dev/null
    fi
    wait "$SERVER_PID" 2>/dev/null
  fi
  tailscale serve --https="$TS_PORT" off >/dev/null 2>&1 || true
}
trap 'cleanup; exit 0' INT TERM HUP
trap 'cleanup' EXIT

PORT="$PORT" TS_PORT="$TS_PORT" "$PYTHON_BIN" "$APP_DIR/server.py" &
SERVER_PID=$!
# Watch keystrokes for "reo" until the server exits or stdin closes;
# the cleanup traps above shut everything down either way.
reo_watch "$LOCAL_URL" "$SERVER_PID"
