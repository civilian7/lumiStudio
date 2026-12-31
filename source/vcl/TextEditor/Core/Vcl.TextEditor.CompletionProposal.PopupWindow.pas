unit Vcl.TextEditor.CompletionProposal.PopupWindow;

interface

uses
  Winapi.Messages, Winapi.Windows, System.Classes, System.Types, Vcl.WinControls, Vcl.WinForms, Vcl.Graphics, Vcl.TextEditor.CompletionProposal,
  Vcl.TextEditor.Lines, Vcl.TextEditor.PopupWindow, Vcl.TextEditor.Types, Vcl.TextEditor.Utils,
  Vcl.Direct2D,   { TD2DCanvas: this popup is also drawn with D2D (see the FD2D comment below) }
  Vcl.ScrollBarRenderer;   { TScrollBarState: the result type of ScrollBarState, so it must be in the interface section }

type
  TTextEditorValidateEvent = procedure(ASender: TObject; const AEndToken: Char) of object;

  TTextEditorCompletionProposalPopupWindow = class(TTextEditorPopupWindow)
  strict private
    { Warning: where the GDI buffer was removed. It used to draw on a TBitmap canvas with <c>Canvas.TextOut</c>
      and copy the whole thing, but GDI cannot draw color emoji, and characters missing from the code font
      come out as tofu (□): every emoji candidate invoked with <c>:</c> looked broken. Measuring must use the same
      canvas so that it matches the drawn width. }
    FD2D: TD2DCanvas;
    { Font size (pt) put in by SyncFont: the same size must be used when switching briefly to the emoji font. }
    FFontSizePt: Single;
    FCaseSensitive: Boolean;
    FCodeInsight: Boolean;
    FCompletionProposal: TTextEditorCompletionProposal;
    FCurrentString: string;
    FFiltered: Boolean;
    FFormWidth: Integer;
    FItemDescriptionWidth: Integer;
    { Width of the third column (Detail): fitted to the longest one, the same way as the description column. }
    FItemDetailWidth: Integer;
    FItemHeight: Integer;
    FItemIndexArray: array of Integer;
    FItemWidth: Integer;
    FKindWidth: Integer;  // width of the right-hand kind tag column (keyword/table/column/snippet)
    FItems: TTextEditorCompletionProposalItems;
    FLines: TTextEditorLines;
    FMargin: Integer;
    FOnValidate: TTextEditorValidateEvent;
    FSelectedLine: Integer;
    FShowDescription: Boolean;
    FTopLine: Integer;
    FValueSet: Boolean;
    { Two-line layout: see the comment of TCompletionProposalOptions.TwoLine. }
    FTwoLine: Boolean;
    FSpaceInWord: Boolean;
    FMatchAnywhere: Boolean;
    FMatchWordParts: Boolean;
    { The x where text starts in the two-line layout. Drawing and width calculation must see the same value. }
    FTwoLineTextX: Integer;
    { Margin unit of the two-line layout: the width of one character. Taken from the font to avoid hard-coded pixels. }
    FTwoLinePad: Integer;
    function GetItemHeight: Integer;
    procedure ActivateDropShadow(const AHandle: THandle);
    procedure AddKeyHandlers;
    procedure ApplyScrollBarTheme;
    procedure EditorKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure EditorKeyPress(const ASender: TObject; var AKey: Char);
    procedure HandleDblClick(ASender: TObject);
    procedure HandleOnValidate(ASender: TObject; const AEndToken: Char);
    procedure MoveSelectedLine(const ALineCount: Integer);
    procedure RemoveKeyHandlers;
    { Moves the completion popup font set by the editor to the D2D canvas: measuring and drawing use the same values. }
    procedure SyncFont;
    procedure SetCurrentString(const AValue: string);
    procedure SetTopLine(const AValue: Integer);
    procedure UpdateScrollBar;
    /// <summary>Scroll bar track width (px, DPI scaled). Shape values come from TScrollBarMetrics shared with
    ///   the platform.</summary>
    function  ScrollBarWidth: Integer;
    /// <summary>Scroll bar thumb rectangle. Paint and hit test must use the same geometry or clicks miss, so it
    ///   is computed in one place only. An empty rectangle if no scrolling is needed.</summary>
    function  ScrollThumbRect: TRect;
    /// <summary>State snapshot passed to the common scroll bar renderer. Drawing and hit testing see the same
    ///   values.</summary>
    function  ScrollBarState: TScrollBarState;
    procedure WMVScroll(var AMessage: TWMScroll); message WM_VSCROLL;
  protected
    procedure Paint; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function GetCurrentInput: string;
    procedure Assign(ASource: TPersistent); override;
    procedure Execute(const ACurrentString: string; const APoint: TPoint; const AOptions: TCompletionProposalOptions);
    procedure MouseWheel(AShift: TShiftState; AWheelDelta: Integer);
    property CodeInsight: Boolean read FCodeInsight write FCodeInsight;
    property CurrentString: string read FCurrentString write SetCurrentString;
    // Filtering of this invocation: cpoFiltered by default, and the host can flip it in an event.
    //   Warning: it must be set before Execute: filtering runs once the moment CurrentString is put in.
    property Filtered: Boolean read FFiltered write FFiltered;
    // Two-line layout. Set before Execute: the row height and window size are decided by this value.
    property TwoLine: Boolean read FTwoLine write FTwoLine;
    /// <summary>Takes a space as a filtering character (Space does not confirm):
/// TCompletionProposalOptions.SpaceInWord.</summary>
    property SpaceInWord: Boolean read FSpaceInWord write FSpaceInWord;
    /// <summary>Filters by containment: TCompletionProposalOptions.MatchAnywhere.</summary>
    property MatchAnywhere: Boolean read FMatchAnywhere write FMatchAnywhere;
    /// <summary>Also filters by the start of word parts: TCompletionProposalOptions.MatchWordParts.</summary>
    property MatchWordParts: Boolean read FMatchWordParts write FMatchWordParts;
    property Items: TTextEditorCompletionProposalItems read FItems write FItems;
    property Lines: TTextEditorLines read FLines write FLines;
    property OnValidate: TTextEditorValidateEvent read FOnValidate write FOnValidate;
    property ShowDescription: Boolean read FShowDescription write FShowDescription;
    property TopLine: Integer read FTopLine write SetTopLine;
  end;

implementation

uses
  System.Character, System.Generics.Defaults, System.Math, System.SysUtils, System.UITypes, Winapi.UxTheme, Vcl.TextEditor, Vcl.TextEditor.CompletionProposal.Snippets,
  Vcl.ScrollController, Vcl.TextEditor.Symbols, Vcl.TextEditor.Consts, Vcl.TextEditor.Highlighter, Vcl.TextEditor.KeyCommands,
  Vcl.TextEditor.PaintHelper;

constructor TTextEditorCompletionProposalPopupWindow.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FCaseSensitive := False;
  FFiltered := False;
  FItemHeight := 0;
  FBorderColor := (Owner as TCustomTextEditor).Colors.CompletionProposalBorder;
  FMargin := 2;
  FValueSet := False;
  Visible := False;

  AddKeyHandlers;

  FItems := TTextEditorCompletionProposalItems.Create;

  FD2D := TD2DCanvas.Create;

  OnValidate := HandleOnValidate;
  OnDblClick := HandleDblClick;
end;

