---
name: ynab-budget-review
description: Report how the YNAB plan is doing - money left in a category, overspending, Ready to Assign, spending trends, uncategorized or unapproved transactions. Use for any question about the budget that doesn't add or change transactions.
---

# Budget review

Load `ynab-profile` first. This skill only reads.

- **One question** ("how much is left for groceries?"): answer with the number and the month.
- **Check-in** ("how are we doing?"): in this order, and skip empty parts:
  1. Overspent categories, with the amount.
  2. Ready to Assign, if not zero.
  3. Uncategorized or unapproved transactions, with a count. Offer to go through them
     using `ynab-log-transactions`.
  4. Categories likely to run out before the month ends.
- **Trends:** compare full months. Say when the current month is partial.

Exclude transfers from spending totals. Suggest moving money if it helps, but do it
only when the owner asks. This is not financial advice.
