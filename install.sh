#!/bin/bash
set -euo pipefail

echo "Installing cpu-fan-control..."

# Ensure nct6775 module loads at boot
echo nct6775 | sudo tee /etc/modules-load.d/nct6775.conf > /dev/null
sudo modprobe nct6775 2>/dev/null || true

# Install script and service
sudo install -m 755 cpu_fan_control.sh /usr/local/bin/cpu_fan_control.sh
sudo install -m 644 cpu-fan-control.service /etc/systemd/system/cpu-fan-control.service

sudo systemctl daemon-reload
sudo systemctl enable --now cpu-fan-control.service

echo "Done. Check status:"
echo "  journalctl -u cpu-fan-control -f"
