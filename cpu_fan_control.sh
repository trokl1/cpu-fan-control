#!/bin/bash

# Fan control for HUANANZHI X10X99-16D (AST2500 BMC/IPMI).
# Uses the CPU package temperature from coretemp and controls the BMC fan zone.

set -uo pipefail

T_MIN=50
T_90=75
T_100=80
DUTY_MIN=17
DUTY_90=90
DUTY_MAX=100
STEP=3
INTERVAL=5
FAN_SENSOR="SYS_FAN8"

IPMITOOL="$(command -v ipmitool || true)"
if [ -z "$IPMITOOL" ]; then
  echo "ERROR: ipmitool is not installed" >&2
  exit 1
fi

TEMP_INPUT=""
for h in /sys/class/hwmon/hwmon*; do
  [ "$(cat "$h/name" 2>/dev/null)" = "coretemp" ] || continue
  for label in "$h"/temp*_label; do
    if [ "$(cat "$label" 2>/dev/null)" = "Package id 0" ]; then
      TEMP_INPUT="${label%_label}_input"
      break 2
    fi
  done
done

if [ -z "$TEMP_INPUT" ] || [ ! -r "$TEMP_INPUT" ]; then
  echo "ERROR: CPU package temperature sensor not found" >&2
  exit 1
fi

set_duty() {
  local duty="$1"
  [ "$duty" -ge "$DUTY_MIN" ] || duty="$DUTY_MIN"
  [ "$duty" -le "$DUTY_MAX" ] || duty="$DUTY_MAX"
  "$IPMITOOL" raw 0x0e 0x65 0 "$duty" >/dev/null
}

set_auto() {
  "$IPMITOOL" raw 0x0e 0x65 1 >/dev/null 2>&1 || true
}

cleanup() {
  echo "Restoring BMC automatic fan control"
  set_auto
}
trap cleanup EXIT
trap 'exit 0' INT TERM

calc_target() {
  local temp="$1"
  if [ "$temp" -ge "$T_100" ]; then
    echo "$DUTY_MAX"
  elif [ "$temp" -ge "$T_90" ]; then
    echo "$DUTY_90"
  elif [ "$temp" -le "$T_MIN" ]; then
    echo "$DUTY_MIN"
  else
    echo $(( DUTY_MIN + (temp - T_MIN) * (DUTY_90 - DUTY_MIN) / (T_90 - T_MIN) ))
  fi
}

smooth_duty() {
  local current="$1"
  local target="$2"
  if [ -z "$current" ]; then
    echo "$target"
  elif [ "$target" -gt "$current" ]; then
    [ $((target - current)) -gt "$STEP" ] && echo $((current + STEP)) || echo "$target"
  elif [ "$target" -lt "$current" ]; then
    [ $((current - target)) -gt "$STEP" ] && echo $((current - STEP)) || echo "$target"
  else
    echo "$current"
  fi
}

echo "CPU sensor: $TEMP_INPUT"
echo "BMC fan sensor: $FAN_SENSOR"
echo "Starting IPMI fan control (minimum ${DUTY_MIN}%, interval ${INTERVAL}s)"

current_duty=""
fail_count=0

while true; do
  temp_raw="$(cat "$TEMP_INPUT" 2>/dev/null || true)"
  if ! [[ "$temp_raw" =~ ^[0-9]+$ ]]; then
    fail_count=$((fail_count + 1))
    if [ "$fail_count" -ge 3 ]; then
      set_duty "$DUTY_MAX" || true
      current_duty="$DUTY_MAX"
      echo "WARN: CPU sensor unreadable; fans forced to 100%"
    fi
    sleep "$INTERVAL"
    continue
  fi

  fail_count=0
  temp=$((temp_raw / 1000))
  target="$(calc_target "$temp")"
  next="$(smooth_duty "$current_duty" "$target")"

  if [ "$next" != "$current_duty" ]; then
    if ! set_duty "$next"; then
      echo "ERROR: IPMI fan command failed; forcing 100%" >&2
      set_duty "$DUTY_MAX" || true
      current_duty="$DUTY_MAX"
      sleep "$INTERVAL"
      continue
    fi
    current_duty="$next"
  fi

  rpm="$($IPMITOOL sensor get "$FAN_SENSOR" 2>/dev/null | awk '/Sensor Reading/ {print $4; exit}')"
  [ -n "$rpm" ] || rpm="N/A"
  echo "CPU0: ${temp}°C -> ${current_duty}% | ${FAN_SENSOR}: ${rpm} RPM"
  sleep "$INTERVAL"
done
