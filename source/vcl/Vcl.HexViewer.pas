/// <summary>
///   D2D-based hex viewer control. Shows binary data in three columns: address, hex and ASCII.
/// </summary>
unit Vcl.HexViewer;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Math,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.ScrollControl,
  Vcl.Themes,
  Vcl.EditTarget,     { IEditTarget }
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   D2D hex viewer. Based on TScrollControl, so scrolling and theming are supported automatically.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  THexViewer = class(TScrollControl, IAccessibleControl, IEditTarget)
  private
    const BYTES_PER_LINE = 16;
    const ADDR_CHARS     = 8;
    const GROUP_GAP      = 1;   { extra spacing between 8-byte groups (in characters) }
  private
    FCharHeight: Integer;
    FCharWidth: Integer;
    FData: TBytes;
    FFontName: string;
    FFontSize: Single;
    FLineCount: Integer;
    FSelEnd: Integer;
    FSelStart: Integer;
    FSelecting: Boolean;

    function  ByteIndexAt(AX, AY: Integer): Integer;
    function  ColAddr: Integer;
    function  ColAscii: Integer;
    function  ColHex: Integer;
    function  HexWidth: Integer;
    /// <summary>Moves the cursor and extends the selection if needed: all keyboard movement gathers here.</summary>
    /// <remarks>
    ///   Warning: why it is gathered in one place: if arrows, Page and Home/End each clamped the range and adjusted
    ///   scrolling, missing just one place would let the cursor go off screen only with that key.
    /// </remarks>
    /// <param name="AIndex">Byte position to set. Clamped if out of range.</param>
    /// <param name="AExtend">If True, keeps <c>FSelStart</c> and extends the selection (Shift).</param>
    procedure MoveCursor(AIndex: Integer; AExtend: Boolean);
    /// <summary>Adjusts vertical scrolling so the line with the cursor is visible.</summary>
    procedure EnsureCursorVisible;
    /// <summary>Number of lines that fit on one screen (at least 1).</summary>
    /// <returns>Number of lines.</returns>
    function  VisibleLines: Integer;
    procedure SetData(const AValue: TBytes);
    procedure UpdateMetrics;
    procedure ReadDataBytes(AStream: TStream);
    procedure WriteDataBytes(AStream: TStream);
  protected
    /// <summary>Stores <see cref="Data"/> in the <c>.dfm</c> as a binary block (<c>Data</c>).</summary>
    /// <remarks>
    ///   Warning: <c>TBytes</c> cannot be published, so like <c>TImageBox.Data</c> it is read and written directly
    ///   with <c>DefineBinaryProperty</c>. Not written if empty.
    /// </remarks>
    procedure DefineProperties(AFiler: TFiler); override;
    /// <summary>Whether to write <see cref="Data"/> to the <c>.dfm</c>. By default, when there are bytes.</summary>
    /// <returns>True if it should be written.</returns>
    function  IsDataStored: Boolean; virtual;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>Moves the cursor with arrows, Page and Home/End, and extends the selection with Shift.</summary>
    /// <remarks>
    ///   Warning: if <c>TabStop</c> is on, keys must be handled.
    ///   If arrows could not move the cursor in a hex viewer, there would be nothing to do but point with the
    ///   mouse — going to a given offset in a long file would be practically impossible.
    ///   <para>The rules follow editor conventions: ←/→ one byte, ↑/↓ one line (16 bytes),
    ///   PageUp/PageDown one screen, Home/End start and end of the line, Ctrl+Home/End start and end of the file,
    ///   Ctrl+A select all, Ctrl+C copy (<see cref="CopyAsHex"/>).</para>
    /// </remarks>
    /// <param name="AKey">Virtual key code pressed. Cleared to 0 if handled.</param>
    /// <param name="AShift">Modifier key state.</param>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure Resize; override;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;

    // IAccessibleControl: hex viewer (role only, no patterns. Binary data is large, so it is not aggregated into the UIA Value).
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

    /// <summary>Copies the selection to the clipboard as hex text.</summary>
    procedure CopyAsHex;
    // IEditTarget: read-only, so only copy and select all return true.
    /// <summary>Always False: it is a read-only viewer.</summary>
    function  CanCut: Boolean;
    /// <summary>True if there is a selection.</summary>
    function  CanCopy: Boolean;
    /// <summary>Always False: it is a read-only viewer.</summary>
    function  CanPaste: Boolean;
    /// <summary>Always False: it is a read-only viewer.</summary>
    function  CanDelete: Boolean;
    /// <summary>True if there is at least 1 byte of data.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>Does nothing (read-only).</summary>
    procedure EditCut;
    /// <summary>Calls <see cref="CopyAsHex"/>: copies the selection as hex text.</summary>
    procedure EditCopy;
    /// <summary>Does nothing (read-only).</summary>
    procedure EditPaste;
    /// <summary>Does nothing (read-only).</summary>
    procedure EditDelete;
    /// <summary>Calls <see cref="SelectAll"/>.</summary>
    procedure EditSelectAll;

    /// <summary>Selects all bytes.</summary>
    procedure SelectAll;

    /// <summary>
    ///   Binary data to show. A value put in at design time is saved with the form.
    /// </summary>
    property Data: TBytes read FData write SetData;
    /// <summary>
    ///   Selection start byte index (-1 if none)
    /// </summary>
    property SelStart: Integer read FSelStart;
    /// <summary>
    ///   Selection end byte index (-1 if none)
    /// </summary>
    property SelEnd: Integer read FSelEnd;
  published
    /// <summary>It is a tab stop by default because keys move the cursor.</summary>
    property TabStop default True;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Clipbrd,
  Vcl.Style;
{$ENDREGION}

