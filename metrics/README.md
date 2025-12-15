# Koinos Node Metrics Stack

Complete monitoring solution for Koinos blockchain nodes using Prometheus and Grafana.

## Components

- **Prometheus** - Metrics collection and storage
- **Grafana** - Visualization and dashboards
- **Node Exporter** - System metrics (CPU, RAM, disk, network)
- **cAdvisor** - Docker container metrics

## Quick Start

```bash
# Install and start the metrics stack
chmod +x ../install-metrics.sh
../install-metrics.sh
```

Access the dashboards:
- Grafana: http://127.0.0.1:3001 (admin/admin)
- Prometheus: http://127.0.0.1:9090

## Installation

### Prerequisites

- Docker and Docker Compose installed
- Koinos node running (optional, but recommended for full metrics)

### Install

```bash
cd /path/to/koinos
./install-metrics.sh
```

The installer will:
1. Verify Docker is available
2. Pull required Docker images
3. Start all services
4. Configure data retention
5. Load pre-configured dashboards

### Manual Installation

```bash
cd metrics
docker compose up -d
```

## Usage

### Management Commands

```bash
# Start metrics stack
./install-metrics.sh --start

# Stop metrics stack
./install-metrics.sh --stop

# Restart metrics stack
./install-metrics.sh --restart

# Check status
./install-metrics.sh --status

# Uninstall (with data removal option)
./install-metrics.sh --uninstall
```

### Access Dashboards

**Grafana** (Visualization)
- URL: http://127.0.0.1:3001
- Default username: `admin`
- Default password: `admin`
- Change password on first login

**Prometheus** (Metrics Browser)
- URL: http://127.0.0.1:9090
- No authentication required
- Use for ad-hoc queries and debugging

## Dashboards

### Koinos Node Overview

Pre-configured dashboard showing:

**System Metrics:**
- CPU usage (overall and per core)
- Memory usage (used/available)
- Disk usage and I/O
- Network traffic (RX/TX)

**Container Metrics:**
- Per-container CPU usage
- Per-container memory usage
- Container network traffic
- Running container count

**Koinos-Specific:**
- Chain microservice stats
- P2P microservice stats
- Block Store metrics
- Mempool metrics

Dashboard auto-refreshes every 10 seconds.

### Creating Custom Dashboards

1. Log in to Grafana
2. Click "+" → "Dashboard"
3. Add panels with Prometheus queries
4. Save dashboard

Example queries:

```promql
# CPU usage percentage
100 - (avg(irate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)

# Memory usage percentage
(1 - (node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)) * 100

# Container CPU usage
rate(container_cpu_usage_seconds_total{name=~".*chain.*"}[5m]) * 100

# Network bytes received
rate(node_network_receive_bytes_total[5m])
```

## Configuration

### Prometheus

Configuration: `prometheus/prometheus.yml`

Key settings:
- Scrape interval: 15 seconds
- Data retention: 30 days
- Targets: node_exporter, cadvisor, koinos services

To add custom scrape targets:

```yaml
scrape_configs:
  - job_name: 'custom_target'
    static_configs:
      - targets: ['hostname:port']
```

Reload configuration:
```bash
docker compose restart prometheus
```

### Grafana

Provisioning:
- Datasources: `grafana/provisioning/datasources/`
- Dashboards: `grafana/provisioning/dashboards/`
- Dashboard JSON: `grafana/dashboards/`

Environment variables (in `docker-compose.yml`):
- `GF_SECURITY_ADMIN_PASSWORD` - Admin password
- `GF_SERVER_HTTP_ADDR` - Bind address (127.0.0.1)
- `GF_SERVER_HTTP_PORT` - Port (3000)

### Changing Ports

Edit `docker-compose.yml`:

```yaml
ports:
  - "127.0.0.1:3001:3001"  # Grafana
  - "127.0.0.1:9090:9090"  # Prometheus
```

Change `127.0.0.1:3001` to use different port.

### Data Retention

Prometheus retention is set to 30 days. To change:

Edit `docker-compose.yml`:
```yaml
command:
  - '--storage.tsdb.retention.time=30d'  # Change this
```

## Exposing Metrics Externally

Services are bound to 127.0.0.1 (localhost only) for security.

### Using Nginx Reverse Proxy

```nginx
# Grafana
location /grafana/ {
    proxy_pass http://127.0.0.1:3001/;
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
}

# Prometheus (optional, usually keep internal)
location /prometheus/ {
    proxy_pass http://127.0.0.1:9090/;
    proxy_set_header Host $host;
}
```

### Using Caddy

```
grafana.example.com {
    reverse_proxy 127.0.0.1:3001
}
```

### Security Recommendations

When exposing externally:
1. Use HTTPS/TLS
2. Enable authentication
3. Use strong passwords
4. Consider IP whitelisting
5. Use firewall rules
6. Regular security updates

## Monitoring Best Practices

### Alert Configuration

Set up alerts for:
- High CPU usage (>80% for 5 minutes)
- High memory usage (>85%)
- Low disk space (<15% free)
- Container restarts
- Service downtime

Configure in Grafana under "Alerting" → "Alert rules".

### Data Backup

Backup Grafana configuration and dashboards:

