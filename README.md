# cpu-fan-control

Userspace fan control for the HUANANZHI X10X99-16D motherboard with an
ASPEED AST2500 BMC.

The service reads the CPU package temperature from the Linux `coretemp`
hwmon driver and controls the motherboard BMC fan zone through local IPMI.

## Fan curve

| CPU temperature | Fan duty |
|-----------------|----------|
| 50 C or below   | 17%      |
| 50-75 C         | Linear   |
| 75 C            | 90%      |
| 80 C or above   | 100%     |

Changes are limited to 3 percentage points every 5 seconds. If the CPU
temperature cannot be read for three cycles, the service forces 100% duty.
Stopping the service restores automatic BMC fan control.

## Requirements

- HUANANZHI X10X99-16D with AST2500 BMC
- Linux `coretemp` driver
- `ipmitool` (installed automatically by `install.sh` on Debian/Ubuntu)
- root access

## Install

```bash
chmod +x install.sh
./install.sh
```

## Status

```bash
systemctl status cpu-fan-control
journalctl -u cpu-fan-control -f
```

## Uninstall

```bash
./uninstall.sh
```
