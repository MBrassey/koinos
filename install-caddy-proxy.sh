#!/bin/bash

################################################################################
# Caddy Reverse Proxy Installer for Koinos Metrics
#
# Installs Caddy and configures SSL-terminated reverse proxy for Grafana
################################################################################

set -e

# Color codes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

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

log_header() {
    echo ""
    echo -e "${GREEN}=====================================================================${NC}"
    echo -e "${GREEN}$1${NC}"
    echo -e "${GREEN}=====================================================================${NC}"
    echo ""
}

# Configuration
DOMAIN="${1:-koinos.brassey.io}"
GRAFANA_PORT="3001"
EMAIL="${2:-matt@brassey.io}"

# Handle uninstall
if [ "$1" = "--uninstall" ]; then
    log_header "Uninstalling Caddy"
    
    log_warning "This will remove Caddy and its configuration"
    read -p "Continue? (y/N) " -n 1 -r
    echo
    
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_info "Uninstall cancelled"
        exit 0
    fi
    
    log_info "Stopping Caddy..."
    sudo systemctl stop caddy
    sudo systemctl disable caddy
    
    log_info "Removing Caddy..."
    sudo apt remove -y caddy
    sudo apt autoremove -y
    
    log_info "Removing configuration..."
    sudo rm -f /etc/caddy/Caddyfile
    sudo rm -rf /var/log/caddy
    
    log_success "Caddy uninstalled"
    exit 0
fi

# Show help
if [ "$1" = "--help" ] || [ "$1" = "-h" ]; then
    cat << EOF
Caddy Reverse Proxy Installer for Koinos Metrics

Usage: ./install-caddy-proxy.sh [domain] [email]
       ./install-caddy-proxy.sh --uninstall

Arguments:
    domain       Domain name for SSL certificate (default: koinos.brassey.io)
    email        Email for Let's Encrypt notifications (default: matt@brassey.io)
    --uninstall  Remove Caddy and configuration

Examples:
    ./install-caddy-proxy.sh
    ./install-caddy-proxy.sh koinos.brassey.io matt@brassey.io
    ./install-caddy-proxy.sh --uninstall

This will:
    - Install Caddy web server
    - Configure automatic SSL/TLS with Let's Encrypt
    - Proxy https://$DOMAIN to Grafana (localhost:3000)
    - Enable HTTP/2 and security headers

Prerequisites:
    - Domain DNS A record pointing to this server's IP
    - Port 80 and 443 open in firewall
    - Grafana running on localhost:3001

EOF
    exit 0
fi

log_header "Caddy Reverse Proxy Installation"

log_info "Configuration:"
log_info "  Domain: $DOMAIN"
log_info "  Email: $EMAIL"
log_info "  Backend: localhost:$GRAFANA_PORT (Grafana)"

# Check if running as root
if [ "$EUID" -eq 0 ]; then
    log_error "Do not run as root. Run as normal user with sudo access."
    exit 1
fi

# Check if Caddy is already installed
if command -v caddy &> /dev/null; then
    log_info "Caddy already installed: $(caddy version)"
    read -p "Reinstall/update Caddy? (y/N) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_info "Skipping Caddy installation"
        SKIP_INSTALL=true
    fi
fi

# Install Caddy
if [ "$SKIP_INSTALL" != "true" ]; then
    log_header "Installing Caddy"
    
    log_info "Adding Caddy repository..."
    sudo apt update
    sudo apt install -y debian-keyring debian-archive-keyring apt-transport-https curl
    
    curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | sudo gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
    curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | sudo tee /etc/apt/sources.list.d/caddy-stable.list
    
    log_info "Installing Caddy..."
    sudo apt update
    sudo apt install -y caddy
    
    log_success "Caddy installed: $(caddy version)"
fi

# Check if Grafana is running
log_header "Checking Prerequisites"

if curl -s http://localhost:$GRAFANA_PORT/api/health &> /dev/null; then
    log_success "Grafana is running on localhost:$GRAFANA_PORT"
else
    log_warning "Grafana does not appear to be running on localhost:$GRAFANA_PORT"
    log_warning "Install metrics first: ./install-metrics.sh"
    read -p "Continue anyway? (y/N) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        exit 1
    fi
fi

