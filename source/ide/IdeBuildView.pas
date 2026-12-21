unit IdeBuildView;

{ The Compiling window's face: a ring with how far the build is, what the compiler does now, the build's steps
  (compile, link) and the counts of what it reported. It draws what TBuildWatch tells it, and nothing else. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Types, System.Math, System.UITypes, Winapi.Windows, Vcl.WinControls,
  Vcl.Controls, Vcl.Direct2D, Vcl.Themes, Vcl.Timers;
{$ENDREGION}

type
  { waiting: the compiler has not come to the first unit yet }
  TBuildPhase = (bpWaiting, bpCompile, bpLink, bpDone, bpFailed, bpCancelled);

  TBuildView = class(TCustomControl)
  private
    FTimer: Vcl.Timers.TTimer;
    FPhase: TBuildPhase;
    FPercent: Integer;
    { the percentage drawn: it follows FPercent }
    FShown: Double;
    FStarted: UInt64;
    FFailedStep: Integer;
    procedure SetPhase(AValue: TBuildPhase);
    procedure SetPercent(AValue: Integer);
    procedure Animate(Sender: TObject);
    function Scaled(AValue: Integer): Integer;
    function PhaseColor: TColor;
    procedure DrawRing(ACanvas: TD2DCanvas; ACenterX, ACenterY, ARadius: Integer);
    procedure DrawSteps(ACanvas: TD2DCanvas; const ARect: TRect);
    procedure DrawCount(ACanvas: TD2DCanvas; const ARect: TRect; const AName: string; ACount: Integer; AColor: TColor);
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    ProjectName, StateText, Elapsed, TotalLines: string;
    Units, Hints, Warnings, Errors: Integer;
    { False: a syntax check, which links nothing }
    Links: Boolean;
    constructor Create(AOwner: TComponent); override;
    function AutomationKind: TAutomationKind; override;
    property Phase: TBuildPhase read FPhase write SetPhase;
    { never back: a build's later compile (the forms' registration) does not start it over }
    property Percent: Integer read FPercent write SetPercent;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang, IdeStrings;
{$ENDREGION}

constructor TBuildView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Links := True;
  FStarted := GetTickCount64;
  FTimer := Vcl.Timers.TTimer.Create(Self);
  FTimer.Interval := 30;
  FTimer.OnTimer := Animate;
  FTimer.Enabled := True;
end;

function TBuildView.AutomationKind: TAutomationKind;
begin
  Result := akImage;
end;

function TBuildView.Scaled(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, CurrentPPI, 96);
end;

procedure TBuildView.SetPhase(AValue: TBuildPhase);
begin
  if FPhase = AValue then
    Exit;
  { where it stopped: that step is the one marked }
  if AValue in [bpFailed, bpCancelled] then
    FFailedStep := if FPhase = bpLink then 1 else 0;
  FPhase := AValue;
  Invalidate;
end;

procedure TBuildView.SetPercent(AValue: Integer);
begin
  FPercent := System.Math.Max(FPercent, AValue);
end;

procedure TBuildView.Animate(Sender: TObject);
begin
  FShown := FShown + (FPercent - FShown) * 0.2;
  if Abs(FPercent - FShown) < 0.5 then
    FShown := FPercent;
  { nothing moves once the build is over and the ring has arrived }
  if (FPhase >= bpDone) and (FShown = FPercent) then
    FTimer.Enabled := False;
  Invalidate;
end;

function TBuildView.PhaseColor: TColor;
begin
  case FPhase of
    bpDone: Result := Theme('status.success');
    bpFailed: Result := Theme('status.danger');
    bpCancelled: Result := Theme('text.secondary');
  else
    Result := Theme('accent');
  end;
end;

