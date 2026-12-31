unit Vcl.TextEditor.Compare.ScrollBar;

{$I Vcl.TextEditor.Defines.inc}

interface

uses
  Winapi.Messages, System.Classes, System.Types, Vcl.WinControls, Vcl.WinForms, Vcl.TextEditor,
  Vcl.Direct2D   { TD2DCanvas: screen drawing is unified on D2D (GDI removed) }
{$IFDEF ALPHASKINS}
  , acSBUtils, sCommonData
{$ENDIF};

type
  [ComponentPlatformsAttribute(pidWin32 or pidWin64)]
  TTextEditorCompareScrollBar = class(TCustomWinControl)
  strict private
    FBorderStyle: TBorderStyle;
    FEditorLeft: TTextEditor;
    FEditorRight: TTextEditor;
    FMouseDownY: Integer;
    FScrollBarClicked: Boolean;
    FScrollBarDragging: Boolean;
    FScrollBarOffsetY: Integer;
    FScrollBarTopLine: Integer;
    { Warning: where GDI was removed. Difference lines were drawn with <c>MoveTo/LineTo</c> and backgrounds
      painted with <c>ExtTextOut</c>, and <c>WMPaint</c> even had its own GDI double buffer: D2D buffers by
      itself, so that whole layer is unnecessary. }
    FD2D: TD2DCanvas;
{$IFDEF ALPHASKINS}
    FScrollWnd: TacScrollWnd;
    FSkinData: TsScrollWndData;
{$ENDIF}
    FScrollBarVisible: Boolean;
    FSystemMetricsCYDRAG: Integer;
    FTopLine: Integer;
    FVisibleLines: Integer;
    procedure DoOnScrollBarClick(const Y: Integer);
    procedure DragMinimap(const AY: Integer);

    procedure SetBorderStyle(const AValue: TBorderStyle);
    procedure SetEditorLeft(const AEditor: TTextEditor);
    procedure SetTopLine(const AValue: Integer);
    procedure WMEraseBkgnd(var AMessage: TWMEraseBkgnd); message WM_ERASEBKGND;
    procedure WMPaint(var AMessage: TWMPaint); message WM_PAINT;
    procedure WMSize(var AMessage: TWMSize); message WM_SIZE;
    procedure WMVScroll(var AMessage: TWMScroll); message WM_VSCROLL;
  protected
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(AShift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer); override;
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function CanFocus: Boolean; override;
    procedure AfterConstruction; override;
    procedure Invalidate; override;
    procedure UpdateScrollBars;
{$IFDEF ALPHASKINS}
    procedure WndProc(var AMessage: TMessage); override;
    property SkinData: TsScrollWndData read FSkinData write FSkinData;
{$ENDIF}
    property TopLine: Integer read FTopLine write SetTopLine;
  published
    property Align;
    property BorderStyle: TBorderStyle read FBorderStyle write SetBorderStyle default bsSingle;
    property BorderWidth;
    property EditorLeft: TTextEditor read FEditorLeft write SetEditorLeft;
    property EditorRight: TTextEditor read FEditorRight write FEditorRight;
    property ScrollBarVisible: Boolean read FScrollBarVisible write FScrollBarVisible default False;

  public
    function AutomationKind: TAutomationKind; override;
  end;

implementation

uses
  Winapi.Windows, System.Math, System.SysUtils, System.UITypes, Vcl.Graphics, Vcl.TextEditor.Consts, Vcl.TextEditor.Types
{$IFDEF ALPHASKINS}
  , Winapi.CommCtrl, sConst, sMessages, sSkinManager, sStyleSimply, sVCLUtils
{$ENDIF};

constructor TTextEditorCompareScrollBar.Create(AOwner: TComponent);
begin
{$IFDEF ALPHASKINS}
  FSkinData := TsScrollWndData.Create(Self);
  FSkinData.COC := COC_TsMemo;
{$ENDIF}

  inherited Create(AOwner);

  FBorderStyle := bsSingle;
  FScrollBarVisible := False;
  Color := TColors.SysWindow;
  DoubleBuffered := False;
  ControlStyle := ControlStyle + [csOpaque, csSetCaption, csNeedsBorderPaint];
  FSystemMetricsCYDRAG := GetSystemMetrics(SM_CYDRAG);

  FD2D := TD2DCanvas.Create;
