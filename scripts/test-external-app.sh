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
  BASE_AUDIT_MODE="dumpbin"
  BASE_SYM_FILE_ARG="$(to_win_path "$WRAP_DUMPBIN")"
else
  WRAP_NM="$TMP_ROOT/wrap_nm.txt"
  nm -g "$WRAP_ARCHIVE" >"$WRAP_NM"
  WRAP_AUDIT="$(node "$AUDIT_SCRIPT_ARG" --mode nm --spine-mbt "$SPINE_MBT_ARG" --symbols-file "$WRAP_NM")"
  assert_archive_audit_output "$WRAP_AUDIT" "external consumer archive audit (nm)"
  echo "==> [external-app] External consumer archive audit OK: $WRAP_AUDIT"
  BASE_AUDIT_MODE="nm"
  BASE_SYM_FILE_ARG="$WRAP_NM"
fi

if [[ "$WRAP_AUDIT" =~ exported=([1-9][0-9]*)/([1-9][0-9]*) ]]; then
  BASE_EXPORT_COUNT="${BASH_REMATCH[1]}"
else
  echo "error: failed to parse base export count from '$WRAP_AUDIT'" >&2
  exit 1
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
  DEFAULT_PRINCIPAL="$(plutil -extract NSPrincipalClass raw "$APP_PLIST")"
  if [[ "$DEFAULT_PRINCIPAL" != "NSApplication" ]]; then
    echo "error: expected default Info.plist NSPrincipalClass='NSApplication', got '$DEFAULT_PRINCIPAL'" >&2
    exit 1
  fi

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
    "$ROOT_DIR/platforms/macos/prism_macos_video.m" \
    "$ROOT_DIR/platforms/macos/prism_macos_host.m" \
    "$ROOT_DIR/platforms/macos/prism_macos_app.m" \
    "$MACOS_VERIFIER_SRC"; do
    obj="$MACOS_VOBJ_DIR/$(basename "${src%.m}.o")"
    clang -fobjc-arc "${MACOS_VFLAGS[@]}" -c "$src" -o "$obj"
    MACOS_VOBJS+=("$obj")
  done

  MACOS_VBIN="$TMP_ROOT/verify_ext_macos"
  echo "==> [external-app] Compiling & running macOS real host behavior/pixel verifier..."
  clang -fobjc-arc "${MACOS_VOBJS[@]}" "$WRAP_ARCHIVE" \
    -framework Cocoa \
    -framework Carbon \
    -framework CoreText \
    -framework CoreGraphics \
    -framework CoreFoundation \
    -framework CoreVideo \
    -framework AVFoundation \
    -framework IOSurface \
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

# 6. `--extra-export-pkg` positive & negative contrast suite (all 6 categories):
#    (1) Windows drive-letter colon parsing (`indexOf(':')` & bash `${spec%%:*}`/`${spec#*:}`)
#    (2) 0-export package rejected (while test files `*_test.mbt`/`*_wbtest.mbt` are skipped)
#    (3) Duplicate symbol names rejected (`prism_*` collision, intra-pkg, cross-pkg, dup pkg)
#    (4) Non-`pub` export declaration rejected
#    (5) Unknown ABI type & invalid/conflicting `#borrow`/`#owned` rejected
#    (6) Audit missing symbol rejected (base archive missing extra exports)
echo "==> [external-app] Running --extra-export-pkg positive/negative contrast suite (6 categories)..."

WIN_SPEC_SPLIT_TEST="acme/demo/ext:C:/work/ext_consumer/src/ext"
if [[ "${WIN_SPEC_SPLIT_TEST%%:*}" != "acme/demo/ext" || "${WIN_SPEC_SPLIT_TEST#*:}" != "C:/work/ext_consumer/src/ext" ]]; then
  echo "error: bash first-colon split failed on Windows drive-letter spec" >&2
  exit 1
fi

EXTRA_BRIDGE_DIR="$APP_DIR/src/ext_bridge"
EXTRA_PLUGIN_DIR="$TMP_ROOT/ext_plugin"
EXTRA_PLUGIN_PKG_DIR="$EXTRA_PLUGIN_DIR/src/native_ext"
mkdir -p "$EXTRA_BRIDGE_DIR" "$EXTRA_PLUGIN_PKG_DIR"

EXTRA_BRIDGE_DIR_ARG="$EXTRA_BRIDGE_DIR"
EXTRA_PLUGIN_DIR_ARG="$EXTRA_PLUGIN_DIR"
EXTRA_PLUGIN_PKG_DIR_ARG="$EXTRA_PLUGIN_PKG_DIR"
TMP_ROOT_ARG="$TMP_ROOT"
if [[ "$IS_WINDOWS" -eq 1 ]]; then
  EXTRA_BRIDGE_DIR_ARG="$(to_win_path "$EXTRA_BRIDGE_DIR")"
  EXTRA_PLUGIN_DIR_ARG="$(to_win_path "$EXTRA_PLUGIN_DIR")"
  EXTRA_PLUGIN_PKG_DIR_ARG="$(to_win_path "$EXTRA_PLUGIN_PKG_DIR")"
  TMP_ROOT_ARG="$(to_win_path "$TMP_ROOT")"
fi

# Scaffold valid multi-file `--extra-export-pkg` packages:
# - acme/ext_consumer/ext_bridge: helper .mbt (0 exports) + ping.mbt (`ext_app_ping`)
#   + bytes.mbt (`ext_app_push_bytes` with `#borrow(payload)`) + bridge_test.mbt (ignored)
# - acme/ext_plugin/native_ext (in separate `--extra-member` module acme/ext_plugin@0.2.0):
#   helper .mbt (0 exports) + exports.mbt (`ext_plugin_mix`)
MSYS_NO_PATHCONV=1 node --input-type=module - \
  "$GEN_SCRIPT_ARG" \
  "$AUDIT_SCRIPT_ARG" \
  "$GEN_PRISM_ARG" \
  "$GEN_APP_ARG" \
  "$SPINE_MBT_ARG" \
  "$BASE_AUDIT_MODE" \
  "$BASE_SYM_FILE_ARG" \
  "$EXTRA_BRIDGE_DIR_ARG" \
  "$EXTRA_PLUGIN_DIR_ARG" \
  "$EXTRA_PLUGIN_PKG_DIR_ARG" \
  "$TMP_ROOT_ARG" <<'NODE_EOF'
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";

const [
  genScriptPath,
  auditScriptPath,
  prismRoot,
  appDir,
  spineMbt,
  baseAuditMode,
  baseSymFile,
  extraBridgeDir,
  extraPluginDir,
  extraPluginPkgDir,
  tmpRoot,
] = process.argv.slice(2);

const {
  generateExternalWrapper,
  parseExtraExportPkgSpec,
  parseSpineNativeExports,
} = await import(pathToFileURL(genScriptPath).href);

// Scaffold valid multi-file package inside --app-dir (`acme/ext_consumer/ext_bridge`).
fs.writeFileSync(
  path.join(extraBridgeDir, "moon.pkg"),
  `import {
}

options(
  "supported_targets": "native",
)

pkgtype(
  kind: "foreign_library",
)
`,
  "utf8"
);
fs.writeFileSync(
  path.join(extraBridgeDir, "helpers.mbt"),
  `///|
/// Non-exporting helper file inside multi-file --extra-export-pkg package.
fn ping_formula(x : Int32) -> Int32 {
  x * 3 + 7
}

///|
fn bytes_checksum(payload : Bytes, seed : Int32) -> Int32 {
  let mut acc = seed
  for i = 0; i < payload.length(); i = i + 1 {
    acc = acc + payload[i].to_int()
  }
  acc
}
`,
  "utf8"
);
fs.writeFileSync(
  path.join(extraBridgeDir, "ping.mbt"),
  `///|
#export_name("ext_app_ping")
pub fn ext_ping(x : Int32) -> Int32 {
  ping_formula(x)
}
`,
  "utf8"
);
fs.writeFileSync(
  path.join(extraBridgeDir, "bytes.mbt"),
  `///|
#export_name("ext_app_push_bytes")
#borrow(payload)
pub fn ext_push_bytes(payload : Bytes, seed : Int32) -> Int32 {
  bytes_checksum(payload, seed)
}
`,
  "utf8"
);
fs.writeFileSync(
  path.join(extraBridgeDir, "bridge_test.mbt"),
  `///|
test "ext_bridge helpers" {
  assert_eq(ping_formula(21), 70)
}
`,
  "utf8"
);

// Scaffold separate --extra-member module (`acme/ext_plugin@0.2.0`) with package `acme/ext_plugin/native_ext`.
fs.writeFileSync(
  path.join(extraPluginDir, "moon.mod"),
  `name = "acme/ext_plugin"
version = "0.2.0"
source = "src"
`,
  "utf8"
);
fs.writeFileSync(
  path.join(extraPluginPkgDir, "moon.pkg"),
  `import {
}

options(
  "supported_targets": "native",
)

pkgtype(
  kind: "foreign_library",
)
`,
  "utf8"
);
fs.writeFileSync(
  path.join(extraPluginPkgDir, "helper.mbt"),
  `///|
/// Non-exporting helper file inside --extra-member export package.
fn mix_impl(a : Int64, b : Double) -> Int32 {
  (a.to_double() * b).to_int()
}
`,
  "utf8"
);
fs.writeFileSync(
  path.join(extraPluginPkgDir, "exports.mbt"),
  `///|
/// Cross-module custom export exercising automatic wrapper/moon.mod dependency injection.
#export_name("ext_plugin_mix")
pub fn plugin_mix(a : Int64, b : Double) -> Int32 {
  mix_impl(a, b)
}
`,
  "utf8"
);

// Category 1: Windows drive-letter colon parsing (`indexOf(':')`).
{
  const p1 = parseExtraExportPkgSpec("acme/demo/ext:C:/work/ext_consumer/src/ext");
  assert.equal(p1.pkgImportPath, "acme/demo/ext");
  assert.equal(p1.pkgDir, "C:/work/ext_consumer/src/ext");

  const p2 = parseExtraExportPkgSpec("acme/demo/ext:D:\\build\\a:b\\ext");
  assert.equal(p2.pkgImportPath, "acme/demo/ext");
  assert.equal(p2.pkgDir, "D:\\build\\a:b\\ext");

  for (const bad of [
    "acme/demo/ext",
    ":C:/work/ext",
    "acme/demo/ext:",
    "../bad/pkg:C:/work/ext",
    "fluxionlab/prism/spine_native:C:/work/ext",
  ]) {
    assert.throws(
      () => parseExtraExportPkgSpec(bad),
      `expected parseExtraExportPkgSpec to reject '${bad}'`
    );
  }
}

