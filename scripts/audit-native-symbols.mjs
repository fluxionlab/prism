#!/usr/bin/env node
/**
 * Shared single-authority symbol table auditor for Prism native archives and
 * linked executables across macOS/Linux (`nm -g`) and Windows MSVC
 * (`dumpbin.exe -nologo -symbols`).
 *
 * Uses `collectAllExpectedExports` from `scripts/gen-external-wrapper.mjs` as the
 * single source of truth for expected `#export_name(...)` C symbols across
 * `src/spine_native/spine_native.mbt` and any repeatable `--extra-export-pkg`.
 */

import fs from "node:fs";
import {
  collectAllExpectedExports,
  isDirectCliExecution,
} from "./gen-external-wrapper.mjs";

function printUsage() {
  process.stdout.write(`Usage: node scripts/audit-native-symbols.mjs [options]

Options:
  --mode <nm|dumpbin>           Symbol listing format (required)
  --symbols-file <path>         Path to nm -g or dumpbin -symbols output (required)
  --spine-mbt <path>            Path to src/spine_native/spine_native.mbt (required unless --init-only)
  --extra-export-pkg <pkg:dir>  Additional MoonBit package whose #export_name symbols must be exported (repeatable)
  --init-only                   Only audit moonbit_init definition count (for linked binaries / obj sets)
  --expected-init <N>           Expected moonbit_init defined count (default: 1)
  -h, --help                    Show this help message
`);
}

function parseCli(argv) {
  const opts = {
    mode: null,
    symbolsFile: null,
    spineMbt: null,
    extraExportPkgs: [],
    initOnly: false,
    expectedInit: 1,
    help: false,
  };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "-h" || arg === "--help") {
      opts.help = true;
      return opts;
    }
    if (arg === "--init-only") {
      opts.initOnly = true;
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
      case "--mode":
        opts.mode = nextVal();
        break;
      case "--symbols-file":
        opts.symbolsFile = nextVal();
        break;
      case "--spine-mbt":
        opts.spineMbt = nextVal();
        break;
      case "--extra-export-pkg":
        opts.extraExportPkgs.push(nextVal());
        break;
      case "--expected-init": {
        const raw = nextVal();
        if (!/^[0-9]+$/.test(raw)) {
          throw new Error(`invalid --expected-init value: '${raw}'`);
        }
        opts.expectedInit = Number.parseInt(raw, 10);
        break;
      }
      default:
        throw new Error(`unknown option: ${arg}`);
    }
  }
  return opts;
}

export function auditNativeSymbols(opts) {
  if (opts.mode !== "nm" && opts.mode !== "dumpbin") {
    throw new Error(`--mode must be 'nm' or 'dumpbin', got '${opts.mode || ""}'`);
  }
  if (!opts.symbolsFile || !fs.existsSync(opts.symbolsFile)) {
    throw new Error(`--symbols-file does not exist: ${opts.symbolsFile || "(empty)"}`);
  }
  if (!opts.initOnly && (!opts.spineMbt || !fs.existsSync(opts.spineMbt))) {
    throw new Error(`--spine-mbt does not exist: ${opts.spineMbt || "(empty)"}`);
  }
  if (opts.initOnly && opts.extraExportPkgs && opts.extraExportPkgs.length > 0) {
    throw new Error("--extra-export-pkg cannot be combined with --init-only");
  }

  const symOut = fs.readFileSync(opts.symbolsFile, "utf8");
  const defined = new Set();
  let initCount = 0;

  const symRe =
    opts.mode === "dumpbin"
      ? /SECT[0-9a-fA-F]+\s+.*External\s+\|\s+_?([A-Za-z0-9_]+)(?:\s|$)/
      : /^[0-9a-fA-F]+\s+[Tt]\s+_?([A-Za-z0-9_]+)$/;

  for (const line of symOut.split(/\r?\n/)) {
    const m = line.match(symRe);
    if (!m) continue;
    const sym = m[1];
    defined.add(sym);
    if (sym === "moonbit_init") {
      initCount++;
    }
  }

  const expectedInit =
    opts.expectedInit === undefined ? 1 : opts.expectedInit;
  if (!Number.isInteger(expectedInit) || expectedInit < 0) {
    throw new Error(`expectedInit must be a non-negative integer, got '${expectedInit}'`);
  }

  if (initCount !== expectedInit) {
    throw new Error(
      `expected exactly ${expectedInit} defined moonbit_init symbol(s) (${opts.mode}), found ${initCount}`
    );
  }

  if (opts.initOnly) {
    return {
      mode: opts.mode,
      initCount,
      exportedCount: null,
      summary: `moonbit_init=${initCount}`,
    };
  }

  const { allExports } = collectAllExpectedExports(
    opts.spineMbt,
    opts.extraExportPkgs || []
  );
  const missing = allExports
    .map((e) => e.exportName)
    .filter((sym) => !defined.has(sym));

  if (missing.length > 0) {
    throw new Error(
      `missing ${missing.length}/${allExports.length} exported symbols in archive (${opts.mode}): ${missing.join(", ")}`
    );
  }

  return {
    mode: opts.mode,
    initCount,
    exportedCount: allExports.length,
    summary: `moonbit_init=${initCount} exported=${allExports.length}/${allExports.length}`,
  };
}

function main() {
  try {
    const opts = parseCli(process.argv.slice(2));
    if (opts.help) {
      printUsage();
      process.exit(0);
    }
    const result = auditNativeSymbols(opts);
    process.stdout.write(result.summary);
  } catch (err) {
    process.stderr.write(`error: ${err instanceof Error ? err.message : String(err)}\n`);
    process.exit(1);
  }
}

if (isDirectCliExecution(import.meta.url)) {
  main();
}
