///|
const USER_TIMER_MAX_EXECUTIONS_PER_STEP : Int32 = 1024

///|
const USER_TIMER_MAX_I64 : Int64 = 9223372036854775807L

///|
fn clamp_timeout_delay_ms(delay_ms : Int64) -> Int64 {
  if delay_ms < 0L {
    0L
  } else {
    delay_ms
  }
}

///|
fn clamp_interval_ms(interval_ms : Int64) -> Int64 {
  if interval_ms < 1L {
    1L
  } else {
    interval_ms
  }
}

///|
fn saturating_add_nonneg_i64(base : Int64, delta : Int64) -> Int64 {
  if delta <= 0L {
    base
  } else if base > USER_TIMER_MAX_I64 - delta {
    USER_TIMER_MAX_I64
  } else {
    base + delta
  }
}

///|
priv struct UserTimerEntry {
  id : Int64
  owner_scope_id : @delta.ScopeId
  mut due_ms : Int64
  mut seq : Int64
  interval_ms : Int64?
  callback : @delta.ScopedAction
  clear_callback_on_finish : Bool
  mut active : Bool
}

///|
/// Handle to a scheduled user timer (`ViewCtx::set_timeout` or
/// `ViewCtx::set_interval`). Safe to query or cancel repeatedly, including
/// after firing, cancellation, or owning `OwnerScope` disposal.
pub struct TimerHandle {
  priv core : AppCore
  priv id : Int64
}

///|
/// Returns the timer's unique monotonic identifier (`0` if scheduling was
/// rejected because the owning scope or window session was already disposed).
pub fn TimerHandle::id(self : TimerHandle) -> Int64 {
  self.id
}

///|
/// Returns `true` iff this timer is still scheduled and pending execution.
pub fn TimerHandle::is_active(self : TimerHandle) -> Bool {
  self.core.is_user_timer_active(self.id)
}

///|
/// Cancels this timer if it is still active. Returns `true` iff an active timer
/// was cancelled.
pub fn TimerHandle::cancel(self : TimerHandle) -> Bool {
  self.core.cancel_user_timer(self.id)
}

///|
/// Scope-bound debouncer driven by `AppCore`'s monotonic millisecond clock.
/// Calling `trigger()` schedules or resets a single pending timeout after
/// `delay_ms`. Disposing the owning `OwnerScope` or window session cancels any
/// pending timeout and clears the stored `@delta.ScopedAction`.
pub struct Debouncer {
  priv core : AppCore
  priv scope : @delta.OwnerScope
  priv callback : @delta.ScopedAction
  priv mut delay_ms : Int64
  priv mut pending_timer_id : Int64
  priv mut disposed : Bool
}

///|
fn Debouncer::dispose(self : Debouncer) -> Unit {
  if self.pending_timer_id > 0L {
    ignore(self.core.cancel_user_timer(self.pending_timer_id))
    self.pending_timer_id = 0L
  }
  self.disposed = true
  self.callback.clear()
}

///|
/// Returns the configured debounce delay in milliseconds.
pub fn Debouncer::delay_ms(self : Debouncer) -> Int64 {
  self.delay_ms
}

///|
/// Updates the debounce delay (clamped to `>= 0` ms) for subsequent `trigger()`
/// calls.
pub fn Debouncer::set_delay_ms(self : Debouncer, delay_ms : Int64) -> Unit {
  if !self.disposed {
    self.delay_ms = clamp_timeout_delay_ms(delay_ms)
  }
}

///|
/// Returns `true` iff a debounced invocation is currently pending.
pub fn Debouncer::is_pending(self : Debouncer) -> Bool {
  !self.disposed &&
  !self.core.disposed &&
  self.scope.is_alive() &&
  self.callback.is_alive() &&
  self.pending_timer_id > 0L &&
  self.core.is_user_timer_active(self.pending_timer_id)
}

