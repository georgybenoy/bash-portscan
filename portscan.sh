#!/usr/bin/env bash
# portscan.sh - simple TCP port scanner in Bash
# Requirements: bash (with /dev/tcp support), timeout (optional but recommended)
# Author: (you)
# License: MIT (put your preferred license in repo)

set -u
IFS=$'\n\t'

usage() {
  cat <<EOF
Usage: $0 -t target [-p ports] [-r] [-j concurrency] [-T timeout] [-o out_file] [-y]

Options:
  -t target         Target hostname or IP (required)
  -p ports          Ports to scan. Accepts:
                     single port (80),
                     comma list (22,80,443),
                     range (1-1024)
  -r                Scan a small list of common ports (overrides -p)
  -j concurrency    Number of concurrent workers (default: 200)
  -T timeout        Connection timeout in seconds per port (default: 3)
  -o out_file       Save results to file (optional)
  -y                Non-interactive (assume you have authorization)
  -h                Show this help

Examples:
  $0 -t 192.168.1.10 -p 1-1024
  $0 -t example.com -p 22,80,443 -j 50
  $0 -t 10.0.0.1 -r
EOF
  exit 1
}

# Default config
CONCURRENCY=200
TIMEOUT=3
OUTFILE=""
ASSUME_YES=0
PORTS=""
COMMON_PORTS="21,22,23,25,53,80,110,111,139,143,161,179,443,445,465,587,636,993,995,3306,3389,5900,8080"

while getopts ":t:p:rj:T:o:yh" opt; do
  case $opt in
    t) TARGET="$OPTARG" ;;
    p) PORTS="$OPTARG" ;;
    r) PORTS="$COMMON_PORTS" ;;
    j) CONCURRENCY="$OPTARG" ;;
    T) TIMEOUT="$OPTARG" ;;
    o) OUTFILE="$OPTARG" ;;
    y) ASSUME_YES=1 ;;
    h|*) usage ;;
  esac
done

if [ -z "${TARGET:-}" ]; then
  echo "Error: target (-t) is required."
  usage
fi

# Confirm authorization
if [ "$ASSUME_YES" -ne 1 ]; then
  echo "WARNING: Only scan hosts you own or are authorized to scan."
  read -rp "Do you have authorization to scan ${TARGET}? (yes/no) " resp
  case "$resp" in
    y|Y|yes|Yes) ;;
    *) echo "Aborted. Get explicit authorization first." ; exit 2 ;;
  esac
fi

# Expand ports string into an array of ports
expand_ports() {
  local pstr="$1"
  local -a out=()
  IFS=',' read -r -a pieces <<< "$pstr"
  for piece in "${pieces[@]}"; do
    if [[ "$piece" =~ ^([0-9]+)-([0-9]+)$ ]]; then
      start=${BASH_REMATCH[1]}
      end=${BASH_REMATCH[2]}
      if (( start > end )); then
        tmp=$start; start=$end; end=$tmp
      fi
      for ((port=start; port<=end; port++)); do
        out+=("$port")
      done
    elif [[ "$piece" =~ ^[0-9]+$ ]]; then
      out+=("$piece")
    else
      echo "Invalid port token: $piece" >&2
      exit 3
    fi
  done
  # Remove duplicates and sort numerically
  printf "%s\n" "${out[@]}" | sort -n -u
}

PORT_LIST=()
if [ -z "$PORTS" ]; then
  echo "No ports specified. Use -p or -r. See -h for help."
  exit 1
else
  # read expanded ports into array
  mapfile -t PORT_LIST < <(expand_ports "$PORTS")
fi

# scanner function uses bash /dev/tcp with timeout if available
scan_port() {
  local target="$1"
  local port="$2"
  local to="$3"

  # prefer timeout binary if available
  if command -v timeout >/dev/null 2>&1; then
    if timeout "${to}" bash -c "echo > /dev/tcp/${target}/${port}" >/dev/null 2>&1; then
      echo "$port: open"
    else
      echo "$port: closed"
    fi
  else
    # fallback - short attempt (may hang on some systems)
    (echo > /dev/tcp/"${target}"/"${port}") >/dev/null 2>&1 && echo "$port: open" || echo "$port: closed"
  fi
}

# Concurrency control: simple semaphore using jobs count
running_jobs() {
  jobs -rp | wc -l
}

RESULTS=()
# Loop and spawn background workers
for port in "${PORT_LIST[@]}"; do
  # throttle
  while [ "$(running_jobs)" -ge "$CONCURRENCY" ]; do
    sleep 0.02
  done

  # spawn scan in background and collect output to a temp file
  {
    scan_port "$TARGET" "$port" "$TIMEOUT"
  } &
done

wait

# After all jobs done: re-scan sequentially to collect results reliably (safer for output ordering)
# (Because background jobs can interleave output)
RESULTS=()
for port in "${PORT_LIST[@]}"; do
  RESULTS+=("$(scan_port "$TARGET" "$port" "$TIMEOUT")")
done

# Print and optionally save
for line in "${RESULTS[@]}"; do
  echo "$line"
done

if [ -n "$OUTFILE" ]; then
  printf "%s\n" "${RESULTS[@]}" > "$OUTFILE"
  echo "Saved results to $OUTFILE"
fi

exit 0

