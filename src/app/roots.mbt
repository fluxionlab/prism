///|
/// Built-in root kind identifier for `counter_app_root`.
pub const APP_KIND_COUNTER : Int32 = 0

///|
/// Built-in root kind identifier for `toggle_banner_root`.
pub const APP_KIND_TOGGLE_BANNER : Int32 = 1

///|
/// Built-in root kind identifier for `dpi_seam_root` (adjacent `50.5px` boxes
/// + scale/click-reactive label + steady-state micro-damage button).
pub const APP_KIND_DPI_SEAM_TEST : Int32 = 2

///|
/// Built-in root kind identifier for `lifecycle_probe_root` (deterministic
/// `ProbeStep(1..5)` driver for shared text retirement, `A -> B -> A`, and
/// `set_user_tag` zero-remeasure rebind across isomorphic, C11, macOS, Windows).
pub const APP_KIND_LIFECYCLE_PROBE : Int32 = 3

///|
/// Built-in root kind identifier for `workspace_app_root` (high-density desktop
/// workbench: `SplitPane` + `VirtualTree` + `100,000`-row `VirtualTable` with
/// embedded `TextEditorView` + `ContextMenu` + modal `FocusTrap` + status bar).
pub const APP_KIND_WORKSPACE : Int32 = 4

///|
/// Business root #0 (`counter_app_root`):
/// - Explicit window-sized flex column container (transparent `NodeVisual::container()`
///   so deleting inner visible nodes yields `has_damage() && !has_ops()`).
/// - Reactive counter text label (`"Count: <n>"`, fixed 28px row height for
///   cross-platform button alignment while width & glyphs come from real text shaping).
/// - Primary `"Increment"` button (`160x40` at `(16, 56)`, center `(96, 76)`) with
///   hover/pressed visual states, `PointingHand` cursor, and reactive normal color.
/// - Secondary `"Theme"` button (`160x36` at `(16, 108)`, center `(96, 126)`) that
///   flips button normal color only (zero layout patches, zero text remeasurements).
pub fn counter_app_root(ctx : ViewCtx) -> Unit {
  let count = ctx.atom(0)
  let alt_theme = ctx.atom(false)
  let cleared = ctx.atom(false)
  ctx.on_clear_last_node(() => cleared.set(true))
  ctx.on_visual_only_trigger(() => alt_theme.update(v => !v))
  let base_normal = @locus.Color::from_rgb8(37, 99, 235)
  let alt_normal = @locus.Color::from_rgb8(16, 185, 129)
  let hover_col = @locus.Color::from_rgb8(59, 130, 246)
  let pressed_col = @locus.Color::from_rgb8(29, 78, 216)
  let theme_normal = @locus.Color::from_rgb8(71, 85, 105)
  let theme_alt = @locus.Color::from_rgb8(124, 58, 237)
  let theme_hover = @locus.Color::from_rgb8(100, 116, 139)
  let theme_pressed = @locus.Color::from_rgb8(51, 65, 85)
  let label_style = @layout.TextStyle::new(font_size=16.0)
  let btn_text_style = @layout.TextStyle::new(
    font_size=14.0,
    font_weight=@layout.FontWeight::bold(),
  )
  ignore(
    box(ctx)
    ..a11y(role=@a11y.A11yRole::Group, name="Counter App")
    .a11y_id("counter.root")
    ..bind_style(() => {
      @layout.flex_column()
      .with_size(
        @layout.px(ctx.viewport_width()),
        @layout.px(ctx.viewport_height()),
      )
      .with_align_items(@layout.AlignItems::FlexStart)
      .with_padding(@layout.edges_uniform(16.0))
      .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0))
    })
    ..children(container => {
      container.mount_dynamic(() => !cleared.get(), body => {
        let focus = body.focus_manager()
        let inc_focus = focus.register_node(
          focusable=true,
          tab_index=0,
          key="counter-increment",
          scope=body.owner,
        )
        let theme_focus = focus.register_node(
          focusable=true,
          tab_index=0,
          key="counter-theme",
          scope=body.owner,
        )
        ignore(
          text(
            body,
            () => "Count: " + count.get().to_string(),
            text_style=label_style,
            color=@locus.Color::from_rgb8(15, 23, 42),
          )
          ..style(@layout.block_style().with_height(@layout.px(28.0)))
          ..a11y(role=@a11y.A11yRole::Group, name="Counter", bind_value=true)
          .a11y_id("counter.value"),
        )
        let inc_btn = button(body, () => "Increment", text_style=btn_text_style)
          ..style(
            @layout.flex_row()
            .with_size(@layout.px(160.0), @layout.px(40.0))
            .with_align_items(@layout.AlignItems::Center)
            .with_justify_content(@layout.JustifyContent::Center),
          )
          ..colors(normal=base_normal, hover=hover_col, pressed=pressed_col)
          ..bind_normal_color(() => {
            if alt_theme.get() {
              alt_normal
            } else {
              base_normal
            }
          })
          ..radii(@locus.CornerRadii::uniform(6.0))
          ..on_click(() => count.update(n => n + 1))
          ..a11y(focus_node=inc_focus)
          .a11y_id("counter.increment")
        ignore(focus.set_scene_node(inc_focus, Some(inc_btn.scene_node())))
        let theme_btn = button(body, () => "Theme", text_style=btn_text_style)
          ..style(
            @layout.flex_row()
            .with_size(@layout.px(160.0), @layout.px(36.0))
            .with_align_items(@layout.AlignItems::Center)
            .with_justify_content(@layout.JustifyContent::Center),
          )
          ..colors(
            normal=theme_normal,
            hover=theme_hover,
            pressed=theme_pressed,
          )
          ..bind_normal_color(() => {
            if alt_theme.get() {
              theme_alt
            } else {
              theme_normal
            }
          })
          ..radii(@locus.CornerRadii::uniform(6.0))
          ..on_click(() => alt_theme.update(v => !v))
          ..a11y(focus_node=theme_focus)
        ignore(focus.set_scene_node(theme_focus, Some(theme_btn.scene_node())))
        let theme_a11y = theme_btn.a11y_node()
        if theme_a11y.is_valid() {
          let a11y = body.a11y_tree()
          ignore(
            body.owner.with_scope(() => {
              @delta.autorun_with_options(
                body.core.rt,
                scheduler=body.core.scheduler,
                _actx => ignore(a11y.set_checked(theme_a11y, alt_theme.get())),
              )
            }),
          )
        }
      })
    }),
  )
}

