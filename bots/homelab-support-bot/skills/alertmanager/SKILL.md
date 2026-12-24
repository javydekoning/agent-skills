---
name: alertmanager
description: Read and manage Alertmanager with amtool, run inside the Alertmanager pod through kubectl exec. Use for what's firing, triaging an alert, why a notification was or wasn't sent (routes, inhibition, mutes, silences), listing, adding or expiring silences, and checking the running config.
---

# Alertmanager (amtool via kubectl)

`<repo>` is `repo_path` from the `homelab-profile` skill.

`scripts/amtool.sh` (in this skill's folder) runs `amtool` inside the Alertmanager
pod with `kubectl exec`. Nothing is installed locally and no ingress is involved.
Every argument goes to amtool.

```sh
AM=scripts/amtool.sh # relative to this skill's folder

$AM alert query                        # firing, not silenced or inhibited
$AM alert query -o extended            # with all labels and annotations
$AM alert query namespace=<ns>         # matchers: =, !=, =~, !~
$AM alert query --silenced --inhibited # what is being held back
$AM alert query -o json | jq '.[] | {labels, status}'

$AM silence query # active silences
$AM silence query --expired --within 24h
$AM config routes # routing tree
$AM config routes test alertname=<name> namespace=<ns> # which receiver gets it
$AM config show                                        # running config
```

## How alerting is wired

Don't assume it: read it. `config routes` and `config show` give the grouping,
receivers, inhibition rules and time intervals. The source of the config and of the
alert rules is in `<repo>`. Config changes go through git: edit, commit, push, let
ArgoCD sync, then confirm with `config show`.

## Triage an alert

1. `$AM alert query -o extended alertname=<name>`: labels, annotations, start time.
2. Find the rule. Prometheus alerts: `../prometheus-promql/scripts/promql.sh rule <name>`
   shows the expr, `for` and the file. Log alerts: `../loki-logql/scripts/logql.sh rules`.
3. Check live state with kubectl and the rule's query (the prometheus-promql skill).
   Use the loki-logql skill for the logs around the alert's start time.
4. Report: real or noise, the root cause, and the fix (a git change to the app or the
   rule). Lead with the status.

## Why didn't a notification arrive?

1. Is it firing in Prometheus (`promql.sh alerts`) or the Loki ruler (`logql.sh rules`)?
   `pending` means its `for:` hasn't passed yet.
2. Is it in Alertmanager? `$AM alert query --silenced --inhibited alertname=<name>`, then
   `-o json` to read `status.silencedBy`, `inhibitedBy` and `mutedBy`.
3. Which receiver does it route to? `$AM config routes test <labels...>`.
4. Did sending fail? Search the Alertmanager logs with the loki-logql skill.

## Silences

A silence hides alerts from the owner, so add one only when the owner asks for it or
agrees. Always set who, why and how long, and report the ID:

```sh
$AM silence add --author=<bot> --duration=2h --comment='<why>' \
  alertname=<name> namespace=<ns> pod=~"<app>-.*"
$AM silence query alertname=<name> # confirm it, note the ID
$AM silence expire <id>            # when done; ask first if someone else made it
```

- Match narrowly (alertname plus namespace and/or pod). Never silence a whole namespace
  or everything just to stop noise. Fix the rule in git instead.
- Use the shortest duration that fits. `--end=<rfc3339>` sets an exact end.
- To change a silence: `$AM silence update <id> --duration=4h`. The ID can change, so
  run `silence query` again and report the current one.
- `$AM alert add` fires a real alert that notifies people. Only use it when asked.

## Gotchas

- amtool prints times in UTC.
- An alert that appears and disappears every few minutes is usually a rule without
  `for:`. Read the rule before blaming Alertmanager.
- If kubectl exec fails because the pod is restarting, wait for it to be Ready.
