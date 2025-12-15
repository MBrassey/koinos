#!/bin/bash

################################################################################
# Koinos Node Troubleshooting Script
#
# Diagnoses common issues with Koinos node deployments
################################################################################

set -e

# Color codes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

CONFIG_FILE="koinos-deploy-config.ini"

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

log_check() {
    echo -e "${CYAN}[CHECK]${NC} $1"
}

# Load configuration
if [ -f "$CONFIG_FILE" ]; then
    source "$CONFIG_FILE"
else
    log_warning "Configuration file not found, using defaults"
    INSTALL_DIR="$HOME/koinos-node"
    KOINOS_BASEDIR="$HOME/.koinos"
fi

echo ""
echo -e "${CYAN}╔══════════════════════════════════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║                                                                      ║${NC}"
echo -e "${CYAN}║              🔍 KOINOS NODE TROUBLESHOOTING 🔍                       ║${NC}"
echo -e "${CYAN}║                                                                      ║${NC}"
echo -e "${CYAN}╚══════════════════════════════════════════════════════════════════════╝${NC}"
echo ""

# Check 1: System Information
echo -e "${BLUE}═══ System Information ═══${NC}"
echo ""

log_check "Operating System"
if [ -f /etc/os-release ]; then
    . /etc/os-release
    echo "  $NAME $VERSION"
    
    if [[ "$ID" == "ubuntu" ]]; then
        log_success "Running Ubuntu (supported)"
    else
        log_warning "Not running Ubuntu (may work but not officially supported)"
    fi
else
    log_error "Cannot determine OS"
fi

log_check "Kernel Version"
echo "  $(uname -r)"

log_check "Architecture"
echo "  $(uname -m)"

echo ""

# Check 2: Docker
echo -e "${BLUE}═══ Docker Status ═══${NC}"
echo ""

log_check "Docker Installation"
if command -v docker &> /dev/null; then
    log_success "Docker is installed"
    echo "  $(docker --version)"
else
    log_error "Docker is not installed!"
    echo "  Fix: Run ./deploy-koinos.sh to install Docker automatically"
fi

log_check "Docker Service Status"
if systemctl is-active --quiet docker; then
    log_success "Docker service is running"
else
    log_error "Docker service is not running!"
    echo "  Fix: sudo systemctl start docker"
fi

log_check "Docker Daemon Connectivity"
if docker info &> /dev/null; then
    log_success "Can connect to Docker daemon"
else
    log_error "Cannot connect to Docker daemon!"
    echo "  Fix: sudo systemctl restart docker"
    echo "        or add user to docker group: sudo usermod -aG docker \$USER"
fi

log_check "Docker Compose"
if docker compose version &> /dev/null; then
    log_success "Docker Compose is available"
    echo "  $(docker compose version)"
elif command -v docker-compose &> /dev/null; then
    log_success "Docker Compose (standalone) is available"
    echo "  $(docker-compose --version)"
else
    log_error "Docker Compose is not installed!"
    echo "  Fix: Run ./deploy-koinos.sh to install automatically"
fi

echo ""

# Check 3: Installation
echo -e "${BLUE}═══ Koinos Installation ═══${NC}"
echo ""

log_check "Installation Directory"
if [ -d "$INSTALL_DIR" ]; then
    log_success "Found: $INSTALL_DIR"
else
    log_error "Not found: $INSTALL_DIR"
    echo "  Fix: Run ./deploy-koinos.sh to install"
fi

if [ -d "$INSTALL_DIR" ]; then
    log_check "Docker Compose File"
    if [ -f "$INSTALL_DIR/docker-compose.yml" ]; then
        log_success "docker-compose.yml found"
    else
        log_error "docker-compose.yml not found!"
        echo "  Fix: Re-clone repository or run ./deploy-koinos.sh --update"
    fi
    
    log_check "Configuration Files"
    if [ -f "$INSTALL_DIR/.env" ]; then
        log_success ".env file found"
    else
        log_error ".env file not found!"
        echo "  Fix: Run ./deploy-koinos.sh to generate configuration"
    fi
    
    if [ -d "$INSTALL_DIR/config" ]; then
        log_success "config directory found"
    else
        log_error "config directory not found!"
        echo "  Fix: Run ./deploy-koinos.sh to generate configuration"
    fi
fi

log_check "Data Directory"
if [ -d "$KOINOS_BASEDIR" ]; then
    log_success "Found: $KOINOS_BASEDIR"
    
    DISK_USAGE=$(du -sh "$KOINOS_BASEDIR" 2>/dev/null | cut -f1 || echo "Unknown")
    echo "  Size: $DISK_USAGE"
else
    log_warning "Not found: $KOINOS_BASEDIR (will be created on first run)"
fi

echo ""

# Check 4: Resources
echo -e "${BLUE}═══ System Resources ═══${NC}"
echo ""

