/// <summary>
///   Common types, metrics and color resolver of the SCButton family. A leaf unit with no VCL control dependency.
/// </summary>
unit Vcl.ButtonTypes;

interface

{$REGION 'uses'}
uses
  System.Types,
  System.UITypes,
  Vcl.Style,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Button size preset. bsCustom (default) is the state where the user set the size directly: it is enum
  ///   index 0, so zero-initialized fields automatically become bsCustom.</summary>
  TButtonSize = (
    bsCustom,
    bsSmall,
    bsMedium,
    bsLarge
  );

  /// <summary>Color variant by meaning of a button.</summary>
  /// <remarks>
  ///   Warning: <c>bvSubtle</c> and <c>bvGhost</c> look the same normally and differ on hover: subtle gives only a
  ///   faint fill, while ghost gives a fill plus a border. Use ghost where the chrome has been stripped away, such
  ///   as status bars and toolbars, to show "this is a button" only on hover.
  /// </remarks>
  TButtonVariant = (
    bvDefault,
    bvPrimary,
    bvSubtle,
    bvDanger,
    bvSuccess,
    bvGhost
  );

  /// <summary>Display form of button content.</summary>
  TButtonDisplay = (
    bdText,
    bdIcon,
    bdIconText,
    bdIconTextDesc
  );

  /// <summary>Icon placement.</summary>
  TIconPosition = (
    ipLeft,
    ipRight,
    ipTop
  );

  /// <summary>Converts a custom size to <c>Custom</c> and the size presets to <c>Small</c>, <c>Medium</c>,
/// <c>Large</c>.</summary>
  TButtonSizeHelper = record helper for TButtonSize
    /// <summary>Returns the size preset name as a string.</summary>
    function ToString: string;
  end;

  /// <summary>Converts a button variant to an English name such as <c>Primary</c>, <c>Danger</c> or
/// <c>Ghost</c>.</summary>
  TButtonVariantHelper = record helper for TButtonVariant
    /// <summary>Returns the name of the semantic variant as a string.</summary>
    function ToString: string;
  end;

  /// <summary>Converts the combinations text, icon, icon and text, and with description to <c>Text</c>, <c>Icon</c>,
/// <c>IconText</c> and <c>IconTextDesc</c>.</summary>
  TButtonDisplayHelper = record helper for TButtonDisplay
    /// <summary>Returns the display form name as a string.</summary>
    function ToString: string;
  end;

  /// <summary>Converts left, right and top icon placement to <c>Left</c>, <c>Right</c> and <c>Top</c>.</summary>
  TIconPositionHelper = record helper for TIconPosition
    /// <summary>Returns the icon position as a string.</summary>
    function ToString: string;
  end;

  /// <summary>Bundle of metrics decided by the size preset.</summary>
  TButtonMetrics = record
    Height: Integer;
    PadH: Integer;
    PadV: Integer;
    Gap: Integer;
    FontSize: Integer;
    IconSize: Integer;
    Radius: Integer;
  end;

  /// <summary>Button colors resolved per state.</summary>
  TButtonColors = record
    Bg: TColor;
    Fg: TColor;
    Border: TColor;
  end;

/// <summary>Returns the metrics of a size preset. bsCustom returns the bsMedium values as a fallback.</summary>
function ButtonMetrics(ASize: TButtonSize): TButtonMetrics;
/// <summary>Returns the button colors resolved by variant × state × enabled.
///   Unset/transparent is returned as STYLE_TRANSPARENT (the consumer treats it as not rendered).
///   The function itself has no control instance, so it does not access the cascade directly: per-variant overrides
///   are resolved by the caller (`TButton`/`TCustomDropDownButton`) on a separate part axis with
///   `ResolvedPartStyle(LowerCase(AVariant.ToString), AState)` and laid on top of this result (the variant name
///   itself is the part selector, as in `TButton::primary`).</summary>
function ButtonColors(AVariant: TButtonVariant; AState: TControlStyleState; AEnabled: Boolean): TButtonColors;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

function TButtonSizeHelper.ToString: string;
begin
  case Self of
    bsSmall:
      Result := 'Small';
    bsMedium:
      Result := 'Medium';
    bsLarge:
      Result := 'Large';
  else
    Result := 'Custom';
  end;
end;

function TButtonVariantHelper.ToString: string;
begin
  case Self of
    bvDefault:
      Result := 'Default';
    bvPrimary:
      Result := 'Primary';
    bvSubtle:
      Result := 'Subtle';
    bvDanger:
      Result := 'Danger';
    bvGhost:
      Result := 'Ghost';
  else
    Result := 'Success';
  end;
end;

function TButtonDisplayHelper.ToString: string;
begin
  case Self of
    bdText:
      Result := 'Text';
    bdIcon:
      Result := 'Icon';
    bdIconText:
      Result := 'IconText';
  else
    Result := 'IconTextDesc';
  end;
end;

