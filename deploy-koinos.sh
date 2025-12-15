#!/bin/bash

################################################################################
# Koinos Node Deployment Automation Script
# 
# This script automates the deployment of a Koinos blockchain node on Ubuntu 24.04
# 
# Usage: ./deploy-koinos.sh [options]
#   Options:
#     --config FILE    Use alternative config file (default: koinos-deploy-config.ini)
#     --uninstall      Uninstall and remove all Koinos services
#     --update         Update an existing installation
#     --start          Start the Koinos node
#     --stop           Stop the Koinos node
#     --restart        Restart the Koinos node
#     --status         Show node status
#     --logs           Show node logs
#     --backup         Backup blockchain data
#     --help           Show this help message
################################################################################

# Note: Not using 'set -e' to allow idempotent re-runs
# Individual commands check for errors as needed

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Default config file
CONFIG_FILE="koinos-deploy-config.ini"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Logging functions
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

# Show help message
show_help() {
    cat << EOF
Koinos Node Deployment Automation Script

Usage: ./deploy-koinos.sh [options]

Options:
    --config FILE    Use alternative config file (default: koinos-deploy-config.ini)
    --uninstall      Uninstall and remove all Koinos services
    --update         Update an existing installation
    --start          Start the Koinos node
    --stop           Stop the Koinos node
    --restart        Restart the Koinos node
    --status         Show node status
    --logs           Show node logs (follow mode)
    --logs-tail N    Show last N lines of logs
    --backup         Backup blockchain data
    --help           Show this help message

Examples:
    # Deploy a new node with default config
    ./deploy-koinos.sh

    # Deploy with custom config
    ./deploy-koinos.sh --config my-config.ini

    # Check node status
    ./deploy-koinos.sh --status

    # View logs
    ./deploy-koinos.sh --logs

    # Stop the node
    ./deploy-koinos.sh --stop

    # Update existing installation
    ./deploy-koinos.sh --update

EOF
    exit 0
}

# Parse command line arguments
ACTION="deploy"
LOGS_TAIL="50"

while [[ $# -gt 0 ]]; do
    case $1 in
        --config)
            CONFIG_FILE="$2"
            shift 2
            ;;
        --uninstall)
            ACTION="uninstall"
            shift
            ;;
        --update)
            ACTION="update"
            shift
            ;;
        --start)
            ACTION="start"
            shift
            ;;
        --stop)
            ACTION="stop"
            shift
            ;;
        --restart)
            ACTION="restart"
            shift
            ;;
        --status)
            ACTION="status"
            shift
            ;;
        --logs)
            ACTION="logs"
            shift
            ;;
        --logs-tail)
            ACTION="logs"
            LOGS_TAIL="$2"
            shift 2
            ;;
        --backup)
            ACTION="backup"
            shift
            ;;
        --help)
            show_help
            ;;
        *)
            log_error "Unknown option: $1"
            show_help
            ;;
    esac
done

# Load configuration
load_config() {
    if [ ! -f "$CONFIG_FILE" ]; then
        log_error "Configuration file not found: $CONFIG_FILE"
        
        if [ -f "koinos-deploy-config.ini.example" ]; then
            log_info "Copy the example configuration to get started:"
            log_info "  cp koinos-deploy-config.ini.example koinos-deploy-config.ini"
            log_info "  nano koinos-deploy-config.ini    # Edit as needed"
            log_info "  ./deploy-koinos.sh"
        else
            log_info "Please create a configuration file or run with --config option"
        fi
        exit 1
    fi
    
    log_info "Loading configuration from: $CONFIG_FILE"
    source "$CONFIG_FILE"
    
    # Validate required configuration
    if [ -z "$NETWORK" ] || [ -z "$KOINOS_BASEDIR" ] || [ -z "$INSTALL_DIR" ]; then
        log_error "Required configuration values missing!"
        log_error "Please ensure NETWORK, KOINOS_BASEDIR, and INSTALL_DIR are set"
        return 1
    fi
    
    log_success "Configuration loaded successfully"
}