end;

procedure TTextEditorCompareScrollBar.CreateParams(var AParams: TCreateParams);
const
  ClassStylesOff = CS_VREDRAW or CS_HREDRAW;
  BorderStyles: array[TBorderStyle] of DWORD = (0, WS_BORDER);
begin
  StrDispose(WindowText);
  WindowText := nil;

  inherited CreateParams(AParams);

  with AParams do
  begin
    WindowClass.Style := WindowClass.Style and not ClassStylesOff;
    Style := Style or BorderStyles[FBorderStyle];

    if NewStyleControls and Ctl3D and (FBorderStyle = bsSingle) then
    begin
      Style := Style and not WS_BORDER;
      ExStyle := ExStyle or WS_EX_CLIENTEDGE;
    end;
  end;
end;

destructor TTextEditorCompareScrollBar.Destroy;
begin
{$IFDEF ALPHASKINS}
  if Assigned(FScrollWnd) then
  begin
    FScrollWnd.Free;
    FScrollWnd := nil;
  end;

  if Assigned(FSkinData) then
  begin
    FSkinData.Free;
    FSkinData := nil;
  end;
{$ENDIF}

  FD2D.Free;

  inherited Destroy;
end;

procedure TTextEditorCompareScrollBar.AfterConstruction;
begin
  inherited AfterConstruction;

{$IFDEF ALPHASKINS}
  FSkinData.Loaded(False);

  if HandleAllocated then
    RefreshEditScrolls(SkinData, FScrollWnd);
{$ENDIF}
end;

procedure TTextEditorCompareScrollBar.WMEraseBkgnd(var AMessage: TWMEraseBkgnd);
begin
  AMessage.Result := 1;
end;

procedure TTextEditorCompareScrollBar.WMPaint(var AMessage: TWMPaint);
begin
  { 주의: <b>GDI 더블버퍼를 걷어냈다.</b> 예전에는 호환 DC·비트맵을 만들어 거기에 그린 뒤
    <c>BitBlt</c> 로 옮겼는데, <b>D2D 는 스스로 버퍼링한다</b> — 그 층은 값만 치르고 하는 일이
    없었다. 이제 <c>Paint</c> 가 창 DC 에 곧바로 붙는다. }
  inherited;
end;

procedure TTextEditorCompareScrollBar.Paint;
var
  LClipRect: TRect;
  LLine: Integer;
  LHalfWidth: Integer;
  LStringRecord: TTextEditorStringRecord;
  LColor: TColor;
begin
  if not Assigned(FEditorLeft) or not Assigned(FEditorRight) then
  begin
    Exit;
  end;

  { 열지 못하면 아무것도 그리지 않고 물러난다 — 반쯤 그린 화면을 남기지 않는다. }
  if not FD2D.BeginDraw(Canvas, ClientRect) then
  begin
    Exit;
  end;

  try
    { 주의: 캔버스의 기본 배율은 <b>주 모니터</b>다 — 이 컨트롤이 놓인 모니터의 배율로 세워야 글자가 맞다. }
    FD2D.PPI := CurrentPPI;

    LClipRect := ClientRect;

    FD2D.FillRect(LClipRect, FEditorLeft.Colors.EditorBackground);

    if FEditorLeft.Lines.Count <> FEditorRight.Lines.Count then
    begin
      Exit;
    end;

    if csDesigning in ComponentState then
    begin
      Exit;
    end;

    LLine := 1;
    LHalfWidth := ClientWidth shr 1;

    for var LIndex := FScrollBarTopLine to Min(FScrollBarTopLine + ClientHeight, FEditorLeft.Lines.Count - 1) do
    begin
      { 지금 화면에 보이는 구간은 진하게, 나머지는 옅게 — 어디를 보고 있는지가 한눈에 든다. }
      if (LLine >= FTopLine - FScrollBarTopLine) and (LLine < FTopLine - FScrollBarTopLine + FVisibleLines) then
      begin
        LColor := TDefaultColors.Red;
      end
      else
      begin
        LColor := TDefaultColors.PaleRed;
      end;

      LStringRecord := FEditorLeft.Lines.Items^[LIndex];

      if sfModify in LStringRecord.Flags then
      begin
        FD2D.DrawHLine(0, LHalfWidth, LLine, LColor);
      end;

      if sfEmptyLine in LStringRecord.Flags then
      begin
        FD2D.DrawHLine(LHalfWidth, Width, LLine, LColor);
      end;

      LStringRecord := FEditorRight.Lines.Items^[LIndex];

      if sfModify in LStringRecord.Flags then
      begin
        FD2D.DrawHLine(LHalfWidth, Width, LLine, LColor);
      end;

      if sfEmptyLine in LStringRecord.Flags then
      begin
        FD2D.DrawHLine(0, LHalfWidth, LLine, LColor);
      end;

      Inc(LLine);
    end;

    { 지금 보고 있는 구간을 테두리로 두른다. }
    LClipRect.Top := FTopLine - FScrollBarTopLine;
    LClipRect.Bottom := LClipRect.Top + FVisibleLines;

    FD2D.DrawRect(LClipRect, TColors.SysHighlight);
  finally
    FD2D.EndDraw;
  end;
