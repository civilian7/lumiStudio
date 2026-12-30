/// <summary>
///   Encoding/BOM detection of a byte buffer. The RTL TEncoding has no detection.
///     Sniffs the BOM (UTF-8/UTF-16 LE·BE); without a BOM, a UTF-8 validity heuristic, else ANSI (system code page,
///     CP949 for Korean). The return value is a shared TEncoding instance (TEncoding.UTF8 etc.): the caller must not
///     Free it.
/// </summary>
unit System.EncodingDetect;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>
  ///   Encoding detection (class methods only).
  /// </summary>
  TEncodingDetector = class
  public
    /// <summary>
    ///   Detects, skips the BOM and decodes to a string.
    /// </summary>
    class function DecodeToString(const ABytes: TBytes): string; static;
    /// <summary>
    ///   Detects the encoding (shared instance).
    /// </summary>
    class function Detect(const ABytes: TBytes): TEncoding; static;
    /// <summary>
    ///   Detects the encoding and returns the BOM byte length.
    /// </summary>
    class function DetectWithBomLength(const ABytes: TBytes; out ABomLength: Integer): TEncoding; static;
    /// <summary>
    ///   Whether there is a BOM (if so, AEncoding gets the matching encoding).
    /// </summary>
    class function HasBom(const ABytes: TBytes; out AEncoding: TEncoding): Boolean; static;
    /// <summary>
    ///   Checks whether it is well-formed UTF-8 per RFC 3629 (excludes overlong, surrogate and out of range).
    ///   True for an empty array and ASCII.
    /// </summary>
    /// <param name="ABytes">Byte array to check.</param>
    /// <param name="AAllowTruncatedTail">
    ///   If True, a multibyte sequence cut off at the end of the array is considered valid.
    ///   A caller that judges the encoding by reading only the start of a file must pass True: if the buffer boundary
    ///   splits a 3-byte character such as a Korean one, the result is False, the UTF-8 file is misjudged as ANSI and
    ///   the characters break. When checking a whole file, False (default).
    /// </param>
    class function IsValidUtf8(const ABytes: TBytes;
      AAllowTruncatedTail: Boolean = False): Boolean; static;
    /// <summary>
    ///   Escapes a string so that it can be safely inserted into a JavaScript single-quoted literal.
    ///   `\` → `\\`, `'` → `\'`, removes CR, LF → `\n`. Single pass (TStringBuilder).
    /// </summary>
    class function JsStringEscape(const S: string): string; static;
    /// <summary>
    ///   Reads the file bytes, detects and decodes.
    /// </summary>
    class function ReadFileAsString(const AFileName: string): string; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils;
{$ENDREGION}

{$REGION 'TEncodingDetector'}

class function TEncodingDetector.IsValidUtf8(const ABytes: TBytes;
  AAllowTruncatedTail: Boolean): Boolean;
var
  LN: Integer;
  I: Integer;
  LExtra: Integer;
  LB: Byte;
  LNext: Byte;
