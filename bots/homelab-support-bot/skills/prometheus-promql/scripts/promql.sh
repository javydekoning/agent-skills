#!/usr/bin/env bash
# PromQL against the homelab Prometheus (kube-prometheus-stack), through the
# Kubernetes API server's service proxy (`kubectl get --raw`). No port-forward.
#
# Usage: promql.sh <command> [args] [options]
#
#   query  '<promql>'        Instant query, biggest value first. Prints: value  labels
#   range  '<promql>'        Range query. Prints: time  value  labels
#   alerts                   Alerts Prometheus has pending or firing (before Alertmanager)
#   rules  [regex]           Alerting rules (name matches regex): state, health, last error
#   rule   '<alertname>'     One alert rule in full: group, expr, for, labels, annotations
#   targets                  Scrape targets that are not up, with the last error
#   labels [name]            Label names, or the values of one label
#   raw    '<path?params>'   GET any Prometheus API path, e.g. '/api/v1/status/tsdb'
#
# Options:
#   --since <dur>   `range`: how far back (default 1h). Units s, m, h, d, w.
#   --step <dur>    `range`: resolution (default: since/60, at least 15s).
#   --time <t>      `query`: evaluation time, RFC3339 or unix seconds (default now).
#   --json          Print Prometheus's JSON response instead of a table.
#
# Context: kube_context in ~/.config/ai-skills/homelab-support-bot.yaml.
# Env: HOMELAB_KUBE_CONTEXT (overrides it), KUBECTL (default: kubectl).
# Needs kubectl and jq.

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
BASE=/api/v1/namespaces/monitoring/services/http:kube-prometheus-stack-prometheus:9090/proxy

usage() {
  sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"
  exit "${1:-0}"
}
die() {
  echo "promql.sh: $*" >&2
  exit 2
}

[ $# -ge 1 ] || usage 2
cmd="$1"
shift
case "$cmd" in -h | --help | help) usage 0 ;; esac

since=1h step="" at="" json=0
args=()
while [ $# -gt 0 ]; do
  case "$1" in
    --since)
      since="${2:?--since needs a value}"
      shift 2
      ;;
    --step)
      step="${2:?--step needs a value}"
      shift 2
      ;;
    --time)
      at="${2:?--time needs a value}"
      shift 2
      ;;
    --json)
      json=1
      shift
      ;;
    -h | --help) usage 0 ;;
    --*) die "unknown option $1 (see --help)" ;;
    *)
      args+=("$1")
      shift
      ;;
  esac
done

enc() { jq -rn --arg v "$1" '$v|@uri'; }

seconds() { # 90s / 30m / 6h / 2d / 1w -> seconds
  local n="${1%[smhdw]}" u="${1##*[0-9]}"
  case "$n" in '' | *[!0-9]*) die "bad duration '$1' (use e.g. 30m, 6h, 2d)" ;; esac
  case "$u" in
    s) echo "$n" ;; m) echo $((n * 60)) ;; h) echo $((n * 3600)) ;;
    d) echo $((n * 86400)) ;; w) echo $((n * 604800)) ;;
    *) die "bad duration '$1' (use e.g. 30m, 6h, 2d)" ;;
  esac
}

get() { # path-with-query -> JSON on stdout; exits non-zero with Prometheus's message on error
  local out body msg
  if ! out="$("$KUBECTL" --context "$CTX" get --raw "$BASE$1" --request-timeout=90s 2>&1)"; then
    # kubectl hides the response body of a 4xx/5xx. Ask again at -v=8, which
    # logs it, to show Prometheus's actual message (e.g. the parse error). A
    # short timeout, so a query that timed out doesn't take another 90s to report.
    body="$("$KUBECTL" --context "$CTX" get --raw "$BASE$1" --request-timeout=10s -v=8 2>&1 >/dev/null |
      sed -n 's/.*"Response Body" body="\(.*\)"$/\1/p' | tail -n 1 || true)"
    # The logged body is Go-quoted JSON; unquote it and keep only "error".
    msg="$(printf '%s' "$body" | sed -e 's/\\"/"/g' -e 's/\\\\/\\/g' | jq -r '.error // empty' 2>/dev/null || true)"
    if [ -n "$msg" ]; then
      echo "Prometheus: $msg" >&2
    elif [ -n "$body" ]; then
      echo "Prometheus: $body" >&2
    else echo "$out" >&2; fi
    exit 1
  fi
  printf '%s\n' "$out"
}