end;

procedure TTextEditorCompareScrollBar.Invalidate;
begin
  if csDesigning in ComponentState then
    Exit;

  if Assigned(FEditorLeft) then
    FVisibleLines := FEditorLeft.VisibleLineCount;

  UpdateScrollBars;

  inherited Invalidate;
end;

procedure TTextEditorCompareScrollBar.WMSize(var AMessage: TWMSize);
begin
  Invalidate;
end;

procedure TTextEditorCompareScrollBar.SetBorderStyle(const AValue: TBorderStyle);
begin
  if FBorderStyle <> AValue then
  begin
    FBorderStyle := AValue;

    RecreateWnd;
  end;
end;

procedure TTextEditorCompareScrollBar.SetEditorLeft(const AEditor: TTextEditor);
begin
  FEditorLeft := AEditor;
  Invalidate;
end;

procedure TTextEditorCompareScrollBar.UpdateScrollBars;
var
  LScrollInfo: TScrollInfo;
  LVerticalMaxScroll: Integer;
begin
  if ScrollBarVisible and not (csDesigning in ComponentState) then
  begin
    LScrollInfo.cbSize := SizeOf(ScrollInfo);
    LScrollInfo.fMask := SIF_ALL;
    LScrollInfo.fMask := LScrollInfo.fMask or SIF_DISABLENOSCROLL;

    if Assigned(FEditorLeft) then
    begin
      LVerticalMaxScroll := FEditorLeft.LineNumbersCount;
    end
    else
    begin
      LVerticalMaxScroll := 1;
    end;

    LScrollInfo.nMin := 1;
    LScrollInfo.nTrackPos := 0;

    if LVerticalMaxScroll <= TMaxValues.ScrollRange then
    begin
      LScrollInfo.nMax := Max(1, LVerticalMaxScroll);
      LScrollInfo.nPage := FVisibleLines;
      LScrollInfo.nPos := TopLine;
    end
    else
    begin
      LScrollInfo.nMax := TMaxValues.ScrollRange;
      LScrollInfo.nPage := MulDiv(TMaxValues.ScrollRange, FVisibleLines, LVerticalMaxScroll);
      LScrollInfo.nPos := MulDiv(TMaxValues.ScrollRange, TopLine, LVerticalMaxScroll);
    end;

    if Assigned(FEditorLeft) and (FEditorLeft.LineNumbersCount <= FVisibleLines) then
      TopLine := 1;

    ShowScrollBar(Handle, SB_VERT, LScrollInfo.nMax > FVisibleLines);
    SetScrollInfo(Handle, SB_VERT, LScrollInfo, True);
    EnableScrollBar(Handle, SB_VERT, ESB_ENABLE_BOTH);
  end
  else
    ShowScrollBar(Handle, SB_VERT, False);
end;

procedure TTextEditorCompareScrollBar.SetTopLine(const AValue: Integer);
var
  LValue: Integer;
