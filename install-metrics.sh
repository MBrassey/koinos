#!/bin/bash

################################################################################
# Koinos Node Metrics Stack Installer
#
# Installs and configures Prometheus, Grafana, Node Exporter, and cAdvisor
# for monitoring Koinos blockchain nodes
################################################################################

# Note: Not using 'set -e' for better error handling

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

# Parse command line arguments
ACTION="install"

while [[ $# -gt 0 ]]; do
    case $1 in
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
        --uninstall)
            ACTION="uninstall"
            shift
            ;;
        --help)
            cat << EOF
Koinos Metrics Stack Installer

Usage: ./install-metrics.sh [options]

Options:
    (no options)  Install and start the metrics stack
    --start       Start the metrics stack
    --stop        Stop the metrics stack
    --restart     Restart the metrics stack
    --status      Show metrics stack status
    --uninstall   Uninstall the metrics stack
    --help        Show this help message

The metrics stack includes:
- Prometheus (metrics collection) - http://127.0.0.1:9090
- Grafana (visualization) - http://127.0.0.1:3001
- Node Exporter (system metrics)
- cAdvisor (container metrics)

Default Grafana credentials:
  Username: admin
  Password: admin

EOF
            exit 0
            ;;
        *)
            log_error "Unknown option: $1"
            exit 1
            ;;
    esac
done

METRICS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/metrics" && pwd)"

# Check Docker access and use sudo if needed
docker_cmd() {
    if docker info &> /dev/null 2>&1; then
        docker "$@"
    else
        sudo docker "$@"
    fi
}

# Check if Docker is installed
check_docker() {
    if ! command -v docker &> /dev/null; then
        log_error "Docker is not installed"
        log_info "Please install Docker first or run ./deploy-koinos.sh"
        exit 1
    fi

    # Try to connect to Docker daemon
    if docker info &> /dev/null 2>&1; then
        log_success "Docker is available"
    elif sudo docker info &> /dev/null 2>&1; then
        log_info "Docker is available (using sudo for commands)"
    else
        log_error "Cannot connect to Docker daemon"
        log_info "Ensure Docker service is running: sudo systemctl start docker"
        exit 1
    fi
}

# Install metrics stack
install_metrics() {
    log_header "Installing Koinos Metrics Stack"
    
    check_docker
    
    if [ ! -d "$METRICS_DIR" ]; then
        log_error "Metrics directory not found: $METRICS_DIR"
        exit 1
    fi
    
    cd "$METRICS_DIR"
    
    log_info "Checking configuration files..."
    
    if [ ! -f "docker-compose.yml" ]; then
        log_error "docker-compose.yml not found"
        exit 1
    fi
    
    if [ ! -f "prometheus/prometheus.yml" ]; then
        log_error "prometheus.yml not found"
        exit 1
    fi
    
    log_success "Configuration files found"
    
    # Check if metrics stack is already running or partially deployed
    if docker_cmd compose ps -a --services 2>/dev/null | grep -q .; then
        log_info "Existing metrics containers detected"
        log_info "Force stopping all services..."
        docker_cmd compose kill || true
        sleep 2
        
        log_info "Removing existing services and volumes..."
        docker_cmd compose down -v --remove-orphans || log_warning "Could not stop existing services"
        sleep 3
    fi
    
    # Force remove any orphaned containers
    log_info "Cleaning up orphaned containers..."
    for container in koinos-grafana koinos-prometheus koinos-cadvisor koinos-node-exporter; do
        if docker_cmd ps -a --format '{{.Names}}' | grep -q "^${container}$"; then
            log_info "Removing ${container}..."
            docker_cmd rm -f "${container}" 2>/dev/null || true
        fi
    done
    
    # Force remove orphaned volumes
    log_info "Cleaning up orphaned volumes..."
    for volume in metrics_grafana-data metrics_prometheus-data; do
        if docker_cmd volume ls -q | grep -q "^${volume}$"; then
            log_info "Removing volume ${volume}..."
            docker_cmd volume rm "${volume}" 2>/dev/null || true
        fi
    done
    
    sleep 2
    
    log_info "Pulling Docker images..."
    docker_cmd compose pull || log_warning "Could not pull all images, continuing with existing"
    
    log_info "Starting metrics stack..."
    if docker_cmd compose up -d; then
        log_success "Metrics stack started"
    else
        log_error "Failed to start metrics stack"
        log_info "Check logs: cd $METRICS_DIR && docker compose logs"
        exit 1
    fi
    
    # Wait for services to be ready
    log_info "Waiting for services to start..."
    sleep 10
    
    log_header "Installation Complete"
    
    show_status
    show_access_info
    
    echo ""
    log_info "Note: Grafana may take 30-60 seconds to fully initialize"
    log_info "Test with: curl http://127.0.0.1:3001/api/health"
}