const
  { 96DPI 기준 논리값 — Sc 로 올려 쓴다. }
  PADDING_LEFT_96 = 8;
  PADDING_TOP_96  = 4;
  SEPARATOR_GAP_96 = 12;   { 컬럼 간 간격 }

{$REGION 'THexViewer'}

constructor THexViewer.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque];
  TabStop := True;
  ScrollBarVisible := sbvBoth;
  Width := 520;
  Height := 240;

  FFontName := 'Consolas';
  FFontSize := 10;
  FSelStart := -1;
  FSelEnd := -1;
  FCharWidth := 8;
  FCharHeight := 16;
end;

procedure THexViewer.DefineProperties(AFiler: TFiler);
begin
  inherited;

  AFiler.DefineBinaryProperty('Data', ReadDataBytes, WriteDataBytes, IsDataStored);
end;

function THexViewer.IsDataStored: Boolean;
begin
  Result := Length(FData) > 0;
end;

procedure THexViewer.ReadDataBytes(AStream: TStream);
begin
  var LBytes: TBytes;
  SetLength(LBytes, AStream.Size - AStream.Position);
  if Length(LBytes) > 0 then
  begin
    AStream.ReadBuffer(LBytes[0], Length(LBytes));
  end;

  SetData(LBytes);
end;

procedure THexViewer.WriteDataBytes(AStream: TStream);
begin
  if Length(FData) > 0 then
  begin
    AStream.WriteBuffer(FData[0], Length(FData));
  end;
end;

procedure THexViewer.SetData(const AValue: TBytes);
begin
  FData := AValue;
  FSelStart := -1;
  FSelEnd := -1;
  FSelecting := False;
  UpdateMetrics;
  Invalidate;
end;

procedure THexViewer.UpdateMetrics;
begin
  FLineCount := (Length(FData) + BYTES_PER_LINE - 1) div BYTES_PER_LINE;
  if FLineCount = 0 then
    FLineCount := 1;

  var LContentW := ColAscii + (BYTES_PER_LINE * FCharWidth) + Sc(PADDING_LEFT_96) * 2;
  var LContentH := FLineCount * FCharHeight + Sc(PADDING_TOP_96) * 2;
  SetContentSize(LContentW, LContentH);
