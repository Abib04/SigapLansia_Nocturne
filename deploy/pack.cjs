// Build a small, reproducible file list. Never include the working tree,
// node_modules, emulator entry points, live configuration or private keys.
const fs = require('node:fs');
const path = require('node:path');
const {execFileSync} = require('node:child_process');
const {createHash} = require('node:crypto');
const root = path.resolve(__dirname, '..');
const out = path.join(root, 'build', 'vps');
const archive = path.join(out, 'sigaplansia-vps.tar.gz');
const files = [
  'functions/package.json', 'functions/package-lock.json',
  ...['server.env.example','pilot.env.example','sigaplansia.service',
    'sigaplansia.slice','sigaplansia-memory.conf','sigaplansia-otp.conf',
    'sigaplansia-pilot.service','nginx-acme.conf.example','nginx.conf.example',
    'firestore.vps.rules','configure_sms.py','configure_messagecentral.py','configure_traccar.py','configure_admin.py'].map(file=>'deploy/'+file),
  'docs/VPS.md',
  ...['domain','jobs/schedule','engines/cards','engines/complaintModel','engines/fcmRetryEngine','engines/caregiverPush',
    'engines/missedCheckEngine','engines/sevenDaySummary','callables/access','callables/alertFollowUp',
    'callables/checks','callables/complaints','callables/referrals','callables/volunteers',
    'vps/enrollment','vps/clock','vps/http','vps/provision','vps/push','vps/revision','vps/routes','vps/runtime','vps/server',
    'vps/sms','vps/zenziva','vps/messageCentral','vps/traccar','vps/smsEligibility','vps/admin']
    .map(file=>'functions/lib/'+file+'.js'),
];
for (const file of files) {
  const resolved = path.resolve(root,file);
  if (!fs.lstatSync(resolved).isFile() || !fs.realpathSync(resolved).startsWith(root+path.sep)) {
    throw new Error('Unexpected deployment file: '+file);
  }
  const content = fs.readFileSync(resolved,'utf8');
  if (/-----BEGIN [A-Z ]*PRIVATE KEY|AIza[\w-]{30,}|ghp_[a-zA-Z0-9]{22,}/.test(content)) {
    throw new Error('Check deployment file for credentials: '+file);
  }
}
fs.mkdirSync(out, {recursive:true});
execFileSync('tar',['-czf',archive,...files],{cwd:root});
const digest = createHash('sha256').update(fs.readFileSync(archive)).digest('hex');
fs.writeFileSync(archive+'.sha256',digest+'  '+path.basename(archive)+'\n');
console.log('Built',path.relative(root,archive),'with',files.length,'files.');
