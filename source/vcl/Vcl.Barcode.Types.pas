/// <summary>
///   바코드 공용 타입 — 심볼로지·기하·옵션. VCL 을 알지 않는다(엔진 계층).
/// </summary>
/// <remarks>
///   기하 좌표의 단위는 <b>모듈</b>이다(1 모듈 = 1.0). 네이티브 셰임이 libzint 의
///   벡터 출력을 그렇게 정규화해 준다 — 그래야 렌더러가 "모듈 몇 개짜리 바"인지
///   정수로 알고 정수 픽셀 스냅을 할 수 있다(인쇄 판독성의 전제).
/// </remarks>
unit Vcl.Barcode.Types;

interface

{$REGION 'uses'}
uses
  System.Types;
{$ENDREGION}

type
  /// <summary>바코드 심볼로지.</summary>
  /// <remarks>
  ///   주의: <b>서수는 append-only 다.</b> published 프로퍼티의 enum 서수는 <c>.dfm</c> 에
  ///   저장되므로, 중간에 끼워 넣거나 정렬하면 기존 폼의 바코드 종류가 조용히 바뀐다.
  ///   새 심볼로지는 <b>반드시 끝에 추가</b>한다 — zint id 순서와 어긋나도 그렇게 한다.
  ///   <para>zint 상수를 그대로 노출하지 않는 이유도 같다: zint 업그레이드로 번호가
  ///   바뀌어도 우리 서수는 고정이어야 한다. 대응은 <see cref="SC_BARCODE_ZINT_ID"/>
  ///   표 하나가 맡는다.</para>
  /// </remarks>
  TBarcodeSymbology = (
    bcsCode11,                   // Code 11
    bcsC25Standard,              // 2 of 5 Standard (Matrix)
    bcsC25Inter,                 // 2 of 5 Interleaved
    bcsC25Iata,                  // 2 of 5 IATA
    bcsC25Logic,                 // 2 of 5 Data Logic
    bcsC25Ind,                   // 2 of 5 Industrial
    bcsCode39,                   // Code 39
    bcsExcode39,                 // Extended Code 39
    bcsEan8,                     // EAN-8 (European Article Number) GTIN-8
    bcsEAN2Addon,                // EAN/UPC 2-digit add-on (standalone)
    bcsEAN5Addon,                // EAN/UPC 5-digit add-on (standalone)
    bcsEan13,                    // EAN-13 (European Article Number) GTIN-13
    bcsGS1128,                   // GS1-128
    bcsCodabar,                  // Codabar
    bcsCode128,                  // Code 128
    bcsDpleit,                   // Deutsche Post Leitcode
    bcsDpident,                  // Deutsche Post Identcode
    bcsCode16K,                  // Code 16k
    bcsCode49,                   // Code 49
    bcsCode93,                   // Code 93
    bcsFlat,                     // Flattermarken
    bcsDBAROmn,                  // GS1 DataBar Omnidirectional
    bcsDBARLtd,                  // GS1 DataBar Limited
    bcsDBARExp,                  // GS1 DataBar Expanded
    bcsTelepen,                  // Telepen Alpha
    bcsUpca,                     // UPC-A
    bcsUpcaChk,                  // UPC-A including check digit
    bcsUpce,                     // UPC-E
    bcsUpceChk,                  // UPC-E including check digit
    bcsPostnet,                  // USPS (U.S. Postal Service) POSTNET
    bcsMSIPlessey,               // MSI Plessey
    bcsFim,                      // Facing Identification Mark
    bcsLogmars,                  // LOGMARS
    bcsPharma,                   // Pharmacode One-Track
    bcsPZN,                      // Pharmazentralnummer
    bcsPharmaTwo,                // Pharmacode Two-Track
    bcsCEPNET,                   // Brazilian CEPNet Postal Code
    bcsPdf417,                   // PDF417
    bcsPdf417Comp,               // Compact PDF417 (Truncated PDF417)
    bcsMaxicode,                 // MaxiCode
    bcsQrcode,                   // QR Code
    bcsCode128Ab,                // Code 128 (Suppress Code Set C)
    bcsAUSPOST,                  // Australia Post Standard Customer
    bcsAusreply,                 // Australia Post Reply Paid
    bcsAusroute,                 // Australia Post Routing
    bcsAusredirect,              // Australia Post Redirection
    bcsIsbnx,                    // ISBN
    bcsRM4SCC,                   // Royal Mail 4-State Customer Code
    bcsDatamatrix,               // Data Matrix (ECC200)
    bcsEan14,                    // EAN-14
    bcsVIN,                      // Vehicle Identification Number
    bcsCodablockf,               // Codablock-F
    bcsNVE18,                    // NVE-18 (SSCC-18)
    bcsJapanpost,                // Japanese Postal Code
    bcsKoreapost,                // Korea Post
    bcsDBARStk,                  // GS1 DataBar Stacked
    bcsDBAROmnstk,               // GS1 DataBar Stacked Omnidirectional
    bcsDBARExpstk,               // GS1 DataBar Expanded Stacked
    bcsPlanet,                   // USPS PLANET
    bcsMicropdf417,              // MicroPDF417
    bcsUSPSImail,                // USPS Intelligent Mail (OneCode)
    bcsPlessey,                  // UK Plessey
    bcsTelepenNum,               // Telepen Numeric
    bcsITF14,                    // ITF-14
    bcsKIX,                      // Dutch Post KIX Code
    bcsAztec,                    // Aztec Code
    bcsDaft,                     // DAFT Code
    bcsDPD,                      // DPD Code
    bcsMicroqr,                  // Micro QR Code
    bcsHIBC128,                  // HIBC (Health Industry Barcode) Code 128
    bcsHIBC39,                   // HIBC Code 39
    bcsHIBCDm,                   // HIBC Data Matrix
    bcsHIBCQR,                   // HIBC QR Code
    bcsHIBCPdf,                  // HIBC PDF417
    bcsHIBCMicpdf,               // HIBC MicroPDF417
    bcsHIBCBlockf,               // HIBC Codablock-F
    bcsHIBCAztec,                // HIBC Aztec Code
    bcsDotcode,                  // DotCode
    bcsHanxin,                   // Han Xin (Chinese Sensible) Code
    bcsMAILMARK2D,               // Royal Mail 2D Mailmark (CMDM) (Data Matrix)
    bcsUPUS10,                   // Universal Postal Union S10 {lint:keep}
    bcsMAILMARK4S,               // Royal Mail 4-State Mailmark
    bcsAzrune,                   // Aztec Runes
    bcsCode32,                   // Code 32
    bcsGS1128Cc,                 // GS1-128 Composite
    bcsDBAROmnCc,                // GS1 DataBar Omnidirectional Composite
    bcsDBARLtdCc,                // GS1 DataBar Limited Composite
    bcsDBARExpCc,                // GS1 DataBar Expanded Composite
    bcsUpcaCc,                   // UPC-A Composite
    bcsUpceCc,                   // UPC-E Composite
    bcsDBARStkCc,                // GS1 DataBar Stacked Composite
    bcsDBAROmnstkCc,             // GS1 DataBar Stacked Omnidirectional Composite
    bcsDBARExpstkCc,             // GS1 DataBar Expanded Stacked Composite
    bcsChannel,                  // Channel Code
    bcsCodeone,                  // Code One
    bcsGridmatrix,               // Grid Matrix
    bcsUpnqr,                    // UPNQR (Univerzalnega Plačilnega Naloga QR)
    bcsUltra,                    // Ultracode
    bcsRmqr,                     // Rectangular Micro QR Code (rMQR)
    bcsBC412,                    // IBM BC412 (SEMI T1-95)
    bcsDxfilmedge,               // DX Film Edge Barcode on 35mm and APS films
    bcsEan8Cc,                   // EAN-8 Composite
    bcsEan13Cc                  // EAN-13 Composite
  );

