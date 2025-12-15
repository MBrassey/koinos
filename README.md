# Koinos Node Deployment Automation Suite

Automation tools for deploying and managing Koinos blockchain nodes on Ubuntu 24.04.

## Deployment Workflow

```bash
# Local machine: Sync files to server (with SSH key)
rsync -avz --progress \
  -e "ssh -i ~/.ssh/key.pem" \
  --exclude='.git' \
  ./ ubuntu@<SERVER_IP>:/home/ubuntu/koinos/

# SSH into server (with SSH key)
ssh -i ~/.ssh/key.pem ubuntu@<SERVER_IP>
cd /home/ubuntu/koinos

# Configure
cp koinos-deploy-config.ini.example koinos-deploy-config.ini
vim koinos-deploy-config.ini

# Deploy
chmod +x *.sh
./deploy-koinos.sh

# Monitor
./koinos-monitor.sh

# Optional: Install metrics
./install-metrics.sh
```


## Quick Start

### 1. Deploy Files to Server

From the local machine where the automation suite is located, sync files to the server:

```bash
# With SSH key authentication (AWS, most cloud providers)
rsync -avz --progress \
  -e "ssh -i ~/.ssh/key.pem" \
  --exclude='.git' \
  --exclude='*.log' \
  --exclude='node_modules' \
  ./ ubuntu@<SERVER_IP>:/home/ubuntu/koinos/

# Without SSH key (password authentication)
rsync -avz --progress \
  --exclude='.git' \
  --exclude='*.log' \
  ./ ubuntu@<SERVER_IP>:/home/ubuntu/koinos/
```

**Options explained:**
- `-a` - Archive mode (preserves permissions, timestamps, etc.)
- `-v` - Verbose output
- `-z` - Compress during transfer
- `-e "ssh -i ~/.ssh/key.pem"` - Specify SSH key
- `--progress` - Show transfer progress
- `--exclude` - Skip unnecessary files
- `./` - Current directory (source)
- `ubuntu@<SERVER_IP>:/home/ubuntu/koinos/` - Destination

**Update after changes:**

```bash
# Sync only changed files (much faster)
rsync -avz --progress \
  -e "ssh -i ~/.ssh/key.pem" \
  --exclude='.git' \
  ./ ubuntu@<SERVER_IP>:/home/ubuntu/koinos/
```

Then SSH into the server:

```bash
# With SSH key
ssh -i ~/.ssh/key.pem ubuntu@<SERVER_IP>
cd /home/ubuntu/koinos
```

**Important - SSH Key Permissions:**

```bash
# SSH keys must have correct permissions or SSH will reject them
chmod 400 ~/.ssh/key.pem
```

**Alternative - Clone Directly on Server:**

```bash
# SSH into server first
ssh ubuntu@<SERVER_IP>

# Then clone
cd ~
git clone https://github.com/koinos/koinos-automation.git koinos
cd koinos
```

### 2. Configure and Deploy

```bash
cp koinos-deploy-config.ini.example koinos-deploy-config.ini
vim koinos-deploy-config.ini  # Set NETWORK, NODE_PROFILE, paths
chmod +x *.sh
./deploy-koinos.sh
```

## Node Profiles

**Minimal** - Core services only (chain, p2p, mempool, block_store)
```ini
NODE_PROFILE="minimal"
```

**API** - Full API access
```ini
NODE_PROFILE="api"
```

**Block Producer** - For validators
```ini
NODE_PROFILE="block_producer"
```

**Full** - All services
```ini
NODE_PROFILE="full"
```

**Custom** - Specify individual services
```ini
NODE_PROFILE="custom"
ENABLE_BLOCK_PRODUCER="false"
ENABLE_JSONRPC="true"
ENABLE_GRPC="true"
ENABLE_TRANSACTION_STORE="true"
ENABLE_CONTRACT_META_STORE="true"
ENABLE_ACCOUNT_HISTORY="true"
```

## Network Selection

```ini
NETWORK="mainnet"  # or "testnet" for Harbinger
```

## Configuration Guide

### Configuration

Edit `koinos-deploy-config.ini`:

```ini
NETWORK="mainnet"
NODE_PROFILE="api"
KOINOS_BASEDIR="$HOME/.koinos"
INSTALL_DIR="$HOME/koinos-node"

P2P_PORT="8888"
JSONRPC_PORT="8080"
GRPC_PORT="50051"

LOG_LEVEL="info"
CONFIGURE_FIREWALL="false"
```

## Usage Guide

### Deployment Commands

```bash
# Deploy new node
./deploy-koinos.sh

# Deploy with custom config
./deploy-koinos.sh --config my-config.ini

# Update existing node
./deploy-koinos.sh --update
```