end;

procedure THexViewer.Resize;
begin
  inherited;

  UpdateMetrics;
end;

function THexViewer.ColAddr: Integer;
begin
  Result := Sc(PADDING_LEFT_96);
end;

function THexViewer.ColHex: Integer;
begin
  Result := ColAddr + (ADDR_CHARS + 2) * FCharWidth + Sc(SEPARATOR_GAP_96);
end;

function THexViewer.HexWidth: Integer;
begin
  { "XX " * 16 + 그룹 간 추가 1문자 }
  Result := (BYTES_PER_LINE * 3 + GROUP_GAP) * FCharWidth;
end;

function THexViewer.ColAscii: Integer;
begin
  Result := ColHex + HexWidth + Sc(SEPARATOR_GAP_96);
end;

function THexViewer.ByteIndexAt(AX, AY: Integer): Integer;
var
  LRow, LCol: Integer;
begin
  Result := -1;
  var LY := AY + ScrollTop - Sc(PADDING_TOP_96);
  var LX := AX + ScrollLeft;

  LRow := LY div FCharHeight;
  if (LRow < 0) or (LRow >= FLineCount) then
    Exit;

  { Hex 영역에서 바이트 인덱스 계산 }
  var LHexLeft := ColHex;
  var LAsciiLeft := ColAscii;

  if (LX >= LHexLeft) and (LX < LHexLeft + HexWidth) then
  begin
    var LRelX := LX - LHexLeft;
    { 3문자 당 1바이트 (XX + 공백), 8번째 이후 1문자 추가 간격 }
    LCol := LRelX div (FCharWidth * 3);
    if LCol >= 8 then
      LCol := (LRelX - FCharWidth * GROUP_GAP) div (FCharWidth * 3);
    LCol := Min(LCol, BYTES_PER_LINE - 1);
  end
  else
  if (LX >= LAsciiLeft) and (LX < LAsciiLeft + BYTES_PER_LINE * FCharWidth) then
  begin
    LCol := (LX - LAsciiLeft) div FCharWidth;
    LCol := Min(LCol, BYTES_PER_LINE - 1);
  end
  else
    Exit;

  Result := LRow * BYTES_PER_LINE + LCol;
  if Result >= Length(FData) then
    Result := Length(FData) - 1;
end;

{ ---- 마우스 ---- }

function THexViewer.VisibleLines: Integer;
begin
  if FCharHeight <= 0 then
  begin
    Exit(1);
  end;

  Result := Max(1, ContentRect.Height div FCharHeight);
end;

procedure THexViewer.EnsureCursorVisible;
begin
  if (FCharHeight <= 0) or (FSelEnd < 0) then
  begin
    Exit;
  end;

  var LLine := FSelEnd div BYTES_PER_LINE;
  var LTop := Sc(PADDING_TOP_96) + LLine * FCharHeight;

  if LTop < ScrollTop then
  begin
    ScrollTop := LTop;
    Exit;
  end;

  { 아래로 벗어났으면 그 줄이 <b>마지막 줄</b>이 되도록 내린다. }
  var LBottom := LTop + FCharHeight;
  if LBottom > ScrollTop + ContentRect.Height then
  begin
    ScrollTop := LBottom - ContentRect.Height;
  end;
end;

procedure THexViewer.MoveCursor(AIndex: Integer; AExtend: Boolean);
begin
  if Length(FData) = 0 then
  begin
    Exit;
  end;

  { 범위를 벗어나면 잘라 넣는다 — 끝에서 순환하지 않는다. }
  var LNew := EnsureRange(AIndex, 0, High(FData));

  FSelEnd := LNew;

  { Shift 가 아니면 앵커도 함께 옮긴다(선택 없음). }
  if not AExtend then
  begin
    FSelStart := LNew;
  end;

  EnsureCursorVisible;
  Invalidate;
end;