///|
/// Business root #1 (`toggle_banner_root`):
/// Structurally and visually distinct second business root sharing the exact
/// `(ViewCtx) -> Unit` signature to prove replaceable roots across VirtualHost
/// and single-archive native hosts.
/// - Status banner card (`260x44` at `(16, 16)`) with reactive background color
///   and reactive status text (`"Status: Standby"` / `"Status: Active"`).
/// - `"Toggle Mode"` button (`180x40` at `(16, 72)`, center `(106, 92)`) with
///   distinct hover/pressed colors and `PointingHand` cursor.
pub fn toggle_banner_root(ctx : ViewCtx) -> Unit {
  let active = ctx.atom(false)
  let highlight = ctx.atom(false)
  let cleared = ctx.atom(false)
  ctx.on_clear_last_node(() => cleared.set(true))
  ctx.on_visual_only_trigger(() => highlight.update(v => !v))
  let standby_bg = @locus.Color::from_rgb8(226, 232, 240)
  let active_bg = @locus.Color::from_rgb8(187, 247, 208)
  let btn_normal = @locus.Color::from_rgb8(15, 118, 110)
  let btn_alt = @locus.Color::from_rgb8(180, 83, 9)
  let btn_hover = @locus.Color::from_rgb8(20, 184, 166)
  let btn_pressed = @locus.Color::from_rgb8(17, 94, 89)
  let banner_text_style = @layout.TextStyle::new(
    font_size=15.0,
    font_weight=@layout.FontWeight::bold(),
  )
  let btn_text_style = @layout.TextStyle::new(font_size=14.0)
  ignore(
    box(ctx)
    ..bind_style(() => {
      @layout.flex_column()
      .with_size(
        @layout.px(ctx.viewport_width()),
        @layout.px(ctx.viewport_height()),
      )
      .with_align_items(@layout.AlignItems::FlexStart)
      .with_padding(@layout.edges_uniform(16.0))
      .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0))
    })
    ..children(container => {
      container.mount_dynamic(() => !cleared.get(), body => {
        ignore(
          box(body)
          ..style(
            @layout.flex_row()
            .with_size(@layout.px(260.0), @layout.px(44.0))
            .with_align_items(@layout.AlignItems::Center)
            .with_padding(@layout.edges_xy(12.0, 8.0)),
          )
          ..bind_background(
            () => if active.get() { active_bg } else { standby_bg },
            radii=@locus.CornerRadii::uniform(8.0),
          )
          ..children(banner => {
            ignore(
              text(
                banner,
                () => {
                  if active.get() {
                    "Status: Active"
                  } else {
                    "Status: Standby"
                  }
                },
                text_style=banner_text_style,
                color=@locus.Color::from_rgb8(15, 23, 42),
              ),
            )
          }),
        )
        ignore(
          button(body, () => "Toggle Mode", text_style=btn_text_style)
          ..style(
            @layout.flex_row()
            .with_size(@layout.px(180.0), @layout.px(40.0))
            .with_align_items(@layout.AlignItems::Center)
            .with_justify_content(@layout.JustifyContent::Center),
          )
          ..colors(normal=btn_normal, hover=btn_hover, pressed=btn_pressed)
          ..bind_normal_color(() => {
            if highlight.get() {
              btn_alt
            } else {
              btn_normal
            }
          })
          ..radii(@locus.CornerRadii::uniform(8.0))
          ..on_click(() => active.update(v => !v)),
        )
      })
    }),
  )
}

