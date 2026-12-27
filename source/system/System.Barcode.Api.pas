/// <summary>
///   <c>lumibarcode.dll</c> 바인딩. 이 유닛은 <b>네이티브 구조 그대로</b>를 다루고,
///   델파이 값 타입으로의 변환은 <c>System.Barcode.Engine</c> 이 한다.
/// </summary>
/// <remarks>
///   주의: DLL 은 <b>지연 로드</b>한다. 바코드를 안 쓰는 앱이 DLL 이 없다고 죽으면 안 되고,
///   디자이너에서도 마찬가지다 — <see cref="BarcodeApiAvailable"/> 로 확인 후 쓴다.
///   <para>주의: 호출 규약은 <c>cdecl</c> 다. x86 에서 <c>stdcall</c> 이면 export 이름이
///   <c>_Name@N</c> 으로 데코레이션되어 32비트에서만 로드가 실패한다(실제로 겪은 함정).</para>
/// </remarks>
unit System.Barcode.Api;

interface

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

const
  /// <summary>네이티브 DLL 이름. 32/64 동일명 — 배포 폴더로 구분한다.</summary>
  BARCODE_DLL = 'lumibarcode.dll';

  /// <summary>오류 문구 버퍼 크기(lumi_barcode.h 와 짝).</summary>
  BC_ERRMSG_LEN = 256;

  /// <summary>zint 오류 경계 — 이 값 이상이면 실패, 1~4 는 경고.</summary>
  BC_ERROR = 5;

  /// <summary>찾을 심볼로지 비트마스크. 0 이면 DataMatrix 만 본다(우리 기본 용도).</summary>
  /// <remarks>
  ///   주의: 전부 켜면 느려지고 <b>오탐이 생긴다</b> — 본문 글자 뭉치를 1D 로 읽는 일이 있다.
  ///   주의: 아래 어느 비트에도 걸리지 않는 값(오타 난 마스크)도 <b>조용히 DataMatrix</b> 로
  ///   떨어진다 — 빈 집합을 "제한 없음"으로 읽어 전 심볼로지를 뒤지는, 가장 느리고
  ///   오탐 많은 경로로 잘못된 호출을 보내느니 기본 용도로 떨어뜨린 것이다.
  /// </remarks>
  BC_SYM_DATAMATRIX = $0001;
  BC_SYM_QRCODE     = $0002;
  BC_SYM_AZTEC      = $0004;
  BC_SYM_PDF417     = $0008;
  BC_SYM_CODE128    = $0010;
  BC_SYM_CODE39     = $0020;
  BC_SYM_EAN13      = $0040;
  BC_SYM_EAN8       = $0080;
  { 2026-12-27 부터(<see cref="BarcodeReaderFormats"/> 로 확인). UPCA 를 켜면 0 으로 시작하는 EAN-13 이
    12자리 UPC-A 로 온다 — 같은 막대다. }
  BC_SYM_ITF        = $0100;
  BC_SYM_UPCA       = $0200;
  BC_SYM_UPCE       = $0400;
  BC_SYM_CODE93     = $0800;
  BC_SYM_CODABAR    = $1000;

  /// <summary>회전·반전까지 뒤진다. 느리지만 사진 판독에는 켠다.</summary>
  BC_READ_TRY_HARDER    = $0001;
  /// <summary>한 장에서 여러 개를 찾는다. 끄면 처음 하나에서 멈춘다.</summary>
  BC_READ_MULTI         = $0002;
  /// <summary>찾았으나 못 푼 심볼도 돌려준다(<c>Ok</c>=0, 위치는 채워짐).</summary>
  BC_READ_RETURN_ERRORS = $0004;
  /// <summary>못 찾았을 때만 그림을 30도와 60도 돌려 막대 코드를 다시 찾는다. 자리는 원래 그림의 것이다.</summary>
  BC_READ_TRY_TILT      = $0008;
  /// <summary>문자 집합을 밝히지 않은 글이 UTF-8 이 아니면 한국어 완성형(CP949)으로 본다.</summary>
  BC_READ_KOREAN        = $0010;
  /// <summary><c>BC_READ_MULTI</c> 로 찾을 개수(1~255)의 자리. 0 이면 8.</summary>
  BC_READ_MAX_SHIFT     = 8;