const negRoot = path.join(tmpRoot, "neg_cases");
fs.mkdirSync(negRoot, { recursive: true });

function makeNegPkg(dirName, files) {
  const pkgDir = path.join(negRoot, dirName);
  fs.mkdirSync(pkgDir, { recursive: true });
  fs.writeFileSync(path.join(pkgDir, "moon.pkg"), "import {\n}\n", "utf8");
  for (const [name, content] of Object.entries(files)) {
    fs.writeFileSync(path.join(pkgDir, name), content, "utf8");
  }
  return pkgDir;
}

function assertBothFail(label, extraSpecs, expectedRe) {
  const outDir = path.join(negRoot, `out_${label.replace(/[^A-Za-z0-9_]/g, "_")}`);
  const genArgs = [
    genScriptPath,
    "--prism-root",
    prismRoot,
    "--app-dir",
    appDir,
    "--entry-pkg",
    "acme/ext_consumer/entry",
    "--init-fn",
    "init_external_app",
    "--out-dir",
    outDir,
  ];
  const auditArgs = [
    auditScriptPath,
    "--mode",
    baseAuditMode,
    "--spine-mbt",
    spineMbt,
    "--symbols-file",
    baseSymFile,
  ];
  for (const spec of extraSpecs) {
    genArgs.push("--extra-export-pkg", spec);
    auditArgs.push("--extra-export-pkg", spec);
  }

  const genRes = spawnSync(process.execPath, genArgs, { encoding: "utf8" });
  assert.notEqual(
    genRes.status,
    0,
    `${label}: gen-external-wrapper.mjs unexpectedly succeeded: ${genRes.stdout}`
  );
  assert.match(
    genRes.stderr || "",
    expectedRe,
    `${label}: gen-external-wrapper.mjs stderr did not match ${expectedRe}: ${genRes.stderr}`
  );

  const auditRes = spawnSync(process.execPath, auditArgs, { encoding: "utf8" });
  assert.notEqual(
    auditRes.status,
    0,
    `${label}: audit-native-symbols.mjs unexpectedly succeeded: ${auditRes.stdout}`
  );
  assert.match(
    auditRes.stderr || "",
    expectedRe,
    `${label}: audit-native-symbols.mjs stderr did not match ${expectedRe}: ${auditRes.stderr}`
  );
}

// Category 2: 0-export package rejected (even if *_test.mbt / *_wbtest.mbt contain #export_name).
{
  const emptyPkg = makeNegPkg("empty_pkg", {
    "helper.mbt": "pub fn only_helper() -> Int32 { 1 }\n",
    "ignored_test.mbt": '#export_name("ext_in_test")\npub fn ext_in_test() -> Int32 { 1 }\n',
    "ignored_wbtest.mbt": '#export_name("ext_in_wbtest")\npub fn ext_in_wbtest() -> Int32 { 1 }\n',
  });
  assertBothFail(
    "zero_export_pkg",
    [`acme/ext_consumer/neg_empty:${emptyPkg}`],
    /no #export_name declarations found/
  );
}

// Category 3: Duplicate symbol names rejected (prism_* collision, intra-pkg, cross-pkg, dup pkg).
{
  const dupPrism = makeNegPkg("dup_prism", {
    "dup.mbt": '#export_name("prism_window_create")\npub fn clash() -> Int32 { 0 }\n',
  });
  assertBothFail(
    "dup_with_prism",
    [`acme/ext_consumer/neg_dup_prism:${dupPrism}`],
    /duplicate #export_name\("prism_window_create"\)/
  );

  const dupIntra = makeNegPkg("dup_intra", {
    "a.mbt": '#export_name("ext_dup_intra")\npub fn f1() -> Int32 { 1 }\n',
    "b.mbt": '#export_name("ext_dup_intra")\npub fn f2() -> Int32 { 2 }\n',
  });
  assertBothFail(
    "dup_intra_pkg",
    [`acme/ext_consumer/neg_dup_intra:${dupIntra}`],
    /duplicate #export_name\("ext_dup_intra"\)/
  );

  const dupCrossA = makeNegPkg("dup_cross_a", {
    "a.mbt": '#export_name("ext_dup_cross")\npub fn fa() -> Int32 { 1 }\n',
  });
  const dupCrossB = makeNegPkg("dup_cross_b", {
    "b.mbt": '#export_name("ext_dup_cross")\npub fn fb() -> Int32 { 2 }\n',
  });
  assertBothFail(
    "dup_cross_pkg",
    [
      `acme/ext_consumer/neg_dup_cross_a:${dupCrossA}`,
      `acme/ext_consumer/neg_dup_cross_b:${dupCrossB}`,
    ],
    /duplicate #export_name\("ext_dup_cross"\)/
  );

  assertBothFail(
    "dup_pkg_import_path",
    [
      `acme/ext_consumer/ext_bridge:${extraBridgeDir}`,
      `acme/ext_consumer/ext_bridge:${extraBridgeDir}`,
    ],
    /duplicate --extra-export-pkg/
  );
}

// Category 4: Non-`pub` declaration rejected.
{
  const nonPub = makeNegPkg("non_pub", {
    "priv.mbt": '#export_name("ext_priv_sym")\nfn ext_priv_sym(x : Int32) -> Int32 { x }\n',
  });
  assertBothFail(
    "non_pub_export",
    [`acme/ext_consumer/neg_non_pub:${nonPub}`],
    /must declare a 'pub fn/
  );
}

// Category 5: Unknown ABI type & invalid/conflicting `#borrow`/`#owned` rejected.
{
  const badParamType = makeNegPkg("bad_param_type", {
    "bad.mbt": '#export_name("ext_bad_param")\npub fn ext_bad_param(xs : Array[Int32]) -> Int32 { 0 }\n',
  });
  assertBothFail(
    "unknown_param_type",
    [`acme/ext_consumer/neg_bad_param:${badParamType}`],
    /unsupported parameter/
  );

  const badRetType = makeNegPkg("bad_ret_type", {
    "bad.mbt": '#export_name("ext_bad_ret")\npub fn ext_bad_ret() -> CustomFoo { panic() }\n',
  });
  assertBothFail(
    "unknown_return_type",
    [`acme/ext_consumer/neg_bad_ret:${badRetType}`],
    /unsupported return type/
  );

  const badBorrow = makeNegPkg("bad_borrow", {
    "bad.mbt": '#export_name("ext_bad_borrow")\n#borrow(missing_param)\npub fn ext_bad_borrow(x : Bytes) -> Int32 { 0 }\n',
  });
  assertBothFail(
    "invalid_borrow_target",
    [`acme/ext_consumer/neg_bad_borrow:${badBorrow}`],
    /references unknown parameter/
  );

  const conflictAttr = makeNegPkg("conflict_attr", {
    "bad.mbt": '#export_name("ext_conflict_attr")\n#borrow(buf)\n#owned(buf)\npub fn ext_conflict_attr(buf : Bytes) -> Int32 { 0 }\n',
  });
  assertBothFail(
    "conflicting_borrow_owned",
    [`acme/ext_consumer/neg_conflict_attr:${conflictAttr}`],
    /duplicate or conflicting ownership attribute/
  );

  // Order-independent attribute handling: #borrow before #export_name parses cleanly;
  // unknown attribute before #export_name is rejected.
  const preBorrow = parseSpineNativeExports(
    '///|\n#borrow(buf)\n#export_name("ext_pre_borrow")\npub fn pre_b(buf : Bytes) -> Int32 { 0 }\n',
    "pre_borrow.mbt"
  );
  assert.equal(preBorrow.length, 1);
  assert.equal(preBorrow[0].attrs.length, 1);
  assert.equal(preBorrow[0].attrs[0].name, "borrow");
  assert.deepEqual(preBorrow[0].attrs[0].params, ["buf"]);
  assert.throws(
    () =>
      parseSpineNativeExports(
        '///|\n#unknown_attr(buf)\n#export_name("ext_bad_pre")\npub fn bad_pre(buf : Bytes) -> Int32 { 0 }\n',
        "bad_pre.mbt"
      ),
    /unsupported attribute #unknown_attr/
  );
}

// Same-package --extra-export-pkg == --entry-pkg reuses @ext_entry without duplicate moon.pkg import.
{
  const samePkgApp = path.join(negRoot, "same_pkg_app");
  const sameEntryDir = path.join(samePkgApp, "src", "entry");
  fs.mkdirSync(sameEntryDir, { recursive: true });
  fs.writeFileSync(
    path.join(samePkgApp, "moon.mod"),
    'name = "acme/same_pkg_app"\nversion = "0.1.0"\nsource = "src"\n',
    "utf8"
  );
  fs.writeFileSync(
    path.join(sameEntryDir, "moon.pkg"),
    'import {}\noptions("supported_targets": "native")\npkgtype(kind: "foreign_library")\n',
    "utf8"
  );
  fs.writeFileSync(
    path.join(sameEntryDir, "entry.mbt"),
    'pub fn init_same() -> Unit {}\n#export_name("ext_same_entry")\npub fn same_export() -> Int32 { 7 }\n',
    "utf8"
  );
  const sameOut = path.join(negRoot, "out_same_pkg");
  const res = generateExternalWrapper({
    prismRoot,
    appDir: samePkgApp,
    entryPkg: "acme/same_pkg_app/entry",
    initFn: "init_same",
    extraExportPkgs: [`acme/same_pkg_app/entry:${sameEntryDir}`],
    outDir: sameOut,
  });
  const pkgTxt = fs.readFileSync(path.join(sameOut, "wrapper", "moon.pkg"), "utf8");
  const mbtTxt = fs.readFileSync(path.join(sameOut, "wrapper", "wrapper.mbt"), "utf8");
  assert.equal(pkgTxt.match(/"acme\/same_pkg_app\/entry"/g)?.length, 1);
  assert.equal(res.extraExportPkgs[0].alias, "ext_entry");
  assert.match(mbtTxt, /@ext_entry\.same_export\(\)/);
}

// Unregistered extra-member module check: gen-external-wrapper.mjs rejects missing --extra-member.
{
  const res = spawnSync(
    process.execPath,
    [
      genScriptPath,
      "--prism-root",
      prismRoot,
      "--app-dir",
      appDir,
      "--entry-pkg",
      "acme/ext_consumer/entry",
      "--init-fn",
      "init_external_app",
      "--extra-export-pkg",
      `acme/ext_plugin/native_ext:${extraPluginPkgDir}`,
      "--out-dir",
      path.join(negRoot, "out_missing_member"),
    ],
    { encoding: "utf8" }
  );
  assert.notEqual(res.status, 0, "expected missing --extra-member to fail");
  assert.match(res.stderr || "", /does not belong to --app-dir/);
}

