const {createServer} = require("node:http");
const {spawn} = require("node:child_process");
const {createReadStream, statSync, mkdtempSync} = require("node:fs");
const path = require("node:path");
const {tmpdir} = require("node:os");
const {requireDemo} = require("../lib/domain");

requireDemo();
const root = path.resolve(__dirname, "../../app/build/browser_test");
const types = {".js":"text/javascript", ".html":"text/html", ".wasm":"application/wasm", ".json":"application/json"};
const chrome = process.env.CHROME_EXECUTABLE || "C:/Program Files/Google/Chrome/Application/chrome.exe";
let browser;
let finished = false;
function finish(success) {
  if (finished) return;
  finished = true;
  clearTimeout(timer);
  server.close();
  server.closeAllConnections();
  browser?.kill();
  process.exitCode = success ? 0 : 1;
}
const server = createServer((request, response) => {
  const route = new URL(request.url, "http://127.0.0.1").pathname;
  if (request.method === "POST" && route.startsWith("/_check/")) {
    const stage = route.slice(8);
    console.log("Chrome test:", stage);
    response.writeHead(204).end();
    if (stage === "pass" || stage.startsWith("failed-")) finish(stage === "pass");
    return;
  }
  const file = path.resolve(root, route === "/" ? "index.html" : "." + route);
  if (!file.startsWith(root + path.sep) || !statSync(file, {throwIfNoEntry: false})?.isFile()) {
    response.writeHead(404).end();
    return;
  }
  response.setHeader("Content-Type", types[path.extname(file)] || "application/octet-stream");
  createReadStream(file).pipe(response);
});
const timer = setTimeout(() => {
  console.error("Browser check timed out.");
  finish(false);
}, 110000);
server.listen(0, "127.0.0.1", () => {
  const profile = mkdtempSync(path.join(tmpdir(), "sigaplansia-test-"));
  browser = spawn(chrome, ["--headless", "--no-first-run", "--disable-background-networking",
    "--user-data-dir=" + profile, "http://127.0.0.1:" + server.address().port + "/"],
    {windowsHide: true, stdio: ["ignore", "ignore", "ignore"]});
  browser.on("error", () => finish(false));
  browser.on("exit", () => finish(false));
});
