#!/usr/bin/env node
/**
 * Single-authority thin root `foreign_library` C-ABI wrapper generator for
 * external MoonBit desktop apps consuming `fluxionlab/prism`.
 *
 * MoonBit's C backend emits `#export_name(...)` symbols only for the root
 * `foreign_library` build target (dependency packages' `#export_name` symbols
 * are DCE'd). This generator dynamically parses every `#export_name` function
 * from `src/spine_native/spine_native.mbt` (zero hardcoded symbol whitelist)
 * and synthesizes a temporary thin `foreign_library` root package + `moon.work`
 * that idempotently registers the external application's `--init-fn` or
 * `--root-fn` and forwards all `prism_*` C-ABI entry points.
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const KNOWN_ABI_TYPES = new Set([
  "Unit",
  "Bool",
  "Byte",
  "Char",
  "Int",
  "Int16",
  "Int32",
  "Int64",
  "UInt",
  "UInt16",
  "UInt32",
  "UInt64",
  "Float",
  "Double",
  "Bytes",
  "String",
]);

const KNOWN_PARAM_ATTRS = new Set(["borrow", "owned"]);

/**
 * Strip `//` line comments and string literal bodies when counting raw
 * `#export_name(` occurrences so doc comments or string literals never skew
 * detection and no real `#export_name` declaration can be silently skipped.
 */
function countRawExportNameAttrs(src) {
  let count = 0;
  let i = 0;
  const n = src.length;
  while (i < n) {
    const ch = src[i];
    const next = i + 1 < n ? src[i + 1] : "";
    if (ch === "/" && next === "/") {
      i += 2;
      while (i < n && src[i] !== "\n") i++;
      continue;
    }
    if (ch === '"') {
      i++;
      while (i < n) {
        if (src[i] === "\\") {
          i += 2;
          continue;
        }
        if (src[i] === '"') {
          i++;
          break;
        }
        i++;
      }
      continue;
    }
    if (ch === "#" && src.startsWith("#export_name(", i)) {
      count++;
      i += "#export_name(".length;
      continue;
    }
    i++;
  }
  return count;
}

/**
 * Dynamically parse all `#export_name("...")` function declarations from
 * `src/spine_native/spine_native.mbt`.
 *
 * Unknown attributes, non-`pub` exports, unknown parameter/return types,
 * invalid `#borrow`/`#owned` targets, duplicates, or unparsed `#export_name`
 * occurrences throw an Error (unknown = fail).
 */