// Category 6a: Base archive (built without --extra-export-pkg) must FAIL audit when extra pkgs are expected.
{
  const auditRes = spawnSync(
    process.execPath,
    [
      auditScriptPath,
      "--mode",
      baseAuditMode,
      "--spine-mbt",
      spineMbt,
      "--symbols-file",
      baseSymFile,
      "--extra-export-pkg",
      `acme/ext_consumer/ext_bridge:${extraBridgeDir}`,
    ],
    { encoding: "utf8" }
  );
  assert.notEqual(auditRes.status, 0, "base archive must fail audit when extra symbols are required");
  assert.match(auditRes.stderr || "", /ext_app_ping/);
  assert.match(auditRes.stderr || "", /ext_app_push_bytes/);
}

console.log("EXTRA_EXPORT_CONTRAST_PASS categories=6");
NODE_EOF

# 7. Multi-file `--extra-export-pkg` + cross-module `--extra-member` end-to-end
#    wrapper generation, release archive build, joint symbol audit (incl. stripped-symbol
#    rejection), native C11 calls (`ext_app_ping`, `ext_app_push_bytes`, `ext_plugin_mix`),
#    and platform packaging (`build-macos-app.sh` / `build-windows-app.sh`).
echo "==> [external-app] Running multi-file --extra-export-pkg + --extra-member E2E..."

EXTRA_WRAP_WORK="$TMP_ROOT/extra_wrap_work"
mkdir -p "$EXTRA_WRAP_WORK"
EXTRA_WRAP_WORK_ARG="$EXTRA_WRAP_WORK"
if [[ "$IS_WINDOWS" -eq 1 ]]; then
  EXTRA_WRAP_WORK_ARG="$(to_win_path "$EXTRA_WRAP_WORK")"
fi

SPEC_BRIDGE="acme/ext_consumer/ext_bridge:${EXTRA_BRIDGE_DIR_ARG}"
SPEC_PLUGIN="acme/ext_plugin/native_ext:${EXTRA_PLUGIN_PKG_DIR_ARG}"
EXPECTED_EXTRA_EXPORTS=$((BASE_EXPORT_COUNT + 3))

EXTRA_GEN_OUT="$(MSYS_NO_PATHCONV=1 node "$GEN_SCRIPT_ARG" \
  --prism-root "$GEN_PRISM_ARG" \
  --app-dir "$GEN_APP_ARG" \
  --entry-pkg acme/ext_consumer/entry \
  --init-fn init_external_app \
  --extra-member "$EXTRA_PLUGIN_DIR_ARG" \
  --extra-export-pkg "$SPEC_BRIDGE" \
  --extra-export-pkg "$SPEC_PLUGIN" \
  --out-dir "$EXTRA_WRAP_WORK_ARG")"
printf '%s\n' "$EXTRA_GEN_OUT"
if [[ ! "$EXTRA_GEN_OUT" =~ ^WRAPPER_GEN_OK[[:space:]]exports=${EXPECTED_EXTRA_EXPORTS}[[:space:]] ]]; then
  echo "error: expected WRAPPER_GEN_OK exports=${EXPECTED_EXTRA_EXPORTS}, got: '$EXTRA_GEN_OUT'" >&2
  exit 1
fi

# Verify auto-injected extra-member dependency in wrapper/moon.mod, aliases in wrapper/moon.pkg,
# and deterministic forwarder names + #borrow preservation in wrapper/wrapper.mbt.
if ! grep -Fq '"acme/ext_plugin@0.2.0"' "$EXTRA_WRAP_WORK/wrapper/moon.mod"; then
  echo "error: wrapper/moon.mod missing auto-injected extra-member import 'acme/ext_plugin@0.2.0'" >&2
  cat "$EXTRA_WRAP_WORK/wrapper/moon.mod" >&2
  exit 1
fi
if ! grep -Fq '"acme/ext_consumer/ext_bridge" @ext_export_0,' "$EXTRA_WRAP_WORK/wrapper/moon.pkg" || \
   ! grep -Fq '"acme/ext_plugin/native_ext" @ext_export_1,' "$EXTRA_WRAP_WORK/wrapper/moon.pkg"; then
  echo "error: wrapper/moon.pkg missing expected @ext_export_0 / @ext_export_1 aliases" >&2
  cat "$EXTRA_WRAP_WORK/wrapper/moon.pkg" >&2
  exit 1
fi
if ! grep -Fq 'pub fn wrap_ext_0_ext_ping(' "$EXTRA_WRAP_WORK/wrapper/wrapper.mbt" || \
   ! grep -Fq 'pub fn wrap_ext_0_ext_push_bytes(' "$EXTRA_WRAP_WORK/wrapper/wrapper.mbt" || \
   ! grep -Fq '#borrow(payload)' "$EXTRA_WRAP_WORK/wrapper/wrapper.mbt" || \
   ! grep -Fq 'pub fn wrap_ext_1_plugin_mix(' "$EXTRA_WRAP_WORK/wrapper/wrapper.mbt"; then
  echo "error: wrapper/wrapper.mbt missing expected deterministic forwarders or #borrow attribute" >&2
  exit 1
fi

EXTRA_BUILD_JSON="$TMP_ROOT/extra_wrap_build.json"
if ! (cd "$EXTRA_WRAP_WORK" && moon build --target native --release --output-json ./wrapper >"$EXTRA_BUILD_JSON"); then
  cat "$EXTRA_BUILD_JSON" >&2 || true
  exit 1
fi

EXTRA_BUILD_JSON_ARG="$EXTRA_BUILD_JSON"
if [[ "$IS_WINDOWS" -eq 1 ]]; then
  EXTRA_BUILD_JSON_ARG="$(to_win_path "$EXTRA_BUILD_JSON")"
fi

EXTRA_WRAP_ARCHIVE="$(node -e '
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
' "$EXTRA_BUILD_JSON_ARG")"

EXTRA_WRAP_ARCHIVE_POSIX="$(to_posix_path "$EXTRA_WRAP_ARCHIVE")"
if [[ -z "$EXTRA_WRAP_ARCHIVE" || ! -s "$EXTRA_WRAP_ARCHIVE_POSIX" ]]; then
  echo "error: extra-export release archive missing or empty: $EXTRA_WRAP_ARCHIVE" >&2
  exit 1
fi

if [[ "$IS_WINDOWS" -eq 1 ]]; then
  WIN_EXTRA_ARCHIVE="$(to_win_path "$EXTRA_WRAP_ARCHIVE")"
  EXTRA_SYM_FILE="$TMP_ROOT/extra_wrap_dumpbin.txt"
  MSYS_NO_PATHCONV=1 dumpbin.exe -nologo -symbols "$WIN_EXTRA_ARCHIVE" >"$EXTRA_SYM_FILE"
  EXTRA_SYM_FILE_ARG="$(to_win_path "$EXTRA_SYM_FILE")"
else
  EXTRA_SYM_FILE="$TMP_ROOT/extra_wrap_nm.txt"
  nm -g "$EXTRA_WRAP_ARCHIVE" >"$EXTRA_SYM_FILE"
  EXTRA_SYM_FILE_ARG="$EXTRA_SYM_FILE"
fi

EXTRA_AUDIT="$(MSYS_NO_PATHCONV=1 node "$AUDIT_SCRIPT_ARG" \
  --mode "$BASE_AUDIT_MODE" \
  --spine-mbt "$SPINE_MBT_ARG" \
  --symbols-file "$EXTRA_SYM_FILE_ARG" \
  --extra-export-pkg "$SPEC_BRIDGE" \
  --extra-export-pkg "$SPEC_PLUGIN")"
assert_archive_audit_output "$EXTRA_AUDIT" "extra-export archive symbol audit ($BASE_AUDIT_MODE)"
if [[ "$EXTRA_AUDIT" != "moonbit_init=1 exported=${EXPECTED_EXTRA_EXPORTS}/${EXPECTED_EXTRA_EXPORTS}" ]]; then
  echo "error: expected extra-export audit 'moonbit_init=1 exported=${EXPECTED_EXTRA_EXPORTS}/${EXPECTED_EXTRA_EXPORTS}', got '$EXTRA_AUDIT'" >&2
  exit 1
fi
echo "==> [external-app] Extra-export joint archive audit OK: $EXTRA_AUDIT"

# Category 6b: Strip `ext_app_ping` from the real symbol dump and prove auditor rejects it.
MUTATED_SYM_FILE="$TMP_ROOT/extra_wrap_mutated_syms.txt"
grep -v 'ext_app_ping' "$EXTRA_SYM_FILE" >"$MUTATED_SYM_FILE"
MUTATED_SYM_FILE_ARG="$MUTATED_SYM_FILE"
if [[ "$IS_WINDOWS" -eq 1 ]]; then
  MUTATED_SYM_FILE_ARG="$(to_win_path "$MUTATED_SYM_FILE")"
fi
MUTATED_ERR="$TMP_ROOT/extra_wrap_mutated_err.txt"
if MSYS_NO_PATHCONV=1 node "$AUDIT_SCRIPT_ARG" \
  --mode "$BASE_AUDIT_MODE" \
  --spine-mbt "$SPINE_MBT_ARG" \
  --symbols-file "$MUTATED_SYM_FILE_ARG" \
  --extra-export-pkg "$SPEC_BRIDGE" \
  --extra-export-pkg "$SPEC_PLUGIN" >/dev/null 2>"$MUTATED_ERR"; then
  echo "error: audit-native-symbols.mjs failed to reject symbol dump missing ext_app_ping" >&2
  exit 1
fi
if ! grep -Fq "ext_app_ping" "$MUTATED_ERR"; then
  echo "error: audit-native-symbols.mjs error did not report missing ext_app_ping:" >&2
  cat "$MUTATED_ERR" >&2
  exit 1
fi
echo "==> [external-app] Stripped-symbol negative audit rejection OK"

# Native C11 end-to-end call driver for `ext_app_ping`, `ext_app_push_bytes`, and `ext_plugin_mix`.
EXTRA_C11_DRIVER="$TMP_ROOT/verify_extra_exports.c"
cat >"$EXTRA_C11_DRIVER" <<'EXTRA_C11_EOF'
#include <moonbit.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "prism_spine_bridge.h"
#include "spine_abi.h"

extern int32_t ext_app_ping(int32_t x);
extern int32_t ext_app_push_bytes(moonbit_bytes_t payload, int32_t seed);
extern int32_t ext_plugin_mix(int64_t a, double b);

static void must(int cond, const char *msg) {
  if (!cond) {
    fprintf(stderr, "FAIL[ext-extra-exports]: %s\n", msg);
    exit(1);
  }
}

