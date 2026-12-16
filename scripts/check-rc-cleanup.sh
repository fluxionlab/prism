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
  echo "error: node is required to run scripts/check-rc-cleanup.sh" >&2
  exit 1
fi

ROOT_DIR="${PRISM_CHECK_RC_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

node - "$ROOT_DIR" <<'NODE_EOF'
const fs = require("fs");
const path = require("path");

const rootDir = path.resolve(process.argv[2]);
const srcDir = path.join(rootDir, "src");

if (!fs.existsSync(srcDir)) {
  console.error(`RC_CLEANUP_FAIL missing src directory under ${rootDir}`);
  process.exit(1);
}

// ---------------------------------------------------------------------------
// 1. Collect all non-test MoonBit production files grouped by package dir
// ---------------------------------------------------------------------------
function collectProductionMbtFiles(dir, out = []) {
  for (const name of fs.readdirSync(dir).sort()) {
    if (name === ".git" || name === "_build" || name === ".deps" || name === "node_modules") {
      continue;
    }
    const full = path.join(dir, name);
    const stat = fs.lstatSync(full);
    if (stat.isSymbolicLink()) continue;
    if (stat.isDirectory()) {
      collectProductionMbtFiles(full, out);
    } else if (
      stat.isFile() &&
      name.endsWith(".mbt") &&
      !name.endsWith("_test.mbt") &&
      !name.endsWith("_wbtest.mbt")
    ) {
      out.push(full);
    }
  }
  return out;
}

const prodFiles = collectProductionMbtFiles(srcDir);
const pkgFilesMap = new Map();
for (const f of prodFiles) {
  const pkgDir = path.relative(rootDir, path.dirname(f)).split(path.sep).join("/");
  if (!pkgFilesMap.has(pkgDir)) pkgFilesMap.set(pkgDir, []);
  pkgFilesMap.get(pkgDir).push(f);
}

// ---------------------------------------------------------------------------
// 2. Strip comments & string/char literals (preserving newlines & offsets)
// ---------------------------------------------------------------------------
function stripCommentsAndStrings(src) {
  let out = "";
  const n = src.length;
  let i = 0;
  while (i < n) {
    const ch = src[i];
    const next = i + 1 < n ? src[i + 1] : "";
    // Line comment
    if (ch === "/" && next === "/") {
      while (i < n && src[i] !== "\n") {
        out += " ";
        i++;
      }
      continue;
    }
    // Multiline raw/interpolated string line (#| or $|)
    if ((ch === "#" || ch === "$") && next === "|") {
      while (i < n && src[i] !== "\n") {
        out += " ";
        i++;
      }
      continue;
    }
    // Double-quoted string literal
    if (ch === '"') {
      out += " ";
      i++;
      while (i < n) {
        if (src[i] === "\\" && i + 1 < n) {
          out += src[i + 1] === "\n" ? " \n" : "  ";
          i += 2;
        } else if (src[i] === '"') {
          out += " ";
          i++;
          break;
        } else {
          out += src[i] === "\n" ? "\n" : " ";
          i++;
        }
      }
      continue;
    }
    // Single-quoted char literal
    if (ch === "'") {
      out += " ";
      i++;
      while (i < n) {
        if (src[i] === "\\" && i + 1 < n) {
          out += src[i + 1] === "\n" ? " \n" : "  ";
          i += 2;
        } else if (src[i] === "'") {
          out += " ";
          i++;
          break;
        } else {
          out += src[i] === "\n" ? "\n" : " ";
          i++;
        }
      }
      continue;
    }
    out += ch;
    i++;
  }
  return out;
}

function lineNumberAt(src, idx) {
  let line = 1;
  for (let i = 0; i < idx && i < src.length; i++) {
    if (src[i] === "\n") line++;
  }
  return line;
}

function findMatchingDelim(src, openIdx, openCh, closeCh) {
  let depth = 0;
  for (let i = openIdx; i < src.length; i++) {
    if (src[i] === openCh) depth++;
    else if (src[i] === closeCh) {
      depth--;
      if (depth === 0) return i;
    }
  }
  return -1;
}

