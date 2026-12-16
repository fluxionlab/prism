#!/usr/bin/env node
/**
 * Executable reference oracle for R-01 / R-02 (C-01):
 * Verifies zero view-builder `ignore(...)` boilerplate across:
 *   - src/app/workspace.mbt
 *   - README.mbt.md (mbt code fences; must also match src/README.mbt.md)
 *   - scripts/verify-clean-clone.sh (embedded custom_app_root MoonBit heredoc)
 *
 * Population derivation (structural authority, never hand-maintained):
 *   Reads `src/app/pkg.generated.mbti` and extracts every top-level `pub fn`
 *   whose return type is a view builder or mounted widget handle (`BoxBuilder`,
 *   `TextBuilder`, `ButtonBuilder`, `MountedTextEditor`, `MountedDropZone`,
 *   `@widgets.SplitPane`, `@widgets.ScrollView`, `@virtual.VirtualList`,
 *   `@virtual.VirtualTable`, `@virtual.VirtualTree`, `@shell.MenuBar`).
 *
 * Unknown-is-failure rule:
 *   Every `ignore(...)` call in target MoonBit code is parsed with balanced
 *   parentheses and classified into:
 *     - VIOLATION: builder call in workspace.mbt, or ANY ignore(...) in
 *       README.mbt.md / scripts/verify-clean-clone.sh;
 *     - ALLOWED_LOW_LEVEL: non-builder low-level engine / widget method call
 *       in workspace.mbt matching an explicit known receiver family;
 *     - UNKNOWN: any unrecognized `ignore(...)` expression (fails non-zero).
 */
import fs from "node:fs";
import path from "node:path";

const rootDir = path.resolve(process.argv[2] || process.cwd());
const mbtiPath = path.join(rootDir, "src", "app", "pkg.generated.mbti");

if (!fs.existsSync(mbtiPath)) {
  console.error(`BUILDER_IGNORE_FAIL missing ${mbtiPath}`);
  process.exit(2);
}

// 1. Derive authoritative view-builder population from src/app/pkg.generated.mbti:
//    Every top-level `pub fn` taking `ViewCtx` as its first parameter and returning a non-Unit builder/handle/Result.
const mbtiLines = fs.readFileSync(mbtiPath, "utf8").split(/\r?\n/);
const builderNames = new Set();
for (const line of mbtiLines) {
  const m = line.match(/^pub fn(?:\[[^\]]+\])?\s+([a-z][A-Za-z0-9_]*)\(\s*ViewCtx\b.*->\s*(.+)$/);
  if (!m) continue;
  const ret = m[2].trim();
  if (ret !== "Unit") {
    builderNames.add(m[1]);
  }
}

if (builderNames.size === 0) {
  console.error("BUILDER_IGNORE_FAIL failed to derive any view builders from src/app/pkg.generated.mbti");
  process.exit(2);
}

const sortedBuilders = [...builderNames].sort();
const builderCallRe = new RegExp(
  `^(?:@[A-Za-z0-9_]+\\.)?(?:${sortedBuilders.join("|")})\\s*\\(`
);

// Known low-level non-builder receiver families allowed inside workspace.mbt
const allowedLowLevelRe = new RegExp(
  "^(?:" +
    [
      "(?:scene|layout|focus|a11y|menu_bar|cursors|router|drop_router|core|overlay_layer|root_owner)\\.[A-Za-z0-9_]+\\s*\\(",
      "(?:t|sv|tb|sp|m|d|tip|ed|editor|tree|table|split|context_menu)\\.[A-Za-z0-9_]+\\s*\\(",
      "@delta\\.autorun(?:_with_options)?\\s*\\(",
      "@[A-Za-z0-9_]+\\.[A-Z][A-Za-z0-9_]*::(?:try_new|new)\\s*\\(",
    ].join("|") +
    ")"
);

function stripLineComments(code) {
  // Replace // comments (outside string literals) with spaces, preserving line numbers
  let out = "";
  let inStr = false;
  let esc = false;
  for (let i = 0; i < code.length; i++) {
    const ch = code[i];
    if (inStr) {
      out += ch;
      if (esc) {
        esc = false;
      } else if (ch === "\\") {
        esc = true;
      } else if (ch === '"') {
        inStr = false;
      }
      continue;
    }
    if (ch === '"') {
      inStr = true;
      out += ch;
      continue;
    }
    if (ch === "/" && code[i + 1] === "/") {
      while (i < code.length && code[i] !== "\n") {
        out += " ";
        i++;
      }
      if (i < code.length) out += "\n";
      continue;
    }
    out += ch;
  }
  return out;
}

function extractMbtBlocksFromMarkdown(md) {
  const lines = md.split(/\r?\n/);
  const blocks = [];
  let inMbt = false;
  let startLine = 0;
  let buf = [];
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    if (!inMbt && /^\s*```mbt\b/.test(line)) {
      inMbt = true;
      startLine = i + 2;
      buf = [];
      continue;
    }
    if (inMbt && /^\s*```\s*$/.test(line)) {
      blocks.push({ startLine, code: buf.join("\n") });
      inMbt = false;
      continue;
    }
    if (inMbt) buf.push(line);
  }
  return blocks;
}