const
  { zint output_options 비트 — vendor/backend/zint.h 와 짝이다.
    주의: 값을 여기 두는 이유: 호출부가 매직 넘버를 쓰면 zint 업그레이드 때 어디를 고쳐야
    하는지 알 수 없다. 바뀌는 값은 한 곳에만 있어야 한다. }
  SC_BC_OUT_BIND            = $00002;   // 위아래 경계 바(스택형 사이 포함)
  SC_BC_OUT_BOX             = $00004;   // 심볼 둘레 상자
  SC_BC_OUT_QUIET_ZONES     = $00800;   // 규격 quiet zone 추가(지정 여백에 더해서)
  SC_BC_OUT_NO_QUIET_ZONES  = $01000;   // 기본 quiet zone 까지 없앤다

  SC_BARCODE_ZINT_ID: array[TBarcodeSymbology] of Integer = (
    1,                           // BARCODE_CODE11
    2,                           // BARCODE_C25STANDARD
    3,                           // BARCODE_C25INTER
    4,                           // BARCODE_C25IATA
    6,                           // BARCODE_C25LOGIC
    7,                           // BARCODE_C25IND
    8,                           // BARCODE_CODE39
    9,                           // BARCODE_EXCODE39
    10,                          // BARCODE_EAN8
    11,                          // BARCODE_EAN_2ADDON
    12,                          // BARCODE_EAN_5ADDON
    15,                          // BARCODE_EAN13
    16,                          // BARCODE_GS1_128
    18,                          // BARCODE_CODABAR
    20,                          // BARCODE_CODE128
    21,                          // BARCODE_DPLEIT
    22,                          // BARCODE_DPIDENT
    23,                          // BARCODE_CODE16K
    24,                          // BARCODE_CODE49
    25,                          // BARCODE_CODE93
    28,                          // BARCODE_FLAT
    29,                          // BARCODE_DBAR_OMN
    30,                          // BARCODE_DBAR_LTD
    31,                          // BARCODE_DBAR_EXP
    32,                          // BARCODE_TELEPEN
    34,                          // BARCODE_UPCA
    35,                          // BARCODE_UPCA_CHK
    37,                          // BARCODE_UPCE
    38,                          // BARCODE_UPCE_CHK
    40,                          // BARCODE_POSTNET
    47,                          // BARCODE_MSI_PLESSEY
    49,                          // BARCODE_FIM
    50,                          // BARCODE_LOGMARS
    51,                          // BARCODE_PHARMA
    52,                          // BARCODE_PZN
    53,                          // BARCODE_PHARMA_TWO
    54,                          // BARCODE_CEPNET
    55,                          // BARCODE_PDF417
    56,                          // BARCODE_PDF417COMP
    57,                          // BARCODE_MAXICODE
    58,                          // BARCODE_QRCODE
    60,                          // BARCODE_CODE128AB
    63,                          // BARCODE_AUSPOST
    66,                          // BARCODE_AUSREPLY
    67,                          // BARCODE_AUSROUTE
    68,                          // BARCODE_AUSREDIRECT
    69,                          // BARCODE_ISBNX
    70,                          // BARCODE_RM4SCC
    71,                          // BARCODE_DATAMATRIX
    72,                          // BARCODE_EAN14
    73,                          // BARCODE_VIN
    74,                          // BARCODE_CODABLOCKF
    75,                          // BARCODE_NVE18
    76,                          // BARCODE_JAPANPOST
    77,                          // BARCODE_KOREAPOST
    79,                          // BARCODE_DBAR_STK
    80,                          // BARCODE_DBAR_OMNSTK
    81,                          // BARCODE_DBAR_EXPSTK
    82,                          // BARCODE_PLANET
    84,                          // BARCODE_MICROPDF417
    85,                          // BARCODE_USPS_IMAIL
    86,                          // BARCODE_PLESSEY
    87,                          // BARCODE_TELEPEN_NUM
    89,                          // BARCODE_ITF14
    90,                          // BARCODE_KIX
    92,                          // BARCODE_AZTEC
    93,                          // BARCODE_DAFT
    96,                          // BARCODE_DPD
    97,                          // BARCODE_MICROQR
    98,                          // BARCODE_HIBC_128
    99,                          // BARCODE_HIBC_39
    102,                         // BARCODE_HIBC_DM
    104,                         // BARCODE_HIBC_QR
    106,                         // BARCODE_HIBC_PDF
    108,                         // BARCODE_HIBC_MICPDF
    110,                         // BARCODE_HIBC_BLOCKF
    112,                         // BARCODE_HIBC_AZTEC
    115,                         // BARCODE_DOTCODE
    116,                         // BARCODE_HANXIN
    119,                         // BARCODE_MAILMARK_2D
    120,                         // BARCODE_UPU_S10
    121,                         // BARCODE_MAILMARK_4S
    128,                         // BARCODE_AZRUNE
    129,                         // BARCODE_CODE32
    131,                         // BARCODE_GS1_128_CC
    132,                         // BARCODE_DBAR_OMN_CC
    133,                         // BARCODE_DBAR_LTD_CC
    134,                         // BARCODE_DBAR_EXP_CC
    135,                         // BARCODE_UPCA_CC
    136,                         // BARCODE_UPCE_CC
    137,                         // BARCODE_DBAR_STK_CC
    138,                         // BARCODE_DBAR_OMNSTK_CC
    139,                         // BARCODE_DBAR_EXPSTK_CC
    140,                         // BARCODE_CHANNEL
    141,                         // BARCODE_CODEONE
    142,                         // BARCODE_GRIDMATRIX
    143,                         // BARCODE_UPNQR
    144,                         // BARCODE_ULTRA
    145,                         // BARCODE_RMQR
    146,                         // BARCODE_BC412
    147,                         // BARCODE_DXFILMEDGE
    148,                         // BARCODE_EAN8_CC
    149   // BARCODE_EAN13_CC
  );

  SC_BARCODE_NAME: array[TBarcodeSymbology] of string = (
    'Code 11',
    '2 of 5 Standard (Matrix)',
    '2 of 5 Interleaved',
    '2 of 5 IATA',
    '2 of 5 Data Logic',
    '2 of 5 Industrial',
    'Code 39',
    'Extended Code 39',
    'EAN-8 (European Article Number) GTIN-8',
    'EAN/UPC 2-digit add-on (standalone)',
    'EAN/UPC 5-digit add-on (standalone)',
    'EAN-13 (European Article Number) GTIN-13',
    'GS1-128',
    'Codabar',
    'Code 128',
    'Deutsche Post Leitcode',
    'Deutsche Post Identcode',
    'Code 16k',
    'Code 49',
    'Code 93',
    'Flattermarken',
    'GS1 DataBar Omnidirectional',
    'GS1 DataBar Limited',
    'GS1 DataBar Expanded',
    'Telepen Alpha',
    'UPC-A',
    'UPC-A including check digit',
    'UPC-E',
    'UPC-E including check digit',
    'USPS (U.S. Postal Service) POSTNET',
    'MSI Plessey',
    'Facing Identification Mark',
    'LOGMARS',
    'Pharmacode One-Track',
    'Pharmazentralnummer',
    'Pharmacode Two-Track',
    'Brazilian CEPNet Postal Code',
    'PDF417',
    'Compact PDF417 (Truncated PDF417)',
    'MaxiCode',
    'QR Code',
    'Code 128 (Suppress Code Set C)',
    'Australia Post Standard Customer',
    'Australia Post Reply Paid',
    'Australia Post Routing',
    'Australia Post Redirection',
    'ISBN',
    'Royal Mail 4-State Customer Code',
    'Data Matrix (ECC200)',
    'EAN-14',
    'Vehicle Identification Number',
    'Codablock-F',
    'NVE-18 (SSCC-18)',
    'Japanese Postal Code',
    'Korea Post',
    'GS1 DataBar Stacked',
    'GS1 DataBar Stacked Omnidirectional',
    'GS1 DataBar Expanded Stacked',
    'USPS PLANET',
    'MicroPDF417',
    'USPS Intelligent Mail (OneCode)',
    'UK Plessey',
    'Telepen Numeric',
    'ITF-14',
    'Dutch Post KIX Code',
    'Aztec Code',
    'DAFT Code',
    'DPD Code',
    'Micro QR Code',
    'HIBC (Health Industry Barcode) Code 128',
    'HIBC Code 39',
    'HIBC Data Matrix',
    'HIBC QR Code',
    'HIBC PDF417',
    'HIBC MicroPDF417',
    'HIBC Codablock-F',
    'HIBC Aztec Code',
    'DotCode',
    'Han Xin (Chinese Sensible) Code',
    'Royal Mail 2D Mailmark (CMDM) (Data Matrix)',
    'Universal Postal Union S10',
    'Royal Mail 4-State Mailmark',
    'Aztec Runes',
    'Code 32',
    'GS1-128 Composite',
    'GS1 DataBar Omnidirectional Composite',
    'GS1 DataBar Limited Composite',
    'GS1 DataBar Expanded Composite',
    'UPC-A Composite',
    'UPC-E Composite',
    'GS1 DataBar Stacked Composite',
    'GS1 DataBar Stacked Omnidirectional Composite',
    'GS1 DataBar Expanded Stacked Composite',
    'Channel Code',
    'Code One',
    'Grid Matrix',
    'UPNQR (Univerzalnega Plačilnega Naloga QR)',
    'Ultracode',
    'Rectangular Micro QR Code (rMQR)',
    'IBM BC412 (SEMI T1-95)',
    'DX Film Edge Barcode on 35mm and APS films',
    'EAN-8 Composite',
    'EAN-13 Composite'
  );
