/// <summary>
///   Combined theme + language selector popup. Shows a borderless popup at screen coordinates listing the available
///   themes (static color chip previews) and languages together, and applies the selection immediately (live).
///   Called from the '언어'/'테마' buttons of the caption bar.
/// </summary>
unit Vcl.ThemeSelector;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.PopupControl;
{$ENDREGION}

type
  /// <summary>
  ///   Selector row kind. Theme/language/separator.
  /// </summary>
  TSelectorRowKind = (
    srkTheme,
    srkLanguage,
    srkDivider,
    srkAction      // Bottom action item (for example "설정...") — host callback on click
  );

  /// <summary>
  ///   Model of one row of the selector. Theme/language rows have an identifying value (Id) and a display name
  ///   (Caption).
  /// </summary>
  TSelectorRow = record
    Kind: TSelectorRowKind;
    Id: string;       // Theme name or language code
    Caption: string;  // display text
  end;

  /// <summary>
  ///   Windowed child control that does the actual D2D rendering and mouse handling inside the popup.
  ///   When a row is selected it notifies the owning popup with the OnPick callback.
  /// </summary>
  TSelectorContent = class(TCustomControl, IAccessibleControl)
  strict private
    const
      { Warning: logical values at 96 DPI — scale them up with Sc when used (the _96 in the name is that promise). }
      ROW_HEIGHT_96 = 28;
      DIVIDER_HEIGHT_96 = 9;
      PADDING_96 = 10;
      MINIWIN_W_96 = 42;        { Width of the mini window in the theme preview }
      MINIWIN_H_96 = 22;        { Height of the mini window }
      MINIWIN_TITLE_H_96 = 7;   { Title bar height of the mini window }
      WIDTH_96 = 240;           { List width }
  var
    FActionCaption: string;
    FCurrentLanguage: string;
    FHoverIndex: Integer;
    FRows: TList<TSelectorRow>;
    FShowLanguages: Boolean;
    FShowThemes: Boolean;
    FThemeNames: TArray<string>;

    FOnPick: TProc<Integer>;

    function  RowTop(AIndex: Integer): Integer;
    function  RowHeightOf(AIndex: Integer): Integer;
    function  IndexAtY(AY: Integer): Integer;
    /// <summary>Measures the list width and height again at the current scale and fits the containing popup
/// window.</summary>
    procedure FitToCurrentDpi;
  protected
    /// <summary>Measures the size again with the actual DPI as soon as the handle exists
/// (<see cref="FitToCurrentDpi"/>).</summary>
    procedure CreateWnd; override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>Picks the row at the release point.</summary>
    /// <remarks>
    ///   Warning: it picks here, not in <c>Click</c>. <c>TControl.Click</c> receives no coordinates, so it would
    ///   have to read <c>Mouse.CursorPos</c> (the process-wide real cursor). When a person clicks by hand that
    ///   happens to be the clicked spot, but on paths that send coordinates (automation, remote control, synthetic
    ///   input) the real cursor is elsewhere and it always misses.
    ///   Warning: like a menu, it picks on release — pressing, dragging and releasing works as is.
    /// </remarks>
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>Moves between rows with the arrows and picks with Enter.</summary>
    /// <remarks>
    ///   <c>TPopupControl.ShowAt</c> gives this control the focus when the popup opens, so keyboard selection is
    ///   received here.
    ///   Warning: separator rows are skipped — if the cursor stops there, Enter does nothing and the list looks
    ///   broken.
    /// </remarks>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    function  WantKeyDlgCode: Word; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Builds the row list and computes the control size.</summary>
    procedure BuildRows;

    /// <summary>Language code to check — the currently applied language if <see cref="CurrentLanguage"/> is
/// empty.</summary>
    function  EffectiveLanguage: string;

    /// <summary>Theme names actually to show — <see cref="ThemeNames"/> matched against the registered ones.</summary>
    function  ResolveThemeNames: TArray<string>;

    /// <summary>Returns the row model at the given index.</summary>
    function  RowAt(AIndex: Integer): TSelectorRow;

    // IAccessibleControl — UIA selector list (urList + theme/language/action items as urListItem). Invoke/Select of an
