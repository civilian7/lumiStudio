"""What the report engine signed, read by programs that are not ours: the picture of the printed code by OpenCV, the
signature and the key files by the cryptography package (OpenSSL).
usage: check_signature.py folder   (ReportCheck's and ReportBarcodeCheck's output folder)   exit code: failures"""
import base64
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile

import cv2
import numpy
from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.asymmetric.utils import encode_dss_signature

folder = pathlib.Path(sys.argv[1])
failures = 0


def check(caption, passed, detail=""):
    global failures
    failures += not passed
    print("ok  " if passed else "FAIL", caption, "" if passed else detail)


def part(text):
    return base64.urlsafe_b64decode(text + "=" * (-len(text) % 4))


def read(code, key):
    header, payload, signature = code.strip().split("#")[-1].split(".")
    assert json.loads(part(header))["alg"] == "ES256"
    raw = part(signature)
    key.verify(encode_dss_signature(int.from_bytes(raw[:32], "big"), int.from_bytes(raw[32:], "big")),
               f"{header}.{payload}".encode(), ec.ECDSA(hashes.SHA256()))
    return json.loads(part(payload))


public = serialization.load_pem_public_key((folder / "signed.pub.pem").read_bytes())
fields = read((folder / "signed.txt").read_text("utf-8-sig"), public)
check("the signature", fields["금액"] == "1,230,000" and list(fields)[0] == "문서번호", fields)
secret = serialization.load_pem_private_key((folder / "signed.key.pem").read_bytes(), "비밀 1".encode())
check("the key file with its password", secret.public_key().public_numbers() == public.public_numbers())
try:
    read((folder / "signed.txt").read_text("utf-8-sig"), ec.generate_private_key(ec.SECP256R1()).public_key())
    check("another key does not pass", False)
except InvalidSignature:
    check("another key does not pass", True)


def opened(code, then=""):
    """the page as a browser shows it at address#code; then: what happens on it afterwards, a script"""
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as profile:
        page = pathlib.Path(profile) / "page.html"
        text = (folder / "signed.html").read_text("utf-8")
        page.write_text(text.replace("</body>", f"<script>{then}</script></body>") if then else text, "utf-8")
        shown = subprocess.run([browser, "--headless=new", "--disable-gpu", "--no-first-run", "--lang=ko",
                                f"--user-data-dir={profile}", "--virtual-time-budget=5000", "--dump-dom",
                                page.resolve().as_uri() + "#" + code],
                               capture_output=True, timeout=60).stdout.decode("utf-8").replace("\r\n", "\n")
    body = shown[shown.index("<body>"):shown.index("<script>")]
    state = re.search(r'id="state"[^>]*class="(\w*)"', body)
    return state and state[1], re.findall(r"<th>(.*?)</th><td>(.*?)</td>", body, re.S), body


# Edge is part of Windows
browser = os.path.expandvars(r"%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe")
if not os.path.exists(browser):
    print("--   no browser: the page is not checked")
else:
    code = (folder / "signed.txt").read_text("utf-8-sig").strip().split("#")[-1]
    state, values, body = opened(code)
    check("the page: a genuine code", state == "genuine" and dict(values) == fields, (state, values))
    check("the page: the issuer's name is text", "<h1>한빛 &lt;상사&gt; &amp; {{keys}}</h1>" in body, body[:200])
    header, payload, signature = code.split(".")
    changed = part(payload).replace(b"1,230,000", b"9,230,000")
    forged = f"{header}.{base64.urlsafe_b64encode(changed).decode().rstrip('=')}.{signature}"
    state, values, _ = opened(forged)
    check("the page: a changed value is not shown", state == "altered" and not values, (state, values))
    stranger = base64.urlsafe_b64encode(b'{"alg":"ES256","kid":"toString"}').decode().rstrip("=")
    check("the page: another's key", opened(f"{stranger}.{payload}.{signature}")[0] == "unknown")
    check("the page: no code", opened("2026-0001")[0] == "unreadable")
    # a genuine code is on the page, and what comes next fails: nothing of the first may stay
    once = ("const ready = setInterval(() => { if (document.getElementById('state').className !== 'genuine') return;"
            " clearInterval(ready); document.title = 'was genuine'; %s }, 20);")
    state, values, body = opened(code, once % (
        "crypto.subtle.verify = () => Promise.reject(new Error('broken'));"
        "document.getElementById('code').value += ' '; document.getElementById('code').oninput();"))
    check("the page: a check that breaks off", state != "genuine" and not values, (state, values))
    state, values, body = opened(code, once % (
        "Object.defineProperty(navigator, 'mediaDevices', { value: { getUserMedia: () => Promise.reject("
        "new Error('denied')) } }); document.getElementById('camera').onclick();"))
    check("the page: no camera", state != "genuine" and not values, (state, values))

picture = folder / "signed.pgm"
if picture.exists():
    image = cv2.imdecode(numpy.frombuffer(picture.read_bytes(), numpy.uint8), cv2.IMREAD_GRAYSCALE)
    text, _, _ = cv2.QRCodeDetector().detectAndDecode(image)
    check("the picture is read", text.startswith("https://example.com/check#"), repr(text[:80]))
    if text:
        fields = read(text, serialization.load_pem_public_key((folder / "signedcode.pub.pem").read_bytes()))
        check("its values", fields == {"문서번호": "2026-1", "품목 코드": "8801234567893", "금액": "1,230,000원"}, fields)
strip = folder / "strip.pgm"
if strip.exists():
    try:
        import zxingcpp
    except ImportError:
        print("--   no zxing-cpp: the strip is not read")
    else:
        found = zxingcpp.read_barcodes(cv2.imdecode(numpy.frombuffer(strip.read_bytes(), numpy.uint8),
                                                    cv2.IMREAD_GRAYSCALE))
        check("the strip is read", len(found) == 1 and "417" in str(found[0].format), [str(one.format) for one in found])
        if found:
            fields = read(found[0].text, serialization.load_pem_public_key((folder / "signedcode.pub.pem").read_bytes()))
            check("the strip's values", fields.get("금액") == "1,230,000원", fields)
sys.exit(failures)
