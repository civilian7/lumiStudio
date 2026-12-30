/// <summary>
///   Binding of <c>lumibarcode.dll</c>. This unit handles the native structures as is;
///   conversion to Delphi value types is done by <c>System.Barcode.Engine</c>.
/// </summary>
/// <remarks>
///   Warning: the DLL is delay loaded. An app that does not use barcodes must not die for lack of the DLL,
///   and neither may the designer: check with <see cref="BarcodeApiAvailable"/> before use.
///   <para>Warning: the calling convention is <c>cdecl</c>. With <c>stdcall</c> on x86 the export name is
///   decorated as <c>_Name@N</c>, so loading fails only on 32-bit.</para>
/// </remarks>
unit System.Barcode.Api;

interface

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

const
  /// <summary>Native DLL name. Same name for 32/64: distinguished by deployment folder.</summary>
  BARCODE_DLL = 'lumibarcode.dll';

  /// <summary>Error message buffer size (pairs with lumi_barcode.h).</summary>
  BC_ERRMSG_LEN = 256;

  /// <summary>zint error boundary: this value or above is a failure, 1 to 4 are warnings.</summary>
  BC_ERROR = 5;

  /// <summary>Bit mask of symbologies to look for. If 0, only DataMatrix (our default use).</summary>
  /// <remarks>
  ///   Warning: turning all on is slower and causes false positives: a clump of body text is sometimes read as 1D.
  ///   Warning: a value that matches none of the bits below (a mistyped mask) also silently falls to
  ///   DataMatrix: rather than sending a wrong call down the slowest, most false-positive path that reads the empty
  ///   set as "no restriction" and searches all symbologies, it falls to the default use.
  /// </remarks>
  BC_SYM_DATAMATRIX = $0001;
  BC_SYM_QRCODE     = $0002;
  BC_SYM_AZTEC      = $0004;
  BC_SYM_PDF417     = $0008;
  BC_SYM_CODE128    = $0010;
  BC_SYM_CODE39     = $0020;
  BC_SYM_EAN13      = $0040;
  BC_SYM_EAN8       = $0080;
  { Check with <see cref="BarcodeReaderFormats"/>. With UPCA on, an EAN-13 starting with 0 comes as a
    12-digit UPC-A: the same bars. }
  BC_SYM_ITF        = $0100;
  BC_SYM_UPCA       = $0200;
  BC_SYM_UPCE       = $0400;
  BC_SYM_CODE93     = $0800;
  BC_SYM_CODABAR    = $1000;

  /// <summary>Also searches rotations and inversions. Slow, but turn it on for reading photos.</summary>
  BC_READ_TRY_HARDER    = $0001;
  /// <summary>Finds several in one image. If off, stops at the first one.</summary>
  BC_READ_MULTI         = $0002;
  /// <summary>Also returns symbols found but not decoded (<c>Ok</c>=0, position filled in).</summary>
  BC_READ_RETURN_ERRORS = $0004;
  /// <summary>Only when nothing was found, rotates the picture by 30 and 60 degrees and searches bar codes again. Positions are those of the original picture.</summary>
  BC_READ_TRY_TILT      = $0008;
  /// <summary>If text with no declared character set is not UTF-8, treats it as Korean Wansung (CP949).</summary>
  BC_READ_KOREAN        = $0010;
  /// <summary>Place for the number (1 to 255) to find with <c>BC_READ_MULTI</c>. 0 means 8.</summary>
  BC_READ_MAX_SHIFT     = 8;

