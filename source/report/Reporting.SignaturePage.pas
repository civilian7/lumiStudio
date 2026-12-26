unit Reporting.SignaturePage;

{ The page that reads a signed code for whoever holds the paper: one HTML file with the issuer's public keys in it, for
  the issuer's own web site. A barcode item whose text is the page's address opens it from a phone's camera. The
  browser checks the signature itself (Web Crypto): the values stand after the # of the address, which no browser sends
  to a server, and the page asks nothing of any. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Reporting.Signature;
{$ENDREGION}

{ AIssuer: the name in the heading. AKeys: old ones too, for the paper that is out }
function ReportSignaturePage(const AIssuer: string; const AKeys: TArray<TReportPublicKey>): string;
procedure SaveReportSignaturePage(const AFileName, AIssuer: string; const AKeys: TArray<TReportPublicKey>);

implementation

{$REGION 'uses'}
uses
  System.IOUtils;
{$ENDREGION}

const
  PageText = '''
<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; media-src blob: mediastream:">
<title>{{issuer}}</title>
<style>
:root { color-scheme: light dark; --line: #8884; --good: #1a7f37; --bad: #c62828; --wait: #8a6100; }
@media (prefers-color-scheme: dark) { :root { --good: #4cc26b; --bad: #ff7b72; --wait: #e3b341; } }
body { font: 16px/1.5 system-ui, "Malgun Gothic", sans-serif; max-width: 36rem; margin: 0 auto; padding: 1.25rem; }
h1 { font-size: 1.25rem; margin: 0 0 1rem; }
#state { border-left: .3rem solid var(--wait); padding: .5rem .8rem; font-weight: 600; }
#state.genuine { border-color: var(--good); color: var(--good); }
#state.altered { border-color: var(--bad); color: var(--bad); }
#state:empty { display: none; }
table { width: 100%; border-collapse: collapse; margin: 1rem 0; }
th, td { text-align: left; vertical-align: top; padding: .5rem .4rem; border-bottom: 1px solid var(--line); }
th { font-weight: 500; opacity: .75; width: 35%; }
td { font-weight: 600; overflow-wrap: anywhere; }
textarea { box-sizing: border-box; width: 100%; height: 6rem; font: 13px/1.4 monospace; }
button { font: inherit; padding: .5rem 1rem; margin: .5rem 0; }
video { width: 100%; border-radius: .4rem; }
small { opacity: .75; }
</style>
</head>
<body>
<h1>{{issuer}}</h1>
<div id="state" role="status"></div>
<table id="values"></table>
<p id="note" hidden></p>
<button id="camera" hidden></button>
<video id="view" hidden muted playsinline></video>
<label for="code" id="title"></label>
<textarea id="code" spellcheck="false" autocomplete="off"></textarea>
<small id="key"></small>
<script>
"use strict";
const keys = {{keys}};
const texts = {
  ko: {
    genuine: "서명이 맞습니다",
    altered: "서명이 맞지 않습니다. 값이 바뀌었습니다",
    unknown: "이 발급처의 키로 서명한 코드가 아닙니다",
    unreadable: "서명된 코드가 아닙니다",
    insecure: "이 페이지를 https 주소로 열어야 확인할 수 있습니다",
    failed: "이 브라우저에서 서명을 확인하지 못했습니다",
    blind: "카메라를 쓸 수 없습니다",
    note: "위 값을 종이에 적힌 값과 비교하십시오. 서로 다르면 종이가 고쳐진 것입니다.",
    code: "읽은 코드", camera: "카메라로 읽기", key: "키 " },
  en: {
    genuine: "The signature is right",
    altered: "The signature does not match. The values were changed",
    unknown: "This code was not signed with a key of this issuer",
    unreadable: "This is not a signed code",
    insecure: "Open this page at an https address to check a code",
    failed: "This browser could not check the signature",
    blind: "The camera cannot be used",
    note: "Compare these values with the paper. Where they differ, the paper was altered.",
    code: "Code", camera: "Read with the camera", key: "Key " }
};
const language = (navigator.language || "ko").startsWith("ko") ? "ko" : "en";
const text = texts[language];
const part = id => document.getElementById(id);
const utf8 = new TextDecoder("utf-8", { fatal: true });
let turn = 0;

function bytes(written) {
  if (!/^[A-Za-z0-9_-]+$/.test(written)) throw new Error();
  return Uint8Array.from(atob(written.replace(/-/g, "+").replace(/_/g, "/")), one => one.charCodeAt(0));
}

async function check(code) {
  const parts = code.replace(/\s/g, "").split("#").pop().split(".");
  let heading, payload, signature;
  try {
    if (parts.length !== 3) throw new Error();
    heading = JSON.parse(utf8.decode(bytes(parts[0])));
    payload = bytes(parts[1]);
    signature = bytes(parts[2]);
    if (heading.alg !== "ES256" || typeof heading.kid !== "string" || signature.length !== 64) throw new Error();
  } catch {
    return { state: "unreadable" };
  }
  if (!Object.hasOwn(keys, heading.kid)) return { state: "unknown", key: heading.kid };
  if (!globalThis.crypto || !crypto.subtle) return { state: "insecure" };

  const way = { name: "ECDSA", namedCurve: "P-256" };
  const spki = Uint8Array.from(atob(keys[heading.kid]), one => one.charCodeAt(0));
  const key = await crypto.subtle.importKey("spki", spki, way, false, ["verify"]);
  const signed = new TextEncoder().encode(parts[0] + "." + parts[1]);
  if (!await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key, signature, signed))
    return { state: "altered", key: heading.kid };
  try {
    const fields = JSON.parse(utf8.decode(payload));
    if (fields === null || typeof fields !== "object" || Array.isArray(fields)) throw new Error();
    return { state: "genuine", key: heading.kid, fields };
  } catch {
    return { state: "unreadable" };
  }
}

async function show() {
  const mine = ++turn;
  // what was found before is not this code's
  put({ state: "" });
  const code = part("code").value;
  if (!code.trim()) return;
  const found = await check(code).catch(() => ({ state: "failed" }));
  if (mine === turn) put(found);
}

function put(found) {
  const state = part("state");
  state.className = found.state;
  state.textContent = found.state ? text[found.state] : "";
  part("key").textContent = found.key ? text.key + found.key : "";
  part("note").hidden = found.state !== "genuine";
  const values = part("values");
  values.replaceChildren();
  for (const [name, value] of Object.entries(found.fields || {})) {
    const row = values.insertRow();
    const heading = document.createElement("th");
    heading.textContent = name;
    row.append(heading);
    row.insertCell().textContent = value;
  }
}

async function readCamera() {
  part("code").value = "";
  show();
  const view = part("view");
  const stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: "environment" } });
  const reader = new BarcodeDetector({ formats: ["qr_code"] });
  view.srcObject = stream;
  view.hidden = false;
  await view.play();
  const look = async () => {
    const [seen] = await reader.detect(view).catch(() => []);
    if (!seen) return void setTimeout(look, 200);
    stream.getTracks().forEach(track => track.stop());
    view.hidden = true;
    part("code").value = seen.rawValue;
    show();
  };
  look();
}

function readAddress() {
  if (location.hash.length > 1) part("code").value = location.hash.slice(1);
  show();
}

document.documentElement.lang = language;
part("title").textContent = text.code;
part("note").textContent = text.note;
part("camera").textContent = text.camera;
part("camera").hidden = !("BarcodeDetector" in window && navigator.mediaDevices);
part("camera").onclick = () => readCamera().catch(() => put({ state: "blind" }));
part("code").oninput = show;
window.onhashchange = readAddress;
readAddress();
</script>
</body>
</html>
''';

function PlainText(const AText: string): string;
begin
  Result := AText.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;');
end;

{ a PEM file's middle: letters, digits, + / = only }
function KeyText(const AKey: TReportPublicKey): string;
begin
  Result := '';
  for var Line in AKey.ToPem.Split([#10]) do
    if not Line.StartsWith('-') then
      Result := Result + Trim(Line);
end;

function ReportSignaturePage(const AIssuer: string; const AKeys: TArray<TReportPublicKey>): string;
begin
  var Keys := '';
  for var Key in AKeys do
    Keys := Keys + (if Keys = '' then '' else ', ') + '"' + Key.KeyId + '": "' + KeyText(Key) + '"';
  { the name last: what it says is not looked through again }
  Result := PageText.Replace('{{keys}}', '{ ' + Keys + ' }').Replace('{{issuer}}', PlainText(AIssuer));
end;

procedure SaveReportSignaturePage(const AFileName, AIssuer: string; const AKeys: TArray<TReportPublicKey>);
begin
  var Encoding := autofree TUTF8Encoding.Create(False);
  TFile.WriteAllText(AFileName, ReportSignaturePage(AIssuer, AKeys), Encoding);
end;

end.