### Management Commands

```bash
# Check node status
./deploy-koinos.sh --status

# View logs (follow mode)
./deploy-koinos.sh --logs

# View last N lines of logs
./deploy-koinos.sh --logs-tail 100

# Stop node
./deploy-koinos.sh --stop

# Start node
./deploy-koinos.sh --start

# Restart node
./deploy-koinos.sh --restart

# Backup blockchain data
./deploy-koinos.sh --backup

# Uninstall (with prompts for data removal)
./deploy-koinos.sh --uninstall
```

### Monitoring

Use the monitoring script for detailed status:

```bash
chmod +x koinos-monitor.sh
./koinos-monitor.sh
```

Output includes:
- System information
- Service status
- Blockchain sync progress
- Connected peers
- Resource usage (CPU, memory, disk)
- Recent activity
- Health checks
- API status

### Backup & Restore

```bash
# Make backup script executable
chmod +x koinos-backup.sh

# Create full backup (data + config)
./koinos-backup.sh --full

# Backup only blockchain data
./koinos-backup.sh --data-only

# Backup only configuration
./koinos-backup.sh --config-only

# List all backups
./koinos-backup.sh --list

# Restore from backup
./koinos-backup.sh --restore /path/to/backup.tar.gz

# Clean old backups (keep last 7 days)
./koinos-backup.sh --clean 7
```

## System Requirements

### Minimum Requirements

- **OS:** Ubuntu 24.04 LTS (or compatible Debian-based system)
- **CPU:** 2 cores
- **RAM:** 4 GB
- **Disk:** 100 GB SSD (blockchain size grows over time)
- **Network:** Stable internet connection with open P2P port

### Recommended Requirements

- **CPU:** 4+ cores
- **RAM:** 8+ GB
- **Disk:** 250+ GB NVMe SSD
- **Network:** 100+ Mbps with static IP

### Block Producer Requirements

- **Uptime:** 99.9%+ availability
- **Disk:** Fast NVMe SSD
- **Network:** Redundant connections
- **Monitoring:** 24/7 monitoring setup

## Port Requirements

| Service | Default Port | Required | Internet Access | Notes |
|---------|--------------|----------|-----------------|-------|
| P2P | 8888 | Yes | Required | Must be accessible from internet for sync |
| JSON-RPC | 8080 | No | Optional | Only if running public API node |
| gRPC | 50051 | No | Optional | Only if running public API node |
| SSH | 22 | Yes | Required | Server administration |
| AMQP | 5672 | No | Never | Internal only (localhost) |
| AMQP Admin | 15672 | No | Never | Internal only (localhost) |
| Prometheus | 9090 | No | Never | Metrics - use reverse proxy |
| Grafana | 3001 | No | Never | Metrics - use reverse proxy |

## AWS/Cloud Deployment

### AWS Security Group Configuration

**Inbound Rules (Required):**

| Type | Protocol | Port | Source | Purpose |
|------|----------|------|--------|---------|
| SSH | TCP | 22 | Your IP/VPN | Server administration |
| Custom TCP | TCP | 8888 | 0.0.0.0/0 | P2P (required for node sync) |

**Inbound Rules (Optional - API Node):**

| Type | Protocol | Port | Source | Purpose |
|------|----------|------|--------|---------|
| Custom TCP | TCP | 8080 | 0.0.0.0/0 or specific IPs | JSON-RPC API |
| Custom TCP | TCP | 50051 | 0.0.0.0/0 or specific IPs | gRPC API |
| HTTP | TCP | 80 | 0.0.0.0/0 | Caddy SSL verification |
| HTTPS | TCP | 443 | 0.0.0.0/0 | Caddy HTTPS (Grafana) |

**Outbound Rules:**

| Type | Protocol | Port | Destination | Purpose |
|------|----------|------|-------------|---------|
| All traffic | All | All | 0.0.0.0/0 | Allow outbound (default) |

### Security Group Best Practices

**Minimal Node (Non-API):**
```
Inbound:
  - SSH (22) from trusted IP only
  - P2P (8888) from anywhere (0.0.0.0/0)

Outbound:
  - All traffic
```

**API Node (Public):**
```
Inbound:
  - SSH (22) from trusted IP only
  - P2P (8888) from anywhere (0.0.0.0/0)
  - HTTP (80) from anywhere (0.0.0.0/0) - for reverse proxy
  - HTTPS (443) from anywhere (0.0.0.0/0) - for reverse proxy

Outbound:
  - All traffic
```

