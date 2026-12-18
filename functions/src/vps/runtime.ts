import {cert, getApp, initializeApp} from "firebase-admin/app";
import {readFileSync} from "node:fs";
import {isAbsolute} from "node:path";
import {requireDemo} from "../domain";

export const project = "sigaplansia-e50f2";
const testProject = "demo-sigaplansia-vps";
let initializedProject: string | undefined;

// Only the VPS entry point can opt into this runtime. Never relax requireDemo
// for fixtures, reset, manual sweeps, or the existing Functions entry point.
export function startVps(test = false) {
  const env = process.env;
  let credential;
  if (test) {
    if (env.GCLOUD_PROJECT !== testProject ||
        env.FIREBASE_AUTH_EMULATOR_HOST !== "127.0.0.1:19199" ||
        env.FIRESTORE_EMULATOR_HOST !== "127.0.0.1:18080") {
      throw new Error("The isolated VPS test emulators are required.");
    }
  } else {
    const file = env.GOOGLE_APPLICATION_CREDENTIALS;
    if (env.GCLOUD_PROJECT !== project || env.DEMO_MODE || env.FUNCTIONS_EMULATOR ||
        Object.keys(env).some(key => key.endsWith("_EMULATOR_HOST")) ||
        !file || !isAbsolute(file)) {
      throw new Error("Invalid VPS project, credentials path or emulator configuration.");
    }
    const account = JSON.parse(readFileSync(file, "utf8"));
    if (account.project_id !== project || account.type !== "service_account") {
      throw new Error("The service account must belong to the SigapLansia project.");
    }
    // Sign custom tokens locally with the existing systemd credential.
    // No network IAM signing permission or client-side key is required.
    if (env.SIGAP_ZENZIVA_SMS === "1" || env.SIGAP_MESSAGECENTRAL_SMS === "1" ||
        env.SIGAP_TRACCAR_SMS === "1") credential = cert(account);
  }
  const projectId = test ? testProject : project;
  initializeApp(credential ? {projectId, credential} : {projectId});
  initializedProject = projectId;
}

export function isVps() {
  return initializedProject !== undefined && getApp().options.projectId === initializedProject;
}

export function requireBackend() {
  if (!isVps()) requireDemo();
}
