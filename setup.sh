#!/bin/bash
set -e

# ============================================================
# Browser Terminal Setup Script
# Exposes a terminal on any Linux server via a permanent URL
# using ttyd + Cloudflare Tunnel (no open ports, no VPN needed)
# ============================================================

BOLD='\033[1m'
DIM='\033[2m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
CYAN='\033[0;36m'
NC='\033[0m'

BIN_DIR="$HOME/bin"
CONFIG_DIR="$HOME/.terminal-config"
CF_DIR="$HOME/.cloudflared"
PORT=8888

info()  { echo -e "${CYAN}[INFO]${NC} $1"; }
ok()    { echo -e "${GREEN}[OK]${NC} $1"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
err()   { echo -e "${RED}[ERROR]${NC} $1"; }
step()  { echo -e "\n${BOLD}==> $1${NC}"; }

# ---- Detect architecture ----
detect_arch() {
    local arch
    arch=$(uname -m)
    case "$arch" in
        x86_64|amd64) echo "amd64" ;;
        aarch64|arm64) echo "arm64" ;;
        armv7l|armhf) echo "armv7" ;;
        *) err "Unsupported architecture: $arch"; exit 1 ;;
    esac
}

ARCH=$(detect_arch)
info "Detected architecture: $ARCH"

# ---- Check if already set up ----
if [ -f "$CONFIG_DIR/.env" ] && [ -f "$BIN_DIR/ttyd" ] && [ -f "$BIN_DIR/cloudflared" ]; then
    warn "Existing installation detected."
    echo "  To reconfigure: rm -rf $CONFIG_DIR && $0"
    echo "  To update binaries only: $0 --update"
    if [ "$1" != "--update" ] && [ "$1" != "--force" ]; then
        exit 0
    fi
fi

# ---- Step 1: Download binaries ----
step "Step 1/6: Installing binaries to ~/bin"
mkdir -p "$BIN_DIR"

# ttyd
TTYD_URL=""
case "$ARCH" in
    amd64) TTYD_URL="https://github.com/tsl0922/ttyd/releases/latest/download/ttyd.x86_64" ;;
    arm64) TTYD_URL="https://github.com/tsl0922/ttyd/releases/latest/download/ttyd.aarch64" ;;
    armv7) TTYD_URL="https://github.com/tsl0922/ttyd/releases/latest/download/ttyd.armhf" ;;
esac

info "Downloading ttyd..."
curl -fSL "$TTYD_URL" -o "$BIN_DIR/ttyd"
chmod +x "$BIN_DIR/ttyd"
ok "ttyd installed"

# cloudflared
CF_URL=""
case "$ARCH" in
    amd64) CF_URL="https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64" ;;
    arm64) CF_URL="https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-arm64" ;;
    armv7) CF_URL="https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-arm" ;;
esac

info "Downloading cloudflared..."
curl -fSL "$CF_URL" -o "$BIN_DIR/cloudflared"
chmod +x "$BIN_DIR/cloudflared"
ok "cloudflared installed"

if [ "$1" = "--update" ]; then
    ok "Binaries updated. Restart with: ~/.terminal-config/start-terminal.sh"
    exit 0
fi

# ---- Step 2: Set credentials ----
step "Step 2/6: Setting up credentials"
mkdir -p "$CONFIG_DIR"
chmod 700 "$CONFIG_DIR"

echo ""
echo -e "${BOLD}Choose a username and password for browser terminal access.${NC}"
echo -e "${DIM}(This is the basic auth prompt you'll see when opening the URL)${NC}"
echo ""

read -rp "Username: " TTYD_USER
while [ -z "$TTYD_USER" ]; do
    echo "Username cannot be empty."
    read -rp "Username: " TTYD_USER
done

read -rsp "Password: " TTYD_PASS
echo ""
while [ -z "$TTYD_PASS" ]; do
    echo "Password cannot be empty."
    read -rsp "Password: " TTYD_PASS
    echo ""
done

cat > "$CONFIG_DIR/.env" << EOF
TTYD_USER=$TTYD_USER
TTYD_PASS=$TTYD_PASS
EOF
chmod 600 "$CONFIG_DIR/.env"
ok "Credentials saved to $CONFIG_DIR/.env"

