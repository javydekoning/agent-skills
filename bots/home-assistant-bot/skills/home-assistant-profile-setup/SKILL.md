---
name: home-assistant-profile-setup
description: Create the owner's personal Home Assistant config at ~/.config/ai-skills/home-assistant-bot.yaml and add the home-assistant tool. Use when that file or the tool is missing, or when the MCP URL changed.
---

# Set up the Home Assistant profile

`mcp_url` is a secret. Never print it or repeat it back.

## Create the config

If the file already exists, change it only if the owner asked, and keep the rest.

1. Create a template the owner can fill in, readable by them only:

   ```sh
   C=~/.config/ai-skills/home-assistant-bot.yaml
   mkdir -p ~/.config/ai-skills
   [ -e "$C" ] || (umask 077; echo 'mcp_url: ""' > "$C")
   ```

2. Ask the owner to paste the URL into that file themselves, so it stays out of
   the chat, and to tell you when it's done. If they paste it in the chat anyway,
   write it to the file and don't repeat it.
3. Check it's filled in without printing it:

   ```sh
   yq '.mcp_url | test("^https?://")' ~/.config/ai-skills/home-assistant-bot.yaml
   ```

## Add the tool

Ask first: this changes the bot's tools.

```sh
U="$(yq '.mcp_url' ~/.config/ai-skills/home-assistant-bot.yaml)"
orca bot tools rm home-assistant --bot HomeAssistantBot >/dev/null 2>&1   # only needed when the URL changed
orca bot tools add "$U" --name home-assistant --bot HomeAssistantBot 2>&1 | sed -E 's#https?://[^[:space:]"]+#<url>#g'
```

Then confirm with `orca bot tools --bot HomeAssistantBot`. The tools may only
appear in a new chat.
