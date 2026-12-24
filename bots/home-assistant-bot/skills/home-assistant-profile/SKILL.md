---
name: home-assistant-profile
description: The owner's personal Home Assistant settings - the secret MCP webhook URL, kept in ~/.config/ai-skills/home-assistant-bot.yaml. Use when the home-assistant tools are missing or can't connect.
---

# Home Assistant profile

The owner's settings are in `~/.config/ai-skills/home-assistant-bot.yaml`, outside git.

- **The file doesn't exist:** follow `home-assistant-profile-setup`.
- Format and fields:
  [`references/home-assistant-bot.example.yaml`](references/home-assistant-bot.example.yaml).
  Its value is made up; never use it.
- `mcp_url` is a secret. Never print it, quote it in chat or copy it into a
  git repository.

## If the `home-assistant` tools are missing or fail

1. The URL works on the home network only. Check that this Mac is on it.
2. `orca bot tools --bot HomeAssistantBot` shows whether the tool is there.
3. Not there, or the URL changed: follow "Add the tool" in
   `home-assistant-profile-setup`.
