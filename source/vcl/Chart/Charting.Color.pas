/// <summary>Color system: the default colorway (colors cycled through by traces) palette.</summary>
unit Charting.Color;

interface

{$REGION 'uses'}
uses
  Vcl.Canvas,
  Charting.Types;
{$ENDREGION}

const
  /// <summary>Default chart font name (Malgun Gothic).</summary>
  DEFAULT_FONT_NAME = '맑은 고딕';
  /// <summary>Default chart font size (pt).</summary>
  DEFAULT_FONT_SIZE = 9;

  /// <summary>Common up and down colors of financial charts (candle/OHLC/Renko/P&F/EquiVolume/Waterfall).
  ///   The trace units use them together: to change the palette, fix it only here.</summary>
  UP_COLOR: TChartColor = (Value: $FF26A69A);     // up (teal)
  DOWN_COLOR: TChartColor = (Value: $FFEF5350);   // down (red)

  /// <summary>Default colorway: 10 slots, the 9 colors of the default ECharts palette (blue, green, yellow, red, sky,
  ///   teal, orange, purple, pink) followed by the first color once more.</summary>
  /// <remarks>Warning: the tenth slot is the same blue as the first: traces 0 and 9 are drawn in the same color.
  ///   The golden reference images are matched to this cycle, so to remove the slot change it together with the
  ///   reference images.</remarks>
  COLORWAY: array[0..9] of TChartColor = (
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
  /// <summary>Colorscale stop: the color at position 0..1.</summary>
  TChartColorStop = record
    Pos: Double;
    R: Byte;
    G: Byte;
    B: Byte;
  end;

/// <summary>Palette color of a cyclic index. Cycles through the override palette if one is set, otherwise the default
/// COLORWAY.</summary>
function ColorwayAt(AIndex: Integer): TChartColor;
/// <summary>Sets the figure-scope colorway override: if not empty, ColorwayAt cycles through this palette.
/// Use only in a set→(work)→restore (save/restore) bracket at the entry of parsing/rendering.</summary>
procedure SetColorwayOverride(const APalette: TArray<TChartColor>);
/// <summary>Returns the current colorway override (for save/restore brackets).</summary>
function GetColorwayOverride: TArray<TChartColor>;
/// <summary>RGB → opaque TChartColor.</summary>
function MakeRgb(AR, AG, AB: Byte): TChartColor;
/// <summary>Color interpolated at t (0..1) over a stop array. Transparent if t is NaN (missing).</summary>
function InterpStops(const AStops: array of TChartColorStop; AT: Double): TChartColor;
/// <summary>Sample at t (0..1) of a named colorscale. Unsupported names give Viridis. Transparent if t is NaN
/// (missing).</summary>
function ColorscaleAt(const AName: string; AT: Double): TChartColor;
/// <summary>Parses a CSS color string: '#rgb'/'#rgba'/'#rrggbb'/'#rrggbbaa'/'rgb(...)'/'rgba(...)' (percentage,
/// decimal and space forms)/'transparent'/some names. ADefault on failure.</summary>
function ParseColor(const AText: string; ADefault: TChartColor): TChartColor;
/// <summary>TChartColor → '#rrggbb' or 'rgba(...)' (when alpha&lt;255).</summary>
function ChartColorToString(AColor: TChartColor): string;
/// <summary>Color with RGB multiplied by a brightness factor (alpha kept). Below 1 darkens (depth cueing, shading),
/// above 1 brightens (emphasis highlight): channels saturate at 255. A negative or NaN factor gives 0 (black).</summary>
function ScaleBrightness(AColor: TChartColor; AFactor: Single): TChartColor;
/// <summary>Color with alpha multiplied by a factor (0..1) (RGB kept). For dimming in hover emphasis and graphic
/// opacity.</summary>
function DimAlpha(AColor: TChartColor; AFactor: Single): TChartColor;
/// <summary>Contrasting text color according to the background lightness: dark gray on a light background
/// (luminance>150), white on a dark one.</summary>
function ContrastText(AColor: TChartColor): TChartColor;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math;
{$ENDREGION}

const
  // 대표 colorscale 정지점 (Plotly/matplotlib 근사)
  VIRIDIS: array[0..4] of TChartColorStop = (
    (Pos: 0.0;  R: 68;  G: 1;   B: 84),
    (Pos: 0.25; R: 59;  G: 82;  B: 139),
    (Pos: 0.5;  R: 33;  G: 145; B: 140),
    (Pos: 0.75; R: 94;  G: 201; B: 98),
    (Pos: 1.0;  R: 253; G: 231; B: 37)
  );
  JET: array[0..4] of TChartColorStop = (
    (Pos: 0.0;  R: 0;   G: 0;   B: 131),
    (Pos: 0.25; R: 0;   G: 153; B: 255),
    (Pos: 0.5;  R: 60;  G: 255; B: 60),
    (Pos: 0.75; R: 255; G: 195; B: 0),
    (Pos: 1.0;  R: 130; G: 0;   B: 0)
  );
  GREYS: array[0..1] of TChartColorStop = (
    (Pos: 0.0; R: 255; G: 255; B: 255),
    (Pos: 1.0; R: 0;   G: 0;   B: 0)
  );
  HOT: array[0..3] of TChartColorStop = (
    (Pos: 0.0;  R: 0;   G: 0;   B: 0),
    (Pos: 0.4;  R: 230; G: 0;   B: 0),
    (Pos: 0.75; R: 255; G: 210; B: 0),
    (Pos: 1.0;  R: 255; G: 255; B: 255)
  );

var
  // 피겨-스코프 colorway 오버라이드. 비어있으면 기본 COLORWAY 사용. 단일 스레드(메인) 렌더/파싱
  // 브래킷 안에서만 set/restore 된다.
  GColorwayOverride: TArray<TChartColor>;

function ColorwayAt(AIndex: Integer): TChartColor;
begin
  var LLen := Length(GColorwayOverride);
  if LLen = 0 then
  begin
    LLen := Length(COLORWAY);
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
    Result := COLORWAY[LIdx];
  end;
end;

procedure SetColorwayOverride(const APalette: TArray<TChartColor>);
begin
  GColorwayOverride := APalette;
end;

function GetColorwayOverride: TArray<TChartColor>;
begin
  Result := GColorwayOverride;
end;

function DimAlpha(AColor: TChartColor; AFactor: Single): TChartColor;
begin
  // 계수를 0..1 로 자른다 — 1 을 넘으면 알파가 255 를 넘어 shl 24 에서 잘려 엉뚱한 투명도가
  // 되고, NaN 이면 Round 가 엉뚱한 정수를 낸다(부동소수 예외를 켠 호스트에서는 EInvalidOp).
  var LF: Single := 0;
  if not IsNan(AFactor) then
  begin
    LF := EnsureRange(AFactor, 0, 1);
  end;

  var LA := Cardinal(Round(AColor.A * LF));
  Result := Argb((AColor.Value and $00FFFFFF) or (LA shl 24));
end;

function ContrastText(AColor: TChartColor): TChartColor;
begin
  var LLum := 0.299 * AColor.R + 0.587 * AColor.G + 0.114 * AColor.B;
  if LLum > 150 then
  begin
    Result := Argb($FF303030);
  end
  else
  begin
    Result := Argb($FFFFFFFF);
  end;
end;

function ScaleBrightness(AColor: TChartColor; AFactor: Single): TChartColor;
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
  Result := Argb(LA or (LR shl 16) or (LG shl 8) or LB);
end;

function MakeRgb(AR, AG, AB: Byte): TChartColor;
begin
  Result := Argb($FF000000 or (Cardinal(AR) shl 16) or (Cardinal(AG) shl 8) or AB);
end;

function InterpStops(const AStops: array of TChartColorStop; AT: Double): TChartColor;
begin
  // 빈 정지점 배열 방어 — AStops[0] 접근 전 검사(릴리스에서 범위 밖 읽기 방지)
  if Length(AStops) = 0 then
  begin
    Exit(Argb($FF000000));
  end;

  // 결측은 칠하지 않는다 — NaN 은 모든 비교가 거짓이라 그대로 두면 마지막 정지점 색이 된다.
  if IsNan(AT) then
  begin
    Exit(Argb($00000000));
  end;

  var LT := EnsureRange(AT, 0, 1);
  if LT <= AStops[0].Pos then
  begin
    Exit(MakeRgb(AStops[0].R, AStops[0].G, AStops[0].B));
  end;

  var LHigh := High(AStops);
  if LT >= AStops[LHigh].Pos then
  begin
    Exit(MakeRgb(AStops[LHigh].R, AStops[LHigh].G, AStops[LHigh].B));
  end;

  for var I := 1 to LHigh do
  begin
    if LT <= AStops[I].Pos then
    begin
      var LA := AStops[I - 1];
      var LB := AStops[I];
      var LF := (LT - LA.Pos) / (LB.Pos - LA.Pos);
      Result := MakeRgb(
        Round(LA.R + (LB.R - LA.R) * LF),
        Round(LA.G + (LB.G - LA.G) * LF),
        Round(LA.B + (LB.B - LA.B) * LF));
      Exit;
    end;
  end;

  Result := MakeRgb(AStops[LHigh].R, AStops[LHigh].G, AStops[LHigh].B);
end;

function ColorscaleAt(const AName: string; AT: Double): TChartColor;
begin
  var LName := LowerCase(AName);
  if LName = 'jet' then
  begin
    Result := InterpStops(JET, AT);
  end
  else
  if (LName = 'greys') or (LName = 'gray') or (LName = 'grey') then
  begin
    Result := InterpStops(GREYS, AT);
  end
  else
  if LName = 'hot' then
  begin
    Result := InterpStops(HOT, AT);
  end
  else
  begin
    Result := InterpStops(VIRIDIS, AT);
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

function ParseColor(const AText: string; ADefault: TChartColor): TChartColor;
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
    Exit(Argb($FFFF0000));
  end;

  if LLower = 'green' then
  begin
    Exit(Argb($FF008000));
  end;

  if LLower = 'blue' then
  begin
    Exit(Argb($FF0000FF));
  end;

  if LLower = 'black' then
  begin
    Exit(Argb($FF000000));
  end;

  if LLower = 'white' then
  begin
    Exit(Argb($FFFFFFFF));
  end;

  if LLower = 'orange' then
  begin
    Exit(Argb($FFFFA500));
  end;

  if LLower = 'gray' then
  begin
    Exit(Argb($FF808080));
  end;

  if LLower = 'grey' then
  begin
    Exit(Argb($FF808080));
  end;

  if LLower = 'transparent' then
  begin
    Exit(Argb($00000000));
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

    Exit(Argb((Cardinal(LA) shl 24) or (Cardinal(LR) shl 16) or (Cardinal(LG) shl 8) or Cardinal(LB)));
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

        Exit(Argb((Cardinal(LCh[3]) shl 24) or (Cardinal(LCh[0]) shl 16)
          or (Cardinal(LCh[1]) shl 8) or Cardinal(LCh[2])));
      end;
    end;
  end;
end;

function ChartColorToString(AColor: TChartColor): string;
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
