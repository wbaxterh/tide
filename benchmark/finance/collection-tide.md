Use entries : @tide.Collection[Entry], init @tide.Collection::new(fn(e : Entry){e.title},waiting=true).
Loaded(r) sets entries: m.entries.restore(r). Block edits until m.entries.ready.
c.get(title)->Entry?; c.save(entry,originalTitleOption)->Collection[Entry]?
(None original appends; rejects blank/duplicate keys and stale edits).
c.remove(title) returns new collection. c.filter(predicate), c.items() return arrays.
Persist c.snapshot() instead of Some(m.entries) after successful save/delete.
