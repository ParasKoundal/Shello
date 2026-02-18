# Shello — Access Any Server From Any Browser

Turn any Linux server into a browser-accessible terminal with a permanent URL. No VPN, no port forwarding, no sudo required.
 > Shello can also be integrated with [ShelloHub](https://github.com/ParasKoundal/ShelloHub) . It is a web dashboard to monitor and connect to all your Shello-configured servers from one place.
> 
## Why

Accessing servers behind a VPN is painful. You need the right VPN client, the right config, sometimes a specific OS, and it often breaks on mobile. Even when it works, it's VPN connect → SSH client → type credentials → hope the connection holds. Every time.

This replaces all of that with a single URL. Open a browser, type your address, you're in — from your laptop, your phone, a library computer, whatever. One-time setup, then it just works.

**Works with:** university servers, corporate machines behind VPNs, home labs, cloud VMs, office workstations — any Linux server you can SSH into once.
> Not all organizations might be comfortable with this setup.

## How It Works

```
Your Browser  ──HTTPS──>  Cloudflare  ──Encrypted Tunnel──>  Your Server (ttyd)
```

Three components:
- **[ttyd](https://github.com/tsl0922/ttyd)** — serves a terminal in your browser
- **[Cloudflare Tunnel](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/)** — creates an outbound-only encrypted tunnel (no open ports)
- **Your domain** — gives you a URL like `terminal.yourdomain.com`

All free. No sudo needed.

## Prerequisites

1. **A Linux server** you can SSH into (x86_64, arm64, or armv7)
2. **A domain name** (any registrar — Namecheap, GoDaddy, Cloudflare, etc.)
3. **A free Cloudflare account** — [sign up here](https://dash.cloudflare.com/sign-up)

### One-Time Cloudflare Setup

Before running the script, add your domain to Cloudflare:

1. Log in to [Cloudflare Dashboard](https://dash.cloudflare.com)
2. Click **Add a site** → enter your domain → select **Free** plan
3. Cloudflare shows two nameservers (e.g., `maxim.ns.cloudflare.com`)
4. Go to your domain registrar → change nameservers to the ones Cloudflare gave you
5. Wait until Cloudflare shows your domain as **Active** (usually 5–15 minutes)

> Your existing website/DNS records are auto-imported and will keep working.

## Quick Start

SSH into your server and run:

```bash
curl -fsSL https://raw.githubusercontent.com/prkoundal/vpnBypass/main/setup.sh -o setup.sh
chmod +x setup.sh
./setup.sh
```

The script will:
1. Download `ttyd` and `cloudflared` to `~/bin`
2. Ask you for a username/password (for browser auth)
3. Open a Cloudflare login link (authenticate in your browser)
4. Create a tunnel and DNS record
5. Set up auto-start on reboot + health checks every 5 minutes
6. Optionally start everything immediately

That's it. Open `https://terminal.yourdomain.com` from any browser.

## Management

| Command | Action |
|---|---|
| `~/.terminal-config/start-terminal.sh` | Start services |
| `~/.terminal-config/stop-terminal.sh` | Stop services |
| `~/.terminal-config/status.sh` | Check status + recent logs |
| `./setup.sh --update` | Update ttyd and cloudflared to latest |
| `./uninstall.sh` | Remove everything |

## Mobile Tips

Phone keyboards lack function keys, which matters for `tmux`/`byobu`. Options:

- **Switch byobu to Ctrl+A mode:** run `byobu-ctrl-a` and select `screen` mode, then use `Ctrl+A, C` (new tab), `Ctrl+A, N/P` (next/prev)
- **Shell aliases** — add to `~/.bashrc`:
  ```bash
  alias bn='byobu select-window -t :+'  # next tab
  alias bp='byobu select-window -t :-'  # prev tab
  alias bw='byobu new-window'           # new tab
  ```
- **Android:** install AnySoftKeyboard

## Security

- Credentials stored with `chmod 600` (owner-read only)
- All scripts `chmod 700` (owner-execute only)
- Browser ↔ Cloudflare: HTTPS
- Cloudflare ↔ Server: encrypted tunnel (no inbound ports open)
- Basic auth on ttyd

**For stronger auth:** add [Cloudflare Access](https://developers.cloudflare.com/cloudflare-one/applications/configure-apps/) (free for up to 50 users) to require Google/GitHub/email login before reaching ttyd.

## Troubleshooting

| Problem | Fix |
|---|---|
| Port 8888 in use | `kill $(lsof -t -i:8888)` |
| Tunnel won't connect | `cat ~/.terminal-config/cloudflared.log` |
| Can't type in terminal | Make sure ttyd has `-W` flag |
| Forgot password | `cat ~/.terminal-config/.env` |
| Website broke after nameserver change | Check Cloudflare DNS dashboard — verify all records were imported |

## Uninstall

```bash
curl -fsSL https://raw.githubusercontent.com/prkoundal/vpnBypass/main/uninstall.sh -o uninstall.sh
chmod +x uninstall.sh
./uninstall.sh
```

## License

MIT
