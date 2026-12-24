# YnabBudgettingBot

Uses YNAB's official MCP server, which signs in with OAuth. No API key or `.env`
entry is needed (personal access tokens are rejected). Orca can't add this server
to a bot, so `sync.sh` doesn't manage it: add it to Claude Code by hand.

1. Your plan and account names live in `~/.config/ai-skills/ynab-budget-bot.yaml`,
   outside git. The bot offers to create it the first time (`ynab-profile-setup`),
   or copy the [example](skills/ynab-profile/references/ynab-budget-bot.example.yaml)
   there and edit it.
2. Create the bot in Orca, then, from the repo root, `scripts/sync.sh --bot ynabbudgettingbot --apply`.
3. In a terminal, run
   `claude mcp add --scope user --transport http ynab https://api.ynab.com/mcp`.
4. Open `claude`, type `/mcp`, choose `ynab` and sign in. Choose read and write:
   read-only can't log transactions.
5. In Orca, turn on **Your MCP servers** under the bot's Bot settings › Tools. This
   gives the bot all your Claude Code MCP servers, not just YNAB.
