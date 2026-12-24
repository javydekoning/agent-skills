#!/usr/bin/env bash
# LogQL against the homelab Loki, through the Kubernetes API server's service
# proxy (`kubectl get --raw`). No port-forward, no logcli, no ingress.
#
# Usage: logql.sh <command> [args] [options]
#
#   logs   '<logql>'          Log lines, newest first. Prints: time  ns/pod/container  level  line
#   count  '<logql metric>'   Instant metric query, biggest value first.
#                             e.g. 'sum by (app) (count_over_time({namespace="x"} |= "timeout" [1h]))'
#   series '<logql metric>'   Metric query over a time range. Prints: time  value  labels
#   labels [name] [selector]  Label names, or the values of one label (optionally within a selector)
#   streams '<selector>'      Label sets of the streams that match a selector
#   volume  '<selector>'      Bytes ingested, biggest first, grouped by the selector's labels
#                             or by --by
#   rules                     Loki ruler (log alert) rules and their state, plus firing log alerts
#   raw    '<path?params>'    GET any Loki API path, e.g. '/loki/api/v1/status/buildinfo'
#
# Options:
#   --since <dur>    How far back to look (default 1h). Ignored when --start is set.
#                    Not for `count`: put the window in the query, e.g. count_over_time(...[6h]).
#   --start <t>      RFC3339 (2026-12-21T08:00:00Z) or unix nanoseconds. Not for `count`.
#   --end <t>        Same formats. Default: now. For `count`, the evaluation time.
#   --limit <n>      Max log lines for `logs` (default 100; Loki allows up to 5000),
#                    or max entries for `volume` (default 20).
#   --step <dur>     Resolution for `series` (default: Loki picks).
#   --forward        `logs`: oldest first instead of newest first.
#   --by <labels>    `volume`: group by these labels, comma-separated (e.g. namespace,app).
#   --cut <n>        Cut each log line to n characters (default 400, 0 = never).
#   --json           Print Loki's JSON response instead of a table.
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
BASE=/api/v1/namespaces/monitoring/services/http:loki:3100/proxy

usage() {
  sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"
  exit "${1:-0}"
}
die() {
  echo "logql.sh: $*" >&2
  exit 2
}

[ $# -ge 1 ] || usage 2
cmd="$1"
shift
case "$cmd" in -h | --help | help) usage 0 ;; esac

since=1h start="" end="" limit="" step="" direction=backward by="" cut=400 json=0
args=()
while [ $# -gt 0 ]; do
  case "$1" in
    --since)
      since="${2:?--since needs a value}"
      shift 2
      ;;
    --start)
      start="${2:?--start needs a value}"
      shift 2
      ;;
    --end)
      end="${2:?--end needs a value}"
      shift 2
      ;;
    --limit)
      limit="${2:?--limit needs a value}"
      shift 2
      ;;
    --step)
      step="${2:?--step needs a value}"
      shift 2
      ;;
    --forward)
      direction=forward
      shift
      ;;
    --by)
      by="${2:?--by needs a value}"
      shift 2
      ;;
    --cut)
      cut="${2:?--cut needs a value}"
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

# Time-range params shared by most endpoints.
range_params() {
  if [ -n "$start" ]; then
    printf '&start=%s' "$(enc "$start")"
  else
    printf '&since=%s' "$(enc "$since")"
  fi
  [ -z "$end" ] || printf '&end=%s' "$(enc "$end")"
}

get() { # path-with-query -> JSON on stdout; exits non-zero with Loki's message on error
  local out body
  if ! out="$("$KUBECTL" --context "$CTX" get --raw "$BASE$1" --request-timeout=90s 2>&1)"; then
    # kubectl hides the response body of a 4xx/5xx ("rejected our request for
    # an unknown reason"). Ask again at -v=8, which logs it, to show Loki's
    # actual message (e.g. the LogQL parse error). A short timeout, so a query
    # that failed by timing out doesn't take another 90s to report.
    body="$("$KUBECTL" --context "$CTX" get --raw "$BASE$1" --request-timeout=10s -v=8 2>&1 >/dev/null |
      sed -n 's/.*"Response Body" body="\(.*\)"$/\1/p' | tail -n 1 || true)"
    if [ -n "$body" ]; then echo "Loki: $body" >&2; else echo "$out" >&2; fi
    exit 1
  fi
  printf '%s\n' "$out"
}

need_arg() { [ "${#args[@]}" -ge 1 ] || die "$cmd needs a LogQL argument (see --help)"; }

# jq helpers shared by the table views.
JQ_LIB='
  def ts: (.[0:10] | tonumber | todate | .[0:19]) + "." + .[10:13] + "Z";
  def labels: to_entries | map("\(.key)=\"\(.value)\"") | join(",") | "{\(.)}";
  def check: if .status != "success" then error("Loki: \(.error // .message // .)") else . end;
'