log_check "Disk Space"
AVAILABLE_SPACE=$(df -BG "$HOME" | tail -1 | awk '{print $4}' | sed 's/G//')
echo "  Available: ${AVAILABLE_SPACE}GB"

if [ "$AVAILABLE_SPACE" -lt 50 ]; then
    log_error "Less than 50GB available!"
    echo "  Warning: Koinos nodes require significant disk space"
    echo "  Recommended: 100GB+ free space"
elif [ "$AVAILABLE_SPACE" -lt 100 ]; then
    log_warning "Less than 100GB available"
    echo "  Recommended: 100GB+ free space for long-term operation"
else
    log_success "Sufficient disk space"
fi

log_check "Memory"
TOTAL_MEM=$(free -g | awk '/^Mem:/{print $2}')
echo "  Total: ${TOTAL_MEM}GB"

if [ "$TOTAL_MEM" -lt 2 ]; then
    log_error "Less than 2GB RAM!"
    echo "  Minimum: 2GB (not recommended)"
    echo "  Recommended: 4GB+"
elif [ "$TOTAL_MEM" -lt 4 ]; then
    log_warning "Less than 4GB RAM"
    echo "  Recommended: 4GB+ for optimal performance"
else
    log_success "Sufficient memory"
fi

log_check "CPU Cores"
CPU_CORES=$(nproc)
echo "  Cores: $CPU_CORES"

if [ "$CPU_CORES" -lt 2 ]; then
    log_warning "Less than 2 CPU cores"
    echo "  Recommended: 2+ cores"
else
    log_success "Sufficient CPU cores"
fi

echo ""

# Check 5: Network
echo -e "${BLUE}═══ Network Configuration ═══${NC}"
echo ""

log_check "Internet Connectivity"
if ping -c 1 8.8.8.8 &> /dev/null; then
    log_success "Can reach internet"
else
    log_error "No internet connectivity!"
    echo "  Fix: Check network connection"
fi

log_check "DNS Resolution"
if host github.com &> /dev/null; then
    log_success "DNS working"
else
    log_error "DNS resolution failed!"
    echo "  Fix: Check /etc/resolv.conf"
fi

if [ -f "$CONFIG_FILE" ]; then
    log_check "P2P Port ($P2P_PORT)"
    if command -v nc &> /dev/null; then
        if nc -z -w5 localhost "$P2P_PORT" 2>/dev/null; then
            log_success "Port $P2P_PORT is open"
        else
            log_warning "Port $P2P_PORT is not accessible (may be normal if node not started)"
        fi
    else
        log_warning "Cannot check port (netcat not installed)"
    fi
fi

log_check "Firewall Status"
if command -v ufw &> /dev/null; then
    if sudo ufw status | grep -q "Status: active"; then
        log_info "UFW firewall is active"
        
        if [ -f "$CONFIG_FILE" ] && sudo ufw status | grep -q "$P2P_PORT"; then
            log_success "P2P port $P2P_PORT is allowed in firewall"
        else
            log_warning "P2P port may not be allowed in firewall"
            echo "  Fix: sudo ufw allow $P2P_PORT/tcp"
        fi
    else
        log_info "UFW firewall is not active"
    fi
else
    log_info "UFW not installed (may be using different firewall)"
fi

echo ""

