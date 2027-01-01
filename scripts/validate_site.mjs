#!/usr/bin/env node
/**
 * Zero-dependency build-time validator for Pangyi official site (docs/site/)
 * and static Android OTA release feed (docs/site/android-release.json).
 *
 * Enforces:
 * 1. android-release.json schema, positive versionCode, semver versionName,
 *    ISO-8601 publishedAt, pinned HTTPS GitHub URLs, 64-char hex sha256,
 *    and bilingual highlights.
 * 2. HTML SEO & hygiene (title, meta description, canonical, favicon, JSON-LD).
 * 3. Every local href/src resolves to a real file in docs/site/ and every
 *    fragment (#anchor) resolves to a real id="..." in its target HTML page.
 * 4. Strict HTTPS for external links (no http://) except XML namespaces.
 * 5. sitemap.xml well-formedness and file correspondence.
 * 6. Static fallback SHA-256 in index.html/support.html stays in sync with
 *    android-release.json.
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const DEFAULT_SITE_DIR = path.resolve(__dirname, "..", "docs", "site");
const SITE_ORIGIN = "https://russianhub.github.io/pangyi-ios/";
const ALLOWED_APK_PREFIX = "https://github.com/russianhub/pangyi-android/";

export function validateReleaseFeed(feed) {
  const errors = [];
  if (!feed || typeof feed !== "object" || Array.isArray(feed)) {
    return ["android-release.json must be a JSON object"];
  }
  if (!Number.isInteger(feed.versionCode) || feed.versionCode <= 0) {
    errors.push(`versionCode must be a positive integer (got ${JSON.stringify(feed.versionCode)})`);
  }
  if (typeof feed.versionName !== "string" || !/^\d+\.\d+\.\d+(?:[-+][0-9A-Za-z.-]+)?$/.test(feed.versionName)) {
    errors.push(`versionName must be valid semver (got ${JSON.stringify(feed.versionName)})`);
  }
  if (typeof feed.publishedAt !== "string" || Number.isNaN(Date.parse(feed.publishedAt))) {
    errors.push(`publishedAt must be a valid ISO-8601 timestamp (got ${JSON.stringify(feed.publishedAt)})`);
  }
  if (typeof feed.downloadUrl !== "string" || !feed.downloadUrl.startsWith(ALLOWED_APK_PREFIX)) {
    errors.push(`downloadUrl must start with ${ALLOWED_APK_PREFIX}`);
  }
  if (typeof feed.releasePageUrl !== "string" || !feed.releasePageUrl.startsWith(ALLOWED_APK_PREFIX)) {
    errors.push(`releasePageUrl must start with ${ALLOWED_APK_PREFIX}`);
  }
  if (typeof feed.sha256 !== "string" || !/^[0-9a-f]{64}$/.test(feed.sha256)) {
    errors.push("sha256 must be a 64-character lowercase hexadecimal digest");
  }
  for (const key of ["highlightsZh", "highlightsRu"]) {
    if (!Array.isArray(feed[key]) || feed[key].length === 0 || feed[key].some((v) => typeof v !== "string" || !v.trim())) {
      errors.push(`${key} must be a non-empty array of non-empty strings`);
    }
  }
  return errors;
}

function collectHtmlIds(html) {
  const ids = new Set();
  const re = /\bid="([^"]+)"/g;
  let m;
  while ((m = re.exec(html)) !== null) {
    ids.add(m[1]);
  }
  return ids;
}

function extractAttrValues(html, attr) {
  const results = [];
  const re = new RegExp(`\\b${attr}="([^"]+)"`, "g");
  let m;
  while ((m = re.exec(html)) !== null) {
    results.push(m[1]);
  }
  return results;
}

export function validateSiteDirectory(siteDir = DEFAULT_SITE_DIR) {
  const errors = [];
  const requiredFiles = [
    "index.html",
    "support.html",
    "privacy.html",
    "terms.html",
    "android-release.json",
    "site.webmanifest",
    "sitemap.xml",
    "robots.txt",
    "favicon.svg",
    "og-cover.jpg",
  ];

  for (const file of requiredFiles) {
    if (!fs.existsSync(path.join(siteDir, file))) {
      errors.push(`Missing required site file: ${file}`);
    }
  }
  if (errors.length > 0) return errors;

  // 1. Validate android-release.json
  let releaseFeed = null;
  try {
    releaseFeed = JSON.parse(fs.readFileSync(path.join(siteDir, "android-release.json"), "utf8"));
    errors.push(...validateReleaseFeed(releaseFeed));
  } catch (err) {
    errors.push(`Invalid JSON in android-release.json: ${err.message}`);
  }

  // 1b. Validate site.webmanifest
  try {
    const manifest = JSON.parse(fs.readFileSync(path.join(siteDir, "site.webmanifest"), "utf8"));
    if (typeof manifest.name !== "string" || !manifest.name.trim()) {
      errors.push("site.webmanifest: missing name");
    }
    if (!Array.isArray(manifest.icons) || manifest.icons.length === 0) {
      errors.push("site.webmanifest: missing icons array");
    } else {
      for (const icon of manifest.icons) {
        if (!icon.src || !fs.existsSync(path.join(siteDir, icon.src))) {
          errors.push(`site.webmanifest: missing icon file ${icon.src}`);
        }
      }
    }
  } catch (err) {
    errors.push(`Invalid JSON in site.webmanifest: ${err.message}`);
  }

  // 2. Load HTML pages & collect IDs
  const htmlFiles = ["index.html", "support.html", "privacy.html", "terms.html"];
  const htmlContents = new Map();
  const htmlIds = new Map();
  for (const file of htmlFiles) {
    const content = fs.readFileSync(path.join(siteDir, file), "utf8");
    htmlContents.set(file, content);
    htmlIds.set(file, collectHtmlIds(content));
  }

  // 3. Validate SEO, JSON-LD, links, anchors, HTTPS hygiene
  for (const [file, html] of htmlContents.entries()) {
    if (!/<title>[^<]+<\/title>/i.test(html)) {
      errors.push(`${file}: missing <title>`);
    }
    if (!/<meta\s+name="description"\s+content="[^"]+"/i.test(html)) {
      errors.push(`${file}: missing <meta name="description">`);
    }
    if (!/<link\s+rel="canonical"\s+href="https:\/\/russianhub\.github\.io\/pangyi-ios\/[^"]*"/i.test(html)) {
      errors.push(`${file}: missing canonical URL`);
    }
    if (!/<link\s+rel="icon"[^>]+href="favicon\.svg"/i.test(html)) {
      errors.push(`${file}: missing favicon.svg link`);
    }
    if (!/<link\s+rel="manifest"\s+href="site\.webmanifest"/i.test(html)) {
      errors.push(`${file}: missing site.webmanifest link`);
    }
    if (!/<meta\s+property="og:image:width"\s+content="1344"/i.test(html)) {
      errors.push(`${file}: missing og:image:width metadata`);
    }

    // Validate JSON-LD blocks
    const ldRe = /<script\s+type="application\/ld\+json">([\s\S]*?)<\/script>/gi;
    let ldMatch;
    while ((ldMatch = ldRe.exec(html)) !== null) {
      try {
        JSON.parse(ldMatch[1]);
      } catch (err) {
        errors.push(`${file}: invalid JSON-LD block (${err.message})`);
      }
    }

    // Validate href & src references
    for (const attr of ["href", "src"]) {
      for (const value of extractAttrValues(html, attr)) {
        if (value.startsWith("http://")) {
          errors.push(`${file}: insecure http:// URL in ${attr}="${value}"`);
          continue;
        }
        if (value.startsWith("https://") || value.startsWith("mailto:") || value.startsWith("data:")) {
          continue;
        }
        if (value.startsWith("#")) {
          const anchor = value.slice(1);
          if (!htmlIds.get(file).has(anchor)) {
            errors.push(`${file}: broken local anchor ${value}`);
          }
          continue;
        }
        const [rawPath, anchor] = value.split("#");
        const cleanPath = rawPath.replace(/^\.\//, "");
        const targetAbs = path.join(siteDir, cleanPath);
        if (!fs.existsSync(targetAbs)) {
          errors.push(`${file}: missing local target ${attr}="${value}"`);
          continue;
        }
        if (anchor && htmlIds.has(cleanPath) && !htmlIds.get(cleanPath).has(anchor)) {
          errors.push(`${file}: broken cross-page anchor ${value}`);
        }
      }
    }
  }

  // 4. Verify static fallback SHA-256 and JSON-LD softwareVersion match android-release.json
  if (releaseFeed && typeof releaseFeed.sha256 === "string" && /^[0-9a-f]{64}$/.test(releaseFeed.sha256)) {
    for (const file of ["index.html", "support.html"]) {
      const html = htmlContents.get(file);
      if (!html.includes(`data-sha="${releaseFeed.sha256}"`)) {
        errors.push(`${file}: static fallback data-sha is out of sync with android-release.json (${releaseFeed.sha256})`);
      }
    }
  }
  if (releaseFeed && typeof releaseFeed.versionName === "string") {
    const indexHtml = htmlContents.get("index.html");
    if (!indexHtml.includes(`"softwareVersion": "${releaseFeed.versionName}"`)) {
      errors.push(`index.html: JSON-LD softwareVersion is out of sync with android-release.json (${releaseFeed.versionName})`);
    }
  }

  // 5. Validate sitemap.xml
  const sitemap = fs.readFileSync(path.join(siteDir, "sitemap.xml"), "utf8");
  const locRe = /<loc>([^<]+)<\/loc>/g;
  const locs = [];
  let locMatch;
  while ((locMatch = locRe.exec(sitemap)) !== null) {
    locs.push(locMatch[1].trim());
  }
  if (locs.length === 0) {
    errors.push("sitemap.xml contains no <loc> entries");
  }
  for (const loc of locs) {
    if (!loc.startsWith(SITE_ORIGIN)) {
      errors.push(`sitemap.xml <loc> outside official origin: ${loc}`);
      continue;
    }
    const rel = loc.slice(SITE_ORIGIN.length) || "index.html";
    if (!fs.existsSync(path.join(siteDir, rel))) {
      errors.push(`sitemap.xml references missing file: ${rel}`);
    }
  }

  // 6. Validate robots.txt references sitemap
  const robots = fs.readFileSync(path.join(siteDir, "robots.txt"), "utf8");
  if (!robots.includes(`Sitemap: ${SITE_ORIGIN}sitemap.xml`)) {
    errors.push("robots.txt must declare official Sitemap URL");
  }

  return errors;
}

function runSelfTests() {
  const validFeed = {
    versionCode: 29,
    versionName: "3.9.2",
    publishedAt: "2026-12-24T07:20:00Z",
    downloadUrl: "https://github.com/russianhub/pangyi-android/releases/latest/download/Pangyi-Android-Flagship.apk",
    releasePageUrl: "https://github.com/russianhub/pangyi-android/releases/tag/v3.9.2",
    sha256: "2868aa85c94dfdcfc8b71128e05b1fac1212e82deda81f907f5f9b9649415504",
    highlightsZh: ["测试更新"],
    highlightsRu: ["Тестовое обновление"],
  };
  const validErrs = validateReleaseFeed(validFeed);
  if (validErrs.length !== 0) {
    throw new Error(`Self-test failed: valid feed rejected (${validErrs.join("; ")})`);
  }
  const badUrlErrs = validateReleaseFeed({
    ...validFeed,
    downloadUrl: "https://evil.example.com/app.apk",
  });
  if (badUrlErrs.length === 0) {
    throw new Error("Self-test failed: untrusted downloadUrl was not rejected");
  }
  const badShaErrs = validateReleaseFeed({
    ...validFeed,
    sha256: "not-a-valid-sha256",
  });
  if (badShaErrs.length === 0) {
    throw new Error("Self-test failed: invalid sha256 was not rejected");
  }
  console.log("validate_site.mjs --self-test passed (3/3 assertions)");
}

const isMain = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  if (process.argv.includes("--self-test")) {
    runSelfTests();
  }
  const errors = validateSiteDirectory(DEFAULT_SITE_DIR);
  if (errors.length > 0) {
    console.error("Official site validation FAILED:");
    for (const err of errors) {
      console.error(`  - ${err}`);
    }
    process.exit(1);
  }
  console.log("Official site & Android OTA release feed validation PASSED.");
}
