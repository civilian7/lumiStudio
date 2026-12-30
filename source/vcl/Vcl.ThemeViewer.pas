/// <summary>
///   Theme color management control. Shows the color tokens of the current theme as a list with swatches, and on
///   click offers color selection → immediate application (live preview) + JSON saving.
///   Color selection uses TDialogService.SelectColor (own implementation — it matches the theme).
/// </summary>
unit Vcl.ThemeViewer;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.ScrollControl,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   D2D theme color management control. Based on TScrollControl.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TThemeViewer = class(TScrollControl, IAccessibleControl)
  private
    const ROW_H = 30;
    const PAD = 8;
    const SWATCH_W = 120;
  private
    FKeys: TArray<string>;
    FFontName: string;
    FFontSize: Integer;
    FHotRow: Integer;

    function RowAt(AY: Integer): Integer;
  protected
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DoAfterCreateWnd; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure ThemeChanged; override;

    // IAccessibleControl — exposes the theme editing panel (color token list) as a UIA Group (container).
    // UIA exposure of the inner color row items is in the backlog — only the container role is provided.
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>
    ///   Reads the token list again and refreshes.
    /// </summary>
    procedure Reload;
    /// <summary>
    ///   Saves the current theme colors to a JSON file. Uses SaveToStream internally.
    /// </summary>
    procedure SaveToFile(const AFileName: string);
    /// <summary>
    ///   Writes the current theme colors to a stream as JSON.
    /// </summary>
    procedure SaveToStream(AStream: TStream);
  published
    property Align;
    property Anchors;
    property Visible;
    property TabStop default True;
    property TabOrder;
    property PopupMenu;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Dialogs,
  Vcl.DialogService,
  Vcl.Style;
{$ENDREGION}

{$REGION 'TThemeViewer'}
constructor TThemeViewer.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle + [csOpaque];
  TabStop := True;
  ScrollBarVisible := sbvVertical;
  FFontName := '맑은 고딕';
  FFontSize := 10;
  FHotRow := -1;
  Reload;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 400;
  Height := 300;
end;

procedure TThemeViewer.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  // 행 높이·여백은 96DPI 논리값이라 콘텐츠 높이를 새 배율로 다시 잰다 — 안 그러면 스크롤 범위가 옛 배율에 남는다.
  Reload;
end;

procedure TThemeViewer.DoAfterCreateWnd;
begin
  inherited;

  { 생성자에서 미뤄 둔 콘텐츠 크기를 여기서 잡는다 — 이 시점에는 핸들이 있다. }
  Reload;
end;

procedure TThemeViewer.Reload;
begin
  FKeys := ThemeColorKeys;

  { 주의: ClientWidth 는 <b>핸들을 만든다</b>(TWinControl.GetClientRect → Handle). Parent 가
    아직 없으면 그 자리에서 'has no parent window' 다 — 생성자가 이것을 부르므로 코드로
    짓는 길(AddControl<T>)에서 곧바로 죽었다. .dfm 에서 드러나지 않았던 까닭은, 스트리밍
    중에는 소유 폼이 csReading 이라 VCL 이 폼 핸들을 부모로 대신 붙여 주기 때문이다
    (Vcl.WinControls.TWinControl.CreateWnd). 콘텐츠 크기는 DoAfterCreateWnd 에서 다시 잡는다. }
  if HandleAllocated then
  begin
    SetContentSize(ClientWidth, Length(FKeys) * Sc(ROW_H) + Sc(PAD) * 2);
  end;

  Invalidate;
end;

procedure TThemeViewer.SaveToFile(const AFileName: string);
begin
  var LStream := TFileStream.Create(AFileName, fmCreate);
  try
    SaveToStream(LStream);
  finally
    LStream.Free;
  end;
end;

procedure TThemeViewer.SaveToStream(AStream: TStream);
begin
  SaveThemeToStream(AStream);
end;

function TThemeViewer.RowAt(AY: Integer): Integer;
begin
  Result := (AY + ScrollTop - Sc(PAD)) div Sc(ROW_H);
  if (Result < 0) or (Result >= Length(FKeys)) then
    Result := -1;
end;

procedure TThemeViewer.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited;
  if AButton <> mbLeft then
  begin
    Exit;
  end;

  var LRow := RowAt(AY);
  if LRow < 0 then
  begin
    Exit;
  end;

  var LKey := FKeys[LRow];
  var LColor := Theme(LKey);
  if TDialogService.SelectColor(LColor) then
  begin
    SetThemeColor(LKey, LColor);   { 즉시 반영 — 모든 컨트롤 라이브 갱신 }
    Invalidate;
  end;
end;

