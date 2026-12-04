// -*- mode: Bluespec; -*-

/// The bridge between the Tide core and a native renderer.
///
/// The core owns the true screen. A renderer holds a copy and hears about
/// changes only through patch batches, which arrive in order but late. An
/// event names its target by path, and a path only means something on the
/// screen the user was looking at. The question this model answers: can a
/// tap reach a node the user never saw?
module protocol {
  /// Whether the core refuses events sent from an older screen.
  const CHECK_VERSION: bool
  /// Bound on re-renders, to keep the state space finite.
  const MAX_VERSION: int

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

  action init = all {
    core' = 0,
    shown' = 0,
    wire' = [],
    misrouted' = false,
    corrupted' = false,
  }

  /// The user taps something on the screen they can see.
  action tap = all {
    core < MAX_VERSION,
    if (CHECK_VERSION and shown != core) all {
      core' = core,
      wire' = wire,
      misrouted' = misrouted,
    } else all {
      core' = core + 1,
      wire' = wire.append(core + 1),
      misrouted' = (misrouted or shown != core),
    },
    shown' = shown,
    corrupted' = corrupted,
  }

  /// The app changes the screen on its own, for example when a timer or a
  /// network reply arrives.
  action push = all {
    core < MAX_VERSION,
    core' = core + 1,
    wire' = wire.append(core + 1),
    shown' = shown,
    misrouted' = misrouted,
    corrupted' = corrupted,
  }

  /// The renderer applies the next batch.
  action deliver = all {
    wire.length() > 0,
    shown' = wire.head(),
    wire' = wire.tail(),
    corrupted' = (corrupted or wire.head() != shown + 1),
    core' = core,
    misrouted' = misrouted,
  }

  action step = any { tap, push, deliver }

  /// Every event reaches the node the user tapped.
  val routed = not(misrouted)
  /// Batches are always applied to the screen they were computed from.
  val intact = not(corrupted)
  /// Nothing is lost: the renderer plus the wire always add up to the core.
  val accounted = shown + wire.length() == core
  /// Once the wire is empty the renderer shows exactly the core's screen.
  val settled = wire.length() == 0 implies shown == core

  val safe = routed and intact and accounted and settled

  // The states the invariants are about. The gate requires each one to be
  // reachable, so no invariant can hold only because its case never comes up.

  /// The renderer is behind and the user can still tap: where `routed` is at stake.
  val lateTap = shown != core and core < MAX_VERSION
  /// Two batches in flight at once: where `intact` is at stake.
  val queued = wire.length() >= 2
  /// The wire has drained after at least one change: where `settled` is at stake.
  val caughtUp = core > 0 and wire.length() == 0
}

/// The protocol as built: `Runtime::dispatch` raises `Stale`.
module versioned {
  import protocol(CHECK_VERSION = true, MAX_VERSION = 6).*
}

/// The protocol without the check. `routed` must fail here, which shows the
/// check is doing work and the model can see the bug.
module unversioned {
  import protocol(CHECK_VERSION = false, MAX_VERSION = 6).*
}
