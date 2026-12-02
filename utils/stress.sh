#!/bin/bash

# The purpose of this script is to help drain the battery quickly
# for battery calibrations by maxing out each of the CPU cores.

# Function to get the reported battery percentage.
getBatteryPercent() {
    pmset -g batt | grep -o '[0-9]\{1,3\}%' | head -n 1 | tr -d '%'
}

# Function to check if the mac is charging. Useful since Aldente uses the Hardware
# battery percentage, which may differ than the reading we get with this script.
isCharging() {
    state=$(ioreg -rc AppleSmartBattery | grep '"IsCharging"' | head -n1 | cut -d= -f2 | tr -d '[:space:]')

    if [[ "$state" == "Yes" || "$state" == "1" ]]; then
        return 0  # Charging
    else
        return 1  # Not charging
    fi
}

termProcesses() {
    killall yes
    killall caffeinate
}

# Cleanup, in case script is terminated unexpectedly.
cleanup() {
    echo -e "\nInterrupted. Cleaning up..."
    killall yes 2>/dev/null
    killall caffeinate 2>/dev/null
    echo "All processes spawned by script have been terminated."
    exit 1
}

trap cleanup SIGINT SIGTERM

# Prompt user for target battery percent
read -rp "Enter target battery percentage to stop at (e.g., 15): " target

# Validate input is a number between 1-99.
if ! [[ "$target" =~ ^[0-9]+$ ]] || [ "$target" -ge 100 ] || [ "$target" -le 0 ]; then
    echo "Invalid input. Please enter a number between 1 and 99."
    exit 1
fi

# Get the number of logical CPU cores.
coreCount=$(sysctl -n hw.logicalcpu)

echo "Starting stress on ${coreCount} cores until battery reaches ${target}%..."

# Run one `yes` command per core.
for ((i = 0; i < coreCount; i++)); do
    yes > /dev/null &
done

# Prevent system sleep.
caffeinate -dimsu &

# Poll the battery level, and terminate once threshold is met.
BatteryPollInterval=30
while true; do
    percent=$(getBatteryPercent)

    if [[ -z "$percent" ]]; then
        echo "Could not determine battery level. Retrying..."
        sleep $BatteryPollInterval
        continue
    fi

    echo "Battery at ${percent}%..."

    # Terminate immediately is Aldente has resumed system charging.
    if isCharging; then
        echo "Mac is charging. Stopping stress processes..."
        termProcesses
        break
    fi

    if [[ "$percent" -le "$target" ]]; then
        echo "Battery target reached. Stopping stress processes..."
        termProcesses
        break
    fi

    sleep $BatteryPollInterval
done

echo "Done."
