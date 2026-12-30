{ A code editor for Markdown source.

  Warning: it is the partner of the WYSIWYG editor (<c>TMarkdownEditor</c>), not part of it. That one is a
  page drawn by WebView2 and has no "lines and columns"; this one is a character grid: folding, fence recognition,
  line colors, table alignment and drawing lines with arrows all make sense only with a grid, so they are here.

  Warning: only the format kinds (<c>TMarkdownFormat</c>) are taken from that one. The same command (bold,
  heading, list) must mean the same on both screens, and two copies of the kinds are bound to diverge.

  Warning: it does not read settings by itself. Highlighting and heading color are received through
  <c>SyntaxHighlight</c> and <c>HeadingColor</c>: a component that knew a particular app's settings store could not
  be used outside that app. }
unit Vcl.TextEditor.MarkdownSource;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.UITypes,
  Vcl.Graphics,
  Vcl.TextEditor,                     { TCustomTextEditor: the argument of AssignEditorSettings }
  Vcl.TextEditor.Types,               { TTextEditorCustomLineColorsEvent }
  Vcl.TextEditor.MarkdownScan,        { Source scanning: headings, fences, foldable sections }
  Vcl.TextEditor.BoxDraw,             { TLineDir: direction when drawing lines with the arrow keys }
  Vcl.TextEditor.CodeEditor,
  { Warning: the WYSIWYG unit is no longer used. Only for the format kinds <c>Vcl.MarkdownEditor</c> was used,
    and that unit has the whole web bundle embedded in it (2.1MB), so even programs using only the source
    editor carried it. The kinds are still the same as the WYSIWYG ones: now both look at this unit. }
  Vcl.MarkdownTypes;                { TMarkdownFormat: the same format kinds as the WYSIWYG editor }
{$ENDREGION}

const
  /// <summary>Deepest level of Markdown headings.</summary>
  MD_HEADING_LEVELS = 6;

type
  /// <summary>Kind of folding command.</summary>
  TMdFoldAction = (
    /// <summary>Folds the section containing the cursor.</summary>
    mdfaCollapse,
    /// <summary>Expands the section containing the cursor.</summary>
    mdfaExpand,
    /// <summary>Folds all.</summary>
    mdfaCollapseAll,
    /// <summary>Expands all.</summary>
    mdfaExpandAll,
    /// <summary>Folds down to heading <c>ALevel</c>: deeper ones are left as is.</summary>
    mdfaToLevel
  );

  /// <summary>Color per heading level: indices 1~6.</summary>
  TMdHeadingColors = array[1..MD_HEADING_LEVELS] of TColor;

  /// <summary>A code editor for Markdown source.</summary>
  /// <remarks>See the unit header.</remarks>
  TMarkdownSourceEditor = class(TCodeEditor)
  private
    /// <summary>Whether in the mode that draws lines with the arrow keys.</summary>
    FBoxDrawing: Boolean;
    /// <summary>Whether in the middle of drawing a line: keeps it from being caught by the caret movement it made
///   itself.</summary>
    FBoxDrawBusy: Boolean;
    /// <summary>Opening line of the fence block containing the caret (-1 if outside): hiding is asked again only when
///   entering or leaving a block.</summary>
    FCaretFenceOpen: Integer;
    FDefaultFenceLanguage: string;
    /// <summary>Per line, "is it inside a fenced code block".</summary>
    FFenceLines: TArray<Boolean>;
    /// <summary>Per line, its role in a fence block: made in the same pass as <see cref="FFenceLines"/>.</summary>
    FFenceRoles: TArray<TMdFenceRole>;
    /// <summary>Source seen when <see cref="FFenceLines"/> was made: not scanned again if unchanged.</summary>
    FFenceText: string;
    /// <summary>Number of lines occupied by front matter (<see cref="MdFrontMatterEnd"/>). 0 = none.</summary>
    FFrontMatterEnd: Integer;
    FHeadingColors: TMdHeadingColors;
    /// <summary>Answer of <see cref="CanFold"/> and <see cref="HasHeadings"/> (0 = unknown, 1 = no, 2 = yes).</summary>
    /// <remarks>Warning: 0 is "unknown": fields start at 0, so the constructor need not set it.</remarks>
    FProbeFold: Integer;
    FProbeHead: Integer;
    /// <summary>Source seen when the two answers above were given: if it differs, both become unknown.</summary>
    FProbeText: string;
    /// <summary>The line color callback that was there before we hooked: must be called on.</summary>
    FOrigLineColors: TTextEditorCustomLineColorsEvent;
    /// <summary>Per line, "its level if it is an underline heading" (0 otherwise).</summary>
    FSetextLines: TArray<Byte>;
    FSyntaxHighlight: Boolean;
    /// <summary>When a to-do box was clicked and toggled (GetTickCount). 0 = none: used to swallow the double-click that
///   follows.</summary>
    FTaskClickTick: Cardinal;

    FOnBlocksRescanned: TNotifyEvent;
    FOnBoxDrawingChanged: TNotifyEvent;
    function  BoxDrawCharAt(ALine, ACol: Integer): Char;
    function  GetHeadingColor(ALevel: Integer): TColor;
    procedure BoxDrawAddLine(ALastLine: Integer);
    procedure BoxDrawCell(ALine, ACol: Integer; ADir: TLineDir; AAdd: Boolean);
    procedure HandleLineColors(const ASender: TObject; const ALine: Integer;
      var AUseColors: Boolean; var AForeground: TColor; var ABackground: TColor);
    procedure SetHeadingColor(ALevel: Integer; AValue: TColor);
    procedure SetSyntaxHighlight(AValue: Boolean);
    /// <summary>If the source changed, discards the memory of <see cref="CanFold"/> and
///   <see cref="HasHeadings"/>.</summary>
    procedure SyncProbeText;
  protected
    /// <summary>Intercepts arrows and <c>Esc</c> in line drawing mode.</summary>
    /// <remarks>
    ///   Warning: with <c>Shift</c> held it erases. With <c>Ctrl</c> or <c>Alt</c> mixed in it passes them on:
    ///   it does not take away editor behavior such as word movement.
    /// </remarks>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    /// <summary>[SC] Swallows the double-click that follows a click on a to-do box: word selection would happen at the old
///   caret position.</summary>
    procedure DblClick; override;
    /// <summary>[SC] Asks for hiding again when the caret enters or leaves a fence block.</summary>
    /// <remarks>Warning: the live preview expands the fence lines wherever in the block the caret is: the core's
    ///   revealing knows only the caret line and selection lines, so it does not repaint fence lines outside
    ///   them.</remarks>
    procedure DoCaretMoved; override;
    /// <summary>[SC] Clicking the box glyph of a to-do line that is not expanded toggles the box without moving the
