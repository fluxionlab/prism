///|
/// Target desktop platform controlling logical `Primary` shortcut modifier
/// mapping (`MacOS` -> `Meta`/`Cmd`, `Windows` -> `Ctrl`).
#derive(Eq, Hash, Debug)
pub(all) enum PlatformKind {
  MacOS
  Windows
}

///|
fn normalize_ascii_lower(s : String) -> String {
  let mut needs_change = false
  for ch in s {
    if ch >= 'A' && ch <= 'Z' {
      needs_change = true
      break
    }
  }
  if !needs_change {
    return s
  }
  let buf = StringBuilder()
  for ch in s {
    if ch >= 'A' && ch <= 'Z' {
      buf.write_char((ch.to_int() + 32).unsafe_to_char())
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
/// Platform-independent logical key code used for focus navigation,
/// keyboard event dispatch, and shortcut matching.
#derive(Eq, Hash, Debug)
pub(all) enum KeyCode {
  Char(String)
  Tab
  Enter
  Escape
  Space
  Backspace
  Delete
  ArrowUp
  ArrowDown
  ArrowLeft
  ArrowRight
  Home
  End
  PageUp
  PageDown
  F(Int32)
  Named(String)
}

///|
/// Creates a case-normalized character key code (ASCII uppercase letters are
/// folded to lowercase so `Shift+A` and `a` share a canonical key code).
pub fn KeyCode::char(ch : String) -> KeyCode {
  KeyCode::Char(normalize_ascii_lower(ch))
}

///|
/// Returns the canonical normalized form of this key code for matching.
pub fn KeyCode::normalize(self : KeyCode) -> KeyCode {
  match self {
    Char(s) => KeyCode::Char(normalize_ascii_lower(s))
    _ => self
  }
}

///|
/// Lifecycle phase of a keyboard event.
#derive(Eq, Hash, Debug)
pub(all) enum KeyEventKind {
  Down
  Repeat
  Up
}

///|
/// Isomorphic keyboard event payload dispatched through `FocusManager`.
#derive(Eq, Debug)
pub struct KeyEvent {
  key : KeyCode
  modifiers : @locus.KeyModifiers
  kind : KeyEventKind
  text : String
}

///|
pub fn KeyEvent::new(
  key : KeyCode,
  modifiers? : @locus.KeyModifiers = @locus.KeyModifiers::none(),
  kind? : KeyEventKind = KeyEventKind::Down,
  text? : String = "",
) -> KeyEvent {
  { key: key.normalize(), modifiers, kind, text }
}

///|
pub fn KeyEvent::down(
  key : KeyCode,
  modifiers? : @locus.KeyModifiers = @locus.KeyModifiers::none(),
  text? : String = "",
) -> KeyEvent {
  KeyEvent::new(key, modifiers~, kind=KeyEventKind::Down, text~)
}

///|
pub fn KeyEvent::repeat(
  key : KeyCode,
  modifiers? : @locus.KeyModifiers = @locus.KeyModifiers::none(),
  text? : String = "",
) -> KeyEvent {
  KeyEvent::new(key, modifiers~, kind=KeyEventKind::Repeat, text~)
}

///|
pub fn KeyEvent::up(
  key : KeyCode,
  modifiers? : @locus.KeyModifiers = @locus.KeyModifiers::none(),
  text? : String = "",
) -> KeyEvent {
  KeyEvent::new(key, modifiers~, kind=KeyEventKind::Up, text~)
}

///|
pub fn KeyEvent::key(self : KeyEvent) -> KeyCode {
  self.key
}

///|
pub fn KeyEvent::modifiers(self : KeyEvent) -> @locus.KeyModifiers {
  self.modifiers
}

///|
pub fn KeyEvent::kind(self : KeyEvent) -> KeyEventKind {
  self.kind
}

///|
pub fn KeyEvent::text(self : KeyEvent) -> String {
  self.text
}

///|
pub fn KeyEvent::is_down_or_repeat(self : KeyEvent) -> Bool {
  match self.kind {
    Down | Repeat => true
    Up => false
  }
}

///|
/// Declarative shortcut modifier specification supporting both platform-aware
/// `primary` (`Cmd`/Meta on macOS, `Ctrl` on Windows) and explicit `ctrl` /
/// `meta` / `alt` / `shift` matching.
#derive(Eq, Hash, Debug)
pub struct ShortcutModifiers {
  primary : Bool
  ctrl : Bool
  meta : Bool
  alt : Bool
  shift : Bool
}

///|
pub fn ShortcutModifiers::none() -> ShortcutModifiers {
  { primary: false, ctrl: false, meta: false, alt: false, shift: false }
}

///|
pub fn ShortcutModifiers::new(
  primary? : Bool = false,
  ctrl? : Bool = false,
  meta? : Bool = false,
  alt? : Bool = false,
  shift? : Bool = false,
) -> ShortcutModifiers {
  { primary, ctrl, meta, alt, shift }
}

///|
pub fn ShortcutModifiers::primary(
  shift? : Bool = false,
  alt? : Bool = false,
) -> ShortcutModifiers {
  { primary: true, ctrl: false, meta: false, alt, shift }
}

///|
pub fn ShortcutModifiers::ctrl(
  shift? : Bool = false,
  alt? : Bool = false,
) -> ShortcutModifiers {
  { primary: false, ctrl: true, meta: false, alt, shift }
}

///|
pub fn ShortcutModifiers::meta(
  shift? : Bool = false,
  alt? : Bool = false,
) -> ShortcutModifiers {
  { primary: false, ctrl: false, meta: true, alt, shift }
}

///|
/// Evaluates exact modifier match for `platform`:
/// - `MacOS`: `primary` maps to `meta=true` (and does not imply `ctrl=true`);
/// - `Windows`: `primary` maps to `ctrl=true` (and does not imply `meta=true`).
pub fn ShortcutModifiers::matches(
  self : ShortcutModifiers,
  platform : PlatformKind,
  mods : @locus.KeyModifiers,
) -> Bool {
  let expected_meta = match platform {
    MacOS => self.primary || self.meta
    Windows => self.meta
  }
  let expected_ctrl = match platform {
    MacOS => self.ctrl
    Windows => self.primary || self.ctrl
  }
  mods.meta() == expected_meta &&
  mods.ctrl() == expected_ctrl &&
  mods.alt() == self.alt &&
  mods.shift() == self.shift
}

///|
/// Key and modifier combination for shortcut registration.
#derive(Eq, Hash, Debug)
pub struct ShortcutCombo {
  key : KeyCode
  modifiers : ShortcutModifiers
}

///|
pub fn ShortcutCombo::new(
  key : KeyCode,
  modifiers? : ShortcutModifiers = ShortcutModifiers::none(),
) -> ShortcutCombo {
  { key: key.normalize(), modifiers }
}

///|
pub fn ShortcutCombo::primary(
  key : KeyCode,
  shift? : Bool = false,
  alt? : Bool = false,
) -> ShortcutCombo {
  {
    key: key.normalize(),
    modifiers: ShortcutModifiers::primary(shift~, alt~),
  }
}

///|
pub fn ShortcutCombo::matches(
  self : ShortcutCombo,
  platform : PlatformKind,
  event : KeyEvent,
) -> Bool {
  event.is_down_or_repeat() &&
  self.key.normalize() == event.key.normalize() &&
  self.modifiers.matches(platform, event.modifiers)
}

///|
/// Scope controlling where a shortcut is eligible to fire and its specificity
/// during resolution (`Node(deeper)` > `Node(shallower)` > `Trap(top)` > `Global`).
#derive(Eq, Hash, Debug)
pub(all) enum ShortcutScope {
  Node(FocusId)
  Trap(TrapId)
  Global
}

///|
/// Semantic constructor for a subtree-scoped shortcut rooted at `root`.
/// Equivalent to `ShortcutScope::Node(root)` so callers need not change
/// exhaustive matches on `ShortcutScope`.
pub fn ShortcutScope::subtree(root : FocusId) -> ShortcutScope {
  ShortcutScope::Node(root)
}

///|
/// Pipeline phase at which a registered keyboard shortcut is evaluated:
/// - `BeforeCapture`: Phase 1, evaluated before capture/target/default/bubble
///   listeners;
/// - `AfterBubble`: evaluated after Phase 2 (capture -> target -> widget
///   default/editor -> ancestor bubble) finishes without consuming or
///   preventing default, and before Phase 3 built-in keyboard navigation.
#derive(Eq, Hash, Debug)
pub(all) enum ShortcutPhase {
  BeforeCapture
  AfterBubble
}

///|
/// Policy controlling whether a keyboard shortcut is eligible to fire while an
/// editable text editor currently holds keyboard focus (`D-02`).
#derive(Eq, Hash, Debug)
pub(all) enum EditorShortcutFilter {
  AllowAll
  AllowPrimaryCommandOnly
}

///|
/// Mutable context passed to keyboard event listeners during ancestor bubbling.
pub struct KeyEventContext {
  priv target : FocusId
  priv mut current_target : FocusId
  priv event : KeyEvent
  priv mut propagation_stopped : Bool
  priv mut immediate_propagation_stopped : Bool
  priv mut default_prevented : Bool
  priv mut consumed : Bool
}

///|
fn KeyEventContext::new(target : FocusId, event : KeyEvent) -> KeyEventContext {
  {
    target,
    current_target: target,
    event,
    propagation_stopped: false,
    immediate_propagation_stopped: false,
    default_prevented: false,
    consumed: false,
  }
}

///|
pub fn KeyEventContext::target(self : KeyEventContext) -> FocusId {
  self.target
}

///|
pub fn KeyEventContext::current_target(self : KeyEventContext) -> FocusId {
  self.current_target
}

///|
pub fn KeyEventContext::event(self : KeyEventContext) -> KeyEvent {
  self.event
}

///|
pub fn KeyEventContext::stop_propagation(self : KeyEventContext) -> Unit {
  self.propagation_stopped = true
}

///|
pub fn KeyEventContext::stop_immediate_propagation(
  self : KeyEventContext,
) -> Unit {
  self.immediate_propagation_stopped = true
  self.propagation_stopped = true
}

///|
pub fn KeyEventContext::prevent_default(self : KeyEventContext) -> Unit {
  self.default_prevented = true
}

///|
/// Marks this keyboard event as consumed by the listener (suppressing built-in
/// default navigation).
pub fn KeyEventContext::consume(self : KeyEventContext) -> Unit {
  self.consumed = true
}

///|
pub fn KeyEventContext::is_propagation_stopped(self : KeyEventContext) -> Bool {
  self.propagation_stopped
}

///|
pub fn KeyEventContext::is_immediate_propagation_stopped(
  self : KeyEventContext,
) -> Bool {
  self.immediate_propagation_stopped
}

///|
pub fn KeyEventContext::is_default_prevented(self : KeyEventContext) -> Bool {
  self.default_prevented
}

///|
pub fn KeyEventContext::is_consumed(self : KeyEventContext) -> Bool {
  self.consumed
}

///|
/// Mutable context passed to a matched shortcut handler.
/// Shortcuts default to consuming the event; call `pass_through()` to decline
/// consumption and allow lower-priority shortcuts or bubbling listeners to run.
pub struct ShortcutContext {
  priv shortcut : ShortcutId
  priv scope : ShortcutScope
  priv event : KeyEvent
  priv focused : FocusId?
  priv mut consumed : Bool
  priv mut default_prevented : Bool
}

///|
fn ShortcutContext::new(
  shortcut : ShortcutId,
  scope : ShortcutScope,
  event : KeyEvent,
  focused : FocusId?,
) -> ShortcutContext {
  {
    shortcut,
    scope,
    event,
    focused,
    consumed: true,
    default_prevented: false,
  }
}

///|
pub fn ShortcutContext::shortcut(self : ShortcutContext) -> ShortcutId {
  self.shortcut
}

///|
pub fn ShortcutContext::scope(self : ShortcutContext) -> ShortcutScope {
  self.scope
}

///|
pub fn ShortcutContext::event(self : ShortcutContext) -> KeyEvent {
  self.event
}

///|
pub fn ShortcutContext::focused(self : ShortcutContext) -> FocusId? {
  self.focused
}

///|
pub fn ShortcutContext::consume(self : ShortcutContext) -> Unit {
  self.consumed = true
}

///|
pub fn ShortcutContext::pass_through(self : ShortcutContext) -> Unit {
  self.consumed = false
}

///|
pub fn ShortcutContext::prevent_default(self : ShortcutContext) -> Unit {
  self.default_prevented = true
}

///|
pub fn ShortcutContext::is_consumed(self : ShortcutContext) -> Bool {
  self.consumed
}

///|
pub fn ShortcutContext::is_default_prevented(self : ShortcutContext) -> Bool {
  self.default_prevented
}

///|
/// Outcome of dispatching a `KeyEvent` through `FocusManager::dispatch_key`.
#derive(Eq, Debug)
pub struct KeyDispatchResult {
  handled : Bool
  consumed_by_shortcut : ShortcutId?
  default_prevented : Bool
  propagation_stopped : Bool
  navigation_applied : Bool
  focused_before : FocusId?
  focused_after : FocusId?
}

///|
/// Per-node focus transition kind.
#derive(Eq, Hash, Debug)
pub(all) enum FocusChangeKind {
  Focus
  Blur
}

///|
/// Cause of a focus transition.
#derive(Eq, Hash, Debug)
pub(all) enum FocusReason {
  Programmatic
  Tab
  ShiftTab
  Roving
  TrapEnter
  TrapRestore
  NodeRemoved
  ListPatchFallback
  Clear
}

///|
/// Global focus change notification payload.
#derive(Eq, Debug)
pub struct FocusChangeEvent {
  previous : FocusId?
  current : FocusId?
  reason : FocusReason
}

///|
/// Navigation axis for a `RovingGroup`.
#derive(Eq, Hash, Debug)
pub(all) enum RovingOrientation {
  Horizontal
  Vertical
  Grid(columns~ : Int32)
}

///|
/// Creation options for a focusable node (also used by `FocusListBinding`).
#derive(Eq, Debug)
pub struct FocusNodeOptions {
  focusable : Bool
  enabled : Bool
  visible : Bool
  tab_index : Int32
  key : String?
  scene_node : @locus.SceneNodeId?
  fallback : FocusId?
}

///|
pub fn FocusNodeOptions::default() -> FocusNodeOptions {
  {
    focusable: true,
    enabled: true,
    visible: true,
    tab_index: 0,
    key: None,
    scene_node: None,
    fallback: None,
  }
}

///|
pub fn FocusNodeOptions::new(
  focusable? : Bool = true,
  enabled? : Bool = true,
  visible? : Bool = true,
  tab_index? : Int32 = 0,
  key? : String,
  scene_node? : @locus.SceneNodeId,
  fallback? : FocusId,
) -> FocusNodeOptions {
  let normalized_fallback = match fallback {
    Some(fb) if fb.is_valid() => Some(fb)
    _ => None
  }
  {
    focusable,
    enabled,
    visible,
    tab_index,
    key,
    scene_node,
    fallback: normalized_fallback,
  }
}

///|
/// Retained lifecycle diagnostics snapshot for `FocusManager`.
#derive(Eq, Debug)
pub struct FocusDiagnostics {
  active_nodes : Int32
  active_traps : Int32
  active_roving_groups : Int32
  active_focus_listeners : Int32
  active_key_listeners : Int32
  active_shortcuts : Int32
  active_list_bindings : Int32
  active_child_scopes : Int32
  has_focused_node : Bool
}

///|
/// Returns `true` when every retained resource, child scope, and active focus
/// slot has returned to zero.
pub fn FocusDiagnostics::is_clean(self : FocusDiagnostics) -> Bool {
  self.active_nodes == 0 &&
  self.active_traps == 0 &&
  self.active_roving_groups == 0 &&
  self.active_focus_listeners == 0 &&
  self.active_key_listeners == 0 &&
  self.active_shortcuts == 0 &&
  self.active_list_bindings == 0 &&
  self.active_child_scopes == 0 &&
  !self.has_focused_node
}
