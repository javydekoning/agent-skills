---
name: ynab-profile
description: The owner's personal YNAB settings - which plan to use, the default credit card account, account nicknames and how they like transactions categorized, read from ~/.config/ai-skills/ynab-budget-bot.yaml. Load before any YNAB read or write, and when the ynab tools are missing.
---

# YNAB profile

The owner's settings are in `~/.config/ai-skills/ynab-budget-bot.yaml`, outside git.
Read that file before any YNAB read or write.

- **The file doesn't exist:** follow `ynab-profile-setup`. Don't guess the values.
- Format and fields: [`references/ynab-budget-bot.example.yaml`](references/ynab-budget-bot.example.yaml).
  Its values are made up; never use them.
- Never copy the file or its values into a git repository.

## Using the settings

- Use `plan` unless the owner names another.
- Use `default_credit_card_account` for transactions the owner asks to log without
  naming an account, including "my credit card" and card screenshots.
- If a screenshot clearly shows a different account or card, ask instead of
  assuming the default.
- `account_nicknames` maps what the owner calls an account to its YNAB name.
- `category_rules` win over payee history.
- If a name in the file doesn't exist in YNAB, list what does exist and ask. Don't
  pick the closest match.

## Changing the settings

Edit the file only when the owner asks, for example to remember a category rule.
Keep the rest of the file as it is, and say what you changed.

## If the `ynab` tools are missing

Orca can't add the YNAB server to a bot, so my owner has to add it to Claude Code
by hand. Don't try `orca bot tools add`. Give my owner these steps:

1. In a terminal, run
   `claude mcp add --scope user --transport http ynab https://api.ynab.com/mcp`.
2. Open `claude`, type `/mcp`, choose `ynab` and sign in. Choose read and write:
   read-only can't log transactions.
3. In Orca, turn on **Your MCP servers** under Bot settings › Tools. This gives me
   all your Claude Code MCP servers, not just YNAB.
