import { HttpsError } from "firebase-functions/v2/https";

export const area = "posyandu_melati_gedongkiwo";
export const demoProject = "demo-sigaplansia";
export const roles = ["family", "neighbor", "cadre", "nurse_simulated"] as const;
export type Role = typeof roles[number];

export function requireDemo() {
  const env = process.env;
  if (env.GCLOUD_PROJECT !== demoProject ||
      env.FIRESTORE_EMULATOR_HOST !== "127.0.0.1:8080" ||
      env.FIREBASE_AUTH_EMULATOR_HOST !== "127.0.0.1:9099") {
    throw new Error("Start the demo-sigaplansia Auth and Firestore emulators first.");
  }
}

export function field(value: unknown, label: string, limit = 80) {
  if (typeof value !== "string" || !value.trim() || value.trim().length > limit) {
    throw new HttpsError("invalid-argument", `Check the ${label}.`);
  }
  return value.trim();
}

export function phoneNumber(value: unknown) {
  const digits = field(value, "phone number", 30).replace(/[\s()-]/g, "")
    .replace(/^(?:\+?62|0)?(?=8)/, "+62");
  if (!/^\+628[1-9]\d{7,10}$/.test(digits)) {
    throw new HttpsError("invalid-argument", "Enter an Indonesian mobile number.");
  }
  return digits;
}

export function elderFields(input: Record<string, unknown>) {
  const age = input.age;
  const gender = input.gender;
  if (typeof age !== "number" || !Number.isInteger(age) || age < 1 || age > 120 ||
      !["female", "male"].includes(String(gender)) || typeof gender !== "string" ||
      typeof input.lives_alone !== "boolean") {
    throw new HttpsError("invalid-argument", "Check age, gender and living arrangement.");
  }
  return {
    full_name: field(input.full_name, "name"),
    age, gender,
    address: field(input.address, "address", 200),
    lives_alone: input.lives_alone,
  };
}

export function caregiverFields(input: Record<string, unknown>) {
  const role = input.type;
  if (role !== "family" && role !== "neighbor") {
    throw new HttpsError("invalid-argument", "Choose family or neighbor.");
  }
  if (role === "neighbor" && (input.elder_id != null || input.relationship != null)) {
    throw new HttpsError("invalid-argument", "Neighbors require a separate invitation.");
  }
  return {
    name: field(input.name, "name"),
    phone: phoneNumber(input.phone),
    role,
    elderId: role === "family" ? field(input.elder_id, "senior") : null,
    relationship: role === "family" ? field(input.relationship, "relationship", 40) : null,
  };
}