destructor TTextEditorCompletionProposalPopupWindow.Destroy;
begin
  RemoveKeyHandlers;

  FD2D.Free;

  SetLength(FItemIndexArray, 0);
  FItems.Free;

  inherited Destroy;
end;

procedure TTextEditorCompletionProposalPopupWindow.Assign(ASource: TPersistent);
begin
  if Assigned(ASource) and (ASource is TTextEditorCompletionProposal) then
  begin
    FCompletionProposal := ASource as TTextEditorCompletionProposal;

    with FCompletionProposal do
    begin
      Self.FCaseSensitive := cpoCaseSensitive in Options;
      Self.FFiltered := cpoFiltered in Options;
      Self.FFormWidth := Width;
      Self.Font.Assign(Font);
      Self.Constraints.Assign(Constraints);
    end
  end
  else
    inherited Assign(ASource);
end;

procedure TTextEditorCompletionProposalPopupWindow.AddKeyHandlers;
var
  LTextEditor: TCustomTextEditor;
begin
  if Assigned(Owner) then
  begin
    LTextEditor := Owner as TCustomTextEditor;
  end
  else
  begin
    LTextEditor := nil;
  end;

  if Assigned(LTextEditor) then
  begin
    LTextEditor.AddKeyPressHandler(EditorKeyPress);
    LTextEditor.AddKeyDownHandler(EditorKeyDown);
  end;
end;

procedure TTextEditorCompletionProposalPopupWindow.RemoveKeyHandlers;
var
  LTextEditor: TCustomTextEditor;
begin
  if Assigned(Owner) then
  begin
    LTextEditor := Owner as TCustomTextEditor;
  end
  else
  begin
    LTextEditor := nil;
  end;

  if Assigned(LTextEditor) then
  begin
    LTextEditor.RemoveKeyPressHandler(EditorKeyPress);
    LTextEditor.RemoveKeyDownHandler(EditorKeyDown);

    if not (csDestroying in ComponentState) then
      LTextEditor.SetFocus;
  end;
end;

procedure TTextEditorCompletionProposalPopupWindow.ActivateDropShadow(const AHandle: THandle);

  function IsXP: Boolean;
  begin
    Result := (Win32Platform = VER_PLATFORM_WIN32_NT) and CheckWin32Version(5, 1);
  end;

const
  SPI_SETDROPSHADOW = $1025;
  CS_DROPSHADOW = $00020000;
var
  LParam: Boolean;
  LClassLong: UInt64;
begin
  LParam := True;

  if IsXP and SystemParametersInfo(SPI_SETDROPSHADOW, 0, @LParam, 0) then
  begin
    LClassLong := GetClassLong(AHandle, GCL_STYLE);

    { 주의: <b>이미 켜져 있으면 손대지 않는다.</b> 이것은 <u>클래스</u> 스타일이라 한 번만 바꾸면
      되는데, 예전에는 팝업을 띄울 때마다 다시 세우고 <c>CM_RECREATEWND</c> 로 <b>창을 새로
      만들었다</b>. 창을 다시 만들면 <b>지난번 자리</b>로 잠깐 떴다가 그 뒤 Show 가 옮기므로,
      팝업이 「떴다가 옆으로 미끄러지는」 것처럼 보인다(사용자 신고 2026-09-10). }
    if LClassLong and CS_DROPSHADOW <> 0 then
    begin
      Exit;
    end;

    LClassLong := LClassLong or CS_DROPSHADOW;

    if SetClassLong(AHandle, GCL_STYLE, LClassLong) <> 0 then
      SendMessage(AHandle, CM_RECREATEWND, 0, 0);
  end;
end;

procedure TTextEditorCompletionProposalPopupWindow.ApplyScrollBarTheme;
var
  LBg: TColor;
  LRgb: Longint;
  LLum: Integer;
  LDark: Boolean;
begin
  if not HandleAllocated then
    Exit;

  if not Assigned(Owner) then
    Exit;

  // 완성 제안 배경색 휘도(대략적인 ITU-R BT.601 가중치)로 다크/라이트 판정.
  LBg := (Owner as TCustomTextEditor).Colors.CompletionProposalBackground;
  LRgb := ColorToRGB(LBg);
  LLum := (GetRValue(LRgb) * 299 + GetGValue(LRgb) * 587 + GetBValue(LRgb) * 114) div 1000;
  LDark := LLum < 128;

  // DarkMode_Explorer 테마는 Win10 1809+ 에서 비클라이언트 스크롤바를 어둡게 렌더한다.
  // 미지원 OS 에서는 무시(no-op) — SetWindowTheme 실패는 안전하게 흘려보낸다.
  if LDark then
    SetWindowTheme(Handle, 'DarkMode_Explorer', nil)
  else
    SetWindowTheme(Handle, 'Explorer', nil);
end;

function TTextEditorCompletionProposalPopupWindow.GetItemHeight: Integer;
var
  LTextEditor: TCustomTextEditor;
begin
  if Assigned(Owner) then
  begin
    LTextEditor := Owner as TCustomTextEditor;
  end
  else
  begin
    LTextEditor := nil;
  end;

  if Assigned(LTextEditor) then
  begin
    SyncFont;

    { 두 줄 배치는 <b>글자 두 줄 + 여백</b>이 들어가야 한다. 글리프는 이 높이에 맞춰 커진다. }
    if FTwoLine then
    begin
      Exit(Round(FD2D.TextHeight('X') * 2.9));
    end;

    // 글자 높이 + 50% — 행이 너무 빽빽하지 않게 상하 여백 확보(텍스트는 Paint 에서 수직 중앙).
    Result := Round(FD2D.TextHeight('X') * 1.5);
  end
  else
    Result := 0;
end;

procedure TTextEditorCompletionProposalPopupWindow.EditorKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState); //FI:O804 Method parameter is declared but never used
var
  LTextEditor: TCustomTextEditor;
  LTextPosition: TTextEditorTextPosition;
  LChar: Char;
begin
  if Assigned(Owner) then
  begin
    LTextEditor := Owner as TCustomTextEditor;
  end
  else
  begin
    LTextEditor := nil;
  end;

  case AKey of
    vkReturn, vkTab:
      begin
        AKey := 0;
        if Assigned(FOnValidate) then
          FOnValidate(Self, TControlCharacters.Null);

        // 주의: 넣는 동안 편집기가 이 팝업을 해제할 수 있다 — 그 뒤로는 Self 를 만지지 않는다(아래 Invalidate 포함).
        Exit;
      end;
    vkEscape:
      Hide;
    vkLeft:
      if FCurrentString.Length > 0 then
      begin
        CurrentString := Copy(FCurrentString, 1, FCurrentString.Length - 1);

        if Assigned(LTextEditor) then
          LTextEditor.CommandProcessor(TKeyCommands.Left, TControlCharacters.Null, nil);
      end
      else
      begin
        if Assigned(LTextEditor) then
          LTextEditor.CommandProcessor(TKeyCommands.Left, TControlCharacters.Null, nil);

        Hide;
      end;
    vkRight:
      if Assigned(LTextEditor) then
      begin
        LTextPosition := LTextEditor.TextPosition;
        // 주의: IfThen 으로 줄이지 않는다 — 조건이 FLines[...][...] 인덱싱의 가드다.
        if LTextPosition.Char <= FLines[LTextPosition.Line].Length then
        begin
          LChar := FLines[LTextPosition.Line][LTextPosition.Char];
        end
        else
        begin
          LChar := TCharacters.Space;
        end;

        if LTextEditor.IsWordBreakChar(LChar) then
          Hide
        else
          CurrentString := FCurrentString + LChar;

        LTextEditor.CommandProcessor(TKeyCommands.Right, TControlCharacters.Null, nil);
      end;
    vkPrior:
      MoveSelectedLine(-FCompletionProposal.VisibleLines);
    vkNext:
      MoveSelectedLine(FCompletionProposal.VisibleLines);
    vkEnd:
      TopLine := Length(FItemIndexArray) - 1;
    vkHome:
      TopLine := 0;
    vkUp:
      if ssCtrl in AShift then
        FSelectedLine := 0
      else
        MoveSelectedLine(-1);
    vkDown:
      if ssCtrl in AShift then
        FSelectedLine := Length(FItemIndexArray) - 1
      else
        MoveSelectedLine(1);
    vkBack:
      if AShift = [] then
      begin
        if FCurrentString.Length > 0 then
        begin
          CurrentString := Copy(FCurrentString, 1, FCurrentString.Length - 1);

          if Assigned(LTextEditor) then
            LTextEditor.CommandProcessor(TKeyCommands.Backspace, TControlCharacters.Null, nil);
        end
        else
        begin
          if Assigned(LTextEditor) then
            LTextEditor.CommandProcessor(TKeyCommands.Backspace, TControlCharacters.Null, nil);

          Hide;
        end;
      end;
  end;

  AKey := 0;

  Invalidate;