// ---------------------------------------------------------------------------
// 3. Parse top-level enums, structs, and functions within each package
// ---------------------------------------------------------------------------
function parseEnumVariants(body) {
  const variants = [];
  let cur = "";
  let paren = 0;
  let bracket = 0;
  let brace = 0;
  const lines = body.split("\n");
  const flush = () => {
    const trimmed = cur.trim();
    cur = "";
    if (!trimmed) return;
    const m = trimmed.match(/^([A-Z][A-Za-z0-9_]*)\b([\s\S]*)$/);
    if (!m) return;
    const name = m[1];
    const rest = m[2].trim();
    variants.push({
      name,
      hasClosure: rest.includes("->"),
      raw: trimmed,
    });
  };
  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed) continue;
    if (paren === 0 && bracket === 0 && brace === 0 && /^[A-Z][A-Za-z0-9_]*\b/.test(trimmed)) {
      flush();
    }
    cur += (cur ? "\n" : "") + trimmed;
    for (const ch of trimmed) {
      if (ch === "(") paren++;
      else if (ch === ")") paren--;
      else if (ch === "[") bracket++;
      else if (ch === "]") bracket--;
      else if (ch === "{") brace++;
      else if (ch === "}") brace--;
    }
  }
  flush();
  return variants;
}

function parseStructFields(body) {
  const fields = [];
  let cur = "";
  let paren = 0;
  let bracket = 0;
  let brace = 0;
  const lines = body.split("\n");
  const fieldStartRe = /^(?:(?:pub(?:\([^)]*\))?|priv)\s+)?(?:mut\s+)?[a-z_][A-Za-z0-9_]*\s*:/;
  const flush = () => {
    const trimmed = cur.trim().replace(/;$/, "").trim();
    cur = "";
    if (!trimmed) return;
    const m = trimmed.match(
      /^(?:(pub(?:\([^)]*\))?|priv)\s+)?(mut\s+)?([a-z_][A-Za-z0-9_]*)\s*:\s*([\s\S]+)$/
    );
    if (!m) return;
    const vis = m[1] || "default";
    const isMut = Boolean(m[2]);
    const name = m[3];
    const rawType = m[4].replace(/\s+/g, " ").trim();
    fields.push({ name, vis, isMut, rawType });
  };
  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed) continue;
    if (paren === 0 && bracket === 0 && brace === 0 && fieldStartRe.test(trimmed)) {
      flush();
    }
    cur += (cur ? " " : "") + trimmed;
    for (const ch of trimmed) {
      if (ch === "(") paren++;
      else if (ch === ")") paren--;
      else if (ch === "[") bracket++;
      else if (ch === "]") bracket--;
      else if (ch === "{") brace++;
      else if (ch === "}") brace--;
    }
  }
  flush();
  return fields;
}

