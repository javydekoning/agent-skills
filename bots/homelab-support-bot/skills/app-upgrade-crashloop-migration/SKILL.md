---
name: app-upgrade-crashloop-migration
description: App CrashLoopBackOff or failing CronJob after an image bump; logs say "run version X first", "database too old" or a fatal config error. Migrates data or config, pins version.
---

# App broken after image upgrade (migration or config change required)

`<repo>` is `repo_path` from the `homelab-profile` skill.

1. Get the real error from the crashed run, not the current waiting state:
   ```sh
   kubectl logs -n <ns> <pod> --previous --tail=60
   cd <repo> && git log --oneline -5 -- <app dir>
   ```
   Check: the git log shows which commit changed the image, often an automated `latest@sha256:` digest bump that silently crossed a major version.
   - Version or migration guard error: follow steps 2-7.
   - Fatal config error (unknown or empty key, schema): go to steps 8-10.
   - OOM, probe or other errors: this skill does not apply.

## Config format changed in a major release

8. Read upstream's breaking changes before editing: `git clone -q --depth 50 <upstream repo> /tmp/<app> && sed -n 1,40p /tmp/<app>/CHANGELOG.md && ls /tmp/<app>/docs/migration`. Check: the migration note names the old and new keys.

9. Rewrite the config in git (for ExternalSecret templates, edit `spec.target.template.data`). Test before pushing: build the new-format file from the live secret values, load it into a temporary secret, run the new image once in a `kubectl run --rm -i --restart=Never` pod that mounts it at the real path, then delete the temp secret. Check: the run logs a normal result with no fatal error.

10. Pin `<image>:<version>@sha256:<digest>` as in step 6. For a CronJob also set `concurrencyPolicy:
    Forbid`, `failedJobsHistoryLimit: 3` and `backoffLimit: 0`, because a broken job otherwise
    leaves one Error pod per run. Commit, push, hard-refresh Argo, then force-sync
    the ExternalSecret: `kubectl annotate externalsecret -n <ns> <name> force-sync=$(date +%s)
    --overwrite`. Check: the live secret has the new keys and the CronJob's
    `status.lastSuccessfulTime` advances.

## Data migration release required

2. Find where the data lives: `grep -n -A4 -E 'hostPath|claimName|mountPath' <app dir>/deployment.yaml`.

3. Back up the data before any migration, because migrations are one-way. For hostPath data, use a throwaway busybox pod that mounts the parent directory:
   <!-- markdownlint-disable MD013 -->
   ```sh
   kubectl run <app>-backup -n <ns> --rm -i --restart=Never --image=busybox:latest --overrides='{"spec":{"containers":[{"name":"b","image":"busybox:latest","command":["sh","-c","cd /cfg && cp -a data data.bak-<YYYYMMDD> && sync && du -sh data data.bak-<YYYYMMDD> && cmp data/<dbfile> data.bak-<YYYYMMDD>/<dbfile> && echo IDENTICAL"],"volumeMounts":[{"name":"c","mountPath":"/cfg"}]}],"volumes":[{"name":"c","hostPath":{"path":"<parent hostPath>"}}]}}'
   ```
   <!-- markdownlint-enable MD013 -->
   Check: both sizes match and `IDENTICAL` prints. Run `sync` before `du`, because `du` right after `cp` can report a tiny size. Ask the user before step 5, because the migration can't be undone.

4. Resolve the digests with docker only:
   `docker buildx imagetools inspect <image>:<tag> | head -4` for the intermediate tag, the target tag and `latest`.
   Check: comparing the pinned `latest@sha256:` digest against the version tags tells you which version is actually running.

5. Pin the intermediate release as `<image>:<intermediate>@sha256:<digest>`. Commit, push, then hard-refresh Argo:
   `kubectl patch application <app> -n argocd --type merge -p '{"metadata":{"annotations":{"argocd.argoproj.io/refresh":"hard"}}}'`
   Wait in one loop until the pod on the intermediate image is Ready. Check: logs show the migration lines and the app's started/success line with no ERROR.

6. Pin the target as `<image>:<version>@sha256:<digest>`, never `latest@sha256:`. With a version tag, upgrades show up as visible version changes instead of silent digest bumps. Commit, push, refresh and wait the same way.
   Check: pod Ready with 0 restarts, logs show the target version and no guard error, Argo `Synced/Healthy` on the pushed commit, and the ingress host returns 200. A 503 in the first seconds after Ready is normal, so recheck after ~15s.

7. Report where the backup is, ask the user to confirm their data in the UI, and delete the backup only when they say so.