# Start metrics stack
start_metrics() {
    log_header "Starting Koinos Metrics Stack"
    
    cd "$METRICS_DIR"
    
    # Check if already running
    if docker_cmd compose ps --services --filter "status=running" 2>/dev/null | grep -q .; then
        log_info "Metrics stack is already running"
    else
        if docker_cmd compose start; then
            log_success "Metrics stack started"
        else
            log_warning "Some services may not have started"
        fi
    fi
    
    show_status
}

# Stop metrics stack
stop_metrics() {
    log_header "Stopping Koinos Metrics Stack"
    
    cd "$METRICS_DIR"
    docker_cmd compose stop
    
    log_success "Metrics stack stopped"
}

# Restart metrics stack
restart_metrics() {
    log_header "Restarting Koinos Metrics Stack"
    
    cd "$METRICS_DIR"
    
    if docker_cmd compose restart; then
        log_success "Metrics stack restarted"
    else
        log_warning "Restart may have had issues"
    fi
    
    show_status
}

# Show status
show_status() {
    log_header "Koinos Metrics Stack Status"
    
    cd "$METRICS_DIR"
    docker_cmd compose ps
    
    echo ""
    
    # Check if services are responding
    log_info "Checking service health..."
    
    if curl -s http://127.0.0.1:9090/-/healthy &> /dev/null; then
        log_success "Prometheus is healthy"
    else
        log_warning "Prometheus is not responding"
    fi
    
    if curl -s http://127.0.0.1:3001/api/health &> /dev/null; then
        log_success "Grafana is healthy"
    else
        log_warning "Grafana is not responding (may still be initializing)"
    fi
}

# Show access information
show_access_info() {
    log_header "Access Information"
    
    cat << EOF
Metrics Stack URLs (localhost only):

  Prometheus:
    URL:      http://127.0.0.1:9090
    Purpose:  Metrics collection and queries

  Grafana:
    URL:      http://127.0.0.1:3001
    Auth:     Disabled (anonymous access enabled)
    Purpose:  Dashboard and visualization

  Node Exporter:
    Port:     9100 (internal)
    Purpose:  System metrics

  cAdvisor:
    Port:     8080 (internal)
    Purpose:  Container metrics

Default Dashboard:
  The "Koinos Node Overview" dashboard is pre-configured and will load automatically.
  It shows:
  - System resources (CPU, RAM, disk, network)
  - Container metrics (per Koinos microservice)
  - Real-time performance data

Notes:
  - All services are bound to 127.0.0.1 (localhost only)
  - Use a reverse proxy to expose externally
  - Grafana has anonymous access enabled (no login required)
  - Data retention: Prometheus keeps 30 days of metrics

Useful Commands:
  View logs:        docker compose logs -f
  View Prometheus:  docker compose logs -f prometheus
  View Grafana:     docker compose logs -f grafana
  Restart:          ./install-metrics.sh --restart
  Stop:             ./install-metrics.sh --stop

Test Endpoints:
  Prometheus health:   curl http://127.0.0.1:9090/-/healthy
  Grafana health:      curl http://127.0.0.1:3001/api/health
  
  Prometheus metrics:  curl http://127.0.0.1:9090/metrics
  Query CPU:           curl 'http://127.0.0.1:9090/api/v1/query?query=node_cpu_seconds_total'
  Query memory:        curl 'http://127.0.0.1:9090/api/v1/query?query=node_memory_MemAvailable_bytes'
  All metric names:    curl http://127.0.0.1:9090/api/v1/label/__name__/values
  Active targets:      curl http://127.0.0.1:9090/api/v1/targets

EOF
}

# Uninstall metrics stack
uninstall_metrics() {
    log_header "Uninstalling Koinos Metrics Stack"
    
    log_warning "This will stop and remove all metrics containers"
    read -p "Continue? (y/N) " -n 1 -r
    echo
    
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_info "Uninstall cancelled"
        exit 0
    fi
    
    cd "$METRICS_DIR"
    
    log_info "Stopping and removing containers..."
    docker_cmd compose down
    
    read -p "Remove data volumes (all metrics data)? (y/N) " -n 1 -r
    echo
    
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        log_info "Removing data volumes..."
        docker_cmd compose down -v
        log_success "Data volumes removed"
    fi
    
    log_success "Metrics stack uninstalled"
}

# Main execution
case "$ACTION" in
    install)
        install_metrics
        ;;
    start)
        start_metrics
        ;;
    stop)
        stop_metrics
        ;;
    restart)
        restart_metrics
        ;;
    status)
        show_status
        ;;
    uninstall)
        uninstall_metrics
        ;;
    *)
        log_error "Unknown action: $ACTION"
        exit 1
        ;;
esac