///|
/// Business root #2 (`dpi_seam_root`):
/// - Explicit window-sized flex column container (`padding = 16`, `gap = 12`).
/// - Row of two adjacent `50.5 x 40.0` logical-pixel solid boxes (`gap = 0`):
///   left `#DC2626` at `[16.0, 66.5]`, right `#2563EB` at `[66.5, 117.0]`,
///   verifying zero `1px` subpixel seams under `1.0x / 2.0x / 1.25x / 1.5x` and
///   continuous Live Resize sequences.
/// - Scale- and click-reactive text label (`"Scale: <s> Clicks: <n>"`) at `y = 68`.
/// - Interactive `"Bump"` button (`160x40` at `(16, 108)`, center `(96, 128)`)
///   so steady-state clicks/hovers/visual updates stay strictly local micro-damage
///   leaving the top `50.5px` boxes untouched.
pub fn dpi_seam_root(ctx : ViewCtx) -> Unit {
  let clicks = ctx.atom(0)
  let alt_color = ctx.atom(false)
  let cleared = ctx.atom(false)
  ctx.on_clear_last_node(() => cleared.set(true))
  ctx.on_visual_only_trigger(() => alt_color.update(v => !v))
  let red_box = @locus.Color::from_rgb8(220, 38, 38)
  let blue_box = @locus.Color::from_rgb8(37, 99, 235)
  let btn_normal = @locus.Color::from_rgb8(15, 118, 110)
  let btn_alt = @locus.Color::from_rgb8(147, 51, 234)
  let btn_hover = @locus.Color::from_rgb8(20, 184, 166)
  let btn_pressed = @locus.Color::from_rgb8(17, 94, 89)
  let label_style = @layout.TextStyle::new(font_size=15.0)
  let btn_text_style = @layout.TextStyle::new(
    font_size=14.0,
    font_weight=@layout.FontWeight::bold(),
  )
  ignore(
    box(ctx)
    ..bind_style(() => {
      @layout.flex_column()
      .with_size(
        @layout.px(ctx.viewport_width()),
        @layout.px(ctx.viewport_height()),
      )
      .with_align_items(@layout.AlignItems::FlexStart)
      .with_padding(@layout.edges_uniform(16.0))
      .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0))
    })
    ..children(container => {
      container.mount_dynamic(() => !cleared.get(), body => {
        ignore(
          box(body)
          ..style(
            @layout.flex_row()
            .with_size(@layout.px(101.0), @layout.px(40.0))
            .with_align_items(@layout.AlignItems::FlexStart),
          )
          ..children(row => {
            ignore(
              box(row)
              ..style(
                @layout.block_style().with_size(
                  @layout.px(50.5),
                  @layout.px(40.0),
                ),
              )
              ..background(red_box),
            )
            ignore(
              box(row)
              ..style(
                @layout.block_style().with_size(
                  @layout.px(50.5),
                  @layout.px(40.0),
                ),
              )
              ..background(blue_box),
            )
          }),
        )
        ignore(
          text(
            body,
            () => {
              "Scale: " +
              ctx.scale_factor().to_string() +
              " Clicks: " +
              clicks.get().to_string()
            },
            text_style=label_style,
            color=@locus.Color::from_rgb8(15, 23, 42),
          )..style(@layout.block_style().with_height(@layout.px(28.0))),
        )
        ignore(
          button(body, () => "Bump", text_style=btn_text_style)
          ..style(
            @layout.flex_row()
            .with_size(@layout.px(160.0), @layout.px(40.0))
            .with_align_items(@layout.AlignItems::Center)
            .with_justify_content(@layout.JustifyContent::Center),
          )
          ..colors(normal=btn_normal, hover=btn_hover, pressed=btn_pressed)
          ..bind_normal_color(() => {
            if alt_color.get() {
              btn_alt
            } else {
              btn_normal
            }
          })
          ..radii(@locus.CornerRadii::uniform(6.0))
          ..on_click(() => clicks.update(n => n + 1)),
        )
      })
    }),
  )
}