begin
  LN := System.Length(ABytes);
  I := 0;
  while I < LN do
  begin
    LB := ABytes[I];
    if LB <= $7F then
    begin
      Inc(I);
      Continue;
    end
    else
    if (LB >= $C2) and (LB <= $DF) then
      LExtra := 1
    else
    if (LB >= $E0) and (LB <= $EF) then
      LExtra := 2
    else
    if (LB >= $F0) and (LB <= $F4) then
      LExtra := 3
    else
      Exit(False);   // 잘못된 선두(C0/C1/F5..FF/lone-continuation 80..BF)

    if I + LExtra >= LN then
    begin
      // 배열 끝에서 잘린 시퀀스 — 앞부분만 읽어 판정하는 호출자를 위해 절단 허용 시 유효로 본다.
      { 주의: 남아 있는 바이트는 따진다 — 안 보면 「41 E0 41」 이나 잘린 서로게이트(ED A0)가 UTF-8 로 통과해 CP949·
        이진 파일을 UTF-8 로 잘못 알아봤다. }
      if not AAllowTruncatedTail then
        Exit(False);

      for var K := I + 1 to LN - 1 do
      begin
        if (ABytes[K] < $80) or (ABytes[K] > $BF) then
          Exit(False);
      end;

      if I + 1 < LN then
      begin
        LNext := ABytes[I + 1];
        if ((LB = $E0) and (LNext < $A0)) or ((LB = $ED) and (LNext > $9F)) or
           ((LB = $F0) and (LNext < $90)) or ((LB = $F4) and (LNext > $8F)) then
          Exit(False);
      end;

      Exit(True);
    end;

    LNext := ABytes[I + 1];
    if (LB = $E0) and not ((LNext >= $A0) and (LNext <= $BF)) then
      Exit(False);   // overlong

    if (LB = $ED) and not ((LNext >= $80) and (LNext <= $9F)) then
      Exit(False);   // surrogate

    if (LB = $F0) and not ((LNext >= $90) and (LNext <= $BF)) then
      Exit(False);   // overlong

    if (LB = $F4) and not ((LNext >= $80) and (LNext <= $8F)) then
      Exit(False);   // > U+10FFFF

    for var J := 1 to LExtra do
      if (ABytes[I + J] < $80) or (ABytes[I + J] > $BF) then
        Exit(False);

    Inc(I, LExtra + 1);
  end;
  Result := True;
end;

type
  { UTF-32 — 주의: Windows 는 네이티브 코드에 코드 페이지 12000/12001 을 주지 않는다(.NET 전용). 그래서
    TEncoding.GetEncoding(12000) 이 예외라 직접 옮긴다. 잘못된 코드 포인트·홀로 선 서러게이트는 U+FFFD 로 바꾼다. }
  TUtf32Encoding = class(TEncoding)
  strict private
    FBigEndian: Boolean;
    function ReadCode(ABytes: PByte): Cardinal;
    procedure WriteCode(ABytes: PByte; ACode: Cardinal);
  strict protected
    function GetByteCount(Chars: PChar; CharCount: Integer): Integer; overload; override;
    function GetBytes(Chars: PChar; CharCount: Integer; Bytes: PByte; ByteCount: Integer): Integer; overload; override;
    function GetCharCount(Bytes: PByte; ByteCount: Integer): Integer; overload; override;
    function GetChars(Bytes: PByte; ByteCount: Integer; Chars: PChar; CharCount: Integer): Integer; overload; override;
    function GetCodePage: Cardinal; override;
    function GetEncodingName: string; override;
  public
    constructor Create(ABigEndian: Boolean);
    function Clone: TEncoding; override;
    function GetMaxByteCount(CharCount: Integer): Integer; override;
    function GetMaxCharCount(ByteCount: Integer): Integer; override;
    function GetPreamble: TBytes; override;
  end;

{ I 자리에서 상·하위 서러게이트 짝이 시작하는가. }
function IsSurrogatePair(AChars: PChar; AIndex, ACount: Integer): Boolean;
begin
  Result := (AIndex + 1 < ACount) and (Ord(AChars[AIndex]) >= $D800) and (Ord(AChars[AIndex]) <= $DBFF) and
    (Ord(AChars[AIndex + 1]) >= $DC00) and (Ord(AChars[AIndex + 1]) <= $DFFF);
end;

constructor TUtf32Encoding.Create(ABigEndian: Boolean);
begin
  inherited Create;
  FBigEndian := ABigEndian;
end;

function TUtf32Encoding.Clone: TEncoding;
begin
  Result := TUtf32Encoding.Create(FBigEndian);
end;