function parseTopLevelDecls(cleanSrc, relFile) {
  const enums = [];
  const structs = [];
  const funcs = [];

  const n = cleanSrc.length;
  let i = 0;
  let braceDepth = 0;

  while (i < n) {
    if (braceDepth === 0) {
      const rest = cleanSrc.slice(i);
      const typeMatch = rest.match(
        /^(?:(?:pub(?:\([^)]*\))?|priv)\s+)?(struct|enum)\s+([A-Z][A-Za-z0-9_]*)(?:\[[^\]]*\])?\s*\{/
      );
      if (typeMatch && (i === 0 || /\s/.test(cleanSrc[i - 1]))) {
        const header = typeMatch[0];
        const visMatch = header.match(/^(pub(?:\([^)]*\))?|priv)\b/);
        const vis = visMatch ? visMatch[1] : "internal";
        const kind = typeMatch[1];
        const name = typeMatch[2];
        const openBraceIdx = i + header.length - 1;
        const closeBraceIdx = findMatchingDelim(cleanSrc, openBraceIdx, "{", "}");
        if (closeBraceIdx < 0) {
          throw new Error(`unbalanced brace in ${relFile} for ${kind} ${name}`);
        }
        const body = cleanSrc.slice(openBraceIdx + 1, closeBraceIdx);
        const line = lineNumberAt(cleanSrc, i);
        if (kind === "enum") {
          enums.push({ file: relFile, line, vis, name, variants: parseEnumVariants(body) });
        } else {
          structs.push({ file: relFile, line, vis, name, fields: parseStructFields(body), rawBody: body });
        }
        i = closeBraceIdx + 1;
        continue;
      }

      const fnMatch = rest.match(
        /^(?:(pub(?:\([^)]*\))?|priv)\s+)?fn(?:\[[^\]]*\])?\s+([A-Za-z0-9_:]+)\s*\(/
      );
      if (fnMatch && (i === 0 || /\s/.test(cleanSrc[i - 1]))) {
        const vis = fnMatch[1] || "internal";
        const name = fnMatch[2];
        const openParenIdx = i + fnMatch[0].length - 1;
        const closeParenIdx = findMatchingDelim(cleanSrc, openParenIdx, "(", ")");
        if (closeParenIdx > 0) {
          const params = cleanSrc.slice(openParenIdx + 1, closeParenIdx);
          // Find opening brace of function body after optional return type / raise clause
          let k = closeParenIdx + 1;
          while (k < n && cleanSrc[k] !== "{" && cleanSrc[k] !== "\n") {
            k++;
          }
          // Return type can span lines until '{'
          let braceIdx = cleanSrc.indexOf("{", closeParenIdx + 1);
          const nextFnIdx = cleanSrc.indexOf("\nfn ", closeParenIdx + 1);
          if (braceIdx > 0 && (nextFnIdx < 0 || braceIdx < nextFnIdx)) {
            const retPart = cleanSrc.slice(closeParenIdx + 1, braceIdx).replace(/\s+/g, " ").trim();
            const closeBraceIdx = findMatchingDelim(cleanSrc, braceIdx, "{", "}");
            if (closeBraceIdx > 0) {
              const body = cleanSrc.slice(braceIdx + 1, closeBraceIdx);
              funcs.push({
                file: relFile,
                line: lineNumberAt(cleanSrc, i),
                vis,
                name,
                params: params.replace(/\s+/g, " ").trim(),
                retType: retPart,
                body,
              });
              i = closeBraceIdx + 1;
              continue;
            }
          }
        }
      }
    }

    const ch = cleanSrc[i];
    if (ch === "{") braceDepth++;
    else if (ch === "}") braceDepth = Math.max(0, braceDepth - 1);
    i++;
  }

  return { enums, structs, funcs };
}

