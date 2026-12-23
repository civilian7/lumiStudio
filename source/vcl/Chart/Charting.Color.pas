/// <summary>색 시스템 — 기본 colorway(트레이스 순환색) 팔레트.</summary>
unit Charting.Color;

interface

{$REGION 'uses'}
uses
  Vcl.Canvas,
  Charting.Types;
{$ENDREGION}

const
  /// <summary>차트 기본 글꼴 이름(맑은 고딕).</summary>
  CP_DEFAULT_FONT_NAME = '맑은 고딕';
  /// <summary>차트 기본 글꼴 크기(pt).</summary>
  CP_DEFAULT_FONT_SIZE = 9;

  /// <summary>금융형 차트(캔들/OHLC/Renko/P&F/EquiVolume/Waterfall)의 공통 상승·하락 색.
  ///   트레이스 유닛들이 함께 쓴다 — 팔레트를 바꿀 때 여기 한 곳만 고친다.</summary>
  CP_UP_COLOR: TChartColor = (Value: $FF26A69A);     // 상승(teal)
  CP_DOWN_COLOR: TChartColor = (Value: $FFEF5350);   // 하락(red)

  /// <summary>기본 colorway — ECharts 기본 팔레트 9색(파랑·초록·노랑·빨강·하늘·청록·주황·보라·분홍)
  ///   뒤에 첫 색을 한 번 더 둔 10칸.</summary>
  /// <remarks>주의: 열째 칸이 첫째와 같은 파랑이다 — 트레이스 0 과 9 가 같은 색으로 그려진다.
  ///   골든 기준 이미지가 이 순환에 맞춰져 있어 칸을 빼려면 기준 이미지와 함께 바꾼다.</remarks>
  CP_COLORWAY: array[0..9] of TChartColor = (
    (Value: $FF5470C6),
    (Value: $FF91CC75),
    (Value: $FFFAC858),
    (Value: $FFEE6666),
    (Value: $FF73C0DE),
    (Value: $FF3BA272),
    (Value: $FFFC8452),
    (Value: $FF9A60B4),
    (Value: $FFEA7CCC),
    (Value: $FF5470C6)
  );

type
  /// <summary>colorscale 정지점 — 위치 0..1 의 색.</summary>
  TChartColorStop = record
    Pos: Double;
    R: Byte;
    G: Byte;
    B: Byte;
  end;

/// <summary>순환 인덱스의 팔레트 색. 오버라이드가 설정돼 있으면 그 팔레트를, 없으면 기본 CP_COLORWAY 를 순환.</summary>
function CPColorwayAt(AIndex: Integer): TChartColor;
/// <summary>피겨-스코프 colorway 오버라이드 설정 — 비어있지 않으면 CPColorwayAt 가 이 팔레트를 순환한다.
/// 파싱/렌더 진입부에서 set→(작업)→복원(save/restore) 브래킷으로만 사용한다.</summary>
procedure CPSetColorwayOverride(const APalette: TArray<TChartColor>);
/// <summary>현재 colorway 오버라이드를 반환한다(브래킷 저장/복원용).</summary>
function CPGetColorwayOverride: TArray<TChartColor>;
/// <summary>RGB → 불투명 TChartColor.</summary>
function CPRgb(AR, AG, AB: Byte): TChartColor;
/// <summary>정지점 배열에서 t(0..1) 보간색. t 가 NaN(결측)이면 투명.</summary>
function CPInterpStops(const AStops: array of TChartColorStop; AT: Double): TChartColor;
/// <summary>이름 있는 colorscale 의 t(0..1) 샘플. 미지원 이름은 Viridis. t 가 NaN(결측)이면 투명.</summary>
function CPColorscale(const AName: string; AT: Double): TChartColor;
/// <summary>CSS 색 문자열 파싱 — '#rgb'/'#rgba'/'#rrggbb'/'#rrggbbaa'/'rgb(...)'/'rgba(...)'(백분율·소수·공백 꼴)/'transparent'/이름 일부. 실패 시 ADefault.</summary>
function CPParseColor(const AText: string; ADefault: TChartColor): TChartColor;
/// <summary>TChartColor → '#rrggbb' 또는 'rgba(...)' (알파&lt;255 시).</summary>
function CPColorToString(AColor: TChartColor): string;
/// <summary>RGB 에 밝기 계수를 곱한 색(알파 유지). 1 미만은 어둡게(깊이 큐잉·음영), 1 초과는
/// 밝게(강조 하이라이트) — 채널은 255 에서 포화한다. 음수·NaN 계수는 0(검정).</summary>
function CPScaleBrightness(AColor: TChartColor; AFactor: Single): TChartColor;
/// <summary>알파에 계수(0..1)를 곱한 색(RGB 유지). 호버 강조의 흐림·graphic 불투명도용.</summary>
function CPDimAlpha(AColor: TChartColor; AFactor: Single): TChartColor;
/// <summary>배경색 명도에 따른 대비 텍스트 색 — 밝은 배경(휘도>150)은 진회, 어두우면 흰색.</summary>
function CPContrastText(AColor: TChartColor): TChartColor;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math;
{$ENDREGION}

