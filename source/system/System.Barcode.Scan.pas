unit System.Barcode.Scan;

{ One scanned barcode, wherever it came from: a hand scanner that types, one on a serial port, a phone. TBarcodeScanner
  (Vcl.BarcodeScanner) and TPhoneScanner (Vcl.PhoneScanner) tell of it with the same event, so that one handler serves
  them all. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Barcode.Reader;
{$ENDREGION}

type
  TBarcodeScanSource = (
    { a scanner that types }
    bssKeyboard,
    { a serial port: RS-232, and the virtual ports of USB (CDC) and Bluetooth (SPP) }
    bssSerial,
    { TCP, as fixed scanners have it }
    bssNetwork,
    { Windows' own point of service scanners: USB HID POS }
    bssPointOfService,
    bssPhone);

  TBarcodeScan = record
    Text: string;
    { bkUnknown when the device does not say it: most hand scanners do not }
    Kind: TBarcodeKind;
    Source: TBarcodeScanSource;
    { the keyboard's id as in TBarcodeScanner.KeyboardDevices, the port, the scanner's IP address, Windows' id of a
      point of service scanner, the phone's name. '' of a scan that was told
      from typing by its first character or its speed: any keyboard can have sent it }
    Device: string;
    { the characters are in the control that had the focus: a scan told by its speed alone, while the input method was
      at work (Korean) }
    LeftInField: Boolean;
  end;

  { AAccept False: the program does not take it (no such product): the scanner's sound of refusal, or the phone's. AReply
    is what a phone shows; a hand scanner has nowhere to show it }
  TBarcodeScanEvent = procedure(ASender: TObject; const AScan: TBarcodeScan; var AAccept: Boolean;
    var AReply: string) of object;

{ the text of a device's bytes: UTF-8 when they are that, else the Korean code page, else one character a byte }
function BarcodeTextOf(const AContent: TBytes): string;

{ A scanner can be set to say the kind before the text, as ISO/IEC 15424 has it: ']E0' and an EAN-13. Takes it off AText;
  bkUnknown and AText as it was when it does not begin with one }
function TakeAimIdentifier(var AText: string): TBarcodeKind;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

const
  KoreanCodePage = 949;

function Decoded(const AContent: TBytes; ACodePage: Cardinal; out AText: string): Boolean;
begin
  AText := '';
  var Needed := MultiByteToWideChar(ACodePage, MB_ERR_INVALID_CHARS, PAnsiChar(@AContent[0]), Length(AContent), nil, 0);
  Result := Needed > 0;
  if Result then
  begin
    SetLength(AText, Needed);
    MultiByteToWideChar(ACodePage, MB_ERR_INVALID_CHARS, PAnsiChar(@AContent[0]), Length(AContent), PWideChar(AText), Needed);
  end;
end;

function BarcodeTextOf(const AContent: TBytes): string;
begin
  Result := '';
  if Length(AContent) = 0 then
    Exit;
  if Decoded(AContent, CP_UTF8, Result) or Decoded(AContent, KoreanCodePage, Result) then
    Exit;
  SetLength(Result, Length(AContent));
  for var I := 0 to High(AContent) do
    Result[I + 1] := Char(AContent[I]);
end;

function TakeAimIdentifier(var AText: string): TBarcodeKind;
begin
  Result := bkUnknown;
  if (Length(AText) < 3) or (AText[1] <> ']') or not CharInSet(AText[3], ['0'..'9', 'A'..'Z', 'a'..'z']) then
    Exit;
  case AText[2] of
    'A': Result := bkCode39;
    'C': Result := bkCode128;
    'd': Result := bkDataMatrix;
    { UPC-A comes as an EAN-13 with a 0 before it }
    'E': Result := if AText[3] = '4' then bkEan8 else bkEan13;
    'F': Result := bkCodabar;
    'G': Result := bkCode93;
    'I': Result := bkItf;
    'L': Result := bkPdf417;
    'Q': Result := bkQRCode;
    'z': Result := bkAztec;
  end;
  if Result <> bkUnknown then
    Delete(AText, 1, 3);
end;

end.