///   caret.</summary>
    /// <remarks>Warning: intercepted before caret movement: once the caret enters, the line expands into source
    ///   and the clicked box disappears.</remarks>
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>[SC] Carries the look over: in addition to the ancestor's, the heading level colors and syntax color
///   on.</summary>
    /// <param name="ASource">Editor to copy from.</param>
    /// <remarks>Block structure (fences, front matter, underline headings) comes from the text and is not carried over:
    ///   after binding, scan with <see cref="RebuildFenceLines"/> (the place the app calls when typing
    ///   pauses).</remarks>
    procedure AssignEditorSettings(const ASource: TCustomTextEditor); override;

    /// <summary>Aligns the vertical borders of box tables.</summary>
    /// <returns>True if at least one line changed.</returns>
    /// <remarks>
    ///   Warning: the range to align is decided by <see cref="BoxTableRange"/> (the selection, otherwise the fence
    ///   block containing the cursor).
    ///   Warning: the viewed position is restored as is: box table lines are long, and if the cursor goes to the
    ///   end of the last line the editor drags the screen sideways.
    /// </remarks>
    function  AlignBoxTable: Boolean;
    /// <summary>Executes a folding command.</summary>
    /// <param name="AAction">What to do.</param>
    /// <param name="ALevel">Heading level to fold for <c>mdfaToLevel</c>.</param>
    /// <returns>True if executed. False if folding is off.</returns>
    function  ApplyFold(AAction: TMdFoldAction; ALevel: Integer = 0): Boolean;
    /// <summary>Applies Markdown formatting to the selected text (or selected lines).</summary>
    /// <param name="AFormat">Format to apply. If <see cref="FormatSupported"/> is False, nothing happens.</param>
    /// <returns>True if the source changed.</returns>
    /// <remarks>
    ///   Warning: inline marks (bold, italic, strikethrough, code) are toggles: if already wrapped, they are
    ///   removed.
    ///   Warning: giving a heading the same level again returns it to body text (the same rule as the WYSIWYG toggle).
    /// </remarks>
    function  ApplyFormat(AFormat: TMarkdownFormat): Boolean;
    /// <summary>Whether <see cref="AlignBoxTable"/> has something to do at the current position.</summary>
    /// <remarks>Warning: it uses the very test the command uses: enabling and acting must see the same thing for
    ///   "enabled but nothing happens" to be structurally gone.</remarks>
    function  CanAlignBoxTable: Boolean;
    /// <summary>Whether there is at least one section to fold and folding is on.</summary>
    function  CanFold: Boolean;
    /// <summary>Inner range of the fenced code block containing the cursor (fence lines excluded).</summary>
    /// <param name="AFirst">First line (from 0).</param>
    /// <param name="ALast">Last line (inclusive).</param>
    /// <returns>True if inside a block and the inside is three lines or more.</returns>
    /// <summary>[SC] Range of the fenced code block containing the line (including the opening and closing fence
    /// lines).</summary>
    /// <param name="ALine">0-based line.</param>
    /// <param name="AOpen">Opening fence line.</param>
    /// <param name="AClose">Closing fence line. For an unclosed block, the block's last line.</param>
    /// <returns>True if inside a code block. False if outside or out of range (both values -1).</returns>
    /// <remarks>Warning: based on the source last scanned by <see cref="RebuildFenceLines"/> (same as
    ///   <see cref="IsCodeBlockLine"/>).</remarks>
    function  FenceBlockAt(ALine: Integer; out AOpen, AClose: Integer): Boolean;
    function  FenceBlockRange(out AFirst, ALast: Integer): Boolean;
    /// <summary>[SC] The role of a line within a fence block.</summary>
    /// <param name="ALine">0-based line.</param>
    /// <returns>Opening line, content or closing line. <c>mfrNone</c> if outside a block or out of range.</returns>
    function  FenceRole(ALine: Integer): TMdFenceRole;
    /// <summary>Whether that format can be applied on the source screen.</summary>
    /// <param name="AFormat">Format to check.</param>
    /// <returns>True if it can be applied.</returns>
    /// <remarks>Warning: this is the only list: enabling and execution must see the same thing so that no item
    ///   arises that "can be pressed but does nothing".</remarks>
    class function FormatSupported(AFormat: TMarkdownFormat): Boolean;
    /// <summary>Goes to the next (or previous) heading line.</summary>
    /// <param name="ANext">True downward, False upward.</param>
    /// <returns>True if moved.</returns>
    /// <remarks>Warning: the heading line the cursor sits on is not "previous": going to it would look as if
    ///   pressing the key did nothing.</remarks>
    function  GoToHeading(ANext: Boolean): Boolean;
    /// <summary>Whether there is at least one heading.</summary>
    function  HasHeadings: Boolean;
    /// <summary>The heading list of the current source.</summary>
    /// <returns>The headings (line numbers from 0). An empty array if none.</returns>
    /// <remarks>Warning: no table of contents <u>screen</u> is made: whether to show it as a tree or a list is
    ///   up to the user. The component answers only what there is.</remarks>
    function  Headings: TMdHeadings;
    /// <summary>Inserts an empty Markdown table.</summary>
    /// <param name="ARows">Number of rows (including the header row).</param>
    /// <param name="ACols">Number of columns.</param>
    /// <returns>True if inserted.</returns>
    /// <remarks>Warning: if text sits right above the table, Markdown reads the table as part of the paragraph, so a
    ///   blank line is put first when needed.</remarks>
    function  InsertTable(ARows, ACols: Integer): Boolean;
    /// <summary>Whether the line is inside a fenced code block (including the opening and closing fence lines).</summary>
    /// <param name="ALine">0-based line.</param>
    /// <returns>True if inside a code block. False if out of range.</returns>
    /// <remarks>Warning: <see cref="RebuildFenceLines"/> rescans when typing pauses: in between the answer is a beat
    ///   stale.</remarks>
    function  IsCodeBlockLine(ALine: Integer): Boolean;
    /// <summary>Whether the line is in the YAML front matter at the head of the document (including the opening and
///   closing <c>---</c>).</summary>
    /// <param name="ALine">0-based line.</param>
    /// <returns>True if inside the front matter. False if out of range.</returns>
    function  IsFrontMatterLine(ALine: Integer): Boolean;
    /// <summary>Opens the auto completion popup now and reports whether it could.</summary>
    /// <returns>True if auto completion was on and it was attempted.</returns>
    /// <remarks>
    ///   Warning: the ancestor's <c>ShowCompletion</c> actually opens it: here only focus is taken care of
    ///   and whether it is off is checked. The ancestor's is a <c>procedure</c> and does not report "did it open", but
    ///   the caller (a menu) has to say so if it could not: backing off silently is experienced by the user as "the key
    ///   is dead".
    /// </remarks>
    function  TryShowCompletion: Boolean;
    /// <summary>Turns line drawing mode on or off.</summary>
    /// <returns>The state after toggling.</returns>
    function  ToggleBoxDrawing: Boolean;
    /// <summary>[SC] Toggles the box of a to-do line (<c>- [ ]</c>, <c>- [x]</c>): changes one character of the
///   source.</summary>
    /// <param name="ALine">0-based line.</param>
    /// <returns>True if it was a to-do line and was changed. False if read-only, out of range or not a to-do.</returns>
    /// <remarks>Warning: recorded as one undo step and <c>OnChange</c> is sent. The caret stays where it was (the
    ///   selection is cleared): moving the caret to that line would expand it into source in the live preview and the
    ///   clicked box would disappear.
    ///   Warning: to-dos inside quotes (<c>&gt;</c>) are handled too. <c>x</c>/<c>X</c> in the box becomes blank, blank
    ///   becomes <c>x</c>.</remarks>
    function  ToggleTask(ALine: Integer): Boolean;
    /// <summary>Wraps the selected text in <paramref name="AMark"/>. If already wrapped, removes it.</summary>
    /// <param name="AMark">Mark to put before and after (<c>**</c>, <c>`</c> and so on).</param>
    /// <returns>True if the source changed.</returns>
    function  WrapSelection(const AMark: string): Boolean;

    /// <summary>One arrow press: draws a line on the current cell and the destination cell and moves the caret.</summary>
    /// <param name="ADir">Direction of travel.</param>
    /// <param name="AErase">True erases instead of drawing.</param>
    /// <returns>True if we handled this key (also True when swallowed for being out of range).</returns>
    /// <remarks>
    ///   Warning: two cells are changed together: going right, the current cell becomes "connects right" and the
    ///   destination "connects left", because one segment spans two cells.
    ///   Warning: trying to go out downward makes a blank line: stopping there would require turning the mode
    ///   off, making a line, turning it on again and finding the place, which breaks the flow.
    /// </remarks>
    function  BoxDrawStep(ADir: TLineDir; AErase: Boolean): Boolean;
    /// <summary>Line range where lines can be drawn.</summary>
    /// <param name="AFirst">First line.</param>
    /// <param name="ALast">Last line.</param>
    /// <returns>True if there is somewhere to draw.</returns>
    /// <remarks>Warning: not confined to code blocks: this editor also opens files with no fences at all, such
    ///   as <c>.txt</c> and <c>.log</c>, and those are where drawing tables with characters happens most.</remarks>
    function  BoxDrawRange(out AFirst, ALast: Integer): Boolean;
    /// <summary>Line range for aligning box tables.</summary>
    /// <param name="AFirst">First line.</param>
    /// <param name="ALast">Last line.</param>
    /// <returns>True if there is a range to align.</returns>
    function  BoxTableRange(out AFirst, ALast: Integer): Boolean;
    /// <summary>Clears the selection leaving only the caret.</summary>
    /// <remarks>Warning: text written through <c>SelectedText</c> stays selected: left so, the next input begins
    ///   by deleting it.</remarks>
    procedure CollapseSelection;
    /// <summary>Rescans fences, underline headings and foldable sections.</summary>
    /// <remarks>Warning: does nothing if the source is unchanged: it is called every time typing pauses.</remarks>
    procedure RebuildFenceLines;
    /// <summary>Loads the foldable sections into the editor again.</summary>
    /// <remarks>Warning: must also be called right after turning folding on for the sections to appear then.</remarks>
    procedure RebuildFoldRanges;
    /// <summary>Replaces lines <paramref name="AFirst"/>~<paramref name="ALast"/>.</summary>
    /// <param name="AFirst">First line.</param>
    /// <param name="ALast">Last line (inclusive).</param>
    /// <param name="ANewLines">Lines to insert.</param>
    /// <remarks>Warning: replaced through a selection: writing into <c>Lines[]</c> directly is not recorded in
    ///   undo history, so Ctrl+Z skips just those lines. Warning: recorded as one undo step (wrapped in a
    ///   batch).</remarks>
    procedure ReplaceLines(AFirst, ALast: Integer; const ANewLines: TArray<string>);
    /// <summary>The level (1 or 2) if it is an underline (Setext) heading line, otherwise 0.</summary>
    /// <param name="ALine">0-based line. Warning: the underline line itself is 0: whether it is an underline line is
    ///   <c>SetextLevel(ALine - 1) &gt; 0</c>.</param>
    /// <returns>Heading level. 0 if out of range.</returns>
    function  SetextLevel(ALine: Integer): Integer;
    /// <summary>If the text below <paramref name="ALine"/> is underline heading notation, separates them with a blank
///   line.</summary>
    /// <param name="ALine">The line text was just put into.</param>
    /// <remarks>
    ///   Warning: keeps a separator from turning into a heading underline. In CommonMark, <c>---</c> and
    ///   <c>===</c> are not a separator if the line right above is ordinary text but an underline that makes
    ///   that line a heading: the moment something is put into the blank line right above a separator, the inserted
    ///   text silently becomes <c>h2</c>.
    /// </remarks>
    procedure SplitSetextUnderline(ALine: Integer);
    /// <summary>Turns line drawing mode off (nothing happens if it is off).</summary>
    procedure StopBoxDrawing;

    /// <summary>Whether in the mode that draws lines with the arrow keys now.</summary>
    property BoxDrawing: Boolean read FBoxDrawing;
    /// <summary>Color to draw heading level <paramref name="ALevel"/> (1~6) with.</summary>
    /// <remarks>Warning: underline headings use the same color too: a different color just because the notation
    ///   differs would be another lie.</remarks>
    property HeadingColor[ALevel: Integer]: TColor read GetHeadingColor write SetHeadingColor;
  published
    /// <summary>Language name written on the fence opened by the "코드 블록" format (<c>mdfCodeBlock</c>). Default empty
