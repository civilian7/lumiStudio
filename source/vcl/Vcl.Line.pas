/// <summary>
///   A decorative control drawing one line: solid, dotted, dashed, wavy and so on.
/// </summary>
/// <remarks>
///   Warning: purely decorative. It cannot be pressed, focused or hold a value. So it derives from
///   <c>TGraphicControl</c> and has no window handle — spending a window handle to draw one line is wasteful
///   (several dividers sit in one window).
///
///   Warning: it is <u>not put</u> in the UI Automation tree. A screen reader reading "divider, divider,
///   divider" pushes back what actually needs reading. A graphic control cannot receive <c>WM_GETOBJECT</c>, so
///   this is a property gained for free — chosen on purpose.
///   <para>Warning: for a meaningful division (paragraph break, group boundary), a group box or title is right,
///   not this control. A line exists to the eyes only, not to the ears.</para>
///
///   Warning: horizontal or vertical is not set separately — the control draws along its flat side.
///   Horizontal if width exceeds height, otherwise vertical. Keeping two values would create states where
///   <c>Orientation</c> disagrees with the actual shape (a 200-high "horizontal line").
/// </remarks>
unit Vcl.Line;

{$REGION 'uses'}
interface

uses
  System.UITypes,
  System.Classes,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Line style.</summary>
  TLineStyle = (
    /// <summary>Solid line.</summary>
    lsSolid,
    /// <summary>Dotted line: short dots closely spaced.</summary>
    lsDot,
    /// <summary>Dashed line: long segments sparsely.</summary>
    lsDash,
    /// <summary>Dash-dot line: dashes and dots alternating.</summary>
    lsDashDot,
    /// <summary>Wavy line.</summary>
    lsWave,
    /// <summary>Double line.</summary>
    lsDouble,
    /// <summary>Solid line fading toward both ends.</summary>
    lsFade
  );

  /// <summary>Decorative control drawing one line.</summary>
  [ComponentPlatforms(pfidWindows)]
  TLine = class(TGraphicControl)
  private
    FColor: TColor;
    FColorToken: string;
    FLineStyle: TLineStyle;
    FLineWidth: Integer;
    FDashLength: Integer;
    FGapLength: Integer;
    FWaveAmplitude: Integer;
    FWaveLength: Integer;
    FAlpha: Single;

    function  IsHorizontal: Boolean;
    function  ResolvedColor: TColor;
    procedure SetAlpha(const AValue: Single);
    procedure SetColor(const AValue: TColor);
    procedure SetColorToken(const AValue: string);
    procedure SetDashLength(const AValue: Integer);
    procedure SetGapLength(const AValue: Integer);
    { Widens the band (the height, if horizontal) enough for double lines and waves to show. }
    procedure EnsureCrossSize;
    procedure SetLineStyle(const AValue: TLineStyle);
    procedure SetLineWidth(const AValue: Integer);
    procedure SetWaveAmplitude(const AValue: Integer);
    procedure SetWaveLength(const AValue: Integer);
    function  IsColorTokenStored: Boolean;
    function  IsAlphaStored: Boolean;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>Line color. With <c>clNone</c> (default), the theme's <c>border</c> is used.</summary>
    /// <remarks>
    ///   Warning: the default is left <c>clNone</c> — with a fixed color, only this line stays as is when the
    ///   theme changes, becoming a lone bright line in a dark theme.
    /// </remarks>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>
    ///   Theme token to use when <see cref="Color"/> is <c>clNone</c> (default <c>'border'</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: strength is chosen here — light is <c>'border'</c>, dark is <c>'text.secondary'</c>. Fixing a
    ///   color directly leaves only that line unchanged when the theme changes.
    ///   Warning: a nonexistent token gets the theme's fallback — it does not silently disappear.
    /// </remarks>
    property ColorToken: string read FColorToken write SetColorToken stored IsColorTokenStored;
    /// <summary>Line style (default <see cref="lsSolid"/>).</summary>
    property LineStyle: TLineStyle read FLineStyle write SetLineStyle default lsSolid;
    /// <summary>Line thickness (96 DPI logical, default 1).</summary>
    property LineWidth: Integer read FLineWidth write SetLineWidth default 1;
    /// <summary>Drawn length of dots and dashes (96 DPI logical, default 4).</summary>
    /// <remarks>Warning: <see cref="lsDot"/> uses the thickness as diameter instead of this value — a dot must be round to be a dot.</remarks>
    property DashLength: Integer read FDashLength write SetDashLength default 4;
    /// <summary>Gap length of dots and dashes (96 DPI logical, default 3).</summary>
    property GapLength: Integer read FGapLength write SetGapLength default 3;
    /// <summary>Wave height (96 DPI logical, default 2).</summary>
    property WaveAmplitude: Integer read FWaveAmplitude write SetWaveAmplitude default 2;
    /// <summary>Length of one wave period (96 DPI logical, default 8).</summary>
    property WaveLength: Integer read FWaveLength write SetWaveLength default 8;
    /// <summary>Opacity (0.0-1.0, default 1.0).</summary>
    /// <remarks>
    ///   Warning: a divider looks good around 0.5 — a crisp line catches the eye before the content and pushes
    ///   back the very things it was meant to separate.
    /// </remarks>
    property Alpha: Single read FAlpha write SetAlpha stored IsAlphaStored;

    property Align;
    property Anchors;
    property Height;
    property Left;
    property Top;
    property Visible;
    property Width;
    /// <summary>By default a line control does not paint a background.</summary>
    property Transparent default True;

  public
    function AutomationKind: TAutomationKind; override;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  Winapi.Windows;