procedure TBuildView.DrawRing(ACanvas: TD2DCanvas; ACenterX, ACenterY, ARadius: Integer);
begin
  var Thickness := Scaled(8);
  var Color := PhaseColor;
  ACanvas.DrawArc(ACenterX, ACenterY, ARadius, 0, 360, Theme('border'), 0.6, Thickness);
  if FPhase >= bpDone then
  begin
    ACanvas.FillCircle(ACenterX, ACenterY, ARadius, Color, 0.12);
    ACanvas.DrawArc(ACenterX, ACenterY, ARadius, 0, 360, Color, 1, Thickness);
    if FPhase = bpDone then
      ACanvas.DrawCheckmark(ACenterX, ACenterY, Scaled(32), Color, 1, Scaled(3))
    else
      ACanvas.DrawClose(ACenterX, ACenterY, Scaled(24), Color, 1, Scaled(3));
    Exit;
  end;

  var Turn := (GetTickCount64 - FStarted) mod 1400 / 1400 * 360;
  if FPhase = bpWaiting then
  begin
    ACanvas.DrawArc(ACenterX, ACenterY, ARadius, Turn - 90, 80, Color, 1, Thickness);
    Exit;
  end;
  var Sweep := FShown * 3.6;
  if Sweep > 0 then
    ACanvas.DrawArc(ACenterX, ACenterY, ARadius, -90, Sweep, Color, 1, Thickness);
  { a light that runs along the done part: the build goes on though the number stands }
  if Turn < Sweep then
    ACanvas.DrawArc(ACenterX, ACenterY, ARadius, Turn - 90, System.Math.Min(24, Sweep - Turn), clWhite, 0.45, Thickness);
  ACanvas.SetFont(Font.Name, Font.Size + 7, True);
  ACanvas.DrawTextRect(Rect(ACenterX - ARadius, ACenterY - ARadius, ACenterX + ARadius, ACenterY + ARadius),
    IntToStr(Round(FShown)) + '%', taCenter, Theme('text'), 1, 0);
end;

procedure TBuildView.DrawSteps(ACanvas: TD2DCanvas; const ARect: TRect);
begin
  var Names := if Links then [SRes(@SBuildStepCompile), SRes(@SBuildStepLink), SRes(@SBuildDone)] else
    [SRes(@SBuildStepCompile), SRes(@SBuildDone)];
  { the step under way; past the last one when all is done }
  var Current := FFailedStep;
  case FPhase of
    bpWaiting, bpCompile: Current := 0;
    bpLink: Current := 1;
    bpDone: Current := Length(Names);
  end;
  var Stopped := FPhase in [bpFailed, bpCancelled];
  var Radius := Scaled(8);
  var CenterY := (ARect.Top + ARect.Bottom) div 2;
  ACanvas.SetFont(Font.Name, Font.Size);

  { the dots and names take their width, the lines between them the rest }
  var Taken := 0;
  for var Name in Names do
    Taken := Taken + Radius * 2 + Scaled(6) + ACanvas.TextWidth(Name);
  var Gap := (ARect.Width - Taken) div High(Names);
  var Left := ARect.Left;
  for var I := 0 to High(Names) do
  begin
    var CenterX := Left + Radius;
    var Reached := I <= Current;
    var Color := if I < Current then (if Stopped then Theme('accent') else PhaseColor) else
      if I = Current then PhaseColor else Theme('border');
    if (I = Current) and not Stopped then
    begin
      var Pulse := (Sin((GetTickCount64 - FStarted) / 260) + 1) / 2;
      ACanvas.FillCircle(CenterX, CenterY, Radius + Scaled(3), Color, 0.12 + 0.2 * Pulse);
    end;
    if Reached then
      ACanvas.FillCircle(CenterX, CenterY, Radius, Color)
    else
      ACanvas.DrawArc(CenterX, CenterY, Radius - 1, 0, 360, Color, 1, Scaled(2));
    if I < Current then
      ACanvas.DrawCheckmark(CenterX, CenterY, Scaled(8), clWhite, 1, Scaled(2))
    else if (I = Current) and Stopped then
      ACanvas.DrawClose(CenterX, CenterY, Scaled(6), clWhite, 1, Scaled(2))
    else if I = Current then
      ACanvas.FillCircle(CenterX, CenterY, Scaled(3), clWhite);

    var NameLeft := CenterX + Radius + Scaled(6);
    var NameWidth := ACanvas.TextWidth(Names[I]);
    ACanvas.DrawTextRect(Rect(NameLeft, ARect.Top, NameLeft + NameWidth + 2, ARect.Bottom), Names[I], taLeftJustify,
      if Reached then Theme('text') else Theme('text.secondary'), 1, 0, False);
    Left := NameLeft + NameWidth + Gap;
    if I < High(Names) then
      ACanvas.DrawHLine(NameLeft + NameWidth + Scaled(8), Left - Scaled(8), CenterY,
        if I < Current then Color else Theme('border'), 1, Scaled(2));
  end;