end;

procedure TTextEditorCompletionProposalPopupWindow.EditorKeyPress(const ASender: TObject; var AKey: Char); //FI:O804 Method parameter is declared but never used
begin
  case AKey of
    TControlCharacters.CarriageReturn, TControlCharacters.Tab:
      Hide;
    TCharacters.Space .. High(Char):
      begin
        if not CodeInsight then
        begin
          if not (cpoAutoInvoke in FCompletionProposal.Options) and not FSpaceInWord then
            if (Owner as TCustomTextEditor).IsWordBreakChar(AKey) and Assigned(FOnValidate) then
              if AKey = TCharacters.Space then
                FOnValidate(Self, TControlCharacters.Null);

          CurrentString := FCurrentString + AKey;
        end;

        if (cpoAutoInvoke in FCompletionProposal.Options) and (Length(FItemIndexArray) = 0) or
          (Pos(AKey, FCompletionProposal.CloseChars) <> 0) then
          Hide
        else
        if Assigned(OnKeyPress) and not CodeInsight then
          OnKeyPress(Self, AKey);
      end;
    TControlCharacters.Backspace:
      if not CodeInsight then
      with Owner as TCustomTextEditor do
        CommandProcessor(TKeyCommands.Char, AKey, nil);
  end;

  Invalidate;
end;

// 완성 항목 종류 → 우측에 표시할 짧은 태그.
function CompletionKindTag(const AKind: TTextEditorCompletionItemKind): string;
begin
  case AKind of
    cikKeyword:
      Result := 'keyword';
    cikFunction:
      Result := 'function';
    cikTable:
      Result := 'table';
    cikColumn:
      Result := 'column';
    cikSnippet:
      Result := 'snippet';
    cikEmoji:
      Result := 'emoji';
  else
    Result := '';
  end;
end;

// 종류별 식별 색(중간 톤 — 다크/라이트 양쪽에서 가독). RGB() 는 COLORREF=TColor 호환.
function CompletionKindColor(const AKind: TTextEditorCompletionItemKind): TColor;
begin
  case AKind of
    cikKeyword:
      Result := RGB(86, 156, 214);   // 파랑
    cikFunction:
      Result := RGB(197, 134, 192);  // 보라
    cikTable:
      Result := RGB(106, 184, 116);  // 초록
    cikColumn:
      Result := RGB(78, 188, 196);   // 청록
    cikSnippet:
      Result := RGB(218, 160, 78);   // 호박
    cikEmoji:
      Result := RGB(214, 134, 106);  // 살구
  else
    Result := TColors.Gray;
  end;
end;

procedure TTextEditorCompletionProposalPopupWindow.SyncFont;
var
  LTextEditor: TCustomTextEditor;
begin
  if Assigned(Owner) then
  begin
    LTextEditor := Owner as TCustomTextEditor;
  end
  else
  begin
    LTextEditor := nil;
  end;

  if not Assigned(LTextEditor) then
  begin
    Exit;
  end;

  var LFont := LTextEditor.Fonts.CompletionProposal;

  { 주의: 크기는 pt 그대로 넘긴다 — SetFont 가 DPI 를 먹인다. 여기서 또 곱하면 두 배가 된다. }
  { 주의: 배율은 <b>편집기의</b> 것을 쓴다 — 이 창은 부모 없이 떠서 제 CurrentPPI 를 믿을 수 없고,
    캔버스 기본값(주 모니터)으로 두면 다른 배율의 모니터에서 글자와 칸이 어긋난다. }
  FD2D.PPI := LTextEditor.CurrentPPI;
  FFontSizePt := LFont.Size;
  FD2D.SetFont(LFont.Name, LFont.Size, fsBold in LFont.Style, fsItalic in LFont.Style);
end;

procedure TTextEditorCompletionProposalPopupWindow.Paint;
var
  LTextEditor: TCustomTextEditor;
  LItem: TTextEditorCompletionProposalItem;
  LText, LTemp, LDescription: string;
  LPosition, LWidth: Integer;

  { 글리프를 <b>칸 가운데에 크게</b> 그린다 — 두 줄 배치의 첫 칸이다. }
  procedure DrawGlyphCell(const ACell: TRect; const AText: string; const AColor: TColor);
  begin
    if AText = '' then
    begin
      Exit;
    end;

    { 주의: 칸 높이의 60% 를 글자 크기로 삼는다 — pt 로 주므로 DPI 는 캔버스가 먹인다.
      주의: 이모지는 언제나 이모지 글꼴이다(대체에 맡기면 키캡이 갈라진다). }
    var LFamily := EMOJI_FONT;

    if not SymbolNeedsEmojiFont(AText) then
    begin
      LFamily := 'Segoe UI';
    end;

    FD2D.SetFont(LFamily, FFontSizePt * 1.7);
    try
      var LX := ACell.Left + (ACell.Width - FD2D.TextWidth(AText)) div 2;
      var LY := ACell.Top + (ACell.Height - FD2D.TextHeight(AText)) div 2;

      FD2D.DrawText(AText, LX, LY, AColor);
    finally
      SyncFont;
    end;
  end;

  { 한 줄 안에서 글자를 <b>세로 가운데</b>에 그린다 — 줄 사각형을 그대로 넘기면 캔버스가
    가운데를 맞춰 주므로, 예전처럼 상단 여백을 손으로 계산할 필요가 없다. }
  procedure DrawRowText(const ARow: TRect; const AX: Integer; const AText: string;
    const AColor: TColor; const AUnderline: Boolean);
  begin
    if AText = '' then
    begin
      Exit;
    end;

    { 주의: <b>이모지는 이모지 글꼴로 직접 그린다.</b> 대체에 맡기면 키캡(1️⃣)처럼 <b>바탕 글자가
      코드 글꼴에 있는</b> 조합이 갈라진다 — 자세한 것은 SymbolNeedsEmojiFont 주석 참조.
      주의: 그리고 <b>되돌려 놓는다</b>: 이 캔버스는 다음 칸도 그리므로 글꼴이 남으면 본문까지 바뀐다. }
    var LEmoji := SymbolNeedsEmojiFont(AText);

    if LEmoji then
    begin
      FD2D.SetFont(EMOJI_FONT, FFontSizePt);
    end;

    try
      FD2D.DrawTextRect(Rect(AX, ARow.Top, ARow.Right, ARow.Bottom), AText, taLeftJustify,
        AColor, 1.0, 0, False, AUnderline);
    finally
      if LEmoji then
      begin
        SyncFont;
      end;
    end;
  end;