int main(void) {
  prism_bridge_runtime_init();

  /* 1. Call custom #export_name BEFORE any prism_* call to verify idempotent app registration. */
  int32_t ping_res = ext_app_ping(21);
  must(ping_res == 70, "ext_app_ping(21) == 70");

  prism_initial_window_config_t init_cfg;
  memset(&init_cfg, 0, sizeof(init_cfg));
  must(prism_bridge_query_initial_window_config(&init_cfg) == PRISM_OK,
       "query initial window config after ext_app_ping");
  must(init_cfg.has_config == 1, "ext_app_ping triggered ensure_external_app_registered()");
  must(strcmp(init_cfg.title_utf8, "Acme External Multi-Pkg App") == 0,
       "registered external app title matches");

  /* 2. Call #borrow(payload) Bytes export and release caller-owned MoonBit Bytes cleanly. */
  const uint8_t sample[5] = {1U, 2U, 3U, 4U, 255U};
  moonbit_bytes_t mb = moonbit_make_bytes_raw((int32_t)sizeof(sample));
  must(mb != NULL, "moonbit_make_bytes_raw");
  memcpy(mb, sample, sizeof(sample));
  int32_t push_res = ext_app_push_bytes(mb, 10);
  moonbit_decref(mb);
  must(push_res == 275, "ext_app_push_bytes({1,2,3,4,255}, 10) == 275");

  /* 3. Call cross-module --extra-member export. */
  int32_t mix_res = ext_plugin_mix(100, 2.5);
  must(mix_res == 250, "ext_plugin_mix(100, 2.5) == 250");

  /* 4. Verify single moonbit_init and clean runtime. */
  prism_bridge_rc_stats_t rc = prism_bridge_get_rc_stats();
  must(rc.moonbit_init_calls == 1, "moonbit_init_calls == 1");
  must(prism_bridge_window_active_count() == 0, "active windows == 0");
  must(prism_bridge_runtime_is_clean() == 1, "runtime_clean == 1");

  printf(
      "EXTERNAL_EXTRA_EXPORTS_C11_PASS ping=%d push_bytes=%d plugin_mix=%d "
      "init_cfg_after_ext=1 moonbit_init=1 runtime_clean=1\n",
      ping_res,
      push_res,
      mix_res);
  return 0;
}
EXTRA_C11_EOF

if [[ "$IS_WINDOWS" -eq 1 ]]; then
  EXTRA_WIN_OBJ_DIR="$TMP_ROOT/extra_win_objs"
  mkdir -p "$EXTRA_WIN_OBJ_DIR"
  EXTRA_WIN_DIRECTIVES="$TMP_ROOT/extra_wrap_directives.txt"
  MSYS_NO_PATHCONV=1 dumpbin.exe -nologo -directives "$WIN_EXTRA_ARCHIVE" >"$EXTRA_WIN_DIRECTIVES"
  EXTRA_CRT_FLAG="-MT"
  if grep -qiE 'DEFAULTLIB:"?MSVCRTD?' "$EXTRA_WIN_DIRECTIVES"; then
    EXTRA_CRT_FLAG="-MD"
  fi
  EXTRA_WIN_OBJS=()
  for src in \
    "$ROOT_DIR/platforms/shared/prism_wire.c" \
    "$ROOT_DIR/platforms/shared/prism_a11y_tree.c" \
    "$ROOT_DIR/platforms/shared/prism_menu_tree.c" \
    "$ROOT_DIR/platforms/shared/prism_text_pool.c" \
    "$ROOT_DIR/platforms/shared/prism_image_pool.c" \
    "$ROOT_DIR/platforms/shared/prism_native_slot_tree.c" \
    "$ROOT_DIR/platforms/shared/prism_spine_bridge.c" \
    "$EXTRA_C11_DRIVER"; do
    obj="$EXTRA_WIN_OBJ_DIR/$(basename "${src%.c}.obj")"
    win_obj="$(to_win_path "$obj")"
    MSYS_NO_PATHCONV=1 cl.exe -nologo -std:c11 "$EXTRA_CRT_FLAG" -W4 -WX \
      -fp:precise \
      -external:anglebrackets -external:I"$WIN_MOON_INCLUDE" -external:W0 \
      -I"$WIN_ROOT/platforms/shared" \
      -I"$WIN_ROOT/src/spine_native" \
      -c "$(to_win_path "$src")" "-Fo$win_obj"
    EXTRA_WIN_OBJS+=("$win_obj")
  done
  EXTRA_WIN_EXE_POSIX="$TMP_ROOT/verify_extra_exports.exe"
  EXTRA_WIN_EXE="$(to_win_path "$EXTRA_WIN_EXE_POSIX")"
  MSYS_NO_PATHCONV=1 cl.exe -nologo "$EXTRA_CRT_FLAG" "${EXTRA_WIN_OBJS[@]}" "$WIN_EXTRA_ARCHIVE" \
    "-Fe$EXTRA_WIN_EXE" -link "${WIN_SYS_LIBS[@]}"
  EXTRA_C11_LOG="$TMP_ROOT/verify_extra_exports.log"
  "$EXTRA_WIN_EXE_POSIX" | tee "$EXTRA_C11_LOG"
  if ! grep -Fq "EXTERNAL_EXTRA_EXPORTS_C11_PASS" "$EXTRA_C11_LOG"; then
    echo "error: Windows extra-export C11 verifier did not output EXTERNAL_EXTRA_EXPORTS_C11_PASS" >&2
    exit 1
  fi

  echo "==> [external-app] Packaging standalone Windows .exe with --extra-export-pkg & --extra-member..."
  WIN_EXTRA_OUT="$TMP_ROOT/win_extra_exe_out"
  BUILD_WIN_EXTRA_LOG="$TMP_ROOT/build_windows_extra_app.log"
  TMPDIR="$EXT_TMP_BASE" bash "$ROOT_DIR/scripts/build-windows-app.sh" \
    --app-dir "$APP_DIR" \
    --entry-pkg acme/ext_consumer/entry \
    --init-fn init_external_app \
    --extra-member "$EXTRA_PLUGIN_DIR" \
    --extra-export-pkg "acme/ext_consumer/ext_bridge:${EXTRA_BRIDGE_DIR_ARG}" \
    --extra-export-pkg "acme/ext_plugin/native_ext:${EXTRA_PLUGIN_PKG_DIR_ARG}" \
    --app-name "AcmeExtraExportsApp" \
    --out-dir "$WIN_EXTRA_OUT" | tee "$BUILD_WIN_EXTRA_LOG"
  if ! grep -Fq "WINDOWS_APP_EXE_OK" "$BUILD_WIN_EXTRA_LOG" || \
     ! grep -Fq "exported=${EXPECTED_EXTRA_EXPORTS}/${EXPECTED_EXTRA_EXPORTS}" "$BUILD_WIN_EXTRA_LOG"; then
    echo "error: build-windows-app.sh with --extra-export-pkg did not report expected audit count" >&2
    exit 1
  fi
  node -e '
    const { spawnSync } = require("child_process");
    const r = spawnSync(process.argv[1], ["--smoke-exit-after-frames", "2"], {
      timeout: 30000,
      encoding: "utf8",
    });
    if (r.stdout) process.stdout.write(r.stdout);
    if (r.stderr) process.stderr.write(r.stderr);
    if (r.error || r.status !== 0 || !(r.stdout || "").includes("WINDOWS_DEMO_SMOKE_PASS")) {
      console.error("error: packaged --extra-export-pkg .exe smoke run failed");
      process.exit(1);
    }
  ' "$(to_win_path "$WIN_EXTRA_OUT/AcmeExtraExportsApp.exe")"
else
  EXTRA_C11_BIN="$TMP_ROOT/verify_extra_exports"
  "$CC_BIN" -std=c11 -Wall -Wextra -Werror -fwrapv -fno-strict-aliasing -ffp-contract=off \
    -I"$MOON_INCLUDE" -I"$ROOT_DIR/platforms/shared" -I"$ROOT_DIR/src/spine_native" \
    "$ROOT_DIR/platforms/shared/prism_wire.c" \
    "$ROOT_DIR/platforms/shared/prism_a11y_tree.c" \
    "$ROOT_DIR/platforms/shared/prism_menu_tree.c" \
    "$ROOT_DIR/platforms/shared/prism_text_pool.c" \
    "$ROOT_DIR/platforms/shared/prism_image_pool.c" \
    "$ROOT_DIR/platforms/shared/prism_native_slot_tree.c" \
    "$ROOT_DIR/platforms/shared/prism_spine_bridge.c" \
    "$EXTRA_C11_DRIVER" \
    "$EXTRA_WRAP_ARCHIVE" \
    "${C11_LINK_LIBS[@]}" \
    -o "$EXTRA_C11_BIN"

  EXTRA_C11_LOG="$TMP_ROOT/verify_extra_exports.log"
  "$EXTRA_C11_BIN" | tee "$EXTRA_C11_LOG"
  if ! grep -Fq "EXTERNAL_EXTRA_EXPORTS_C11_PASS" "$EXTRA_C11_LOG"; then
    echo "error: POSIX extra-export C11 verifier did not output EXTERNAL_EXTRA_EXPORTS_C11_PASS" >&2
    exit 1
  fi

  if [[ "$HOST_OS" == "Darwin" ]]; then
    echo "==> [external-app] Packaging standalone macOS .app with --extra-export-pkg & --extra-member..."
    MACOS_EXTRA_OUT="$TMP_ROOT/macos_extra_bundle_out"
    BUILD_MACOS_EXTRA_LOG="$TMP_ROOT/build_macos_extra_app.log"
    TMPDIR="$EXT_TMP_BASE" bash "$ROOT_DIR/scripts/build-macos-app.sh" \
      --app-dir "$APP_DIR" \
      --entry-pkg acme/ext_consumer/entry \
      --init-fn init_external_app \
      --extra-member "$EXTRA_PLUGIN_DIR" \
      --extra-export-pkg "acme/ext_consumer/ext_bridge:${EXTRA_BRIDGE_DIR}" \
      --extra-export-pkg "acme/ext_plugin/native_ext:${EXTRA_PLUGIN_PKG_DIR}" \
      --app-name "AcmeExtraExportsApp" \
      --bundle-id "com.acme.external.extraexports" \
      --out-dir "$MACOS_EXTRA_OUT" | tee "$BUILD_MACOS_EXTRA_LOG"
    if ! grep -Fq "MACOS_APP_BUNDLE_OK" "$BUILD_MACOS_EXTRA_LOG" || \
       ! grep -Fq "exported=${EXPECTED_EXTRA_EXPORTS}/${EXPECTED_EXTRA_EXPORTS}" "$BUILD_MACOS_EXTRA_LOG"; then
      echo "error: build-macos-app.sh with --extra-export-pkg did not report expected audit count" >&2
      exit 1
    fi
    node -e '
      const { spawnSync } = require("child_process");
      const r = spawnSync(process.argv[1], ["--smoke-exit-after-frames", "2"], {
        timeout: 30000,
        encoding: "utf8",
      });
      if (r.stdout) process.stdout.write(r.stdout);
      if (r.stderr) process.stderr.write(r.stderr);
      if (r.error || r.status !== 0 || !(r.stdout || "").includes("MACOS_DEMO_SMOKE_PASS")) {
        console.error("error: packaged --extra-export-pkg .app smoke run failed");
        process.exit(1);
      }
    ' "$MACOS_EXTRA_OUT/AcmeExtraExportsApp.app/Contents/MacOS/AcmeExtraExportsApp"

    echo "==> [external-app] Packaging standalone macOS .app with --principal-class, --extra-native-src (.mm/.m/.cc/.cpp/.c), --extra-cflags, --extra-ldflags & --custom-main..."
    CUSTOM_INC_DIR="$TMP_ROOT/custom inc dir"
    CUSTOM_SRC_A="$TMP_ROOT/ext_native_a"
    CUSTOM_SRC_B="$TMP_ROOT/ext_native_b"
    mkdir -p "$CUSTOM_INC_DIR" "$CUSTOM_SRC_A" "$CUSTOM_SRC_B"

    cat >"$CUSTOM_INC_DIR/acme_custom_cfg.h" <<'HDR_EOF'