///|
/// Business root #3 (`lifecycle_probe_root`):
/// Cross-ABI deterministic lifecycle probe driven by `HostEvent::ProbeStep(1..5)`
/// and standard pointer clicks:
/// - Interactive `"Probe Click"` button (`160x40` at `(16, 16)`, center `(96, 36)`)
///   and reactive `"ProbeClicks: <n>"` text label at `y = 64` (proving continued
///   click responsiveness after frame rejection or surface loss).
/// - `step = 1`: binds a second scene node (`node_b`) to the same real positive
///   31-bit `ShapedTextId` (`S1`) held by `node_a`.
/// - `step = 2`: removes `node_a` (and its layout node) while keeping `node_b`
///   alive (`S1` stays in `scene_active_ids`, not retired).
/// - `step = 3`: removes `node_b` (`S1` drains and retires from scene).
/// - `step = 4`: switches `aba_node_a` from `A -> B -> A` within one frame
///   (`@locus` cancels `A`'s pending retirement; zero premature release).
/// - `step = 5`: removes old rebind scene node, creates a replacement scene node
///   and calls `layout.set_user_tag(rebind_layout, new_scene.to_u64())`
///   (`text_measure_calls == 0`, `layout_upserts >= 1`, same `ShapedTextId` preserved).
pub fn lifecycle_probe_root(ctx : ViewCtx) -> Unit {
  let clicks = ctx.atom(0)
  let alt_visual = ctx.atom(false)
  let cleared = ctx.atom(false)
  ctx.on_clear_last_node(() => cleared.set(true))
  ctx.on_visual_only_trigger(() => alt_visual.update(v => !v))
  let btn_normal = @locus.Color::from_rgb8(37, 99, 235)
  let btn_alt = @locus.Color::from_rgb8(16, 185, 129)
  let btn_hover = @locus.Color::from_rgb8(59, 130, 246)
  let btn_pressed = @locus.Color::from_rgb8(29, 78, 216)
  let label_style = @layout.TextStyle::new(font_size=14.0)
  let btn_text_style = @layout.TextStyle::new(
    font_size=14.0,
    font_weight=@layout.FontWeight::bold(),
  )
  let text_color = @locus.Color::from_rgb8(15, 23, 42)
  ignore(
    box(ctx)
    ..bind_style(() => {
      @layout.flex_column()
      .with_size(
        @layout.px(ctx.viewport_width()),
        @layout.px(ctx.viewport_height()),
      )
      .with_align_items(@layout.AlignItems::FlexStart)
      .with_padding(@layout.edges_uniform(16.0))
      .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0))
    })
    ..children(container => {
      container.mount_dynamic(() => !cleared.get(), body => {
        ignore(
          button(body, () => "Probe Click", text_style=btn_text_style)
          ..style(
            @layout.flex_row()
            .with_size(@layout.px(160.0), @layout.px(40.0))
            .with_align_items(@layout.AlignItems::Center)
            .with_justify_content(@layout.JustifyContent::Center),
          )
          ..colors(normal=btn_normal, hover=btn_hover, pressed=btn_pressed)
          ..bind_normal_color(() => {
            if alt_visual.get() {
              btn_alt
            } else {
              btn_normal
            }
          })
          ..radii(@locus.CornerRadii::uniform(6.0))
          ..on_click(() => clicks.update(n => n + 1)),
        )
        ignore(
          text(
            body,
            () => "ProbeClicks: " + clicks.get().to_string(),
            text_style=label_style,
            color=text_color,
          )..style(@layout.block_style().with_height(@layout.px(24.0))),
        )

        // Shared ShapedTextId S1 primary node (`node_a`, removed in step 2).
        let shared_a_scope_ref : Ref[@delta.OwnerScope?] = Ref(None)
        let shared_a_scene_ref : Ref[@locus.SceneNodeId] = Ref(
          @locus.SceneNodeId::none(),
        )
        let shared_b_scope_ref : Ref[@delta.OwnerScope?] = Ref(None)
        match body.core.rt.try_create_child_scope(owner=body.owner) {
          Some(sa_scope) => {
            shared_a_scope_ref.val = Some(sa_scope)
            let sa_scene = body.core.scene.create_node(
              visual=@locus.NodeVisual::from_text_run(
                @locus.TextRunVisual::new(text_color),
              ),
              scope=sa_scope,
            )
            ignore(body.core.scene.append_child(body.parent_scene, sa_scene))
            let sa_layout = body.core.layout.create_text_node(
              "Shared Paragraph",
              text_style=label_style,
              style=@layout.block_style().with_height(@layout.px(22.0)),
              user_tag=sa_scene.to_u64(),
              owner=sa_scope,
            )
            body.core.track_text_node(sa_layout, sa_scope)
            ignore(body.core.layout.append_child(body.parent_layout, sa_layout))
            shared_a_scene_ref.val = sa_scene
          }
          None => ()
        }

        // Same-frame A -> B -> A nodes (`step = 4`).
        let aba_a = static_text(
          body,
          "ABA-Alpha",
          text_style=label_style,
          color=text_color,
        )..style(@layout.block_style().with_height(@layout.px(22.0)))
        let aba_b = static_text(
          body,
          "ABA-Beta",
          text_style=label_style,
          color=text_color,
        )..style(@layout.block_style().with_height(@layout.px(22.0)))

        // `set_user_tag` zero-remeasure rebind node (`step = 5`).
        let rebind_scope_ref : Ref[@delta.OwnerScope?] = Ref(None)
        let rebind_layout_ref : Ref[@layout.LayoutNodeId] = Ref(
          @layout.LayoutNodeId::invalid(),
        )
        let rebind_scene_ref : Ref[@locus.SceneNodeId] = Ref(
          @locus.SceneNodeId::none(),
        )
        match body.core.rt.try_create_child_scope(owner=body.owner) {
          Some(rb_scope) => {
            rebind_scope_ref.val = Some(rb_scope)
            let rb_scene = body.core.scene.create_node(
              visual=@locus.NodeVisual::from_text_run(
                @locus.TextRunVisual::new(text_color),
              ),
              scope=rb_scope,
            )
            ignore(body.core.scene.append_child(body.parent_scene, rb_scene))
            let rb_layout = body.core.layout.create_text_node(
              "Rebind-Text",
              text_style=label_style,
              style=@layout.block_style().with_height(@layout.px(22.0)),
              user_tag=rb_scene.to_u64(),
              owner=rb_scope,
            )
            body.core.track_text_node(rb_layout, rb_scope)
            ignore(body.core.layout.append_child(body.parent_layout, rb_layout))
            rebind_layout_ref.val = rb_layout
            rebind_scene_ref.val = rb_scene
          }
          None => ()
        }

        let core = body.core
        let body_owner = body.owner
        let body_parent_scene = body.parent_scene
        body.on_probe_step(step => {
          match step {
            1 =>
              // Attach second scene node (`node_b`) sharing the exact same ShapedTextId S1.
              if shared_b_scope_ref.val is None {
                let sa_scene = shared_a_scene_ref.val
                if core.scene.contains(sa_scene) {
                  match core.scene.shaped_text(sa_scene) {
                    Some(s1) if s1.is_valid() =>
                      match core.rt.try_create_child_scope(owner=body_owner) {
                        Some(sb_scope) => {
                          shared_b_scope_ref.val = Some(sb_scope)
                          let baseline = core.scene.first_baseline(sa_scene)
                          let sb_scene = core.scene.create_node(
                            visual=@locus.NodeVisual::from_text_run(
                              @locus.TextRunVisual::new(text_color),
                            ),
                            rect=@locus.Rect::new(200.0, 96.0, 180.0, 22.0),
                            visible=true,
                            scope=sb_scope,
                          )
                          ignore(
                            core.scene.append_child(body_parent_scene, sb_scene),
                          )
                          ignore(
                            core.scene.set_first_baseline(sb_scene, baseline),
                          )
                          ignore(core.scene.set_shaped_text(sb_scene, s1))
                        }
                        None => ()
                      }
                    _ => ()
                  }
                }
              }
            2 =>
              // Remove first shared holder (`node_a` + its layout node) while `node_b` retains S1.
              match shared_a_scope_ref.val {
                Some(sa_scope) => {
                  shared_a_scope_ref.val = None
                  sa_scope.dispose()
                }
                None => ()
              }
            3 =>
              // Remove last shared holder (`node_b`) -> S1 drains and retires from scene.
              match shared_b_scope_ref.val {
                Some(sb_scope) => {
                  shared_b_scope_ref.val = None
                  sb_scope.dispose()
                }
                None => ()
              }
            4 => {
              // Same-frame A -> B -> A: `@locus` cancels A's pending retirement before drain.
              let na = aba_a.scene_node()
              let nb = aba_b.scene_node()
              if core.scene.contains(na) && core.scene.contains(nb) {
                match (core.scene.shaped_text(na), core.scene.shaped_text(nb)) {
                  (Some(id_a), Some(id_b)) if id_a.is_valid() && id_b.is_valid() => {
                    ignore(core.scene.set_shaped_text(na, id_b))
                    ignore(core.scene.set_shaped_text(na, id_a))
                  }
                  _ => ()
                }
              }
            }
            5 =>
              // Rebind cached layout text node to a fresh scene node via `set_user_tag` only
              // (zero text remeasurement, `layout_upserts >= 1`, same ShapedTextId preserved).
              match rebind_scope_ref.val {
                Some(rb_scope) if rb_scope.is_alive() &&
                  core.layout.is_alive(rebind_layout_ref.val) => {
                  let old_scene = rebind_scene_ref.val
                  if core.scene.contains(old_scene) {
                    ignore(core.scene.remove_node(old_scene))
                  }
                  let new_scene = core.scene.create_node(
                    visual=@locus.NodeVisual::from_text_run(
                      @locus.TextRunVisual::new(text_color),
                    ),
                    scope=rb_scope,
                  )
                  ignore(core.scene.append_child(body_parent_scene, new_scene))
                  rebind_scene_ref.val = new_scene
                  ignore(
                    core.layout.set_user_tag(
                      rebind_layout_ref.val,
                      new_scene.to_u64(),
                    ),
                  )
                }
                _ => ()
              }
            _ => ()
          }
        })
        body_owner.on_cleanup(() => {
          shared_a_scope_ref.val = None
          shared_b_scope_ref.val = None
          rebind_scope_ref.val = None
        })
      })
    }),
  )
}

///|
/// Looks up a built-in business root component by integer kind (`0..4`).
pub fn root_by_kind(kind : Int32) -> ((ViewCtx) -> Unit)? {
  match kind {
    0 => Some(counter_app_root)
    1 => Some(toggle_banner_root)
    2 => Some(dpi_seam_root)
    3 => Some(lifecycle_probe_root)
    4 => Some(workspace_app_root)
    _ => None
  }
}