const
  // 대표 colorscale 정지점 (Plotly/matplotlib 근사)
  CP_VIRIDIS: array[0..4] of TChartColorStop = (
    (Pos: 0.0;  R: 68;  G: 1;   B: 84),
    (Pos: 0.25; R: 59;  G: 82;  B: 139),
    (Pos: 0.5;  R: 33;  G: 145; B: 140),
    (Pos: 0.75; R: 94;  G: 201; B: 98),
    (Pos: 1.0;  R: 253; G: 231; B: 37)
  );
  CP_JET: array[0..4] of TChartColorStop = (
    (Pos: 0.0;  R: 0;   G: 0;   B: 131),
    (Pos: 0.25; R: 0;   G: 153; B: 255),
    (Pos: 0.5;  R: 60;  G: 255; B: 60),
    (Pos: 0.75; R: 255; G: 195; B: 0),
    (Pos: 1.0;  R: 130; G: 0;   B: 0)
  );
  CP_GREYS: array[0..1] of TChartColorStop = (
    (Pos: 0.0; R: 255; G: 255; B: 255),
    (Pos: 1.0; R: 0;   G: 0;   B: 0)
  );
  CP_HOT: array[0..3] of TChartColorStop = (
    (Pos: 0.0;  R: 0;   G: 0;   B: 0),
    (Pos: 0.4;  R: 230; G: 0;   B: 0),
    (Pos: 0.75; R: 255; G: 210; B: 0),
    (Pos: 1.0;  R: 255; G: 255; B: 255)
  );

var
  // 피겨-스코프 colorway 오버라이드. 비어있으면 기본 CP_COLORWAY 사용. 단일 스레드(메인) 렌더/파싱
  // 브래킷 안에서만 set/restore 된다.
  GColorwayOverride: TArray<TChartColor>;

function CPColorwayAt(AIndex: Integer): TChartColor;
begin
  var LLen := Length(GColorwayOverride);
  if LLen = 0 then
  begin
    LLen := Length(CP_COLORWAY);
  end;

  // Delphi mod 는 음수 피제수에 음수를 반환 — 음수 인덱스도 순환하도록 정규화
  var LIdx := AIndex mod LLen;
  if LIdx < 0 then
  begin
    LIdx := LIdx + LLen;
  end;

  if Length(GColorwayOverride) > 0 then
  begin
    Result := GColorwayOverride[LIdx];
  end
  else
  begin
    Result := CP_COLORWAY[LIdx];
  end;
end;

procedure CPSetColorwayOverride(const APalette: TArray<TChartColor>);
begin
  GColorwayOverride := APalette;
end;

function CPGetColorwayOverride: TArray<TChartColor>;
begin
  Result := GColorwayOverride;
end;

function CPDimAlpha(AColor: TChartColor; AFactor: Single): TChartColor;
begin
  // 계수를 0..1 로 자른다 — 1 을 넘으면 알파가 255 를 넘어 shl 24 에서 잘려 엉뚱한 투명도가
  // 되고, NaN 이면 Round 가 엉뚱한 정수를 낸다(부동소수 예외를 켠 호스트에서는 EInvalidOp).
  var LF: Single := 0;
  if not IsNan(AFactor) then
  begin
    LF := EnsureRange(AFactor, 0, 1);
  end;

  var LA := Cardinal(Round(AColor.A * LF));
  Result := SCArgb((AColor.Value and $00FFFFFF) or (LA shl 24));
end;

function CPContrastText(AColor: TChartColor): TChartColor;
begin
  var LLum := 0.299 * AColor.R + 0.587 * AColor.G + 0.114 * AColor.B;
  if LLum > 150 then
  begin
    Result := SCArgb($FF303030);
  end
  else
  begin
    Result := SCArgb($FFFFFFFF);
  end;
end;

