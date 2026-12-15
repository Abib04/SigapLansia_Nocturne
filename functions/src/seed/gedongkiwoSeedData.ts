import { initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { area, demoProject, requireDemo } from "../domain";
import { people, writeFixtures } from "./fixtures";

async function seed() {
  requireDemo();
  initializeApp({projectId: demoProject});
  const auth = getAuth();
  const db = getFirestore();
  const created = FieldValue.serverTimestamp();
  for (const [index, [uid, name, role]] of people.entries()) {
    const phone = `+62811100000${index + 1}`;
    const user = await auth.getUser(uid).catch(async error => {
      if (error.code !== "auth/user-not-found") throw error;
      return auth.createUser({uid, displayName: name, phoneNumber: phone});
    });
    if (user.phoneNumber !== phone) throw new Error("Unexpected demo identity");
    await auth.setCustomUserClaims(uid, {role});
    const profile = db.collection("users").doc(uid);
    if (!(await profile.get()).exists) {
      await profile.create({
        uid, name, role, phone, posyandu_id: area, verification_status: "verified",
        account_status: "pending_activation", consent_accepted_at: null,
        assigned_elder_count: role === "neighbor" ? 2 : 0,
        created_by_uid: "demo-seed", created_at: created,
      });
    }
  }
  const extended=process.argv.includes("--workflow");
  await db.runTransaction(tx=>writeFixtures(db,tx,extended));
  console.log("Synthetic accounts ready. Verification codes appear in the Auth emulator.");
}

seed().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