# Check if running as root
check_root() {
    if [ "$EUID" -eq 0 ]; then
        log_warning "Running as root is not recommended"
        read -p "Continue anyway? (y/N) " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            exit 1
        fi
    fi
}

# Check system requirements
check_requirements() {
    log_header "Checking System Requirements"
    
    # Check OS
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        log_info "Operating System: $NAME $VERSION"
        
        if [[ "$ID" != "ubuntu" ]] && [[ "$ID" != "debian" ]]; then
            log_warning "This script is optimized for Ubuntu 24.04. Your OS: $NAME"
            log_warning "Continuing anyway, but some features may not work correctly"
        fi
    fi
    
    # Check disk space (minimum 100GB recommended)
    AVAILABLE_SPACE=$(df -BG "$HOME" | tail -1 | awk '{print $4}' | sed 's/G//')
    log_info "Available disk space: ${AVAILABLE_SPACE}GB"
    
    if [ "$AVAILABLE_SPACE" -lt 100 ]; then
        log_warning "Less than 100GB available. Koinos nodes require significant disk space."
        log_warning "Current available: ${AVAILABLE_SPACE}GB"
    fi
    
    # Check memory (minimum 4GB recommended)
    TOTAL_MEM=$(free -g | awk '/^Mem:/{print $2}')
    log_info "Total memory: ${TOTAL_MEM}GB"
    
    if [ "$TOTAL_MEM" -lt 4 ]; then
        log_warning "Less than 4GB RAM detected. Performance may be degraded."
    fi
    
    log_success "System requirements check complete"
}

# Install Docker
install_docker() {
    if command -v docker &> /dev/null; then
        DOCKER_VERSION=$(docker --version)
        log_info "Docker already installed: $DOCKER_VERSION"
        
        # Ensure Docker service is running
        if ! systemctl is-active --quiet docker; then
            log_info "Starting Docker service..."
            sudo systemctl start docker || {
                log_warning "Could not start Docker service"
            }
        fi
        return 0
    fi
    
    if [ "$AUTO_INSTALL_DOCKER" != "true" ]; then
        log_error "Docker is not installed and AUTO_INSTALL_DOCKER is not enabled"
        return 1
    fi
    
    log_header "Installing Docker"
    
    # Update package list
    if [ "$UPDATE_SYSTEM" = "true" ]; then
        log_info "Updating system packages..."
        sudo apt-get update || {
            log_warning "apt update failed, continuing anyway..."
        }
    fi
    
    # Install prerequisites
    log_info "Installing prerequisites..."
    sudo apt-get install -y \
        ca-certificates \
        curl \
        gnupg \
        lsb-release || {
        log_warning "Some prerequisites may not have installed"
    }
    
    # Add Docker's official GPG key
    log_info "Adding Docker GPG key..."
    sudo mkdir -p /etc/apt/keyrings
    if [ -f "/etc/apt/keyrings/docker.gpg" ]; then
        log_info "Docker GPG key already exists"
    else
        curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg || {
            log_error "Failed to add Docker GPG key"
            return 1
        }
    fi
    
    # Set up Docker repository
    log_info "Adding Docker repository..."
    if [ -f "/etc/apt/sources.list.d/docker.list" ]; then
        log_info "Docker repository already configured"
    else
        echo \
          "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
          $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null || {
            log_error "Failed to add Docker repository"
            return 1
        }
    fi
    
    # Install Docker Engine
    log_info "Installing Docker Engine..."
    sudo apt-get update || log_warning "apt update failed"
    sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin || {
        log_error "Failed to install Docker"
        return 1
    }
    
    # Start and enable Docker
    sudo systemctl start docker || log_warning "Could not start Docker service"
    sudo systemctl enable docker || log_warning "Could not enable Docker service"
    
    # Add user to docker group
    if [ "$ADD_USER_TO_DOCKER_GROUP" = "true" ]; then
        # Check if user is already in docker group
        if groups "$USER" | grep -q docker; then
            log_info "User already in docker group"
        else
            log_info "Adding current user to docker group..."
            sudo usermod -aG docker "$USER" || {
                log_warning "Could not add user to docker group"
            }
            log_warning "Group membership updated - will be active after logout/login"
        fi
    fi
    
    log_success "Docker installed successfully"
    log_info "Note: Docker group membership active after next login"
    log_info "Script will use sudo for Docker commands in this session"
}

