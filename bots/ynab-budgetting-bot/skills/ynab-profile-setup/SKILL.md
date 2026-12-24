---
name: ynab-profile-setup
description: Create the owner's personal YNAB config at ~/.config/ai-skills/ynab-budget-bot.yaml. Use when that file doesn't exist, or when the owner asks to set up their YNAB profile again.
---

# Set up the YNAB profile

If the file already exists, change it only if the owner asked to set it up again,
and start from its current values.

1. Check the `ynab` tools are there. If not, follow "If the `ynab` tools are
   missing" in `ynab-profile` and stop.
2. Read the plans and accounts from YNAB (`list_plans`, `list_accounts`). This is
   read-only.
3. Ask the owner, offering the names you found:
   - which plan to use (skip if there is only one, and say which)
   - which account is the default credit card
   - optionally, nicknames for accounts and category rules
4. Build the file in the format of
   `../ynab-profile/references/ynab-budget-bot.example.yaml`. Use only the owner's
   answers and names that exist in YNAB, never the example values. Leave what they
   skip empty (`{}` or `[]`). No balances, account numbers or tokens.
5. Show the file and wait for approval.
6. Write it, readable by the owner only:
   `mkdir -p ~/.config/ai-skills`, write
   `~/.config/ai-skills/ynab-budget-bot.yaml`, then `chmod 600` it.
7. Go on with what the owner originally asked.
