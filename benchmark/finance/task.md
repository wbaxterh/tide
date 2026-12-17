Return one complete source file, no explanation. Build a mobile personal
finance tracker with three distinct screens. Use these exact control IDs.
Only render the active screen. Use integer cents, no currency formatting.

Ledger (start here each launch): start empty, January selected. Buttons
`jan` and `feb` select month. Buttons `all` (default), `food`, `travel`,
`pay` filter that month by category. For each visible transaction with
unique title X, show text `row:X` exactly `X | category | cents` and
buttons `edit:X` and `delete:X` (delete immediately). Categories are
lowercase. Amounts shown are positive. Button `new` opens the form.

Form: controlled text fields `title` and `amount`, category buttons
`food`, `travel`, `pay`. New defaults to blank fields and food. Edit
prefills both fields and category. Button `cancel` discards changes.
Button `save` adds or replaces in the selected month. Trim the title,
reject empty or duplicate titles across both months (case sensitive,
exclude the edited record). Accept amount only if 1 to 6 ASCII digits
and positive. On failure stay on form and show text `error` = `Invalid`.
On cancel or success return to ledger, retaining month and filter.

Ledger button `summary` opens the selected month's summary. Ignore category
filters. Text nodes `income`, `expenses`, `balance` show respectively
sum of pay, sum of food and travel, and income minus expenses, as decimal
integers including zero or negative values. Button `back` restores ledger.

Persist transactions after saves and deletes using the supplied local
string storage, key `ledger`. Restore on launch. No other dependencies.