// item = apply.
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

    /// <summary>Callback called when a row is clicked (passes the row index).</summary>
    property OnPick: TProc<Integer> read FOnPick write FOnPick;

    /// <summary>If not empty, adds a separator + an action item (srkAction) with this caption at the bottom.
    ///   Must be set before calling BuildRows.</summary>
    property ActionCaption: string read FActionCaption write FActionCaption;
    /// <summary>Whether to show the language section (separator + language rows). Default True. Must be set before
/// calling <c>BuildRows</c>.</summary>
    /// <remarks>
    ///   The language rows of this list change the language on the spot. Turn it off in apps where the language
    ///   takes effect after a restart or is saved to a settings file, since these rows do not fit that flow.
    ///   Even when on, the section does not appear if there are fewer than two languages.
    /// </remarks>
    property ShowLanguages: Boolean read FShowLanguages write FShowLanguages;
    /// <summary>If False, the theme section is not shown. Default True.</summary>
    property ShowThemes: Boolean read FShowThemes write FShowThemes;
    /// <summary>Code to check among the language rows. If empty, the currently applied language
/// (<c>CurrentLangCode</c>).</summary>
    /// <remarks>
    ///   Warning: apps that apply after a restart pass here the language that was picked but not yet restarted
    ///   into — otherwise the check stays on the old language rather than the one just picked, and it looks as if
    ///   the choice was ignored.
    /// </remarks>
    property CurrentLanguage: string read FCurrentLanguage write FCurrentLanguage;
    /// <summary>Theme names to show. If empty, all of <see cref="AvailableThemes"/> are shown.
    ///   Must be set before calling <c>BuildRows</c>.</summary>
    /// <remarks>
    ///   Warning: the order given is followed — if the product passes "Light, Dark", they appear in that order.
    ///   There is no guarantee that the registration order is the order the product wants to show.
    ///   Warning: unregistered names are skipped. But if nothing is left after filtering, all are shown — an empty
    ///   list with nothing to pick because of one typo is worse than not filtering (the user could not change the
    ///   theme at all, and the screen would not show why).
    /// </remarks>
    property ThemeNames: TArray<string> read FThemeNames write FThemeNames;
  end;

  /// <summary>
  ///   Combined theme + language selector popup.
  /// </summary>
  TThemeSelector = class(TPopupControl)
  strict private
    FActionClicked: Boolean;
    FChanged: Boolean;
    FContent: TSelectorContent;
    FDeferLanguage: Boolean;
    FPickedLanguage: string;

    procedure HandlePick(AIndex: Integer);
  public
    /// <summary>
    ///   Shows the selector at screen coordinates (AX, AY) (modal loop). Selecting a theme or language applies it
    ///   live immediately and closes the popup.
    /// </summary>
    /// <param name="AX">Screen X of the popup's top left (usually the left of the button).</param>
    /// <param name="AY">Screen Y of the popup's top left (usually the bottom of the button).</param>
    /// <param name="AActionClicked">True if the bottom action item (for example "설정...") was clicked.</param>
    /// <param name="AActionCaption">If not empty, shows an action item with that caption at the bottom.</param>
    /// <param name="AThemeNames">Theme names to show. If empty, all registered themes are shown.
    ///   The order given is followed, and unregistered names are skipped.</param>
    /// <param name="AShowLanguages">If False, the language section is not shown
    ///   (see <see cref="TSelectorContent.ShowLanguages"/>). Default True.</param>
    /// <param name="AOnLanguage">If given, picking a language row does not change it on the spot; after the popup
    ///   closes, the picked code is passed to this callback (where an app that applies after a restart asks about
    ///   saving and restarting). If empty, it is changed right away as before.</param>
    /// <param name="ACurrentLanguage">Code to check among the language rows. If empty, the currently applied
    ///   language (see <see cref="TSelectorContent.CurrentLanguage"/>).</param>
    /// <param name="AShowThemes">If False, the theme section is not shown. Default True.</param>
    /// <returns>True if the theme or language changed.</returns>
    /// <remarks>
    ///   Warning: <c>AOnLanguage</c> is called after the popup's modal loop has been released — even if the
    ///   callback opens a confirmation window, it does not overlap the popup.
    ///   Warning: how many themes to show is for the product to decide. Only Light and Dark are built in, but themes
    ///   registered by the app or extensions appear too — pick just what to show with <c>AThemeNames</c>.
    ///   <para>Warning: if everything is filtered out and nothing is left, all are shown (see
    ///   <see cref="TSelectorContent.ThemeNames"/>).</para>
    /// </remarks>
    class function Execute(const AX, AY: Integer; out AActionClicked: Boolean; const AActionCaption: string = '';
      const AThemeNames: TArray<string> = nil; const AShowLanguages: Boolean = True;
      const AOnLanguage: TProc<string> = nil; const ACurrentLanguage: string = '';
      const AShowThemes: Boolean = True): Boolean;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.WinForms,
  Vcl.Svg,
  Vcl.Style,
  Vcl.Themes,
  System.Lang,
  Vcl.Color;
{$ENDREGION}

