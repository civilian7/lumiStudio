/// <summary>
///   주식 차트의 데이터 타입 — 봉·틱, 시간 단위, 배색, 봉 모양.
/// </summary>
unit Stock.Types;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.UITypes,
  System.Json,
  Vcl.Graphics;
{$ENDREGION}

type

  /// <summary>
  ///   X축 시간 단위.
  /// </summary>
  TStockTimeFrame = (stfTick, stfSecond, stfMinute, stfDay, stfWeek, stfMonth, stfYear);

  /// <summary>
  ///   OHLCV 봉 데이터. 정규화 후 내부 표현.
  ///   time은 yyyymmddhhnnss 형식의 Int64 (예: 20260319143000).
  /// </summary>
  TStockBar = record
    Time: Int64;
    Open: Double;
    High: Double;
    Low: Double;
    Close: Double;
    Volume: Double;
    /// <summary>시각과 시가·고가·저가·종가·거래량을 입력값 그대로 봉에 담아 반환한다.</summary>
    class function Make(ATime: Int64; AOpen, AHigh, ALow, AClose, AVolume: Double): TStockBar; static;
  end;

  PStockBar = ^TStockBar;
  TStockBarArray = TArray<TStockBar>;

  /// <summary>
  ///   Tick 데이터.
  /// </summary>
  TStockTick = record
    Time: Int64;
    Price: Double;
    Volume: Double;
    /// <summary>시각과 체결가·체결량을 입력값 그대로 틱에 담아 반환한다.</summary>
    class function Make(ATime: Int64; APrice, AVolume: Double): TStockTick; static;
  end;

  TStockTickArray = TArray<TStockTick>;

  /// <summary>정규장의 시간 — 하루 안의 봉(분봉 따위)에서 장중과 그 밖을 가른다.</summary>
  /// <remarks>시각은 봉의 시각 그대로 읽는다(자정부터의 분). 끝이 시작보다 이르거나 같으면 자정을 넘는 장이다(18:00~05:00).</remarks>
  TStockSession = record
    /// <summary>정해져 있는지. 아니면 모든 봉이 장중이다.</summary>
    IsOn: Boolean;
    /// <summary>시작과 끝(자정부터의 분). 시작은 들고 끝은 들지 않는다.</summary>
    StartMinute, EndMinute: Integer;
    /// <summary>끝에서 여기까지의 체결은 그날 마지막 장중 봉에 합친다(종가 단일가). 끝보다 크지 않으면 합치지 않는다.</summary>
    FoldUntilMinute: Integer;
    /// <summary>정해지지 않은 것.</summary>
    class function None: TStockSession; static;
    /// <summary>시와 분으로.</summary>
    class function Make(AStartHour, AStartMinute, AEndHour, AEndMinute: Integer; AFoldMinutes: Integer = 0): TStockSession; static;
    /// <summary>한국 정규장: 09:00~15:30, 15:30 의 종가 단일가 체결은 마지막 봉에 합친다.</summary>
    class function Korea: TStockSession; static;
    /// <summary>미국 정규장: 09:30~16:00(현지 시각의 봉일 때).</summary>
    class function UnitedStates: TStockSession; static;
    /// <summary>그 시각(yyyymmddhhnnss)이 장중인지. 종가 단일가의 구간도 장중으로 친다.</summary>
    function Holds(ATime: Int64): Boolean;
    /// <summary>자정을 넘는 장인지.</summary>
    function CrossesMidnight: Boolean;
    /// <summary>그 시각이 드는 거래일(yyyymmdd). 자정을 넘는 장이면 장이 시작한 날이고, 장 밖의 시각은 가까운 쪽 장의 날에
    ///   든다(끝과 다음 시작의 한가운데에서 갈린다). 아니면 달력의 날이다.</summary>
    function DayOf(ATime: Int64): Integer;
    /// <summary>그 시각이 마지막 봉에 합칠 구간(끝 ~ FoldUntilMinute)인지.</summary>
    function Folds(ATime: Int64): Boolean;
  end;

  /// <summary>
  ///   차트 색상 팔레트.
  /// </summary>
  TStockColors = record
    Background: TColor;
    TextColor: TColor;
    GridColor: TColor;
    UpColor: TColor;
    DownColor: TColor;
    CrosshairColor: TColor;
    VolumeUpColor: TColor;
    VolumeDownColor: TColor;
    /// <summary>
    ///   화면 내 최고가 마커 색.
    /// </summary>
    ExtremeHighColor: TColor;
    /// <summary>
    ///   화면 내 최저가 마커 색.
    /// </summary>
    ExtremeLowColor: TColor;
    /// <summary>
    ///   차트 텍스트 폰트 이름. 빈 문자열이면 호출측 기본값.
    /// </summary>
    FontName: string;
    /// <summary>이 배색을 JSON 객체 하나로 적는다(사용자 스타일 저장용).</summary>
    /// <returns>JSON 문자열.</returns>
    function  ToJson: string;
    /// <summary><see cref="ToJson"/> 이 적은 JSON 에서 값을 읽어 온다.</summary>
    /// <remarks>
    ///   주의: 없는 키는 <b>건드리지 않는다</b> — 나중에 색이 늘어도 옛 파일이 그대로 읽히고,
    ///   빠진 색은 호출 전 값(대개 현재 테마)이 남는다.
    /// </remarks>
    /// <param name="AJson">읽을 JSON 문자열.</param>
    /// <returns>파싱에 성공했으면 True.</returns>
    function  FromJson(const AJson: string): Boolean;

    /// <summary>짙은 회색 배경에 상승은 빨강, 하락은 파랑으로 표시하는 배색.</summary>
    class function DefaultDark: TStockColors; static;
    /// <summary>연한 크림 배경에 양봉은 빨강, 음봉은 파랑으로 표시하는 배색.</summary>
    class function DefaultLight: TStockColors; static;
    /// <summary>
    ///   Solarized 다크 — 부드러운 어두운 청록.
    /// </summary>
    class function Solarized: TStockColors; static;
    /// <summary>
    ///   Bloomberg 풍 — 검정 배경 + 호박색 텍스트.
    /// </summary>
    class function Bloomberg: TStockColors; static;
    /// <summary>
    ///   HighContrast — 시인성 극대화.
    /// </summary>
    class function HighContrast: TStockColors; static;
    /// <summary>
    ///   Pastel — 부드러운 라이트 톤.
    /// </summary>
    class function Pastel: TStockColors; static;
    /// <summary>
    ///   Matrix — 검정 + 녹색.
    /// </summary>
    class function Matrix: TStockColors; static;
  end;

  /// <summary>이동평균선의 색 — 밝은 바탕과 어두운 바탕에 한 벌씩. 지표는 색 대신 이 순서의 번호를 가진다.</summary>
  TStockMAPalette = record
    Colors: TArray<TColor>;
    /// <summary>
    ///   인덱스로 색 조회. 인덱스가 팔레트 길이를 넘으면 mod 로 사이클.
    /// </summary>
    function ColorAt(AIndex: Integer): TColor;
    /// <summary>
    ///   어두운 바탕의 색.
    /// </summary>
    class function Dark: TStockMAPalette; static;
    /// <summary>
    ///   밝은 바탕의 색.
    /// </summary>
    class function Light: TStockMAPalette; static;
    /// <summary>
    ///   차트 색 팔레트의 배경 휘도에 따라 자동 분기.
    /// </summary>
    class function ForTheme(const AColors: TStockColors): TStockMAPalette; static;
  end;

  /// <summary>
  ///   봉(캔들) 시각 스타일.
  /// </summary>
  TStockBarStyle = record
    /// <summary>
    ///   양봉 몸통을 색으로 채움. False면 테두리만(속 빈 봉).
    /// </summary>
    FillUpBody: Boolean;
    /// <summary>
    ///   음봉 몸통을 색으로 채움. False면 테두리만(속 빈 봉).
    /// </summary>
    FillDownBody: Boolean;
    /// <summary>
    ///   봉 몸통 테두리 굵기 (px).
    /// </summary>
    BorderWidth: Single;
    /// <summary>
    ///   꼬리(심지) 선 굵기 (px).
    /// </summary>
    WickWidth: Single;
    /// <summary>양봉과 음봉의 몸통을 모두 채우고 테두리와 꼬리 굵기를 1px로 설정한다.</summary>
    class function Default: TStockBarStyle; static;
  end;

