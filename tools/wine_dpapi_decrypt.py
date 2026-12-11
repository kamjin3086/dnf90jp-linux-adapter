#!/usr/bin/env python3
"""Decrypt 90JP 1.7.6 `native-control.json` credentials (Wine DPAPI, offline).

Wine's CryptProtectData is a deterministic scheme (dlls/crypt32/protectdata.c):
  key = CryptDeriveKey(CALG_3DES, SHA1(username+NUL || "I'm hunting wabbits" || salt || entropy))
        with HMAC-style ipad/opad padding when the 20-byte SHA1 must grow to 24 bytes
  cipher = 3DES-CBC, IV=0, PKCS7; fingerprint = SHA1(plaintext)
90JP uses entropy b"ARAD-NATIVE-CONTROL-V1". The plaintext is JSON:
  {"certificate": <b64 der, CN=ARAD internal desktop>, "control": t, "gm": t, "launcher": t, "server": t}

Usage: python3 wine_dpapi_decrypt.py native-control.json [--user NAME]
Requires: cryptography (TripleDES).
"""
import argparse
import base64
import hashlib
import json
import struct
import sys
import warnings

warnings.filterwarnings("ignore", module="cryptography")
from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes

SECRET = b"I'm hunting wabbits"


def _parse_blob(raw: bytes):
    off = 0

    def dword():
        nonlocal off
        v = struct.unpack_from("<I", raw, off)[0]
        off += 4
        return v

    def blob(n=None):
        nonlocal off
        if n is None:
            n = dword()
        v = raw[off:off + n]
        off += n
        return v

    dword(); blob(16); dword(); blob(16); dword(); blob()
    dword(); dword(); blob(); dword(); dword(); dword()
    salt, cipher, fpr = blob(), blob(), blob()
    return salt, cipher, fpr


def _derive_key(H: bytes) -> bytes:
    Hp = H + b"\x00" * (64 - len(H))
    p1 = hashlib.sha1(bytes(c ^ 0x36 for c in Hp)).digest()
    p2 = hashlib.sha1(bytes(c ^ 0x5c for c in Hp)).digest()
    return (p1 + p2)[:24]


def unprotect(b64: str, username: str, entropy: bytes = b"ARAD-NATIVE-CONTROL-V1") -> bytes:
    raw = base64.urlsafe_b64decode(b64 + "=" * (-len(b64) % 4))
    salt, cipher, fpr = _parse_blob(raw)
    H = hashlib.sha1(username.encode() + b"\x00" + SECRET + salt + entropy).digest()
    dec = Cipher(algorithms.TripleDES(_derive_key(H)), modes.CBC(b"\0" * 8)).decryptor()
    p = dec.update(cipher) + dec.finalize()
    plain = p[:-p[-1]]
    if hashlib.sha1(plain).digest() != fpr:
        raise ValueError("fingerprint mismatch: wrong username/entropy?")
    return plain


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("path", help="path to native-control.json")
    ap.add_argument("--user", default=None, help="Windows username inside the prefix (default: $USER)")
    a = ap.parse_args()
    import os
    user = a.user or os.environ.get("USER") or "user"
    doc = json.load(open(a.path))
    plain = json.loads(unprotect(doc["credentials"], user))
    cb64 = plain["certificate"]
    cert = base64.urlsafe_b64decode(cb64 + "=" * (-len(cb64) % 4))
    plain.pop("certificate")
    open(a.path + ".cert.der", "wb").write(cert)
    plain["certificate"] = f"<DER cert saved to {a.path}.cert.der, {len(cert)} bytes>"
    json.dump(plain, sys.stdout, indent=1, ensure_ascii=False)
    print()


if __name__ == "__main__":
    sys.exit(main())
