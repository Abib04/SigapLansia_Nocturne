import {readFileSync} from "node:fs";
import {isAbsolute, join} from "node:path";
import type {OtpService, SmsConfig} from "./sms";

const endpoint = "https://cpaas.messagecentral.com/verification/v3/";
const invalid = () => new Error("Invalid VerifyNow configuration.");
const failed = () => new Error("VerifyNow request not confirmed.");
const mobile = /^\+628[1-9]\d{7,10}$/;
const id = /^[A-Za-z0-9_-]{1,128}$/;
const rejection = new Set(["505", "700", "702", "703", "705", "800"]);
type Payload = Record<string, unknown>;
const success = (value: unknown) => value === "200" || value === 200;

export function verifyNow(authToken: string, send = fetch): OtpService {
  // The v3 API requires query parameters even on POST. Never log the URL,
  // headers, provider exceptions or raw responses. Do not follow redirects.
  async function call(action: "send" | "validateOtp", params: Record<string, string>, phone: string) {
    try {
      if (!mobile.test(phone)) throw failed();
      const url = new URL(action, endpoint);
      url.search = new URLSearchParams(params).toString();
      const response = await send(url, {
        method: action === "send" ? "POST" : "GET",
        headers: {authToken, Accept: "application/json"},
        signal: AbortSignal.timeout(10_000), redirect: "error", cache: "no-store",
      });
      const result = await response.json() as Payload;
      const data = result.data as Payload | undefined;
      if (action === "validateOtp" && (response.ok || response.status === 400) &&
          [result.responseCode, data?.responseCode].some(code => rejection.has(String(code)))) {
        return null;
      }
      if (response.status !== 200 || !success(result.responseCode) || !data ||
          !success(data.responseCode) || data.errorMessage) throw failed();
      const ref = data.verificationId;
      if (!(typeof ref === "string" && id.test(ref)) &&
          !(typeof ref === "number" && Number.isSafeInteger(ref) && ref > 0)) throw failed();
      if (data.mobileNumber != null) {
        const number = String(data.mobileNumber).replace(/^(?:\+?62|0)?(?=8)/, "+62");
        if (number !== phone) throw failed();
      }
      return {verificationId: String(ref), status: data.verificationStatus, timeout: data.timeout};
    } catch {
      throw failed();
    }
  }
  return {
    async start(phone) {
      const result = await call("send", {countryCode: "62", flowType: "SMS",
        mobileNumber: phone.slice(3), otpLength: "6"}, phone);
      if (!result) throw failed();
      const ttl = Number(result.timeout ?? 60);
      if (!Number.isSafeInteger(ttl) || ttl <= 0) throw failed();
      return {verificationId: result.verificationId, ttlMs: Math.min(ttl, 300) * 1000};
    },
    async validate(phone, verificationId, code) {
      if (!id.test(verificationId) || !/^\d{6}$/.test(code)) return false;
      const result = await call("validateOtp", {verificationId, code}, phone);
      return result?.status === "VERIFICATION_COMPLETED" && result.verificationId === verificationId;
    },
  };
}

export function loadMessageCentralConfig(raw: unknown): SmsConfig {
  if (!raw || typeof raw !== "object") throw invalid();
  const {authToken, secret, phones, dailyLimit} = raw as Payload;
  if (typeof authToken !== "string" || !/^[A-Za-z0-9._~+/=-]{24,4096}$/.test(authToken) ||
      typeof secret !== "string" || !/^[0-9a-f]{64}$/.test(secret) ||
      typeof dailyLimit !== "number" || !Number.isInteger(dailyLimit) || dailyLimit < 1 || dailyLimit > 10 ||
      !Array.isArray(phones) || phones.length < 1 || phones.length > 10 ||
      !phones.every(p => typeof p === "string" && mobile.test(p) && !/^\+628100000010[1-4]$/.test(p))) {
    throw invalid();
  }
  return {secret: Buffer.from(secret, "hex"), recipients: new Set(phones), dailyLimit,
    service: verifyNow(authToken)};
}

export function messageCentralConfig(): SmsConfig | undefined {
  const env = process.env;
  if (!env.SIGAP_MESSAGECENTRAL_SMS) return undefined;
  const dir = env.CREDENTIALS_DIRECTORY;
  if (env.SIGAP_MESSAGECENTRAL_SMS !== "1" || env.SIGAP_ZENZIVA_SMS || !dir || !isAbsolute(dir)) throw invalid();
  try {
    return loadMessageCentralConfig(JSON.parse(readFileSync(join(dir, "messagecentral.json"), "utf8")));
  } catch {
    throw invalid();
  }
}
