/// <summary>
///   Lightweight HTML/Markdown document viewer control (D2D render without WebView/RTF).
///   Shows simple Markdown-level documents (headings/paragraphs/lists/code blocks/quotes/hr + bold, inline code,
///   links, color) with scrolling. Render engine: the block document engine of Vcl.HtmlText.
/// </summary>
unit Vcl.HtmlViewer;

interface

{$REGION 'uses'}
uses
  Vcl.EditTarget,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Winapi.D2D1,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.ExtCtrls,
  Vcl.Direct2D,
  Vcl.HtmlText,
  Vcl.ScrollControl,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>When a link in the body is clicked.</summary>
  /// <param name="ASender">Viewer whose link was clicked.</param>
  /// <param name="AHref">Address written in <c>&lt;a href&gt;</c>.</param>
  /// <param name="ADone">
  ///   Comes in as <c>False</c>. Setting it to <c>True</c> makes the viewer not do its default action, and only
  ///   what the handler did remains.
  /// </param>
  /// <remarks>
  ///   Warning: <c>ADone</c> means not "I opened it" but "do not do the default action" —
  ///   it must be set even when you decide to do nothing so the viewer does not open it (as when filtering and
  ///   blocking schemes). If not set, the viewer opens it once more on top of what the handler did.
  /// </remarks>
  THtmlLinkClickEvent = procedure(ASender: TObject; const AHref: string;
    var ADone: Boolean) of object;

  /// <summary>An anonymous method with the same arguments as <see cref="THtmlLinkClickEvent"/>: hook it with <see cref="MapEvent"/>.</summary>
  /// <param name="ASender">Viewer whose link was clicked.</param>
  /// <param name="AHref">Address written in <c>&lt;a href&gt;</c>.</param>
  /// <param name="ADone">
  ///   Set <c>True</c> to skip the viewer's default action
  ///   (see the description of <see cref="THtmlLinkClickEvent"/>).
  /// </param>
  THtmlLinkClickProc = reference to procedure(ASender: TObject; const AHref: string;
    var ADone: Boolean);

  /// <summary>
  ///   D2D-based HTML/Markdown document viewer. Scroll and theme are automatic through TScrollControl.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  THtmlViewer = class(TScrollControl, IAccessibleControl, IEditTarget)
  private
    FBasePath: string;
    FContentMarginX: Integer;
    FContentMarginY: Integer;
    FBlocks: TArray<THtmlBlock>;
    FHtml: string;
    FImgCache: TDictionary<string, ID2D1Bitmap>;
    FLastContentH: Integer;
    FLastDeviceGen: Cardinal;
    FLinks: TList<THtmlLinkHit>;
    FMonoFont: string;
    FOpenLinks: Boolean;
    FSelectable: Boolean;
    { Selected range: two pairs of (word <c>Order</c>, character position within it).
      Warning: <c>Caret</c> points between characters (0 = before the word, Length = after it).
      Warning: a word of <c>-1</c> means nothing is selected.
      Warning: front and back can be reversed (dragging upward gives Anchor > Focus): the user side sorts them. }
    FSelAnchor: Integer;
    FSelAnchorCaret: Integer;
    FSelFocus: Integer;
    FSelFocusCaret: Integer;
    FSelecting: Boolean;
    { Scrolls by itself when dragging past the edge. Warning: a timer is needed:
      the moment the mouse is held still at the edge is exactly when it must scroll, but
      <c>MouseMove</c> never comes then. }
    FAutoScroll: TTimer;
    { Word fragments from the last paint. Warning: screen coordinates, so refilled on scroll. }
    FWords: TList<THtmlWordHit>;

    FOnLinkClick: THtmlLinkClickEvent;
    function  DocColors: THtmlDocColors;
    function  GetImage(const APath: string): ID2D1Bitmap;
    /// <summary>Address of the link under the given point.</summary>
    /// <param name="AX">Client X.</param>
    /// <param name="AY">Client Y.</param>
    /// <returns>Empty string if there is no link.</returns>
    function  LinkAt(AX, AY: Integer): string;
    procedure Reparse;
    /// <summary><c>Order</c> of the word under the point (or nearest on that line). -1 if none.</summary>
    /// <param name="ACaret">Position between characters within that word (0..Length).</param>
    function  WordAt(AX, AY: Integer; out ACaret: Integer): Integer;
    /// <summary>Returns the selected range with front and back sorted. <c>False</c> if nothing is selected.</summary>
    function  SelRange(out AFromWord, AFromCaret, AToWord, AToCaret: Integer): Boolean;
    /// <summary>Screen X of the <c>ACaret</c>-th character boundary of a word.</summary>
    function  CaretX(const AWord: THtmlWordHit; ACaret: Integer): Integer;
    procedure SetSelectable(AValue: Boolean);
    procedure AutoScrollTick(ASender: TObject);
    procedure TrackSelection(AX, AY: Integer);
    procedure SetContentMarginX(AValue: Integer);
    procedure SetContentMarginY(AValue: Integer);
    procedure SetHtml(const AValue: string);
    procedure SetMarkdown(const AValue: string);
    function  IsFontStored: Boolean;
  protected
    /// <summary>
    ///   When a link is clicked: fires the event, and opens it if no handler set <c>ADone</c>.
    /// </summary>
    /// <param name="AHref">Address of the clicked link.</param>
    procedure DoLinkClick(const AHref: string); virtual;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState;
      AX, AY: Integer); override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState;
      AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // IAccessibleControl: HTML/Markdown document viewer (read-only Value = Html source).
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

    /// <summary>
    ///   Reads text from a stream and shows it as HTML or Markdown.
    /// </summary>
    /// <param name="AStream">
    ///   UTF-8 text stream
    /// </param>
    /// <param name="AAsMarkdown">
    ///   True interprets it as Markdown, False as HTML
    /// </param>
    procedure LoadFromStream(AStream: TStream; AAsMarkdown: Boolean = True);
    /// <summary>Reads UTF-8 text from the given file and shows it. Uses LoadFromStream internally.</summary>
    /// <param name="AFileName">Path of the file to read.</param>
    /// <param name="AAsMarkdown">True interprets it as Markdown, False as HTML.</param>
    procedure LoadFromFile(const AFileName: string; AAsMarkdown: Boolean = True);

    /// <summary>Selected text. Empty string if nothing is selected.</summary>
    /// <remarks>
    ///   Warning: only what is visible comes out — what is scrolled off cannot be selected in the first place.
    ///   If you need the whole document, use <see cref="Text"/>.
    ///   Warning: a line break is inserted when the line changes, a space within the same line. The renderer split it
    ///   into words, so it is not the original as is (consecutive spaces become one).
    /// </remarks>
    function  SelectedText: string;
    /// <summary>Text of the whole document (markup stripped).</summary>
    function  Text: string;
    /// <summary>Selects all visible text.</summary>
    procedure SelectAll;
    // IEditTarget: read-only display: copy and select all only.
    /// <summary>True if it can cut.</summary>
    function  CanCut: Boolean;
    /// <summary>True if it can copy.</summary>
    function  CanCopy: Boolean;
    /// <summary>True if it can paste.</summary>
    function  CanPaste: Boolean;
    /// <summary>True if it can delete.</summary>
    function  CanDelete: Boolean;
    /// <summary>True if it can select all.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>Cuts.</summary>
    procedure EditCut;
    /// <summary>Copies.</summary>
    procedure EditCopy;
    /// <summary>Pastes.</summary>
    procedure EditPaste;
    /// <summary>Deletes.</summary>
    procedure EditDelete;
    /// <summary>Selects all.</summary>
    procedure EditSelectAll;
    /// <summary>Deletes the selection.</summary>
    procedure SelectNone;
    /// <summary>Puts the selected text on the clipboard. If nothing is selected, puts the whole document.</summary>
    /// <returns><c>True</c> if put. <c>False</c> if there is no text to put.</returns>
    /// <remarks>
    ///   Warning: putting everything when nothing is selected is intentional. This control is often used where
    ///   a document is only shown, and if "Ctrl+C without dragging" does "nothing", the user thinks copying
    ///   does not work.
    /// </remarks>
    function  CopyToClipboard: Boolean;

    /// <summary>
    ///   Markdown source. When set, converted to HTML and shown. (run time only: streaming is Html)
    /// </summary>
    property Markdown: string write SetMarkdown;
  published
    /// <summary>
    ///   HTML (subset) source. When set, parsed and shown at once. (design-time streamed property)
    /// </summary>
    property Html: string read FHtml write SetHtml;
    /// <summary>
    ///   Base folder for relative image paths (img src). Absolute paths/URLs ignore it.
    /// </summary>
    property BasePath: string read FBasePath write FBasePath;
    /// <summary>Whether text can be drag-selected with the mouse (default <c>True</c>).</summary>
    /// <remarks>
    ///   Warning: when off, neither <c>Ctrl+C</c> nor <c>Ctrl+A</c> works. Turn it off where it is used like a
    ///   background decoration (a short notice inside a card etc.).
    ///   Warning: does not clash with link clicks — a press without dragging goes to the link.
    /// </remarks>
    property Selectable: Boolean read FSelectable write SetSelectable default True;
    /// <summary>Left and right inner margin of the body (96 DPI logical). On screen it grows by the current scale. Default 14.</summary>
    property ContentMarginX: Integer read FContentMarginX write SetContentMarginX default 14;
    /// <summary>Top and bottom inner margin of the body (96 DPI logical). On screen it grows by the current scale. Default 14.</summary>
    /// <remarks>
    ///   Warning: set 0 when embedding in a narrow cell — on a 130px-high card, 14px top and bottom eat
    ///   two lines of body text. Left and right are better kept so the text does not touch the border.
    /// </remarks>
    property ContentMarginY: Integer read FContentMarginY write SetContentMarginY default 14;
    /// <summary>
    ///   Whether the viewer itself opens a link with the default program when clicked. Default <c>True</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: if a handler sets <c>ADone</c>, it is not opened regardless of this value — this property sets
    ///   the default when there is no handler; with a handler, the handler wins.
    ///   <para>Opening uses <c>ShellExecute</c>. So not only <c>http</c> but also file paths are opened —
    ///   where untrusted documents are shown, turn it off or filter the scheme in <c>OnLinkClick</c> and block
    ///   with <c>ADone</c>.</para>
    /// </remarks>
    property OpenLinks: Boolean read FOpenLinks write FOpenLinks default True;
    property Align;
    property Anchors;
    property Visible;
    property TabOrder;
    property TabStop default True;
    /// <summary>Body font. The constructor sets the screen font at 11pt, and if unchanged it is not written to the <c>.dfm</c>.</summary>
    property Font stored IsFontStored;
    property PopupMenu;
    property OnClick;
    property OnDblClick;
    /// <summary>
    ///   A link in the body was clicked. <c>ADone := True</c> turns off the default action.
    /// </summary>
    property OnLinkClick: THtmlLinkClickEvent read FOnLinkClick write FOnLinkClick;
  end;