function TUtf32Encoding.ReadCode(ABytes: PByte): Cardinal;
begin
  if FBigEndian then
    Result := (Cardinal(ABytes[0]) shl 24) or (Cardinal(ABytes[1]) shl 16) or (Cardinal(ABytes[2]) shl 8) or ABytes[3]
  else
    Result := (Cardinal(ABytes[3]) shl 24) or (Cardinal(ABytes[2]) shl 16) or (Cardinal(ABytes[1]) shl 8) or ABytes[0];

  if (Result > $10FFFF) or ((Result >= $D800) and (Result <= $DFFF)) then
    Result := $FFFD;
end;

procedure TUtf32Encoding.WriteCode(ABytes: PByte; ACode: Cardinal);
begin
  if FBigEndian then
  begin
    ABytes[0] := Byte(ACode shr 24);
    ABytes[1] := Byte(ACode shr 16);
    ABytes[2] := Byte(ACode shr 8);
    ABytes[3] := Byte(ACode);
  end
  else
  begin
    ABytes[0] := Byte(ACode);
    ABytes[1] := Byte(ACode shr 8);
    ABytes[2] := Byte(ACode shr 16);
    ABytes[3] := Byte(ACode shr 24);
  end;
end;

function TUtf32Encoding.GetByteCount(Chars: PChar; CharCount: Integer): Integer;
begin
  Result := 0;
  var I := 0;
  while I < CharCount do
  begin
    if IsSurrogatePair(Chars, I, CharCount) then
      Inc(I);

    Inc(Result, 4);
    Inc(I);
  end;
end;

function TUtf32Encoding.GetBytes(Chars: PChar; CharCount: Integer; Bytes: PByte; ByteCount: Integer): Integer;
begin
  Result := 0;
  var I := 0;
  while (I < CharCount) and (Result + 4 <= ByteCount) do
  begin
    var LCode: Cardinal := Ord(Chars[I]);
    if IsSurrogatePair(Chars, I, CharCount) then
    begin
      LCode := $10000 + ((Cardinal(Ord(Chars[I])) - $D800) shl 10) + (Cardinal(Ord(Chars[I + 1])) - $DC00);
      Inc(I);
    end
    else
    if (LCode >= $D800) and (LCode <= $DFFF) then
      LCode := $FFFD;

    WriteCode(@Bytes[Result], LCode);
    Inc(Result, 4);
    Inc(I);
  end;
end;

function TUtf32Encoding.GetCharCount(Bytes: PByte; ByteCount: Integer): Integer;
begin
  Result := 0;
  var I := 0;
  while I + 4 <= ByteCount do
  begin
    if ReadCode(@Bytes[I]) > $FFFF then
      Inc(Result, 2)
    else
      Inc(Result);

    Inc(I, 4);
  end;
end;

function TUtf32Encoding.GetChars(Bytes: PByte; ByteCount: Integer; Chars: PChar; CharCount: Integer): Integer;
begin
  Result := 0;
  var I := 0;
  while I + 4 <= ByteCount do
  begin
    var LCode := ReadCode(@Bytes[I]);
    if LCode > $FFFF then
    begin
      if Result + 2 > CharCount then
        Break;

      Dec(LCode, $10000);
      Chars[Result] := Char($D800 + (LCode shr 10));
      Chars[Result + 1] := Char($DC00 + (LCode and $3FF));
      Inc(Result, 2);
    end
    else
    begin
      if Result + 1 > CharCount then
        Break;

      Chars[Result] := Char(LCode);
      Inc(Result);
    end;

    Inc(I, 4);
  end;
end;

function TUtf32Encoding.GetCodePage: Cardinal;
begin
  if FBigEndian then
    Result := 12001
  else
    Result := 12000;
end;

function TUtf32Encoding.GetEncodingName: string;
begin
  if FBigEndian then
    Result := 'UTF-32BE'
  else
    Result := 'UTF-32LE';
end;

function TUtf32Encoding.GetMaxByteCount(CharCount: Integer): Integer;
begin
  Result := (CharCount + 1) * 4;
end;

function TUtf32Encoding.GetMaxCharCount(ByteCount: Integer): Integer;
begin
  Result := (ByteCount div 4 + 1) * 2;
