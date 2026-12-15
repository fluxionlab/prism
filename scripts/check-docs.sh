#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.moon/bin:$PATH"
if ! command -v node >/dev/null 2>&1 && [[ -d "$HOME/.nvm/versions/node" ]]; then
  LATEST_NODE_DIR="$(find "$HOME/.nvm/versions/node" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1)"
  if [[ -n "$LATEST_NODE_DIR" ]]; then
    export PATH="$LATEST_NODE_DIR/bin:$PATH"
  fi
fi

if ! command -v node >/dev/null 2>&1; then
  echo "error: node is required to run scripts/check-docs.sh" >&2
  exit 1
fi

ROOT_DIR="${PRISM_CHECK_DOCS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

node - "$ROOT_DIR" <<'NODE_EOF'
const fs = require("fs");
const path = require("path");

const rootDir = path.resolve(process.argv[2]);
const errors = [];

const developerDocs = [
  "README.mbt.md",
  "AGENTS.md",
  "docs/agent-project-profile.md",
  "docs/desktop-architecture-overview.md",
];

// 1. Verify README.mbt.md and src/README.mbt.md exist and stay identical.
const rootReadmePath = path.join(rootDir, "README.mbt.md");
const srcReadmePath = path.join(rootDir, "src", "README.mbt.md");
if (!fs.existsSync(rootReadmePath)) {
  errors.push("missing README.mbt.md");
} else if (!fs.existsSync(srcReadmePath)) {
  errors.push("missing src/README.mbt.md");
} else {
  const a = fs.readFileSync(rootReadmePath);
  const b = fs.readFileSync(srcReadmePath);
  if (!a.equals(b)) {
    errors.push("src/README.mbt.md is out of sync with README.mbt.md");
  }
}