/// <summary>Turns a lambda into a <see cref="THtmlLinkClickEvent"/> (<c>OnLinkClick</c>).</summary>
/// <param name="AOwner">Owner of the adapter holding the lambda, usually the viewer itself. The lambda is released when the owner is freed.</param>
/// <param name="AProc">Lambda to call.</param>
/// <returns>Method pointer to assign to the event property.</returns>
function MapEvent(AOwner: TComponent; const AProc: THtmlLinkClickProc): THtmlLinkClickEvent; overload;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Math,
  System.UITypes,
  Winapi.Windows,
  Vcl.Clipbrd,
  Vcl.WinForms,
  Vcl.Graphics,
  Vcl.Color,
  System.Lang,
  Vcl.Style,
  System.Utils,
  System.ShellExecute,
  Vcl.ControlEvents;
{$ENDREGION}

type
  { 람다 하나를 쥐고 THtmlLinkClickEvent 로 내놓는 어댑터 — Vcl.ControlEvents.MapEvent 와 같은 짜임(주인과 함께 해제). }
  THtmlLinkClickAdapter = class(TComponent)
  public
    Proc: THtmlLinkClickProc;
    procedure Invoke(ASender: TObject; const AHref: string; var ADone: Boolean);
  end;

procedure THtmlLinkClickAdapter.Invoke(ASender: TObject; const AHref: string; var ADone: Boolean);
begin
  // 주의: 지역 변수로 붙잡고 부른다 — 람다가 주인을 해제해도 도는 클로저는 산다.
  var LProc := Proc;
  LProc(ASender, AHref, ADone);
