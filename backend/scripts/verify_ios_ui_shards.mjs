import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = path.resolve(fileURLToPath(new URL("../..", import.meta.url)));

export function verifyIosUiShards(rootDir = ROOT) {
  const uiTestsPath = path.join(rootDir, "UITests/PangyiUITests.swift");
  const workflowPath = path.join(rootDir, ".github/workflows/ios.yml");

  const swiftSrc = fs.readFileSync(uiTestsPath, "utf8");
  const discovered = [...swiftSrc.matchAll(/\bfunc\s+(test[A-Za-z0-9_]+)\s*\(/g)].map((m) => m[1]);
  const discoveredSet = new Set(discovered);

  const wfSrc = fs.readFileSync(workflowPath, "utf8");
  const configured = [...wfSrc.matchAll(/-only-testing:PangyiUITests\/PangyiUITests\/(test[A-Za-z0-9_]+)/g)].map(
    (m) => m[1]
  );

  const seen = new Set();
  const duplicates = [];
  for (const name of configured) {
    if (seen.has(name)) duplicates.push(name);
    seen.add(name);
  }

  const missing = discovered.filter((name) => !seen.has(name));
  const unknown = configured.filter((name) => !discoveredSet.has(name));

  return {
    discoveredCount: discovered.length,
    configuredCount: configured.length,
    missing,
    unknown,
    duplicates,
    ok: discovered.length > 0 && missing.length === 0 && unknown.length === 0 && duplicates.length === 0,
  };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const result = verifyIosUiShards();
  console.log(
    `IOS_UI_SHARDS discovered=${result.discoveredCount} configured=${result.configuredCount} missing=${result.missing.length} duplicates=${result.duplicates.length} unknown=${result.unknown.length}`
  );
  if (!result.ok) {
    console.error("iOS UI shard mismatch:", JSON.stringify(result, null, 2));
    process.exit(1);
  }
}
