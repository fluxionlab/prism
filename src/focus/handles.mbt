///|
const MAX_GEN : Int32 = 2147483647

///|
fn next_gen(gen : Int32) -> Int32 {
  if gen <= 0 || gen == MAX_GEN {
    1
  } else {
    gen + 1
  }
}

///|
/// Generational value-type handle identifying a logical focusable node.
/// Valid handles carry `gen > 0 && index >= 0`; `FocusId::none()` is the
/// canonical invalid sentinel (`index == 0, gen == 0`).
#valtype
#derive(Eq, Hash, Debug)
pub struct FocusId {
  priv index : Int32
  priv gen : Int32
}

///|
pub fn FocusId::none() -> FocusId {
  { index: 0, gen: 0 }
}

///|
pub fn FocusId::is_valid(self : FocusId) -> Bool {
  self.gen > 0 && self.index >= 0
}

///|
pub fn FocusId::is_none(self : FocusId) -> Bool {
  !self.is_valid()
}

///|
pub fn FocusId::index(self : FocusId) -> Int32 {
  self.index
}

///|
pub fn FocusId::gen(self : FocusId) -> Int32 {
  self.gen
}

///|
/// Packs this handle losslessly into a 64-bit tag (`(gen << 32) | index`).
/// Invalid handles deterministically encode to `0UL`.
pub fn FocusId::to_u64(self : FocusId) -> UInt64 {
  if !self.is_valid() {
    0UL
  } else {
    let hi = self.gen.reinterpret_as_uint().to_uint64() << 32
    let lo = self.index.reinterpret_as_uint().to_uint64()
    hi | lo
  }
}

///|
/// Unpacks a 64-bit tag (`(gen << 32) | index`) back into a `FocusId`.
/// Values with `gen <= 0` or `index < 0` normalize to `FocusId::none()`.
pub fn FocusId::from_u64(raw : UInt64) -> FocusId {
  let gen = (raw >> 32).to_uint().reinterpret_as_int()
  let index = (raw & 0xFFFF_FFFFUL).to_uint().reinterpret_as_int()
  if gen <= 0 || index < 0 {
    FocusId::none()
  } else {
    { index, gen }
  }
}

///|
/// Generational handle identifying an active `FocusTrap` entry.
#valtype
#derive(Eq, Hash, Debug)
pub struct TrapId {
  priv index : Int32
  priv gen : Int32
}

///|
pub fn TrapId::none() -> TrapId {
  { index: 0, gen: 0 }
}

///|
pub fn TrapId::is_valid(self : TrapId) -> Bool {
  self.gen > 0 && self.index >= 0
}

///|
pub fn TrapId::is_none(self : TrapId) -> Bool {
  !self.is_valid()
}

///|
pub fn TrapId::index(self : TrapId) -> Int32 {
  self.index
}

///|
pub fn TrapId::gen(self : TrapId) -> Int32 {
  self.gen
}

///|
/// Generational handle identifying a `RovingGroup`.
#valtype
#derive(Eq, Hash, Debug)
pub struct RovingGroupId {
  priv index : Int32
  priv gen : Int32
}

///|
pub fn RovingGroupId::none() -> RovingGroupId {
  { index: 0, gen: 0 }
}

///|
pub fn RovingGroupId::is_valid(self : RovingGroupId) -> Bool {
  self.gen > 0 && self.index >= 0
}

///|
pub fn RovingGroupId::is_none(self : RovingGroupId) -> Bool {
  !self.is_valid()
}

///|
pub fn RovingGroupId::index(self : RovingGroupId) -> Int32 {
  self.index
}

///|
pub fn RovingGroupId::gen(self : RovingGroupId) -> Int32 {
  self.gen
}

///|
/// Generational handle identifying a focus change listener.
#valtype
#derive(Eq, Hash, Debug)
pub struct FocusListenerId {
  priv index : Int32
  priv gen : Int32
}

///|
pub fn FocusListenerId::none() -> FocusListenerId {
  { index: 0, gen: 0 }
}

///|
pub fn FocusListenerId::is_valid(self : FocusListenerId) -> Bool {
  self.gen > 0 && self.index >= 0
}

///|
pub fn FocusListenerId::is_none(self : FocusListenerId) -> Bool {
  !self.is_valid()
}

///|
pub fn FocusListenerId::index(self : FocusListenerId) -> Int32 {
  self.index
}

///|
pub fn FocusListenerId::gen(self : FocusListenerId) -> Int32 {
  self.gen
}

///|
/// Generational handle identifying a keyboard event listener.
#valtype
#derive(Eq, Hash, Debug)
pub struct KeyListenerId {
  priv index : Int32
  priv gen : Int32
}

///|
pub fn KeyListenerId::none() -> KeyListenerId {
  { index: 0, gen: 0 }
}

///|
pub fn KeyListenerId::is_valid(self : KeyListenerId) -> Bool {
  self.gen > 0 && self.index >= 0
}

