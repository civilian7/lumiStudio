/// <summary>Utility deriving the SC 49-token color map from the core palette (16 slots).</summary>
unit Vcl.Palette;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Generics.Collections,
  System.Generics.Defaults,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Built-in core palette definition (Key=core slot name, Value=#RRGGBB).</summary>
  TPaletteDef = record
    Name: string;
    IsDark: Boolean;
    Core: TArray<TPair<string, string>>;
  end;

/// <summary>Adjusts the HSL lightness (L) of an RGB color by ADelta (-1..1). Clamped to 0..1.</summary>
function AdjustLightness(AColor: TColor; ADelta: Double): TColor;

/// <summary>
///   Derives the SC 49-token (41 UI + 8 syntax) color map from the core color map (16 slots).
///   The resulting TDictionary is owned and freed by the caller.
/// </summary>
function DeriveFromCore(const ACore: TDictionary<string, TColor>; AIsDark: Boolean): TDictionary<string, TColor>;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Winapi.Windows;
{$ENDREGION}

function AdjustLightness(AColor: TColor; ADelta: Double): TColor;
var
  LR: Double;
  LG: Double;
  LB: Double;
  LMax: Double;
  LMin: Double;
  LChroma: Double;
  LH: Double;
  LS: Double;
  LL: Double;

  function HueToRGB(AP, AQ, AT: Double): Double;
  begin
    if AT < 0 then
    begin
      AT := AT + 1;
    end;

    if AT > 1 then
    begin
      AT := AT - 1;
    end;

    if AT < 1 / 6 then
    begin
      Exit(AP + (AQ - AP) * 6 * AT);
    end;

    if AT < 1 / 2 then
    begin
      Exit(AQ);
    end;

    if AT < 2 / 3 then
    begin
      Exit(AP + (AQ - AP) * (2 / 3 - AT) * 6);
    end;

    Result := AP;
  end;

var
  LQ: Double;
  LP: Double;
begin
  var LRgb := ColorToRGB(AColor);
  LR := GetRValue(LRgb) / 255;
  LG := GetGValue(LRgb) / 255;
  LB := GetBValue(LRgb) / 255;

  LMax := Max(LR, Max(LG, LB));
  LMin := Min(LR, Min(LG, LB));
  LL := (LMax + LMin) / 2;
  LChroma := LMax - LMin;

  if LChroma = 0 then
  begin
    LH := 0;
    LS := 0;
  end
  else
  begin
    if LL > 0.5 then
    begin
      LS := LChroma / (2 - LMax - LMin);
    end
    else
    begin
      LS := LChroma / (LMax + LMin);
    end;

    if LMax = LR then
    begin
      LH := (LG - LB) / LChroma + IfThen(LG < LB, 6, 0);
    end
    else
    if LMax = LG then
    begin
      LH := (LB - LR) / LChroma + 2;
    end
    else
    begin
      LH := (LR - LG) / LChroma + 4;
    end;

    LH := LH / 6;
  end;

  LL := Max(0, Min(1, LL + ADelta));

  if LS = 0 then
  begin
    LR := LL;
    LG := LL;
    LB := LL;
  end
  else
  begin
    if LL < 0.5 then
    begin
      LQ := LL * (1 + LS);
    end
    else
    begin
      LQ := LL + LS - LL * LS;
    end;

    LP := 2 * LL - LQ;
    LR := HueToRGB(LP, LQ, LH + 1 / 3);
    LG := HueToRGB(LP, LQ, LH);
    LB := HueToRGB(LP, LQ, LH - 1 / 3);
  end;

  Result := RGB(Round(LR * 255), Round(LG * 255), Round(LB * 255));
end;

function DeriveFromCore(const ACore: TDictionary<string, TColor>; AIsDark: Boolean): TDictionary<string, TColor>;

  function C(const AKey: string): TColor;
  begin
    if not ACore.TryGetValue(AKey, Result) then
    begin
      { 누락 키 폴백 — 외부 core 팔레트 부분 정의 대비. 주의: 표면(bg.*)은 바탕색으로 물러난다 — 전경색으로 물러나면
        bg.alt·bg.elevated 가 없는 팔레트에서 패널·입력칸·단추가 글자색으로 칠해져 그 위 글자를 읽을 수 없었다. }
      if AKey.StartsWith('bg.') and ACore.TryGetValue('bg', Result) then
      begin
        Exit;
      end;

      if not ACore.TryGetValue('fg', Result) then
      begin
        if not ACore.TryGetValue('bg', Result) then
        begin
          Result := clGray;
        end;
      end;
    end;
  end;

  // 양수 = 바탕과 더 대비되게(다크는 밝게, 라이트는 어둡게). 라이트는 부호를 뒤집어 같은 뜻으로 맞춘다.
  function Shade(const AKey: string; ADelta: Double): TColor;
  begin
    if AIsDark then
    begin
      Result := AdjustLightness(C(AKey), ADelta);
    end
    else
    begin
      Result := AdjustLightness(C(AKey), -ADelta);
    end;
  end;

begin
  Result := TDictionary<string, TColor>.Create;

  // --- Surfaces ---
  Result.AddOrSetValue('bg', C('bg'));
  Result.AddOrSetValue('tab.active', C('bg'));
  Result.AddOrSetValue('splitter', C('bg'));
  Result.AddOrSetValue('bg.secondary', C('bg.alt'));
  Result.AddOrSetValue('bg.card', C('bg.alt'));
  Result.AddOrSetValue('panel.bg', C('bg.alt'));
  Result.AddOrSetValue('tab.bar', C('bg.alt'));
  Result.AddOrSetValue('caption.bg', C('bg.alt'));
  Result.AddOrSetValue('tab.inactive', C('bg.alt'));
  Result.AddOrSetValue('bg.tertiary', C('bg.elevated'));
  Result.AddOrSetValue('bg.input', C('bg.elevated'));
  Result.AddOrSetValue('control.bg', C('bg.elevated'));
  Result.AddOrSetValue('button.bg', C('bg.elevated'));
  Result.AddOrSetValue('tab.hover', C('bg.elevated'));
  Result.AddOrSetValue('bg.disabled', C('bg.elevated'));
  Result.AddOrSetValue('button.hover', Shade('bg.elevated', 0.06));
  { 주의: 눌림은 다크에서는 어둡게, 라이트에서는 hover 보다 더 어둡게 — 부호만 뒤집으면 라이트에서 밝게 가 흰 바탕
    (#FFFFFF)에서 1 로 잘려 눌린 단추가 평상시와 같았다. }
  if AIsDark then
  begin
    Result.AddOrSetValue('button.pressed', Shade('bg.elevated', -0.06));
  end
  else
  begin
    Result.AddOrSetValue('button.pressed', Shade('bg.elevated', 0.12));
  end;

  // --- Selection / Border ---
  Result.AddOrSetValue('selection', C('selection'));
  Result.AddOrSetValue('accent.subtle', C('selection'));
  Result.AddOrSetValue('border', C('border'));
  Result.AddOrSetValue('window.border', C('border'));
  Result.AddOrSetValue('scrollbar', C('border'));
  Result.AddOrSetValue('border.subtle', Shade('border', -0.06));
  Result.AddOrSetValue('border.strong', Shade('border', 0.10));
  Result.AddOrSetValue('scrollbar.hover', Shade('border', 0.12));

  // --- Text ---
  Result.AddOrSetValue('text', C('fg'));
  Result.AddOrSetValue('control.text', C('fg'));
  Result.AddOrSetValue('text.inverse', C('bg'));
  Result.AddOrSetValue('selection.text', C('fg'));
  Result.AddOrSetValue('text.secondary', C('fg.dim'));
  Result.AddOrSetValue('text.disabled', Shade('fg.dim', -0.15));

  // --- Accent ---
  Result.AddOrSetValue('accent', C('accent'));
  Result.AddOrSetValue('border.focus', C('accent'));
  Result.AddOrSetValue('button.primary', C('accent'));
  Result.AddOrSetValue('text.link', C('accent'));
  Result.AddOrSetValue('accent.hover', Shade('accent', -0.08));
  Result.AddOrSetValue('accent.pressed', Shade('accent', -0.16));

  // --- Status (신택스 팔레트에서 파생) ---
  Result.AddOrSetValue('status.success', C('syntax.string'));
  Result.AddOrSetValue('status.warning', C('syntax.number'));
  Result.AddOrSetValue('status.danger', C('syntax.variable'));

  // --- Misc 고정 ---
  Result.AddOrSetValue('shadow', TColor($000000));

  // --- Syntax (그대로 통과) ---
  for var LKey in ['syntax.keyword', 'syntax.string', 'syntax.number',
                   'syntax.function', 'syntax.type', 'syntax.operator',
                   'syntax.variable', 'syntax.directive'] do
  begin
    Result.AddOrSetValue(LKey, C(LKey));
  end;
end;

end.