begin
  if Assigned(Owner) then
  begin
    LTextEditor := Owner as TCustomTextEditor;
  end
  else
  begin
    LTextEditor := nil;
  end;

  if not Assigned(LTextEditor) then
  begin
    Exit;
  end;

  { 주의: <b>D2D 로 그린다</b> — 필드 주석 참조. 열지 못하면 아무것도 그리지 않고 물러난다:
    반쯤 그린 화면을 남기는 것보다 다음 페인트를 기다리는 편이 낫다. }
  if not FD2D.BeginDraw(Canvas, ClientRect) then
  begin
    Exit;
  end;

  try
    SyncFont;

    FD2D.FillRect(ClientRect, LTextEditor.Colors.CompletionProposalBackground);

    for var LIndex := 0 to Min(FCompletionProposal.VisibleLines, Length(FItemIndexArray) - 1) do
    begin
      if LIndex + TopLine >= Length(FItemIndexArray) then
      begin
        Break;
      end;

      var LRow := Rect(0, FItemHeight * LIndex, ClientWidth, FItemHeight * (LIndex + 1));
      var LColor := LTextEditor.Colors.CompletionProposalForeground;

      if (LIndex + TopLine = FSelectedLine) and not CodeInsight then
      begin
        FD2D.FillRect(LRow, LTextEditor.Colors.CompletionProposalSelectedBackground);

        LColor := LTextEditor.Colors.CompletionProposalSelectedText;
      end;

      LItem := FItems[FItemIndexArray[TopLine + LIndex]];
      LText := LItem.Keyword;
      LDescription := LItem.Description;

      { 주의: <b>두 줄 배치</b> — 글리프를 크게 두고 이름·설명을 위아래로 나눈다. 이모지처럼
        <b>글자 자체가 그림</b>인 목록은 작게 그리면 무엇인지 분간이 안 된다(사용자 제안). }
      if FTwoLine then
      begin
        DrawGlyphCell(Rect(LRow.Left + FTwoLinePad, LRow.Top,
          LRow.Left + FTwoLinePad + FItemWidth, LRow.Bottom), LText, LColor);

        var LTextX := FTwoLineTextX;
        var LHalf := LRow.Top + LRow.Height div 2;

        DrawRowText(Rect(LRow.Left, LRow.Top, LRow.Right, LHalf), LTextX, LDescription, LColor, False);

        { 아래 줄(검색어)은 <b>흐리게</b> — 이름이 먼저 읽혀야 한다. }
        DrawRowText(Rect(LRow.Left, LHalf, LRow.Right, LRow.Bottom), LTextX, LItem.Detail,
          MiddleColor(LColor, LTextEditor.Colors.CompletionProposalBackground), False);

        if FKindWidth > 0 then
        begin
          var LTag := CompletionKindTag(LItem.Kind);

          if LTag <> '' then
          begin
            DrawRowText(LRow, ClientWidth - ScrollBarWidth - FKindWidth + FTwoLinePad, LTag,
              CompletionKindColor(LItem.Kind), False);
          end;
        end;

        Continue;
      end;

      if FCaseSensitive then
      begin
        LPosition := Pos(FCurrentString, LText);
      end
      else
      begin
        LPosition := Pos(AnsiUpperCase(FCurrentString), AnsiUpperCase(LText));
      end;

      { 친 글자와 겹치는 자리에 밑줄을 그어 어디가 맞았는지 보인다. }
      if LPosition > 0 then
      begin
        LWidth := 0;

        if LPosition > 1 then
        begin
          LTemp := Copy(LText, 1, LPosition - 1);
          DrawRowText(LRow, FMargin, LTemp, LColor, False);
          Inc(LWidth, FD2D.TextWidth(LTemp));
        end;

        LTemp := Copy(LText, LPosition, FCurrentString.Length);
        DrawRowText(LRow, FMargin + LWidth, LTemp, LColor, True);
        Inc(LWidth, FD2D.TextWidth(LTemp));

        LTemp := Copy(LText, LPosition + FCurrentString.Length);

        if not LTemp.IsEmpty then
        begin
          DrawRowText(LRow, FMargin + LWidth, LTemp, LColor, False);
        end;
      end
      else
      begin
        DrawRowText(LRow, FMargin, LText, LColor, False);
      end;

      if ShowDescription then
      begin
        DrawRowText(LRow, FMargin + FItemWidth, LDescription, LColor, False);

        { 셋째 칸 — 앞 칸의 글자 길이와 <b>무관하게</b> 늘 같은 x 에서 시작한다. }
        DrawRowText(LRow, FMargin + FItemWidth + FItemDescriptionWidth, LItem.Detail, LColor, False);
      end;

      // 종류 태그(우측 정렬, 종류색) — 각 행이 키워드/함수/테이블/컬럼/스니펫 중 무엇인지 표시.
      if FKindWidth > 0 then
      begin
        var LKindTag := CompletionKindTag(LItem.Kind);

        if LKindTag <> '' then
        begin
          DrawRowText(LRow, ClientWidth - ScrollBarWidth - FKindWidth + FMargin, LKindTag,
            CompletionKindColor(LItem.Kind), False);
        end;
      end;
    end;

    { 주의: <b>공용 스크롤바 렌더러로 그린다</b>(사용자 지적 2026-09-10: 「스크롤바가 표준방식이
      아님」). 예전에는 여기서 사각형 하나를 직접 칠했는데 — 팝업이 GDI 였을 때는 렌더러에
      넘길 캔버스가 없어서였다 — 그러다 보니 같은 앱 안에서 <b>이 팝업만 스크롤바 모양이
      달랐다</b>. 이제 D2D 라 그럴 이유가 없다. }
    if Length(FItemIndexArray) > FCompletionProposal.VisibleLines then
    begin
      TScrollBarRenderer.Paint(FD2D, ScrollBarState);
    end;
  finally
    FD2D.EndDraw;
  end;
end;

procedure TTextEditorCompletionProposalPopupWindow.MoveSelectedLine(const ALineCount: Integer);
var
  LCount: Integer;
  LNew: Integer;
begin
  LCount := Length(FItemIndexArray);
  if LCount = 0 then
    Exit;

  LNew := FSelectedLine + ALineCount;

  if Abs(ALineCount) = 1 then
  begin
    // 화살표 1칸 이동 — 끝/처음에서 순환(끝→첫, 첫→끝).
    if LNew < 0 then
      LNew := LCount - 1;

    if LNew >= LCount then
      LNew := 0;
  end
  else
    LNew := EnsureRange(LNew, 0, LCount - 1);  // 페이지 이동은 클램프

  FSelectedLine := LNew;

  if FSelectedLine >= TopLine + FCompletionProposal.VisibleLines then
    TopLine := FSelectedLine - FCompletionProposal.VisibleLines + 1;

  if FSelectedLine < TopLine then
    TopLine := FSelectedLine;
end;