**API Node (Private - VPN/Internal):**
```
Inbound:
  - SSH (22) from VPN range
  - P2P (8888) from anywhere (0.0.0.0/0)
  - JSON-RPC (8080) from VPC/VPN range only
  - gRPC (50051) from VPC/VPN range only

Outbound:
  - All traffic
```

### AWS Instance Recommendations

**Minimal Node:**
- Instance Type: t3.medium or larger
- Storage: 100GB+ gp3 EBS volume
- Network: Enhanced networking enabled

**API Node:**
- Instance Type: t3.large or c5.large
- Storage: 150GB+ gp3 EBS volume
- Network: Enhanced networking enabled

**Block Producer:**
- Instance Type: c5.xlarge or larger
- Storage: 200GB+ io2 EBS volume (high IOPS)
- Network: Enhanced networking required
- Elastic IP: Recommended for stable P2P

### Firewall Configuration

The automation scripts can configure UFW firewall:

```bash
# Enable in configuration
CONFIGURE_FIREWALL="true"
ALLOW_SSH="true"
SSH_PORT="22"
```

Or manually:

```bash
# Enable firewall
sudo ufw enable

# Allow SSH (IMPORTANT - do this first!)
sudo ufw allow 22/tcp

# Allow P2P (required)
sudo ufw allow 8888/tcp

# For API nodes, optionally allow API ports
sudo ufw allow from <trusted_ip> to any port 8080
sudo ufw allow from <trusted_ip> to any port 50051

# Check status
sudo ufw status verbose
```

### Monitoring Access

Metrics services (Prometheus/Grafana) are bound to localhost only:
- Access via SSH tunnel: `ssh -L 3001:localhost:3001 user@server`
- Or set up reverse proxy with authentication
- Never expose directly to internet without authentication

## Troubleshooting

### Node Won't Start

```bash
# Check Docker status
docker info

# Check if containers are running
cd $INSTALL_DIR
docker compose ps

# View detailed logs
docker compose logs

# Restart Docker service
sudo systemctl restart docker
```

### Node Not Syncing

```bash
# Check P2P connections
docker compose logs p2p | grep "Connected peers"

# Ensure P2P port is open
sudo ufw status
sudo ufw allow 8888/tcp

# Check if firewall/NAT is blocking
# May need port forwarding on router
```

### High Disk Usage

```bash
# Check disk usage
du -sh $KOINOS_BASEDIR

# Check available space
df -h $KOINOS_BASEDIR

# Consider pruning old data (if supported)
# Or move to larger disk
```

### Permission Errors

```bash
# Add user to docker group
sudo usermod -aG docker $USER

# Log out and back in, or run:
newgrp docker

# Fix ownership of data directory
sudo chown -R $USER:$USER $KOINOS_BASEDIR
```

### API Not Responding

```bash
# Check if JSON-RPC is running
docker compose ps | grep jsonrpc

# View JSON-RPC logs
docker compose logs jsonrpc

# Test API endpoint
curl -X POST http://localhost:8080 \
  -H "Content-Type: application/json" \
  -d '{"jsonrpc":"2.0","method":"chain.get_head_info","params":{},"id":1}'
```

## Testing the Node

### Check API (for API nodes)

```bash
# Get chain head info
curl -X POST http://localhost:8080 \
  -H "Content-Type: application/json" \
  -d '{"jsonrpc":"2.0","method":"chain.get_head_info","params":{},"id":1}'

# Get account balance
curl -X POST http://localhost:8080 \
  -H "Content-Type: application/json" \
  -d '{
    "jsonrpc":"2.0",
    "method":"chain.read_contract",
    "params":{
      "contract_id":"15DJN4a8SgrbGhhGksSBASiSYjGnMU8dGL",
      "entry_point":0x5c721497,
      "args":"ChkA5JF-hVPf_0REEOWuqJX0_8wHIxf0Xsvi"
    },
    "id":1
  }'
```

### Check Sync Status

```bash
# Change to node directory
cd /home/ubuntu/koinos-node  # or $INSTALL_DIR

# View chain logs
docker compose logs -f chain

# Look for:
# - "Sync progress" = still syncing historical blocks
# - "Block applied" = synced and processing new blocks in real-time
```

**Understanding Sync Progress:**

When syncing, logs show: `Sync progress - Height: 1000 (3y, 40d, 10h, 39m, 30s block time remaining)`

- The time shown is **block time remaining** (timestamp difference), NOT real-world time
- Actual sync speed: thousands of blocks per minute on decent hardware
- Full sync typically takes several hours to 1-2 days depending on hardware
- Monitor the block height increasing - should grow rapidly during sync

**Check Current Chain Height:**

