#!/bin/bash
# Re-sign all ten MyApps Dock launchers with Andrew's Apple Development
# identity. Run this from a Terminal window on the Mac (GUI session):
# codesign needs login-keychain access that an SSH session does not
# have (it fails with errSecInternalComponent).
#
# Why: the launchers are normally ad-hoc signed, and an ad-hoc
# signature's identity changes on every rebuild -- which silently
# invalidates their Accessibility grant (System Settings > Privacy &
# Security > Accessibility), the grant their Dock-tile anchoring
# (flyout tail placement) depends on. Signing with this stable
# identity makes the grant survive rebuilds: after running this,
# re-add/verify the ten apps in the Accessibility list once, and
# future rebuilds signed the same way keep the grant.
set -e
IDENTITY="Apple Development: avanek737383@gmail.com (JG95N34CXM)"
for app in \
  "$HOME/Applications/MyApps.app" \
  "$HOME/Applications/Bluestacks.app" \
  "$HOME/Applications/Remote Access.app" \
  "$HOME/Applications/Documents.app" \
  "$HOME/Applications/Codation.app" \
  "$HOME/Applications/Monitoring & Recording.app" \
  "$HOME/Applications/AI & Social.app" \
  "$HOME/Applications/Media.app" \
  "$HOME/Applications/Web Browsing.app" \
  "$HOME/Applications/Folder Shortcuts.app"; do
  echo "== $app"
  codesign --force -s "$IDENTITY" "$app"
  codesign --verify --deep --strict "$app"
done
echo "All ten launchers re-signed with: $IDENTITY"
echo "Now confirm the ten apps are enabled in System Settings > Privacy & Security > Accessibility."
