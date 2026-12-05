import { initializeApp } from "firebase-admin/app";
import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { setGlobalOptions } from "firebase-functions/v2";
import { HttpsError, onCall } from "firebase-functions/v2/https";

import { parse, verify } from "./codes";

initializeApp();
setGlobalOptions({ region: "asia-south1", maxInstances: 10 });
const db = getFirestore();

function requireUser(uid: string | undefined): string {
  if (!uid) throw new HttpsError("unauthenticated", "Sign in first.");
  return uid;
}

/** Adds the caller to a class by its join code. Clients cannot edit studentIds directly. */
export const joinClass = onCall<{ joinCode?: string }>(async (request) => {
  const uid = requireUser(request.auth?.uid);
  const joinCode = String(request.data?.joinCode ?? "").trim().toUpperCase();
  if (!/^[A-Z0-9]{6}$/.test(joinCode)) {
    throw new HttpsError("invalid-argument", "Class codes are six letters and digits.");
  }
  const user = await db.doc(`users/${uid}`).get();
  if (user.get("role") !== "student") throw new HttpsError("permission-denied", "Only students can join classes.");

  const match = await db.collection("classes").where("joinCode", "==", joinCode).limit(1).get();
  if (match.empty) throw new HttpsError("not-found", "No class has that code. Check it with your teacher.");
  await match.docs[0].ref.update({ studentIds: FieldValue.arrayUnion(uid) });
  return { classId: match.docs[0].id };
});

/** Verifies a scanned rotating code and records attendance once per student per session. */
export const checkIn = onCall<{ payload?: string }>(async (request) => {
  const uid = requireUser(request.auth?.uid);
  const scanned = parse(String(request.data?.payload ?? ""));
  if (!scanned) throw new HttpsError("invalid-argument", "That QR code is not a class check-in code.");

  const classRef = db.doc(`classes/${scanned.classId}`);
  const sessionRef = classRef.collection("sessions").doc(scanned.sessionId);
  const [classSnap, sessionSnap, secretSnap, userSnap] = await Promise.all([
    classRef.get(),
    sessionRef.get(),
    db.doc(`sessionSecrets/${scanned.sessionId}`).get(),
    db.doc(`users/${uid}`).get(),
  ]);
  if (!classSnap.exists || !sessionSnap.exists || !secretSnap.exists) {
    throw new HttpsError("not-found", "This session does not exist.");
  }
  if (secretSnap.get("classId") !== scanned.classId) throw new HttpsError("not-found", "This session does not exist.");
  if (!sessionSnap.get("open")) throw new HttpsError("failed-precondition", "Your teacher has closed this session.");
  const students: string[] = classSnap.get("studentIds") ?? [];
  if (!students.includes(uid)) {
    throw new HttpsError("permission-denied", "You are not enrolled in this class. Join it with the class code first.");
  }
  if (!verify(secretSnap.get("secret"), scanned, new Date())) {
    throw new HttpsError("deadline-exceeded", "This code has expired. Scan the code on the screen again.");
  }

  const attendanceRef = sessionRef.collection("attendance").doc(uid);
  await db.runTransaction(async (tx) => {
    const existing = await tx.get(attendanceRef);
    if (existing.exists) return; // scanning twice is fine and counts once
    tx.set(attendanceRef, { studentName: userSnap.get("name") ?? "", at: FieldValue.serverTimestamp() });
    tx.update(sessionRef, { attendeeCount: FieldValue.increment(1) });
  });
  return { className: classSnap.get("name") };
});