///|
/// Schedules or resets the debounced callback to fire after `delay_ms` from
/// the current monotonic clock. Returns `true` if armed, or `false` if the
/// debouncer's owning scope or window session has been disposed.
pub fn Debouncer::trigger(self : Debouncer) -> Bool {
  if self.disposed ||
    self.core.disposed ||
    !self.scope.is_alive() ||
    !self.callback.is_alive() {
    return false
  }
  let next_due = saturating_add_nonneg_i64(self.core.clock_ms, self.delay_ms)
  if self.pending_timer_id > 0L &&
    self.core.reschedule_user_timer(self.pending_timer_id, next_due) {
    return true
  }
  let id = self.core.schedule_user_timer_action(
    self.delay_ms,
    None,
    self.callback,
    false,
    self.scope,
  )
  if id > 0L {
    self.pending_timer_id = id
    true
  } else {
    self.pending_timer_id = 0L
    false
  }
}

///|
/// Cancels any pending debounced invocation without disposing the `Debouncer`
/// itself. Returns `true` iff a pending invocation was cancelled.
pub fn Debouncer::cancel(self : Debouncer) -> Bool {
  if self.pending_timer_id <= 0L {
    return false
  }
  let id = self.pending_timer_id
  self.pending_timer_id = 0L
  self.core.cancel_user_timer(id)
}

///|
fn AppCore::alloc_timer_id(self : AppCore) -> Int64 {
  let id = self.next_user_timer_id
  self.next_user_timer_id = if id >= USER_TIMER_MAX_I64 { 1L } else { id + 1L }
  id
}

///|
fn AppCore::alloc_timer_seq(self : AppCore) -> Int64 {
  let seq = self.next_user_timer_seq
  self.next_user_timer_seq = if seq >= USER_TIMER_MAX_I64 {
    1L
  } else {
    seq + 1L
  }
  seq
}

///|
fn AppCore::ensure_user_timer_scope_cleanup(
  self : AppCore,
  scope : @delta.OwnerScope,
) -> Unit {
  let sid = scope.id()
  if self.user_timer_scopes.contains(sid) {
    return
  }
  self.user_timer_scopes.set(sid, ())
  scope.on_cleanup(() => {
    self.user_timer_scopes.remove(sid)
    self.cancel_user_timers_for_scope(sid)
  })
}

///|
fn AppCore::cancel_user_timers_for_scope(
  self : AppCore,
  sid : @delta.ScopeId,
) -> Unit {
  let mut removed = false
  let mut i = self.user_timers.length() - 1
  while i >= 0 {
    let entry = self.user_timers[i]
    if entry.owner_scope_id == sid {
      entry.active = false
      entry.callback.clear()
      ignore(self.user_timers.remove(i))
      removed = true
    }
    i = i - 1
  }
  if removed {
    scrub_removed_array_tail(self.user_timers)
  }
}

///|
fn AppCore::schedule_user_timer_action(
  self : AppCore,
  delay_ms : Int64,
  interval_ms : Int64?,
  callback : @delta.ScopedAction,
  clear_callback_on_finish : Bool,
  scope : @delta.OwnerScope,
) -> Int64 {
  if self.disposed || !scope.is_alive() || !callback.is_alive() {
    if clear_callback_on_finish {
      callback.clear()
    }
    return 0L
  }
  self.ensure_user_timer_scope_cleanup(scope)
  let safe_delay = clamp_timeout_delay_ms(delay_ms)
  let id = self.alloc_timer_id()
  let seq = self.alloc_timer_seq()
  let due_ms = saturating_add_nonneg_i64(self.clock_ms, safe_delay)
  self.user_timers.push({
    id,
    owner_scope_id: scope.id(),
    due_ms,
    seq,
    interval_ms,
    callback,
    clear_callback_on_finish,
    active: true,
  })
  ignore(self.request_frame())
  id
}

///|
fn AppCore::schedule_user_timer(
  self : AppCore,
  delay_ms : Int64,
  interval_ms : Int64?,
  callback : () -> Unit,
  scope : @delta.OwnerScope,
) -> TimerHandle {
  if self.disposed || !scope.is_alive() {
    return { core: self, id: 0L }
  }
  let action = @delta.ScopedAction::new(self.rt, callback, owner=scope)
  let id = self.schedule_user_timer_action(
    delay_ms, interval_ms, action, true, scope,
  )
  { core: self, id }
}