type
  /// <summary>사각형(바·모듈). 좌표·크기 단위는 모듈.</summary>
  TBarcodeRect = record
    X: Single;
    Y: Single;
    W: Single;
    H: Single;
  end;

  /// <summary>육각형 모듈 — MaxiCode 전용.</summary>
  TBarcodeHexagon = record
    CX: Single;
    CY: Single;
    Diameter: Single;   // 짧은(최소) 지름
    Rotation: Integer;  // 0/90/180/270
  end;

  /// <summary>원 — MaxiCode 중앙 과녁 등.</summary>
  TBarcodeCircle = record
    CX: Single;
    CY: Single;
    Diameter: Single;
    Width: Single;      // 둘레 두께. 0 이면 채움
  end;

  /// <summary>사람이 읽는 텍스트(HRT) 한 조각.</summary>
  TBarcodeText = record
    X: Single;          // Align 기준
    Y: Single;          // baseline 기준
    FontSize: Single;   // 모듈 단위 — 렌더러가 배율만 곱하면 된다
    Align: Integer;     // 0=가운데 1=왼쪽 2=오른쪽
    Rotation: Integer;
    Text: string;
  end;

  /// <summary>인코딩 결과 기하. 값 레코드라 캐시·스레드 이동이 자유롭다.</summary>
  /// <remarks>
  ///   실패해도 예외를 던지지 않는다 — <see cref="ErrorCode"/> 를 본다. 디자이너에서
  ///   잘못된 데이터를 넣어도 폼이 죽으면 안 되기 때문이다.
  /// </remarks>
  TBarcodeGeometry = record
    /// <summary>전체 크기(모듈 단위).</summary>
    Width: Single;
    Height: Single;
    /// <summary>2D 모듈 격자. 1D 는 Rows=1.</summary>
    Rows: Integer;
    Columns: Integer;

    Rects: TArray<TBarcodeRect>;
    Hexagons: TArray<TBarcodeHexagon>;
    Circles: TArray<TBarcodeCircle>;
    Texts: TArray<TBarcodeText>;

    /// <summary>0=성공. 1~4=경고(결과는 유효). 5 이상=실패(기하 없음).</summary>
    ErrorCode: Integer;
    /// <summary>zint 가 알린 사유. 성공이면 빈 문자열.</summary>
    ErrorText: string;

    /// <summary>실패(ErrorCode >= 5)가 아니면 True — 그릴 수 있다는 뜻.</summary>
    function IsValid: Boolean;
    /// <summary>그릴 요소가 하나라도 있는지.</summary>
    function IsEmpty: Boolean;
  end;


  /// <summary>심볼로지 능력 — zint 가 알려 주는 값이다(우리가 목록으로 갖지 않는다).</summary>
  /// <remarks>
  ///   "이 심볼로지가 매트릭스인가", "GS1 데이터를 받는가" 같은 판정을 호출부가
  ///   하드코딩 목록으로 들고 있으면 zint 업그레이드마다 어긋난다. 아는 쪽에 묻는다.
  /// </remarks>
  TBarcodeCap = (
    bccHrt,              // 사람이 읽는 텍스트를 낸다
    bccStackable,        // 스택형
    bccEanUpc,           // EAN/UPC 계열
    bccComposite,        // Composite 데이터 가능
    bccEci,              // ECI 지원
    bccGs1,              // GS1 데이터 지원
    bccDotty,            // 점 출력 가능
    bccQuietZones,       // 기본 quiet zone 을 갖는다
    bccFixedRatio,       // 가로세로 비가 고정(매트릭스형 힌트)
    bccReaderInit,       // Reader Initialisation
    bccFullMultibyte,
    bccMask,
    bccStructApp,        // Structured Append
    bccCompliantHeight,
    bccBindable
  );
  /// <summary>TBarcodeCap 값들의 집합이다.</summary>
  TBarcodeCaps = set of TBarcodeCap;

  /// <summary>인코딩 옵션. 기본값(Default)이면 zint 기본을 쓴다.</summary>
  TBarcodeOptions = record
    /// <summary>심볼 높이(모듈). 0 이면 zint 기본.</summary>
    Height: Integer;
    /// <summary>좌우 여백(모듈). -1 이면 zint 기본(심볼로지별 quiet zone).</summary>
    WhitespaceWidth: Integer;
    /// <summary>상하 여백(모듈). -1 이면 zint 기본.</summary>
    WhitespaceHeight: Integer;
    /// <summary>테두리 두께(모듈).</summary>
    BorderWidth: Integer;
    /// <summary>zint output_options 비트.</summary>
    OutputOptions: Integer;
    /// <summary>zint input_mode.</summary>
    InputMode: Integer;
    /// <summary>Extended Channel Interpretation. 0=없음.</summary>
    Eci: Integer;
    /// <summary>심볼로지별 특수 옵션(오류정정 수준 등). 0 이면 zint 기본.</summary>
    Option1: Integer;
    Option2: Integer;
    Option3: Integer;
    /// <summary>HRT 표시 여부.</summary>
    ShowText: Boolean;

    /// <summary>
    ///   1차 메시지. 빈 문자열이면 지정하지 않은 것이다.
    /// </summary>
    /// <remarks>
    ///   <para>두 군데서 쓴다:</para>
    ///   <para>① <b>GS1 Composite</b>(<c>bcs*Cc</c>) — <b>선형 성분</b>의 데이터가 여기
    ///   들어가고, <c>Encode</c> 의 <c>AData</c> 는 <b>2D 성분</b>이 된다. 순서를 뒤집기
    ///   쉬운데, 비우면 <c>No primary (linear component)</c> 로 실패하므로 조용히
    ///   틀리지는 않는다.</para>
    ///   <para>② <b>MaxiCode 모드 2·3</b> — 우편번호·국가코드·서비스코드를 이어 붙인
    ///   구조화 캐리어 메시지.</para>
    ///   <para>주의: 127바이트(UTF-8)까지다. 넘으면 <b>잘리지 않고 인코딩이 실패</b>한다 —
    ///   잘린 채 성공하면 전혀 다른 코드가 나온다.</para>
    /// </remarks>
    Primary: string;

    /// <summary>zint 기본을 그대로 쓰는 옵션.</summary>
    class function Create: TBarcodeOptions; static;
  end;