# Install Docker Compose (if needed)
install_docker_compose() {
    # Check if docker compose plugin is available
    if docker compose version &> /dev/null; then
        COMPOSE_VERSION=$(docker compose version)
        log_info "Docker Compose already available: $COMPOSE_VERSION"
        return 0
    fi
    
    # Check for standalone docker-compose
    if command -v docker-compose &> /dev/null; then
        COMPOSE_VERSION=$(docker-compose --version)
        log_info "Docker Compose already installed: $COMPOSE_VERSION"
        return 0
    fi
    
    if [ "$AUTO_INSTALL_COMPOSE" != "true" ]; then
        log_error "Docker Compose is not installed and AUTO_INSTALL_COMPOSE is not enabled"
        return 1
    fi
    
    log_header "Installing Docker Compose"
    if sudo apt-get install -y docker-compose-plugin; then
        log_success "Docker Compose installed successfully"
    else
        log_error "Failed to install Docker Compose"
        return 1
    fi
}

# Clone or update Koinos repository
setup_repository() {
    log_header "Setting Up Koinos Repository"
    
    if [ -d "$INSTALL_DIR" ]; then
        log_info "Directory exists: $INSTALL_DIR"
        
        # Check if it's a git repository
        if [ -d "$INSTALL_DIR/.git" ]; then
            if [ "$ACTION" = "update" ] || [ "$ACTION" = "deploy" ]; then
                log_info "Pulling latest changes..."
                cd "$INSTALL_DIR"
                git pull origin master 2>/dev/null || git pull origin main 2>/dev/null || {
                    log_warning "Could not pull updates (repository may have local changes)"
                    log_info "Continuing with existing repository..."
                }
            fi
        else
            log_warning "Directory exists but is not a git repository"
            log_info "Continuing with existing directory..."
        fi
    else
        log_info "Cloning Koinos repository..."
        if git clone https://github.com/koinos/koinos.git "$INSTALL_DIR"; then
            log_success "Repository cloned successfully"
        else
            log_error "Failed to clone repository"
            return 1
        fi
    fi
    
    cd "$INSTALL_DIR" || {
        log_error "Cannot access installation directory: $INSTALL_DIR"
        return 1
    }
    
    log_success "Repository ready"
}

# Generate Docker Compose profile string
generate_compose_profile() {
    local profile=""
    
    case "$NODE_PROFILE" in
        minimal)
            profile=""
            ;;
        api)
            profile="api"
            ;;
        block_producer)
            profile="block_producer"
            ;;
        full)
            profile="all"
            ;;
        custom)
            # Build custom profile
            local services=()
            [ "$ENABLE_BLOCK_PRODUCER" = "true" ] && services+=("block_producer")
            [ "$ENABLE_JSONRPC" = "true" ] && services+=("jsonrpc")
            [ "$ENABLE_GRPC" = "true" ] && services+=("grpc")
            [ "$ENABLE_TRANSACTION_STORE" = "true" ] && services+=("transaction_store")
            [ "$ENABLE_CONTRACT_META_STORE" = "true" ] && services+=("contract_meta_store")
            [ "$ENABLE_ACCOUNT_HISTORY" = "true" ] && services+=("account_history")
            
            # Join array with commas
            profile=$(IFS=,; echo "${services[*]}")
            ;;
        *)
            log_error "Unknown NODE_PROFILE: $NODE_PROFILE"
            exit 1
            ;;
    esac
    
    echo "$profile"
}

