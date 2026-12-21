/// <summary>
///   심볼로지별 <b>타입 있는 옵션</b>. zint 의 <c>Option1</c>·<c>Option2</c>·<c>Option3</c>
///   가 심볼로지마다 다른 뜻을 갖는데, 그 대응표를 여기 한 곳에 둔다.
/// </summary>
/// <remarks>
///   <para>주의: <c>TBarcodeOptions.Option1</c> 은 <b>번호일 뿐 뜻이 없다</b> — QR 에서는
///   오류정정 수준(1~4), PDF417 에서는 0~8, MaxiCode 에서는 모드(2~6), Aztec 에서는
///   수준(1~4)이다. 호출부가 각자 이 규약을 외워 넣으면 <b>틀려도 바코드가 나온다</b>
///   (다른 등급으로 인코딩될 뿐이라 눈으로 구분되지 않는다). 그래서 대응을
///   <c>ToOptions</c> 안으로 감춘다.</para>
///
///   <para>주의: <b>이 표가 곧 진실이다.</b> 대응을 호출부마다 따로 두면 틀리기 쉽다 —
///   PDF417 은 <c>Auto</c> 가 열거형 0번이라 서수를 그대로 넘기면 한 칸씩 밀리고,
///   DataMatrix 는 zint 가 DMRE 크기를 목록에 끼워 넣어 9번째부터 어긋난다.
///   둘 다 "바코드는 나오는데 등급·크기가 지정한 것과 다른" 모습이라
///   빌드로도 눈으로도 잡히지 않는다.</para>
///
///   <para>각 레코드는 <c>Create</c> 로 만들고 <c>ToOptions</c> 로 엔진 옵션을 얻는다.
///   <c>ToOptions</c> 는 <b>지정하지 않은 값을 건드리지 않는다</b> — 기본은 zint 자동이다.</para>
/// </remarks>
unit Vcl.Barcode.Options;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Barcode.Types;
{$ENDREGION}

type
{$REGION 'QR'}
  /// <summary>QR 오류정정 수준.</summary>
  /// <remarks>zint <c>Option1</c> = 1(L)·2(M)·3(Q)·4(H). 복원율은 약 7·15·25·30% 다.</remarks>
  TBarcodeQRErrorLevel = (
    /// <summary>L — 약 7% 복원. 데이터가 가장 많이 들어간다.</summary>
    qelLow,
    /// <summary>M — 약 15% 복원. zint 기본이다.</summary>
    qelMedium,
    /// <summary>Q — 약 25% 복원.</summary>
    qelQuartile,
    /// <summary>H — 약 30% 복원. 로고를 얹을 때 쓴다.</summary>
    qelHigh
  );

  /// <summary>QR·MicroQR·rMQR 공통 옵션.</summary>
  TBarcodeQROptions = record
    /// <summary>오류정정 수준.</summary>
    ErrorLevel: TBarcodeQRErrorLevel;
    /// <summary>버전(심볼 크기) 1~40. <b>0 이면 자동</b>.</summary>
    /// <remarks>주의: 버전을 고정하면 데이터가 그 크기에 안 들어갈 때 <b>인코딩이 실패</b>한다 —
    ///   크기를 맞추려다 바코드가 통째로 사라지는 쪽이 흔한 실수다.</remarks>
    Version: Integer;
    /// <summary>Extended Channel Interpretation. 0 이면 지정하지 않음.</summary>
    Eci: Integer;
    /// <summary>한자·가나를 압축해 담는다(Latin-1·바이너리 데이터에도 적용).</summary>
    FullMultibyte: Boolean;

    /// <summary>기본값 — 오류정정 M, 버전 자동.</summary>
    class function Create: TBarcodeQROptions; static;
    /// <summary>엔진 옵션으로 옮긴다.</summary>
    function ToOptions: TBarcodeOptions;
  end;
{$ENDREGION}

{$REGION 'PDF417'}
  /// <summary>PDF417 오류정정 수준.</summary>
  /// <remarks>
  ///   주의: zint <c>Option1</c> 은 <b>0~8</b> 이고 <c>-1</c> 이 자동이다. 그래서
  ///   <c>pelAuto</c> 를 <c>Ord</c> 로 넘기면 <b>0(가장 약한 수준)</b> 이 된다 —
  ///   실제로 그렇게 한 칸씩 밀려 있었다. <c>ToOptions</c> 가 자동을 -1 로 바꾼다.
  /// </remarks>
  TBarcodePdf417ErrorLevel = (
    /// <summary>데이터 길이에 맞춰 zint 가 고른다.</summary>
    pelAuto,
    pelLevel0,
    pelLevel1,
    pelLevel2,
    pelLevel3,
    pelLevel4,
    pelLevel5,
    pelLevel6,
    pelLevel7,
    pelLevel8
  );

  /// <summary>PDF417·MicroPDF417 옵션.</summary>
  TBarcodePdf417Options = record
    /// <summary>오류정정 수준.</summary>
    ErrorLevel: TBarcodePdf417ErrorLevel;
    /// <summary>데이터 열 수 1~30. 0 이면 자동.</summary>
    Columns: Integer;
    /// <summary>행 수 3~90. 0 이면 자동.</summary>
    Rows: Integer;
    /// <summary>Extended Channel Interpretation. 0 이면 지정하지 않음.</summary>
    Eci: Integer;
    /// <summary>한 행의 높이(모듈). 0 이면 zint 기본(PDF417 3X · MicroPDF417 2X).</summary>
    /// <remarks>
    ///   주의: <b>PDF417 은 적층형이라 세로 크기를 바꿀 수 있다.</b> QR·DataMatrix 처럼
    ///   모듈이 정사각이어야 하는 매트릭스형과 다르다 — 각 행을 선형 코드처럼 읽으므로
    ///   행이 높아져도 판독에 지장이 없다.
    ///   <para>규격(ISO/IEC 15438) 최소는 3X 다. 그보다 낮추면 zint 가
    ///   <c>ZINT_WARN_NONCOMPLIANT</c>(경고)를 내지만 심볼은 정상적으로 나온다.
    ///   <b>상한은 없다</b>.</para>
    ///   <para>주의: <b>행 수가 아니라 행 하나의 높이</b>다. <see cref="Rows"/> 가 0(자동)이면
    ///   행 수를 미리 알 수 없어 전체 높이로는 지정할 방법이 없기 때문이다. zint 의
    ///   <c>HEIGHTPERROW_MODE</c> 로 넘어간다.</para>
    /// </remarks>
    RowHeight: Integer;

    /// <summary>기본값 — 전부 자동.</summary>
    class function Create: TBarcodePdf417Options; static;
    /// <summary>엔진 옵션으로 옮긴다.</summary>
    function ToOptions: TBarcodeOptions;
  end;
{$ENDREGION}