procedure THexViewer.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if Length(FData) = 0 then
  begin
    inherited KeyDown(AKey, AShift);
    Exit;
  end;

  var LExtend := ssShift in AShift;
  var LCtrl := ssCtrl in AShift;

  { 커서가 아직 없으면 첫 바이트에서 시작한다 — 키보드로 처음 들어왔을 때 기준이 필요하다. }
  var LCur := FSelEnd;
  if LCur < 0 then
  begin
    LCur := 0;
  end;

  case AKey of
    VK_LEFT:
    begin
      MoveCursor(LCur - 1, LExtend);
      AKey := 0;
    end;

    VK_RIGHT:
    begin
      MoveCursor(LCur + 1, LExtend);
      AKey := 0;
    end;

    VK_UP:
    begin
      MoveCursor(LCur - BYTES_PER_LINE, LExtend);
      AKey := 0;
    end;

    VK_DOWN:
    begin
      MoveCursor(LCur + BYTES_PER_LINE, LExtend);
      AKey := 0;
    end;

    VK_PRIOR:
    begin
      MoveCursor(LCur - VisibleLines * BYTES_PER_LINE, LExtend);
      AKey := 0;
    end;

    VK_NEXT:
    begin
      MoveCursor(LCur + VisibleLines * BYTES_PER_LINE, LExtend);
      AKey := 0;
    end;

    VK_HOME:
    begin
      if LCtrl then
      begin
        MoveCursor(0, LExtend);
      end
      else
      begin
        { 줄의 처음 — 16바이트 경계로 내린다. }
        MoveCursor(LCur - (LCur mod BYTES_PER_LINE), LExtend);
      end;

      AKey := 0;
    end;

    VK_END:
    begin
      if LCtrl then
      begin
        MoveCursor(High(FData), LExtend);
      end
      else
      begin
        MoveCursor(LCur - (LCur mod BYTES_PER_LINE) + BYTES_PER_LINE - 1, LExtend);
      end;

      AKey := 0;
    end;

    Ord('A'):
    begin
      if LCtrl then
      begin
        FSelStart := 0;
        FSelEnd := High(FData);
        Invalidate;
        AKey := 0;
      end;
    end;

    Ord('C'):
    begin
      if LCtrl then
      begin
        CopyAsHex;
        AKey := 0;
      end;
    end;
  end;

  inherited KeyDown(AKey, AShift);
end;

procedure THexViewer.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  inherited;

  { 없으면 화살표가 KeyDown 에 닿지 않는다 — 대화상자 관리자가 먼저 가로챈다. }
  AMessage.Result := AMessage.Result or DLGC_WANTARROWS;
end;

procedure THexViewer.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
    Exit;

  SetFocus;
  var LIdx := ByteIndexAt(AX, AY);
  if LIdx >= 0 then
  begin
    FSelStart := LIdx;
    FSelEnd := LIdx;
    FSelecting := True;
    Invalidate;
  end;
end;

procedure THexViewer.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if not FSelecting then
    Exit;

  var LIdx := ByteIndexAt(AX, AY);
  if (LIdx >= 0) and (LIdx <> FSelEnd) then
  begin
    FSelEnd := LIdx;
    Invalidate;
  end;
end;

procedure THexViewer.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  FSelecting := False;
end;

{ ---- 렌더링 ---- }

procedure THexViewer.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LBg, LText, LAddr, LHex, LAscii, LSelBg, LSelText, LSep: TColor;
  LCR: TRect;
  LFirstLine, LLastLine, I, J, LByteIdx, LLen: Integer;
  LX, LY: Integer;
  LMinSel, LMaxSel: Integer;
  LByte: Byte;
  LS: string;
