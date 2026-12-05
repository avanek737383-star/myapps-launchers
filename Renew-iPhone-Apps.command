#!/bin/bash
# Renew-iPhone-Apps.command - double-click wrapper for the weekly renewal.
# The master script (renew-all.sh) and all build assets now live on the
# ONEFIVE share. Check the share is mounted, then hand over to it - all
# pauses and logging live in the master script itself.
SHARE="/Volumes/ONEFIVE"
ASSETS="$SHARE/30. Stuff to Send to iPhone (iPAs build enhanced)"

if [ ! -f "$ASSETS/renew-all.sh" ]; then
  echo "*******************************************************************"
  echo "STOP: the ONEFIVE share is not mounted at $SHARE."
  echo
  echo "The renewal script and the app build assets live on the share."
  echo "To mount it:"
  echo "  1. Open Finder."
  echo "  2. Go menu -> Connect to Server... (or press Cmd+K)."
  echo "  3. Connect to the NUC's ONEFIVE share (smb://nucwol3-ssd / ONEFIVE)"
  echo "     the same way you normally open ONEFIVE, and sign in if asked."
  echo "  4. Then double-click this file again."
  echo "*******************************************************************"
  echo
  read -r -p "Press Enter to close... "
  exit 1
fi

bash "$ASSETS/renew-all.sh"