{$REGION 'DataMatrix'}
  /// <summary>DataMatrix 심볼 크기.</summary>
  /// <remarks>
  ///   주의: <b>순서가 zint 표와 같아야 한다.</b> <c>ToOptions</c> 가 서수를 그대로
  ///   <c>Option2</c> 로 넘긴다(자동은 0). zint 는 정사각과 직사각(DMRE)을 <b>섞어</b>
  ///   나열하므로 "정사각 먼저, 직사각 나중" 식으로 적으면 9번째부터 어긋난다 —
  ///   지정한 것과 다른 크기가 나오는데 바코드 자체는 멀쩡해 보인다.
  ///   원본은 <c>dll/barcode/third_party/backend/dmatrix.h</c> 의
  ///   <c>dm_matrixH</c>/<c>dm_matrixW</c> 다. zint 를 올리면 이 표를 대조할 것.
  /// </remarks>
  TBarcodeDataMatrixSize = (
    /// <summary>데이터에 맞춰 zint 가 고른다.</summary>
    dmsAuto,
    dms10x10, dms12x12, dms8x18,  dms14x14,
    dms8x32,  dms16x16, dms12x26, dms18x18,
    dms8x48,  dms20x20, dms12x36, dms8x64,
    dms22x22, dms16x36, dms8x80,  dms24x24,
    dms8x96,  dms12x64, dms26x26, dms20x36,
    dms16x48, dms8x120, dms20x44, dms32x32,
    dms16x64, dms8x144, dms12x88, dms26x40,
    dms22x48, dms24x48, dms20x64, dms36x36,
    dms26x48, dms24x64, dms40x40, dms26x64,
    dms44x44, dms48x48, dms52x52, dms64x64,
    dms72x72, dms80x80, dms88x88, dms96x96,
    dms104x104, dms120x120, dms132x132, dms144x144
  );

  /// <summary>DataMatrix 자동 크기 선택 방식.</summary>
  TBarcodeDataMatrixShape = (
    /// <summary>정사각·직사각 모두 후보. DMRE 는 제외한다(zint 기본).</summary>
    dmshAny,
    /// <summary>정사각만 고른다.</summary>
    dmshSquare,
    /// <summary>DMRE(확장 직사각) 크기까지 후보에 넣는다.</summary>
    dmshDmre
  );

  /// <summary>DataMatrix 옵션.</summary>
  TBarcodeDataMatrixOptions = record
    /// <summary>심볼 크기. <c>dmsAuto</c> 면 <c>Shape</c> 가 후보를 정한다.</summary>
    Size: TBarcodeDataMatrixSize;
    /// <summary>자동일 때 어떤 크기를 후보로 볼지.</summary>
    Shape: TBarcodeDataMatrixShape;
    /// <summary>Extended Channel Interpretation. 0 이면 지정하지 않음.</summary>
    /// <remarks>UTF-8 데이터는 26 이다.</remarks>
    Eci: Integer;

    /// <summary>기본값 — 크기 자동.</summary>
    class function Create: TBarcodeDataMatrixOptions; static;
    /// <summary>엔진 옵션으로 옮긴다.</summary>
    function ToOptions: TBarcodeOptions;
  end;
{$ENDREGION}

{$REGION 'Aztec'}
  /// <summary>Aztec 오류정정 수준.</summary>
  /// <remarks>
  ///   주의: zint 는 <b>수준 1~4</b> 를 받지 백분율을 받지 않는다(1=10%, 2=23%, 3=36%, 4=50%).
  ///   백분율을 그대로 넘기면 범위를 벗어나 인코딩이 실패한다.
  /// </remarks>
  TBarcodeAztecErrorLevel = (
    /// <summary>데이터 길이에 맞춰 zint 가 고른다(약 23%).</summary>
    aelAuto,
    /// <summary>약 10%.</summary>
    aelPercent10,
    /// <summary>약 23%.</summary>
    aelPercent23,
    /// <summary>약 36%.</summary>
    aelPercent36,
    /// <summary>약 50%.</summary>
    aelPercent50
  );

  /// <summary>Aztec·Aztec Rune 옵션.</summary>
  TBarcodeAztecOptions = record
    /// <summary>오류정정 수준.</summary>
    ErrorLevel: TBarcodeAztecErrorLevel;
    /// <summary>심볼 크기 1~36. 0 이면 자동.</summary>
    /// <remarks>1~4 는 컴팩트 Aztec, 5~36 은 전체 Aztec 의 레이어 수다.</remarks>
    Size: Integer;
    /// <summary>Extended Channel Interpretation. 0 이면 지정하지 않음.</summary>
    Eci: Integer;
    /// <summary>한자·가나를 압축해 담는다.</summary>
    FullMultibyte: Boolean;

    /// <summary>기본값 — 전부 자동.</summary>
    class function Create: TBarcodeAztecOptions; static;
    /// <summary>엔진 옵션으로 옮긴다.</summary>
    function ToOptions: TBarcodeOptions;
  end;
{$ENDREGION}

{$REGION 'MaxiCode'}
  /// <summary>MaxiCode 모드.</summary>
  /// <remarks>zint <c>Option1</c> = 2~6. 모드 2·3 은 우편번호를 담는 구조화 캐리어 메시지다.</remarks>
  TBarcodeMaxiCodeMode = (
    /// <summary>모드 2 — 숫자 우편번호(미국).</summary>
    mcmMode2,
    /// <summary>모드 3 — 영숫자 우편번호(그 외 국가).</summary>
    mcmMode3,
    /// <summary>모드 4 — 표준 심볼. 기본값이다.</summary>
    mcmMode4,
    /// <summary>모드 5 — 강화된 오류정정.</summary>
    mcmMode5,
    /// <summary>모드 6 — 리더 프로그래밍.</summary>
    mcmMode6
  );

  /// <summary>MaxiCode 옵션.</summary>
  TBarcodeMaxiCodeOptions = record
    /// <summary>모드.</summary>
    Mode: TBarcodeMaxiCodeMode;
    /// <summary>Extended Channel Interpretation. 0 이면 지정하지 않음.</summary>
    Eci: Integer;

    /// <summary>기본값 — 모드 4.</summary>
    class function Create: TBarcodeMaxiCodeOptions; static;
    /// <summary>엔진 옵션으로 옮긴다.</summary>
    function ToOptions: TBarcodeOptions;
  end;
{$ENDREGION}

{$REGION 'GS1'}
  /// <summary>GS1 데이터에서 응용 식별자(AI)를 어떤 괄호로 적을지.</summary>
  TBarcodeGS1Syntax = (
    /// <summary>대괄호 — <c>[01]09501101530003</c>. zint 기본이다.</summary>
    gsBracket,
    /// <summary>소괄호 — <c>(01)09501101530003</c>. GS1 문서 표기이자 사람이 쓰는 꼴이다.</summary>
    gsParenthesis
  );
{$ENDREGION}

{$REGION '회전'}
  /// <summary>심볼을 돌려 그리는 각도.</summary>
  /// <remarks>
  ///   주의: <b>90도 단위만 둔다.</b> 임의 각도로 돌리면 모듈 경계가 픽셀 격자에 맞지 않아
  ///   바 폭이 들쭉날쭉해지고, 그 순간 판독이 무너진다(리더는 절대 폭이 아니라 폭
  ///   <b>비율</b>로 해독한다). 세로 라벨처럼 실제로 필요한 것은 사분면 회전이다.
  /// </remarks>
  TBarcodeAngle = (
    /// <summary>돌리지 않음.</summary>
    ba0,
    /// <summary>시계방향 90도 — 아래에서 위로 읽는 세로 배치.</summary>
    ba90,
    /// <summary>180도.</summary>
    ba180,
    /// <summary>시계방향 270도 — 위에서 아래로 읽는 세로 배치.</summary>
    ba270
  );
{$ENDREGION}

