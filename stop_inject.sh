#!/bin/bash
#
# stop_inject.sh
# Autodetect monitor interface, stop monitor mode and restart NetworkManager.
#

echo "[*] stop_inject.sh — restore wireless interface to managed mode"

# find monitor interfaces
MONS=($(iw dev 2>/dev/null | awk '/Interface/ {iface=$2; getline; if ($2=="monitor") print iface}'))
if [ ${#MONS[@]} -eq 0 ]; then
  # also check typical airmon-ng rename pattern
  MONS_ALT=($(ip link show | awk -F: '/mon|mon[0-9]/ {gsub(/ /,"",$2); print $2}'))
  MONS=("${MONS[@]}" "${MONS_ALT[@]}")
fi

if [ ${#MONS[@]} -eq 0 ]; then
  echo "[!] No monitor interface detected. Attempting to find wlan* interfaces to set managed."
  # pick first wireless iface
  IFACE=$(iw dev 2>/dev/null | awk '/Interface/ {print $2; exit}')
  if [ -z "$IFACE" ]; then
    echo "[!] No wireless interface found. Exiting."
    exit 1
  fi
  echo "[*] Will try to restore $IFACE to managed."
  sudo ip link set "$IFACE" down 2>/dev/null || true
  sudo iw dev "$IFACE" set type managed 2>/dev/null || true
  sudo ip link set "$IFACE" up 2>/dev/null || true
else
  for m in "${MONS[@]}"; do
    echo "[*] Restoring interface $m"
    # if airmon-ng used, try stop
    if command -v airmon-ng >/dev/null 2>&1; then
      echo "[*] Trying: sudo airmon-ng stop $m"
      sudo airmon-ng stop "$m" || true
    fi
    sudo ip link set "$m" down 2>/dev/null || true
    sudo iw dev "$m" set type managed 2>/dev/null || true
    sudo ip link set "$m" up 2>/dev/null || true
  done
fi

echo "[*] Restarting NetworkManager (if present)..."
sudo systemctl restart NetworkManager || sudo service NetworkManager restart || true

echo "[*] Done. Verify with: ip link show && iw dev && nmcli device status"
