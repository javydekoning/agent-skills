#!/usr/bin/env bash
# amtool for the homelab Alertmanager, run inside its own pod with kubectl exec.
# The Alertmanager image ships amtool, so nothing has to be installed locally,
# and it talks to localhost:9093, so no ingress or port-forward is involved.
#
# Usage: amtool.sh <amtool args...>
#
#   amtool.sh alert query                       firing alerts (add -o extended for labels)
#   amtool.sh alert query --silenced --inhibited
#   amtool.sh silence query                     active silences (--expired: expired ones)
#   amtool.sh silence add --author=homelab-support-bot --duration=2h --comment='why' alertname=X namespace=Y
#   amtool.sh silence expire <id>
#   amtool.sh config routes                     routing tree
#   amtool.sh config routes test alertname=X namespace=Y
#   amtool.sh config show                       running config
#
# Context: kube_context in ~/.config/ai-skills/homelab-support-bot.yaml.
# Env: HOMELAB_KUBE_CONTEXT (overrides it), KUBECTL (default: kubectl).

set -euo pipefail

CONFIG="$HOME/.config/ai-skills/homelab-support-bot.yaml"
CTX="${HOMELAB_KUBE_CONTEXT:-}"
if [ -z "$CTX" ] && [ -f "$CONFIG" ]; then
  CTX="$(sed -n 's/^kube_context:[[:space:]]*["'\'']\{0,1\}\([^"'\''#[:space:]]*\).*/\1/p' "$CONFIG")"
fi
[ -n "$CTX" ] || {
  echo "$(basename "$0"): no kube context: set kube_context in $CONFIG (homelab-profile-setup)" >&2
  exit 2
}
KUBECTL="${KUBECTL:-kubectl}"

if [ $# -eq 0 ] || [ "$1" = "-h" ] || [ "$1" = "--help" ]; then
  sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"
  [ $# -gt 0 ] && exit 0 || exit 2
fi

exec "$KUBECTL" --context "$CTX" exec -n monitoring \
  statefulset/alertmanager-kube-prometheus-stack-alertmanager -c alertmanager -- \
  amtool --alertmanager.url=http://localhost:9093 "$@"