{$REGION 'HRT'}
  /// <summary>사람이 읽는 텍스트(HRT)를 심볼의 어느 쪽에 둘지.</summary>
  TBarcodeTextPosition = (
    /// <summary>zint 가 정한 자리 그대로 — 대개 심볼 아래다.</summary>
    btpDefault,
    /// <summary>심볼 위. 심볼을 아래로 밀어 자리를 만든다.</summary>
    btpTop
  );

{$ENDREGION}

{$REGION 'Composite'}
  /// <summary>GS1 Composite 의 2D 성분 방식.</summary>
  /// <remarks>
  ///   zint <c>Option1</c> = 1(CC-A)·2(CC-B)·3(CC-C). 담을 수 있는 양이 A &lt; B &lt; C 다.
  ///   주의: CC-C 는 <b>GS1-128 위에만</b> 얹을 수 있다 — DataBar 계열에 지정하면 실패한다.
  /// </remarks>
  TBarcodeCompositeMode = (
    /// <summary>데이터 길이에 맞춰 zint 가 고른다. 대개 이대로 둔다.</summary>
    ccmAuto,
    /// <summary>CC-A — MicroPDF417 기반의 가장 작은 형식.</summary>
    ccmCcA,
    /// <summary>CC-B — MicroPDF417 기반. CC-A 보다 많이 담는다.</summary>
    ccmCcB,
    /// <summary>CC-C — PDF417 기반. GS1-128 전용이다.</summary>
    ccmCcC
  );

  /// <summary>
  ///   GS1 Composite 옵션 — 선형 성분과 2D 성분이 <b>한 심볼</b>로 인코딩된다.
  /// </summary>
  /// <remarks>
  ///   주의: <b>데이터가 둘이다.</b> 2D 성분은 <c>Encode</c> 의 <c>AData</c> 로, 선형 성분은
  ///   여기 <see cref="Linear"/> 로 넣는다. 순서를 뒤집으면 zint 가
  ///   <c>No primary (linear component)</c> 로 실패하거나 선형에 안 맞는 데이터라며
  ///   거부하므로, 조용히 틀리지는 않는다.
  /// </remarks>
  TBarcodeCompositeOptions = record
    /// <summary>2D 성분 방식.</summary>
    Mode: TBarcodeCompositeMode;
    /// <summary>선형 성분 데이터. 비우면 인코딩이 실패한다.</summary>
    /// <remarks>심볼로지가 요구하는 형식을 지켜야 한다 — EAN-13 이면 숫자 12~13자리,
    ///   GS1-128·DataBar 면 AI 를 갖춘 GS1 데이터다.</remarks>
    Linear: string;
    /// <summary>AI 를 어떤 괄호로 적었는지. 2D 성분과 선형 성분에 함께 적용된다.</summary>
    GS1Syntax: TBarcodeGS1Syntax;

    /// <summary>기본값 — 방식 자동, AI 는 소괄호.</summary>
    class function Create: TBarcodeCompositeOptions; static;
    /// <summary>엔진 옵션으로 옮긴다.</summary>
    /// <remarks>Composite 는 언제나 GS1 데이터라 <c>InputMode</c> 를 함께 세운다.</remarks>
    function ToOptions: TBarcodeOptions;
  end;
{$ENDREGION}

const
  /// <summary>QR 오류정정 수준 → zint <c>Option1</c>.</summary>
  SC_BARCODE_QR_ECC: array[TBarcodeQRErrorLevel] of Integer = (1, 2, 3, 4);

  /// <summary>Aztec 오류정정 수준 → zint <c>Option1</c>. 자동은 0(지정하지 않음).</summary>
  SC_BARCODE_AZTEC_ECC: array[TBarcodeAztecErrorLevel] of Integer = (0, 1, 2, 3, 4);

  /// <summary>MaxiCode 모드 → zint <c>Option1</c>.</summary>
  SC_BARCODE_MAXICODE_MODE: array[TBarcodeMaxiCodeMode] of Integer = (2, 3, 4, 5, 6);

  /// <summary>Composite 2D 성분 방식 → zint <c>Option1</c>. 자동은 0(지정하지 않음).</summary>
  SC_BARCODE_COMPOSITE_MODE: array[TBarcodeCompositeMode] of Integer = (0, 1, 2, 3);

  /// <summary>zint <c>input_mode</c> — 데이터를 GS1 로 해석한다.</summary>
  SC_BARCODE_GS1_MODE = 2;
  /// <summary>zint <c>input_mode</c> 비트 — AI 를 소괄호로 적는다.</summary>
  SC_BARCODE_GS1PARENS_MODE = $0010;
  /// <summary>zint <c>input_mode</c> — 데이터가 UTF-8 이다.</summary>
  SC_BARCODE_UNICODE_MODE = 1;
  /// <summary>zint <c>input_mode</c> 비트 — <c>Height</c> 를 <b>행 하나</b>의 높이로 읽는다.</summary>
  SC_BARCODE_HEIGHTPERROW_MODE = $0040;
  /// <summary>
  ///   zint <c>input_mode</c> 의 <b>낮은 세 비트</b> — 자료 해석 방식(Data/Unicode/GS1).
  /// </summary>
  /// <remarks>
  ///   주의: 이 자리는 <b>비트 플래그가 아니라 값</b>이다(0=Data · 1=Unicode · 2=GS1).
  ///   그 위(<c>$0008</c> 이상)는 플래그다. 해석 방식을 바꿀 때 <c>InputMode</c> 를
  ///   통째로 대입하면 위쪽 <b>플래그가 함께 지워진다</b>.
  /// </remarks>
  SC_BARCODE_INPUT_MODE_MASK = $0007;

  /// <summary>zint <c>Option3</c> — 한자·가나 압축을 켠다.</summary>
  SC_BARCODE_FULL_MULTIBYTE = 200;
  /// <summary>zint <c>Option3</c> — DataMatrix 자동 선택에서 정사각만 본다.</summary>
  SC_BARCODE_DM_SQUARE = 100;
  /// <summary>zint <c>Option3</c> — DataMatrix 자동 선택에 DMRE 를 넣는다.</summary>
  SC_BARCODE_DM_DMRE = 101;

  /// <summary>UTF-8 을 뜻하는 ECI 번호.</summary>
  SC_BARCODE_ECI_UTF8 = 26;