end;

function MapEvent(AOwner: TComponent; const AProc: THtmlLinkClickProc): THtmlLinkClickEvent;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    MapEventCheckOwner(AOwner);
    var LAdapter := THtmlLinkClickAdapter.Create(AOwner);
    LAdapter.Proc := AProc;
    Result := LAdapter.Invoke;
  end;
end;

function THtmlViewer.IsFontStored: Boolean;
begin
  Result := not (SameText(Font.Name, SLang('system.font')) and (Font.Size = 11) and (Font.Style = [])
    and (Font.Color = clWindowText) and (Font.Charset = DEFAULT_CHARSET) and (Font.Pitch = TFontPitch.fpDefault));
end;

{ THtmlViewer }

{$REGION 'THtmlViewer'}
constructor THtmlViewer.Create(AOwner: TComponent);
begin
  inherited;
  ControlStyle := ControlStyle + [csOpaque];
  TabStop := True;
  ScrollBarVisible := sbvVertical;
  { 주의: <b>글꼴은 <c>Font</c> 를 따른다.</b> 사설 필드에 박아 두면 <b>밖에서 바꿀 길이 없어</b>
    같은 창의 그리드·라벨과 글꼴이 달라 보인다. 기본값(맑은 고딕 11)은 생성자에서 <c>Font</c> 에 넣는다. }
  Font.Name := SLang('system.font');
  Font.Size := 11;
  FContentMarginX := 14;
  FContentMarginY := 14;
  FMonoFont := 'Consolas';
  FOpenLinks := True;
  FImgCache := TDictionary<string, ID2D1Bitmap>.Create;
  FLinks := TList<THtmlLinkHit>.Create;
  FWords := TList<THtmlWordHit>.Create;
  FAutoScroll := TTimer.Create(Self);
  FAutoScroll.Enabled := False;
  FAutoScroll.Interval := 50;
  FAutoScroll.OnTimer := AutoScrollTick;
  FSelectable := True;
  FSelAnchor := -1;
  FSelAnchorCaret := 0;
  FSelFocus := -1;
  FSelFocusCaret := 0;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 400;
  Height := 300;
end;

destructor THtmlViewer.Destroy;
begin
  FWords.Free;
  FLinks.Free;
  FImgCache.Free;
  inherited;
end;

function THtmlViewer.LinkAt(AX, AY: Integer): string;
begin
  Result := '';

  for var I := 0 to FLinks.Count - 1 do
  begin
    if PtInRect(FLinks[I].Rect, Point(AX, AY)) then
    begin
      Exit(FLinks[I].Href);
    end;
  end;
end;