function ButtonMetrics(ASize: TButtonSize): TButtonMetrics;
begin
  case ASize of
    bsSmall:
    begin
      Result.Height := 24;
      Result.PadH := 8;
      Result.PadV := 3;
      Result.Gap := 4;
      Result.FontSize := 9;
      Result.IconSize := 14;
      Result.Radius := ThemeMetric('radius.md', 4); // 테마 수치를 따름(flat 이면 0)
    end;
    bsLarge:
    begin
      Result.Height := 36;
      Result.PadH := 16;
      Result.PadV := 7;
      Result.Gap := 8;
      Result.FontSize := 11;
      Result.IconSize := 18;
      Result.Radius := ThemeMetric('radius.lg', 8); // 테마 수치를 따름(flat 이면 0)
    end;
  else
  begin
    // bsMedium 및 bsCustom 폴백 — DataChat 표준 dialog 버튼(80x28) 안착값
    Result.Height := 28;
    Result.PadH := 12;
    Result.PadV := 5;
    Result.Gap := 6;
    Result.FontSize := 10;
    Result.IconSize := 16;
    Result.Radius := if ThemeMetric('radius.md', 4) = 0 then 0 else 6; // 테마가 flat(반경 0)이면 0
  end;
  end;
end;

function ButtonColors(AVariant: TButtonVariant; AState: TControlStyleState; AEnabled: Boolean): TButtonColors;
var
  LDelta: Integer;
begin
  // 비활성 — 상태 무관 disabled 토큰
  if not AEnabled then
  begin
    Result.Bg := Theme('button.disabled.bg');
    Result.Fg := Theme('button.disabled.fg');
    Result.Border := Theme('border.subtle');

    { 주의: 평소에 판이 없는 변형(Subtle·Ghost)은 꺼져도 판을 만들지 않는다 — 도구 막대의 고스트 단추가 꺼지는 순간
      회색 상자로 바뀌었다. 글자만 흐리게 한다. }
    if AVariant in [bvSubtle, bvGhost] then
    begin
      Result.Bg := STYLE_TRANSPARENT;
      Result.Border := STYLE_TRANSPARENT;
    end;

    Exit;
  end;

  // 밝기 델타 — 다크에서 hover 는 밝게(+), 라이트에서는 반대(기존 BtnBgColor 규칙 계승)
  LDelta := IfThen(IsDarkTheme, 1, -1);

  case AVariant of
    bvDefault:
    begin
      Result.Fg := Theme('button.fg');
      Result.Border := Theme('button.border');
      case AState of
        ssHover:
          Result.Bg := Theme('button.hover');
        ssPressed:
          Result.Bg := Theme('button.pressed');
      else
        Result.Bg := Theme('button.bg');
      end;
    end;

    bvPrimary:
    begin
      Result.Fg := Theme('text.inverse');
      case AState of
        ssHover:
          Result.Bg := Theme('accent.hover');
        ssPressed:
          Result.Bg := Theme('accent.pressed');
      else
        Result.Bg := Theme('accent');
      end;
      Result.Border := Result.Bg;
    end;

    bvSubtle:
    begin
      Result.Fg := Theme('text');
      // Subtle 은 테두리가 항상 투명 — 상태 분기 전 고정
      Result.Border := STYLE_TRANSPARENT;
      case AState of
        ssHover:
          Result.Bg := Theme('button.hover');
        ssPressed:
          Result.Bg := Theme('button.pressed');
      else
        Result.Bg := STYLE_TRANSPARENT;
      end;
    end;

    bvDanger:
    begin
      Result.Fg := Theme('text.inverse');
      var LBase := Theme('status.danger');
      case AState of
        ssHover:
          Result.Bg := LBase.AdjustBrightness(18 * LDelta);
        ssPressed:
          Result.Bg := LBase.AdjustBrightness(-12 * LDelta);
      else
        Result.Bg := LBase;
      end;
      { 상태색은 어두운 테마에서 밝다(초록·붉은색). 흰 글자가 읽히지 않으면 짙은 글자로. }
      if Theme('text.inverse') = clWhite then
        Result.Fg := TextColorOn(LBase);
      // Bg 확정 후 Border 에 복사
      Result.Border := Result.Bg;
    end;

    bvGhost:
    begin
      Result.Fg := Theme('text');

      { 주의: <b>테두리는 마우스가 올라갔을 때만</b> — 이것이 subtle 과 갈리는 유일한 점이다.
        평소에 상자가 없으니 「지금 상태를 적어 둔 글자」처럼 보이지만, 마우스가 닿으면
        상자가 떠올라 누를 것임이 드러난다. }
      case AState of
        ssHover:
        begin
          Result.Bg := Theme('button.hover');
          Result.Border := Theme('button.border');
        end;
        ssPressed:
        begin
          Result.Bg := Theme('button.pressed');
          Result.Border := Theme('button.border');
        end;
      else
        Result.Bg := STYLE_TRANSPARENT;
        Result.Border := STYLE_TRANSPARENT;
      end;
    end;

    bvSuccess:
    begin
      Result.Fg := Theme('text.inverse');
      var LBase := Theme('status.success');
      case AState of
        ssHover:
          Result.Bg := LBase.AdjustBrightness(18 * LDelta);
        ssPressed:
          Result.Bg := LBase.AdjustBrightness(-12 * LDelta);
      else
        Result.Bg := LBase;
      end;
      { 상태색은 어두운 테마에서 밝다(초록·붉은색). 흰 글자가 읽히지 않으면 짙은 글자로. }
      if Theme('text.inverse') = clWhite then
        Result.Fg := TextColorOn(LBase);
      // Bg 확정 후 Border 에 복사
      Result.Border := Result.Bg;
    end;
  else
    Result.Bg := Theme('button.bg');
    Result.Fg := Theme('button.fg');
    Result.Border := Theme('button.border');
  end;
end;

function TIconPositionHelper.ToString: string;
begin
  case Self of
    ipLeft:
      Result := 'Left';
    ipRight:
      Result := 'Right';
  else
    Result := 'Top';
  end;
end;

end.