{$ENDREGION}

function TLine.IsAlphaStored: Boolean;
begin
  Result := Abs(FAlpha - 1) > 1E-6;
end;

function TLine.IsColorTokenStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FColorToken = 'border');
end;

constructor TLine.Create(AOwner: TComponent);
begin
  inherited;

  FColor := clNone;
  FColorToken := 'border';
  FLineStyle := lsSolid;
  FLineWidth := 1;
  FDashLength := 4;
  FGapLength := 3;
  FWaveAmplitude := 2;
  FWaveLength := 8;
  FAlpha := 1.0;

  { 주의: 가로 구분선이 압도적으로 흔하다 — 그 모양으로 태어난다. }
  Width := 200;
  Height := 2;

  { 주의: 선만 긋고 띠의 배경은 칠하지 않는다 — 조상이 붙인 csOpaque 가 남으면 부모가 그 자리를
    칠하지 않아 띠가 빈 회색 네모로 남는다(여백을 준 높은 띠에서 드러난다). 부모가 비치게 한다. }
  Transparent := True;
end;

function TLine.IsHorizontal: Boolean;
begin
  Result := Width >= Height;
end;

function TLine.ResolvedColor: TColor;
begin
  Result := FColor;
  if Result <> clNone then
  begin
    Exit;
  end;

  { 주의: <b>색이 아니라 <u>토큰</u>으로 고른다.</b> 「조금 진하게」를 색으로 박으면 어두운
    테마에서 <b>그 선만 제자리에 남는다</b> — 밝은 테마에서 고른 회색이 어두운 배경에서는
    거의 안 보인다. 토큰은 <b>그릴 때마다</b> 풀리므로 테마를 따라간다. }
  Result := Theme(FColorToken);
end;

procedure TLine.SetAlpha(const AValue: Single);
begin
  var LValue := Min(Max(AValue, 0.0), 1.0);
  if not SameValue(FAlpha, LValue) then
  begin
    FAlpha := LValue;
    Invalidate;
  end;
end;

procedure TLine.SetColor(const AValue: TColor);
begin
  if FColor <> AValue then
  begin
    FColor := AValue;
    Invalidate;
  end;
end;

procedure TLine.SetColorToken(const AValue: string);
begin
  var LValue := AValue;
  if LValue = '' then
  begin
    LValue := 'border';
  end;

  if FColorToken <> LValue then
  begin
    FColorToken := LValue;
    Invalidate;
  end;
