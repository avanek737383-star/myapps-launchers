#!/bin/zsh
# Card Vault runs in this terminal. Ctrl+C or closing it stops the app.
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
export CARD_VAULT_CERT_FILE="$HOME/.mkcert/localhost.pem"
export CARD_VAULT_KEY_FILE="$HOME/.mkcert/localhost-key.pem"
export CARD_VAULT_REQUIRE_HTTPS=1
cd /Users/avanek/card-vault || exit 1
if ! command -v node >/dev/null 2>&1; then
  print 'Node.js is required to start Card Vault.'
  read 'reply?Press Return to close.'
  exit 1
fi
exec node launcher.mjs