{$REGION 'TSelectorContent'}
constructor TSelectorContent.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle + [csOpaque, csClickEvents];
  FRows := TList<TSelectorRow>.Create;
  FHoverIndex := -1;
  FShowLanguages := True;
  FShowThemes := True;
  Width := WIDTH_96;
end;

destructor TSelectorContent.Destroy;
begin
  FRows.Free;

  inherited;
end;

{ 실제로 낼 테마 이름 — ThemeNames 를 등록된 것과 맞춰 걸러 낸다. 규칙은 ThemeNames 주석에 있다. }
function TSelectorContent.ResolveThemeNames: TArray<string>;
begin
  Result := AvailableThemes;

  if Length(FThemeNames) = 0 then
  begin
    Exit;
  end;

  var LAll := Result;
  var LPicked: TArray<string> := nil;

  for var LWanted in FThemeNames do
  begin
    for var LName in LAll do
    begin
      { 테마 이름은 사람이 적는 값이라 대소문자까지 맞추라고 요구하지 않는다. }
      if SameText(LWanted, LName) then
      begin
        LPicked := LPicked + [LName];

        Break;
      end;
    end;
  end;

  { 주의: 하나도 못 찾았으면 거르지 않는다 — 빈 목록은 「고를 것이 없다」라 오타를 낸 쪽이
    아니라 사용자가 벌을 받는다. }
  if Length(LPicked) > 0 then
  begin
    Result := LPicked;
  end;
end;

procedure TSelectorContent.BuildRows;
begin
  FRows.Clear;

  { 테마 섹션 — ThemeNames 가 있으면 그것만, 없으면 등록된 전부(ThemeNames 주석 참조). }
  var LThemes: TArray<string> := nil;
  if FShowThemes then
  begin
    LThemes := ResolveThemeNames;
  end;

  for var LName in LThemes do
  begin
    var LRow: TSelectorRow;
    LRow.Kind := srkTheme;
    LRow.Id := LName;
    LRow.Caption := LName;
    FRows.Add(LRow);
  end;

  { 언어 섹션 — 언어가 2개 이상일 때만(1개뿐이면 선택 의미가 없어 구분선·섹션 생략) }
  var LLangs: TArray<TPair<string, string>> := nil;
  if FShowLanguages then
  begin
    LLangs := AvailableLanguages;
  end;

  if Length(LLangs) > 1 then
  begin
    { 구분선 — 앞에 테마 절이 있을 때만 }
    if FRows.Count > 0 then
    begin
      var LDivider: TSelectorRow;
      LDivider.Kind := srkDivider;
      LDivider.Id := '';
      LDivider.Caption := '';
      FRows.Add(LDivider);
    end;

    for var LPair in LLangs do
    begin
      var LRow: TSelectorRow;
      LRow.Kind := srkLanguage;
      LRow.Id := LPair.Key;
      LRow.Caption := LPair.Value;
      FRows.Add(LRow);
    end;
  end;

  { 하단 액션 항목(예: "설정...") — 캡션이 지정된 경우만 구분선 + 항목 추가 }
  if FActionCaption <> '' then
  begin
    if FRows.Count > 0 then
    begin
      var LDivider: TSelectorRow;
      LDivider.Kind := srkDivider;
      LDivider.Id := '';
      LDivider.Caption := '';
      FRows.Add(LDivider);
    end;

    var LAction: TSelectorRow;
    LAction.Kind := srkAction;
    LAction.Id := '';
    LAction.Caption := FActionCaption;
    FRows.Add(LAction);
  end;

  { 높이 산정 }
  var LTotal := 0;
  for var I := 0 to FRows.Count - 1 do
  begin
    LTotal := LTotal + RowHeightOf(I);
  end;

  Height := LTotal + Sc(PADDING_96) * 2;