# Check DNS
log_info "Checking DNS for $DOMAIN..."
if host "$DOMAIN" &> /dev/null; then
    SERVER_IP=$(curl -s http://checkip.amazonaws.com || curl -s http://ifconfig.me)
    DOMAIN_IP=$(dig +short "$DOMAIN" | head -n1)
    
    if [ "$DOMAIN_IP" = "$SERVER_IP" ]; then
        log_success "DNS configured correctly: $DOMAIN -> $SERVER_IP"
    else
        log_warning "DNS mismatch:"
        log_warning "  Domain resolves to: $DOMAIN_IP"
        log_warning "  Server IP: $SERVER_IP"
        log_warning "SSL certificate may fail if DNS is incorrect"
    fi
else
    log_warning "Could not resolve $DOMAIN"
    log_warning "Ensure DNS A record points to this server"
fi

# Configure firewall
log_header "Configuring Firewall"

if command -v ufw &> /dev/null; then
    log_info "Opening ports 80 (HTTP) and 443 (HTTPS)..."
    sudo ufw allow 80/tcp comment 'Caddy HTTP'
    sudo ufw allow 443/tcp comment 'Caddy HTTPS'
    log_success "Firewall rules added"
else
    log_warning "UFW not found. Ensure ports 80 and 443 are open."
fi

# Create Caddyfile
log_header "Configuring Caddy"

log_info "Creating Caddyfile..."

sudo tee /etc/caddy/Caddyfile > /dev/null << EOF
# Caddy configuration for Koinos Grafana
# Generated: $(date)

$DOMAIN {
    tls $EMAIL
    
    header {
        Strict-Transport-Security "max-age=31536000; includeSubDomains; preload"
        X-Content-Type-Options "nosniff"
        X-XSS-Protection "1; mode=block"
        X-Frame-Options "DENY"
        Referrer-Policy "strict-origin-when-cross-origin"
        -Server
    }
    
    # Redirect homepage to dashboard with kiosk mode
    @homepage path /
    redir @homepage /d/koinos-node?kiosk permanent
    
    reverse_proxy localhost:$GRAFANA_PORT {
        header_up Host {host}
        header_up X-Real-IP {remote_host}
        header_up X-Forwarded-For {remote_host}
        header_up X-Forwarded-Proto {scheme}
        
        health_uri /api/health
        health_interval 10s
        health_timeout 5s
    }
}

# Redirect www to non-www (optional)
www.$DOMAIN {
    redir https://$DOMAIN{uri} permanent
}
EOF

log_success "Caddyfile created at /etc/caddy/Caddyfile"

# Validate Caddyfile
log_info "Validating Caddyfile..."
if sudo caddy validate --config /etc/caddy/Caddyfile; then
    log_success "Caddyfile is valid"
else
    log_error "Caddyfile validation failed"
    exit 1
fi

# Restart Caddy
log_header "Starting Caddy"

log_info "Restarting Caddy service..."
sudo systemctl restart caddy

# Wait for Caddy to start
sleep 2

# Check Caddy status
if sudo systemctl is-active --quiet caddy; then
    log_success "Caddy is running"
else
    log_error "Caddy failed to start"
    log_info "Check logs: sudo journalctl -u caddy -n 50"
    exit 1
fi

# Enable Caddy to start on boot
sudo systemctl enable caddy

log_success "Caddy enabled for automatic start on boot"

# Test SSL certificate
log_header "SSL Certificate"

log_info "Caddy is obtaining SSL certificate from Let's Encrypt..."
log_info "This may take a few moments..."

sleep 5

# Check certificate
if sudo caddy list-modules | grep -q tls; then
    log_success "TLS module loaded"
fi

log_header "Installation Complete"

cat << EOF
Caddy reverse proxy is now configured!

Access Grafana:
  https://$DOMAIN

The SSL certificate will be automatically obtained from Let's Encrypt.
Initial certificate generation may take 30-60 seconds.

Grafana Access:
  URL:      https://$DOMAIN
  Auth:     Disabled (anonymous access enabled)

Caddy Management:
  Status:       sudo systemctl status caddy
  Restart:      sudo systemctl restart caddy
  Logs:         sudo journalctl -u caddy -f
  Config:       /etc/caddy/Caddyfile

Test SSL:
  curl -I https://$DOMAIN
  
SSL Grade Check:
  https://www.ssllabs.com/ssltest/analyze.html?d=$DOMAIN

Troubleshooting:
  - Ensure DNS points to this server
  - Ensure ports 80/443 are open
  - Check Caddy logs: sudo journalctl -u caddy -n 50
  - Verify Grafana is running: curl http://localhost:3000/api/health

Security Notes:
  - SSL/TLS automatically managed by Caddy
  - Certificates auto-renew before expiration
  - HTTP automatically redirects to HTTPS
  - Security headers enabled
  - Anonymous Grafana access enabled (read-only dashboards)

EOF

log_info "Testing connection..."

if curl -k -I "https://$DOMAIN" &> /dev/null; then
    log_success "Successfully connected to https://$DOMAIN"
else
    log_warning "Could not connect to https://$DOMAIN"
    log_warning "Check DNS and wait for certificate generation"
fi

