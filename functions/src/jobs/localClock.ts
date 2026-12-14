import { spawn } from "node:child_process";
import { initializeApp } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";
import { demoProject, requireDemo } from "../domain";
import { dueJobs, runJob } from "./schedule";

requireDemo();
initializeApp({projectId: demoProject});
const db = getFirestore();
let lastMinute = -1;
async function tick() {
  const now = new Date();
  const minute = Math.floor(now.getTime() / 60000);
  if (lastMinute === minute) return;
  lastMinute = minute;
  for (const job of dueJobs(now)) {
    try {
      await runJob(db, job, now);
      console.log("Local simulated job completed", job, now.toISOString());
    } catch {
      console.error("Local simulated job failed", job);
    }
  }
}
const timer = setInterval(tick, 10000);
void tick();
if (process.argv.includes("--chrome")) {
  const flutter = spawn("flutter", ["run", "-d", "chrome", "-t", "lib/main_emulator.dart"], {
    cwd: "../app", stdio: "inherit", shell: process.platform === "win32",
  });
  flutter.on("exit", code => {
    clearInterval(timer);
    void db.terminate().finally(() => { process.exitCode = code ?? 1; });
  });
}
