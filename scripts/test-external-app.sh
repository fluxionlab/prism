#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.moon/bin:$PATH"
if ! command -v node >/dev/null 2>&1 && [[ -d "$HOME/.nvm/versions/node" ]]; then
  LATEST_NODE_DIR="$(find "$HOME/.nvm/versions/node" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1)"
  if [[ -n "$LATEST_NODE_DIR" ]]; then
    export PATH="$LATEST_NODE_DIR/bin:$PATH"
  fi
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd -P)"

HOST_OS="$(uname -s 2>/dev/null || echo unknown)"
IS_WINDOWS=0
case "$HOST_OS" in
  MINGW*|MSYS*|CYGWIN*|Windows_NT*)
    IS_WINDOWS=1
    ;;
esac

to_win_path() {
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -m "$1"
  else
    printf '%s' "$1"
  fi
}

to_posix_path() {
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -u "$1"
  else
    printf '%s' "$1"
  fi
}

KEEP_TEMP=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --keep-temp)
      KEEP_TEMP=1
      shift
      ;;
    -h|--help)
      cat <<'EOF'
Usage: bash scripts/test-external-app.sh [--keep-temp]

Creates a standalone multi-package MoonBit external consumer project outside
the Prism repository (in $TMPDIR / OS temp dir), builds and audits it without
modifying or forking Prism, and runs platform-appropriate end-to-end packaging,
pixel readback, 500ms Tooltip, wheel-scrollable multiline TextEditorView,
native MenuBar, and strict zero-leak verification.
EOF
      exit 0
      ;;
    *)
      echo "error: unknown option: $1" >&2
      exit 2
      ;;
  esac
done

for tool in moon node; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "error: required tool '$tool' not found in PATH" >&2
    exit 1
  fi
done

MOON_BIN="$(command -v moon)"
MOON_INCLUDE="$(cd "$(dirname "$MOON_BIN")/.." && pwd -P)/include"
if [[ ! -f "$MOON_INCLUDE/moonbit.h" ]]; then
  echo "error: moonbit.h not found at $MOON_INCLUDE/moonbit.h" >&2
  exit 1
fi

GEN_SCRIPT="$ROOT_DIR/scripts/gen-external-wrapper.mjs"
AUDIT_SCRIPT="$ROOT_DIR/scripts/audit-native-symbols.mjs"
SPINE_MBT="$ROOT_DIR/src/spine_native/spine_native.mbt"
for req_file in "$GEN_SCRIPT" "$AUDIT_SCRIPT" "$SPINE_MBT"; do
  if [[ ! -s "$req_file" ]]; then
    echo "error: missing required Prism script/file: $req_file" >&2
    exit 1
  fi
done

