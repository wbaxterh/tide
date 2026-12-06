// -*- mode: Bluespec; -*-

/// The bridge between the Tide core and a native host.
///
/// The core owns the true screen. A renderer holds a copy and hears about
/// changes only through patch batches, which arrive in order but late. An
/// event names its target by path, and a path only means something on the
/// screen the user was looking at. The first question this model answers:
/// can a tap reach a node the user never saw?
///
/// The core also asks the phone for things. A call gets an id and the host
/// answers it later. A stream gets an id and the host sends events on it
/// until the app stops asking. The host is not trusted to keep up: it may
/// answer a call twice, and it may send an event on a stream the app has
/// already closed. The second question: can the app hear either?
module protocol {
  /// Whether the core refuses events sent from an older screen.
  const CHECK_VERSION: bool
  /// Whether the core refuses an answer to a call it is not waiting on.
  const CHECK_CALLS: bool
  /// Whether the core drops an event from a stream the app is not listening to.
  const CHECK_STREAMS: bool
  /// Bound on re-renders, to keep the state space finite.
  const MAX_VERSION: int

  /// What handling a message does to the app's streams.
  type Op = Keep | Open | Close(int)

  /// Version of the screen the core holds.
  var core: int
  /// Version of the screen the renderer has drawn.
  var shown: int
  /// Patch batches on the wire. Batch `v` turns screen `v - 1` into `v`.
  var wire: List[int]
  /// Set once an event is routed against a screen the user did not see.
  var misrouted: bool
  /// Set once the renderer applies a batch to the wrong base screen.
  var corrupted: bool
  /// The next id. Calls and streams draw from one counter.
  var nextId: int
  /// Calls the core is waiting on.
  var asked: Set[int]
  /// Calls that have been answered.
  var spent: Set[int]
  /// Streams the app is listening to.
  var open: Set[int]
  /// Streams the app has stopped listening to.
  var closed: Set[int]
  /// Set once the app hears an answer to a call that was already answered.
  var doubled: bool
  /// Set once the app hears an event from a stream it had closed.
  var leaked: bool

  action init = all {
    core' = 0,
    shown' = 0,
    wire' = [],
    misrouted' = false,
    corrupted' = false,
    nextId' = 0,
    asked' = Set(),
    spent' = Set(),
    open' = Set(),
    closed' = Set(),
    doubled' = false,
    leaked' = false,
  }

  val flags = Set(true, false)
  /// Everything a message can do to the streams right now.
  val ops = Set(Keep, Open).union(open.map(s => Close(s)))

  pure def opened(op: Op): int = match op {
    | Open => 1
    | _ => 0
  }

