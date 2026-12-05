#!/bin/zsh
# AI Roundtable Dashboard - pick a topic and a length, then sit back.
RT_DIR="$HOME/Documents/AI Projects/AI-Roundtable"
cd "$RT_DIR" || { echo "Roundtable folder not found: $RT_DIR"; sleep 3; exit 1; }

echo "================================================================"
echo "   AI ROUNDTABLE - DASHBOARD"
echo "================================================================"
echo ""

TOPIC=$(osascript -e 'text returned of (display dialog "What should the table discuss?" default answer "" with title "AI Roundtable Dashboard")') || { echo "Cancelled."; sleep 1; exit 0; }
if [[ -z "$TOPIC" ]]; then echo "No topic given - cancelled."; sleep 1; exit 0; fi

CHOICE=$(osascript -e 'choose from list {"2 minutes", "3 minutes", "5 minutes", "8 minutes", "10 minutes"} with title "AI Roundtable Dashboard" with prompt "How long should the episode run?" default items {"3 minutes"}') || { echo "Cancelled."; sleep 1; exit 0; }
if [[ "$CHOICE" == "false" || -z "$CHOICE" ]]; then echo "Cancelled."; sleep 1; exit 0; fi
MINUTES=${CHOICE%% *}

echo "  Topic:  $TOPIC"
echo "  Length: $MINUTES minutes"
echo ""
echo "  Checking the chairs..."
if curl -s -m 4 http://100.64.20.50:1234/v1/models >/dev/null 2>&1; then
  echo "  [ok] Bionic (Windows PC) is at the table - three chairs."
else
  echo "  [--] Bionic unreachable - running two-handed (Apple + Liquid)."
fi
echo ""

LOG="$RT_DIR/episodes/dashboard-run.log"
/usr/bin/python3 -u roundtable.py --topic "$TOPIC" --minutes "$MINUTES" 2>&1 | tee "$LOG"
EP=$(grep '^EPISODE_PATH=' "$LOG" | tail -1 | cut -d= -f2-)
if [[ -n "$EP" && -f "$EP" ]]; then
  echo ""
  echo "  Opening your episode..."
  open "$EP"
  open "$RT_DIR/episodes"
fi
echo ""
echo "  Done. You can close this window."