procedure THtmlViewer.DoLinkClick(const AHref: string);
begin
  var LDone := False;

  if Assigned(FOnLinkClick) then
  begin
    FOnLinkClick(Self, AHref, LDone);
  end;

  if LDone or not FOpenLinks then
  begin
    Exit;
  end;

  // 주의: 기본 프로그램에 맡긴다 — 어느 브라우저를 쓸지는 컴포넌트가 정할 일이 아니다.
  //   실패해도 <b>조용히 넘어간다</b>: 링크 하나가 안 열리는 것과 문서를 읽던 흐름이
  //   오류 상자로 끊기는 것 중 뒤가 더 나쁘다.
  System.ShellExecute.ShellOpen(AHref);
end;

procedure THtmlViewer.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  { 주의: <b>링크가 먼저다.</b> 링크 위에서 시작한 드래그까지 선택으로 삼으면 링크를
    누를 방법이 없어진다 — 이 컨트롤에서 가장 자주 하는 일이 링크 클릭이다. }
  var LHref := LinkAt(AX, AY);
  if LHref <> '' then
  begin
    DoLinkClick(LHref);
    Exit;
  end;

  { 주의: <b>스크롤바에서 시작한 끌기는 스크롤이다</b> — 베이스가 이미 처리했다. }
  if (not FSelectable) or IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  { 주의: <b>포커스를 가져온다</b> — 안 그러면 <c>Ctrl+C</c> 가 이 컨트롤에 오지 않는다.
    긁어 놓고 눌렀는데 아무 일도 안 일어나는 자리가 정확히 여기다. }
  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  FSelAnchor := WordAt(AX, AY, FSelAnchorCaret);
  FSelFocus := FSelAnchor;
  FSelFocusCaret := FSelAnchorCaret;
  FSelecting := FSelAnchor >= 0;
  Invalidate;
end;