export function parseSpineNativeExports(mbtSrc, sourceLabel = "spine_native.mbt") {
  const normalized = mbtSrc.replace(/\r\n/g, "\n");
  const lines = normalized.split("\n");
  const exportsList = [];
  const seenExportNames = new Set();
  const seenFnNames = new Set();

  let i = 0;
  while (i < lines.length) {
    const rawLine = lines[i];
    const trimmed = rawLine.trim();

    if (!trimmed.startsWith("#export_name")) {
      i++;
      continue;
    }

    const startLine = i + 1;
    const expMatch = trimmed.match(/^#export_name\("([^"]+)"\)$/);
    if (!expMatch) {
      throw new Error(
        `${sourceLabel}:${startLine}: malformed #export_name attribute: ${trimmed}`
      );
    }
    const exportName = expMatch[1];
    if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(exportName)) {
      throw new Error(
        `${sourceLabel}:${startLine}: invalid C export symbol name: ${exportName}`
      );
    }
    if (seenExportNames.has(exportName)) {
      throw new Error(
        `${sourceLabel}:${startLine}: duplicate #export_name("${exportName}")`
      );
    }
    seenExportNames.add(exportName);

    const attrs = [];
    i++;

    // Collect optional attributes (#borrow(...), #owned(...)) and skip comments/blank lines.
    while (i < lines.length) {
      const t = lines[i].trim();
      if (t === "" || t.startsWith("//")) {
        i++;
        continue;
      }
      if (t.startsWith("#")) {
        const attrMatch = t.match(/^#([A-Za-z_][A-Za-z0-9_]*)\(([^)]*)\)$/);
        if (!attrMatch) {
          throw new Error(
            `${sourceLabel}:${i + 1}: unrecognized attribute syntax on export ${exportName}: ${t}`
          );
        }
        const attrName = attrMatch[1];
        if (!KNOWN_PARAM_ATTRS.has(attrName)) {
          throw new Error(
            `${sourceLabel}:${i + 1}: unsupported attribute #${attrName} on export ${exportName}`
          );
        }
        const attrParams = attrMatch[2]
          .split(",")
          .map((s) => s.trim())
          .filter((s) => s.length > 0);
        if (attrParams.length === 0) {
          throw new Error(
            `${sourceLabel}:${i + 1}: empty #${attrName}() on export ${exportName}`
          );
        }
        for (const p of attrParams) {
          if (!/^[a-z_][A-Za-z0-9_]*$/.test(p)) {
            throw new Error(
              `${sourceLabel}:${i + 1}: invalid parameter name '${p}' in #${attrName} on export ${exportName}`
            );
          }
        }
        attrs.push({ name: attrName, params: attrParams });
        i++;
        continue;
      }
      break;
    }

    if (i >= lines.length) {
      throw new Error(
        `${sourceLabel}:${startLine}: #export_name("${exportName}") reached EOF before function signature`
      );
    }

    // Collect function signature lines up to the opening `{` (stripping line comments).
    let sigBuf = "";
    let foundOpenBrace = false;
    while (i < lines.length) {
      let lineNoComment = lines[i];
      const commentIdx = lineNoComment.indexOf("//");
      if (commentIdx >= 0) {
        lineNoComment = lineNoComment.slice(0, commentIdx);
      }
      const braceIdx = lineNoComment.indexOf("{");
      if (braceIdx >= 0) {
        sigBuf += " " + lineNoComment.slice(0, braceIdx);
        foundOpenBrace = true;
        i++;
        break;
      }
      sigBuf += " " + lineNoComment;
      i++;
    }

    if (!foundOpenBrace) {
      throw new Error(
        `${sourceLabel}:${startLine}: missing '{' for export ${exportName}`
      );
    }

    const sig = sigBuf.replace(/\s+/g, " ").trim();
    const fnMatch = sig.match(
      /^pub\s+fn\s+([A-Za-z_][A-Za-z0-9_]*)\s*\((.*)\)\s*->\s*([A-Za-z0-9_]+)$/
    );
    if (!fnMatch) {
      throw new Error(
        `${sourceLabel}:${startLine}: export ${exportName} must declare a 'pub fn name(params) -> ReturnType', got: ${sig}`
      );
    }
    const fnName = fnMatch[1];
    const paramsRaw = fnMatch[2].trim();
    const returnType = fnMatch[3].trim();

    if (seenFnNames.has(fnName)) {
      throw new Error(
        `${sourceLabel}:${startLine}: duplicate exported MoonBit function name '${fnName}'`
      );
    }
    seenFnNames.add(fnName);

    if (!KNOWN_ABI_TYPES.has(returnType)) {
      throw new Error(
        `${sourceLabel}:${startLine}: unsupported return type '${returnType}' on export ${exportName}`
      );
    }

    const params = [];
    const paramNames = new Set();
    if (paramsRaw.length > 0) {
      const parts = paramsRaw
        .split(",")
        .map((s) => s.trim())
        .filter((s) => s.length > 0);
      for (const part of parts) {
        const pm = part.match(/^([a-z_][A-Za-z0-9_]*)\s*:\s*([A-Za-z0-9_]+)$/);
        if (!pm) {
          throw new Error(
            `${sourceLabel}:${startLine}: unsupported parameter syntax '${part}' on export ${exportName}`
          );
        }
        const pName = pm[1];
        const pType = pm[2];
        if (!KNOWN_ABI_TYPES.has(pType)) {
          throw new Error(
            `${sourceLabel}:${startLine}: unsupported parameter type '${pType}' for '${pName}' on export ${exportName}`
          );
        }
        if (paramNames.has(pName)) {
          throw new Error(
            `${sourceLabel}:${startLine}: duplicate parameter '${pName}' on export ${exportName}`
          );
        }
        paramNames.add(pName);
        params.push({ name: pName, type: pType });
      }
    }

    for (const attr of attrs) {
      for (const p of attr.params) {
        if (!paramNames.has(p)) {
          throw new Error(
            `${sourceLabel}:${startLine}: #${attr.name}(${p}) references unknown parameter on export ${exportName}`
          );
        }
      }
    }

    exportsList.push({
      exportName,
      fnName,
      params,
      returnType,
      attrs,
      line: startLine,
    });
  }

  const rawCount = countRawExportNameAttrs(normalized);
  if (rawCount !== exportsList.length) {
    throw new Error(
      `${sourceLabel}: parsed ${exportsList.length} #export_name declarations, but found ${rawCount} raw #export_name( occurrences`
    );
  }
  if (exportsList.length === 0) {
    throw new Error(`${sourceLabel}: no #export_name declarations found`);
  }

  return exportsList;
}

function readMoonModManifest(modDir) {
  const mbtModPath = path.join(modDir, "moon.mod");
  const jsonModPath = path.join(modDir, "moon.mod.json");

  if (fs.existsSync(mbtModPath)) {
    const content = fs.readFileSync(mbtModPath, "utf8");
    const nameMatch = content.match(/^\s*name\s*=\s*"([^"]+)"/m);
    if (!nameMatch) {
      throw new Error(`missing 'name = "..."' in ${mbtModPath}`);
    }
    const verMatch = content.match(/^\s*version\s*=\s*"([^"]+)"/m);
    const srcMatch = content.match(/^\s*source\s*=\s*"([^"]+)"/m);
    return {
      format: "moon.mod",
      path: mbtModPath,
      name: nameMatch[1],
      version: verMatch ? verMatch[1] : null,
      source: srcMatch ? srcMatch[1] : null,
    };
  }

  if (fs.existsSync(jsonModPath)) {
    const obj = JSON.parse(fs.readFileSync(jsonModPath, "utf8"));
    if (typeof obj.name !== "string" || obj.name.trim() === "") {
      throw new Error(`missing 'name' string in ${jsonModPath}`);
    }
    return {
      format: "moon.mod.json",
      path: jsonModPath,
      name: obj.name.trim(),
      version: typeof obj.version === "string" && obj.version.trim() ? obj.version.trim() : null,
      source: typeof obj.source === "string" && obj.source.trim() ? obj.source.trim() : null,
    };
  }

  throw new Error(`neither moon.mod nor moon.mod.json found in ${modDir}`);
}