end;

function TSelectorContent.EffectiveLanguage: string;
begin
  Result := FCurrentLanguage;

  if Result = '' then
  begin
    Result := CurrentLangCode;
  end;
end;

function TSelectorContent.RowAt(AIndex: Integer): TSelectorRow;
begin
  Result := FRows[AIndex];
end;

function TSelectorContent.RowHeightOf(AIndex: Integer): Integer;
begin
  if FRows[AIndex].Kind = srkDivider then
  begin
    Result := Sc(DIVIDER_HEIGHT_96);
  end
  else
  begin
    Result := Sc(ROW_HEIGHT_96);
  end;
end;

function TSelectorContent.RowTop(AIndex: Integer): Integer;
begin
  Result := Sc(PADDING_96);
  for var I := 0 to AIndex - 1 do
  begin
    Result := Result + RowHeightOf(I);
  end;
end;

function TSelectorContent.IndexAtY(AY: Integer): Integer;
begin
  Result := -1;
  var LY := Sc(PADDING_96);
  for var I := 0 to FRows.Count - 1 do
  begin
    var LH := RowHeightOf(I);
    if (AY >= LY) and (AY < LY + LH) then
    begin
      if FRows[I].Kind <> srkDivider then
      begin
        Result := I;
      end;
      Exit;
    end;

    LY := LY + LH;
  end;
end;

procedure TSelectorContent.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  var LIdx := IndexAtY(AY);
  if LIdx <> FHoverIndex then
  begin
    FHoverIndex := LIdx;
    ChangeHotPart(LIdx);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;
  end;
end;

procedure TSelectorContent.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;
  if FHoverIndex <> -1 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

function TSelectorContent.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TSelectorContent.CreateWnd;
begin
  inherited;

  FitToCurrentDpi;
end;

procedure TSelectorContent.FitToCurrentDpi;
begin
  { 주의: <b>크기를 핸들이 생긴 뒤에 다시 잰다</b>(안 그러면 125% 에서 마지막 줄이 잘린다).
    BuildRows 는 부모도 핸들도 없을 때 불려 96 으로 잰다. 그런데 그리기의 Sc 는 핸들이
    생기면 <b>창의 실제 DPI</b>(CurrentPPI = GetDpiForWindow)로 재므로, 팝업 창의 VCL 배율 맞춤이
    한 번이라도 빗나가면 줄은 크게 그리고 창은 96 크기로 남는다 — 아래가 잘린다.
    주의: 그리는 쪽과 <b>같은 자(Sc)</b>로 다시 재면 VCL 배율 맞춤이 맞든 틀리든 둘이 어긋나지 않는다.
    배율이 제대로 맞은 경우에는 같은 값이 나와 아무것도 바뀌지 않는다. }
  if FRows.Count = 0 then
  begin
    Exit;
  end;

  var LTotal := 0;

  for var I := 0 to FRows.Count - 1 do
  begin
    LTotal := LTotal + RowHeightOf(I);
  end;

  var LWidth := Sc(WIDTH_96);
  var LHeight := LTotal + Sc(PADDING_96) * 2;

  { 컨텐츠는 팝업 창에 alClient 로 담긴다 — 창의 클라이언트 크기를 맞춰야 컨텐츠가 따라 커진다. }
  if Parent is TCustomWinForm then
  begin
    TCustomWinForm(Parent).ClientWidth := LWidth;
    TCustomWinForm(Parent).ClientHeight := LHeight;
  end
  else
  begin
    SetBounds(Left, Top, LWidth, LHeight);
  end;
end;

