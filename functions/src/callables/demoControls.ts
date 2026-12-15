import { getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { Request, cadre } from "./access";
import { demoMode } from "../engines/missedCheckEngine";
import { writeFixtures } from "../seed/fixtures";

export const resetDemoSeed = onCall((request: Request) => {
  const db = getFirestore();
  return db.runTransaction(async (tx) => {
    const actor = await cadre(tx, request);
    if (!demoMode() || process.env.DEMO_MODE !== "true" || !["cadre1", "cadre2"].includes(actor)) {
      throw new HttpsError("permission-denied", "Demo controls unavailable.");
    }
    if (request.data?.confirmed !== true)
      throw new HttpsError("failed-precondition", "Confirm the demo reset.");
    await writeFixtures(db, tx, true, true);
    return { reset: true };
  });
});