need_arg() { [ "${#args[@]}" -ge 1 ] || die "$cmd needs an argument (see --help)"; }

JQ_LIB='
  def labels: to_entries | map("\(.key)=\"\(.value)\"") | join(",") | "{\(.)}";
  def check: if .status != "success" then error("Prometheus: \(.error // .)") else . end;
'

emit() { # program [jq args...]: JSON on stdin; as-is with --json, else run the jq table program
  local prog="$1"
  shift
  if [ "$json" = 1 ]; then cat; else jq -r "$@" "$JQ_LIB$prog"; fi
}

case "$cmd" in
  query)
    need_arg
    q="/api/v1/query?query=$(enc "${args[0]}")"
    [ -z "$at" ] || q="$q&time=$(enc "$at")"
    get "$q" | emit '
      check
      | if .data.resultType == "scalar" or .data.resultType == "string" then .data.result[1]
        elif (.data.result | length) == 0 then "(no series: nothing matched)"
        elif .data.resultType == "matrix" then .data.result[] | (.metric | labels) as $m | .values[] | "\(.[0] | todate)  \(.[1])  \($m)"
        else .data.result | sort_by(.value[1] | tonumber? // 0) | reverse | .[] | "\(.value[1])  \(.metric | labels)"
        end'
    ;;

  range)
    need_arg
    secs="$(seconds "$since")"
    now="$(date +%s)"
    if [ -n "$step" ]; then st="$(seconds "$step")"; else
      st=$((secs / 60))
      [ "$st" -ge 15 ] || st=15
    fi
    get "/api/v1/query_range?query=$(enc "${args[0]}")&start=$((now - secs))&end=$now&step=$st" | emit '
      check
      | if (.data.result | length) == 0 then "(no series: nothing matched)" else
          .data.result[] | (.metric | labels) as $m | .values[] | "\(.[0] | todate)  \(.[1])  \($m)"
        end'
    ;;

  alerts)
    get "/api/v1/alerts" | emit '
      check
      | if (.data.alerts | length) == 0 then "(none)" else
          .data.alerts | sort_by(.state) | .[]
          | "\(.state)  \(.labels.alertname)  \(.labels | del(.alertname) | labels)  since \(.activeAt[0:19])Z  value=\(.value)"
        end'
    ;;

  rules)
    re="${args[0]:-.}"
    jq -n --arg re "$re" '"" | test($re)' >/dev/null 2>&1 || die "bad regex '$re'"
    get "/api/v1/rules?type=alert" | emit '
      check
      | [ .data.groups[] | .name as $g | .rules[] | select(.name | test($re)) | . + {group: $g} ]
      | if length == 0 then "(no alert rules match)" else .[]
          | "\(.state)  \(.name)  group=\(.group)  health=\(.health)\(if (.lastError // "") != "" then "  error=" + .lastError else "" end)"
        end' --arg re "$re"
    ;;

  rule)
    need_arg
    get "/api/v1/rules?type=alert" | emit '
      check
      | [ .data.groups[] | .name as $g | .file as $f | .rules[] | select(.name == $name) | . + {group: $g, file: $f} ]
      | if length == 0 then "(no alert rule named \($name))" else .[]
          | "group: \(.group)  (\(.file))\nstate: \(.state)  health: \(.health)\nfor: \(.duration)s\nexpr: \(.query)\nlabels: \(.labels | labels)\nannotations:\n\(.annotations | to_entries | map("  \(.key): \(.value)") | join("\n"))\n"
        end' --arg name "${args[0]}"
    ;;

  targets)
    get "/api/v1/targets?state=active" | emit '
      check
      | [ .data.activeTargets[] | select(.health != "up") ]
      | if length == 0 then "(all active targets are up)" else .[]
          | "\(.health)  job=\(.labels.job // "-")  \(.scrapeUrl)  \(.lastError)"
        end'
    ;;

  labels)
    if [ "${#args[@]}" -ge 1 ]; then p="/api/v1/label/$(enc "${args[0]}")/values"; else p="/api/v1/labels"; fi
    get "$p" | emit 'check | .data[]'
    ;;

  raw)
    need_arg
    p="${args[0]}"
    case "$p" in /*) ;; *) p="/$p" ;; esac
    get "$p"
    ;;

  *) die "unknown command '$cmd' (see --help)" ;;
esac