procedure THtmlViewer.MouseUp(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited;

  FSelecting := False;
  FAutoScroll.Enabled := False;
end;

{ 지금 커서 자리로 선택 끝을 옮긴다. 끌기 중과 자동 스크롤이 <b>같은 길</b>을 쓴다. }
procedure THtmlViewer.TrackSelection(AX, AY: Integer);
begin
  var LCaret: Integer;
  var LNew := WordAt(AX, AY, LCaret);
  if (LNew >= 0) and ((LNew <> FSelFocus) or (LCaret <> FSelFocusCaret)) then
  begin
    FSelFocus := LNew;
    FSelFocusCaret := LCaret;
    Invalidate;
  end;
end;

{ 주의: <b>넘어간 거리에 비례해</b> 굴린다 — 한 칸씩만 굴리면 긴 문서에서 끝까지 가는 데
  한참 걸리고, 크게 고정하면 조금만 넘겨도 훌쩍 지나간다. }
procedure THtmlViewer.AutoScrollTick(ASender: TObject);
begin
  if not FSelecting then
  begin
    FAutoScroll.Enabled := False;
    Exit;
  end;

  var LPt := ScreenToClient(Mouse.CursorPos);
  var LDelta := 0;

  if LPt.Y < 0 then
  begin
    LDelta := LPt.Y;
  end
  else
  if LPt.Y > ClientHeight then
  begin
    LDelta := LPt.Y - ClientHeight;
  end;

  if LDelta = 0 then
  begin
    FAutoScroll.Enabled := False;
    Exit;
  end;

  { 8px 넘어가면 한 줄, 그 뒤로는 비례해서. 위로는 음수 그대로. }
  var LStep := LDelta;
  if Abs(LStep) > 60 then
  begin
    LStep := Sign(LStep) * 60;
  end;

  ScrollTop := ScrollTop + LStep;

  { 주의: <b>굴린 뒤에 다시 짚는다</b> — 낱말 사각형은 화면 좌표라 스크롤하면 그 아래
    글자가 바뀐다. 안 하면 커서를 멈춘 채로는 선택이 자라지 않는다.
    주의: <c>Invalidate</c> 로 새 자리가 채워지는 것은 다음 그리기이므로, 지금은 <b>지난
    프레임</b>의 자리로 짚는다 — 한 틱 늦을 뿐 어긋나지 않는다. }
  TrackSelection(LPt.X, Min(Max(LPt.Y, 0), ClientHeight - 1));
end;

{ 주의: <b>고를 수 있는 컨트롤은 키를 받아야 한다.</b> <c>Ctrl+C</c> 는 편집기 밖에서도
  「복사」로 굳어 있어, 긁어 놓고 그것을 누르는 것이 사람의 기본 동작이다. }
procedure THtmlViewer.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  if not (FSelectable and (ssCtrl in Shift)) then
  begin
    Exit;
  end;

  case Key of
    Ord('C'):
      begin
        CopyToClipboard;
        Key := 0;
      end;
    Ord('A'):
      begin
        SelectAll;
        Key := 0;
      end;
  end;
end;

{ 점이 든 낱말. 없으면 <b>그 줄에서 가장 가까운</b> 것을 준다.

  주의: <b>글자와 글자 사이에서 놓아도 잡혀야 한다</b> — 낱말 사이 공백이나 줄 끝 여백에서
    놓으면 <c>-1</c> 이 되어, 긁는 도중 선택이 <b>끊겼다 이어지며 깜빡인다</b>. }
{ 낱말 안에서 <b>글자 사이</b> 자리를 고른다.

  주의: <b>글자의 한가운데</b>를 넘으면 그 글자 뒤로 넘어간다 — 편집기가 캐럿을 놓는 규칙과
    같다. 왼쪽 끝을 기준으로 하면 글자를 고르려면 항상 한 칸 더 끌어야 한다. }
function CaretIn(const AWord: THtmlWordHit; AX: Integer): Integer;
begin
  Result := 0;

  for var I := 0 to High(AWord.Stops) do
  begin
    var LLeft := AWord.Rect.Left;
    if I > 0 then
    begin
      LLeft := AWord.Stops[I - 1];
    end;

    if AX < (LLeft + AWord.Stops[I]) div 2 then
    begin
      Exit;
    end;

    Result := I + 1;
  end;
end;

function THtmlViewer.WordAt(AX, AY: Integer; out ACaret: Integer): Integer;
begin
  Result := -1;
  ACaret := 0;

  var LBestDx := MaxInt;
  for var I := 0 to FWords.Count - 1 do
  begin
    var LR := FWords[I].Rect;

    if (AY < LR.Top) or (AY >= LR.Bottom) then
    begin
      Continue;
    end;

    if (AX >= LR.Left) and (AX < LR.Right) then
    begin
      ACaret := CaretIn(FWords[I], AX);
      Exit(FWords[I].Order);
    end;

    var LDx := Min(Abs(AX - LR.Left), Abs(AX - LR.Right));
    if LDx < LBestDx then
    begin
      LBestDx := LDx;
      Result := FWords[I].Order;
      { 주의: <b>낱말 밖이면 가까운 <u>끝</u>으로 붙인다</b> — 낱말 사이 공백에서 놓았을 때
        앞 낱말의 뒤나 뒤 낱말의 앞이 되어야 고른 범위가 자연스럽게 이어진다. }
      if AX >= LR.Right then
      begin
        ACaret := Length(FWords[I].Text);
      end
      else
      begin
        ACaret := 0;
      end;
    end;
  end;
end;

function THtmlViewer.CaretX(const AWord: THtmlWordHit; ACaret: Integer): Integer;
begin
  if ACaret <= 0 then
  begin
    Exit(AWord.Rect.Left);
  end;

  if ACaret > Length(AWord.Stops) then
  begin
    Exit(AWord.Rect.Right);
  end;

  Result := AWord.Stops[ACaret - 1];
end;

function THtmlViewer.SelRange(out AFromWord, AFromCaret,
  AToWord, AToCaret: Integer): Boolean;
begin
  Result := (FSelAnchor >= 0) and (FSelFocus >= 0);
  if not Result then
  begin
    Exit;
  end;

  AFromWord := FSelAnchor;
  AFromCaret := FSelAnchorCaret;
  AToWord := FSelFocus;
  AToCaret := FSelFocusCaret;

  { 위로/왼쪽으로 긁었으면 뒤집는다. }
  if (AToWord < AFromWord) or
     ((AToWord = AFromWord) and (AToCaret < AFromCaret)) then
  begin
    var LW := AFromWord;
    var LC := AFromCaret;
    AFromWord := AToWord;
    AFromCaret := AToCaret;
    AToWord := LW;
    AToCaret := LC;
  end;
end;

procedure THtmlViewer.SetSelectable(AValue: Boolean);
begin
  if FSelectable = AValue then
  begin
    Exit;
  end;

  FSelectable := AValue;
  if not FSelectable then
  begin
    SelectNone;
  end;
end;

procedure THtmlViewer.SelectAll;
begin
  if (not FSelectable) or (FWords.Count = 0) then
  begin
    Exit;
  end;

  FSelAnchor := FWords[0].Order;
  FSelAnchorCaret := 0;
  FSelFocus := FWords[FWords.Count - 1].Order;
  FSelFocusCaret := Length(FWords[FWords.Count - 1].Text);
  Invalidate;
end;

procedure THtmlViewer.SelectNone;
begin
  if (FSelAnchor < 0) and (FSelFocus < 0) then
  begin
    Exit;
  end;

  FSelAnchor := -1;
  FSelAnchorCaret := 0;
  FSelFocus := -1;
  FSelFocusCaret := 0;
  Invalidate;
end;

function THtmlViewer.SelectedText: string;
begin
  Result := '';

  var LFromW, LFromC, LToW, LToC: Integer;
  if not SelRange(LFromW, LFromC, LToW, LToC) then
  begin
    Exit;
  end;

  var LSb := TStringBuilder.Create;
  try
    var LPrevTop := Low(Integer);
    for var I := 0 to FWords.Count - 1 do
    begin
      var LW := FWords[I];
      if (LW.Order < LFromW) or (LW.Order > LToW) then
      begin
        Continue;
      end;

      { 양 끝 낱말만 잘라 낸다 — 가운데 것은 통째로. }
      var LA := 0;
      if LW.Order = LFromW then
      begin
        LA := LFromC;
      end;

      var LB := Length(LW.Text);
      if LW.Order = LToW then
      begin
        LB := LToC;
      end;

      if LB <= LA then
      begin
        Continue;
      end;

      { 붙은 조각은 띄우지 않는다 — 다음 줄에 그려졌어도 한 낱말, 한 코드 줄이다. }
      if (LSb.Length > 0) and not LW.Joined then
      begin
        { 주의: <b>줄이 바뀌었는지는 <c>Top</c> 으로 본다</b> — 렌더러가 낱말을 왼쪽부터
          채우므로 같은 줄이면 <c>Top</c> 이 같다. }
        if LW.Rect.Top <> LPrevTop then
        begin
          LSb.AppendLine;
        end
        else
        begin
          LSb.Append(' ');
        end;
      end;

      LSb.Append(Copy(LW.Text, LA + 1, LB - LA));
      LPrevTop := LW.Rect.Top;
    end;

    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

function THtmlViewer.Text: string;
begin
  Result := HtmlTextToPlain(FHtml);
end;

function THtmlViewer.CopyToClipboard: Boolean;
begin
  var LText := SelectedText;
  if LText = '' then
  begin
    LText := Text;
  end;

  Result := LText <> '';
  if Result then
  begin
    Clipboard.AsText := LText;
  end;
end;

procedure THtmlViewer.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  // 주의: <b>누를 수 있다는 것을 커서로 알린다</b> — 링크가 색만 다르면 그것이 글자 강조인지
  //   누를 수 있는 것인지 구별할 방법이 없다.
  if FSelecting then
  begin
    { 주의: <b>같은 값이면 다시 그리지 않는다</b> — 마우스가 움직일 때마다 무효화하면
      한 낱말 안에서 흔들기만 해도 문서 전체를 되그린다. }
    TrackSelection(AX, AY);

    { 주의: <b>가장자리를 벗어났으면 타이머에 넘긴다</b> — 마우스를 멈춰도 계속 굴러야 한다. }
    FAutoScroll.Enabled := (AY < 0) or (AY > ClientHeight);

    Exit;
  end;

  // 주의: <b>누를 수 있다는 것을 커서로 알린다</b> — 링크가 색만 다르면 그것이 글자 강조인지
  //   누를 수 있는 것인지 구별할 방법이 없다.
  if LinkAt(AX, AY) <> '' then
  begin
    Cursor := crHandPoint;
  end
  else
  if FSelectable and (not IsScrollBarHit(AX, AY)) then
  begin
    { 주의: 글자 위에서는 I 빔이다 — 고를 수 있다는 것을 알리는 유일한 신호다.
      주의: <b>스크롤바 위는 뺀다</b> — 거기서도 I 빔이면 <b>끌면 글자가 골라질 것처럼</b>
        보이는데 실제로는 스크롤이 잡힌다. 커서가 거짓말을 하는 셈이다. }
    Cursor := crIBeam;
  end
  else
  begin
    Cursor := crDefault;
  end;
end;

function THtmlViewer.GetImage(const APath: string): ID2D1Bitmap;
begin
  if FImgCache.TryGetValue(APath, Result) then
    Exit;
  Result := nil;
  var LPath := APath;
  { http(s) URL 은 파일 로드 불가 → nil(대체 텍스트). 상대경로는 BasePath 기준. }
  if not (LPath.StartsWith('http://', True) or LPath.StartsWith('https://', True)) then
  begin
    if (FBasePath <> '') and (not TPath.IsPathRooted(LPath)) then
      LPath := TPath.Combine(FBasePath, LPath);
    Result := D2D.CreateBitmapFromFile(LPath);
  end;
  FImgCache.AddOrSetValue(APath, Result);   { nil 도 캐시 — 재시도 방지 }
end;

function THtmlViewer.DocColors: THtmlDocColors;
begin
  Result.Text      := Theme('text');
  Result.Secondary := Theme('text.secondary');
  Result.Link      := Theme('accent');
  Result.Code      := Theme('text');
  var LBg := Theme('bg');
  Result.CodeBg    := LBg.SubtleContrast;   { 배경 대비 살짝 어둡/밝은 코드 배경 }
  Result.QuoteBar  := Theme('accent');
  Result.Rule      := Theme('border');
end;

procedure THtmlViewer.LoadFromStream(AStream: TStream; AAsMarkdown: Boolean);
var
  LSL: TStringList;
begin
  LSL := TStringList.Create;
  try
    LSL.LoadFromStream(AStream, TEncoding.UTF8);
    if AAsMarkdown then
      SetMarkdown(LSL.Text)
    else
      SetHtml(LSL.Text);
  finally
    LSL.Free;
  end;
end;

procedure THtmlViewer.LoadFromFile(const AFileName: string; AAsMarkdown: Boolean);
begin
  var LStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    LoadFromStream(LStream, AAsMarkdown);
  finally
    LStream.Free;
  end;
end;

procedure THtmlViewer.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 둥근 모서리 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 네 귀퉁이에 직전 내용이 남는다
    (스타일이 Radius 를 주지 않으면 각진 사각이라 아무 일도 없다). }
  D2D.Clear(ParentBgColor);

  { 주의: 디바이스 로스 감지 — 렌더타깃이 재생성되면 캐시된 ID2D1Bitmap 은 전부 무효다.
    RenderTarget 은 in-place 재생성되어 D2D 포인터는 불변이므로 DeviceGeneration 으로 감지한다.
    ※ GetImage 가 실패한 경로도 nil 로 캐시해 두는데(재시도 방지), 여기서 함께 비워지므로
      디바이스 로스마다 한 번씩은 재시도하게 된다 — 손실 자체가 드물어 문제되지 않는다. }
  if D2D.DeviceGeneration <> FLastDeviceGen then
  begin
    FImgCache.Clear;
    FLastDeviceGen := D2D.DeviceGeneration;
  end;

  { 콘텐츠 배경 box — 미지정 시 기존 Theme('bg') = 회귀 0. ResolvedStyle 은 블록
    렌더 밖에서 1회만 호출(핫패스). 문서 블록 렌더는 기존 색 그대로 — 무변경. }
  var LStyle := ResolvedStyle(ssNormal);
  StyleFillBox(ClientRect, LStyle, Theme('bg'));

  D2D.SetFont(Font.Name, Font.Size);

  var LColors := DocColors;
  var LCR := ContentRect;
  var LImgFn: TFunc<string, ID2D1Bitmap> :=
    function(APath: string): ID2D1Bitmap
    begin
      Result := GetImage(APath);
    end;

  { 측정 — 폭(워드랩) 기준 전체 높이 산출 후 콘텐츠 크기 갱신 }
  var LH := THtmlRenderer.RenderDoc(D2D, FBlocks, LCR, 0, Font.Name, Font.Size,
    FMonoFont, LColors, True, LImgFn, FContentMarginX, FContentMarginY);
  if LH <> FLastContentH then
  begin
    FLastContentH := LH;
    SetContentSize(LCR.Width, LH);
  end;

  { 렌더 (스크롤 적용) }
  // 주의: 링크 자리는 <b>그릴 때마다</b> 새로 담는다 — 스크롤·크기 변경으로 화면 좌표가
  //   바뀌므로, 지우지 않고 쌓으면 옛 자리가 계속 눌린다.
  FLinks.Clear;
  FWords.Clear;
  THtmlRenderer.RenderDoc(D2D, FBlocks, LCR, ScrollTop, Font.Name, Font.Size,
    FMonoFont, LColors, False, LImgFn, FContentMarginX, FContentMarginY, FLinks,
    FWords);

  { ── 고른 자리 강조 ────────────────────────────────────────────────────
    주의: <b>글자 <u>위에</u> 반투명으로 덮는다</b> — 보통의 선택은 배경을 칠하고 글자를
      반전하지만, 이 렌더러는 <b>한 번에 그리면서</b> 낱말 자리를 알려 주므로 글자보다
      먼저 칠할 방법이 없다. 지난 프레임의 자리를 쓰면 스크롤할 때 한 프레임 늦어
      <b>강조가 따라 흔들린다</b>. 형광펜처럼 덮는 편이 정확하고 읽기도 된다.
    주의: <c>0.28</c> 은 글자가 또렷하게 남는 선에서 고른 범위가 분명히 보이는 값이다. }
  var LFromW, LFromC, LToW, LToC: Integer;
  if SelRange(LFromW, LFromC, LToW, LToC) then
  begin
    var LSelCol := Theme('accent');

    { 주의: 포커스가 없으면 강조를 죽인다(Windows 표준) — 그대로 진하면 키보드가 지금 어디로
      가는지 알 수 없다. 지우지는 않는다(고른 자리는 여전히 읽혀야 한다). }
    var LSelAlpha: Single := 0.28;
    if not Focused then
    begin
      LSelAlpha := 0.13;
    end;

    { 주의: <b>줄마다 <u>한 덩이</u>로 칠한다.</b> 낱말 사각형을 그대로 칠하면 낱말
      사이 공백이 <b>흰 띠로 남아</b> 강조가 글자마다 끊겨 보인다 — 고른 범위가
      어디부터 어디까지인지 읽히지 않는다.
      주의: 줄을 가르는 것은 <c>Rect.Top</c> 이다(렌더러가 왼쪽부터 채우므로 같은 줄이면
      같은 값). 그 줄에서 <b>가장 왼쪽과 가장 오른쪽</b>을 찾아 한 번에 칠한다.
      주의: <b>중간 줄은 줄 끝까지</b> 늘린다 — 여러 줄에 걸친 선택은 오른쪽이 들쭉날쭉하면
      한 덩이로 안 보인다. 마지막 줄만 고른 자리에서 끊는다. }
    var LI := 0;
    while LI < FWords.Count do
    begin
      if (FWords[LI].Order < LFromW) or (FWords[LI].Order > LToW) then
      begin
        Inc(LI);
        Continue;
      end;

      var LTop := FWords[LI].Rect.Top;
      var LBottom := FWords[LI].Rect.Bottom;
      var LX1 := MaxInt;
      var LX2 := -MaxInt;
      var LLastOnLine := False;

      { 같은 줄에 있는 고른 조각을 모두 훑는다. }
      while (LI < FWords.Count) and (FWords[LI].Rect.Top = LTop) do
      begin
        var LW := FWords[LI];
        if (LW.Order >= LFromW) and (LW.Order <= LToW) then
        begin
          var LA := LW.Rect.Left;
          if LW.Order = LFromW then
          begin
            LA := CaretX(LW, LFromC);
          end;

          var LB := LW.Rect.Right;
          if LW.Order = LToW then
          begin
            LB := CaretX(LW, LToC);
            LLastOnLine := True;
          end;

          LX1 := Min(LX1, LA);
          LX2 := Max(LX2, LB);
          LBottom := Max(LBottom, LW.Rect.Bottom);
        end;

        Inc(LI);
      end;

      if LX2 > LX1 then
      begin
        { 아래로 이어지는 줄이면 오른쪽 끝까지. }
        if not LLastOnLine then
        begin
          LX2 := Max(LX2, LCR.Right - MulDiv(FContentMarginX, D2D.PPI, 96));
        end;

        D2D.FillRect(Rect(LX1, LTop, LX2, LBottom), LSelCol, LSelAlpha);
      end;
    end;
  end;

  { 포커스 표시 — 항목 커서를 그릴 자리가 없는 문서형 뷰어라 <b>테두리</b>로 알린다.

    주의: <b>강조 테두리가 아니라 점선이다</b>. 굵은 <c>border.focus</c> 선을 두르면
    <b>선택되거나 강조된 영역</b>처럼 보여 「왜 이 상자만 강조돼 있나」로 읽힌다. 포커스를 점선으로
    알리는 것은 Windows 의 오랜 규칙이고, 이 라이브러리의 단추(<c>TButton</c>)·
    플랫 단추도 같은 표시를 쓴다 — 컨트롤마다 다른 것이 그 자체로 어색하다.

    주의: <b>그런데 <c>Border</c> 를 끈 뷰어에는 그리지 않는다</b>.
    점선이 윤곽을 그대로 따라가므로 테두리가 없는 뷰어에서는 <b>없던 상자가 생긴</b> 것으로
    읽힌다(표를 둘러싼 또 하나의 테두리처럼). 판단은
    <c>DrawFocusBorder</c> 가 한다. }
  if Focused then
  begin
    var LInset := Sc(2);
    DrawFocusBorder(
      Rect(ClientRect.Left + LInset, ClientRect.Top + LInset,
           ClientRect.Right - LInset, ClientRect.Bottom - LInset),
      Theme('text'), 0.55);
  end;

  PaintScrollBars(D2D);