begin
  if csDesigning in ComponentState then
    Exit;

  LValue := Min(AValue, FEditorLeft.LineNumbersCount - FVisibleLines + 1);
  LValue := Max(LValue, 1);

  if FTopLine <> LValue then
  begin
    FTopLine := LValue;
    FScrollBarTopLine := 1;

    if Assigned(FEditorLeft) then
      FScrollBarTopLine := Max(FTopLine - Abs(Trunc((ClientHeight - FVisibleLines) *
        (FTopLine / Max(FEditorLeft.LineNumbersCount - FVisibleLines, 1)))), 1);

    if Assigned(FEditorLeft) then
    begin
      FEditorLeft.Scroll.Dragging := True;
      FEditorLeft.TopLine := FTopLine;
      FEditorLeft.Scroll.Dragging := False;
    end;

    if Assigned(FEditorRight) then
    begin
      FEditorRight.Scroll.Dragging := True;
      FEditorRight.TopLine := FTopLine;
      FEditorRight.Scroll.Dragging := False;
    end;

    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TTextEditorCompareScrollBar.MouseMove(AShift: TShiftState; X, Y: Integer);
begin
  if FScrollBarClicked then
  begin
    if FScrollBarDragging then
    begin
      DragMinimap(Y);

      if Assigned(FEditorLeft) then
        FEditorLeft.Invalidate;

      if Assigned(FEditorRight) then
        FEditorRight.Invalidate;
    end;

    if not FScrollBarDragging and (ssLeft in AShift) and MouseCapture and (Abs(FMouseDownY - Y) >= FSystemMetricsCYDRAG) then
      FScrollBarDragging := True;

    Exit;
  end;

  inherited MouseMove(AShift, X, Y);
end;

procedure TTextEditorCompareScrollBar.MouseUp(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);
begin
  FScrollBarClicked := False;
  FScrollBarDragging := False;

  inherited MouseUp(AButton, AShift, X, Y);
end;

procedure TTextEditorCompareScrollBar.MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);
begin
  if AButton = mbLeft then
    FMouseDownY := Y;

  if not FScrollBarDragging and InRange(X, ClientRect.Left, ClientRect.Right) then
  begin
    DoOnScrollBarClick(Y);
    Invalidate;
    Exit;
  end;

  inherited MouseDown(AButton, AShift, X, Y);
end;

procedure TTextEditorCompareScrollBar.DoOnScrollBarClick(const Y: Integer);
var
  LPreviousLine: Integer;
  LNewLine: Integer;
  LStep: Integer;
begin
  FScrollBarClicked := True;

  LPreviousLine := -1;
  LNewLine := Max(1, FScrollBarTopLine + Y);

  if (LNewLine >= TopLine) and (LNewLine <= TopLine + FVisibleLines) then
    TopLine := LNewLine
  else
  begin
    LNewLine := LNewLine - FVisibleLines shr 1;
    LStep := Abs(LNewLine - TopLine) div 5;

    if LNewLine < TopLine then
    while LNewLine < TopLine - LStep do
    begin
      TopLine := TopLine - LStep;

      if TopLine = LPreviousLine then
        Break
      else
        LPreviousLine := TopLine;

      Invalidate;
    end
    else
    while LNewLine > TopLine + LStep do
    begin
      TopLine := TopLine + LStep;

      if TopLine = LPreviousLine then
        Break
      else
        LPreviousLine := TopLine;

      Invalidate;
    end;

    TopLine := LNewLine;
  end;

  FScrollBarOffsetY := LNewLine - TopLine;
end;

procedure TTextEditorCompareScrollBar.DragMinimap(const AY: Integer);
var
  LTemp, LTemp2: Integer;
  LTopLine: Integer;
begin
  LTemp := FEditorLeft.LineNumbersCount - ClientHeight;
  LTemp2 := Max(AY - FScrollBarOffsetY, 0);

  FScrollBarTopLine := Max(1, Trunc((LTemp / Max(ClientHeight - FVisibleLines, 1)) * LTemp2));

  if (LTemp > 0) and (FScrollBarTopLine > LTemp) then
    FScrollBarTopLine := LTemp;

  LTopLine := Max(1, FScrollBarTopLine + LTemp2);

  if TopLine <> LTopLine then
  begin
    TopLine := LTopLine;
    FScrollBarTopLine := Max(FTopLine - Abs(Trunc((ClientHeight - FVisibleLines) *
      (FTopLine / Max(Max(FEditorLeft.LineNumbersCount, 1) - FVisibleLines, 1)))), 1);

    Repaint;
  end;
end;

procedure TTextEditorCompareScrollBar.WMVScroll(var AMessage: TWMScroll);
var
  LLineNumbersCount: Integer;
