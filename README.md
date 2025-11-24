# bash-portscan

A simple, responsibly-designed TCP port scanner written in Bash.

> ⚠️ **Important:** Only scan systems and networks you own or have explicit authorization to test.

## Features
- Scan ports by range or comma-separated list
- Simple concurrency control
- Per-port timeout
- Save results to a file
- Interactive confirmation (can be bypassed with `-y`)

## Requirements
- `bash` (with `/dev/tcp` support)
- `timeout` (recommended) — optional but prevents hanging
- POSIX-compatible environment (Linux, macOS with bash)

## Usage
```bash
# basic scan (1..1024)
./portscan.sh -t 192.168.1.10 -p 1-1024

# scan specific ports
./portscan.sh -t example.com -p 22,80,443 -j 50 -T 2 -o results.txt

# small common ports (built-in)
./portscan.sh -t 10.0.0.5 -r

# non-interactive (assume authorization)
./portscan.sh -t 10.0.0.5 -p 1-1024 -y