procedure TSelectorContent.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if FRows.Count = 0 then
  begin
    Exit;
  end;

  if AKey = VK_RETURN then
  begin
    if (FHoverIndex >= 0) and (FHoverIndex < FRows.Count) and
       (FRows[FHoverIndex].Kind <> srkDivider) and Assigned(FOnPick) then
    begin
      FOnPick(FHoverIndex);
    end;

    AKey := 0;

    Exit;
  end;

  var LDelta: Integer;
  case AKey of
    VK_UP:
      begin
        LDelta := -1;
      end;
    VK_DOWN:
      begin
        LDelta := 1;
      end;
  else
    Exit;
  end;

  { 커서는 마우스 호버와 같은 자리를 쓴다 — 그리기가 이미 그것을 강조하므로
    키로 옮긴 자리도 그대로 보인다. }
  var LNext := FHoverIndex;
  if LNext < 0 then
  begin
    LNext := -LDelta;
  end;

  for var I := 1 to FRows.Count do
  begin
    LNext := (LNext + LDelta + FRows.Count) mod FRows.Count;
    if FRows[LNext].Kind <> srkDivider then
    begin
      FHoverIndex := LNext;
      Invalidate;
      AKey := 0;

      Break;
    end;
  end;
end;

procedure TSelectorContent.MouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  //* 온 좌표를 그대로 쓴다 — 전역 커서를 되짚지 않는다(선언부 주석 참조).
  var LIdx := IndexAtY(AY);
  if (LIdx >= 0) and Assigned(FOnPick) then
  begin
    FOnPick(LIdx);
  end;
end;

procedure TSelectorContent.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 시트가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로(무회귀). }
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  var LText: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Fg, Theme('text'), LText);
  var LBorder: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).BorderColor, Theme('border'), LBorder);
  var LAccent := Theme('accent');

  D2D.Clear(LBg);

  { 팝업 외곽선 }
  D2D.DrawRect(Rect(0, 0, Width - 1, Height - 1), LBorder);

  var LCurTheme := ThemeName;
  var LCurLang := EffectiveLanguage;

  for var I := 0 to FRows.Count - 1 do
  begin
    var LRow := FRows[I];
    var LTop := RowTop(I);

    if LRow.Kind = srkDivider then
    begin
      var LDY := LTop + Sc(DIVIDER_HEIGHT_96) div 2;
      D2D.DrawHLine(Sc(PADDING_96), Width - Sc(PADDING_96), LDY, LBorder);
      Continue;
    end;

    var LRowRect := Rect(Sc(PADDING_96) div 2, LTop, Width - Sc(PADDING_96) div 2, LTop + Sc(ROW_HEIGHT_96));

    { 호버 하이라이트 — 진행률만큼 차오르고 빠진다. }
    var LHoverT := PartHoverAlpha(I);
    if LHoverT > 0.001 then
    begin
      D2D.FillRoundRect(LRowRect, Sc(4), LAccent, 0.16 * LHoverT);
    end;

    var LTextX := Sc(PADDING_96);
    var LSelected := SameText(LRow.Id, LCurLang);

    if LRow.Kind = srkTheme then
    begin
      { 미니 창 목업 — 해당 테마(비활성)의 색으로 타이틀바 + 콘텐츠 + 텍스트줄 + accent 버튼 }
      var LWinX := Sc(PADDING_96);
      var LWinY := LTop + (Sc(ROW_HEIGHT_96) - Sc(MINIWIN_H_96)) div 2;
      var LWin := Rect(LWinX, LWinY, LWinX + Sc(MINIWIN_W_96), LWinY + Sc(MINIWIN_H_96));

      var LWinBg := ThemeColorOf(LRow.Id, 'bg', LBg);
      var LWinTitle := ThemeColorOf(LRow.Id, 'caption.bg', ThemeColorOf(LRow.Id, 'bg.secondary', LWinBg));
      var LWinAccent := ThemeColorOf(LRow.Id, 'accent', LAccent);
      var LWinText := ThemeColorOf(LRow.Id, 'text.secondary', ThemeColorOf(LRow.Id, 'text', LText));
      var LWinBorder := ThemeColorOf(LRow.Id, 'border', LBorder);

      { 콘텐츠 배경 }
      D2D.FillRect(LWin, LWinBg);
      { 타이틀바 + accent 점 }
      D2D.FillRect(Rect(LWin.Left, LWin.Top, LWin.Right, LWin.Top + Sc(MINIWIN_TITLE_H_96)), LWinTitle);
      D2D.FillRect(Rect(LWin.Left + Sc(3), LWin.Top + Sc(2), LWin.Left + Sc(6), LWin.Top + Sc(5)), LWinAccent);
      { 콘텐츠 텍스트 2줄 }
      D2D.FillRect(Rect(LWin.Left + Sc(4), LWin.Top + Sc(MINIWIN_TITLE_H_96) + Sc(4), LWin.Right - Sc(5), LWin.Top + Sc(MINIWIN_TITLE_H_96) + Sc(5)), LWinText);
      D2D.FillRect(Rect(LWin.Left + Sc(4), LWin.Top + Sc(MINIWIN_TITLE_H_96) + Sc(8), LWin.Right - Sc(10), LWin.Top + Sc(MINIWIN_TITLE_H_96) + Sc(9)), LWinText);
      { accent 버튼(우하단) }
      D2D.FillRoundRect(Rect(LWin.Right - Sc(14), LWin.Bottom - Sc(6), LWin.Right - Sc(4), LWin.Bottom - Sc(3)), Sc(1), LWinAccent);
      { 외곽 테두리 }
      D2D.DrawRect(LWin, LWinBorder, 0.8);

      LTextX := LWinX + Sc(MINIWIN_W_96) + Sc(10);
      LSelected := SameText(LRow.Id, LCurTheme);
    end;

    if LRow.Kind = srkLanguage then
    begin
      { 언어 행 — globe 아이콘 }
      var LIconSz := Sc(16);
      var LIconY := LTop + (Sc(ROW_HEIGHT_96) - LIconSz) div 2;
      SvgIcons.Draw('globe', D2D, Sc(PADDING_96), LIconY, LIconSz, LText);
      LTextX := Sc(PADDING_96) + LIconSz + Sc(8);
    end;

    if LRow.Kind = srkAction then
    begin
      { 액션 행(예: "설정...") — settings 아이콘 }
      var LIconSz := Sc(16);
      var LIconY := LTop + (Sc(ROW_HEIGHT_96) - LIconSz) div 2;
      SvgIcons.Draw('settings', D2D, Sc(PADDING_96), LIconY, LIconSz, LText);
      LTextX := Sc(PADDING_96) + LIconSz + Sc(8);
    end;

    { 표시명 }
    var LTextRect := Rect(LTextX, LTop, Width - Sc(PADDING_96) - Sc(22), LTop + Sc(ROW_HEIGHT_96));
    D2D.DrawTextRect(LTextRect, LRow.Caption, taLeftJustify, LText);

    { 현재 선택 체크 글리프 }
    if LSelected then
    begin
      D2D.DrawCheckmark(Width - Sc(PADDING_96) - Sc(9), LTop + Sc(ROW_HEIGHT_96) div 2, Sc(10), LAccent);
    end;
  end;
