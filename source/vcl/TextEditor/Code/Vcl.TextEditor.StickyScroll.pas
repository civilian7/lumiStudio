unit Vcl.TextEditor.StickyScroll;

{$I Vcl.TextEditor.Defines.inc}

(*
  TextEditor.SCStickyScroll: companion sticky scroll for TTextEditor
  ==================================================================
  An approximation of VS Code's sticky scroll. Linked through the Editor property, it pins as an overlay at the top
  of the editor the header lines of the code folding scopes that enclose the topmost line of the viewport.
  Uses only the public AllCodeFoldingRanges + TopLine + LineHeight, without core changes.

  - Collects folding ranges (FromLine<TopLine<=ToLine, not folded) and uses them as scope headers.
  - A low-frequency timer polls TopLine and folding changes (the same strategy as the status bar) and rebuilds only
    on change.
  - Clicking a header goes to that line (GoToLine). Text is plain (copying syntax colors is for later).
*)

{$REGION 'uses'}
interface

uses
  Winapi.Windows,
  Winapi.Messages,
  System.Classes,
  System.SysUtils,
  System.Generics.Collections,
  Vcl.WinControls,
  Vcl.Direct2D,   { TD2DCanvas: screen drawing is unified on D2D (GDI removed) }
  Vcl.Graphics,
  Vcl.ExtCtrls,
  Vcl.UIAProvider,
  Vcl.TextEditor,
  Vcl.TextEditor.PaintHelper;
{$ENDREGION}

type
  /// <summary>GDI sticky scroll overlay (companion) for TTextEditor.</summary>
  [ComponentPlatforms(pfidWindows)]
  TStickyScroll = class(TCustomWinControl, IAccessibleControl)
  strict private
    FEditor: TTextEditor;
    FMaxLines: Integer;
    FSeparatorColor: TColor;
    { Warning: where GDI was removed. It used to be drawn with <c>Canvas.FillRect</c>, <c>DrawText</c> and
      <c>LineTo</c>: within the same app only this band looked different in glyph shape and weight, and lines with
      color emoji came out as tofu (□) in the pinned header. }
    FD2D: TD2DCanvas;
    FStickyLines: TArray<Integer>;
    FTimer: TTimer;
    FUIAHost: TUIAHost;   { Hosts the UIA root directly, not through TCustomControl }

    function  ComputeSticky: TArray<Integer>;
    procedure HandleTimer(ASender: TObject);
    function  SameLines(const A, B: TArray<Integer>): Boolean;
    procedure SetEditor(const AValue: TTextEditor);
    procedure SetMaxLines(const AValue: Integer);
    procedure WMGetObject(var AMessage: TMessage); message WM_GETOBJECT;
  protected
    { IAccessibleControl: the list of pinned header lines (urList). Each line is one item, and Invoke goes to that
      line (the same path as a click). }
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

    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Recomputes the current set of sticky headers and updates only on change.</summary>
    procedure Refresh; reintroduce;
    // SC: word wrap. Lets the pinned line decision be queried apart from the screen.
    /// <summary>Computes and returns the header lines that should be pinned now (1-based line numbers, ascending,
    /// at most <c>MaxLines</c>). The screen is not changed.</summary>
    /// <returns>An empty array if there is no editor or no line to pin.</returns>
    function  StickyLines: TArray<Integer>;
    /// <summary>Gives the focus only when it can be given: if it cannot be received, silently moves on.</summary>
    /// <remarks>
    ///   Warning: VCL <c>TWinControl.SetFocus</c> raises <c>EInvalidOperation</c> when hidden, disabled or without
    ///   a parent. Focus is a convenience, so there is no reason for a failure to be an exception.
    /// </remarks>
    procedure SetFocus; override;
  published
    /// <summary>The linked editor.</summary>
    property Editor: TTextEditor read FEditor write SetEditor;
    /// <summary>Maximum number of sticky lines (upper limit of nested scopes).</summary>
    property MaxLines: Integer read FMaxLines write SetMaxLines default 5;
    /// <summary>Color of the bottom separator.</summary>
    property SeparatorColor: TColor read FSeparatorColor write FSeparatorColor default clBtnShadow;

    property Color default clBtnFace;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Generics.Defaults,
  Vcl.TextEditor.Types, // SC: 줄 바꿈 — GetViewPosition 인라인 전개
  Vcl.TextEditor.Utils; // SC: 줄 바꿈 — GetViewPosition
{$ENDREGION}