procedure TTextEditorCompletionProposalPopupWindow.SetCurrentString(const AValue: string);

  function MatchItem1(const AIndex: Integer): Boolean;
  var
    LCompareString: string;
  begin
    LCompareString := FItems[AIndex].Keyword;

    if FCaseSensitive then
    begin
      Result := Pos(AValue, LCompareString) = 1;
    end
    else
    begin
      Result := Pos(AnsiUpperCase(AValue), AnsiUpperCase(LCompareString)) = 1;
    end;

    // [SC] 들어 있음으로도 받는다 — 앞글자가 아닌 곳을 친 경우(SpaceInWord 와 함께 쓰는 문서 이름 후보).
    if not Result and FMatchAnywhere then
    begin
      Result := Pos(AnsiUpperCase(AValue), AnsiUpperCase(LCompareString)) > 0;
    end;
  end;

  // [SC] 낱말 조각의 앞 — '_'·'.'·빈칸 뒤, 또는 소문자 다음 대문자. 앞글자 자리(1)는 MatchItem1 이 이미 봤다.
  function MatchWordPart(const AIndex: Integer): Boolean;
  begin
    Result := False;
    var LKeyword := FItems[AIndex].Keyword;
    var LValue := AnsiUpperCase(AValue);
    // 한 글자로는 조각을 보지 않는다 — 'a' 에 _and_ 가 든 이름이 쏟아진다.
    if LValue.Length < 2 then
    begin
      Exit;
    end;

    for var I := 2 to LKeyword.Length do
    begin
      var LBoundary := CharInSet(LKeyword[I - 1], ['_', '.', ' ']) or
        (LKeyword[I].IsUpper and LKeyword[I - 1].IsLower);
      if LBoundary and AnsiUpperCase(Copy(LKeyword, I, LValue.Length)).Equals(LValue) then
      begin
        Exit(True);
      end;
    end;
  end;

  function RecalcList(const AShowAllItems: Boolean): Integer;
  var
    LItemsCount: Integer;
  begin
    Result := 0;

    LItemsCount := FItems.Count;

    SetLength(FItemIndexArray, 0);
    SetLength(FItemIndexArray, LItemsCount);

    for var LIndex := 0 to LItemsCount - 1 do
    if AShowAllItems or MatchItem1(LIndex) then
    begin
      FItemIndexArray[Result] := LIndex;
      Inc(Result);
    end;

    // [SC] 조각으로 맞은 것은 앞글자로 맞은 것 <b>뒤</b>에 — 친 글자로 시작하는 이름이 먼저 보여야 한다.
    if FMatchWordParts and not AShowAllItems then
    begin
      for var LIndex := 0 to LItemsCount - 1 do
      if not MatchItem1(LIndex) and MatchWordPart(LIndex) then
      begin
        FItemIndexArray[Result] := LIndex;
        Inc(Result);
      end;
    end;

    // prefix(MatchItem1) 매칭만 — 부분일치(substring)는 1글자에 엉뚱한 항목(예: 's'→total_orders)이
    //   떠서 제거. 더 좁히려면 글자를 더 입력하면 된다.
    SetLength(FItemIndexArray, Result);
  end;

var
  LCount: Integer;
  LHeight: Integer;
  LIndex: Integer;
begin
  FCurrentString := AValue;

  if FFiltered then
  begin
    LCount := RecalcList(AValue.IsEmpty);
    LHeight := FItemHeight * Min(LCount, FCompletionProposal.VisibleLines) + 2;

    if cpoAutoConstraints in FCompletionProposal.Options then
      Constraints.MinHeight := LHeight;

    Height := LHeight;
    TopLine := 0;
    Repaint;
  end
  else
  begin
    LIndex := 0;

    while (LIndex < FItems.Count) and not MatchItem1(LIndex) do
      Inc(LIndex);

    if LIndex < FItems.Count then
    begin
      TopLine := LIndex;
    end
    else
    begin
      TopLine := 0;
    end;
  end;

  if Visible then
  begin
    UpdateScrollBar;
    Invalidate;
  end;
end;

procedure TTextEditorCompletionProposalPopupWindow.SetTopLine(const AValue: Integer);
begin
  if TopLine <> AValue then
  begin
    FTopLine := AValue;
    UpdateScrollBar;
    Invalidate;
  end;
end;

procedure TTextEditorCompletionProposalPopupWindow.MouseWheel(AShift: TShiftState; AWheelDelta: Integer);
var
  LLinesToScroll: Integer;
begin
  if csDesigning in ComponentState then
    Exit;

  if ssCtrl in aShift then
  begin
    LLinesToScroll := FCompletionProposal.VisibleLines;
  end
  else
  begin
    LLinesToScroll := 1;
  end;

  if AWheelDelta > 0 then
  begin
    TopLine := Max(0, TopLine - LLinesToScroll);
  end
  else
  begin
    TopLine := Min(FItems.Count - FCompletionProposal.VisibleLines, TopLine + LLinesToScroll);
  end;

  Invalidate;
end;

procedure TTextEditorCompletionProposalPopupWindow.Execute(const ACurrentString: string; const APoint: TPoint;
  const AOptions: TCompletionProposalOptions);