///|
fn AppCore::is_user_timer_active(self : AppCore, id : Int64) -> Bool {
  if self.disposed || id <= 0L {
    return false
  }
  for entry in self.user_timers {
    if entry.id == id {
      return entry.active && entry.callback.is_alive()
    }
  }
  false
}

///|
fn AppCore::reschedule_user_timer(
  self : AppCore,
  id : Int64,
  next_due : Int64,
) -> Bool {
  if self.disposed || id <= 0L {
    return false
  }
  for entry in self.user_timers {
    if entry.id == id && entry.active && entry.callback.is_alive() {
      entry.due_ms = next_due
      entry.seq = self.alloc_timer_seq()
      ignore(self.request_frame())
      return true
    }
  }
  false
}

///|
fn AppCore::remove_user_timer_entry_by_id(self : AppCore, id : Int64) -> Unit {
  for i = 0; i < self.user_timers.length(); i = i + 1 {
    if self.user_timers[i].id == id {
      ignore(self.user_timers.remove(i))
      scrub_removed_array_tail(self.user_timers)
      return
    }
  }
}

///|
fn AppCore::cancel_user_timer(self : AppCore, id : Int64) -> Bool {
  if id <= 0L {
    return false
  }
  for i = 0; i < self.user_timers.length(); i = i + 1 {
    let entry = self.user_timers[i]
    if entry.id == id {
      let was_active = entry.active && entry.callback.is_alive()
      entry.active = false
      if entry.clear_callback_on_finish {
        entry.callback.clear()
      }
      ignore(self.user_timers.remove(i))
      scrub_removed_array_tail(self.user_timers)
      return was_active
    }
  }
  false
}

///|
fn AppCore::has_active_user_timers(self : AppCore) -> Bool {
  if self.disposed {
    return false
  }
  for entry in self.user_timers {
    if entry.active && entry.callback.is_alive() {
      return true
    }
  }
  false
}

///|
fn AppCore::find_next_due_user_timer_index(
  self : AppCore,
  effective_now : Int64,
) -> Int {
  let mut best_idx = -1
  let mut best_due = 0L
  let mut best_seq = 0L
  for i = 0; i < self.user_timers.length(); i = i + 1 {
    let entry = self.user_timers[i]
    if !entry.active || !entry.callback.is_alive() {
      continue
    }
    if entry.due_ms <= effective_now {
      if best_idx < 0 ||
        entry.due_ms < best_due ||
        (entry.due_ms == best_due && entry.seq < best_seq) {
        best_idx = i
        best_due = entry.due_ms
        best_seq = entry.seq
      }
    }
  }
  best_idx
}

///|
fn AppCore::prune_dead_user_timers(self : AppCore) -> Unit {
  let mut removed = false
  let mut i = self.user_timers.length() - 1
  while i >= 0 {
    let entry = self.user_timers[i]
    if !entry.active || !entry.callback.is_alive() {
      entry.active = false
      if entry.clear_callback_on_finish {
        entry.callback.clear()
      }
      ignore(self.user_timers.remove(i))
      removed = true
    }
    i = i - 1
  }
  if removed {
    scrub_removed_array_tail(self.user_timers)
  }
}

///|
fn AppCore::step_user_timers(self : AppCore, effective_now : Int64) -> Bool {
  if self.disposed || self.user_timers.is_empty() {
    return false
  }
  self.prune_dead_user_timers()
  let mut fired_any = false
  let mut executed : Int32 = 0
  while !self.disposed && executed < USER_TIMER_MAX_EXECUTIONS_PER_STEP {
    let idx = self.find_next_due_user_timer_index(effective_now)
    if idx < 0 {
      break
    }
    let entry = self.user_timers[idx]
    match entry.interval_ms {
      None => {
        entry.active = false
        ignore(self.user_timers.remove(idx))
        scrub_removed_array_tail(self.user_timers)
        let ran = entry.callback.run()
        if entry.clear_callback_on_finish {
          entry.callback.clear()
        }
        if ran {
          fired_any = true
        }
      }
      Some(period) => {
        entry.due_ms = saturating_add_nonneg_i64(entry.due_ms, period)
        entry.seq = self.alloc_timer_seq()
        let ran = entry.callback.run()
        if ran {
          fired_any = true
        }
        if !entry.active || !entry.callback.is_alive() || self.disposed {
          entry.active = false
          if entry.clear_callback_on_finish {
            entry.callback.clear()
          }
          self.remove_user_timer_entry_by_id(entry.id)
        }
      }
    }
    executed = executed + 1
  }
  if !self.disposed && executed >= USER_TIMER_MAX_EXECUTIONS_PER_STEP {
    for entry in self.user_timers {
      if entry.active && entry.callback.is_alive() {
        match entry.interval_ms {
          Some(period) =>
            if entry.due_ms <= effective_now {
              entry.due_ms = saturating_add_nonneg_i64(effective_now, period)
              entry.seq = self.alloc_timer_seq()
            }
          None => ()
        }
      }
    }
  }
  self.prune_dead_user_timers()
  fired_any
}