begin
  { 둥근 모서리 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 네 귀퉁이에 직전 내용이 남는다
    (스타일이 Radius 를 주지 않으면 각진 사각이라 아무 일도 없다). }
  D2D.Clear(ParentBgColor);

  { 테마 색상 — 주소열/선택/구분선은 기존 부분 어휘 재사용(LogViewer::accessory·::item:selected·
    ::separator 와 같은 개념). 바이트/ASCII 본문(LText/LHex/LAscii)은 열이 촘촘히 붙어 있어
    부분을 세분화하면 오히려 혼동만 커지므로 리터럴 그대로 유지 — 무변경. }
  LBg      := Theme('bg');
  LText    := Theme('text');
  LHex     := Theme('text');
  LAscii   := Theme('accent');

  var LAccessoryStyle := ResolvedPartStyle('accessory', ssNormal);
  ResolveStyleColor(LAccessoryStyle.Fg, Theme('text.secondary'), LAddr);

  var LSelStyle := ResolvedPartStyle('item', ssSelected);
  ResolveStyleColor(LSelStyle.Bg, Theme('selection'), LSelBg);
  ResolveStyleColor(LSelStyle.Fg, Theme('selection.text'), LSelText);

  var LSepStyle := ResolvedPartStyle('separator', ssNormal);
  ResolveStyleColor(LSepStyle.BorderColor, Theme('border'), LSep);

  { 포커스가 없을 때 선택 강조를 죽인다(Windows 표준). 주의: 그대로 진하면 키보드가 지금 어디로
    가는지 알 수 없다. 지우지는 않는다 — 어디를 골랐는지는 여전히 읽혀야 한다.
    주의: 글자색까지 되돌리는 것은 반투명해진 띠 위에서 <c>selection.text</c>(보통 흰색)가
    바탕에 묻혀 <b>읽을 수 없게</b> 되기 때문이다. }
  var LSelFill: Single := 0.55;
  var LSelLine: Single := 1.0;
  var LSelHexFg := LSelText;
  var LSelAsciiFg := LSelText;
  if not Focused then
  begin
    LSelFill := 0.25;
    LSelLine := 0.45;
    LSelHexFg := LHex;
    LSelAsciiFg := LAscii;
  end;

  LCR := ContentRect;

  { 콘텐츠 배경 box — 미지정 시 기존 LBg(Theme('bg')) = 회귀 0. ResolvedStyle 은 라인
    루프 밖에서 1회만 호출(핫패스). }
  var LStyle := ResolvedStyle(ssNormal);
  StyleFillBox(ClientRect, LStyle, LBg);

  D2D.SetFont(FFontName, FFontSize);

  var LOldCharWidth := FCharWidth;
  var LOldCharHeight := FCharHeight;

  { 글꼴 메트릭 측정 }
  FCharWidth := D2D.TextWidth('0');
  if FCharWidth < 1 then
  begin
    FCharWidth := 8;
  end;

  { 세로 행 피치도 렌더와 동일한 D2D 로 측정(가로는 이미 D2D) — 격자 정렬 일관성 }
  FCharHeight := D2D.TextHeight('0') + Sc(2);
  if FCharHeight < 1 then
  begin
    FCharHeight := 16;
  end;

  { 주의: 스크롤 범위는 글자 크기로 정해지는데, 실제 크기는 그려 봐야 안다. 처음에는 어림값으로 잡혀 있어
    고배율에서는 범위가 모자라 파일 끝까지 내려가지 못한다. 잰 값이 달라졌으면 범위를 다시 낸다. }
  if (FCharWidth <> LOldCharWidth) or (FCharHeight <> LOldCharHeight) then
  begin
    UpdateMetrics;
  end;

  LLen := Length(FData);
  if LLen = 0 then
  begin
    D2D.DrawText('(empty)', Sc(PADDING_LEFT_96), Sc(PADDING_TOP_96), LAddr, 0.5);

    { 빈 데이터에서도 포커스는 표시한다 — 탭이 어디까지 왔는지는 내용과 무관하다. }
    if Focused then
    begin
      D2D.DrawRect(ClientRect, Theme('border.focus'), 1.0, Sc(1.5));
    end;

    PaintScrollBars(D2D);
    Exit;
  end;

  { 가시 범위 }
  LFirstLine := ScrollTop div FCharHeight;
  LLastLine := (ScrollTop + LCR.Height) div FCharHeight + 1;
  if LFirstLine < 0 then
  begin
    LFirstLine := 0;
  end;

  if LLastLine >= FLineCount then
  begin
    LLastLine := FLineCount - 1;
  end;

  { 선택 범위 정규화 }
  if (FSelStart >= 0) and (FSelEnd >= 0) then
  begin
    LMinSel := Min(FSelStart, FSelEnd);
    LMaxSel := Max(FSelStart, FSelEnd);
  end
  else
  begin
    LMinSel := -1;
    LMaxSel := -1;
  end;

  { 구분선 }
  var LSepX1 := ColHex - Sc(SEPARATOR_GAP_96) div 2 - ScrollLeft;
  var LSepX2 := ColAscii - Sc(SEPARATOR_GAP_96) div 2 - ScrollLeft;
  D2D.DrawLine(LSepX1, LCR.Top, LSepX1, LCR.Bottom, LSep, 0.3, 1);
  D2D.DrawLine(LSepX2, LCR.Top, LSepX2, LCR.Bottom, LSep, 0.3, 1);

  { 행 렌더링 }
  for I := LFirstLine to LLastLine do
  begin
    LY := Sc(PADDING_TOP_96) + I * FCharHeight - ScrollTop;
    LByteIdx := I * BYTES_PER_LINE;

    { 주소 }
    LS := IntToHex(LByteIdx, ADDR_CHARS);
    LX := ColAddr - ScrollLeft;
    D2D.DrawText(LS, LX, LY, LAddr, 0.6);

    { 이 행에서 선택된 바이트의 열(J) 범위 — 알파 채움만으로는 좁은 2문자 셀에서
      대비가 약해 잘 안 보인다는 지적(리뷰)에 따라, 행 단위로 테두리를 <b>불투명</b>하게
      둘러 선택 블록의 경계를 뚜렷하게 만든다(채움은 그대로 두어 내부도 은은하게 칠한다). }
    var LRowLastByte := Min(BYTES_PER_LINE - 1, LLen - 1 - LByteIdx);
    var LRowSelJFirst := -1;
    var LRowSelJLast := -1;
    if LRowLastByte >= 0 then
    begin
      var LRowFirstSelJ := LMinSel - LByteIdx;
      var LRowLastSelJ := LMaxSel - LByteIdx;
      if LRowFirstSelJ < 0 then
        LRowFirstSelJ := 0;
      if LRowLastSelJ > LRowLastByte then
        LRowLastSelJ := LRowLastByte;

      if LRowFirstSelJ <= LRowLastSelJ then
      begin
        LRowSelJFirst := LRowFirstSelJ;
        LRowSelJLast := LRowLastSelJ;
      end;
    end;

    { Hex }
    LX := ColHex - ScrollLeft;
    for J := 0 to BYTES_PER_LINE - 1 do
    begin
      if LByteIdx + J >= LLen then
      begin
        Break;
      end;

      var LCurIdx := LByteIdx + J;
      LByte := FData[LCurIdx];
      LS := IntToHex(LByte, 2);

      var LCellX := LX + J * FCharWidth * 3;
      if J >= 8 then
        LCellX := LCellX + FCharWidth * GROUP_GAP;

      { 선택 하이라이트 — 다음 바이트도 선택돼 있으면 <b>바이트 사이 공백까지</b> 칠해
        하나의 띠로 보이게 한다. 2문자 폭만 칠하면 연속 선택이 낱개 블록으로 끊겨 보인다.
        단 8바이트 그룹 경계(J=7)는 간격이 넓어 그대로 끊는다. }
      if (LCurIdx >= LMinSel) and (LCurIdx <= LMaxSel) then
      begin
        var LHighW := FCharWidth * 2;
        if (J <> 7) and (J < BYTES_PER_LINE - 1) and (LCurIdx + 1 <= LMaxSel) then
        begin
          LHighW := FCharWidth * 3;
        end;

        var LHighRect := Rect(LCellX, LY, LCellX + LHighW, LY + FCharHeight);
        D2D.FillRect(LHighRect, LSelBg, LSelFill);
        D2D.DrawText(LS, LCellX, LY, LSelHexFg);
      end
      else
        D2D.DrawText(LS, LCellX, LY, LHex);
    end;

    { Hex 열 선택 블록 테두리 — 채움과 별개로 불투명 선을 둘러 배경과 뒤섞이지 않게 한다. }
    if LRowSelJFirst >= 0 then
    begin
      var LBorderLeft := LX + LRowSelJFirst * FCharWidth * 3;
      if LRowSelJFirst >= 8 then
        LBorderLeft := LBorderLeft + FCharWidth * GROUP_GAP;

      var LBorderRight := LX + LRowSelJLast * FCharWidth * 3 + FCharWidth * 2;
      if LRowSelJLast >= 8 then
        LBorderRight := LBorderRight + FCharWidth * GROUP_GAP;

      D2D.DrawRect(Rect(LBorderLeft, LY, LBorderRight, LY + FCharHeight), LSelBg, LSelLine);
    end;

    { ASCII }
    LX := ColAscii - ScrollLeft;
    for J := 0 to BYTES_PER_LINE - 1 do
    begin
      if LByteIdx + J >= LLen then
      begin
        Break;
      end;

      var LCurIdx := LByteIdx + J;
      LByte := FData[LCurIdx];

      if (LByte >= 32) and (LByte < 127) then
        LS := Char(LByte)
      else
        LS := '.';

      var LCellX := LX + J * FCharWidth;

      if (LCurIdx >= LMinSel) and (LCurIdx <= LMaxSel) then
      begin
        var LHighRect := Rect(LCellX, LY, LCellX + FCharWidth, LY + FCharHeight);
        D2D.FillRect(LHighRect, LSelBg, LSelFill);
        D2D.DrawText(LS, LCellX, LY, LSelAsciiFg);
      end
      else
        D2D.DrawText(LS, LCellX, LY, LAscii, 0.8);
    end;

    { ASCII 열 선택 블록 테두리 }
    if LRowSelJFirst >= 0 then
    begin
      var LBorderLeft := LX + LRowSelJFirst * FCharWidth;
      var LBorderRight := LX + (LRowSelJLast + 1) * FCharWidth;

      D2D.DrawRect(Rect(LBorderLeft, LY, LBorderRight, LY + FCharHeight), LSelBg, LSelLine);
    end;
  end;

  { 포커스 링 — 바이트 커서를 두를 자리가 마땅치 않은 문서형 뷰어라 <b>테두리</b>로 알린다.
    주의: 없으면 탭으로 들어와도 화면이 전혀 달라지지 않아 키가 어디로 가는지 알 수 없다. }
  if Focused then
  begin
    D2D.DrawRect(ClientRect, Theme('border.focus'), 1.0, Sc(1.5));
  end;

  PaintScrollBars(D2D);