# Check 6: Docker Containers
if [ -d "$INSTALL_DIR" ]; then
    echo -e "${BLUE}═══ Docker Containers ═══${NC}"
    echo ""
    
    cd "$INSTALL_DIR"
    
    log_check "Container Status"
    if docker compose ps &> /dev/null; then
        RUNNING=$(docker compose ps --services --filter "status=running" | grep -v '^$' | wc -l)
        TOTAL=$(docker compose ps --services | wc -l)
        
        if [ "$RUNNING" -eq "$TOTAL" ] && [ "$TOTAL" -gt 0 ]; then
            log_success "All containers running ($RUNNING/$TOTAL)"
        elif [ "$RUNNING" -gt 0 ]; then
            log_warning "Some containers not running ($RUNNING/$TOTAL)"
            echo "  Fix: docker compose logs [service-name]"
        else
            log_error "No containers running!"
            echo "  Fix: ./deploy-koinos.sh --start"
        fi
        
        echo ""
        docker compose ps --format "table {{.Name}}\t{{.Status}}"
    else
        log_warning "Cannot check container status (node may not be deployed)"
    fi
    
    echo ""
    
    log_check "Recent Errors in Logs"
    ERROR_COUNT=$(docker compose logs --tail 100 2>/dev/null | grep -i error | wc -l)
    
    if [ "$ERROR_COUNT" -eq 0 ]; then
        log_success "No recent errors in logs"
    else
        log_warning "Found $ERROR_COUNT error messages in recent logs"
        echo "  Check with: docker compose logs --tail 50"
        echo ""
        echo "  Recent errors:"
        docker compose logs --tail 100 2>/dev/null | grep -i error | tail -5 | sed 's/^/    /'
    fi
    
    echo ""
    
    log_check "Blockchain Sync Status"
    CHAIN_LOG=$(docker compose logs --tail 50 chain 2>/dev/null || echo "")
    
    if echo "$CHAIN_LOG" | grep -q "Block applied"; then
        BLOCK_HEIGHT=$(echo "$CHAIN_LOG" | grep -oP 'Height: \K[0-9]+' | tail -1)
        log_success "Node is synced or syncing (Height: $BLOCK_HEIGHT)"
    elif echo "$CHAIN_LOG" | grep -q "Sync progress"; then
        BLOCK_HEIGHT=$(echo "$CHAIN_LOG" | grep -oP 'Height: \K[0-9]+' | tail -1)
        log_info "Node is syncing (Height: $BLOCK_HEIGHT)"
    else
        log_warning "Cannot determine sync status"
        echo "  Check with: docker compose logs chain"
    fi
    
    echo ""
    
    log_check "P2P Peer Connections"
    P2P_LOG=$(docker compose logs --tail 50 p2p 2>/dev/null || echo "")
    
    if echo "$P2P_LOG" | grep -q "Connected peers"; then
        PEER_COUNT=$(echo "$P2P_LOG" | grep -A 10 "Connected peers:" | grep -c "/ip4/" || echo "0")
        
        if [ "$PEER_COUNT" -gt 0 ]; then
            log_success "Connected to $PEER_COUNT peer(s)"
        else
            log_error "No peers connected!"
            echo "  Possible causes:"
            echo "    - P2P port not accessible from internet"
            echo "    - Firewall blocking connections"
            echo "    - Network issues"
            echo "  Fix: Check firewall and port forwarding"
        fi
    else
        log_warning "Cannot determine peer status"
    fi
fi

echo ""

# Check 7: Common Issues
echo -e "${BLUE}═══ Common Issues ═══${NC}"
echo ""

log_check "Docker Permissions"
if groups | grep -q docker; then
    log_success "User is in docker group"
else
    log_warning "User is not in docker group"
    echo "  Fix: sudo usermod -aG docker \$USER"
    echo "       Then log out and back in"
fi

log_check "SELinux"
if command -v getenforce &> /dev/null; then
    SELINUX_STATUS=$(getenforce)
    if [ "$SELINUX_STATUS" = "Enforcing" ]; then
        log_warning "SELinux is enforcing (may cause issues)"
        echo "  If experiencing problems, consider setting to permissive"
    else
        log_info "SELinux is $SELINUX_STATUS"
    fi
fi

log_check "System Logs"
ERROR_COUNT=$(journalctl -u docker -n 100 --no-pager 2>/dev/null | grep -i error | wc -l || echo "0")
if [ "$ERROR_COUNT" -gt 5 ]; then
    log_warning "Found $ERROR_COUNT errors in Docker service logs"
    echo "  Check with: sudo journalctl -u docker -n 100"
fi

echo ""

# Summary
echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${CYAN}  Troubleshooting Summary${NC}"
echo -e "${CYAN}═══════════════════════════════════════════════════════════════${NC}"
echo ""

# Count issues
CRITICAL_ISSUES=0
WARNINGS=0

# Re-run key checks silently
command -v docker &> /dev/null || ((CRITICAL_ISSUES++))
systemctl is-active --quiet docker || ((CRITICAL_ISSUES++))
docker info &> /dev/null || ((CRITICAL_ISSUES++))
[ -d "$INSTALL_DIR" ] || ((CRITICAL_ISSUES++))

[ "$AVAILABLE_SPACE" -lt 50 ] && ((WARNINGS++))
[ "$TOTAL_MEM" -lt 4 ] && ((WARNINGS++))

if [ "$CRITICAL_ISSUES" -eq 0 ]; then
    log_success "No critical issues found"
else
    log_error "Found $CRITICAL_ISSUES critical issue(s) that need to be fixed"
fi

if [ "$WARNINGS" -eq 0 ]; then
    log_success "No warnings"
else
    log_warning "Found $WARNINGS warning(s) that should be addressed"
fi

echo ""
echo -e "${BLUE}Useful Commands:${NC}"
echo "  View all logs:        docker compose logs -f"
echo "  View specific service: docker compose logs -f chain"
echo "  Restart services:     docker compose restart"
echo "  Check status:         ./deploy-koinos.sh --status"
echo "  Full monitoring:      ./koinos-monitor.sh"
echo ""
echo -e "${BLUE}For more help:${NC}"
echo "  Documentation: https://docs.koinos.io/"
echo "  Discord: https://discord.gg/koinos"
echo "  GitHub Issues: https://github.com/koinos/koinos/issues"
echo ""