#ifndef ACME_CUSTOM_CFG_H
#define ACME_CUSTOM_CFG_H
#define ACME_HEADER_MAGIC 42
#endif
HDR_EOF

    cat >"$CUSTOM_SRC_A/helper.cc" <<'CC_EOF'
#include <stdexcept>
#include <string>
#include <vector>
#include "acme_custom_cfg.h"

extern "C" int acme_helper_cc_value(void) {
  std::vector<int> vals = {ACME_CUSTOM_BUILD_TAG, ACME_EXTRA_FLAG, ACME_HEADER_MAGIC};
  int sum = 0;
  for (int v : vals) sum += v;
  std::string caught;
  try {
    throw std::runtime_error("cxx_rt_ok");
  } catch (const std::exception &e) {
    caught = e.what();
  }
  return (caught == "cxx_rt_ok") ? (sum + 100) : -1;
}
CC_EOF

    cat >"$CUSTOM_SRC_B/helper.c" <<'C_EOF'
#include "acme_custom_cfg.h"

int acme_helper_c_value(void) {
  return ACME_HEADER_MAGIC + 7;
}
C_EOF

    cat >"$CUSTOM_SRC_B/extra_cpp.cpp" <<'CPP_EOF'
#include <memory>

extern "C" int acme_extra_cpp_value(void) {
  auto ptr = std::make_unique<int>(300);
  return *ptr;
}
CPP_EOF

    cat >"$CUSTOM_SRC_A/custom_bridge.mm" <<'MM_EOF'
#import <Cocoa/Cocoa.h>
#include <Security/Security.h>
#include <zlib.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <memory>
#include <string>
#include <vector>

#include "acme_custom_cfg.h"
#include "prism_macos_a11y.h"
#include "prism_macos_app.h"
#include "prism_macos_host.h"
#include "prism_macos_menu.h"
#include "prism_macos_text.h"
#include "prism_macos_video.h"
#include "prism_spine_bridge.h"

@interface AcmeCustomApplication : NSApplication
@end

@implementation AcmeCustomApplication
@end

extern "C" {
int acme_helper_cc_value(void);
int acme_helper_c_value(void);
int acme_extra_cpp_value(void);
int32_t ext_app_ping(int32_t x);
int acme_run_custom_objc_cpp_smoke(void);
}

static void must_mm(int cond, const char *msg) {
  if (!cond) {
    fprintf(stderr, "FAIL[ext-macos-custom]: %s\n", msg);
    exit(1);
  }
}

extern "C" int acme_run_custom_objc_cpp_smoke(void) {
  int32_t ping_res = 0;
  size_t leaked = 0;
  @autoreleasepool {
    /* 1. Verify custom NSPrincipalClass from Info.plist & runtime class instantiation. */
    id plistPrincipal = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"NSPrincipalClass"];
    must_mm([plistPrincipal isKindOfClass:[NSString class]] &&
                [(NSString *)plistPrincipal isEqualToString:@"AcmeCustomApplication"],
            "Info.plist NSPrincipalClass == AcmeCustomApplication");
    Class cls = NSClassFromString(@"AcmeCustomApplication");
    must_mm(cls == [AcmeCustomApplication class], "NSClassFromString(AcmeCustomApplication) matches");
    NSApplication *sharedApp = [AcmeCustomApplication sharedApplication];
    must_mm([sharedApp isKindOfClass:[AcmeCustomApplication class]],
            "sharedApplication is AcmeCustomApplication");

    /* 2. Verify --extra-cflags, --extra-ldflags (-framework Security -lz), C++17 & same-basename objs. */
    std::string tag = "prism-cxx17";
    must_mm(tag.size() == 11U, "std::string functional");
    must_mm(acme_helper_cc_value() == (2026 + 7 + 42 + 100), "helper.cc value matches");
    must_mm(acme_helper_c_value() == (42 + 7), "same-basename helper.c value matches");
    must_mm(acme_extra_cpp_value() == 300, "extra_cpp.cpp value matches");
    const char *zver = zlibVersion();
    must_mm(zver != NULL && zver[0] != '\0', "-lz zlibVersion() linked");
    uint8_t rand_bytes[8] = {0};
    must_mm(SecRandomCopyBytes(kSecRandomDefault, sizeof(rand_bytes), rand_bytes) == errSecSuccess,
            "-framework Security SecRandomCopyBytes linked");

    /* 3. Verify MoonBit --extra-export-pkg + HEADLESS prism_macos_app_t + NV12 GPU video slot. */
    prism_bridge_runtime_init();
    ping_res = ext_app_ping(21);
    must_mm(ping_res == 70, "ext_app_ping(21) == 70");

    prism_macos_app_config_t app_cfg = prism_macos_app_default_config();
    app_cfg.window_mode = PRISM_MACOS_WINDOW_MODE_HEADLESS;
    app_cfg.enable_split_overlay_plane = 1;
    app_cfg.enable_native_slots = 1;
    prism_macos_app_t *app = prism_macos_app_create(&app_cfg);
    must_mm(app != NULL, "create HEADLESS prism_macos_app_t");

    prism_macos_host_config_t host_cfg = prism_macos_host_default_config(PRISM_APP_KIND_CUSTOM);
    host_cfg.window_mode = PRISM_MACOS_WINDOW_MODE_HEADLESS;
    host_cfg.enable_split_overlay_plane = 1;
    host_cfg.enable_native_slots = 1;
    host_cfg.use_isolated_pasteboard = 1;
    prism_macos_host_t *host = prism_macos_app_create_window(app, &host_cfg);
    must_mm(host != NULL, "create HEADLESS managed window");
    must_mm(prism_macos_host_get_stats(host).nswindow_is_visible == 0,
            "HEADLESS window never visible onscreen");
    must_mm(prism_macos_host_render_frame(host) == PRISM_OK, "render Frame 0");

    const int32_t vw = 16;
    const int32_t vh = 16;
    std::vector<uint8_t> y_plane((size_t)(vw * vh), 76U);
    std::vector<uint8_t> uv_plane((size_t)(vw * (vh / 2)), 0U);
    for (size_t i = 0; i < uv_plane.size(); i += 2) {
      uv_plane[i] = 85U;      /* Cb */
      uv_plane[i + 1] = 255U; /* Cr -> vivid red */
    }
    must_mm(prism_macos_host_submit_video_nv12(
                host, 1, vw, vh, y_plane.data(), vw, uv_plane.data(), vw, 1) == PRISM_OK,
            "submit NV12 420f video frame");
    prism_macos_video_slot_info_t vinfo;
    memset(&vinfo, 0, sizeof(vinfo));
    must_mm(prism_macos_host_get_video_slot_info(host, 1, &vinfo) == PRISM_OK,
            "get video slot info");
    must_mm(vinfo.active == 1 && vinfo.has_iosurface == 1 && vinfo.full_range == 1,
            "video slot active with IOSurface full-range NV12");
    if (vinfo.using_metal == 1 && vinfo.render_width > 0 && vinfo.render_height > 0) {
      std::vector<uint8_t> vrgba((size_t)vinfo.render_width * (size_t)vinfo.render_height * 4U, 0U);
      int32_t rw = 0, rh = 0;
      must_mm(prism_macos_host_read_video_slot_pixels(
                  host, 1, vrgba.data(), vrgba.size(), &rw, &rh) == PRISM_OK,
              "read Metal NV12 video slot pixels");
      size_t center = ((size_t)(rh / 2) * (size_t)rw + (size_t)(rw / 2)) * 4U;
      must_mm(vrgba[center + 0] >= 180U && vrgba[center + 1] <= 60U && vrgba[center + 2] <= 60U,
              "Metal NV12 420f video slot rendered vivid red");
    }
    int32_t rendered = 0;
    must_mm(prism_macos_app_pump_once(app, 5, &rendered) == PRISM_OK, "app pump_once");
    must_mm(prism_macos_host_get_stats(host).nswindow_is_visible == 0,
            "HEADLESS window still offscreen");
    must_mm(prism_macos_host_clear_video_slot(host, 1) == PRISM_OK, "clear video slot");

    leaked = prism_macos_app_destroy(app);
  }

  must_mm(leaked == 0, "text pool leaked == 0");
  must_mm(prism_macos_app_global_live_count() == 0, "app_live == 0");
  must_mm(prism_macos_video_global_slot_live_count() == 0, "video_slots_live == 0");
  must_mm(prism_macos_video_global_pool_live_count() == 0, "video_pools_live == 0");
  must_mm(prism_macos_video_global_buffer_live_count() == 0, "video_buffers_live == 0");
  must_mm(prism_macos_text_global_live_count() == 0, "ct_live == 0");
  must_mm(prism_macos_text_global_retain_anomalies() == 0, "ct_retain_anomalies == 0");
  must_mm(prism_macos_menu_live_object_count() == 0, "menu_live == 0");
  must_mm(prism_macos_a11y_live_element_count() == 0, "a11y_live == 0");
  must_mm(prism_macos_host_global_image_live_count() == 0, "image_live == 0");
  must_mm(prism_macos_host_global_cg_image_live_count() == 0, "cg_image_live == 0");
  must_mm(prism_bridge_window_active_count() == 0, "active_windows == 0");
  must_mm(prism_bridge_runtime_is_clean() == 1, "runtime_clean == 1");
  prism_bridge_rc_stats_t rc = prism_bridge_get_rc_stats();
  must_mm(rc.moonbit_init_calls == 1, "moonbit_init_calls == 1");
  must_mm(rc.live_bytes_count == 0 && rc.bytes_alloc_count == rc.bytes_decref_count,
          "bytes_rc balanced");

  printf(
      "EXTERNAL_MACOS_CUSTOM_APP_PASS principal_class=AcmeCustomApplication ping=%d "
      "cxx=1 custom_main=1 extra_cflags=1 extra_ldflags=1 video_live=0 app_live=0 "
      "moonbit_init=1 bytes_rc=%lld/%lld runtime_clean=1\n",
      ping_res,
      (long long)rc.bytes_alloc_count,
      (long long)rc.bytes_decref_count);
  return 0;
}
MM_EOF

    cat >"$CUSTOM_SRC_B/custom_main.m" <<'MAIN_EOF'