const
  /// <summary>
  ///   봉이 없는 상태(빈 셀).
  /// </summary>
  NO_BAR = -1;

  /// <summary>
  ///   가격이 없는 셀.
  /// </summary>
  STOCK_NAN = Double(0.0 / 0.0);

/// <summary>아직 셈하지 못한 값(NaN)만 ACount 개. 지표의 기간이 맞지 않을 때 돌려준다: 0 이면 값 0 에 선이 그려진다.</summary>
function StockNoValues(ACount: Integer): TArray<Double>;
/// <summary>날짜와 시각을 봉의 시각(yyyymmddhhnnss)으로.</summary>
function StockTime(ADate: TDateTime): Int64;
/// <summary>봉의 시각을 날짜와 시각으로. 날짜가 아닌 값이면 0.</summary>
function StockDate(ATime: Int64): TDateTime;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

class function TStockSession.None: TStockSession;
begin
  Result := Default(TStockSession);
end;

class function TStockSession.Make(AStartHour, AStartMinute, AEndHour, AEndMinute, AFoldMinutes: Integer): TStockSession;
begin
  Result.IsOn := True;
  Result.StartMinute := AStartHour * 60 + AStartMinute;
  Result.EndMinute := AEndHour * 60 + AEndMinute;
  Result.FoldUntilMinute := if AFoldMinutes > 0 then Result.EndMinute + AFoldMinutes else 0;
