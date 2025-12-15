#!/bin/bash

################################################################################
# Koinos Node Systemd Service Setup
#
# Creates a systemd service to automatically start Koinos node on boot
################################################################################

set -e

# Color codes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

CONFIG_FILE="koinos-deploy-config.ini"

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Load configuration
if [ ! -f "$CONFIG_FILE" ]; then
    log_error "Configuration file not found: $CONFIG_FILE"
    log_info "Please run ./quick-start.sh or ./deploy-koinos.sh first"
    exit 1
fi

source "$CONFIG_FILE"

# Validate configuration
if [ -z "$INSTALL_DIR" ]; then
    log_error "INSTALL_DIR not set in configuration"
    exit 1
fi

if [ ! -d "$INSTALL_DIR" ]; then
    log_error "Installation directory not found: $INSTALL_DIR"
    log_info "Please deploy the node first with ./deploy-koinos.sh"
    exit 1
fi

log_info "Setting up systemd service for Koinos node..."
echo ""

# Get compose profile
COMPOSE_PROFILE=$(source "$CONFIG_FILE" && \
    case "$NODE_PROFILE" in
        minimal) echo "" ;;
        api) echo "api" ;;
        block_producer) echo "block_producer" ;;
        full) echo "all" ;;
        custom)
            services=()
            [ "$ENABLE_BLOCK_PRODUCER" = "true" ] && services+=("block_producer")
            [ "$ENABLE_JSONRPC" = "true" ] && services+=("jsonrpc")
            [ "$ENABLE_GRPC" = "true" ] && services+=("grpc")
            [ "$ENABLE_TRANSACTION_STORE" = "true" ] && services+=("transaction_store")
            [ "$ENABLE_CONTRACT_META_STORE" = "true" ] && services+=("contract_meta_store")
            [ "$ENABLE_ACCOUNT_HISTORY" = "true" ] && services+=("account_history")
            IFS=,; echo "${services[*]}"
            ;;
    esac
)

# Create systemd service file
SERVICE_FILE="/etc/systemd/system/koinos-node.service"

log_info "Creating systemd service file: $SERVICE_FILE"

if [ -n "$COMPOSE_PROFILE" ]; then
    COMPOSE_CMD="docker compose --profile $COMPOSE_PROFILE up"
else
    COMPOSE_CMD="docker compose up"
fi

sudo tee "$SERVICE_FILE" > /dev/null << EOF
[Unit]
Description=Koinos Blockchain Node
Documentation=https://docs.koinos.io/
After=docker.service
Requires=docker.service
StartLimitIntervalSec=60
StartLimitBurst=3

[Service]
Type=simple
User=$USER
Group=$USER
WorkingDirectory=$INSTALL_DIR
Environment="PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

# Start command
ExecStart=/usr/bin/docker compose --profile ${COMPOSE_PROFILE:-minimal} up

# Stop command
ExecStop=/usr/bin/docker compose down

# Restart policy
Restart=on-failure
RestartSec=10

# Security
NoNewPrivileges=true
PrivateTmp=true

# Resource limits (adjust as needed)
LimitNOFILE=65536

# Logging
StandardOutput=journal
StandardError=journal
SyslogIdentifier=koinos-node

[Install]
WantedBy=multi-user.target
EOF

log_success "Service file created"

# Reload systemd
log_info "Reloading systemd daemon..."
sudo systemctl daemon-reload

# Enable service
log_info "Enabling Koinos node service..."
sudo systemctl enable koinos-node.service

log_success "Systemd service setup complete!"

echo ""
echo -e "${BLUE}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}  Systemd Service Commands${NC}"
echo -e "${BLUE}═══════════════════════════════════════════════════════════════${NC}"
echo ""
echo "Start the service:"
echo "  sudo systemctl start koinos-node"
echo ""
echo "Stop the service:"
echo "  sudo systemctl stop koinos-node"
echo ""
echo "Restart the service:"
echo "  sudo systemctl restart koinos-node"
echo ""
echo "Check service status:"
echo "  sudo systemctl status koinos-node"
echo ""
echo "View logs:"
echo "  sudo journalctl -u koinos-node -f"
echo ""
echo "Disable auto-start on boot:"
echo "  sudo systemctl disable koinos-node"
echo ""
echo -e "${BLUE}═══════════════════════════════════════════════════════════════${NC}"
echo ""

read -p "Would you like to start the service now? (y/N) " -n 1 -r
echo

if [[ $REPLY =~ ^[Yy]$ ]]; then
    log_info "Starting Koinos node service..."
    sudo systemctl start koinos-node
    
    sleep 3
    
    log_info "Checking service status..."
    sudo systemctl status koinos-node --no-pager
    
    echo ""
    log_success "Service started! The node will now start automatically on boot."
else
    log_info "Service not started. Start it manually with: sudo systemctl start koinos-node"
fi

