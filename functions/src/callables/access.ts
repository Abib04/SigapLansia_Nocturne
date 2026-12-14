import { getAuth } from "firebase-admin/auth";
import { FieldValue, GeoPoint, Timestamp, Transaction, getFirestore } from "firebase-admin/firestore";
import { CallableRequest, HttpsError, onCall } from "firebase-functions/v2/https";
import { area, caregiverFields, elderFields, field, requireDemo, roles } from "../domain";

import { demoMode, readQueue } from "../engines/missedCheckEngine";
import { readComplaints } from "../engines/complaintModel";
import { jakartaDateKey, readHistories } from "../engines/sevenDaySummary";

export type Request = CallableRequest<Record<string, unknown>>;
const db = getFirestore();
const users = db.collection("users");
const elders = db.collection("elders");
const denied = () => new HttpsError("permission-denied", "Account unavailable. Please contact your Kader.");
const duplicate = () => new HttpsError("already-exists", "Number already registered. Check existing family links.");

export function documentId(value: unknown) {
  const id = field(value, "record ID", 128);
  if (!/^[a-zA-Z0-9_-]+$/.test(id)) throw new HttpsError("invalid-argument", "Invalid record ID.");
  return id;
}

export async function member(tx: Transaction, request: Request) {
  requireDemo();
  if (!request.auth) throw new HttpsError("unauthenticated", "Please sign in.");
  const {uid, token} = request.auth;
  const ref = users.doc(uid);
  const data = (await tx.get(ref)).data();
  if (!data || !token.phone_number || data.phone !== token.phone_number ||
      data.uid !== uid || data.posyandu_id !== area || !roles.includes(data.role) ||
      token.role !== data.role || !["pending_activation", "active"].includes(data.account_status)) {
    throw denied();
  }
  const active = data.account_status === "active" && data.consent_accepted_at instanceof Timestamp;
  if (!active && data.account_status !== "pending_activation") throw denied();
  return {ref, uid, data, active};
}

export async function cadreActor(tx: Transaction, request: Request) {
  const actor = await member(tx, request);
  if (!actor.active || actor.data.role !== "cadre") throw denied();
  return {uid: actor.uid, name: actor.data.name as string, role: "cadre"};
}

export async function cadre(tx: Transaction, request: Request) {
  return (await cadreActor(tx, request)).uid;
}

export const getSession = onCall((request: Request) => db.runTransaction(async tx => {
  const {data, active, uid} = await member(tx, request);
  const {name, role, phone} = data;
  const verified = data.verification_status === "verified";
  const profile = {uid, name, role, phone, active, verified};
  if (!active || role === "nurse_simulated" || (role === "neighbor" && !verified)) {
    return {profile, elders: [], families: []};
  }
  let query = elders.where("posyandu_id", "==", area).where("active", "==", true);
  if (role !== "cadre") {
    query = query.where(role === "family" ? "assigned_caregiver_uid" : "assigned_volunteer_uid", "==", uid);
  }
  const today = jakartaDateKey();
  const seniors = (await tx.get(query)).docs;
  const ids = seniors.map(doc => doc.id);
  const histories = await readHistories(db, tx, ids, today);
  const complaints = await readComplaints(db, tx, ids);
  const contacts = new Map<string, string>();
  if (role === "cadre") {
    const links = new Set<string>();
    for (const doc of seniors) {
      const contact = doc.get("assigned_caregiver_uid") ?? doc.get("assigned_volunteer_uid");
      if (contact) links.add(contact);
    }
    if (links.size) {
      for (const user of await tx.getAll(...Array.from(links, id => users.doc(id)))) {
        const contact = user.data();
        if (contact?.posyandu_id === area && contact.account_status === "active" &&
            contact.consent_accepted_at instanceof Timestamp && contact.verification_status === "verified" &&
            ["family", "neighbor"].includes(contact.role)) contacts.set(user.id, contact.phone);
      }
    }
  }
  const rows = seniors.map(doc => {
    const item = doc.data();
    const basic = {id: doc.id, history: histories.get(doc.id) ?? [], full_name: item.full_name, age: item.age, address: item.address,
      latitude: item.lat_lng?.latitude ?? null, longitude: item.lat_lng?.longitude ?? null,
      lives_alone: item.lives_alone};
    return role !== "cadre" ? basic : {...basic, gender: item.gender,
      contact_phone: contacts.get(item.assigned_caregiver_uid ?? item.assigned_volunteer_uid) ?? null,
      family_linked: !!item.assigned_caregiver_uid};
  });
  const families = role !== "cadre" ? [] :
    (await tx.get(users.where("posyandu_id", "==", area).where("role", "==", "family"))).docs
      .filter(doc => ["pending_activation", "active"].includes(doc.get("account_status")))
      .map(doc => ({uid: doc.id, name: doc.get("name"), phone: doc.get("phone")}));
  if (role === "cadre") {
    const alerts = await readQueue(db, tx, new Set(rows.map(row => row.id)));
    return {profile, elders: rows, families, today, alerts, complaints, allow_demo: demoMode()};
  }
  const reminder = await tx.get(db.doc("demo_notifications/reminder_" + uid + "_" + today));
  return {profile, elders: rows, families, today, complaints, reminder: reminder.exists};
}));

