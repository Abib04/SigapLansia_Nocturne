import {readFileSync} from "node:fs";
import {isAbsolute, join} from "node:path";
import type {SmsConfig} from "./sms";

// No caller-controlled destination, redirects, query strings or retry on
// ambiguous responses. The SMS body must never include profile information.
const endpoint = "https://console.zenziva.net/masking/api/sendOTP/";
const badConfig = () => new Error("Invalid SMS credential or team limits.");
type SmsFailure = "auth" | "key" | "access" | "limit" | "balance" | "sender" | "phone" | "rejected" | "uncertain";

// Only the operator's terminal needs a reason. Never attach the provider's
// text, URL, credentials or message body to an error returned by the adapter.
export class ZenzivaFailure extends Error {
  constructor(readonly reason: SmsFailure) {
    super("SMS submission not confirmed.");
  }
}

function failureReason(result: Record<string, unknown>): SmsFailure {
  if (result.status == null || result.status === 1 || result.status === "1") return "uncertain";
  const words = [result.text, result.message, result.error, result.description, result.reason]
    .filter(value => typeof value === "string").join(" ").toLowerCase();
  if (/whitelist|allowlist|ip address|alamat ip|permission|akses|izin|forbidden/.test(words)) return "access";
  if (/saldo|balance|credit|kuota|kredit/.test(words)) return "balance";
  if (/sender|masking|belum aktif|not active|inactive|registrasi/.test(words)) return "sender";
  if (/nomor|recipient|destination|phone number/.test(words)) return "phone";
  // A mere mention of a key does not mean the key is invalid.
  if (/user.?key|api.?key|pass.?key/.test(words) &&
      /invalid|incorrect|wrong|salah|tidak (valid|sesuai|ditemukan)|not (valid|found)/.test(words)) return "key";
  return "rejected";
}

export function zenzivaSender(userkey: string, passkey: string, send = fetch): NonNullable<SmsConfig["send"]> {
  return async (phone, code) => {
    if (!/^\+628[1-9]\d{7,10}$/.test(phone) || !/^\d{6}$/.test(code)) throw new ZenzivaFailure("rejected");
    // The Console balance check uses GET. The SMS OTP API takes the same
    // key pair as URL-encoded form fields in the POST body only.
    const body = new URLSearchParams({
      userkey, passkey, to: "0" + phone.slice(3),
      message: "Kode verifikasi SigapLansia: " + code +
        ". Berlaku 5 menit. Jangan berikan kode ini kepada siapa pun.",
    });
    try {
      const response = await send(endpoint, {method: "POST", body, redirect: "error",
        headers: {"Content-Type": "application/x-www-form-urlencoded", Accept: "application/json"},
        signal: AbortSignal.timeout(10_000)});
      if (!response.ok) {
        if (response.status === 401) throw new ZenzivaFailure("auth");
        if (response.status === 403) throw new ZenzivaFailure("access");
        if (response.status === 429) throw new ZenzivaFailure("limit");
        throw new ZenzivaFailure(response.status >= 400 && response.status < 500 ? "rejected" : "uncertain");
      }
      const result = await response.json() as Record<string, unknown>;
      if (!result || typeof result !== "object") throw new ZenzivaFailure("uncertain");
      if (result.status !== "1" && result.status !== 1) throw new ZenzivaFailure(failureReason(result));
      const id = result.messageId;
      const validId = (typeof id === "string" && id.trim() !== "") ||
        (typeof id === "number" && Number.isSafeInteger(id) && id > 0);
      const recipient = result.to == null ? phone : String(result.to).replace(/^(?:0|62)(?=8)/, "+62");
      if (!validId || recipient !== phone) {
        throw new ZenzivaFailure("uncertain");
      }
    } catch (error) {
      if (error instanceof ZenzivaFailure) throw error;
      throw new ZenzivaFailure("uncertain");
    }
  };
}

export function loadSmsConfig(value: unknown): SmsConfig {
  if (!value || typeof value !== "object") throw badConfig();
  const {userkey, passkey, secret, phones, dailyLimit} = value as Record<string, unknown>;
  const key = (k: unknown): k is string => typeof k === "string" && /^[!-~]{1,256}$/.test(k);
  if (!key(userkey) || !key(passkey) || typeof secret !== "string" || !/^[0-9a-f]{64}$/.test(secret) ||
      typeof dailyLimit !== "number" || !Number.isInteger(dailyLimit) || dailyLimit < 1 || dailyLimit > 10 ||
      !Array.isArray(phones) || phones.length < 1 || phones.length > 10 ||
      !phones.every(p => typeof p === "string" && /^\+628[1-9]\d{7,10}$/.test(p) &&
        !/^\+628100000010[1-4]$/.test(p))) throw badConfig();
  return {secret: Buffer.from(secret, "hex"), recipients: new Set(phones),
    dailyLimit, send: zenzivaSender(userkey, passkey)};
}

export function zenzivaConfig(): SmsConfig | undefined {
  if (!process.env.SIGAP_ZENZIVA_SMS) return undefined;
  const dir = process.env.CREDENTIALS_DIRECTORY;
  if (process.env.SIGAP_ZENZIVA_SMS !== "1" || !dir || !isAbsolute(dir)) throw badConfig();
  try {
    return loadSmsConfig(JSON.parse(readFileSync(join(dir, "zenziva.json"), "utf8")));
  } catch {
    throw badConfig();
  }
}