#include <stdio.h>

extern int acme_run_custom_objc_cpp_smoke(void);

int main(int argc, char **argv) {
  (void)argc;
  (void)argv;
  return acme_run_custom_objc_cpp_smoke();
}
MAIN_EOF

    MACOS_CUSTOM_OUT="$TMP_ROOT/macos_custom_bundle_out"
    BUILD_MACOS_CUSTOM_LOG="$TMP_ROOT/build_macos_custom_app.log"
    TMPDIR="$EXT_TMP_BASE" bash "$ROOT_DIR/scripts/build-macos-app.sh" \
      --app-dir "$APP_DIR" \
      --entry-pkg acme/ext_consumer/entry \
      --init-fn init_external_app \
      --extra-member "$EXTRA_PLUGIN_DIR" \
      --extra-export-pkg "acme/ext_consumer/ext_bridge:${EXTRA_BRIDGE_DIR}" \
      --extra-export-pkg "acme/ext_plugin/native_ext:${EXTRA_PLUGIN_PKG_DIR}" \
      --principal-class AcmeCustomApplication \
      --extra-native-src "$CUSTOM_SRC_A/helper.cc" \
      --extra-native-src "$CUSTOM_SRC_B/helper.c" \
      --extra-native-src "$CUSTOM_SRC_B/extra_cpp.cpp" \
      --extra-native-src "$CUSTOM_SRC_A/custom_bridge.mm" \
      --extra-native-src "$CUSTOM_SRC_B/custom_main.m" \
      --extra-cflags "-DACME_CUSTOM_BUILD_TAG=2026 -DACME_EXTRA_FLAG=7" \
      --extra-cflags "-I\"$CUSTOM_INC_DIR\"" \
      --extra-ldflags "-framework Security -lz" \
      --custom-main \
      --app-name "AcmeCustomNativeApp" \
      --bundle-id "com.acme.external.customnative" \
      --out-dir "$MACOS_CUSTOM_OUT" | tee "$BUILD_MACOS_CUSTOM_LOG"

    if ! grep -Fq "MACOS_APP_BUNDLE_OK" "$BUILD_MACOS_CUSTOM_LOG" || \
       ! grep -Fq "exported=${EXPECTED_EXTRA_EXPORTS}/${EXPECTED_EXTRA_EXPORTS}" "$BUILD_MACOS_CUSTOM_LOG" || \
       ! grep -Fq "moonbit_init=1" "$BUILD_MACOS_CUSTOM_LOG"; then
      echo "error: build-macos-app.sh custom native build did not report expected audit output" >&2
      exit 1
    fi

    CUSTOM_BUNDLE="$MACOS_CUSTOM_OUT/AcmeCustomNativeApp.app"
    CUSTOM_EXEC="$CUSTOM_BUNDLE/Contents/MacOS/AcmeCustomNativeApp"
    CUSTOM_PLIST="$CUSTOM_BUNDLE/Contents/Info.plist"
    if [[ ! -x "$CUSTOM_EXEC" || ! -s "$CUSTOM_PLIST" ]]; then
      echo "error: missing custom packaged .app executable or Info.plist under $CUSTOM_BUNDLE" >&2
      exit 1
    fi
    plutil -lint "$CUSTOM_PLIST" >/dev/null
    EXTRACTED_PRINCIPAL="$(plutil -extract NSPrincipalClass raw "$CUSTOM_PLIST")"
    if [[ "$EXTRACTED_PRINCIPAL" != "AcmeCustomApplication" ]]; then
      echo "error: expected Info.plist NSPrincipalClass='AcmeCustomApplication', got '$EXTRACTED_PRINCIPAL'" >&2
      exit 1
    fi

    CUSTOM_BIN_NM="$TMP_ROOT/custom_binary_nm.txt"
    nm -g "$CUSTOM_EXEC" >"$CUSTOM_BIN_NM"
    CUSTOM_BIN_AUDIT="$(node "$AUDIT_SCRIPT" --mode nm --init-only --symbols-file "$CUSTOM_BIN_NM")"
    if [[ "$CUSTOM_BIN_AUDIT" != "moonbit_init=1" ]]; then
      echo "error: custom packaged binary expected moonbit_init=1, got '$CUSTOM_BIN_AUDIT'" >&2
      exit 1
    fi

    echo "==> [external-app] Executing custom-main + NSPrincipalClass + .mm/.cc/.cpp/.c/.m .app binary (HEADLESS)..."
    CUSTOM_RUN_LOG="$TMP_ROOT/macos_custom_app_run.log"
    node -e '
      const { spawnSync } = require("child_process");
      const fs = require("fs");
      const r = spawnSync(process.argv[1], [], {
        timeout: 30000,
        encoding: "utf8",
      });
      if (r.stdout) process.stdout.write(r.stdout);
      if (r.stderr) process.stderr.write(r.stderr);
      fs.writeFileSync(process.argv[2], (r.stdout || "") + (r.stderr || ""), "utf8");
      if (r.error || r.status !== 0 || !(r.stdout || "").includes("EXTERNAL_MACOS_CUSTOM_APP_PASS")) {
        console.error("error: custom packaged macOS .app run failed");
        process.exit(1);
      }
    ' "$CUSTOM_EXEC" "$CUSTOM_RUN_LOG"

    echo "==> [external-app] Running negative fail-fast validation checks for scripts/build-macos-app.sh..."
    MACOS_NEG_OUT="$TMP_ROOT/macos_neg_out"
    BAD_EXT_SRC="$TMP_ROOT/unsupported_native.txt"
    printf 'not a native source\n' >"$BAD_EXT_SRC"

    expect_macos_build_fail() {
      local label="$1"
      local expected_msg="$2"
      shift 2
      local neg_log="$TMP_ROOT/neg_${label}.log"
      set +e
      TMPDIR="$EXT_TMP_BASE" bash "$ROOT_DIR/scripts/build-macos-app.sh" "$@" >"$neg_log" 2>&1
      local rc=$?
      set -e
      if [[ "$rc" -eq 0 ]]; then
        echo "error: negative test '${label}' unexpectedly succeeded" >&2
        cat "$neg_log" >&2 || true
        exit 1
      fi
      if ! grep -Fq -- "$expected_msg" "$neg_log"; then
        echo "error: negative test '${label}' exited $rc without expected message '${expected_msg}'" >&2
        cat "$neg_log" >&2 || true
        exit 1
      fi
      echo "  [neg-ok] ${label} (exit=${rc})"
    }

    expect_macos_build_fail "invalid_principal_digit" "invalid --principal-class" \
      --app-dir "$APP_DIR" --entry-pkg acme/ext_consumer/entry --init-fn init_external_app \
      --app-name "NegApp" --out-dir "$MACOS_NEG_OUT" --principal-class "123Invalid"

    expect_macos_build_fail "invalid_principal_dash" "invalid --principal-class" \
      --app-dir "$APP_DIR" --entry-pkg acme/ext_consumer/entry --init-fn init_external_app \
      --app-name "NegApp" --out-dir "$MACOS_NEG_OUT" --principal-class "Bad-Class"

    expect_macos_build_fail "custom_main_without_src" "--custom-main requires" \
      --app-dir "$APP_DIR" --entry-pkg acme/ext_consumer/entry --init-fn init_external_app \
      --app-name "NegApp" --out-dir "$MACOS_NEG_OUT" --custom-main

    expect_macos_build_fail "missing_extra_native_src" "not found or unreadable" \
      --app-dir "$APP_DIR" --entry-pkg acme/ext_consumer/entry --init-fn init_external_app \
      --app-name "NegApp" --out-dir "$MACOS_NEG_OUT" --extra-native-src "$TMP_ROOT/does_not_exist.mm"

    expect_macos_build_fail "dir_as_extra_native_src" "not found or unreadable" \
      --app-dir "$APP_DIR" --entry-pkg acme/ext_consumer/entry --init-fn init_external_app \
      --app-name "NegApp" --out-dir "$MACOS_NEG_OUT" --extra-native-src "$TMP_ROOT"

    expect_macos_build_fail "unsupported_extra_native_ext" "unsupported --extra-native-src extension" \
      --app-dir "$APP_DIR" --entry-pkg acme/ext_consumer/entry --init-fn init_external_app \
      --app-name "NegApp" --out-dir "$MACOS_NEG_OUT" --extra-native-src "$BAD_EXT_SRC"

    expect_macos_build_fail "unterminated_extra_cflags_quote" "unterminated quote" \
      --app-dir "$APP_DIR" --entry-pkg acme/ext_consumer/entry --init-fn init_external_app \
      --app-name "NegApp" --out-dir "$MACOS_NEG_OUT" --extra-cflags "-DFOO='bar"

    expect_macos_build_fail "whitespace_extra_ldflags" "must contain only non-empty flags" \
      --app-dir "$APP_DIR" --entry-pkg acme/ext_consumer/entry --init-fn init_external_app \
      --app-name "NegApp" --out-dir "$MACOS_NEG_OUT" --extra-ldflags "   "

    expect_macos_build_fail "unterminated_extra_cxxflags_quote" "unterminated quote" \
      --app-dir "$APP_DIR" --entry-pkg acme/ext_consumer/entry --init-fn init_external_app \
      --app-name "NegApp" --out-dir "$MACOS_NEG_OUT" --extra-cxxflags "-DFOO='bar"

    expect_macos_build_fail "whitespace_extra_cxxflags" "must contain only non-empty flags" \
      --app-dir "$APP_DIR" --entry-pkg acme/ext_consumer/entry --init-fn init_external_app \
      --app-name "NegApp" --out-dir "$MACOS_NEG_OUT" --extra-cxxflags "   "
    echo "EXTERNAL_MACOS_BUILD_NEG_PASS cases=10"

    echo "==> [external-app] Verifying scripts/build-macos-app.sh --extra-cxxflags isolation (-std=c++20 -fno-exceptions -fno-rtti)..."
    CXX20_SRC_DIR="$TMP_ROOT/ext_cxx20_srcs"
    mkdir -p "$CXX20_SRC_DIR"

    cat >"$CXX20_SRC_DIR/cxx20_core.cpp" <<'CXX20_CPP_EOF'
