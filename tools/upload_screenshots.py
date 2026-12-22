"""Replace the App Store screenshots of the editable version: upload_screenshots.py <apple app id> <locale> <display type> <folder>"""
import hashlib, os, sys, time
from pathlib import Path
import jwt, requests

APP, LOCALE, DISPLAY, FOLDER = sys.argv[1:5]
API = "https://api.appstoreconnect.apple.com/v1"


def private_key():
    """Codemagic may hand the key over as a file reference, with escaped newlines, or without its PEM frame."""
    value = os.environ["APP_STORE_CONNECT_PRIVATE_KEY"].strip().strip('"')
    if value.startswith("@file:"):
        value = Path(value[6:]).read_text()
    elif value.startswith("@env:"):
        value = os.environ[value[5:]]
    value = value.replace("\\n", "\n")
    body = "".join(value.replace("-----BEGIN PRIVATE KEY-----", "").replace("-----END PRIVATE KEY-----", "").split())
    lines = [body[i:i + 64] for i in range(0, len(body), 64)]
    return "\n".join(["-----BEGIN PRIVATE KEY-----", *lines, "-----END PRIVATE KEY-----", ""])


KEY = private_key()


def call(method, path, **kw):
    token = jwt.encode({"iss": os.environ["APP_STORE_CONNECT_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600, "aud": "appstoreconnect-v1"},
                       KEY, algorithm="ES256", headers={"kid": os.environ["APP_STORE_CONNECT_KEY_IDENTIFIER"]})
    r = requests.request(method, path if path.startswith("http") else API + path, headers={"Authorization": f"Bearer {token}"}, timeout=60, **kw)
    if not r.ok:
        sys.exit(f"{method} {path}: {r.status_code} {r.text[:600]}")
    return r.json() if r.content else {}


versions = call("GET", f"/apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=5")["data"]
editable = {"REJECTED", "PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
version = next(v for v in versions if v["attributes"]["appStoreState"] in editable)
locales = call("GET", f"/appStoreVersions/{version['id']}/appStoreVersionLocalizations")["data"]
locale = next(l for l in locales if l["attributes"]["locale"] == LOCALE)
sets = call("GET", f"/appStoreVersionLocalizations/{locale['id']}/appScreenshotSets")["data"]
group = next((s for s in sets if s["attributes"]["screenshotDisplayType"] == DISPLAY), None) or call("POST", "/appScreenshotSets", json={"data": {
    "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": DISPLAY},
    "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": locale["id"]}}}}})["data"]
old = call("GET", f"/appScreenshotSets/{group['id']}/appScreenshots")["data"]
for shot in old:
    call("DELETE", f"/appScreenshots/{shot['id']}")
print("removed", len(old))
for file in sorted(Path(FOLDER).glob("*.png")):
    data = file.read_bytes()
    shot = call("POST", "/appScreenshots", json={"data": {"type": "appScreenshots", "attributes": {"fileName": file.name, "fileSize": len(data)},
                "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": group["id"]}}}}})["data"]
    for op in shot["attributes"]["uploadOperations"]:
        part = data[op["offset"]:op["offset"] + op["length"]]
        requests.request(op["method"], op["url"], data=part, headers={h["name"]: h["value"] for h in op["requestHeaders"]}, timeout=120).raise_for_status()
    call("PATCH", f"/appScreenshots/{shot['id']}", json={"data": {"type": "appScreenshots", "id": shot["id"],
         "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    print("uploaded", file.name)
