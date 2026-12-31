unit Net.IpText.Linux;

{ The text of IP addresses and international names on Linux, under the names and with the parameters the Windows API
  has: the units over it (Net.IpUtils, Net.DnsTypes) read the same on both. }

interface

const
  AF_INET6 = 10;

/// <summary>The text of an address to its bytes. 1: done, 0: not an address.</summary>
function InetPtonW(AFamily: Integer; AText: PWideChar; AAddress: Pointer): Integer;
/// <summary>The bytes of an address to text (ends with #0). nil if there is not enough room.</summary>
function InetNtopW(AFamily: Integer; AAddress: Pointer; AText: PWideChar; ASize: NativeUInt): PWideChar;
/// <summary>One label of a name to Punycode (UTS 46, nontransitional). The characters written, 0: it cannot be a name.</summary>
/// <remarks>Done by libidn2.so.0, which glibc uses and the distributions carry. Without it the call raises an exception.</remarks>
function IdnToAscii(AFlags: Cardinal; AText: PWideChar; ALength: Integer; AResult: PWideChar; ASize: Integer): Integer;

implementation

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

const
  IDN2_NFC_INPUT = 1;
  IDN2_NONTRANSITIONAL = 16;

function inet_pton(AFamily: Integer; AText: PAnsiChar; AAddress: Pointer): Integer; cdecl; external 'c';
function inet_ntop(AFamily: Integer; AAddress: Pointer; AText: PAnsiChar; ASize: Cardinal): PAnsiChar; cdecl; external 'c';
function idn2_to_ascii_8z(AText: PAnsiChar; out AResult: PAnsiChar; AFlags: Integer): Integer; cdecl; external 'libidn2.so.0' delayed;
procedure idn2_free(AData: Pointer); cdecl; external 'libidn2.so.0' delayed;

{ ASCII into AResult with a #0, when it fits }
function Widen(AText: PAnsiChar; AResult: PWideChar; ASize: NativeUInt): Integer;
begin
  Result := StrLen(AText);
  if NativeUInt(Result) >= ASize then
    Exit(0);
  for var I := 0 to Result do
    AResult[I] := WideChar(AText[I]);
end;

function InetPtonW(AFamily: Integer; AText: PWideChar; AAddress: Pointer): Integer;
begin
  Result := inet_pton(AFamily, PAnsiChar(UTF8Encode(UnicodeString(AText))), AAddress);
end;

function InetNtopW(AFamily: Integer; AAddress: Pointer; AText: PWideChar; ASize: NativeUInt): PWideChar;
begin
  var Buffer: array[0..63] of AnsiChar;
  Result := nil;
  if (inet_ntop(AFamily, AAddress, @Buffer[0], SizeOf(Buffer)) <> nil) and (Widen(@Buffer[0], AText, ASize) > 0) then
    Result := AText;
end;

function IdnToAscii(AFlags: Cardinal; AText: PWideChar; ALength: Integer; AResult: PWideChar; ASize: Integer): Integer;
begin
  var Name: UnicodeString;
  SetString(Name, AText, ALength);
  var Converted: PAnsiChar := nil;
  if idn2_to_ascii_8z(PAnsiChar(UTF8Encode(Name)), Converted, IDN2_NFC_INPUT or IDN2_NONTRANSITIONAL) <> 0 then
    Exit(0);
  try
    { without a #0 when just the letters fit, as Windows with a given length }
    Result := StrLen(Converted);
    if Result > ASize then
      Exit(0);
    for var I := 0 to Result - 1 do
      AResult[I] := WideChar(Converted[I]);
  finally
    idn2_free(Converted);
  end;
end;

end.