end;

procedure THtmlViewer.Reparse;
begin
  FBlocks := HtmlParseDoc(FHtml, DocColors);
  FLastContentH := -1;
  Invalidate;
end;

procedure THtmlViewer.SetContentMarginX(AValue: Integer);
begin
  if FContentMarginX <> AValue then
  begin
    FContentMarginX := AValue;
    FLastContentH := -1;
    Invalidate;
  end;
end;

procedure THtmlViewer.SetContentMarginY(AValue: Integer);
begin
  if FContentMarginY <> AValue then
  begin
    FContentMarginY := AValue;
    FLastContentH := -1;
    Invalidate;
  end;
end;

procedure THtmlViewer.SetHtml(const AValue: string);
begin
  FHtml := AValue;
  Reparse;
end;

procedure THtmlViewer.SetMarkdown(const AValue: string);
begin
  FHtml := MarkdownToHtml(AValue);
  Reparse;
end;

procedure THtmlViewer.ThemeChanged;
begin
  inherited;
  Reparse;   { 색상 토큰이 런에 박히므로 재파싱 }
end;

function THtmlViewer.UIARole: TUIARole;
begin
  Result := urDocument;
end;

function THtmlViewer.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function THtmlViewer.UIAValue: string;
begin
  Result := FHtml;