var
  LPoint: TPoint;

  procedure CalculateFormPlacement;
  var
    LMaxIndex: Integer;
    LMaxDescriptionIndex: Integer;
    LMaxLength: Integer;
    LMaxDescriptionLength: Integer;
    LLength: Integer;
    LText, LDescription: string;
    LItem: TTextEditorCompletionProposalItem;
    LWidth: Integer;
    LHeight: Integer;
  begin
    LPoint.X := APoint.X - FD2D.TextWidth(ACurrentString);
    LPoint.Y := APoint.Y;

    LMaxIndex := 0;
    LMaxDescriptionIndex := -1;
    LMaxLength := 0;
    LMaxDescriptionLength := 0;

    var LMaxDetailIndex := -1;
    var LMaxDetailLength := 0;

    for var LIndex := 0 to FItems.Count - 1 do
    begin
      LItem := FItems[LIndex];
      LText := LItem.Keyword;
      LDescription := LItem.Description;

      LLength := LText.Length;

      if LLength > LMaxLength then
      begin
        LMaxLength := LLength;
        LMaxIndex := LIndex;
      end;

      if ShowDescription then
      begin
        LLength := LDescription.Length;

        if LLength > LMaxDescriptionLength then
        begin
          LMaxDescriptionLength := LLength;
          LMaxDescriptionIndex := LIndex;
        end;

        LLength := LItem.Detail.Length;

        if LLength > LMaxDetailLength then
        begin
          LMaxDetailLength := LLength;
          LMaxDetailIndex := LIndex;
        end;
      end;
    end;

    { 주의: <b>두 줄 배치는 폭을 다르게 잡는다.</b> 첫 칸은 <b>글리프 정사각</b>이라 글자 폭과
      무관하고(이모지는 하나같이 두 칸이다), 이름과 검색어는 위아래로 놓이므로 <b>둘 중 넓은
      것</b>만큼만 있으면 된다. 한 줄 배치의 셈을 그대로 쓰면 창이 두 배로 넓어진다. }
    if FTwoLine then
    begin
      { 주의: <b>여백을 글꼴에서 뽑는다.</b> 2px 짜리 FMargin 을 그대로 쓰면 글리프·글자·종류표시가
        서로 맞붙어 <b>숨막히게</b> 보인다(사용자 지적 2026-09-10). 한 글자 폭을 단위로 삼으면
        글꼴이 커져도 여백이 함께 커진다. }
      FTwoLinePad := Max(6, FD2D.TextWidth('X'));

      FItemWidth := FItemHeight;
      FTwoLineTextX := FTwoLinePad + FItemWidth + FTwoLinePad;

      var LTextW := 0;

      for var LIndex := 0 to FItems.Count - 1 do
      begin
        LTextW := Max(LTextW, FD2D.TextWidth(FItems[LIndex].Description));
        LTextW := Max(LTextW, FD2D.TextWidth(FItems[LIndex].Detail));
      end;

      FItemDescriptionWidth := LTextW;
      FItemDetailWidth := 0;
      FKindWidth := FD2D.TextWidth('function') + 2 * FTwoLinePad;

      LWidth := FTwoLineTextX + LTextW + FTwoLinePad * 2 + FKindWidth + ScrollBarWidth;

      { 주의: <b>바닥 폭</b>을 둔다 — 후보가 하나뿐일 때 창이 글자에 딱 붙어 옹색해 보인다. }
      LWidth := Max(LWidth, MulDiv(340, FD2D.PPI, 96));

      LHeight := FItemHeight * Min(FItems.Count, FCompletionProposal.VisibleLines) + 2;

      Width := LWidth;
      Height := LHeight;
    end
    else
    begin

    LText := FItems[LMaxIndex].Keyword;

    FItemWidth := FD2D.TextWidth(LText);

    LWidth := FItemWidth + ScrollBarWidth + 2 * FMargin;  // 커스텀 좁은 스크롤바 폭 예약

    FItemDescriptionWidth := 0;

    if LMaxDescriptionIndex > -1 then
    begin
      LText := FItems[LMaxDescriptionIndex].Description;

      Inc(FItemWidth, FD2D.TextWidth('X'));
      FItemDescriptionWidth := FD2D.TextWidth(LText);
      // 키워드-설명 간격(FItemWidth 에 더한 X) + 설명-종류태그 여유 간격을 폭에 반영(겹침 방지).
      Inc(LWidth, FItemDescriptionWidth + 3 * FD2D.TextWidth('X'));
    end;

    FItemDetailWidth := 0;

    if LMaxDetailIndex > -1 then
    begin
      { 설명 칸 뒤에 두 글자만큼 띄우고 시작한다 — 셋째 칸도 <b>늘 같은 자리</b>다.
        주의: 한 글자만 띄우면 <b>가장 긴 이름</b>의 줄에서 두 칸이 맞붙어 한 덩이로 읽힌다. }
      Inc(FItemDescriptionWidth, FD2D.TextWidth('XX'));
      FItemDetailWidth := FD2D.TextWidth(FItems[LMaxDetailIndex].Detail);
      Inc(LWidth, FItemDetailWidth + FD2D.TextWidth('XX'));
    end;

    // 종류 태그 컬럼 폭(가장 긴 태그 'function' 기준 + 여백) — 우측에 종류색으로 표시.
    FKindWidth := FD2D.TextWidth('function') + 3 * FMargin;
    Inc(LWidth, FKindWidth);

    LHeight := FItemHeight * Min(FItems.Count, FCompletionProposal.VisibleLines) + 2;

    end;

    // 전체 데스크톱이 아니라 해당 모니터의 <b>작업 영역</b> 기준으로 가둔다 — Screen.Desktop* 는
    // 모든 모니터를 합친 크기라 다중 모니터에서 엉뚱하게 밀리고 작업 표시줄도 피하지 못한다.
    var LWorkArea := WorkAreaForPoint(LPoint);

    if LPoint.X + LWidth > LWorkArea.Right then
    begin
      LPoint.X := LWorkArea.Right - LWidth - 5;

      if LPoint.X < LWorkArea.Left then
        LPoint.X := LWorkArea.Left;
    end;

    // 팝업은 단어(캐럿) 아래에 표시해 입력 중인 단어를 가리지 않는다. 화면 아래로 넘치면
    //   높이를 줄여 아래 공간에 맞춘다(스크롤). 아래 공간이 3행 미만일 때만 위로 플립(최후).
    var LRoomBelow := LWorkArea.Bottom - LPoint.Y - 4;
    if LHeight > LRoomBelow then
    begin
      if LRoomBelow >= FItemHeight * 3 then
      begin
        LHeight := LRoomBelow;
      end
      else
      begin
        LPoint.Y := LPoint.Y - LHeight - (Owner as TCustomTextEditor).LineHeight - 2;
        if LPoint.Y < LWorkArea.Top then
        begin
          LPoint.Y := LWorkArea.Top;
        end;
      end;
    end;

    Width := LWidth;
    Height := LHeight;
  end;

  procedure SetAutoConstraints;
  begin
    if cpoAutoConstraints in FCompletionProposal.Options then
    begin
      Constraints.MinHeight := Height;
      Constraints.MinWidth := Width;
    end;
  end;

var
  LCount: Integer;
begin
  if AOptions.SortByDescription then
    FItems.Sort(TComparer<TTextEditorCompletionProposalItem>.Construct(
      function(const ALeft, ARight: TTextEditorCompletionProposalItem): Integer
      begin
        Result := CompareStr(ALeft.Description, ARight.Description);

        if Result = 0 then
          Result := CompareStr(ALeft.Keyword, ARight.Keyword);
      end))
  else
  if AOptions.SortByKeyword then
    FItems.Sort(TComparer<TTextEditorCompletionProposalItem>.Construct(
      function(const ALeft, ARight: TTextEditorCompletionProposalItem): Integer
      begin
        Result := CompareStr(ALeft.Keyword, ARight.Keyword);
      end));

  LCount := FItems.Count;

  SetLength(FItemIndexArray, 0);
  SetLength(FItemIndexArray, LCount);

  for var LIndex := 0 to LCount - 1 do
    FItemIndexArray[LIndex] := LIndex;

  if Length(FItemIndexArray) > 0 then
  begin
    FItemHeight := GetItemHeight;
    CalculateFormPlacement;

    { 주의: <b>자리를 먼저 잡는다.</b> 아래에서 그림자를 켜다 창이 다시 만들어질 수 있는데, 그때
      VCL 은 <b>지금 들고 있는 Left/Top</b> 으로 창을 세운다 — 그것이 지난번 자리면 팝업이
      엉뚱한 데 떴다가 옮겨진다. 여기서 미리 넣어 두면 어느 경로로 가도 제자리다. }
    Left := LPoint.X;
    Top := LPoint.Y;

    SetAutoConstraints;
    CurrentString := ACurrentString;

    if Length(FItemIndexArray) > 0 then
    begin
      if cpoShowShadow in FCompletionProposal.Options then
        ActivateDropShadow(Handle);

      if cpoShowBorder in FCompletionProposal.Options then
      begin
        FBorderWidth := 1;
      end
      else
      begin
        FBorderWidth := 0;
      end;

      // 비클라이언트 영역 세로 스크롤바를 다크/라이트 테마에 맞춘다(Win10+ DarkMode_Explorer).
      // 표준 Win32 SB_VERT 는 owner-draw 가 불가하므로 SetWindowTheme 로 색만 전환 — 최소 변경.
      // 다크 여부는 완성 제안 배경색 휘도로 판정(호스트가 테마 배경을 주입하므로 자동 추종).
      ApplyScrollBarTheme;

      UpdateScrollBar;
      Invalidate;
      Show(LPoint);
    end;
  end;
end;

