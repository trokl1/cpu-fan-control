#!/bin/bash
set -euo pipefail

echo "Installing cpu-fan-control..."

if ! command -v ipmitool >/dev/null 2>&1; then
  echo "Installing ipmitool..."
  sudo apt-get update
  sudo apt-get install -y ipmitool
fi

# Install script and service
sudo install -m 755 cpu_fan_control.sh /usr/local/bin/cpu_fan_control.sh
sudo install -m 644 cpu-fan-control.service /etc/systemd/system/cpu-fan-control.service

sudo systemctl daemon-reload
sudo systemctl enable --now cpu-fan-control.service

echo "Done. Check status:"
echo "  journalctl -u cpu-fan-control -f"