type
{$REGION 'published 설정 객체'}
  /// <summary>디자이너에 노출되는 심볼로지 설정의 공통 조상.</summary>
  /// <remarks>
  ///   주의: 레코드는 <c>published</c> 될 수 없다 — 그래서 값은 레코드로 두고, 디자이너에
  ///   내보낼 표면만 이 <c>TPersistent</c> 가지로 감싼다. 값을 바꾸면
  ///   <see cref="OnChange"/> 로 알려 소유 컨트롤이 다시 인코딩하게 한다.
  /// </remarks>
  TBarcodeSettings = class(TPersistent)
  private
    FOnChange: TNotifyEvent;
  protected
    /// <summary>값이 바뀌었음을 소유자에게 알린다.</summary>
    procedure Changed;
  public
    /// <summary>값이 바뀔 때 발생. 소유 컨트롤이 재인코딩에 쓴다.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  /// <summary>QR·MicroQR·rMQR 설정.</summary>
  TBarcodeQRSettings = class(TBarcodeSettings)
  private
    FValue: TBarcodeQROptions;

    function  GetEci: Integer;
    function  GetErrorLevel: TBarcodeQRErrorLevel;
    function  GetFullMultibyte: Boolean;
    function  GetVersion: Integer;
    procedure SetEci(const AValue: Integer);
    procedure SetErrorLevel(const AValue: TBarcodeQRErrorLevel);
    procedure SetFullMultibyte(const AValue: Boolean);
    procedure SetVersion(const AValue: Integer);
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>엔진 옵션으로 옮긴다.</summary>
    function  ToOptions: TBarcodeOptions;
    /// <summary>레코드 값 그대로.</summary>
    property Value: TBarcodeQROptions read FValue write FValue;
  published
    /// <summary>오류정정 수준. 로고를 얹으면 <c>qelHigh</c> 가 필요하다.</summary>
    property ErrorLevel: TBarcodeQRErrorLevel read GetErrorLevel write SetErrorLevel
      default qelMedium;
    /// <summary>버전(심볼 크기) 1~40. 0 이면 자동.</summary>
    property Version: Integer read GetVersion write SetVersion default 0;
    /// <summary>Extended Channel Interpretation. 0 이면 지정하지 않음.</summary>
    property Eci: Integer read GetEci write SetEci default 0;
    /// <summary>한자·가나 압축을 켤지.</summary>
    property FullMultibyte: Boolean read GetFullMultibyte write SetFullMultibyte default False;
  end;

  /// <summary>PDF417·MicroPDF417 설정.</summary>
  TBarcodePdf417Settings = class(TBarcodeSettings)
  private
    FValue: TBarcodePdf417Options;

    function  GetColumns: Integer;
    function  GetEci: Integer;
    function  GetErrorLevel: TBarcodePdf417ErrorLevel;
    function  GetRowHeight: Integer;
    function  GetRows: Integer;
    procedure SetColumns(const AValue: Integer);
    procedure SetEci(const AValue: Integer);
    procedure SetErrorLevel(const AValue: TBarcodePdf417ErrorLevel);
    procedure SetRowHeight(const AValue: Integer);
    procedure SetRows(const AValue: Integer);
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>엔진 옵션으로 옮긴다.</summary>
    function  ToOptions: TBarcodeOptions;
    /// <summary>레코드 값 그대로.</summary>
    property Value: TBarcodePdf417Options read FValue write FValue;
  published
    /// <summary>오류정정 수준.</summary>
    property ErrorLevel: TBarcodePdf417ErrorLevel read GetErrorLevel write SetErrorLevel
      default pelAuto;
    /// <summary>데이터 열 수 1~30. 0 이면 자동.</summary>
    property Columns: Integer read GetColumns write SetColumns default 0;
    /// <summary>행 수 3~90. 0 이면 자동.</summary>
    property Rows: Integer read GetRows write SetRows default 0;
    /// <summary>
    ///   한 행의 높이(모듈). 0 이면 zint 기본(PDF417 3X · MicroPDF417 2X).
    /// </summary>
    /// <remarks>
    ///   주의: <b>PDF417 은 세로 크기를 바꿀 수 있다</b> — 적층형이라 행마다 선형 코드처럼
    ///   읽으므로 행이 높아져도 판독에 지장이 없다. 규격 최소는 3X 이고 그 아래로
    ///   내리면 zint 가 경고만 낸다(심볼은 나온다). 상한은 없다.
    ///   자세한 내용은 <see cref="TBarcodePdf417Options.RowHeight"/>.
    /// </remarks>
    property RowHeight: Integer read GetRowHeight write SetRowHeight default 0;
    /// <summary>Extended Channel Interpretation. 0 이면 지정하지 않음.</summary>
    property Eci: Integer read GetEci write SetEci default 0;
  end;

  /// <summary>DataMatrix 설정.</summary>
  TBarcodeDataMatrixSettings = class(TBarcodeSettings)
  private
    FValue: TBarcodeDataMatrixOptions;

    function  GetEci: Integer;
    function  GetShape: TBarcodeDataMatrixShape;
    function  GetSize: TBarcodeDataMatrixSize;
    procedure SetEci(const AValue: Integer);
    procedure SetShape(const AValue: TBarcodeDataMatrixShape);
    procedure SetSize(const AValue: TBarcodeDataMatrixSize);
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>엔진 옵션으로 옮긴다.</summary>
    function  ToOptions: TBarcodeOptions;
    /// <summary>레코드 값 그대로.</summary>
    property Value: TBarcodeDataMatrixOptions read FValue write FValue;
  published
    /// <summary>심볼 크기. 주의: 서수가 .dfm 에 저장되므로 열거형 순서를 바꾸면 안 된다.</summary>
    property Size: TBarcodeDataMatrixSize read GetSize write SetSize default dmsAuto;
    /// <summary>자동일 때 어떤 크기를 후보로 볼지.</summary>
    property Shape: TBarcodeDataMatrixShape read GetShape write SetShape default dmshAny;
    /// <summary>Extended Channel Interpretation. UTF-8 이면 26.</summary>
    property Eci: Integer read GetEci write SetEci default 0;
  end;

  /// <summary>Aztec·Aztec Rune 설정.</summary>
  TBarcodeAztecSettings = class(TBarcodeSettings)
  private
    FValue: TBarcodeAztecOptions;

    function  GetEci: Integer;
    function  GetErrorLevel: TBarcodeAztecErrorLevel;
    function  GetFullMultibyte: Boolean;
    function  GetSize: Integer;
    procedure SetEci(const AValue: Integer);
    procedure SetErrorLevel(const AValue: TBarcodeAztecErrorLevel);
    procedure SetFullMultibyte(const AValue: Boolean);
    procedure SetSize(const AValue: Integer);
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>엔진 옵션으로 옮긴다.</summary>
    function  ToOptions: TBarcodeOptions;
    /// <summary>레코드 값 그대로.</summary>
    property Value: TBarcodeAztecOptions read FValue write FValue;
  published
    /// <summary>오류정정 수준.</summary>
    property ErrorLevel: TBarcodeAztecErrorLevel read GetErrorLevel write SetErrorLevel
      default aelAuto;
    /// <summary>심볼 크기 1~36. 0 이면 자동.</summary>
    property Size: Integer read GetSize write SetSize default 0;
    /// <summary>Extended Channel Interpretation. 0 이면 지정하지 않음.</summary>
    property Eci: Integer read GetEci write SetEci default 0;
    /// <summary>한자·가나 압축을 켤지.</summary>
    property FullMultibyte: Boolean read GetFullMultibyte write SetFullMultibyte default False;
  end;

  /// <summary>MaxiCode 설정.</summary>
  TBarcodeMaxiCodeSettings = class(TBarcodeSettings)
  private
    FValue: TBarcodeMaxiCodeOptions;

    function  GetEci: Integer;
    function  GetMode: TBarcodeMaxiCodeMode;
    procedure SetEci(const AValue: Integer);
    procedure SetMode(const AValue: TBarcodeMaxiCodeMode);
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>엔진 옵션으로 옮긴다.</summary>
    function  ToOptions: TBarcodeOptions;
    /// <summary>레코드 값 그대로.</summary>
    property Value: TBarcodeMaxiCodeOptions read FValue write FValue;
  published
    /// <summary>모드.</summary>
    property Mode: TBarcodeMaxiCodeMode read GetMode write SetMode default mcmMode4;
    /// <summary>Extended Channel Interpretation. 0 이면 지정하지 않음.</summary>
    property Eci: Integer read GetEci write SetEci default 0;
  end;

  /// <summary>HRT 표시 설정.</summary>
  /// <remarks>
  ///   주의: <b>글꼴을 <c>TFont</c> 로 두지 않는다</b> — 그러면 이 패키지가 VCL 에 매이고,
  ///   D2D 는 어차피 가족 이름·크기·굵기·기울임으로 글꼴을 잡는다. 화면 표현을 쥔 쪽이
  ///   그 넷을 그대로 쓰면 되고, 폼에서 <c>TFont</c> 를 쓰고 싶으면 호출부가 옮기면 된다.
  ///
  ///   주의: HRT 는 <b>장식이 아니다</b> — 리더가 못 읽었을 때 사람이 손으로 치는 최후 수단이다.
  ///   숫자 판별이 쉬운 등폭 글꼴을 유지할 것(<c>0</c>/<c>O</c>, <c>1</c>/<c>l</c>).
  /// </remarks>
  TBarcodeTextSettings = class(TBarcodeSettings)
  private
    FBold: Boolean;
    FFontName: string;
    FFontSize: Single;
    FItalic: Boolean;
    FPosition: TBarcodeTextPosition;

    procedure SetBold(const AValue: Boolean);
    procedure SetFontName(const AValue: string);
    procedure SetFontSize(const AValue: Single);
    procedure SetItalic(const AValue: Boolean);
    procedure SetPosition(const AValue: TBarcodeTextPosition);
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>글꼴 가족. 비우면 컨트롤 기본(등폭)을 쓴다.</summary>
    property FontName: string read FFontName write SetFontName;
    /// <summary>글꼴 크기(pt). <b>0 이면 zint 가 정한 크기</b>를 배율에 맞춰 쓴다.</summary>
    /// <remarks>주의: 고정 크기를 주면 컨트롤을 줄였을 때 글자가 바를 덮는다 —
    ///   0(자동)이 안전하다.</remarks>
    property FontSize: Single read FFontSize write SetFontSize;
    /// <summary>굵은 글꼴 여부.</summary>
    property Bold: Boolean read FBold write SetBold default False;
    /// <summary>기울임 글꼴 여부.</summary>
    property Italic: Boolean read FItalic write SetItalic default False;
    /// <summary>심볼의 어느 쪽에 둘지.</summary>
    property Position: TBarcodeTextPosition read FPosition write SetPosition
      default btpDefault;
  end;

  /// <summary>GS1 Composite 설정.</summary>
  TBarcodeCompositeSettings = class(TBarcodeSettings)
  private
    FValue: TBarcodeCompositeOptions;

    function  GetGS1Syntax: TBarcodeGS1Syntax;
    function  GetLinear: string;
    function  GetMode: TBarcodeCompositeMode;
    procedure SetGS1Syntax(const AValue: TBarcodeGS1Syntax);
    procedure SetLinear(const AValue: string);
    procedure SetMode(const AValue: TBarcodeCompositeMode);
  public
    constructor Create;

    procedure Assign(ASource: TPersistent); override;
    /// <summary>엔진 옵션으로 옮긴다.</summary>
    function  ToOptions: TBarcodeOptions;
    /// <summary>레코드 값 그대로.</summary>
    property Value: TBarcodeCompositeOptions read FValue write FValue;
  published
    /// <summary>2D 성분 방식.</summary>
    property Mode: TBarcodeCompositeMode read GetMode write SetMode default ccmAuto;
    /// <summary>선형 성분 데이터. 주의: 비우면 인코딩이 실패한다.</summary>
    property Linear: string read GetLinear write SetLinear;
    /// <summary>AI 를 어떤 괄호로 적었는지.</summary>
    property GS1Syntax: TBarcodeGS1Syntax read GetGS1Syntax write SetGS1Syntax
      default gsParenthesis;
  end;
{$ENDREGION}