case "$cmd" in
  logs)
    need_arg
    r="$(get "/loki/api/v1/query_range?query=$(enc "${args[0]}")&limit=${limit:-100}&direction=$direction$(range_params)")"
    if [ "$json" = 1 ]; then
      printf '%s\n' "$r"
      exit 0
    fi
    printf '%s\n' "$r" | jq -r --arg dir "$direction" --argjson cut "$cut" "$JQ_LIB"'
      check
      | if .data.resultType != "streams" then error("not a log query; use `count` or `series` for metric queries") else . end
      | [ .data.result[] | .stream as $s | .values[] | {t: .[0], s: $s, l: .[1]} ]
      | sort_by(.t) | (if $dir == "backward" then reverse else . end)
      | if length == 0 then "(no lines)" else
          .[] | [ (.t | ts),
                  "\(.s.namespace // .s.datasource // "-")/\(.s.pod // .s.service_name // "-")/\(.s.container // "-")",
                  (.s.detected_level // .s.level // "-"),
                  (.l | gsub("\n"; "\\n") | gsub("\t"; " ") | if $cut > 0 and length > $cut then .[0:$cut] + "…" else . end)
                ] | join("  ")
        end'
    ;;

  count)
    need_arg
    q="/loki/api/v1/query?query=$(enc "${args[0]}")"
    [ -z "$end" ] || q="$q&time=$(enc "$end")"
    r="$(get "$q")"
    if [ "$json" = 1 ]; then
      printf '%s\n' "$r"
      exit 0
    fi
    printf '%s\n' "$r" | jq -r "$JQ_LIB"'
      check
      | if .data.resultType == "streams" then error("this is a log query; use `logs`, or wrap it in count_over_time(...[1h])") else . end
      | if .data.resultType == "scalar" then .data.result[1]
        elif (.data.result | length) == 0 then "(no series: nothing matched)"
        else .data.result | sort_by(.value[1] | tonumber) | reverse | .[] | "\(.value[1])  \(.metric | labels)"
        end'
    ;;

  series)
    need_arg
    q="/loki/api/v1/query_range?query=$(enc "${args[0]}")$(range_params)"
    [ -z "$step" ] || q="$q&step=$(enc "$step")"
    r="$(get "$q")"
    if [ "$json" = 1 ]; then
      printf '%s\n' "$r"
      exit 0
    fi
    printf '%s\n' "$r" | jq -r "$JQ_LIB"'
      check
      | if .data.resultType != "matrix" then error("not a metric query; use `logs` for log lines") else . end
      | if (.data.result | length) == 0 then "(no series: nothing matched)" else
          .data.result[] | (.metric | labels) as $m | .values[]
          | "\(.[0] | todate)  \(.[1])  \($m)"
        end'
    ;;

  labels)
    if [ "${#args[@]}" -ge 1 ]; then
      q="/loki/api/v1/label/$(enc "${args[0]}")/values?x=1$(range_params)"
      [ "${#args[@]}" -lt 2 ] || q="$q&query=$(enc "${args[1]}")"
    else
      q="/loki/api/v1/labels?x=1$(range_params)"
    fi
    r="$(get "$q")"
    if [ "$json" = 1 ]; then
      printf '%s\n' "$r"
      exit 0
    fi
    printf '%s\n' "$r" | jq -r "$JQ_LIB"'check | if (.data // []) | length == 0 then "(none)" else .data[] end'
    ;;

  streams)
    need_arg
    r="$(get "/loki/api/v1/series?match%5B%5D=$(enc "${args[0]}")$(range_params)")"
    if [ "$json" = 1 ]; then
      printf '%s\n' "$r"
      exit 0
    fi
    printf '%s\n' "$r" | jq -r "$JQ_LIB"'check | if (.data // []) | length == 0 then "(no streams)" else .data[] | labels end'
    ;;

  volume)
    need_arg
    q="/loki/api/v1/index/volume?query=$(enc "${args[0]}")&limit=${limit:-20}$(range_params)"
    # Without targetLabels Loki groups by the labels named in the selector.
    [ -z "$by" ] || q="$q&targetLabels=$(enc "$by")"
    r="$(get "$q")"
    if [ "$json" = 1 ]; then
      printf '%s\n' "$r"
      exit 0
    fi
    printf '%s\n' "$r" | jq -r "$JQ_LIB"'
      def human: if . >= 1073741824 then "\(. / 1073741824 * 10 | floor / 10)G"
                 elif . >= 1048576 then "\(. / 1048576 * 10 | floor / 10)M"
                 elif . >= 1024 then "\(. / 1024 | floor)K" else "\(.)B" end;
      check
      | if (.data.result | length) == 0 then "(no data)" else
          .data.result | sort_by(.value[1] | tonumber) | reverse | .[]
          | "\(.value[1] | tonumber | human)  \(.metric | labels)"
        end'
    ;;

  rules)
    rules="$(get "/prometheus/api/v1/rules")"
    alerts="$(get "/prometheus/api/v1/alerts")"
    if [ "$json" = 1 ]; then
      printf '{"rules":%s,"alerts":%s}\n' "$rules" "$alerts"
      exit 0
    fi
    printf '%s\n' "$rules" | jq -r "$JQ_LIB"'check | .data.groups[] | .name as $g | .rules[]
      | "\($g)/\(.name)  state=\(.state // "-")  health=\(.health)\(if .lastError and .lastError != "" then "  error=" + .lastError else "" end)"'
    echo "-- firing/pending log alerts:"
    printf '%s\n' "$alerts" | jq -r "$JQ_LIB"'check | if (.data.alerts | length) == 0 then "(none)" else
      .data.alerts[] | "\(.state)  \(.labels | labels)  since \(.activeAt // "-")" end'
    ;;

  raw)
    need_arg
    p="${args[0]}"
    case "$p" in /*) ;; *) p="/$p" ;; esac
    get "$p"
    ;;

  *) die "unknown command '$cmd' (see --help)" ;;
esac
