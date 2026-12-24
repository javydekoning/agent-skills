---
name: ynab-log-transactions
description: Log transactions in YNAB from a typed description or a screenshot of a bank or card statement, check for duplicates, propose categories and write only after approval. Use when the owner says they spent or received money, sends a transaction screenshot, or asks to categorize transactions.
---

# Log and categorize transactions

Load `ynab-profile` first: it has the plan and the default account.

## 1. Read the input

- **Text:** take payee, amount, date and account from the message. No date means today.
- **Screenshot:** list every row: date, payee, amount, and whether it's a purchase or a
  refund/payment. Note rows marked pending. Skip totals and balances. If a row is cut
  off or blurry, say so and ask.
- Purchases are outflows, refunds are inflows. A card payment from another account is a
  transfer between accounts, not spending, and gets no category.
- Dates like 03/04 can be read two ways. Use the other rows or ask.

## 2. Check what's already there

Fetch the account's transactions from a few days before the earliest date to today.
Bank import may have added rows already.

- Same amount within a few days and a similar payee: treat as **existing**. Don't add
  it again. If it has no category or isn't approved, propose that change instead.
- Two identical purchases can both be real. If the input has more of them than YNAB,
  show that and ask.

## 3. Propose categories

For each row, in this order:

1. A `category_rules` entry from the owner's YNAB config (see `ynab-profile`).
2. The category this payee usually got in YNAB before. Reuse the existing payee name.
3. A best guess from the plan's existing categories, marked **(guess)**.

Never create a category. Suggest a split only when the owner says a purchase covers
more than one.

## 4. Ask for approval, then stop

Show one numbered table and wait. Write nothing yet.

| # | Date       | Payee          | Amount | Category           | Action              |
|---|------------|----------------|--------|--------------------|---------------------|
| 1 | 2026-01-05 | Example Market | -12.34 | Groceries          | add                 |
| 2 | 2026-01-06 | Example Café   | -4.50  | Dining Out (guess) | add                 |
| 3 | 2026-01-06 | Example Fuel   | -50.00 | Transport          | categorize existing |

Below it: the account, the plan, and anything skipped and why. Ask "Approve all, or
tell me what to change (e.g. `2 = Groceries`)?" After a change, show the new table.
Approval covers only the rows shown.

## 5. Write and verify

Add or update exactly the approved rows. Then read them back and report what was
written and what failed. After a failure or timeout, read before retrying so nothing
is added twice. If a written row turns out wrong, say which one and propose the fix.

If the owner corrects a category for a payee, offer to add a rule to the
config file, as `ynab-profile` describes.
