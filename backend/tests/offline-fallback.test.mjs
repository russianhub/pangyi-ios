import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(fileURLToPath(new URL(".", import.meta.url)), "../..");

test("Offline fallback JSON bundles match backend/data and are registered in pbxproj AppResources", () => {
  const pairs = [
    ["russian-alphabet.json", "alphabet.json"],
    ["wordbooks.json", "wordbooks.json"],
    ["grammar.json", "grammar.json"],
    ["morphology-course.json", "morphology.json"],
    ["listening-course.json", "listening.json"],
    ["reading-articles.json", "reading-articles.json"],
    ["speaking-course.json", "speaking.json"],
    ["exams-course.json", "exams.json"],
    ["lexicon-extensions.json", "lexicon.json"],
    ["assist-course.json", "assist.json"],
    ["resources-samples.json", "resources.json"]
  ];
  const pbx = readFileSync(join(root, "Pangyi.xcodeproj/project.pbxproj"), "utf8");
  for (const [src, dst] of pairs) {
    const a = readFileSync(join(root, "backend/data", src), "utf8");
    const b = readFileSync(join(root, "App/OfflineData", dst), "utf8");
    assert.equal(a, b, `OfflineData/${dst} must match backend/data/${src}`);
    assert.ok(pbx.includes(`OfflineData/${dst}`), `pbxproj missing OfflineData/${dst}`);
  }
  const appSwift = readFileSync(join(root, "App/PangyiApp.swift"), "utf8");
  assert.ok(appSwift.includes("OfflineCourseFallbackProtocol"));
  assert.ok(!appSwift.includes('"/v1/translate"'), "OfflineCourseFallbackProtocol must not intercept /v1/translate");
  assert.ok(appSwift.includes("https://pangyi-ios-api.knm376870.workers.dev"));
});