end;

function THtmlViewer.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue, upScroll];
end;

function THtmlViewer.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure THtmlViewer.UIAInvoke;
begin
  // Invoke 패턴 미지원(no-op).
end;

function THtmlViewer.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure THtmlViewer.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function THtmlViewer.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure THtmlViewer.UIASetValue(const AValue: string);
begin
  // 읽기 전용 뷰어 — Value 설정 무시(no-op).
end;

function THtmlViewer.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure THtmlViewer.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure THtmlViewer.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure THtmlViewer.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function THtmlViewer.UIASelected: Boolean;
begin
  Result := False;
end;

procedure THtmlViewer.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure THtmlViewer.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function THtmlViewer.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure THtmlViewer.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function THtmlViewer.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure THtmlViewer.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'THtmlViewer (IEditTarget)'}
function THtmlViewer.CanCut: Boolean;
begin
  Result := False;
end;

function THtmlViewer.CanCopy: Boolean;
begin
  Result := True;
end;

function THtmlViewer.CanPaste: Boolean;
begin
  Result := False;
end;

function THtmlViewer.CanDelete: Boolean;
begin
  Result := False;
end;

function THtmlViewer.CanSelectAll: Boolean;
begin
  Result := True;
end;

procedure THtmlViewer.EditCut;
begin
end;

procedure THtmlViewer.EditCopy;
begin
  CopyToClipboard;
end;

procedure THtmlViewer.EditPaste;
begin
end;

procedure THtmlViewer.EditDelete;
begin
end;

procedure THtmlViewer.EditSelectAll;
begin
  SelectAll;
end;
{$ENDREGION}

end.