end;

class function TStockSession.Korea: TStockSession;
begin
  Result := Make(9, 0, 15, 30, 1);
end;

class function TStockSession.UnitedStates: TStockSession;
begin
  Result := Make(9, 30, 16, 0);
end;

function StockMinuteOfDay(ATime: Int64): Integer;
begin
  var LClock := ATime mod 1000000;
  Result := (LClock div 10000) * 60 + (LClock div 100) mod 100;
end;

function TStockSession.Holds(ATime: Int64): Boolean;
begin
  if not IsOn then
  begin
    Exit(True);
  end;

  var LMinute := StockMinuteOfDay(ATime);
  var LEnd := if FoldUntilMinute > EndMinute then FoldUntilMinute else EndMinute;
  Result := if CrossesMidnight then (LMinute >= StartMinute) or (LMinute < LEnd)
    else (LMinute >= StartMinute) and (LMinute < LEnd);
end;

function TStockSession.CrossesMidnight: Boolean;
begin
  Result := IsOn and (EndMinute <= StartMinute);
end;

function TStockSession.DayOf(ATime: Int64): Integer;
begin
  Result := ATime div 1000000;
  if CrossesMidnight and (StockMinuteOfDay(ATime) < (EndMinute + StartMinute) div 2) then
  begin
    Result := StockTime(StockDate(Int64(Result) * 1000000) - 1) div 1000000;
  end;
end;

function TStockSession.Folds(ATime: Int64): Boolean;
begin
  var LMinute := StockMinuteOfDay(ATime);
  Result := IsOn and (FoldUntilMinute > EndMinute) and (LMinute >= EndMinute) and (LMinute < FoldUntilMinute);
end;

function StockNoValues(ACount: Integer): TArray<Double>;
begin
  Result := nil;
  SetLength(Result, ACount);
  for var I := 0 to ACount - 1 do
  begin
    Result[I] := NaN;
  end;
end;

function StockTime(ADate: TDateTime): Int64;
begin
  var LYear, LMonth, LDay, LHour, LMinute, LSecond, LMilli: Word;
  DecodeDate(ADate, LYear, LMonth, LDay);
  DecodeTime(ADate, LHour, LMinute, LSecond, LMilli);
  Result := ((Int64(LYear) * 100 + LMonth) * 100 + LDay) * 1000000 + (LHour * 100 + LMinute) * 100 + LSecond;