# Configure the node
configure_node() {
    log_header "Configuring Koinos Node"
    
    cd "$INSTALL_DIR" || {
        log_error "Cannot access installation directory: $INSTALL_DIR"
        return 1
    }
    
    # Select correct config directory based on network
    if [ "$NETWORK" = "testnet" ] || [ "$NETWORK" = "harbinger" ]; then
        log_info "Configuring for Harbinger testnet..."
        
        if [ -d "harbinger" ]; then
            # Only copy if config doesn't exist or force update
            if [ ! -d "config" ]; then
                cp -r harbinger/config-example config 2>/dev/null || {
                    log_warning "Could not copy harbinger config-example"
                }
            else
                log_info "Config directory exists, preserving existing configuration"
            fi
        else
            log_warning "Harbinger directory not found, using mainnet config"
            if [ ! -d "config" ] && [ -d "config-example" ]; then
                cp -r config-example config 2>/dev/null || true
            fi
        fi
    else
        log_info "Configuring for mainnet..."
        if [ ! -d "config" ] && [ -d "config-example" ]; then
            cp -r config-example config 2>/dev/null || {
                log_warning "Could not copy config-example, may need manual configuration"
            }
        else
            log_info "Config directory exists, preserving existing configuration"
        fi
    fi
    
    # Generate .env file
    log_info "Generating .env configuration..."
    
    cat > .env << EOF
# Generated by Koinos Deployment Script
# Network: $NETWORK
# Profile: $NODE_PROFILE
# Generated: $(date)

# Base directory
BASEDIR=$KOINOS_BASEDIR

# Network bindings
AMQP_INTERFACE=$AMQP_INTERFACE
AMQP_PORT=$AMQP_PORT
AMQP_ADMIN_INTERFACE=$AMQP_ADMIN_INTERFACE
AMQP_ADMIN_PORT=$AMQP_ADMIN_PORT

P2P_INTERFACE=$P2P_INTERFACE
P2P_PORT=$P2P_PORT

JSONRPC_INTERFACE=$JSONRPC_INTERFACE
JSONRPC_PORT=$JSONRPC_PORT

GRPC_INTERFACE=$GRPC_INTERFACE
GRPC_PORT=$GRPC_PORT

# Docker Compose profiles
COMPOSE_PROFILES=$(generate_compose_profile)

# Microservice versions
ACCOUNT_HISTORY_TAG=$ACCOUNT_HISTORY_TAG
BLOCK_PRODUCER_TAG=$BLOCK_PRODUCER_TAG
BLOCK_STORE_TAG=$BLOCK_STORE_TAG
CHAIN_TAG=$CHAIN_TAG
CONTRACT_META_STORE_TAG=$CONTRACT_META_STORE_TAG
GRPC_TAG=$GRPC_TAG
JSONRPC_TAG=$JSONRPC_TAG
MEMPOOL_TAG=$MEMPOOL_TAG
P2P_TAG=$P2P_TAG
TRANSACTION_STORE_TAG=$TRANSACTION_STORE_TAG
EOF
    
    # Update config.yml if it exists
    if [ -f "config/config.yml" ]; then
        log_info "Updating config.yml..."
        
        # Update log level
        sed -i "s/log-level: .*/log-level: $LOG_LEVEL/" config/config.yml
        
        # Update fork algorithm if specified
        if grep -q "fork-algorithm:" config/config.yml; then
            sed -i "s/fork-algorithm: .*/fork-algorithm: $FORK_ALGORITHM/" config/config.yml
        fi
        
        # Update worker jobs if specified
        if [ "$WORKER_JOBS" != "0" ]; then
            sed -i "s/jobs: .*/jobs: $WORKER_JOBS/" config/config.yml
        fi
        
        # Update instance ID if specified
        if [ -n "$INSTANCE_ID" ]; then
            sed -i "s/instance-id: .*/instance-id: $INSTANCE_ID/" config/config.yml
        fi
        
        # Update read compute bandwidth limit
        if grep -q "read-compute-bandwidth-limit:" config/config.yml; then
            sed -i "s/read-compute-bandwidth-limit: .*/read-compute-bandwidth-limit: $READ_COMPUTE_BANDWIDTH_LIMIT/" config/config.yml
        fi
    fi
    
    # Configure block producer if enabled
    if [[ "$NODE_PROFILE" == "block_producer" ]] || [[ "$NODE_PROFILE" == "full" ]] || [[ "$ENABLE_BLOCK_PRODUCER" == "true" ]]; then
        if [ -n "$BLOCK_PRODUCER_PRIVATE_KEY" ]; then
            log_info "Configuring block producer..."
            
            # Create block producer config if it doesn't exist
            mkdir -p config
            
            # Note: The actual block producer configuration depends on the Koinos version
            # Users may need to manually configure this in config/config.yml
            log_warning "Block producer private key detected"
            log_warning "Please ensure your private key is properly configured in config/config.yml"
            log_warning "See: https://docs.koinos.io/validators/guides/block-production/"
        else
            log_warning "Block producer enabled but no private key configured"
            log_warning "You must configure the private key manually after deployment"
            log_warning "See: https://docs.koinos.io/validators/guides/block-production/"
        fi
    fi
    
    # Create base directory
    log_info "Creating base directory: $KOINOS_BASEDIR"
    if mkdir -p "$KOINOS_BASEDIR"; then
        log_success "Base directory ready: $KOINOS_BASEDIR"
    else
        log_error "Failed to create base directory"
        return 1
    fi
    
    log_success "Node configuration complete"
}

