//// Pure functional Time-Travel History engine.
//// Because every `SimState` in Gleam is 100% immutable, storing past ticks
//// gives us zero-cost deterministic rewind, scrubbing, and timeline branching!

import gleam/int
import gleam/list
import starlight/types.{type SimState}

pub const max_snapshots = 72

pub type History {
  History(
    /// Ordered oldest -> newest (length >= 1).
    snapshots: List(SimState),
    /// Current 0-based index into `snapshots`.
    cursor: Int,
  )
}

pub fn new(initial: SimState) -> History {
  History(snapshots: [initial], cursor: 0)
}

/// Push a newly simulated tick onto history.
/// If the user scrubbed backwards in time before advancing, this cleanly
/// branches the timeline from `cursor`!
pub fn push(history: History, next_state: SimState) -> History {
  let active_prefix = list.take(history.snapshots, history.cursor + 1)
  let appended = list.append(active_prefix, [next_state])
  let total = list.length(appended)
  case total > max_snapshots {
    True -> {
      let trimmed = list.drop(appended, total - max_snapshots)
      History(snapshots: trimmed, cursor: max_snapshots - 1)
    }
    False -> History(snapshots: appended, cursor: total - 1)
  }
}

/// Replace the current snapshot in-place (used when placing/editing tiles at tick 0
/// or branching edits mid-simulation).
pub fn replace_current(history: History, updated: SimState) -> History {
  let before = list.take(history.snapshots, history.cursor)
  let next_list = list.append(before, [updated])
  History(snapshots: next_list, cursor: list.length(next_list) - 1)
}

pub fn current(history: History) -> SimState {
  get_at(history.snapshots, history.cursor)
}

pub fn length(history: History) -> Int {
  list.length(history.snapshots)
}

pub fn scrub_to(history: History, index: Int) -> History {
  let max_idx = int.max(0, list.length(history.snapshots) - 1)
  let clamped = int.min(max_idx, int.max(0, index))
  History(..history, cursor: clamped)
}

pub fn step_back(history: History) -> History {
  scrub_to(history, history.cursor - 1)
}

pub fn can_step_forward_cached(history: History) -> Bool {
  history.cursor < list.length(history.snapshots) - 1
}

pub fn step_forward_cached(history: History) -> History {
  scrub_to(history, history.cursor + 1)
}

fn get_at(items: List(SimState), idx: Int) -> SimState {
  case items, idx {
    [only], _ -> only
    [first, ..], n if n <= 0 -> first
    [_, ..rest], n -> get_at(rest, n - 1)
    [], _ ->
      // Unreachable as `History` always holds at least 1 snapshot
      panic as "History cannot be empty"
  }
}
