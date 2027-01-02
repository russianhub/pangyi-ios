import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(fileURLToPath(new URL("../..", import.meta.url)));

test("Item 4: EVIDENCE_LEDGER_R1_R2.tsv preserves all 2,160 IDs with honest 1-to-1 verified test names and zero fabricated device claims", () => {
  const ledgerPath = path.join(ROOT, "docs/EVIDENCE_LEDGER_R1_R2.tsv");
  const lines = fs.readFileSync(ledgerPath, "utf8").trimEnd().split(/\r?\n/);
  const headers = lines[0].split("\t");
  assert.deepEqual(headers, [
    "ID", "原始批次", "分组", "动作", "验收原文",
    "实现入口", "具体断言", "测试名", "实际命令或证据链接",
    "UI自动化", "真机证据", "后端测试", "单元测试", "内容审校", "综合状态"
  ]);
  const rows = lines.slice(1).map((line) => {
    const cols = line.split("\t");
    assert.equal(cols.length, headers.length, `Column mismatch on ${cols[0]}`);
    return Object.fromEntries(headers.map((h, i) => [h, cols[i]]));
  });
  assert.equal(rows.length, 2160);

  // Every row must honestly keep physical device status unverified in sandbox
  for (const r of rows) {
    assert.equal(r["真机证据"], "未测（沙箱无真机）", `${r.ID} must not fabricate physical device verification`);
  }

  // A01-01 (remote artifact inventory) must NOT carry unrelated billing tests
  const a0101 = rows.find((r) => r.ID === "A01-01");
  assert.equal(a0101["综合状态"], "待核对");
  assert.ok(!a0101["测试名"].includes("billing"), "A01-01 must never reference unrelated billing tests");

  // Every non-pending row must reference real existing Node test files and verbatim test names when citing node --test
  const nonPending = rows.filter((r) => r["综合状态"] !== "待核对");
  assert.ok(nonPending.length >= 10, "Expected verified 1-to-1 rows");
  for (const r of nonPending) {
    assert.ok(r["实现入口"] && !r["实现入口"].includes("待逐项"), `${r.ID} missing 实现入口`);
    assert.ok(r["具体断言"] && !r["具体断言"].includes("待补充"), `${r.ID} missing 具体断言`);
    assert.ok(r["测试名"] && r["测试名"] !== "待核对", `${r.ID} missing 测试名`);
    assert.ok(r["实际命令或证据链接"] && !r["实际命令或证据链接"].includes("待补充"), `${r.ID} missing 实际命令或证据链接`);

    const match = r["实际命令或证据链接"].match(/node --test ([^\s;&]+)/);
    if (match) {
      const testFile = path.join(ROOT, match[1]);
      assert.ok(fs.existsSync(testFile), `${r.ID} cites missing test file: ${match[1]}`);
      const content = fs.readFileSync(testFile, "utf8");
      assert.ok(content.includes(r["测试名"]), `${r.ID} cites test name not found verbatim in ${match[1]}: ${r["测试名"]}`);
    }
  }
});