is_inside_dir() {
  local child_real="$1"
  local parent_real="$2"
  [[ "$child_real" == "$parent_real" || "$child_real" == "$parent_real"/* ]]
}

# Pick an external temporary directory strictly OUTSIDE the Prism repository.
# Note: scripts/ci.sh exports TMPDIR="$PWD/_build/tmp" for MoonBit temp files;
# when TMPDIR points inside ROOT_DIR, fall back to the OS temp directory so the
# external multi-package consumer truly lives outside the Prism repository.
EXT_TMP_BASE=""
if [[ -n "${PRISM_EXTERNAL_APP_TMPDIR:-}" ]]; then
  EXT_TMP_BASE="$(to_posix_path "$PRISM_EXTERNAL_APP_TMPDIR")"
elif [[ -n "${TMPDIR:-}" ]]; then
  CAND_TMP="$(to_posix_path "$TMPDIR")"
  if [[ -d "$CAND_TMP" ]]; then
    CAND_REAL="$(cd "$CAND_TMP" && pwd -P)"
    if ! is_inside_dir "$CAND_REAL" "$ROOT_DIR"; then
      EXT_TMP_BASE="$CAND_TMP"
    fi
  fi
fi

if [[ -z "$EXT_TMP_BASE" ]]; then
  if [[ "$IS_WINDOWS" -eq 1 ]]; then
    if [[ -n "${TEMP:-}" ]]; then
      EXT_TMP_BASE="$(to_posix_path "$TEMP")"
    elif [[ -n "${TMP:-}" ]]; then
      EXT_TMP_BASE="$(to_posix_path "$TMP")"
    else
      EXT_TMP_BASE="/tmp"
    fi
  else
    EXT_TMP_BASE="/tmp"
  fi
fi

mkdir -p "$EXT_TMP_BASE"
TMP_ROOT="$(mktemp -d "${EXT_TMP_BASE%/}/prism-ext-consumer-XXXXXX")"
TMP_ROOT_REAL="$(cd "$TMP_ROOT" && pwd -P)"
if is_inside_dir "$TMP_ROOT_REAL" "$ROOT_DIR"; then
  rm -rf "$TMP_ROOT"
  echo "error: external consumer temp directory ($TMP_ROOT_REAL) must be strictly outside Prism repo ($ROOT_DIR)" >&2
  exit 1
fi

cleanup() {
  if [[ "$KEEP_TEMP" -eq 1 ]]; then
    echo "==> [external-app] Preserved external consumer workspace: $TMP_ROOT"
  else
    rm -rf "$TMP_ROOT"
  fi
}
trap cleanup EXIT

assert_archive_audit_output() {
  local out="$1"
  local label="$2"
  if [[ ! "$out" =~ ^moonbit_init=1[[:space:]]exported=([1-9][0-9]*)/([1-9][0-9]*)$ ]] ||
     [[ "${BASH_REMATCH[1]}" != "${BASH_REMATCH[2]}" ]]; then
    echo "error: ${label} returned unexpected or empty symbol audit output: '$out'" >&2
    exit 1
  fi
}

assert_init_only_audit_output() {
  local out="$1"
  local expected="$2"
  local label="$3"
  if [[ "$out" != "moonbit_init=${expected}" ]]; then
    echo "error: ${label} returned unexpected or empty init audit output: '$out' (expected 'moonbit_init=${expected}')" >&2
    exit 1
  fi
}

echo "==> [external-app] Creating out-of-repo multi-package moon.mod consumer at $TMP_ROOT..."

APP_DIR="$TMP_ROOT/ext_consumer"
ASSETS_DIR="$TMP_ROOT/ext_assets"
PNG_FILE_POSIX="$ASSETS_DIR/ext_file_badge.png"
mkdir -p "$APP_DIR/src/assets" "$APP_DIR/src/ui" "$APP_DIR/src/entry" "$ASSETS_DIR"

PNG_FILE_FOR_APP="$PNG_FILE_POSIX"
if [[ "$IS_WINDOWS" -eq 1 ]]; then
  PNG_FILE_FOR_APP="$(to_win_path "$PNG_FILE_POSIX")"
fi

# 1. Generate a valid 4x4 opaque magenta (220, 40, 200, 255) PNG file on disk
#    for MoonBit `ctx.register_image_file(...)` testing, and scaffold the
#    3-sub-package external consumer project (`assets`, `ui`, `entry`).
node - "$ROOT_DIR" "$APP_DIR" "$PNG_FILE_POSIX" "$PNG_FILE_FOR_APP" <<'NODE_EOF'
const fs = require("node:fs");
const path = require("node:path");
const zlib = require("node:zlib");

const [prismRoot, appDir, pngFileFsPath, pngFileMoonBitPath] = process.argv.slice(2);

function crc32(buf) {
  let crc = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    crc ^= buf[i];
    for (let k = 0; k < 8; k++) {
      crc = (crc >>> 1) ^ (0xedb88320 & -(crc & 1));
    }
  }
  return (crc ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const lenBuf = Buffer.alloc(4);
  lenBuf.writeUInt32BE(data.length, 0);
  const typeBuf = Buffer.from(type, "ascii");
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(Buffer.concat([typeBuf, data])), 0);
  return Buffer.concat([lenBuf, typeBuf, data, crcBuf]);
}

function encodeSolidRgbaPng(width, height, r, g, b, a) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;

  const stride = 1 + width * 4;
  const raw = Buffer.alloc(stride * height);
  for (let y = 0; y < height; y++) {
    raw[y * stride] = 0; // filter None
    for (let x = 0; x < width; x++) {
      const off = y * stride + 1 + x * 4;
      raw[off + 0] = r;
      raw[off + 1] = g;
      raw[off + 2] = b;
      raw[off + 3] = a;
    }
  }
  const idat = zlib.deflateSync(raw);
  const sig = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  return Buffer.concat([
    sig,
    pngChunk("IHDR", ihdr),
    pngChunk("IDAT", idat),
    pngChunk("IEND", Buffer.alloc(0)),
  ]);
}

function readModVersion(modDir, fallback) {
  const modPath = path.join(modDir, "moon.mod");
  if (!fs.existsSync(modPath)) return fallback;
  const m = fs.readFileSync(modPath, "utf8").match(/^\s*version\s*=\s*"([^"]+)"/m);
  return m ? m[1] : fallback;
}

// Write 4x4 opaque magenta (220, 40, 200, 255) PNG file on disk.
const magentaPng = encodeSolidRgbaPng(4, 4, 220, 40, 200, 255);
fs.writeFileSync(pngFileFsPath, magentaPng);

const prismVer = readModVersion(prismRoot, "0.1.0");
const deltaVer = readModVersion(path.join(prismRoot, ".deps", "delta"), "0.1.0");
const layoutVer = readModVersion(path.join(prismRoot, ".deps", "layout"), "0.1.0");
const locusVer = readModVersion(path.join(prismRoot, ".deps", "locus"), "0.1.0");

const escapedPngPath = pngFileMoonBitPath
  .replace(/\\/g, "/")
  .replace(/"/g, '\\"');

// Root moon.mod of external multi-package consumer project.
fs.writeFileSync(
  path.join(appDir, "moon.mod"),
  `name = "acme/ext_consumer"
version = "0.1.0"
source = "src"

import {
  "fluxionlab/delta@${deltaVer}",
  "fluxionlab/layout@${layoutVer}",
  "fluxionlab/locus@${locusVer}",
  "fluxionlab/prism@${prismVer}",
}
`,
  "utf8"
);

// Sub-package 1: acme/ext_consumer/assets (isomorphic assets, IDs & editor document).
fs.writeFileSync(
  path.join(appDir, "src", "assets", "moon.pkg"),
  `import {
}
`,
  "utf8"
);

fs.writeFileSync(
  path.join(appDir, "src", "assets", "assets.mbt"),
  `///|
pub const RGBA_IMAGE_ID : Int32 = 5001

///|
pub const PNG_BYTES_IMAGE_ID : Int32 = 5002

///|
pub const PNG_FILE_IMAGE_ID : Int32 = 5003

///|
pub const MENU_CMD_PING : Int32 = 701

///|
pub const MENU_CMD_TOGGLE_NOTE : Int32 = 702

///|
/// 16x16 straight RGBA8 emerald green (24, 200, 96, 255).
pub fn build_rgba8_badge() -> Bytes {
  let pixels : Array[Byte] = Array(capacity=16 * 16 * 4)
  for _i = 0; _i < 16 * 16; _i = _i + 1 {
    pixels.push(b'\\x18')
    pixels.push(b'\\xC8')
    pixels.push(b'\\x60')
    pixels.push(b'\\xFF')
  }
  Bytes::from_array(pixels)
}

///|
/// 4x4 PNG: top 2 rows opaque cyan (20, 200, 230, 255),
/// bottom 2 rows semi-transparent orange (200, 100, 50, 128).
pub fn build_png_badge_bytes() -> Bytes {
  Bytes::from_array([
    b'\\x89', b'\\x50', b'\\x4E', b'\\x47', b'\\x0D', b'\\x0A', b'\\x1A', b'\\x0A',
    b'\\x00', b'\\x00', b'\\x00', b'\\x0D', b'\\x49', b'\\x48', b'\\x44', b'\\x52',
    b'\\x00', b'\\x00', b'\\x00', b'\\x04', b'\\x00', b'\\x00', b'\\x00', b'\\x04',
    b'\\x08', b'\\x06', b'\\x00', b'\\x00', b'\\x00', b'\\xA9', b'\\xF1', b'\\x9E',
    b'\\x7E', b'\\x00', b'\\x00', b'\\x00', b'\\x19', b'\\x49', b'\\x44', b'\\x41',
    b'\\x54', b'\\x78', b'\\xDA', b'\\x63', b'\\x10', b'\\x39', b'\\xF1', b'\\xEC',
    b'\\x3F', b'\\x32', b'\\x66', b'\\xC0', b'\\x10', b'\\x38', b'\\x91', b'\\x62',
    b'\\xD4', b'\\x80', b'\\x8C', b'\\x31', b'\\x04', b'\\x00', b'\\x5A', b'\\xC3',
    b'\\x24', b'\\xF9', b'\\xBC', b'\\x27', b'\\xCE', b'\\xB5', b'\\x00', b'\\x00',
    b'\\x00', b'\\x00', b'\\x49', b'\\x45', b'\\x4E', b'\\x44', b'\\xAE', b'\\x42',
    b'\\x60', b'\\x82',
  ])
}

///|
pub fn png_file_path() -> String {
  "${escapedPngPath}"
}

///|
pub fn multiline_editor_text() -> String {
  let buf = StringBuilder()
  for i = 1; i <= 24; i = i + 1 {
    if i > 1 {
      buf.write_string("\\n")
    }
    buf.write_string("EXT_LINE_")
    if i < 10 {
      buf.write_string("0")
    }
    buf.write_string(i.to_string())
    buf.write_string(" External multiline editor scrollable content")
  }
  buf.to_string()
}
`,
  "utf8"
);

// Sub-package 2: acme/ext_consumer/ui (isomorphic UI root consuming assets & prism/app).
fs.writeFileSync(
  path.join(appDir, "src", "ui", "moon.pkg"),
  `import {
  "acme/ext_consumer/assets" @assets,
  "fluxionlab/layout" @layout,
  "fluxionlab/locus" @locus,
  "fluxionlab/prism/app" @app,
  "fluxionlab/prism/editor" @editor,
  "fluxionlab/prism/focus" @focus,
  "fluxionlab/prism/shell" @shell,
  "fluxionlab/prism/widgets" @widgets,
}
`,
  "utf8"
);

fs.writeFileSync(
  path.join(appDir, "src", "ui", "ui.mbt"),
  `///|
/// Standalone external multi-package root exercising:
/// 1. MoonBit RGBA8 + PNG encoded bytes + PNG file path images (scoped auto-cleanup)
/// 2. Default 500ms delayed Tooltip (monotonic clock driven)
/// 3. Wheel-scrollable multiline TextEditorView (focused)
/// 4. Native MenuBar with reactive command handler
pub fn ext_app_root(ctx : @app.ViewCtx) -> Unit {
  let menu_hits = ctx.atom(0)
  let note_on = ctx.atom(false)

  let img_rgba = ctx
    .register_image_rgba8(
      width=16,
      height=16,
      @assets.build_rgba8_badge(),
      id=@locus.ImageId::from_raw(@assets.RGBA_IMAGE_ID),
    )
    .unwrap()
  let img_png = ctx
    .register_image_encoded(
      @assets.build_png_badge_bytes(),
      id=@locus.ImageId::from_raw(@assets.PNG_BYTES_IMAGE_ID),
    )
    .unwrap()
  let img_file = ctx
    .register_image_file(
      @assets.png_file_path(),
      id=@locus.ImageId::from_raw(@assets.PNG_FILE_IMAGE_ID),
    )
    .unwrap()

  ctx.set_menu_bar((bar, scope) => {
    let ext_menu = bar.add_submenu("External", scope~)
    let ping_cmd = @shell.MenuCommandId::from_raw(@assets.MENU_CMD_PING).unwrap()
    ignore(
      bar.add_action(
        "Ping Counter",
        ping_cmd,
        parent=ext_menu,
        shortcut=@focus.ShortcutCombo::primary(@focus.KeyCode::char("p")),
        on_command=() => menu_hits.set(menu_hits.peek() + 1),
        scope~,
      ),
    )
    let toggle_cmd = @shell.MenuCommandId::from_raw(@assets.MENU_CMD_TOGGLE_NOTE).unwrap()
    ignore(
      bar.add_action(
        "Toggle Note",
        toggle_cmd,
        parent=ext_menu,
        on_command=() => note_on.set(!note_on.peek()),
        scope~,
      ),
    )
  })

  let layer = @app.overlay_layer(ctx).unwrap()
  let tip = @widgets.Tooltip::try_new(layer, owner=ctx.scope()).unwrap()

  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(@layout.px(640.0), @layout.px(400.0))
    .with_padding(@layout.edges_uniform(16.0))
    .with_row_gap(@layout.lp_px(12.0)),
  )
  ..background(@locus.Color::from_rgb8(255, 255, 255))
  ..children(body => {
    // Row 1 (y=16..56): 3 MoonBit images + 500ms delayed Tooltip trigger.
    @app.box(body)
    ..style(
      @layout.flex_row()
      .with_size(@layout.px(608.0), @layout.px(40.0))
      .with_column_gap(@layout.lp_px(12.0)),
    )
    ..children(row => {
      // (16..56, 16..56): RGBA8 emerald green (center 36, 36)
      @app.box(row)
      ..style(@layout.block_style().with_size(@layout.px(40.0), @layout.px(40.0)))
      ..visual(
        @locus.NodeVisual::from_image(
          @locus.ImageVisual::new(img_rgba, fit=@locus.ImageFit::Fill),
        ),
      )
      .mount()

      // (68..108, 16..56): PNG encoded bytes (top cyan 88, 24; bottom orange 88, 48)
      @app.box(row)
      ..style(@layout.block_style().with_size(@layout.px(40.0), @layout.px(40.0)))
      ..visual(
        @locus.NodeVisual::from_image(
          @locus.ImageVisual::new(img_png, fit=@locus.ImageFit::Fill),
        ),
      )
      .mount()

      // (120..160, 16..56): PNG file path magenta (center 140, 36)
      @app.box(row)
      ..style(@layout.block_style().with_size(@layout.px(40.0), @layout.px(40.0)))
      ..visual(
        @locus.NodeVisual::from_image(
          @locus.ImageVisual::new(img_file, fit=@locus.ImageFit::Fill),
        ),
      )
      .mount()

      // (172..332, 16..56): 500ms delayed Tooltip hover trigger (center 252, 36)
      let trigger = @app.box(row)
      ..style(@layout.flex_row().with_size(@layout.px(160.0), @layout.px(40.0)))
      ..background(@locus.Color::from_rgb8(42, 92, 184))
      ..children(tc => {
        @app.static_text(
          tc,
          "Hover For Tooltip",
          color=@locus.Color::from_rgb8(255, 255, 255),
        ).mount()
      })
      .handle()
      ignore(
        tip.bind_trigger(trigger.scene_node(), text="EXT_CONSUMER_TOOLTIP_500MS"),
      )
    })
    .mount()

    // Row 2 (y=68..96): Marker & reactive menu counter.
    @app.box(body)
    ..style(
      @layout.flex_row()
      .with_size(@layout.px(608.0), @layout.px(28.0))
      .with_column_gap(@layout.lp_px(16.0)),
    )
    ..children(status => {
      @app.static_text(
        status,
        "EXT_CONSUMER_MULTI_PKG_MARKER",
        color=@locus.Color::from_rgb8(24, 32, 48),
      ).mount()
      @app.text(
        status,
        () => "MenuHits=" + menu_hits.get().to_string(),
        color=@locus.Color::from_rgb8(24, 32, 48),
      ).mount()
      @app.text(
        status,
        () => if note_on.get() { "Note=ON" } else { "Note=OFF" },
        color=@locus.Color::from_rgb8(24, 32, 48),
      ).mount()
    })
    .mount()

    // Row 3 (y=108..248): Focused wheel-scrollable multiline TextEditorView (500x140).
    let ed = @app.text_editor(
      body,
      initial_text=@assets.multiline_editor_text(),
      config=@editor.EditorConfig::new(single_line=false),
      style=@editor.EditorViewStyle::new(
        box_style=@layout.flex_column()
          .with_size(@layout.px(500.0), @layout.px(140.0))
          .with_padding(@layout.edges_xy(8.0, 6.0)),
        text_style=@layout.TextStyle::new(font_size=14.0),
        background_color=@locus.Color::from_rgb8(244, 246, 250),
        text_color=@locus.Color::from_rgb8(18, 22, 30),
        caret_width=2.0,
      ),
      focused=true,
      a11y_name="External Multiline Editor",
    ).handle()
    ed.view.state().set_caret(0)
  })
  .mount()
}
`,
  "utf8"
);

// Sub-package 3: acme/ext_consumer/entry (native entry registering root & initial WindowConfig).
fs.writeFileSync(
  path.join(appDir, "src", "entry", "moon.pkg"),
  `import {
  "acme/ext_consumer/ui" @ui,
  "fluxionlab/prism/app" @app,
  "fluxionlab/prism/spine_native" @spine_native,
}

options(
  "supported_targets": "native",
)
`,
  "utf8"
);

fs.writeFileSync(
  path.join(appDir, "src", "entry", "entry.mbt"),
  `///|
/// Native entry invoked idempotently by the generated thin foreign_library wrapper.
pub fn init_external_app() -> Unit {
  @spine_native.set_initial_window_config(
    @app.WindowConfig::onscreen(
      width=640.0,
      height=400.0,
      min_width=480.0,
      min_height=320.0,
      max_width=1920.0,
      max_height=1080.0,
      title="Acme External Multi-Pkg App",
      appearance=@app.WindowAppearance::Dark,
      vsync_coalescing=true,
      caret_blink_ms=40,
    ),
  )
  @spine_native.register_app_root(@ui.ext_app_root)
}
`,
  "utf8"
);

console.log("EXTERNAL_CONSUMER_SCAFFOLD_OK pkgs=3");
NODE_EOF

# 2. Generate thin root foreign_library wrapper & build single release archive
#    for the external multi-package consumer (used by behavior verifiers on all 3 OSes).
WRAP_WORK="$TMP_ROOT/wrap_work"
mkdir -p "$WRAP_WORK"

GEN_PRISM_ARG="$ROOT_DIR"
GEN_APP_ARG="$APP_DIR"
GEN_OUT_ARG="$WRAP_WORK"
GEN_SCRIPT_ARG="$GEN_SCRIPT"
AUDIT_SCRIPT_ARG="$AUDIT_SCRIPT"
SPINE_MBT_ARG="$SPINE_MBT"
if [[ "$IS_WINDOWS" -eq 1 ]]; then
  GEN_PRISM_ARG="$(to_win_path "$ROOT_DIR")"
  GEN_APP_ARG="$(to_win_path "$APP_DIR")"
  GEN_OUT_ARG="$(to_win_path "$WRAP_WORK")"
  GEN_SCRIPT_ARG="$(to_win_path "$GEN_SCRIPT")"
  AUDIT_SCRIPT_ARG="$(to_win_path "$AUDIT_SCRIPT")"
  SPINE_MBT_ARG="$(to_win_path "$SPINE_MBT")"
fi

echo "==> [external-app] Generating thin root foreign_library wrapper for acme/ext_consumer..."
GEN_OUT="$(node "$GEN_SCRIPT_ARG" \
  --prism-root "$GEN_PRISM_ARG" \
  --app-dir "$GEN_APP_ARG" \
  --entry-pkg acme/ext_consumer/entry \
  --init-fn init_external_app \
  --out-dir "$GEN_OUT_ARG")"
printf '%s\n' "$GEN_OUT"
if [[ ! "$GEN_OUT" =~ ^WRAPPER_GEN_OK[[:space:]]exports=([1-9][0-9]*)[[:space:]] ]]; then
  echo "error: gen-external-wrapper.mjs returned unexpected output: '$GEN_OUT'" >&2
  exit 1
fi
if [[ ! -s "$WRAP_WORK/moon.work" || ! -s "$WRAP_WORK/wrapper/wrapper.mbt" ]]; then
  echo "error: generated wrapper files missing in $WRAP_WORK" >&2
  exit 1
fi

echo "==> [external-app] Building external consumer release foreign_library archive..."
WRAP_BUILD_JSON="$TMP_ROOT/wrap_build.json"
if ! (cd "$WRAP_WORK" && moon build --target native --release --output-json ./wrapper >"$WRAP_BUILD_JSON"); then
  cat "$WRAP_BUILD_JSON" >&2 || true
  exit 1
fi

WRAP_BUILD_JSON_ARG="$WRAP_BUILD_JSON"
if [[ "$IS_WINDOWS" -eq 1 ]]; then
  WRAP_BUILD_JSON_ARG="$(to_win_path "$WRAP_BUILD_JSON")"
fi

WRAP_ARCHIVE="$(node -e '
  const fs = require("fs");
  const lines = fs.readFileSync(process.argv[1], "utf8").split(/\r?\n/);
  const artifacts = [];
  for (const line of lines) {
    const t = line.trim();
    if (!t.startsWith("{")) continue;
    try {
      const obj = JSON.parse(t);
      if (obj.$message_type === "artifact" && obj.target_backend === "native" && typeof obj.path === "string") {
        artifacts.push(obj.path);
      }
    } catch (_) {}
  }
  if (artifacts.length !== 1) {
    console.error("error: expected exactly 1 native archive, got " + artifacts.length);
    process.exit(1);
  }
  process.stdout.write(artifacts[0]);
' "$WRAP_BUILD_JSON_ARG")"

WRAP_ARCHIVE_POSIX="$(to_posix_path "$WRAP_ARCHIVE")"
if [[ -z "$WRAP_ARCHIVE" || ! -s "$WRAP_ARCHIVE_POSIX" ]]; then
  echo "error: external consumer release archive missing or empty: $WRAP_ARCHIVE" >&2
  exit 1
fi

if [[ "$IS_WINDOWS" -eq 1 ]]; then
  WIN_WRAP_ARCHIVE="$(to_win_path "$WRAP_ARCHIVE")"
  WRAP_DUMPBIN="$TMP_ROOT/wrap_dumpbin.txt"
  MSYS_NO_PATHCONV=1 dumpbin.exe -nologo -symbols "$WIN_WRAP_ARCHIVE" >"$WRAP_DUMPBIN"
  WRAP_AUDIT="$(node "$AUDIT_SCRIPT_ARG" --mode dumpbin --spine-mbt "$SPINE_MBT_ARG" --symbols-file "$(to_win_path "$WRAP_DUMPBIN")")"
  assert_archive_audit_output "$WRAP_AUDIT" "external consumer archive audit (dumpbin)"
  echo "==> [external-app] External consumer COFF archive audit OK: $WRAP_AUDIT"
else
  WRAP_NM="$TMP_ROOT/wrap_nm.txt"
  nm -g "$WRAP_ARCHIVE" >"$WRAP_NM"
  WRAP_AUDIT="$(node "$AUDIT_SCRIPT_ARG" --mode nm --spine-mbt "$SPINE_MBT_ARG" --symbols-file "$WRAP_NM")"
  assert_archive_audit_output "$WRAP_AUDIT" "external consumer archive audit (nm)"
  echo "==> [external-app] External consumer archive audit OK: $WRAP_AUDIT"
fi

# 3. Portable C11 ABI end-to-end external consumer verifier (runs on Linux and macOS).
if [[ "$HOST_OS" == "Linux" || "$HOST_OS" == "Darwin" ]]; then
  CC_BIN=""
  for cand in clang gcc cc; do
    if command -v "$cand" >/dev/null 2>&1; then
      CC_BIN="$cand"
      break
    fi
  done
  if [[ -z "$CC_BIN" ]]; then
    echo "error: C11 compiler (clang/gcc/cc) required for external consumer C11 verifier" >&2
    exit 1
  fi

  C11_DRIVER="$TMP_ROOT/verify_ext_c11.c"
  cat >"$C11_DRIVER" <<'C11_EOF'
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "prism_image_pool.h"
#include "prism_menu_tree.h"
#include "prism_spine_bridge.h"
#include "prism_text_pool.h"
#include "prism_wire.h"
#include "spine_abi.h"

typedef struct ext_text_payload {
  double font_size;
  int32_t line_count;
} ext_text_payload_t;

typedef struct ext_c11_state {
  prism_text_pool_t text_pool;
  prism_image_pool_t image_pool;
  prism_menu_tree_t menu_tree;
  int32_t last_frame_seq;
  int32_t draw_image_ops;
  int32_t saw_marker;
  int32_t saw_menu_hits_0;
  int32_t saw_menu_hits_1;
  int32_t saw_tooltip;
  int32_t saw_rgba_upsert;
  int32_t saw_png_bytes_upsert;
  int32_t saw_png_file_upsert;
  int32_t saw_image_full_reset;
  int32_t image_updates;
  int32_t menu_updates;
} ext_c11_state_t;

static void must(int cond, const char *msg) {
  if (!cond) {
    fprintf(stderr, "FAIL[ext-c11]: %s\n", msg);
    exit(1);
  }
}

static int utf16_equals_ascii(const uint16_t *u, int32_t len, const char *ascii) {
  size_t alen = strlen(ascii);
  if ((size_t)len != alen) return 0;
  for (size_t i = 0; i < alen; i++) {
    if (u[i] != (uint16_t)(unsigned char)ascii[i]) return 0;
  }
  return 1;
}

static int utf16_ends_with_ascii(const uint16_t *u, int32_t len, const char *suffix) {
  size_t slen = strlen(suffix);
  if ((size_t)len < slen) return 0;
  size_t off = (size_t)len - slen;
  for (size_t i = 0; i < slen; i++) {
    if (u[off + i] != (uint16_t)(unsigned char)suffix[i]) return 0;
  }
  return 1;
}

static void free_text_payload(void *destroy_ctx, int32_t shaped_text_id, void *native_obj) {
  (void)destroy_ctx;
  (void)shaped_text_id;
  free(native_obj);
}

static int32_t on_measure(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result) {
  (void)window_handle;
  (void)font_family_utf16;
  (void)font_family_utf16_len;
  ext_c11_state_t *st = (ext_c11_state_t *)user_data;
  if (utf16_equals_ascii(text_utf16, text_utf16_len, "EXT_CONSUMER_MULTI_PKG_MARKER")) {
    st->saw_marker = 1;
  } else if (utf16_equals_ascii(text_utf16, text_utf16_len, "MenuHits=0")) {
    st->saw_menu_hits_0 = 1;
  } else if (utf16_equals_ascii(text_utf16, text_utf16_len, "MenuHits=1")) {
    st->saw_menu_hits_1 = 1;
  } else if (utf16_equals_ascii(text_utf16, text_utf16_len, "EXT_CONSUMER_TOOLTIP_500MS")) {
    st->saw_tooltip = 1;
  }

  int32_t lines = 1;
  int32_t cur_line = 0;
  int32_t max_line = 0;
  for (int32_t i = 0; i < text_utf16_len; i++) {
    if (text_utf16[i] == (uint16_t)'\n') {
      if (cur_line > max_line) max_line = cur_line;
      cur_line = 0;
      lines += 1;
    } else {
      cur_line += 1;
    }
  }
  if (cur_line > max_line) max_line = cur_line;
  if (max_line <= 0) max_line = 1;

  double fs = params->font_size > 0.0 ? params->font_size : 14.0;
  ext_text_payload_t *payload = (ext_text_payload_t *)malloc(sizeof(ext_text_payload_t));
  if (!payload) return PRISM_ERR_OUT_OF_MEMORY;
  payload->font_size = fs;
  payload->line_count = lines;

  int32_t id = prism_text_pool_alloc(&st->text_pool, payload);
  if (id <= 0) {
    free(payload);
    return id < 0 ? id : PRISM_ERR_INVALID_SHAPED_TEXT_ID;
  }
  double line_h = fs * 1.4;
  out_result->line_count = lines;
  out_result->shaped_text_id = id;
  out_result->width = (double)max_line * (fs * 0.6);
  out_result->height = (double)lines * line_h;
  out_result->first_baseline = fs;
  out_result->last_baseline = (double)(lines - 1) * line_h + fs;
  return PRISM_OK;
}

static void on_release(void *user_data, uint64_t window_handle, int32_t shaped_text_id) {
  (void)window_handle;
  ext_c11_state_t *st = (ext_c11_state_t *)user_data;
  prism_text_pool_release_layout(&st->text_pool, shaped_text_id);
}

static void on_commit(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len) {
  (void)window_handle;
  ext_c11_state_t *st = (ext_c11_state_t *)user_data;
  prism_frame_commit_view_t view;
  must(prism_decode_frame_commit(commit_bytes, (size_t)commit_len, &view, NULL) == PRISM_OK,
       "decode FrameCommit");
  st->last_frame_seq = view.frame_seq;
  must(prism_text_pool_apply_commit(&st->text_pool, &view, NULL, NULL) == PRISM_OK,
       "apply text pool commit");

  prism_locus_op_cursor_t cur;
  prism_locus_op_cursor_init(&cur, &view);
  prism_locus_op_t op;
  int32_t rc = 0;
  while ((rc = prism_locus_next_op(&cur, &op)) == 1) {
    if (op.opcode == PRISM_LOCUS_OP_DRAW_IMAGE) {
      st->draw_image_ops += 1;
    }
  }
  must(rc == 0, "locus op iteration completed cleanly");
}

static int32_t on_caret_rect(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    int32_t utf16_offset,
    int32_t *out_valid,
    prism_rect_t *out_rect) {
  (void)window_handle;
  (void)utf16_offset;
  ext_c11_state_t *st = (ext_c11_state_t *)user_data;
  const ext_text_payload_t *payload =
      (const ext_text_payload_t *)prism_text_pool_get(&st->text_pool, shaped_text_id);
  double fs = (payload != NULL && payload->font_size > 0.0) ? payload->font_size : 14.0;
  *out_valid = 1;
  out_rect->x = 0.0;
  out_rect->y = 0.0;
  out_rect->width = 2.0;
  out_rect->height = fs * 1.4;
  return PRISM_OK;
}

static void on_menu_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  (void)window_handle;
  ext_c11_state_t *st = (ext_c11_state_t *)user_data;
  st->menu_updates += 1;
  must(prism_menu_tree_apply_bytes(&st->menu_tree, update_bytes, (size_t)update_len, NULL) ==
           PRISM_OK,
       "apply MenuUpdate PRMM");
}

static void on_image_update(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len) {
  (void)window_handle;
  ext_c11_state_t *st = (ext_c11_state_t *)user_data;
  st->image_updates += 1;
  prism_image_update_view_t view;
  must(prism_decode_image_update(update_bytes, (size_t)update_len, &view, NULL) == PRISM_OK,
       "decode ImageUpdate PRMI");
  if (prism_image_update_is_full_reset(&view)) {
    st->saw_image_full_reset = 1;
    prism_image_pool_clear(&st->image_pool);
  }
  for (int32_t i = 0; i < view.remove_count; i++) {
    int32_t rem_id = prism_image_update_removed_id(&view, i);
    (void)prism_image_pool_release(&st->image_pool, rem_id);
  }
  prism_image_upsert_cursor_t cur;
  prism_image_upsert_cursor_init(&cur, &view);
  prism_image_upsert_record_view_t rec;
  int32_t rc = 0;
  while ((rc = prism_image_upsert_next(&cur, &rec)) == 1) {
    if (rec.image_id == 5001 && rec.source_kind == PRISM_IMAGE_SOURCE_RGBA8) {
      must(rec.width == 16 && rec.height == 16 && rec.payload_len >= 16 * 16 * 4,
           "RGBA8 5001 dimensions/len");
      must(prism_image_pool_upsert_rgba8_with_id(
               &st->image_pool, rec.image_id, rec.width, rec.height, rec.payload_bytes, rec.stride) ==
               PRISM_OK,
           "upsert 5001 into C11 image pool");
      st->saw_rgba_upsert = 1;
    } else if (rec.image_id == 5002 && rec.source_kind == PRISM_IMAGE_SOURCE_ENCODED_BYTES) {
      must(rec.payload_len >= 8 && rec.payload_bytes[0] == 0x89U &&
               rec.payload_bytes[1] == 0x50U && rec.payload_bytes[2] == 0x4EU &&
               rec.payload_bytes[3] == 0x47U,
           "PNG encoded bytes 5002 signature");
      static const uint8_t placeholder_px[4] = {20, 200, 230, 255};
      must(prism_image_pool_upsert_rgba8_with_id(&st->image_pool, rec.image_id, 1, 1,
                                                 placeholder_px, 4) == PRISM_OK,
           "track 5002 in C11 image pool");
      st->saw_png_bytes_upsert = 1;
    } else if (rec.image_id == 5003 && rec.source_kind == PRISM_IMAGE_SOURCE_FILE_PATH) {
      must(rec.payload_len > 0 && (rec.payload_len % 2) == 0, "UTF-16 LE path length");
      int32_t u16_len = rec.payload_len / 2;
      uint16_t *u16 = (uint16_t *)malloc((size_t)u16_len * sizeof(uint16_t));
      must(u16 != NULL, "alloc u16 path check");
      for (int32_t k = 0; k < u16_len; k++) {
        u16[k] = (uint16_t)rec.payload_bytes[k * 2] |
                 ((uint16_t)rec.payload_bytes[k * 2 + 1] << 8);
      }
      must(utf16_ends_with_ascii(u16, u16_len, "ext_file_badge.png"),
           "FilePath 5003 ends with ext_file_badge.png");
      free(u16);
      static const uint8_t placeholder_file[4] = {220, 40, 200, 255};
      must(prism_image_pool_upsert_rgba8_with_id(&st->image_pool, rec.image_id, 1, 1,
                                                 placeholder_file, 4) == PRISM_OK,
           "track 5003 in C11 image pool");
      st->saw_png_file_upsert = 1;
    }
  }
  must(rc == 0, "PRMI upsert cursor finished cleanly");
}

int main(void) {
  prism_bridge_runtime_init();
  must(prism_bridge_window_router_init() == PRISM_OK, "router init");

  /* 1. Verify initial WindowConfig passthrough from external init_external_app(). */
  prism_initial_window_config_t init_cfg;
  memset(&init_cfg, 0, sizeof(init_cfg));
  must(prism_bridge_query_initial_window_config(&init_cfg) == PRISM_OK, "query initial config");
  must(init_cfg.has_config == 1, "has_config == 1");
  must(strcmp(init_cfg.title_utf8, "Acme External Multi-Pkg App") == 0, "initial title matches");
  must(init_cfg.width == 640.0 && init_cfg.height == 400.0, "initial 640x400 matches");
  must(init_cfg.min_width == 480.0 && init_cfg.min_height == 320.0, "min size matches");
  must(init_cfg.max_width == 1920.0 && init_cfg.max_height == 1080.0, "max size matches");
  must(init_cfg.appearance == PRISM_WINDOW_APPEARANCE_DARK, "appearance == DARK");
  must(init_cfg.vsync_coalescing == 1, "vsync_coalescing == 1");
  must(init_cfg.caret_blink_ms == 40, "caret_blink_ms == 40");

  /* 2. Mount PRISM_APP_KIND_CUSTOM and render Frame 0. */
  ext_c11_state_t st;
  memset(&st, 0, sizeof(st));
  prism_text_pool_init(&st.text_pool, 1, free_text_payload, NULL);
  must(prism_image_pool_init(&st.image_pool, 1, NULL, NULL) == PRISM_OK, "image pool init");
  prism_menu_tree_init(&st.menu_tree, NULL);

  prism_window_callbacks_t cb = {&st, on_measure, on_release, on_commit};
  uint64_t wh = PRISM_INVALID_WINDOW_HANDLE;
  must(prism_bridge_window_create_app(640.0, 400.0, 1.0, &cb, &wh) == PRISM_OK, "create_app");

  prism_window_interaction_callbacks_t icb;
  memset(&icb, 0, sizeof(icb));
  icb.user_data = &st;
  icb.caret_rect = on_caret_rect;
  must(prism_bridge_window_set_interaction_callbacks(wh, &icb) == PRISM_OK, "set interaction cb");

  prism_window_shell_callbacks_t scb = {&st, on_menu_update};
  must(prism_bridge_window_set_shell_callbacks(wh, &scb) == PRISM_OK, "set shell cb");

  prism_window_image_callbacks_t img_cb = {&st, on_image_update};
  must(prism_bridge_window_set_image_callbacks(wh, &img_cb) == PRISM_OK, "set image cb");

  must(prism_bridge_window_render_frame(wh) == PRISM_OK, "render frame 0");
  must(prism_bridge_window_ack_frame(wh, st.last_frame_seq) == PRISM_OK, "ack frame 0");

  must(st.saw_marker == 1, "saw EXT_CONSUMER_MULTI_PKG_MARKER");
  must(st.saw_menu_hits_0 == 1, "saw MenuHits=0");
  must(st.saw_rgba_upsert == 1, "saw RGBA8 5001 PRMI upsert");
  must(st.saw_png_bytes_upsert == 1, "saw PNG encoded 5002 PRMI upsert");
  must(st.saw_png_file_upsert == 1, "saw PNG file 5003 PRMI upsert");
  must(st.image_pool.active_count == 3, "3 live images in C11 pool");
  must(st.draw_image_ops >= 3, "Frame 0 emitted >= 3 DRAW_IMAGE ops");
  must(st.saw_tooltip == 0, "Tooltip not open at Frame 0");
  must(prism_menu_tree_find_by_command(&st.menu_tree, 701) != NULL, "MenuBar synced cmd 701");

  /* 3. Default 500ms delayed Tooltip (idle wakeup sync + skip wait + pop at 500ms). */
  must(prism_bridge_window_has_active_timers(wh) == 0, "initial timers == 0");
  must(prism_bridge_window_advance_clock(wh, 10000) == 0, "idle wakeup clock sync to 10000ms");
  prism_host_event_t ev_hover = prism_event_pointer_move(1, 252.0, 36.0, 0);
  must(prism_bridge_window_dispatch_event(wh, &ev_hover) == PRISM_OK, "hover tooltip trigger");
  must(prism_bridge_window_ack_frame(wh, st.last_frame_seq) == PRISM_OK, "ack hover");
  must(prism_bridge_window_has_active_timers(wh) == 1, "500ms tooltip timer active");
  must(prism_bridge_window_advance_clock(wh, 10016) == 0, "no premature popup at 16ms");
  must(prism_bridge_window_advance_clock(wh, 10499) == 0, "no popup at 499ms");
  must(st.saw_tooltip == 0, "tooltip still closed before 500ms");
  must(prism_bridge_window_advance_clock(wh, 10500) == 1, "tooltip opens at exact 500ms");
  must(prism_bridge_window_render_frame(wh) == PRISM_OK, "render tooltip open frame");
  must(prism_bridge_window_ack_frame(wh, st.last_frame_seq) == PRISM_OK, "ack tooltip open");
  must(st.saw_tooltip == 1, "saw EXT_CONSUMER_TOOLTIP_500MS at 500ms");
  must(prism_bridge_window_has_active_timers(wh) == 0, "timers converged to 0");

  /* 4. Wheel-scrollable multiline TextEditorView. */
  prism_interaction_state_t ist_before;
  memset(&ist_before, 0, sizeof(ist_before));
  must(prism_bridge_window_query_interaction_state(wh, &ist_before) == PRISM_OK, "query ist before");
  must(ist_before.has_focused_editor == 1 && ist_before.ime_candidate_valid == 1,
       "focused multiline editor has valid ime_candidate_rect");
  double y_before = ist_before.ime_candidate_rect.y;

  prism_host_event_t ev_wheel = prism_event_pointer_wheel(1, 200.0, 178.0, 0.0, 48.0, 0);
  must(prism_bridge_window_dispatch_event(wh, &ev_wheel) == PRISM_OK, "dispatch wheel on editor");
  must(prism_bridge_window_ack_frame(wh, st.last_frame_seq) == PRISM_OK, "ack wheel");

  prism_interaction_state_t ist_after;
  memset(&ist_after, 0, sizeof(ist_after));
  must(prism_bridge_window_query_interaction_state(wh, &ist_after) == PRISM_OK, "query ist after");
  must(ist_after.ime_candidate_valid == 1, "ime_candidate_rect still valid after wheel");
  double scroll_delta = y_before - ist_after.ime_candidate_rect.y;
  must(scroll_delta >= 30.0 && scroll_delta <= 60.0, "multiline editor scrolled ~48px on wheel");

  /* 5. Native MenuBar command dispatch updates reactive state. */
  prism_host_event_t ev_cmd = prism_event_menu_command(701, PRISM_MENU_COMMAND_SOURCE_MENU);
  must(prism_bridge_window_dispatch_event(wh, &ev_cmd) == PRISM_OK, "dispatch menu cmd 701");
  must(prism_bridge_window_ack_frame(wh, st.last_frame_seq) == PRISM_OK, "ack menu cmd");
  must(st.saw_menu_hits_1 == 1, "saw MenuHits=1 after native MenuBar command");

  /* 6. Strict zero-leak teardown. */
  prism_session_diagnostics_t diag;
  memset(&diag, 0, sizeof(diag));
  must(prism_bridge_window_destroy(wh) == PRISM_OK, "destroy external window");
  must(prism_bridge_window_get_diagnostics(wh, &diag) == PRISM_OK, "query post-destroy diag");
  must(diag.is_strictly_clean == 1, "window diagnostics strictly clean");
  must(st.saw_image_full_reset == 1, "PRMI full reset emitted on teardown");
  must(st.text_pool.active_count == 0 && st.text_pool.violation_count == 0, "text pool clean");
  must(prism_text_pool_deinit(&st.text_pool) == 0, "text pool deinit leaked == 0");
  must(prism_image_pool_deinit(&st.image_pool) == 0, "image pool deinit leaked == 0");
  prism_menu_tree_destroy(&st.menu_tree);

  prism_bridge_rc_stats_t rc = prism_bridge_get_rc_stats();
  must(rc.moonbit_init_calls == 1, "moonbit_init_calls == 1");
  must(rc.live_bytes_count == 0 && rc.bytes_alloc_count == rc.bytes_decref_count,
       "moonbit bytes_rc balanced");
  must(prism_bridge_window_active_count() == 0, "active windows == 0");
  must(prism_bridge_runtime_is_clean() == 1, "runtime_clean == 1");

  printf(
      "EXTERNAL_APP_C11_PASS images=3 draw_image_ops=%d tooltip_500ms=1 "
      "editor_scroll_delta=%.1f menu_cmd=1 moonbit_init=1 bytes_rc=%lld/%lld "
      "image_live=0 text_live=0 runtime_clean=1\n",
      st.draw_image_ops,
      scroll_delta,
      (long long)rc.bytes_alloc_count,
      (long long)rc.bytes_decref_count);
  return 0;
}
C11_EOF

  C11_LINK_LIBS=(-lm)
  if [[ "$HOST_OS" == "Linux" ]]; then
    C11_LINK_LIBS+=(-lpthread -ldl)
  fi

  C11_BIN="$TMP_ROOT/verify_ext_c11"
  echo "==> [external-app] Compiling & running C11 ABI external consumer verifier ($CC_BIN -std=c11 -Wall -Wextra -Werror)..."
  "$CC_BIN" -std=c11 -Wall -Wextra -Werror -fwrapv -fno-strict-aliasing -ffp-contract=off \
    -I"$MOON_INCLUDE" -I"$ROOT_DIR/platforms/shared" -I"$ROOT_DIR/src/spine_native" \
    "$ROOT_DIR/platforms/shared/prism_wire.c" \
    "$ROOT_DIR/platforms/shared/prism_a11y_tree.c" \
    "$ROOT_DIR/platforms/shared/prism_menu_tree.c" \
    "$ROOT_DIR/platforms/shared/prism_text_pool.c" \
    "$ROOT_DIR/platforms/shared/prism_image_pool.c" \
    "$ROOT_DIR/platforms/shared/prism_native_slot_tree.c" \
    "$ROOT_DIR/platforms/shared/prism_spine_bridge.c" \
    "$C11_DRIVER" \
    "$WRAP_ARCHIVE" \
    "${C11_LINK_LIBS[@]}" \
    -o "$C11_BIN"

  C11_LOG="$TMP_ROOT/verify_ext_c11.log"
  "$C11_BIN" | tee "$C11_LOG"
  if ! grep -Fq "EXTERNAL_APP_C11_PASS" "$C11_LOG"; then
    echo "error: external consumer C11 verifier did not output EXTERNAL_APP_C11_PASS" >&2
    exit 1
  fi
fi

# 4. macOS end-to-end: build-macos-app.sh (.app bundle + Info.plist + onscreen smoke)
#    + real AppKit/ImageIO/CoreText pixel, 500ms Tooltip, wheel editor, NSMenu & zero-leak verifier.
if [[ "$HOST_OS" == "Darwin" ]]; then
  echo "==> [external-app] Packaging standalone macOS .app via scripts/build-macos-app.sh..."
  MACOS_BUNDLE_OUT="$TMP_ROOT/macos_bundle_out"
  BUILD_MACOS_LOG="$TMP_ROOT/build_macos_app.log"
  TMPDIR="$EXT_TMP_BASE" bash "$ROOT_DIR/scripts/build-macos-app.sh" \
    --app-dir "$APP_DIR" \
    --entry-pkg acme/ext_consumer/entry \
    --init-fn init_external_app \
    --app-name "AcmeExternalApp" \
    --bundle-id "com.acme.external.consumer" \
    --out-dir "$MACOS_BUNDLE_OUT" | tee "$BUILD_MACOS_LOG"

  if ! grep -Fq "MACOS_APP_BUNDLE_OK" "$BUILD_MACOS_LOG"; then
    echo "error: build-macos-app.sh did not report MACOS_APP_BUNDLE_OK" >&2
    exit 1
  fi

  APP_BUNDLE="$MACOS_BUNDLE_OUT/AcmeExternalApp.app"
  APP_EXEC="$APP_BUNDLE/Contents/MacOS/AcmeExternalApp"
  APP_PLIST="$APP_BUNDLE/Contents/Info.plist"
  if [[ ! -x "$APP_EXEC" || ! -s "$APP_PLIST" ]]; then
    echo "error: missing packaged .app executable or Info.plist under $APP_BUNDLE" >&2
    exit 1
  fi
  plutil -lint "$APP_PLIST" >/dev/null

  echo "==> [external-app] Running packaged .app onscreen smoke test (WindowConfig passthrough + 3 images + zero leaks)..."
  MACOS_SMOKE_LOG="$TMP_ROOT/macos_app_smoke.log"
  node -e '
    const { spawnSync } = require("child_process");
    const fs = require("fs");
    const bin = process.argv[1];
    const logPath = process.argv[2];
    const r = spawnSync(bin, ["--smoke-exit-after-frames", "3"], {
      timeout: 30000,
      encoding: "utf8",
    });
    if (r.stdout) process.stdout.write(r.stdout);
    if (r.stderr) process.stderr.write(r.stderr);
    fs.writeFileSync(logPath, (r.stdout || "") + (r.stderr || ""), "utf8");
    if (r.error || r.status !== 0) {
      console.error("error: packaged .app smoke run failed", r.error ? r.error.message : `exit=${r.status}`);
      process.exit(1);
    }
    const line = (r.stdout || "").split(/\r?\n/).find((l) => l.includes("MACOS_DEMO_SMOKE_PASS"));
    if (!line) {
      console.error("error: missing MACOS_DEMO_SMOKE_PASS from packaged .app");
      process.exit(1);
    }
    const kv = {};
    for (const tok of line.trim().split(/\s+/)) {
      const idx = tok.indexOf("=");
      if (idx > 0) kv[tok.slice(0, idx)] = tok.slice(idx + 1);
    }
    const mustIntGte = (k, min) => {
      const v = Number.parseInt(kv[k], 10);
      if (!Number.isFinite(v) || v < min) {
        console.error(`error: expected ${k} >= ${min}, got ${kv[k]}`);
        process.exit(1);
      }
    };
    const mustEq = (k, exp) => {
      if (kv[k] !== String(exp)) {
        console.error(`error: expected ${k}=${exp}, got ${kv[k]}`);
        process.exit(1);
      }
    };
    mustIntGte("frames", 3);
    mustIntGte("backing_draws", 1);
    mustIntGte("blink_ticks", 1);
    mustIntGte("image_draws", 3);
    mustEq("timed_out", 0);
    mustEq("appearance", 2); // Dark appearance propagated from MoonBit WindowConfig
    mustEq("moonbit_init", 1);
    mustEq("active_sessions", 0);
    mustEq("active_windows", 0);
    mustEq("menu_live", 0);
    mustEq("a11y_live", 0);
    mustEq("ct_live", 0);
    mustEq("ct_retain_anomalies", 0);
    mustEq("image_live", 0);
    mustEq("runtime_clean", 1);
    const rcParts = (kv["bytes_rc"] || "").split("/");
    if (rcParts.length !== 2 || !rcParts[0] || rcParts[0] !== rcParts[1]) {
      console.error(`error: unbalanced bytes_rc=${kv["bytes_rc"]}`);
      process.exit(1);
    }
  ' "$APP_EXEC" "$MACOS_SMOKE_LOG"

  MACOS_VERIFIER_SRC="$TMP_ROOT/verify_ext_macos.m"
  cat >"$MACOS_VERIFIER_SRC" <<'MACOS_EOF'
#import <Cocoa/Cocoa.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "prism_macos_a11y.h"
#include "prism_macos_host.h"
#include "prism_macos_menu.h"
#include "prism_macos_text.h"
#include "prism_spine_bridge.h"
#include "prism_wire.h"

static void must(int cond, const char *msg) {
  if (!cond) {
    fprintf(stderr, "FAIL[ext-macos]: %s\n", msg);
    exit(1);
  }
}

static void sample_pixel(const uint8_t *fb, int32_t w, int32_t h, int32_t x, int32_t y, uint8_t out[4]) {
  must(x >= 0 && x < w && y >= 0 && y < h, "sample_pixel in bounds");
  size_t idx = ((size_t)y * (size_t)w + (size_t)x) * 4U;
  memcpy(out, fb + idx, 4U);
}

int main(void) {
  double scroll_delta = 0.0;
  size_t ed_diff = 0;
  size_t leaked = 0;
  prism_session_diagnostics_t final_diag;
  prism_macos_host_stats_t final_stats;
  memset(&final_diag, 0, sizeof(final_diag));
  memset(&final_stats, 0, sizeof(final_stats));

  @autoreleasepool {
    prism_bridge_runtime_init();

    prism_initial_window_config_t init_cfg;
    memset(&init_cfg, 0, sizeof(init_cfg));
    must(prism_bridge_query_initial_window_config(&init_cfg) == PRISM_OK, "query initial config");
    must(init_cfg.has_config == 1, "has_config == 1");
    must(strcmp(init_cfg.title_utf8, "Acme External Multi-Pkg App") == 0, "title matches");

    prism_macos_host_config_t cfg = prism_macos_host_onscreen_config(PRISM_APP_KIND_CUSTOM);
    cfg.use_isolated_pasteboard = 1;
    cfg.scale_factor = 1.0;
    cfg.bg_r = 255;
    cfg.bg_g = 255;
    cfg.bg_b = 255;
    cfg.bg_a = 255;
    prism_macos_host_apply_initial_window_config(&cfg, &init_cfg);

    prism_macos_host_t *host = prism_macos_host_create(&cfg);
    must(host != NULL, "create macOS host for external consumer");

    must(prism_macos_host_set_clock_override_ms(host, 1, 0) == PRISM_OK, "clock override 0");
    must(prism_macos_host_render_frame(host) == PRISM_OK, "render frame 0");

    /* 1. Verify applied WindowConfig & Frame 0 texts + 3 MoonBit images pixel readback. */
    char title_buf[128];
    memset(title_buf, 0, sizeof(title_buf));
    must(prism_macos_host_get_title(host, title_buf, sizeof(title_buf)) == PRISM_OK, "get title");
    must(strcmp(title_buf, "Acme External Multi-Pkg App") == 0, "NSWindow title applied");

    prism_macos_host_stats_t st0 = prism_macos_host_get_stats(host);
    must(st0.active_appearance == PRISM_MACOS_APPEARANCE_DARK, "Dark Aqua applied");
    must(st0.image_draw_calls >= 3, "Frame 0 drew >= 3 MoonBit images");
    must(st0.image_decode_errors == 0, "zero ImageIO decode errors");
    must(prism_macos_host_find_drawn_text_id_ascii(host, "EXT_CONSUMER_MULTI_PKG_MARKER") > 0,
         "marker drawn");
    must(prism_macos_host_find_drawn_text_id_ascii(host, "MenuHits=0") > 0, "MenuHits=0 drawn");
    must(prism_macos_host_find_drawn_text_id_ascii(host, "EXT_CONSUMER_TOOLTIP_500MS") == 0,
         "tooltip hidden at Frame 0");

    int32_t pw = 0, ph = 0;
    prism_macos_host_get_physical_size(host, &pw, &ph);
    must(pw >= 640 && ph >= 400, "backing physical size >= 640x400");
    double scale = prism_macos_host_get_scale_factor(host);
    must(scale >= 1.0, "valid scale factor");
    size_t fb_bytes = (size_t)pw * (size_t)ph * 4U;
    uint8_t *fb0 = (uint8_t *)malloc(fb_bytes);
    uint8_t *fb1 = (uint8_t *)malloc(fb_bytes);
    must(fb0 != NULL && fb1 != NULL, "alloc framebuffers");
    must(prism_macos_host_read_pixels(host, fb0, fb_bytes) == PRISM_OK, "read Frame 0 pixels");

    uint8_t px[4];
    /* Image 1 (RGBA8 emerald green 24, 200, 96) at logical (36, 36). */
    sample_pixel(fb0, pw, ph, (int32_t)llround(36.0 * scale), (int32_t)llround(36.0 * scale), px);
    must(px[0] <= 45 && px[1] >= 180 && px[2] >= 75 && px[2] <= 120,
         "RGBA8 image slot rendered vivid emerald green");

    /* Image 2 (PNG encoded bytes) top cyan at (88, 24), bottom orange-over-white at (88, 48). */
    sample_pixel(fb0, pw, ph, (int32_t)llround(88.0 * scale), (int32_t)llround(24.0 * scale), px);
    must(px[0] <= 45 && px[1] >= 180 && px[2] >= 205,
         "PNG encoded bytes top half rendered vivid cyan");
    sample_pixel(fb0, pw, ph, (int32_t)llround(88.0 * scale), (int32_t)llround(48.0 * scale), px);
    must(px[0] >= 205 && px[1] >= 155 && px[1] <= 200 && px[2] >= 130 && px[2] <= 175,
         "PNG encoded bytes bottom half blended semi-transparent orange cleanly");

    /* Image 3 (PNG file path magenta 220, 40, 200) at logical (140, 36). */
    sample_pixel(fb0, pw, ph, (int32_t)llround(140.0 * scale), (int32_t)llround(36.0 * scale), px);
    must(px[0] >= 195 && px[1] <= 65 && px[2] >= 175,
         "PNG file path image slot rendered vivid magenta");

    /* 2. Default 500ms delayed Tooltip: 10s idle wakeup -> hover -> skip wait -> pop at 500ms. */
    must(prism_macos_host_get_stats(host).has_active_timers == 0, "initial timers == 0");
    must(prism_macos_host_set_clock_override_ms(host, 1, 10000) == PRISM_OK, "clock = 10000");
    must(prism_macos_host_send_ns_mouse_move(host, 252.0, 36.0, 0) == PRISM_OK, "hover trigger");
    must(prism_macos_host_get_stats(host).has_active_timers == 1, "tooltip 500ms timer armed");

    int32_t rendered = 0;
    must(prism_macos_host_set_clock_override_ms(host, 1, 10016) == PRISM_OK, "clock = 10016");
    must(prism_macos_host_tick_vsync(host, &rendered) == PRISM_OK, "tick 10016");
    must(prism_macos_host_find_drawn_text_id_ascii(host, "EXT_CONSUMER_TOOLTIP_500MS") == 0,
         "tooltip did NOT pop prematurely at 16ms");

    prism_macos_host_stats_t st_wait0 = prism_macos_host_get_stats(host);
    for (int64_t t = 10032; t < 10500; t += 16) {
      must(prism_macos_host_set_clock_override_ms(host, 1, t) == PRISM_OK, "wait clock");
      rendered = -1;
      must(prism_macos_host_tick_vsync(host, &rendered) == PRISM_OK, "wait tick");
      must(rendered == 0, "wait tick skipped render_frame_wire");
    }
    must(prism_macos_host_set_clock_override_ms(host, 1, 10499) == PRISM_OK, "clock = 10499");
    must(prism_macos_host_tick_vsync(host, &rendered) == PRISM_OK, "tick 10499");
    must(rendered == 0, "10499ms skipped render");
    must(prism_macos_host_get_stats(host).commit_calls == st_wait0.commit_calls,
         "zero empty commits during 500ms tooltip wait");

    must(prism_macos_host_set_clock_override_ms(host, 1, 10500) == PRISM_OK, "clock = 10500");
    must(prism_macos_host_tick_vsync(host, &rendered) == PRISM_OK, "tick 10500");
    must(rendered == 1, "10500ms rendered tooltip frame");
    must(prism_macos_host_find_drawn_text_id_ascii(host, "EXT_CONSUMER_TOOLTIP_500MS") > 0,
         "EXT_CONSUMER_TOOLTIP_500MS drawn at exact 500ms");
    must(prism_macos_host_get_stats(host).has_active_timers == 0, "timers converged to 0");

    /* Leave tooltip trigger cleanly. */
    must(prism_macos_host_set_clock_override_ms(host, 1, 10520) == PRISM_OK, "clock = 10520");
    must(prism_macos_host_send_ns_mouse_move(host, 600.0, 380.0, 0) == PRISM_OK, "leave trigger");
    must(prism_macos_host_tick_vsync(host, &rendered) == PRISM_OK, "flush leave");
    must(prism_macos_host_find_drawn_text_id_ascii(host, "EXT_CONSUMER_TOOLTIP_500MS") == 0,
         "tooltip closed on pointer leave");

    /* 3. Wheel-scrollable multiline TextEditorView. */
    prism_interaction_state_t ist_before;
    memset(&ist_before, 0, sizeof(ist_before));
    must(prism_macos_host_query_interaction_state(host, &ist_before) == PRISM_OK, "ist before");
    must(ist_before.has_focused_editor == 1 && ist_before.ime_candidate_valid == 1,
         "multiline editor focused with valid ime rect");
    double y_before = ist_before.ime_candidate_rect.y;
    must(prism_macos_host_read_pixels(host, fb0, fb_bytes) == PRISM_OK, "read pre-scroll fb");

    must(prism_macos_host_set_clock_override_ms(host, 1, 10600) == PRISM_OK, "clock = 10600");
    must(prism_macos_host_send_ns_scroll_wheel(host, 200.0, 178.0, 0.0, 48.0, 1, 0) == PRISM_OK,
         "scroll wheel on multiline editor");
    must(prism_macos_host_tick_vsync(host, &rendered) == PRISM_OK, "flush wheel frame");
    must(rendered == 1, "wheel rendered frame");

    prism_interaction_state_t ist_after;
    memset(&ist_after, 0, sizeof(ist_after));
    must(prism_macos_host_query_interaction_state(host, &ist_after) == PRISM_OK, "ist after");
    scroll_delta = y_before - ist_after.ime_candidate_rect.y;
    must(scroll_delta >= 30.0 && scroll_delta <= 64.0, "editor scrolled ~48px on wheel");

    must(prism_macos_host_read_pixels(host, fb1, fb_bytes) == PRISM_OK, "read post-scroll fb");
    int32_t ex0 = (int32_t)llround(16.0 * scale);
    int32_t ex1 = (int32_t)llround(516.0 * scale);
    int32_t ey0 = (int32_t)llround(108.0 * scale);
    int32_t ey1 = (int32_t)llround(248.0 * scale);
    if (ex1 > pw) ex1 = pw;
    if (ey1 > ph) ey1 = ph;
    for (int32_t y = ey0; y < ey1; y++) {
      for (int32_t x = ex0; x < ex1; x++) {
        size_t off = ((size_t)y * (size_t)pw + (size_t)x) * 4U;
        if (memcmp(fb0 + off, fb1 + off, 4U) != 0) ed_diff++;
      }
    }
    must(ed_diff > 400, "multiline editor backing pixels visibly updated after wheel scroll");

    /* 4. Native macOS NSMenu sync & command execution (inner pool releases ARC menu refs). */
    @autoreleasepool {
      NSMenuItem *pingItem = prism_macos_host_menu_item_for_command(host, 701);
      must(pingItem != nil, "NSMenuItem for cmd 701 exists");
      NSMenu *parentMenu = [pingItem menu];
      must(parentMenu != nil, "NSMenuItem parent menu exists");
      NSInteger itemIdx = [parentMenu indexOfItem:pingItem];
      must(itemIdx >= 0, "valid NSMenuItem index");
      [parentMenu performActionForItemAtIndex:itemIdx];
      must(prism_macos_host_tick_vsync(host, &rendered) == PRISM_OK, "flush menu command");
      must(prism_macos_host_find_drawn_text_id_ascii(host, "MenuHits=1") > 0,
           "native NSMenu action updated MenuHits=1");
      must(prism_macos_host_get_stats(host).menu_commands_dispatched >= 1,
           "menu_commands_dispatched >= 1");
    }

    leaked = prism_macos_host_destroy(host, &final_diag, &final_stats);
    free(fb0);
    free(fb1);
  }

  /* 5. Strict zero-leak teardown (verified AFTER autoreleasepool drains all ARC objects). */
  must(leaked == 0, "text pool leaked == 0");
  must(final_diag.is_strictly_clean == 1, "window diagnostics strictly clean");
  must(prism_macos_text_global_live_count() == 0, "ct_live == 0");
  must(prism_macos_text_global_retain_anomalies() == 0, "ct_retain_anomalies == 0");
  must(prism_macos_menu_live_object_count() == 0, "menu_live == 0");
  must(prism_macos_a11y_live_element_count() == 0, "a11y_live == 0");
  must(prism_macos_host_global_image_live_count() == 0, "image_live == 0");
  must(prism_macos_host_global_cg_image_live_count() == 0, "cg_image_live == 0");
  must(prism_bridge_window_active_count() == 0, "active_windows == 0");
  must(prism_bridge_runtime_is_clean() == 1, "runtime_clean == 1");
  prism_bridge_rc_stats_t rc = prism_bridge_get_rc_stats();
  must(rc.moonbit_init_calls == 1, "moonbit_init_calls == 1");
  must(rc.live_bytes_count == 0 && rc.bytes_alloc_count == rc.bytes_decref_count,
       "bytes_rc balanced");

  printf(
      "EXTERNAL_APP_MACOS_PASS images=3 pixels_ok=1 tooltip_500ms=1 "
      "editor_scroll_delta=%.1f ed_diff=%zu menu_cmd=1 moonbit_init=1 "
      "bytes_rc=%lld/%lld image_live=0 cg_image_live=0 ct_live=0 menu_live=0 "
      "a11y_live=0 runtime_clean=1\n",
      scroll_delta,
      ed_diff,
      (long long)rc.bytes_alloc_count,
      (long long)rc.bytes_decref_count);
  return 0;
}
MACOS_EOF

  MACOS_VOBJ_DIR="$TMP_ROOT/macos_verifier_objs"
  mkdir -p "$MACOS_VOBJ_DIR"
  MACOS_VFLAGS=(
    -O2 -Wall -Wextra -Werror -fwrapv -fno-strict-aliasing -ffp-contract=off
    -I"$MOON_INCLUDE"
    -I"$ROOT_DIR/platforms/shared"
    -I"$ROOT_DIR/platforms/macos"
    -I"$ROOT_DIR/src/spine_native"
  )
  MACOS_VOBJS=()
  for src in \
    "$ROOT_DIR/platforms/shared/prism_wire.c" \
    "$ROOT_DIR/platforms/shared/prism_a11y_tree.c" \
    "$ROOT_DIR/platforms/shared/prism_menu_tree.c" \
    "$ROOT_DIR/platforms/shared/prism_text_pool.c" \
    "$ROOT_DIR/platforms/shared/prism_image_pool.c" \
    "$ROOT_DIR/platforms/shared/prism_native_slot_tree.c" \
    "$ROOT_DIR/platforms/shared/prism_spine_bridge.c"; do
    obj="$MACOS_VOBJ_DIR/$(basename "${src%.c}.o")"
    clang -std=c11 "${MACOS_VFLAGS[@]}" -c "$src" -o "$obj"
    MACOS_VOBJS+=("$obj")
  done
  for src in \
    "$ROOT_DIR/platforms/macos/prism_macos_text.m" \
    "$ROOT_DIR/platforms/macos/prism_macos_a11y.m" \
    "$ROOT_DIR/platforms/macos/prism_macos_menu.m" \
    "$ROOT_DIR/platforms/macos/prism_macos_host.m" \
    "$MACOS_VERIFIER_SRC"; do
    obj="$MACOS_VOBJ_DIR/$(basename "${src%.m}.o")"
    clang -fobjc-arc "${MACOS_VFLAGS[@]}" -c "$src" -o "$obj"
    MACOS_VOBJS+=("$obj")
  done

  MACOS_VBIN="$TMP_ROOT/verify_ext_macos"
  echo "==> [external-app] Compiling & running macOS real host behavior/pixel verifier..."
  clang -fobjc-arc "${MACOS_VOBJS[@]}" "$WRAP_ARCHIVE" \
    -framework Cocoa \
    -framework CoreText \
    -framework CoreGraphics \
    -framework CoreFoundation \
    -framework ImageIO \
    -framework QuartzCore \
    -framework Metal \
    -lm \
    -o "$MACOS_VBIN"

  MACOS_VLOG="$TMP_ROOT/verify_ext_macos.log"
  "$MACOS_VBIN" | tee "$MACOS_VLOG"
  if ! grep -Fq "EXTERNAL_APP_MACOS_PASS" "$MACOS_VLOG"; then
    echo "error: macOS external consumer verifier did not report EXTERNAL_APP_MACOS_PASS" >&2
    exit 1
  fi
fi

# 5. Windows end-to-end: build-windows-app.sh (.exe + onscreen smoke)
#    + real Win32/WIC/Direct2D/DirectWrite pixel, 500ms Tooltip, wheel editor, HMENU & zero-leak verifier.
if [[ "$IS_WINDOWS" -eq 1 ]]; then
  echo "==> [external-app] Packaging standalone Windows .exe via scripts/build-windows-app.sh..."
  WIN_EXE_OUT="$TMP_ROOT/win_exe_out"
  BUILD_WIN_LOG="$TMP_ROOT/build_windows_app.log"
  TMPDIR="$EXT_TMP_BASE" bash "$ROOT_DIR/scripts/build-windows-app.sh" \
    --app-dir "$APP_DIR" \
    --entry-pkg acme/ext_consumer/entry \
    --init-fn init_external_app \
    --app-name "AcmeExternalApp" \
    --out-dir "$WIN_EXE_OUT" | tee "$BUILD_WIN_LOG"

  if ! grep -Fq "WINDOWS_APP_EXE_OK" "$BUILD_WIN_LOG"; then
    echo "error: build-windows-app.sh did not report WINDOWS_APP_EXE_OK" >&2
    exit 1
  fi

  WIN_APP_EXE="$WIN_EXE_OUT/AcmeExternalApp.exe"
  if [[ ! -s "$WIN_APP_EXE" ]]; then
    echo "error: missing packaged Windows executable: $WIN_APP_EXE" >&2
    exit 1
  fi

  echo "==> [external-app] Running packaged .exe onscreen smoke test (WindowConfig passthrough + 3 images + zero leaks)..."
  WIN_SMOKE_LOG="$TMP_ROOT/windows_app_smoke.log"
  node -e '
    const { spawnSync } = require("child_process");
    const fs = require("fs");
    const bin = process.argv[1];
    const logPath = process.argv[2];
    const r = spawnSync(bin, ["--smoke-exit-after-frames", "3"], {
      timeout: 30000,
      encoding: "utf8",
    });
    if (r.stdout) process.stdout.write(r.stdout);
    if (r.stderr) process.stderr.write(r.stderr);
    fs.writeFileSync(logPath, (r.stdout || "") + (r.stderr || ""), "utf8");
    if (r.error || r.status !== 0) {
      console.error("error: packaged .exe smoke run failed", r.error ? r.error.message : `exit=${r.status}`);
      process.exit(1);
    }
    const line = (r.stdout || "").split(/\r?\n/).find((l) => l.includes("WINDOWS_DEMO_SMOKE_PASS"));
    if (!line) {
      console.error("error: missing WINDOWS_DEMO_SMOKE_PASS from packaged .exe");
      process.exit(1);
    }
    const kv = {};
    for (const tok of line.trim().split(/\s+/)) {
      const idx = tok.indexOf("=");
      if (idx > 0) kv[tok.slice(0, idx)] = tok.slice(idx + 1);
    }
    const mustIntGte = (k, min) => {
      const v = Number.parseInt(kv[k], 10);
      if (!Number.isFinite(v) || v < min) {
        console.error(`error: expected ${k} >= ${min}, got ${kv[k]}`);
        process.exit(1);
      }
    };
    const mustEq = (k, exp) => {
      if (kv[k] !== String(exp)) {
        console.error(`error: expected ${k}=${exp}, got ${kv[k]}`);
        process.exit(1);
      }
    };
    mustIntGte("frames", 3);
    mustIntGte("backing_draws", 1);
    mustIntGte("blink_ticks", 1);
    mustIntGte("image_draws", 3);
    mustEq("timed_out", 0);
    mustEq("appearance", 2); // Dark appearance propagated from MoonBit WindowConfig
    mustEq("moonbit_init", 1);
    mustEq("active_sessions", 0);
    mustEq("active_windows", 0);
    mustEq("hmenu_live", 0);
    mustEq("haccel_live", 0);
    mustEq("drop_target_live", 0);
    mustEq("uia_live", 0);
    mustEq("dw_live", 0);
    mustEq("image_live", 0);
    mustEq("solid_brush_live", 0);
    mustEq("swapchain_live", 0);
    mustEq("runtime_clean", 1);
    const rcParts = (kv["bytes_rc"] || "").split("/");
    if (rcParts.length !== 2 || !rcParts[0] || rcParts[0] !== rcParts[1]) {
      console.error(`error: unbalanced bytes_rc=${kv["bytes_rc"]}`);
      process.exit(1);
    }
  ' "$(to_win_path "$WIN_APP_EXE")" "$(to_win_path "$WIN_SMOKE_LOG")"

  # Detect CRT linkage (/MD vs /MT) embedded in external consumer archive.
  WIN_DIRECTIVES="$TMP_ROOT/wrap_directives.txt"
  MSYS_NO_PATHCONV=1 dumpbin.exe -nologo -directives "$WIN_WRAP_ARCHIVE" >"$WIN_DIRECTIVES"
  CRT_FLAG="-MT"
  if grep -qiE 'DEFAULTLIB:"?MSVCRTD?' "$WIN_DIRECTIVES"; then
    CRT_FLAG="-MD"
  fi

  WIN_VERIFIER_SRC="$TMP_ROOT/verify_ext_windows.cpp"
  cat >"$WIN_VERIFIER_SRC" <<'WIN_EOF'
#include "prism_spine_bridge.h"
#include "prism_windows_a11y.h"
#include "prism_windows_dnd.h"
#include "prism_windows_host.h"
#include "prism_windows_menu.h"
#include "prism_windows_text.h"
#include "prism_wire.h"

#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

static void must(bool cond, const char *msg) {
  if (!cond) {
    std::fprintf(stderr, "FAIL[ext-windows]: %s\n", msg);
    std::exit(1);
  }
}

static void sample_pixel(
    const uint8_t *fb,
    int32_t w,
    int32_t h,
    int32_t x,
    int32_t y,
    uint8_t out[4]) {
  must(x >= 0 && x < w && y >= 0 && y < h, "sample_pixel in bounds");
  size_t idx = (static_cast<size_t>(y) * static_cast<size_t>(w) + static_cast<size_t>(x)) * 4U;
  std::memcpy(out, fb + idx, 4U);
}

int main() {
  prism_bridge_runtime_init();

  prism_initial_window_config_t init_cfg = {};
  must(prism_bridge_query_initial_window_config(&init_cfg) == PRISM_OK, "query initial config");
  must(init_cfg.has_config == 1, "has_config == 1");
  must(std::strcmp(init_cfg.title_utf8, "Acme External Multi-Pkg App") == 0, "title matches");

  prism_windows_host_config_t cfg = prism_windows_host_onscreen_config(PRISM_APP_KIND_CUSTOM);
  cfg.scale_factor = 1.0;
  cfg.bg_r = 255;
  cfg.bg_g = 255;
  cfg.bg_b = 255;
  cfg.bg_a = 255;
  prism_windows_host_apply_initial_window_config(&cfg, &init_cfg);

  prism_windows_host_t *host = prism_windows_host_create(&cfg);
  must(host != nullptr, "create Windows host for external consumer");

  must(prism_windows_host_set_clock_override_ms(host, 1, 0) == PRISM_OK, "clock = 0");
  must(prism_windows_host_render_frame(host) == PRISM_OK, "render frame 0");

  /* 1. Verify applied WindowConfig & Frame 0 texts + 3 MoonBit images pixel readback. */
  char title_buf[128] = {};
  must(prism_windows_host_get_title(host, title_buf, sizeof(title_buf)) == PRISM_OK, "get title");
  must(std::strcmp(title_buf, "Acme External Multi-Pkg App") == 0, "HWND title applied");

  prism_windows_host_stats_t st0 = prism_windows_host_get_stats(host);
  must(st0.active_appearance == PRISM_WINDOWS_APPEARANCE_DARK, "dark appearance applied");
  must(st0.image_draw_calls >= 3, "Frame 0 drew >= 3 MoonBit images");
  must(st0.image_decode_errors == 0, "zero WIC decode errors");
  must(prism_windows_host_find_drawn_text_id_ascii(host, "EXT_CONSUMER_MULTI_PKG_MARKER") > 0,
       "marker drawn");
  must(prism_windows_host_find_drawn_text_id_ascii(host, "MenuHits=0") > 0, "MenuHits=0 drawn");
  must(prism_windows_host_find_drawn_text_id_ascii(host, "EXT_CONSUMER_TOOLTIP_500MS") == 0,
       "tooltip hidden at Frame 0");

  int32_t pw = 0, ph = 0;
  prism_windows_host_get_physical_size(host, &pw, &ph);
  must(pw >= 640 && ph >= 400, "backing physical size >= 640x400");
  double scale = prism_windows_host_get_scale_factor(host);
  must(scale >= 1.0, "valid scale factor");
  const size_t fb_bytes = static_cast<size_t>(pw) * static_cast<size_t>(ph) * 4U;
  std::vector<uint8_t> fb0(fb_bytes, 0);
  std::vector<uint8_t> fb1(fb_bytes, 0);
  must(prism_windows_host_read_pixels(host, fb0.data(), fb0.size()) == PRISM_OK,
       "read Frame 0 pixels");

  uint8_t px[4] = {};
  sample_pixel(
      fb0.data(), pw, ph, static_cast<int32_t>(std::llround(36.0 * scale)),
      static_cast<int32_t>(std::llround(36.0 * scale)), px);
  must(px[0] <= 45 && px[1] >= 180 && px[2] >= 75 && px[2] <= 120,
       "RGBA8 image slot rendered vivid emerald green");

  sample_pixel(
      fb0.data(), pw, ph, static_cast<int32_t>(std::llround(88.0 * scale)),
      static_cast<int32_t>(std::llround(24.0 * scale)), px);
  must(px[0] <= 45 && px[1] >= 180 && px[2] >= 205,
       "PNG encoded bytes top half rendered vivid cyan");

  sample_pixel(
      fb0.data(), pw, ph, static_cast<int32_t>(std::llround(88.0 * scale)),
      static_cast<int32_t>(std::llround(48.0 * scale)), px);
  must(px[0] >= 205 && px[1] >= 155 && px[1] <= 200 && px[2] >= 130 && px[2] <= 175,
       "PNG encoded bytes bottom half blended semi-transparent orange cleanly");

  sample_pixel(
      fb0.data(), pw, ph, static_cast<int32_t>(std::llround(140.0 * scale)),
      static_cast<int32_t>(std::llround(36.0 * scale)), px);
  must(px[0] >= 195 && px[1] <= 65 && px[2] >= 175,
       "PNG file path image slot rendered vivid magenta");

  /* 2. Default 500ms delayed Tooltip: 10s idle wakeup -> hover -> skip wait -> pop at 500ms. */
  must(prism_windows_host_get_stats(host).has_active_timers == 0, "initial timers == 0");
  must(prism_windows_host_set_clock_override_ms(host, 1, 10000) == PRISM_OK, "clock = 10000");
  must(prism_windows_host_send_win32_mouse_move(host, 252.0, 36.0, 0) == PRISM_OK, "hover trigger");
  must(prism_windows_host_get_stats(host).has_active_timers == 1, "tooltip 500ms timer armed");

  int32_t rendered = 0;
  must(prism_windows_host_set_clock_override_ms(host, 1, 10016) == PRISM_OK, "clock = 10016");
  must(prism_windows_host_tick_vsync(host, &rendered) == PRISM_OK, "tick 10016");
  must(prism_windows_host_find_drawn_text_id_ascii(host, "EXT_CONSUMER_TOOLTIP_500MS") == 0,
       "tooltip did NOT pop prematurely at 16ms");

  prism_windows_host_stats_t st_wait0 = prism_windows_host_get_stats(host);
  for (int64_t t = 10032; t < 10500; t += 16) {
    must(prism_windows_host_set_clock_override_ms(host, 1, t) == PRISM_OK, "wait clock");
    rendered = -1;
    must(prism_windows_host_tick_vsync(host, &rendered) == PRISM_OK, "wait tick");
    must(rendered == 0, "wait tick skipped render_frame_wire");
  }
  must(prism_windows_host_set_clock_override_ms(host, 1, 10499) == PRISM_OK, "clock = 10499");
  must(prism_windows_host_tick_vsync(host, &rendered) == PRISM_OK, "tick 10499");
  must(rendered == 0, "10499ms skipped render");
  must(prism_windows_host_get_stats(host).commit_calls == st_wait0.commit_calls,
       "zero empty commits during 500ms tooltip wait");

  must(prism_windows_host_set_clock_override_ms(host, 1, 10500) == PRISM_OK, "clock = 10500");
  must(prism_windows_host_tick_vsync(host, &rendered) == PRISM_OK, "tick 10500");
  must(rendered == 1, "10500ms rendered tooltip frame");
  must(prism_windows_host_find_drawn_text_id_ascii(host, "EXT_CONSUMER_TOOLTIP_500MS") > 0,
       "EXT_CONSUMER_TOOLTIP_500MS drawn at exact 500ms");
  must(prism_windows_host_get_stats(host).has_active_timers == 0, "timers converged to 0");

  must(prism_windows_host_set_clock_override_ms(host, 1, 10520) == PRISM_OK, "clock = 10520");
  must(prism_windows_host_send_win32_mouse_move(host, 600.0, 380.0, 0) == PRISM_OK, "leave trigger");
  must(prism_windows_host_tick_vsync(host, &rendered) == PRISM_OK, "flush leave");
  must(prism_windows_host_find_drawn_text_id_ascii(host, "EXT_CONSUMER_TOOLTIP_500MS") == 0,
       "tooltip closed on pointer leave");

  /* 3. Wheel-scrollable multiline TextEditorView. */
  prism_interaction_state_t ist_before = {};
  must(prism_windows_host_query_interaction_state(host, &ist_before) == PRISM_OK, "ist before");
  must(ist_before.has_focused_editor == 1 && ist_before.ime_candidate_valid == 1,
       "multiline editor focused with valid ime rect");
  double y_before = ist_before.ime_candidate_rect.y;
  must(prism_windows_host_read_pixels(host, fb0.data(), fb0.size()) == PRISM_OK,
       "read pre-scroll fb");

  must(prism_windows_host_set_clock_override_ms(host, 1, 10600) == PRISM_OK, "clock = 10600");
  must(prism_windows_host_send_win32_mouse_wheel(host, 200.0, 178.0, 0.0, 48.0, 0) == PRISM_OK,
       "win32 wheel on multiline editor");
  must(prism_windows_host_tick_vsync(host, &rendered) == PRISM_OK, "flush wheel frame");
  must(rendered == 1, "wheel rendered frame");

  prism_interaction_state_t ist_after = {};
  must(prism_windows_host_query_interaction_state(host, &ist_after) == PRISM_OK, "ist after");
  double scroll_delta = y_before - ist_after.ime_candidate_rect.y;
  must(scroll_delta >= 30.0 && scroll_delta <= 64.0, "editor scrolled ~48px on wheel");

  must(prism_windows_host_read_pixels(host, fb1.data(), fb1.size()) == PRISM_OK,
       "read post-scroll fb");
  size_t ed_diff = 0;
  int32_t ex0 = static_cast<int32_t>(std::llround(16.0 * scale));
  int32_t ex1 = static_cast<int32_t>(std::llround(516.0 * scale));
  int32_t ey0 = static_cast<int32_t>(std::llround(108.0 * scale));
  int32_t ey1 = static_cast<int32_t>(std::llround(248.0 * scale));
  if (ex1 > pw) ex1 = pw;
  if (ey1 > ph) ey1 = ph;
  for (int32_t y = ey0; y < ey1; y++) {
    for (int32_t x = ex0; x < ex1; x++) {
      size_t off = (static_cast<size_t>(y) * static_cast<size_t>(pw) + static_cast<size_t>(x)) * 4U;
      if (std::memcmp(fb0.data() + off, fb1.data() + off, 4U) != 0) ed_diff++;
    }
  }
  must(ed_diff > 400, "multiline editor backing pixels visibly updated after wheel scroll");

  /* 4. Native Win32 HMENU sync & WM_COMMAND execution. */
  HMENU parent_hmenu = nullptr;
  UINT item_pos = 0;
  must(prism_windows_host_find_hmenu_item_by_command(host, 701, &parent_hmenu, &item_pos) == 1 &&
           parent_hmenu != nullptr,
       "Win32 HMENU item for cmd 701 exists");
  must(prism_windows_host_send_win32_menu_command(host, 701, 0) == PRISM_OK,
       "send Win32 WM_COMMAND 701");
  must(prism_windows_host_tick_vsync(host, &rendered) == PRISM_OK, "flush menu command");
  must(prism_windows_host_find_drawn_text_id_ascii(host, "MenuHits=1") > 0,
       "Win32 WM_COMMAND updated MenuHits=1");
  must(prism_windows_host_get_stats(host).menu_commands_dispatched >= 1,
       "menu_commands_dispatched >= 1");

  /* 5. Strict zero-leak teardown. */
  prism_session_diagnostics_t final_diag = {};
  prism_windows_host_stats_t final_stats = {};
  size_t leaked = prism_windows_host_destroy(host, &final_diag, &final_stats);

  MSG drain_msg;
  while (PeekMessageW(&drain_msg, nullptr, 0, 0, PM_REMOVE)) {
    (void)TranslateMessage(&drain_msg);
    (void)DispatchMessageW(&drain_msg);
  }

  must(leaked == 0, "text pool leaked == 0");
  must(final_diag.is_strictly_clean == 1, "window diagnostics strictly clean");
  must(prism_windows_text_global_live_count() == 0, "dw_live == 0");
  must(prism_windows_menu_live_hmenu_count() == 0, "hmenu_live == 0");
  must(prism_windows_menu_live_haccel_count() == 0, "haccel_live == 0");
  must(prism_windows_dnd_live_drop_target_count() == 0, "drop_target_live == 0");
  must(prism_windows_a11y_live_provider_count() == 0, "uia_live == 0");
  must(prism_windows_host_global_image_live_count() == 0, "image_live == 0");
  must(prism_windows_host_global_d2d_bitmap_live_count() == 0, "d2d_bitmap_live == 0");
  must(prism_windows_host_global_solid_brush_live_count() == 0, "solid_brush_live == 0");
  must(prism_windows_host_global_swapchain_live_count() == 0, "swapchain_live == 0");
  must(prism_bridge_window_active_count() == 0, "active_windows == 0");
  must(prism_bridge_runtime_is_clean() == 1, "runtime_clean == 1");
  prism_bridge_rc_stats_t rc = prism_bridge_get_rc_stats();
  must(rc.moonbit_init_calls == 1, "moonbit_init_calls == 1");
  must(rc.live_bytes_count == 0 && rc.bytes_alloc_count == rc.bytes_decref_count,
       "bytes_rc balanced");

  std::printf(
      "EXTERNAL_APP_WINDOWS_PASS images=3 pixels_ok=1 tooltip_500ms=1 "
      "editor_scroll_delta=%.1f ed_diff=%zu menu_cmd=1 moonbit_init=1 "
      "bytes_rc=%lld/%lld image_live=0 d2d_bitmap_live=0 solid_brush_live=0 "
      "swapchain_live=0 dw_live=0 hmenu_live=0 haccel_live=0 uia_live=0 "
      "runtime_clean=1\n",
      scroll_delta,
      ed_diff,
      static_cast<long long>(rc.bytes_alloc_count),
      static_cast<long long>(rc.bytes_decref_count));
  return 0;
}
WIN_EOF

  WIN_VOBJ_DIR="$TMP_ROOT/win_verifier_objs"
  mkdir -p "$WIN_VOBJ_DIR"
  WIN_ROOT="$(to_win_path "$ROOT_DIR")"
  WIN_MOON_INCLUDE="$(to_win_path "$MOON_INCLUDE")"
  WIN_VOBJS=()

  echo "==> [external-app] Compiling & running Windows real host behavior/pixel verifier (-std:c++17 $CRT_FLAG -W4 -WX)..."
  for src in \
    "$ROOT_DIR/platforms/shared/prism_wire.c" \
    "$ROOT_DIR/platforms/shared/prism_a11y_tree.c" \
    "$ROOT_DIR/platforms/shared/prism_menu_tree.c" \
    "$ROOT_DIR/platforms/shared/prism_text_pool.c" \
    "$ROOT_DIR/platforms/shared/prism_image_pool.c" \
    "$ROOT_DIR/platforms/shared/prism_native_slot_tree.c" \
    "$ROOT_DIR/platforms/shared/prism_spine_bridge.c"; do
    obj="$WIN_VOBJ_DIR/$(basename "${src%.c}.obj")"
    win_obj="$(to_win_path "$obj")"
    MSYS_NO_PATHCONV=1 cl.exe -nologo -std:c11 "$CRT_FLAG" -W4 -WX \
      -fp:precise \
      -external:anglebrackets -external:I"$WIN_MOON_INCLUDE" -external:W0 \
      -I"$WIN_ROOT/platforms/shared" \
      -I"$WIN_ROOT/src/spine_native" \
      -c "$(to_win_path "$src")" "-Fo$win_obj"
    WIN_VOBJS+=("$win_obj")
  done
  for src in \
    "$ROOT_DIR/platforms/windows/prism_windows_text.cpp" \
    "$ROOT_DIR/platforms/windows/prism_windows_a11y.cpp" \
    "$ROOT_DIR/platforms/windows/prism_windows_menu.cpp" \
    "$ROOT_DIR/platforms/windows/prism_windows_dnd.cpp" \
    "$ROOT_DIR/platforms/windows/prism_windows_host.cpp" \
    "$WIN_VERIFIER_SRC"; do
    obj="$WIN_VOBJ_DIR/$(basename "${src%.cpp}.obj")"
    win_obj="$(to_win_path "$obj")"
    MSYS_NO_PATHCONV=1 cl.exe -nologo -std:c++17 -EHsc "$CRT_FLAG" -W4 -WX \
      -DUNICODE -D_UNICODE -fp:precise \
      -external:anglebrackets -external:I"$WIN_MOON_INCLUDE" -external:W0 \
      -I"$WIN_ROOT/platforms/shared" \
      -I"$WIN_ROOT/platforms/windows" \
      -I"$WIN_ROOT/src/spine_native" \
      -c "$(to_win_path "$src")" "-Fo$win_obj"
    WIN_VOBJS+=("$win_obj")
  done

  WIN_SYS_LIBS=(
    user32.lib gdi32.lib dwmapi.lib imm32.lib ole32.lib oleaut32.lib shell32.lib uiautomationcore.lib d2d1.lib dwrite.lib d3d11.lib dxgi.lib dxguid.lib windowscodecs.lib psapi.lib
    advapi32.lib secur32.lib crypt32.lib bcrypt.lib pathcch.lib ntdll.lib ws2_32.lib dbghelp.lib
  )
  WIN_VEXE_POSIX="$TMP_ROOT/verify_ext_windows.exe"
  WIN_VEXE="$(to_win_path "$WIN_VEXE_POSIX")"
  MSYS_NO_PATHCONV=1 cl.exe -nologo "$CRT_FLAG" "${WIN_VOBJS[@]}" "$WIN_WRAP_ARCHIVE" \
    "-Fe$WIN_VEXE" -link "${WIN_SYS_LIBS[@]}"

  WIN_VLOG="$TMP_ROOT/verify_ext_windows.log"
  "$WIN_VEXE_POSIX" | tee "$WIN_VLOG"
  if ! grep -Fq "EXTERNAL_APP_WINDOWS_PASS" "$WIN_VLOG"; then
    echo "error: Windows external consumer verifier did not report EXTERNAL_APP_WINDOWS_PASS" >&2
    exit 1
  fi
fi

echo "EXTERNAL_APP_INTEGRATION_PASS os=$HOST_OS $WRAP_AUDIT"