/// <summary>
///   이 심볼로지가 <b>GS1 Composite</b> 인지 — 선형 성분을 따로 받아야 하는 것.
/// </summary>
/// <param name="ASymbology">대상 심볼로지.</param>
/// <returns>Composite 면 True.</returns>
/// <remarks>
///   주의: Composite 심볼은 <b>데이터가 둘</b>이다. 2D 성분은 평소처럼 <c>AData</c> 로,
///   선형 성분은 <c>TBarcodeOptions.Primary</c> 로 넣는다. 선형 성분을 비우면
///   zint 가 <c>No primary (linear component)</c> 로 실패한다.
/// </remarks>
function SCBarcodeIsComposite(ASymbology: TBarcodeSymbology): Boolean;

/// <summary>이 심볼로지가 <c>TBarcodeQROptions</c> 를 쓰는지.</summary>
function SCBarcodeIsQRFamily(ASymbology: TBarcodeSymbology): Boolean;
/// <summary>이 심볼로지가 <c>TBarcodePdf417Options</c> 를 쓰는지.</summary>
function SCBarcodeIsPdf417Family(ASymbology: TBarcodeSymbology): Boolean;
/// <summary>이 심볼로지가 <c>TBarcodeDataMatrixOptions</c> 를 쓰는지.</summary>
function SCBarcodeIsDataMatrixFamily(ASymbology: TBarcodeSymbology): Boolean;
/// <summary>이 심볼로지가 <c>TBarcodeAztecOptions</c> 를 쓰는지.</summary>
function SCBarcodeIsAztecFamily(ASymbology: TBarcodeSymbology): Boolean;
/// <summary>이 심볼로지가 <c>TBarcodeMaxiCodeOptions</c> 를 쓰는지.</summary>
function SCBarcodeIsMaxiCodeFamily(ASymbology: TBarcodeSymbology): Boolean;

/// <summary>
///   이 심볼로지가 <b>적층형</b>인지 — 선형 코드를 여러 줄로 쌓은 것.
/// </summary>
/// <param name="ASymbology">대상 심볼로지.</param>
/// <returns>적층형이면 True.</returns>
/// <remarks>
///   주의: <b>세로로 늘여도 되는가</b>를 가르는 판정이다. 적층형은 각 행을 <b>선형 코드처럼</b>
///   읽으므로 행 높이가 모듈 폭(X)과 묶여 있지 않다 — PDF417 의 규격 행 높이는 3X 이고
///   그보다 높여도 판독에 지장이 없다. 반대로 매트릭스형(QR·DataMatrix·Aztec·DotCode)은
///   가로세로가 같은 격자라 <b>늘이면 격자가 깨진다</b>.
///   <para>주의: "행이 둘 이상인가"(<c>Rows > 1</c>)로 가르면 안 된다 — 그러면 적층형까지
///   정사각으로 묶여 <b>PDF417 이 세로로 안 늘어난다</b> — "PDF417 은 세로 조절이 안 된다"는
///   오해가 여기서 나온다.</para>
///   <para>주의: zint 에는 이것을 알려 주는 능력 비트가 <b>없다</b>. <c>ZINT_CAP_STACKABLE</c> 은
///   "다른 심볼과 <b>함께 쌓을 수 있는가</b>"(선형 코드)라는 <b>다른 뜻</b>이고,
///   <c>ZINT_CAP_FIXED_RATIO</c> 는 MaxiCode·DotCode·Ultracode <b>셋뿐</b>이다
///   (<c>vendor/backend/common.c</c> 의 <c>z_is_fixed_ratio</c>). 그래서 여기서 목록으로
///   든다 — zint 를 올리면 심볼로지 추가와 함께 이 목록도 대조할 것.</para>
/// </remarks>
function SCBarcodeIsStacked(ASymbology: TBarcodeSymbology): Boolean;

