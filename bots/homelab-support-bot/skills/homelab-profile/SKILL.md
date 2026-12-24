---
name: homelab-profile
description: The owner's personal homelab settings - GitOps repo path, kubectl context and timezone, read from ~/.config/ai-skills/homelab-support-bot.yaml. Load before any work on the cluster or its repo.
---

# Homelab profile

The owner's settings are in `~/.config/ai-skills/homelab-support-bot.yaml`, outside git.
Read that file before any work on the cluster or its repo.

- **The file doesn't exist:** follow `homelab-profile-setup`. Don't guess the values.
- Format and fields:
  [`references/homelab-support-bot.example.yaml`](references/homelab-support-bot.example.yaml).
  Its values are made up; never use them.
- Never copy the file or its values into a git repository.

## Using the settings

- `repo_path`: the GitOps repo. The other homelab skills write it as `<repo>`.
- `kube_context`: pass `--context <kube_context>` to `kubectl`. The skill scripts
  read it from the file themselves; `HOMELAB_KUBE_CONTEXT` overrides it.
- `timezone`: the owner's. Tools print UTC, so convert times both ways.

Change the file only when the owner asks, and say what you changed.