type
  /// <summary>Rectangle (bar/module). Units are modules.</summary>
  TBcNativeRect = record
    X: Single;
    Y: Single;
    W: Single;
    H: Single;
  end;
  PBcNativeRect = ^TBcNativeRect;

  /// <summary>Hexagonal module (MaxiCode).</summary>
  TBcNativeHexagon = record
    CX: Single;
    CY: Single;
    Diameter: Single;
    Rotation: Integer;
  end;
  PBcNativeHexagon = ^TBcNativeHexagon;

  /// <summary>Circle (MaxiCode central bullseye etc.).</summary>
  TBcNativeCircle = record
    CX: Single;
    CY: Single;
    Diameter: Single;
    Width: Single;
  end;
  PBcNativeCircle = ^TBcNativeCircle;

  /// <summary>One piece of HRT. The string is in the pool that TextOffset points into.</summary>
  TBcNativeText = record
    X: Single;
    Y: Single;
    FontSize: Single;
    Align: Integer;
    Rotation: Integer;
    TextOffset: Integer;
  end;
  PBcNativeText = ^TBcNativeText;

  /// <summary>Encoding result. The native side allocates it as a single block.</summary>
  TBcNativeResult = record
    Width: Single;
    Height: Single;

    RectCount: Integer;
    HexagonCount: Integer;
    CircleCount: Integer;
    TextCount: Integer;

    Rects: PBcNativeRect;
    Hexagons: PBcNativeHexagon;
    Circles: PBcNativeCircle;
    Texts: PBcNativeText;
    TextPool: PAnsiChar;

    Rows: Integer;
    Columns: Integer;
    EncodedLen: Integer;
  end;
  PBcNativeResult = ^TBcNativeResult;

  /// <summary>Encoding options (field order and types must match lumi_bc_options of lumi_barcode.h).</summary>
  TBcNativeOptions = record
    Height: Integer;
    WhitespaceWidth: Integer;
    WhitespaceHeight: Integer;
    BorderWidth: Integer;
    OutputOptions: Integer;
    InputMode: Integer;
    Eci: Integer;
    Option1: Integer;
    Option2: Integer;
    Option3: Integer;
    ShowHrt: Integer;
    DotSize: Single;
    GuardDescent: Single;
    TextGap: Single;
    /// <summary>Primary message (NUL-terminated UTF-8). If nil, not specified.</summary>
    /// <remarks>
    ///   Warning: this field must be at the very end of the shim structure. Inserting it in the middle
    ///   pushes all later fields, so an old DLL in place reads wrong values:
    ///   compile and load pass and only the encoding result is odd.
    ///   Deploy lumibarcode.dll with it (<c>third_party\win64</c>, built by <c>third_party\src\build.ps1 -Only barcode</c>).
    /// </remarks>
    Primary: PAnsiChar;
  end;
  PBcNativeOptions = ^TBcNativeOptions;

  TBcEncodeFunc = function(ASymbology: Integer; AData: PByte; ALen: Integer;
    AOptions: PBcNativeOptions; out AResult: PBcNativeResult;
    AErrMsg: PAnsiChar; AErrMsgLen: Integer): Integer; cdecl;
  TBcFreeProc = procedure(AResult: PBcNativeResult); cdecl;
  TBcVersionFunc = function: PAnsiChar; cdecl;
  TBcSupportedFunc = function(ASymbology: Integer): Integer; cdecl;
  TBcCapsFunc = function(ASymbology: Integer): Cardinal; cdecl;

  /// <summary>Pointer to <c>TBcSymbol</c>.</summary>
  PBcSymbol = ^TBcSymbol;
  /// <summary>
  ///   One symbol read. Field order and types must match <c>lumi_bc_symbol</c> of <c>lumi_barcode.h</c>.
  /// </summary>
  /// <remarks>
  ///   Warning: do not declare it packed. On x64 natural alignment leaves a 4-byte hole after <c>BytesLen</c>:
  ///   declared packed, all fields from <c>Text</c> on shift by 4 bytes. sizeof must be 88 on x64 and 76 on x86
  ///   (per the header layout table and <c>test_read_layout</c>).
  ///   <para>Warning: judge read success by <c>Ok &lt;&gt; 0</c>. Do not use <c>ModulePx</c> to judge success:
  ///   a symbol that failed to decode may be non-zero too, and unless it is DataMatrix/QRCode it is always 0.</para>
  ///   <para>Warning: <c>Bytes</c> is raw bytes: binary data such as a UUID cannot be received through <c>Text</c>.</para>
  ///   <para>Warning: <c>W</c>/<c>H</c> are differences of corner coordinates, so "covered pixel count − 1". <c>Angle</c>
  ///   is clockwise when positive and in whole degrees, so "unknown" and "exactly 0°" cannot be told apart.</para>
  /// </remarks>
  TBcSymbol = record
    Ok: Integer;
    Symbology: Cardinal;
    Bytes: PByte;
    BytesLen: Integer;
    Text: PAnsiChar;
    X: Integer;
    Y: Integer;
    W: Integer;
    H: Integer;
    /// <summary>Pixel coordinates of the four corners (top-left, top-right, bottom-right, bottom-left, relative to the symbol).</summary>
    CornerX: array[0..3] of Integer;
    CornerY: array[0..3] of Integer;
    Angle: Single;
    ModulePx: Single;
  end;

  /// <summary>Read result. Free with <c>lumi_bc_read_free</c>.</summary>
  PBcReadResult = ^TBcReadResult;
  /// <summary>Read result. Holds the symbol count and a pointer to the symbol array.</summary>
  TBcReadResult = record
    Count: Integer;
    Symbols: PBcSymbol;
  end;

  TBcReadFunc = function(AGray: PByte; AWidth, AHeight, AStride: Integer;
    ASymbologies, AFlags: Cardinal; out AResult: PBcReadResult;
    AErrMsg: PAnsiChar; AErrMsgLen: Integer): Integer; cdecl;
  TBcReadFreeProc = procedure(AResult: PBcReadResult); cdecl;
  TBcReaderVersionFunc = function: PAnsiChar; cdecl;
  TBcReadFormatsFunc = function: Cardinal; cdecl;

