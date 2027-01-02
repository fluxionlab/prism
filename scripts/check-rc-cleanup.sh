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

MODE="audit"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --self-test)
      MODE="self-test"
      shift
      ;;
    -h|--help)
      echo "Usage: bash scripts/check-rc-cleanup.sh [--self-test]"
      exit 0
      ;;
    *)
      echo "error: unknown option '$1' (usage: bash scripts/check-rc-cleanup.sh [--self-test])" >&2
      exit 2
      ;;
  esac
done

ROOT_DIR="${PRISM_CHECK_RC_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

node - "$MODE" "$ROOT_DIR" <<'NODE_EOF'
const fs = require("fs");
const os = require("os");
const path = require("path");

const mode = process.argv[2];
const cliRootDir = path.resolve(process.argv[3]);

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

function splitTopLevelCommas(str) {
  const parts = [];
  let cur = "";
  let paren = 0;
  let bracket = 0;
  let brace = 0;
  for (let i = 0; i < str.length; i++) {
    const ch = str[i];
    if (ch === "(") paren++;
    else if (ch === ")") paren = Math.max(0, paren - 1);
    else if (ch === "[") bracket++;
    else if (ch === "]") bracket = Math.max(0, bracket - 1);
    else if (ch === "{") brace++;
    else if (ch === "}") brace = Math.max(0, brace - 1);
    if (ch === "," && paren === 0 && bracket === 0 && brace === 0) {
      if (cur.trim()) parts.push(cur.trim());
      cur = "";
    } else {
      cur += ch;
    }
  }
  if (cur.trim()) parts.push(cur.trim());
  return parts;
}

function parseParamList(paramsStr) {
  const result = [];
  for (const part of splitTopLevelCommas(paramsStr)) {
    const m = part.match(/^([a-z_][A-Za-z0-9_]*)[~?]?\s*(?::\s*([\s\S]+))?$/);
    if (m) {
      result.push({
        name: m[1],
        type: (m[2] || "").replace(/=[\s\S]*$/, "").trim(),
      });
    } else {
      result.push({ name: "", type: part });
    }
  }
  return result;
}

