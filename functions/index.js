"use strict";
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, Timestamp } = require("firebase-admin/firestore");
const { getAuth } = require("firebase-admin/auth");
const { DeletionError, requestID, authorizedOwner, erasePersonalData } = require("./deletion");
initializeApp();
const db = getFirestore();
const options = { region: "us-central1", enforceAppCheck: true };
const jobs = db.collection("accountDeletionRequests");
const locks = db.collection("accountDeletionLocks");

async function finish(ref) {
  const snapshot = await ref.get();
  const job = snapshot.data();
  if (!job || job.state === "completed") return;
  const uid = job.ownerID;
  if (typeof uid !== "string" || !uid) throw new Error("Missing deletion owner.");
  // Retain a short-lived lock beyond ID-token expiry to stop cached clients recreating the profile.
  await locks.doc(uid).set({ expiresAt: Timestamp.fromMillis(Date.now() + 2 * 60 * 60 * 1000) });
  await erasePersonalData(uid, {
    deleteProfile: owner => db.recursiveDelete(db.collection("users").doc(owner)),
    deleteIdentity: owner => getAuth().deleteUser(owner),
  });
  // Completed receipts contain no UID, email, profile, video or analysis data.
  await db.runTransaction(async transaction => {
    if ((await transaction.get(ref)).data()?.state === "pending") {
      transaction.set(ref, { state: "completed" });
    }
  });
}

exports.requestAccountDeletion = onCall(options, async request => {
  try {
    const uid = authorizedOwner(request);
    const id = requestID(request.data);
    const ref = jobs.doc(id);
    await db.runTransaction(async transaction => {
      const existing = (await transaction.get(ref)).data();
      if (existing?.state === "completed") throw new DeletionError("already-exists", "Use the receipt to check this completed request.");
      if (existing && existing.ownerID !== uid) throw new DeletionError("permission-denied", "This request belongs to another account.");
      transaction.set(ref, { ownerID: uid, state: "pending" });
      transaction.set(locks.doc(uid), { expiresAt: Timestamp.fromMillis(Date.now() + 2 * 60 * 60 * 1000) });
    });
    try { await finish(ref); } catch { /* The scheduled worker retries accepted requests. */ }
    return { state: (await ref.get()).data()?.state ?? "pending" };
  } catch (error) {
    if (error instanceof DeletionError) throw new HttpsError(error.code, error.message);
    throw new HttpsError("unavailable", "The deletion request could not be confirmed. Retry with the same request.");
  }
});

// The random request UUID is a bearer receipt. Return only status, never an identity or personal data.
// Auth is intentionally optional because successful deletion removes the user's Auth account.
exports.accountDeletionStatus = onCall(options, async request => {
  try {
    const id = requestID(request.data);
    const state = (await jobs.doc(id).get()).data()?.state ?? "unknown";
    return { state };
  } catch (error) {
    if (error instanceof DeletionError) throw new HttpsError(error.code, error.message);
    throw new HttpsError("unavailable", "Deletion status is unavailable. Please retry.");
  }
});

exports.acknowledgeAccountDeletion = onCall(options, async request => {
  try {
    const ref = jobs.doc(requestID(request.data));
    const state = (await ref.get()).data()?.state;
    if (state === "pending") throw new DeletionError("failed-precondition", "Deletion is still in progress.");
    if (state === "completed") await ref.delete();
    return { state: "completed" };
  } catch (error) {
    if (error instanceof DeletionError) throw new HttpsError(error.code, error.message);
    throw new HttpsError("unavailable", "The receipt could not be acknowledged.");
  }
});

exports.processAccountDeletions = onSchedule({ region: "us-central1", schedule: "every 5 minutes" }, async () => {
  const pending = await jobs.where("state", "==", "pending").limit(50).get();
  for (const doc of pending.docs) {
    try { await finish(doc.ref); } catch { console.error("An accepted account deletion needs another retry."); }
  }
  for (const collection of [jobs, locks]) {
    const expired = await collection.where("expiresAt", "<=", Timestamp.now()).limit(200).get();
    const batch = db.batch();
    for (const doc of expired.docs) batch.delete(doc.ref);
    await batch.commit();
  }
});
