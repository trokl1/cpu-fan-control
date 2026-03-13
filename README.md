# cpu-fan-control

Userspace fan control for dual-socket Linux systems with **Nuvoton NCT6779D** Super I/O chip.

Reads CPU temperatures via PECI agents directly from sysfs (no `lm-sensors` dependency at runtime) and applies a smooth PWM curve. Runs as a systemd service.

## Features

- **Auto-detection** of hwmon path and PECI temperature sensors — survives hwmon renumbering across reboots
- **Smooth ramping** — PWM changes are capped per tick to avoid sudden fan speed jumps
- **Fail-safe** — if temperature readings fail 3 times in a row, fans go to 100%
- **Clean shutdown** — restores automatic (BIOS) fan control when the service stops

## Fan Curve

| Temperature | PWM      | Fan Speed |
|-------------|----------|-----------|
| ≤ 50°C     | 47 (18%) | Minimum   |
| 50–75°C    | Linear   | 18–90%    |
| 75–80°C    | 230 (90%)| High      |
| ≥ 80°C     | 255      | Full      |

Ramp step: ±6 PWM per 5-second tick.

## Requirements

- Linux with `nct6775` kernel module (most distros include it)
- Dual-socket board where NCT6779D manages CPU fans via PWM
- Root access (writes to `/sys/class/hwmon/`)

## Install

```bash
git clone https://github.com/trokl1/cpu-fan-control.git
cd cpu-fan-control
chmod +x install.sh
./install.sh
```

## Uninstall

```bash
./uninstall.sh
```

## Check Status

```bash
# Live log
journalctl -u cpu-fan-control -f

# Service status
systemctl status cpu-fan-control
```

## Configuration

Edit the parameters at the top of `cpu_fan_control.sh`:

| Variable  | Default | Description                         |
|-----------|---------|-------------------------------------|
| `T_MIN`   | 50      | Temperature for minimum fan speed   |
| `T_90`    | 75      | Temperature for 90% fan speed       |
| `T_100`   | 80      | Temperature for full speed          |
| `PWM_MIN` | 47      | Minimum PWM value (~18%)            |
| `PWM_90`  | 230     | PWM at T_90 (~90%)                  |
| `STEP`    | 6       | Max PWM change per tick (smoothing) |
| `INTERVAL`| 5       | Seconds between updates             |

### PWM-to-CPU Mapping

The default mapping assumes:
- `pwm1` → CPU2 fan
- `pwm2` → CPU1 fan

If your board is wired differently, change `PWM_CPU1`, `PWM_CPU2`, `FAN_CPU1`, `FAN_CPU2` in the script.

## How It Works

1. Finds the NCT6779D hwmon device by scanning `/sys/class/hwmon/*/name`
2. Locates PECI Agent 0/1 temperature inputs by reading `temp*_label`
3. Switches fans to manual PWM mode (`pwm*_enable = 1`)
4. Every 5 seconds: reads temps → calculates target PWM → applies smoothing → writes PWM
5. On SIGTERM/SIGINT: restores automatic mode (`pwm*_enable = 0`)

## License

MIT
