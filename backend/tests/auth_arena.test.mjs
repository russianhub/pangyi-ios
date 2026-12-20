import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import { handleRequest } from "../src/worker.mjs";
import { computeStation } from "../src/auth_arena.mjs";

function createD1Store(t) {
  const db = new DatabaseSync(":memory:");
  t.after(() => db.close());
  db.exec(readFileSync(new URL("../schema.sql", import.meta.url), "utf8"));
  return {
    prepare(sql) {
      const statement = db.prepare(sql);
      const wrap = (values) => {
        const params = Object.fromEntries(values.map((v, i) => [`?${i + 1}`, v]));
        return {
          run: () => ({ meta: { changes: statement.run(params).changes } }),
          first: () => (statement.get(params) ?? null),
          all: () => ({ results: statement.all(params) })
        };
      };
      return {
        bind: (...values) => wrap(values),
        run: () => ({ meta: { changes: statement.run().changes } }),
        first: () => (statement.get() ?? null),
        all: () => ({ results: statement.all() })
      };
    }
  };
}

function makeReq(method, path, body, token) {
  const headers = {};
  if (body !== undefined) headers["Content-Type"] = "application/json";
  if (token) headers["Authorization"] = `Bearer ${token}`;
  return new Request(`https://api.example.invalid${path}`, {
    method,
    headers,
    body: body !== undefined ? JSON.stringify(body) : undefined
  });
}

test("computeStation maps total study minutes along Trans-Siberian stations", () => {
  assert.equal(computeStation(0).id, "vladivostok");
  assert.equal(computeStation(60 * 60).id, "baikal");
  assert.equal(computeStation(180 * 60).id, "ural");
  assert.equal(computeStation(420 * 60).id, "kazan");
  assert.equal(computeStation(900 * 60).id, "spb");
  assert.equal(computeStation(1800 * 60).id, "moscow");
  assert.equal(computeStation(3600 * 60).id, "baikonur");
  assert.equal(computeStation(3600 * 60).minutesToNext, 0);
});

test("full auth, guest migration, anti-AFK heartbeat, leaderboard & cheer flow", async (t) => {
  const DB = createD1Store(t);
  const env = { DB, AUTH_SECRET: "test-secret-key-for-ci" };

  // 1. Register user A with 15 min guest study migration
  const regA = await handleRequest(
    makeReq("POST", "/v1/arena/register", {
      username: "Sasha_RU",
      email: "sasha@example.com",
      password: "Password123!",
      displayName: "萨沙同学",
      avatarId: "cosmonaut",
      studyGoal: "tem4",
      guestFocusSeconds: 900
    }),
    env
  );
  assert.equal(regA.status, 201);
  const dataA = await regA.json();
  assert.ok(dataA.token);
  assert.equal(dataA.user.username, "Sasha_RU");
  assert.equal(dataA.user.avatarId, "cosmonaut");
  assert.equal(dataA.stats.todaySeconds, 900);

  // Duplicate username rejected
  const dupReg = await handleRequest(
    makeReq("POST", "/v1/arena/register", {
      username: "sasha_ru",
      password: "Password123!"
    }),
    env
  );
  assert.equal(dupReg.status, 409);

  // 2. Login via email (case-insensitive) & wrong password check
  const badLogin = await handleRequest(
    makeReq("POST", "/v1/arena/login", { identifier: "SASHA@example.com", password: "wrong" }),
    env
  );
  assert.equal(badLogin.status, 401);

  const goodLogin = await handleRequest(
    makeReq("POST", "/v1/arena/login", { identifier: "SASHA@example.com", password: "Password123!" }),
    env
  );
  assert.equal(goodLogin.status, 200);
  const tokenA = (await goodLogin.json()).token;

  // 3. Register user B
  const regB = await handleRequest(
    makeReq("POST", "/v1/arena/register", {
      username: "Masha_SPB",
      password: "Password123!",
      displayName: "玛莎学姐",
      avatarId: "cat",
      studyGoal: "tem4",
      guestFocusSeconds: 1800
    }),
    env
  );
  assert.equal(regB.status, 201);
  const dataB = await regB.json();
  const tokenB = dataB.token;

  // 4. Heartbeat anti-AFK cap (99999s gets capped to 300s per heartbeat)
  const hbA = await handleRequest(
    makeReq("POST", "/v1/study/heartbeat", {
      deltaSeconds: 99999,
      activity: "review",
      wordsReviewedDelta: 12
    }, tokenA),
    env
  );
  assert.equal(hbA.status, 200);
  const hbAData = await hbA.json();
  assert.equal(hbAData.acceptedDeltaSeconds, 300);
  assert.equal(hbAData.stats.todaySeconds, 1200); // 900 + 300

  // 4b. New users default to hidden on leaderboard until explicitly opted in
  const hiddenLb = await (await handleRequest(
    makeReq("GET", "/v1/arena/leaderboard?scope=today&goal=tem4", undefined, tokenA),
    env
  )).json();
  assert.equal(hiddenLb.entries.length, 0);
  assert.equal(hiddenLb.myEntry, null);

  assert.equal((await handleRequest(makeReq("PATCH", "/v1/privacy/leaderboard", { leaderboardPublic: true }, tokenA), env)).status, 200);
  assert.equal((await handleRequest(makeReq("PATCH", "/v1/privacy/leaderboard", { leaderboardPublic: true }, tokenB), env)).status, 200);

  // 5. Leaderboard: B (1800s) is #1, A (1200s) is #2, gap for A = 660s
  const lbRes = await handleRequest(
    makeReq("GET", "/v1/arena/leaderboard?scope=today&goal=tem4", undefined, tokenA),
    env
  );
  assert.equal(lbRes.status, 200);
  const lb = await lbRes.json();
  assert.equal(lb.entries.length, 2);
  assert.equal(lb.entries[0].displayName, "玛莎学姐");
  assert.equal(lb.entries[1].displayName, "萨沙同学");
  assert.equal(lb.myEntry.rank, 2);
  assert.equal(lb.nextTargetName, "玛莎学姐");
  assert.equal(lb.nextTargetGapSeconds, 660);

  // 6. Cheer B once -> 200, second time same day -> 409
  const cheer1 = await handleRequest(
    makeReq("POST", "/v1/arena/cheer", { toUserId: dataB.user.id, cheerType: "tea" }, tokenA),
    env
  );
  assert.equal(cheer1.status, 200);
  assert.equal((await cheer1.json()).cheersReceived, 1);

  const cheer2 = await handleRequest(
    makeReq("POST", "/v1/arena/cheer", { toUserId: dataB.user.id, cheerType: "kvass" }, tokenA),
    env
  );
  assert.equal(cheer2.status, 409);

  // 7. Profile update: B enables anonymous mode -> hidden from A's public board
  const patchB = await handleRequest(
    makeReq("PATCH", "/v1/arena/profile", { isAnonymousOnBoard: true, avatarId: "bear" }, tokenB),
    env
  );
  assert.equal(patchB.status, 200);
  assert.equal((await patchB.json()).user.avatarId, "bear");

  const lbAfterAnon = await (await handleRequest(
    makeReq("GET", "/v1/arena/leaderboard?scope=today&goal=all", undefined, tokenA),
    env
  )).json();
  assert.equal(lbAfterAnon.entries.length, 1);
  assert.equal(lbAfterAnon.entries[0].userId, dataA.user.id);
});
