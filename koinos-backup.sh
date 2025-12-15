#!/bin/bash

################################################################################
# Koinos Node Backup Script
#
# Creates backups of blockchain data and configuration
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
    exit 1
fi

source "$CONFIG_FILE"

# Validate configuration
if [ -z "$KOINOS_BASEDIR" ] || [ -z "$BACKUP_DIR" ]; then
    log_error "Required configuration missing"
    exit 1
fi

show_help() {
    cat << EOF
Koinos Node Backup Script

Usage: ./koinos-backup.sh [options]

Options:
    --full           Full backup (blockchain data + config)
    --data-only      Backup blockchain data only
    --config-only    Backup configuration only
    --restore FILE   Restore from backup file
    --list           List available backups
    --clean DAYS     Remove backups older than DAYS
    --help           Show this help message

Examples:
    # Create full backup
    ./koinos-backup.sh --full

    # Backup only blockchain data
    ./koinos-backup.sh --data-only

    # List all backups
    ./koinos-backup.sh --list

    # Restore from backup
    ./koinos-backup.sh --restore /path/to/backup.tar.gz

    # Clean old backups (keep last 7 days)
    ./koinos-backup.sh --clean 7

EOF
    exit 0
}

# Parse arguments
BACKUP_TYPE="full"
RESTORE_FILE=""
CLEAN_DAYS=""

while [[ $# -gt 0 ]]; do
    case $1 in
        --full)
            BACKUP_TYPE="full"
            shift
            ;;
        --data-only)
            BACKUP_TYPE="data"
            shift
            ;;
        --config-only)
            BACKUP_TYPE="config"
            shift
            ;;
        --restore)
            RESTORE_FILE="$2"
            shift 2
            ;;
        --list)
            BACKUP_TYPE="list"
            shift
            ;;
        --clean)
            CLEAN_DAYS="$2"
            shift 2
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

# Create backup directory
mkdir -p "$BACKUP_DIR"

# List backups
list_backups() {
    log_info "Available backups in: $BACKUP_DIR"
    echo ""
    
    if [ ! -d "$BACKUP_DIR" ] || [ -z "$(ls -A "$BACKUP_DIR")" ]; then
        log_warning "No backups found"
        return
    fi
    
    ls -lh "$BACKUP_DIR" | grep -E "\.tar\.gz$" | awk '{printf "  %s  %s  %s\n", $9, $5, $6" "$7" "$8}'
    echo ""
    
    # Calculate total size
    TOTAL_SIZE=$(du -sh "$BACKUP_DIR" | cut -f1)
    log_info "Total backup size: $TOTAL_SIZE"
}

# Clean old backups
clean_backups() {
    if [ -z "$CLEAN_DAYS" ]; then
        log_error "Number of days not specified"
        exit 1
    fi
    
    log_info "Removing backups older than $CLEAN_DAYS days..."
    
    find "$BACKUP_DIR" -name "*.tar.gz" -type f -mtime "+$CLEAN_DAYS" -delete
    
    log_success "Old backups removed"
    list_backups
}

