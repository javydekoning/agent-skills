---
name: homelab-profile-setup
description: Create the owner's personal homelab config at ~/.config/ai-skills/homelab-support-bot.yaml. Use when that file doesn't exist, or when the owner asks to set up their homelab profile again.
---

# Set up the homelab profile

If the file already exists, change it only if the owner asked to set it up again,
and start from its current values.

1. Look up what you can, read-only: `kubectl config get-contexts`, the GitOps repo
   (ArgoCD applications name its remote; find the local checkout), and the system
   timezone.
2. Ask the owner to confirm or correct the repo path, kube context and timezone.
3. Build the file in the format of
   `../homelab-profile/references/homelab-support-bot.example.yaml`. Never use the
   example values. No tokens or passwords.
4. Show the file and wait for approval.
5. Write it, readable by the owner only:
   `mkdir -p ~/.config/ai-skills`, write
   `~/.config/ai-skills/homelab-support-bot.yaml`, then `chmod 600` it.
6. Go on with what the owner originally asked.
