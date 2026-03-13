#!/bin/bash
set -euo pipefail

echo "Uninstalling cpu-fan-control..."

sudo systemctl disable --now cpu-fan-control.service 2>/dev/null || true
sudo rm -f /etc/systemd/system/cpu-fan-control.service
sudo rm -f /usr/local/bin/cpu_fan_control.sh
sudo rm -f /etc/modules-load.d/nct6775.conf
sudo systemctl daemon-reload

echo "Done. Fan control returned to BIOS/automatic."