var
  /// <summary>Encode. Success 0, warnings 1 to 4, failure 5 or more. AErrMsg is filled even on failure.</summary>
  lumi_bc_encode: TBcEncodeFunc = nil;
  /// <summary>Frees a result. nil allowed.</summary>
  lumi_bc_free: TBcFreeProc = nil;
  /// <summary>Version string of the wrapped zint.</summary>
  lumi_bc_version: TBcVersionFunc = nil;
  /// <summary>Whether the symbology is supported (1/0).</summary>
  lumi_bc_symbology_supported: TBcSupportedFunc = nil;
  /// <summary>Symbology capability bits (ZINT_CAP_*).</summary>
  lumi_bc_symbology_caps: TBcCapsFunc = nil;

  /// <summary>Reads symbols from a grayscale buffer. Success (including finding 0) 0, argument error -1,
  ///   internal failure -2.</summary>
  /// <remarks>
  ///   Warning: the result must be freed with <c>lumi_bc_read_free</c>.
  ///   Warning: <c>AResult</c> is set only on success (0): it is not set on an argument error (-1) nor on an
  ///   internal failure (-2), so always initialize it to nil before the call.
  ///   Warning: check with <see cref="BarcodeReaderAvailable"/> before calling. Calling without checking causes an AV
  ///   on an old DLL (without reading), because this pointer is nil.
  /// </remarks>
  lumi_bc_read: TBcReadFunc = nil;
  /// <summary>Frees a result returned by lumi_bc_read. nil allowed.</summary>
  lumi_bc_read_free: TBcReadFreeProc = nil;
  /// <summary>Version string of the wrapped zxing-cpp.</summary>
  lumi_bc_reader_version: TBcReaderVersionFunc = nil;
  /// <summary>The <c>BC_SYM_*</c> this DLL knows. Old DLLs do not have it (nil): use <see cref="BarcodeReaderFormats"/>.</summary>
  lumi_bc_read_formats: TBcReadFormatsFunc = nil;

/// <summary>Loads the DLL (if needed) and returns whether all entry points were obtained.</summary>
/// <returns>True if the barcode API can be used.</returns>
/// <remarks>Calling it several times loads only once. A failure is remembered and not retried every time.</remarks>
function BarcodeApiAvailable: Boolean;

/// <summary>Why loading the DLL failed (empty string if it succeeded or has not been tried).</summary>
function BarcodeApiLoadError: string;

/// <summary>Returns whether the reading entry points (<c>lumi_bc_read</c> etc.) were loaded.</summary>
/// <returns>False for an old DLL (without reading). Even then encoding can be used as is if <see cref="BarcodeApiAvailable"/>
///   is True: reading availability does not affect encoding availability.</returns>
/// <remarks>
///   Warning: calling <c>lumi_bc_read</c> without checking this value causes an AV because the function pointer is nil.
///   As with <c>BarcodeApiAvailable</c>, always check first and then call.
/// </remarks>
function BarcodeReaderAvailable: Boolean;

/// <summary>Sum of the readable <c>BC_SYM_*</c>. 0 without reading, the first eight kinds for a DLL from before kinds were added.</summary>
/// <remarks>Warning: the DLL silently ignores bits it does not know. Check with this before calling.</remarks>
function BarcodeReaderFormats: Cardinal;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,
  System.DllLoader;
{$ENDREGION}

var
  GHandle: HMODULE = 0;
  { 로드가 끝났다(성공이든 실패든). 락 밖에서 보므로 <b>끝난 뒤에</b> 켠다 — 시작할 때 켜면 그 사이 다른 스레드가
    "없다"고 읽는다. }
  GTried: Boolean = False;
  GLoadError: string = '';
  /// <summary>판독 진입점 로드 성공 여부. 인코딩 가용성과 <b>독립</b>이다 — 아래
  ///   BarcodeApiAvailable 참조.</summary>
  GReaderAvailable: Boolean = False;
  GLock: TCriticalSection = nil;

function LoadEntry(const AName: string; out AAddr: Pointer): Boolean;
begin
  AAddr := GetProcAddress(GHandle, PChar(AName));
  Result := AAddr <> nil;
  if not Result then
  begin
    GLoadError := Format('%s 에 진입점 %s 이(가) 없습니다.', [BARCODE_DLL, AName]);
  end;
end;

