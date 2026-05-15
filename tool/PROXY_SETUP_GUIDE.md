# SSH Key Setup Guide for Proxy Rotator

## Public Key (copy this to server)

```
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBnd2bHlqj7B9xbMxWoVdUtTHYVJY+LILSxJbTf/7HP8 grid-proxy-rotator
```

## Setup Steps

### Step 1: Add Public Key to Server

Login ke server seperti biasa, lalu jalankan:

```bash
# Create .ssh directory if not exists
mkdir -p ~/.ssh
chmod 700 ~/.ssh

# Add public key to authorized_keys
echo "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBnd2bHlqj7B9xbMxWoVdUtTHYVJY+LILSxJbTf/7HP8 grid-proxy-rotator" >> ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
```

### Step 2: Test Key-based Login

```bash
ssh -i ~/.ssh/grid_proxy_key dec_prx01@100.125.54.116
```

### Step 3: Use Management Scripts

```bash
# Navigate to Grid tool folder
cd C:\Project\Grid\tool

# Run management menu
proxy_manager.bat
```

## Available Commands

| Option | Description |
|--------|-------------|
| 1 | Interactive SSH session |
| 2 | System status (uptime, memory, disk) |
| 3 | Network status |
| 4 | Modem status (20x 4G) |
| 5 | Service status |
| 6 | Restart proxy service |
| 7 | View logs |
| 8 | Connection test |

## Modem Management

To check all 20 modems:
```bash
# List all modem ports
ls -la /dev/ttyUSB*

# Check SIM cards
sudo mmcli -L

# Check signal strength per modem
sudo mmcli -m 0 --output-json | grep -i signal
```

## Quick Commands

```bash
# Check proxy service
sudo systemctl status proxy-rotator

# View real-time logs
sudo journalctl -u proxy-rotator -f

# Restart proxy
sudo systemctl restart proxy-rotator

# Check bandwidth
sudo iftop -i eth0

# Monitor modems
watch -n 5 'sudo mmcli -L'
```