///|
/// Schedules a one-shot callback to run after `delay_ms` milliseconds on the
/// window's monotonic clock (`F-03`, `D-03`). Negative `delay_ms` values are
/// safely clamped to `0`. The callback is wrapped in `@delta.ScopedAction` and
/// automatically cancelled and cleared when `scope` (defaulting to
/// `self.scope()`) or the window session is disposed.
pub fn ViewCtx::set_timeout(
  self : ViewCtx,
  delay_ms~ : Int64,
  callback : () -> Unit,
  scope? : @delta.OwnerScope,
) -> TimerHandle {
  let target_scope = match scope {
    Some(s) => s
    None => self.owner
  }
  self.core.schedule_user_timer(delay_ms, None, callback, target_scope)
}

///|
/// Schedules a repeating callback to run every `interval_ms` milliseconds on
/// the window's monotonic clock (`F-03`, `D-03`). Non-positive `interval_ms`
/// values are safely clamped to `1`. The callback is wrapped in
/// `@delta.ScopedAction` and automatically cancelled and cleared when `scope`
/// (defaulting to `self.scope()`) or the window session is disposed.
pub fn ViewCtx::set_interval(
  self : ViewCtx,
  interval_ms~ : Int64,
  callback : () -> Unit,
  scope? : @delta.OwnerScope,
) -> TimerHandle {
  let target_scope = match scope {
    Some(s) => s
    None => self.owner
  }
  let safe_interval = clamp_interval_ms(interval_ms)
  self.core.schedule_user_timer(
    safe_interval,
    Some(safe_interval),
    callback,
    target_scope,
  )
}

///|
/// Creates a scope-bound `Debouncer` driven by the window's monotonic clock
/// (`F-03`, `D-03`). Negative `delay_ms` values are safely clamped to `0`.
/// The callback is stored in `@delta.ScopedAction` and automatically cleared
/// when `scope` (defaulting to `self.scope()`) or the window session is
/// disposed.
pub fn ViewCtx::debouncer(
  self : ViewCtx,
  delay_ms~ : Int64,
  callback : () -> Unit,
  scope? : @delta.OwnerScope,
) -> Debouncer {
  let target_scope = match scope {
    Some(s) => s
    None => self.owner
  }
  let safe_delay = clamp_timeout_delay_ms(delay_ms)
  if self.core.disposed || !target_scope.is_alive() {
    let empty_cb = @delta.ScopedAction::empty(self.core.rt, owner=target_scope)
    empty_cb.clear()
    return {
      core: self.core,
      scope: target_scope,
      callback: empty_cb,
      delay_ms: safe_delay,
      pending_timer_id: 0L,
      disposed: true,
    }
  }
  let cb = @delta.ScopedAction::new(self.core.rt, callback, owner=target_scope)
  if !cb.is_alive() {
    cb.clear()
    return {
      core: self.core,
      scope: target_scope,
      callback: cb,
      delay_ms: safe_delay,
      pending_timer_id: 0L,
      disposed: true,
    }
  }
  let debouncer : Debouncer = {
    core: self.core,
    scope: target_scope,
    callback: cb,
    delay_ms: safe_delay,
    pending_timer_id: 0L,
    disposed: false,
  }
  target_scope.on_cleanup(() => {
    cb.clear()
    debouncer.dispose()
  })
  debouncer
}