function escapeRegExp(s) {
  return s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

function extractBareCalls(code, fnName) {
  const calls = [];
  const re = new RegExp(`(?:^|[^A-Za-z0-9_.:])${escapeRegExp(fnName)}\\s*\\(`, "g");
  let m;
  while ((m = re.exec(code)) !== null) {
    const openIdx = m.index + m[0].length - 1;
    const closeIdx = findMatchingDelim(code, openIdx, "(", ")");
    if (closeIdx > openIdx) {
      const argsStr = code.slice(openIdx + 1, closeIdx);
      calls.push(splitTopLevelCommas(argsStr));
    }
  }
  return calls;
}

function isMethodCalled(code, typeName, methodName) {
  const dotRe = new RegExp(`\\.\\s*${escapeRegExp(methodName)}\\s*\\(`);
  if (dotRe.test(code)) return true;
  const qualRe = new RegExp(`\\b${escapeRegExp(typeName)}\\s*::\\s*${escapeRegExp(methodName)}\\s*\\(`);
  return qualRe.test(code);
}

function isQualifiedMethodCalled(code, pkgShort, typeName, methodName) {
  const qualRe = new RegExp(
    `@${escapeRegExp(pkgShort)}\\s*\\.\\s*${escapeRegExp(typeName)}\\s*::\\s*${escapeRegExp(methodName)}\\s*\\(`
  );
  return qualRe.test(code);
}

function isQualifiedBareCalled(code, pkgShort, fnName) {
  const qualRe = new RegExp(
    `@${escapeRegExp(pkgShort)}\\s*\\.\\s*${escapeRegExp(fnName)}\\s*\\(`
  );
  return qualRe.test(code);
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
      payload: rest,
      hasClosure: rest.includes("->") || CONTAINS_SCOPED_CLOSURE_RE.test(rest),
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
          // Return type can span lines until '{'
          const braceIdx = cleanSrc.indexOf("{", closeParenIdx + 1);
          const nextFnIdx = cleanSrc.indexOf("\nfn ", closeParenIdx + 1);
          if (braceIdx > 0 && (nextFnIdx < 0 || braceIdx < nextFnIdx)) {
            const retPart = cleanSrc.slice(closeParenIdx + 1, braceIdx).replace(/\s+/g, " ").trim();
            const closeBraceIdx = findMatchingDelim(cleanSrc, braceIdx, "{", "}");
            if (closeBraceIdx > 0) {
              const body = cleanSrc.slice(braceIdx + 1, closeBraceIdx);
              const normParams = params.replace(/\s+/g, " ").trim();
              funcs.push({
                file: relFile,
                line: lineNumberAt(cleanSrc, i),
                vis,
                name,
                params: normParams,
                parsedParams: parseParamList(normParams),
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

// Extract field -> localVar bindings strictly from struct literals constructing
// `structDecl` inside `fnBody` (e.g., `content_fn: content_fn_ref` or shorthand `content_fn`).
// Never falls back to bare field names when no matching struct literal is constructed.
function extractStructLiteralInfos(fnBody, structDecl) {
  if (!structDecl) return [];
  const literals = extractStructLiterals(fnBody, structDecl);
  if (literals.length === 0) return [];
  const letBindings = extractLocalLetBindings(fnBody);
  const sNameEsc = escapeRegExp(structDecl.name);
  const qualPrefixRe = new RegExp(`^(?:@[A-Za-z0-9_]+\\s*\\.\\s*)?${sNameEsc}\\s*::\\s*$`);

  return literals.map((lit) => {
    let assignedVar = null;
    for (const lb of letBindings) {
      if (lb.rhsStartIdx === lit.startIdx) {
        assignedVar = lb.name;
        break;
      }
      if (lb.rhsStartIdx < lit.startIdx && lit.startIdx <= lb.rhsEndIdx) {
        const prefix = fnBody.slice(lb.rhsStartIdx, lit.startIdx).trim();
        if (qualPrefixRe.test(prefix)) {
          assignedVar = lb.name;
          break;
        }
      }
    }
    if (!assignedVar) {
      // Fallback for reassignment `w = { ... }` or `w = StructName::{ ... }`
      const before = fnBody.slice(0, lit.startIdx);
      const assignRe = new RegExp(
        `(?:^|[;\\n{])\\s*([a-z_][A-Za-z0-9_]*)\\s*=\\s*(?:(?:@[A-Za-z0-9_]+\\s*\\.\\s*)?${sNameEsc}\\s*::\\s*)?$`
      );
      const am = before.match(assignRe);
      if (am) assignedVar = am[1];
    }
    return { lit, assignedVar };
  });
}

function extractStructVarRoots(fnBody, structDecl) {
  const roots = new Set();
  for (const info of extractStructLiteralInfos(fnBody, structDecl)) {
    if (info.assignedVar) roots.add(info.assignedVar);
  }
  return roots;
}

function extractStructFieldBindings(fnBody, structDecl, fieldNames) {
  // Backward-compatible check if caller passed (fnBody, fieldNames) without structDecl
  if (Array.isArray(structDecl) && fieldNames === undefined) {
    const empty = new Map();
    for (const f of structDecl) empty.set(f, new Set());
    return empty;
  }
  const bindings = new Map();
  for (const f of fieldNames) {
    bindings.set(f, new Set());
  }
  if (!structDecl) return bindings;
  for (const { lit } of extractStructLiteralInfos(fnBody, structDecl)) {
    for (const f of fieldNames) {
      if (!lit.fieldExprs.has(f)) continue;
      const expr = lit.fieldExprs.get(f).trim();
      if (/^[a-z_][A-Za-z0-9_]*$/.test(expr)) {
        bindings.get(f).add(expr);
      }
    }
  }
  return bindings;
}

function extractStructCanonicalFieldBindings(fnBody, structDecl, fieldNames) {
  const boundVarMap = new Map(); // fname -> Map<localVar, canonKey>
  for (const f of fieldNames) {
    boundVarMap.set(f, new Map());
  }
  if (!structDecl) return boundVarMap;
  for (const { lit, assignedVar } of extractStructLiteralInfos(fnBody, structDecl)) {
    for (const f of fieldNames) {
      if (!lit.fieldExprs.has(f)) continue;
      const expr = lit.fieldExprs.get(f).trim();
      if (/^[a-z_][A-Za-z0-9_]*$/.test(expr)) {
        const canonKey = assignedVar ? `${assignedVar}.${f}` : `@var:${expr}`;
        if (!boundVarMap.get(f).has(expr)) {
          boundVarMap.get(f).set(expr, canonKey);
        }
      }
    }
  }
  return boundVarMap;
}

// ---------------------------------------------------------------------------
// 3b. Container & constructor structural helpers
// ---------------------------------------------------------------------------
const CONTAINER_HEAD_RE = /^(?:@[A-Za-z0-9_]+\.)?(Map|Array|SlotPool|FixedArray|Deque)\[/;

function unwrapRefInnerType(rawType) {
  const m = rawType.trim().match(/^Ref\[([\s\S]+)\]$/);
  return m ? m[1].trim() : null;
}

function unwrapOptionalAndRefType(rawType) {
  let cur = rawType.trim();
  let changed = true;
  while (changed) {
    changed = false;
    while (
      cur.startsWith("(") &&
      findMatchingDelim(cur, 0, "(", ")") === cur.length - 1 &&
      splitTopLevelCommas(cur.slice(1, -1)).length === 1
    ) {
      cur = cur.slice(1, -1).trim();
      changed = true;
    }
    if (cur.endsWith("?")) {
      cur = cur.slice(0, -1).trim();
      changed = true;
      continue;
    }
    const refM = cur.match(/^Ref\s*\[([\s\S]+)\]$/);
    if (refM) {
      const openIdx = cur.indexOf("[");
      if (findMatchingDelim(cur, openIdx, "[", "]") === cur.length - 1) {
        cur = refM[1].trim();
        changed = true;
        continue;
      }
    }
    const optM = cur.match(/^(?:@[A-Za-z0-9_]+\s*\.\s*)?Option\s*\[([\s\S]+)\]$/);
    if (optM) {
      const openIdx = cur.indexOf("[");
      if (findMatchingDelim(cur, openIdx, "[", "]") === cur.length - 1) {
        cur = optM[1].trim();
        changed = true;
        continue;
      }
    }
  }
  return cur;
}

// Recursively scan balanced generic type arguments for any nested `Array[...]` or
// `Deque[...]` carrying a type matching `entryTypeRe` (e.g. `Map[Int, Array[RawEntry]]`,
// `Ref[Map[K, Deque[RawEntry]]]`, `Array[Array[RawEntry]]`), without matching
// `FixedArray[...]` or unrelated `Map[Array[Int], RawEntry]` keys.
function typeContainsArrayOrDequeOf(rawType, entryTypeRe) {
  const re = /(?:^|[^A-Za-z0-9_])(?:@[A-Za-z0-9_]+\s*\.\s*)?(?:Array|Deque)\s*\[/g;
  let m;
  while ((m = re.exec(rawType)) !== null) {
    const openIdx = m.index + m[0].length - 1;
    const closeIdx = findMatchingDelim(rawType, openIdx, "[", "]");
    if (closeIdx > openIdx) {
      const inner = rawType.slice(openIdx + 1, closeIdx);
      if (entryTypeRe.test(inner)) {
        return true;
      }
    }
  }
  return false;
}

function getCollectionKind(rawType) {
  const trimmed = rawType.trim();
  const direct = trimmed.match(CONTAINER_HEAD_RE);
  if (direct) {
    return { wrappedInRef: false, kind: direct[1], optional: /\?$/.test(trimmed) };
  }
  const optDirect = trimmed.match(/^(?:@[A-Za-z0-9_]+\s*\.\s*)?Option\s*\[([\s\S]+)\]$/);
  if (optDirect) {
    const openIdx = trimmed.indexOf("[");
    if (findMatchingDelim(trimmed, openIdx, "[", "]") === trimmed.length - 1) {
      const optInner = optDirect[1].trim();
      const m = optInner.match(CONTAINER_HEAD_RE);
      if (m) {
        return { wrappedInRef: false, kind: m[1], optional: true };
      }
    }
  }
  const inner = unwrapRefInnerType(trimmed);
  if (inner) {
    const innerMatch = inner.match(CONTAINER_HEAD_RE);
    if (innerMatch) {
      return { wrappedInRef: true, kind: innerMatch[1], optional: /\?$/.test(inner) };
    }
    const optInnerM = inner.match(/^(?:@[A-Za-z0-9_]+\s*\.\s*)?Option\s*\[([\s\S]+)\]$/);
    if (optInnerM) {
      const openIdx = inner.indexOf("[");
      if (findMatchingDelim(inner, openIdx, "[", "]") === inner.length - 1) {
        const m = optInnerM[1].trim().match(CONTAINER_HEAD_RE);
        if (m) {
          return { wrappedInRef: true, kind: m[1], optional: true };
        }
      }
    }
  }
  return null;
}

function isCollectionType(rawType) {
  return getCollectionKind(rawType) !== null;
}

const DELTA_SCOPED_RE = /^(?:@(?:delta|core)\.)?(ScopedAction|ScopedCallback|ScopedCell)(?:\[[\s\S]+\])?$/;
const CONTAINS_SCOPED_CLOSURE_RE =
  /(?:^|[^A-Za-z0-9_])(?:@(?:delta|core)\s*\.\s*)?(?:ScopedAction\b|ScopedCallback\s*\[)/;

function getDeltaScopedKind(rawType) {
  const trimmed = rawType.trim();
  const m = trimmed.match(DELTA_SCOPED_RE);
  if (!m) return null;
  const kind = m[1];
  if (kind === "ScopedAction" && trimmed.includes("[")) return null;
  if ((kind === "ScopedCallback" || kind === "ScopedCell") && !trimmed.includes("[")) {
    return null;
  }
  return kind;
}

function isDeltaScopedType(rawType) {
  return getDeltaScopedKind(rawType) !== null;
}

function containsWrappedDeltaScopedClosure(rawType) {
  return !isDeltaScopedType(rawType) && CONTAINS_SCOPED_CLOSURE_RE.test(rawType.trim());
}

function isDeltaScopedClosureType(
  rawType,
  closureEnumsSetOrMap,
  localClosureStructs = null,
  publicClosureStructs = null,
  pkgDir = null
) {
  const kind = getDeltaScopedKind(rawType);
  if (!kind) return false;
  if (kind === "ScopedAction" || kind === "ScopedCallback") return true;
  if (rawType.includes("->")) return true;
  const openIdx = rawType.indexOf("[");
  const closeIdx = openIdx >= 0 ? findMatchingDelim(rawType, openIdx, "[", "]") : -1;
  const inner =
    openIdx >= 0 && closeIdx > openIdx ? rawType.slice(openIdx + 1, closeIdx) : rawType;
  if (CONTAINS_SCOPED_CLOSURE_RE.test(inner)) return true;
  if (closureEnumsSetOrMap) {
    const keys =
      closureEnumsSetOrMap instanceof Map
        ? closureEnumsSetOrMap.keys()
        : closureEnumsSetOrMap;
    for (const ename of keys) {
      if (makeTypeNameRe(ename).test(inner)) return true;
    }
  }
  if (localClosureStructs) {
    for (const sName of localClosureStructs) {
      if (makeTypeNameRe(sName).test(inner)) return true;
    }
  }
  if (publicClosureStructs) {
    for (const [qualName, info] of publicClosureStructs.entries()) {
      if (pkgDir && info.pkgDir === pkgDir) continue;
      if (makeTypeNameRe(qualName).test(inner)) return true;
    }
  }
  return false;
}

function isRefType(rawType) {
  return /^Ref\[/.test(rawType.trim());
}

function isMutableOrContainerField(field) {
  return (
    field.isMut ||
    isRefType(field.rawType) ||
    isCollectionType(field.rawType) ||
    isDeltaScopedType(field.rawType)
  );
}

function makeTypeNameRe(typeName) {
  const escaped = escapeRegExp(typeName);
  return new RegExp(`(?:^|[^A-Za-z0-9_@.])${escaped}(?=$|[^A-Za-z0-9_])`);
}

function extractReturnTypeExpr(retPart) {
  if (!retPart) return "";
  let s = retPart.trim();
  const arrowIdx = s.indexOf("->");
  if (arrowIdx >= 0) {
    s = s.slice(arrowIdx + 2).trim();
  }
  s = s.replace(/\braise\b[\s\S]*$/, "").replace(/\bnoraise\b[\s\S]*$/, "").trim();
  return s;
}

function returnsStructType(fn, sName) {
  const retExpr = extractReturnTypeExpr(fn.retType);
  if (!retExpr) return false;
  if (makeTypeNameRe(sName).test(retExpr)) return true;
  if (fn.name.startsWith(`${sName}::`) && makeTypeNameRe("Self").test(retExpr)) {
    return true;
  }
  return false;
}

function takesParamOfType(fn, sName) {
  const sRe = makeTypeNameRe(sName);
  const selfRe = makeTypeNameRe("Self");
  return fn.parsedParams.some((p) => {
    if (!p.type) return false;
    if (sRe.test(p.type)) return true;
    if (fn.name.startsWith(`${sName}::`) && selfRe.test(p.type)) return true;
    return false;
  });
}

// Extract all MoonBit struct literals constructing `structDecl` inside `code`.
// In MoonBit, a non-spread struct literal must list every field of `structDecl`
// (either `field: expr` or shorthand `field`), and a spread literal `{ ..base, field: expr }`
// must list only valid fields of `structDecl`.
function extractStructLiterals(code, structDecl) {
  if (!structDecl || structDecl.fields.length === 0) return [];
  const fieldSet = new Set(structDecl.fields.map((f) => f.name));
  const fieldCount = structDecl.fields.length;
  const literals = [];

  for (let i = 0; i < code.length; i++) {
    if (code[i] !== "{") continue;
    const closeIdx = findMatchingDelim(code, i, "{", "}");
    if (closeIdx <= i) continue;
    const inner = code.slice(i + 1, closeIdx).trim();
    if (!inner) continue;
    const items = splitTopLevelCommas(inner);
    if (items.length === 0) continue;

    let valid = true;
    let hasSpread = false;
    const fieldExprs = new Map();

    for (const rawItem of items) {
      const item = rawItem.trim();
      if (!item) continue;
      if (item.startsWith("..")) {
        hasSpread = true;
        continue;
      }
      const kv = item.match(/^([a-z_][A-Za-z0-9_]*)\s*:\s*([\s\S]+)$/);
      if (kv) {
        if (!fieldSet.has(kv[1])) {
          valid = false;
          break;
        }
        fieldExprs.set(kv[1], kv[2].trim());
        continue;
      }
      const shorthand = item.match(/^([a-z_][A-Za-z0-9_]*)$/);
      if (shorthand) {
        if (!fieldSet.has(shorthand[1])) {
          valid = false;
          break;
        }
        fieldExprs.set(shorthand[1], shorthand[1]);
        continue;
      }
      valid = false;
      break;
    }

    if (valid) {
      if ((hasSpread && fieldExprs.size >= 1) || (!hasSpread && fieldExprs.size === fieldCount)) {
        literals.push({ hasSpread, fieldExprs, startIdx: i, endIdx: closeIdx });
      }
    }
  }
  return literals;
}

function bodyConstructsStructLiteral(code, structDecl) {
  return extractStructLiterals(code, structDecl).length > 0;
}

// Extract lexically-scoped `let [mut] v [: ...] = <rhs>` bindings from a function body
// so constructor verification can trace local `@delta.Scoped*` variables accurately.
function extractLocalLetBindings(code) {
  const bindings = [];
  const blockStack = [{ start: 0, end: code.length }];
  const n = code.length;

  function skipWs(pos) {
    while (pos < n && /\s/.test(code[pos])) pos++;
    return pos;
  }

  function parseRhsExpr(startPos) {
    let p = skipWs(startPos);
    if (p >= n) return { rhs: "", rhsStartIdx: p, endPos: p };

    if (/^match\b/.test(code.slice(p))) {
      let bracePos = p + 5;
      let paren = 0;
      let bracket = 0;
      while (bracePos < n) {
        const ch = code[bracePos];
        if (ch === "(") paren++;
        else if (ch === ")") paren = Math.max(0, paren - 1);
        else if (ch === "[") bracket++;
        else if (ch === "]") bracket = Math.max(0, bracket - 1);
        else if (ch === "{" && paren === 0 && bracket === 0) break;
        bracePos++;
      }
      if (bracePos < n && code[bracePos] === "{") {
        const closePos = findMatchingDelim(code, bracePos, "{", "}");
        if (closePos > bracePos) {
          return { rhs: code.slice(p, closePos + 1).trim(), rhsStartIdx: p, endPos: closePos + 1 };
        }
      }
    }

    if (/^if\b/.test(code.slice(p))) {
      let cur = p;
      while (cur < n) {
        let bracePos = cur;
        let paren = 0;
        let bracket = 0;
        while (bracePos < n) {
          const ch = code[bracePos];
          if (ch === "(") paren++;
          else if (ch === ")") paren = Math.max(0, paren - 1);
          else if (ch === "[") bracket++;
          else if (ch === "]") bracket = Math.max(0, bracket - 1);
          else if (ch === "{" && paren === 0 && bracket === 0) break;
          bracePos++;
        }
        if (bracePos >= n || code[bracePos] !== "{") break;
        const closePos = findMatchingDelim(code, bracePos, "{", "}");
        if (closePos <= bracePos) break;
        cur = closePos + 1;
        const afterBlock = skipWs(cur);
        if (/^else\b/.test(code.slice(afterBlock))) {
          const afterElse = skipWs(afterBlock + 4);
          if (/^if\b/.test(code.slice(afterElse))) {
            cur = afterElse;
            continue;
          }
          if (afterElse < n && code[afterElse] === "{") {
            const elseClose = findMatchingDelim(code, afterElse, "{", "}");
            if (elseClose > afterElse) {
              cur = elseClose + 1;
            }
          }
          break;
        }
        break;
      }
      return { rhs: code.slice(p, cur).trim(), rhsStartIdx: p, endPos: cur };
    }

    let paren = 0;
    let bracket = 0;
    let brace = 0;
    let end = p;
    while (end < n) {
      const ch = code[end];
      if (ch === "(") paren++;
      else if (ch === ")") {
        if (paren === 0) break;
        paren--;
      } else if (ch === "[") bracket++;
      else if (ch === "]") {
        if (bracket === 0) break;
        bracket--;
      } else if (ch === "{") brace++;
      else if (ch === "}") {
        if (brace === 0) break;
        brace--;
      } else if (paren === 0 && bracket === 0 && brace === 0) {
        if (ch === ";") break;
        if (ch === "\n") {
          const nextNonWs = skipWs(end + 1);
          if (nextNonWs < n && code[nextNonWs] === ".") {
            end++;
            continue;
          }
          break;
        }
      }
      end++;
    }
    return { rhs: code.slice(p, end).trim(), rhsStartIdx: p, endPos: end };
  }

  for (let i = 0; i < n; i++) {
    while (blockStack.length > 1 && i > blockStack[blockStack.length - 1].end) {
      blockStack.pop();
    }
    const ch = code[i];
    if (ch === "{") {
      const closeIdx = findMatchingDelim(code, i, "{", "}");
      if (closeIdx > i) {
        blockStack.push({ start: i, end: closeIdx });
      }
      continue;
    }
    if (
      ch === "l" &&
      (i === 0 || !/[A-Za-z0-9_.]/.test(code[i - 1])) &&
      /^let\s+(?:mut\s+)?[a-z_][A-Za-z0-9_]*/.test(code.slice(i))
    ) {
      const m = code.slice(i).match(/^let\s+(?:mut\s+)?([a-z_][A-Za-z0-9_]*)\s*/);
      if (!m) continue;
      const varName = m[1];
      let eqPos = i + m[0].length;
      if (code[eqPos] === ":") {
        let paren = 0;
        let bracket = 0;
        let brace = 0;
        while (eqPos < n) {
          const c = code[eqPos];
          if (c === "(") paren++;
          else if (c === ")") paren = Math.max(0, paren - 1);
          else if (c === "[") bracket++;
          else if (c === "]") bracket = Math.max(0, bracket - 1);
          else if (c === "{") brace++;
          else if (c === "}") brace = Math.max(0, brace - 1);
          else if (
            c === "=" &&
            code[eqPos + 1] !== "=" &&
            code[eqPos + 1] !== ">" &&
            paren === 0 &&
            bracket === 0 &&
            brace === 0
          ) {
            break;
          }
          eqPos++;
        }
      }
      if (eqPos < n && code[eqPos] === "=" && code[eqPos + 1] !== "=" && code[eqPos + 1] !== ">") {
        const { rhs, rhsStartIdx, endPos } = parseRhsExpr(eqPos + 1);
        const curBlock = blockStack[blockStack.length - 1];
        bindings.push({
          name: varName,
          letIdx: i,
          rhsStartIdx,
          rhsEndIdx: endPos,
          blockStart: curBlock.start,
          blockEnd: curBlock.end,
          rhs,
        });
      }
    }
  }
  return bindings;
}

function splitMatchArmExprs(matchBody) {
  const arrowPositions = [];
  let paren = 0;
  let bracket = 0;
  let brace = 0;
  for (let i = 0; i < matchBody.length - 1; i++) {
    const ch = matchBody[i];
    if (ch === "(") paren++;
    else if (ch === ")") paren = Math.max(0, paren - 1);
    else if (ch === "[") bracket++;
    else if (ch === "]") bracket = Math.max(0, bracket - 1);
    else if (ch === "{") brace++;
    else if (ch === "}") brace = Math.max(0, brace - 1);
    else if (ch === "=" && matchBody[i + 1] === ">" && paren === 0 && bracket === 0 && brace === 0) {
      arrowPositions.push(i);
      i++;
    }
  }
  if (arrowPositions.length === 0) return [];
  const arms = [];
  for (let k = 0; k < arrowPositions.length; k++) {
    const bodyStart = arrowPositions[k] + 2;
    if (k === arrowPositions.length - 1) {
      arms.push(matchBody.slice(bodyStart).trim());
    } else {
      const seg = matchBody.slice(bodyStart, arrowPositions[k + 1]);
      // Find last top-level newline or semicolon separating this arm's expr from the next arm's pattern
      let p = 0;
      let br = 0;
      let bc = 0;
      let splitAt = -1;
      for (let j = 0; j < seg.length; j++) {
        const ch = seg[j];
        if (ch === "(") p++;
        else if (ch === ")") p = Math.max(0, p - 1);
        else if (ch === "[") br++;
        else if (ch === "]") br = Math.max(0, br - 1);
        else if (ch === "{") bc++;
        else if (ch === "}") bc = Math.max(0, bc - 1);
        else if ((ch === "\n" || ch === ";") && p === 0 && br === 0 && bc === 0) {
          if (seg.slice(0, j).trim().length > 0) {
            splitAt = j;
          }
        }
      }
      if (splitAt >= 0) {
        arms.push(seg.slice(0, splitAt).trim());
      } else {
        return [];
      }
    }
  }
  return arms;
}

function isDirectScopedCtorCall(expr, scopedKind, insideWithScope = false) {
  const trimmed = expr.trim();
  const ctorRe = new RegExp(
    `^(?:@(?:delta|core)\\s*\\.\\s*)?${escapeRegExp(scopedKind)}\\s*::\\s*(?:new|empty)\\s*\\(`
  );
  const m = trimmed.match(ctorRe);
  if (!m) return false;
  const openIdx = m[0].length - 1;
  const closeIdx = findMatchingDelim(trimmed, openIdx, "(", ")");
  if (closeIdx < 0 || trimmed.slice(closeIdx + 1).trim().length > 0) {
    return false;
  }
  const args = trimmed.slice(openIdx + 1, closeIdx);
  if (insideWithScope) return true;
  return /\bowner(?:\s*=|\s*~)/.test(args);
}

function exprIsBoundDeltaScoped(
  expr,
  scopedKind,
  allBindings,
  posIdx,
  visitedVars = new Set(),
  insideWithScope = false
) {
  let trimmed = expr.trim();
  if (!trimmed) return false;

  // Unwrap outer parentheses `(expr)`
  while (trimmed.startsWith("(") && findMatchingDelim(trimmed, 0, "(", ")") === trimmed.length - 1) {
    trimmed = trimmed.slice(1, -1).trim();
  }

  // Unwrap single-expression block `{ ... }` (check its tail expression)
  if (trimmed.startsWith("{")) {
    const closeBrace = findMatchingDelim(trimmed, 0, "{", "}");
    if (closeBrace === trimmed.length - 1) {
      const inner = trimmed.slice(1, -1).trim();
      const lines = inner.split("\n").map((l) => l.trim()).filter(Boolean);
      if (lines.length === 1) {
        return exprIsBoundDeltaScoped(lines[0], scopedKind, allBindings, posIdx, visitedVars, insideWithScope);
      }
    }
  }

  // Direct `@delta.Scoped*::new(...)` or `@delta.Scoped*::empty(...)`
  if (isDirectScopedCtorCall(trimmed, scopedKind, insideWithScope)) {
    return true;
  }

  // Wrapped in `scope.with_scope(() => @delta.Scoped*::new/empty(...))`
  const wsMatch = trimmed.match(/\.with_scope\s*\(/);
  if (wsMatch) {
    const openIdx = wsMatch.index + wsMatch[0].length - 1;
    const closeIdx = findMatchingDelim(trimmed, openIdx, "(", ")");
    if (closeIdx > openIdx && trimmed.slice(closeIdx + 1).trim().length === 0) {
      const wsBody = trimmed.slice(openIdx + 1, closeIdx).trim();
      const arrowMatch = wsBody.match(/^(?:\(\s*\)|[a-z_][A-Za-z0-9_]*)\s*=>\s*([\s\S]+)$/);
      const fnMatch = wsBody.match(/^fn\s*\(\s*\)\s*\{([\s\S]+)\}$/);
      const innerBody = arrowMatch ? arrowMatch[1].trim() : fnMatch ? fnMatch[1].trim() : "";
      if (innerBody) {
        return exprIsBoundDeltaScoped(innerBody, scopedKind, allBindings, posIdx, visitedVars, true);
      }
    }
  }

  // `match ... { pat => expr ... }`: EVERY arm must construct a bound Scoped*
  if (/^match\b/.test(trimmed)) {
    const braceIdx = trimmed.indexOf("{");
    if (braceIdx > 0) {
      const closeIdx = findMatchingDelim(trimmed, braceIdx, "{", "}");
      if (closeIdx === trimmed.length - 1) {
        const arms = splitMatchArmExprs(trimmed.slice(braceIdx + 1, closeIdx));
        if (arms.length > 0) {
          return arms.every((armExpr) =>
            exprIsBoundDeltaScoped(armExpr, scopedKind, allBindings, posIdx, visitedVars, insideWithScope)
          );
        }
      }
    }
    return false;
  }

  // `if ... { thenExpr } else { elseExpr }`: BOTH branches must construct a bound Scoped*
  if (/^if\b/.test(trimmed)) {
    const braceIdx = trimmed.indexOf("{");
    if (braceIdx > 0) {
      const thenClose = findMatchingDelim(trimmed, braceIdx, "{", "}");
      if (thenClose > braceIdx) {
        const thenBody = trimmed.slice(braceIdx + 1, thenClose).trim();
        const rest = trimmed.slice(thenClose + 1).trim();
        const elseMatch = rest.match(/^else\b([\s\S]+)$/);
        if (elseMatch) {
          let elsePart = elseMatch[1].trim();
          if (elsePart.startsWith("{") && findMatchingDelim(elsePart, 0, "{", "}") === elsePart.length - 1) {
            elsePart = elsePart.slice(1, -1).trim();
          }
          return (
            exprIsBoundDeltaScoped(thenBody, scopedKind, allBindings, posIdx, visitedVars, insideWithScope) &&
            exprIsBoundDeltaScoped(elsePart, scopedKind, allBindings, posIdx, visitedVars, insideWithScope)
          );
        }
      }
    }
    return false;
  }

  // Bare local variable identifier -> resolve innermost enclosing `let` binding before `posIdx`
  if (/^[a-z_][A-Za-z0-9_]*$/.test(trimmed)) {
    if (visitedVars.has(trimmed)) return false;
    const candidates = allBindings.filter(
      (b) => b.name === trimmed && b.letIdx < posIdx && b.blockStart <= posIdx && posIdx <= b.blockEnd
    );
    if (candidates.length === 0) return false;
    // Innermost lexical block, then latest binding before `posIdx`
    candidates.sort((a, b) => {
      const spanA = a.blockEnd - a.blockStart;
      const spanB = b.blockEnd - b.blockStart;
      if (spanA !== spanB) return spanA - spanB;
      return b.letIdx - a.letIdx;
    });
    const best = candidates[0];
    const nextVisited = new Set(visitedVars);
    nextVisited.add(trimmed);
    return exprIsBoundDeltaScoped(
      best.rhs,
      scopedKind,
      allBindings,
      best.letIdx,
      nextVisited,
      insideWithScope
    );
  }

  return false;
}

// Verify whether EVERY struct literal constructing `structDecl` in `ctor` binds
// `@delta.Scoped*` field `field` via `Scoped*::new(...)` / `Scoped*::empty(...)`
// bound to an explicit `owner` (or inside `with_scope`).
function isDeltaScopedBoundInCtor(ctor, structDecl, field) {
  const scopedKind = getDeltaScopedKind(field.rawType);
  if (!scopedKind) return false;
  const literals = extractStructLiterals(ctor.body, structDecl);
  if (literals.length === 0) return false;
  const allBindings = extractLocalLetBindings(ctor.body);

  for (const lit of literals) {
    if (!lit.fieldExprs.has(field.name)) {
      // Spread literal not overriding this field cannot prove scope binding here
      return false;
    }
    const expr = lit.fieldExprs.get(field.name);
    if (!exprIsBoundDeltaScoped(expr, scopedKind, allBindings, lit.startIdx)) {
      return false;
    }
  }
  return true;
}

function bodyHasExplicitTypedStructLiteral(code, structDecl) {
  const sEsc = escapeRegExp(structDecl.name);
  const typedLetRe = new RegExp(`:\\s*${sEsc}(?:\\[[^\\]]*\\])?\\s*=\\s*\\{`);
  const qualLitRe = new RegExp(`(?:^|[^A-Za-z0-9_@.])${sEsc}\\s*::\\s*\\{`);
  if (!typedLetRe.test(code) && !qualLitRe.test(code)) return false;
  return bodyConstructsStructLiteral(code, structDecl);
}

function matchArgToCalleeParam(argExpr, argIdx, calleeParams) {
  const labelMatch = argExpr.match(/^([a-z_][A-Za-z0-9_]*)[~?]?\s*=\s*([\s\S]+)$/);
  if (labelMatch) {
    const p = calleeParams.find((cp) => cp.name === labelMatch[1]);
    return p ? { paramName: p.name, expr: labelMatch[2].trim() } : null;
  }
  if (argIdx < calleeParams.length && calleeParams[argIdx].name) {
    return { paramName: calleeParams[argIdx].name, expr: argExpr.trim() };
  }
  return null;
}

// ---------------------------------------------------------------------------
// 3c. G1 structured control-flow block parser, receiver normalization & guard analysis
// ---------------------------------------------------------------------------
function unwrapClosureBody(code) {
  let trimmed = code.trim();
  const arrowMatch = trimmed.match(/^(?:\([^)]*\)|[a-z_][A-Za-z0-9_]*)\s*=>\s*([\s\S]+)$/);
  if (arrowMatch) {
    trimmed = arrowMatch[1].trim();
  } else {
    const fnMatch = trimmed.match(/^fn\s*\([^)]*\)\s*\{([\s\S]*)\}$/);
    if (fnMatch) {
      return fnMatch[1];
    }
  }
  if (trimmed.startsWith("{") && findMatchingDelim(trimmed, 0, "{", "}") === trimmed.length - 1) {
    return trimmed.slice(1, -1);
  }
  return trimmed;
}

function stripOuterParens(expr) {
  let s = expr.trim();
  while (s.startsWith("(") && findMatchingDelim(s, 0, "(", ")") === s.length - 1) {
    s = s.slice(1, -1).trim();
  }
  return s;
}

function findTopLevelOpenBrace(code, startPos) {
  let paren = 0;
  let bracket = 0;
  let brace = 0;
  for (let i = startPos; i < code.length; i++) {
    const ch = code[i];
    if (ch === "(") paren++;
    else if (ch === ")") paren = Math.max(0, paren - 1);
    else if (ch === "[") bracket++;
    else if (ch === "]") bracket = Math.max(0, bracket - 1);
    else if (ch === "{" && paren === 0 && bracket === 0 && brace === 0) return i;
    else if (ch === "{") brace++;
    else if (ch === "}") brace = Math.max(0, brace - 1);
  }
  return -1;
}

function scanExprToStmtEnd(code, startPos) {
  const n = code.length;
  let p = startPos;
  while (p < n && /\s/.test(code[p])) p++;
  if (p >= n) return { text: "", endPos: p };

  // Handle rhs starting with `if` or `match`
  if (/^if\b/.test(code.slice(p))) {
    const parsed = parseIfExprAt(code, p);
    if (parsed) return { text: code.slice(p, parsed.endPos).trim(), endPos: parsed.endPos };
  }
  if (/^match\b/.test(code.slice(p))) {
    const openBrace = findTopLevelOpenBrace(code, p + 5);
    if (openBrace > p) {
      const closeBrace = findMatchingDelim(code, openBrace, "{", "}");
      if (closeBrace > openBrace) {
        return { text: code.slice(p, closeBrace + 1).trim(), endPos: closeBrace + 1 };
      }
    }
  }

  let paren = 0;
  let bracket = 0;
  let brace = 0;
  let end = p;
  while (end < n) {
    const ch = code[end];
    if (ch === "(") paren++;
    else if (ch === ")") {
      if (paren === 0) break;
      paren--;
    } else if (ch === "[") bracket++;
    else if (ch === "]") {
      if (bracket === 0) break;
      bracket--;
    } else if (ch === "{") brace++;
    else if (ch === "}") {
      if (brace === 0) break;
      brace--;
    } else if (paren === 0 && bracket === 0 && brace === 0) {
      if (ch === ";") {
        const text = code.slice(p, end).trim();
        return { text, endPos: end + 1 };
      }
      if (ch === "\n") {
        let next = end + 1;
        while (next < n && /[ \t\r]/.test(code[next])) next++;
        const soFar = code.slice(p, end).trimEnd();
        if (
          (next < n && code[next] === ".") ||
          soFar.endsWith("=") ||
          soFar.endsWith("=>")
        ) {
          end++;
          continue;
        }
        return { text: soFar.trim(), endPos: end + 1 };
      }
    }
    end++;
  }
  return { text: code.slice(p, end).trim(), endPos: end };
}

function parseIfExprAt(code, startPos) {
  const n = code.length;
  const branches = [];
  let hasElse = false;
  let cur = startPos;

  while (cur < n) {
    if (!/^if\b/.test(code.slice(cur))) break;
    const openBrace = findTopLevelOpenBrace(code, cur + 2);
    if (openBrace < 0) return null;
    const closeBrace = findMatchingDelim(code, openBrace, "{", "}");
    if (closeBrace < 0) return null;
    const cond = code.slice(cur + 2, openBrace).trim();
    const body = code.slice(openBrace + 1, closeBrace);
    branches.push({ cond, body, isElse: false });
    cur = closeBrace + 1;

    let ws = cur;
    while (ws < n && /\s/.test(code[ws])) ws++;
    if (/^else\b/.test(code.slice(ws))) {
      let afterElse = ws + 4;
      while (afterElse < n && /\s/.test(code[afterElse])) afterElse++;
      if (/^if\b/.test(code.slice(afterElse))) {
        cur = afterElse;
        continue;
      }
      hasElse = true;
      if (afterElse < n && code[afterElse] === "{") {
        const elseClose = findMatchingDelim(code, afterElse, "{", "}");
        if (elseClose < 0) return null;
        branches.push({ cond: null, body: code.slice(afterElse + 1, elseClose), isElse: true });
        cur = elseClose + 1;
      } else {
        const exprRes = scanExprToStmtEnd(code, afterElse);
        branches.push({ cond: null, body: exprRes.text, isElse: true });
        cur = exprRes.endPos;
      }
      break;
    }
    break;
  }

  if (branches.length === 0) return null;
  return { kind: "if", branches, hasElse, endPos: cur };
}

function parseBlockItems(code) {
  const items = [];
  const n = code.length;
  let i = 0;

  while (i < n) {
    while (i < n && /[\s;]/.test(code[i])) i++;
    if (i >= n) break;
    const rest = code.slice(i);

    // 1. `if ... { ... } [else if ... { ... }]* [else { ... }]`
    if (/^if\b/.test(rest)) {
      const parsed = parseIfExprAt(code, i);
      if (parsed) {
        items.push(parsed);
        i = parsed.endPos;
        continue;
      }
    }

    // 2. `match <expr> { ... }`
    if (/^match\b/.test(rest)) {
      const openBrace = findTopLevelOpenBrace(code, i + 5);
      if (openBrace > i) {
        const closeBrace = findMatchingDelim(code, openBrace, "{", "}");
        if (closeBrace > openBrace) {
          const scrutinee = code.slice(i + 5, openBrace).trim();
          const arms = splitMatchArmExprs(code.slice(openBrace + 1, closeBrace));
          items.push({ kind: "match", scrutinee, arms });
          i = closeBrace + 1;
          continue;
        }
      }
    }

    // 3. `for ... { ... }`, `while ... { ... }`, `loop ... { ... }`
    const loopMatch = rest.match(/^(for|while|loop)\b/);
    if (loopMatch) {
      const openBrace = findTopLevelOpenBrace(code, i + loopMatch[1].length);
      if (openBrace > i) {
        const closeBrace = findMatchingDelim(code, openBrace, "{", "}");
        if (closeBrace > openBrace) {
          const header = code.slice(i + loopMatch[1].length, openBrace).trim();
          const body = code.slice(openBrace + 1, closeBrace);
          let nextPos = closeBrace + 1;
          // Consume optional `else { ... }` on MoonBit `for`/`while` loops
          let ws = nextPos;
          while (ws < n && /\s/.test(code[ws])) ws++;
          if (/^else\b/.test(code.slice(ws))) {
            let afterElse = ws + 4;
            while (afterElse < n && /\s/.test(code[afterElse])) afterElse++;
            if (afterElse < n && code[afterElse] === "{") {
              const elseClose = findMatchingDelim(code, afterElse, "{", "}");
              if (elseClose > afterElse) nextPos = elseClose + 1;
            }
          }
          items.push({ kind: "loop", header, body });
          i = nextPos;
          continue;
        }
      }
    }

    // 4. Plain block `{ ... }`
    if (code[i] === "{") {
      const closeBrace = findMatchingDelim(code, i, "{", "}");
      if (closeBrace > i) {
        items.push({ kind: "block", body: code.slice(i + 1, closeBrace) });
        i = closeBrace + 1;
        continue;
      }
    }

    // 5. Local `let [mut] <varName> [: Type] = <rhs>`
    const letMatch = rest.match(/^let\s+(?:mut\s+)?([a-z_][A-Za-z0-9_]*)\s*/);
    if (letMatch) {
      const varName = letMatch[1];
      let eqPos = i + letMatch[0].length;
      if (code[eqPos] === ":") {
        let paren = 0;
        let bracket = 0;
        let brace = 0;
        while (eqPos < n) {
          const c = code[eqPos];
          if (c === "(") paren++;
          else if (c === ")") paren = Math.max(0, paren - 1);
          else if (c === "[") bracket++;
          else if (c === "]") bracket = Math.max(0, bracket - 1);
          else if (c === "{") brace++;
          else if (c === "}") brace = Math.max(0, brace - 1);
          else if (
            c === "=" &&
            code[eqPos + 1] !== "=" &&
            code[eqPos + 1] !== ">" &&
            paren === 0 &&
            bracket === 0 &&
            brace === 0
          ) {
            break;
          }
          eqPos++;
        }
      }
      if (eqPos < n && code[eqPos] === "=" && code[eqPos + 1] !== "=" && code[eqPos + 1] !== ">") {
        const rhsRes = scanExprToStmtEnd(code, eqPos + 1);
        items.push({ kind: "let", varName, rhs: rhsRes.text });
        i = rhsRes.endPos;
        continue;
      }
    }

    // 6. Regular statement
    const stmtRes = scanExprToStmtEnd(code, i);
    if (stmtRes.text) {
      items.push({ kind: "stmt", text: stmtRes.text });
    }
    i = Math.max(i + 1, stmtRes.endPos);
  }

  return items;
}

function blockIsDiverging(body) {
  const items = parseBlockItems(unwrapClosureBody(body));
  for (const item of items) {
    if (item.kind === "stmt") {
      if (/^(?:ignore\s*\(\s*)?(?:abort|panic)\s*\(/.test(item.text)) {
        return true;
      }
    } else if (item.kind === "block") {
      if (blockIsDiverging(item.body)) return true;
    } else if (item.kind === "if" && item.hasElse) {
      if (item.branches.length > 0 && item.branches.every((b) => blockIsDiverging(b.body))) {
        return true;
      }
    }
  }
  return false;
}

function blockAlwaysReturns(body) {
  const items = parseBlockItems(unwrapClosureBody(body));
  for (const item of items) {
    if (item.kind === "stmt") {
      if (/^return(?:\b|$)/.test(item.text) || /^(?:ignore\s*\(\s*)?(?:abort|panic)\s*\(/.test(item.text)) {
        return true;
      }
    } else if (item.kind === "block") {
      if (blockAlwaysReturns(item.body)) return true;
    } else if (item.kind === "if" && item.hasElse) {
      if (item.branches.length > 0 && item.branches.every((b) => blockAlwaysReturns(b.body))) {
        return true;
      }
    }
  }
  return false;
}

function emptyClearanceEffect() {
  return {
    fullKeys: new Set(),
    clearKeys: new Set(),
    shrinkKeys: new Set(),
  };
}

function seqClearanceEffect(e1, e2) {
  const out = {
    fullKeys: new Set([...e1.fullKeys, ...e2.fullKeys]),
    clearKeys: new Set([...e1.clearKeys, ...e2.clearKeys]),
    shrinkKeys: new Set([...e1.shrinkKeys, ...e2.shrinkKeys]),
  };
  for (const k of out.clearKeys) {
    if (out.shrinkKeys.has(k)) out.fullKeys.add(k);
  }
  return out;
}

function intersectClearanceEffects(effects) {
  if (!effects || effects.length === 0) return emptyClearanceEffect();
  let fullKeys = new Set(effects[0].fullKeys);
  let clearKeys = new Set([...effects[0].fullKeys, ...effects[0].clearKeys]);
  let shrinkKeys = new Set([...effects[0].fullKeys, ...effects[0].shrinkKeys]);
  for (let i = 1; i < effects.length; i++) {
    const e = effects[i];
    const eClear = new Set([...e.fullKeys, ...e.clearKeys]);
    const eShrink = new Set([...e.fullKeys, ...e.shrinkKeys]);
    fullKeys = new Set([...fullKeys].filter((k) => e.fullKeys.has(k)));
    clearKeys = new Set([...clearKeys].filter((k) => eClear.has(k)));
    shrinkKeys = new Set([...shrinkKeys].filter((k) => eShrink.has(k)));
  }
  for (const k of clearKeys) {
    if (shrinkKeys.has(k)) fullKeys.add(k);
  }
  return { fullKeys, clearKeys, shrinkKeys };
}

function filterClearanceEffectToKey(eff, targetKey) {
  const out = emptyClearanceEffect();
  if (eff.fullKeys.has(targetKey)) out.fullKeys.add(targetKey);
  if (eff.clearKeys.has(targetKey)) out.clearKeys.add(targetKey);
  if (eff.shrinkKeys.has(targetKey)) out.shrinkKeys.add(targetKey);
  return out;
}

function extractMethodCallsWithReceivers(code, typeName, methodName) {
  const results = [];
  // 1. Dot method call `<recv>.<methodName>(...)`
  const dotRe = new RegExp(
    `(?:^|[^A-Za-z0-9_.])([a-z_][A-Za-z0-9_]*(?:\\s*\\.\\s*[a-z_][A-Za-z0-9_]*)*)\\s*\\.\\s*${escapeRegExp(methodName)}\\s*\\(`,
    "g"
  );
  let m;
  while ((m = dotRe.exec(code)) !== null) {
    const openIdx = m.index + m[0].length - 1;
    const closeIdx = findMatchingDelim(code, openIdx, "(", ")");
    if (closeIdx > openIdx) {
      const recv = m[1].replace(/\s*\.\s*/g, ".").trim();
      const args = splitTopLevelCommas(code.slice(openIdx + 1, closeIdx));
      results.push({ receiver: recv, args });
    }
  }
  // 2. Qualified call `<typeName>::<methodName>(<recv>, ...)`
  const qualRe = new RegExp(
    `\\b${escapeRegExp(typeName)}\\s*::\\s*${escapeRegExp(methodName)}\\s*\\(`,
    "g"
  );
  while ((m = qualRe.exec(code)) !== null) {
    const openIdx = m.index + m[0].length - 1;
    const closeIdx = findMatchingDelim(code, openIdx, "(", ")");
    if (closeIdx > openIdx) {
      const args = splitTopLevelCommas(code.slice(openIdx + 1, closeIdx));
      if (args.length > 0) {
        const recv = args[0].replace(/\s*\.\s*/g, ".").trim();
        results.push({ receiver: recv, args: args.slice(1) });
      }
    }
  }
  return results;
}

function resolveCanonicalFieldTargets(field, ctx, shadowedVars) {
  const fname = field.name;
  const targets = [];
  const seen = new Set();
  const addTarget = (rawExpr, rawPat, canonKey, isBoundVar) => {
    const dedup = `${rawExpr}=>${canonKey}`;
    if (seen.has(dedup)) return;
    seen.add(dedup);
    targets.push({ rawExpr, rawPat, canonKey, isBoundVar });
  };

  const allowDot = ctx.allowDot !== false;
  const ownerFields = ctx.ownerFields || [];
  if (allowDot && ctx.rootMap) {
    for (const [localVar, canonRoot] of ctx.rootMap.entries()) {
      if (shadowedVars && shadowedVars.has(localVar)) continue;
      if (ownerFields.length > 0) {
        for (const ofield of ownerFields) {
          addTarget(
            `${localVar}.${ofield}.${fname}`,
            `${escapeRegExp(localVar)}\\s*\\.\\s*${escapeRegExp(ofield)}\\s*\\.\\s*${escapeRegExp(fname)}`,
            `${canonRoot}.${ofield}.${fname}`,
            false
          );
        }
      } else {
        addTarget(
          `${localVar}.${fname}`,
          `${escapeRegExp(localVar)}\\s*\\.\\s*${escapeRegExp(fname)}`,
          `${canonRoot}.${fname}`,
          false
        );
      }
    }
  }

  const fmap = ctx.boundVarMap ? ctx.boundVarMap.get(fname) : null;
  if (fmap) {
    for (const [localVar, canonKey] of fmap.entries()) {
      if (shadowedVars && shadowedVars.has(localVar)) continue;
      addTarget(localVar, escapeRegExp(localVar), canonKey, true);
    }
  }

  return targets;
}

function isTrustedDisposedReceiver(recvExpr, ctx, shadowedVars) {
  const norm = recvExpr.replace(/\s*\.\s*/g, ".").trim();
  if (!ctx.rootMap) return false;
  if (ctx.rootMap.has(norm) && !(shadowedVars && shadowedVars.has(norm))) {
    return true;
  }
  const ownerFields = ctx.ownerFields || [];
  for (const [localVar] of ctx.rootMap.entries()) {
    if (shadowedVars && shadowedVars.has(localVar)) continue;
    for (const ofield of ownerFields) {
      if (norm === `${localVar}.${ofield}`) return true;
    }
  }
  return false;
}

function matchTargetExprCanonicalKey(expr, field, ctx, shadowedVars) {
  const norm = stripOuterParens(expr).replace(/\s*\.\s*/g, ".").trim();
  const colInfo = getCollectionKind(field.rawType);
  const targets = resolveCanonicalFieldTargets(field, ctx, shadowedVars);
  for (const t of targets) {
    const expected = colInfo && colInfo.wrappedInRef ? `${t.rawExpr}.val` : t.rawExpr;
    if (norm === expected) return t.canonKey;
  }
  return null;
}

function classifySingleSidedGuard(cond, field, ctx, shadowedVars) {
  const c = stripOuterParens(cond);
  const pathPat = "([a-z_][A-Za-z0-9_]*(?:\\s*\\.\\s*[a-z_][A-Za-z0-9_]*)*)";

  // 1. Idempotent disposed guard (`!self.disposed`, `not(self.disposed)`, `self.disposed == false`, `!self.is_disposed()`, etc.)
  const disposedRes = [
    new RegExp(`^!\\s*${pathPat}\\s*\\.\\s*disposed$`),
    new RegExp(`^not\\s*\\(\\s*${pathPat}\\s*\\.\\s*disposed\\s*\\)$`),
    new RegExp(`^${pathPat}\\s*\\.\\s*disposed\\s*==\\s*false$`),
    new RegExp(`^false\\s*==\\s*${pathPat}\\s*\\.\\s*disposed$`),
    new RegExp(`^!\\s*${pathPat}\\s*\\.\\s*is_disposed\\s*\\(\\s*\\)$`),
    new RegExp(`^not\\s*\\(\\s*${pathPat}\\s*\\.\\s*is_disposed\\s*\\(\\s*\\)\\s*\\)$`),
    new RegExp(`^${pathPat}\\s*\\.\\s*is_disposed\\s*\\(\\s*\\)\\s*==\\s*false$`),
    new RegExp(`^false\\s*==\\s*${pathPat}\\s*\\.\\s*is_disposed\\s*\\(\\s*\\)$`),
  ];
  for (const re of disposedRes) {
    const m = c.match(re);
    if (m && isTrustedDisposedReceiver(m[1], ctx, shadowedVars)) {
      return { kind: "idempotent-disposed" };
    }
  }

  // 2. Same-receiver non-empty / positive capacity guard
  const nonEmptyRes = [
    new RegExp(`^!\\s*${pathPat}\\s*\\.\\s*is_empty\\s*\\(\\s*\\)$`),
    new RegExp(`^not\\s*\\(\\s*${pathPat}\\s*\\.\\s*is_empty\\s*\\(\\s*\\)\\s*\\)$`),
    new RegExp(`^${pathPat}\\s*\\.\\s*is_empty\\s*\\(\\s*\\)\\s*==\\s*false$`),
    new RegExp(`^false\\s*==\\s*${pathPat}\\s*\\.\\s*is_empty\\s*\\(\\s*\\)$`),
    new RegExp(`^${pathPat}\\s*\\.\\s*(?:length|len|capacity)\\s*\\(\\s*\\)\\s*(?:>|!=)\\s*0$`),
    new RegExp(`^0\\s*(?:<|!=)\\s*${pathPat}\\s*\\.\\s*(?:length|len|capacity)\\s*\\(\\s*\\)$`),
  ];
  for (const re of nonEmptyRes) {
    const m = c.match(re);
    if (m) {
      const targetKey = matchTargetExprCanonicalKey(m[1], field, ctx, shadowedVars);
      if (targetKey) return { kind: "non-empty-target", targetKey };
    }
  }

  return { kind: "untrusted" };
}

function classifyEarlyReturnGuard(cond, field, ctx, shadowedVars) {
  const c = stripOuterParens(cond);
  const pathPat = "([a-z_][A-Za-z0-9_]*(?:\\s*\\.\\s*[a-z_][A-Za-z0-9_]*)*)";

  // 1. Positive disposed guard (`if self.disposed { return }`, `if self.is_disposed() { return }`)
  const posDisposedRes = [
    new RegExp(`^${pathPat}\\s*\\.\\s*disposed$`),
    new RegExp(`^${pathPat}\\s*\\.\\s*disposed\\s*==\\s*true$`),
    new RegExp(`^true\\s*==\\s*${pathPat}\\s*\\.\\s*disposed$`),
    new RegExp(`^${pathPat}\\s*\\.\\s*is_disposed\\s*\\(\\s*\\)$`),
    new RegExp(`^${pathPat}\\s*\\.\\s*is_disposed\\s*\\(\\s*\\)\\s*==\\s*true$`),
    new RegExp(`^true\\s*==\\s*${pathPat}\\s*\\.\\s*is_disposed\\s*\\(\\s*\\)$`),
  ];
  for (const re of posDisposedRes) {
    const m = c.match(re);
    if (m && isTrustedDisposedReceiver(m[1], ctx, shadowedVars)) {
      return { kind: "idempotent-disposed" };
    }
  }

  // 2. Empty target early-return guard (`if self.hooks.is_empty() { return }`)
  const emptyRes = [
    new RegExp(`^${pathPat}\\s*\\.\\s*is_empty\\s*\\(\\s*\\)$`),
    new RegExp(`^${pathPat}\\s*\\.\\s*is_empty\\s*\\(\\s*\\)\\s*==\\s*true$`),
    new RegExp(`^true\\s*==\\s*${pathPat}\\s*\\.\\s*is_empty\\s*\\(\\s*\\)$`),
    new RegExp(`^${pathPat}\\s*\\.\\s*(?:length|len|capacity)\\s*\\(\\s*\\)\\s*==\\s*0$`),
    new RegExp(`^0\\s*==\\s*${pathPat}\\s*\\.\\s*(?:length|len|capacity)\\s*\\(\\s*\\)$`),
  ];
  for (const re of emptyRes) {
    const m = c.match(re);
    if (m) {
      const targetKey = matchTargetExprCanonicalKey(m[1], field, ctx, shadowedVars);
      if (targetKey) return { kind: "empty-target", targetKey };
    }
  }

  return { kind: "untrusted" };
}

function inspectStatementClearance(stmt, field, closureEnums, ctx, shadowedVars, inLoop = false) {
  const eff = emptyClearanceEffect();
  const rawType = field.rawType;
  const colInfo = getCollectionKind(rawType);
  const isRef = isRefType(rawType);
  const targets = resolveCanonicalFieldTargets(field, ctx, shadowedVars);
  if (targets.length === 0) return eff;

  // Check if field holds a closure-bearing enum (prefer exact head type after unwrapping Ref/Option/?)
  let referencedEnum = null;
  const unwrappedFieldType = unwrapOptionalAndRefType(rawType);
  const headEnumMatch = unwrappedFieldType.match(/^((?:@[A-Za-z0-9_]+\.)?[A-Z][A-Za-z0-9_]*)/);
  if (headEnumMatch && closureEnums.has(headEnumMatch[1])) {
    referencedEnum = closureEnums.get(headEnumMatch[1]);
  }

  const boundary = "(?:^|[^A-Za-z0-9_.])";

  // 1. Collection field (Map, Array, SlotPool, FixedArray, Deque, and Ref[...] wrapping any of them)
  if (colInfo) {
    const canReassign = colInfo.wrappedInRef || field.isMut;
    for (const { rawPat, canonKey } of targets) {
      const target = colInfo.wrappedInRef
        ? `${boundary}${rawPat}\\s*\\.\\s*val`
        : `${boundary}${rawPat}`;
      if (colInfo.kind === "FixedArray") {
        if (inLoop) {
          if (
            new RegExp(`${target}\\s*\\[\\s*[a-z_][A-Za-z0-9_]*\\s*\\]\\s*=\\s*None\\b`).test(stmt)
          ) {
            eff.fullKeys.add(canonKey);
          }
          continue;
        }
        if (new RegExp(`${target}\\s*\\.\\s*fill\\s*\\(\\s*None\\s*\\)`).test(stmt)) {
          eff.fullKeys.add(canonKey);
        }
        if (canReassign) {
          if (
            new RegExp(`${target}\\s*=\\s*\\[\\s*\\]`).test(stmt) ||
            new RegExp(`${target}\\s*=\\s*FixedArray\\s*::\\s*make\\s*\\(\\s*0\\b`).test(stmt) ||
            (colInfo.optional && new RegExp(`${target}\\s*=\\s*None\\b`).test(stmt))
          ) {
            eff.fullKeys.add(canonKey);
          }
        }
      } else if (colInfo.kind === "Array" || colInfo.kind === "Deque") {
        if (inLoop) continue;
        // G1: Track `.clear()` and `.shrink_to_fit()` strictly per canonical receiver key `canonKey`.
        if (new RegExp(`${target}\\s*\\.\\s*clear\\s*\\(`).test(stmt)) {
          eff.clearKeys.add(canonKey);
        }
        if (new RegExp(`${target}\\s*\\.\\s*shrink_to_fit\\s*\\(`).test(stmt)) {
          eff.shrinkKeys.add(canonKey);
        }
        if (eff.clearKeys.has(canonKey) && eff.shrinkKeys.has(canonKey)) {
          eff.fullKeys.add(canonKey);
        }
        if (canReassign) {
          if (
            colInfo.kind === "Array" &&
            new RegExp(`${target}\\s*=\\s*(?:\\[\\s*\\]|Array\\s*::\\s*new\\s*\\()`).test(stmt)
          ) {
            eff.fullKeys.add(canonKey);
          }
          if (
            colInfo.kind === "Deque" &&
            new RegExp(
              `${target}\\s*=\\s*(?:@[A-Za-z0-9_]+\\s*\\.\\s*)?(?:Deque\\s*::\\s*)?new\\s*\\(`
            ).test(stmt)
          ) {
            eff.fullKeys.add(canonKey);
          }
          if (colInfo.optional && new RegExp(`${target}\\s*=\\s*None\\b`).test(stmt)) {
            eff.fullKeys.add(canonKey);
          }
        }
      } else {
        if (inLoop) continue;
        // Map, SlotPool
        if (new RegExp(`${target}\\s*\\.\\s*clear\\s*\\(`).test(stmt)) {
          eff.fullKeys.add(canonKey);
        }
        if (canReassign) {
          if (
            colInfo.kind === "Map" &&
            new RegExp(
              `${target}\\s*=\\s*(?:Map\\s*\\(\\s*\\[\\s*\\]\\s*\\)|Map\\s*::\\s*new\\s*\\(|\\{\\s*\\})`
            ).test(stmt)
          ) {
            eff.fullKeys.add(canonKey);
          }
          if (
            colInfo.kind === "SlotPool" &&
            new RegExp(`${target}\\s*=\\s*SlotPool\\s*::\\s*new\\s*\\(`).test(stmt)
          ) {
            eff.fullKeys.add(canonKey);
          }
          if (colInfo.optional && new RegExp(`${target}\\s*=\\s*None\\b`).test(stmt)) {
            eff.fullKeys.add(canonKey);
          }
        }
      }
    }
    return eff;
  }

  if (inLoop) return eff;

  // 1b. @delta.Scoped* interior-mutable container field
  if (isDeltaScopedType(rawType)) {
    const scopedKind = getDeltaScopedKind(rawType);
    for (const { rawPat, canonKey } of targets) {
      if (new RegExp(`${boundary}${rawPat}\\s*\\.\\s*clear\\s*\\(`).test(stmt)) {
        eff.fullKeys.add(canonKey);
      }
      if (
        new RegExp(
          `(?:@(?:delta|core)\\s*\\.\\s*)?${escapeRegExp(scopedKind)}\\s*::\\s*clear\\s*\\(\\s*${rawPat}\\s*\\)`
        ).test(stmt)
      ) {
        eff.fullKeys.add(canonKey);
      }
    }
    return eff;
  }

  // 2. Closure-bearing enum field (Ref[Enum] or mut Enum or Enum? or Option[Enum])
  if (referencedEnum) {
    const nonClosureVariants = referencedEnum.variants
      .filter((v) => !v.hasClosure)
      .map((v) => v.name);
    const optionalEnum =
      /\?\s*\]?$|\?$/.test(rawType) ||
      /^(?:Ref\s*\[\s*)?(?:@[A-Za-z0-9_]+\s*\.\s*)?Option\s*\[/.test(rawType.trim());

    for (const { rawPat, canonKey, isBoundVar } of targets) {
      if (optionalEnum) {
        if (isRef && new RegExp(`${boundary}${rawPat}\\s*\\.\\s*val\\s*=\\s*None\\b`).test(stmt)) {
          eff.fullKeys.add(canonKey);
        } else if (!isRef && field.isMut && !isBoundVar && new RegExp(`${boundary}${rawPat}\\s*=\\s*None\\b`).test(stmt)) {
          eff.fullKeys.add(canonKey);
        }
      }
      if (nonClosureVariants.length > 0) {
        const variantAlternation = nonClosureVariants.join("|");
        const rhsPattern = `(?:(?:@[A-Za-z0-9_]+\\s*\\.\\s*)?${escapeRegExp(referencedEnum.name)}\\s*::\\s*)?(?:${variantAlternation})\\b`;
        if (isRef && new RegExp(`${boundary}${rawPat}\\s*\\.\\s*val\\s*=\\s*${rhsPattern}`).test(stmt)) {
          eff.fullKeys.add(canonKey);
        } else if (
          !isRef &&
          field.isMut &&
          !isBoundVar &&
          new RegExp(`${boundary}${rawPat}\\s*=\\s*${rhsPattern}`).test(stmt)
        ) {
          eff.fullKeys.add(canonKey);
        }
      }
    }
    return eff;
  }

  // 3. Direct Ref[(... -> ...)?] field: `.val = None`
  if (isRef) {
    if (!/\?\s*\]$/.test(rawType)) return eff;
    for (const { rawPat, canonKey } of targets) {
      if (new RegExp(`${boundary}${rawPat}\\s*\\.\\s*val\\s*=\\s*None\\b`).test(stmt)) {
        eff.fullKeys.add(canonKey);
      }
    }
    return eff;
  }

  // 4. Direct mutable optional closure field (`mut f : (... -> ...)?`): `.f = None`
  if (field.isMut && /\?$/.test(rawType)) {
    for (const { rawPat, canonKey, isBoundVar } of targets) {
      if (!isBoundVar && new RegExp(`${boundary}${rawPat}\\s*=\\s*None\\b`).test(stmt)) {
        eff.fullKeys.add(canonKey);
      }
    }
    return eff;
  }

  return eff;
}

// Strip uninvoked nested closure literals (`=> ...`) and non-empty nested `{ ... }` blocks
// from a single flat statement so dead closures or nested conditionals inside expressions
// (e.g. `let _f = () => { self.hooks.clear(); self.hooks.shrink_to_fit() }`) cannot masquerade
// as unconditional cleanup statements.
function stripNestedClosuresAndBlocks(stmt) {
  let out = "";
  const n = stmt.length;
  let i = 0;
  while (i < n) {
    if (stmt[i] === "=" && i + 1 < n && stmt[i + 1] === ">") {
      // Skip arrow closure body up to the matching closing paren/bracket/comma at current nesting
      out += "=>";
      i += 2;
      let paren = 0;
      let bracket = 0;
      let brace = 0;
      while (i < n) {
        const ch = stmt[i];
        if (ch === "(") paren++;
        else if (ch === ")") {
          if (paren === 0 && bracket === 0 && brace === 0) break;
          paren--;
        } else if (ch === "[") bracket++;
        else if (ch === "]") {
          if (paren === 0 && bracket === 0 && brace === 0) break;
          bracket--;
        } else if (ch === "{") brace++;
        else if (ch === "}") {
          if (paren === 0 && bracket === 0 && brace === 0) break;
          brace--;
        } else if (ch === "," && paren === 0 && bracket === 0 && brace === 0) {
          break;
        }
        i++;
      }
      continue;
    }
    if (stmt[i] === "{") {
      const closeIdx = findMatchingDelim(stmt, i, "{", "}");
      if (closeIdx > i) {
        out += "{}";
        i = closeIdx + 1;
        continue;
      }
    }
    out += stmt[i];
    i++;
  }
  return out;
}

function evaluateItemsClearance(items, startIdx, field, closureEnums, ctx, baseShadowed) {
  let acc = emptyClearanceEffect();
  const shadowed = new Set(baseShadowed);

  for (let idx = startIdx; idx < items.length; idx++) {
    const item = items[idx];

    if (item.kind === "let") {
      // Evaluate RHS before shadowing `item.varName` (e.g., `let removed = self.list_bindings.clear()`)
      if (item.rhs) {
        const rhsItems = parseBlockItems(item.rhs);
        const rhsEff = evaluateItemsClearance(rhsItems, 0, field, closureEnums, ctx, shadowed);
        acc = seqClearanceEffect(acc, rhsEff);
      }
      shadowed.add(item.varName);
      continue;
    }

    if (item.kind === "stmt") {
      // Unwrap outer `ignore(...)` or `(...)` so `ignore(if flag { ... })` is parsed structurally
      const trimmedStmt = stripOuterParens(item.text);
      const ignoreMatch = trimmedStmt.match(/^ignore\s*\(/);
      if (ignoreMatch) {
        const openIdx = ignoreMatch[0].length - 1;
        const closeIdx = findMatchingDelim(trimmedStmt, openIdx, "(", ")");
        if (closeIdx === trimmedStmt.length - 1) {
          const inner = trimmedStmt.slice(openIdx + 1, closeIdx).trim();
          const innerItems = parseBlockItems(inner);
          const innerEff = evaluateItemsClearance(innerItems, 0, field, closureEnums, ctx, shadowed);
          acc = seqClearanceEffect(acc, innerEff);
          continue;
        }
      }

      const flatStmt = stripNestedClosuresAndBlocks(trimmedStmt);
      const directEff = inspectStatementClearance(flatStmt, field, closureEnums, ctx, shadowed, false);
      acc = seqClearanceEffect(acc, directEff);

      if (ctx.resolveCallees) {
        const callees = ctx.resolveCallees(flatStmt, ctx, shadowed);
        for (const c of callees) {
          const rootKey = [...(c.rootMap ? c.rootMap.entries() : [])]
            .map(([k, v]) => `${k}=${v}`)
            .sort()
            .join(",");
          const bKey = c.boundVarMap && c.boundVarMap.has(field.name)
            ? [...c.boundVarMap.get(field.name).entries()]
                .map(([k, v]) => `${k}=${v}`)
                .sort()
                .join(",")
            : "";
          const callKey = `${c.fn.file}:${c.fn.line}|${c.viaField || ""}|${rootKey}|${bKey}`;
          if (ctx.callStack && ctx.callStack.has(callKey)) continue;
          const nextStack = new Set(ctx.callStack || []);
          nextStack.add(callKey);
          const calleeCtx = {
            rootMap: c.rootMap || new Map(),
            boundVarMap: c.boundVarMap || new Map(),
            ownerFields: c.viaField ? [c.viaField] : [],
            viaField: c.viaField || null,
            holderName: c.holderName || null,
            allowDot: c.allowDot !== false,
            resolveCallees: ctx.resolveCallees,
            callStack: nextStack,
          };
          const calleeRes = inspectFieldClearanceInCode(
            c.fn.body,
            field,
            calleeCtx,
            closureEnums,
            calleeCtx.ownerFields,
            calleeCtx.allowDot
          );
          acc = seqClearanceEffect(acc, calleeRes);
        }
      }
      continue;
    }

    if (item.kind === "block") {
      const subItems = parseBlockItems(item.body);
      const subEff = evaluateItemsClearance(subItems, 0, field, closureEnums, ctx, new Set(shadowed));
      acc = seqClearanceEffect(acc, subEff);
      continue;
    }

    if (item.kind === "loop") {
      // Only FixedArray indexed `target[i] = None` loops count as loop-based clearance
      const colInfo = getCollectionKind(field.rawType);
      if (colInfo && colInfo.kind === "FixedArray") {
        const loopEff = inspectStatementClearance(item.body, field, closureEnums, ctx, shadowed, true);
        acc = seqClearanceEffect(acc, loopEff);
      }
      continue;
    }

    if (item.kind === "if") {
      if (item.hasElse) {
        const nonDivergingEffects = [];
        for (const br of item.branches) {
          if (blockIsDiverging(br.body)) continue;
          const brItems = parseBlockItems(unwrapClosureBody(br.body));
          nonDivergingEffects.push(
            evaluateItemsClearance(brItems, 0, field, closureEnums, ctx, new Set(shadowed))
          );
        }
        if (nonDivergingEffects.length > 0) {
          acc = seqClearanceEffect(acc, intersectClearanceEffects(nonDivergingEffects));
        }
      } else if (item.branches.length === 1) {
        const br = item.branches[0];
        const guard = classifySingleSidedGuard(br.cond, field, ctx, shadowed);
        if (guard.kind === "idempotent-disposed") {
          const brItems = parseBlockItems(unwrapClosureBody(br.body));
          const brEff = evaluateItemsClearance(brItems, 0, field, closureEnums, ctx, new Set(shadowed));
          acc = seqClearanceEffect(acc, brEff);
        } else if (guard.kind === "non-empty-target") {
          const brItems = parseBlockItems(unwrapClosureBody(br.body));
          const brEff = evaluateItemsClearance(brItems, 0, field, closureEnums, ctx, new Set(shadowed));
          acc = seqClearanceEffect(acc, filterClearanceEffectToKey(brEff, guard.targetKey));
        } else if (blockAlwaysReturns(br.body)) {
          // Single-sided early-return guard (`if <cond> { return }`)
          const erGuard = classifyEarlyReturnGuard(br.cond, field, ctx, shadowed);
          if (erGuard.kind === "idempotent-disposed") {
            // Idempotent early return (e.g. `if self.disposed { return }`): subsequent statements still run on live path
            continue;
          } else if (erGuard.kind === "empty-target") {
            const restEff = evaluateItemsClearance(items, idx + 1, field, closureEnums, ctx, shadowed);
            acc = seqClearanceEffect(acc, filterClearanceEffectToKey(restEff, erGuard.targetKey));
            break;
          } else {
            // Arbitrary early-return guard (`if flag { return }`): subsequent statements are not guaranteed
            break;
          }
        }
        // Otherwise: untrusted single-sided business boolean guard -> do not lift effects
      }
      continue;
    }

    if (item.kind === "match") {
      const nonDivergingEffects = [];
      for (const armBody of item.arms) {
        if (blockIsDiverging(armBody)) continue;
        const armItems = parseBlockItems(unwrapClosureBody(armBody));
        nonDivergingEffects.push(
          evaluateItemsClearance(armItems, 0, field, closureEnums, ctx, new Set(shadowed))
        );
      }
      if (nonDivergingEffects.length > 0) {
        acc = seqClearanceEffect(acc, intersectClearanceEffects(nonDivergingEffects));
      }
      continue;
    }
  }

  return acc;
}

// Verify whether `code` explicitly clears `field` (strictly grouped by normalized canonical
// receiver key and respecting structured `if/else` & single-sided guard semantics).
// Never falls back to bare field name when `boundVars` is null/empty.
function inspectFieldClearanceInCode(
  code,
  field,
  boundVarsOrCtx,
  closureEnums,
  ownerCoreFieldNames,
  allowDotField = true
) {
  let ctx;
  if (
    boundVarsOrCtx &&
    typeof boundVarsOrCtx === "object" &&
    !(boundVarsOrCtx instanceof Set) &&
    !Array.isArray(boundVarsOrCtx) &&
    ("rootMap" in boundVarsOrCtx || "boundVarMap" in boundVarsOrCtx)
  ) {
    ctx = boundVarsOrCtx;
  } else {
    // Legacy/direct call compatibility: strictly no bare `[fname]` fallback
    const varsToCheck = new Set(boundVarsOrCtx ? [...boundVarsOrCtx] : []);
    const boundVarMap = new Map();
    if (varsToCheck.size > 0) {
      const fmap = new Map();
      for (const v of varsToCheck) fmap.set(v, `@var:${v}`);
      boundVarMap.set(field.name, fmap);
    }
    ctx = {
      rootMap: new Map(),
      boundVarMap,
      ownerFields: ownerCoreFieldNames || [],
      allowDot: allowDotField,
      resolveCallees: null,
      callStack: new Set(),
    };
  }

  const body = unwrapClosureBody(code);
  const items = parseBlockItems(body);
  const eff = evaluateItemsClearance(items, 0, field, closureEnums, ctx, new Set());
  return {
    cleared: eff.fullKeys.size > 0,
    hasClear: eff.clearKeys.size > 0,
    hasShrinkToFit: eff.shrinkKeys.size > 0,
    fullKeys: eff.fullKeys,
    clearKeys: eff.clearKeys,
    shrinkKeys: eff.shrinkKeys,
  };
}

function isFieldClearedInCode(
  code,
  field,
  boundVars,
  closureEnums,
  ownerCoreFieldNames,
  allowDotField = true
) {
  return inspectFieldClearanceInCode(
    code,
    field,
    boundVars,
    closureEnums,
    ownerCoreFieldNames,
    allowDotField
  ).cleared;
}

function isFieldClearedInUnitGroup(units, field, closureEnums, getUnitParams) {
  let merged = emptyClearanceEffect();
  for (const unit of units) {
    const params = getUnitParams(unit);
    const info = inspectFieldClearanceInCode(
      params.code,
      field,
      params.ctx || params.boundVars,
      closureEnums,
      params.ownerFields,
      params.allowDot
    );
    merged = seqClearanceEffect(merged, info);
    if (merged.fullKeys.size > 0) return true;
  }
  return false;
}

// ---------------------------------------------------------------------------
// 4. Analyze all packages structurally (zero hardcoded struct whitelists)
// ---------------------------------------------------------------------------
function auditRoot(rootDir) {
  const srcDir = path.join(rootDir, "src");
  if (!fs.existsSync(srcDir)) {
    return {
      ok: false,
      missingSrc: true,
      filesCount: 0,
      auditedRecords: [],
      totalClosureEnums: 0,
      violations: [`missing src directory under ${rootDir}`],
      unknowns: [],
    };
  }

  const prodFiles = collectProductionMbtFiles(srcDir);
  const pkgFilesMap = new Map();
  for (const f of prodFiles) {
    const pkgDir = path.relative(rootDir, path.dirname(f)).split(path.sep).join("/");
    if (!pkgFilesMap.has(pkgDir)) pkgFilesMap.set(pkgDir, []);
    pkgFilesMap.get(pkgDir).push(f);
  }

  const violations = [];
  const unknowns = [];
  const auditedRecords = [];
  let totalClosureEnums = 0;

  // Pre-parse all packages so cross-package `pub` closure-bearing enums & structs are tracked
  const parsedPackages = new Map();
  const publicClosureEnums = new Map(); // `@pkgName.EnumName` -> { pkgDir, enumDecl }
  const publicClosureStructs = new Map(); // `@pkgName.StructName` -> { pkgDir, structDecl }

  for (const [pkgDir, files] of [...pkgFilesMap.entries()].sort()) {
    const pkgEnums = [];
    const pkgStructs = [];
    const pkgFuncs = [];
    const pkgCleanSrcs = [];

    for (const fullFile of files) {
      const relFile = path.relative(rootDir, fullFile).split(path.sep).join("/");
      const rawSrc = fs.readFileSync(fullFile, "utf8").replace(/\r\n/g, "\n");
      const cleanSrc = stripCommentsAndStrings(rawSrc);
      const parsed = parseTopLevelDecls(cleanSrc, relFile);
      pkgEnums.push(...parsed.enums);
      pkgStructs.push(...parsed.structs);
      pkgFuncs.push(...parsed.funcs);
      pkgCleanSrcs.push(cleanSrc);
    }

    const pkgShortName = path.basename(pkgDir);
    const structByName = new Map(pkgStructs.map((s) => [s.name, s]));
    const directHolderMap = new Map(); // childStructName -> Array<{ holderName, fieldName }>
    for (const s of pkgStructs) {
      for (const f of s.fields) {
        if (isCollectionType(f.rawType)) continue;
        for (const other of pkgStructs) {
          if (other.name === s.name) continue;
          if (makeTypeNameRe(other.name).test(f.rawType)) {
            if (!directHolderMap.has(other.name)) directHolderMap.set(other.name, []);
            directHolderMap.get(other.name).push({ holderName: s.name, fieldName: f.name });
          }
        }
      }
    }

    parsedPackages.set(pkgDir, {
      pkgDir,
      pkgShortName,
      pkgEnums,
      pkgStructs,
      pkgFuncs,
      pkgCleanSrcs,
      structByName,
      directHolderMap,
      // Converged per-package closure sets populated by joint cross-package fixed-point below
      closureEnums: new Map(),
      directClosureStructs: new Set(),
      structDirectFields: new Map(),
      closureHoldingStructs: new Set(),
      passiveWrapperStructs: new Set(),
      entryOwners: new Map(),
      containerEntryFields: new Map(),
      containerFieldSeen: new Set(),
    });
  }

  // Shared package-level structural helpers (used in both Pass 0 fixed-point and Pass 1 audit)
  function functionsForStructInPkg(pkgData, sName) {
    const matched = [];
    for (const fn of pkgData.pkgFuncs) {
      if (fn.name.startsWith(`${sName}::`)) {
        matched.push(fn);
      } else if (!fn.name.includes("::") && returnsStructType(fn, sName)) {
        matched.push(fn);
      }
    }
    return matched;
  }

  function teardownMethodsForStructInPkg(pkgData, sName) {
    const s = pkgData.structByName.get(sName);
    const result = [];
    for (const fn of pkgData.pkgFuncs) {
      if (
        fn.name === `${sName}::dispose` ||
        fn.name === `${sName}::destroy_wire` ||
        fn.name === `${sName}::clear_roots`
      ) {
        result.push({ fn, viaField: null, holderName: null });
      }
    }
    if (s && !s.vis.startsWith("pub")) {
      const holders = pkgData.directHolderMap.get(sName) || [];
      for (const h of holders) {
        for (const fn of pkgData.pkgFuncs) {
          if (
            fn.name === `${h.holderName}::dispose` ||
            fn.name === `${h.holderName}::destroy_wire`
          ) {
            result.push({ fn, viaField: h.fieldName, holderName: h.holderName });
          }
        }
      }
    }
    return result;
  }

  function hasOwnerScopeField(s) {
    return s.fields.some((f) => /\bOwnerScope\b/.test(f.rawType));
  }

  function ownsRootDeltaRuntimeInPkg(pkgData, s) {
    if (hasOwnerScopeField(s)) return false;
    const hasRtField = s.fields.some((f) => /\bRuntime\b/.test(f.rawType));
    if (!hasRtField) return false;
    const fns = functionsForStructInPkg(pkgData, s.name);
    return fns.some((fn) => /Runtime::new\s*\(/.test(fn.body));
  }

  // Pass 0 (joint cross-package fixed-point):
  // Converge closure-bearing enums (direct `->`, `@delta.Scoped*`, multi-hop closure enums,
  // and closure-holding struct payloads), direct closure structs, G3 non-`pub` passive wrapper
  // structs (unwrapping `Ref[...]` / `Option[...]` / `?`), collection container holders, and
  // cross-package `pub` closure-holding structs (including transitive collection-backed `pub`
  // structs such as `@shell.DropRouter`, excluding root `@delta.Runtime` owners and excluding
  // `pub` structs that only hold private sub-cores without direct closures or closure collections).
  let globalChanged = true;
  while (globalChanged) {
    globalChanged = false;

    for (const [pkgDir, pkgData] of [...parsedPackages.entries()].sort()) {
      const {
        pkgShortName,
        pkgEnums,
        pkgStructs,
        closureEnums,
        directClosureStructs,
        structDirectFields,
        closureHoldingStructs,
        passiveWrapperStructs,
        entryOwners,
        containerEntryFields,
        containerFieldSeen,
      } = pkgData;

      // (a) Sync cross-package `publicClosureEnums` visible in this package
      for (const [qualName, info] of publicClosureEnums.entries()) {
        if (info.pkgDir === pkgDir) continue;
        if (!closureEnums.has(qualName)) {
          closureEnums.set(qualName, info.enumDecl);
          globalChanged = true;
        }
      }

      // (b) G2 fixed-point enum variant classification: direct `->`, `@delta.ScopedAction` /
      //     `@delta.ScopedCallback[...]`, `@delta.ScopedCell[...]` wrapping closures/enums/structs,
      //     and 2-hop/multi-hop references to local/cross-package closure enums or closure structs.
      for (const e of pkgEnums) {
        let enumHasClosure = false;
        for (const v of e.variants) {
          if (!v.hasClosure && v.payload) {
            let matched = false;
            for (const ename of closureEnums.keys()) {
              if (makeTypeNameRe(ename).test(v.payload)) {
                matched = true;
                break;
              }
            }
            if (!matched) {
              for (const sName of closureHoldingStructs) {
                if (makeTypeNameRe(sName).test(v.payload)) {
                  matched = true;
                  break;
                }
              }
            }
            if (!matched) {
              for (const [qualStruct, info] of publicClosureStructs.entries()) {
                if (info.pkgDir === pkgDir) continue;
                if (makeTypeNameRe(qualStruct).test(v.payload)) {
                  matched = true;
                  break;
                }
              }
            }
            if (matched) {
              v.hasClosure = true;
              globalChanged = true;
            }
          }
          if (v.hasClosure) enumHasClosure = true;
        }
        if (enumHasClosure) {
          if (!closureEnums.has(e.name)) {
            closureEnums.set(e.name, e);
            globalChanged = true;
          }
          if (e.vis.startsWith("pub")) {
            const qualEnum = `@${pkgShortName}.${e.name}`;
            if (!publicClosureEnums.has(qualEnum)) {
              publicClosureEnums.set(qualEnum, { pkgDir, enumDecl: e });
              globalChanged = true;
            }
          }
        }
      }

      // (c) Discover direct closure / `@delta.Scoped*` / closure-enum struct fields
      for (const s of pkgStructs) {
        const existingFields = structDirectFields.get(s.name) || [];
        const seenFieldNames = new Set(existingFields.map((d) => d.field.name));
        for (const f of s.fields) {
          if (seenFieldNames.has(f.name)) continue;
          const hasDirectArrow =
            f.rawType.includes("->") || containsWrappedDeltaScopedClosure(f.rawType);
          const isDeltaScoped = isDeltaScopedClosureType(
            f.rawType,
            closureEnums,
            closureHoldingStructs,
            publicClosureStructs,
            pkgDir
          );
          let hasClosureEnum = false;
          for (const ename of closureEnums.keys()) {
            if (makeTypeNameRe(ename).test(f.rawType)) {
              hasClosureEnum = true;
              break;
            }
          }
          if (hasDirectArrow || isDeltaScoped || hasClosureEnum) {
            const kind = isDeltaScoped
              ? "delta-scoped"
              : hasDirectArrow
                ? "direct-closure"
                : "closure-enum";
            existingFields.push({ field: f, kind });
            seenFieldNames.add(f.name);
            structDirectFields.set(s.name, existingFields);
            if (!directClosureStructs.has(s.name)) {
              directClosureStructs.add(s.name);
              globalChanged = true;
            }
            if (!closureHoldingStructs.has(s.name)) {
              closureHoldingStructs.add(s.name);
              globalChanged = true;
            }
          }
        }
      }

      // (d) G3 non-`pub` passive wrapper structs (including `T?`, `Option[T]`, `Ref[T?]`) &
      //     collection container propagation (local + cross-package `publicClosureStructs`)
      for (const s of pkgStructs) {
        if (
          !closureHoldingStructs.has(s.name) &&
          !s.vis.startsWith("pub") &&
          !hasOwnerScopeField(s) &&
          teardownMethodsForStructInPkg(pkgData, s.name).length === 0 &&
          !ownsRootDeltaRuntimeInPkg(pkgData, s)
        ) {
          let wrapsClosureStruct = false;
          for (const f of s.fields) {
            const trimmedType = f.rawType.trim();
            if (isCollectionType(trimmedType)) continue;
            const unwrappedType = unwrapOptionalAndRefType(trimmedType);
            for (const targetName of closureHoldingStructs) {
              if (targetName === s.name) continue;
              if (makeTypeNameRe(targetName).test(unwrappedType)) {
                wrapsClosureStruct = true;
                break;
              }
            }
            if (wrapsClosureStruct) break;
            for (const [qualTarget, info] of publicClosureStructs.entries()) {
              if (info.pkgDir === pkgDir) continue;
              if (makeTypeNameRe(qualTarget).test(unwrappedType)) {
                wrapsClosureStruct = true;
                break;
              }
            }
            if (wrapsClosureStruct) break;
          }
          if (wrapsClosureStruct) {
            closureHoldingStructs.add(s.name);
            passiveWrapperStructs.add(s.name);
            globalChanged = true;
          }
        }

        for (const f of s.fields) {
          if (!isCollectionType(f.rawType)) continue;
          // Local closure-holding structs (all visibilities: priv, internal, pub)
          for (const targetName of [...closureHoldingStructs]) {
            if (targetName === s.name) continue;
            if (!makeTypeNameRe(targetName).test(f.rawType)) continue;
            const seenKey = `${s.name}.${f.name}.${targetName}`;
            if (containerFieldSeen.has(seenKey)) continue;
            containerFieldSeen.add(seenKey);
            if (!entryOwners.has(targetName)) entryOwners.set(targetName, []);
            entryOwners.get(targetName).push({ ownerStruct: s.name, ownerField: f });
            if (!containerEntryFields.has(s.name)) containerEntryFields.set(s.name, []);
            containerEntryFields.get(s.name).push({ field: f, entryStructName: targetName });
            closureHoldingStructs.add(s.name);
            globalChanged = true;
          }
          // Cross-package `pub` closure-bearing structs
          for (const [qualTarget, info] of publicClosureStructs.entries()) {
            if (info.pkgDir === pkgDir) continue;
            if (!makeTypeNameRe(qualTarget).test(f.rawType)) continue;
            const seenKey = `${s.name}.${f.name}.${qualTarget}`;
            if (containerFieldSeen.has(seenKey)) continue;
            containerFieldSeen.add(seenKey);
            if (!containerEntryFields.has(s.name)) containerEntryFields.set(s.name, []);
            containerEntryFields.get(s.name).push({ field: f, entryStructName: qualTarget });
            closureHoldingStructs.add(s.name);
            globalChanged = true;
          }
        }
      }

      // (e) Export transitive `pub` closure-holding structs (excluding root `@delta.Runtime` owners)
      for (const s of pkgStructs) {
        if (!s.vis.startsWith("pub")) continue;
        if (!closureHoldingStructs.has(s.name)) continue;
        if (ownsRootDeltaRuntimeInPkg(pkgData, s)) continue;
        const qualStruct = `@${pkgShortName}.${s.name}`;
        if (!publicClosureStructs.has(qualStruct)) {
          publicClosureStructs.set(qualStruct, { pkgDir, structDecl: s });
          globalChanged = true;
        }
      }
    }
  }

  // Count totalClosureEnums strictly after fixed-point convergence
  for (const [, pkgData] of [...parsedPackages.entries()].sort()) {
    for (const e of pkgData.pkgEnums) {
      if (e.variants.some((v) => v.hasClosure)) {
        totalClosureEnums++;
      }
    }
  }

  // Track audited `subsystem-dispose` records for Pass 2 cross-package parent/scope verification
  const subsystemRecords = [];

  for (const [pkgDir, pkgData] of [...parsedPackages.entries()].sort()) {
    const {
      pkgShortName,
      pkgStructs,
      pkgFuncs,
      pkgCleanSrcs,
      structByName,
      closureEnums,
      directClosureStructs,
      structDirectFields,
      passiveWrapperStructs,
      entryOwners,
      containerEntryFields,
    } = pkgData;

    const teardownMethodsForStruct = (sName) => teardownMethodsForStructInPkg(pkgData, sName);
    const ownsRootDeltaRuntime = (s) => ownsRootDeltaRuntimeInPkg(pkgData, s);

    // All structs that must be audited in this package.
    // G3 gating: a passive wrapper struct is audited ONLY when held by a container field
    // (`entryOwners.has(s.name)`), preventing top-level singletons or stack-only wrappers
    // from triggering false `unknown > 0`.
    const auditStructNames = new Set([
      ...directClosureStructs,
      ...containerEntryFields.keys(),
    ]);
    for (const wName of passiveWrapperStructs) {
      if (entryOwners.has(wName)) {
        auditStructNames.add(wName);
      }
    }

    // Helper: find constructor functions for struct S
    function constructorsForStruct(s) {
      const sName = s.name;
      const result = [];
      const seen = new Set();
      for (const fn of pkgFuncs) {
        const retMatches = returnsStructType(fn, sName);
        const constructsLit = bodyConstructsStructLiteral(fn.body, s);
        const isOtherTypeMethod = fn.name.includes("::") && !fn.name.startsWith(`${sName}::`);
        if (retMatches) {
          if (isOtherTypeMethod && !constructsLit) continue;
          if (takesParamOfType(fn, sName) && !constructsLit) continue;
          if (!seen.has(fn)) {
            seen.add(fn);
            result.push({ fn, constructsLit });
          }
        } else if (bodyHasExplicitTypedStructLiteral(fn.body, s)) {
          if (!seen.has(fn)) {
            seen.add(fn);
            result.push({ fn, constructsLit: true });
          }
        }
      }
      return result;
    }

    // Helper: traverse reachable same-package helper functions invoked from a code snippet,
    // propagating exact canonical receiver mappings (`rootMap` & `boundVarMap`) so callee
    // parameter renames (`widget : S`) normalize back to caller receivers (`w.dq`) while
    // rejecting unrelated receivers (`shrink_dq_helper(other)`).
    function collectReachableCalleesFromCode(
      code,
      sName,
      allFieldNames,
      callerRootMap,
      callerBoundVarMap,
      callerAllowDot,
      callerViaField,
      callerHolderName,
      excludedFuncs = null,
      shadowedVars = null
    ) {
      const sRe = makeTypeNameRe(sName);
      const holderRe = callerHolderName ? makeTypeNameRe(callerHolderName) : null;
      const reached = [];
      const rootMap = callerRootMap || new Map();
      const boundVarMap = callerBoundVarMap || new Map();
      const shadowed = shadowedVars || new Set();

      const resolveStructArgCanonRoot = (expr) => {
        if (!callerAllowDot) return null;
        if (!callerViaField) {
          if (rootMap.has(expr) && !shadowed.has(expr)) {
            return rootMap.get(expr);
          }
          return null;
        }
        for (const [localVar, canonRoot] of rootMap.entries()) {
          if (shadowed.has(localVar)) continue;
          if (expr === `${localVar}.${callerViaField}`) {
            return `${canonRoot}.${callerViaField}`;
          }
        }
        return null;
      };

      const resolveHolderArgCanonRoot = (expr) => {
        if (!callerAllowDot || !callerViaField) return null;
        if (rootMap.has(expr) && !shadowed.has(expr)) {
          return rootMap.get(expr);
        }
        return null;
      };

      const propagateFieldArg = (expr, paramName, dstBoundVarMap) => {
        let added = false;
        for (const fname of allFieldNames) {
          const fmap = boundVarMap.get(fname);
          if (fmap && fmap.has(expr) && !shadowed.has(expr)) {
            if (!dstBoundVarMap.has(fname)) dstBoundVarMap.set(fname, new Map());
            dstBoundVarMap.get(fname).set(paramName, fmap.get(expr));
            added = true;
            continue;
          }
          if (callerAllowDot) {
            for (const [localVar, canonRoot] of rootMap.entries()) {
              if (shadowed.has(localVar)) continue;
              if (!callerViaField && expr === `${localVar}.${fname}`) {
                if (!dstBoundVarMap.has(fname)) dstBoundVarMap.set(fname, new Map());
                dstBoundVarMap.get(fname).set(paramName, `${canonRoot}.${fname}`);
                added = true;
              } else if (callerViaField && expr === `${localVar}.${callerViaField}.${fname}`) {
                if (!dstBoundVarMap.has(fname)) dstBoundVarMap.set(fname, new Map());
                dstBoundVarMap.get(fname).set(paramName, `${canonRoot}.${callerViaField}.${fname}`);
                added = true;
              }
            }
          }
        }
        return added;
      };

      for (const callee of pkgFuncs) {
        if (excludedFuncs && excludedFuncs.has(callee)) continue;

        if (callee.name.includes("::")) {
          const [ownerType, methodName] = callee.name.split("::");
          if (ownerType === sName) {
            const mcalls = extractMethodCallsWithReceivers(code, sName, methodName);
            const recvParamName =
              (callee.parsedParams[0] && callee.parsedParams[0].name) || "self";
            for (const mc of mcalls) {
              const canonRoot = resolveStructArgCanonRoot(mc.receiver);
              if (!canonRoot) continue;
              const callRootMap = new Map([[recvParamName, canonRoot]]);
              const callBoundVarMap = new Map();
              for (let idx = 0; idx < mc.args.length; idx++) {
                const mapped = matchArgToCalleeParam(
                  mc.args[idx],
                  idx + 1,
                  callee.parsedParams
                );
                if (!mapped || !mapped.paramName) continue;
                const expr = mapped.expr.replace(/\s*\.\s*/g, ".").trim();
                propagateFieldArg(expr, mapped.paramName, callBoundVarMap);
              }
              reached.push({
                fn: callee,
                allowDot: true,
                viaField: null,
                holderName: null,
                rootMap: callRootMap,
                boundVarMap: callBoundVarMap,
              });
            }
          } else if (callerViaField && callerHolderName && ownerType === callerHolderName) {
            const mcalls = extractMethodCallsWithReceivers(code, callerHolderName, methodName);
            const recvParamName =
              (callee.parsedParams[0] && callee.parsedParams[0].name) || "self";
            for (const mc of mcalls) {
              const canonRoot = resolveHolderArgCanonRoot(mc.receiver);
              if (!canonRoot) continue;
              const callRootMap = new Map([[recvParamName, canonRoot]]);
              const callBoundVarMap = new Map();
              for (let idx = 0; idx < mc.args.length; idx++) {
                const mapped = matchArgToCalleeParam(
                  mc.args[idx],
                  idx + 1,
                  callee.parsedParams
                );
                if (!mapped || !mapped.paramName) continue;
                const expr = mapped.expr.replace(/\s*\.\s*/g, ".").trim();
                propagateFieldArg(expr, mapped.paramName, callBoundVarMap);
              }
              reached.push({
                fn: callee,
                allowDot: true,
                viaField: callerViaField,
                holderName: callerHolderName,
                rootMap: callRootMap,
                boundVarMap: callBoundVarMap,
              });
            }
          }
          continue;
        }

        const calls = extractBareCalls(code, callee.name);
        if (calls.length === 0) continue;

        for (const argList of calls) {
          const callRootMap = new Map();
          const callBoundVarMap = new Map();
          let callViaField = null;
          let callHolderName = null;
          let hasStructRoot = false;
          let hasHolderRoot = false;

          for (let idx = 0; idx < argList.length; idx++) {
            const mapped = matchArgToCalleeParam(argList[idx], idx, callee.parsedParams);
            if (!mapped || !mapped.paramName) continue;
            const paramDecl = callee.parsedParams.find((p) => p.name === mapped.paramName);
            const paramType = paramDecl ? paramDecl.type : "";
            const expr = mapped.expr.replace(/\s*\.\s*/g, ".").trim();

            if (paramType && sRe.test(paramType)) {
              const canonRoot = resolveStructArgCanonRoot(expr);
              if (canonRoot) {
                callRootMap.set(mapped.paramName, canonRoot);
                hasStructRoot = true;
              }
            } else if (holderRe && paramType && holderRe.test(paramType) && callerViaField) {
              const canonRoot = resolveHolderArgCanonRoot(expr);
              if (canonRoot) {
                callRootMap.set(mapped.paramName, canonRoot);
                callViaField = callerViaField;
                callHolderName = callerHolderName;
                hasHolderRoot = true;
              }
            }

            propagateFieldArg(expr, mapped.paramName, callBoundVarMap);
          }

          if (hasStructRoot) {
            reached.push({
              fn: callee,
              allowDot: true,
              viaField: null,
              holderName: null,
              rootMap: callRootMap,
              boundVarMap: callBoundVarMap,
            });
          } else if (hasHolderRoot) {
            reached.push({
              fn: callee,
              allowDot: true,
              viaField: callViaField,
              holderName: callHolderName,
              rootMap: callRootMap,
              boundVarMap: callBoundVarMap,
            });
          } else if (callBoundVarMap.size > 0) {
            reached.push({
              fn: callee,
              allowDot: false,
              viaField: null,
              holderName: null,
              rootMap: new Map(),
              boundVarMap: callBoundVarMap,
            });
          }
        }
      }
      return reached;
    }

    function mergeRootMaps(targetMap, addMap) {
      let changed = false;
      if (!addMap) return false;
      for (const [k, v] of addMap.entries()) {
        if (!targetMap.has(k)) {
          targetMap.set(k, v);
          changed = true;
        }
      }
      return changed;
    }

    function mergeBoundVarMaps(targetMap, addMap) {
      let changed = false;
      if (!addMap) return false;
      for (const [fname, fmap] of addMap.entries()) {
        if (!targetMap.has(fname)) {
          targetMap.set(fname, new Map(fmap));
          changed = true;
        } else {
          const dst = targetMap.get(fname);
          for (const [k, v] of fmap.entries()) {
            if (!dst.has(k)) {
              dst.set(k, v);
              changed = true;
            }
          }
        }
      }
      return changed;
    }

    // Collect all reachable cleanup contexts (fn + rootMap + boundVarMap) from a single constructor seed
    function reachableScopeContexts(sName, seedFuncs, allFieldNames, excludedFuncs = null) {
      const sDecl = structByName.get(sName);
      const states = new Map(); // fn -> { fn, allowDot, rootMap, boundVarMap }
      const queue = [];

      for (const fn of seedFuncs) {
        const varRoots = extractStructVarRoots(fn.body, sDecl);
        const initRootMap = new Map();
        for (const r of varRoots) initRootMap.set(r, r);
        const initBoundVarMap = extractStructCanonicalFieldBindings(fn.body, sDecl, allFieldNames);
        const st = {
          fn,
          allowDot: initRootMap.size > 0,
          rootMap: initRootMap,
          boundVarMap: initBoundVarMap,
        };
        states.set(fn, st);
        queue.push(st);
      }

      while (queue.length > 0) {
        const cur = queue.shift();
        const callees = collectReachableCalleesFromCode(
          cur.fn.body,
          sName,
          allFieldNames,
          cur.rootMap,
          cur.boundVarMap,
          cur.allowDot,
          null,
          null,
          excludedFuncs
        );
        for (const c of callees) {
          const existing = states.get(c.fn);
          if (!existing) {
            const rmap = new Map(c.rootMap || []);
            const bmap = new Map();
            mergeBoundVarMaps(bmap, c.boundVarMap);
            const nextState = {
              fn: c.fn,
              allowDot: c.allowDot && rmap.size > 0,
              rootMap: rmap,
              boundVarMap: bmap,
            };
            states.set(c.fn, nextState);
            queue.push(nextState);
          } else {
            let changed = false;
            if (mergeRootMaps(existing.rootMap, c.rootMap)) changed = true;
            if (c.allowDot && existing.rootMap.size > 0 && !existing.allowDot) {
              existing.allowDot = true;
              changed = true;
            }
            if (mergeBoundVarMaps(existing.boundVarMap, c.boundVarMap)) changed = true;
            if (changed) queue.push(existing);
          }
        }
      }

      return [...states.values()];
    }

    // Build a structured single-callback execution unit group for an `.on_cleanup(...)` callback.
    // Helper calls inside `cbBody` are resolved in-place during structured control-flow evaluation
    // so conditional branches (`if flag { shrink_helper(w) }`) never escape branch semantics.
    function buildOnCleanupUnitGroup(cbBody, ctx, sName, allFieldNames, excludedFuncs = null) {
      const resolveCallees = (stmtText, curCtx, shadowed) =>
        collectReachableCalleesFromCode(
          stmtText,
          sName,
          allFieldNames,
          curCtx.rootMap,
          curCtx.boundVarMap,
          curCtx.allowDot,
          curCtx.viaField || null,
          curCtx.holderName || null,
          excludedFuncs,
          shadowed
        );
      return [
        {
          code: cbBody,
          ctx: {
            rootMap: new Map(ctx.rootMap || []),
            boundVarMap: new Map(
              [...(ctx.boundVarMap ? ctx.boundVarMap.entries() : [])].map(([f, m]) => [f, new Map(m)])
            ),
            ownerFields: [],
            viaField: null,
            holderName: null,
            allowDot: ctx.allowDot,
            resolveCallees,
            callStack: new Set(),
          },
        },
      ];
    }

    // Build a structured execution unit group for a seed teardown (`dispose` / `destroy_wire` / `clear_roots`).
    function buildTeardownUnitGroup(sName, td, allFieldNames) {
      const recvParam = (td.fn.parsedParams[0] && td.fn.parsedParams[0].name) || "self";
      const rootMap = new Map([[recvParam, "self"]]);
      const resolveCallees = (stmtText, curCtx, shadowed) =>
        collectReachableCalleesFromCode(
          stmtText,
          sName,
          allFieldNames,
          curCtx.rootMap,
          curCtx.boundVarMap,
          curCtx.allowDot,
          curCtx.viaField || null,
          curCtx.holderName || null,
          null,
          shadowed
        );
      return [
        {
          code: td.fn.body,
          ctx: {
            rootMap,
            boundVarMap: new Map(),
            ownerFields: td.viaField ? [td.viaField] : [],
            viaField: td.viaField || null,
            holderName: td.holderName || null,
            allowDot: true,
            resolveCallees,
            callStack: new Set([`${td.fn.file}:${td.fn.line}|${td.viaField || ""}|${recvParam}=self|`]),
          },
        },
      ];
    }

    // Helper: check if non-pub struct S is ephemeral local-only
    function isEphemeralLocalOnly(s) {
      if (s.vis.startsWith("pub")) return false;
      const sRe = makeTypeNameRe(s.name);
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

      // Passive non-pub container-owned entry struct (defer until owning containers are verified).
      // `pub` structs MUST NOT be deferred here: they must maintain their own cleanup lifecycle
      // even when also placed inside a container.
      const ownTeardowns = teardownMethodsForStruct(sName);
      if (
        !s.vis.startsWith("pub") &&
        entryOwners.has(sName) &&
        !hasOwnerScopeField(s) &&
        entryCols.length === 0 &&
        ownTeardowns.length === 0
      ) {
        deferredEntries.push(s);
        continue;
      }

      // Check if this is a non-pub ephemeral local-only value struct (e.g. MatchedShortcut)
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
      const scopeOwned = hasOwnerScopeField(s);
      const rootRuntimeOwner = ownsRootDeltaRuntime(s);

      if (scopeOwned) {
        // Scope-owned widget / builder: EVERY direct constructor path MUST independently
        // clear EVERY closure/enum/collection field inside an `.on_cleanup(...)` callback
        // reachable from that constructor (no union across unrelated constructors).
        const ctorEntries = constructorsForStruct(s);
        const directCtors = ctorEntries.filter((c) => c.constructsLit).map((c) => c.fn);
        const delegatingCtors = ctorEntries.filter((c) => !c.constructsLit).map((c) => c.fn);

        if (directCtors.length === 0) {
          for (const fname of allFieldNames) {
            containerFieldVerified.set(`${sName}.${fname}`, false);
          }
          violations.push(
            `${s.file}:${s.line} ${s.name} (scope-owned): no constructor path constructs ${s.name} with OwnerScope::on_cleanup for [${allFieldNames.join(", ")}]`
          );
          continue;
        }

        const fieldVerifiedAllCtors = new Map(allFieldNames.map((f) => [f, true]));
        let ctorFailed = false;

        for (const ctor of directCtors) {
          // Exclude other direct constructors of the same struct so a bad constructor
          // calling a good constructor cannot piggyback on the other instance's on_cleanup.
          const otherDirectCtors = new Set(directCtors.filter((f) => f !== ctor));
          const scopeContexts = reachableScopeContexts(
            sName,
            [ctor],
            allFieldNames,
            otherDirectCtors
          );
          const onCleanupUnitGroups = [];
          for (const ctx of scopeContexts) {
            const cleanupBodies = extractOnCleanupBodies(ctx.fn.body);
            for (const cbBody of cleanupBodies) {
              onCleanupUnitGroups.push(
                buildOnCleanupUnitGroup(
                  cbBody,
                  ctx,
                  sName,
                  allFieldNames,
                  otherDirectCtors
                )
              );
            }
          }

          const uncleared = [];
          for (const [fname, field] of fieldsToVerify.entries()) {
            let clearedInOnCleanup = false;
            if (isMutableOrContainerField(field)) {
              for (const unitGroup of onCleanupUnitGroups) {
                if (
                  isFieldClearedInUnitGroup(unitGroup, field, closureEnums, (unit) => ({
                    code: unit.code,
                    ctx: unit.ctx,
                    ownerFields: null,
                    allowDot: unit.ctx.allowDot,
                  }))
                ) {
                  clearedInOnCleanup = true;
                  break;
                }
              }
            }
            if (
              !clearedInOnCleanup &&
              !field.isMut &&
              isDeltaScopedType(field.rawType) &&
              isDeltaScopedBoundInCtor(ctor, s, field)
            ) {
              clearedInOnCleanup = true;
            }
            if (!clearedInOnCleanup) {
              fieldVerifiedAllCtors.set(fname, false);
              uncleared.push(`${fname} : ${field.rawType}`);
            }
          }

          if (uncleared.length > 0) {
            ctorFailed = true;
            violations.push(
              `${s.file}:${s.line} ${s.name} (scope-owned, ctor ${ctor.name}): uncleared closure slot(s) in OwnerScope::on_cleanup -> [${uncleared.join("; ")}]`
            );
          }
        }

        // Verify delegating constructors reach at least one direct constructor (or clean on their own)
        const allCtorNames = new Set(ctorEntries.map((c) => c.fn.name));
        for (const dctor of delegatingCtors) {
          let delegatesToKnownCtor = false;
          for (const target of ctorEntries) {
            if (target.fn === dctor) continue;
            if (target.fn.name.includes("::")) {
              const [tType, tMethod] = target.fn.name.split("::");
              if (isMethodCalled(dctor.body, tType, tMethod)) {
                delegatesToKnownCtor = true;
                break;
              }
            } else if (extractBareCalls(dctor.body, target.fn.name).length > 0) {
              delegatesToKnownCtor = true;
              break;
            }
          }
          if (!delegatesToKnownCtor && allCtorNames.size > 0) {
            // Not delegating to any known constructor and not constructing a literal:
            // could be a pure getter/accessor returning an existing instance (no allocation).
            continue;
          }
        }

        for (const [fname, ok] of fieldVerifiedAllCtors.entries()) {
          containerFieldVerified.set(`${sName}.${fname}`, ok);
        }

        if (!ctorFailed) {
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
        // or `clear_roots` ONLY for a `@delta.Runtime` root owner) clearing EVERY field
        // directly or via reachable same-package teardown helpers; otherwise UNKNOWN -> FAIL.
        const teardowns = ownTeardowns.filter(({ fn }) => {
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

        const teardownUnitGroups = teardowns.map((td) =>
          buildTeardownUnitGroup(sName, td, allFieldNames)
        );
        const uncleared = [];
        for (const [fname, field] of fieldsToVerify.entries()) {
          let cleared = false;
          if (isMutableOrContainerField(field)) {
            for (const unitGroup of teardownUnitGroups) {
              if (
                isFieldClearedInUnitGroup(unitGroup, field, closureEnums, (unit) => ({
                  code: unit.code,
                  ctx: unit.ctx,
                  ownerFields: unit.ctx.ownerFields,
                  allowDot: unit.ctx.allowDot,
                }))
              ) {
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
          const rec = {
            pkgDir,
            pkgShortName,
            file: s.file,
            line: s.line,
            name: s.name,
            category: rootRuntimeOwner ? "runtime-registry-teardown" : "subsystem-dispose",
            fields: allFieldNames,
          };
          auditedRecords.push(rec);
          if (!rootRuntimeOwner) {
            const verifiedByHolderTeardowns = teardowns
              .filter((td) => td.holderName && td.viaField)
              .map((td) => ({ holderName: td.holderName, fieldName: td.viaField, fn: td.fn }));
            subsystemRecords.push({
              rec,
              pkgDir,
              pkgShortName,
              structDecl: s,
              ctors: constructorsForStruct(s).map((c) => c.fn),
              verifiedByHolderTeardowns,
            });
          }
        }
      }
    }

    // Second pass (per-package): verify deferred non-pub container-owned entry structs
    for (const s of deferredEntries) {
      const owners = entryOwners.get(s.name) || [];
      const failedOwners = [];
      for (const o of owners) {
        const key = `${o.ownerStruct}.${o.ownerField.name}`;
        if (!containerFieldVerified.get(key)) {
          failedOwners.push(key);
        }
      }

      // G2: A non-pub container-owned entry held by an `Array` or `Deque` container
      // (directly or nested inside outer generics such as `Map[Int, Array[RawEntry]]`,
      // `Ref[Map[K, Deque[RawEntry]]]`, or `Array[Array[RawEntry]]`) MUST NOT hold
      // immutable bare arrow closures or immutable non-`@delta.Scoped*` closure-bearing
      // enum fields (MoonBit 1.0 Array/Deque backing buffers retain removed slots until
      // overwritten or shrunk; entries held exclusively by `Map` or `SlotPool` without
      // an enclosing inner `Array`/`Deque` are exempt).
      const entryTypeRe = makeTypeNameRe(s.name);
      const arrayOrDequeOwners = owners.filter((o) =>
        typeContainsArrayOrDequeOf(o.ownerField.rawType, entryTypeRe)
      );
      const immutableClosureFields = [];
      if (arrayOrDequeOwners.length > 0) {
        const directFields = structDirectFields.get(s.name) || [];
        for (const d of directFields) {
          const f = d.field;
          const isImmutableBareClosure =
            !f.isMut &&
            d.kind !== "delta-scoped" &&
            !isRefType(f.rawType) &&
            !isCollectionType(f.rawType);
          if (isImmutableBareClosure) {
            immutableClosureFields.push(`${f.name} : ${f.rawType}`);
          }
        }
      }

      if (owners.length === 0) {
        unknowns.push(
          `${s.file}:${s.line} ${s.name}: unknown entry struct with no owning container`
        );
      } else {
        let entryFailed = false;
        if (failedOwners.length > 0) {
          entryFailed = true;
          violations.push(
            `${s.file}:${s.line} ${s.name} (entry-struct): owning container field(s) not verified cleared -> [${failedOwners.join(", ")}]`
          );
        }
        if (immutableClosureFields.length > 0) {
          entryFailed = true;
          const ownerDesc = arrayOrDequeOwners
            .map((o) => `${o.ownerStruct}.${o.ownerField.name}`)
            .join(", ");
          violations.push(
            `${s.file}:${s.line} ${s.name} (entry-struct in Array/Deque [${ownerDesc}]): immutable bare closure / closure-enum field(s) must use @delta.Scoped* or mutable/Ref slot -> [${immutableClosureFields.join("; ")}]`
          );
        }
        if (!entryFailed) {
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
  }

  // -------------------------------------------------------------------------
  // Pass 2 (cross-package): verify every `subsystem-dispose` struct has an
  // active owning parent teardown or reachable `OwnerScope::on_cleanup`
  // invoking `.dispose()` (or directly clearing its closure fields), and that
  // NO owning parent forgets to dispose it.
  // -------------------------------------------------------------------------
  function isRootRuntimeOwnerStruct(pData, structDecl) {
    for (const fn of pData.pkgFuncs) {
      const belongs =
        fn.name.startsWith(`${structDecl.name}::`) ||
        (!fn.name.includes("::") && returnsStructType(fn, structDecl.name));
      if (belongs && /Runtime::new\s*\(/.test(fn.body)) {
        return true;
      }
    }
    return false;
  }

  function codeConstructsSubsystem(code, pDir, subInfo) {
    const sName = subInfo.structDecl.name;
    if (pDir === subInfo.pkgDir) {
      if (bodyConstructsStructLiteral(code, subInfo.structDecl)) return true;
      for (const ctorFn of subInfo.ctors) {
        if (ctorFn.name.includes("::")) {
          const [tType, tMethod] = ctorFn.name.split("::");
          if (isMethodCalled(code, tType, tMethod)) return true;
        } else if (extractBareCalls(code, ctorFn.name).length > 0) {
          return true;
        }
      }
      return false;
    }
    // Cross-package construction call (`@pkg.S::new(...)` or `@pkg.make_s(...)`)
    for (const ctorFn of subInfo.ctors) {
      if (ctorFn.name.includes("::")) {
        const [tType, tMethod] = ctorFn.name.split("::");
        if (isQualifiedMethodCalled(code, subInfo.pkgShortName, tType, tMethod)) return true;
      } else if (isQualifiedBareCalled(code, subInfo.pkgShortName, ctorFn.name)) {
        return true;
      }
    }
    return false;
  }

  function collectStructTeardownBodies(pData, structName) {
    const seedFns = pData.pkgFuncs.filter(
      (fn) => fn.name === `${structName}::dispose` || fn.name === `${structName}::destroy_wire`
    );
    if (seedFns.length === 0) return [];
    const visited = new Set(seedFns);
    const queue = [...seedFns];
    const sRe = makeTypeNameRe(structName);
    while (queue.length > 0) {
      const cur = queue.shift();
      for (const callee of pData.pkgFuncs) {
        if (visited.has(callee)) continue;
        if (callee.name.includes("::")) {
          const [ownerType, methodName] = callee.name.split("::");
          if (ownerType === structName && isMethodCalled(cur.body, structName, methodName)) {
            visited.add(callee);
            queue.push(callee);
          }
        } else if (
          callee.parsedParams.some((p) => sRe.test(p.type)) &&
          extractBareCalls(cur.body, callee.name).length > 0
        ) {
          visited.add(callee);
          queue.push(callee);
        }
      }
    }
    return [...visited];
  }

  function codeInvokesDisposeOnPath(code, fieldPath, subInfo, pDir) {
    const dotted = fieldPath.map((seg) => escapeRegExp(seg)).join("\\s*\\.\\s*");
    if (new RegExp(`\\.${dotted}\\s*\\.\\s*dispose\\s*\\(`).test(code)) {
      return true;
    }
    const sName = subInfo.structDecl.name;
    const qualDisposeRe =
      pDir === subInfo.pkgDir
        ? new RegExp(`\\b${escapeRegExp(sName)}\\s*::\\s*dispose\\s*\\([^)]*\\.${dotted}\\b`)
        : new RegExp(
            `@${escapeRegExp(subInfo.pkgShortName)}\\s*\\.\\s*${escapeRegExp(sName)}\\s*::\\s*dispose\\s*\\([^)]*\\.${dotted}\\b`
          );
    return qualDisposeRe.test(code);
  }

  function codeInvokesDisposeOnVars(code, varNames, subInfo, pDir) {
    const sName = subInfo.structDecl.name;
    for (const v of varNames) {
      if (new RegExp(`\\b${escapeRegExp(v)}\\s*\\.\\s*dispose\\s*\\(`).test(code)) {
        return true;
      }
      const qualRe =
        pDir === subInfo.pkgDir
          ? new RegExp(`\\b${escapeRegExp(sName)}\\s*::\\s*dispose\\s*\\(\\s*${escapeRegExp(v)}\\b`)
          : new RegExp(
              `@${escapeRegExp(subInfo.pkgShortName)}\\s*\\.\\s*${escapeRegExp(sName)}\\s*::\\s*dispose\\s*\\(\\s*${escapeRegExp(v)}\\b`
            );
      if (qualRe.test(code)) return true;
    }
    return false;
  }

  // Extract local variable names assigned from constructing `subInfo` (or matching its type) inside `fn`
  function extractSubsystemVarNames(fn, pDir, subInfo) {
    const vars = new Set();
    const sName = subInfo.structDecl.name;
    const typePat =
      pDir === subInfo.pkgDir
        ? escapeRegExp(sName)
        : `@${escapeRegExp(subInfo.pkgShortName)}\\s*\\.\\s*${escapeRegExp(sName)}`;

    // 1. Typed `let v : S = ...`
    const typedLetRe = new RegExp(`\\blet\\s+(?:mut\\s+)?([a-z_][A-Za-z0-9_]*)\\s*:\\s*${typePat}\\b`, "g");
    let m;
    while ((m = typedLetRe.exec(fn.body)) !== null) {
      vars.add(m[1]);
    }
    // 2. `let v = S::new(...)` / `let v = @pkg.S::new(...)` / `let v = make_s(...)`
    for (const ctorFn of subInfo.ctors) {
      let rhsPat;
      if (ctorFn.name.includes("::")) {
        const [tType, tMethod] = ctorFn.name.split("::");
        rhsPat =
          pDir === subInfo.pkgDir
            ? `${escapeRegExp(tType)}\\s*::\\s*${escapeRegExp(tMethod)}\\s*\\(`
            : `@${escapeRegExp(subInfo.pkgShortName)}\\s*\\.\\s*${escapeRegExp(tType)}\\s*::\\s*${escapeRegExp(tMethod)}\\s*\\(`;
      } else {
        rhsPat =
          pDir === subInfo.pkgDir
            ? `${escapeRegExp(ctorFn.name)}\\s*\\(`
            : `@${escapeRegExp(subInfo.pkgShortName)}\\s*\\.\\s*${escapeRegExp(ctorFn.name)}\\s*\\(`;
      }
      const assignRe = new RegExp(`\\blet\\s+(?:mut\\s+)?([a-z_][A-Za-z0-9_]*)\\s*=\\s*${rhsPat}`, "g");
      while ((m = assignRe.exec(fn.body)) !== null) {
        vars.add(m[1]);
      }
    }
    // 3. Parameters of type S
    const sTypeRe =
      pDir === subInfo.pkgDir
        ? makeTypeNameRe(sName)
        : makeTypeNameRe(`@${subInfo.pkgShortName}.${sName}`);
    for (const p of fn.parsedParams) {
      if (p.name && p.type && sTypeRe.test(p.type)) {
        vars.add(p.name);
      }
    }
    return vars;
  }

  // Check whether `fn` (which constructs `subInfo`) registers an `.on_cleanup(...)` (directly or via
  // a reachable same-package helper) that invokes `.dispose()` on `subInfo` (or on `fieldPath`).
  function fnHasReachableOnCleanupDispose(fn, pData, pDir, subInfo, fieldPath = null, parentStruct = null) {
    const sName = subInfo.structDecl.name;
    const sTypeRe =
      pDir === subInfo.pkgDir
        ? makeTypeNameRe(sName)
        : makeTypeNameRe(`@${subInfo.pkgShortName}.${sName}`);
    const parentRe = parentStruct ? makeTypeNameRe(parentStruct.name) : null;

    const visited = new Set([fn]);
    const queue = [{ fn, vars: extractSubsystemVarNames(fn, pDir, subInfo), allowParentPath: Boolean(fieldPath) }];
    if (fieldPath && fieldPath.length > 0 && parentStruct) {
      let ownerStruct = parentStruct;
      for (let segIdx = 0; segIdx < fieldPath.length - 1; segIdx++) {
        const seg = fieldPath[segIdx];
        const fdecl = ownerStruct.fields.find((f) => f.name === seg);
        if (!fdecl) break;
        const nextStruct = pData.pkgStructs.find((st) => makeTypeNameRe(st.name).test(fdecl.rawType));
        if (!nextStruct) break;
        ownerStruct = nextStruct;
      }
      const lastSeg = fieldPath[fieldPath.length - 1];
      const bindings = extractStructFieldBindings(fn.body, ownerStruct, [lastSeg]);
      for (const v of bindings.get(lastSeg) || []) {
        queue[0].vars.add(v);
      }
    }

    while (queue.length > 0) {
      const cur = queue.shift();
      const cbBodies = extractOnCleanupBodies(cur.fn.body);
      for (const cbBody of cbBodies) {
        if (cur.allowParentPath && fieldPath && codeInvokesDisposeOnPath(cbBody, fieldPath, subInfo, pDir)) {
          return true;
        }
        if (codeInvokesDisposeOnVars(cbBody, cur.vars, subInfo, pDir)) {
          return true;
        }
        // Check one hop of helpers called inside cbBody
        for (const callee of pData.pkgFuncs) {
          if (callee.name.includes("::")) continue;
          const calls = extractBareCalls(cbBody, callee.name);
          if (calls.length === 0) continue;
          if (callee.parsedParams.some((p) => sTypeRe.test(p.type))) {
            const calleeVars = extractSubsystemVarNames(callee, pDir, subInfo);
            if (codeInvokesDisposeOnVars(callee.body, calleeVars, subInfo, pDir)) return true;
          }
          if (parentRe && fieldPath && callee.parsedParams.some((p) => parentRe.test(p.type))) {
            if (codeInvokesDisposeOnPath(callee.body, fieldPath, subInfo, pDir)) return true;
          }
        }
      }

      // Follow same-package helper calls from cur.fn.body (e.g., register_*_cleanup(scope, mgr))
      for (const callee of pData.pkgFuncs) {
        if (visited.has(callee)) continue;
        if (callee.name.includes("::")) continue;
        const calls = extractBareCalls(cur.fn.body, callee.name);
        if (calls.length === 0) continue;
        const takesSub = callee.parsedParams.some((p) => sTypeRe.test(p.type));
        const takesParent = Boolean(parentRe) && callee.parsedParams.some((p) => parentRe.test(p.type));
        if (takesSub || takesParent) {
          visited.add(callee);
          queue.push({
            fn: callee,
            vars: extractSubsystemVarNames(callee, pDir, subInfo),
            allowParentPath: takesParent && Boolean(fieldPath),
          });
        }
      }
    }
    return false;
  }

  // Determine whether a parent struct `P`'s teardown (`dispose` / `destroy_wire`) is lifecycle-rooted
  // (preventing 2-level dangling chains where `FakeParent::dispose` is never called by anything).
  function isParentTeardownRooted(pDir, pData, P, visited = new Set()) {
    const key = `${pDir}::${P.name}`;
    if (visited.has(key)) return false;
    visited.add(key);

    // 1. Root @delta.Runtime owner (e.g. AppSession, DesktopRuntime)
    if (isRootRuntimeOwnerStruct(pData, P)) return true;

    // 2. Scope-owned parent or creator calling `on_cleanup(() => p.dispose())`
    const pCtors = pData.pkgFuncs.filter(
      (fn) =>
        returnsStructType(fn, P.name) &&
        (!takesParamOfType(fn, P.name) || bodyConstructsStructLiteral(fn.body, P)) &&
        bodyConstructsStructLiteral(fn.body, P)
    );
    const fakeSubInfo = { pkgDir: pDir, pkgShortName: pData.pkgShortName, structDecl: P, ctors: pCtors };
    for (const fn of pData.pkgFuncs) {
      if (codeConstructsSubsystem(fn.body, pDir, fakeSubInfo) || pCtors.includes(fn)) {
        if (fnHasReachableOnCleanupDispose(fn, pData, pDir, fakeSubInfo)) {
          return true;
        }
      }
    }

    // 3. Called by another rooted struct's teardown or another package's FFI/runtime entry
    for (const [otherDir, otherData] of parsedPackages.entries()) {
      const pTypeRe =
        otherDir === pDir
          ? makeTypeNameRe(P.name)
          : makeTypeNameRe(`@${pData.pkgShortName}.${P.name}`);
      for (const otherStruct of otherData.pkgStructs) {
        if (otherDir === pDir && otherStruct.name === P.name) continue;
        const holdsP = otherStruct.fields.some((f) => pTypeRe.test(f.rawType));
        if (!holdsP) continue;
        const tdFns = collectStructTeardownBodies(otherData, otherStruct.name);
        const invokesTeardown = tdFns.some(
          (fn) =>
            isMethodCalled(fn.body, P.name, "dispose") ||
            isMethodCalled(fn.body, P.name, "destroy_wire")
        );
        if (invokesTeardown && isParentTeardownRooted(otherDir, otherData, otherStruct, visited)) {
          return true;
        }
      }
    }
    return false;
  }

  for (const subInfo of subsystemRecords) {
    const { rec, pkgDir, pkgShortName, structDecl: S, verifiedByHolderTeardowns } = subInfo;

    // Step 2a: Discover all owning parent chains of `S` across all packages
    const owningParents = [];
    for (const [pDir, pData] of [...parsedPackages.entries()].sort()) {
      const sTypeRe =
        pDir === pkgDir
          ? makeTypeNameRe(S.name)
          : makeTypeNameRe(`@${pkgShortName}.${S.name}`);

      for (const H of pData.pkgStructs) {
        if (pDir === pkgDir && H.name === S.name) continue;
        for (const f of H.fields) {
          if (isCollectionType(f.rawType)) continue;
          if (!sTypeRe.test(f.rawType)) continue;

          // Case (i): Direct constructors or methods of H construct S
          const hDirectCtors = pData.pkgFuncs.filter(
            (fn) =>
              returnsStructType(fn, H.name) &&
              (!takesParamOfType(fn, H.name) || bodyConstructsStructLiteral(fn.body, H)) &&
              bodyConstructsStructLiteral(fn.body, H)
          );
          const hOwnerFns = pData.pkgFuncs.filter(
            (fn) =>
              fn.name.startsWith(`${H.name}::`) ||
              (!fn.name.includes("::") && returnsStructType(fn, H.name))
          );
          const hOwningFns = hOwnerFns.filter((fn) =>
            codeConstructsSubsystem(fn.body, pDir, subInfo)
          );
          if (hOwningFns.length > 0) {
            const ctorsForScope = hDirectCtors.filter((fn) =>
              codeConstructsSubsystem(fn.body, pDir, subInfo)
            );
            owningParents.push({
              pkgDir: pDir,
              pkgData: pData,
              parentStruct: H,
              fieldPath: [f.name],
              ctors: ctorsForScope.length > 0 ? ctorsForScope : hOwningFns,
            });
            continue;
          }

          // Case (ii): H is a non-pub component (e.g., AppCore) constructed inside an enclosing parent P (e.g., AppSession)
          if (!H.vis.startsWith("pub")) {
            const enclosing = pData.directHolderMap.get(H.name) || [];
            for (const eh of enclosing) {
              const P = pData.structByName.get(eh.holderName);
              if (!P) continue;
              const pDirectCtors = pData.pkgFuncs.filter(
                (fn) =>
                  returnsStructType(fn, P.name) &&
                  (!takesParamOfType(fn, P.name) || bodyConstructsStructLiteral(fn.body, P)) &&
                  bodyConstructsStructLiteral(fn.body, P)
              );
              const pOwningCtors = pDirectCtors.filter(
                (fn) =>
                  bodyConstructsStructLiteral(fn.body, H) &&
                  codeConstructsSubsystem(fn.body, pDir, subInfo)
              );
              if (pOwningCtors.length > 0) {
                owningParents.push({
                  pkgDir: pDir,
                  pkgData: pData,
                  parentStruct: P,
                  fieldPath: [eh.fieldName, f.name],
                  ctors: pOwningCtors,
                });
              }
            }
          }
        }
      }
    }

    if (owningParents.length > 0) {
      let parentFailed = false;
      for (const op of owningParents) {
        const { pkgDir: pDir, pkgData: pData, parentStruct: P, fieldPath, ctors } = op;

        // Check (1): P's teardown invokes `.fieldPath.dispose()` or directly clears S's closure fields
        const tdFns = collectStructTeardownBodies(pData, P.name);
        const directlyClearedByP =
          pDir === pkgDir &&
          fieldPath.length === 1 &&
          verifiedByHolderTeardowns.some(
            (vh) => vh.holderName === P.name && vh.fieldName === fieldPath[0]
          );
        const callsDisposeInTeardown =
          directlyClearedByP ||
          tdFns.some((fn) => codeInvokesDisposeOnPath(fn.body, fieldPath, subInfo, pDir));
        const rootedTeardown =
          callsDisposeInTeardown && isParentTeardownRooted(pDir, pData, P);

        // Check (2): Every owning constructor of P wires S into OwnerScope::on_cleanup
        const scopedInAllCtors =
          ctors.length > 0 &&
          ctors.every((ctor) =>
            fnHasReachableOnCleanupDispose(ctor, pData, pDir, subInfo, fieldPath, P)
          );

        if (!rootedTeardown && !scopedInAllCtors) {
          parentFailed = true;
          const reason = callsDisposeInTeardown
            ? `owning parent ${P.name} has unrooted teardown (not owned by a Runtime root, OwnerScope::on_cleanup, or parent teardown)`
            : `owning parent ${P.name}.${fieldPath.join(".")} does not invoke dispose() in teardown or OwnerScope::on_cleanup`;
          violations.push(
            `${rec.file}:${rec.line} ${S.name} (subsystem-dispose): ${reason}`
          );
        }
      }
      if (parentFailed) {
        const idx = auditedRecords.indexOf(rec);
        if (idx >= 0) auditedRecords.splice(idx, 1);
      }
    } else {
      // No owning parent struct holds S: must have reachable `OwnerScope::on_cleanup` calling `dispose()`
      // covering every direct constructor of S (or at least one creator when S has no direct ctors).
      const directSubCtors = subInfo.ctors.filter((fn) => bodyConstructsStructLiteral(fn.body, S));
      const scopeDisposingCreators = [];
      for (const [pDir, pData] of [...parsedPackages.entries()].sort()) {
        for (const fn of pData.pkgFuncs) {
          const isCreator =
            (pDir === pkgDir && subInfo.ctors.includes(fn)) ||
            codeConstructsSubsystem(fn.body, pDir, subInfo);
          if (!isCreator) continue;
          if (fnHasReachableOnCleanupDispose(fn, pData, pDir, subInfo)) {
            scopeDisposingCreators.push({ pDir, fn });
          }
        }
      }

      if (scopeDisposingCreators.length === 0) {
        const idx = auditedRecords.indexOf(rec);
        if (idx >= 0) auditedRecords.splice(idx, 1);
        violations.push(
          `${rec.file}:${rec.line} ${S.name} (subsystem-dispose): dangling dispose() — no owning parent teardown and no reachable OwnerScope::on_cleanup invokes ${S.name}::dispose()`
        );
      } else if (directSubCtors.length > 1) {
        // When multiple direct constructors exist, ensure none of them bypasses on_cleanup
        let anyUncoveredCtor = false;
        for (const ctor of directSubCtors) {
          const selfCovered = scopeDisposingCreators.some(
            (c) => c.pDir === pkgDir && c.fn === ctor
          );
          const callerCovered = scopeDisposingCreators.some((c) => {
            if (c.pDir === pkgDir) {
              if (ctor.name.includes("::")) {
                const [tType, tMethod] = ctor.name.split("::");
                return isMethodCalled(c.fn.body, tType, tMethod);
              }
              return extractBareCalls(c.fn.body, ctor.name).length > 0;
            }
            if (ctor.name.includes("::")) {
              const [tType, tMethod] = ctor.name.split("::");
              return isQualifiedMethodCalled(c.fn.body, pkgShortName, tType, tMethod);
            }
            return isQualifiedBareCalled(c.fn.body, pkgShortName, ctor.name);
          });
          if (!selfCovered && !callerCovered) {
            anyUncoveredCtor = true;
            violations.push(
              `${rec.file}:${rec.line} ${S.name} (subsystem-dispose, ctor ${ctor.name}): constructor path has no reachable OwnerScope::on_cleanup invoking ${S.name}::dispose()`
            );
          }
        }
        if (anyUncoveredCtor) {
          const idx = auditedRecords.indexOf(rec);
          if (idx >= 0) auditedRecords.splice(idx, 1);
        }
      }
    }
  }

  return {
    ok: violations.length === 0 && unknowns.length === 0,
    missingSrc: false,
    filesCount: prodFiles.length,
    auditedRecords,
    totalClosureEnums,
    violations,
    unknowns,
  };
}

// ---------------------------------------------------------------------------
// 5. Built-in --self-test mode (negative & cross-file fixtures, zero temp leaks)
// ---------------------------------------------------------------------------
function writeFixtureTree(baseDir, filesMap) {
  for (const [relPath, content] of Object.entries(filesMap)) {
    const full = path.join(baseDir, ...relPath.split("/"));
    fs.mkdirSync(path.dirname(full), { recursive: true });
    fs.writeFileSync(full, content, "utf8");
  }
}

function runSelfTest() {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "prism-rc-selftest-"));
  const failures = [];
  let negativeRejected = 0;
  let positivePassed = 0;

  try {
    // Fixture 1 (Negative): single-file scope-owned struct missing on_cleanup clear
    {
      const dir = path.join(tmpDir, "neg1_single_file");
      writeFixtureTree(dir, {
        "src/neg1/widget.mbt": [
          "pub struct BadWidget {",
          "  scope : @delta.OwnerScope",
          "  mut on_click : (() -> Unit)?",
          "}",
          "",
          "pub fn make_bad(scope : @delta.OwnerScope) -> BadWidget {",
          "  let w : BadWidget = { scope, on_click: None }",
          "  w",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (res.ok || res.violations.length !== 1 || !res.violations[0].includes("on_click")) {
        failures.push(`neg1_single_file expected 1 violation on on_click, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 2 (Negative): cross-file register_*_cleanup clears one slot, misses second slot
    {
      const dir = path.join(tmpDir, "neg2_cross_file_partial_scope");
      writeFixtureTree(dir, {
        "src/neg2/types.mbt": [
          "pub struct CrossBadWidget {",
          "  scope : @delta.OwnerScope",
          "  mut on_click : (() -> Unit)?",
          "  mut on_hover : (() -> Unit)?",
          "}",
        ].join("\n"),
        "src/neg2/ctor.mbt": [
          "pub fn make_cross_bad(scope : @delta.OwnerScope) -> CrossBadWidget {",
          "  let w : CrossBadWidget = { scope, on_click: None, on_hover: None }",
          "  register_cross_bad_cleanup(scope, w)",
          "  w",
          "}",
        ].join("\n"),
        "src/neg2/cleanup.mbt": [
          "fn register_cross_bad_cleanup(scope : @delta.OwnerScope, w : CrossBadWidget) -> Unit {",
          "  scope.on_cleanup(() => {",
          "    w.on_click = None",
          "  })",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (res.ok || res.violations.length !== 1 || !res.violations[0].includes("on_hover")) {
        failures.push(`neg2_cross_file_partial_scope expected 1 violation on on_hover, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 3 (Negative): cross-file dispose helper misses one closure field
    {
      const dir = path.join(tmpDir, "neg3_cross_file_partial_dispose");
      writeFixtureTree(dir, {
        "src/neg3/types.mbt": [
          "pub struct CrossBadMgr {",
          "  mut cb1 : (() -> Unit)?",
          "  mut cb2 : (() -> Unit)?",
          "  hooks : Array[() -> Unit]",
          "}",
        ].join("\n"),
        "src/neg3/teardown.mbt": [
          "pub fn CrossBadMgr::dispose(self : CrossBadMgr) -> Unit {",
          "  clear_bad_mgr(self)",
          "}",
          "",
          "fn clear_bad_mgr(m : CrossBadMgr) -> Unit {",
          "  m.cb1 = None",
          "  m.hooks.clear()",
          "  m.hooks.shrink_to_fit()",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (res.ok || res.violations.length !== 1 || !res.violations[0].includes("cb2")) {
        failures.push(`neg3_cross_file_partial_dispose expected 1 violation on cb2, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 4 (Negative): uncalled dead helpers in another file must NOT mask violations
    {
      const dir = path.join(tmpDir, "neg4_dead_uncalled_helpers");
      writeFixtureTree(dir, {
        "src/neg4/types.mbt": [
          "pub struct DeadHelperWidget {",
          "  scope : @delta.OwnerScope",
          "  mut on_click : (() -> Unit)?",
          "}",
          "",
          "pub struct DeadHelperMgr {",
          "  mut cb : (() -> Unit)?",
          "}",
        ].join("\n"),
        "src/neg4/ctor.mbt": [
          "pub fn make_dead_widget(scope : @delta.OwnerScope) -> DeadHelperWidget {",
          "  { scope, on_click: None }",
          "}",
          "",
          "pub fn DeadHelperMgr::dispose(self : DeadHelperMgr) -> Unit {",
          "  ignore(self)",
          "}",
        ].join("\n"),
        "src/neg4/dead_helpers.mbt": [
          "fn register_dead_cleanup(scope : @delta.OwnerScope, w : DeadHelperWidget) -> Unit {",
          "  scope.on_cleanup(() => { w.on_click = None })",
          "}",
          "",
          "fn dead_clear_mgr(m : DeadHelperMgr) -> Unit {",
          "  m.cb = None",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (res.ok || res.violations.length !== 2) {
        failures.push(`neg4_dead_uncalled_helpers expected 2 violations, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 5 (Negative): calling a helper on an UNRELATED struct with the same field name must NOT satisfy TargetWidget
    {
      const dir = path.join(tmpDir, "neg5_unrelated_same_field");
      writeFixtureTree(dir, {
        "src/neg5/types.mbt": [
          "pub struct OtherWidget {",
          "  scope : @delta.OwnerScope",
          "  mut on_click : (() -> Unit)?",
          "}",
          "",
          "pub struct TargetWidget {",
          "  scope : @delta.OwnerScope",
          "  mut on_click : (() -> Unit)?",
          "}",
        ].join("\n"),
        "src/neg5/ctor.mbt": [
          "pub fn make_other(scope : @delta.OwnerScope) -> OtherWidget {",
          "  let o : OtherWidget = { scope, on_click: None }",
          "  register_other_cleanup(scope, o)",
          "  o",
          "}",
          "",
          "pub fn make_target(scope : @delta.OwnerScope) -> TargetWidget {",
          "  let o = make_other(scope)",
          "  register_other_cleanup(scope, o)",
          "  { scope, on_click: None }",
          "}",
        ].join("\n"),
        "src/neg5/cleanup.mbt": [
          "fn register_other_cleanup(scope : @delta.OwnerScope, o : OtherWidget) -> Unit {",
          "  scope.on_cleanup(() => { o.on_click = None })",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (res.ok || res.violations.length !== 1 || !res.violations[0].includes("TargetWidget")) {
        failures.push(`neg5_unrelated_same_field expected 1 violation on TargetWidget, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 6 (Negative / Bypass 1a): dual-constructor union must NOT mask missing on_cleanup in second ctor
    {
      const dir = path.join(tmpDir, "neg6_bypass1_dual_ctor_union");
      writeFixtureTree(dir, {
        "src/b1/w.mbt": [
          "pub struct DualCtorWidget {",
          "  scope : @delta.OwnerScope",
          "  mut on_click : (() -> Unit)?",
          "}",
          "",
          "pub fn make_good(scope : @delta.OwnerScope) -> DualCtorWidget {",
          "  let w : DualCtorWidget = { scope, on_click: None }",
          "  scope.on_cleanup(() => { w.on_click = None })",
          "  w",
          "}",
          "",
          "pub fn make_bad(scope : @delta.OwnerScope) -> DualCtorWidget {",
          "  { scope, on_click: None }",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.violations.length !== 1 ||
        !res.violations[0].includes("make_bad") ||
        !res.violations[0].includes("on_click")
      ) {
        failures.push(`neg6_bypass1_dual_ctor_union expected 1 violation on make_bad/on_click, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 7 (Negative / Bypass 1b): split cleanup across two ctors (ctor A clears cb1, ctor B clears cb2)
    {
      const dir = path.join(tmpDir, "neg7_bypass1_split_ctor_coverage");
      writeFixtureTree(dir, {
        "src/b1b/w.mbt": [
          "pub struct SplitCtorWidget {",
          "  scope : @delta.OwnerScope",
          "  mut cb1 : (() -> Unit)?",
          "  mut cb2 : (() -> Unit)?",
          "}",
          "",
          "pub fn make_a(scope : @delta.OwnerScope) -> SplitCtorWidget {",
          "  let w : SplitCtorWidget = { scope, cb1: None, cb2: None }",
          "  scope.on_cleanup(() => { w.cb1 = None })",
          "  w",
          "}",
          "",
          "pub fn make_b(scope : @delta.OwnerScope) -> SplitCtorWidget {",
          "  let w : SplitCtorWidget = { scope, cb1: None, cb2: None }",
          "  scope.on_cleanup(() => { w.cb2 = None })",
          "  w",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.violations.length !== 2 ||
        !res.violations.some((v) => v.includes("make_a") && v.includes("cb2")) ||
        !res.violations.some((v) => v.includes("make_b") && v.includes("cb1"))
      ) {
        failures.push(`neg7_bypass1_split_ctor_coverage expected 2 violations (make_a/cb2, make_b/cb1), got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 8 (Negative / Bypass 1c): bad ctor calling good ctor then constructing its own literal must FAIL
    {
      const dir = path.join(tmpDir, "neg8_bypass1_ctor_calls_other_ctor");
      writeFixtureTree(dir, {
        "src/b1c/w.mbt": [
          "pub struct SneakyWidget {",
          "  scope : @delta.OwnerScope",
          "  mut on_click : (() -> Unit)?",
          "}",
          "",
          "pub fn make_good(scope : @delta.OwnerScope) -> SneakyWidget {",
          "  let w : SneakyWidget = { scope, on_click: None }",
          "  scope.on_cleanup(() => { w.on_click = None })",
          "  w",
          "}",
          "",
          "pub fn make_sneaky(scope : @delta.OwnerScope) -> SneakyWidget {",
          "  ignore(make_good(scope))",
          "  { scope, on_click: None }",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (res.ok || res.violations.length !== 1 || !res.violations[0].includes("make_sneaky")) {
        failures.push(`neg8_bypass1_ctor_calls_other_ctor expected 1 violation on make_sneaky, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 9 (Negative / Bypass 2a): entries held in FixedArray / Deque / Ref[Array[...]] must be audited
    {
      const dir = path.join(tmpDir, "neg9_bypass2a_extended_containers");
      writeFixtureTree(dir, {
        "src/b2a/w.mbt": [
          "priv struct Entry { cb : () -> Unit }",
          "pub struct Holder {",
          "  scope : @delta.OwnerScope",
          "  good : Array[Entry]",
          "  fixed : FixedArray[Entry?]",
          "  dq : Deque[Entry]",
          "  arr_ref : Ref[Array[Entry]]",
          "}",
          "",
          "pub fn make_holder(scope : @delta.OwnerScope) -> Holder {",
          "  let h : Holder = { scope, good: [], fixed: [], dq: Deque::new(), arr_ref: Ref([]) }",
          "  scope.on_cleanup(() => { h.good.clear() })",
          "  h",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        !res.violations.some(
          (v) =>
            v.includes("Holder") &&
            v.includes("fixed") &&
            v.includes("dq") &&
            v.includes("arr_ref")
        ) ||
        !res.violations.some((v) => v.includes("Entry") && v.includes("Holder.fixed"))
      ) {
        failures.push(`neg9_bypass2a_extended_containers expected violations on Holder (fixed/dq/arr_ref) and Entry, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 10 (Negative / Bypass 2b): non-priv (internal/pub) entry structs inside uncleared containers
    {
      const dir = path.join(tmpDir, "neg10_bypass2b_nonpriv_entry_in_container");
      writeFixtureTree(dir, {
        "src/b2b/w.mbt": [
          "struct InternalEntry {",
          "  mut cb : (() -> Unit)?",
          "}",
          "",
          "fn InternalEntry::dispose(self : InternalEntry) -> Unit {",
          "  self.cb = None",
          "}",
          "",
          "pub struct Holder {",
          "  scope : @delta.OwnerScope",
          "  entries : Array[InternalEntry]",
          "}",
          "",
          "pub fn make_holder(scope : @delta.OwnerScope) -> Holder {",
          "  let h : Holder = { scope, entries: [] }",
          "  h",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        !res.violations.some((v) => v.includes("Holder") && v.includes("entries")) ||
        !res.violations.some((v) => v.includes("InternalEntry") && v.includes("dangling"))
      ) {
        failures.push(`neg10_bypass2b_nonpriv_entry_in_container expected violations on Holder.entries and InternalEntry, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 11 (Negative / N-01): `pub struct` placed in a cleared container STILL needs its own cleanup lifecycle
    {
      const dir = path.join(tmpDir, "neg11_pub_entry_no_own_lifecycle");
      writeFixtureTree(dir, {
        "src/b2c/w.mbt": [
          "pub struct PubEntry {",
          "  mut cb : (() -> Unit)?",
          "}",
          "",
          "pub struct Holder {",
          "  scope : @delta.OwnerScope",
          "  entries : Array[PubEntry]",
          "}",
          "",
          "pub fn make_holder(scope : @delta.OwnerScope) -> Holder {",
          "  let h : Holder = { scope, entries: [] }",
          "  scope.on_cleanup(() => {",
          "    h.entries.clear()",
          "    h.entries.shrink_to_fit()",
          "  })",
          "  h",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (res.ok || res.unknowns.length !== 1 || !res.unknowns[0].includes("PubEntry")) {
        failures.push(`neg11_pub_entry_no_own_lifecycle expected 1 unknown on PubEntry, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 12 (Negative / Bypass 3a): dangling subsystem-dispose (even with dead uncalled on_cleanup helper)
    {
      const dir = path.join(tmpDir, "neg12_bypass3_dangling_subsystem_dispose");
      writeFixtureTree(dir, {
        "src/b3/w.mbt": [
          "pub struct SubMgr {",
          "  mut cb : (() -> Unit)?",
          "}",
          "",
          "pub fn SubMgr::dispose(self : SubMgr) -> Unit {",
          "  self.cb = None",
          "}",
          "",
          "fn dead_uncalled_scope_wire(scope : @delta.OwnerScope, m : SubMgr) -> Unit {",
          "  scope.on_cleanup(() => { m.dispose() })",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.violations.length !== 1 ||
        !res.violations[0].includes("SubMgr") ||
        !res.violations[0].includes("dangling")
      ) {
        failures.push(`neg12_bypass3_dangling_subsystem_dispose expected 1 dangling violation on SubMgr, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 13 (Negative / Bypass 3b): cross-package owning parent forgets to call self.sub.dispose()
    {
      const dir = path.join(tmpDir, "neg13_bypass3_parent_forgets_dispose");
      writeFixtureTree(dir, {
        "src/sub/mgr.mbt": [
          "pub struct SubMgr {",
          "  mut cb : (() -> Unit)?",
          "}",
          "",
          "pub fn SubMgr::new() -> SubMgr {",
          "  { cb: None }",
          "}",
          "",
          "pub fn SubMgr::dispose(self : SubMgr) -> Unit {",
          "  self.cb = None",
          "}",
        ].join("\n"),
        "src/host/app.mbt": [
          "pub struct HostApp {",
          "  rt : @delta.Runtime",
          "  sub : @sub.SubMgr",
          "}",
          "",
          "pub fn HostApp::new() -> HostApp {",
          "  { rt: @delta.Runtime::new(), sub: @sub.SubMgr::new() }",
          "}",
          "",
          "pub fn HostApp::dispose(self : HostApp) -> Unit {",
          "  ignore(self)",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.violations.length !== 1 ||
        !res.violations[0].includes("SubMgr") ||
        !res.violations[0].includes("HostApp.sub")
      ) {
        failures.push(`neg13_bypass3_parent_forgets_dispose expected 1 violation on SubMgr/HostApp.sub, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 14 (Negative / Bypass 3c): 2-level dangling parent whose dispose() is never rooted
    {
      const dir = path.join(tmpDir, "neg14_bypass3_two_level_dangling_parent");
      writeFixtureTree(dir, {
        "src/b3c/w.mbt": [
          "pub struct SubMgr {",
          "  mut cb : (() -> Unit)?",
          "}",
          "",
          "pub fn SubMgr::new() -> SubMgr {",
          "  { cb: None }",
          "}",
          "",
          "pub fn SubMgr::dispose(self : SubMgr) -> Unit {",
          "  self.cb = None",
          "}",
          "",
          "pub struct FakeParent {",
          "  sub : SubMgr",
          "}",
          "",
          "pub fn FakeParent::new() -> FakeParent {",
          "  { sub: SubMgr::new() }",
          "}",
          "",
          "pub fn FakeParent::dispose(self : FakeParent) -> Unit {",
          "  self.sub.dispose()",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.violations.length !== 1 ||
        !res.violations[0].includes("SubMgr") ||
        !res.violations[0].includes("FakeParent")
      ) {
        failures.push(`neg14_bypass3_two_level_dangling_parent expected 1 violation on SubMgr/FakeParent, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 15 (Positive): cross-file reachable register_*_cleanup + nested clear helper + Ref arg + scope-wired dispose
    {
      const dir = path.join(tmpDir, "pos1_cross_file_complete");
      writeFixtureTree(dir, {
        "src/pos1/types.mbt": [
          "pub struct CrossGoodWidget {",
          "  scope : @delta.OwnerScope",
          "  mut on_click : (() -> Unit)?",
          "  on_hover : Ref[(() -> Unit)?]",
          "  listeners : Array[() -> Unit]",
          "}",
          "",
          "pub struct CrossGoodMgr {",
          "  mut cb1 : (() -> Unit)?",
          "  mut cb2 : (() -> Unit)?",
          "  hooks : Array[() -> Unit]",
          "}",
        ].join("\n"),
        "src/pos1/ctor.mbt": [
          "pub fn make_cross_good(scope : @delta.OwnerScope) -> CrossGoodWidget {",
          "  let hover_ref : Ref[(() -> Unit)?] = { val: None }",
          "  let w : CrossGoodWidget = { scope, on_click: None, on_hover: hover_ref, listeners: [] }",
          "  register_good_cleanup(scope, w, hover_ref)",
          "  w",
          "}",
          "",
          "pub fn make_cross_good_mgr(scope : @delta.OwnerScope) -> CrossGoodMgr {",
          "  let m : CrossGoodMgr = { cb1: None, cb2: None, hooks: [] }",
          "  scope.on_cleanup(() => { m.dispose() })",
          "  m",
          "}",
          "",
          "pub fn CrossGoodMgr::dispose(self : CrossGoodMgr) -> Unit {",
          "  clear_good_mgr_slots(self)",
          "}",
        ].join("\n"),
        "src/pos1/cleanup_helper.mbt": [
          "fn clear_widget_fields(w : CrossGoodWidget) -> Unit {",
          "  w.on_click = None",
          "  w.listeners.clear()",
          "  w.listeners.shrink_to_fit()",
          "}",
          "",
          "fn register_good_cleanup(",
          "  scope : @delta.OwnerScope,",
          "  w : CrossGoodWidget,",
          "  hover_slot : Ref[(() -> Unit)?],",
          ") -> Unit {",
          "  scope.on_cleanup(() => {",
          "    clear_widget_fields(w)",
          "    hover_slot.val = None",
          "  })",
          "}",
          "",
          "fn clear_good_mgr_slots(m : CrossGoodMgr) -> Unit {",
          "  m.cb1 = None",
          "  m.cb2 = None",
          "  m.hooks.clear()",
          "  m.hooks.shrink_to_fit()",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (!res.ok || res.violations.length !== 0 || res.unknowns.length !== 0 || res.auditedRecords.length !== 2) {
        failures.push(`pos1_cross_file_complete expected pass with 2 audited structs, got: ${JSON.stringify(res)}`);
      } else {
        positivePassed++;
      }
    }

    // Fixture 16 (Positive): delegating constructor + cleared FixedArray / Deque / Ref[Array[...]] + internal entry struct
    {
      const dir = path.join(tmpDir, "pos2_ctor_delegation_and_extended_containers");
      writeFixtureTree(dir, {
        "src/pos2/w.mbt": [
          "struct InternalEntry {",
          "  cb : @delta.ScopedAction",
          "}",
          "",
          "pub struct GoodContainerWidget {",
          "  scope : @delta.OwnerScope",
          "  fixed : FixedArray[InternalEntry?]",
          "  fixed_loop : FixedArray[(() -> Unit)?]",
          "  dq : Deque[InternalEntry]",
          "  arr_ref : Ref[Array[InternalEntry]]",
          "  map_ref : Ref[Map[Int, () -> Unit]]",
          "}",
          "",
          "pub fn make_reactive(scope : @delta.OwnerScope) -> GoodContainerWidget {",
          "  let w : GoodContainerWidget = {",
          "    scope,",
          "    fixed: [],",
          "    fixed_loop: [],",
          "    dq: Deque::new(),",
          "    arr_ref: Ref([]),",
          "    map_ref: Ref(Map([])),",
          "  }",
          "  scope.on_cleanup(() => {",
          "    w.fixed.fill(None)",
          "    for i = 0; i < w.fixed_loop.length(); i = i + 1 {",
          "      w.fixed_loop[i] = None",
          "    }",
          "    w.dq.clear()",
          "    w.dq.shrink_to_fit()",
          "    w.arr_ref.val.clear()",
          "    w.arr_ref.val.shrink_to_fit()",
          "    w.map_ref.val = Map([])",
          "  })",
          "  w",
          "}",
          "",
          "pub fn make_static(scope : @delta.OwnerScope) -> GoodContainerWidget {",
          "  make_reactive(scope)",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (!res.ok || res.violations.length !== 0 || res.unknowns.length !== 0 || res.auditedRecords.length !== 2) {
        failures.push(`pos2_ctor_delegation_and_extended_containers expected pass with 2 audited structs, got: ${JSON.stringify(res)}`);
      } else {
        positivePassed++;
      }
    }

    // Fixture 17 (Positive / N-01): cross-package owning parent disposes subsystem while borrowing handles do not false-positive
    {
      const dir = path.join(tmpDir, "pos3_cross_pkg_parent_dispose_and_borrowers");
      writeFixtureTree(dir, {
        "src/sub/mgr.mbt": [
          "pub struct SubMgr {",
          "  mut cb : (() -> Unit)?",
          "}",
          "",
          "pub fn SubMgr::new() -> SubMgr {",
          "  { cb: None }",
          "}",
          "",
          "pub fn SubMgr::dispose(self : SubMgr) -> Unit {",
          "  self.cb = None",
          "}",
          "",
          "pub struct BorrowedHandle {",
          "  mgr : SubMgr",
          "}",
          "",
          "pub fn SubMgr::borrow_handle(self : SubMgr) -> BorrowedHandle {",
          "  { mgr: self }",
          "}",
        ].join("\n"),
        "src/app/host.mbt": [
          "priv struct CoreState {",
          "  sub : @sub.SubMgr",
          "  mut hook : (() -> Unit)?",
          "}",
          "",
          "pub struct ViewHandle {",
          "  core : CoreState",
          "}",
          "",
          "pub struct RootApp {",
          "  rt : @delta.Runtime",
          "  core : CoreState",
          "}",
          "",
          "pub fn RootApp::new() -> RootApp {",
          "  let rt = @delta.Runtime::new()",
          "  let sub = @sub.SubMgr::new()",
          "  let core : CoreState = { sub, hook: None }",
          "  let _view : ViewHandle = { core }",
          "  { rt, core }",
          "}",
          "",
          "pub fn RootApp::dispose(self : RootApp) -> Unit {",
          "  self.core.sub.dispose()",
          "  self.core.hook = None",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (!res.ok || res.violations.length !== 0 || res.unknowns.length !== 0 || res.auditedRecords.length !== 2) {
        failures.push(`pos3_cross_pkg_parent_dispose_and_borrowers expected pass with 2 audited structs, got: ${JSON.stringify(res)}`);
      } else {
        positivePassed++;
      }
    }

    // Fixture 18 (Positive / Wave 2 R-06): scope-owned struct using @delta.ScopedAction / ScopedCallback / ScopedCell
    // (direct owner=, match arms, with_scope, and mixed with manually cleared Ref in on_cleanup)
    {
      const dir = path.join(tmpDir, "pos4_delta_scoped_scope_owned");
      writeFixtureTree(dir, {
        "src/pos4/widget.mbt": [
          "pub struct ScopedWidget {",
          "  scope : @delta.OwnerScope",
          "  on_click : @delta.ScopedAction",
          "  on_change : @delta.ScopedCallback[Int, Unit]",
          "  label_fn : @delta.ScopedCell[() -> String]",
          "  legacy_cb : Ref[(() -> Unit)?]",
          "}",
          "",
          "pub fn make_scoped_widget(",
          "  rt : @delta.Runtime,",
          "  scope : @delta.OwnerScope,",
          "  opt_change : ((Int) -> Unit)?,",
          "  label : () -> String,",
          ") -> ScopedWidget {",
          "  let on_click = @delta.ScopedAction::empty(rt, owner=scope)",
          "  let on_change = match opt_change {",
          "    Some(cb) => @delta.ScopedCallback::new(rt, cb, owner=scope)",
          "    None => @delta.ScopedCallback::empty(rt, owner=scope)",
          "  }",
          "  let label_fn = scope.with_scope(() => @delta.ScopedCell::new(rt, label))",
          "  let legacy_cb : Ref[(() -> Unit)?] = Ref(None)",
          "  scope.on_cleanup(() => {",
          "    legacy_cb.val = None",
          "  })",
          "  { scope, on_click, on_change, label_fn, legacy_cb }",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (!res.ok || res.violations.length !== 0 || res.unknowns.length !== 0 || res.auditedRecords.length !== 1) {
        failures.push(`pos4_delta_scoped_scope_owned expected pass with 1 audited struct, got: ${JSON.stringify(res)}`);
      } else {
        positivePassed++;
      }
    }

    // Fixture 19 (Positive / Wave 2 R-06): subsystem-dispose struct holding @delta.Scoped* cleared via .clear()
    {
      const dir = path.join(tmpDir, "pos5_delta_scoped_subsystem_dispose");
      writeFixtureTree(dir, {
        "src/pos5/mgr.mbt": [
          "pub struct ScopedSubMgr {",
          "  action : @delta.ScopedAction",
          "  callback : @delta.ScopedCallback[Int, Bool]",
          "  cell : @core.ScopedCell[() -> String]",
          "}",
          "",
          "pub fn ScopedSubMgr::new(rt : @delta.Runtime, owner : @delta.OwnerScope) -> ScopedSubMgr {",
          "  {",
          "    action: @delta.ScopedAction::empty(rt, owner~),",
          "    callback: @delta.ScopedCallback::empty(rt, owner~),",
          "    cell: @core.ScopedCell::empty(rt, owner~),",
          "  }",
          "}",
          "",
          "pub fn ScopedSubMgr::dispose(self : ScopedSubMgr) -> Unit {",
          "  self.action.clear()",
          "  self.callback.clear()",
          "  self.cell.clear()",
          "}",
          "",
          "pub struct ScopedHost {",
          "  rt : @delta.Runtime",
          "  sub : ScopedSubMgr",
          "}",
          "",
          "pub fn ScopedHost::new() -> ScopedHost {",
          "  let rt = @delta.Runtime::new()",
          "  let s = rt.create_scope()",
          "  { rt, sub: ScopedSubMgr::new(rt, s) }",
          "}",
          "",
          "pub fn ScopedHost::dispose(self : ScopedHost) -> Unit {",
          "  self.sub.dispose()",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (!res.ok || res.violations.length !== 0 || res.unknowns.length !== 0 || res.auditedRecords.length !== 1) {
        failures.push(`pos5_delta_scoped_subsystem_dispose expected pass with 1 audited struct, got: ${JSON.stringify(res)}`);
      } else {
        positivePassed++;
      }
    }

    // Fixture 20 (Negative / Wave 2 R-06 & N-03): subsystem-dispose holding @delta.Scoped* forgets .clear()
    {
      const dir = path.join(tmpDir, "neg15_delta_scoped_subsystem_missing_clear");
      writeFixtureTree(dir, {
        "src/neg15/mgr.mbt": [
          "pub struct BadScopedMgr {",
          "  action : @delta.ScopedAction",
          "  callback : @delta.ScopedCallback[Int, Unit]",
          "  cell : @delta.ScopedCell[() -> String]",
          "}",
          "",
          "pub fn BadScopedMgr::dispose(self : BadScopedMgr) -> Unit {",
          "  self.action.clear()",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.violations.length !== 1 ||
        !res.violations[0].includes("BadScopedMgr") ||
        !res.violations[0].includes("callback") ||
        !res.violations[0].includes("cell")
      ) {
        failures.push(`neg15_delta_scoped_subsystem_missing_clear expected 1 violation on BadScopedMgr.{callback,cell}, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 21 (Negative / Wave 2 R-06): non-scope struct holding @delta.ScopedAction with NO dispose() -> UNKNOWN
    {
      const dir = path.join(tmpDir, "neg16_delta_scoped_unknown_lifecycle");
      writeFixtureTree(dir, {
        "src/neg16/mgr.mbt": [
          "pub struct OrphanScopedHolder {",
          "  action : @delta.ScopedAction",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (res.ok || res.unknowns.length !== 1 || !res.unknowns[0].includes("OrphanScopedHolder")) {
        failures.push(`neg16_delta_scoped_unknown_lifecycle expected 1 unknown on OrphanScopedHolder, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 22 (Negative / Wave 2 R-06): scope-owned struct mixing valid @delta.ScopedAction with uncleared bare Ref
    {
      const dir = path.join(tmpDir, "neg17_delta_scoped_mixed_uncleared_ref");
      writeFixtureTree(dir, {
        "src/neg17/widget.mbt": [
          "pub struct MixedBadWidget {",
          "  scope : @delta.OwnerScope",
          "  on_click : @delta.ScopedAction",
          "  leaked_ref : Ref[(() -> Unit)?]",
          "}",
          "",
          "pub fn make_mixed_bad(rt : @delta.Runtime, scope : @delta.OwnerScope) -> MixedBadWidget {",
          "  let on_click = @delta.ScopedAction::empty(rt, owner=scope)",
          "  let leaked_ref : Ref[(() -> Unit)?] = Ref(None)",
          "  { scope, on_click, leaked_ref }",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.violations.length !== 1 ||
        !res.violations[0].includes("MixedBadWidget") ||
        !res.violations[0].includes("leaked_ref")
      ) {
        failures.push(`neg17_delta_scoped_mixed_uncleared_ref expected 1 violation on MixedBadWidget.leaked_ref, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 23 (Negative / Wave 2 R-06): scope-owned struct taking external bare ScopedAction param or missing owner=
    {
      const dir = path.join(tmpDir, "neg18_delta_scoped_unbound_ctor");
      writeFixtureTree(dir, {
        "src/neg18/widget.mbt": [
          "pub struct ExternalParamWidget {",
          "  scope : @delta.OwnerScope",
          "  on_click : @delta.ScopedAction",
          "}",
          "",
          "pub fn make_from_param(scope : @delta.OwnerScope, on_click : @delta.ScopedAction) -> ExternalParamWidget {",
          "  { scope, on_click }",
          "}",
          "",
          "pub struct UnboundOwnerWidget {",
          "  scope : @delta.OwnerScope",
          "  on_click : @delta.ScopedAction",
          "}",
          "",
          "pub fn make_without_owner(rt : @delta.Runtime, scope : @delta.OwnerScope) -> UnboundOwnerWidget {",
          "  let on_click = @delta.ScopedAction::empty(rt)",
          "  { scope, on_click }",
          "}",
          "",
          "pub struct PartialBranchWidget {",
          "  scope : @delta.OwnerScope",
          "  on_click : @delta.ScopedAction",
          "}",
          "",
          "pub fn make_partial_branch(rt : @delta.Runtime, scope : @delta.OwnerScope, ext : @delta.ScopedAction, flag : Bool) -> PartialBranchWidget {",
          "  if flag {",
          "    let on_click = @delta.ScopedAction::empty(rt, owner=scope)",
          "    { scope, on_click }",
          "  } else {",
          "    { scope, on_click: ext }",
          "  }",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.violations.length !== 3 ||
        !res.violations.some((v) => v.includes("ExternalParamWidget") && v.includes("on_click")) ||
        !res.violations.some((v) => v.includes("UnboundOwnerWidget") && v.includes("on_click")) ||
        !res.violations.some((v) => v.includes("PartialBranchWidget") && v.includes("on_click"))
      ) {
        failures.push(`neg18_delta_scoped_unbound_ctor expected 3 violations (ExternalParamWidget, UnboundOwnerWidget, PartialBranchWidget), got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 24 (Negative / Wave 2 P2-2): wrapped collection of ScopedAction, mut ScopedAction, and optional owner? forwarding
    {
      const dir = path.join(tmpDir, "neg19_delta_scoped_wrapped_mut_and_opt_owner");
      writeFixtureTree(dir, {
        "src/neg19/widget.mbt": [
          "pub struct WrappedArrayScopedWidget {",
          "  scope : @delta.OwnerScope",
          "  actions : Array[@delta.ScopedAction]",
          "}",
          "",
          "pub fn make_wrapped_array(scope : @delta.OwnerScope) -> WrappedArrayScopedWidget {",
          "  { scope, actions: [] }",
          "}",
          "",
          "pub struct MutScopedFieldWidget {",
          "  scope : @delta.OwnerScope",
          "  mut on_click : @delta.ScopedAction",
          "}",
          "",
          "pub fn make_mut_scoped(rt : @delta.Runtime, scope : @delta.OwnerScope) -> MutScopedFieldWidget {",
          "  let on_click = @delta.ScopedAction::empty(rt, owner=scope)",
          "  { scope, on_click }",
          "}",
          "",
          "pub struct OptOwnerForwardWidget {",
          "  scope : @delta.OwnerScope",
          "  on_click : @delta.ScopedAction",
          "}",
          "",
          "pub fn make_opt_owner(rt : @delta.Runtime, scope : @delta.OwnerScope, owner? : @delta.OwnerScope) -> OptOwnerForwardWidget {",
          "  let on_click = @delta.ScopedAction::empty(rt, owner?)",
          "  { scope, on_click }",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.violations.length !== 3 ||
        !res.violations.some((v) => v.includes("WrappedArrayScopedWidget") && v.includes("actions")) ||
        !res.violations.some((v) => v.includes("MutScopedFieldWidget") && v.includes("on_click")) ||
        !res.violations.some((v) => v.includes("OptOwnerForwardWidget") && v.includes("on_click"))
      ) {
        failures.push(`neg19_delta_scoped_wrapped_mut_and_opt_owner expected 3 violations, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 25 (Negative / G1): bare `.clear()` without `.shrink_to_fit()` on Array / Deque / Ref[Array/Deque] must FAIL
    {
      const dir = path.join(tmpDir, "neg20_g1_array_deque_clear_without_shrink");
      writeFixtureTree(dir, {
        "src/g1neg/w.mbt": [
          "pub struct BareClearWidget {",
          "  scope : @delta.OwnerScope",
          "  arr : Array[() -> Unit]",
          "  dq : Deque[() -> Unit]",
          "  arr_ref : Ref[Array[() -> Unit]]",
          "  dq_ref : Ref[Deque[() -> Unit]]",
          "  split_arr : Array[() -> Unit]",
          "}",
          "",
          "pub fn make_bare_clear(scope : @delta.OwnerScope) -> BareClearWidget {",
          "  let w : BareClearWidget = {",
          "    scope,",
          "    arr: [],",
          "    dq: Deque::new(),",
          "    arr_ref: Ref([]),",
          "    dq_ref: Ref(Deque::new()),",
          "    split_arr: [],",
          "  }",
          "  scope.on_cleanup(() => {",
          "    w.arr.clear()",
          "    w.dq.clear()",
          "    w.arr_ref.val.clear()",
          "    w.dq_ref.val.clear()",
          "    w.split_arr.clear()",
          "  })",
          "  // Splitting clear and shrink across separate LIFO on_cleanup callbacks must NOT pass",
          "  scope.on_cleanup(() => {",
          "    w.split_arr.shrink_to_fit()",
          "  })",
          "  w",
          "}",
          "",
          "pub struct BareClearMgr {",
          "  rt : @delta.Runtime",
          "  hooks : Array[() -> Unit]",
          "}",
          "",
          "pub fn BareClearMgr::new() -> BareClearMgr {",
          "  { rt: @delta.Runtime::new(), hooks: [] }",
          "}",
          "",
          "pub fn BareClearMgr::dispose(self : BareClearMgr) -> Unit {",
          "  self.hooks.clear()",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.violations.length !== 2 ||
        !res.violations.some(
          (v) =>
            v.includes("BareClearWidget") &&
            v.includes("arr :") &&
            v.includes("dq :") &&
            v.includes("arr_ref") &&
            v.includes("dq_ref") &&
            v.includes("split_arr")
        ) ||
        !res.violations.some((v) => v.includes("BareClearMgr") && v.includes("hooks"))
      ) {
        failures.push(`neg20_g1_array_deque_clear_without_shrink expected 2 G1 violations, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 26 (Positive / G1): Array/Deque `.clear()` + `.shrink_to_fit()` (inline & via helper),
    // rebind-to-empty, and Map/SlotPool bare `.clear()` must PASS
    {
      const dir = path.join(tmpDir, "pos6_g1_array_deque_shrink_and_rebind");
      writeFixtureTree(dir, {
        "src/g1pos/w.mbt": [
          "pub struct GoodG1Widget {",
          "  scope : @delta.OwnerScope",
          "  arr : Array[() -> Unit]",
          "  dq : Deque[() -> Unit]",
          "  mut rebound_arr : Array[() -> Unit]",
          "  arr_ref : Ref[Array[() -> Unit]]",
          "  dq_ref : Ref[Deque[() -> Unit]]",
          "  map_cb : Map[Int, () -> Unit]",
          "  pool_cb : SlotPool[() -> Unit]",
          "}",
          "",
          "fn shrink_dq_helper(w : GoodG1Widget) -> Unit {",
          "  w.dq.shrink_to_fit()",
          "}",
          "",
          "pub fn make_good_g1(scope : @delta.OwnerScope) -> GoodG1Widget {",
          "  let w : GoodG1Widget = {",
          "    scope,",
          "    arr: [],",
          "    dq: Deque::new(),",
          "    rebound_arr: [],",
          "    arr_ref: Ref([]),",
          "    dq_ref: Ref(Deque::new()),",
          "    map_cb: Map([]),",
          "    pool_cb: SlotPool::new(),",
          "  }",
          "  scope.on_cleanup(() => {",
          "    w.arr.clear()",
          "    w.arr.shrink_to_fit()",
          "    w.dq.clear()",
          "    shrink_dq_helper(w)",
          "    w.rebound_arr = []",
          "    w.arr_ref.val = []",
          "    w.dq_ref.val = Deque::new()",
          "    w.map_cb.clear()",
          "    w.pool_cb.clear()",
          "  })",
          "  w",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (!res.ok || res.violations.length !== 0 || res.unknowns.length !== 0 || res.auditedRecords.length !== 1) {
        failures.push(`pos6_g1_array_deque_shrink_and_rebind expected pass with 1 audited struct, got: ${JSON.stringify(res)}`);
      } else {
        positivePassed++;
      }
    }

    // Fixture 27 (Negative / G2): non-pub container-owned-entry in Array/Deque holding immutable bare closure
    // or immutable non-Scoped closure-bearing enum must FAIL even when container clears + shrinks
    {
      const dir = path.join(tmpDir, "neg21_g2_array_deque_immutable_closure_entry");
      writeFixtureTree(dir, {
        "src/g2neg/w.mbt": [
          "priv enum HookTarget {",
          "  Empty",
          "  Action(() -> Unit)",
          "}",
          "",
          "priv struct RawHookEntry {",
          "  id : Int",
          "  cb : () -> Unit",
          "}",
          "",
          "priv struct RawEnumEntry {",
          "  id : Int",
          "  target : HookTarget",
          "}",
          "",
          "pub struct HookHost {",
          "  rt : @delta.Runtime",
          "  hooks : Array[RawHookEntry]",
          "  queue : Deque[RawEnumEntry]",
          "}",
          "",
          "pub fn HookHost::new() -> HookHost {",
          "  { rt: @delta.Runtime::new(), hooks: [], queue: Deque::new() }",
          "}",
          "",
          "pub fn HookHost::dispose(self : HookHost) -> Unit {",
          "  self.hooks.clear()",
          "  self.hooks.shrink_to_fit()",
          "  self.queue.clear()",
          "  self.queue.shrink_to_fit()",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.violations.length !== 2 ||
        !res.violations.some((v) => v.includes("RawHookEntry") && v.includes("cb : () -> Unit")) ||
        !res.violations.some((v) => v.includes("RawEnumEntry") && v.includes("target : HookTarget"))
      ) {
        failures.push(`neg21_g2_array_deque_immutable_closure_entry expected 2 G2 violations (RawHookEntry, RawEnumEntry), got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 28 (Positive / G2): Array/Deque entries with @delta.Scoped* / mut / Ref pass,
    // and Map/SlotPool entries with immutable bare closures / closure enums do NOT false-positive
    {
      const dir = path.join(tmpDir, "pos7_g2_scoped_array_entry_and_map_raw_entry");
      writeFixtureTree(dir, {
        "src/g2pos/w.mbt": [
          "priv enum PoolTarget {",
          "  Empty",
          "  Fn(() -> Unit)",
          "}",
          "",
          "priv struct ScopedHookEntry {",
          "  id : Int",
          "  cb : @delta.ScopedAction",
          "}",
          "",
          "priv struct MutHookEntry {",
          "  id : Int",
          "  mut cb : (() -> Unit)?",
          "  ref_cb : Ref[(() -> Unit)?]",
          "}",
          "",
          "priv struct MapRawEntry {",
          "  cb : () -> Unit",
          "}",
          "",
          "priv struct PoolRawEntry {",
          "  target : PoolTarget",
          "}",
          "",
          "pub struct GoodG2Host {",
          "  rt : @delta.Runtime",
          "  scoped_hooks : Array[ScopedHookEntry]",
          "  mut_hooks : Deque[MutHookEntry]",
          "  map_entries : Map[Int, MapRawEntry]",
          "  pool_entries : SlotPool[PoolRawEntry]",
          "}",
          "",
          "pub fn GoodG2Host::new() -> GoodG2Host {",
          "  {",
          "    rt: @delta.Runtime::new(),",
          "    scoped_hooks: [],",
          "    mut_hooks: Deque::new(),",
          "    map_entries: Map([]),",
          "    pool_entries: SlotPool::new(),",
          "  }",
          "}",
          "",
          "pub fn GoodG2Host::dispose(self : GoodG2Host) -> Unit {",
          "  self.scoped_hooks.clear()",
          "  self.scoped_hooks.shrink_to_fit()",
          "  self.mut_hooks.clear()",
          "  self.mut_hooks.shrink_to_fit()",
          "  self.map_entries.clear()",
          "  self.pool_entries.clear()",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (!res.ok || res.violations.length !== 0 || res.unknowns.length !== 0 || res.auditedRecords.length !== 5) {
        failures.push(`pos7_g2_scoped_array_entry_and_map_raw_entry expected pass with 5 audited structs, got: ${JSON.stringify(res)}`);
      } else {
        positivePassed++;
      }
    }

    // Fixture 29 (Negative / G3): non-pub passive wrapper holding cross-package closure widget
    // (or 2-hop local wrapper) inside Array must be propagated and rejected if shrink_to_fit is missing
    {
      const dir = path.join(tmpDir, "neg22_g3_passive_wrapper_in_array_missing_shrink");
      writeFixtureTree(dir, {
        "src/widgets/overlay.mbt": [
          "pub struct OverlayLayer {",
          "  scope : @delta.OwnerScope",
          "  on_close : @delta.ScopedAction",
          "}",
          "",
          "pub fn OverlayLayer::new(rt : @delta.Runtime, scope : @delta.OwnerScope) -> OverlayLayer {",
          "  let on_close = @delta.ScopedAction::empty(rt, owner=scope)",
          "  { scope, on_close }",
          "}",
        ].join("\n"),
        "src/host/app.mbt": [
          "priv struct RegisteredOverlay {",
          "  id : Int",
          "  layer : @widgets.OverlayLayer",
          "}",
          "",
          "priv struct NestedRegisteredOverlay {",
          "  inner : RegisteredOverlay",
          "}",
          "",
          "priv struct HostCore {",
          "  overlays : Array[RegisteredOverlay]",
          "  nested : Array[NestedRegisteredOverlay]",
          "}",
          "",
          "pub struct HostSession {",
          "  rt : @delta.Runtime",
          "  core : HostCore",
          "}",
          "",
          "pub fn HostSession::new() -> HostSession {",
          "  { rt: @delta.Runtime::new(), core: { overlays: [], nested: [] } }",
          "}",
          "",
          "pub fn HostSession::destroy_wire(self : HostSession) -> Unit {",
          "  self.core.overlays.clear()",
          "  self.core.nested.clear()",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.unknowns.length !== 0 ||
        !res.violations.some(
          (v) => v.includes("HostCore") && v.includes("overlays") && v.includes("nested")
        ) ||
        !res.violations.some(
          (v) => v.includes("RegisteredOverlay") && v.includes("HostCore.overlays")
        ) ||
        !res.violations.some(
          (v) => v.includes("NestedRegisteredOverlay") && v.includes("HostCore.nested")
        )
      ) {
        failures.push(`neg22_g3_passive_wrapper_in_array_missing_shrink expected G3 violations on HostCore/RegisteredOverlay/NestedRegisteredOverlay, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 30 (Positive / G3): passive wrapper in Array with clear + shrink_to_fit passes AND
    // top-level non-collection SingletonWrapper does NOT trigger false `unknown > 0`
    {
      const dir = path.join(tmpDir, "pos8_g3_passive_wrapper_shrunk_and_singleton_wrapper");
      writeFixtureTree(dir, {
        "src/widgets/overlay.mbt": [
          "pub struct OverlayLayer {",
          "  scope : @delta.OwnerScope",
          "  on_close : @delta.ScopedAction",
          "}",
          "",
          "pub fn OverlayLayer::new(rt : @delta.Runtime, scope : @delta.OwnerScope) -> OverlayLayer {",
          "  let on_close = @delta.ScopedAction::empty(rt, owner=scope)",
          "  { scope, on_close }",
          "}",
        ].join("\n"),
        "src/host/app.mbt": [
          "priv struct RegisteredOverlay {",
          "  id : Int",
          "  layer : @widgets.OverlayLayer",
          "}",
          "",
          "priv struct SingletonWrapper {",
          "  layer : @widgets.OverlayLayer",
          "}",
          "",
          "priv struct HostCore {",
          "  overlays : Array[RegisteredOverlay]",
          "}",
          "",
          "pub struct HostSession {",
          "  rt : @delta.Runtime",
          "  core : HostCore",
          "}",
          "",
          "pub fn HostSession::new() -> HostSession {",
          "  { rt: @delta.Runtime::new(), core: { overlays: [] } }",
          "}",
          "",
          "pub fn HostSession::destroy_wire(self : HostSession) -> Unit {",
          "  self.core.overlays.clear()",
          "  self.core.overlays.shrink_to_fit()",
          "}",
          "",
          "fn use_singleton(layer : @widgets.OverlayLayer) -> SingletonWrapper {",
          "  { layer }",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      const hostCoreRec = res.auditedRecords.find((r) => r.name === "HostCore");
      const regRec = res.auditedRecords.find((r) => r.name === "RegisteredOverlay");
      const singletonRec = res.auditedRecords.find((r) => r.name === "SingletonWrapper");
      if (
        !res.ok ||
        res.violations.length !== 0 ||
        res.unknowns.length !== 0 ||
        !hostCoreRec ||
        !hostCoreRec.fields.includes("overlays") ||
        !regRec ||
        regRec.category !== "container-owned-entry" ||
        singletonRec
      ) {
        failures.push(`pos8_g3_passive_wrapper_shrunk_and_singleton_wrapper expected HostCore.overlays + RegisteredOverlay audited and SingletonWrapper ignored without unknown, got: ${JSON.stringify(res)}`);
      } else {
        positivePassed++;
      }
    }

    // Fixture 31 (Negative / G1 v2.1): cross-receiver `.clear()` + `.shrink_to_fit()`
    // (inline `self.hooks.clear(); other.hooks.shrink_to_fit()` and cross-helper `shrink_dq_helper(other)`) must FAIL
    {
      const dir = path.join(tmpDir, "neg23_g1_cross_receiver_pairing");
      writeFixtureTree(dir, {
        "src/g1cross/w.mbt": [
          "pub struct CrossRecvMgr {",
          "  rt : @delta.Runtime",
          "  hooks : Array[() -> Unit]",
          "}",
          "",
          "pub fn CrossRecvMgr::new() -> CrossRecvMgr {",
          "  { rt: @delta.Runtime::new(), hooks: [] }",
          "}",
          "",
          "pub fn CrossRecvMgr::dispose(self : CrossRecvMgr, other : CrossRecvMgr) -> Unit {",
          "  self.hooks.clear()",
          "  other.hooks.shrink_to_fit()",
          "}",
          "",
          "pub struct CrossHelperWidget {",
          "  scope : @delta.OwnerScope",
          "  dq : Deque[() -> Unit]",
          "}",
          "",
          "fn shrink_other_dq(widget : CrossHelperWidget) -> Unit {",
          "  widget.dq.shrink_to_fit()",
          "}",
          "",
          "pub fn make_cross_helper_bad(scope : @delta.OwnerScope, other : CrossHelperWidget) -> CrossHelperWidget {",
          "  let w : CrossHelperWidget = { scope, dq: Deque::new() }",
          "  scope.on_cleanup(() => {",
          "    w.dq.clear()",
          "    shrink_other_dq(other)",
          "  })",
          "  w",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.violations.length !== 2 ||
        !res.violations.some((v) => v.includes("CrossRecvMgr") && v.includes("hooks")) ||
        !res.violations.some((v) => v.includes("CrossHelperWidget") && v.includes("dq"))
      ) {
        failures.push(`neg23_g1_cross_receiver_pairing expected 2 violations (CrossRecvMgr.hooks, CrossHelperWidget.dq), got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 32 (Negative / G1 v2.1): unrelated same-named local variable in dispose
    // (`let hooks = []; hooks.clear(); hooks.shrink_to_fit()`) & shadowed local variable inside on_cleanup must FAIL
    {
      const dir = path.join(tmpDir, "neg24_g1_unrelated_and_shadowed_local_var");
      writeFixtureTree(dir, {
        "src/g1local/w.mbt": [
          "pub struct LocalVarBypassMgr {",
          "  rt : @delta.Runtime",
          "  hooks : Array[() -> Unit]",
          "}",
          "",
          "pub fn LocalVarBypassMgr::new() -> LocalVarBypassMgr {",
          "  { rt: @delta.Runtime::new(), hooks: [] }",
          "}",
          "",
          "pub fn LocalVarBypassMgr::dispose(self : LocalVarBypassMgr) -> Unit {",
          "  let hooks : Array[() -> Unit] = []",
          "  hooks.clear()",
          "  hooks.shrink_to_fit()",
          "  ignore(self)",
          "}",
          "",
          "pub struct ShadowedCleanupWidget {",
          "  scope : @delta.OwnerScope",
          "  hooks : Array[() -> Unit]",
          "}",
          "",
          "pub fn make_shadowed_bad(scope : @delta.OwnerScope) -> ShadowedCleanupWidget {",
          "  let hooks : Array[() -> Unit] = []",
          "  let w : ShadowedCleanupWidget = { scope, hooks }",
          "  scope.on_cleanup(() => {",
          "    let hooks : Array[() -> Unit] = []",
          "    hooks.clear()",
          "    hooks.shrink_to_fit()",
          "  })",
          "  w",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.violations.length !== 2 ||
        !res.violations.some((v) => v.includes("LocalVarBypassMgr") && v.includes("hooks")) ||
        !res.violations.some((v) => v.includes("ShadowedCleanupWidget") && v.includes("hooks"))
      ) {
        failures.push(`neg24_g1_unrelated_and_shadowed_local_var expected 2 violations (LocalVarBypassMgr.hooks, ShadowedCleanupWidget.hooks), got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 33 (Negative / G1 v2.1): mutually exclusive `if/else` split (`clear` in then, `shrink_to_fit` in else)
    // and single-side missing shrink/clear must FAIL
    {
      const dir = path.join(tmpDir, "neg25_g1_if_else_split_and_partial");
      writeFixtureTree(dir, {
        "src/g1ifelse/w.mbt": [
          "pub struct SplitBranchMgr {",
          "  rt : @delta.Runtime",
          "  hooks : Array[() -> Unit]",
          "}",
          "",
          "pub fn SplitBranchMgr::new() -> SplitBranchMgr {",
          "  { rt: @delta.Runtime::new(), hooks: [] }",
          "}",
          "",
          "pub fn SplitBranchMgr::dispose(self : SplitBranchMgr, cond : Bool) -> Unit {",
          "  if cond {",
          "    self.hooks.clear()",
          "  } else {",
          "    self.hooks.shrink_to_fit()",
          "  }",
          "}",
          "",
          "pub struct PartialBranchMgr {",
          "  rt : @delta.Runtime",
          "  hooks : Array[() -> Unit]",
          "}",
          "",
          "pub fn PartialBranchMgr::new() -> PartialBranchMgr {",
          "  { rt: @delta.Runtime::new(), hooks: [] }",
          "}",
          "",
          "pub fn PartialBranchMgr::dispose(self : PartialBranchMgr, cond : Bool) -> Unit {",
          "  if cond {",
          "    self.hooks.clear()",
          "    self.hooks.shrink_to_fit()",
          "  } else {",
          "    self.hooks.clear()",
          "  }",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.violations.length !== 2 ||
        !res.violations.some((v) => v.includes("SplitBranchMgr") && v.includes("hooks")) ||
        !res.violations.some((v) => v.includes("PartialBranchMgr") && v.includes("hooks"))
      ) {
        failures.push(`neg25_g1_if_else_split_and_partial expected 2 violations (SplitBranchMgr, PartialBranchMgr), got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 34 (Negative / G1 v2.1): arbitrary business single-sided guard (`if flag { ... }`),
    // conditional helper call `if flag { shrink_helper(w) }`, mismatched non-empty guard, and arbitrary early return must FAIL
    {
      const dir = path.join(tmpDir, "neg26_g1_business_flag_guards");
      writeFixtureTree(dir, {
        "src/g1flag/w.mbt": [
          "pub struct FlagGuardMgr {",
          "  rt : @delta.Runtime",
          "  hooks : Array[() -> Unit]",
          "}",
          "",
          "pub fn FlagGuardMgr::new() -> FlagGuardMgr {",
          "  { rt: @delta.Runtime::new(), hooks: [] }",
          "}",
          "",
          "pub fn FlagGuardMgr::dispose(self : FlagGuardMgr, flag : Bool) -> Unit {",
          "  if flag {",
          "    self.hooks.clear()",
          "    self.hooks.shrink_to_fit()",
          "  }",
          "}",
          "",
          "pub struct MismatchedGuardMgr {",
          "  rt : @delta.Runtime",
          "  a : Array[() -> Unit]",
          "  b : Array[() -> Unit]",
          "}",
          "",
          "pub fn MismatchedGuardMgr::new() -> MismatchedGuardMgr {",
          "  { rt: @delta.Runtime::new(), a: [], b: [] }",
          "}",
          "",
          "pub fn MismatchedGuardMgr::dispose(self : MismatchedGuardMgr) -> Unit {",
          "  if !self.a.is_empty() {",
          "    self.a.clear()",
          "    self.a.shrink_to_fit()",
          "    self.b.clear()",
          "    self.b.shrink_to_fit()",
          "  }",
          "}",
          "",
          "pub struct ConditionalHelperWidget {",
          "  scope : @delta.OwnerScope",
          "  dq : Deque[() -> Unit]",
          "}",
          "",
          "fn shrink_cond_dq(widget : ConditionalHelperWidget) -> Unit {",
          "  widget.dq.shrink_to_fit()",
          "}",
          "",
          "pub fn make_cond_helper_bad(scope : @delta.OwnerScope, flag : Bool) -> ConditionalHelperWidget {",
          "  let w : ConditionalHelperWidget = { scope, dq: Deque::new() }",
          "  scope.on_cleanup(() => {",
          "    w.dq.clear()",
          "    if flag {",
          "      shrink_cond_dq(w)",
          "    }",
          "  })",
          "  w",
          "}",
          "",
          "pub struct EarlyReturnFlagMgr {",
          "  rt : @delta.Runtime",
          "  hooks : Array[() -> Unit]",
          "}",
          "",
          "pub fn EarlyReturnFlagMgr::new() -> EarlyReturnFlagMgr {",
          "  { rt: @delta.Runtime::new(), hooks: [] }",
          "}",
          "",
          "pub fn EarlyReturnFlagMgr::dispose(self : EarlyReturnFlagMgr, flag : Bool) -> Unit {",
          "  if flag {",
          "    return",
          "  }",
          "  self.hooks.clear()",
          "  self.hooks.shrink_to_fit()",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.violations.length !== 4 ||
        !res.violations.some((v) => v.includes("FlagGuardMgr") && v.includes("hooks")) ||
        !res.violations.some((v) => v.includes("MismatchedGuardMgr") && v.includes("b :") && !v.includes("a :")) ||
        !res.violations.some((v) => v.includes("ConditionalHelperWidget") && v.includes("dq")) ||
        !res.violations.some((v) => v.includes("EarlyReturnFlagMgr") && v.includes("hooks"))
      ) {
        failures.push(`neg26_g1_business_flag_guards expected 4 violations (FlagGuardMgr, MismatchedGuardMgr.b, ConditionalHelperWidget, EarlyReturnFlagMgr), got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 35 (Positive / G1 v2.1): valid `!self.disposed` guard, `if self.disposed { return }` early-return guard,
    // same-receiver non-empty/length/capacity guards, `if/else` with both sides clearing (plus diverging `abort`),
    // and cross-helper parameter rename (`widget : RenamedHelperWidget`) must PASS
    {
      const dir = path.join(tmpDir, "pos9_g1_valid_guards_and_param_rename");
      writeFixtureTree(dir, {
        "src/g1valid/w.mbt": [
          "pub struct GuardedDisposeMgr {",
          "  rt : @delta.Runtime",
          "  mut disposed : Bool",
          "  hooks : Array[() -> Unit]",
          "  len_arr : Array[() -> Unit]",
          "  cap_arr : Array[() -> Unit]",
          "  both_arr : Array[() -> Unit]",
          "  abort_arr : Array[() -> Unit]",
          "}",
          "",
          "pub fn GuardedDisposeMgr::new() -> GuardedDisposeMgr {",
          "  { rt: @delta.Runtime::new(), disposed: false, hooks: [], len_arr: [], cap_arr: [], both_arr: [], abort_arr: [] }",
          "}",
          "",
          "pub fn GuardedDisposeMgr::dispose(self : GuardedDisposeMgr, fast : Bool) -> Unit {",
          "  if !self.disposed {",
          "    self.disposed = true",
          "    if !self.hooks.is_empty() {",
          "      self.hooks.clear()",
          "      self.hooks.shrink_to_fit()",
          "    }",
          "    if self.len_arr.length() > 0 {",
          "      self.len_arr.clear()",
          "      self.len_arr.shrink_to_fit()",
          "    }",
          "    if self.cap_arr.capacity() > 0 {",
          "      self.cap_arr.clear()",
          "      self.cap_arr.shrink_to_fit()",
          "    }",
          "    if fast {",
          "      self.both_arr.clear()",
          "      self.both_arr.shrink_to_fit()",
          "    } else {",
          "      self.both_arr.clear()",
          "      self.both_arr.shrink_to_fit()",
          "    }",
          "    if fast {",
          "      self.abort_arr.clear()",
          "      self.abort_arr.shrink_to_fit()",
          "    } else {",
          "      abort(\"unreachable\")",
          "    }",
          "  }",
          "}",
          "",
          "pub struct EarlyReturnDisposedMgr {",
          "  rt : @delta.Runtime",
          "  mut disposed : Bool",
          "  hooks : Array[() -> Unit]",
          "}",
          "",
          "pub fn EarlyReturnDisposedMgr::new() -> EarlyReturnDisposedMgr {",
          "  { rt: @delta.Runtime::new(), disposed: false, hooks: [] }",
          "}",
          "",
          "pub fn EarlyReturnDisposedMgr::dispose(self : EarlyReturnDisposedMgr) -> Unit {",
          "  if self.disposed {",
          "    return",
          "  }",
          "  self.disposed = true",
          "  self.hooks.clear()",
          "  self.hooks.shrink_to_fit()",
          "}",
          "",
          "pub struct RenamedHelperWidget {",
          "  scope : @delta.OwnerScope",
          "  dq : Deque[() -> Unit]",
          "}",
          "",
          "fn shrink_dq_renamed(widget : RenamedHelperWidget) -> Unit {",
          "  widget.dq.shrink_to_fit()",
          "}",
          "",
          "pub fn make_renamed_helper_good(scope : @delta.OwnerScope) -> RenamedHelperWidget {",
          "  let w : RenamedHelperWidget = { scope, dq: Deque::new() }",
          "  scope.on_cleanup(() => {",
          "    w.dq.clear()",
          "    shrink_dq_renamed(w)",
          "  })",
          "  w",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (!res.ok || res.violations.length !== 0 || res.unknowns.length !== 0 || res.auditedRecords.length !== 3) {
        failures.push(`pos9_g1_valid_guards_and_param_rename expected pass with 3 audited structs, got: ${JSON.stringify(res)}`);
      } else {
        positivePassed++;
      }
    }
    // Fixture 36 (Negative / G2 v2.1): nested generic containers (`Map[Int, Array[RawEntry]]`,
    // `Ref[Map[Int, Deque[RawDequeEntry]]]`, `Array[Array[RawNestedEntry]]`) holding non-pub entries
    // with immutable bare closures or immutable closure enums must FAIL G2 even when outer containers clear
    {
      const dir = path.join(tmpDir, "neg27_g2_nested_generic_array_deque_raw_entry");
      writeFixtureTree(dir, {
        "src/g2nestedneg/w.mbt": [
          "priv enum NestedHookEnum {",
          "  Idle",
          "  Run(() -> Unit)",
          "}",
          "",
          "priv struct RawMapArrEntry {",
          "  id : Int",
          "  cb : () -> Unit",
          "}",
          "",
          "priv struct RawRefMapDqEntry {",
          "  id : Int",
          "  hook : NestedHookEnum",
          "}",
          "",
          "priv struct RawArrArrEntry {",
          "  id : Int",
          "  cb : () -> Unit",
          "}",
          "",
          "pub struct NestedContainerHost {",
          "  rt : @delta.Runtime",
          "  buckets : Map[Int, Array[RawMapArrEntry]]",
          "  ref_buckets : Ref[Map[Int, Deque[RawRefMapDqEntry]]]",
          "  matrix : Array[Array[RawArrArrEntry]]",
          "}",
          "",
          "pub fn NestedContainerHost::new() -> NestedContainerHost {",
          "  {",
          "    rt: @delta.Runtime::new(),",
          "    buckets: Map([]),",
          "    ref_buckets: Ref(Map([])),",
          "    matrix: [],",
          "  }",
          "}",
          "",
          "pub fn NestedContainerHost::dispose(self : NestedContainerHost) -> Unit {",
          "  self.buckets.clear()",
          "  self.ref_buckets.val.clear()",
          "  self.matrix.clear()",
          "  self.matrix.shrink_to_fit()",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.unknowns.length !== 0 ||
        res.violations.length !== 3 ||
        !res.violations.some((v) => v.includes("RawMapArrEntry") && v.includes("NestedContainerHost.buckets")) ||
        !res.violations.some((v) => v.includes("RawRefMapDqEntry") && v.includes("NestedContainerHost.ref_buckets")) ||
        !res.violations.some((v) => v.includes("RawArrArrEntry") && v.includes("NestedContainerHost.matrix"))
      ) {
        failures.push(`neg27_g2_nested_generic_array_deque_raw_entry expected 3 G2 violations, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 37 (Positive / G2 v2.1): nested generic `Map[Int, Array[ScopedEntry]]` /
    // `Ref[Map[Int, Deque[MutEntry]]]` pass with outer Map `.clear()` (no false `.shrink_to_fit()` on Map),
    // and `Map[Array[Int], MapValueRawEntry]` does NOT falsely flag value outside `Array[Int]`
    {
      const dir = path.join(tmpDir, "pos10_g2_nested_generic_scoped_and_map_key_exempt");
      writeFixtureTree(dir, {
        "src/g2nestedpos/w.mbt": [
          "priv struct ScopedNestedEntry {",
          "  id : Int",
          "  cb : @delta.ScopedAction",
          "}",
          "",
          "priv struct MutNestedEntry {",
          "  id : Int",
          "  mut cb : (() -> Unit)?",
          "}",
          "",
          "priv struct MapValueRawEntry {",
          "  cb : () -> Unit",
          "}",
          "",
          "pub struct GoodNestedHost {",
          "  rt : @delta.Runtime",
          "  buckets : Map[Int, Array[ScopedNestedEntry]]",
          "  ref_buckets : Ref[Map[Int, Deque[MutNestedEntry]]]",
          "  key_arr_map : Map[Array[Int], MapValueRawEntry]",
          "}",
          "",
          "pub fn GoodNestedHost::new() -> GoodNestedHost {",
          "  {",
          "    rt: @delta.Runtime::new(),",
          "    buckets: Map([]),",
          "    ref_buckets: Ref(Map([])),",
          "    key_arr_map: Map([]),",
          "  }",
          "}",
          "",
          "pub fn GoodNestedHost::dispose(self : GoodNestedHost) -> Unit {",
          "  self.buckets.clear()",
          "  self.ref_buckets.val.clear()",
          "  self.key_arr_map.clear()",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        !res.ok ||
        res.violations.length !== 0 ||
        res.unknowns.length !== 0 ||
        res.auditedRecords.length !== 4
      ) {
        failures.push(`pos10_g2_nested_generic_scoped_and_map_key_exempt expected pass with 4 audited structs, got: ${JSON.stringify(res)}`);
      } else {
        positivePassed++;
      }
    }

    // Fixture 38 (Negative / G2 v2.1): `@delta.ScopedAction` / `@delta.ScopedCallback` /
    // `@delta.ScopedCell[...]` closure enums & 2-hop / cross-package / struct-carrying closure enums
    // must be tracked by fixed-point, reject missing cleanup, and reject resetting to a 2-hop closure variant
    {
      const dir = path.join(tmpDir, "neg28_g2_scoped_and_multihop_closure_enums");
      writeFixtureTree(dir, {
        "src/coreenum/types.mbt": [
          "pub enum PubScopedEnum {",
          "  Idle",
          "  Act(@delta.ScopedAction)",
          "}",
          "",
          "pub struct PubOverlay {",
          "  scope : @delta.OwnerScope",
          "  on_close : @delta.ScopedAction",
          "}",
          "",
          "pub fn PubOverlay::new(rt : @delta.Runtime, scope : @delta.OwnerScope) -> PubOverlay {",
          "  let on_close = @delta.ScopedAction::empty(rt, owner=scope)",
          "  { scope, on_close }",
          "}",
        ].join("\n"),
        "src/consumer/host.mbt": [
          "priv enum LocalCallbackEnum {",
          "  Off",
          "  On(@delta.ScopedCallback[Int, Unit])",
          "}",
          "",
          "priv enum TwoHopWrap {",
          "  Empty",
          "  WrapLocal(LocalCallbackEnum)",
          "  WrapCross(@coreenum.PubScopedEnum)",
          "  WrapCell(@delta.ScopedCell[LocalCallbackEnum])",
          "  WrapStruct(@coreenum.PubOverlay)",
          "}",
          "",
          "pub struct BadScopedEnumHost {",
          "  rt : @delta.Runtime",
          "  mut direct_scoped : LocalCallbackEnum",
          "  mut reset_to_twohop : TwoHopWrap",
          "  mut reset_to_cross : TwoHopWrap",
          "  mut reset_to_cell : TwoHopWrap",
          "  mut reset_to_struct : TwoHopWrap",
          "}",
          "",
          "pub fn BadScopedEnumHost::new() -> BadScopedEnumHost {",
          "  {",
          "    rt: @delta.Runtime::new(),",
          "    direct_scoped: Off,",
          "    reset_to_twohop: Empty,",
          "    reset_to_cross: Empty,",
          "    reset_to_cell: Empty,",
          "    reset_to_struct: Empty,",
          "  }",
          "}",
          "",
          "pub fn BadScopedEnumHost::dispose(self : BadScopedEnumHost, ov : @coreenum.PubOverlay, cell : @delta.ScopedCell[LocalCallbackEnum]) -> Unit {",
          "  // Missing clear on direct_scoped; all TwoHopWrap slots illegally reset to closure variants",
          "  self.reset_to_twohop = WrapLocal(Off)",
          "  self.reset_to_cross = WrapCross(@coreenum.PubScopedEnum::Idle)",
          "  self.reset_to_cell = WrapCell(cell)",
          "  self.reset_to_struct = WrapStruct(ov)",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.totalClosureEnums !== 3 ||
        res.violations.length !== 1 ||
        !res.violations[0].includes("BadScopedEnumHost") ||
        !res.violations[0].includes("direct_scoped") ||
        !res.violations[0].includes("reset_to_twohop") ||
        !res.violations[0].includes("reset_to_cross") ||
        !res.violations[0].includes("reset_to_cell") ||
        !res.violations[0].includes("reset_to_struct")
      ) {
        failures.push(`neg28_g2_scoped_and_multihop_closure_enums expected totalClosureEnums=3 and 1 violation covering all 5 fields, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 39 (Positive / G2 v2.1): resetting `@delta.ScopedAction` & 2-hop/cross-package closure enums
    // to genuine non-closure variants passes, and data-only `@delta.ScopedCell[Int]` enum is NOT miscounted
    {
      const dir = path.join(tmpDir, "pos11_g2_multihop_enum_clean_and_data_cell_exempt");
      writeFixtureTree(dir, {
        "src/coreenum/types.mbt": [
          "pub enum PubScopedEnum {",
          "  Idle",
          "  Act(@delta.ScopedAction)",
          "}",
        ].join("\n"),
        "src/consumer/host.mbt": [
          "priv enum DataOnlyCellEnum {",
          "  Empty",
          "  Num(@delta.ScopedCell[Int])",
          "}",
          "",
          "priv enum TwoHopWrap {",
          "  Empty",
          "  WrapCross(@coreenum.PubScopedEnum)",
          "}",
          "",
          "pub struct GoodEnumHost {",
          "  rt : @delta.Runtime",
          "  mut slot : TwoHopWrap",
          "  mut opt_cross : @coreenum.PubScopedEnum?",
          "  mut data_cell : DataOnlyCellEnum",
          "}",
          "",
          "pub fn GoodEnumHost::new() -> GoodEnumHost {",
          "  { rt: @delta.Runtime::new(), slot: Empty, opt_cross: None, data_cell: Empty }",
          "}",
          "",
          "pub fn GoodEnumHost::dispose(self : GoodEnumHost) -> Unit {",
          "  self.slot = TwoHopWrap::Empty",
          "  self.opt_cross = None",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        !res.ok ||
        res.totalClosureEnums !== 2 ||
        res.violations.length !== 0 ||
        res.unknowns.length !== 0 ||
        res.auditedRecords.length !== 1 ||
        res.auditedRecords[0].fields.includes("data_cell")
      ) {
        failures.push(`pos11_g2_multihop_enum_clean_and_data_cell_exempt expected pass with totalClosureEnums=2 and data_cell excluded, got: ${JSON.stringify(res)}`);
      } else {
        positivePassed++;
      }
    }

    // Fixture 40 (Negative / G3 v2.1): non-pub passive wrapper holding optional/Ref cross-package closure struct
    // (`T?`, `Option[T]`, `Ref[T?]`) inside `Array[...]` must be propagated and rejected if `shrink_to_fit` is missing
    {
      const dir = path.join(tmpDir, "neg29_g3_optional_passive_wrapper_missing_shrink");
      writeFixtureTree(dir, {
        "src/widgets/overlay.mbt": [
          "pub struct OverlayLayer {",
          "  scope : @delta.OwnerScope",
          "  on_close : @delta.ScopedAction",
          "}",
          "",
          "pub fn OverlayLayer::new(rt : @delta.Runtime, scope : @delta.OwnerScope) -> OverlayLayer {",
          "  let on_close = @delta.ScopedAction::empty(rt, owner=scope)",
          "  { scope, on_close }",
          "}",
        ].join("\n"),
        "src/host/app.mbt": [
          "priv struct OptSuffixOverlay {",
          "  id : Int",
          "  layer : @widgets.OverlayLayer?",
          "}",
          "",
          "priv struct OptGenericOverlay {",
          "  id : Int",
          "  layer : Option[@widgets.OverlayLayer]",
          "}",
          "",
          "priv struct RefOptOverlay {",
          "  id : Int",
          "  layer : Ref[@widgets.OverlayLayer?]",
          "}",
          "",
          "priv struct HostCore {",
          "  a : Array[OptSuffixOverlay]",
          "  b : Array[OptGenericOverlay]",
          "  c : Array[RefOptOverlay]",
          "}",
          "",
          "pub struct HostSession {",
          "  rt : @delta.Runtime",
          "  core : HostCore",
          "}",
          "",
          "pub fn HostSession::new() -> HostSession {",
          "  { rt: @delta.Runtime::new(), core: { a: [], b: [], c: [] } }",
          "}",
          "",
          "pub fn HostSession::destroy_wire(self : HostSession) -> Unit {",
          "  self.core.a.clear()",
          "  self.core.b.clear()",
          "  self.core.c.clear()",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.unknowns.length !== 0 ||
        !res.violations.some((v) => v.includes("HostCore") && v.includes("a :") && v.includes("b :") && v.includes("c :")) ||
        !res.violations.some((v) => v.includes("OptSuffixOverlay") && v.includes("HostCore.a")) ||
        !res.violations.some((v) => v.includes("OptGenericOverlay") && v.includes("HostCore.b")) ||
        !res.violations.some((v) => v.includes("RefOptOverlay") && v.includes("HostCore.c"))
      ) {
        failures.push(`neg29_g3_optional_passive_wrapper_missing_shrink expected G3 violations on HostCore + all 3 optional wrappers, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 41 (Negative / G3 v2.1): Pass 0 cross-package transitive closure-holding `pub struct`
    // (like `@shell.DropRouter` holding `targets : Map[Int, DropTargetEntry]`, not owning root Runtime)
    // wrapped in `Array[WrappedDropRouter]` must be rejected when `shrink_to_fit` is missing
    {
      const dir = path.join(tmpDir, "neg30_g3_cross_pkg_indirect_pub_struct_missing_shrink");
      writeFixtureTree(dir, {
        "src/shell/dnd.mbt": [
          "priv struct DropTargetEntry {",
          "  on_drop : (() -> Unit)?",
          "}",
          "",
          "pub struct DropRouter {",
          "  rt : @delta.Runtime",
          "  targets : Map[Int, DropTargetEntry]",
          "}",
          "",
          "pub fn DropRouter::new(rt : @delta.Runtime) -> DropRouter {",
          "  { rt, targets: Map([]) }",
          "}",
          "",
          "pub fn DropRouter::dispose(self : DropRouter) -> Unit {",
          "  self.targets.clear()",
          "}",
        ].join("\n"),
        "src/host/app.mbt": [
          "priv struct WrappedDropRouter {",
          "  id : Int",
          "  router : @shell.DropRouter",
          "}",
          "",
          "priv struct HostCore {",
          "  primary : @shell.DropRouter",
          "  routers : Array[WrappedDropRouter]",
          "}",
          "",
          "pub struct HostSession {",
          "  rt : @delta.Runtime",
          "  core : HostCore",
          "}",
          "",
          "pub fn HostSession::new() -> HostSession {",
          "  let rt = @delta.Runtime::new()",
          "  { rt, core: { primary: @shell.DropRouter::new(rt), routers: [] } }",
          "}",
          "",
          "pub fn HostSession::destroy_wire(self : HostSession) -> Unit {",
          "  self.core.primary.dispose()",
          "  self.core.routers.clear()",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      if (
        res.ok ||
        res.unknowns.length !== 0 ||
        !res.violations.some((v) => v.includes("HostCore") && v.includes("routers")) ||
        !res.violations.some((v) => v.includes("WrappedDropRouter") && v.includes("HostCore.routers"))
      ) {
        failures.push(`neg30_g3_cross_pkg_indirect_pub_struct_missing_shrink expected G3 violations on HostCore.routers and WrappedDropRouter, got: ${JSON.stringify(res)}`);
      } else {
        negativeRejected++;
      }
    }

    // Fixture 42 (Positive / G3 v2.1): shrunk `Array[OptWrappedOverlay]` + `Array[WrappedDropRouter]` pass
    // as audited entries; non-collection `SingletonOptWrapper` does NOT emit `unknown`; and root-session
    // `pub struct SessionLike` holding only `priv core : HostCore` is NOT falsely exported to
    // `publicClosureStructs` (no false positive on `WindowSlotLike` / `SpineRegistryLike`)
    {
      const dir = path.join(tmpDir, "pos12_g3_optional_and_indirect_pub_clean_no_session_fp");
      writeFixtureTree(dir, {
        "src/widgets/overlay.mbt": [
          "pub struct OverlayLayer {",
          "  scope : @delta.OwnerScope",
          "  on_close : @delta.ScopedAction",
          "}",
          "",
          "pub fn OverlayLayer::new(rt : @delta.Runtime, scope : @delta.OwnerScope) -> OverlayLayer {",
          "  let on_close = @delta.ScopedAction::empty(rt, owner=scope)",
          "  { scope, on_close }",
          "}",
        ].join("\n"),
        "src/shell/dnd.mbt": [
          "priv struct DropTargetEntry {",
          "  on_drop : (() -> Unit)?",
          "}",
          "",
          "pub struct DropRouter {",
          "  rt : @delta.Runtime",
          "  targets : Map[Int, DropTargetEntry]",
          "}",
          "",
          "pub fn DropRouter::new(rt : @delta.Runtime) -> DropRouter {",
          "  { rt, targets: Map([]) }",
          "}",
          "",
          "pub fn DropRouter::dispose(self : DropRouter) -> Unit {",
          "  self.targets.clear()",
          "}",
        ].join("\n"),
        "src/app/session.mbt": [
          "priv struct OptWrappedOverlay {",
          "  id : Int",
          "  layer : @widgets.OverlayLayer?",
          "}",
          "",
          "priv struct WrappedDropRouter {",
          "  id : Int",
          "  router : @shell.DropRouter?",
          "}",
          "",
          "priv struct SingletonOptWrapper {",
          "  layer : @widgets.OverlayLayer?",
          "}",
          "",
          "priv struct AppCoreLike {",
          "  primary_router : @shell.DropRouter",
          "  overlays : Array[OptWrappedOverlay]",
          "  routers : Array[WrappedDropRouter]",
          "}",
          "",
          "pub struct AppSessionLike {",
          "  rt : @delta.Runtime",
          "  core : AppCoreLike",
          "}",
          "",
          "pub fn AppSessionLike::new() -> AppSessionLike {",
          "  let rt = @delta.Runtime::new()",
          "  { rt, core: { primary_router: @shell.DropRouter::new(rt), overlays: [], routers: [] } }",
          "}",
          "",
          "pub fn AppSessionLike::destroy_wire(self : AppSessionLike) -> Unit {",
          "  self.core.primary_router.dispose()",
          "  self.core.overlays.clear()",
          "  self.core.overlays.shrink_to_fit()",
          "  self.core.routers.clear()",
          "  self.core.routers.shrink_to_fit()",
          "}",
          "",
          "priv struct WindowSlotLike {",
          "  mut session : AppSessionLike?",
          "}",
          "",
          "pub struct DesktopRuntimeLike {",
          "  rt : @delta.Runtime",
          "  slots : Array[WindowSlotLike]",
          "}",
          "",
          "pub fn DesktopRuntimeLike::new() -> DesktopRuntimeLike {",
          "  { rt: @delta.Runtime::new(), slots: [] }",
          "}",
          "",
          "fn use_singleton_opt(layer : @widgets.OverlayLayer?) -> SingletonOptWrapper {",
          "  { layer }",
          "}",
        ].join("\n"),
        "src/spine/registry.mbt": [
          "priv struct SpineRegistryLike {",
          "  sessions : Map[Int, @app.AppSessionLike]",
          "}",
        ].join("\n"),
      });
      const res = auditRoot(dir);
      const coreRec = res.auditedRecords.find((r) => r.name === "AppCoreLike");
      const optRec = res.auditedRecords.find((r) => r.name === "OptWrappedOverlay");
      const dndRec = res.auditedRecords.find((r) => r.name === "WrappedDropRouter");
      const singletonRec = res.auditedRecords.find((r) => r.name === "SingletonOptWrapper");
      const slotRec = res.auditedRecords.find((r) => r.name === "WindowSlotLike");
      const spineRec = res.auditedRecords.find((r) => r.name === "SpineRegistryLike");
      if (
        !res.ok ||
        res.violations.length !== 0 ||
        res.unknowns.length !== 0 ||
        !coreRec ||
        !coreRec.fields.includes("overlays") ||
        !coreRec.fields.includes("routers") ||
        !optRec ||
        optRec.category !== "container-owned-entry" ||
        !dndRec ||
        dndRec.category !== "container-owned-entry" ||
        singletonRec ||
        slotRec ||
        spineRec
      ) {
        failures.push(`pos12_g3_optional_and_indirect_pub_clean_no_session_fp expected pass with OptWrappedOverlay+WrappedDropRouter audited and no false positives on Singleton/WindowSlot/SpineRegistry, got: ${JSON.stringify(res)}`);
      } else {
        positivePassed++;
      }
    }
  } finally {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  }

  if (fs.existsSync(tmpDir)) {
    failures.push(`temporary self-test directory was not cleaned: ${tmpDir}`);
  }

  if (failures.length > 0) {
    console.error(`RC_CLEANUP_SELF_TEST_FAIL failures=${failures.length}`);
    for (const f of failures) {
      console.error(`  - ${f}`);
    }
    process.exit(1);
  }

  console.log(
    `RC_CLEANUP_SELF_TEST_PASS cases=${negativeRejected + positivePassed} negative_rejected=${negativeRejected} positive_passed=${positivePassed} temp_cleaned=1`
  );
}

// ---------------------------------------------------------------------------
// 6. Entry point
// ---------------------------------------------------------------------------
if (mode === "self-test") {
  runSelfTest();
  process.exit(0);
}

const res = auditRoot(cliRootDir);
if (!res.ok) {
  if (res.missingSrc) {
    console.error(`RC_CLEANUP_FAIL ${res.violations[0]}`);
  } else {
    console.error(
      `RC_CLEANUP_FAIL audited_structs=${res.auditedRecords.length + res.violations.length + res.unknowns.length} closure_enums=${res.totalClosureEnums} violations=${res.violations.length} unknown=${res.unknowns.length}`
    );
    for (const v of res.violations) {
      console.error(`  [VIOLATION] ${v}`);
    }
    for (const u of res.unknowns) {
      console.error(`  [UNKNOWN] ${u}`);
    }
  }
  process.exit(1);
}

console.log(
  `RC_CLEANUP_PASS files=${res.filesCount} audited_structs=${res.auditedRecords.length} closure_enums=${res.totalClosureEnums} violations=0 unknown=0`
);
for (const r of res.auditedRecords) {
  console.log(`  [OK:${r.category}] ${r.file}:${r.line} ${r.name} (${r.fields.join(", ")})`);
}
NODE_EOF
