"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const { authorizedOwner, requestID, erasePersonalData } = require("./deletion");
const id = "550e8400-e29b-41d4-a716-446655440000";

test("deletion requires an authenticated user", () => {
  assert.throws(() => authorizedOwner({}, 1000), { code: "unauthenticated" });
});
test("stale and malformed auth times are rejected", () => {
  for (const auth_time of [undefined, "1000", 699, 1061]) {
    assert.throws(() => authorizedOwner({ auth: { uid: "owner", token: { auth_time } } }, 1000), { code: "failed-precondition" });
  }
});
test("owner comes only from the verified token", () => {
  assert.equal(authorizedOwner({ auth: { uid: "owner", token: { auth_time: 999 } }, data: { uid: "other" } }, 1000), "owner");
  assert.throws(() => requestID({ requestID: id, uid: "other" }), { code: "invalid-argument" });
});
test("receipts accept only random UUIDs with no extra fields", () => {
  assert.equal(requestID({ requestID: id }), id);
  for (const data of [null, {}, { requestID: "../users/other" }, { requestID: "owner" }]) {
    assert.throws(() => requestID(data), { code: "invalid-argument" });
  }
});
test("profile and descendants are removed before Auth", async () => {
  const calls = [];
  await erasePersonalData("owner", {
    deleteProfile: async uid => calls.push(["profile", uid]),
    deleteIdentity: async uid => calls.push(["auth", uid]),
  });
  assert.deepEqual(calls, [["profile", "owner"], ["auth", "owner"]]);
});
test("cloud cleanup failure retains Authentication for retries", async () => {
  let deletedIdentity = false;
  await assert.rejects(erasePersonalData("owner", {
    deleteProfile: async () => { throw new Error("offline"); },
    deleteIdentity: async () => { deletedIdentity = true; },
  }));
  assert.equal(deletedIdentity, false);
});
test("partial Auth failure is retryable using the same owner", async () => {
  let attempts = 0;
  const calls = [];
  const dependencies = {
    deleteProfile: async uid => calls.push(uid),
    deleteIdentity: async () => { if (++attempts === 1) throw new Error("transient"); },
  };
  await assert.rejects(erasePersonalData("owner", dependencies));
  await erasePersonalData("owner", dependencies);
  assert.deepEqual(calls, ["owner", "owner"]);
});
test("already deleted Auth account completes idempotently", async () => {
  await erasePersonalData("owner", {
    deleteProfile: async () => {},
    deleteIdentity: async () => { throw Object.assign(new Error(), { code: "auth/user-not-found" }); },
  });
});