Compare node height to network height:
```bash
# Get node's current height
curl -s -X POST http://localhost:8080 \
  -H "Content-Type: application/json" \
  -d '{"jsonrpc":"2.0","method":"chain.get_head_info","params":{},"id":1}' | jq .result.head_topology.height

# Node is synced when heights match and logs show "Block applied" messages
```

### Check P2P Connectivity

```bash
# View P2P logs
docker compose logs -f p2p | grep -E "(Connected peers|gossiped)"
```


## Security

```bash
# Firewall
sudo ufw enable
sudo ufw allow 22/tcp    # SSH
sudo ufw allow 8888/tcp  # P2P (required)
sudo ufw allow 8080/tcp  # JSON-RPC (if public API)
sudo ufw allow 50051/tcp # gRPC (if public API)
```



## Monitoring and Metrics

A complete metrics stack is available for monitoring node performance.

### Install Metrics Stack

```bash
chmod +x install-metrics.sh
./install-metrics.sh
```

The metrics stack includes:
- **Prometheus** - Metrics collection (http://127.0.0.1:9090)
- **Grafana** - Visualization dashboards (http://127.0.0.1:3001)
- **Node Exporter** - System metrics
- **cAdvisor** - Container metrics

Grafana has anonymous access enabled (no login required)

### Test Metrics Endpoints

```bash
# Health checks
curl http://127.0.0.1:9090/-/healthy
curl http://127.0.0.1:3001/api/health

# View actual metrics data
curl http://127.0.0.1:9090/metrics

# Query specific metrics
curl 'http://127.0.0.1:9090/api/v1/query?query=node_cpu_seconds_total'
curl 'http://127.0.0.1:9090/api/v1/query?query=node_memory_MemAvailable_bytes'
curl 'http://127.0.0.1:9090/api/v1/query?query=container_cpu_usage_seconds_total'

# List all available metrics
curl http://127.0.0.1:9090/api/v1/label/__name__/values

# Check scrape targets status
curl http://127.0.0.1:9090/api/v1/targets | jq
```

### Pre-configured Dashboard

The Koinos Node Overview dashboard displays:
- System resources (CPU, RAM, disk, network)
- Container metrics per microservice
- Real-time performance data
- Network and disk I/O

### Metrics Management

```bash
# Check status
./install-metrics.sh --status

# Stop metrics
./install-metrics.sh --stop

# Restart metrics
./install-metrics.sh --restart

# Uninstall
./install-metrics.sh --uninstall
```

All services are bound to localhost (127.0.0.1).

### Expose Grafana with SSL

Install Caddy reverse proxy for HTTPS access:

```bash
chmod +x install-caddy-proxy.sh
./install-caddy-proxy.sh koinos.brassey.io matt@brassey.io
```

Access Grafana: https://koinos.brassey.io

Prerequisites:
- DNS A record pointing to server
- Ports 80/443 open in firewall

See `metrics/README.md` for detailed documentation.

## Quick Reference

### Ports Summary

**Must Be Open to Internet:**
- 8888 (P2P) - Required for all node types

**Optional - Public API Nodes Only:**
- 8080 (JSON-RPC) - If providing public API
- 50051 (gRPC) - If providing public API
- 80/443 (HTTP/HTTPS) - If using reverse proxy

**Always Keep Localhost Only:**
- 5672 (AMQP) - Internal message queue
- 15672 (AMQP Admin) - Internal admin
- 9090 (Prometheus) - Metrics
- 3001 (Grafana) - Dashboards (use Caddy reverse proxy for external access)

### Essential Commands

```bash
# Initial Setup (from local machine)
rsync -avz --progress -e "ssh -i ~/.ssh/key.pem" --exclude='.git' ./ ubuntu@<IP>:/home/ubuntu/koinos/
ssh -i ~/.ssh/key.pem ubuntu@<IP>
cd /home/ubuntu/koinos
chmod +x *.sh

# Deployment
./deploy-koinos.sh              # Deploy node
./deploy-koinos.sh --status     # Check status
./deploy-koinos.sh --logs       # View logs

# Monitoring
./koinos-monitor.sh             # Detailed status
./install-metrics.sh            # Install metrics stack

# Management
./deploy-koinos.sh --stop       # Stop node
./deploy-koinos.sh --start      # Start node
./deploy-koinos.sh --restart    # Restart node

# Backup
./koinos-backup.sh --full       # Create backup
./koinos-backup.sh --list       # List backups

# Troubleshooting
./koinos-troubleshoot.sh        # Run diagnostics

# Reverse Proxy (Grafana SSL)
./install-caddy-proxy.sh koinos.brassey.io matt@brassey.io
```

## Resources

- https://docs.koinos.io/
- https://github.com/koinos/koinos
- https://discord.gg/koinos