/// <summary>GS1 데이터를 담을 수 있게 <c>input_mode</c> 를 세운다.</summary>
/// <param name="AOptions">고칠 옵션. 나머지 값은 건드리지 않는다.</param>
/// <param name="ASyntax">AI 를 소괄호로 적었는지 대괄호로 적었는지.</param>
/// <remarks>
///   주의: AI 표를 우리가 들고 있지 않다 — zint 가 검증한다. AI 표를 직접 들면
///   GS1 명세가 바뀔 때 그 표만 낡는다.
/// </remarks>
procedure SCBarcodeSetGS1(var AOptions: TBarcodeOptions;
  ASyntax: TBarcodeGS1Syntax = gsParenthesis);

implementation

{$REGION 'TBarcodeQROptions'}
class function TBarcodeQROptions.Create: TBarcodeQROptions;
begin
  Result := Default(TBarcodeQROptions);
  Result.ErrorLevel := qelMedium;
end;

function TBarcodeQROptions.ToOptions: TBarcodeOptions;
begin
  Result := TBarcodeOptions.Create;
  Result.Option1 := SC_BARCODE_QR_ECC[ErrorLevel];
  Result.Option2 := Version;
  Result.Eci := Eci;
  if FullMultibyte then
  begin
    Result.Option3 := SC_BARCODE_FULL_MULTIBYTE;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodePdf417Options'}
class function TBarcodePdf417Options.Create: TBarcodePdf417Options;
begin
  Result := Default(TBarcodePdf417Options);
end;

function TBarcodePdf417Options.ToOptions: TBarcodeOptions;
begin
  Result := TBarcodeOptions.Create;
  { 주의: 자동은 -1 이다. 0 은 "수준 0" 이라는 <b>유효한 값</b>이라 서수를 그대로 쓰면
    자동을 고른 사용자가 가장 약한 오류정정을 받는다. }
  if ErrorLevel = pelAuto then
  begin
    Result.Option1 := -1;
  end
  else
  begin
    Result.Option1 := Ord(ErrorLevel) - 1;
  end;

  Result.Option2 := Columns;
  Result.Option3 := Rows;
  Result.Eci := Eci;

  { 행 높이는 zint 의 <b>행당 높이</b> 모드로 넘긴다 — 전체 높이로 주면 행 수가
    자동일 때 값을 정할 수 없다. 0 이면 아무것도 세우지 않아 zint 기본(3X)이 된다. }
  if RowHeight > 0 then
  begin
    Result.Height := RowHeight;
    Result.InputMode := Result.InputMode or SC_BARCODE_HEIGHTPERROW_MODE;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeDataMatrixOptions'}
class function TBarcodeDataMatrixOptions.Create: TBarcodeDataMatrixOptions;
begin
  Result := Default(TBarcodeDataMatrixOptions);
end;

function TBarcodeDataMatrixOptions.ToOptions: TBarcodeOptions;
begin
  Result := TBarcodeOptions.Create;
  { dmsAuto 가 0 이고 zint 도 0 이 자동이라 서수가 그대로 맞는다. }
  Result.Option2 := Ord(Size);
  Result.Eci := Eci;

  case Shape of
    dmshSquare:
      begin
        Result.Option3 := SC_BARCODE_DM_SQUARE;
      end;
    dmshDmre:
      begin
        Result.Option3 := SC_BARCODE_DM_DMRE;
      end;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeAztecOptions'}
class function TBarcodeAztecOptions.Create: TBarcodeAztecOptions;
begin
  Result := Default(TBarcodeAztecOptions);
end;

function TBarcodeAztecOptions.ToOptions: TBarcodeOptions;
begin
  Result := TBarcodeOptions.Create;
  Result.Option1 := SC_BARCODE_AZTEC_ECC[ErrorLevel];
  Result.Option2 := Size;
  Result.Eci := Eci;
  if FullMultibyte then
  begin
    Result.Option3 := SC_BARCODE_FULL_MULTIBYTE;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeMaxiCodeOptions'}
class function TBarcodeMaxiCodeOptions.Create: TBarcodeMaxiCodeOptions;
begin
  Result := Default(TBarcodeMaxiCodeOptions);
  Result.Mode := mcmMode4;
end;

function TBarcodeMaxiCodeOptions.ToOptions: TBarcodeOptions;
begin
  Result := TBarcodeOptions.Create;
  Result.Option1 := SC_BARCODE_MAXICODE_MODE[Mode];
  Result.Eci := Eci;
end;
{$ENDREGION}

{$REGION 'TBarcodeSettings'}
procedure TBarcodeSettings.Changed;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeQRSettings'}
constructor TBarcodeQRSettings.Create;
begin
  inherited Create;
  FValue := TBarcodeQROptions.Create;
end;

procedure TBarcodeQRSettings.Assign(ASource: TPersistent);
begin
  if ASource is TBarcodeQRSettings then
  begin
    FValue := TBarcodeQRSettings(ASource).Value;
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

function TBarcodeQRSettings.ToOptions: TBarcodeOptions;
begin
  Result := FValue.ToOptions;
end;

function TBarcodeQRSettings.GetErrorLevel: TBarcodeQRErrorLevel;
begin
  Result := FValue.ErrorLevel;
end;

procedure TBarcodeQRSettings.SetErrorLevel(const AValue: TBarcodeQRErrorLevel);
begin
  if FValue.ErrorLevel <> AValue then
  begin
    FValue.ErrorLevel := AValue;
    Changed;
  end;
end;

function TBarcodeQRSettings.GetVersion: Integer;
begin
  Result := FValue.Version;
end;

procedure TBarcodeQRSettings.SetVersion(const AValue: Integer);
begin
  if FValue.Version <> AValue then
  begin
    FValue.Version := AValue;
    Changed;
  end;
end;

function TBarcodeQRSettings.GetEci: Integer;
begin
  Result := FValue.Eci;
end;

procedure TBarcodeQRSettings.SetEci(const AValue: Integer);
begin
  if FValue.Eci <> AValue then
  begin
    FValue.Eci := AValue;
    Changed;
  end;
end;

function TBarcodeQRSettings.GetFullMultibyte: Boolean;
begin
  Result := FValue.FullMultibyte;
end;

procedure TBarcodeQRSettings.SetFullMultibyte(const AValue: Boolean);
begin
  if FValue.FullMultibyte <> AValue then
  begin
    FValue.FullMultibyte := AValue;
    Changed;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodePdf417Settings'}