// 2. Check all relative Markdown links across developer docs.
function stripCodeFences(markdown) {
  const lines = markdown.split(/\r?\n/);
  const out = [];
  let fence = null;
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const m = line.match(/^\s*(`{3,}|~{3,})/);
    if (m) {
      if (!fence) {
        fence = m[1][0];
      } else if (m[1][0] === fence) {
        fence = null;
      }
      out.push("");
      continue;
    }
    out.push(fence ? "" : line);
  }
  return out;
}

let totalLinksChecked = 0;
for (const relDoc of developerDocs) {
  const fullDoc = path.join(rootDir, relDoc);
  if (!fs.existsSync(fullDoc)) {
    errors.push(`missing required developer doc: ${relDoc}`);
    continue;
  }
  const raw = fs.readFileSync(fullDoc, "utf8");
  const lines = stripCodeFences(raw);
  const linkRe = /!?\[[^\]]*\]\(([^)]+)\)/g;
  for (let i = 0; i < lines.length; i++) {
    let match;
    while ((match = linkRe.exec(lines[i])) !== null) {
      let target = match[1].trim();
      if (target.startsWith("<") && target.endsWith(">")) {
        target = target.slice(1, -1).trim();
      }
      // Strip optional title suffix: (path "title")
      const spaceIdx = target.search(/\s+/);
      if (spaceIdx > 0) {
        target = target.slice(0, spaceIdx);
      }
      if (
        !target ||
        target.startsWith("#") ||
        /^(https?:|mailto:|file:|conversation:)/i.test(target)
      ) {
        continue;
      }
      const cleanTarget = target.split("#")[0].split("?")[0];
      if (!cleanTarget) continue;
      totalLinksChecked++;
      const resolved = path.resolve(path.dirname(fullDoc), cleanTarget);
      if (!fs.existsSync(resolved)) {
        errors.push(`broken relative link in ${relDoc}:${i + 1} -> ${target}`);
      }
    }
  }
}

// 3. Check obsolete skeleton claims in developer docs.
const stalePatterns = [
  { label: "obsolete skeleton claim ('当前为工程骨架')", re: /当前为工程骨架/ },
  { label: "obsolete skeleton claim ('尚无组件协调器')", re: /尚无组件协调器/ },
  {
    label: "obsolete planned hosts claim ('Native macOS and Windows hosts are planned')",
    re: /Native macOS and Windows hosts are planned/i,
  },
];

for (const relDoc of developerDocs) {
  const fullDoc = path.join(rootDir, relDoc);
  if (!fs.existsSync(fullDoc)) continue;
  const lines = fs.readFileSync(fullDoc, "utf8").split(/\r?\n/);
  for (let i = 0; i < lines.length; i++) {
    for (const pat of stalePatterns) {
      if (pat.re.test(lines[i])) {
        errors.push(`${pat.label} found at ${relDoc}:${i + 1}`);
      }
    }
  }
}

// 4. Scan developer docs + src/ + scripts/ + platforms/ + .github/ for hardcoded machine-private paths.
// Patterns are constructed dynamically so this script does not match itself.
const privatePathPatterns = [
  {
    name: "macOS user home path",
    re: new RegExp("/" + "Users/[A-Za-z0-9._-]+/"),
  },
  {
    name: "Linux user home path",
    re: new RegExp("/" + "home/[A-Za-z0-9._-]+/"),
  },
  {
    name: "Windows user home path",
    re: new RegExp("[A-Za-z]:[\\\\/]" + "Users[\\\\/][A-Za-z0-9._-]+[\\\\/]"),
  },
];

const scanRoots = [
  ...developerDocs,
  "src",
  "scripts",
  "platforms",
  ".github",
];

function collectFiles(relEntry, out) {
  const full = path.join(rootDir, relEntry);
  if (!fs.existsSync(full)) return;
  const stat = fs.lstatSync(full);
  if (stat.isSymbolicLink()) return;
  if (stat.isFile()) {
    out.push(relEntry);
    return;
  }
  if (!stat.isDirectory()) return;
  for (const child of fs.readdirSync(full).sort()) {
    if (child === ".git" || child === "_build" || child === ".deps" || child === "node_modules") {
      continue;
    }
    collectFiles(path.join(relEntry, child), out);
  }
}

const filesToScan = [];
for (const entry of scanRoots) {
  collectFiles(entry, filesToScan);
}

let filesScanned = 0;
for (const relFile of filesToScan) {
  const full = path.join(rootDir, relFile);
  const buf = fs.readFileSync(full);
  if (buf.includes(0)) continue; // skip binary files
  filesScanned++;
  const lines = buf.toString("utf8").split(/\r?\n/);
  for (let i = 0; i < lines.length; i++) {
    for (const pat of privatePathPatterns) {
      if (pat.re.test(lines[i])) {
        errors.push(`hardcoded ${pat.name} at ${relFile}:${i + 1}: ${lines[i].trim()}`);
      }
    }
  }
}

// 5. Public facade & .mbti contract checks.
const rootMbtiPath = path.join(rootDir, "src", "pkg.generated.mbti");
if (!fs.existsSync(rootMbtiPath)) {
  errors.push("missing src/pkg.generated.mbti");
} else {
  const pubLines = fs
    .readFileSync(rootMbtiPath, "utf8")
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l.startsWith("pub "));
  if (pubLines.length !== 1 || pubLines[0] !== "pub fn version() -> String") {
    errors.push(
      `src/pkg.generated.mbti must expose only 'pub fn version() -> String', found: ${JSON.stringify(pubLines)}`
    );
  }
}

const rootPkgPath = path.join(rootDir, "src", "moon.pkg");
if (!fs.existsSync(rootPkgPath)) {
  errors.push("missing src/moon.pkg");
} else {
  const pkgSrc = fs.readFileSync(rootPkgPath, "utf8");
  if (/spine_native|_native|\/ffi\b/.test(pkgSrc)) {
    errors.push("src/moon.pkg must never import native-only packages");
  }
}

const appMbtiPath = path.join(rootDir, "src", "app", "pkg.generated.mbti");
if (!fs.existsSync(appMbtiPath)) {
  errors.push("missing src/app/pkg.generated.mbti");
} else {
  const appMbti = fs.readFileSync(appMbtiPath, "utf8");
  const forbiddenHooks = [
    "on_clear_last_node",
    "on_visual_only_trigger",
    "on_probe_step",
    "on_workspace_action",
  ];
  for (const hook of forbiddenHooks) {
    if (appMbti.includes(hook)) {
      errors.push(`leaked internal test hook in src/app/pkg.generated.mbti: ${hook}`);
    }
  }
  const wireOffsetMatches = appMbti
    .split(/\r?\n/)
    .filter((l) => /\bpub const\b.*\b(OFFSET|HEADER_SIZE|MAGIC|WIRE_)\b/.test(l));
  if (wireOffsetMatches.length > 0) {
    errors.push(
      `leaked wire protocol offset constants in src/app/pkg.generated.mbti: ${wireOffsetMatches.join("; ")}`
    );
  }
  const requiredFacadeSymbols = [
    "pub const APP_KIND_CUSTOM : Int32 = 100",
    "pub struct DesktopApp",
    "pub struct WindowConfig",
    "pub fn box(",
    "pub fn text(",
    "pub fn static_text(",
    "pub fn button(",
    "pub fn split_pane(",
    "pub fn scroll_view(",
    "pub fn text_editor(",
    "pub fn[T, K : Hash + Eq] virtual_list(",
    "pub fn[T, K : Hash + Eq] virtual_table(",
    "pub fn[T, K : Hash + Eq] virtual_tree(",
    "pub fn drop_zone(",
    "pub fn menu_bar(",
    "pub fn ViewCtx::register_focus_node(",
    "pub fn ViewCtx::register_shortcut(",
    "pub fn ViewCtx::push_focus_trap(",
    "pub fn ViewCtx::set_menu_bar(",
  ];
  for (const sym of requiredFacadeSymbols) {
    if (!appMbti.includes(sym)) {
      errors.push(`missing required public facade symbol in src/app/pkg.generated.mbti: ${sym}`);
    }
  }
}

if (errors.length > 0) {
  console.error(`DOCS_CHECK_FAIL errors=${errors.length}`);
  for (const err of errors) {
    console.error(`  - ${err}`);
  }
  process.exit(1);
}

console.log(
  `DOCS_CHECK_PASS docs=${developerDocs.length} links=${totalLinksChecked} scanned_files=${filesScanned} root_pub=1 app_leaks=0`
);
NODE_EOF
