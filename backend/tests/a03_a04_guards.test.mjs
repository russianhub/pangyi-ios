import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import {
  isUserPublicOnLeaderboard,
  PUBLIC_LEADERBOARD_USER_SQL,
  NO_CACHE_PRIVACY_HEADERS,
  readUserLeaderboardPrivacy,
  seedLeaderboardCacheForTests,
  invalidateLeaderboardPrivacyCache,
  getLeaderboardCacheSizeForTests,
} from "../src/leaderboard_privacy.mjs";

test("A03-03: isUserPublicOnLeaderboard fails closed on null, missing, contradictory, and malformed rows", () => {
  assert.equal(isUserPublicOnLeaderboard(null), false);
  assert.equal(isUserPublicOnLeaderboard(undefined), false);
  assert.equal(isUserPublicOnLeaderboard({}), false);
  assert.equal(isUserPublicOnLeaderboard({ leaderboard_public: 1 }), false);
  assert.equal(isUserPublicOnLeaderboard({ leaderboard_public: 1, is_anonymous_on_board: null }), false);
  assert.equal(isUserPublicOnLeaderboard({ leaderboard_public: 1, is_anonymous_on_board: 1 }), false);
  assert.equal(isUserPublicOnLeaderboard({ leaderboard_public: 0, is_anonymous_on_board: 0 }), false);
  assert.equal(isUserPublicOnLeaderboard({ leaderboard_public: 1, is_anonymous_on_board: 0 }), true);
  assert.match(PUBLIC_LEADERBOARD_USER_SQL, /COALESCE\(u\.leaderboard_public,\s*0\)\s*=\s*1/);
  assert.match(PUBLIC_LEADERBOARD_USER_SQL, /COALESCE\(u\.is_anonymous_on_board,\s*1\)\s*=\s*0/);
  assert.match(NO_CACHE_PRIVACY_HEADERS["Cache-Control"], /no-store/);
});

test("A03-03/14: readUserLeaderboardPrivacy fails closed on DB error and cache purge clears entries", async () => {
  const brokenDb = {
    prepare() {
      return {
        bind() {
          return {
            async first() {
              throw new Error("simulated_db_failure");
            },
          };
        },
      };
    },
  };
  const res = await readUserLeaderboardPrivacy(brokenDb, "user_x");
  assert.equal(res.leaderboardPublic, false);
  assert.equal(res.degraded, true);

  seedLeaderboardCacheForTests("k1", { rank: 1 });
  assert.equal(getLeaderboardCacheSizeForTests(), 1);
  invalidateLeaderboardPrivacyCache("user_x");
  assert.equal(getLeaderboardCacheSizeForTests(), 0);
});

test("A04-01/02/03: wrangler.toml defaults to dev and isolates dev/production D1 IDs", () => {
  const toml = fs.readFileSync(path.resolve(process.cwd(), "backend/wrangler.toml"), "utf8");
  assert.match(toml, /ENVIRONMENT\s*=\s*"dev"/);
  assert.match(toml, /database_name\s*=\s*"pangyi-ru-dict-dev"/);
  assert.match(toml, /\[env\.production\.vars\][\s\S]*ENVIRONMENT\s*=\s*"production"/);
  assert.match(toml, /database_name\s*=\s*"pangyi-ru-dict"/);
  const devId = /\[\[d1_databases\]\][\s\S]*?database_id\s*=\s*"([^"]+)"/.exec(toml)?.[1];
  const prodId = /\[\[env\.production\.d1_databases\]\][\s\S]*?database_id\s*=\s*"([^"]+)"/.exec(toml)?.[1];
  assert.ok(devId && prodId);
  assert.notEqual(devId, prodId, "dev and production D1 database_id must not match");
  assert.match(toml, /TRANSLATE_CACHE_ENABLED\s*=\s*"false"/);
});
