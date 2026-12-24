---
name: prometheus-promql
description: Query Prometheus with PromQL through kubectl, no port-forward. Use for metric history (memory peaks, restarts, CPU, disk), checking what an alert rule's expression returns right now, which rules are pending or firing, down scrape targets, and testing a new or changed alert expression before pushing it.
---

# Prometheus (PromQL via kubectl)

`<repo>` is `repo_path` from the `homelab-profile` skill.

`scripts/promql.sh` (in this skill's folder) reaches Prometheus through the API server's
service proxy and prints a compact table.

```sh
P=scripts/promql.sh   # relative to this skill's folder

$P query '<promql>'                       # instant: value  {labels}, biggest first
$P range '<promql>' --since 6h --step 5m  # time  value  {labels}
$P alerts                                 # pending and firing, as Prometheus sees them
$P rules 'OOM|Memory'                     # alert rules matching a regex: state, health, last error
$P rule <alertname>                       # one rule in full: expr, for, labels, annotations, file
$P targets                                # scrape targets that are down, with the error
$P labels namespace                       # label values
$P raw '/api/v1/status/tsdb'              # any API path, raw JSON
```

`--json` prints the raw response. `--time` evaluates `query` at a past moment (RFC3339
or unix seconds, UTC).

## Recipes

```sh
# Memory: peak vs limit for a container over 7 days (OOM questions)
$P query 'max_over_time(container_memory_working_set_bytes{namespace="<ns>",container="<container>"}[7d])'
$P query 'kube_pod_container_resource_limits{namespace="<ns>",container="<container>",resource="memory"}'

# Restarts in the last 30 days, per pod
$P query 'sum by (namespace, pod) (increase(kube_pod_container_status_restarts_total[30d])) > 0'

# Why the last container exit happened
$P query 'kube_pod_container_status_last_terminated_reason == 1'

# Node: memory available, CPU, filesystems
$P query 'node_memory_MemAvailable_bytes'
$P query '1 - avg(rate(node_cpu_seconds_total{mode="idle"}[5m]))'
$P query '1 - node_filesystem_avail_bytes{fstype!~"tmpfs|overlay"} / node_filesystem_size_bytes'

# Top memory users
$P query 'topk(10, sum by (namespace, pod) (container_memory_working_set_bytes{container!=""}))'
```

Container metrics carry many labels (`id`, `image`, `name`, ...), so aggregate with
`sum by (...)` or `max by (...)` to get a readable answer.

## Testing an alert expression

Before pushing a new or changed rule, run its `expr` here.

1. `$P query '<expr>'` should return the series you expect to alert on now, or `(no series)`
   if nothing should fire.
2. Replay it over time to see how often it would fire:
   `$P range '<expr>' --since 7d --step 15m`.
3. Report what it returns and how often it would have fired, then commit. After ArgoCD syncs,
   `$P rule <alertname>` should show the new expr with `health=ok`.

Custom rules are PrometheusRule objects in `<repo>`. Check how the folder is applied
(for example a `kustomization.yaml` that lists each file), or a new file is ignored.

## Gotchas

- `kubectl top` only shows usage now. After an OOM restart usage starts low again, so use
  `max_over_time(...[7d])` here for peaks.
- `rate()`/`increase()` need a range at least 4x the scrape interval.
- `kube_*` metrics come from kube-state-metrics and `container_*` from the kubelet (cAdvisor).
  When one is missing, `$P targets` shows whether that scrape is down.
- Times are UTC. Convert to the owner's `timezone` (`homelab-profile`).