end;

function TUtf32Encoding.GetPreamble: TBytes;
begin
  if FBigEndian then
    Result := [0, 0, $FE, $FF]
  else
    Result := [$FF, $FE, 0, 0];
end;

var
  { UTF-32 인코딩 — RTL 에 표준 인스턴스가 없어 한 번 만들어 둔다(호출자가 해제하지 않는 공유 인스턴스). }
  GUtf32LE: TEncoding;
  GUtf32BE: TEncoding;

class function TEncodingDetector.DetectWithBomLength(const ABytes: TBytes; out ABomLength: Integer): TEncoding;
begin
  var LN := System.Length(ABytes);
  { 주의: UTF-32 를 UTF-16 보다 먼저 본다 — UTF-32 LE 의 BOM(FF FE 00 00)은 UTF-16 LE 의 BOM(FF FE)으로 시작해,
    거꾸로 보면 UTF-16 으로 읽혀 글자마다 NUL 이 끼었다. }
  if (LN >= 4) and (ABytes[0] = $FF) and (ABytes[1] = $FE) and (ABytes[2] = 0) and (ABytes[3] = 0) then
  begin
    ABomLength := 4;
    Exit(GUtf32LE);
  end;

  if (LN >= 4) and (ABytes[0] = 0) and (ABytes[1] = 0) and (ABytes[2] = $FE) and (ABytes[3] = $FF) then
  begin
    ABomLength := 4;
    Exit(GUtf32BE);
  end;

  if (LN >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and (ABytes[2] = $BF) then
  begin
    ABomLength := 3;
    Exit(TEncoding.UTF8);
  end;

  if (LN >= 2) and (ABytes[0] = $FF) and (ABytes[1] = $FE) then
  begin
    ABomLength := 2;
    Exit(TEncoding.Unicode);            // UTF-16 LE
  end;

  if (LN >= 2) and (ABytes[0] = $FE) and (ABytes[1] = $FF) then
  begin
    ABomLength := 2;
    Exit(TEncoding.BigEndianUnicode);   // UTF-16 BE
  end;

  ABomLength := 0;
  if IsValidUtf8(ABytes) then
    Result := TEncoding.UTF8
  else
    Result := TEncoding.ANSI;
end;

class function TEncodingDetector.Detect(const ABytes: TBytes): TEncoding;
var
  LBom: Integer;
begin
  Result := DetectWithBomLength(ABytes, LBom);
end;

class function TEncodingDetector.HasBom(const ABytes: TBytes; out AEncoding: TEncoding): Boolean;
var
  LBom: Integer;
begin
  AEncoding := DetectWithBomLength(ABytes, LBom);
  Result := LBom > 0;
end;

class function TEncodingDetector.DecodeToString(const ABytes: TBytes): string;
var
  LBom: Integer;
  LEnc: TEncoding;
begin
  LEnc := DetectWithBomLength(ABytes, LBom);
  Result := LEnc.GetString(ABytes, LBom, System.Length(ABytes) - LBom);
end;

class function TEncodingDetector.ReadFileAsString(const AFileName: string): string;
begin
  Result := DecodeToString(TFile.ReadAllBytes(AFileName));
end;

class function TEncodingDetector.JsStringEscape(const S: string): string;
begin
  var LSB := TStringBuilder.Create(System.Length(S) + 16);
  try
    for var I := 1 to System.Length(S) do
    begin
      var LCh := S[I];
      case LCh of
        '\':
          LSB.Append('\\');
        '''':
          LSB.Append('\''');
        #13:
          ;   // CR 제거
        #10:
          LSB.Append('\n');
      else
        LSB.Append(LCh);
      end;
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

{$ENDREGION}

initialization
  GUtf32LE := TUtf32Encoding.Create(False);
  GUtf32BE := TUtf32Encoding.Create(True);

finalization
  GUtf32LE.Free;
  GUtf32BE.Free;

end.
