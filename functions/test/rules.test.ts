import { readFileSync } from "node:fs";
import { after, before, beforeEach, test } from "node:test";

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  type RulesTestEnvironment,
} from "@firebase/rules-unit-testing";

let env: RulesTestEnvironment;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "campus-attend-test",
    firestore: { rules: readFileSync("../firestore.rules", "utf8") },
  });
});

after(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await db.doc("users/teacher").set({ name: "T", email: "t@x.com", role: "teacher" });
    await db.doc("users/ali").set({ name: "Ali", email: "a@x.com", role: "student" });
    await db.doc("users/zara").set({ name: "Zara", email: "z@x.com", role: "student" });
    await db.doc("classes/c1").set({ name: "Networks", teacherId: "teacher", studentIds: ["ali"], joinCode: "ABC234" });
    await db.doc("classes/c1/sessions/s1").set({ open: true, attendeeCount: 0 });
    await db.doc("sessionSecrets/s1").set({ secret: "k", classId: "c1", teacherId: "teacher" });
  });
});

const as = (uid: string) => env.authenticatedContext(uid).firestore();

test("users can create their own profile but not change their role later", async () => {
  await assertSucceeds(as("new").doc("users/new").set({ name: "N", email: "n@x.com", role: "student" }));
  await assertFails(as("new").doc("users/other").set({ name: "N", email: "n@x.com", role: "student" }));
  await assertFails(as("ali").doc("users/ali").update({ role: "teacher" }));
  await assertSucceeds(as("ali").doc("users/ali").update({ name: "Ali Raza" }));
});

test("only teachers create classes, with an empty student list", async () => {
  const data = { name: "X", courseCode: "IT-1", teacherId: "teacher", teacherName: "T", joinCode: "XYZ234", studentIds: [] };
  await assertSucceeds(as("teacher").collection("classes").add(data));
  await assertFails(as("ali").collection("classes").add({ ...data, teacherId: "ali" }));
  await assertFails(as("teacher").collection("classes").add({ ...data, studentIds: ["ali"] }));
});

test("students cannot add themselves to a class directly", async () => {
  await assertFails(as("zara").doc("classes/c1").update({ studentIds: ["ali", "zara"] }));
});

test("classes are visible to their teacher and students only", async () => {
  await assertSucceeds(as("teacher").doc("classes/c1").get());
  await assertSucceeds(as("ali").doc("classes/c1").get());
  await assertFails(as("zara").doc("classes/c1").get());
});

test("session secrets are readable by the teacher only", async () => {
  await assertSucceeds(as("teacher").doc("sessionSecrets/s1").get());
  await assertFails(as("ali").doc("sessionSecrets/s1").get());
});

test("nobody writes attendance from the client", async () => {
  await assertFails(as("ali").doc("classes/c1/sessions/s1/attendance/ali").set({ studentName: "Ali" }));
  await assertFails(as("teacher").doc("classes/c1/sessions/s1/attendance/ali").set({ studentName: "Ali" }));
  await assertFails(as("ali").doc("classes/c1/sessions/s1").update({ attendeeCount: 99 }));
});

test("the teacher opens and closes sessions", async () => {
  await assertSucceeds(as("teacher").doc("classes/c1/sessions/s2").set({ open: true, attendeeCount: 0, startedAt: new Date() }));
  await assertSucceeds(as("teacher").doc("classes/c1/sessions/s1").update({ open: false }));
  await assertFails(as("teacher").doc("classes/c1/sessions/s1").update({ attendeeCount: 5 }));
  await assertFails(as("ali").doc("classes/c1/sessions/s3").set({ open: true, attendeeCount: 0 }));
});
