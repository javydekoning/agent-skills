---
name: grocery-profile-setup
description: Create the owner's personal shopping config at ~/.config/ai-skills/grocery-shopping-bot.yaml. Use when that file doesn't exist, or when the owner asks to set up their shopping profile again.
---

# Set up the grocery profile

If the file already exists, change it only if the owner asked to set it up again,
and start from its current values.

1. Check access with `remindctl status` (see the `remindctl` skill). Without it,
   tell the owner how to grant it and stop.
2. Read the lists: `remindctl list --json --no-input`.
3. Ask the owner which list is the shopping list. Propose the language and item
   format from what is on that list, and have them confirm.
4. Build the file in the format of
   `../grocery-profile/references/grocery-shopping-bot.example.yaml`. Never use the
   example values.
5. Show the file and wait for approval.
6. Write it, readable by the owner only:
   `mkdir -p ~/.config/ai-skills`, write
   `~/.config/ai-skills/grocery-shopping-bot.yaml`, then `chmod 600` it.
7. Go on with what the owner originally asked.