function toMoonWorkPath(fsPath) {
  const normalized = fsPath.replace(/\\/g, "/");
  if (/[\r\n\0"]/.test(normalized)) {
    throw new Error(`path contains forbidden characters for moon.work: ${normalized}`);
  }
  return normalized;
}

function resolveRealDir(candidatePath, label) {
  if (!candidatePath || !fs.existsSync(candidatePath)) {
    throw new Error(`${label} directory does not exist: ${candidatePath || "(empty)"}`);
  }
  const real = fs.realpathSync(candidatePath);
  if (!fs.statSync(real).isDirectory()) {
    throw new Error(`${label} is not a directory: ${real}`);
  }
  return real;
}

function resolveUpstreamDep(explicitPath, prismRoot, depName, envVarName) {
  const candidates = [];
  if (explicitPath) {
    candidates.push(explicitPath);
  } else {
    candidates.push(path.join(prismRoot, ".deps", depName));
    if (process.env[envVarName]) {
      candidates.push(process.env[envVarName]);
    }
  }
  for (const cand of candidates) {
    if (cand && fs.existsSync(cand)) {
      const real = resolveRealDir(cand, `upstream ${depName}`);
      const manifest = readMoonModManifest(real);
      const expectedName = `fluxionlab/${depName}`;
      if (manifest.name !== expectedName) {
        throw new Error(
          `upstream ${depName} at ${real} has module name '${manifest.name}', expected '${expectedName}'`
        );
      }
      return real;
    }
  }
  throw new Error(
    `unable to locate upstream '${depName}' (checked ${candidates.join(", ")}); run scripts/ensure-deps.sh or pass --${depName}-dir`
  );
}

function generateWrapperMbt(exportsList, mode, fnName) {
  const lines = [];
  lines.push("// Auto-generated by scripts/gen-external-wrapper.mjs. DO NOT EDIT.");
  lines.push("// Thin root foreign_library C-ABI forwarder for external MoonBit desktop apps.");
  lines.push("");
  lines.push("///|");
  lines.push("let external_app_registered : Ref[Bool] = Ref(false)");
  lines.push("");
  lines.push("///|");
  lines.push("fn ensure_external_app_registered() -> Unit {");
  lines.push("  if !external_app_registered.val {");
  lines.push("    external_app_registered.val = true");
  if (mode === "init-fn") {
    lines.push(`    @ext_entry.${fnName}()`);
  } else if (mode === "root-fn") {
    lines.push(`    @spine_native.register_app_root(@ext_entry.${fnName})`);
  } else {
    throw new Error(`internal error: unexpected mode ${mode}`);
  }
  lines.push("  }");
  lines.push("}");

  for (const exp of exportsList) {
    lines.push("");
    lines.push("///|");
    lines.push(`#export_name("${exp.exportName}")`);
    for (const attr of exp.attrs) {
      lines.push(`#${attr.name}(${attr.params.join(", ")})`);
    }
    const paramDecls = exp.params.map((p) => `${p.name} : ${p.type}`).join(", ");
    const callArgs = exp.params.map((p) => p.name).join(", ");
    lines.push(`pub fn wrap_${exp.fnName}(${paramDecls}) -> ${exp.returnType} {`);
    lines.push("  ensure_external_app_registered()");
    lines.push(`  @spine_native.${exp.fnName}(${callArgs})`);
    lines.push("}");
  }

  lines.push("");
  return lines.join("\n");
}

function printUsage() {
  const msg = `Usage: node scripts/gen-external-wrapper.mjs [options]

Generates a temporary MoonBit workspace + thin root foreign_library C-ABI
wrapper package that forwards every #export_name from
src/spine_native/spine_native.mbt and idempotently registers an external
MoonBit app entry point.

Required options:
  --app-dir <dir>         Path to external moon.mod project directory
  --entry-pkg <pkg>       External entry package import path (e.g. acme/demo/entry)
  --out-dir <dir>         Output directory for generated workspace (moon.work + wrapper/)
  --init-fn <fn>          External entry function '() -> Unit' (mutually exclusive with --root-fn)
  --root-fn <fn>          External root function '(@app.ViewCtx) -> Unit' (mutually exclusive with --init-fn)

Optional options:
  --prism-root <dir>      Path to fluxionlab/prism repository (default: repo containing this script)
  --delta-dir <dir>       Path to fluxionlab/delta checkout (default: <prism-root>/.deps/delta)
  --layout-dir <dir>      Path to fluxionlab/layout checkout (default: <prism-root>/.deps/layout)
  --locus-dir <dir>       Path to fluxionlab/locus checkout (default: <prism-root>/.deps/locus)
  --headless-dir <dir>    Path to fluxionlab/headless checkout (default: <prism-root>/.deps/headless)
  --extra-member <dir>    Additional local moon.work member directory (repeatable)
  --wrapper-mod <name>    Generated wrapper module name (default: prism_external_wrapper/entry)
  --json                  Emit machine-readable JSON summary to stdout
  -h, --help              Show this help message
`;
  process.stdout.write(msg);
}

function parseCli(argv) {
  const opts = {
    prismRoot: null,
    appDir: null,
    entryPkg: null,
    initFn: null,
    rootFn: null,
    outDir: null,
    deltaDir: null,
    layoutDir: null,
    locusDir: null,
    headlessDir: null,
    extraMembers: [],
    wrapperMod: "prism_external_wrapper/entry",
    json: false,
    help: false,
  };

  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "-h" || arg === "--help") {
      opts.help = true;
      return opts;
    }
    if (arg === "--json") {
      opts.json = true;
      continue;
    }
    const nextVal = () => {
      if (i + 1 >= argv.length) {
        throw new Error(`missing value for option ${arg}`);
      }
      i++;
      return argv[i];
    };
    switch (arg) {
      case "--prism-root":
        opts.prismRoot = nextVal();
        break;
      case "--app-dir":
        opts.appDir = nextVal();
        break;
      case "--entry-pkg":
        opts.entryPkg = nextVal();
        break;
      case "--init-fn":
        opts.initFn = nextVal();
        break;
      case "--root-fn":
        opts.rootFn = nextVal();
        break;
      case "--out-dir":
        opts.outDir = nextVal();
        break;
      case "--delta-dir":
        opts.deltaDir = nextVal();
        break;
      case "--layout-dir":
        opts.layoutDir = nextVal();
        break;
      case "--locus-dir":
        opts.locusDir = nextVal();
        break;
      case "--headless-dir":
        opts.headlessDir = nextVal();
        break;
      case "--extra-member":
        opts.extraMembers.push(nextVal());
        break;
      case "--wrapper-mod":
        opts.wrapperMod = nextVal();
        break;
      default:
        throw new Error(`unknown option: ${arg}`);
    }
  }
  return opts;
}