end;

procedure TBuildView.DrawCount(ACanvas: TD2DCanvas; const ARect: TRect; const AName: string; ACount: Integer;
  AColor: TColor);
begin
  var Radius := Scaled(6);
  ACanvas.FillRoundRect(ARect, Radius, Theme('bg.card'));
  { coloured once there is something to see }
  if ACount > 0 then
    ACanvas.FillRoundRect(ARect, Radius, AColor, 0.10);
  ACanvas.DrawRoundRectOutline(ARect, Radius, if ACount > 0 then AColor else Theme('border'),
    if ACount > 0 then 0.6 else 1);
  var Pad := Scaled(12);
  ACanvas.FillCircle(ARect.Left + Pad + Scaled(4), (ARect.Top + ARect.Bottom) div 2, Scaled(4), AColor,
    if ACount > 0 then 1 else 0.35);
  ACanvas.SetFont(Font.Name, Font.Size);
  ACanvas.DrawTextRect(Rect(ARect.Left + Pad + Scaled(14), ARect.Top, ARect.Right - Pad, ARect.Bottom), AName,
    taLeftJustify, Theme('text.secondary'), 1, 0);
  { a long number smaller: it stays clear of the name }
  ACanvas.SetFont(Font.Name, if ACount > 9999 then Font.Size + 1 else Font.Size + 5, True);
  ACanvas.DrawTextRect(Rect(ARect.Left + Pad, ARect.Top, ARect.Right - Pad, ARect.Bottom), FormatFloat('#,##0', ACount),
    taRightJustify, if ACount > 0 then AColor else Theme('text.secondary'), 1, 0);
end;

procedure TBuildView.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var Back := Theme('bg');
  ACanvas.FillRect(ClientRect, Back);
  { the head, tinted with the state's colour }
  var HeadHeight := Scaled(136);
  ACanvas.FillGradientRect(Rect(0, 0, ClientWidth, HeadHeight), SCBlendColor(Back, PhaseColor, 0.14), Back);

  var Pad := Scaled(24);
  var Radius := Scaled(42);
  DrawRing(ACanvas, Pad + Radius + Scaled(4), HeadHeight div 2 + Scaled(2), Radius);

  var Left := Pad + Radius * 2 + Scaled(32);
  var Right := ClientWidth - Pad;
  ACanvas.SetFont(Font.Name, Font.Size + 7, True);
  ACanvas.DrawTextRect(Rect(Left, Scaled(24), Right, Scaled(56)), ProjectName, taLeftJustify, Theme('text'), 1, 0);
  ACanvas.SetFont(Font.Name, Font.Size);
  ACanvas.DrawTextRect(Rect(Left, Scaled(60), Right, Scaled(82)), StateText, taLeftJustify,
    if FPhase >= bpDone then PhaseColor else Theme('text'), 1, 0);
  var Facts := SRes(@SBuildUnits) + ' ' + FormatFloat('#,##0', Units);
  if TotalLines <> '' then
    Facts := Facts + '  ·  ' + SRes(@SBuildLines) + ' ' + TotalLines;
  ACanvas.DrawTextRect(Rect(Left, Scaled(88), Right - Scaled(56), Scaled(110)), Facts, taLeftJustify,
    Theme('text.secondary'), 1, 0);
  ACanvas.DrawTextRect(Rect(Right - Scaled(56), Scaled(88), Right, Scaled(110)), Elapsed, taRightJustify,
    Theme('text.secondary'), 1, 0);

  DrawSteps(ACanvas, Rect(Pad, HeadHeight + Scaled(8), Right, HeadHeight + Scaled(36)));

  var Gap := Scaled(12);
  var CardWidth := (Right - Pad - Gap * 2) div 3;
  var CardTop := HeadHeight + Scaled(60);
  var Card := Rect(Pad, CardTop, Pad + CardWidth, CardTop + Scaled(52));
  DrawCount(ACanvas, Card, SRes(@SBuildErrors), Errors, Theme('status.danger'));
  Card.Offset(CardWidth + Gap, 0);
  DrawCount(ACanvas, Card, SRes(@SBuildWarnings), Warnings, Theme('status.warning'));
  Card.Offset(CardWidth + Gap, 0);
  DrawCount(ACanvas, Card, SRes(@SBuildHints), Hints, Theme('accent'));
end;

end.