end;

procedure THexViewer.ThemeChanged;
begin
  inherited;

  Invalidate;
end;

{ ---- 클립보드 ---- }

procedure THexViewer.SelectAll;
begin
  if Length(FData) > 0 then
  begin
    FSelStart := 0;
    FSelEnd := Length(FData) - 1;
    Invalidate;
  end;
end;

procedure THexViewer.CopyAsHex;
var
  LSB: TStringBuilder;
  LMin, LMax: Integer;
begin
  if (FSelStart < 0) or (FSelEnd < 0) then
    Exit;

  LMin := Min(FSelStart, FSelEnd);
  LMax := Max(FSelStart, FSelEnd);

  LSB := TStringBuilder.Create((LMax - LMin + 1) * 3);
  try
    for var I := LMin to LMax do
    begin
      if I > LMin then
        LSB.Append(' ');
      LSB.Append(IntToHex(FData[I], 2));
    end;
    Clipboard.AsText := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function THexViewer.UIARole: TUIARole;
begin
  Result := urText;
end;

function THexViewer.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

/// <summary>
///   UIA Value — <b>현재 화면에 보이는 행만</b> 의 hex 덤프를 반환한다.
/// </summary>
/// <remarks>
///   데이터 전체를 문자열화하지 않는다: 1MB 파일이면 hex 덤프가 수 MB 문자열이 되고, UIA 는
///   이 값을 요청할 때마다 그 비용을 다시 치른다. UIA 규약상으로도 Value 는 "지금 표시된 내용"이
///   자연스럽다 — 화면 밖 데이터는 Scroll 패턴(<c>upScroll</c>)으로 이동해 읽는다.
/// </remarks>
function THexViewer.UIAValue: string;
begin
  Result := '';

  var LLen := Length(FData);
  if (LLen = 0) or (FCharHeight <= 0) then
  begin
    Exit;
  end;

  // 가시 범위 — 렌더(Paint)와 동일한 산식.
  var LFirstLine := Max(0, ScrollTop div FCharHeight);
  var LLastLine := Min(FLineCount - 1, (ScrollTop + ContentRect.Height) div FCharHeight + 1);

  var LSB := TStringBuilder.Create;
  try
    for var I := LFirstLine to LLastLine do
    begin
      var LByteIdx := I * BYTES_PER_LINE;
      if LByteIdx >= LLen then
      begin
        Break;
      end;

      LSB.Append(IntToHex(LByteIdx, ADDR_CHARS));
      LSB.Append('  ');

      // hex
      for var J := 0 to BYTES_PER_LINE - 1 do
      begin
        if LByteIdx + J >= LLen then
        begin
          LSB.Append('   ');
          Continue;
        end;

        LSB.Append(IntToHex(FData[LByteIdx + J], 2));
        LSB.Append(' ');
      end;

      LSB.Append(' ');

      // ascii
      for var J := 0 to BYTES_PER_LINE - 1 do
      begin
        if LByteIdx + J >= LLen then
        begin
          Break;
        end;

        var LByte := FData[LByteIdx + J];
        if (LByte >= 32) and (LByte < 127) then
        begin
          LSB.Append(Char(LByte));
        end
        else
        begin
          LSB.Append('.');
        end;
      end;

      LSB.AppendLine;
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function THexViewer.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue, upScroll];
end;

