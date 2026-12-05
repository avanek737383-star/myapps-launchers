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

# Clear terminal screen for a clean launch experience
clear

echo "============================================================"
echo "          ❤️  BLOOD PRESSURE & PULSE TRACKER"
echo "============================================================"
echo ""

APP_DIR="$HOME/Documents/AI Projects/BloodPressureTracker"
PORT=8421
CERT_FILE="$HOME/.mkcert/localhost.pem"
KEY_FILE="$HOME/.mkcert/localhost-key.pem"
if [ -f "$CERT_FILE" ] && [ -f "$KEY_FILE" ]; then
    URL="https://127.0.0.1:$PORT"
else
    URL="http://127.0.0.1:$PORT"
fi

if [ ! -d "$APP_DIR" ]; then
    echo "❌ Error: App directory not found at $APP_DIR"
    exit 1
fi

cd "$APP_DIR" || exit 1

# Check if port 8421 is already running
EXISTING_PID=$(lsof -ti :$PORT)
if [ -n "$EXISTING_PID" ]; then
    echo "ℹ️  Server is already running on $URL (PID: $EXISTING_PID)"
else
    echo "🚀 Starting local server at $URL ..."
    # Prefer Homebrew Python (modern OpenSSL / TLS 1.3) when available
    PYTHON_BIN="/usr/bin/python3"
    if [ -x "/opt/homebrew/bin/python3" ]; then
        PYTHON_BIN="/opt/homebrew/bin/python3"
    fi
    # Start Python server in background of this terminal session
    "$PYTHON_BIN" "$APP_DIR/server.py" "$PORT" &
    SERVER_PID=$!
    for _ in {1..40}; do
        nc -z 127.0.0.1 "$PORT" 2>/dev/null && break
        sleep 0.1
    done
fi

echo "🌐 Launching Safari..."
open_in_safari_tab "$URL"

echo ""
echo "------------------------------------------------------------"
echo "  Status   : ACTIVE"
echo "  Address  : $URL"
echo "  Database : $APP_DIR/data/records.json"
echo "------------------------------------------------------------"
echo ""
echo "  Tips:"
echo "  • Drag & drop a monitor photo into the Safari window to log."
echo "  • EXIF capture timestamp & readings are detected automatically."
echo "  • Keep this terminal window open while using the tracker."
echo "  • To cleanly stop the server, press Ctrl + C or close this window."
echo ""
echo "============================================================"

# Launch-time portfolio stats sync (same pattern as the Scam Defense
# Dashboard): prints its check and outcome in this window.
if [ -x "$APP_DIR/scripts/sync-portfolio-stats.sh" ]; then
    "$APP_DIR/scripts/sync-portfolio-stats.sh" &
fi

# If we launched the server in this script, watch keystrokes for "reo";
# Ctrl+C / Ctrl+D / EOF shuts the server down (as the old wait did).
if [ -n "$SERVER_PID" ]; then
    trap 'echo ""; echo "Stopping Blood Pressure Tracker..."; kill $SERVER_PID 2>/dev/null; exit 0' INT TERM HUP
    reo_watch "$URL" "$SERVER_PID"
    kill $SERVER_PID 2>/dev/null
fi