end;

procedure TLine.SetDashLength(const AValue: Integer);
begin
  var LValue := Max(AValue, 1);
  if FDashLength <> LValue then
  begin
    FDashLength := LValue;
    Invalidate;
  end;
end;

procedure TLine.SetGapLength(const AValue: Integer);
begin
  var LValue := Max(AValue, 1);
  if FGapLength <> LValue then
  begin
    FGapLength := LValue;
    Invalidate;
  end;
end;

procedure TLine.SetLineStyle(const AValue: TLineStyle);
begin
  if FLineStyle <> AValue then
  begin
    FLineStyle := AValue;
    EnsureCrossSize;
    Invalidate;
  end;
end;

procedure TLine.SetLineWidth(const AValue: Integer);
begin
  var LValue := Max(AValue, 1);
  if FLineWidth <> LValue then
  begin
    FLineWidth := LValue;
    EnsureCrossSize;
    Invalidate;
  end;
end;

procedure TLine.SetWaveAmplitude(const AValue: Integer);
begin
  var LValue := Max(AValue, 1);
  if FWaveAmplitude <> LValue then
  begin
    FWaveAmplitude := LValue;
    EnsureCrossSize;
    Invalidate;
  end;
end;

procedure TLine.SetWaveLength(const AValue: Integer);
begin
  var LValue := Max(AValue, 2);
  if FWaveLength <> LValue then
  begin
    FWaveLength := LValue;
    Invalidate;
  end;
end;

procedure TLine.EnsureCrossSize;
begin
  { 주의: 두 줄·물결은 띠가 그만큼 두꺼워야 보인다 — 기본 높이(2)에서는 두 줄이 둘 다 띠 밖(-1·3)에 그어져 선이 통째로
    사라졌다. 고를 때 띠가 모자라면 넓힌다(읽는 중에는 저장된 크기를 따른다). }
  if csLoading in ComponentState then
  begin
    Exit;
  end;

  var LW := MulDiv(FLineWidth, CurrentPPI, 96);
  var LNeed := 0;
  case FLineStyle of
    lsDouble:
      LNeed := LW * 3 + 3;
    lsWave:
      LNeed := MulDiv(FWaveAmplitude, CurrentPPI, 96) * 2 + LW + 1;
  end;

  if IsHorizontal then
  begin
    if Height < LNeed then
    begin
      Height := LNeed;
    end;
  end
  else
  if Width < LNeed then
  begin
    Width := LNeed;
  end;
end;