end;

function StockDate(ATime: Int64): TDateTime;
begin
  var LDate := ATime div 1000000;
  var LClock := ATime mod 1000000;
  var LDay, LTime: TDateTime;
  if (LDate < 10101) or (LDate > 99991231) or
    not TryEncodeDate(LDate div 10000, LDate div 100 mod 100, LDate mod 100, LDay) or
    not TryEncodeTime(LClock div 10000, LClock div 100 mod 100, LClock mod 100, 0, LTime) then
  begin
    Exit(0);
  end;

  Result := LDay + LTime;
end;

{$REGION 'TStockColors JSON'}
function TStockColors.ToJson: string;
begin
  var LObj := TJsonObject.Create;
  try
    LObj.I['bg']         := Background;
    LObj.I['text']       := TextColor;
    LObj.I['grid']       := GridColor;
    LObj.I['up']         := UpColor;
    LObj.I['down']       := DownColor;
    LObj.I['crosshair']  := CrosshairColor;
    LObj.I['volUp']      := VolumeUpColor;
    LObj.I['volDown']    := VolumeDownColor;
    LObj.I['extHigh']    := ExtremeHighColor;
    LObj.I['extLow']     := ExtremeLowColor;
    LObj.S['font']       := FontName;

    Result := LObj.ToJSON;
  finally
    LObj.Free;
  end;
end;

function TStockColors.FromJson(const AJson: string): Boolean;

  { 주의: 한 줄 if 열한 개를 begin/end 로 풀면 마흔 줄이 넘고 무엇을 읽는지가 묻힌다.
    「있으면 덮는다」는 판단은 한 곳에 두고, 부르는 쪽은 키와 대상만 나열한다. }
  procedure ReadColor(AObj: TJsonObject; const AKey: string; var ATarget: TColor);
  begin
    if not AObj.Contains(AKey) then
    begin
      Exit;
    end;

    ATarget := AObj.I[AKey];
  end;

begin
  Result := False;

  if Trim(AJson) = '' then
  begin
    Exit;
  end;

  var LValue: TJsonBaseObject;
  try
    LValue := TJsonObject.Parse(AJson);
  except
    { 손상된 파일 하나가 스타일 기능 전체를 죽이지 않게 한다 — 없는 것으로 친다. }
    Exit;
  end;

  if not (LValue is TJsonObject) then
  begin
    LValue.Free;
    Exit;
  end;

  var LObj := TJsonObject(LValue);
  try
    { 주의: 있는 키만 덮는다 — 없는 색은 부르기 전 값이 남는다. }
    ReadColor(LObj, 'bg',        Background);
    ReadColor(LObj, 'text',      TextColor);
    ReadColor(LObj, 'grid',      GridColor);
    ReadColor(LObj, 'up',        UpColor);
    ReadColor(LObj, 'down',      DownColor);
    ReadColor(LObj, 'crosshair', CrosshairColor);
    ReadColor(LObj, 'volUp',     VolumeUpColor);
    ReadColor(LObj, 'volDown',   VolumeDownColor);
    ReadColor(LObj, 'extHigh',   ExtremeHighColor);
    ReadColor(LObj, 'extLow',    ExtremeLowColor);

    { 글꼴만 문자열이라 따로 읽는다. }
    if LObj.Contains('font') then
    begin
      FontName := LObj.S['font'];
    end;

    Result := True;
  finally
    LObj.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TStockBarStyle'}
class function TStockBarStyle.Default: TStockBarStyle;
begin
  Result.FillUpBody := True;
  Result.FillDownBody := True;
  Result.BorderWidth := 1.0;
  Result.WickWidth := 1.0;
end;
{$ENDREGION}

{$REGION 'TStockBar'}
class function TStockBar.Make(ATime: Int64; AOpen, AHigh, ALow, AClose, AVolume: Double): TStockBar;
begin
  Result.Time := ATime;
  Result.Open := AOpen;
  Result.High := AHigh;
  Result.Low := ALow;
  Result.Close := AClose;
  Result.Volume := AVolume;