procedure TTextEditorCompletionProposalPopupWindow.HandleOnValidate(ASender: TObject; const AEndToken: Char); //FI:O804 Method parameter is declared but never used
var
  LTextEditor: TCustomTextEditor;

  function GetBeginChar(const ARow: Integer; const ACharCount: Integer): Integer;
  begin
    if ARow = 1 then
    begin
      Result := LTextEditor.SelectionStartPosition.Char;
    end
    else
    begin
      Result := ACharCount + 1;
    end;
  end;

var
  LTextPosition: TTextEditorTextPosition;
  LLineText: string;
  LIndex: Integer;
  LLine: string;
  LAddedSnippet: Boolean;
  LSnippetItem: TTextEditorCompletionProposalSnippetItem;
  LValue: string;
  LSnippetPosition, LSnippetSelectionStartPosition, LSnippetSelectionEndPosition: TTextEditorTextPosition;
  LItem: TTextEditorCompletionProposalItem;
  LStringList: TStringList;
  LCharCount: Integer;
  LPLineText: PChar;
  LSpaces: string;
  LBeginChar: Integer;
  LSnippetHandled: Boolean;
  LInsertedKeyword: string;
begin
  if CodeInsight then
    Exit;

  if Assigned(Owner) then
  begin
    LTextEditor := Owner as TCustomTextEditor;
  end
  else
  begin
    LTextEditor := nil;
  end;

  if Assigned(LTextEditor) then
  with LTextEditor do
  begin
    BeginUpdate;
    BeginUndoBlock;
    try
      LTextPosition := TextPosition;
      LLineText := FLines[LTextPosition.Line];

      if not SelectionAvailable then
      begin
        LIndex := LTextPosition.Char - 1;

        if LIndex <= LLineText.Length then
        while (LIndex > 0) and (LLineText[LIndex] > TCharacters.Space) and not LTextEditor.IsWordBreakChar(LLineText[LIndex]) do
          Dec(LIndex);

        // [SC] 방아쇠 글자를 바꿔 칠 범위에 <b>함께</b> 넣는다 — CompletionProposal.TriggerChars 참조.
        //   주의: 위의 되돌아가기는 낱말 구분 글자에서 멈추므로, ':웃' 에서 고르면 ':' 이 남아
        //     ':😀' 가 된다. 기본값이 빈 문자열이라 지정하지 않은 편집기에는 아무 영향이 없다.
        //   주의: 한 글자만 먹는다 — '::' 처럼 이어진 것을 다 먹으면 앞의 글까지 지운다.
        if (LIndex > 0) and (FCompletionProposal.TriggerChars <> '') and
          (Pos(LLineText[LIndex], FCompletionProposal.TriggerChars) > 0) then
        begin
          Dec(LIndex);
        end;

        SelectionStartPosition := GetPosition(LIndex + 1, LTextPosition.Line);

        if AEndToken = TControlCharacters.Null then
        begin
          LLine := Lines[LTextPosition.Line];

          // 주의: IfThen 으로 줄이지 않는다 — Length 검사가 LLine[...] 인덱싱의 가드다.
          if (Length(LLine) >= LTextPosition.Char) and IsWordBreakChar(LLine[LTextPosition.Char]) then
          begin
            SelectionEndPosition := LTextPosition;
          end
          else
          begin
            SelectionEndPosition := GetPosition(WordEnd.Char, LTextPosition.Line);
          end;
        end
        else
        begin
          SelectionEndPosition := LTextPosition;
        end;
      end;

      LAddedSnippet := False;
      LSnippetHandled := False;
      LSnippetItem := nil;

      if FSelectedLine < Length(FItemIndexArray) then
      begin
        LItem := FItems[FItemIndexArray[FSelectedLine]];
        LInsertedKeyword := LItem.Keyword;

        { a snippet index the snippets do not have (an item made with Default: 0) is a plain word }
        if (LItem.SnippetIndex < 0) or (LItem.SnippetIndex >= CompletionProposal.Snippets.Items.Count) then
        begin
          LValue := LItem.Keyword;
          if LItem.InsertText <> '' then
          begin
            LValue := LItem.InsertText;
          end;
        end
        else
        begin
          LSnippetItem := CompletionProposal.Snippets.Item[LItem.SnippetIndex];

          // [SC] 호스트(앱)가 멀티 탭스톱 세션으로 직접 처리할 기회. 처리하면(AHandled=True)
          //   네이티브 단일-삽입(본문/Position/Selection)을 스킵한다. 부분 단어는 이미 선택돼
          //   있으므로 앱은 ReplaceSelection 으로 교체+세션 시작한다.
          LTextEditor.DoSnippetExecute(LSnippetItem.Snippet.Text, LSnippetItem.Keyword, LSnippetHandled);

          if not LSnippetHandled then
          begin
            LAddedSnippet := True;

            LStringList := TStringList.Create;
            try
              LStringList.TrailingLineBreak := False;

              LStringList.Text := LSnippetItem.Snippet.Text;

              LCharCount := 0;
            LPLineText := PChar(LLineText);

            for LIndex := 0 to SelectionStartPosition.Char - 1 do //FI:W528 Variable 'LIndex' not used in FOR-loop
            begin
              if LPLineText^ = TControlCharacters.Tab then
              begin
                Inc(LCharCount, Tabs.Width);
              end
              else
              begin
                Inc(LCharCount);
              end;

              if LPLineText^ <> TControlCharacters.Null then
                Inc(LPLineText);
            end;

            Dec(LCharCount);

            if toTabsToSpaces in Tabs.Options then
            begin
              LSpaces := StringOfChar(TCharacters.Space, LCharCount);
            end
            else
            begin
              LSpaces := StringOfChar(TControlCharacters.Tab, LCharCount div Tabs.Width) +
                StringOfChar(TCharacters.Space, LCharCount mod Tabs.Width);
            end;

            for LIndex := 1 to LStringList.Count - 1 do
              LStringList[LIndex] := LSpaces + LStringList[LIndex];

            if LSnippetItem.Position.Active then
            begin
              LBeginChar := GetBeginChar(LSnippetItem.Position.Row, LCharCount);
              LSnippetPosition := GetPosition(LBeginChar + LSnippetItem.Position.Column - 1, SelectionStartPosition.Line + LSnippetItem.Position.Row - 1);
            end;

            if LSnippetItem.Selection.Active then
            begin
              LBeginChar := GetBeginChar(LSnippetItem.Selection.FromRow, LCharCount);
              LSnippetSelectionStartPosition := GetPosition(LBeginChar + LSnippetItem.Selection.FromColumn - 1, SelectionStartPosition.Line + LSnippetItem.Selection.FromRow - 1);
              LBeginChar := GetBeginChar(LSnippetItem.Selection.ToRow, LCharCount);
              LSnippetSelectionEndPosition := GetPosition(LBeginChar + LSnippetItem.Selection.ToColumn - 1, SelectionStartPosition.Line + LSnippetItem.Selection.ToRow - 1);
            end;

            LValue := LStringList.Text
            finally
              LStringList.Free;
            end;
          end;
        end;
      end
      else
        LValue := SelectedText;

      // [SC] 앱이 멀티 탭스톱 세션으로 처리한 스니펫이면 네이티브 삽입/캐럿/선택 후처리를 스킵.
      if not LSnippetHandled then
      begin
        FValueSet := SelectedText <> LValue;

        if FValueSet then
          SelectedText := LValue;

        if CanFocus then
          SetFocus;

        EnsureCursorPositionVisible;

        if LAddedSnippet then
        begin
          if Assigned(LSnippetItem) and LSnippetItem.Position.Active then
            TextPosition := LSnippetPosition
          else
          if Assigned(LSnippetItem) and LSnippetItem.Selection.Active then
            TextPosition := LSnippetSelectionEndPosition
          else
            TextPosition := SelectionEndPosition;

          if Assigned(LSnippetItem) and LSnippetItem.Selection.Active then
          begin
            SelectionStartPosition := LSnippetSelectionStartPosition;
            SelectionEndPosition := LSnippetSelectionEndPosition;
          end
          else
          begin
            SelectionStartPosition := TextPosition;
            SelectionEndPosition := SelectionStartPosition;
          end;
        end
        else
        begin
          TextPosition := SelectionEndPosition;
          SelectionStartPosition := TextPosition;
        end;
      end;
    finally
      EndUndoBlock;
      EndUpdate;
    end;

    { [SC] <b>무엇을 넣었는지</b> 호스트에 알린다 — 「최근 쓴 것」처럼 고른 결과를 기억해야 하는
      기능이 걸 자리다. 넣기가 끝난 <b>뒤</b>에 부른다(TOnCompletionProposalInserted 참조).
      주의: 여기서 팝업 자신(Self)의 필드를 읽지 않는다 — 글을 넣는 동안 편집기가 이 팝업을 <b>해제</b>할 수
        있다(넣은 글로 문맥이 바뀌면 팝업을 닫는다). 해제된 FItemIndexArray 를 읽어 AV 가 났다(2026-10-04 실측).
        고른 이름은 넣기 전에 지역 변수로 받아 두었다. }
    if LInsertedKeyword <> '' then
    begin
      LTextEditor.DoCompletionProposalInserted(LInsertedKeyword);
    end;
  end;
