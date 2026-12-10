"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const vm = require("node:vm");
const { readFileSync } = require("node:fs");
const { join } = require("node:path");
const core = require("./deletion");
const id = "550e8400-e29b-41d4-a716-446655440000";

function fixture() {
  const documents = new Map([["users/owner", { displayName: "Private" }], ["users/other", { displayName: "Keep" }]]);
  const accounts = new Set(["owner", "other"]);
  const events = [];
  let failAuth = false;
  const reference = path => ({
    path,
    async get() { return { data: () => documents.get(path) }; },
    async set(value) { documents.set(path, value); },
    async delete() { documents.delete(path); },
  });
  const collection = name => ({
    doc: nameID => reference(name + "/" + nameID),
    where(field, comparison, value) {
      return { limit: limit => ({ get: async () => ({ docs: [...documents.entries()]
        .filter(([path, data]) => path.startsWith(name + "/") &&
          (comparison === "==" ? data[field] === value : data[field] <= value))
        .slice(0, limit).map(([path]) => ({ ref: reference(path) })) }) }) };
    },
  });
  const db = {
    collection,
    async runTransaction(work) { return work({
      get: ref => ref.get(), set: (ref, data) => documents.set(ref.path, data),
    }); },
    async recursiveDelete(ref) {
      events.push("profile");
      for (const path of [...documents.keys()]) {
        if (path === ref.path || path.startsWith(ref.path + "/")) documents.delete(path);
      }
    },
    batch() {
      const removals = [];
      return { delete: ref => removals.push(ref.path), commit: async () => removals.forEach(path => documents.delete(path)) };
    },
  };
  class HttpsError extends Error { constructor(code, message) { super(message); this.code = code; } }
  const exports = {};
  const requireMock = name => {
    if (name === "./deletion") return core;
    if (name === "firebase-functions/v2/https") return { onCall: (options, handler) => Object.assign(handler, { options }), HttpsError };
    if (name === "firebase-functions/v2/scheduler") return { onSchedule: (options, handler) => Object.assign(handler, { options }) };
    if (name === "firebase-admin/app") return { initializeApp() {} };
    if (name === "firebase-admin/firestore") return { getFirestore: () => db, Timestamp: { fromMillis: v => v, now: () => Date.now() } };
    if (name === "firebase-admin/auth") return { getAuth: () => ({ deleteUser: async uid => {
      events.push("auth");
      if (failAuth) throw new Error("Temporary Auth failure");
      if (!accounts.delete(uid)) throw Object.assign(new Error(), { code: "auth/user-not-found" });
    } }) };
    throw new Error(name);
  };
  vm.runInNewContext(readFileSync(join(__dirname, "index.js"), "utf8"), {
    require: requireMock, exports, Date, console: { error() {} },
  });
  const request = data => ({ auth: { uid: "owner", token: { auth_time: Date.now() / 1000 } }, data });
  return { exports, documents, accounts, events, request, setFailAuth: value => { failAuth = value; } };
}

test("deletion and receipt endpoints enforce App Check", () => {
  const { exports } = fixture();
  assert.equal(exports.requestAccountDeletion.options.enforceAppCheck, true);
  assert.equal(exports.accountDeletionStatus.options.enforceAppCheck, true);
  assert.equal(exports.acknowledgeAccountDeletion.options.enforceAppCheck, true);
});
test("successful deletion keeps other accounts and strips identity from receipt", async () => {
  const f = fixture();
  const reply = await f.exports.requestAccountDeletion(f.request({ requestID: id }));
  assert.equal(reply.state, "completed");
  assert.deepEqual(f.events, ["profile", "auth"]);
  assert.equal(f.documents.has("users/owner"), false);
  assert.equal(f.documents.has("users/other"), true);
  assert.equal(f.accounts.has("other"), true);
  const receipt = f.documents.get("accountDeletionRequests/" + id);
  assert.equal(receipt.ownerID, undefined);
  assert.equal(receipt.state, "completed");
  assert.equal(f.documents.has("accountDeletionLocks/owner"), true);
});
test("accepted partial failure is completed by the worker", async () => {
  const f = fixture();
  f.setFailAuth(true);
  assert.equal((await f.exports.requestAccountDeletion(f.request({ requestID: id }))).state, "pending");
  assert.equal(f.accounts.has("owner"), true);
  f.setFailAuth(false);
  await f.exports.processAccountDeletions();
  assert.equal(f.accounts.has("owner"), false);
  assert.equal(f.documents.get("accountDeletionRequests/" + id).state, "completed");
  // Receipt remains usable after Authentication deletion, without disclosing identity.
  const status = await f.exports.accountDeletionStatus({ data: { requestID: id } });
  assert.deepEqual(Object.keys(status), ["state"]);
  assert.equal(status.state, "completed");
});
test("another authenticated account cannot take over a pending request", async () => {
  const f = fixture();
  f.documents.set("accountDeletionRequests/" + id, { ownerID: "other", state: "pending" });
  await assert.rejects(f.exports.requestAccountDeletion(f.request({ requestID: id })), { code: "permission-denied" });
  assert.equal(f.accounts.has("other"), true);
  assert.equal(f.events.length, 0);
});

test("pending receipt cannot be removed, completed receipt can be acknowledged", async () => {
  const f = fixture();
  f.documents.set("accountDeletionRequests/" + id, { ownerID: "owner", state: "pending" });
  await assert.rejects(f.exports.acknowledgeAccountDeletion({ data: { requestID: id } }), { code: "failed-precondition" });
  f.documents.set("accountDeletionRequests/" + id, { state: "completed" });
  await f.exports.acknowledgeAccountDeletion({ data: { requestID: id } });
  assert.equal(f.documents.has("accountDeletionRequests/" + id), false);
  // Repeated acknowledgement is harmless.
  await f.exports.acknowledgeAccountDeletion({ data: { requestID: id } });
});

test("worker recovers when Auth was deleted before the completion receipt was written", async () => {
  const f = fixture();
  f.accounts.delete("owner");
  f.documents.set("accountDeletionRequests/" + id, { ownerID: "owner", state: "pending" });
  await f.exports.processAccountDeletions();
  assert.equal(f.documents.get("accountDeletionRequests/" + id).state, "completed");
  assert.equal(f.documents.has("users/owner"), false);
  assert.equal(f.documents.has("users/other"), true);
});
