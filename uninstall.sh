#!/bin/bash
set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BOLD='\033[1m'
NC='\033[0m'

echo -e "${BOLD}Browser Terminal — Uninstall${NC}"
echo ""
echo "This will remove:"
echo "  - ~/bin/ttyd and ~/bin/cloudflared"
echo "  - ~/.terminal-config/ (credentials, scripts, logs)"
echo "  - ~/.cloudflared/ (tunnel config and credentials)"
echo "  - Related cron jobs"
echo ""
echo -e "${YELLOW}Note: The Cloudflare Tunnel and DNS record will remain in your"
echo -e "Cloudflare dashboard. Delete them manually if you want.${NC}"
echo ""
read -rp "Proceed? [y/N] " CONFIRM

if [[ ! "$CONFIRM" =~ ^[Yy] ]]; then
    echo "Cancelled."
    exit 0
fi

echo ""

# Stop services
echo -n "Stopping services... "
pkill -f "ttyd.*8888" 2>/dev/null || true
pkill -f "cloudflared.*tunnel run" 2>/dev/null || true
echo -e "${GREEN}done${NC}"

# Remove cron jobs
echo -n "Removing cron jobs... "
EXISTING_CRON=$(crontab -l 2>/dev/null || true)
if [ -n "$EXISTING_CRON" ]; then
    echo "$EXISTING_CRON" | grep -v "start-terminal.sh" | grep -v "check-terminal.sh" | crontab - 2>/dev/null || true
fi
echo -e "${GREEN}done${NC}"

# Remove files
echo -n "Removing binaries... "
rm -f "$HOME/bin/ttyd" "$HOME/bin/cloudflared"
# Remove ~/bin only if empty
rmdir "$HOME/bin" 2>/dev/null || true
echo -e "${GREEN}done${NC}"

echo -n "Removing config... "
rm -rf "$HOME/.terminal-config"
echo -e "${GREEN}done${NC}"

echo -n "Removing tunnel credentials... "
rm -rf "$HOME/.cloudflared"
echo -e "${GREEN}done${NC}"

echo ""
echo -e "${GREEN}${BOLD}Uninstall complete.${NC}"
echo ""
echo "To also clean up Cloudflare:"
echo "  1. Go to https://dash.cloudflare.com → your domain → Tunnels"
echo "  2. Delete the tunnel"
echo "  3. Go to DNS → delete the CNAME record"
