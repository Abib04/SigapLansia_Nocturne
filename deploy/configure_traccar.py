"""Stage the Traccar token privately, then switch a VerifyNow installation."""
import fcntl
from getpass import getpass, GetPassWarning
import json
import os
from pathlib import Path
import re
import signal
import sys
import warnings

HERE = Path(__file__).resolve().parent
if HERE.stat().st_uid or HERE.stat().st_mode & 0o022:
    sys.exit("Gunakan direktori instalasi milik root.")
sys.path.insert(0, str(HERE))
from configure_messagecentral import CREDENTIAL, UNIT, DROP_IN, restart, write_private

FILE = CREDENTIAL.with_name("traccar.json")
CONFIG = UNIT.with_name("traccar.conf")
SERVICE = ("[Service]\nEnvironment=SIGAP_TRACCAR_SMS=1\n"
           "LoadCredential=traccar.json:/etc/sigaplansia/traccar.json\n")


def main(action):
    if os.geteuid() or action not in ("stage", "activate", "rollback"):
        sys.exit("Gunakan sudo dengan stage, activate atau rollback.")
    os.umask(0o077)
    warnings.simplefilter("error", GetPassWarning)
    lock = open("/run/sigaplansia-verify.lock", "a")
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    for path in [CREDENTIAL.parent, UNIT.parent, CREDENTIAL, UNIT, FILE, CONFIG]:
        if path.is_symlink() or (path.exists() and
                (path.stat().st_uid or path.stat().st_mode & (0o022 if path == UNIT.parent else 0o077))):
            sys.exit("Periksa izin konfigurasi.")
    active = CONFIG.exists()
    if (UNIT.with_name("zenziva.conf").exists() or active == UNIT.exists() or
            (CONFIG.read_text() != SERVICE if active else UNIT.read_text() != DROP_IN)):
        sys.exit("Konfigurasi penyedia SMS berubah.")
    if action == "stage":
        if active or not sys.stdin.isatty() or not sys.stdout.isatty():
            sys.exit("Gunakan terminal privat sebelum aktivasi.")
        print("SigapLansia | Azure | Traccar Cloud untuk uji tim")
        print("Gunakan token Cloud Service yang BARU. Isian disembunyikan. Ctrl+C untuk batal.")
        token = getpass("1. Token Cloud Service: ").strip()
        if not re.fullmatch(r"[A-Za-z0-9_-]{8,64}:[A-Za-z0-9_-]{64,4000}", token):
            sys.exit("Format token tidak cocok. Salin seluruh token Cloud Service.")
        print("Nomor dan kode akan melewati Traccar dan HP pengirim. Tarif SMS SIM berlaku.")
        if getpass("2. Ketik SIMPAN lalu Enter untuk menyimpan di Azure: ").strip() != "SIMPAN":
            sys.exit("Dibatalkan.")
        old = json.loads(CREDENTIAL.read_bytes())
        data = {key: old[key] for key in ("secret", "phones", "dailyLimit")}
        write_private(FILE, json.dumps(dict(data, cloudToken=token)).encode())
        print("Tersimpan. Belum diaktifkan. Tidak ada SMS terkirim.")
        return
    if active != (action == "rollback"):
        sys.exit("Penyedia tujuan sudah aktif.")
    if not active:
        if not Path("/opt/sigaplansia/current/functions/lib/vps/traccar.js").is_file():
            sys.exit("Rilis Traccar belum terpasang.")
        before, after = json.loads(CREDENTIAL.read_bytes()), json.loads(FILE.read_bytes())
        if any(before[k] != after[k] for k in ("secret", "phones", "dailyLimit")):
            sys.exit("Konfigurasi berubah. Ulangi stage.")
    for sig in (signal.SIGHUP, signal.SIGINT):
        signal.signal(sig, signal.SIG_IGN)
    source, target = (CONFIG, UNIT) if active else (UNIT, CONFIG)
    backup = source.read_bytes()
    try:
        write_private(target, (DROP_IN if active else SERVICE).encode())
        source.unlink()
        restart(True)
    except Exception:
        write_private(source, backup)
        target.unlink(missing_ok=True)
        restart(True)
        sys.exit("Penyedia sebelumnya dipulihkan.")
    print("Layanan aktif. Pemeriksaan API tanpa SMS berhasil.")


if __name__ == "__main__":
    try:
        main(sys.argv[1])
    except (EOFError, KeyboardInterrupt):
        sys.exit("Dibatalkan.")
    except Exception:
        sys.exit("Gagal. Periksa status layanan dan berkas konfigurasi secara privat.")