procedure TLine.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LCol := ResolvedColor;
  var LW := MulDiv(FLineWidth, CurrentPPI, 96);
  var LDash := MulDiv(FDashLength, CurrentPPI, 96);
  var LGap := MulDiv(FGapLength, CurrentPPI, 96);

  { 주의: <b>가운데에 긋는다</b> — 컨트롤의 높이(세로면 폭)는 <b>여백을 포함한 띠</b>다.
    위 끝에 그으면 <c>Align := alTop</c> 으로 놓을 때 위 요소에 붙어 버린다. }
  var LMid := IfThen(IsHorizontal, ClientHeight, ClientWidth) div 2;
  var LFrom := 0;
  var LTo := IfThen(IsHorizontal, ClientWidth, ClientHeight);

  case FLineStyle of
    lsSolid:
      begin
        if IsHorizontal then
        begin
          D2D.DrawHLine(LFrom, LTo, LMid, LCol, FAlpha, LW);
        end
        else
        begin
          D2D.DrawVLine(LMid, LFrom, LTo, LCol, FAlpha, LW);
        end;
      end;

    lsDot, lsDash, lsDashDot:
      begin
        { 주의: <b>점은 굵기만큼만 그린다</b> — 파선과 같은 길이로 그리면 점이 아니라
          짧은 선이 된다. 눈은 그 둘을 다르게 읽는다. }
        var LOn := LDash;
        if FLineStyle = lsDot then
        begin
          LOn := LW;
        end;

        var LPos := LFrom;
        var LLong := True;
        while LPos < LTo do
        begin
          var LSeg := Min(LOn, LTo - LPos);

          { 일점쇄선 — 긴 선분과 점을 번갈아. }
          if (FLineStyle = lsDashDot) and (not LLong) then
          begin
            LSeg := Min(LW, LTo - LPos);
          end;

          if IsHorizontal then
          begin
            D2D.DrawHLine(LPos, LPos + LSeg, LMid, LCol, FAlpha, LW);
          end
          else
          begin
            D2D.DrawVLine(LMid, LPos, LPos + LSeg, LCol, FAlpha, LW);
          end;

          Inc(LPos, LSeg + LGap);
          LLong := not LLong;
        end;
      end;

    lsWave:
      begin
        { 주의: <b>선분을 이어 그린다</b> — 베지어로도 되지만 주기마다 제어점을 잡아야 하고,
          구분선 굵기에서는 <b>눈으로 구별되지 않는다</b>. 한 주기를 여덟 조각으로
          나누면 충분히 매끄럽다. }
        var LAmp := MulDiv(FWaveAmplitude, CurrentPPI, 96);
        var LLen := Max(MulDiv(FWaveLength, CurrentPPI, 96), 4);
        var LStep := Max(LLen div 8, 1);

        var LPrev := LFrom;
        var LPrevOff := 0;
        var LPos := LFrom + LStep;
        while LPos <= LTo do
        begin
          var LOff := Round(LAmp * Sin(2 * Pi * LPos / LLen));

          if IsHorizontal then
          begin
            D2D.DrawLine(LPrev, LMid + LPrevOff, LPos, LMid + LOff, LCol, FAlpha, LW);
          end
          else
          begin
            D2D.DrawLine(LMid + LPrevOff, LPrev, LMid + LOff, LPos, LCol, FAlpha, LW);
          end;

          LPrev := LPos;
          LPrevOff := LOff;
          Inc(LPos, LStep);
        end;
      end;

    lsDouble:
      begin
        // 띠가 모자라도 두 줄이 띠 안에 들게 간격을 줄인다(겹치면 한 줄로라도 보인다).
        var LOff := Min(Max(LW, 1) + 1, Max(0, LMid - (LW + 1) div 2));
        if IsHorizontal then
        begin
          D2D.DrawHLine(LFrom, LTo, LMid - LOff, LCol, FAlpha, LW);
          D2D.DrawHLine(LFrom, LTo, LMid + LOff, LCol, FAlpha, LW);
        end
        else
        begin
          D2D.DrawVLine(LMid - LOff, LFrom, LTo, LCol, FAlpha, LW);
          D2D.DrawVLine(LMid + LOff, LFrom, LTo, LCol, FAlpha, LW);
        end;
      end;

    lsFade:
      begin
        { 주의: <b>양 끝을 흐린다</b> — 벽에 닿지 않는 구분선은 「여기서 갈린다」를
          말하면서도 상자를 그리지 않는다. 조각마다 알파를 달리해 낸다. }
        var LSpan := LTo - LFrom;
        if LSpan <= 0 then
        begin
          Exit;
        end;

        var LSteps := Min(Max(LSpan div 4, 8), 64);
        for var I := 0 to LSteps - 1 do
        begin
          var LA := LFrom + MulDiv(I, LSpan, LSteps);
          var LB := LFrom + MulDiv(I + 1, LSpan, LSteps);

          { 가운데 1.0, 양 끝 0 — 사인 한 봉우리. }
          var LFade := FAlpha * Sin(Pi * (I + 0.5) / LSteps);

          if IsHorizontal then
          begin
            D2D.DrawHLine(LA, LB, LMid, LCol, LFade, LW);
          end
          else
          begin
            D2D.DrawVLine(LMid, LA, LB, LCol, LFade, LW);
          end;
        end;
      end;
  end;
end;

function TLine.AutomationKind: TAutomationKind;
begin
  Result := akDecoration;
end;

end.
