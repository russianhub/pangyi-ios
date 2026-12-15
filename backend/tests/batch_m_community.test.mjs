import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

test("Batch M local community explicitly states offline/device-only and has no login/upload/invite", () => {
  const models = readFileSync(new URL("../../Sources/PangyiCore/LocalCommunityModels.swift", import.meta.url), "utf8");
  const views = readFileSync(new URL("../../App/Community/LocalCommunityViews.swift", import.meta.url), "utf8");
  assert.ok(models.includes("未连接服务器，数据不出这台手机"));
  for (const id of ["screen.sync", "screen.ranking", "screen.teams"]) {
    assert.ok(views.includes(id), `Missing ${id}`);
  }
  assert.ok(!views.includes("URLSession"), "Must not perform network uploads");
  assert.ok(!views.includes("inviteLink"), "Must not generate invite links");
});
