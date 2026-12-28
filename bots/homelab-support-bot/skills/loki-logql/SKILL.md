---
name: loki-logql
description: Search Kubernetes logs with LogQL in Loki, through kubectl (no port-forward, no logcli). Use for what an app logged, errors around an alert or crash, logs of pods that already restarted or were deleted, log-based alerts, error counts and log volume.
---

# Loki log search (LogQL via kubectl)

`scripts/logql.sh` (in this skill's folder) reaches Loki through the API server's
service proxy, so it works wherever kubectl works. It URL-encodes the query and
prints a compact table.

## Loki or kubectl logs?

- `kubectl logs [--previous]`: the current or last container of one pod, right now.
- Loki: everything else. Pods that were restarted, rescheduled or deleted, CronJob
  runs, every pod of an app at once, counts and trends.

## Commands

| Command                                      | What it prints                                                         |
|----------------------------------------------|------------------------------------------------------------------------|
| `logql.sh logs '<logql>'`                    | Log lines, newest first: `time  ns/pod/container  level  line`         |
| `logql.sh count '<metric logql>'`            | Instant metric query, biggest first: `value  {labels}`                 |
| `logql.sh series '<metric logql>' --step 5m` | Metric over time: `time  value  {labels}`                              |
| `logql.sh labels [name] [selector]`          | Label names, or one label's values                                     |
| `logql.sh streams '<selector>'`              | Label sets of matching streams (find old pod names)                    |
| `logql.sh volume '<selector>' [--by app]`    | Bytes ingested, biggest first                                          |
| `logql.sh rules`                             | Loki ruler rules (log alerts), their state, and pending or firing ones |
| `logql.sh raw '<path?params>'`               | Any Loki API path, raw JSON                                            |

Options: `--since 1h` (default) or `--start/--end` (RFC3339), `--limit 100` (log
lines), `--forward` (oldest first), `--cut 400` (line length, `0` = full), `--json`
(raw response with every label). `count` ignores `--since/--start`: its window is the
range inside the query (`[1h]`), evaluated at `--end` (default now).

Times are UTC. Convert times the owner gives you from their `timezone`
(`homelab-profile`) before using `--start/--end`.

## How to search

1. **Find the labels first.** Don't assume them: run `logql.sh labels`, then
   `logql.sh labels <name>` for the values.
2. **Select streams, then filter.** Put stream labels in `{}`. Add line filters
   (`|=` contains, `|~` regex, `!=` excludes) before any parser.
3. **Filter on level** with the structured metadata field, if the cluster has it:
   `| detected_level=~"error|critical|fatal"`.
4. **Start narrow** with `--since 1h`, then widen.

## Recipes

```sh
S=scripts/logql.sh # relative to this skill's folder

# Errors of one app
$S logs '{namespace="<ns>", app="<app>"} | detected_level=~"error|critical|fatal"' --since 6h

# Which apps are logging errors
$S count 'sum by (namespace, app) (count_over_time({namespace=~".+"} | detected_level=~"error|critical|fatal" [1h]))'

# Text search
$S logs '{namespace="<ns>"} |~ "(?i)timeout|refused" != "healthz"' --since 24h

# Around a moment (alert start, crash): a window, oldest first
$S logs '{namespace="<ns>", app="<app>"}' --start <rfc3339> --end <rfc3339> --forward --limit 500

# A pod that no longer exists: find its name, then query it
$S streams '{namespace="<ns>", app="<app>"}' --since 7d
$S logs '{namespace="<ns>", pod="<pod>"}' --since 7d

# Error trend
$S series 'sum by (app) (count_over_time({namespace="<ns>"} | detected_level="error" [10m]))' --since 6h --step 10m

# Fields of JSON logs
$S count 'sum by (<field>) (count_over_time({namespace="<ns>"} | json [1h]))'

# Who logs the most
$S volume '{namespace=~".+"}' --by app --since 24h
```

Other LogQL pieces: `| logfmt`, `| pattern`, `| line_format`, `| unwrap`, `| keep`,
`rate()`, `bytes_over_time()`, `quantile_over_time()` and `topk()`.

## Log alerts

1. `logql.sh rules` shows each rule, its state and what is firing.
2. Run the query from the rule or the alert's description and look for the message
   that dominates.
3. Report the error, how often it happens and since when, and the likely cause. Fix
   the app if the error is real. If the level is wrong, fix it at the source first
   (the app's structured logging), then in the log pipeline.

## Limits and gotchas

- A selector needs at least one non-empty matcher. Use `{namespace=~".+"}` for everything.
- Queries over all namespaces for days are slow.
- A metric query has a series limit, so aggregate with `sum by (...)`.
- `count` takes a metric query. Wrap a log query in `count_over_time(... [1h])`.
- Logs can contain tokens and passwords. Redact them before quoting a line in chat.
