import {getFirestore} from "firebase-admin/firestore";
import {getAuth} from "firebase-admin/auth";
import {smsLogin} from "./sms";
import {zenzivaConfig} from "./zenziva";
import {messageCentralConfig} from "./messageCentral";
import {traccarConfig} from "./traccar";
import {adminApi, adminCredential} from "./admin";
import {startVps} from "./runtime";
import {apiServer, webOrigins} from "./http";
import {startClock} from "./clock";

async function main() {
  const port = Number(process.env.PORT ?? "8787");
  if (!Number.isInteger(port) || port < 1024 || port > 65535) throw new Error("Invalid port.");
  const origins = webOrigins(process.env.SIGAP_WEB_ORIGINS);
  startVps();
  // Load operations only AFTER the Firebase Admin default app is initialized.
  const {routes} = await import("./routes.js");
  const {pushDispatch} = await import("./push.js");
  const db = getFirestore();
  await db.doc("scheduler/sweep").get();
  const config = traccarConfig() ?? messageCentralConfig() ?? zenzivaConfig();
  const key = adminCredential();
  const server = apiServer(routes, origins, config && smsLogin(db, getAuth(), config),
    key && adminApi(db, getAuth(), key, config));
  server.listen(port, "127.0.0.1", () => {
    const stop = startClock(db, pushDispatch(db));
    console.log("SigapLansia listening on loopback", port);
    const shutdown = () => {
      stop();
      server.close(() => void db.terminate());
    };
    process.once("SIGTERM", shutdown);
    process.once("SIGINT", shutdown);
  });
}

main().catch((error: unknown) => {
  console.error("VPS startup failed. Check project, credentials, Firestore and configuration.", (error as {code?: string})?.code ?? "");
  process.exitCode = 1;
});
