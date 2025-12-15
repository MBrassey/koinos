#!/bin/bash

################################################################################
# Koinos Metrics Exporter
#
# Queries Koinos node and exposes blockchain metrics for Prometheus
################################################################################

# Port to expose metrics on
METRICS_PORT=9099
KOINOS_RPC="http://localhost:8080"

# Create metrics directory
METRICS_FILE="/tmp/koinos_metrics.prom"

while true; do
    # Query Koinos node
    CHAIN_INFO=$(curl -s -X POST "$KOINOS_RPC" \
        -H "Content-Type: application/json" \
        -d '{"jsonrpc":"2.0","method":"chain.get_head_info","params":{},"id":1}' 2>/dev/null)
    
    if [ -n "$CHAIN_INFO" ]; then
        BLOCK_HEIGHT=$(echo "$CHAIN_INFO" | jq -r '.result.head_topology.height // 0' 2>/dev/null)
        BLOCK_TIME=$(echo "$CHAIN_INFO" | jq -r '.result.head_block_time // 0' 2>/dev/null)
        
        # Get container stats
        RUNNING_CONTAINERS=$(docker ps --filter "name=koinos-node" --format "{{.Names}}" | wc -l)
        
        # Generate Prometheus metrics
        cat > "$METRICS_FILE" << EOF
# HELP koinos_block_height Current blockchain height
# TYPE koinos_block_height gauge
koinos_block_height ${BLOCK_HEIGHT:-0}

# HELP koinos_block_time Timestamp of latest block
# TYPE koinos_block_time gauge
koinos_block_time ${BLOCK_TIME:-0}

# HELP koinos_containers_running Number of Koinos containers running
# TYPE koinos_containers_running gauge
koinos_containers_running ${RUNNING_CONTAINERS:-0}

# HELP koinos_scrape_success Whether the scrape was successful
# TYPE koinos_scrape_success gauge
koinos_scrape_success 1
EOF
    else
        cat > "$METRICS_FILE" << EOF
# HELP koinos_scrape_success Whether the scrape was successful
# TYPE koinos_scrape_success gauge
koinos_scrape_success 0
EOF
    fi
    
    # Sleep before next scrape
    sleep 15
done