end;

procedure TTextEditorCompletionProposalPopupWindow.HandleDblClick(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  if Assigned(FOnValidate) then
    FOnValidate(Self, TControlCharacters.Null);

  Hide;
end;

function TTextEditorCompletionProposalPopupWindow.GetCurrentInput: string;
var
  LTextEditor: TCustomTextEditor;
  LTextPosition: TTextEditorTextPosition;
  LLineText: string;
  LIndex: Integer;
begin
  Result := '';

  if Assigned(Owner) then
  begin
    LTextEditor := Owner as TCustomTextEditor;
  end
  else
  begin
    LTextEditor := nil;
  end;

  if Assigned(LTextEditor) then
  begin
    LTextPosition := LTextEditor.TextPosition;
    LLineText := FLines[LTextPosition.Line];
    LIndex := LTextPosition.Char - 1;

    if LIndex <= LLineText.Length then
    begin
      while (LIndex > 0) and (LLineText[LIndex] > TCharacters.Space) and not LTextEditor.IsWordBreakChar(LLineText[LIndex]) do
        Dec(LIndex);

      Result := Copy(LLineText, LIndex + 1, LTextPosition.Char - LIndex - 1);
    end;
  end;
end;

function TTextEditorCompletionProposalPopupWindow.ScrollBarWidth: Integer;
begin
  Result := MulDiv(TScrollBarMetrics.Width, FD2D.PPI, 96);
end;

function TTextEditorCompletionProposalPopupWindow.ScrollBarState: TScrollBarState;
begin
  Result := Default(TScrollBarState);

  Result.Orientation := sboVertical;
  Result.Bounds := Rect(ClientWidth - ScrollBarWidth, 0, ClientWidth, ClientHeight);
  Result.PPI := FD2D.PPI;

  { 줄을 단위로 셈한다 — 픽셀로 바꿔 봐야 같은 비율이고, 줄 수가 그대로 읽혀 확인하기 쉽다. }
  Result.ContentSize := Length(FItemIndexArray);
  Result.ViewSize := FCompletionProposal.VisibleLines;
  Result.Offset := TopLine;

  { 주의: <b>화살표는 두지 않는다.</b> 이 팝업은 글쇠와 휠로 움직이는 것이 기본이고, 화살표를 두면
    좁은 목록에서 트랙이 거의 남지 않는다. 호버·드래그 상태도 없으므로 늘 「평소 모습」이다. }
  Result.ShowArrows := False;
end;

function TTextEditorCompletionProposalPopupWindow.ScrollThumbRect: TRect;
begin
  Result := TRect.Empty;

  if Length(FItemIndexArray) <= FCompletionProposal.VisibleLines then
  begin
    Exit;
  end;

  { 주의: <b>기하를 우리가 계산하지 않는다.</b> 공용 렌더러가 그리는 자리와 우리가 재는 자리가
    갈리면 <b>보이는 썸과 눌리는 썸이 어긋난다</b> — 한 곳(렌더러)에서만 뽑는다. }
  Result := TScrollBarRenderer.ThumbRect(ScrollBarState);
end;

procedure TTextEditorCompletionProposalPopupWindow.UpdateScrollBar;
begin
  // Win32 표준 세로 스크롤바는 숨긴다(테마색/폭 커스터마이즈 불가). 커스텀 좁은 테마색
  //   스크롤바는 Paint 에서 직접 그린다. Invalidate 로 위치 변화를 다시 그리게 한다.
  ShowScrollBar(Handle, SB_VERT, False);
  Invalidate;
end;

procedure TTextEditorCompletionProposalPopupWindow.WMVScroll(var AMessage: TWMScroll);
begin
  AMessage.Result := 0;

  case AMessage.ScrollCode of
    SB_TOP:
      TopLine := 0;
    SB_BOTTOM:
      TopLine := FItems.Count - 1;
    SB_LINEDOWN:
      TopLine := Min(FItems.Count - FCompletionProposal.VisibleLines, TopLine + 1);
    SB_LINEUP:
      TopLine := Max(0, TopLine - 1);
    SB_PAGEDOWN:
      TopLine := Min(FItems.Count - FCompletionProposal.VisibleLines, TopLine + FCompletionProposal.VisibleLines);
    SB_PAGEUP:
      TopLine := Max(0, TopLine - FCompletionProposal.VisibleLines);
    SB_THUMBPOSITION, SB_THUMBTRACK:
      TopLine := AMessage.Pos;
  end;

  Invalidate;
end;

procedure TTextEditorCompletionProposalPopupWindow.MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);
begin
  if CodeInsight then
  begin
    Exit;
  end;

  // 커스텀 스크롤바 영역 클릭 — 항목 선택 대신 thumb 기준 페이지 스크롤(위/아래). thumb 위 클릭은 무동작.
  var LScrollTotal := Length(FItemIndexArray);
  var LThumb := ScrollThumbRect;   // 페인트와 동일한 기하 — 따로 계산하면 클릭이 빗나간다
  if (X >= ClientWidth - ScrollBarWidth) and not LThumb.IsEmpty then
  begin
    if Y < LThumb.Top then
    begin
      TopLine := Max(0, TopLine - FCompletionProposal.VisibleLines);
      Invalidate;
    end
    else
    if Y > LThumb.Bottom then
    begin
      TopLine := Min(LScrollTotal - FCompletionProposal.VisibleLines, TopLine + FCompletionProposal.VisibleLines);
      Invalidate;
    end;

    Exit;
  end;

  FSelectedLine := Max(0, TopLine + (Y div FItemHeight));

  inherited MouseDown(AButton, AShift, X, Y);

  Refresh;
end;

end.