type
  /// <summary>사각형(바·모듈). 단위는 모듈.</summary>
  TBcNativeRect = record
    X: Single;
    Y: Single;
    W: Single;
    H: Single;
  end;
  PBcNativeRect = ^TBcNativeRect;

  /// <summary>육각형 모듈(MaxiCode).</summary>
  TBcNativeHexagon = record
    CX: Single;
    CY: Single;
    Diameter: Single;
    Rotation: Integer;
  end;
  PBcNativeHexagon = ^TBcNativeHexagon;

  /// <summary>원(MaxiCode 중앙 과녁 등).</summary>
  TBcNativeCircle = record
    CX: Single;
    CY: Single;
    Diameter: Single;
    Width: Single;
  end;
  PBcNativeCircle = ^TBcNativeCircle;

  /// <summary>HRT 한 조각. 문자열은 TextOffset 이 가리키는 풀 안에 있다.</summary>
  TBcNativeText = record
    X: Single;
    Y: Single;
    FontSize: Single;
    Align: Integer;
    Rotation: Integer;
    TextOffset: Integer;
  end;
  PBcNativeText = ^TBcNativeText;

  /// <summary>인코딩 결과. 네이티브가 단일 블록으로 할당한다.</summary>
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

  /// <summary>인코딩 옵션(lumi_barcode.h 의 lumi_bc_options 와 필드 순서·타입이 같아야 한다).</summary>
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
    /// <summary>1차 메시지(NUL 종결 UTF-8). nil 이면 지정하지 않음.</summary>
    /// <remarks>
    ///   주의: <b>이 필드는 셰임 구조체의 맨 끝에 있어야 한다.</b> 중간에 끼워 넣으면
    ///   그 뒤 필드가 전부 밀려, <b>옛 DLL 이 놓여 있을 때 엉뚱한 값을 읽는다</b> —
    ///   컴파일도 로드도 통과하고 인코딩 결과만 이상해진다.
    ///   lumibarcode.dll 을 함께 배포할 것(<c>third_party\win64</c>, built by <c>third_party\src\build.ps1 -Only barcode</c>).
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

  /// <summary><c>TBcSymbol</c> 를 가리키는 포인터.</summary>
  PBcSymbol = ^TBcSymbol;
  /// <summary>
  ///   읽힌 심볼 하나. <c>lumi_barcode.h</c> 의 <c>lumi_bc_symbol</c> 과 필드 순서·타입이
  ///   같아야 한다.
  /// </summary>
  /// <remarks>
  ///   주의: <b>packed 로 선언하지 않는다.</b> x64 에서 <c>BytesLen</c> 뒤에 자연 정렬로
  ///   4바이트 구멍이 생긴다 — packed 로 선언하면 <c>Text</c> 부터 뒤 필드가 전부
  ///   4바이트씩 밀린다. sizeof 는 x64 88, x86 76 이어야 한다(헤더 배치표·
  ///   <c>test_read_layout</c> 기준).
  ///   <para>주의: 판독 성공 판정은 <c>Ok &lt;&gt; 0</c> 이다. <c>ModulePx</c> 는 성공 판별에
  ///   쓰지 않는다 — 디코드 실패 심볼도 0 이 아닐 수 있고, DataMatrix·QRCode 가 아니면
  ///   언제나 0 이다.</para>
  ///   <para>주의: <c>Bytes</c> 는 원시 바이트다 — UUID 같은 이진 데이터는 <c>Text</c> 로
  ///   받을 수 없다.</para>
  ///   <para>주의: <c>W</c>/<c>H</c> 는 코너 좌표의 차라 "덮은 픽셀 수 − 1" 이다. <c>Angle</c>
  ///   은 양수가 시계 방향이고 정수 도라 "모름"과 "정확히 0°"가 구별되지 않는다.</para>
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
    /// <summary>네 코너의 픽셀 좌표(좌상·우상·우하·좌하, 심볼 기준).</summary>
    CornerX: array[0..3] of Integer;
    CornerY: array[0..3] of Integer;
    Angle: Single;
    ModulePx: Single;
  end;

  /// <summary>판독 결과. <c>lumi_bc_read_free</c> 로 해제한다.</summary>
  PBcReadResult = ^TBcReadResult;
  /// <summary>판독 결과. 심볼 개수와 심볼 배열 포인터를 담는다.</summary>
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
  /// <summary>인코딩. 성공 0, 1~4 경고, 5 이상 실패. 실패해도 AErrMsg 는 채운다.</summary>
  lumi_bc_encode: TBcEncodeFunc = nil;
  /// <summary>결과 해제. nil 허용.</summary>
  lumi_bc_free: TBcFreeProc = nil;
  /// <summary>감싼 zint 버전 문자열.</summary>
  lumi_bc_version: TBcVersionFunc = nil;
  /// <summary>심볼로지 지원 여부(1/0).</summary>
  lumi_bc_symbology_supported: TBcSupportedFunc = nil;
  /// <summary>심볼로지 능력 비트(ZINT_CAP_*).</summary>
  lumi_bc_symbology_caps: TBcCapsFunc = nil;

  /// <summary>회색조 버퍼에서 심볼을 읽는다. 성공(0개를 찾은 것 포함) 0, 인자 오류 -1,
  ///   내부 실패 -2.</summary>
  /// <remarks>
  ///   주의: 결과는 반드시 <c>lumi_bc_read_free</c> 로 해제한다.
  ///   주의: <c>AResult</c> 는 <b>성공(0)일 때만</b> 설정된다 — 인자 오류(-1) 뿐 아니라
  ///   내부 실패(-2)에서도 설정되지 않으므로, 호출 전에 반드시 nil 로 초기화해 둔다.
  ///   주의: 호출 전 <see cref="BarcodeReaderAvailable"/> 로 확인한다. 확인 없이 부르면
  ///   구버전 DLL(판독 미포함)에서는 이 포인터가 nil 이라 AV 가 난다.
  /// </remarks>
  lumi_bc_read: TBcReadFunc = nil;
  /// <summary>lumi_bc_read 가 돌려준 결과를 해제한다. nil 허용.</summary>
  lumi_bc_read_free: TBcReadFreeProc = nil;
  /// <summary>감싼 zxing-cpp 버전 문자열.</summary>
  lumi_bc_reader_version: TBcReaderVersionFunc = nil;
  /// <summary>이 DLL 이 아는 <c>BC_SYM_*</c>. 옛 DLL 에는 없다(nil) — <see cref="BarcodeReaderFormats"/> 를 쓴다.</summary>
  lumi_bc_read_formats: TBcReadFormatsFunc = nil;

