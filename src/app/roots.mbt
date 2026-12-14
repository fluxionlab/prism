///|
/// Built-in root kind identifier for `counter_app_root`.
pub const APP_KIND_COUNTER : Int32 = 0

///|
/// Built-in root kind identifier for `toggle_banner_root`.
pub const APP_KIND_TOGGLE_BANNER : Int32 = 1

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
          text(
            body,
            () => "Count: " + count.get().to_string(),
            text_style=label_style,
            color=@locus.Color::from_rgb8(15, 23, 42),
          )..style(@layout.block_style().with_height(@layout.px(28.0))),
        )
        ignore(
          button(body, () => "Increment", text_style=btn_text_style)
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
          ..on_click(() => count.update(n => n + 1)),
        )
        ignore(
          button(body, () => "Theme", text_style=btn_text_style)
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
          ..on_click(() => alt_theme.update(v => !v)),
        )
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
/// Looks up a built-in business root component by integer kind (`0` or `1`).
pub fn root_by_kind(kind : Int32) -> ((ViewCtx) -> Unit)? {
  match kind {
    0 => Some(counter_app_root)
    1 => Some(toggle_banner_root)
    _ => None
  }
}
