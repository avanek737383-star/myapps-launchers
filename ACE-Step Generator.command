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
# ACE-Step 1.5 Generator — local AI music generation (Gradio UI, MLX backend)
# Repo: ~/music-generator-server/repos/ACE-Step-1.5 (uses its own .venv)
# UI:   http://127.0.0.1:7860

REPO="$HOME/music-generator-server/repos/ACE-Step-1.5"
LOG_DIR="$HOME/music-generator-server/logs"
mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/ace-step-$(date +%Y%m%d-%H%M%S).log"

exec > >(tee -a "$LOG") 2>&1

echo "============================================================"
echo "  ACE-Step 1.5 Generator"
echo "  $(date)"
echo "  Log: $LOG"
echo "============================================================"

cd "$REPO" || { echo "ERROR: repo not found at $REPO"; read -r -p "Press Enter to close…"; exit 1; }

if [ ! -x ".venv/bin/acestep" ]; then
  echo "ERROR: ACE-Step environment missing (.venv/bin/acestep not found)."
  read -r -p "Press Enter to close…"
  exit 1
fi

if [ ! -d "checkpoints/acestep-v15-turbo" ] && [ ! -d "checkpoints" ]; then
  echo "NOTE: model checkpoints not found yet — the server will download them on first run."
fi

export ACESTEP_LM_BACKEND="mlx"
export TOKENIZERS_PARALLELISM="false"
# ACE-Step shells out to ffmpeg to export MP3s; a double-clicked .command
# gets a minimal PATH without Homebrew, so add it explicitly.
export PATH="/opt/homebrew/bin:$PATH"

echo "[ace-step] Starting Gradio UI on http://127.0.0.1:7860 …"
echo "[ace-step] Model: acestep-v15-turbo + acestep-5Hz-lm-0.6B (MLX backend)"
echo "[ace-step] First start can take a while if models are still loading."
echo "[ace-step] Keep this window open. Control+C stops the generator."

( sleep 20; open_in_safari_tab "http://127.0.0.1:7860" ) &

.venv/bin/acestep \
  --port 7860 \
  --server-name 127.0.0.1 \
  --language en \
  --config_path acestep-v15-turbo \
  --lm_model_path acestep-5Hz-lm-0.6B \
  --backend mlx \
  --init_service true &
SERVER_PID=$!
trap 'kill $SERVER_PID 2>/dev/null; exit 0' INT TERM HUP
reo_watch "http://127.0.0.1:7860" "$SERVER_PID"
kill $SERVER_PID 2>/dev/null
wait $SERVER_PID 2>/dev/null

echo "[ace-step] Server stopped."
read -r -p "Press Enter to close…"