#include <array>
#include <span>
#include <type_traits>

#if !defined(__cplusplus) || __cplusplus < 202002L
#error "--extra-cxxflags -std=c++20 was not applied to .cpp unit"
#endif
#if defined(__cpp_exceptions)
#error "--extra-cxxflags -fno-exceptions was not applied to .cpp unit"
#endif
#if defined(__cpp_rtti)
#error "--extra-cxxflags -fno-rtti was not applied to .cpp unit"
#endif

template <typename T>
concept PrismIntegral = std::is_integral_v<T>;

consteval int prism_cxx20_consteval_add(int a, int b) {
  return a + b;
}

template <PrismIntegral T>
static T sum_span(std::span<const T> vals) {
  T total = 0;
  for (T v : vals) total += v;
  return total;
}

extern "C" int acme_cxx20_cpp_check(void) {
  constexpr std::array<int, 3> arr = {prism_cxx20_consteval_add(10, 20), 30, 40};
  return sum_span<int>(arr);
}
CXX20_CPP_EOF

    cat >"$CXX20_SRC_DIR/cxx20_objc.mm" <<'CXX20_MM_EOF'
#import <Foundation/Foundation.h>
#include <span>

#if !defined(__cplusplus) || __cplusplus < 202002L
#error "--extra-cxxflags -std=c++20 was not applied to .mm unit"
#endif
#if defined(__cpp_exceptions)
#error "--extra-cxxflags -fno-exceptions was not applied to .mm unit"
#endif
#if defined(__cpp_rtti)
#error "--extra-cxxflags -fno-rtti was not applied to .mm unit"
#endif

extern "C" int acme_cxx20_mm_check(void) {
  @autoreleasepool {
    int vals[2] = {7, 8};
    std::span<const int> sp(vals);
    NSString *s = @"cxx20_mm_ok";
    return ([s length] == 11u) ? (sp[0] + sp[1]) : -1;
  }
}
CXX20_MM_EOF

    cat >"$CXX20_SRC_DIR/pure_c11.c" <<'PURE_C_EOF'
#ifdef __cplusplus
#error "C11 unit must not compile as C++"
#endif
#if !defined(__STDC_VERSION__) || __STDC_VERSION__ < 201112L
#error "C11 unit must retain -std=c11"
#endif
int acme_pure_c11_check(void) {
  return 55;
}
PURE_C_EOF

    cat >"$CXX20_SRC_DIR/pure_objc_main.m" <<'PURE_M_EOF'
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdlib.h>

#ifdef __cplusplus
#error "ObjC .m unit must not compile as C++"
#endif

extern int acme_cxx20_cpp_check(void);
extern int acme_cxx20_mm_check(void);
extern int acme_pure_c11_check(void);

int main(void) {
  int v_cpp = acme_cxx20_cpp_check();
  int v_mm = acme_cxx20_mm_check();
  int v_c = acme_pure_c11_check();
  if (v_cpp != 100 || v_mm != 15 || v_c != 55) {
    fprintf(stderr, "FAIL[extra-cxxflags]: unexpected values cpp=%d mm=%d c=%d\n", v_cpp, v_mm, v_c);
    return 1;
  }
  printf("EXTERNAL_MACOS_EXTRA_CXXFLAGS_PASS cxx20=1 no_exceptions=1 no_rtti=1 c_isolated=1 m_isolated=1 sum=%d\n",
         v_cpp + v_mm + v_c);
  return 0;
}
PURE_M_EOF

    MACOS_CXX20_OUT="$TMP_ROOT/macos_cxx20_bundle_out"
    BUILD_MACOS_CXX20_LOG="$TMP_ROOT/build_macos_cxx20_app.log"
    TMPDIR="$EXT_TMP_BASE" bash "$ROOT_DIR/scripts/build-macos-app.sh" \
      --app-dir "$APP_DIR" \
      --entry-pkg acme/ext_consumer/entry \
      --init-fn init_external_app \
      --extra-native-src "$CXX20_SRC_DIR/cxx20_core.cpp" \
      --extra-native-src "$CXX20_SRC_DIR/cxx20_objc.mm" \
      --extra-native-src "$CXX20_SRC_DIR/pure_c11.c" \
      --extra-native-src "$CXX20_SRC_DIR/pure_objc_main.m" \
      --extra-cxxflags "-std=c++20" \
      --extra-cxxflags "-fno-exceptions -fno-rtti" \
      --custom-main \
      --app-name "AcmeCxx20App" \
      --bundle-id "com.acme.external.cxx20" \
      --out-dir "$MACOS_CXX20_OUT" | tee "$BUILD_MACOS_CXX20_LOG"

    if ! grep -Fq "MACOS_APP_BUNDLE_OK" "$BUILD_MACOS_CXX20_LOG"; then
      echo "error: build-macos-app.sh with --extra-cxxflags failed" >&2
      exit 1
    fi

    CXX20_EXEC="$MACOS_CXX20_OUT/AcmeCxx20App.app/Contents/MacOS/AcmeCxx20App"
    node -e '
      const { spawnSync } = require("child_process");
      const r = spawnSync(process.argv[1], [], { timeout: 30000, encoding: "utf8" });
      if (r.stdout) process.stdout.write(r.stdout);
      if (r.stderr) process.stderr.write(r.stderr);
      if (r.error || r.status !== 0 || !(r.stdout || "").includes("EXTERNAL_MACOS_EXTRA_CXXFLAGS_PASS")) {
        console.error("error: --extra-cxxflags packaged binary failed");
        process.exit(1);
      }
    ' "$CXX20_EXEC"

    echo "==> [external-app] Verifying scripts/build-macos-host-lib.sh (cold/warm cache, invalidation, --print-cflags/--print-ldflags, headless CLI E2E)..."
    HOST_LIB_CACHE="$TMP_ROOT/host_lib_cache"
    HOST_LIB_OUT_1="$TMP_ROOT/embedder_cli/libprism_macos_host.a"
    HOST_LIB_OUT_2="$TMP_ROOT/embedder_cli/libprism_macos_host_warm.a"

    HOST_LIB_COLD_OUT="$(bash "$ROOT_DIR/scripts/build-macos-host-lib.sh" \
      --out-lib "$HOST_LIB_OUT_1" \
      --cache-dir "$HOST_LIB_CACHE")"
    printf '%s\n' "$HOST_LIB_COLD_OUT"
    if [[ ! "$HOST_LIB_COLD_OUT" =~ ^MACOS_HOST_LIB_OK[[:space:]].*cache=miss[[:space:]]key=([0-9a-f]{64})[[:space:]]objects=13$ ]] ||
       [[ ! -s "$HOST_LIB_OUT_1" ]]; then
      echo "error: cold build-macos-host-lib.sh failed or reported unexpected output: '$HOST_LIB_COLD_OUT'" >&2
      exit 1
    fi
    COLD_KEY="${BASH_REMATCH[1]}"

    HOST_LIB_WARM_OUT="$(bash "$ROOT_DIR/scripts/build-macos-host-lib.sh" \
      --out-lib "$HOST_LIB_OUT_2" \
      --cache-dir "$HOST_LIB_CACHE")"
    printf '%s\n' "$HOST_LIB_WARM_OUT"
    if [[ ! "$HOST_LIB_WARM_OUT" =~ ^MACOS_HOST_LIB_OK[[:space:]].*cache=hit[[:space:]]key=([0-9a-f]{64})[[:space:]]objects=13$ ]] ||
       [[ "${BASH_REMATCH[1]}" != "$COLD_KEY" ]] ||
       ! cmp -s "$HOST_LIB_OUT_1" "$HOST_LIB_OUT_2"; then
      echo "error: warm build-macos-host-lib.sh did not hit cache or archive differed: '$HOST_LIB_WARM_OUT'" >&2
      exit 1
    fi

    HOST_LIB_FORCE_OUT="$(bash "$ROOT_DIR/scripts/build-macos-host-lib.sh" \
      --out-lib "$HOST_LIB_OUT_2" \
      --cache-dir "$HOST_LIB_CACHE" \
      --force)"
    printf '%s\n' "$HOST_LIB_FORCE_OUT"
    if [[ ! "$HOST_LIB_FORCE_OUT" =~ ^MACOS_HOST_LIB_OK[[:space:]].*cache=forced[[:space:]]key=([0-9a-f]{64})[[:space:]]objects=13$ ]] ||
       [[ "${BASH_REMATCH[1]}" != "$COLD_KEY" ]]; then
      echo "error: --force build-macos-host-lib.sh did not rebuild cleanly: '$HOST_LIB_FORCE_OUT'" >&2
      exit 1
    fi

    # Verify header change invalidates the content-addressed cache key on a lightweight shadow prism root.
    SHADOW_PRISM="$TMP_ROOT/shadow_prism"
    SHADOW_CACHE="$TMP_ROOT/shadow_host_lib_cache"
    mkdir -p "$SHADOW_PRISM/platforms/shared" "$SHADOW_PRISM/platforms/macos" "$SHADOW_PRISM/src/spine_native"
    cp "$ROOT_DIR"/platforms/shared/*.c "$ROOT_DIR"/platforms/shared/*.h "$SHADOW_PRISM/platforms/shared/"
    cp "$ROOT_DIR"/platforms/macos/prism_macos_*.m "$ROOT_DIR"/platforms/macos/prism_macos_*.h "$SHADOW_PRISM/platforms/macos/"
    cp "$ROOT_DIR/src/spine_native/spine_abi.h" "$SHADOW_PRISM/src/spine_native/"
    SHADOW_OUT_1="$(bash "$ROOT_DIR/scripts/build-macos-host-lib.sh" \
      --prism-root "$SHADOW_PRISM" \
      --cache-dir "$SHADOW_CACHE" \
      --out-lib "$TMP_ROOT/shadow_host_1.a")"
    if [[ ! "$SHADOW_OUT_1" =~ cache=miss[[:space:]]key=([0-9a-f]{64}) ]]; then
      echo "error: shadow initial host-lib build failed: '$SHADOW_OUT_1'" >&2
      exit 1
    fi
    SHADOW_KEY_1="${BASH_REMATCH[1]}"
    printf '\n/* cache invalidation probe */\n' >>"$SHADOW_PRISM/platforms/macos/prism_macos_video.h"
    SHADOW_OUT_2="$(bash "$ROOT_DIR/scripts/build-macos-host-lib.sh" \
      --prism-root "$SHADOW_PRISM" \
      --cache-dir "$SHADOW_CACHE" \
      --out-lib "$TMP_ROOT/shadow_host_2.a")"
    if [[ ! "$SHADOW_OUT_2" =~ cache=miss[[:space:]]key=([0-9a-f]{64}) ]] ||
       [[ "${BASH_REMATCH[1]}" == "$SHADOW_KEY_1" ]]; then
      echo "error: header modification did not invalidate host-lib cache key: '$SHADOW_OUT_2'" >&2
      exit 1
    fi

    # Verify --print-cflags and --print-ldflags output single-line clean flags and drive an external headless CLI.
    HOST_CFLAGS_STR="$(bash "$ROOT_DIR/scripts/build-macos-host-lib.sh" --print-cflags)"
    HOST_LDFLAGS_STR="$(bash "$ROOT_DIR/scripts/build-macos-host-lib.sh" --print-ldflags)"
    if [[ "$HOST_CFLAGS_STR" != *"-I$ROOT_DIR/platforms/shared"* ||
          "$HOST_CFLAGS_STR" != *"-I$ROOT_DIR/platforms/macos"* ||
          "$HOST_CFLAGS_STR" != *"-I$ROOT_DIR/src/spine_native"* ]]; then
      echo "error: --print-cflags missing expected include paths: '$HOST_CFLAGS_STR'" >&2
      exit 1
    fi
    if [[ "$HOST_LDFLAGS_STR" != *"-framework Metal"* ||
          "$HOST_LDFLAGS_STR" != *"-framework CoreVideo"* ||
          "$HOST_LDFLAGS_STR" != *"-framework IOSurface"* ]]; then
      echo "error: --print-ldflags missing expected frameworks: '$HOST_LDFLAGS_STR'" >&2
      exit 1
    fi

    EMBEDDER_CLI_SRC="$TMP_ROOT/embedder_cli/headless_embedder_cli.mm"
    cat >"$EMBEDDER_CLI_SRC" <<'EMBEDDER_CLI_EOF'