# Create backup
create_backup() {
    local timestamp=$(date +%Y%m%d-%H%M%S)
    local backup_name="koinos-${BACKUP_TYPE}-${timestamp}.tar.gz"
    local backup_path="$BACKUP_DIR/$backup_name"
    
    log_info "Creating $BACKUP_TYPE backup..."
    log_info "Destination: $backup_path"
    
    # Stop node before backup (optional, but safer)
    read -p "Stop node before backup? (recommended) (Y/n) " -n 1 -r
    echo
    
    local stop_node=true
    if [[ $REPLY =~ ^[Nn]$ ]]; then
        stop_node=false
        log_warning "Creating backup while node is running (may result in inconsistent data)"
    fi
    
    if [ "$stop_node" = true ] && [ -d "$INSTALL_DIR" ]; then
        log_info "Stopping node..."
        cd "$INSTALL_DIR"
        docker compose stop
    fi
    
    # Create backup based on type
    case "$BACKUP_TYPE" in
        full)
            log_info "Backing up blockchain data and configuration..."
            tar -czf "$backup_path" \
                -C "$(dirname "$KOINOS_BASEDIR")" "$(basename "$KOINOS_BASEDIR")" \
                -C "$INSTALL_DIR" config .env 2>/dev/null || true
            ;;
        data)
            log_info "Backing up blockchain data..."
            tar -czf "$backup_path" \
                -C "$(dirname "$KOINOS_BASEDIR")" "$(basename "$KOINOS_BASEDIR")"
            ;;
        config)
            log_info "Backing up configuration..."
            if [ -d "$INSTALL_DIR" ]; then
                tar -czf "$backup_path" \
                    -C "$INSTALL_DIR" config .env 2>/dev/null || true
            fi
            ;;
    esac
    
    # Restart node if it was stopped
    if [ "$stop_node" = true ] && [ -d "$INSTALL_DIR" ]; then
        log_info "Restarting node..."
        cd "$INSTALL_DIR"
        
        # Get compose profile from .env
        if [ -f ".env" ]; then
            source .env
            if [ -n "$COMPOSE_PROFILES" ]; then
                docker compose --profile "$COMPOSE_PROFILES" start
            else
                docker compose start
            fi
        fi
    fi
    
    # Verify backup
    if [ -f "$backup_path" ]; then
        local size=$(du -h "$backup_path" | cut -f1)
        log_success "Backup created: $backup_path ($size)"
        
        # Create checksum
        log_info "Creating checksum..."
        sha256sum "$backup_path" > "${backup_path}.sha256"
        log_success "Checksum created: ${backup_path}.sha256"
    else
        log_error "Backup failed!"
        exit 1
    fi
}

# Restore from backup
restore_backup() {
    if [ -z "$RESTORE_FILE" ] || [ ! -f "$RESTORE_FILE" ]; then
        log_error "Backup file not found: $RESTORE_FILE"
        exit 1
    fi
    
    log_warning "This will restore from: $RESTORE_FILE"
    log_warning "Current data will be overwritten!"
    
    read -p "Are you sure? (y/N) " -n 1 -r
    echo
    
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_info "Restore cancelled"
        exit 0
    fi
    
    # Verify checksum if available
    if [ -f "${RESTORE_FILE}.sha256" ]; then
        log_info "Verifying checksum..."
        if sha256sum -c "${RESTORE_FILE}.sha256"; then
            log_success "Checksum verified"
        else
            log_error "Checksum verification failed!"
            read -p "Continue anyway? (y/N) " -n 1 -r
            echo
            if [[ ! $REPLY =~ ^[Yy]$ ]]; then
                exit 1
            fi
        fi
    else
        log_warning "No checksum file found, skipping verification"
    fi
    
    # Stop node
    if [ -d "$INSTALL_DIR" ]; then
        log_info "Stopping node..."
        cd "$INSTALL_DIR"
        docker compose down
    fi
    
    # Create backup of current data
    if [ -d "$KOINOS_BASEDIR" ]; then
        local pre_restore_backup="$BACKUP_DIR/pre-restore-$(date +%Y%m%d-%H%M%S).tar.gz"
        log_info "Creating backup of current data: $pre_restore_backup"
        tar -czf "$pre_restore_backup" \
            -C "$(dirname "$KOINOS_BASEDIR")" "$(basename "$KOINOS_BASEDIR")" || true
    fi
    
    # Extract backup
    log_info "Restoring from backup..."
    tar -xzf "$RESTORE_FILE" -C / --overwrite
    
    log_success "Restore complete!"
    log_info "Start the node with: ./deploy-koinos.sh --start"
}

# Main execution
case "$BACKUP_TYPE" in
    list)
        list_backups
        ;;
    full|data|config)
        if [ -n "$CLEAN_DAYS" ]; then
            clean_backups
        elif [ -n "$RESTORE_FILE" ]; then
            restore_backup
        else
            create_backup
        fi
        ;;
    *)
        if [ -n "$RESTORE_FILE" ]; then
            restore_backup
        elif [ -n "$CLEAN_DAYS" ]; then
            clean_backups
        else
            log_error "Unknown backup type"
            show_help
        fi
        ;;
esac

