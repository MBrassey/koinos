#!/bin/bash

################################################################################
# Koinos Node Monitoring Script
#
# This script provides monitoring and diagnostics for Koinos nodes
################################################################################

set -e

# Color codes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Default config
CONFIG_FILE="koinos-deploy-config.ini"
INSTALL_DIR="$HOME/koinos-node"

# Load configuration
if [ -f "$CONFIG_FILE" ]; then
    source "$CONFIG_FILE"
fi

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[✓]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[!]${NC} $1"
}

log_error() {
    echo -e "${RED}[✗]${NC} $1"
}

# Check if node directory exists
if [ ! -d "$INSTALL_DIR" ]; then
    log_error "Koinos installation not found at: $INSTALL_DIR"
    exit 1
fi

cd "$INSTALL_DIR"

# Show header
echo ""
echo -e "${GREEN}=====================================================================${NC}"
echo -e "${GREEN}       Koinos Node Monitoring Dashboard${NC}"
echo -e "${GREEN}=====================================================================${NC}"
echo ""

# System information
echo -e "${BLUE}System Information:${NC}"
echo "  OS: $(uname -s) $(uname -r)"
echo "  Hostname: $(hostname)"
echo "  Uptime: $(uptime -p)"
echo "  Load: $(uptime | awk -F'load average:' '{print $2}')"
echo ""

# Docker status
echo -e "${BLUE}Docker Status:${NC}"
if docker info &> /dev/null; then
    log_success "Docker is running"
else
    log_error "Docker is not running"
    exit 1
fi
echo ""

# Container status
echo -e "${BLUE}Koinos Services:${NC}"
docker compose ps --format "table {{.Name}}\t{{.Status}}\t{{.Ports}}"
echo ""

# Check which services are running
RUNNING_SERVICES=$(docker compose ps --services --filter "status=running")
TOTAL_SERVICES=$(docker compose ps --services | wc -l)
RUNNING_COUNT=$(echo "$RUNNING_SERVICES" | grep -v '^$' | wc -l)

echo -e "${BLUE}Service Status:${NC}"
echo "  Running: $RUNNING_COUNT / $TOTAL_SERVICES services"
echo ""

# Get chain info
echo -e "${BLUE}Blockchain Status:${NC}"

# Try to get chain head from logs
CHAIN_LOG=$(docker compose logs --tail 1 chain 2>/dev/null || echo "")

if echo "$CHAIN_LOG" | grep -q "Block applied"; then
    BLOCK_HEIGHT=$(echo "$CHAIN_LOG" | grep -oP 'Height: \K[0-9]+' | tail -1)
    BLOCK_ID=$(echo "$CHAIN_LOG" | grep -oP 'ID: \K0x[a-f0-9]+' | tail -1)
    
    if [ -n "$BLOCK_HEIGHT" ]; then
        log_success "Current block height: $BLOCK_HEIGHT"
        echo "  Block ID: ${BLOCK_ID:0:20}..."
    fi
elif echo "$CHAIN_LOG" | grep -q "Sync progress"; then
    SYNC_INFO=$(echo "$CHAIN_LOG" | grep "Sync progress" | tail -1)
    BLOCK_HEIGHT=$(echo "$SYNC_INFO" | grep -oP 'Height: \K[0-9]+')
    TIME_REMAINING=$(echo "$SYNC_INFO" | grep -oP '\(\K[^)]+')
    
    log_warning "Syncing... Height: $BLOCK_HEIGHT"
    echo "  Estimated time remaining: $TIME_REMAINING"
else
    log_warning "Unable to determine blockchain status"
    echo "  Check logs for more information"
fi
echo ""

# P2P peers
echo -e "${BLUE}P2P Network:${NC}"
P2P_LOG=$(docker compose logs --tail 50 p2p 2>/dev/null || echo "")

if echo "$P2P_LOG" | grep -q "Connected peers"; then
    PEER_COUNT=$(echo "$P2P_LOG" | grep -A 20 "Connected peers:" | grep -c "/ip4/" || echo "0")
    
    if [ "$PEER_COUNT" -gt 0 ]; then
        log_success "Connected to $PEER_COUNT peer(s)"
        
        # Show peer addresses
        echo "$P2P_LOG" | grep "/ip4/" | tail -5 | while read -r line; do
            echo "    $line"
        done
    else
        log_warning "No peers connected"
    fi
else
    log_warning "Unable to determine peer status"
fi
echo ""

# Resource usage
echo -e "${BLUE}Resource Usage:${NC}"
docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}\t{{.NetIO}}\t{{.BlockIO}}" | head -11
echo ""

# Disk usage
echo -e "${BLUE}Disk Usage:${NC}"
if [ -d "$KOINOS_BASEDIR" ]; then
    DISK_USAGE=$(du -sh "$KOINOS_BASEDIR" 2>/dev/null | cut -f1 || echo "Unknown")
    echo "  Blockchain data: $DISK_USAGE"
    
    AVAILABLE=$(df -h "$KOINOS_BASEDIR" | tail -1 | awk '{print $4}')
    echo "  Available space: $AVAILABLE"
else
    log_warning "Base directory not found: $KOINOS_BASEDIR"
fi
echo ""

# Recent activity
echo -e "${BLUE}Recent Activity (Last 10 entries):${NC}"
docker compose logs --tail 10 --no-log-prefix 2>/dev/null | grep -E "(Block applied|Recently added|Requesting blocks|Sync progress)" | tail -10
echo ""

# Health checks
echo -e "${BLUE}Health Checks:${NC}"

# Check if services are responding
if docker compose ps | grep -q "chain.*Up"; then
    log_success "Chain microservice: Running"
else
    log_error "Chain microservice: Not running"
fi

if docker compose ps | grep -q "p2p.*Up"; then
    log_success "P2P microservice: Running"
else
    log_error "P2P microservice: Not running"
fi

if docker compose ps | grep -q "block_store.*Up"; then
    log_success "Block Store microservice: Running"
else
    log_error "Block Store microservice: Not running"
fi

# Check API if enabled
if docker compose ps | grep -q "jsonrpc.*Up"; then
    log_success "JSON-RPC API: Running"
    
    # Try to query the API
    if command -v curl &> /dev/null; then
        API_RESPONSE=$(curl -s -X POST "http://localhost:${JSONRPC_PORT:-8080}" \
            -H "Content-Type: application/json" \
            -d '{"jsonrpc":"2.0","method":"chain.get_head_info","params":{},"id":1}' \
            --max-time 5 2>/dev/null || echo "")
        
        if [ -n "$API_RESPONSE" ]; then
            if echo "$API_RESPONSE" | grep -q "result"; then
                log_success "API is responding correctly"
            else
                log_warning "API responded but may have errors"
            fi
        else
            log_warning "API did not respond (may still be starting)"
        fi
    fi
fi

echo ""

# Show useful commands
echo -e "${BLUE}Useful Commands:${NC}"
echo "  View live logs:       docker compose logs -f"
echo "  View chain logs:      docker compose logs -f chain"
echo "  View p2p logs:        docker compose logs -f p2p"
echo "  Restart services:     docker compose restart"
echo "  Check disk usage:     du -sh $KOINOS_BASEDIR"
echo ""

echo -e "${GREEN}=====================================================================${NC}"
echo -e "${GREEN}End of monitoring report - $(date)${NC}"
echo -e "${GREEN}=====================================================================${NC}"