```bash
# Backup Grafana data
docker compose exec grafana tar czf /tmp/grafana-backup.tar.gz /var/lib/grafana
docker compose cp grafana:/tmp/grafana-backup.tar.gz ./grafana-backup.tar.gz

# Backup Prometheus data (optional, large)
docker compose exec prometheus tar czf /tmp/prometheus-backup.tar.gz /prometheus
docker compose cp prometheus:/tmp/prometheus-backup.tar.gz ./prometheus-backup.tar.gz
```

Restore:
```bash
docker compose cp grafana-backup.tar.gz grafana:/tmp/
docker compose exec grafana tar xzf /tmp/grafana-backup.tar.gz -C /
docker compose restart grafana
```

### Performance Tuning

For high-volume metrics:

1. Increase Prometheus memory:
```yaml
services:
  prometheus:
    deploy:
      resources:
        limits:
          memory: 4G
```

2. Adjust scrape intervals:
```yaml
scrape_configs:
  - job_name: 'example'
    scrape_interval: 30s  # Less frequent
```

3. Reduce retention:
```yaml
command:
  - '--storage.tsdb.retention.time=15d'  # Shorter retention
```

## Troubleshooting

### Services Not Starting

```bash
# Check logs
docker compose logs

# Check specific service
docker compose logs prometheus
docker compose logs grafana

# Restart services
docker compose restart
```

### Grafana Dashboard Not Loading

1. Check Grafana logs:
```bash
docker compose logs grafana
```

2. Verify datasource connection:
- Go to Configuration → Data Sources
- Click "Test" on Prometheus datasource

3. Check Prometheus is running:
```bash
curl http://127.0.0.1:9090/-/healthy
```

### No Metrics Showing

1. Verify targets are up:
- Open Prometheus: http://127.0.0.1:9090
- Go to Status → Targets
- All targets should show "UP"

2. Check if containers are running:
```bash
docker compose ps
```

3. Verify Koinos node is running:
```bash
cd ../
./deploy-koinos.sh --status
```

### High Resource Usage

Prometheus/Grafana using too many resources:

1. Reduce scrape frequency
2. Decrease retention period
3. Limit container resources in docker-compose.yml
4. Disable unused exporters

### Cannot Access Dashboards

If cannot access http://127.0.0.1:3001:

1. Check if port is in use:
```bash
sudo lsof -i :3001
```

2. Verify binding:
```bash
docker compose ps
```

3. Check firewall:
```bash
sudo ufw status
```

## Metrics Reference

### Node Exporter Metrics

System-level metrics:
- `node_cpu_seconds_total` - CPU time
- `node_memory_MemTotal_bytes` - Total memory
- `node_memory_MemAvailable_bytes` - Available memory
- `node_disk_read_bytes_total` - Disk read
- `node_disk_written_bytes_total` - Disk write
- `node_network_receive_bytes_total` - Network RX
- `node_network_transmit_bytes_total` - Network TX
- `node_filesystem_size_bytes` - Filesystem size
- `node_filesystem_avail_bytes` - Filesystem available

### cAdvisor Metrics

Container-level metrics:
- `container_cpu_usage_seconds_total` - Container CPU
- `container_memory_usage_bytes` - Container memory
- `container_network_receive_bytes_total` - Container network RX
- `container_network_transmit_bytes_total` - Container network TX
- `container_fs_reads_bytes_total` - Container disk read
- `container_fs_writes_bytes_total` - Container disk write

### Prometheus Meta Metrics

Prometheus itself:
- `prometheus_tsdb_storage_blocks_bytes` - Storage size
- `prometheus_tsdb_head_samples_appended_total` - Samples appended
- `prometheus_target_scrapes_total` - Scrapes performed

## Advanced Usage

### PromQL Examples

```promql
# Average CPU usage over 5 minutes
avg(rate(node_cpu_seconds_total{mode!="idle"}[5m]))

# Memory usage percentage
(1 - (node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)) * 100

# Top 5 containers by CPU
topk(5, rate(container_cpu_usage_seconds_total[5m]))

# Disk I/O rate
rate(node_disk_read_bytes_total[5m]) + rate(node_disk_written_bytes_total[5m])

# Network traffic sum
sum(rate(node_network_receive_bytes_total[5m])) + sum(rate(node_network_transmit_bytes_total[5m]))
```

### Grafana API Usage

```bash
# Get all dashboards
curl -u admin:admin http://127.0.0.1:3001/api/dashboards/home

# Export dashboard
curl -u admin:admin http://127.0.0.1:3001/api/dashboards/uid/koinos-node > dashboard.json

# Import dashboard
curl -u admin:admin -X POST -H "Content-Type: application/json" \
  -d @dashboard.json http://127.0.0.1:3001/api/dashboards/db
```

### Integration with Alertmanager

Configure Prometheus Alertmanager for notifications:

1. Create `alertmanager.yml`
2. Update docker-compose.yml to add alertmanager
3. Configure alert rules in Prometheus
4. Set up notification channels (email, Slack, etc.)

## Additional Resources

- Prometheus Documentation: https://prometheus.io/docs/
- Grafana Documentation: https://grafana.com/docs/
- Node Exporter: https://github.com/prometheus/node_exporter
- cAdvisor: https://github.com/google/cadvisor
- PromQL Guide: https://prometheus.io/docs/prometheus/latest/querying/basics/

## Support

For issues:
1. Check logs: `docker compose logs`
2. Verify all services are running: `docker compose ps`
3. Review configuration files
4. Check Koinos documentation: https://docs.koinos.io/