function extractMbtHeredocFromVerifyCleanClone(sh) {
  const lines = sh.split(/\r?\n/);
  const blocks = [];
  let inDoc = false;
  let startLine = 0;
  let buf = [];
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    if (!inDoc && /<<'MBT_EOF'/.test(line)) {
      inDoc = true;
      startLine = i + 2;
      buf = [];
      continue;
    }
    if (inDoc && line.trim() === "MBT_EOF") {
      blocks.push({ startLine, code: buf.join("\n") });
      inDoc = false;
      continue;
    }
    if (inDoc) buf.push(line);
  }
  return blocks;
}

function findIgnoreCalls(code, baseLine) {
  const clean = stripLineComments(code);
  const results = [];
  const re = /\bignore\s*\(/g;
  let m;
  while ((m = re.exec(clean)) !== null) {
    const openIdx = clean.indexOf("(", m.index);
    let depth = 0;
    let inStr = false;
    let esc = false;
    let closeIdx = -1;
    for (let i = openIdx; i < clean.length; i++) {
      const ch = clean[i];
      if (inStr) {
        if (esc) esc = false;
        else if (ch === "\\") esc = true;
        else if (ch === '"') inStr = false;
        continue;
      }
      if (ch === '"') {
        inStr = true;
        continue;
      }
      if (ch === "(") depth++;
      else if (ch === ")") {
        depth--;
        if (depth === 0) {
          closeIdx = i;
          break;
        }
      }
    }
    const lineNum = baseLine + clean.slice(0, m.index).split("\n").length - 1;
    const inner = closeIdx > openIdx ? clean.slice(openIdx + 1, closeIdx).trim() : "";
    results.push({ line: lineNum, inner, closed: closeIdx > openIdx });
  }
  return results;
}

const violations = [];
const unknowns = [];
const summary = [];

function auditTarget(relPath, blocks, strictZeroAllIgnores) {
  let builderCount = 0;
  let otherIgnoreCount = 0;
  let allowedCount = 0;
  let unknownCount = 0;
  let dotMountCount = 0;

  if (blocks.length === 0) {
    unknowns.push(`${relPath}: no MoonBit code blocks extracted`);
    unknownCount++;
  }

  for (const blk of blocks) {
    dotMountCount += (blk.code.match(/\.mount\(\)/g) || []).length;
    const calls = findIgnoreCalls(blk.code, blk.startLine);
    for (const c of calls) {
      if (!c.closed) {
        unknowns.push(`${relPath}:${c.line}: unbalanced ignore(...)`);
        unknownCount++;
        continue;
      }
      const head = c.inner.replace(/\s+/g, " ").slice(0, 90);
      if (builderCallRe.test(c.inner)) {
        builderCount++;
        violations.push(`${relPath}:${c.line}: builder ignore(...) -> ${head}`);
      } else if (strictZeroAllIgnores) {
        otherIgnoreCount++;
        violations.push(`${relPath}:${c.line}: non-builder ignore(...) forbidden in public example -> ${head}`);
      } else if (allowedLowLevelRe.test(c.inner)) {
        allowedCount++;
      } else {
        unknownCount++;
        unknowns.push(`${relPath}:${c.line}: unclassified ignore(...) -> ${head}`);
      }
    }
  }

  if (dotMountCount === 0) {
    violations.push(`${relPath}: expected >= 1 '.mount()' terminator, found 0`);
  }

  summary.push(
    `  [${relPath}] builder_ignore=${builderCount} other_forbidden_ignore=${otherIgnoreCount} allowed_low_level=${allowedCount} unknown=${unknownCount} dot_mount=${dotMountCount}`
  );
}

// Check src/README.mbt.md sync
const rootReadme = fs.readFileSync(path.join(rootDir, "README.mbt.md"), "utf8");
const srcReadme = fs.readFileSync(path.join(rootDir, "src", "README.mbt.md"), "utf8");
if (rootReadme !== srcReadme) {
  violations.push("src/README.mbt.md differs from README.mbt.md");
}

const wsSrc = fs.readFileSync(path.join(rootDir, "src", "app", "workspace.mbt"), "utf8");
auditTarget("src/app/workspace.mbt", [{ startLine: 1, code: wsSrc }], false);
auditTarget("README.mbt.md", extractMbtBlocksFromMarkdown(rootReadme), true);
const vccSrc = fs.readFileSync(path.join(rootDir, "scripts", "verify-clean-clone.sh"), "utf8");
auditTarget("scripts/verify-clean-clone.sh", extractMbtHeredocFromVerifyCleanClone(vccSrc), true);

console.log(`BUILDER_POPULATION (${sortedBuilders.length} from src/app/pkg.generated.mbti): ${sortedBuilders.join(", ")}`);
for (const s of summary) console.log(s);

if (violations.length > 0 || unknowns.length > 0) {
  console.log(`BUILDER_IGNORE_FAIL violations=${violations.length} unknown=${unknowns.length}`);
  for (const v of violations) console.log(`  [VIOLATION] ${v}`);
  for (const u of unknowns) console.log(`  [UNKNOWN] ${u}`);
  process.exit(1);
}

console.log(`BUILDER_IGNORE_PASS builders=${sortedBuilders.length} violations=0 unknown=0`);