///   string (not written).</summary>
    /// <remarks>Example: with <c>'text'</c> it opens with <c>```text</c>: a fence without a language is warned by the
    ///   lint (MD040).</remarks>
    property DefaultFenceLanguage: string read FDefaultFenceLanguage write FDefaultFenceLanguage;
    /// <summary>Whether to draw underline headings in heading color.</summary>
    /// <remarks>Warning: highlight definitions (the highlighter) see only one line and so cannot catch underline
    ///   headings: this is the switch that fills that. Where the highlighter is turned off, turn this off
    ///   too.</remarks>
    property SyntaxHighlight: Boolean read FSyntaxHighlight write SetSyntaxHighlight default True;

    /// <summary>[SC] <see cref="RebuildFenceLines"/> saw the source had changed and rescanned the block
///   structure.</summary>
    /// <remarks>Comes once after typing pauses: the place to re-place what hangs on lines (picture preview
    ///   slots).</remarks>
    property OnBlocksRescanned: TNotifyEvent read FOnBlocksRescanned write FOnBlocksRescanned;
    /// <summary>Line drawing mode was turned on or off.</summary>
    property OnBoxDrawingChanged: TNotifyEvent read FOnBoxDrawingChanged write FOnBoxDrawingChanged;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,       { VK_LEFT 등 }
  Vcl.WinControls,         { [SC] mbLeft — System.UITypes 의 것은 범위 열거라 이름만으로는 못 부른다 }
  Vcl.TextEditor.BoxTable,  { ExpandTabs·AlignBoxTableLines }
  Vcl.Themes;              { BlendColor — 코드 블록 배경을 테마에서 뽑는다 }
{$ENDREGION}

const
  /// <summary>코드 블록 배경을 본문 색 쪽으로 당기는 정도.</summary>
  /// <remarks>주의: <b>상수 회색을 박지 않는다</b> — 어두운 테마에서 코드 블록만 허옇게 뜬다.</remarks>
  CODE_BLOCK_TINT = 0.06;

type
  /// <summary>줄 맨 앞에 붙은 마크다운 표식의 갈래.</summary>
  TMdLinePrefix = (
    mlpNone,
    mlpHeading,
    mlpQuote,
    mlpBullet,
    mlpOrdered,
    mlpTask
  );

{ 이 서식이 <b>제목</b>이면 그 수준(본문은 0), 제목이 아니면 -1. }
function HeadingLevelOfFormat(AFormat: TMarkdownFormat): Integer;
begin
  case AFormat of
    mdfParagraph: Result := 0;
    mdfH1: Result := 1;
    mdfH2: Result := 2;
    mdfH3: Result := 3;
    mdfH4: Result := 4;
    mdfH5: Result := 5;
    mdfH6: Result := 6;
  else
    Result := -1;
  end;
end;