# Configure firewall
configure_firewall() {
    if [ "$CONFIGURE_FIREWALL" != "true" ]; then
        return 0
    fi
    
    log_header "Configuring Firewall"
    
    if ! command -v ufw &> /dev/null; then
        log_warning "UFW not installed, skipping firewall configuration"
        return 0
    fi
    
    log_info "Configuring UFW firewall rules..."
    
    # Allow SSH
    if [ "$ALLOW_SSH" = "true" ]; then
        sudo ufw allow "$SSH_PORT/tcp" comment 'SSH'
    fi
    
    # Allow P2P
    sudo ufw allow "$P2P_PORT/tcp" comment 'Koinos P2P'
    
    # Allow JSON-RPC if enabled
    if [[ "$NODE_PROFILE" == "api" ]] || [[ "$NODE_PROFILE" == "full" ]] || [[ "$ENABLE_JSONRPC" == "true" ]]; then
        sudo ufw allow "$JSONRPC_PORT/tcp" comment 'Koinos JSON-RPC'
    fi
    
    # Allow gRPC if enabled
    if [[ "$NODE_PROFILE" == "api" ]] || [[ "$NODE_PROFILE" == "full" ]] || [[ "$ENABLE_GRPC" == "true" ]]; then
        sudo ufw allow "$GRPC_PORT/tcp" comment 'Koinos gRPC'
    fi
    
    # Enable firewall
    sudo ufw --force enable
    
    log_success "Firewall configured"
}

# Check Docker access and use sudo if needed
docker_cmd() {
    if docker info &> /dev/null 2>&1; then
        docker "$@"
    else
        log_info "Using sudo for Docker commands (group membership not yet active)"
        sudo docker "$@"
    fi
}