end;

function TSelectorContent.UIARole: TUIARole;
begin
  Result := urList;
end;

function TSelectorContent.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TSelectorContent.UIAValue: string;
begin
  Result := '';
end;

function TSelectorContent.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TSelectorContent.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TSelectorContent.UIAInvoke;
begin
  // 리스트 루트는 Invoke 대상 아님(no-op).
end;

function TSelectorContent.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TSelectorContent.UIAToggle;
begin
  // no-op.
end;

function TSelectorContent.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TSelectorContent.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TSelectorContent.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 구분선을 제외한 테마/언어/액션 행을
  // 값복사 스냅샷으로 반환한다. 현재 적용 중인 테마/언어 행은 Selected 로 표시한다.
  Result := nil;
  if FRows.Count = 0 then
  begin
    Exit;
  end;

  var LCurTheme := ThemeName;
  var LCurLang := EffectiveLanguage;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FRows.Count - 1 do
    begin
      var LRow := FRows[I];
      if LRow.Kind = srkDivider then
      begin
        Continue;
      end;

      var LTop := RowTop(I);
      var LClientRect := Rect(0, LTop, Width, LTop + RowHeightOf(I));
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LSelected := False;
      if LRow.Kind = srkTheme then
      begin
        LSelected := SameText(LRow.Id, LCurTheme);
      end
      else
      if LRow.Kind = srkLanguage then
      begin
        LSelected := SameText(LRow.Id, LCurLang);
      end;

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urListItem;
      LElement.Name := LRow.Caption;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := LSelected;
      LElement.Checked := False;
      LElement.Enabled := True;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TSelectorContent.UIAElementInvoke(const AId: Integer);