end;
{$ENDREGION}

{$REGION 'TStockTick'}
class function TStockTick.Make(ATime: Int64; APrice, AVolume: Double): TStockTick;
begin
  Result.Time := ATime;
  Result.Price := APrice;
  Result.Volume := AVolume;
end;
{$ENDREGION}

{$REGION 'TStockColors'}
class function TStockColors.DefaultDark: TStockColors;
begin
  Result.Background    := TColor($1B1B1B);
  Result.TextColor     := TColor($D0D0D0);
  Result.GridColor     := TColor($333333);
  Result.UpColor       := TColor($5050F0);  // #F05050
  Result.DownColor     := TColor($FF8A4A);  // #4A8AFF — 어두운 바탕에서 3:1 을 넘는 파랑
  Result.CrosshairColor:= TColor($888888);
  Result.VolumeUpColor := Result.UpColor;
  Result.VolumeDownColor:= Result.DownColor;
  Result.ExtremeHighColor := Result.UpColor;
  Result.ExtremeLowColor  := Result.DownColor;
  Result.FontName         := '맑은 고딕';
end;

class function TStockColors.DefaultLight: TStockColors;
begin
  // 국내 HTS 의 배색 — 연한 크림 배경, 진한 축선, 선명한 적/청 캔들.
  Result.Background    := TColor($E8F0F2);  // RGB #F2F0E8 — 따뜻한 크림
  Result.TextColor     := TColor($000000);  // 검정 — 최대 가독성
  Result.GridColor     := TColor($A0A0A0);  // 축/격자 — 중간 회색 (식별성과 부담 균형)
  Result.UpColor       := TColor($0F0FE8);  // RGB #E80F0F — 선명한 빨강 (양봉)
  Result.DownColor     := TColor($E80F0F);  // RGB #0F0FE8 — 선명한 파랑 (음봉)
  Result.CrosshairColor:= TColor($202020);  // 십자선 — 거의 검정
  Result.VolumeUpColor := TColor($0F0FE8);
  Result.VolumeDownColor:= TColor($E80F0F);
  Result.ExtremeHighColor := Result.UpColor;
  Result.ExtremeLowColor  := Result.DownColor;
  Result.FontName         := '맑은 고딕';
end;

class function TStockColors.Solarized: TStockColors;
begin
  Result.Background    := TColor($362B00);  // base03
  Result.TextColor     := TColor($96A1A1);  // base0
  Result.GridColor     := TColor($423730);  // base02
  Result.UpColor       := TColor($1898DC);  // yellow#b58900 BGR
  Result.DownColor     := TColor($2F32DC);  // red#dc322f BGR
  Result.CrosshairColor:= TColor($596E75);  // base01
  Result.VolumeUpColor := TColor($1898DC);
  Result.VolumeDownColor:= TColor($2F32DC);
  Result.ExtremeHighColor := Result.UpColor;
  Result.ExtremeLowColor  := Result.DownColor;
  Result.FontName         := '맑은 고딕';
end;

class function TStockColors.Bloomberg: TStockColors;
begin
  Result.Background    := TColor($000000);
  Result.TextColor     := TColor($00B0FF);  // 호박색 텍스트 #FFB000 BGR
  Result.GridColor     := TColor($101820);
  Result.UpColor       := TColor($008000);  // green up
  Result.DownColor     := TColor($0000FF);  // red down
  Result.CrosshairColor:= TColor($00B0FF);
  Result.VolumeUpColor := TColor($00B000);
  Result.VolumeDownColor:= TColor($0000B0);
  Result.ExtremeHighColor := Result.UpColor;
  Result.ExtremeLowColor  := Result.DownColor;
  Result.FontName         := '맑은 고딕';
end;