const
  CTextPadding = 8;

constructor TStickyScroll.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  ControlStyle := ControlStyle + [csOpaque];
  DoubleBuffered := True;
  FMaxLines := 5;
  FSeparatorColor := clBtnShadow;
  Color := clBtnFace;

  { 주의: 디자이너 초기 크기 — 실행 중에는 편집기 폭에 맞춰 다시 잡히지만, 폼에 떨어뜨린
    직후에는 이 크기로 보인다. 0x0 이면 잡을 수도 없어 프로퍼티를 손볼 수 없다.
    (TCustomWinControl 은 VCL 도 크기를 주지 않는다 — TPanel 계열과 다르다.) }
  Width := 400;
  Height := 80;

  Visible := False;

  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 120;
  FTimer.OnTimer := HandleTimer;

  FD2D := TD2DCanvas.Create;
end;

function TStickyScroll.ComputeSticky: TArray<Integer>;
begin
  Result := nil;
  if FEditor = nil then
    Exit;

  var LTop := FEditor.TopLine; // 1-base 최상단 표시 줄
  // SC: 줄 바꿈 — TopLine 은 화면 행 번호라 줄 바꿈이 켜지면 줄 번호보다 커진다. 줄 기준 판정을 지키려고
  //   첫 보이는 행의 줄로 바꾼다. 그 행이 이어지는 행(행 시작 글자 > 1)이면 그 줄의 머리가 위로 잘려 나갔으니
  //   그 줄 자신이 머리 줄인 스코프도 고정한다.
  var LTopContinues := False;
  if FEditor.WordWrap.Active and (FEditor.Lines.Count > 0) then
  begin
    var LTopText := FEditor.ViewToTextPosition(GetViewPosition(1, Max(LTop, 1)));
    LTop := LTopText.Line + 1;
    LTopContinues := LTopText.Char > 1;
  end;

  var LRanges := FEditor.AllCodeFoldingRanges;
  if LRanges = nil then
    Exit;

  for var LIndex := 0 to LRanges.Count - 1 do
  begin
    var LRange := LRanges[LIndex];
    if (LRange = nil) or LRange.Collapsed or LRange.ParentCollapsed then
      Continue;

    // 헤더는 뷰포트 위, 본문은 현재 보이는 스코프만 고정
    if ((LRange.FromLine < LTop) or (LTopContinues and (LRange.FromLine = LTop))) and (LRange.ToLine >= LTop) then // SC: 줄 바꿈
      Result := Result + [LRange.FromLine];
  end;

  TArray.Sort<Integer>(Result);

  // 상한 초과 시 안쪽(뷰포트에 가까운) MaxLines 개만 유지
  if Length(Result) > FMaxLines then
    Result := Copy(Result, Length(Result) - FMaxLines, FMaxLines);
end;

procedure TStickyScroll.HandleTimer(ASender: TObject);
begin
  Refresh;
end;

procedure TStickyScroll.MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);
begin
  inherited MouseDown(AButton, AShift, X, Y);
  if (FEditor = nil) or (Length(FStickyLines) = 0) then
    Exit;

  var LRow := Y div FEditor.LineHeight;
  if (LRow >= 0) and (LRow <= High(FStickyLines)) then
  begin
    FEditor.GoToLine(FStickyLines[LRow]);
    if FEditor.CanFocus then
      FEditor.SetFocus;
  end;
end;