begin
  AMessage.Result := 0;
{$IFDEF ALPHASKINS}
  Skindata.BeginUpdate;
{$ENDIF}
  case AMessage.ScrollCode of
    SB_TOP:
      TopLine := 1;
    SB_BOTTOM:
      if Assigned(FEditorLeft) then
        TopLine := FEditorLeft.LineNumbersCount - FVisibleLines;
    SB_LINEDOWN:
      TopLine := TopLine + 1;
    SB_LINEUP:
      TopLine := TopLine - 1;
    SB_PAGEDOWN:
      TopLine := TopLine + FVisibleLines;
    SB_PAGEUP:
      TopLine := TopLine - FVisibleLines;
    SB_THUMBPOSITION, SB_THUMBTRACK:
      begin
        LLineNumbersCount := Max(FEditorLeft.LineNumbersCount, FEditorRight.LineNumbersCount);

        if LLineNumbersCount > TMaxValues.ScrollRange then
        begin
          TopLine := MulDiv(FVisibleLines + LLineNumbersCount - 1, AMessage.Pos, TMaxValues.ScrollRange);
        end
        else
        begin
          TopLine := AMessage.Pos;
        end;
      end;
  end;
{$IFDEF ALPHASKINS}
  Skindata.EndUpdate(True);
{$ENDIF}
end;

{$IFDEF ALPHASKINS}
procedure TTextEditorCompareScrollBar.WndProc(var AMessage: TMessage);
const
  ALT_KEY_DOWN = $20000000;
begin
  if AMessage.Msg = SM_ALPHACMD then
  case AMessage.WParamHi of
    AC_CTRLHANDLED:
      begin
        AMessage.Result := 1;
        Exit;
      end;
    AC_GETAPPLICATION:
      begin
        AMessage.Result := LRESULT(Application);
        Exit;
      end;
    AC_REMOVESKIN:
      if (ACUInt(AMessage.LParam) = ACUInt(SkinData.SkinManager)) and not (csDestroying in ComponentState) then
      begin
        if Assigned(FScrollWnd) then
        begin
          FreeAndNil(FScrollWnd);
          RecreateWnd;
        end;

        Exit;
      end;
    AC_REFRESH:
      if (ACUInt(AMessage.LParam) = ACUInt(SkinData.SkinManager)) and Visible then
      begin
        RefreshEditScrolls(SkinData, FScrollWnd);
        CommonMessage(AMessage, FSkinData);
        Perform(WM_NCPAINT, 0, 0);
        Exit;
      end;
    AC_SETNEWSKIN:
      if (ACUInt(AMessage.LParam) = ACUInt(SkinData.SkinManager)) then
      begin
        CommonMessage(AMessage, FSkinData);
        Exit;
      end;
    AC_GETDEFINDEX:
      begin
        if Assigned(FSkinData.SkinManager) then
          AMessage.Result := FSkinData.SkinManager.SkinCommonInfo.Sections[ssEdit] + 1;

        Exit;
      end;
    AC_ENDUPDATE:
      Perform(CM_INVALIDATE, 0, 0);
  end;

  if not ControlIsReady(Self) or not Assigned(FSkinData) or not FSkinData.Skinned then
    inherited
  else
  begin
    if AMessage.Msg = SM_ALPHACMD then
    case AMessage.WParamHi of
      AC_ENDPARENTUPDATE:
        if FSkinData.Updating then
        begin
          if not InUpdating(FSkinData, True) then
            Perform(WM_NCPAINT, 0, 0);

          Exit;
        end;
    end;

    CommonWndProc(AMessage, FSkinData);

    inherited;

    case AMessage.Msg of
      TB_SETANCHORHIGHLIGHT, WM_SIZE:
        Perform(WM_NCPAINT, 0, 0);
      CM_SHOWINGCHANGED:
        RefreshEditScrolls(SkinData, FScrollWnd);
    end;
  end;
end;
{$ENDIF}

function TTextEditorCompareScrollBar.CanFocus: Boolean;
begin
  if csDesigning in ComponentState then
  begin
    Result := False;
  end
  else
  begin
    Result := inherited CanFocus;
  end;
end;

function TTextEditorCompareScrollBar.AutomationKind: TAutomationKind;
begin
  Result := akScrollBar;
end;

end.
