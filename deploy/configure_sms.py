"""One-time interactive setup on the Azure host. Never accepts secrets via argv."""
import getpass
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import sys
import time
from urllib.request import build_opener, ProxyHandler
import warnings


def hidden(label):
    with warnings.catch_warnings():
        warnings.simplefilter("error", getpass.GetPassWarning)
        return getpass.getpass(label).strip()


def numbers(raw):
    values = []
    for value in raw.split(","):
        clean = re.sub(r"[\s()-]", "", value)
        phone = re.sub(r"^(?:\+?62|0)?(?=8)", "+62", clean)
        if not re.fullmatch(r"\+628[1-9]\d{7,10}", phone) or re.fullmatch(r"\+628100000010[1-4]", phone):
            raise ValueError()
        if phone not in values:
            values.append(phone)
    if not 1 <= len(values) <= 10:
        raise ValueError()
    return values


def restart():
    subprocess.run(["/usr/bin/systemctl", "daemon-reload"], check=True)
    subprocess.run(["/usr/bin/systemctl", "restart", "sigaplansia.service"], check=True)
    opener = build_opener(ProxyHandler({}))
    for _ in range(25):
        try:
            with opener.open("http://127.0.0.1:8787/healthz", timeout=2) as response:
                if json.load(response) == {"ok": True}:
                    return
        except (OSError, ValueError):
            pass
        time.sleep(1)
    raise RuntimeError()


def main():
    if not sys.stdin.isatty() or os.geteuid() != 0 or len(sys.argv) != 1:
        sys.exit("Jalankan di terminal interaktif VPS dengan sudo, tanpa argumen.")
    os.umask(0o077)
    credential = Path("/etc/sigaplansia/zenziva.json")
    unit = Path("/etc/systemd/system/sigaplansia.service.d/zenziva.conf")
    if credential.exists() or unit.exists():
        sys.exit("Konfigurasi SMS sudah ada. Tidak ada perubahan.")
    print("SigapLansia | SMS OTP Zenziva. Semua input rahasia disembunyikan.")
    print("Gunakan nomor asli anggota tim yang setuju. Jangan gunakan nomor uji Firebase.")
    try:
        user = hidden("User Key Zenziva: ")
        api = hidden("API Key Zenziva: ")
        if not all(re.fullmatch(r"[!-~]{1,256}", value) for value in (user, api)):
            raise ValueError()
        phones = numbers(hidden("Nomor HP Indonesia tim (08..., pisahkan dengan koma): "))
    except (ValueError, EOFError, KeyboardInterrupt, getpass.GetPassWarning):
        sys.exit("Input tidak valid atau dibatalkan. Tidak ada perubahan.")
    print(f"{len(phones)} nomor. Maksimum 5 permintaan per hari WIB, 3 per nomor.")
    print("Pemasangan tidak mengirim SMS. Permintaan dari aplikasi bisa memotong saldo.")
    if input("Ketik AKTIF untuk mengaktifkan SMS dan memulai ulang API SigapLansia: ").strip() != "AKTIF":
        sys.exit("Dibatalkan.")
    if credential.parent.stat().st_uid != 0 or credential.parent.stat().st_mode & 0o022:
        sys.exit("Hak akses direktori tidak sesuai.")
    unit.parent.mkdir(mode=0o755, exist_ok=True)
    created = []
    try:
        with credential.open("x", encoding="utf8") as stream:
            created.append(credential)
            json.dump(dict(userkey=user, passkey=api, secret=secrets.token_hex(32),
                           phones=phones, dailyLimit=5), stream)
        with unit.open("x", encoding="utf8") as stream:
            created.append(unit)
            stream.write("[Service]\nEnvironment=SIGAP_ZENZIVA_SMS=1\n"
                         "LoadCredential=zenziva.json:/etc/sigaplansia/zenziva.json\n")
        restart()
    except (Exception, KeyboardInterrupt):
        for file in reversed(created):
            file.unlink(missing_ok=True)
        if unit in created:
            restart()
        sys.exit("Aktivasi gagal. Perubahan SMS dibatalkan.")
    print("API SigapLansia aktif. Coba satu nomor dari APK SMS. Jangan bagikan kode.")


if __name__ == "__main__":
    main()
