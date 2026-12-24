---
name: pod-oom-investigation
description: Pod keeps getting OOMKilled, PodOOMKilled alert firing, or usage looks below limit. Confirms real vs stale OOM and fixes the limit or alert.
---

# Pod OOM investigation

`<repo>` is `repo_path` from the `homelab-profile` skill.

1. Read the real termination record, not `kubectl top` (usage resets after restart, so top always looks fine):
   `kubectl get pod -n <ns> <pod> -o jsonpath='{range .status.containerStatuses[*]}{.name} restarts={.restartCount} {.lastState.terminated.reason}/{.lastState.terminated.exitCode} {.lastState.terminated.finishedAt}{"\n"}{end}'`
   OOMKilled/137 with a recent finishedAt = real OOM. An old finishedAt with no restarts since = stale.
2. Compare against history in Prometheus with the prometheus-promql skill's `promql.sh query '<expr>'`:
   `max by (pod) (max_over_time(container_memory_working_set_bytes{namespace="<ns>",container="<c>"}[7d]))`, the limit `kube_pod_container_resource_limits{namespace="<ns>",container="<c>",resource="memory"}`, and `increase(kube_pod_container_status_restarts_total{namespace="<ns>"}[30d])`.
   For what the container did just before it died, use the loki-logql skill on that pod's lines around `finishedAt`.
3. If the alert fires but the OOM is stale: `kube_pod_container_status_last_terminated_reason` stays
   OOMKilled until the next restart, so the alert rule has to limit itself to recent kills, for
   example `and on (namespace, pod, container) (time() -
   kube_pod_container_status_last_terminated_timestamp < 3600)`. Check the live rule with
   `promql.sh rule <alertname>`. If it lacks that gate, add it in `<repo>`, and test the expr with
   `promql.sh query` (expect 0 series for a stale OOM) before pushing.
4. If the OOM is real: raise the limit in git, push, sync, then confirm the live value matches git:
   `kubectl get deploy -n <ns> <d> -o jsonpath='{.spec.template.spec.containers[*].resources}'`
   Argo can report Synced while the live limit is unchanged because another field manager (e.g. `kubectl-patch`) owns it; check `--show-managed-fields`, and if so apply the git value with a strategic-merge `kubectl patch` and hard-refresh the app.
5. For evictions (not OOM), check `.status.reason`/`.status.message` for emptyDir `sizeLimit` exceeded; cap the app's own cache and raise `sizeLimit` together.
6. Report: real vs stale, peak vs limit, restarts in 30d, what changed and the commit.