export function generateExternalWrapper(opts) {
  const scriptDir = path.dirname(fileURLToPath(import.meta.url));
  const prismRoot = resolveRealDir(
    opts.prismRoot || path.resolve(scriptDir, ".."),
    "prism-root"
  );

  if (!opts.appDir) {
    throw new Error("missing required option: --app-dir");
  }
  if (!opts.entryPkg) {
    throw new Error("missing required option: --entry-pkg");
  }
  if (!opts.outDir) {
    throw new Error("missing required option: --out-dir");
  }
  if ((opts.initFn && opts.rootFn) || (!opts.initFn && !opts.rootFn)) {
    throw new Error("specify exactly one of --init-fn or --root-fn");
  }

  const mode = opts.initFn ? "init-fn" : "root-fn";
  const fnName = opts.initFn || opts.rootFn;
  if (!/^[a-z_][A-Za-z0-9_]*$/.test(fnName)) {
    throw new Error(`invalid MoonBit function identifier for --${mode}: '${fnName}'`);
  }

  const entryPkg = opts.entryPkg.trim();
  if (!/^[A-Za-z0-9_.-]+(?:\/[A-Za-z0-9_.-]+)+$/.test(entryPkg) || entryPkg.includes("..")) {
    throw new Error(`invalid MoonBit package path for --entry-pkg: '${entryPkg}'`);
  }

  const wrapperMod = (opts.wrapperMod || "prism_external_wrapper/entry").trim();
  if (!/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(wrapperMod)) {
    throw new Error(`invalid --wrapper-mod name: '${wrapperMod}'`);
  }

  const prismManifest = readMoonModManifest(prismRoot);
  if (prismManifest.name !== "fluxionlab/prism") {
    throw new Error(
      `--prism-root (${prismRoot}) has module name '${prismManifest.name}', expected 'fluxionlab/prism'`
    );
  }
  const spineMbtPath = path.join(prismRoot, "src", "spine_native", "spine_native.mbt");
  if (!fs.existsSync(spineMbtPath)) {
    throw new Error(`missing spine_native source at ${spineMbtPath}`);
  }

  const appDir = resolveRealDir(opts.appDir, "app-dir");
  const appManifest = readMoonModManifest(appDir);
  if (!/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(appManifest.name)) {
    throw new Error(`invalid module name in ${appManifest.path}: '${appManifest.name}'`);
  }
  if (appManifest.name === wrapperMod) {
    throw new Error(
      `external module name '${appManifest.name}' collides with --wrapper-mod '${wrapperMod}'`
    );
  }
  if (entryPkg !== appManifest.name && !entryPkg.startsWith(`${appManifest.name}/`)) {
    throw new Error(
      `--entry-pkg '${entryPkg}' does not belong to external module '${appManifest.name}'`
    );
  }

  // Verify the target entry package directory exists inside --app-dir.
  const baseSrcDir = appManifest.source ? path.join(appDir, appManifest.source) : appDir;
  const relEntrySubdir =
    entryPkg === appManifest.name ? "" : entryPkg.slice(appManifest.name.length + 1);
  const entryPkgDir = relEntrySubdir
    ? path.join(baseSrcDir, ...relEntrySubdir.split("/"))
    : baseSrcDir;
  if (!fs.existsSync(entryPkgDir) || !fs.statSync(entryPkgDir).isDirectory()) {
    throw new Error(
      `entry package directory for '${entryPkg}' not found at ${entryPkgDir}`
    );
  }
  if (
    !fs.existsSync(path.join(entryPkgDir, "moon.pkg")) &&
    !fs.existsSync(path.join(entryPkgDir, "moon.pkg.json"))
  ) {
    throw new Error(
      `entry package directory ${entryPkgDir} is missing moon.pkg / moon.pkg.json`
    );
  }

  const deltaDir = resolveUpstreamDep(opts.deltaDir, prismRoot, "delta", "DELTA_DIR");
  const layoutDir = resolveUpstreamDep(opts.layoutDir, prismRoot, "layout", "LAYOUT_DIR");
  const locusDir = resolveUpstreamDep(opts.locusDir, prismRoot, "locus", "LOCUS_DIR");
  const headlessDir = resolveUpstreamDep(opts.headlessDir, prismRoot, "headless", "HEADLESS_DIR");
  const extraMemberDirs = (opts.extraMembers || []).map((m, idx) =>
    resolveRealDir(m, `extra-member[${idx}]`)
  );

  // Dynamically parse every #export_name function from src/spine_native/spine_native.mbt.
  const spineSrc = fs.readFileSync(spineMbtPath, "utf8");
  const exportsList = parseSpineNativeExports(spineSrc, spineMbtPath);

  const outDir = path.resolve(opts.outDir);
  const wrapperDir = path.join(outDir, "wrapper");
  fs.mkdirSync(wrapperDir, { recursive: true });

  // Deduplicate workspace members in deterministic order.
  const members = ["wrapper"];
  const seenMembers = new Set();
  for (const dirPath of [appDir, prismRoot, deltaDir, layoutDir, locusDir, headlessDir, ...extraMemberDirs]) {
    const workPath = toMoonWorkPath(dirPath);
    if (!seenMembers.has(workPath)) {
      seenMembers.add(workPath);
      members.push(workPath);
    }
  }

  const moonWorkContent =
    "members = [\n" +
    members.map((m) => `  "${m}",`).join("\n") +
    "\n]\n";

  const prismImportSpec = prismManifest.version
    ? `${prismManifest.name}@${prismManifest.version}`
    : prismManifest.name;
  const modImports = [prismImportSpec];
  if (appManifest.name !== prismManifest.name) {
    const appImportSpec = appManifest.version
      ? `${appManifest.name}@${appManifest.version}`
      : appManifest.name;
    modImports.push(appImportSpec);
  }

  const wrapperMoonModContent = [
    `name = "${wrapperMod}"`,
    'version = "0.1.0"',
    'preferred_target = "native"',
    "",
    "import {",
    ...modImports.map((imp) => `  "${imp}",`),
    "}",
    "",
  ].join("\n");

  const pkgImports = [`  "fluxionlab/prism/spine_native" @spine_native,`];
  if (entryPkg === "fluxionlab/prism/spine_native") {
    throw new Error("--entry-pkg must point to an external application package, not fluxionlab/prism/spine_native");
  }
  pkgImports.push(`  "${entryPkg}" @ext_entry,`);

  const wrapperMoonPkgContent = [
    "import {",
    ...pkgImports,
    "}",
    "",
    "options(",
    '  "supported_targets": "native",',
    ")",
    "",
    "pkgtype(",
    '  kind: "foreign_library",',
    ")",
    "",
  ].join("\n");

  const wrapperMbtContent = generateWrapperMbt(exportsList, mode, fnName);

  fs.writeFileSync(path.join(outDir, "moon.work"), moonWorkContent, "utf8");
  fs.writeFileSync(path.join(wrapperDir, "moon.mod"), wrapperMoonModContent, "utf8");
  fs.writeFileSync(path.join(wrapperDir, "moon.pkg"), wrapperMoonPkgContent, "utf8");
  fs.writeFileSync(path.join(wrapperDir, "wrapper.mbt"), wrapperMbtContent, "utf8");

  return {
    outDir,
    wrapperDir,
    wrapperMod,
    entryPkg,
    mode,
    fnName,
    exportCount: exportsList.length,
    exportNames: exportsList.map((e) => e.exportName),
    members,
  };
}