/// <summary>DLL 을 (필요하면) 로드하고 진입점이 모두 확보됐는지 반환합니다.</summary>
/// <returns>바코드 API 를 쓸 수 있으면 True.</returns>
/// <remarks>여러 번 불러도 로드는 한 번이다. 실패는 기억해 두고 매번 재시도하지 않는다.</remarks>
function BarcodeApiAvailable: Boolean;

/// <summary>DLL 로드에 실패한 사유(성공했거나 아직 시도 전이면 빈 문자열).</summary>
function BarcodeApiLoadError: string;

/// <summary>판독 진입점(<c>lumi_bc_read</c> 등)이 로드됐는지 반환합니다.</summary>
/// <returns>구버전 DLL(판독 미포함)이면 False. 이때도 인코딩은 <see cref="BarcodeApiAvailable"/>
///   가 True 면 그대로 쓸 수 있다 — 판독 유무가 인코딩 가용성에 영향을 주지 않는다.</returns>
/// <remarks>
///   주의: 이 값을 확인하지 않고 <c>lumi_bc_read</c> 를 부르면 함수 포인터가 nil 이라 AV 가
///   난다. <c>BarcodeApiAvailable</c> 과 마찬가지로 반드시 먼저 확인한 뒤 부른다.
/// </remarks>
function BarcodeReaderAvailable: Boolean;

/// <summary>읽을 수 있는 <c>BC_SYM_*</c> 의 합. 판독이 없으면 0, 종류를 더하기 전의 DLL 이면 처음 여덟 가지.</summary>
/// <remarks>주의: DLL 은 <b>모르는 비트를 조용히 무시한다</b>. 부르기 전에 이것으로 확인한다.</remarks>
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
