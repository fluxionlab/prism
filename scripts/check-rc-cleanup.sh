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
    const m = part.match(/^([a-z_][A-Za-z0-9_]*)~?\s*(?::\s*([\s\S]+))?$/);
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
  const escaped = escapeRegExp(typeName);
  return new RegExp(`(?:^|[^A-Za-z0-9_@.])${escaped}(?=$|[^A-Za-z0-9_])`);
}

function matchArgToCalleeParam(argExpr, argIdx, calleeParams) {
  const labelMatch = argExpr.match(/^([a-z_][A-Za-z0-9_]*)~?\s*=\s*([\s\S]+)$/);
  if (labelMatch) {
    const p = calleeParams.find((cp) => cp.name === labelMatch[1]);
    return p ? { paramName: p.name, expr: labelMatch[2].trim() } : null;
  }
  if (argIdx < calleeParams.length && calleeParams[argIdx].name) {
    return { paramName: calleeParams[argIdx].name, expr: argExpr.trim() };
  }
  return null;
}

// Verify whether `code` explicitly clears `field` (via direct field access or bound Ref/collection var)
function isFieldClearedInCode(
  code,
  field,
  boundVars,
  closureEnums,
  ownerCoreFieldNames,
  allowDotField = true
) {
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

  const varsToCheck = new Set(
    boundVars ? [...boundVars] : allowDotField ? [fname] : []
  );

  // 1. Collection field: `.clear()`
  if (isCol) {
    if (allowDotField) {
      const dotClearRe = new RegExp(`\\.${fname}\\s*\\.\\s*clear\\s*\\(`);
      if (dotClearRe.test(code)) return true;
      for (const ownerField of ownerCoreFieldNames || []) {
        if (new RegExp(`\\.${ownerField}\\s*\\.\\s*${fname}\\s*\\.\\s*clear\\s*\\(`).test(code)) {
          return true;
        }
      }
    }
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
        if (allowDotField && new RegExp(`\\.${fname}\\s*\\.\\s*val\\s*=\\s*None\\b`).test(code)) {
          return true;
        }
        if (allowDotField) {
          for (const ownerField of ownerCoreFieldNames || []) {
            if (new RegExp(`\\.${ownerField}\\s*\\.\\s*${fname}\\s*\\.\\s*val\\s*=\\s*None\\b`).test(code)) {
              return true;
            }
          }
        }
        for (const v of varsToCheck) {
          if (new RegExp(`\\b${v}\\s*\\.\\s*val\\s*=\\s*None\\b`).test(code)) return true;
        }
      } else if (field.isMut && allowDotField) {
        if (new RegExp(`\\.${fname}\\s*=\\s*None\\b`).test(code)) return true;
        for (const ownerField of ownerCoreFieldNames || []) {
          if (new RegExp(`\\.${ownerField}\\s*\\.\\s*${fname}\\s*=\\s*None\\b`).test(code)) return true;
        }
      }
    }

    if (nonClosureVariants.length > 0) {
      const variantAlternation = nonClosureVariants.join("|");
      const rhsPattern = `(?:${referencedEnum.name}\\s*::\\s*)?(?:${variantAlternation})\\b`;
      if (isRef) {
        if (allowDotField && new RegExp(`\\.${fname}\\s*\\.\\s*val\\s*=\\s*${rhsPattern}`).test(code)) {
          return true;
        }
        if (allowDotField) {
          for (const ownerField of ownerCoreFieldNames || []) {
            if (new RegExp(`\\.${ownerField}\\s*\\.\\s*${fname}\\s*\\.\\s*val\\s*=\\s*${rhsPattern}`).test(code)) {
              return true;
            }
          }
        }
        for (const v of varsToCheck) {
          if (new RegExp(`\\b${v}\\s*\\.\\s*val\\s*=\\s*${rhsPattern}`).test(code)) return true;
        }
      } else if (field.isMut && allowDotField) {
        if (new RegExp(`\\.${fname}\\s*=\\s*${rhsPattern}`).test(code)) return true;
        for (const ownerField of ownerCoreFieldNames || []) {
          if (new RegExp(`\\.${ownerField}\\s*\\.\\s*${fname}\\s*=\\s*${rhsPattern}`).test(code)) {
            return true;
          }
        }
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
    if (allowDotField && new RegExp(`\\.${fname}\\s*\\.\\s*val\\s*=\\s*None\\b`).test(code)) {
      return true;
    }
    if (allowDotField) {
      for (const ownerField of ownerCoreFieldNames || []) {
        if (new RegExp(`\\.${ownerField}\\s*\\.\\s*${fname}\\s*\\.\\s*val\\s*=\\s*None\\b`).test(code)) {
          return true;
        }
      }
    }
    for (const v of varsToCheck) {
      if (new RegExp(`\\b${v}\\s*\\.\\s*val\\s*=\\s*None\\b`).test(code)) return true;
    }
    return false;
  }

  // 4. Direct mutable optional closure field (`mut f : (... -> ...)?`): `.f = None`
  if (field.isMut && /\?$/.test(rawType) && allowDotField) {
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
      const rawSrc = fs.readFileSync(fullFile, "utf8").replace(/\r\n/g, "\n");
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
    //     of passive `priv struct` closure-entry records.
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

    // All structs that must be audited in this package
    const auditStructNames = new Set([
      ...directClosureStructs,
      ...containerEntryFields.keys(),
    ]);

    // Helper: find primary functions belonging to struct S (methods `S::...` or constructors returning `S`)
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

    // Helper: traverse reachable same-package helper functions invoked from a code snippet
    // (enforcing strict call reachability so uncalled dead helpers never mask violations).
    function collectReachableCalleesFromCode(
      code,
      sName,
      allFieldNames,
      callerBindings,
      callerAllowDot,
      callerViaField,
      callerHolderName
    ) {
      const sRe = new RegExp(`\\b${sName}\\b`);
      const holderRe = callerHolderName ? new RegExp(`\\b${callerHolderName}\\b`) : null;
      const reached = [];

      for (const callee of pkgFuncs) {
        if (callee.name.includes("::")) {
          const [ownerType, methodName] = callee.name.split("::");
          if (ownerType === sName && isMethodCalled(code, sName, methodName)) {
            reached.push({
              fn: callee,
              allowDot: true,
              viaField: null,
              holderName: null,
              bindings: null,
            });
          } else if (
            callerViaField &&
            callerHolderName &&
            ownerType === callerHolderName &&
            isMethodCalled(code, callerHolderName, methodName)
          ) {
            reached.push({
              fn: callee,
              allowDot: true,
              viaField: callerViaField,
              holderName: callerHolderName,
              bindings: null,
            });
          }
          continue;
        }

        const calls = extractBareCalls(code, callee.name);
        if (calls.length === 0) continue;

        const takesStructParam = callee.parsedParams.some((p) => sRe.test(p.type));
        const takesHolderParam =
          Boolean(holderRe) && callee.parsedParams.some((p) => holderRe.test(p.type));

        const propBindings = new Map();
        let hasPropagatedVar = false;
        for (const argList of calls) {
          for (let idx = 0; idx < argList.length; idx++) {
            const mapped = matchArgToCalleeParam(argList[idx], idx, callee.parsedParams);
            if (!mapped || !mapped.paramName) continue;
            const expr = mapped.expr;
            for (const fname of allFieldNames) {
              const callerSet = callerBindings ? callerBindings.get(fname) : null;
              const matchesLocalVar = Boolean(callerSet && callerSet.has(expr));
              const matchesDotField =
                callerAllowDot &&
                (new RegExp(`\\.${fname}$`).test(expr) ||
                  (callerViaField &&
                    new RegExp(`\\.${callerViaField}\\.${fname}$`).test(expr)));
              if (matchesLocalVar || matchesDotField) {
                if (!propBindings.has(fname)) propBindings.set(fname, new Set());
                propBindings.get(fname).add(mapped.paramName);
                hasPropagatedVar = true;
              }
            }
          }
        }

        if (takesStructParam) {
          reached.push({
            fn: callee,
            allowDot: true,
            viaField: null,
            holderName: null,
            bindings: hasPropagatedVar ? propBindings : null,
          });
        } else if (takesHolderParam && callerViaField) {
          reached.push({
            fn: callee,
            allowDot: true,
            viaField: callerViaField,
            holderName: callerHolderName,
            bindings: hasPropagatedVar ? propBindings : null,
          });
        } else if (hasPropagatedVar) {
          reached.push({
            fn: callee,
            allowDot: false,
            viaField: null,
            holderName: null,
            bindings: propBindings,
          });
        }
      }
      return reached;
    }

    function mergeBindingMaps(targetMap, addMap) {
      let changed = false;
      if (!addMap) return false;
      for (const [fname, set] of addMap.entries()) {
        if (!targetMap.has(fname)) {
          targetMap.set(fname, new Set(set));
          changed = true;
        } else {
          const dst = targetMap.get(fname);
          for (const v of set) {
            if (!dst.has(v)) {
              dst.add(v);
              changed = true;
            }
          }
        }
      }
      return changed;
    }

    // Collect all reachable cleanup contexts (fn + bindings) from seed functions of a scope-owned struct
    function reachableScopeContexts(sName, seedFuncs, allFieldNames) {
      const states = new Map(); // fn -> { fn, allowDot, bindings }
      const queue = [];

      for (const fn of seedFuncs) {
        const initBindings = extractStructFieldBindings(fn.body, allFieldNames);
        const st = { fn, allowDot: true, bindings: initBindings };
        states.set(fn, st);
        queue.push(st);
      }

      while (queue.length > 0) {
        const cur = queue.shift();
        const callees = collectReachableCalleesFromCode(
          cur.fn.body,
          sName,
          allFieldNames,
          cur.bindings,
          cur.allowDot,
          null,
          null
        );
        for (const c of callees) {
          const existing = states.get(c.fn);
          if (!existing) {
            const bmap = new Map();
            if (c.bindings) mergeBindingMaps(bmap, c.bindings);
            const nextState = { fn: c.fn, allowDot: c.allowDot, bindings: bmap };
            states.set(c.fn, nextState);
            queue.push(nextState);
          } else {
            let changed = false;
            if (c.allowDot && !existing.allowDot) {
              existing.allowDot = true;
              changed = true;
            }
            if (c.bindings && mergeBindingMaps(existing.bindings, c.bindings)) {
              changed = true;
            }
            if (changed) queue.push(existing);
          }
        }
      }

      return [...states.values()];
    }

    // Collect all code blocks executed inside a single `.on_cleanup(...)` callback body
    // (including cross-file same-package helpers transitively invoked from inside the callback).
    function expandOnCleanupExecutionUnits(cbBody, ctx, sName, allFieldNames) {
      const units = [
        {
          code: cbBody,
          allowDot: ctx.allowDot,
          bindings: ctx.bindings,
        },
      ];
      const visited = new Map(); // fn -> { fn, allowDot, bindings }
      const queue = [];

      const initialCallees = collectReachableCalleesFromCode(
        cbBody,
        sName,
        allFieldNames,
        ctx.bindings,
        ctx.allowDot,
        null,
        null
      );
      for (const c of initialCallees) {
        const bmap = new Map();
        if (c.bindings) mergeBindingMaps(bmap, c.bindings);
        const st = { fn: c.fn, allowDot: c.allowDot, bindings: bmap };
        visited.set(c.fn, st);
        queue.push(st);
      }

      while (queue.length > 0) {
        const cur = queue.shift();
        units.push({
          code: cur.fn.body,
          allowDot: cur.allowDot,
          bindings: cur.bindings,
        });
        const callees = collectReachableCalleesFromCode(
          cur.fn.body,
          sName,
          allFieldNames,
          cur.bindings,
          cur.allowDot,
          null,
          null
        );
        for (const c of callees) {
          const existing = visited.get(c.fn);
          if (!existing) {
            const bmap = new Map();
            if (c.bindings) mergeBindingMaps(bmap, c.bindings);
            const st = { fn: c.fn, allowDot: c.allowDot, bindings: bmap };
            visited.set(c.fn, st);
            queue.push(st);
          } else {
            let changed = false;
            if (c.allowDot && !existing.allowDot) {
              existing.allowDot = true;
              changed = true;
            }
            if (c.bindings && mergeBindingMaps(existing.bindings, c.bindings)) {
              changed = true;
            }
            if (changed) queue.push(existing);
          }
        }
      }

      return units;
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
          result.push({ fn, viaField: null, holderName: null });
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
              result.push({ fn, viaField: h.fieldName, holderName: h.holderName });
            }
          }
        }
      }
      return result;
    }

    // Expand reachable teardown execution units across files in the same package from seed teardowns
    function expandTeardownUnits(sName, seedTeardowns, allFieldNames) {
      const visited = new Map(); // key `${fn.file}:${fn.line}:${viaField||""}` -> state
      const queue = [];

      const stateKey = (fn, viaField) => `${fn.file}:${fn.line}:${viaField || ""}`;

      for (const td of seedTeardowns) {
        const k = stateKey(td.fn, td.viaField);
        if (!visited.has(k)) {
          const st = {
            fn: td.fn,
            allowDot: true,
            viaField: td.viaField,
            holderName: td.holderName,
            bindings: new Map(),
          };
          visited.set(k, st);
          queue.push(st);
        }
      }

      while (queue.length > 0) {
        const cur = queue.shift();
        const callees = collectReachableCalleesFromCode(
          cur.fn.body,
          sName,
          allFieldNames,
          cur.bindings,
          cur.allowDot,
          cur.viaField,
          cur.holderName
        );
        for (const c of callees) {
          const k = stateKey(c.fn, c.viaField);
          const existing = visited.get(k);
          if (!existing) {
            const bmap = new Map();
            if (c.bindings) mergeBindingMaps(bmap, c.bindings);
            const st = {
              fn: c.fn,
              allowDot: c.allowDot,
              viaField: c.viaField,
              holderName: c.holderName,
              bindings: bmap,
            };
            visited.set(k, st);
            queue.push(st);
          } else {
            let changed = false;
            if (c.allowDot && !existing.allowDot) {
              existing.allowDot = true;
              changed = true;
            }
            if (c.bindings && mergeBindingMaps(existing.bindings, c.bindings)) {
              changed = true;
            }
            if (changed) queue.push(existing);
          }
        }
      }

      return [...visited.values()];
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

    // Helper: check if priv struct S is ephemeral local-only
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
        // inside an `.on_cleanup(...)` callback reachable from `sName`'s constructors/methods
        // (including cross-file same-package `register_*_cleanup` & cleanup helpers).
        const scopeContexts = reachableScopeContexts(sName, sFuncs, allFieldNames);
        const onCleanupUnits = [];
        for (const ctx of scopeContexts) {
          const cleanupBodies = extractOnCleanupBodies(ctx.fn.body);
          for (const cbBody of cleanupBodies) {
            onCleanupUnits.push(
              ...expandOnCleanupExecutionUnits(cbBody, ctx, sName, allFieldNames)
            );
          }
        }

        const uncleared = [];
        for (const [fname, field] of fieldsToVerify.entries()) {
          let clearedInOnCleanup = false;
          if (isMutableOrContainerField(field)) {
            for (const unit of onCleanupUnits) {
              const boundVars = unit.bindings ? unit.bindings.get(fname) : null;
              if (
                isFieldClearedInCode(
                  unit.code,
                  field,
                  boundVars,
                  closureEnums,
                  null,
                  unit.allowDot
                )
              ) {
                clearedInOnCleanup = true;
                break;
              }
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
        // or `clear_roots` ONLY for a `@delta.Runtime` root owner) clearing EVERY field
        // directly or via reachable same-package teardown helpers; otherwise UNKNOWN -> FAIL.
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

        const teardownUnits = expandTeardownUnits(sName, teardowns, allFieldNames);
        const uncleared = [];
        for (const [fname, field] of fieldsToVerify.entries()) {
          let cleared = false;
          if (isMutableOrContainerField(field)) {
            for (const unit of teardownUnits) {
              const ownerFields = unit.viaField ? [unit.viaField] : [];
              const boundVars =
                unit.bindings && unit.bindings.has(fname) ? unit.bindings.get(fname) : null;
              if (
                isFieldClearedInCode(
                  unit.fn.body,
                  field,
                  boundVars,
                  closureEnums,
                  ownerFields,
                  unit.allowDot
                )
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

    // Fixture 4 (Negative / N-03): uncalled dead helpers in another file must NOT mask violations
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

    // Fixture 5 (Negative): calling a helper on an UNRELATED struct with the same field name must NOT satisfy BadWidget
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

    // Fixture 6 (Positive): cross-file reachable register_*_cleanup + nested clear helper + Ref arg + dispose helper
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
          "pub fn CrossGoodMgr::dispose(self : CrossGoodMgr) -> Unit {",
          "  clear_good_mgr_slots(self)",
          "}",
        ].join("\n"),
        "src/pos1/cleanup_helper.mbt": [
          "fn clear_widget_fields(w : CrossGoodWidget) -> Unit {",
          "  w.on_click = None",
          "  w.listeners.clear()",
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