export const activateMyAccount = onCall((request: Request) => db.runTransaction(async tx => {
  const account = await member(tx, request);
  if (request.data?.confirmed !== true || request.data?.consent !== true) {
    throw new HttpsError("failed-precondition", "Confirm your profile and consent first.");
  }
  if (!account.active) tx.update(account.ref, {
    account_status: "active", consent_accepted_at: FieldValue.serverTimestamp(),
  });
  return {active: true};
}));

export async function areaElder(tx: Transaction, id: string) {
  const doc = await tx.get(elders.doc(documentId(id)));
  if (!doc.exists || doc.get("active") !== true || doc.get("posyandu_id") !== area) throw denied();
  return doc;
}

async function attach(tx: Transaction, elderId: string, uid: string, relationship: string) {
  const elder = await areaElder(tx, elderId);
  if (elder.get("assigned_caregiver_uid")) {
    throw new HttpsError("already-exists", "This senior already has a linked family.");
  }
  tx.update(elder.ref, {assigned_caregiver_uid: uid, family_relationship: relationship,
    updated_at: FieldValue.serverTimestamp()});
}

export const linkFamily = onCall((request: Request) => db.runTransaction(async tx => {
  await cadre(tx, request);
  const family = await tx.get(users.doc(documentId(request.data?.uid)));
  if (!family.exists || family.get("role") !== "family" || family.get("posyandu_id") !== area ||
      !["active", "pending_activation"].includes(family.get("account_status"))) throw denied();
  await attach(tx, documentId(request.data.elder_id), family.id, field(request.data.relationship, "relationship", 40));
  return {linked: true};
}));

export const registerCaregiver = onCall(async (request: Request) => {
  await db.runTransaction(tx => cadre(tx, request));
  const {name, phone, role, elderId, relationship} = caregiverFields(request.data ?? {});
  const auth = getAuth();
  const user = await auth.getUserByPhoneNumber(phone).catch(async error => {
    if (error.code !== "auth/user-not-found") throw error;
    return auth.createUser({phoneNumber: phone}).catch(failure => {
      if (failure.code === "auth/phone-number-already-exists") throw duplicate();
      throw failure;
    });
  });
  if (user.disabled || user.customClaims?.role) throw duplicate();
  const ref = users.doc(user.uid);
  await db.runTransaction(async tx => {
    const createdBy = await cadre(tx, request);
    if ((await tx.get(ref)).exists) throw duplicate();
    if (elderId && relationship) await attach(tx, elderId, user.uid, relationship);
    tx.create(ref, {
      name, phone, role, uid: user.uid, posyandu_id: area,
      verification_status: role === "neighbor" ? "pending" : "verified",
      account_status: "pending_activation", consent_accepted_at: null, assigned_elder_count: 0,
      created_by_uid: createdBy, created_at: FieldValue.serverTimestamp(),
    });
  });
  await auth.setCustomUserClaims(user.uid, {role});
  return {registered: true};
});

export const saveElder = onCall((request: Request) => db.runTransaction(async tx => {
  const uid = await cadre(tx, request);
  const input = request.data ?? {};
  const fields = elderFields(input);
  const {latitude, longitude} = input;
  if (typeof latitude !== "number" || !Number.isFinite(latitude) || Math.abs(latitude) > 90 ||
      typeof longitude !== "number" || !Number.isFinite(longitude) || Math.abs(longitude) > 180) {
    throw new HttpsError("invalid-argument", "Enter valid map coordinates.");
  }
  const changes = {...fields, lat_lng: new GeoPoint(latitude, longitude), updated_at: FieldValue.serverTimestamp()};
  if (input.elder_id != null) {
    const elder = await areaElder(tx, documentId(input.elder_id));
    tx.update(elder.ref, changes);
    return {id: elder.id};
  }
  const ref = elders.doc();
  tx.create(ref, {...changes, elder_id: ref.id, active: true, posyandu_id: area, assigned_cadre_uid: uid,
    assigned_caregiver_uid: null, assigned_volunteer_uid: null, family_relationship: null});
  return {id: ref.id};
}));