///|
pub fn KeyListenerId::is_none(self : KeyListenerId) -> Bool {
  !self.is_valid()
}

///|
pub fn KeyListenerId::index(self : KeyListenerId) -> Int32 {
  self.index
}

///|
pub fn KeyListenerId::gen(self : KeyListenerId) -> Int32 {
  self.gen
}

///|
/// Generational handle identifying a registered keyboard shortcut.
#valtype
#derive(Eq, Hash, Debug)
pub struct ShortcutId {
  priv index : Int32
  priv gen : Int32
}

///|
pub fn ShortcutId::none() -> ShortcutId {
  { index: 0, gen: 0 }
}

///|
pub fn ShortcutId::is_valid(self : ShortcutId) -> Bool {
  self.gen > 0 && self.index >= 0
}

///|
pub fn ShortcutId::is_none(self : ShortcutId) -> Bool {
  !self.is_valid()
}

///|
pub fn ShortcutId::index(self : ShortcutId) -> Int32 {
  self.index
}

///|
pub fn ShortcutId::gen(self : ShortcutId) -> Int32 {
  self.gen
}

///|
/// Generational handle identifying a registered `RxList` focus binding.
#valtype
#derive(Eq, Hash, Debug)
pub struct ListBindingId {
  priv index : Int32
  priv gen : Int32
}

///|
pub fn ListBindingId::none() -> ListBindingId {
  { index: 0, gen: 0 }
}

///|
pub fn ListBindingId::is_valid(self : ListBindingId) -> Bool {
  self.gen > 0 && self.index >= 0
}

///|
pub fn ListBindingId::is_none(self : ListBindingId) -> Bool {
  !self.is_valid()
}

///|
pub fn ListBindingId::index(self : ListBindingId) -> Int32 {
  self.index
}

///|
pub fn ListBindingId::gen(self : ListBindingId) -> Int32 {
  self.gen
}

///|
priv struct PoolSlot[T] {
  mut value : T?
  mut gen : Int32
}

///|
/// Internal generational slot pool preventing ABA aliasing across reuse.
priv struct SlotPool[T] {
  slots : Array[PoolSlot[T]]
  free_list : Array[Int32]
  mut active : Int32
  mut base_gen : Int32
}

///|
fn[T] SlotPool::new() -> SlotPool[T] {
  { slots: [], free_list: [], active: 0, base_gen: 1 }
}

///|
fn[T] SlotPool::alloc(self : SlotPool[T], value : T) -> (Int32, Int32) {
  match self.free_list.pop() {
    Some(index) => {
      let slot = self.slots[index]
      slot.value = Some(value)
      self.active = self.active + 1
      (index, slot.gen)
    }
    None => {
      let index = self.slots.length()
      let gen = self.base_gen
      self.slots.push({ value: Some(value), gen })
      self.active = self.active + 1
      (index, gen)
    }
  }
}

///|
fn[T] SlotPool::get(self : SlotPool[T], index : Int32, gen : Int32) -> T? {
  if gen <= 0 || index < 0 || index >= self.slots.length() {
    return None
  }
  let slot = self.slots[index]
  if slot.gen != gen {
    return None
  }
  slot.value
}

///|
fn[T] SlotPool::is_alive(
  self : SlotPool[T],
  index : Int32,
  gen : Int32,
) -> Bool {
  self.get(index, gen) is Some(_)
}

///|
fn[T] SlotPool::remove(self : SlotPool[T], index : Int32, gen : Int32) -> T? {
  if gen <= 0 || index < 0 || index >= self.slots.length() {
    return None
  }
  let slot = self.slots[index]
  if slot.gen != gen {
    return None
  }
  match slot.value {
    None => None
    Some(v) => {
      slot.value = None
      slot.gen = next_gen(slot.gen)
      self.free_list.push(index)
      self.active = self.active - 1
      Some(v)
    }
  }
}

///|
fn[T] SlotPool::clear(self : SlotPool[T]) -> Array[T] {
  let removed : Array[T] = []
  let mut max_gen = self.base_gen
  let len = self.slots.length()
  for i = 0; i < len; i = i + 1 {
    let slot = self.slots[i]
    if slot.gen > max_gen {
      max_gen = slot.gen
    }
    match slot.value {
      Some(v) => {
        removed.push(v)
        slot.value = None
        slot.gen = next_gen(slot.gen)
      }
      None => ()
    }
  }
  self.base_gen = next_gen(max_gen)
  self.slots.clear()
  self.slots.shrink_to_fit()
  self.free_list.clear()
  self.free_list.shrink_to_fit()
  self.active = 0
  removed
}

///|
fn[T] SlotPool::each_alive(
  self : SlotPool[T],
  f : (Int32, Int32, T) -> Unit,
) -> Unit {
  let len = self.slots.length()
  for i = 0; i < len; i = i + 1 {
    let slot = self.slots[i]
    match slot.value {
      Some(v) => f(i, slot.gen, v)
      None => ()
    }
  }
}