function THexViewer.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure THexViewer.UIAInvoke;
begin
  // Invoke 패턴 미지원(no-op).
end;

function THexViewer.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure THexViewer.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function THexViewer.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure THexViewer.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원(no-op).
end;

function THexViewer.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure THexViewer.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure THexViewer.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure THexViewer.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function THexViewer.UIASelected: Boolean;
begin
  Result := False;
end;

procedure THexViewer.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure THexViewer.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function THexViewer.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure THexViewer.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function THexViewer.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure THexViewer.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}


{$REGION 'THexViewer (IEditTarget)'}
function THexViewer.CanCut: Boolean;
begin
  { 읽기 전용 — 잘라낼 수 없다. }
  Result := False;
end;

function THexViewer.CanCopy: Boolean;
begin
  Result := (FSelStart >= 0) and (FSelEnd >= 0);
end;

function THexViewer.CanPaste: Boolean;
begin
  Result := False;
end;

function THexViewer.CanDelete: Boolean;
begin
  Result := False;
end;

function THexViewer.CanSelectAll: Boolean;
begin
  Result := Length(FData) > 0;
end;

procedure THexViewer.EditCut;
begin
  { 읽기 전용 — 아무 일도 하지 않는다(CanCut 이 이미 False 다). }
end;

procedure THexViewer.EditCopy;
begin
  CopyAsHex;
end;

procedure THexViewer.EditPaste;
begin
  { 읽기 전용. }
end;

procedure THexViewer.EditDelete;
begin
  { 읽기 전용. }
end;

procedure THexViewer.EditSelectAll;
begin
  SelectAll;
end;
{$ENDREGION}

end.