begin
  // 항목 활성화 = 행 선택(테마/언어 적용 또는 액션) — 마우스 클릭과 동일 경로.
  if (AId >= 0) and (AId < FRows.Count) and (FRows[AId].Kind <> srkDivider) and Assigned(FOnPick) then
  begin
    FOnPick(AId);
  end;
end;

procedure TSelectorContent.UIAElementSelect(const AId: Integer);
begin
  // 항목 선택 = 행 적용.
  UIAElementInvoke(AId);
end;

procedure TSelectorContent.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 목록 항목은 확장/축소 개념 없음(no-op).
end;

function TSelectorContent.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TSelectorContent.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TSelectorContent.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 항목 없음(no-op).
end;

function TSelectorContent.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TSelectorContent.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원(no-op).
end;

function TSelectorContent.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TSelectorContent.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;
{$ENDREGION}

{$REGION 'TThemeSelector'}
class function TThemeSelector.Execute(const AX, AY: Integer; out AActionClicked: Boolean;
  const AActionCaption: string; const AThemeNames: TArray<string>; const AShowLanguages: Boolean;
  const AOnLanguage: TProc<string>; const ACurrentLanguage: string; const AShowThemes: Boolean): Boolean;
var
  LSelector: TThemeSelector;
  LContent: TSelectorContent;
begin
  AActionClicked := False;

  { 콘텐츠를 먼저 생성·빌드해 크기를 확정한 뒤 팝업에 호스팅(CreatePopup 이
    콘텐츠 크기로 폼을 맞춘다). }
  LContent := TSelectorContent.Create(nil);
  LContent.ActionCaption := AActionCaption;   // 비어있지 않으면 하단 액션 항목 추가
  LContent.ThemeNames := AThemeNames;         // 비어 있으면 등록된 테마 전부
  LContent.ShowLanguages := AShowLanguages;
  LContent.ShowThemes := AShowThemes;
  LContent.CurrentLanguage := ACurrentLanguage;
  LContent.BuildRows;

  var LPicked := '';

  LSelector := TThemeSelector.CreatePopup(LContent);
  try
    LSelector.FContent := LContent;
    LSelector.FDeferLanguage := Assigned(AOnLanguage);
    LContent.OnPick := LSelector.HandlePick;
    LSelector.ShowAt(AX, AY);  // 모달 루프 — ClosePopup 까지 블록
    Result := LSelector.FChanged;
    AActionClicked := LSelector.FActionClicked;
    LPicked := LSelector.FPickedLanguage;
  finally
    LSelector.Free;  // alClient 자식 콘텐츠도 함께 해제됨
  end;

  { 주의: 팝업을 푼 <b>뒤</b>에 넘긴다 — 콜백이 확인 창을 띄우면 모달 고리 안이라 팝업 위에 겹친다. }
  if (LPicked <> '') and Assigned(AOnLanguage) then
  begin
    AOnLanguage(LPicked);
  end;
end;

procedure TThemeSelector.HandlePick(AIndex: Integer);
begin
  var LRow := FContent.RowAt(AIndex);

  case LRow.Kind of
    srkTheme:
      begin
        if not SameText(LRow.Id, ThemeName) then
        begin
          SetThemeByName(LRow.Id);
          NotifyThemeChanged;
          FChanged := True;
        end;
      end;
    srkLanguage:
      begin
        if not SameText(LRow.Id, FContent.EffectiveLanguage) then
        begin
          if FDeferLanguage then
          begin
            { 다시 시작해야 반영하는 앱 — 바꾸지 않고 고른 코드만 쥐었다가 팝업이 닫힌 뒤 넘긴다(Execute). }
            FPickedLanguage := LRow.Id;
          end
          else
          begin
            { 언어는 즉시 적용. 호스트 UI 재구성은 RegisterLanguageObserver
              콜백이 ChangeLanguage 내부에서 발화하며 처리한다. }
            ChangeLanguage(LRow.Id);
          end;

          FChanged := True;
        end;
      end;
    srkAction:
      begin
        { 하단 액션(예: "설정...") — 호스트가 Execute 반환 후 처리(예: 설정창). }
        FActionClicked := True;
      end;
  end;

  ClosePopup;
end;
{$ENDREGION}

end.