procedure TStickyScroll.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FEditor) then
  begin
    FEditor := nil;
    FTimer.Enabled := False;
    Visible := False;
  end;
end;

procedure TStickyScroll.Paint;
begin
  { 열지 못하면 아무것도 그리지 않고 물러난다 — 반쯤 그린 화면을 남기지 않는다. }
  if not FD2D.BeginDraw(Canvas, ClientRect) then
  begin
    Exit;
  end;

  try
    { 주의: 캔버스의 기본 배율은 <b>주 모니터</b>다 — 이 컨트롤이 놓인 모니터의 배율로 세워야 글자가 맞다. }
    FD2D.PPI := CurrentPPI;

    FD2D.FillRect(ClientRect, PlainColor);

    if FEditor = nil then
    begin
      Exit;
    end;

    { 편집기 본문과 <b>같은 글꼴</b>이라야 고정 머리글이 본문의 연장으로 읽힌다. }
    var LFont := FEditor.Fonts.Text;
    FD2D.SetFont(LFont.Name, LFont.Size, fsBold in LFont.Style, fsItalic in LFont.Style);

    var LLineHeight := FEditor.LineHeight;

    for var LIndex := 0 to High(FStickyLines) do
    begin
      var LLineNo := FStickyLines[LIndex];

      if (LLineNo >= 1) and (LLineNo <= FEditor.Lines.Count) then
      begin
        var LRect := Rect(CTextPadding, LIndex * LLineHeight,
          ClientWidth, (LIndex + 1) * LLineHeight);

        { 넘치면 뒤를 <c>…</c> 로 줄인다(ATrimming=True) — 예전 DT_END_ELLIPSIS 와 같은 뜻이다. }
        FD2D.DrawTextRect(LRect, FEditor.Lines[LLineNo - 1], taLeftJustify, Font.Color, 1.0, 0, True);
      end;
    end;

    // 하단 구분선(스크롤 콘텐츠와 구분)
    FD2D.DrawHLine(0, ClientWidth, ClientHeight - 1, FSeparatorColor);
  finally
    FD2D.EndDraw;
  end;
end;

procedure TStickyScroll.Refresh;
begin
  if (csDestroying in ComponentState) or (FEditor = nil) then
    Exit;

  // 주의: 편집기에 창이 생기기 전(그 편집기를 담은 탭·폼을 짓는 중)에는 건드리지 않는다 — 여기서 크기를 잡고 보이게 하면
  //   창 핸들을 찾다 「parent window 가 없다」로 터져, 생성자에서 붙인 쪽(쿼리 탭)이 통째로 만들어지지 못했다.
  //   타이머가 다음 틱에 다시 부른다.
  if not FEditor.HandleAllocated then
    Exit;

  var LNew := ComputeSticky;
  var LWidth := FEditor.ClientWidth;

  if SameLines(LNew, FStickyLines) and (Width = LWidth) and
    (Visible = (Length(LNew) > 0)) then
    Exit;

  FStickyLines := LNew;
  if Length(FStickyLines) = 0 then
  begin
    Visible := False;
    Exit;
  end;

  // 에디터 상단에 고정 배치(자식이라 스크롤과 무관하게 top=0 유지)
  SetBounds(0, 0, LWidth, Length(FStickyLines) * FEditor.LineHeight);
  Visible := True;
  BringToFront;
  Invalidate;
end;

function TStickyScroll.SameLines(const A, B: TArray<Integer>): Boolean;
begin
  if Length(A) <> Length(B) then
    Exit(False);
  for var LIndex := 0 to High(A) do
    if A[LIndex] <> B[LIndex] then
      Exit(False);
  Result := True;
end;

procedure TStickyScroll.SetEditor(const AValue: TTextEditor);
begin
  if FEditor = AValue then
    Exit;

  if FEditor <> nil then
  begin
    FTimer.Enabled := False;
    FEditor.RemoveFreeNotification(Self);
  end;

  FEditor := AValue;

  if FEditor <> nil then
  begin
    FEditor.FreeNotification(Self);
    Parent := FEditor;
    if not (csDesigning in ComponentState) then
      FTimer.Enabled := True;
  end;

  Refresh;