# Deploy the node
deploy_node() {
    log_header "Deploying Koinos Node"
    
    cd "$INSTALL_DIR" || {
        log_error "Cannot access installation directory: $INSTALL_DIR"
        return 1
    }
    
    # Check if docker-compose.yml exists
    if [ ! -f "docker-compose.yml" ]; then
        log_error "docker-compose.yml not found in $INSTALL_DIR"
        log_error "Repository may be incomplete. Try removing $INSTALL_DIR and re-running."
        return 1
    fi
    
    # Pull latest images
    log_info "Pulling Docker images..."
    if ! docker_cmd compose pull; then
        log_warning "Failed to pull some images, continuing with existing images..."
    fi
    
    # Start services
    log_info "Starting Koinos services..."
    
    COMPOSE_PROFILE=$(generate_compose_profile)
    
    if [ -n "$COMPOSE_PROFILE" ]; then
        log_info "Using profile: $COMPOSE_PROFILE"
        if docker_cmd compose --profile "$COMPOSE_PROFILE" up -d; then
            log_success "Koinos node deployed successfully!"
        else
            log_error "Failed to start services"
            log_info "Check logs with: docker_cmd compose logs"
            return 1
        fi
    else
        log_info "Starting minimal services (no profile)"
        if docker_cmd compose up -d; then
            log_success "Koinos node deployed successfully!"
        else
            log_error "Failed to start services"
            log_info "Check logs with: docker_cmd compose logs"
            return 1
        fi
    fi
    
    # Show status
    echo ""
    show_status
    
    # Show next steps
    show_next_steps
}

# Start node
start_node() {
    log_header "Starting Koinos Node"
    
    cd "$INSTALL_DIR"
    
    COMPOSE_PROFILE=$(generate_compose_profile)
    
    if [ -n "$COMPOSE_PROFILE" ]; then
        docker_cmd compose --profile "$COMPOSE_PROFILE" start
    else
        docker_cmd compose start
    fi
    
    log_success "Koinos node started"
    show_status
}

# Stop node
stop_node() {
    log_header "Stopping Koinos Node"
    
    cd "$INSTALL_DIR"
    docker_cmd compose stop
    
    log_success "Koinos node stopped"
}

# Restart node
restart_node() {
    log_header "Restarting Koinos Node"
    
    stop_node
    sleep 3
    start_node
}

# Show node status
show_status() {
    log_header "Koinos Node Status"
    
    cd "$INSTALL_DIR"
    docker_cmd compose ps
    
    echo ""
    log_info "To view logs, run: ./deploy-koinos.sh --logs"
    log_info "To follow logs, run: docker compose logs -f"
}

# Show logs
show_logs() {
    cd "$INSTALL_DIR"
    
    if [ "$LOGS_TAIL" = "follow" ]; then
        docker_cmd compose logs --tail 50 --follow
    else
        docker_cmd compose logs --tail "$LOGS_TAIL" --follow
    fi
}

# Backup blockchain data
backup_data() {
    log_header "Backing Up Blockchain Data"
    
    if [ ! -d "$KOINOS_BASEDIR" ]; then
        log_error "Base directory not found: $KOINOS_BASEDIR"
        exit 1
    fi
    
    mkdir -p "$BACKUP_DIR"
    
    BACKUP_NAME="koinos-backup-$(date +%Y%m%d-%H%M%S).tar.gz"
    BACKUP_PATH="$BACKUP_DIR/$BACKUP_NAME"
    
    log_info "Creating backup: $BACKUP_PATH"
    log_warning "This may take a while depending on blockchain size..."
    
    tar -czf "$BACKUP_PATH" -C "$(dirname "$KOINOS_BASEDIR")" "$(basename "$KOINOS_BASEDIR")"
    
    BACKUP_SIZE=$(du -h "$BACKUP_PATH" | cut -f1)
    log_success "Backup complete: $BACKUP_PATH ($BACKUP_SIZE)"
}

