"""Create or rotate the owner's web password in a trusted Azure terminal."""
import fcntl
import getpass
import hashlib
import hmac
import json
import os
from pathlib import Path
import secrets
import signal
import subprocess
import sys
import tempfile
import time
from urllib.request import Request, ProxyHandler, build_opener
import warnings

KEY = Path("/etc/sigaplansia/web-admin.json")
UNIT = Path("/etc/systemd/system/sigaplansia.service.d/web-admin.conf")
DROP = (b"[Service]\nEnvironment=SIGAP_ADMIN=1\n"
        b"LoadCredential=web-admin.json:/etc/sigaplansia/web-admin.json\n")


def write(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as stream:
        try:
            stream.write(data)
            stream.flush()
            os.fsync(stream.fileno())
            os.replace(stream.name, path)
        finally:
            Path(stream.name).unlink(missing_ok=True)


def restart(http):
    for args in (["daemon-reload"], ["restart", "sigaplansia.service"]):
        subprocess.run(["/usr/bin/systemctl", *args], check=True, timeout=60)
    for _ in range(30):
        try:
            with http.open("http://127.0.0.1:8787/healthz", timeout=2) as response:
                if json.load(response) == {"ok": True}:
                    return
        except OSError:
            pass
        time.sleep(1)
    raise RuntimeError()


def verify(http, password):
    headers = {"Host": "sigaplansia.my.id", "Origin": "https://sigaplansia.my.id",
               "Content-Type": "application/json", "X-Sigap-Admin": "1"}

    def api(action, **values):
        req = Request("http://127.0.0.1:8787/dashboard/api",
                      data=json.dumps({"data": dict(action=action, **values)}).encode(), headers=headers)
        with http.open(req, timeout=20) as response:
            if action == "login":
                headers["Cookie"] = response.headers["Set-Cookie"].split(";")[0]
            return json.load(response)["result"]

    api("login", password=password)
    try:
        return len(api("list")["rows"])
    finally:
        api("logout")


def main():
    if os.geteuid() != 0 or not sys.stdin.isatty() or not sys.stdout.isatty():
        sys.exit("Gunakan terminal privat di Azure.")
    warnings.simplefilter("error", getpass.GetPassWarning)
    os.umask(0o077)
    lock = open("/run/sigaplansia-admin.lock", "a")
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    for directory in (KEY.parent, UNIT.parent):
        if directory.is_symlink() or directory.stat().st_uid or directory.stat().st_mode & 0o022:
            sys.exit("Periksa direktori konfigurasi.")
    if KEY.is_symlink() or UNIT.is_symlink() or KEY.exists() != UNIT.exists():
        sys.exit("Periksa konfigurasi admin.")
    old = KEY.read_bytes() if KEY.exists() else None
    if old and UNIT.read_bytes() != DROP:
        sys.exit("Konfigurasi systemd berbeda.")
    print("\nSigapLansia | Admin Web | sigaplansia.my.id/dashboard")
    print("Buat sandi unik 8-128 karakter. Simpan di pengelola sandi.")
    print("Isian tersembunyi. Tekan Enter setiap selesai. Ctrl+C untuk batal.")
    if old:
        print("Sandi lama akan diganti dan sesi admin lama ditutup.")
    while True:
        password = getpass.getpass("1. Sandi admin baru: ")
        if not password:
            sys.exit("Dibatalkan.")
        if not 8 <= len(password) <= 128 or password.strip() != password:
            print("Gunakan 8-128 karakter tanpa spasi di awal atau akhir.")
            continue
        repeat = getpass.getpass("2. Ulangi sandi: ")
        if hmac.compare_digest(password.encode(), repeat.encode()):
            break
        print("Kedua isian belum sama. Silakan coba lagi.")
    salt = secrets.token_bytes(16)
    digest = hashlib.scrypt(password.encode(), salt=salt, n=32768, r=8, p=3, maxmem=64*1024*1024, dklen=32)
    print("Konfigurasi akan memuat ulang API dan menguji akses baca akun. Tidak ada SMS.")
    if getpass.getpass("3. Ketik AKTIF lalu tekan Enter: ").strip() != "AKTIF":
        sys.exit("Dibatalkan.")
    for sig in (signal.SIGHUP, signal.SIGINT):
        signal.signal(sig, signal.SIG_IGN)
    http = build_opener(ProxyHandler({}))
    try:
        write(KEY, json.dumps({"salt": salt.hex(), "digest": digest.hex()}).encode())
        if not old:
            write(UNIT, DROP)
        restart(http)
        count = verify(http, password)
    except Exception:
        if old:
            write(KEY, old)
        else:
            UNIT.unlink(missing_ok=True)
            KEY.unlink(missing_ok=True)
        restart(http)
        sys.exit("Aktivasi dibatalkan. Konfigurasi sebelumnya dipulihkan.")
    print(f"Admin aktif. Uji masuk, baca daftar ({count} akun), dan keluar berhasil.")


if __name__ == "__main__":
    try:
        main()
    except (EOFError, KeyboardInterrupt):
        sys.exit("Dibatalkan.")
    except Exception:
        sys.exit("Pengaturan admin gagal. Jangan kirim sandi ke chat.")