# ---- Step 3: Cloudflare login ----
step "Step 3/6: Cloudflare authentication"
echo ""
echo -e "${BOLD}Prerequisites:${NC}"
echo "  1. You need a Cloudflare account (free): https://dash.cloudflare.com"
echo "  2. Your domain must be added to Cloudflare with nameservers pointed to Cloudflare"
echo ""
echo "If you haven't done this yet, press Ctrl+C, set it up, then re-run this script."
echo ""
read -rp "Press Enter to open the Cloudflare login link..."

"$BIN_DIR/cloudflared" tunnel login
ok "Cloudflare authenticated"

# ---- Step 4: Create tunnel ----
step "Step 4/6: Creating Cloudflare Tunnel"

read -rp "Tunnel name (default: my-terminal): " TUNNEL_NAME
TUNNEL_NAME=${TUNNEL_NAME:-my-terminal}

# Check if tunnel already exists
if "$BIN_DIR/cloudflared" tunnel list 2>/dev/null | grep -q "$TUNNEL_NAME"; then
    warn "Tunnel '$TUNNEL_NAME' already exists."
    TUNNEL_ID=$("$BIN_DIR/cloudflared" tunnel list 2>/dev/null | grep "$TUNNEL_NAME" | awk '{print $1}')
else
    TUNNEL_OUTPUT=$("$BIN_DIR/cloudflared" tunnel create "$TUNNEL_NAME" 2>&1)
    echo "$TUNNEL_OUTPUT"
    TUNNEL_ID=$(echo "$TUNNEL_OUTPUT" | grep -oP '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}' | head -1)
fi

if [ -z "$TUNNEL_ID" ]; then
    err "Could not determine tunnel ID. Check output above."
    exit 1
fi
ok "Tunnel ID: $TUNNEL_ID"

# ---- Step 5: DNS + config ----
step "Step 5/6: Configuring DNS and tunnel"

read -rp "Enter your full subdomain (e.g., terminal.yourdomain.com): " HOSTNAME
while [ -z "$HOSTNAME" ]; do
    echo "Hostname cannot be empty."
    read -rp "Enter your full subdomain (e.g., terminal.yourdomain.com): " HOSTNAME
done

info "Creating DNS record for $HOSTNAME..."
"$BIN_DIR/cloudflared" tunnel route dns "$TUNNEL_NAME" "$HOSTNAME" 2>&1 || warn "DNS record may already exist (that's fine)"

CRED_FILE=$(find "$CF_DIR" -name "${TUNNEL_ID}.json" 2>/dev/null | head -1)
if [ -z "$CRED_FILE" ]; then
    err "Credentials file not found for tunnel $TUNNEL_ID"
    exit 1
fi

cat > "$CF_DIR/config.yml" << EOF
tunnel: $TUNNEL_NAME
credentials-file: $CRED_FILE

ingress:
  - hostname: $HOSTNAME
    service: http://localhost:$PORT
  - service: http_status:404
EOF

ok "Tunnel config written to $CF_DIR/config.yml"

# ---- Step 6: Create management scripts + cron ----
step "Step 6/6: Creating startup scripts and cron jobs"

cat > "$CONFIG_DIR/start-terminal.sh" << 'SCRIPT'
#!/bin/bash
source ~/.terminal-config/.env

pkill -f "ttyd.*8888" 2>/dev/null
pkill -f "cloudflared.*tunnel run" 2>/dev/null
sleep 2

nohup ~/bin/ttyd -W -p 8888 -c "$TTYD_USER:$TTYD_PASS" bash > ~/.terminal-config/ttyd.log 2>&1 &
nohup ~/bin/cloudflared tunnel run > ~/.terminal-config/cloudflared.log 2>&1 &

sleep 3
if pgrep -f "ttyd.*8888" > /dev/null && pgrep -f "cloudflared.*tunnel" > /dev/null; then
    echo "Terminal is running."
else
    echo "Something may not have started. Check logs:"
    echo "  cat ~/.terminal-config/ttyd.log"
    echo "  cat ~/.terminal-config/cloudflared.log"