/// <summary>심볼로지의 사람이 읽는 이름.</summary>
/// <param name="ASymbology">대상 심볼로지.</param>
/// <returns>표시 이름(영문 — zint 원문 주석에서 왔다).</returns>
function SCBarcodeName(ASymbology: TBarcodeSymbology): string;

/// <summary>zint 능력 비트를 델파이 집합으로 옮긴다.</summary>
/// <param name="ABits">네이티브가 돌려준 ZINT_CAP_* 비트.</param>
/// <returns>대응하는 능력 집합.</returns>
function SCBarcodeCapsFromBits(ABits: Cardinal): TBarcodeCaps;

implementation

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

{$REGION 'TBarcodeGeometry'}
function TBarcodeGeometry.IsValid: Boolean;
begin
  Result := ErrorCode < 5;
end;

function TBarcodeGeometry.IsEmpty: Boolean;
begin
  Result := (Length(Rects) = 0) and (Length(Hexagons) = 0) and (Length(Circles) = 0);
end;
{$ENDREGION}

{$REGION 'TBarcodeOptions'}
class function TBarcodeOptions.Create: TBarcodeOptions;
begin
  Result := Default(TBarcodeOptions);
  { 주의: -1 이 "zint 기본을 쓰라"는 뜻이다. 0 은 "여백 없음"이라는 <b>유효한 값</b>이므로
    제로필을 그대로 쓰면 quiet zone 이 사라져 리더가 못 읽는다. }
  Result.WhitespaceWidth := -1;
  Result.WhitespaceHeight := -1;
  Result.ShowText := True;
end;
{$ENDREGION}

function SCBarcodeName(ASymbology: TBarcodeSymbology): string;
begin
  Result := SC_BARCODE_NAME[ASymbology];
end;

function SCBarcodeCapsFromBits(ABits: Cardinal): TBarcodeCaps;
const
  { ZINT_CAP_* — vendor/backend/zint.h 와 짝이다. 값이 바뀌면 여기도 바꿔야 한다. }
  CBits: array[TBarcodeCap] of Cardinal = (
    $0001, $0002, $0004, $0008, $0010, $0020, $0040, $0080,
    $0100, $0200, $0400, $0800, $1000, $2000, $4000);
begin
  Result := [];
  for var LCap := Low(TBarcodeCap) to High(TBarcodeCap) do
  begin
    if (ABits and CBits[LCap]) <> 0 then
    begin
      Include(Result, LCap);
    end;
  end;
end;

end.
