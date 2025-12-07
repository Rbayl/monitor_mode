#!/bin/bash
#
# start_inject.sh
# Autodetect wireless interface, switch to monitor mode, test packet injection.
# Use only on lab / authorized targets.
#

# Helper: print and run
run() { echo "+ $*"; "$@"; }

echo "[*] start_inject.sh — autodetect wireless interface"

# Try to find wireless interfaces via `iw`
IFS=$'\n'
WLIST=($(iw dev 2>/dev/null | awk '/Interface/ {print $2}'))
unset IFS

if [ ${#WLIST[@]} -eq 0 ]; then
  echo "[!] No wireless interface found via 'iw dev'. Exiting."
  exit 1
fi

# Prefer non-monitor interface if possible (managed type)
CHOSEN=""
for ifc in "${WLIST[@]}"; do
  # check type with iw
  TYPE=$(iw dev "$ifc" info 2>/dev/null | awk '/type/ {print $2}' || true)
  if [ "$TYPE" != "monitor" ]; then
    CHOSEN="$ifc"
    break
  fi
done

# fallback: pick first found
if [ -z "$CHOSEN" ]; then
  CHOSEN="${WLIST[0]}"
fi

echo "[*] Candidate interface: $CHOSEN"

# Kill NetworkManager / interfering processes (use airmon-ng if available)
if command -v airmon-ng >/dev/null 2>&1; then
  echo "[*] Running: airmon-ng check kill"
  sudo airmon-ng check kill || true
else
  echo "[*] airmon-ng not found. Stopping NetworkManager temporarily."
  sudo systemctl stop NetworkManager || sudo service NetworkManager stop || true
fi

# Try to set monitor mode with iw (preferred)
echo "[*] Trying 'iw' to set monitor mode on $CHOSEN"
sudo ip link set "$CHOSEN" down 2>/dev/null || true
if sudo iw dev "$CHOSEN" set type monitor 2>/dev/null; then
  sudo ip link set "$CHOSEN" up
  MON_IF="$CHOSEN"
  echo "[*] Successfully set $CHOSEN to monitor mode (no rename)."
else
  echo "[!] 'iw' method failed or not supported, falling back to airmon-ng start (which may rename interface)."
  if command -v airmon-ng >/dev/null 2>&1; then
    sudo airmon-ng start "$CHOSEN"
    # find new monitor interface (look for <ifc>mon or any interface with type monitor)
    MON_CAND=$(iw dev 2>/dev/null | awk '/Interface/ {print $2}')
    # prefer a iface that contains original name + 'mon'
    MON_IF=""
    for m in $MON_CAND; do
      if [[ "$m" == "${CHOSEN}mon" ]]; then MON_IF="$m"; break; fi
    done
    if [ -z "$MON_IF" ]; then
      # pick first interface with type monitor
      MON_IF=$(iw dev 2>/dev/null | awk '/Interface/ {print $2; getline; if ($1=="type" && $2=="monitor") print $2}' | head -n1)
      # fallback simple parse
      if [ -z "$MON_IF" ]; then
        MON_IF="${CHOSEN}mon"
      fi
    fi
  else
    echo "[!] airmon-ng not available and iw failed. Cannot enable monitor mode. Exiting."
    exit 2
  fi
fi

echo "[*] Monitor interface to use: $MON_IF"

# Ensure interface up
sudo ip link set "$MON_IF" up 2>/dev/null || true

# Small pause
sleep 1

# Run injection test (aireplay-ng -9) if available
if command -v aireplay-ng >/dev/null 2>&1; then
  echo "[*] Running injection test (aireplay-ng -9 $MON_IF)."
  echo "    Ctrl+C to cancel test once you see TX packets / 'Injection is working!'"
  sudo timeout 15s aireplay-ng -9 "$MON_IF" || true
else
  echo "[!] aireplay-ng not found. Install aircrack-ng to test injection."
fi

echo "[*] Done. Use $MON_IF for scanning (airodump-ng / wash / oneshot)."
echo "[*] When finished run: sudo ./stop_inject.sh  (or manually restore managed mode)."
