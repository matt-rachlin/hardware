#!/usr/bin/env bash
# mcon-heartbeat: push one status line to the m-con net node over UDP, once per run. Run it from a
# systemd timer or cron every minute on every host you want watched (tools/mcon-heartbeat/*.service, *.timer,
# or the NixOS module beside them).
# Line format, kept short because the node stores 35 characters after the name:
#   host=<name> up=<days>d ld=<1 min load, 1 decimal> m=<mem used %> d=<root used %> [g=<gpu util %>] [ol=ok|down]
# Usage: mcon-heartbeat.sh [node-ip] [port]      defaults: MCON_NET_IP / MCON_NET_PORT, else 192.168.1.250 9999
# generated_by: claude-fable-5-1 (D-61)
set -euo pipefail

node="${1:-${MCON_NET_IP:-192.168.1.250}}"
port="${2:-${MCON_NET_PORT:-9999}}"

name="${MCON_HOST_NAME:-$(hostname -s)}"
read -r up _ < /proc/uptime
updays=$(( ${up%.*} / 86400 ))
read -r load _ < /proc/loadavg
load=$(printf '%.1f' "$load")
mem=$(awk '/MemTotal/ {t=$2} /MemAvailable/ {a=$2} END {printf "%d", (t-a)*100/t}' /proc/meminfo)
disk=$(df -P / | awk 'NR==2 {gsub("%","",$5); print $5}')
line="host=$name up=${updays}d ld=$load m=$mem d=$disk"

if command -v nvidia-smi >/dev/null 2>&1; then
    gpu=$(nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits 2>/dev/null | head -1 || true)
    [ -n "$gpu" ] && line="$line g=$gpu"
fi
ollama_url="${MCON_OLLAMA_URL:-http://127.0.0.1:11434}"
if command -v curl >/dev/null 2>&1; then
    if curl -fsS -m 2 "$ollama_url/api/tags" >/dev/null 2>&1; then
        line="$line ol=ok"
    elif systemctl is-enabled ollama >/dev/null 2>&1; then
        line="$line ol=down"
    fi
fi

# bash's /dev/udp needs no netcat. One datagram, fire and forget.
exec 3>"/dev/udp/$node/$port"
printf '%s\n' "$line" >&3
exec 3>&-
