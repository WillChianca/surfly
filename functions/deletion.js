"use strict";

class DeletionError extends Error {
  constructor(code, message) { super(message); this.code = code; }
}

function requestID(data) {
  if (!data || Object.keys(data).some(key => key !== "requestID") ||
      typeof data.requestID !== "string" ||
      !/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(data.requestID)) {
    throw new DeletionError("invalid-argument", "A valid deletion request is required.");
  }
  return data.requestID;
}

function authorizedOwner(request, nowSeconds = Date.now() / 1000) {
  if (!request.auth?.uid) throw new DeletionError("unauthenticated", "Sign in again before deleting your account.");
  const authenticatedAt = request.auth.token?.auth_time;
  if (!Number.isFinite(authenticatedAt) || authenticatedAt > nowSeconds + 60 ||
      nowSeconds - authenticatedAt > 300) {
    throw new DeletionError("failed-precondition", "Confirm your password again.");
  }
  return request.auth.uid;
}

// Keep Auth until profile cleanup has succeeded. Repeating a partially completed job is safe.
async function erasePersonalData(uid, { deleteProfile, deleteIdentity }) {
  await deleteProfile(uid);
  try { await deleteIdentity(uid); }
  catch (error) { if (error.code !== "auth/user-not-found") throw error; }
}

module.exports = { DeletionError, requestID, authorizedOwner, erasePersonalData };