end;

procedure TStickyScroll.SetFocus;
begin
  if not CanTakeFocus(Self) then
  begin
    Exit;
  end;

  inherited SetFocus;
end;

procedure TStickyScroll.SetMaxLines(const AValue: Integer);
begin
  if (FMaxLines <> AValue) and (AValue > 0) then
  begin
    FMaxLines := AValue;
    Refresh;
  end;
end;

// SC: 줄 바꿈
function TStickyScroll.StickyLines: TArray<Integer>;
begin
  Result := ComputeSticky;
end;

destructor TStickyScroll.Destroy;
begin
  { 주의: inherited 앞에서 풀어야 한다 — 핸들이 사라진 뒤에는 UIA 가 이미 해제된 컨트롤로 들어온다. }
  FUIAHost.Release;

  FD2D.Free;

  inherited;
end;

procedure TStickyScroll.WMGetObject(var AMessage: TMessage);
begin
  if not FUIAHost.HandleGetObject(Self, AMessage) then
  begin
    inherited;
  end;
end;

function TStickyScroll.UIARole: TUIARole;
begin
  Result := urList;
end;

function TStickyScroll.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TStickyScroll.UIAValue: string;
begin
  // Value 패턴 미광고 — 줄 텍스트는 각 요소가 들고 있다.
  Result := '';
end;

function TStickyScroll.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TStickyScroll.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TStickyScroll.UIAInvoke;
begin
  // 오버레이 자체는 Invoke 패턴 미지원 — 무동작.
end;

function TStickyScroll.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TStickyScroll.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TStickyScroll.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TStickyScroll.UIASetValue(const AValue: string);
begin
  // 읽기 전용 — 무동작.
end;

function TStickyScroll.UIAElements: TUIAElements;
begin
  Result := nil;

  if (FEditor = nil) or (Length(FStickyLines) = 0) then
  begin
    Exit;
  end;

  var LLineHeight := FEditor.LineHeight;
  if LLineHeight <= 0 then
  begin
    Exit;
  end;

  SetLength(Result, Length(FStickyLines));
  for var I := 0 to High(FStickyLines) do
  begin
    var LTopLeft := ClientToScreen(Point(0, I * LLineHeight));
    var LBotRight := ClientToScreen(Point(ClientWidth, (I + 1) * LLineHeight));

    Result[I] := Default(TUIAElement);
    Result[I].Id := I;         { MouseDown 의 LRow 와 같은 좌표계 — Invoke 가 클릭과 일치한다 }
    Result[I].ParentId := -1;  { 평면 목록 }
    Result[I].Role := urListItem;
    Result[I].Name := FEditor.Lines[FStickyLines[I]];
    Result[I].Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
    Result[I].Patterns := [upInvoke];
    Result[I].Enabled := Enabled;
    Result[I].Level := 0;
  end;
end;

procedure TStickyScroll.UIAElementInvoke(const AId: Integer);
begin
  { 주의: 클릭(MouseDown)과 같은 경로 — 따로 흉내 내면 갈라진다. }
  if (FEditor = nil) or (AId < 0) or (AId > High(FStickyLines)) then
  begin
    Exit;
  end;

  FEditor.GoToLine(FStickyLines[AId]);

  if FEditor.CanFocus then
  begin
    FEditor.SetFocus;
  end;
end;

procedure TStickyScroll.UIAElementSelect(const AId: Integer);
begin
  // 선택 상태를 두지 않는다 — 활성화가 곧 이동이다(no-op).
end;

procedure TStickyScroll.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TStickyScroll.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TStickyScroll.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TStickyScroll.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 요소 없음(no-op).
end;

function TStickyScroll.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TStickyScroll.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 미지원(no-op).
end;

function TStickyScroll.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TStickyScroll.UIAExpandSelf(const AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

end.