function extractOnCleanupBodies(fnBody) {
  const bodies = [];
  const re = /\.on_cleanup\s*\(/g;
  let m;
  while ((m = re.exec(fnBody)) !== null) {
    const openIdx = m.index + m[0].length - 1;
    const closeIdx = findMatchingDelim(fnBody, openIdx, "(", ")");
    if (closeIdx > openIdx) {
      bodies.push(fnBody.slice(openIdx + 1, closeIdx));
    }
  }
  return bodies;
}

// Extract field -> localVar bindings from struct literals inside a function body
// (e.g., `content_fn: content_fn_ref` or shorthand `content_fn,`).
function extractStructFieldBindings(fnBody, fieldNames) {
  const bindings = new Map();
  for (const f of fieldNames) {
    bindings.set(f, new Set([f]));
    const explicitRe = new RegExp(`\\b${f}\\s*:\\s*([a-z_][A-Za-z0-9_]*)\\b`, "g");
    let m;
    while ((m = explicitRe.exec(fnBody)) !== null) {
      bindings.get(f).add(m[1]);
    }
  }
  return bindings;
}

function isCollectionType(rawType) {
  return /^(?:Map|Array|SlotPool)\[/.test(rawType);
}

function isRefType(rawType) {
  return /^Ref\[/.test(rawType);
}

function isMutableOrContainerField(field) {
  return field.isMut || isRefType(field.rawType) || isCollectionType(field.rawType);
}

function makeTypeNameRe(typeName) {
  const escaped = typeName.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  return new RegExp(`(?:^|[^A-Za-z0-9_@.])${escaped}(?=$|[^A-Za-z0-9_])`);
}

// Verify whether `code` explicitly clears `field` (via direct field access or bound Ref/collection var)
function isFieldClearedInCode(code, field, boundVars, closureEnums, ownerCoreFieldNames) {
  const fname = field.name;
  const rawType = field.rawType;
  const isCol = isCollectionType(rawType);
  const isRef = isRefType(rawType);

  // Check if field holds a closure-bearing enum
  let referencedEnum = null;
  for (const [ename, einfo] of closureEnums.entries()) {
    if (makeTypeNameRe(ename).test(rawType)) {
      referencedEnum = einfo;
      break;
    }
  }

  const varsToCheck = new Set(boundVars ? [...boundVars] : [fname]);

  // 1. Collection field: `.clear()`
  if (isCol) {
    const dotClearRe = new RegExp(`\\.${fname}\\s*\\.\\s*clear\\s*\\(`);
    if (dotClearRe.test(code)) return true;
    for (const v of varsToCheck) {
      const varClearRe = new RegExp(`\\b${v}\\s*\\.\\s*clear\\s*\\(`);
      if (varClearRe.test(code)) return true;
    }
    return false;
  }

  // 2. Closure-bearing enum field (Ref[Enum] or mut Enum or Enum?):
  //    Must be reset to None (if Option) or to a verified NON-closure variant of that enum.
  if (referencedEnum) {
    const nonClosureVariants = referencedEnum.variants
      .filter((v) => !v.hasClosure)
      .map((v) => v.name);
    const optionalEnum = /\?\s*\]?$|\?$/.test(rawType);

    if (optionalEnum) {
      if (isRef) {
        if (new RegExp(`\\.${fname}\\s*\\.\\s*val\\s*=\\s*None\\b`).test(code)) return true;
        for (const v of varsToCheck) {
          if (new RegExp(`\\b${v}\\s*\\.\\s*val\\s*=\\s*None\\b`).test(code)) return true;
        }
      } else if (field.isMut) {
        if (new RegExp(`\\.${fname}\\s*=\\s*None\\b`).test(code)) return true;
      }
    }

    if (nonClosureVariants.length > 0) {
      const variantAlternation = nonClosureVariants.join("|");
      const rhsPattern = `(?:${referencedEnum.name}\\s*::\\s*)?(?:${variantAlternation})\\b`;
      if (isRef) {
        if (new RegExp(`\\.${fname}\\s*\\.\\s*val\\s*=\\s*${rhsPattern}`).test(code)) return true;
        for (const v of varsToCheck) {
          if (new RegExp(`\\b${v}\\s*\\.\\s*val\\s*=\\s*${rhsPattern}`).test(code)) return true;
        }
      } else if (field.isMut) {
        if (new RegExp(`\\.${fname}\\s*=\\s*${rhsPattern}`).test(code)) return true;
      }
    }
    return false;
  }

  // 3. Direct Ref[(... -> ...)?] field: `.val = None`
  if (isRef) {
    if (!/\?\s*\]$/.test(rawType)) {
      // Non-optional Ref[() -> T] cannot be cleared to None
      return false;
    }
    if (new RegExp(`\\.${fname}\\s*\\.\\s*val\\s*=\\s*None\\b`).test(code)) return true;
    for (const v of varsToCheck) {
      if (new RegExp(`\\b${v}\\s*\\.\\s*val\\s*=\\s*None\\b`).test(code)) return true;
    }
    return false;
  }

  // 4. Direct mutable optional closure field (`mut f : (... -> ...)?`): `.f = None`
  if (field.isMut && /\?$/.test(rawType)) {
    if (new RegExp(`\\.${fname}\\s*=\\s*None\\b`).test(code)) return true;
    for (const ownerField of ownerCoreFieldNames || []) {
      if (new RegExp(`\\.${ownerField}\\s*\\.\\s*${fname}\\s*=\\s*None\\b`).test(code)) return true;
    }
    return false;
  }

  // 5. Immutable bare closure field cannot be cleared in-place
  return false;
}

// ---------------------------------------------------------------------------
// 4. Analyze all packages structurally (zero hardcoded struct whitelists)
// ---------------------------------------------------------------------------
const violations = [];
const unknowns = [];
const auditedRecords = [];
let totalClosureEnums = 0;

// Pre-parse all packages so cross-package `pub` closure-bearing enums are also tracked
const parsedPackages = new Map();
const publicClosureEnums = new Map(); // `@pkgName.EnumName` -> enumDecl

for (const [pkgDir, files] of [...pkgFilesMap.entries()].sort()) {
  const pkgEnums = [];
  const pkgStructs = [];
  const pkgFuncs = [];
  const pkgCleanSrcs = [];

  for (const fullFile of files) {
    const relFile = path.relative(rootDir, fullFile).split(path.sep).join("/");
    const rawSrc = fs.readFileSync(fullFile, "utf8");
    const cleanSrc = stripCommentsAndStrings(rawSrc);
    const parsed = parseTopLevelDecls(cleanSrc, relFile);
    pkgEnums.push(...parsed.enums);
    pkgStructs.push(...parsed.structs);
    pkgFuncs.push(...parsed.funcs);
    pkgCleanSrcs.push(cleanSrc);
  }

  const pkgShortName = path.basename(pkgDir);
  for (const e of pkgEnums) {
    if (e.variants.some((v) => v.hasClosure)) {
      totalClosureEnums++;
      if (e.vis.startsWith("pub")) {
        publicClosureEnums.set(`@${pkgShortName}.${e.name}`, e);
      }
    }
  }

  parsedPackages.set(pkgDir, { pkgEnums, pkgStructs, pkgFuncs, pkgCleanSrcs });
}

for (const [pkgDir, pkgData] of [...parsedPackages.entries()].sort()) {
  const { pkgEnums, pkgStructs, pkgFuncs, pkgCleanSrcs } = pkgData;

  // 4a. Identify closure-bearing enums visible in this package (local + cross-package pub)
  const closureEnums = new Map();
  for (const e of pkgEnums) {
    if (e.variants.some((v) => v.hasClosure)) {
      closureEnums.set(e.name, e);
    }
  }
  for (const [qualName, e] of publicClosureEnums.entries()) {
    closureEnums.set(qualName, e);
  }

  const structByName = new Map(pkgStructs.map((s) => [s.name, s]));

  // 4b. Identify structs with direct closure or closure-enum fields
  const directClosureStructs = new Set();
  const structDirectFields = new Map();

  for (const s of pkgStructs) {
    const cfields = [];
    for (const f of s.fields) {
      const hasDirectArrow = f.rawType.includes("->");
      let hasClosureEnum = false;
      for (const ename of closureEnums.keys()) {
        if (makeTypeNameRe(ename).test(f.rawType)) {
          hasClosureEnum = true;
          break;
        }
      }
      if (hasDirectArrow || hasClosureEnum) {
        cfields.push({ field: f, kind: hasDirectArrow ? "direct-closure" : "closure-enum" });
      }
    }
    if (cfields.length > 0) {
      directClosureStructs.add(s.name);
      structDirectFields.set(s.name, cfields);
    }
  }

  // 4c. Map which structs hold collections (`Array[E]`, `Map[_, E]`, `SlotPool[E]`)
  //     of passive `priv struct` closure-entry records (e.g. HookEntry, KeyListenerEntry,
  //     DropTargetEntry). Shared subsystem references (e.g. `core : AppCore`) are audited
  //     directly as subsystem containers rather than collection entries.
  const entryOwners = new Map();
  const containerEntryFields = new Map(); // ownerStructName -> Array<{ field, entryStructName }>

  for (const s of pkgStructs) {
    for (const f of s.fields) {
      if (!isCollectionType(f.rawType)) continue;
      for (const targetName of directClosureStructs) {
        if (targetName === s.name) continue;
        const target = structByName.get(targetName);
        if (!target || target.vis !== "priv") continue;
        if (new RegExp(`\\b${targetName}\\b`).test(f.rawType)) {
          if (!entryOwners.has(targetName)) entryOwners.set(targetName, []);
          entryOwners.get(targetName).push({ ownerStruct: s.name, ownerField: f });
          if (!containerEntryFields.has(s.name)) containerEntryFields.set(s.name, []);
          containerEntryFields.get(s.name).push({ field: f, entryStructName: targetName });
        }
      }
    }
  }

  // Also map struct -> parent structs holding it directly (e.g. AppSession holds AppCore in `core`)
  const directHolderMap = new Map(); // childStructName -> Array<{ holderName, fieldName }>
  for (const s of pkgStructs) {
    for (const f of s.fields) {
      for (const other of pkgStructs) {
        if (other.name === s.name) continue;
        if (new RegExp(`\\b${other.name}\\b`).test(f.rawType)) {
          if (!directHolderMap.has(other.name)) directHolderMap.set(other.name, []);
          directHolderMap.get(other.name).push({ holderName: s.name, fieldName: f.name });
        }
      }
    }
  }

  // All structs that must be audited in this package:
  // every struct with direct closure/enum fields OR holding priv closure-entry collections.
  const auditStructNames = new Set([
    ...directClosureStructs,
    ...containerEntryFields.keys(),
  ]);

  // Helper: find functions belonging to struct S (methods `S::...` or constructors returning `S`)
  function functionsForStruct(sName) {
    const sRe = new RegExp(`\\b${sName}\\b`);
    const matched = [];
    for (const fn of pkgFuncs) {
      if (fn.name.startsWith(`${sName}::`)) {
        matched.push(fn);
      } else if (!fn.name.includes("::") && sRe.test(fn.retType)) {
        matched.push(fn);
      }
    }
    return matched;
  }

  // Helper: find teardown methods (`dispose`, `destroy_wire`, `clear_roots`) for struct S
  // (including direct holder's `destroy_wire`/`dispose` when S is a `priv struct` component like AppCore)
  function teardownMethodsForStruct(sName) {
    const s = structByName.get(sName);
    const result = [];
    for (const fn of pkgFuncs) {
      if (
        fn.name === `${sName}::dispose` ||
        fn.name === `${sName}::destroy_wire` ||
        fn.name === `${sName}::clear_roots`
      ) {
        result.push({ fn, viaField: null });
      }
    }
    if (s && s.vis === "priv") {
      const holders = directHolderMap.get(sName) || [];
      for (const h of holders) {
        for (const fn of pkgFuncs) {
          if (
            fn.name === `${h.holderName}::dispose` ||
            fn.name === `${h.holderName}::destroy_wire`
          ) {
            result.push({ fn, viaField: h.fieldName });
          }
        }
      }
    }
    return result;
  }

  // Helper: determine if struct S is scope-owned (holds an OwnerScope field)
  function hasOwnerScopeField(s) {
    return s.fields.some((f) => /\bOwnerScope\b/.test(f.rawType));
  }

  // Helper: determine if struct S owns a root @delta.Runtime (constructs Runtime::new and has no OwnerScope)
  function ownsRootDeltaRuntime(s) {
    if (hasOwnerScopeField(s)) return false;
    const hasRtField = s.fields.some((f) => /\bRuntime\b/.test(f.rawType));
    if (!hasRtField) return false;
    const fns = functionsForStruct(s.name);
    return fns.some((fn) => /Runtime::new\s*\(/.test(fn.body));
  }

  // Helper: check if priv struct S is ephemeral local-only (not stored in any struct field,
  // not referenced in any top-level `let`, and never mentioned in any pub fn signature)
  function isEphemeralLocalOnly(s) {
    if (s.vis !== "priv") return false;
    const sRe = new RegExp(`\\b${s.name}\\b`);
    for (const other of pkgStructs) {
      if (other.fields.some((f) => sRe.test(f.rawType))) return false;
    }
    for (const fn of pkgFuncs) {
      if (fn.vis.startsWith("pub") && (sRe.test(fn.params) || sRe.test(fn.retType))) {
        return false;
      }
    }
    const topLetRe = new RegExp(`^(?:(?:pub(?:\\([^)]*\\))?|priv)\\s+)?let\\b[^\\n]*\\b${s.name}\\b`, "m");
    for (const src of pkgCleanSrcs) {
      if (topLetRe.test(src)) return false;
    }
    return true;
  }

  // First pass: evaluate non-entry structs (scope-owned and subsystem/manager containers)
  const containerFieldVerified = new Map(); // `${structName}.${fieldName}` -> boolean
  const deferredEntries = [];

  for (const sName of [...auditStructNames].sort()) {
    const s = structByName.get(sName);
    const directEntries = structDirectFields.get(sName) || [];
    const entryCols = containerEntryFields.get(sName) || [];

    // Check if this is a priv container-owned entry struct (defer until containers verified)
    if (
      s.vis === "priv" &&
      entryOwners.has(sName) &&
      !hasOwnerScopeField(s) &&
      entryCols.length === 0
    ) {
      deferredEntries.push(s);
      continue;
    }

    // Check if this is a priv ephemeral local-only value struct (e.g. MatchedShortcut)
    if (isEphemeralLocalOnly(s)) {
      auditedRecords.push({
        pkgDir,
        file: s.file,
        line: s.line,
        name: s.name,
        category: "ephemeral-local-only",
        fields: directEntries.map((d) => d.field.name),
      });
      continue;
    }

    // Combine all fields of `s` that require cleanup verification
    const fieldsToVerify = new Map();
    for (const d of directEntries) {
      fieldsToVerify.set(d.field.name, d.field);
    }
    for (const c of entryCols) {
      fieldsToVerify.set(c.field.name, c.field);
    }
    const allFieldNames = [...fieldsToVerify.keys()];
    const sFuncs = functionsForStruct(sName);
    const scopeOwned = hasOwnerScopeField(s);
    const rootRuntimeOwner = ownsRootDeltaRuntime(s);

    if (scopeOwned) {
      // Scope-owned widget / builder: EVERY closure/enum/collection field MUST be cleared
      // inside an `.on_cleanup(...)` callback body in a function associated with `sName`.
      const uncleared = [];
      for (const [fname, field] of fieldsToVerify.entries()) {
        let clearedInOnCleanup = false;
        if (isMutableOrContainerField(field)) {
          for (const fn of sFuncs) {
            const cleanupBodies = extractOnCleanupBodies(fn.body);
            if (cleanupBodies.length === 0) continue;
            const bindings = extractStructFieldBindings(fn.body, allFieldNames);
            const boundVars = bindings.get(fname);
            for (const cbBody of cleanupBodies) {
              if (isFieldClearedInCode(cbBody, field, boundVars, closureEnums, null)) {
                clearedInOnCleanup = true;
                break;
              }
            }
            if (clearedInOnCleanup) break;
          }
        }
        containerFieldVerified.set(`${sName}.${fname}`, clearedInOnCleanup);
        if (!clearedInOnCleanup) {
          uncleared.push(`${fname} : ${field.rawType}`);
        }
      }

      if (uncleared.length > 0) {
        violations.push(
          `${s.file}:${s.line} ${s.name} (scope-owned): uncleared closure slot(s) in OwnerScope::on_cleanup -> [${uncleared.join("; ")}]`
        );
      } else {
        auditedRecords.push({
          pkgDir,
          file: s.file,
          line: s.line,
          name: s.name,
          category: "scope-on-cleanup",
          fields: allFieldNames,
        });
      }
    } else {
      // Non-scope-owned struct: must have explicit teardown (`dispose` / `destroy_wire`,
      // or `clear_roots` ONLY for a `@delta.Runtime` root owner) clearing EVERY field;
      // otherwise classify as UNKNOWN -> FAIL.
      const teardowns = teardownMethodsForStruct(sName).filter(({ fn }) => {
        if (fn.name.endsWith("::clear_roots")) {
          return rootRuntimeOwner;
        }
        return true;
      });

      if (teardowns.length === 0) {
        for (const fname of allFieldNames) {
          containerFieldVerified.set(`${sName}.${fname}`, false);
        }
        unknowns.push(
          `${s.file}:${s.line} ${s.name}: unknown cleanup lifecycle (no OwnerScope::on_cleanup and no dispose/destroy_wire teardown) for closure field(s) [${allFieldNames.join(", ")}]`
        );
        continue;
      }

      const uncleared = [];
      for (const [fname, field] of fieldsToVerify.entries()) {
        let cleared = false;
        if (isMutableOrContainerField(field)) {
          for (const { fn, viaField } of teardowns) {
            const ownerFields = viaField ? [viaField] : [];
            if (isFieldClearedInCode(fn.body, field, null, closureEnums, ownerFields)) {
              cleared = true;
              break;
            }
          }
        }
        containerFieldVerified.set(`${sName}.${fname}`, cleared);
        if (!cleared) {
          uncleared.push(`${fname} : ${field.rawType}`);
        }
      }

      if (uncleared.length > 0) {
        violations.push(
          `${s.file}:${s.line} ${s.name} (container/subsystem): uncleared closure slot(s) in teardown -> [${uncleared.join("; ")}]`
        );
      } else {
        auditedRecords.push({
          pkgDir,
          file: s.file,
          line: s.line,
          name: s.name,
          category: rootRuntimeOwner ? "runtime-registry-teardown" : "subsystem-dispose",
          fields: allFieldNames,
        });
      }
    }
  }

  // Second pass: verify deferred priv container-owned entry structs
  for (const s of deferredEntries) {
    const owners = entryOwners.get(s.name) || [];
    const failedOwners = [];
    for (const o of owners) {
      const key = `${o.ownerStruct}.${o.ownerField.name}`;
      if (!containerFieldVerified.get(key)) {
        failedOwners.push(key);
      }
    }
    if (owners.length === 0) {
      unknowns.push(
        `${s.file}:${s.line} ${s.name}: unknown entry struct with no owning container`
      );
    } else if (failedOwners.length > 0) {
      violations.push(
        `${s.file}:${s.line} ${s.name} (entry-struct): owning container field(s) not verified cleared -> [${failedOwners.join(", ")}]`
      );
    } else {
      auditedRecords.push({
        pkgDir,
        file: s.file,
        line: s.line,
        name: s.name,
        category: "container-owned-entry",
        fields: owners.map((o) => `${o.ownerStruct}.${o.ownerField.name}`),
      });
    }
  }
}

// ---------------------------------------------------------------------------
// 5. Report results (unknown => fail, violations => fail)
// ---------------------------------------------------------------------------
if (violations.length > 0 || unknowns.length > 0) {
  console.error(
    `RC_CLEANUP_FAIL audited_structs=${auditedRecords.length + violations.length + unknowns.length} closure_enums=${totalClosureEnums} violations=${violations.length} unknown=${unknowns.length}`
  );
  for (const v of violations) {
    console.error(`  [VIOLATION] ${v}`);
  }
  for (const u of unknowns) {
    console.error(`  [UNKNOWN] ${u}`);
  }
  process.exit(1);
}

console.log(
  `RC_CLEANUP_PASS files=${prodFiles.length} audited_structs=${auditedRecords.length} closure_enums=${totalClosureEnums} violations=0 unknown=0`
);
for (const r of auditedRecords) {
  console.log(`  [OK:${r.category}] ${r.file}:${r.line} ${r.name} (${r.fields.join(", ")})`);
}
NODE_EOF
