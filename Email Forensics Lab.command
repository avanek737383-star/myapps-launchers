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

echo "============================================================"
echo "          🔎 EMAIL FORENSICS LAB (.EML WORKBENCH)"
echo "============================================================"
echo ""

APP_DIR="$HOME/Documents/AI Projects/Email-Forensics-Lab"
PORT="${PORT:-8450}"
CERT_FILE="$HOME/.mkcert/localhost.pem"
KEY_FILE="$HOME/.mkcert/localhost-key.pem"

if [ -f "$CERT_FILE" ] && [ -f "$KEY_FILE" ]; then
  URL="https://127.0.0.1:$PORT"
else
  URL="http://127.0.0.1:$PORT"
fi

export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

if [ ! -d "$APP_DIR" ]; then
  echo "❌ Error: App directory not found at $APP_DIR"
  exit 1
fi

cd "$APP_DIR" || exit 1

if nc -z 127.0.0.1 "$PORT" 2>/dev/null; then
  echo "ℹ️  Email Forensics Lab is ALREADY RUNNING on $URL"
  echo "   To stop the running server: lsof -ti:$PORT | xargs kill"
  echo "============================================================"
  open_in_safari_tab "$URL"
  exit 0
fi

PYTHON_BIN="/usr/bin/python3"
if [ -x "/opt/homebrew/bin/python3" ]; then
  PYTHON_BIN="/opt/homebrew/bin/python3"
fi

SERVER_PID=""
CLEANED=""
cleanup() {
  trap '' INT TERM HUP
  if [ -n "$CLEANED" ]; then
    return 0
  fi
  CLEANED=1
  echo ""
  echo "Stopping Email Forensics Lab..."
  if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
    kill -TERM "$SERVER_PID" 2>/dev/null
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      kill -0 "$SERVER_PID" 2>/dev/null || break
      sleep 0.3
    done
    if kill -0 "$SERVER_PID" 2>/dev/null; then
      kill -KILL "$SERVER_PID" 2>/dev/null
    fi
    wait "$SERVER_PID" 2>/dev/null
  fi
}
trap 'cleanup; exit 0' INT TERM HUP
trap 'cleanup' EXIT

echo "🚀 Starting Email Forensics Lab at $URL ..."
"$PYTHON_BIN" "$APP_DIR/server.py" "$PORT" &
SERVER_PID=$!

for _ in {1..40}; do
  nc -z 127.0.0.1 "$PORT" 2>/dev/null && break
  sleep 0.1
done

echo "🌐 Launching Safari..."
open_in_safari_tab "$URL"

echo ""
echo "------------------------------------------------------------"
echo "  Status      : ACTIVE"
echo "  Address     : $URL"
echo "  Watch Dir   : $HOME/Documents/Z5. Email Analysis Just For Fun"
echo "  Intel Cache : $APP_DIR/data/intel_cache.json"
echo "------------------------------------------------------------"
echo ""
echo "  Tips:"
echo "  • Select any .eml in the queue or drag & drop new samples."
echo "  • Live IP Geo/ASN, rDNS, RDAP, DNSBL & Domain WHOIS run automatically."
echo "  • Press Ctrl + C or close this window to stop the server."
echo ""
echo "============================================================"

reo_watch "$URL" "$SERVER_PID"
