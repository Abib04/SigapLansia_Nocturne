import {readFileSync} from "node:fs";
import {isAbsolute, join} from "node:path";
import type {SmsConfig} from "./sms";

const invalid = () => new Error("Invalid Traccar Cloud configuration.");
const mobile = /^\+628[1-9]\d{7,10}$/;
const firstSimSlot = 0; // Traccar numbers SIM slots from zero.

export function loadTraccarConfig(raw: unknown, post = fetch): SmsConfig {
  if (!raw || typeof raw !== "object") throw invalid();
  const {secret, phones, dailyLimit, cloudToken} = raw as Record<string, unknown>;
  if (typeof cloudToken !== "string" || !/^[\w-]{8,64}:[\w-]{64,4000}$/.test(cloudToken) ||
      typeof secret !== "string" || !/^[0-9a-f]{64}$/.test(secret) ||
      typeof dailyLimit !== "number" || !Number.isInteger(dailyLimit) || dailyLimit < 1 || dailyLimit > 10 ||
      !Array.isArray(phones) || phones.length < 1 || phones.length > 10 ||
      !phones.every(p => typeof p === "string" && mobile.test(p) && !/^\+628100000010[1-4]$/.test(p))) {
    throw invalid();
  }
  return {
    provider: "traccar", secret: Buffer.from(secret, "hex"), recipients: new Set(phones), dailyLimit,
    async send(phone, code) {
      if (!mobile.test(phone) || !/^\d{6}$/.test(code)) throw invalid();
      try {
        // The cloud token is the complete Authorization value. No redirects,
        // automatic retries or fallback carrier. Success means accepted only.
        const response = await post("https://www.traccar.org/sms/", {
          method: "POST", redirect: "error", cache: "no-store", signal: AbortSignal.timeout(10_000),
          headers: {Authorization: cloudToken, "Content-Type": "application/json"},
          body: JSON.stringify({to: phone, slot: firstSimSlot, message:
            "Kode masuk SigapLansia: " + code + ". Berlaku 5 menit. Jangan bagikan kode ini kepada siapa pun."}),
        });
        await response.body?.cancel();
        if (!response.ok || response.redirected) throw invalid();
      } catch {
        throw new Error("Traccar did not confirm SMS submission.");
      }
    },
  };
}

export function traccarConfig(): SmsConfig | undefined {
  const env = process.env;
  if (!env.SIGAP_TRACCAR_SMS) return undefined;
  const dir = env.CREDENTIALS_DIRECTORY;
  if (env.SIGAP_TRACCAR_SMS !== "1" || env.SIGAP_MESSAGECENTRAL_SMS ||
      env.SIGAP_ZENZIVA_SMS || !dir || !isAbsolute(dir)) throw invalid();
  try {
    const settings = JSON.parse(readFileSync(join(dir, "traccar.json"), "utf8"));
    const limit = env.SIGAP_TRACCAR_DAILY_LIMIT;
    if (limit !== undefined) {
      if (!/^(?:[1-9]|10)$/.test(limit)) throw invalid();
      settings.dailyLimit = Number(limit);
    }
    return loadTraccarConfig(settings);
  } catch {
    throw invalid();
  }
}
