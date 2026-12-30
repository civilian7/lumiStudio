/// <summary>Chart 공통 타입 — 예외 베이스, 색, 축 종류, 틱 레코드, NoRefCount 베이스.</summary>
unit Charting.Types;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>Chart 전 모듈의 예외 베이스.</summary>
  EChartError = class(Exception);

  /// <summary>색 — AARRGGBB. 알파를 내장하므로 별도 알파 파라미터를 쓰지 않는다.
  ///   <para><c>TColorArgb</c> 의 <b>별칭</b>이다 — 캔버스 추상 계층이 controls 로 승격되면서
  ///   두 트리가 같은 색 표현을 쓰게 됐고, 이름만 Chart 도메인 어휘로 남겼다.
  ///   원시 값에서 만들 때는 <c>Argb($AARRGGBB)</c>, VCL 색에서는 <c>ToArgb</c> 를 쓴다.</para></summary>
  TChartColor = Vcl.Canvas.TColorArgb;

  /// <summary>축 스케일 종류.</summary>
  TChartAxisType = (
    cpatLinear,
    cpatLog,
    cpatDate,
    cpatCategory
  );

  /// <summary>축 틱 값 단위 축약(K/M/B). cptuAuto 는 크기에 따라 자동 선택.</summary>
  TChartTickUnit = (
    cptuNone,
    cptuAuto,
    cptuThousand,
    cptuMillion,
    cptuBillion
  );

  /// <summary>범례 위치(plot 영역 모서리 기준).</summary>
  TChartLegendPosition = (
    cplpTopLeft,
    cplpTopRight,
    cplpBottomLeft,
    cplpBottomRight
  );

  /// <summary>범례 항목 배치 방향.</summary>
  TChartLegendOrientation = (
    cploHorizontal,
    cploVertical
  );

  /// <summary>텍스트 가로 정렬 — 기준점(AX) 대비. 캔버스 <c>DrawText</c> 와 모델(annotation/제목
  ///   정렬)이 공용한다.
  ///   <para><c>TAlignment</c> 의 <b>별칭</b>이다(<c>TChartColor</c> 와 같은 이유). 멤버 이름
  ///   <c>ctaLeft</c> 등은 아래 상수 별칭으로 계속 쓸 수 있다.</para></summary>
  TChartTextAlign = System.Classes.TAlignment;

const
  { 열거 멤버 별칭 — Chart 호출부(100여 곳)가 이 이름을 쓴다. 값은 staXxx 와 같다. }
  ctaLeft = System.Classes.taLeftJustify;
  ctaCenter = System.Classes.taCenter;
  ctaRight = System.Classes.taRightJustify;

type

  /// <summary>축 틱 1개 — 도메인 값, 표시 라벨, 주/보조 구분.</summary>
  TChartTick = record
    Value: Double;
    Text: string;
    IsMinor: Boolean;
  end;

  /// <summary>경고 훅 시그니처 — 앱/데모가 자기 로거(System.Log 등)에 연결한다.</summary>
  TChartWarnProc = reference to procedure(const AMessage: string);

var
  /// <summary>Chart 내부 경고 훅(nil 가능). 렌더러 미등록·미인식 타입 폴백 등
  /// "조용한 실패" 지점이 ChartWarn 으로 알린다. 미설정 시 공통 로거(System.Log)에 'Chart' 범주로 남긴다.</summary>
  GWarnProc: TChartWarnProc = nil;

/// <summary>내부 경고 발신 — GWarnProc 호출, 미설정 시 공통 로거(System.Log)에 경고로 남긴다.
/// 렌더 핫패스에서 반복 호출될 수 있으므로 호출부가 중복 억제를 책임진다
/// (반복 경로에서는 ChartWarnOnce 사용).</summary>
procedure ChartWarn(const AMessage: string);

/// <summary>키당 1회만 발화하는 경고 — 반복 경로(WM_PAINT·렌더 프레임 루프)의 로그 폭주 방지.
/// 같은 AKey 로는 프로세스 수명 동안 다시 발화하지 않는다. 메인 스레드 전용.</summary>
procedure ChartWarnOnce(const AKey, AMessage: string);

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Log,
  System.TypInfo;
{$ENDREGION}

const
  TextAlignAliases: array[0..2] of TEnumAlias = (
    (Name: 'ctaLeft'; Value: Ord(ctaLeft)),
    (Name: 'ctaCenter'; Value: Ord(ctaCenter)),
    (Name: 'ctaRight'; Value: Ord(ctaRight))
  );

var
  GWarnedKeys: TDictionary<string, Boolean>;

procedure ChartWarn(const AMessage: string);
begin
  // 앱이 훅을 지정했으면 그쪽 우선 — 호스트가 자체 로거로 가져갈 수 있게 유지한다.
  if Assigned(GWarnProc) then
  begin
    GWarnProc(AMessage);
    Exit;
  end;

  // 기본 경로는 공통 로거(System.Log) — OutputDebugString 만 쓰면 릴리스 빌드에서는 경고가
  // 아무 데도 남지 않는다.
  TLog.Instance.Warn(AMessage, 'Chart');
end;

procedure ChartWarnOnce(const AKey, AMessage: string);
begin
  // 차트는 여러 스레드에서 그려진다. 경고는 잠금을 푼 뒤에 낸다: 앱의 훅이 다시 차트를 부를 수 있다.
  TMonitor.Enter(GWarnedKeys);
  try
    if not GWarnedKeys.TryAdd(AKey, True) then
    begin
      Exit;
    end;
  finally
    TMonitor.Exit(GWarnedKeys);
  end;

  ChartWarn(AMessage);
end;

initialization
  GWarnedKeys := TDictionary<string, Boolean>.Create;
  RegisterEnumAliases(TypeInfo(TChartTextAlign), TextAlignAliases);

finalization
  UnregisterEnumAliases(TypeInfo(TChartTextAlign), TextAlignAliases);
  FreeAndNil(GWarnedKeys);

end.