constructor TBarcodePdf417Settings.Create;
begin
  inherited Create;
  FValue := TBarcodePdf417Options.Create;
end;

procedure TBarcodePdf417Settings.Assign(ASource: TPersistent);
begin
  if ASource is TBarcodePdf417Settings then
  begin
    FValue := TBarcodePdf417Settings(ASource).Value;
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

function TBarcodePdf417Settings.ToOptions: TBarcodeOptions;
begin
  Result := FValue.ToOptions;
end;

function TBarcodePdf417Settings.GetErrorLevel: TBarcodePdf417ErrorLevel;
begin
  Result := FValue.ErrorLevel;
end;

procedure TBarcodePdf417Settings.SetErrorLevel(const AValue: TBarcodePdf417ErrorLevel);
begin
  if FValue.ErrorLevel <> AValue then
  begin
    FValue.ErrorLevel := AValue;
    Changed;
  end;
end;

function TBarcodePdf417Settings.GetColumns: Integer;
begin
  Result := FValue.Columns;
end;

procedure TBarcodePdf417Settings.SetColumns(const AValue: Integer);
begin
  if FValue.Columns <> AValue then
  begin
    FValue.Columns := AValue;
    Changed;
  end;
end;

function TBarcodePdf417Settings.GetRows: Integer;
begin
  Result := FValue.Rows;
end;

procedure TBarcodePdf417Settings.SetRows(const AValue: Integer);
begin
  if FValue.Rows <> AValue then
  begin
    FValue.Rows := AValue;
    Changed;
  end;
end;

function TBarcodePdf417Settings.GetRowHeight: Integer;
begin
  Result := FValue.RowHeight;
end;

procedure TBarcodePdf417Settings.SetRowHeight(const AValue: Integer);
begin
  if FValue.RowHeight <> AValue then
  begin
    FValue.RowHeight := AValue;
    Changed;
  end;
end;

function TBarcodePdf417Settings.GetEci: Integer;
begin
  Result := FValue.Eci;
end;

procedure TBarcodePdf417Settings.SetEci(const AValue: Integer);
begin
  if FValue.Eci <> AValue then
  begin
    FValue.Eci := AValue;
    Changed;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeDataMatrixSettings'}
constructor TBarcodeDataMatrixSettings.Create;
begin
  inherited Create;
  FValue := TBarcodeDataMatrixOptions.Create;
end;

procedure TBarcodeDataMatrixSettings.Assign(ASource: TPersistent);
begin
  if ASource is TBarcodeDataMatrixSettings then
  begin
    FValue := TBarcodeDataMatrixSettings(ASource).Value;
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

function TBarcodeDataMatrixSettings.ToOptions: TBarcodeOptions;
begin
  Result := FValue.ToOptions;
end;

function TBarcodeDataMatrixSettings.GetSize: TBarcodeDataMatrixSize;
begin
  Result := FValue.Size;
end;

procedure TBarcodeDataMatrixSettings.SetSize(const AValue: TBarcodeDataMatrixSize);
begin
  if FValue.Size <> AValue then
  begin
    FValue.Size := AValue;
    Changed;
  end;
end;

function TBarcodeDataMatrixSettings.GetShape: TBarcodeDataMatrixShape;
begin
  Result := FValue.Shape;
end;

procedure TBarcodeDataMatrixSettings.SetShape(const AValue: TBarcodeDataMatrixShape);
begin
  if FValue.Shape <> AValue then
  begin
    FValue.Shape := AValue;
    Changed;
  end;
end;

function TBarcodeDataMatrixSettings.GetEci: Integer;
begin
  Result := FValue.Eci;
end;

procedure TBarcodeDataMatrixSettings.SetEci(const AValue: Integer);
begin
  if FValue.Eci <> AValue then
  begin
    FValue.Eci := AValue;
    Changed;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeAztecSettings'}
constructor TBarcodeAztecSettings.Create;
begin
  inherited Create;
  FValue := TBarcodeAztecOptions.Create;
end;

procedure TBarcodeAztecSettings.Assign(ASource: TPersistent);
begin
  if ASource is TBarcodeAztecSettings then
  begin
    FValue := TBarcodeAztecSettings(ASource).Value;
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

function TBarcodeAztecSettings.ToOptions: TBarcodeOptions;
begin
  Result := FValue.ToOptions;
end;

function TBarcodeAztecSettings.GetErrorLevel: TBarcodeAztecErrorLevel;
begin
  Result := FValue.ErrorLevel;
end;

procedure TBarcodeAztecSettings.SetErrorLevel(const AValue: TBarcodeAztecErrorLevel);
begin
  if FValue.ErrorLevel <> AValue then
  begin
    FValue.ErrorLevel := AValue;
    Changed;
  end;
end;

function TBarcodeAztecSettings.GetSize: Integer;
begin
  Result := FValue.Size;
end;

procedure TBarcodeAztecSettings.SetSize(const AValue: Integer);
begin
  if FValue.Size <> AValue then
  begin
    FValue.Size := AValue;
    Changed;
  end;
end;

function TBarcodeAztecSettings.GetEci: Integer;
begin
  Result := FValue.Eci;
end;

procedure TBarcodeAztecSettings.SetEci(const AValue: Integer);
begin
  if FValue.Eci <> AValue then
  begin
    FValue.Eci := AValue;
    Changed;
  end;
end;

function TBarcodeAztecSettings.GetFullMultibyte: Boolean;
begin
  Result := FValue.FullMultibyte;
end;

procedure TBarcodeAztecSettings.SetFullMultibyte(const AValue: Boolean);
begin
  if FValue.FullMultibyte <> AValue then
  begin
    FValue.FullMultibyte := AValue;
    Changed;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeMaxiCodeSettings'}
constructor TBarcodeMaxiCodeSettings.Create;
begin
  inherited Create;
  FValue := TBarcodeMaxiCodeOptions.Create;
end;

procedure TBarcodeMaxiCodeSettings.Assign(ASource: TPersistent);
begin
  if ASource is TBarcodeMaxiCodeSettings then
  begin
    FValue := TBarcodeMaxiCodeSettings(ASource).Value;
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

function TBarcodeMaxiCodeSettings.ToOptions: TBarcodeOptions;
begin
  Result := FValue.ToOptions;
end;

function TBarcodeMaxiCodeSettings.GetMode: TBarcodeMaxiCodeMode;
begin
  Result := FValue.Mode;
end;

procedure TBarcodeMaxiCodeSettings.SetMode(const AValue: TBarcodeMaxiCodeMode);
begin
  if FValue.Mode <> AValue then
  begin
    FValue.Mode := AValue;
    Changed;
  end;
end;

function TBarcodeMaxiCodeSettings.GetEci: Integer;
begin
  Result := FValue.Eci;
end;

procedure TBarcodeMaxiCodeSettings.SetEci(const AValue: Integer);
begin
  if FValue.Eci <> AValue then
  begin
    FValue.Eci := AValue;
    Changed;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeTextSettings'}
constructor TBarcodeTextSettings.Create;
begin
  inherited Create;
  FFontSize := 0;   // 0 = zint 가 준 크기
end;

