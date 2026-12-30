/// <summary>
///   The application's CSS (Vcl.Styles: its sheets, its forms' sheets, a control's own Style) over the style the platform
///   controls draw with (Vcl.Style's TResolvedStyle): what the application declares for a control wins over the platform
///   theme, as it does for the platform's own controls.
/// </summary>
/// <remarks>
///   Only what the application says of the control itself goes over: the default sheet's values are the platform's
///   look, and the platform theme already follows it (Vcl.Themes ApplyPlatformTheme gives it the variables).
/// </remarks>
unit Vcl.StyleBridge;

interface

{$REGION 'uses'}
uses
  Vcl.Base.Controls,
  Vcl.Style;
{$ENDREGION}

/// <summary>
///   AStyle (the platform's, for AControl or its part APart in the state AState) with the properties the application's CSS
///   declares for it put over.
/// </summary>
procedure OverlayAuthoredStyle(AControl: Vcl.Base.Controls.TControl; const APart: string; AState: TControlStyleState;
  var AStyle: TResolvedStyle);

/// <summary>Changes whenever a sheet or a control's Style or StyleClass changes: styles overlaid before are stale.</summary>
function AuthoredStyleGeneration: Integer;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.UITypes,
  Vcl.Styles;
{$ENDREGION}

{ $RRGGBB (CSS) to a VCL TColor ($00BBGGRR) }
function ToTColor(const AColor: TStyleColor): TColor;
begin
  var Rgb := AColor.Rgb;
  Result := TColor(((Rgb and $FF) shl 16) or (Rgb and $FF00) or ((Rgb shr 16) and $FF));
end;

{ SC's state as CSS pseudo-classes }
function StatesOf(AState: TControlStyleState): TStyleStates;
begin
  case AState of
    Vcl.Style.ssHover: Result := [Vcl.Styles.ssHover];
    Vcl.Style.ssFocus: Result := [Vcl.Styles.ssFocus];
    Vcl.Style.ssPressed: Result := [Vcl.Styles.ssHover, Vcl.Styles.ssActive];
    Vcl.Style.ssDisabled: Result := [Vcl.Styles.ssDisabled];
    Vcl.Style.ssChecked: Result := [Vcl.Styles.ssChecked];
    Vcl.Style.ssSelected: Result := [Vcl.Styles.ssSelected];
  else
    Result := [];
  end;
end;

procedure OverlayAuthoredStyle(AControl: Vcl.Base.Controls.TControl; const APart: string; AState: TControlStyleState;
  var AStyle: TResolvedStyle);
var
  Authored, OverChosen: TStyleProps;
begin
  var Css := AControl.AuthoredStyle(APart, StatesOf(AState), Authored, OverChosen);
  if Authored = [] then
    Exit;
  { a transparent color is "no fill": SC's own then }
  if (spBackground in Authored) and (Css.Background.A > 0) then
  begin
    AStyle.Bg := ToTColor(Css.Background);
    AStyle.BgToken := '';
    AStyle.BgOverChosen := spBackground in OverChosen;
    AStyle.BgAuthored := True;
  end;
  if (spColor in Authored) and (Css.Color.A > 0) then
  begin
    AStyle.Fg := ToTColor(Css.Color);
    AStyle.FgToken := '';
    AStyle.FgOverChosen := spColor in OverChosen;
    AStyle.FgAuthored := True;
  end;
  if (spBorderColor in Authored) and (Css.BorderColor.A > 0) then
  begin
    AStyle.BorderColor := ToTColor(Css.BorderColor);
    AStyle.BorderColorToken := '';
  end;
  if spBorderWidth in Authored then
    AStyle.BorderWidth := Css.BorderWidth;
  if spBorderRadius in Authored then
    AStyle.Radius := Round(Css.BorderRadius);
  if spPadding in Authored then
  begin
    var Padding := Round(Css.Padding);
    AStyle.PadLeft := Padding;
    AStyle.PadTop := Padding;
    AStyle.PadRight := Padding;
    AStyle.PadBottom := Padding;
  end;
  if spFontFamily in Authored then
    { SC takes one face: the list's first }
    AStyle.FontName := Trim(Css.FontFamily.Split([','])[0]).DeQuotedString('"').DeQuotedString('''');
  if spFontSize in Authored then
    { CSS px (1/96 in) to points }
    AStyle.FontSize := Round(Css.FontSize * 72 / 96);
  if spFontWeight in Authored then
  begin
    if not AStyle.FontStyleSet then
      AStyle.FontStyle := [];
    if Css.FontWeight >= 600 then
      Include(AStyle.FontStyle, fsBold)
    else
      Exclude(AStyle.FontStyle, fsBold);
    AStyle.FontStyleSet := True;
  end;
  if spTextAlign in Authored then
    AStyle.TextAlign := Ord(Css.TextAlign);
end;

function AuthoredStyleGeneration: Integer;
begin
  Result := StyleGeneration;
end;

end.
