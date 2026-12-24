---
name: grocery-profile
description: The owner's personal shopping settings - which Reminders list is the shopping list and how items are written, read from ~/.config/ai-skills/grocery-shopping-bot.yaml. Load before reading or changing the shopping list.
---

# Grocery profile

The owner's settings are in `~/.config/ai-skills/grocery-shopping-bot.yaml`, outside
git. Read that file before reading or changing the shopping list.

- **The file doesn't exist:** follow `grocery-profile-setup`. Don't guess the values.
- Format and fields:
  [`references/grocery-shopping-bot.example.yaml`](references/grocery-shopping-bot.example.yaml).
  Its values are made up; never use them.
- Never copy the file or its values into a git repository.

## Using the settings

- `list`: the shopping list in Apple Reminders. Read it with
  `remindctl show open --list "<list>"`; completed items are the shopping history.
  If it doesn't exist, show the lists that do and ask.
- `language`, `item_format`, `item_examples`: write new items this way.

Change the file only when the owner asks, and say what you changed.