{ 줄 맨 앞의 <c>#</c> 개수(제목이 아니면 0). }
function HeadingLevelOfLine(const ALine: string): Integer;
begin
  Result := 0;

  var LText := ALine.TrimLeft;

  while (Result < Length(LText)) and (LText[Result + 1] = '#') do
  begin
    Inc(Result);
  end;

  { <c>#</c> 뒤에 공백이 없으면 제목이 아니다(<c>#태그</c> 같은 글자). }
  if (Result = 0) or (Result > MD_HEADING_LEVELS) or
    ((Result < Length(LText)) and (LText[Result + 1] <> ' ')) then
  begin
    Result := 0;
  end;
end;

{ 줄 맨 앞에 붙은 표식의 갈래. }
function LinePrefixOf(const ALine: string): TMdLinePrefix;
begin
  var LText := ALine.TrimLeft;

  if HeadingLevelOfLine(ALine) > 0 then
  begin
    Exit(mlpHeading);
  end;

  if LText.StartsWith('>') then
  begin
    Exit(mlpQuote);
  end;

  { 주의: <b>할 일 목록을 글머리표보다 먼저 본다</b> — <c>- [ ] </c> 는 <c>- </c> 로 시작하므로,
    순서를 뒤집으면 할 일이 늘 글머리표로 읽혀 토글이 한쪽으로만 돈다. }
  if LText.StartsWith('- [ ] ') or LText.StartsWith('- [x] ') or LText.StartsWith('- [X] ') then
  begin
    Exit(mlpTask);
  end;

  if LText.StartsWith('- ') or LText.StartsWith('* ') or LText.StartsWith('+ ') then
  begin
    Exit(mlpBullet);
  end;

  var LDigits := 0;

  while (LDigits < Length(LText)) and CharInSet(LText[LDigits + 1], ['0'..'9']) do
  begin
    Inc(LDigits);
  end;

  if (LDigits > 0) and (LDigits + 1 < Length(LText)) and
    (LText[LDigits + 1] = '.') and (LText[LDigits + 2] = ' ') then
  begin
    Exit(mlpOrdered);
  end;

  Result := mlpNone;
end;

{ 줄에서 표식을 걷어 낸 알맹이. 주의: 표식을 <b>바꾸는</b> 것이지 덧붙이는 것이 아니므로,
  무엇을 붙이든 먼저 이것을 거친다. }
function StripLinePrefix(const ALine: string): string;
begin
  Result := ALine.TrimLeft;

  case LinePrefixOf(ALine) of
    mlpHeading:
    begin
      Result := Copy(Result, HeadingLevelOfLine(ALine) + 1, MaxInt).TrimLeft;
    end;
    mlpQuote:
    begin
      Result := Copy(Result, 2, MaxInt).TrimLeft;
    end;
    mlpTask:
    begin
      Result := Copy(Result, Length('- [ ] ') + 1, MaxInt);
    end;
    mlpBullet:
    begin
      Result := Copy(Result, 3, MaxInt);
    end;
    mlpOrdered:
    begin
      var LDot := Pos('.', Result);

      Result := Copy(Result, LDot + 2, MaxInt);
    end;
  end;
end;

{$REGION 'TMarkdownSourceEditor'}

{ [SC] 할 일 줄이면 상자 안 글자의 자리(1 기반), 아니면 0. 인용 표시(>) 뒤의 할 일도 본다.
  주의: 「- [ ]」 다음은 공백이거나 줄 끝이어야 한다 — 「- [x]y」 는 링크 참조처럼 읽히는 글이다. }
function TaskBoxCharOf(const AText: string): Integer;
begin
  Result := 0;

  var LPos := 1;

  while True do
  begin
    while (LPos <= Length(AText)) and (AText[LPos] = ' ') do
    begin
      Inc(LPos);
    end;

    if (LPos > Length(AText)) or (AText[LPos] <> '>') then
    begin
      Break;
    end;

    Inc(LPos);
  end;

  if (LPos + 4 > Length(AText)) or not CharInSet(AText[LPos], ['-', '*', '+']) or (AText[LPos + 1] <> ' ') or
    (AText[LPos + 2] <> '[') or (AText[LPos + 4] <> ']') or not CharInSet(AText[LPos + 3], [' ', 'x', 'X']) then
  begin
    Exit;
  end;

  if (LPos + 5 <= Length(AText)) and (AText[LPos + 5] <> ' ') then
  begin
    Exit;
  end;

  Result := LPos + 3;
end;

constructor TMarkdownSourceEditor.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  { 주의: <b>강조 정의를 편집기끼리 나눠 쓴다.</b> 마크다운 정의는 <c>MultiHighlighter</c> 라
    코드블록용 하위 정의 35개를 함께 엮어 <b>한 벌에 31ms</b> 다(실측 2026-09-16) — 탭마다
    똑같은 것을 되지으면 열두 탭이 0.37초다.
    주의: <b>여기서 켜는 까닭</b>: 마크다운 편집기는 <b>한 테마</b>를 쓰는 문서 탭에 쓰인다.
      색이 정의에 얹히므로 공유하면 색도 공유되는데, 이 쓰임에서는 그것이 오히려 맞다
      (지금은 탭마다 같은 색을 다시 입히고 있다). 편집기마다 색을 달리 주는 화면이
      생기면 그때 이 줄을 다시 본다 — <c>ShareDefinitions</c> 의 설명 참조. }
  ShareDefinitions := True;

  FSyntaxHighlight := True;
  FCaretFenceOpen := -1;

  for var I := 1 to MD_HEADING_LEVELS do
  begin
    FHeadingColors[I] := TColors.SysNone;
  end;

  { 주의: <b>조상이 걸어 둔 것을 뺏지 않고 <u>앞에 얹는다</u></b> — <c>TCodeEditor</c> 자신이
    같은 자리에 줄 데코레이션을 걸어 두었다(그쪽도 같은 방식으로 얹었다). 덮어쓰면 그것이
    조용히 죽는다. }
  FOrigLineColors := OnCustomLineColors;
  OnCustomLineColors := HandleLineColors;
end;

procedure TMarkdownSourceEditor.AssignEditorSettings(const ASource: TCustomTextEditor);
begin
  inherited AssignEditorSettings(ASource);

  if not (ASource is TMarkdownSourceEditor) or (ASource = Self) then
  begin
    Exit;
  end;

  var LSource := TMarkdownSourceEditor(ASource);

  FHeadingColors := LSource.FHeadingColors;
  SyntaxHighlight := LSource.SyntaxHighlight;
  Invalidate;
end;

function TMarkdownSourceEditor.AlignBoxTable: Boolean;
begin
  Result := False;

  var LFirst := 0;
  var LLast := 0;

  if not BoxTableRange(LFirst, LLast) then
  begin
    Exit;
  end;

  var LLines: TArray<string> := nil;

  { 주의: 탭은 먼저 편다 — 한 글자가 여러 칸을 차지해 폭을 재는 쪽이 틀리므로, 탭이 섞인 줄은
    맞춰도 테두리가 엉뚱한 자리에 선다. 편집기가 쓰는 탭 간격 그대로 편다. }
  var LExpanded := False;

  for var I := LFirst to LLast do
  begin
    var LSource := Lines[I];
    var LFlat := ExpandTabs(LSource, Tabs.Width);

    if LFlat <> LSource then
    begin
      LExpanded := True;
    end;

    LLines := LLines + [LFlat];
  end;

  var LChanged := False;
  LLines := AlignBoxTableLines(LLines, LChanged);

  { 탭을 편 것만으로도 바뀐 것이다 — 그대로 두면 다음에 또 어긋난다. }
  if not LChanged and not LExpanded then
  begin
    Exit;
  end;

  { 주의: <b>보고 있던 자리를 그대로 되돌린다.</b> <c>ReplaceLines</c> 는 커서를 <b>마지막 줄
    끝</b>에 두는데 — 표식을 붙인 뒤 이어서 치는 명령에는 그것이 맞다 — 박스 표는 줄이 길어
    그 끝이 화면 밖이다. 편집기가 커서를 보이려고 <b>가로로 끌고 간다</b>.
    주의: 커서만 되돌려서는 모자란다: 가로 스크롤은 그 사이에 이미 움직였고, 커서를 제자리에
    돌려놓아도 화면이 따라 돌아온다는 보장이 없다. 그래서 <b>세 값을 함께</b> 적어 둔다. }
  var LKeepPos := TextPosition;
  var LKeepTop := TopLine;
  var LKeepLeft := HorizontalScrollPosition;

  ReplaceLines(LFirst, LLast, LLines);

  { 줄이 바뀌었으니 글자 자리는 새 줄 길이 안으로 접는다. }
  if LKeepPos.Line < Lines.Count then
  begin
    var LMax := Length(Lines[LKeepPos.Line]) + 1;

    if LKeepPos.Char > LMax then
    begin
      LKeepPos.Char := LMax;
    end;

    TextPosition := LKeepPos;
  end;

  TopLine := LKeepTop;
  HorizontalScrollPosition := LKeepLeft;

  if CanFocus then
  begin
    SetFocus;
  end;

  Result := True;
end;

function TMarkdownSourceEditor.ApplyFold(AAction: TMdFoldAction; ALevel: Integer): Boolean;
begin
  Result := False;

  if not CodeFolding.Visible then
  begin
    Exit;
  end;

  case AAction of
    mdfaCollapse:
    begin
      FoldingCollapseLine;
    end;
    mdfaExpand:
    begin
      FoldingExpandLine;
    end;
    mdfaCollapseAll:
    begin
      CollapseAll;
    end;
    mdfaExpandAll:
    begin
      ExpandAll;
    end;
    mdfaToLevel:
    begin
      { 주의: <b>먼저 전부 편다</b> — 그러지 않으면 이미 접힌 깊은 구역이 그대로 남아, 「제목 1까지」가
        「제목 1까지 <b>추가로</b> 접기」가 된다. 사용자가 기대하는 것은 <b>그 상태로 만들기</b>다.
        주의: <c>CollapseAllByLevel</c> 이 아니라 <c>CollapseD2DFoldsByLevel</c> 을 쓴다 — 그쪽은 훑는
        범위에서 처음 만난 fold 를 0 으로 두는 <b>상대</b> 셈이라, 문서가 코드 블록이나 <c>##</c>
        로 시작하면 기준이 통째로 밀린다. }
      ExpandAll;
      CollapseD2DFoldsByLevel(ALevel);
    end;
  end;

  if CanFocus then
  begin
    SetFocus;
  end;

  Result := True;
end;

function TMarkdownSourceEditor.ApplyFormat(AFormat: TMarkdownFormat): Boolean;
begin
  Result := False;

  if not FormatSupported(AFormat) then
  begin
    Exit;
  end;

  var LPos := TextPosition;

  if (LPos.Line < 0) or (LPos.Line >= Lines.Count) then
  begin
    Exit;
  end;

  { 넣기 <b>전</b>에 이 줄이 비어 있었는지 기억한다 — 밑줄로 바뀔 수 있는 것은 그 경우뿐이다.
    아래 갈래들이 끝나는 자리마다 <see cref="SplitSetextUnderline"/> 을 부른다. }
  var LWasBlank := Lines[LPos.Line].Trim = '';
  var LGuardLine := LPos.Line;

  { 주의: <b>링크만 모양이 다르다</b> — 앞뒤가 같은 표식이 아니라 <c>[이름](주소)</c> 다. 그래서
    <see cref="WrapSelection"/> 을 쓰지 않고 여기서 직접 넣는다.
    주의: <b>주소를 묻지 않는다.</b> 모달을 띄우면 글을 쓰다 손이 끊기고, 「원문 화면은 표식을
    붙이면 그만인 곳」이라는 이 함수의 전제와도 어긋난다 — 대신 <b>커서를 칠 자리에</b> 놓는다
    (VS Code·Typora 가 같은 방식이다).
    주의: <b>토글로 벗기지 않는다</b> — 굵게·기울임과 달리 <c>[a](b)</c> 를 되돌리려면 괄호 안팎을
    갈라 읽어야 하고, 그것은 표식 붙이기가 아니라 파서의 일이다. }
  if AFormat = mdfLink then
  begin
    var LSel := SelectedText;

    if LSel = '' then
    begin
      { 고른 것이 없으면 빈 껍데기를 넣고 <b>대괄호 안</b>에 선다 — 이름부터 친다. }
      var LEmpty := TextPosition;

      InsertText('[]()');

      LEmpty.Char := LEmpty.Char + 1;
      TextPosition := LEmpty;
    end
    else
    begin
      { 주의: <b>바꾸기 <u>전에</u> 선택의 시작을 잡아 둔다</b> — 바꾸고 나면 커서가 어디에 서는지가
        컴포넌트의 몫이라 기댈 수 없다. 시작 위치는 우리가 넣는 글자와 함께 셈이 맞는다.
        주의: 여러 줄을 고른 경우에는 시작 줄에서만 셈이 맞는다 — 링크 이름에 줄바꿈을 넣는 것은
        마크다운에서 뜻이 없으므로 그 경우는 커서를 옮기지 않는다. }
      var LStart := SelectionStartPosition;
      var LMultiLine := LSel.Contains(#10) or LSel.Contains(#13);

      SelectedText := '[' + LSel + ']()';

      if not LMultiLine then
      begin
        { <c>[</c> + 고른 글 + <c>](</c> 다음이 주소 자리다. }
        LStart.Char := LStart.Char + Length(LSel) + 3;
        TextPosition := LStart;
      end;

      { 주의: 주소를 바로 쳐야 하는 자리다 — 선택이 남아 있으면 첫 글자가 링크 이름을 지운다. }
      CollapseSelection;
    end;

    if LWasBlank then
    begin
      SplitSetextUnderline(LGuardLine);
    end;

    if CanFocus then
    begin
      SetFocus;
    end;

    Exit(True);
  end;

  { ── 인라인 표식 — 고른 글을 감싼다 ── }
  var LMark := '';

  case AFormat of
    mdfBold:
    begin
      LMark := '**';
    end;
    mdfItalic:
    begin
      LMark := '*';
    end;
    mdfStrike:
    begin
      LMark := '~~';
    end;
    mdfCode:
    begin
      LMark := '`';
    end;
  end;

  if LMark <> '' then
  begin
    Result := WrapSelection(LMark);

    if Result and LWasBlank then
    begin
      SplitSetextUnderline(LGuardLine);
    end;

    if Result and CanFocus then
    begin
      SetFocus;
    end;

    Exit;
  end;

  { ── 블록 — 줄 사이에 통째로 끼운다 ── }
  if AFormat = mdfHorizontalRule then
  begin
    var LRule := sLineBreak + '---' + sLineBreak;

    if LPos.Char > 1 then
    begin
      LRule := sLineBreak + LRule;
    end;

    InsertText(LRule);

    if CanFocus then
    begin
      SetFocus;
    end;

    Exit(True);
  end;

  if AFormat = mdfCodeBlock then
  begin
    var LFence := '```' + FDefaultFenceLanguage + sLineBreak + SelectedText + sLineBreak + '```' + sLineBreak;

    if LPos.Char > 1 then
    begin
      LFence := sLineBreak + LFence;
    end;

    SelectedText := LFence;

    if CanFocus then
    begin
      SetFocus;
    end;

    Exit(True);
  end;

  { ── 줄머리 표식 — 고른 줄 전부에 붙이거나 뗀다 ── }
  var LFirst := LPos.Line;
  var LLast := LPos.Line;

  if SelectionAvailable then
  begin
    LFirst := Min(SelectionStartPosition.Line, SelectionEndPosition.Line);
    LLast := Max(SelectionStartPosition.Line, SelectionEndPosition.Line);
  end;

  if (LFirst < 0) or (LLast >= Lines.Count) then
  begin
    Exit;
  end;

  var LLines: TArray<string> := nil;
  var LChanged := False;
  var LOrder := 0;

  for var LIndex := LFirst to LLast do
  begin
    var LLine := Lines[LIndex];
    var LBody := StripLinePrefix(LLine);
    var LNew := LBody;

    Inc(LOrder);

    case AFormat of
      mdfParagraph,
      mdfH1, mdfH2, mdfH3, mdfH4, mdfH5, mdfH6:
      begin
        var LWanted := HeadingLevelOfFormat(AFormat);

        { 주의: 같은 수준을 다시 주면 본문으로 — 위지윅 쪽 토글과 같은 규칙이라야 두 화면이 갈리지 않는다. }
        if (LWanted > 0) and (LWanted = HeadingLevelOfLine(LLine)) then
        begin
          LWanted := 0;
        end;

        if LWanted > 0 then
        begin
          LNew := StringOfChar('#', LWanted) + ' ' + LBody;
        end;
      end;
      mdfQuote:
      begin
        if LinePrefixOf(LLine) <> mlpQuote then
        begin
          LNew := '> ' + LBody;
        end;
      end;
      mdfBulletList:
      begin
        if LinePrefixOf(LLine) <> mlpBullet then
        begin
          LNew := '- ' + LBody;
        end;
      end;
      mdfTaskList:
      begin
        if LinePrefixOf(LLine) <> mlpTask then
        begin
          LNew := '- [ ] ' + LBody;
        end;
      end;
      mdfOrderedList:
      begin
        if LinePrefixOf(LLine) <> mlpOrdered then
        begin
          LNew := IntToStr(LOrder) + '. ' + LBody;
        end;
      end;
    end;

    if LNew <> LLine then
    begin
      LChanged := True;
    end;

    LLines := LLines + [LNew];
  end;

  if not LChanged then
  begin
    Exit;
  end;

  ReplaceLines(LFirst, LLast, LLines);

  if CanFocus then
  begin
    SetFocus;
  end;

  Result := True;
end;

procedure TMarkdownSourceEditor.BoxDrawAddLine(ALastLine: Integer);
begin
  if (ALastLine < 0) or (ALastLine >= Lines.Count) then
  begin
    Exit;
  end;

  var LText := Lines[ALastLine];

  var LStart := TextPosition;
  LStart.Line := ALastLine;
  LStart.Char := 1;

  var LEnd := TextPosition;
  LEnd.Line := ALastLine;
  LEnd.Char := Length(LText) + 1;

  { 주의: 빈 줄이면 범위가 비어 끼워 넣기가 된다 — 캐럿을 먼저 그 줄로(<see cref="BoxDrawCell"/> 참조). }
  TextPosition := LStart;
  SelectionStartPosition := LStart;
  SelectionEndPosition := LEnd;
  SelectedText := LText + sLineBreak;
end;

procedure TMarkdownSourceEditor.BoxDrawCell(ALine, ACol: Integer; ADir: TLineDir; AAdd: Boolean);
begin
  if (ALine < 0) or (ALine >= Lines.Count) or (ACol < 0) then
  begin
    Exit;
  end;

  var LText := Lines[ALine];

  { 주의: <b>되읽은 뒤 <u>이웃이 받쳐 주는 것만</u> 남기고 시작한다.</b> <c>─</c> 는 「좌우 둘 다」로
    읽히므로 — 한쪽만 그은 칸을 나타낼 글자가 유니코드에 없다 — 그대로 두면 오른쪽으로 긋고
    아래로 꺾을 때 <c>┌</c> 가 아니라 <c>┬</c> 가 서고, <b>지우기가 되돌아오지 않는다</b>. }
  var LDirs := SupportedDirs(LineDirsOf(CharAtColumn(LText, ACol)),
    BoxDrawCharAt(ALine, ACol - 1), BoxDrawCharAt(ALine, ACol + 1),
    BoxDrawCharAt(ALine - 1, ACol), BoxDrawCharAt(ALine + 1, ACol));

  if AAdd then
  begin
    Include(LDirs, ADir);
  end
  else
  begin
    Exclude(LDirs, ADir);
  end;

  var LNew := PutAtColumn(LText, ACol, LineCharOf(LDirs));

  if LNew = LText then
  begin
    Exit;
  end;

  { 주의: 선택 범위로 바꿔 넣는다 — <c>Lines[]</c> 에 바로 대입하면 <b>실행 취소가 남지 않는다</b>. }
  var LStart := TextPosition;
  LStart.Line := ALine;
  LStart.Char := 1;

  var LEnd := TextPosition;
  LEnd.Line := ALine;
  LEnd.Char := Length(LText) + 1;

  { 주의: <b>캐럿을 그 줄로 먼저 옮긴다.</b> 빈 줄이면 범위가 <b>비어</b>(1~1) 있어서
    <c>SelectedText</c> 가 바꿔치기가 아니라 <b>지금 캐럿 자리에 끼워 넣기</b>가 된다 —
    글자가 <b>윗줄 끝에 가서 붙는다</b>. }
  TextPosition := LStart;
  SelectionStartPosition := LStart;
  SelectionEndPosition := LEnd;
  SelectedText := LNew;
end;

function TMarkdownSourceEditor.BoxDrawCharAt(ALine, ACol: Integer): Char;
begin
  Result := ' ';

  if (ALine >= 0) and (ALine < Lines.Count) and (ACol >= 0) then
  begin
    Result := CharAtColumn(Lines[ALine], ACol);
  end;
end;

function TMarkdownSourceEditor.BoxDrawRange(out AFirst, ALast: Integer): Boolean;
begin
  AFirst := 0;
  ALast := 0;

  Result := Lines.Count > 0;

  if not Result then
  begin
    Exit;
  end;

  AFirst := 0;
  ALast := Lines.Count - 1;
end;

function TMarkdownSourceEditor.BoxDrawStep(ADir: TLineDir; AErase: Boolean): Boolean;
begin
  Result := False;

  var LFirst := 0;
  var LLast := 0;

  if not BoxDrawRange(LFirst, LLast) then
  begin
    Exit;
  end;

  var LPos := TextPosition;

  if (LPos.Line < LFirst) or (LPos.Line > LLast) then
  begin
    Exit;
  end;

  var LCol := ColumnOfCharIndex(Lines[LPos.Line], LPos.Char);
  var LToLine := LPos.Line;
  var LToCol := LCol;

  case ADir of
    sldLeft:
      Dec(LToCol);
    sldRight:
      Inc(LToCol);
    sldUp:
      Dec(LToLine);
  else
    Inc(LToLine);
  end;

  if LToCol < 0 then
  begin
    Exit(True);
  end;

  { 주의: <b>아래로 나가려 하면 빈 줄을 하나 더 만든다.</b> 그리다 보면 자리가 모자라는 것이
    예사인데, 거기서 멈추면 <b>모드를 끄고 · 줄을 만들고 · 다시 켜서 · 제자리를 찾아가야</b>
    한다 — 흐름이 그 자리에서 끊긴다.
    주의: <b>아래쪽만</b> 늘린다. 위로 늘리면 그림 전체가 한 칸 내려가고, 지금 그리던 자리도
    함께 밀린다. }
  var LGrow := (ADir = sldDown) and (LToLine > LLast) and not AErase;

  if not LGrow and ((LToLine < LFirst) or (LToLine > LLast)) then
  begin
    Exit(True);   { 범위 밖 — 삼키되 아무 일도 하지 않는다 }
  end;

  { 주의: <b>여기서 커서가 움직여도 모드를 끄지 않는다.</b> 글자를 써넣으면 캐럿이 따라 움직여
    캐럿 변경 통지가 도는데, 그때 판정을 다시 하면 <b>제가 만든 움직임에 제가 걸려</b>
    한 칸 긋고 풀린다. }
  FBoxDrawBusy := True;
  try
    { 주의: 두 줄을 고칠 수 있으므로 <b>한 덩이</b>로 묶는다 — 실행 취소 한 번에 되돌아간다. }
    BeginUndoBlock;
    try
      if LGrow then
      begin
        BoxDrawAddLine(LLast);
      end;

      BoxDrawCell(LPos.Line, LCol, ADir, not AErase);
      BoxDrawCell(LToLine, LToCol, OppositeDir(ADir), not AErase);
    finally
      EndUndoBlock;
    end;

    { 주의: <b>고른 것을 반드시 푼다.</b> <c>SelectedText</c> 로 써넣으면 그 글이 <b>고른 채로</b>
      남는다. 그대로 두면 다음 화살표가 그 선택을 지우며 시작해 그림이 무너진다. }
    CollapseSelection;

    var LNext := TextPosition;
    LNext.Line := LToLine;
    LNext.Char := CharIndexAtColumn(Lines[LToLine], LToCol);
    TextPosition := LNext;
  finally
    FBoxDrawBusy := False;
  end;

  Result := True;
end;

function TMarkdownSourceEditor.BoxTableRange(out AFirst, ALast: Integer): Boolean;
begin
  AFirst := 0;
  ALast := 0;

  { 주의: 고른 것이 있으면 그것이 범위다 — 사용자가 직접 가리킨 것보다 나은 추측은 없다. }
  if SelectionAvailable then
  begin
    AFirst := Min(SelectionStartPosition.Line, SelectionEndPosition.Line);
    ALast := Max(SelectionStartPosition.Line, SelectionEndPosition.Line);

    Result := (AFirst >= 0) and (ALast < Lines.Count) and (ALast > AFirst);

    Exit;
  end;

  { 주의: 고른 것이 없으면 <b>커서가 든 울타리 블록</b>이다. 박스 표는 거의 언제나 코드 블록
    안에 있고(그래야 뷰어가 고정폭으로 그린다), 그 경계가 곧 표의 경계다.
    주의: 문서 전체로 넓히지 않는다 — 문서 어딘가의 마크다운 표까지 함께 흔들린다. }
  Result := FenceBlockRange(AFirst, ALast);
end;

function TMarkdownSourceEditor.CanAlignBoxTable: Boolean;
begin
  var LFirst := 0;
  var LLast := 0;

  Result := BoxTableRange(LFirst, LLast);
end;

procedure TMarkdownSourceEditor.SyncProbeText;
begin
  { 주의: <b>원문으로 기억한다</b>(2026-09-23 LumiMD 코드 검토). 이 둘은 메뉴 잠금 때문에 <b>유휴마다</b>
    불리는데 매번 문서 전체를 훑었다. 원문을 잇는 값(<c>Text</c>)과 견주는 값은 그대로 치르지만,
    무거운 쪽은 줄마다 자르고 고르는 훑기다.
    주의: 바뀜 통지(<c>DoChange</c>)로 가르지 않는다 — <c>SelectedText</c> 로 갈아 끼우는 길은 그것을
      부르지 않아(<see cref="ReplaceLines"/> 주석) 낡은 답이 남는다. 글자 그 자체가 열쇠다. }
  var LText := Text;

  if LText <> FProbeText then
  begin
    FProbeText := LText;
    FProbeFold := 0;
    FProbeHead := 0;
  end;
end;

function TMarkdownSourceEditor.CanFold: Boolean;
begin
  if not CodeFolding.Visible then
  begin
    Exit(False);
  end;

  SyncProbeText;

  if FProbeFold = 0 then
  begin
    FProbeFold := 1 + Ord(Length(MdScanFoldRanges(FProbeText)) > 0);
  end;

  Result := FProbeFold = 2;
end;

procedure TMarkdownSourceEditor.CollapseSelection;
begin
  var LPos := TextPosition;

  SelectionStartPosition := LPos;
  SelectionEndPosition := LPos;
end;

procedure TMarkdownSourceEditor.DblClick;
begin
  // [SC] 상자를 누른 두 번째 누름이다 — 조상에 넘기면 엉뚱한 자리(옛 캐럿)의 낱말을 고른다.
  if (FTaskClickTick <> 0) and (GetTickCount - FTaskClickTick <= GetDoubleClickTime) then
  begin
    Exit;
  end;

  inherited DblClick;
end;

procedure TMarkdownSourceEditor.DoCaretMoved;
begin
  inherited DoCaretMoved;

  // [SC] 감춤을 쓰지 않으면 묻지 않는다 — 캐럿이 움직일 때마다 도는 자리다.
  if not Assigned(OnConcealEx) then
  begin
    Exit;
  end;

  var LOpen := -1;
  var LClose: Integer;

  if not FenceBlockAt(TextPosition.Line, LOpen, LClose) then
  begin
    LOpen := -1;
  end;

  if LOpen <> FCaretFenceOpen then
  begin
    FCaretFenceOpen := LOpen;
    ConcealChanged;
  end;
end;

function TMarkdownSourceEditor.FenceBlockAt(ALine: Integer; out AOpen, AClose: Integer): Boolean;
begin
  AOpen := -1;
  AClose := -1;

  if FenceRole(ALine) = mfrNone then
  begin
    Exit(False);
  end;

  AOpen := ALine;

  while (AOpen > 0) and (FFenceRoles[AOpen] <> mfrOpen) do
  begin
    Dec(AOpen);
  end;

  AClose := ALine;

  // 주의: 여는 줄에서 시작하면 그 줄 자신에서 멈추면 안 된다 — 닫는 줄은 반드시 그 아래다.
  while (AClose < High(FFenceRoles)) and (FFenceRoles[AClose] <> mfrClose) and
    (FFenceRoles[AClose + 1] <> mfrNone) and (FFenceRoles[AClose + 1] <> mfrOpen) do
  begin
    Inc(AClose);
  end;

  Result := True;
end;

function TMarkdownSourceEditor.FenceBlockRange(out AFirst, ALast: Integer): Boolean;
begin
  Result := False;
  AFirst := 0;
  ALast := 0;

  var LCaret := TextPosition.Line;

  if (LCaret < 0) or (LCaret >= Lines.Count) then
  begin
    Exit(False);
  end;

  { 위로 올라가며 여는 울타리를 찾는다. }
  var LOpen := -1;

  for var I := LCaret downto 0 do
  begin
    if MdIsFenceLine(Lines[I]) then
    begin
      LOpen := I;

      Break;
    end;
  end;

  if LOpen < 0 then
  begin
    Exit(False);
  end;

  { 아래로 내려가며 닫는 울타리를 찾는다. }
  var LClose := -1;

  for var I := LOpen + 1 to Lines.Count - 1 do
  begin
    if MdIsFenceLine(Lines[I]) then
    begin
      LClose := I;

      Break;
    end;
  end;

  if (LClose < 0) or (LClose - LOpen < 3) then
  begin
    Exit(False);
  end;

  { 울타리 줄 자체는 뺀다 — 그것은 표가 아니다. }
  AFirst := LOpen + 1;
  ALast := LClose - 1;

  Result := True;
end;

function TMarkdownSourceEditor.FenceRole(ALine: Integer): TMdFenceRole;
begin
  Result := mfrNone;

  if (ALine >= 0) and (ALine <= High(FFenceRoles)) then
  begin
    Result := FFenceRoles[ALine];
  end;
end;

class function TMarkdownSourceEditor.FormatSupported(AFormat: TMarkdownFormat): Boolean;
begin
  Result := AFormat in [mdfBold, mdfItalic, mdfStrike, mdfCode, mdfLink,
    mdfParagraph, mdfH1, mdfH2, mdfH3, mdfH4, mdfH5, mdfH6,
    mdfBulletList, mdfOrderedList, mdfTaskList,
    mdfQuote, mdfCodeBlock, mdfHorizontalRule];
end;

function TMarkdownSourceEditor.GetHeadingColor(ALevel: Integer): TColor;
begin
  if (ALevel < 1) or (ALevel > MD_HEADING_LEVELS) then
  begin
    Exit(TColors.SysNone);
  end;

  Result := FHeadingColors[ALevel];
end;

function TMarkdownSourceEditor.GoToHeading(ANext: Boolean): Boolean;
begin
  Result := False;

  var LHeadings := MdScanHeadings(Text);

  if Length(LHeadings) = 0 then
  begin
    Exit;
  end;

  var LCaret := TextPosition.Line;
  var LTarget := -1;

  if ANext then
  begin
    for var I := Low(LHeadings) to High(LHeadings) do
    begin
      if LHeadings[I].Line > LCaret then
      begin
        LTarget := LHeadings[I].Line;

        Break;
      end;
    end;
  end
  else
  begin
    { 주의: <b>커서가 앉은 제목 줄 자신은 「이전」이 아니다</b> — 그것으로 가면 글쇠를 눌러도
      아무 일이 없는 것처럼 보인다. 그보다 <b>위</b>의 마지막 제목을 찾는다. }
    for var I := High(LHeadings) downto Low(LHeadings) do
    begin
      if LHeadings[I].Line < LCaret then
      begin
        LTarget := LHeadings[I].Line;

        Break;
      end;
    end;
  end;

  if LTarget < 0 then
  begin
    Exit;
  end;

  var LPos := TextPosition;

  LPos.Line := LTarget;
  LPos.Char := 0;

  TextPosition := LPos;
  GoToLineAndSetPosition(LTarget, 0);

  { 주의: 그 절의 시작을 보러 가는 것이다 — 화면 아래 끝에 걸리면 옮긴 뜻이 없다.
    주의: <c>TopLine</c> 은 1부터, <c>TextPosition.Line</c> 은 0부터다. 그리고 <b>화면 행</b>이다 — 줄 바꿈·접기·
      숨김 범위가 위에 있으면 줄 + 1 이 아니다. }
  var LTop := LPos;
  LTop.Char := 1;
  TopLine := TextToViewPosition(LTop).Row;

  if CanFocus then
  begin
    SetFocus;
  end;

  Result := True;
end;

procedure TMarkdownSourceEditor.HandleLineColors(const ASender: TObject; const ALine: Integer;
  var AUseColors: Boolean; var AForeground: TColor; var ABackground: TColor);
begin
  { 주의: 조상이 걸어 둔 것을 <b>먼저</b> 부른다 — 덮어쓰면 <c>TCodeEditor</c> 의 줄 데코레이션이
    조용히 죽는다(이벤트를 가로챌 땐 반드시 체인한다). }
  if Assigned(FOrigLineColors) then
  begin
    FOrigLineColors(ASender, ALine, AUseColors, AForeground, ABackground);
  end;

  if ALine < 0 then
  begin
    Exit;
  end;

  { 주의: <b>밑줄식 제목</b> — 강조 정의는 줄 하나만 보므로 이것을 못 잡는다(다음 줄을 봐야 안다).
    잡지 않으면 미리보기에서는 큰 제목인데 원문에서는 아무 표시도 없어, 두 화면이 서로 다른
    것을 말한다. }
  if (ALine <= High(FSetextLines)) and (FSetextLines[ALine] > 0) and FSyntaxHighlight then
  begin
    var LColor := GetHeadingColor(FSetextLines[ALine]);

    if LColor <> TColors.SysNone then
    begin
      AUseColors := True;
      AForeground := LColor;
    end;
  end;

  if (ALine > High(FFenceLines)) or not FFenceLines[ALine] then
  begin
    Exit;
  end;

  AUseColors := True;

  { 주의: <b>편집기의 제 배경에서 뽑는다</b> — 상수 회색을 박으면 어두운 테마에서 코드 블록만
    허옇게 뜬다. 본문 색 쪽으로 아주 조금 당겨 「같은 종이에 살짝 눌린 자리」로 보이게 한다. }
  ABackground := BlendColor(Colors.EditorBackground, Colors.EditorForeground, CODE_BLOCK_TINT);
end;

function TMarkdownSourceEditor.HasHeadings: Boolean;
begin
  SyncProbeText;

  if FProbeHead = 0 then
  begin
    FProbeHead := 1 + Ord(Length(MdScanHeadings(FProbeText)) > 0);
  end;

  Result := FProbeHead = 2;
end;

function TMarkdownSourceEditor.Headings: TMdHeadings;
begin
  Result := MdScanHeadings(Text);
end;

function TMarkdownSourceEditor.InsertTable(ARows, ACols: Integer): Boolean;
begin
  Result := False;

  if (ARows < 1) or (ACols < 1) then
  begin
    Exit;
  end;

  { 빈 칸 한 줄과 구분선 한 줄을 만들어 둔다 — 본문 줄은 빈 칸 줄을 되풀이한다.
    주의: 타입을 적는다 — 글자 하나짜리 리터럴은 <c>Char</c> 로 추론된다. }
  var LEmpty: string := '|';
  var LDelim: string := '|';

  for var I := 1 to ACols do
  begin
    LEmpty := LEmpty + '   |';
    LDelim := LDelim + ' --- |';
  end;

  var LText := LEmpty + sLineBreak + LDelim + sLineBreak;

  for var I := 2 to ARows do
  begin
    LText := LText + LEmpty + sLineBreak;
  end;

  { 주의: <b>줄 한가운데면 줄부터 바꾼다</b> — 표는 줄 맨 앞에서 시작해야 표로 읽힌다.
    주의: 앞줄이 비어 있지 않으면 빈 줄을 하나 둔다 — 마크다운은 표 바로 위에 글이 붙어 있으면
    그 표를 문단의 일부로 읽어 <b>표로 렌더하지 않는다</b>. }
  var LPos := TextPosition;

  if LPos.Char > 1 then
  begin
    LText := sLineBreak + sLineBreak + LText;
  end
  else
  if (LPos.Line > 0) and (Trim(Lines[LPos.Line - 1]) <> '') then
  begin
    LText := sLineBreak + LText;
  end;

  InsertText(LText);

  if CanFocus then
  begin
    SetFocus;
  end;

  Result := True;
end;

function TMarkdownSourceEditor.IsCodeBlockLine(ALine: Integer): Boolean;
begin
  Result := (ALine >= 0) and (ALine <= High(FFenceLines)) and FFenceLines[ALine];
end;

function TMarkdownSourceEditor.IsFrontMatterLine(ALine: Integer): Boolean;
begin
  Result := (ALine >= 0) and (ALine < FFrontMatterEnd);
end;

procedure TMarkdownSourceEditor.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if FBoxDrawing and (AKey in [VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN]) and
    (AShift * [ssCtrl, ssAlt] = []) then
  begin
    var LDir := sldLeft;

    case AKey of
      VK_RIGHT:
        LDir := sldRight;
      VK_UP:
        LDir := sldUp;
      VK_DOWN:
        LDir := sldDown;
    end;

    if BoxDrawStep(LDir, ssShift in AShift) then
    begin
      AKey := 0;
    end;

    Exit;
  end;

  { Esc 로 빠진다 — 감긴 모드에서 나가는 길은 <b>손이 먼저 아는 키</b>여야 한다. }
  if FBoxDrawing and (AKey = VK_ESCAPE) and (AShift = []) then
  begin
    AKey := 0;
    StopBoxDrawing;

    Exit;
  end;

  inherited KeyDown(AKey, AShift);
end;

procedure TMarkdownSourceEditor.MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);
begin
  if (AButton = mbLeft) and (AShift * [ssShift, ssCtrl, ssAlt] = []) and not ReadOnly then
  begin
    var LLine: Integer;
    var LSpan: TTextEditorConcealSpan;

    // 주의: 상자 글리프가 그 줄의 할 일 표기(- [ ])를 대신한 것일 때만 — 다른 대체 글자(•)는 그냥 누름이다.
    if ConcealReplacementAt(X, Y, LLine, LSpan) and (TaskBoxCharOf(Lines[LLine]) - 3 = LSpan.Start) then
    begin
      if CanFocus then
      begin
        SetFocus;
      end;

      // 겹클릭의 두 번째 누름은 삼키기만 한다 — 또 토글하면 제자리로 돌아간다.
      if not (ssDouble in AShift) then
      begin
        ToggleTask(LLine);
        FTaskClickTick := GetTickCount;
      end;

      Exit;
    end;
  end;

  FTaskClickTick := 0;
  inherited MouseDown(AButton, AShift, X, Y);
end;

procedure TMarkdownSourceEditor.RebuildFenceLines;
begin
  var LText := Text;

  { 글자가 그대로면 다시 훑지 않는다 — 이 함수는 타자가 멈출 때마다 불린다. }
  if LText = FFenceText then
  begin
    Exit;
  end;

  FFenceText := LText;
  // [SC] 갈래까지 한 번에 훑고 「블록 안인가」는 거기서 뽑는다 — 같은 원문을 두 번 훑지 않는다.
  FFenceRoles := MdScanFenceRoles(LText);
  SetLength(FFenceLines, Length(FFenceRoles));

  for var I := 0 to High(FFenceRoles) do
  begin
    FFenceLines[I] := FFenceRoles[I] <> mfrNone;
  end;

  { 주의: 밑줄식 제목도 같은 걸음에 훑는다 — 둘 다 <b>다음 줄을 봐야</b> 아는 것이라 강조 정의로는
    못 하고, 원문이 바뀌는 시점도 똑같다(두 번 훑을 이유가 없다). }
  FSetextLines := MdScanSetextLines(LText);
  FFrontMatterEnd := MdFrontMatterEnd(LText);

  { 접을 구간도 같은 원문 변화에 반응한다. }
  RebuildFoldRanges;

  { 배경이 그려지는 자리가 바뀌었다 — 다시 그리게 한다.
    주의: conceal 캐시도 버린다 — 줄 글은 그대로인데 울타리 안팎이 바뀌어 감출 것이 달라질 수 있다. }
  ConcealChanged;

  if Assigned(FOnBlocksRescanned) then
  begin
    FOnBlocksRescanned(Self);
  end;
end;

procedure TMarkdownSourceEditor.RebuildFoldRanges;
begin
  ClearD2DFoldRanges;

  if CodeFolding.Visible then
  begin
    { 주의: 편집기가 든 줄 수를 기준으로 자른다 — 우리가 훑은 것은 <c>FFenceText</c> 이고, 그
      사이에 편집기가 한 글자 더 받았을 수 있다. }
    var LMax := Lines.Count - 1;

    for var LRange in MdScanFoldRanges(FFenceText) do
    begin
      if LRange.ToLine <= LMax then
      begin
        AddD2DFoldRange(LRange.FromLine, LRange.ToLine, '', LRange.Level);
      end;
    end;
  end;

  RebuildD2DFoldCache;
end;

procedure TMarkdownSourceEditor.ReplaceLines(AFirst, ALast: Integer; const ANewLines: TArray<string>);
begin
  var LStart := TextPosition;
  LStart.Line := AFirst;
  LStart.Char := 1;

  var LEnd := TextPosition;
  LEnd.Line := ALast;
  LEnd.Char := Length(Lines[ALast]) + 1;

  { 주의: 한 번에 잇는다 — 한 줄씩 덧붙이면 줄 수의 제곱으로 자란다(표·절 옮기기는 수백 줄이다). }
  var LText := string.Join(sLineBreak, ANewLines);

  { 주의: <b>되돌리기 묶음으로 감싼다</b> — <c>SelectedText :=</c> 는 「지우기」와 「넣기」를 <b>따로</b>
    쌓고 둘 다 묶음 번호가 0 이라, <c>DoUndo</c> 가 첫 항목(넣기)만 되돌리고 멈춘다. 그러면 Ctrl+Z
    한 번에 갈아 끼운 줄들이 <b>빈 채로</b> 남고, 한 번 더 눌러야 원문이 돌아온다(실측 2026-09-28
    프로브 — 묶기 전 「aaa||ccc」, 묶은 뒤 「aaa|bbb|ccc」). 절 옮기기·표 고치기·AI 편집이 모두 이 길이다.
    주의: 부르는 쪽이 이미 묶음 안이어도 된다 — 안쪽 BeginBlock 은 번호를 새로 받지 않고 개수만 센다. }
  BeginUndoBlock;
  try
    SelectionStartPosition := LStart;
    SelectionEndPosition := LEnd;
    SelectedText := LText;

    { 커서를 마지막 줄 끝에 둔다 — 표식을 붙인 뒤 이어서 치는 것이 자연스럽다. }
    var LCaret := TextPosition;
    LCaret.Line := AFirst + High(ANewLines);
    LCaret.Char := Length(ANewLines[High(ANewLines)]) + 1;
    TextPosition := LCaret;

    CollapseSelection;
  finally
    EndUndoBlock;
  end;

  { 주의: <b>강조 범위를 다시 훑는다 — 이것이 없으면 코드 블록 색이 무너진다.</b>
    (사용자 신고 2026-09-13: 「목차에서 섹션을 드래그로 이동시키면 소스 에디터의 코드블록
    하일라이팅이 무너진다」)

    주의: <b>까닭</b>: 강조기는 줄마다 <b>다음 줄이 시작할 상태</b>(<c>Lines.Ranges</c>)를 들고
    간다 — <c>```</c> 안인지 밖인지 같은 것이다. 한 글자씩 치는 길에는 컴포넌트가 그 뒤를
    이어 훑지만, 여기처럼 <c>SelectedText</c> 로 <b>여러 줄을 통째로</b> 갈아 끼우는 길은
    그 재스캔을 타지 않는다. 그래서 옮겨 온 블록 <b>다음</b>부터 「코드 블록 안」이라는
    낡은 상태가 이어져, 본문이 코드 색으로 칠해지거나 그 반대가 된다.

    주의: <b>왜 문서 전체인가</b>: 부분 재스캔(<c>ScanHighlighterRangesFrom</c>)은
    <c>strict private</c> 라 닿지 않는다. 여러 줄을 옮기는 일은 자주 하는 동작이 아니므로
    값을 치를 만하다 — 컴포넌트 자신도 텍스트를 통째로 바꿀 때 같은 것을 부른다. }
  RescanHighlighterRanges;

  { 주의: 재스캔은 <b>상태만</b> 고친다 — 화면은 스스로 다시 그리지 않는다. }
  Invalidate;

  { 주의: <b>바뀌었다고 알린다 — 이것이 없으면 「수정됨」이 서지 않는다.</b>
    (사용자 신고 2026-09-13: 「블럭이 이동되면 변경된 것으로 상태가 바뀌어야함」)

    주의: <b>까닭</b>: <c>SelectedText := …</c> 는 글자를 실제로 갈아 끼우면서도
    <c>DoChange</c> 도 <c>Modified</c> 도 <b>세우지 않는다</b>(실측 2026-09-13,
    <c>TCustomTextEditor.SetSelectedText</c> 본문에 그 둘이 하나도 없다). 키를 치는 길에는
    명령 처리기가 따로 <c>DoChange</c> 를 부르므로 드러나지 않다가, 이렇게 <b>코드로</b>
    고치는 길에서만 통지가 사라진다 — 문서는 바뀌었는데 탭 제목에 별표가 없고, 저장하지
    않고 닫아도 <b>묻지 않는다</b>. 잃는 것이 글이므로 가장 값비싼 종류의 침묵이다.

    주의: <b>둘 다</b> 세운다: <c>Modified</c> 는 편집기 자신의 상태이고, <c>DoChange</c> 는
    바깥(<c>OnChange</c> → 탭 → 문서)으로 흐르는 신호다. 하나만 하면 둘 중 한쪽만 안다. }
  Modified := True;

  DoChange;
end;

procedure TMarkdownSourceEditor.SetHeadingColor(ALevel: Integer; AValue: TColor);
begin
  if (ALevel < 1) or (ALevel > MD_HEADING_LEVELS) or (FHeadingColors[ALevel] = AValue) then
  begin
    Exit;
  end;

  FHeadingColors[ALevel] := AValue;

  Invalidate;
end;

procedure TMarkdownSourceEditor.SetSyntaxHighlight(AValue: Boolean);
begin
  if FSyntaxHighlight = AValue then
  begin
    Exit;
  end;

  FSyntaxHighlight := AValue;

  Invalidate;
end;

function TMarkdownSourceEditor.SetextLevel(ALine: Integer): Integer;
begin
  Result := 0;

  if (ALine < 0) or (ALine > High(FSetextLines)) or (FSetextLines[ALine] = 0) then
  begin
    Exit;
  end;

  { 주의: FSetextLines 는 제목 줄과 그 밑줄 줄에 <b>같은 단계</b>를 넣는다(줄 색이 한 제목으로 칠해지게).
    여기서는 밑줄 줄을 0 으로 갈라 낸다 — 그래야 「밑줄 줄인가」를 <c>SetextLevel(ALine - 1) &gt; 0</c>
    으로 물을 수 있고, 밑줄 줄을 제목으로 칠하거나 가로줄로 읽는 일이 없다. }
  var LLevel: Integer;
  if (ALine > 0) and (FSetextLines[ALine - 1] > 0) and (ALine < Lines.Count) and
    MdIsSetextUnderline(Lines[ALine], LLevel) then
  begin
    Exit;
  end;

  Result := FSetextLines[ALine];
end;

procedure TMarkdownSourceEditor.SplitSetextUnderline(ALine: Integer);
begin
  if (ALine < 0) or (ALine + 1 >= Lines.Count) then
  begin
    Exit;
  end;

  var LLevel: Integer;

  if not MdIsSetextUnderline(Lines[ALine + 1], LLevel) then
  begin
    Exit;
  end;

  if Lines[ALine].Trim = '' then
  begin
    Exit;
  end;

  { 캐럿보다 <b>아래</b>에 넣으므로 캐럿은 그대로다 — 위에서 맞춰 둔 자리가 흐트러지지 않는다. }
  Lines.Insert(ALine + 1, '');
end;

procedure TMarkdownSourceEditor.StopBoxDrawing;
begin
  if not FBoxDrawing then
  begin
    Exit;
  end;

  FBoxDrawing := False;

  if Assigned(FOnBoxDrawingChanged) then
  begin
    FOnBoxDrawingChanged(Self);
  end;
end;

function TMarkdownSourceEditor.TryShowCompletion: Boolean;
begin
  Result := CompletionProposal.Active;

  if not Result then
  begin
    Exit;
  end;

  { 주의: 팝업은 <b>캐럿 자리</b>에 뜨고 키를 편집기에서 받는다 — 포커스가 다른 데 있으면
    떴다가 곧바로 사라진다(메뉴로 부르면 늘 그 상태다). }
  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  ShowCompletion;
end;

function TMarkdownSourceEditor.ToggleBoxDrawing: Boolean;
begin
  if FBoxDrawing then
  begin
    StopBoxDrawing;

    Exit(False);
  end;

  var LFirst := 0;
  var LLast := 0;

  Result := BoxDrawRange(LFirst, LLast);

  if not Result then
  begin
    Exit;
  end;

  FBoxDrawing := True;

  if Assigned(FOnBoxDrawingChanged) then
  begin
    FOnBoxDrawingChanged(Self);
  end;
end;

function TMarkdownSourceEditor.ToggleTask(ALine: Integer): Boolean;
begin
  Result := False;

  if ReadOnly or (ALine < 0) or (ALine >= Lines.Count) then
  begin
    Exit;
  end;

  var LBox := TaskBoxCharOf(Lines[ALine]);

  if LBox = 0 then
  begin
    Exit;
  end;

  var LNew := 'x';

  if Lines[ALine][LBox] <> ' ' then
  begin
    LNew := ' ';
  end;

  var LCaret := TextPosition;
  var LStart := TextPosition;
  LStart.Line := ALine;
  LStart.Char := LBox;
  var LEnd := LStart;
  LEnd.Char := LBox + 1;

  // 주의: 묶음으로 감싼다 — SelectedText 는 지우기·넣기를 따로 쌓아 Ctrl+Z 한 번에 상자가 빈 채로 남는다(ReplaceLines 와 같은 까닭).
  BeginUndoBlock;
  try
    SelectionStartPosition := LStart;
    SelectionEndPosition := LEnd;
    SelectedText := LNew;
    TextPosition := LCaret;
    CollapseSelection;
  finally
    EndUndoBlock;
  end;

  // 주의: SelectedText 는 Modified·DoChange 를 세우지 않는다 — 안 세우면 탭에 「수정됨」이 서지 않는다(ReplaceLines 참조).
  Modified := True;
  DoChange;

  Result := True;
end;

function TMarkdownSourceEditor.WrapSelection(const AMark: string): Boolean;
begin
  Result := False;

  var LText := SelectedText;

  { 고른 것이 없으면 표식만 넣고 그 사이에 커서를 둔다 — 「이제 여기에 치면 된다」가 된다. }
  if LText = '' then
  begin
    var LPos := TextPosition;

    InsertText(AMark + AMark);

    LPos.Char := LPos.Char + Length(AMark);
    TextPosition := LPos;

    Exit(True);
  end;

  { 이미 감싸여 있으면 벗긴다(토글). }
  if (Length(LText) >= 2 * Length(AMark)) and LText.StartsWith(AMark) and LText.EndsWith(AMark) then
  begin
    SelectedText := Copy(LText, Length(AMark) + 1, Length(LText) - 2 * Length(AMark));

    CollapseSelection;

    Exit(True);
  end;

  SelectedText := AMark + LText + AMark;

  CollapseSelection;

  Result := True;
end;

{$ENDREGION}

end.
