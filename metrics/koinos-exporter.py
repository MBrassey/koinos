#!/usr/bin/env python3

"""
Koinos Metrics Exporter for Prometheus

Queries Koinos node JSON-RPC API and exposes blockchain metrics
"""

import json
import time
import requests
from http.server import HTTPServer, BaseHTTPRequestHandler
from urllib.parse import urlparse
import subprocess

KOINOS_RPC_URL = "http://host.docker.internal:8080"
METRICS_PORT = 9099

class KoinosMetrics:
    def __init__(self):
        self.block_height = 0
        self.block_time = 0
        self.peer_count = 0
        self.containers_running = 0
        self.chain_id = ""
        self.last_scrape_success = 0
    
    def query_koinos(self):
        """Query Koinos JSON-RPC API"""
        try:
            # Get chain head info
            response = requests.post(
                KOINOS_RPC_URL,
                json={"jsonrpc": "2.0", "method": "chain.get_head_info", "params": {}, "id": 1},
                timeout=5
            )
            
            if response.status_code == 200:
                result = response.json().get('result', {})
                
                if result:
                    topology = result.get('head_topology', {})
                    self.block_height = int(topology.get('height', 0))
                    self.block_time = int(result.get('head_block_time', 0))
                    self.chain_id = result.get('chain_id', '')
                    self.last_scrape_success = 1
                    return True
        except Exception as e:
            print(f"Error querying Koinos: {e}")
        
        self.last_scrape_success = 0
        return False
    
    def count_containers(self):
        """Count running Koinos containers"""
        try:
            output = subprocess.check_output(
                ['docker', 'ps', '--format', '{{.Names}}'],
                text=True
            )
            # Count containers starting with koinos-node-
            containers = [line for line in output.strip().split('\n') if line.startswith('koinos-node-')]
            self.containers_running = len(containers)
        except Exception as e:
            print(f"Error counting containers: {e}")
            self.containers_running = 0
    
    def get_metrics(self):
        """Return metrics in Prometheus format"""
        metrics = []
        
        metrics.append("# HELP koinos_block_height Current blockchain height")
        metrics.append("# TYPE koinos_block_height gauge")
        metrics.append(f"koinos_block_height {self.block_height}")
        metrics.append("")
        
        metrics.append("# HELP koinos_block_time Timestamp of latest block")
        metrics.append("# TYPE koinos_block_time gauge")
        metrics.append(f"koinos_block_time {self.block_time}")
        metrics.append("")
        
        metrics.append("# HELP koinos_containers_running Number of Koinos containers running")
        metrics.append("# TYPE koinos_containers_running gauge")
        metrics.append(f"koinos_containers_running {self.containers_running}")
        metrics.append("")
        
        metrics.append("# HELP koinos_scrape_success Whether the scrape was successful")
        metrics.append("# TYPE koinos_scrape_success gauge")
        metrics.append(f"koinos_scrape_success {self.last_scrape_success}")
        metrics.append("")
        
        return '\n'.join(metrics)

# Global metrics instance
koinos_metrics = KoinosMetrics()

class MetricsHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/metrics':
            # Update metrics
            koinos_metrics.query_koinos()
            koinos_metrics.count_containers()
            
            # Send response
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain; charset=utf-8')
            self.end_headers()
            self.wfile.write(koinos_metrics.get_metrics().encode())
        elif self.path == '/health':
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain')
            self.end_headers()
            self.wfile.write(b'OK')
        else:
            self.send_response(404)
            self.end_headers()
    
    def log_message(self, format, *args):
        # Suppress logs
        pass

if __name__ == '__main__':
    server = HTTPServer(('0.0.0.0', METRICS_PORT), MetricsHandler)
    print(f"Koinos Metrics Exporter listening on port {METRICS_PORT}")
    print(f"Metrics endpoint: http://localhost:{METRICS_PORT}/metrics")
    server.serve_forever()