# Uninstall node
uninstall_node() {
    log_header "Uninstalling Koinos Node"
    
    log_warning "This will stop and remove all Koinos containers"
    read -p "Are you sure? (y/N) " -n 1 -r
    echo
    
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_info "Uninstall cancelled"
        exit 0
    fi
    
    cd "$INSTALL_DIR"
    
    log_info "Stopping and removing containers..."
    docker_cmd compose down -v
    
    read -p "Remove installation directory? ($INSTALL_DIR) (y/N) " -n 1 -r
    echo
    
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        log_info "Removing installation directory..."
        rm -rf "$INSTALL_DIR"
    fi
    
    read -p "Remove blockchain data? ($KOINOS_BASEDIR) (y/N) " -n 1 -r
    echo
    
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        log_warning "Removing blockchain data..."
        rm -rf "$KOINOS_BASEDIR"
    fi
    
    log_success "Uninstall complete"
}

# Show next steps
show_next_steps() {
    log_header "Next Steps"
    
    cat << EOF
Your Koinos node is now running! Here are some useful commands:

    Check node status:
        ./deploy-koinos.sh --status
        
    View logs:
        ./deploy-koinos.sh --logs
        
    Follow logs live:
        cd $INSTALL_DIR && docker compose logs -f
        
    Stop the node:
        ./deploy-koinos.sh --stop
        
    Restart the node:
        ./deploy-koinos.sh --restart
        
    Backup blockchain data:
        ./deploy-koinos.sh --backup

The node will sync with the network. Typical sync time: 12-24 hours on decent hardware.

Monitor sync progress with:
    cd $INSTALL_DIR && docker compose logs -f chain

Note: "block time remaining" in logs is NOT real-world time.
Watch block height increasing - should sync thousands of blocks per minute.

EOF

    if [[ "$NODE_PROFILE" == "api" ]] || [[ "$NODE_PROFILE" == "full" ]]; then
        cat << EOF
API Endpoints:
    JSON-RPC: http://localhost:$JSONRPC_PORT
    gRPC:     localhost:$GRPC_PORT

Test JSON-RPC:
    curl -X POST http://localhost:$JSONRPC_PORT -H "Content-Type: application/json" \\
         -d '{"jsonrpc":"2.0","method":"chain.get_head_info","params":{},"id":1}'

EOF
    fi

    if [[ "$NODE_PROFILE" == "block_producer" ]] || [[ "$NODE_PROFILE" == "full" ]]; then
        cat << EOF
Block Production:
    Your node is configured for block production.
    You will need to configure your producer key in the config files.
    See: https://docs.koinos.io/validators/guides/block-production/

EOF
    fi
    
    log_info "For more information, visit: https://docs.koinos.io/"
}

# Main execution
main() {
    log_header "Koinos Node Deployment Automation"
    log_info "Action: $ACTION"
    
    # Load config for most actions
    if [[ "$ACTION" != "help" ]]; then
        load_config
    fi
    
    # Execute action (with error handling)
    case "$ACTION" in
        deploy)
            check_root
            check_requirements || log_warning "Requirements check had warnings"
            install_docker || { log_error "Docker installation failed"; exit 1; }
            install_docker_compose || { log_error "Docker Compose installation failed"; exit 1; }
            setup_repository || { log_error "Repository setup failed"; exit 1; }
            configure_node || { log_error "Node configuration failed"; exit 1; }
            configure_firewall || log_warning "Firewall configuration had issues"
            deploy_node || { log_error "Node deployment failed"; exit 1; }
            ;;
        update)
            load_config || exit 1
            setup_repository || { log_error "Repository update failed"; exit 1; }
            configure_node || { log_error "Node configuration failed"; exit 1; }
            restart_node || log_warning "Node restart had issues"
            ;;
        start)
            start_node
            ;;
        stop)
            stop_node
            ;;
        restart)
            restart_node
            ;;
        status)
            show_status
            ;;
        logs)
            show_logs
            ;;
        backup)
            backup_data
            ;;
        uninstall)
            uninstall_node
            ;;
        *)
            log_error "Unknown action: $ACTION"
            show_help
            ;;
    esac
}

# Run main function
main

