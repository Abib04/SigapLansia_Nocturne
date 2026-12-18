import {createHmac, randomBytes, randomInt, timingSafeEqual} from "node:crypto";
import type {Auth, DecodedIdToken} from "firebase-admin/auth";
import type {Firestore} from "firebase-admin/firestore";
import {HttpsError} from "firebase-functions/v2/https";
import {phoneNumber} from "../domain";
import {allowedAccount, managedRole} from "./smsEligibility";
import {jakartaDateKey} from "../engines/sevenDaySummary";

type Input = Record<string, unknown>;
export type OtpService = {
  start(phone: string): Promise<{verificationId: string; ttlMs: number}>;
  validate(phone: string, verificationId: string, code: string): Promise<boolean>;
};
export type SmsConfig = {
  secret: Buffer;
  recipients: ReadonlySet<string>;
  dailyLimit: number;
} & ({send: (phone: string, code: string) => Promise<void>; service?: never; provider?: "traccar"} |
  {service: OtpService; send?: never; provider?: never});

// Member eligibility is independent of who generates and validates the code.
export function allowsMembers(config: SmsConfig) {
  return !!config.service || config.provider === "traccar";
}
const invalid = () => new HttpsError("invalid-argument", "Check the verification details.");
const unavailable = () => new HttpsError("unavailable", "SMS delivery unavailable.");
const wrongCode = () => new HttpsError("invalid-argument", "Code invalid or expired.");
const limited = (reason: "team_daily" | "phone_daily" | "cooldown") =>
  new HttpsError("resource-exhausted", "Please wait before requesting a new code.", {reason});
const expiresIn = 5 * 60_000;
const attempts = 5;
const digestMatches = (known: string, candidate: unknown) =>
  typeof candidate === "string" && /^[0-9a-f]{64}$/.test(candidate) &&
    timingSafeEqual(Buffer.from(known, "hex"), Buffer.from(candidate, "hex"));