class function TStockColors.HighContrast: TStockColors;
begin
  Result.Background    := TColor($000000);
  Result.TextColor     := TColor($FFFFFF);
  Result.GridColor     := TColor($606060);
  Result.UpColor       := TColor($00FFFF);  // 노랑
  Result.DownColor     := TColor($FFFFFF);  // 흰색
  Result.CrosshairColor:= TColor($00FF00);  // 청록
  Result.VolumeUpColor := TColor($00FFFF);
  Result.VolumeDownColor:= TColor($FF00FF);  // 마젠타
  Result.ExtremeHighColor := Result.UpColor;
  Result.ExtremeLowColor  := Result.DownColor;
  Result.FontName         := '맑은 고딕';
end;

class function TStockColors.Pastel: TStockColors;
begin
  Result.Background    := TColor($F8F4EC);
  Result.TextColor     := TColor($505040);
  Result.GridColor     := TColor($D8D0C0);
  Result.UpColor       := TColor($7A91E5);  // 부드러운 빨강 #E5917A BGR
  Result.DownColor     := TColor($A9C8E5);  // 부드러운 파랑 #E5C8A9 BGR
  Result.CrosshairColor:= TColor($A0A090);
  Result.VolumeUpColor := TColor($9AB1F5);
  Result.VolumeDownColor:= TColor($C9D8F5);
  Result.ExtremeHighColor := Result.UpColor;
  Result.ExtremeLowColor  := Result.DownColor;
  Result.FontName         := '맑은 고딕';
end;

class function TStockColors.Matrix: TStockColors;
begin
  Result.Background    := TColor($000000);
  Result.TextColor     := TColor($00FF00);
  Result.GridColor     := TColor($003000);
  Result.UpColor       := TColor($00FF00);
  Result.DownColor     := TColor($008000);
  Result.CrosshairColor:= TColor($00C000);
  Result.VolumeUpColor := TColor($00C000);
  Result.VolumeDownColor:= TColor($006000);
  Result.ExtremeHighColor := Result.UpColor;
  Result.ExtremeLowColor  := Result.DownColor;
  Result.FontName         := '맑은 고딕';
end;

{$ENDREGION}

{$REGION 'TStockMAPalette'}
function TStockMAPalette.ColorAt(AIndex: Integer): TColor;
begin
  if Length(Colors) = 0 then
    Exit(TColor($808080));
  // mod 사이클 — N개 이상 인덱스는 처음으로 순환
  if AIndex < 0 then
    AIndex := 0;
  Result := Colors[AIndex mod Length(Colors)];
end;

class function TStockMAPalette.Dark: TStockMAPalette;
begin
  // 주황·청록·노랑·자홍·초록·보라 — 이웃한 색이 색각 이상에서도 갈라지는 순서. 빨강과 파랑은 오르내림의 색이라 뺐다
  Result.Colors := [TColor($2466E7), TColor($88A800), TColor($058ED2), TColor($8B4DE2), TColor($23AC0A), TColor($EF8798)];
end;

class function TStockMAPalette.Light: TStockMAPalette;
begin
  // 주황·청록·노랑·자홍·초록·보라 — 이웃한 색이 색각 이상에서도 갈라지는 순서. 빨강과 파랑은 오르내림의 색이라 뺐다
  Result.Colors := [TColor($3072F4), TColor($94B800), TColor($00A6F2), TColor($AC7FEE), TColor($178A00), TColor($E24C6A)];
end;

class function TStockMAPalette.ForTheme(const AColors: TStockColors): TStockMAPalette;
begin
  // 배경 휘도(perceived luminance, ITU-R BT.601) 로 다크/라이트 자동 분기.
  // 0.5 이상 → 밝은 배경 → Light 팔레트
  var LBg := AColors.Background;
  var LB := (LBg shr 16) and $FF;
  var LG := (LBg shr 8) and $FF;
  var LR := LBg and $FF;
  var LLuminance := (0.299 * LR + 0.587 * LG + 0.114 * LB) / 255.0;
  if LLuminance >= 0.5 then
    Result := TStockMAPalette.Light
  else
    Result := TStockMAPalette.Dark;
end;
{$ENDREGION}

end.
