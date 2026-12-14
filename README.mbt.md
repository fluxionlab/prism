# fluxionlab/prism

Prism is the FluxionLab L3 desktop framework for macOS and Windows. Its goal is to compile MoonBit applications ahead-of-time to native code, render all interior desktop controls through a unified retained 2D GPU scene graph (`@layout` + `@locus`), and integrate deeply with native OS windowing, font shaping, IME composition, menus, clipboard, and accessibility trees.

The root package currently exposes `version()`. The [upstream contract tests](src/upstream_contract_test.mbt) verify `@delta` ownership scopes, `@layout` incremental geometry and UTF-16 caret queries, and `@locus` shared shaped-text lifecycles, world-coordinate IME mapping, 4K disjoint partial damage, and stationary-cursor LCA hover routing. Native macOS and Windows hosts are planned in the [execution queue](docs/prism/prism.md).

Run `bash scripts/ci.sh` with compatible checkouts of `delta`, `layout`, and `locus`. Read [`docs/agent-project-profile.md`](docs/agent-project-profile.md) for authoritative project boundaries and test gates, and [`docs/desktop-architecture-overview.md`](docs/desktop-architecture-overview.md) for full-stack integration guidance.

```mbt check
///|
test "readme: workspace baseline" {
  assert_eq(@prism.version(), "0.1.0")
}
```