  /// The app handles a message. The screen changes. It may make a call, and
  /// it may start or stop a stream. A call takes its id before a stream does.
  /// `answered` holds the call this message answers, if it answers one.
  action handle(makeCall: bool, op: Op, answered: Set[int]): bool = all {
    core < MAX_VERSION,
    core' = core + 1,
    wire' = wire.append(core + 1),
    asked' = asked.exclude(answered).union(if (makeCall) Set(nextId) else Set()),
    spent' = spent.union(answered),
    open' = match op {
      | Keep => open
      | Open => open.union(Set(if (makeCall) nextId + 1 else nextId))
      | Close(s) => open.exclude(Set(s))
    },
    closed' = match op {
      | Close(s) => closed.union(Set(s))
      | _ => closed
    },
    nextId' = nextId + (if (makeCall) 1 else 0) + opened(op),
  }

  /// Nothing reaches the app.
  action ignore = all {
    core' = core,
    wire' = wire,
    asked' = asked,
    spent' = spent,
    open' = open,
    closed' = closed,
    nextId' = nextId,
  }

  /// The user taps something on the screen they can see.
  action tap = {
    nondet makeCall = flags.oneOf()
    nondet op = ops.oneOf()
    all {
      core < MAX_VERSION,
      if (CHECK_VERSION and shown != core) all {
        ignore,
        misrouted' = misrouted,
      } else all {
        handle(makeCall, op, Set()),
        misrouted' = (misrouted or shown != core),
      },
      shown' = shown,
      corrupted' = corrupted,
      doubled' = doubled,
      leaked' = leaked,
    }
  }

  /// The host answers a call, possibly one it has answered before. The app
  /// may let an answer pass without changing anything: the call is still
  /// spent.
  action answer = {
    nondet id = asked.union(spent).oneOf()
    nondet changes = flags.oneOf()
    nondet makeCall = flags.oneOf()
    nondet op = ops.oneOf()
    val heard = asked.contains(id) or not(CHECK_CALLS)
    all {
      asked.union(spent).size() > 0,
      if (heard and changes) handle(makeCall, op, Set(id))
      else if (heard) all {
        core' = core,
        wire' = wire,
        asked' = asked.exclude(Set(id)),
        spent' = spent.union(Set(id)),
        open' = open,
        closed' = closed,
        nextId' = nextId,
      } else ignore,
      doubled' = (doubled or (heard and not(asked.contains(id)))),
      shown' = shown,
      misrouted' = misrouted,
      corrupted' = corrupted,
      leaked' = leaked,
    }
  }

  /// The host sends an event on a stream, possibly one the app has closed
  /// while the host had not heard yet.
  action signal = {
    nondet id = open.union(closed).oneOf()
    nondet changes = flags.oneOf()
    nondet makeCall = flags.oneOf()
    nondet op = ops.oneOf()
    val heard = open.contains(id) or not(CHECK_STREAMS)
    all {
      open.union(closed).size() > 0,
      if (heard and changes) handle(makeCall, op, Set()) else ignore,
      leaked' = (leaked or (heard and not(open.contains(id)))),
      shown' = shown,
      misrouted' = misrouted,
      corrupted' = corrupted,
      doubled' = doubled,
    }
  }

  /// The renderer applies the next batch.
  action deliver = all {
    wire.length() > 0,
    shown' = wire.head(),
    wire' = wire.tail(),
    corrupted' = (corrupted or wire.head() != shown + 1),
    core' = core,
    misrouted' = misrouted,
    nextId' = nextId,
    asked' = asked,
    spent' = spent,
    open' = open,
    closed' = closed,
    doubled' = doubled,
    leaked' = leaked,
  }

  action step = any { tap, answer, signal, deliver }

  /// Every event reaches the node the user tapped.
  val routed = not(misrouted)
  /// Batches are always applied to the screen they were computed from.
  val intact = not(corrupted)
  /// Nothing is lost: the renderer plus the wire always add up to the core.
  val accounted = shown + wire.length() == core
  /// Once the wire is empty the renderer shows exactly the core's screen.
  val settled = wire.length() == 0 implies shown == core
  /// The app hears the answer to a call at most once.
  val once = not(doubled)
  /// The app hears nothing from a stream after closing it.
  val quiet = not(leaked)
  /// An id is one thing: a call waiting or spent, or a stream open or closed.
  val tidy = and {
    asked.intersect(spent).size() == 0,
    open.intersect(closed).size() == 0,
    asked.union(spent).intersect(open.union(closed)).size() == 0,
    asked.union(spent).union(open).union(closed).forall(id => id < nextId),
  }

  val safe = routed and intact and accounted and settled and once and quiet and tidy

  // The states the invariants are about. The gate requires each one to be
  // reachable, so no invariant can hold only because its case never comes up.

  /// The renderer is behind and the user can still tap: where `routed` is at stake.
  val lateTap = shown != core and core < MAX_VERSION
  /// Two batches in flight at once: where `intact` is at stake.
  val queued = wire.length() >= 2
  /// The wire has drained after at least one change: where `settled` is at stake.
  val caughtUp = core > 0 and wire.length() == 0
  /// A call has been answered and the host can answer it again: where `once` is at stake.
  val answeredCall = spent.size() > 0
  /// A stream has been closed and the host can still send on it: where `quiet` is at stake.
  val closedStream = closed.size() > 0
}

/// The protocol as built: `Runtime::dispatch` raises `Stale`, `resolve`
/// raises `NoSuchCall`, and `signalled` drops an event for an unknown stream.
module versioned {
  import protocol(CHECK_VERSION = true, CHECK_CALLS = true, CHECK_STREAMS = true, MAX_VERSION = 6).*
}

/// The protocol without the version check. `routed` must fail here, which
/// shows the check is doing work and the model can see the bug.
module unversioned {
  import protocol(CHECK_VERSION = false, CHECK_CALLS = true, CHECK_STREAMS = true, MAX_VERSION = 6).*
}

/// The protocol with every answer let through. `once` must fail.
module doubling {
  import protocol(CHECK_VERSION = true, CHECK_CALLS = false, CHECK_STREAMS = true, MAX_VERSION = 6).*
}

/// The protocol with every stream event let through. `quiet` must fail.
module leaking {
  import protocol(CHECK_VERSION = true, CHECK_CALLS = true, CHECK_STREAMS = false, MAX_VERSION = 6).*
}
