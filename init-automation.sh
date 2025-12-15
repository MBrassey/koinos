#!/bin/bash

################################################################################
# Koinos Automation Suite Initialization
#
# This script prepares the automation suite for use
################################################################################

set -e

# Color codes
GREEN='\033[0;32m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

clear

cat << "EOF"
╔══════════════════════════════════════════════════════════════════════╗
║                                                                      ║
║         🎯 KOINOS NODE AUTOMATION SUITE INITIALIZATION 🎯          ║
║                                                                      ║
╚══════════════════════════════════════════════════════════════════════╝
EOF

echo ""
echo -e "${CYAN}Initializing Koinos Node Automation Suite...${NC}"
echo ""

# Make all scripts executable
echo -e "${BLUE}[1/4]${NC} Making scripts executable..."
chmod +x deploy-koinos.sh
chmod +x koinos-monitor.sh
chmod +x koinos-backup.sh
chmod +x koinos-troubleshoot.sh
chmod +x koinos-systemd-setup.sh
echo "  ✓ All scripts are now executable"

# Check for dependencies
echo ""
echo -e "${BLUE}[2/3]${NC} Checking for required tools..."

# Check for git
if command -v git &> /dev/null; then
    echo "  ✓ git is installed"
else
    echo "  ✗ git is NOT installed (will be installed during deployment)"
fi

# Check for curl
if command -v curl &> /dev/null; then
    echo "  ✓ curl is installed"
else
    echo "  ✗ curl is NOT installed (will be installed during deployment)"
fi

# Check for Docker
if command -v docker &> /dev/null; then
    echo "  ✓ Docker is already installed"
else
    echo "  → Docker will be installed automatically during deployment"
fi

# Check configuration
echo ""
echo -e "${BLUE}[3/3]${NC} Checking configuration files..."

if [ -f "koinos-deploy-config.ini" ]; then
    echo "  ✓ Main config file exists: koinos-deploy-config.ini"
else
    echo "  → No config file found. Copy an example to get started:"
    echo "    cp koinos-deploy-config.ini.example koinos-deploy-config.ini"
fi

echo ""

# Display summary
echo ""
echo -e "${GREEN}╔══════════════════════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║                    INITIALIZATION COMPLETE!                          ║${NC}"
echo -e "${GREEN}╚══════════════════════════════════════════════════════════════════════╝${NC}"
echo ""

echo -e "${CYAN}📁 Available Scripts:${NC}"
echo ""
echo "  ./deploy-koinos.sh            - Main deployment script"
echo "  ./koinos-monitor.sh           - Monitoring and diagnostics"
echo "  ./koinos-backup.sh            - Backup and restore tools"
echo "  ./koinos-troubleshoot.sh      - Troubleshooting and diagnostics"
echo "  ./koinos-systemd-setup.sh     - Setup auto-start on boot"
echo ""

echo -e "${CYAN}📋 Configuration Files:${NC}"
echo ""
echo "  koinos-deploy-config.ini.example      - Main config template"
echo "  Copy and customize this file to deploy your node"
echo ""

echo -e "${CYAN}🚀 Quick Start:${NC}"
echo ""
echo "  1. Copy the example config:"
echo "     cp koinos-deploy-config.ini.example koinos-deploy-config.ini"
echo ""
echo "  2. Edit your configuration:"
echo "     nano koinos-deploy-config.ini"
echo ""
echo "  3. Deploy your node:"
echo "     ./deploy-koinos.sh"
echo ""

echo -e "${CYAN}📚 Documentation:${NC}"
echo ""
echo "  README.md                     - Complete documentation"
echo "  https://docs.koinos.io/       - Official Koinos documentation"
echo ""

echo -e "${GREEN}Ready to deploy! Choose your preferred setup method above.${NC}"
echo ""

