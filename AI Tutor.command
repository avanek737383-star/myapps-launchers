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
echo "          🎓  AI TUTOR"
echo "============================================================"
echo ""

APP_DIR="$HOME/Documents/AI Projects/AI-Tutor"
PORT=8470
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

# --- Tailscale: ensure the tutor is reachable at its tailnet HTTPS
# address (tailnet-only serve - never a public Funnel). Idempotent:
# if the mapping already exists, this is a no-op.
TS_BIN=""
for _cand in /opt/homebrew/bin/tailscale /usr/local/bin/tailscale \
             /Applications/Tailscale.app/Contents/MacOS/Tailscale; do
    if [ -x "$_cand" ]; then TS_BIN="$_cand"; break; fi
done
if [ -z "$TS_BIN" ] && command -v tailscale >/dev/null 2>&1; then
    TS_BIN="$(command -v tailscale)"
fi
TS_PORT=10001
TS_URL=""
if [ -n "$TS_BIN" ]; then
    TS_HOST=$("$TS_BIN" status --json 2>/dev/null | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))' 2>/dev/null)
    if [ -n "$TS_HOST" ]; then
        TS_URL="https://$TS_HOST:$TS_PORT"
        if "$TS_BIN" serve status 2>/dev/null | grep -q "$TS_HOST:$TS_PORT"; then
            echo "📱 Tailnet address already set: $TS_URL"
        elif "$TS_BIN" serve --bg --https=$TS_PORT "https+insecure://127.0.0.1:$PORT" >/dev/null 2>&1; then
            echo "📱 Tailnet address ready: $TS_URL"
        else
            echo "⚠️  Could not set up the tailnet address - the local address still works."
            TS_URL=""
        fi
    fi
fi

# Check if port 8470 is already running
EXISTING_PID=$(lsof -ti :$PORT)
if [ -n "$EXISTING_PID" ]; then
    echo "ℹ️  AI Tutor server is already running on $URL (PID: $EXISTING_PID)"
else
    echo "🚀 Starting AI Tutor server at $URL ..."
    # Prefer Homebrew Python (modern OpenSSL / TLS 1.3) when available
    PYTHON_BIN="/usr/bin/python3"
    if [ -x "/opt/homebrew/bin/python3" ]; then
        PYTHON_BIN="/opt/homebrew/bin/python3"
    fi
    # Start Python server in background of this terminal session
    "$PYTHON_BIN" "$APP_DIR/server.py" "$PORT" &
    SERVER_PID=$!
    echo "⏳ Waiting for the server to answer..."
    for _ in {1..50}; do
        if curl -sk "https://127.0.0.1:$PORT/health" >/dev/null 2>&1 || curl -s "http://127.0.0.1:$PORT/health" >/dev/null 2>&1; then
            break
        fi
        sleep 0.2
    done
    echo "✅ Server is up."
fi

echo "🧠 The tutor starts LM Studio itself if it isn't running —"
echo "   if the page says the brain is warming up, give it a few seconds."
echo ""
echo "🌐 Launching Safari..."
open_in_safari_tab "$URL"

echo ""
echo "------------------------------------------------------------"
echo "  Status   : ACTIVE"
echo "  Address  : $URL"
if [ -n "$TS_URL" ]; then
    echo "  Tailnet  : $TS_URL  (your devices only)"
fi
echo "  Guides   : $APP_DIR/kb"
echo "------------------------------------------------------------"
echo ""
echo "  Tips:"
echo "  • Click 🎤 Talk and ask out loud, or just type your question."
echo "  • The orb wobbles while listening; while the tutor speaks, its"
echo "    mouth moves with the voice under its cowboy hat."
echo "  • Keep this terminal window open while using the tutor."
echo "  • To cleanly stop the server, press Ctrl + C or close this window."
echo ""
echo "============================================================"

# If we launched the server in this script, watch keystrokes for "reo";
# Ctrl+C / Ctrl+D / EOF shuts the server down (as the old wait did).
if [ -n "$SERVER_PID" ]; then
    trap 'echo ""; echo "Stopping AI Tutor..."; kill $SERVER_PID 2>/dev/null; exit 0' INT TERM HUP
    reo_watch "$URL" "$SERVER_PID"
    kill $SERVER_PID 2>/dev/null
fi