function CPScaleBrightness(AColor: TChartColor; AFactor: Single): TChartColor;
begin
  // 1 로 자르면 밝히는 쪽(×1.45 하이라이트)이 원색 그대로가 된다 — 계수가 아니라 채널을 자른다.
  var LF: Double := AFactor;
  if IsNan(LF) or (LF < 0) then
  begin
    LF := 0;
  end;

  // 256 배면 어느 채널이든 포화한다 — +Inf 가 0 채널과 곱해져 NaN 이 되는 것도 막는다.
  LF := Min(LF, 256.0);

  var LA := AColor.Value and $FF000000;
  var LR := Cardinal(Round(Min(255.0, AColor.R * LF)));
  var LG := Cardinal(Round(Min(255.0, AColor.G * LF)));
  var LB := Cardinal(Round(Min(255.0, AColor.B * LF)));
  Result := SCArgb(LA or (LR shl 16) or (LG shl 8) or LB);
end;

function CPRgb(AR, AG, AB: Byte): TChartColor;
begin
  Result := SCArgb($FF000000 or (Cardinal(AR) shl 16) or (Cardinal(AG) shl 8) or AB);
end;

function CPInterpStops(const AStops: array of TChartColorStop; AT: Double): TChartColor;
begin
  // 빈 정지점 배열 방어 — AStops[0] 접근 전 검사(릴리스에서 범위 밖 읽기 방지)
  if Length(AStops) = 0 then
  begin
    Exit(SCArgb($FF000000));
  end;

  // 결측은 칠하지 않는다 — NaN 은 모든 비교가 거짓이라 그대로 두면 마지막 정지점 색이 된다.
  if IsNan(AT) then
  begin
    Exit(SCArgb($00000000));
  end;

  var LT := EnsureRange(AT, 0, 1);
  if LT <= AStops[0].Pos then
  begin
    Exit(CPRgb(AStops[0].R, AStops[0].G, AStops[0].B));
  end;

  var LHigh := High(AStops);
  if LT >= AStops[LHigh].Pos then
  begin
    Exit(CPRgb(AStops[LHigh].R, AStops[LHigh].G, AStops[LHigh].B));
  end;

  for var I := 1 to LHigh do
  begin
    if LT <= AStops[I].Pos then
    begin
      var LA := AStops[I - 1];
      var LB := AStops[I];
      var LF := (LT - LA.Pos) / (LB.Pos - LA.Pos);
      Result := CPRgb(
        Round(LA.R + (LB.R - LA.R) * LF),
        Round(LA.G + (LB.G - LA.G) * LF),
        Round(LA.B + (LB.B - LA.B) * LF));
      Exit;
    end;
  end;

  Result := CPRgb(AStops[LHigh].R, AStops[LHigh].G, AStops[LHigh].B);
end;

function CPColorscale(const AName: string; AT: Double): TChartColor;
begin
  var LName := LowerCase(AName);
  if LName = 'jet' then
  begin
    Result := CPInterpStops(CP_JET, AT);
  end
  else
  if (LName = 'greys') or (LName = 'gray') or (LName = 'grey') then
  begin
    Result := CPInterpStops(CP_GREYS, AT);
  end
  else
  if LName = 'hot' then
  begin
    Result := CPInterpStops(CP_HOT, AT);
  end
  else
  begin
    Result := CPInterpStops(CP_VIRIDIS, AT);
  end;
end;

function HexNibble(C: Char): Integer;
begin
  case C of
    '0'..'9': Result := Ord(C) - Ord('0');
    'a'..'f': Result := Ord(C) - Ord('a') + 10;
    'A'..'F': Result := Ord(C) - Ord('A') + 10;
  else
    Result := -1;
  end;
end;

// 채널 값을 [ALo, AHi] 로 자른다. NaN 은 ALo — 'nan' 도 StrToFloat 가 받아들인다.
function ClampChannel(AValue, ALo, AHi: Double): Double;
begin
  if IsNan(AValue) then
  begin
    Exit(ALo);
  end;

  Result := EnsureRange(AValue, ALo, AHi);
end;