// One document per approved number, one rolling budget per project.
// No raw phone, code, Firebase token or provider response is written here.
export function smsLogin(db: Firestore, auth: Auth, config: SmsConfig, now = Date.now) {
  const hash = (...parts: string[]) =>
    createHmac("sha256", config.secret).update(JSON.stringify(parts)).digest("hex");
  const budget = db.doc("sms_gate/budget");
  const provider = config.provider ?? (config.service ? "verifynow" : "zenziva");
  const slot = (phone: string) => db.doc("sms_gate/" + hash("slot", phone));
  const recipient = async (data: Input) => {
    const phone = phoneNumber(data.phone);
    if (allowsMembers(config)) {
      const account = await allowedAccount(db, auth, phone, config.recipients);
      return {phone, boundUid: account?.uid ?? null};
    }
    if (!config.recipients.has(phone)) {
      throw new HttpsError("failed-precondition", "SMS is restricted to team test numbers.");
    }
    return {phone, boundUid: null};
  };

  async function request(data: Input, disconnected = () => false) {
    // Older clients consent to a different carrier. Never forward their data.
    const sim = provider === "traccar";
    if (Object.keys(data).length !== (sim ? 3 : 2) || data.consent !== true ||
        (sim && data.provider !== provider)) throw invalid();
    const {phone, boundUid} = await recipient(data);
    if (disconnected()) throw unavailable();
    const ref = slot(phone);
    const challenge = randomBytes(24).toString("base64url");
    const code = config.service ? "" : randomInt(1_000_000).toString().padStart(6, "0");
    // Reserve BEFORE contacting the carrier. A timeout can still be billable.
    // The network call must never run inside a retryable transaction.
    await db.runTransaction(async tx => {
      const [last, total] = await tx.getAll(ref, budget);
      const time = now();
      const day = jakartaDateKey(new Date(time));
      const used = total.get("day") === day ? total.get("used") : 0;
      const sent = last.get("day") === day ? last.get("sent") : 0;
      if (disconnected()) throw unavailable();
      if (used >= config.dailyLimit) throw limited("team_daily");
      if (sent >= (sim ? 5 : 3)) throw limited("phone_daily");
      if (time < last.get("next")) throw limited("cooldown");
      tx.set(budget, {day, used: used + 1});
      tx.set(ref, {day, sent: sent + 1, next: time + 60_000, challenge, boundUid, provider,
        remaining: attempts, expires: time + expiresIn, state: "sending"});
    });
    // A client may have left while Firestore committed the reservation.
    if (disconnected()) throw unavailable();
    const started = now();
    let delivery;
    try {
      if (config.service) {
        const {verificationId, ttlMs} = await config.service.start(phone);
        delivery = {verificationId, expires: started + Math.min(ttlMs, expiresIn)};
      } else {
        await config.send(phone, code);
        delivery = {proof: hash("otp", phone, challenge, code)};
      }
    } catch {
      // Never pass carrier errors (including URLs, message bodies and keys) to logs.
      throw unavailable();
    }
    await db.runTransaction(async tx => {
      const ticket = await tx.get(ref);
      if (ticket.get("challenge") !== challenge || ticket.get("expires") <= now() ||
          (delivery.expires ?? Infinity) <= now()) throw unavailable();
      tx.update(ref, {...delivery, state: "sent"});
    });
    return {challenge};
  }

  async function verify(data: Input) {
    const {challenge, code} = data;
    if (Object.keys(data).length !== 3 || typeof challenge !== "string" ||
        !/^[\w-]{32}$/.test(challenge) || typeof code !== "string" || !/^\d{6}$/.test(code)) throw invalid();
    const {phone, boundUid} = await recipient(data);
    const ref = slot(phone);
    const decision = await db.runTransaction(async tx => {
      const ticket = (await tx.get(ref)).data();
      if (!ticket || ticket.state !== "sent" || ticket.challenge !== challenge || ticket.boundUid !== boundUid ||
          ticket.provider !== provider || ticket.expires <= now() || ticket.remaining < 1) return false;
      if (config.service) {
        if (typeof ticket.verificationId !== "string") return false;
        // Claim the attempt before contacting VerifyNow. Concurrent submissions
        // must not both consume the same provider code.
        tx.update(ref, {state: "verifying", remaining: ticket.remaining - 1});
        return ticket.verificationId as string;
      }
      const correct = digestMatches(hash("otp", phone, challenge, code), ticket.proof);
      // Commit bad attempts too. Throwing inside this transaction would roll them back.
      if (correct || ticket.remaining === 1) {
        tx.set(ref, {day: ticket.day, sent: ticket.sent, next: ticket.next, state: "closed"});
      } else {
        tx.update(ref, {remaining: ticket.remaining - 1});
      }
      return correct;
    });
    if (!decision) throw wrongCode();
    if (typeof decision === "string") {
      if (!config.service) throw wrongCode();
      let accepted: boolean | undefined;
      try {
        accepted = await config.service.validate(phone, decision, code);
      } catch {
        // An ambiguous provider failure must not mint a Firebase token.
      }
      const valid = await db.runTransaction(async tx => {
        const ticket = (await tx.get(ref)).data();
        if (!ticket || ticket.state !== "verifying" || ticket.challenge !== challenge ||
            ticket.verificationId !== decision) return false;
        const expired = ticket.expires <= now();
        if (accepted || expired || ticket.remaining < 1) {
          tx.set(ref, {day: ticket.day, sent: ticket.sent, next: ticket.next, state: "closed"});
        } else {
          tx.update(ref, {state: "sent"});
        }
        return accepted === true && !expired;
      });
      if (accepted === undefined) throw unavailable();
      if (!valid) throw wrongCode();
    }

    // Keep the existing UID and role. Enrollment remains the only way to
    // create a Posyandu or link a member to an existing one.
    const existing = allowsMembers(config) ? await allowedAccount(db, auth, phone, config.recipients) : null;
    if (boundUid && existing?.uid !== boundUid) throw wrongCode();
    const user = existing ?? await auth.getUserByPhoneNumber(phone).catch(async error => {
      if (error.code !== "auth/user-not-found") throw error;
      return auth.createUser({phoneNumber: phone}).catch(async failure => {
        if (failure.code !== "auth/phone-number-already-exists") throw failure;
        return auth.getUserByPhoneNumber(phone);
      });
    });
    if (user.disabled || user.phoneNumber !== phone) throw wrongCode();
    const token = await auth.createCustomToken(user.uid, {sigap_sms: hash("grant", user.uid, phone)});
    return {token};
  }

  // Only accept a custom sign-in bound by this server to the same Firebase
  // UID and number. A generic custom token is not proof of SMS verification.
  function accepts(token: DecodedIdToken) {
    const phone = token.phone_number;
    return token.firebase?.sign_in_provider === "custom" && !!phone &&
      (config.recipients.has(phone) || (allowsMembers(config) && managedRole(token.role))) &&
      digestMatches(hash("grant", token.uid, phone), token.sigap_sms);
  }

  return {request, verify, accepts};
}

export type SmsLogin = ReturnType<typeof smsLogin>;