#import <Cocoa/Cocoa.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <vector>

#include "prism_macos_a11y.h"
#include "prism_macos_app.h"
#include "prism_macos_host.h"
#include "prism_macos_menu.h"
#include "prism_macos_text.h"
#include "prism_macos_video.h"
#include "prism_spine_bridge.h"

static void must_cli(int cond, const char *msg) {
  if (!cond) {
    fprintf(stderr, "FAIL[embedder-cli]: %s\n", msg);
    exit(1);
  }
}

static void on_cli_drain(void *user_data, prism_macos_app_t *app) {
  (void)app;
  int32_t *counter = (int32_t *)user_data;
  *counter += 1;
}

int main(void) {
  int32_t drain_ran = 0;
  size_t leaked = 0;
  @autoreleasepool {
    prism_bridge_runtime_init();

    prism_macos_app_config_t app_cfg = prism_macos_app_default_config();
    app_cfg.window_mode = PRISM_MACOS_WINDOW_MODE_HEADLESS;
    app_cfg.enable_split_overlay_plane = 1;
    app_cfg.enable_native_slots = 1;
    prism_macos_app_t *app = prism_macos_app_create(&app_cfg);
    must_cli(app != NULL, "create HEADLESS prism_macos_app_t");

    prism_macos_host_config_t hcfg = prism_macos_host_default_config(PRISM_APP_KIND_CUSTOM);
    hcfg.window_mode = PRISM_MACOS_WINDOW_MODE_HEADLESS;
    hcfg.enable_split_overlay_plane = 1;
    hcfg.enable_native_slots = 1;
    hcfg.use_isolated_pasteboard = 1;
    hcfg.spawn_token = 0xCAFEBABE1234ULL;
    prism_macos_host_t *host = prism_macos_app_create_window(app, &hcfg);
    must_cli(host != NULL, "create HEADLESS window");
    must_cli(prism_macos_host_render_frame(host) == PRISM_OK, "render Frame 0");

    /* Verify BT.601 pure green NV12 submission via host static library. */
    const int32_t fw = 32;
    const int32_t fh = 32;
    /* BT.601 limited range pure green (0,255,0): Y=145, Cb=54, Cr=34 */
    std::vector<uint8_t> y_plane((size_t)(fw * fh), 145U);
    std::vector<uint8_t> uv_plane((size_t)(fw * (fh / 2)), 0U);
    for (size_t i = 0; i < uv_plane.size(); i += 2) {
      uv_plane[i] = 54U;
      uv_plane[i + 1] = 34U;
    }
    must_cli(prism_macos_host_submit_video_nv12_with_matrix(
                 host, 1, fw, fh, y_plane.data(), fw, uv_plane.data(), fw, 0,
                 PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601) == PRISM_OK,
             "submit BT.601 NV12 frame");
    prism_macos_video_slot_info_t vinfo;
    memset(&vinfo, 0, sizeof(vinfo));
    must_cli(prism_macos_host_get_video_slot_info(host, 1, &vinfo) == PRISM_OK,
             "get video slot info");
    must_cli(vinfo.active == 1 && vinfo.color_matrix == PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601,
             "video slot active with BT.601 matrix");
    if (vinfo.using_metal == 1 && vinfo.render_width > 0 && vinfo.render_height > 0) {
      std::vector<uint8_t> vrgba((size_t)vinfo.render_width * (size_t)vinfo.render_height * 4U, 0U);
      int32_t rw = 0, rh = 0;
      must_cli(prism_macos_host_read_video_slot_pixels(
                   host, 1, vrgba.data(), vrgba.size(), &rw, &rh) == PRISM_OK,
               "read Metal BT.601 pixels");
      size_t center = ((size_t)(rh / 2) * (size_t)rw + (size_t)(rw / 2)) * 4U;
      must_cli(vrgba[center + 0] <= 10U && vrgba[center + 1] >= 245U && vrgba[center + 2] <= 10U,
               "BT.601 green pixel accurate");
    }

    must_cli(prism_macos_app_schedule_external_drain(app, on_cli_drain, &drain_ran) == PRISM_OK,
             "schedule external drain");
    int32_t rendered = 0;
    must_cli(prism_macos_app_pump_once(app, 5, &rendered) == PRISM_OK, "pump_once");
    must_cli(drain_ran == 1, "external drain executed once");
    must_cli(prism_macos_host_clear_video_slot(host, 1) == PRISM_OK, "clear video slot");

    leaked = prism_macos_app_destroy(app);
  }

  must_cli(leaked == 0, "text pool leaked == 0");
  must_cli(prism_macos_app_global_live_count() == 0, "app_live == 0");
  must_cli(prism_macos_video_global_slot_live_count() == 0, "video_slots_live == 0");
  must_cli(prism_macos_video_global_pool_live_count() == 0, "video_pools_live == 0");
  must_cli(prism_macos_video_global_buffer_live_count() == 0, "video_buffers_live == 0");
  must_cli(prism_macos_text_global_live_count() == 0, "ct_live == 0");
  must_cli(prism_macos_menu_live_object_count() == 0, "menu_live == 0");
  must_cli(prism_macos_a11y_live_element_count() == 0, "a11y_live == 0");
  must_cli(prism_macos_host_global_image_live_count() == 0, "image_live == 0");
  must_cli(prism_macos_host_global_cg_image_live_count() == 0, "cg_image_live == 0");
  must_cli(prism_bridge_window_active_count() == 0, "active_windows == 0");
  must_cli(prism_bridge_runtime_is_clean() == 1, "runtime_clean == 1");
  prism_bridge_rc_stats_t rc = prism_bridge_get_rc_stats();
  must_cli(rc.moonbit_init_calls == 1, "moonbit_init_calls == 1");
  must_cli(rc.live_bytes_count == 0 && rc.bytes_alloc_count == rc.bytes_decref_count,
           "bytes_rc balanced");

  printf("EXTERNAL_EMBEDDER_HOST_LIB_CLI_PASS drain=%d bt601=1 app_live=0 video_live=0 moonbit_init=1 bytes_rc=%lld/%lld runtime_clean=1\n",
         drain_ran,
         (long long)rc.bytes_alloc_count,
         (long long)rc.bytes_decref_count);
  return 0;
}
EMBEDDER_CLI_EOF

    EMBEDDER_CLI_BIN="$TMP_ROOT/embedder_cli/headless_embedder_cli"
    # shellcheck disable=SC2086
    eval "clang++ -std=c++20 -fno-exceptions -fno-rtti -fobjc-arc -O2 -Wall -Wextra -Werror \
      $HOST_CFLAGS_STR \
      \"$EMBEDDER_CLI_SRC\" \
      \"$HOST_LIB_OUT_1\" \
      \"$WRAP_ARCHIVE\" \
      $HOST_LDFLAGS_STR \
      -o \"$EMBEDDER_CLI_BIN\""

    node -e '
      const { spawnSync } = require("child_process");
      const r = spawnSync(process.argv[1], [], { timeout: 30000, encoding: "utf8" });
      if (r.stdout) process.stdout.write(r.stdout);
      if (r.stderr) process.stderr.write(r.stderr);
      if (r.error || r.status !== 0 || !(r.stdout || "").includes("EXTERNAL_EMBEDDER_HOST_LIB_CLI_PASS")) {
        console.error("error: external embedder headless CLI failed");
        process.exit(1);
      }
    ' "$EMBEDDER_CLI_BIN"

    expect_host_lib_fail() {
      local label="$1"
      local expected_msg="$2"
      shift 2
      local neg_log="$TMP_ROOT/neg_hostlib_${label}.log"
      set +e
      bash "$ROOT_DIR/scripts/build-macos-host-lib.sh" "$@" >"$neg_log" 2>&1
      local rc=$?
      set -e
      if [[ "$rc" -eq 0 ]]; then
        echo "error: host-lib negative test '${label}' unexpectedly succeeded" >&2
        cat "$neg_log" >&2 || true
        exit 1
      fi
      if ! grep -Fq -- "$expected_msg" "$neg_log"; then
        echo "error: host-lib negative test '${label}' exited $rc without expected message '${expected_msg}'" >&2
        cat "$neg_log" >&2 || true
        exit 1
      fi
      echo "  [neg-ok] host_lib:${label} (exit=${rc})"
    }

    expect_host_lib_fail "no_action" "specify one of --out-lib"
    expect_host_lib_fail "mutually_exclusive" "mutually exclusive" --print-cflags --print-ldflags
    expect_host_lib_fail "unknown_option" "unknown option" --bogus-flag
    expect_host_lib_fail "out_lib_is_dir" "must be a file, not a directory" --out-lib "$TMP_ROOT"
    echo "EXTERNAL_MACOS_HOST_LIB_PASS cold_hit_force_invalidate=1 neg_cases=4"
  fi
fi

echo "EXTERNAL_APP_INTEGRATION_PASS os=$HOST_OS $WRAP_AUDIT extra_exports=$EXTRA_AUDIT"
