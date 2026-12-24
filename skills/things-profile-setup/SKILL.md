---
name: things-profile-setup
description: Create or complete the owner's personal config at ~/.config/ai-skills/things.yaml. Use when that file or a setting in it is missing, or when the owner asks to set up their profile again.
---

# Set up the Things profile

If the file already exists, keep its values and only add what's missing, unless the
owner asked to change them.

1. Look up what you can, read-only: the system timezone, the Things areas
   (`FindItems` with `types: ["area"]`) and, only if the owner uses the workstream
   check, the Obsidian bases, folders and note tags.
2. Ask the owner to confirm the timezone and which areas to leave out of reviews.
   Ask about `workstreams` only if they use the workstream check.
3. Build the file in the format of
   `../things-profile/references/things.example.yaml`.
   Never use the example values. Leave out `workstreams` if they don't use it.
4. Show the file and wait for approval.
5. Write it, readable by the owner only:
   `mkdir -p ~/.config/ai-skills`, write
   `~/.config/ai-skills/things.yaml`, then `chmod 600` it.
6. Go on with what the owner originally asked.
