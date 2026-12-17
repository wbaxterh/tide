Return just one source file, no explanation. Build an in-memory habit tracker
for a phone. Use these exact control IDs. All actions are synchronous.

* Start empty. Show a text node `progress` containing `done/total` as numbers
  (initially `0/0`), always counting all habits regardless of filter.
* Controlled input `draft` and button `add`: trim spaces, ignore blank names
  and exact duplicates, clear after success. Names are unique and case sensitive.
* Each visible habit named X has a button `toggle:X` that toggles today's
  completion, a `delete:X` button and text `row:X` containing exactly
  `X | open | N` or `X | done | N` where N is the streak as a decimal number.
* Buttons `all` (initial filter), `done` and `open` filter the rows and their
  controls immediately, including after edits. Delete permanently removes history.
* Button `next` advances one simulated day. No real clock. Reset today's
  completion. Streak counts consecutive completed days ending today if done,
  otherwise ending yesterday. A skipped day breaks it. Undoing completion
  restores yesterday's streak. No storage, external data, or other dependencies.