procedure TThemeViewer.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  var LRow := RowAt(AY);
  if LRow <> FHotRow then
  begin
    FHotRow := LRow;
    ChangeHotPart(LRow);   { 행 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TThemeViewer.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LBg, LText, LSecondary, LBorder, LHotBg: TColor;
  LFirst, LLast, I: Integer;
begin
  { 둥근 모서리 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 네 귀퉁이에 직전 내용이 남는다
    (스타일이 Radius 를 주지 않으면 각진 사각이라 아무 일도 없다). }
  D2D.Clear(ParentBgColor);

  LBg        := Theme('bg');
  LText      := Theme('text');
  LSecondary := Theme('text.secondary');
  LBorder    := Theme('border');
  LHotBg     := Theme('selection');

  { 콘텐츠 배경 box — 미지정 시 기존 LBg(Theme('bg')) = 회귀 0. ResolvedStyle 은 행
    루프 밖에서 1회만 호출(핫패스). 토큰/스와치 렌더는 무변경. }
  var LStyle := ResolvedStyle(ssNormal);
  StyleFillBox(ClientRect, LStyle, LBg);

  D2D.SetFont(FFontName, FFontSize);

  if Length(FKeys) = 0 then
  begin
    D2D.DrawText('(테마 색 없음)', Sc(PAD), Sc(PAD), LSecondary, 0.6);

    Exit;
  end;

  var LCR := ContentRect;
  LFirst := (ScrollTop - Sc(PAD)) div Sc(ROW_H);
  if LFirst < 0 then
  begin
    LFirst := 0;
  end;

  LLast := (ScrollTop + LCR.Height - Sc(PAD)) div Sc(ROW_H) + 1;
  if LLast >= Length(FKeys) then
  begin
    LLast := Length(FKeys) - 1;
  end;

  for I := LFirst to LLast do
  begin
    var LY := Sc(PAD) + I * Sc(ROW_H) - ScrollTop;
    var LKey := FKeys[I];
    var LColor := Theme(LKey);

    { hover 배경은 진행률만큼 차오르고 빠진다. }
    var LHoverT := PartHoverAlpha(I);
    if LHoverT > 0.001 then
    begin
      D2D.FillRect(Rect(0, LY, LCR.Width, LY + Sc(ROW_H)), LHotBg, 0.25 * LHoverT);
    end;

    { 토큰 이름 }
    D2D.DrawText(LKey, Sc(PAD), LY + (Sc(ROW_H) - D2D.TextHeight('Ag')) div 2, LText);

    { 색 스와치 + hex }
    var LSwX := LCR.Width - Sc(SWATCH_W) - Sc(PAD);
    var LSwRect := Rect(LSwX, LY + Sc(5), LSwX + Sc(40), LY + Sc(ROW_H) - Sc(5));
    D2D.FillRect(LSwRect, LColor);
    D2D.DrawRect(LSwRect, LBorder, 0.6);
    D2D.DrawText(TColorToWebHex(LColor), LSwX + Sc(50),
      LY + (Sc(ROW_H) - D2D.TextHeight('Ag')) div 2, LSecondary, 0.85);

    D2D.DrawLine(0, LY + Sc(ROW_H), LCR.Width, LY + Sc(ROW_H), LBorder, 0.2);
  end;

  PaintScrollBars(D2D);

  { 포커스 링 — 탭이 이 컨트롤에 서 있음을 알린다. }
  if Focused and Enabled then
  begin
    D2D.DrawRect(ClientRect, Theme('border.focus'), 1.0, Sc(1.5));
  end;
end;

procedure TThemeViewer.ThemeChanged;
begin
  inherited;
  Reload;   { 외부 테마 전환 시 키/색 재반영 }
end;

function TThemeViewer.UIARole: TUIARole;
begin
  // 색 토큰 목록을 담는 편집 패널 → Group(컨테이너).
  Result := urGroup;
end;

function TThemeViewer.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TThemeViewer.UIAValue: string;
begin
  Result := '';
end;

function TThemeViewer.UIAPatterns: TUIAPatterns;
begin
  Result := [upScroll];
end;

function TThemeViewer.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TThemeViewer.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TThemeViewer.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TThemeViewer.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TThemeViewer.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TThemeViewer.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — 무동작.
end;

function TThemeViewer.UIAElements: TUIAElements;
begin
  // 색 행 항목의 UIA 노출은 백로그(컨테이너 역할만 제공).
  Result := nil;
end;

procedure TThemeViewer.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 미노출(no-op).
end;

procedure TThemeViewer.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 미노출(no-op).
end;

procedure TThemeViewer.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TThemeViewer.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TThemeViewer.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TThemeViewer.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TThemeViewer.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TThemeViewer.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TThemeViewer.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TThemeViewer.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;
{$ENDREGION}

end.