function CPParseColor(const AText: string; ADefault: TChartColor): TChartColor;
begin
  Result := ADefault;
  var LS := Trim(AText);
  if LS = '' then
  begin
    Exit;
  end;

  // 이름 일부
  var LLower := LowerCase(LS);
  if LLower = 'red' then
  begin
    Exit(SCArgb($FFFF0000));
  end;

  if LLower = 'green' then
  begin
    Exit(SCArgb($FF008000));
  end;

  if LLower = 'blue' then
  begin
    Exit(SCArgb($FF0000FF));
  end;

  if LLower = 'black' then
  begin
    Exit(SCArgb($FF000000));
  end;

  if LLower = 'white' then
  begin
    Exit(SCArgb($FFFFFFFF));
  end;

  if LLower = 'orange' then
  begin
    Exit(SCArgb($FFFFA500));
  end;

  if LLower = 'gray' then
  begin
    Exit(SCArgb($FF808080));
  end;

  if LLower = 'grey' then
  begin
    Exit(SCArgb($FF808080));
  end;

  if LLower = 'transparent' then
  begin
    Exit(SCArgb($00000000));
  end;

  // #rgb / #rgba / #rrggbb / #rrggbbaa
  if LS.StartsWith('#') then
  begin
    var LHex := LS.Substring(1);
    var LLen := Length(LHex);
    if not (LLen in [3, 4, 6, 8]) then
    begin
      Exit;
    end;

    // 니블 단위 검사 — 부분 무효 hex 가 통과하지 않게
    for var I := 1 to LLen do
    begin
      if HexNibble(LHex[I]) < 0 then
      begin
        Exit;
      end;
    end;

    var LR, LG, LB: Integer;
    var LA := 255;
    if LLen <= 4 then
    begin
      LR := HexNibble(LHex[1]) * 17;
      LG := HexNibble(LHex[2]) * 17;
      LB := HexNibble(LHex[3]) * 17;
      if LLen = 4 then
      begin
        LA := HexNibble(LHex[4]) * 17;
      end;
    end
    else
    begin
      LR := HexNibble(LHex[1]) * 16 + HexNibble(LHex[2]);
      LG := HexNibble(LHex[3]) * 16 + HexNibble(LHex[4]);
      LB := HexNibble(LHex[5]) * 16 + HexNibble(LHex[6]);
      if LLen = 8 then
      begin
        LA := HexNibble(LHex[7]) * 16 + HexNibble(LHex[8]);
      end;
    end;

    Exit(SCArgb((Cardinal(LA) shl 24) or (Cardinal(LR) shl 16) or (Cardinal(LG) shl 8) or Cardinal(LB)));
  end;

  // rgb(...) / rgba(...) — 쉼표 꼴과 CSS4 공백 꼴(rgb(255 0 0 / 50%)), 채널의 백분율·소수
  if LLower.StartsWith('rgb') then
  begin
    var LOpen := LS.IndexOf('(');
    var LClose := LS.IndexOf(')');
    if (LOpen > 0) and (LClose > LOpen) then
    begin
      var LInner := LS.Substring(LOpen + 1, LClose - LOpen - 1).Replace('/', ' ').Replace(',', ' ');
      var LParts := LInner.Split([' '], TStringSplitOptions.ExcludeEmpty);
      if Length(LParts) >= 3 then
      begin
        var LCh: array[0..3] of Integer;
        for var I := 0 to 2 do
        begin
          var LP := Trim(LParts[I]);
          var LV: Double;
          if LP.EndsWith('%') then
          begin
            LV := StrToFloatDef(LP.Substring(0, LP.Length - 1), 0, TFormatSettings.Invariant) * 2.55;
          end
          else
          begin
            LV := StrToFloatDef(LP, 0, TFormatSettings.Invariant);
          end;

          // 주의: 자른 뒤 Round 한다 — '1e30' 같은 값을 먼저 Round 하면 Integer 밖이라
          //   엉뚱한 채널 값이 된다(부동소수 예외를 켠 호스트에서는 EInvalidOp).
          LCh[I] := Round(ClampChannel(LV, 0, 255));
        end;

        LCh[3] := 255;
        if Length(LParts) >= 4 then
        begin
          var LP := Trim(LParts[3]);
          var LAlpha: Double;
          if LP.EndsWith('%') then
          begin
            LAlpha := StrToFloatDef(LP.Substring(0, LP.Length - 1), 100, TFormatSettings.Invariant) / 100;
          end
          else
          begin
            LAlpha := StrToFloatDef(LP, 1, TFormatSettings.Invariant);
          end;

          LCh[3] := Round(ClampChannel(LAlpha, 0, 1) * 255);
        end;

        Exit(SCArgb((Cardinal(LCh[3]) shl 24) or (Cardinal(LCh[0]) shl 16)
          or (Cardinal(LCh[1]) shl 8) or Cardinal(LCh[2])));
      end;
    end;
  end;
end;

function CPColorToString(AColor: TChartColor): string;
begin
  var LA := AColor.A;
  var LR := AColor.R;
  var LG := AColor.G;
  var LB := AColor.B;
  if LA = 255 then
  begin
    Result := Format('#%.2x%.2x%.2x', [LR, LG, LB]);
  end
  else
  begin
    Result := Format('rgba(%d,%d,%d,%s)', [LR, LG, LB,
      FloatToStr(LA / 255, TFormatSettings.Invariant)]);
  end;
end;

end.
