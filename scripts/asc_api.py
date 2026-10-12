"""App Store Connect API için küçük istemci: JWT'yi openssl ile imzalar, stdlib dışı bağımlılık yok."""
import json, time, base64, subprocess, urllib.request, tempfile, os, sys
KEY_ID = os.environ["ASC_KEY_ID"]
ISSUER = os.environ["ASC_ISSUER_ID"]
KEY = os.path.expanduser(f"~/.private_keys/AuthKey_{KEY_ID}.p8")

def _b64(b): return base64.urlsafe_b64encode(b).rstrip(b"=").decode()

def token():
    header = _b64(json.dumps({"alg": "ES256", "kid": KEY_ID, "typ": "JWT"}).encode())
    now = int(time.time())
    payload = _b64(json.dumps({"iss": ISSUER, "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"}).encode())
    signing = f"{header}.{payload}".encode()
    with tempfile.NamedTemporaryFile(delete=False) as f:
        f.write(signing); msg = f.name
    der = subprocess.check_output(["openssl", "dgst", "-sha256", "-sign", KEY, msg])
    i = 2; l = der[i + 1]; r = der[i + 2:i + 2 + l]; i = i + 2 + l; l = der[i + 1]; s = der[i + 2:i + 2 + l]
    raw = r.lstrip(b"\x00").rjust(32, b"\x00") + s.lstrip(b"\x00").rjust(32, b"\x00")
    return f"{header}.{payload}.{_b64(raw)}"

def call(method, path, body=None):
    req = urllib.request.Request("https://api.appstoreconnect.apple.com/v1" + path,
        data=json.dumps(body).encode() if body else None, method=method,
        headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r: return r.status, json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e: return e.code, json.loads(e.read() or b"{}")