function BarcodeApiAvailable: Boolean;
begin
  { 이미 판정났으면 그대로 — 실패를 매 호출마다 재시도하면 LoadLibrary 가 반복된다. }
  if GTried then
  begin
    Exit(Assigned(lumi_bc_encode));
  end;

  GLock.Enter;
  try
    if GTried then
    begin
      Exit(Assigned(lumi_bc_encode));
    end;

    GHandle := TDllLoader.Load(BARCODE_DLL);
    if GHandle = 0 then
    begin
      GLoadError := Format('%s 을(를) 로드하지 못했습니다(오류 %d). 배포 경로를 확인하십시오.',
        [BARCODE_DLL, GetLastError]);
      Exit(False);
    end;

    { 주의: 인코딩 다섯 개만으로 Result 를 정한다. 판독 세 개를 이 체인에 나란히 얹으면
      "그게 자연스러워 보여서" 다시 합치고 싶어지는데, 그러면 판독을 안 쓰는 구버전
      DLL(lumi_bc_read 등이 없는)을 만났을 때 인코딩까지 통째로 죽는다 — 지연 로드가
      막으려는 사고 그 자체다. 판독은 아래에서
      "성공하면 좋고 실패해도 그만"으로 따로 시도한다. }
    Result :=
      LoadEntry('lumi_bc_encode', Pointer(@lumi_bc_encode)) and
      LoadEntry('lumi_bc_free', Pointer(@lumi_bc_free)) and
      LoadEntry('lumi_bc_version', Pointer(@lumi_bc_version)) and
      LoadEntry('lumi_bc_symbology_supported', Pointer(@lumi_bc_symbology_supported)) and
      LoadEntry('lumi_bc_symbology_caps', Pointer(@lumi_bc_symbology_caps));

    if not Result then
    begin
      { 하나라도 없으면 전부 비운다 — 반쪽 로드 상태로 쓰이면 AV 가 난다. }
      lumi_bc_encode := nil;
      lumi_bc_free := nil;
      lumi_bc_version := nil;
      lumi_bc_symbology_supported := nil;
      lumi_bc_symbology_caps := nil;
      FreeLibrary(GHandle);
      GHandle := 0;
      Exit;
    end;

    { 판독은 별도 체인이다 — 구버전 DLL 은 이 세 진입점이 없을 수 있고, 그래도
      인코딩은 그대로 쓴다. LoadEntry 실패 시 GLoadError 를 건드리므로, 인코딩이
      이미 성공한 상태에서 그 문자열이 판독 실패 사유로 덮이지 않도록 되돌려 둔다
      (BarcodeApiLoadError 의 계약 — "성공했으면 빈 문자열"). }
    var LEncodeLoadError := GLoadError;

    GReaderAvailable :=
      LoadEntry('lumi_bc_read', Pointer(@lumi_bc_read)) and
      LoadEntry('lumi_bc_read_free', Pointer(@lumi_bc_read_free)) and
      LoadEntry('lumi_bc_reader_version', Pointer(@lumi_bc_reader_version));
    { 없어도 되는 이름이다 }
    lumi_bc_read_formats := GetProcAddress(GHandle, 'lumi_bc_read_formats');

    if not GReaderAvailable then
    begin
      lumi_bc_read := nil;
      lumi_bc_read_free := nil;
      lumi_bc_reader_version := nil;
      GLoadError := LEncodeLoadError;
    end;
  finally
    GTried := True;
    GLock.Leave;
  end;
end;

function BarcodeApiLoadError: string;
begin
  Result := GLoadError;
end;

function BarcodeReaderAvailable: Boolean;
begin
  { 로드 시도를 강제한다 — 아직 안 됐으면 여기서 한다. }
  if not BarcodeApiAvailable then
  begin
    Exit(False);
  end;

  Result := GReaderAvailable;
end;

function BarcodeReaderFormats: Cardinal;
begin
  if not BarcodeReaderAvailable then
    Result := 0
  else if Assigned(lumi_bc_read_formats) then
    Result := lumi_bc_read_formats()
  else
    Result := $00FF;
end;

initialization
  GLock := TCriticalSection.Create;

finalization
  { 주의: DLL 은 해제하지 않는다. 패키지 언로드 시점에 다른 스레드가 인코딩 중일 수 있고,
    프로세스 종료 때 OS 가 어차피 회수한다. 함수 포인터만 끊어 이후 호출을 막는다. }
  lumi_bc_encode := nil;
  lumi_bc_free := nil;
  lumi_bc_version := nil;
  lumi_bc_symbology_supported := nil;
  lumi_bc_symbology_caps := nil;
  lumi_bc_read := nil;
  lumi_bc_read_free := nil;
  lumi_bc_reader_version := nil;
  lumi_bc_read_formats := nil;
  FreeAndNil(GLock);

end.