/**
 * Canonical symlink-safe check for whether an ESM module is being executed
 * directly as a CLI entrypoint (rather than imported by another module).
 *
 * Node's `import.meta.url` resolves symlinks to the physical module path while
 * `process.argv[1]` preserves symlinked paths (e.g. macOS `/tmp/...` or
 * `/var/folders/...` from `mktemp -d`, or a direct symlink to the script).
 * Canonicalizing both sides with `fs.realpathSync.native` (plus case-folding
 * on case-insensitive platforms) prevents silent `main()` skips.
 */
export function isDirectCliExecution(importMetaUrl, argv1 = process.argv[1]) {
  if (!importMetaUrl || !argv1) {
    return false;
  }
  const canonicalize = (fsPath) => {
    const resolved = path.resolve(fsPath);
    let real = resolved;
    try {
      real = fs.realpathSync.native
        ? fs.realpathSync.native(resolved)
        : fs.realpathSync(resolved);
    } catch (_) {
      real = resolved;
    }
    return process.platform === "win32" || process.platform === "darwin"
      ? real.toLowerCase()
      : real;
  };
  const modulePath = fileURLToPath(importMetaUrl);
  return canonicalize(modulePath) === canonicalize(argv1);
}

function main() {
  try {
    const opts = parseCli(process.argv.slice(2));
    if (opts.help) {
      printUsage();
      process.exit(0);
    }
    const result = generateExternalWrapper(opts);
    if (opts.json) {
      process.stdout.write(JSON.stringify(result, null, 2) + "\n");
    } else {
      process.stdout.write(
        `WRAPPER_GEN_OK exports=${result.exportCount} entry_pkg=${result.entryPkg} mode=${result.mode} fn=${result.fnName} out_dir=${result.outDir}\n`
      );
    }
  } catch (err) {
    process.stderr.write(`error: ${err instanceof Error ? err.message : String(err)}\n`);
    process.exit(1);
  }
}

if (isDirectCliExecution(import.meta.url)) {
  main();
}