procedure TBarcodeTextSettings.Assign(ASource: TPersistent);
begin
  if ASource is TBarcodeTextSettings then
  begin
    var LSrc := TBarcodeTextSettings(ASource);
    FFontName := LSrc.FontName;
    FFontSize := LSrc.FontSize;
    FBold := LSrc.Bold;
    FItalic := LSrc.Italic;
    FPosition := LSrc.Position;
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

procedure TBarcodeTextSettings.SetFontName(const AValue: string);
begin
  if FFontName <> AValue then
  begin
    FFontName := AValue;
    Changed;
  end;
end;

procedure TBarcodeTextSettings.SetFontSize(const AValue: Single);
begin
  if FFontSize <> AValue then
  begin
    FFontSize := AValue;
    Changed;
  end;
end;

procedure TBarcodeTextSettings.SetBold(const AValue: Boolean);
begin
  if FBold <> AValue then
  begin
    FBold := AValue;
    Changed;
  end;
end;

procedure TBarcodeTextSettings.SetItalic(const AValue: Boolean);
begin
  if FItalic <> AValue then
  begin
    FItalic := AValue;
    Changed;
  end;
end;

procedure TBarcodeTextSettings.SetPosition(const AValue: TBarcodeTextPosition);
begin
  if FPosition <> AValue then
  begin
    FPosition := AValue;
    Changed;
  end;
end;
{$ENDREGION}

{$REGION 'TBarcodeCompositeOptions'}
class function TBarcodeCompositeOptions.Create: TBarcodeCompositeOptions;
begin
  Result := Default(TBarcodeCompositeOptions);
  Result.GS1Syntax := gsParenthesis;
end;

function TBarcodeCompositeOptions.ToOptions: TBarcodeOptions;
begin
  Result := TBarcodeOptions.Create;
  Result.Option1 := SC_BARCODE_COMPOSITE_MODE[Mode];
  Result.Primary := Linear;

  { Composite 는 언제나 GS1 데이터다 — 사용자가 따로 켜지 않아도 된다. }
  SCBarcodeSetGS1(Result, GS1Syntax);
end;
{$ENDREGION}

{$REGION 'TBarcodeCompositeSettings'}
constructor TBarcodeCompositeSettings.Create;
begin
  inherited Create;
  FValue := TBarcodeCompositeOptions.Create;
end;

procedure TBarcodeCompositeSettings.Assign(ASource: TPersistent);
begin
  if ASource is TBarcodeCompositeSettings then
  begin
    FValue := TBarcodeCompositeSettings(ASource).Value;
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

function TBarcodeCompositeSettings.ToOptions: TBarcodeOptions;
begin
  Result := FValue.ToOptions;
end;

function TBarcodeCompositeSettings.GetMode: TBarcodeCompositeMode;
begin
  Result := FValue.Mode;
end;

procedure TBarcodeCompositeSettings.SetMode(const AValue: TBarcodeCompositeMode);
begin
  if FValue.Mode <> AValue then
  begin
    FValue.Mode := AValue;
    Changed;
  end;
end;

function TBarcodeCompositeSettings.GetLinear: string;
begin
  Result := FValue.Linear;
end;

procedure TBarcodeCompositeSettings.SetLinear(const AValue: string);
begin
  if FValue.Linear <> AValue then
  begin
    FValue.Linear := AValue;
    Changed;
  end;
end;

function TBarcodeCompositeSettings.GetGS1Syntax: TBarcodeGS1Syntax;
begin
  Result := FValue.GS1Syntax;
end;

procedure TBarcodeCompositeSettings.SetGS1Syntax(const AValue: TBarcodeGS1Syntax);
begin
  if FValue.GS1Syntax <> AValue then
  begin
    FValue.GS1Syntax := AValue;
    Changed;
  end;
end;
{$ENDREGION}

function SCBarcodeIsComposite(ASymbology: TBarcodeSymbology): Boolean;
begin
  Result := ASymbology in [bcsGS1128Cc, bcsDBAROmnCc, bcsDBARLtdCc, bcsDBARExpCc,
    bcsUpcaCc, bcsUpceCc, bcsDBARStkCc, bcsDBAROmnstkCc, bcsDBARExpstkCc,
    bcsEan8Cc, bcsEan13Cc];
end;

function SCBarcodeIsQRFamily(ASymbology: TBarcodeSymbology): Boolean;
begin
  { 주의: UPNQR 은 규격이 오류정정·버전을 못박아 두어 옵션을 받지 않는다 — 여기에 넣으면
    사용자가 고른 값이 조용히 무시된다. }
  Result := ASymbology in [bcsQrcode, bcsMicroqr, bcsRmqr, bcsHIBCQR];
end;

function SCBarcodeIsPdf417Family(ASymbology: TBarcodeSymbology): Boolean;
begin
  Result := ASymbology in [bcsPdf417, bcsPdf417Comp, bcsMicropdf417,
    bcsHIBCPdf, bcsHIBCMicpdf];
end;

function SCBarcodeIsDataMatrixFamily(ASymbology: TBarcodeSymbology): Boolean;
begin
  Result := ASymbology in [bcsDatamatrix, bcsHIBCDm];
end;

function SCBarcodeIsAztecFamily(ASymbology: TBarcodeSymbology): Boolean;
begin
  { 주의: Aztec Rune 는 0~255 한 바이트만 담는 고정 심볼이라 옵션이 없다. }
  Result := ASymbology in [bcsAztec, bcsHIBCAztec];
end;

function SCBarcodeIsMaxiCodeFamily(ASymbology: TBarcodeSymbology): Boolean;
begin
  Result := ASymbology = bcsMaxicode;
end;

function SCBarcodeIsStacked(ASymbology: TBarcodeSymbology): Boolean;
begin
  Result := ASymbology in [
    { PDF417 계열 — 규격 행 높이 3X(MicroPDF417 은 2X), 상한 없음. }
    bcsPdf417, bcsPdf417Comp, bcsMicropdf417, bcsHIBCPdf, bcsHIBCMicpdf,
    { Code 128 을 여러 줄로 쌓은 것. }
    bcsCodablockf, bcsHIBCBlockf,
    { 자체 적층 규격. }
    bcsCode16K, bcsCode49,
    { GS1 DataBar 의 적층 판본. }
    bcsDBARStk, bcsDBAROmnstk, bcsDBARExpstk
  ];
end;

procedure SCBarcodeSetGS1(var AOptions: TBarcodeOptions;
  ASyntax: TBarcodeGS1Syntax);
begin
  { 주의: <b>낮은 세 비트만 갈아 끼운다.</b> <c>InputMode</c> 를 통째로 대입하면 위쪽
    <b>플래그까지 지워진다</b> — 이 함수는 옵션이 다 만들어진 뒤에 불리므로,
    앞서 세워 둔 것(PDF417 의 행당 높이 모드 같은)이 조용히 사라진다.
    증상은 "GS1 을 켜면 다른 설정 하나가 안 듣는다" 라 원인에서 멀다. }
  AOptions.InputMode := (AOptions.InputMode and not SC_BARCODE_INPUT_MODE_MASK) or
    SC_BARCODE_GS1_MODE;
  if ASyntax = gsParenthesis then
  begin
    AOptions.InputMode := AOptions.InputMode or SC_BARCODE_GS1PARENS_MODE;
  end;
end;

end.
