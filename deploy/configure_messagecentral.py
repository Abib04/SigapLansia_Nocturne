"""Configure VerifyNow on the SigapLansia host from a private interactive TTY."""
import fcntl
from getpass import getpass, GetPassWarning
import json
import os
from pathlib import Path
import re
import secrets
import signal
import subprocess
import sys
import tempfile
import time
from urllib.error import HTTPError
from urllib.request import build_opener, ProxyHandler, Request
import warnings

CREDENTIAL = Path("/etc/sigaplansia/messagecentral.json")
UNIT = Path("/etc/systemd/system/sigaplansia.service.d/messagecentral.conf")
DROP_IN = ("[Service]\nEnvironment=SIGAP_MESSAGECENTRAL_SMS=1\n"
           "LoadCredential=messagecentral.json:/etc/sigaplansia/messagecentral.json\n")


def numbers(raw):
    phones = []
    for item in raw.split(","):
        phone = re.sub(r"^(?:\+?62|0)?(?=8)", "+62", re.sub(r"[\s()-]", "", item))
        if not re.fullmatch(r"\+628[1-9][0-9]{7,10}", phone) or re.fullmatch(r"\+628100000010[1-4]", phone):
            raise ValueError()
        if phone not in phones:
            phones.append(phone)
    if not 1 <= len(phones) <= 10:
        raise ValueError()
    return phones


def write_private(file, data):
    with tempfile.NamedTemporaryFile(dir=file.parent, delete=False) as output:
        try:
            output.write(data)
            output.flush()
            os.fsync(output.fileno())
            os.replace(output.name, file)
        finally:
            Path(output.name).unlink(missing_ok=True)


def restart(enabled):
    for args in (["daemon-reload"], ["restart", "sigaplansia.service"]):
        subprocess.run(["/usr/bin/systemctl", *args], check=True, timeout=60)
    http = build_opener(ProxyHandler({}))
    origin = "http://127.0.0.1:8787"
    for _ in range(30):
        try:
            with http.open(origin + "/healthz", timeout=2) as response:
                if json.load(response) != {"ok": True}:
                    raise RuntimeError()
            # Empty request fails before Firestore or SMS dispatch.
            request = Request(origin + "/v1/requestSms", data=b'{"data":{}}',
                              headers={"Content-Type": "application/json"})
            with http.open(request, timeout=2):
                raise RuntimeError()
        except HTTPError as error:
            if error.code == (400 if enabled else 404) and error.url.endswith("/v1/requestSms"):
                return
            raise RuntimeError() from None
        except OSError:
            time.sleep(1)
    raise RuntimeError()


def configure():
    if os.geteuid() or not sys.stdin.isatty() or not sys.stdout.isatty():
        sys.exit("Gunakan terminal privat administrator.")
    os.umask(0o077)
    warnings.simplefilter("error", GetPassWarning)
    if UNIT.with_name("zenziva.conf").exists():
        sys.exit("Nonaktifkan penyedia SMS sebelumnya terlebih dahulu.")
    if CREDENTIAL.parent.stat().st_uid or CREDENTIAL.parent.stat().st_mode & 0o077:
        sys.exit("Periksa izin direktori kredensial.")
    lock = open("/run/sigaplansia-verify.lock", "a")
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    if UNIT.is_symlink() or CREDENTIAL.is_symlink() or UNIT.exists() != CREDENTIAL.exists():
        sys.exit("Konfigurasi belum konsisten. Periksa server.")
    old = CREDENTIAL.read_bytes() if CREDENTIAL.exists() else None
    previous = json.loads(old) if old else {}
    if old and UNIT.read_text() != DROP_IN:
        sys.exit("Pengaturan systemd telah berubah. Periksa server.")
    print("\nSigapLansia | Azure | Message Central VerifyNow")
    print("Isian disembunyikan. Tempel satu nilai lalu tekan Enter. Ctrl+C untuk batal.")
    if old:
        print("Tekan Enter pada isian kosong untuk mempertahankan nilai lama.")
    token = getpass("1. Token Autentikasi lengkap (bukan ID Pelanggan): ").strip() or previous.get("authToken", "")
    if not re.fullmatch(r"[A-Za-z0-9._~+/=-]{24,4096}", token):
        sys.exit("Token kosong, disamarkan atau tidak lengkap. Salin token asli dari panel.")
    raw = getpass("2. Nomor HP yang diizinkan (08... atau +628..., pisahkan dengan koma): ").strip()
    phones = previous["phones"] if not raw and old else numbers(raw)
    print(f"{len(phones)} nomor diizinkan. Batas 5 permintaan per hari WIB, 3 per nomor.")
    print("Token disimpan khusus di Azure. Aktivasi tidak mengirim SMS.")
    print("Permintaan OTP dari aplikasi dapat memotong kredit Message Central.")
    if getpass("3. Ketik AKTIF dan tekan Enter untuk menyimpan dan memulai ulang API: ").strip() != "AKTIF":
        sys.exit("Dibatalkan. Tidak ada perubahan.")
    config = dict(authToken=token, phones=phones, dailyLimit=5,
                  secret=previous.get("secret") or secrets.token_hex(32))
    # Complete the health check or roll back even if the SSH window closes.
    for sig in (signal.SIGHUP, signal.SIGINT):
        signal.signal(sig, signal.SIG_IGN)
    UNIT.parent.mkdir(mode=0o755, exist_ok=True)
    if UNIT.parent.is_symlink() or UNIT.parent.stat().st_uid or UNIT.parent.stat().st_mode & 0o022:
        sys.exit("Periksa izin direktori systemd.")
    try:
        write_private(CREDENTIAL, json.dumps(config).encode())
        if not old:
            write_private(UNIT, DROP_IN.encode())
        restart(True)
    except Exception:
        if old:
            write_private(CREDENTIAL, old)
        else:
            UNIT.unlink(missing_ok=True)
            CREDENTIAL.unlink(missing_ok=True)
        restart(bool(old))
        sys.exit("Perubahan dibatalkan. API kembali ke pengaturan sebelumnya.")
    print("API aktif. Token belum diuji dengan SMS. Coba dari APK build 8.")


if __name__ == "__main__":
    try:
        configure()
    except (EOFError, KeyboardInterrupt):
        sys.exit("Dibatalkan.")
    except ValueError:
        sys.exit("Periksa nomor HP dan konfigurasi. Gunakan nomor Indonesia asli yang diizinkan.")
    except Exception:
        sys.exit("Aktivasi gagal. Periksa layanan SigapLansia tanpa membagikan rahasia.")
