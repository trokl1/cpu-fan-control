#!/bin/bash

# =============================================================================
# CPU Fan Control for dual-socket systems with NCT6779D Super I/O
# Reads PECI Agent temperatures from sysfs and applies a smooth PWM curve.
# =============================================================================

set -euo pipefail

# --- Auto-detect hwmon path for nct6779 ---
HWMON=""
for h in /sys/class/hwmon/hwmon*; do
  if [ "$(cat "$h/name" 2>/dev/null)" = "nct6779" ]; then
    HWMON="$h"
    break
  fi
done
if [ -z "$HWMON" ]; then
  echo "ERROR: nct6779 hwmon device not found!" >&2
  exit 1
fi
echo "Found nct6779 at $HWMON"

# --- Auto-detect PECI temperature sensors ---
TEMP_CPU1=""  # PECI Agent 0 -> CPU1
TEMP_CPU2=""  # PECI Agent 1 -> CPU2
for f in "$HWMON"/temp*_label; do
  case "$(cat "$f" 2>/dev/null)" in
    "PECI Agent 0") TEMP_CPU1="${f%_label}_input" ;;
    "PECI Agent 1") TEMP_CPU2="${f%_label}_input" ;;
  esac
done
if [ -z "$TEMP_CPU1" ] || [ -z "$TEMP_CPU2" ]; then
  echo "ERROR: PECI Agent sensors not found!" >&2
  exit 1
fi
echo "CPU1 sensor: $TEMP_CPU1"
echo "CPU2 sensor: $TEMP_CPU2"

# --- PWM to CPU mapping (board-specific, adjust if needed) ---
# pwm1 controls CPU2 fan
# pwm2 controls CPU1 fan
PWM_CPU1="$HWMON/pwm2"
PWM_CPU2="$HWMON/pwm1"
FAN_CPU1="$HWMON/fan2_input"
FAN_CPU2="$HWMON/fan1_input"

# --- Fan curve parameters ---
T_MIN=50      # Below this: minimum fan speed
T_90=75       # At this temp: 90% speed
T_100=80      # At and above: full speed
PWM_MIN=47    # ~18% — lowest stable RPM
PWM_90=230    # ~90%
PWM_MAX=255   # 100%
STEP=6        # Max PWM change per tick (smoothing)
INTERVAL=5    # Seconds between updates

# --- Switch to manual PWM control ---
echo 1 > "$HWMON/pwm1_enable"
echo 1 > "$HWMON/pwm2_enable"

# --- Restore automatic control on exit ---
cleanup() {
  echo "Restoring automatic fan control..."
  echo 0 > "$HWMON/pwm1_enable" 2>/dev/null
  echo 0 > "$HWMON/pwm2_enable" 2>/dev/null
  exit 0
}
trap cleanup SIGTERM SIGINT EXIT

# --- Functions ---
calc_pwm_target() {
  local temp="$1"
  if [ "$temp" -ge "$T_100" ]; then
    echo "$PWM_MAX"
  elif [ "$temp" -ge "$T_90" ]; then
    echo "$PWM_90"
  elif [ "$temp" -le "$T_MIN" ]; then
    echo "$PWM_MIN"
  else
    echo $(( PWM_MIN + (temp - T_MIN) * (PWM_90 - PWM_MIN) / (T_90 - T_MIN) ))
  fi
}

smooth_pwm() {
  local cur="$1"
  local target="$2"
  if [ -z "$cur" ]; then
    echo "$target"
    return
  fi
  local delta
  if [ "$target" -gt "$cur" ]; then
    delta=$((target - cur))
    [ "$delta" -gt "$STEP" ] && echo $((cur + STEP)) || echo "$target"
  elif [ "$target" -lt "$cur" ]; then
    delta=$((cur - target))
    [ "$delta" -gt "$STEP" ] && echo $((cur - STEP)) || echo "$target"
  else
    echo "$cur"
  fi
}

# --- Main loop ---
pwm_cpu1_cur=""
pwm_cpu2_cur=""
fail_count=0

echo "Starting fan control loop (interval: ${INTERVAL}s)"

while true; do
  temp_cpu1_raw=$(cat "$TEMP_CPU1" 2>/dev/null)
  temp_cpu2_raw=$(cat "$TEMP_CPU2" 2>/dev/null)

  if [ -z "$temp_cpu1_raw" ] || [ -z "$temp_cpu2_raw" ]; then
    fail_count=$((fail_count + 1))
    if [ "$fail_count" -ge 3 ]; then
      echo "$PWM_MAX" > "$PWM_CPU1"
      echo "$PWM_MAX" > "$PWM_CPU2"
      echo "WARN: sensors unreadable for ${fail_count} cycles, fans at 100%"
    fi
    sleep "$INTERVAL"
    continue
  fi
  fail_count=0

  temp_cpu1=$((temp_cpu1_raw / 1000))
  temp_cpu2=$((temp_cpu2_raw / 1000))

  pwm_cpu1_target=$(calc_pwm_target "$temp_cpu1")
  pwm_cpu1_cur=$(smooth_pwm "$pwm_cpu1_cur" "$pwm_cpu1_target")

  pwm_cpu2_target=$(calc_pwm_target "$temp_cpu2")
  pwm_cpu2_cur=$(smooth_pwm "$pwm_cpu2_cur" "$pwm_cpu2_target")

  echo "$pwm_cpu1_cur" > "$PWM_CPU1"
  echo "$pwm_cpu2_cur" > "$PWM_CPU2"

  fan_cpu1=$(cat "$FAN_CPU1" 2>/dev/null || echo "N/A")
  fan_cpu2=$(cat "$FAN_CPU2" 2>/dev/null || echo "N/A")
  pct_cpu1=$(( pwm_cpu1_cur * 100 / 255 ))
  pct_cpu2=$(( pwm_cpu2_cur * 100 / 255 ))

  echo "CPU1: ${temp_cpu1}°C -> ${pct_cpu1}% (${pwm_cpu1_cur}) ${fan_cpu1} RPM | CPU2: ${temp_cpu2}°C -> ${pct_cpu2}% (${pwm_cpu2_cur}) ${fan_cpu2} RPM"

  sleep "$INTERVAL"
done
