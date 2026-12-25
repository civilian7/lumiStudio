"""What the report engine signed, read by programs that are not ours: the picture of the printed code by OpenCV, the
signature and the key files by the cryptography package (OpenSSL).
usage: check_signature.py folder   (ReportCheck's and ReportBarcodeCheck's output folder)   exit code: failures"""
import base64
import json
import pathlib
import sys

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

picture = folder / "signed.pgm"
if picture.exists():
    image = cv2.imdecode(numpy.frombuffer(picture.read_bytes(), numpy.uint8), cv2.IMREAD_GRAYSCALE)
    text, _, _ = cv2.QRCodeDetector().detectAndDecode(image)
    check("the picture is read", text.startswith("https://example.com/check#"), repr(text[:80]))
    if text:
        fields = read(text, serialization.load_pem_public_key((folder / "signedcode.pub.pem").read_bytes()))
        check("its values", fields == {"문서번호": "2026-1", "품목 코드": "8801234567893", "금액": "1,230,000원"}, fields)
sys.exit(failures)
