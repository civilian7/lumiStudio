unit Net.Charset.Linux;

{ Text in another charset than UTF-8, through the C library's iconv. The rtl's TEncoding can do this on Linux only in
  a program that has taken a widestring manager, and without one it answers with the bytes as letters, silently; a
  library must not choose that for the whole program. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

/// <summary>Reads bytes in ACharset (IANA name). False for an unknown name. Unreadable bytes become U+FFFD.</summary>
function TryDecodeCharset(const ACharset: string; const ABytes: TBytes; out AText: string): Boolean;

implementation

function iconv_open(ATarget, ASource: PAnsiChar): Pointer; cdecl; external 'c';
function iconv(AHandle: Pointer; var AInput: PByte; var AInputLeft: NativeUInt; var AOutput: PByte;
  var AOutputLeft: NativeUInt): NativeInt; cdecl; external 'c';
function iconv_close(AHandle: Pointer): Integer; cdecl; external 'c';

function TryDecodeCharset(const ACharset: string; const ABytes: TBytes; out AText: string): Boolean;
var
  Buffer: TBytes;
begin
  AText := '';
  { the name is the peer's; a slash would ask iconv for more than a charset }
  if (ACharset = '') or (Pos('/', ACharset) > 0) or (Pos(#0, ACharset) > 0) then
    Exit(False);
  var Name := UTF8Encode(ACharset);
  var Handle := iconv_open('UTF-8', PAnsiChar(Name));
  if Handle = Pointer(NativeInt(-1)) then
    Exit(False);
  try
    if Length(ABytes) = 0 then
      Exit(True);
    { no byte becomes more than four, a replacement included, so there is always room }
    SetLength(Buffer, Length(ABytes) * 4 + 16);
    var Input: PByte := @ABytes[0];
    var InputLeft := NativeUInt(Length(ABytes));
    var Output: PByte := @Buffer[0];
    var OutputLeft := NativeUInt(Length(Buffer));
    while (InputLeft > 0) and (iconv(Handle, Input, InputLeft, Output, OutputLeft) = -1) and (InputLeft > 0)
      and (OutputLeft >= 3) do
    begin
      Output[0] := $EF;
      Output[1] := $BF;
      Output[2] := $BD;
      Inc(Output, 3);
      Dec(OutputLeft, 3);
      Inc(Input);
      Dec(InputLeft);
    end;
    AText := TEncoding.UTF8.GetString(Buffer, 0, Length(Buffer) - Integer(OutputLeft));
    Result := True;
  finally
    iconv_close(Handle);
  end;
end;

end.