fi
SCRIPT
chmod 700 "$CONFIG_DIR/start-terminal.sh"

cat > "$CONFIG_DIR/stop-terminal.sh" << 'SCRIPT'
#!/bin/bash
pkill -f "ttyd.*8888" 2>/dev/null
pkill -f "cloudflared.*tunnel run" 2>/dev/null
echo "Terminal services stopped."
SCRIPT
chmod 700 "$CONFIG_DIR/stop-terminal.sh"

cat > "$CONFIG_DIR/check-terminal.sh" << 'SCRIPT'
#!/bin/bash
source ~/.terminal-config/.env
if ! pgrep -f "ttyd.*8888" > /dev/null; then
    nohup ~/bin/ttyd -W -p 8888 -c "$TTYD_USER:$TTYD_PASS" bash > ~/.terminal-config/ttyd.log 2>&1 &
fi
if ! pgrep -f "cloudflared.*tunnel run" > /dev/null; then
    nohup ~/bin/cloudflared tunnel run > ~/.terminal-config/cloudflared.log 2>&1 &
fi
SCRIPT
chmod 700 "$CONFIG_DIR/check-terminal.sh"

cat > "$CONFIG_DIR/status.sh" << 'SCRIPT'
#!/bin/bash
echo "=== Terminal Status ==="
if pgrep -f "ttyd.*8888" > /dev/null; then
    echo "  ttyd:        RUNNING"
else
    echo "  ttyd:        STOPPED"
fi
if pgrep -f "cloudflared.*tunnel" > /dev/null; then
    echo "  cloudflared: RUNNING"
else
    echo "  cloudflared: STOPPED"
fi
echo ""
echo "=== Recent Logs ==="
echo "-- ttyd --"
tail -5 ~/.terminal-config/ttyd.log 2>/dev/null || echo "  (no log)"
echo "-- cloudflared --"
tail -5 ~/.terminal-config/cloudflared.log 2>/dev/null || echo "  (no log)"
SCRIPT
chmod 700 "$CONFIG_DIR/status.sh"

# Set up cron (idempotent)
CRON_START="@reboot sleep 30 && $CONFIG_DIR/start-terminal.sh"
CRON_CHECK="*/5 * * * * $CONFIG_DIR/check-terminal.sh"

EXISTING_CRON=$(crontab -l 2>/dev/null || true)
UPDATED=false

if ! echo "$EXISTING_CRON" | grep -qF "start-terminal.sh"; then
    EXISTING_CRON="$EXISTING_CRON
$CRON_START"
    UPDATED=true
fi
if ! echo "$EXISTING_CRON" | grep -qF "check-terminal.sh"; then
    EXISTING_CRON="$EXISTING_CRON
$CRON_CHECK"
    UPDATED=true
fi

if [ "$UPDATED" = true ]; then
    echo "$EXISTING_CRON" | crontab -
    ok "Cron jobs installed"
else
    ok "Cron jobs already present"
fi

# ---- Done ----
echo ""
echo -e "${GREEN}${BOLD}============================================${NC}"
echo -e "${GREEN}${BOLD}  Setup complete!${NC}"
echo -e "${GREEN}${BOLD}============================================${NC}"
echo ""
echo -e "  ${BOLD}Start:${NC}   ~/.terminal-config/start-terminal.sh"
echo -e "  ${BOLD}Stop:${NC}    ~/.terminal-config/stop-terminal.sh"
echo -e "  ${BOLD}Status:${NC}  ~/.terminal-config/status.sh"
echo -e "  ${BOLD}URL:${NC}     https://$HOSTNAME"
echo ""
echo -e "  Services auto-start on reboot and are health-checked every 5 minutes."
echo ""
read -rp "Start the terminal now? [Y/n] " START_NOW
START_NOW=${START_NOW:-Y}
if [[ "$START_NOW" =~ ^[Yy] ]]; then
    "$CONFIG_DIR/start-terminal.sh"
    echo ""
    echo -e "  Open ${BOLD}https://$HOSTNAME${NC} in your browser."
fi
