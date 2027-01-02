/// <summary>
///   Themed multiline text display and editing control (own Direct2D implementation).
///   Task 1: TStrings storage + read-only display + vertical scroll + visible line virtualization.
///   Task 2: caret + keyboard navigation + selection + mouse hit test + blinking.
///   Task 4: WordWrap layout + horizontal scroll + finishing ScrollBars mapping.
///   Task 5: multiline IME (inline composition display and commit) + EM_LINESCROLL/EM_SCROLLCARET compatibility shim.
/// </summary>
unit Vcl.Memo;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Imm,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Color,
  Vcl.StdCtrls,
  Vcl.Controls,
  Vcl.Ime,
  Vcl.Direct2D,
  Vcl.EditMenu,
  Vcl.ScrollControl,
  Vcl.Style,          { TControlStyleState: argument of ImeHighlightColor }
  Vcl.Themes,
  Vcl.EditMessages,   { Messages of the Win32 edit (EM_SETSEL ...) }
  Vcl.EditTarget,     { IEditTarget }
  Vcl.UIAProvider,
  Vcl.UITypes;
{$ENDREGION}

const
  /// <summary>Default inner padding around the memo text (96DPI logical px): the left and right match the left and
/// right padding (8) of <c>Vcl.Edit</c>.</summary>
  CMemoPaddingX = 8;
  CMemoPaddingY = 4;

type
  /// <summary>Cursor position: logical line (Line) + column (Col, 0-based character index).</summary>
  TMemoPos = record
    Line: Integer;
    Col: Integer;
  end;

  /// <summary>Visual row: logical line number + start column + character count.</summary>
  TMemoRow = record
    Line: Integer;      // Logical line index
    StartCol: Integer;  // Start column of the visual row (0-based)
    Len: Integer;       // Number of characters in this visual row
  end;

  /// <summary>Undo record: records an atomic insert or delete operation.</summary>
  TMemoUndoRec = record
    Caret: TMemoPos;      // Caret position before the operation
    Anchor: TMemoPos;     // Selection anchor before the operation (Line=-1 = no selection)
    InsertedText: string;   // Inserted text (for an insert)
    DeletedText: string;    // Deleted text (for a delete)
    DeletedAt: TMemoPos;  // Start position where the delete or insert happened
  end;

  { Forward declarations }
  TCustomMemo = class;

  /// <summary>TStrings storage of TMemo. Uses an internal TStringList as backing and calls LinesChanged of the owning
  ///   memo on change.</summary>
  TMemoStrings = class(TStrings)
  private
    FList: TStringList;
    FMemo: TCustomMemo;
    /// <summary>Splits a string containing line breaks into an array of lines. Without them, the original as one.</summary>
    /// <remarks>
    ///   Warning: <c>one item = one line</c> is the invariant of this list. If broken, <c>the screen draws overlapped</c>:
    ///   DirectWrite draws, so an item with newlines is <c>drawn as several lines while its height is computed as one
    ///   line</c> and the next line lands on top of it.
    ///   <para>The standard <c>TMemo</c> unfolds <c>Lines.Add(multiline)</c> into several lines, so code moved from
    ///   there breaks <c>silently</c>: no exception or warning (e.g. <c>Add</c>ing JSON whole makes text overlap).</para>
    /// </remarks>
    class function SplitToLines(const AStr: string): TArray<string>; static;
  protected
    function  Get(AIndex: Integer): string; override;
    function  GetCount: Integer; override;
    function  GetObject(AIndex: Integer): TObject; override;
    procedure Put(AIndex: Integer; const AStr: string); override;
    procedure PutObject(AIndex: Integer; AObject: TObject); override;
    procedure SetUpdateState(AUpdating: Boolean); override;
  public
    constructor Create(AMemo: TCustomMemo);
    destructor Destroy; override;
    /// <summary>Deletes all lines.</summary>
    procedure Clear; override;
    /// <summary>Deletes one line.</summary>
    procedure Delete(AIndex: Integer); override;
    /// <summary>Inserts one line at the given position.</summary>
    procedure Insert(AIndex: Integer; const AStr: string); override;
  end;

  /// <summary>
  ///   Inner padding around the memo text: by default 8 left and right, 4 top and bottom (96DPI logical px). Works the
  ///   same way as <c>TGroupBoxPadding</c> of the group box (sides at their default are not stored in the form file).
  /// </summary>
  TMemoPadding = class(TPadding)
  protected
    class procedure InitDefaults(Margins: TMargins); override;
  published
    property Left default CMemoPaddingX;
    property Top default CMemoPaddingY;
    property Right default CMemoPaddingX;
    property Bottom default CMemoPaddingY;
  end;

  /// <summary>Themed Direct2D multi-line text editing control: what <c>TMemo</c> publishes.</summary>
  TCustomMemo = class(TScrollControl, IAccessibleControl, IErrorState, IEditTarget, IEditMessageTarget, IUndoTarget, IValidatable, ILineSized)
  private
    FLines: TMemoStrings;
    FPlaceholder: string;
    FRows: TList<TMemoRow>;
    { Wrap results of wrapped lines (line characters to visual rows). FWrapCacheSig is width, font and scale: see
  WrapLine. }
    FWrapCache: TDictionary<string, TArray<TMemoRow>>;
    FWrapCacheSig: string;
    { Line characters to their width (px). FWidthCacheSig is font and scale: see LineWidth. }
    FWidthCache: TDictionary<string, Integer>;
    FWidthCacheSig: string;
    FErrorText: string;       // If not empty, error state: border in status.danger + the reason as a hint
    { The app's original hint, kept while the error overwrites the hint - restored when the error is cleared. }
    FSavedHint: string;
    FSavedParentShowHint: Boolean;
    FSavedShowHint: Boolean;
    FHintSaved: Boolean;
    FRequired: Boolean;       // Required input: border in required.border; ValidateInput catches an empty value
    FOnValidate: TValidateInputEvent;
    FReadOnly: Boolean;
    FByProgram: Boolean;       { SelText or EM_REPLACESEL is changing the text - allowed even when read only }
    FWantReturns: Boolean;
    FCharCase: TEditCharCase;
    FHideSelection: Boolean;
    FLeftMargin: Integer;
    FRightMargin: Integer;
    FContentPadding: TPadding;
    { Viewport width used by the current line layout (RebuildLayout): if the stylesheet changes padding, it is noticed at
  paint time and laid out again. }
    FLayoutWidth: Integer;
    FImeMode: TImeMode;
    /// Input context detached by imDisable (for restoring)
    FImeSavedContext: HIMC;
    FWantTabs: Boolean;
    FLineSpacing: Integer;
    FWordWrap: Boolean;
    FAlignment: TAlignment;
    FScrollStyle: System.UITypes.TScrollStyle;
    FOnChange: TNotifyEvent;
    FInLinesChanged: Boolean;
    { FOwnEdit: the current line change is the memo's own edit (input, delete, undo). Otherwise code changed Lines.
      FLinesDirty: lines changed again inside the OnChange handler (see LinesChanged). }
    FOwnEdit: Boolean;
    FLinesDirty: Boolean;
    FMaxLength: Integer;
    FAutoPopupMenu: Boolean;   // whether to show the standard edit menu when PopupMenu is not assigned

    // Task 3: Undo/Redo stacks
    FUndo: TList<TMemoUndoRec>;
    { The text UndoEdit restores. Recorded when the person starts editing }
    FBeforeText: string;
    FBeforeKept: Boolean;
    FBeforeModified: Boolean;
    FRedo: TList<TMemoUndoRec>;

    // Task 2: caret/selection fields
    FCaret: TMemoPos;
    FSelAnchor: TMemoPos;   // Line=-1 means no selection
    FCaretOn: Boolean;
    FModified: Boolean;
    FMouseSel: Boolean;
    FWordDrag: Boolean;       // Dragging with the double click held: extends the selection by words
    FWordLoCol, FWordHiCol: Integer;   // Column range of the word picked by double click (line FWordClickLine)
    FLastMouseX, FLastMouseY: Integer;  // Last mouse position while dragging: used for auto scroll while it stays outside
    FDesiredX: Integer;   // Horizontal position (pixels) kept during up/down movement. -1 if none yet
    FKeepX: Boolean;      // Mark that keeps MoveCaret from clearing FDesiredX
    FTypingRun: Boolean;  // Whether the previous edit was continued typing: if True, the next character is merged into the same undo step
    FWordClickTick: Cardinal;   // Time of the last double click: one more click right after (triple click) selects the line
    FWordClickLine: Integer;

    // Task 5: string being composed by the IME (GCS_COMPSTR)
    FImeComp: string;
    { in FImeComp: the input method's cursor, and the part being converted }
    FImeCursor: Integer;
    FImeTarget: Integer;
    FImeTargetLength: Integer;

    function  GetLines: TStrings;
    function  GetText: string;
    procedure SetText(const AValue: string);
    procedure SetLines(const AValue: TStrings);
    procedure SetImeMode(AValue: TImeMode);
    procedure SetPlaceholder(const AValue: string);
    procedure SetRequired(AValue: Boolean);
    procedure SetLineSpacing(AValue: Integer);
    procedure SetWordWrap(AValue: Boolean);
    procedure SetAlignment(AValue: TAlignment);
    /// <summary>Returns the number of pixels one line of <c>AText</c> is pushed within the viewport, reflecting
/// alignment.</summary>
    function  AlignOffsetX(const AText: string): Integer;
    procedure SetReadOnly(AValue: Boolean);
    function  IsLocked: Boolean;
    procedure SetLeftMargin(AValue: Integer);
    procedure SetRightMargin(AValue: Integer);
    procedure SetContentPadding(const AValue: TPadding);
    procedure ContentPaddingChanged(ASender: TObject);
    procedure SetHideSelection(AValue: Boolean);
    procedure SetScrollStyle(AValue: System.UITypes.TScrollStyle);
    procedure ApplyScrollBars;

    // Safe access to an empty model
    /// <summary>Returns whether there is not a single character.</summary>
    /// <remarks>
    ///   Warning: <c>there are two shapes of empty</c>: <c>Count = 0</c> right after creation or after <c>Clear</c>,
    ///   and <c>Count = 1</c> with a single empty line left. Missing the former means <c>a newly created memo is not
    ///   counted as empty.</c>
    ///   Do not substitute <c>FLines.Text = ''</c>: that concatenates all lines every time.
    /// </remarks>
    function  IsEmptyText: Boolean;
    /// <summary>Highlight color for IME composition and selection background.</summary>
    /// <param name="AState">Current state (disabled, focused, normal).</param>
    /// <param name="ABg">Background color: if the highlight color equals it, it reverts to the theme.</param>
    /// <returns>Highlight color.</returns>
    function  ImeHighlightColor(AState: TControlStyleState; ABg: TColor): TColor;
    /// <summary>Draws the IME characters being composed at the caret (background highlight + characters +
/// underline).</summary>
    /// <param name="ALineTop">Top Y of that row.</param>
    /// <param name="ATextY">Y to put the characters at: must be on the same line as the body.</param>
    /// <param name="ALineH">Row height.</param>
    /// <param name="AHighlight">Background highlight color.</param>
    /// <param name="AFg">Text and underline color.</param>
    /// <remarks>
    ///   Warning: <c>two places call it: the body loop and the empty memo.</c> There must be only one copy so that both
    ///   cases look the same: copied, only one side gets fixed and only the first character of an empty memo looks
    ///   different.
    /// </remarks>
    procedure PaintImeComposition(ALineTop, ATextY, ALineH: Integer;
      AHighlight, AFg: TColor);
    /// <summary>Safe line accessor that returns '' when out of range or the list is empty (handles Count=0).</summary>
    function  LineStr(AIndex: Integer): string;

    // Task 3: internal editing helpers (the caller records undo; only the model is changed)
    procedure DeleteRange(const ALo, AHi: TMemoPos);
    procedure InsertRaw(const APos: TMemoPos; const AStr: string; out AEnd: TMemoPos);
    function  PosAfter(const AStart: TMemoPos; const AStr: string): TMemoPos;

    // Task 3: SelStart/SelLength/SelText accessors
    function  GetCaretPos: TPoint;
    procedure SetCaretPos(const AValue: TPoint);
    function  GetSelStart: Integer;
    procedure SetSelStart(AValue: Integer);
    function  GetSelLength: Integer;
    procedure SetSelLength(AValue: Integer);
    { what is chosen, as the memo has it: what is copied and undone }
    function  ChosenText: string;
    procedure SetSelText(const AStr: string);

    // Task 4: WordWrap helpers
    /// <summary>Splits logical line ALineIdx into an array of visual rows fitted to the viewport width.</summary>
    function  WrapLine(ALineIdx: Integer): TArray<TMemoRow>;
  protected
    /// <summary>Selected text: read by <see cref="SelText"/> and <see cref="GetSelTextBuf"/>. A derived class can override
/// it to change it (as in Delphi).</summary>
    /// <remarks>Copy, cut and undo do not use this but the control's text as is.</remarks>
    function  GetSelText: string; virtual;
    /// <summary>Line spacing scaled to the current DPI (device px).</summary>
    function  LineSpacingPx: Integer;

    /// <summary>
    ///   Draws the characters of one visual row. <c>The place a derived class swaps out to paint colors
    ///   separately</c>.
    /// </summary>
    /// <param name="AText">Text actually drawn on this visual row (a piece cut by wrapping).</param>
    /// <param name="AX">Draw start X (alignment and horizontal scroll already applied).</param>
    /// <param name="AY">Draw start Y.</param>
    /// <param name="AColor">Body text color: used for parts the derived class does not set.</param>
    /// <param name="ALine">Logical line number (index in <c>Lines</c>).</param>
    /// <param name="AStartCol">Which character of the logical line this visual row starts at (0-based).</param>
    /// <remarks>
    ///   Warning: <c>why this place was split out.</c> Bringing in a whole text editor engine for simple highlighting
    ///    (time marks in lyrics, key=value, log levels) is not worth it. Swapping only this one adds color while
    ///    <c>keeping editing, selection, caret and IME</c>.
    ///   Warning: <c>selection background and caret are drawn outside this method</c>: the derived class only cares
    ///   about the characters.
    ///   Warning: the default implementation draws in one color.
    ///   <para>A ready-to-use derived class is <c>TSyntaxMemo</c> of <c>Vcl.Memo.Syntax</c>.</para>
    /// </remarks>
    procedure DrawRowText(const AText: string; AX, AY: Integer; AColor: TColor;
      ALine, AStartCol: Integer); virtual;
    { The text is data: swallowing '&' as an accelerator misaligns the visible characters and the caret position }
    function  DrawsLiteralText: Boolean; override;

    /// <summary>Font row height (device px) at the current DPI.</summary>
    function  LineHeight: Integer;
    { IEditMessageTarget: the messages of Win32's edit control (Vcl.EditMessages) }
    procedure RememberBefore;
    function  MessageText: string;
    procedure SetMessageText(const AValue: string);
    function  GetModified: Boolean;
    procedure SetModified(AValue: Boolean);
    function  GetMaxLength: Integer;
    procedure SetMaxLength(AValue: Integer);
    function  GetPasswordChar: Char;
    procedure SetPasswordChar(AValue: Char);
    function  GetTextHint: string;
    procedure SetTextHint(const AValue: string);
    function  GetMargins: TPoint;
    procedure SetMargins(ALeft, ARight: Integer);
    function  IsMultiLine: Boolean;
    /// <summary>Width of the longest visual row (device px).</summary>
    function  ContentTextWidth: Integer;
    /// <summary>Recalculates FRows + calls SetContentSize.</summary>
    procedure RebuildLayout;
    { Width of one line of text: the remembered value is used for the same text (the D2D font must already be set). }
    function  LineWidth(const AText: string): Integer;
    /// <summary>Model change callback: RebuildLayout + Invalidate + DoChange.</summary>
    procedure LinesChanged;
    /// <summary>Dispatches FOnChange.</summary>
    procedure DoChange; virtual;
    /// <summary>Delphi's <c>Change</c>: the text changed. Raises OnChange. Ported memos override it.</summary>
    procedure Change; virtual;
    /// <summary>Scroll viewport: with the padding inset applied.</summary>
    function  ScrollViewportRect: TRect; override;
    /// <summary>Scroll bar area: placed at the inner edge of the border regardless of text padding.</summary>
    function  ScrollBarBoundsRect: TRect; override;
    /// <summary>
    ///   Returns the inner padding around the text in pixels at the current DPI (<c>Left</c>, <c>Top</c>, <c>Right</c>,
    ///   <c>Bottom</c> are the padding of each side).
    /// </summary>
    /// <remarks>
    ///   Warning: <c>this is the one place that decides padding.</c> Wrap width, scroll range, caret, selection,
    ///   coordinate conversion and the IME position all go through <c>ScrollViewportRect</c>, which uses this value.
    ///   Warning: if <c>ContentPadding</c> is left at its default, the sides set by the stylesheet's <c>padding</c>
    ///   follow that value. Changing even one side of <c>ContentPadding</c> makes all four sides the property values.
    /// </remarks>
    function  ContentPaddingPx: TRect;
    function  PaintsChosenColor: Boolean; override;
    function  IsDefaultColor(AValue: TColor): Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure PaintMemoD2D(ACanvas: TD2DCanvas);
    procedure Resize; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure CreateParams(var AParams: TCreateParams); override;

    // Task 2: focus/timer/keyboard/mouse handlers
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure CMWantSpecialKey(var AMsg: TWMKey); message CM_WANTSPECIALKEY;

    // Task 5: IME message handlers + compatibility shim
    /// <summary>Applies the mode again when the keyboard layout changes (same situation as Vcl.Edit).</summary>
    procedure WMInputLangChange(var AMsg: TMessage); message WM_INPUTLANGCHANGE;
    procedure WMImeStartComposition(var AMsg: TMessage); message WM_IME_STARTCOMPOSITION;
    procedure WMImeComposition(var AMsg: TMessage); message WM_IME_COMPOSITION;
    procedure WMImeEndComposition(var AMsg: TMessage); message WM_IME_ENDCOMPOSITION;
    procedure WMImeChar(var AMsg: TMessage); message WM_IME_CHAR;
    procedure WMImeRequest(var AMsg: TMessage); message WM_IME_REQUEST;
    { what is being composed goes into the text now; the input method is told to forget it }
    procedure CommitVisibleComposition;
    procedure WMContextMenu(var AMsg: TWMContextMenu); message WM_CONTEXTMENU;

    /// <summary>Commands to enable now in the standard edit menu.</summary>
    function  EditMenuCommands: TEditMenuCommands; virtual;
    /// <summary>Executes the command chosen in the standard edit menu.</summary>
    procedure ExecEditMenuCommand(ACommand: TEditMenuCommand); virtual;

    procedure UpdateImePosition;
    function  GetImeStr(AType: DWORD): string;

    /// <summary>Applies the current ImeMode to the window (on focus entry and layout change).</summary>
    procedure ApplyImeMode;
    procedure SetIme(AWindow: HWND); overload; override;
    procedure ResetIme(AWindow: HWND); overload; override;
    procedure DoEnter; override;
    procedure DoExit; override;
    /// <summary>
    ///   Arrow keys, Home, End, PageUp and PageDown <c>move the caret</c>: they are not passed down to the scroll
    ///   control's scroll handling.
    /// </summary>
    /// <remarks>
    ///   Warning: if this is False, <c>TScrollControl.KeyDown</c> consumes arrow keys as scrolling and sets
    ///   <c>Key := 0</c>, so the caret movement of <c>KeyDown</c> below (including Ctrl+Home/End and Ctrl+Left/Right)
    ///   never runs.
    /// </remarks>
    function  ArrowKeysMoveSelection: Boolean; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure KeyPress(var Key: Char); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>Double click selects a word (a run of spaces or symbols is one too). One more click right after selects
/// the line.</summary>
    procedure DoubleClick(X, Y: Single); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;

    // Task 2: coordinate conversion (the public versions are in the public section)
    /// <summary>
    ///   Client X coordinate where the characters of visual row <c>ARowIdx</c> start (horizontal scroll and alignment
    ///   applied).
    /// </summary>
    /// <remarks>
    ///   Warning: if <see cref="Alignment"/> is not <c>taLeftJustify</c>, <c>the value differs per row</c>, because the
    ///   shift depends on the text width. Rendering, caret and selection <c>must all use this</c> to point at the same
    ///   place.
    /// </remarks>
    function  RowOriginX(ARowIdx: Integer): Integer;

    // Task 2: selection normalization
    /// <summary>True if there is a selection.</summary>
    function  HasSel: Boolean;
    /// <summary>Monotonically increasing absolute offset (for ordering the selection).</summary>
    function  PosToAbsolute(const APos: TMemoPos): Integer;
    /// <summary>Low end of the selection range (whichever of caret and anchor comes first).</summary>
    function  NormSelLo: TMemoPos;
    /// <summary>High end of the selection range (whichever of caret and anchor comes last).</summary>
    function  NormSelHi: TMemoPos;
    /// <summary>Converts an absolute offset to (Line, Col).</summary>
    function  AbsoluteToPos(AAbs: Integer): TMemoPos;
    /// <summary>A position as a character index in <c>Text</c>: a line break counts as 2 characters (CR+LF), as in the
/// Windows memo.</summary>
    function  PosToTextOffset(const APos: TMemoPos): Integer;
    /// <summary>A character index in <c>Text</c> as a position: the reverse of <see cref="PosToTextOffset"/>.</summary>
    function  TextOffsetToPos(AOffset: Integer): TMemoPos;
    /// <summary>Gets the run of the same kind (space, word, symbol) that a column of a line belongs to.</summary>
    procedure WordBoundsAt(ALine, ACol: Integer; out AStart, AEnd: Integer);
    procedure SelScrollTick;

    // Task 2: caret movement
    /// <summary>Clamps the (Line, Col) bounds to the FLines/FRows range.</summary>
    function  ClampPos(const APos: TMemoPos): TMemoPos;
    /// <summary>Moves the caret to ANew. If AExtend=True, extends the selection.</summary>
    procedure MoveCaret(const ANew: TMemoPos; AExtend: Boolean);
    /// <summary>Adjusts the scroll so the caret is inside the viewport.</summary>
    procedure EnsureCaretVisible;
    // Word-wise movement and deletion (Ctrl+Left/Right, Ctrl+Backspace/Delete)
    /// <summary>Horizontal position (pixels) that up/down movement aims for: the first value is kept during continued
    /// movement, so it returns even after passing short lines.</summary>
    function  DesiredX: Integer;
    /// <summary>Start of the previous word before APos. At the start of a line, the end of the previous line.</summary>
    function  PrevWordPos(const APos: TMemoPos): TMemoPos;
    /// <summary>Start of the next word after APos. At the end of a line, the start of the next line.</summary>
    function  NextWordPos(const APos: TMemoPos): TMemoPos;
    /// <summary>Without a selection, deletes from the caret to the start of the previous (next) word. With a selection,
/// deletes the selection.</summary>
    procedure DeleteWord(AForward: Boolean);
  public
    function TakesComposedText: Boolean; override;
    procedure EndComposition(AKeeps: Boolean); override;
    procedure DefaultHandler(var AMessage); override;
    /// <summary>Reverts what was edited since arriving at this field to how it was before. See
/// <see cref="TControl.UndoEdit"/>.</summary>
    function  UndoEdit: Boolean; override;
    /// <summary>Inserts the text being composed and commits it as the value. See <see cref="TControl.FinishEdit"/>.</summary>
    function  FinishEdit: Boolean; override;
    procedure KeepEdit; override;
    function  EditsWithKey(AKey: Word; AShift: TShiftState): Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Baseline of the first line's characters (designer baseline snapping): the same place as Paint: viewport
/// top + half the row spacing + font baseline.</summary>
    function TextBaseline: Single; override;
    { ILineSized }
    function HeightForLines(ACount: Integer): Integer;
    function UsualLines: Integer;
    /// <summary>The in-place value of a multiline input control is <c>Text</c>.</summary>
    function SetDisplayText(const AValue: string): Boolean; override;

    // IAccessibleControl: multiline text editor (Value=Text).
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

    /// <summary>Deletes all lines.</summary>
    procedure Clear;

    // Task 3: editing API
    /// <summary>Inserts AStr at the current caret position. A selection is deleted first.</summary>
    procedure InsertText(const AStr: string);
    /// <summary>Deletes the current selection. Does nothing without a selection.</summary>
    procedure DeleteSelection;
    /// <summary>Deletes the selected text (same as the VCL). Does nothing if nothing is selected.</summary>
    procedure ClearSelection;
    /// <summary>Puts the selected text into <c>ABuffer</c> (<c>ABufSize</c> characters including the final #0). Returns
/// the number of characters put.</summary>
    function  GetSelTextBuf(ABuffer: PChar; ABufSize: Integer): Integer;
    procedure SetSelTextBuf(ABuffer: PChar);
    /// <summary>Selects from <c>AStart</c> to <c>AEnd</c>. The caret is at <c>AEnd</c> - to have it in front, pass them
/// reversed. If the two are equal only the caret moves (EM_SETSEL).</summary>
    procedure SelectRange(AStart, AEnd: Integer);
    /// <summary>Replaces the selected text with <c>AText</c>. Without a selection inserts at the caret position. Changes
/// even when read only, and can be undone (EM_REPLACESEL).</summary>
    procedure ReplaceSelection(const AText: string);
    /// <summary>Number of rows on screen. A wrapped line is several rows; the number of lines of text is
/// <c>Lines.Count</c> (EM_GETLINECOUNT).</summary>
    function  RowCount: Integer;
    /// <summary>Position of the first character of a row (counted like <c>SelStart</c>, EM_LINEINDEX).</summary>
    function  RowStart(ARow: Integer): Integer;
    /// <summary>Number of characters in a row (EM_LINELENGTH).</summary>
    function  RowLength(ARow: Integer): Integer;
    /// <summary>Text of a row, without the line break (EM_GETLINE).</summary>
    function  RowText(ARow: Integer): string;
    /// <summary>Row holding that character position. The caret's row is <c>RowOfOffset(SelStart)</c>
/// (EM_LINEFROMCHAR).</summary>
    function  RowOfOffset(AOffset: Integer): Integer;
    /// <summary>First visible row (EM_GETFIRSTVISIBLELINE).</summary>
    function  FirstVisible: Integer;
    /// <summary>Scrolls by character width and row units. The caret stays (EM_LINESCROLL).</summary>
    procedure ScrollRows(AColumns, ARows: Integer);
    /// <summary>Number of rows that fit in one screen.</summary>
    function  RowsInView: Integer;
    /// <summary>Scrolls so that the caret is visible (EM_SCROLLCARET).</summary>
    procedure ScrollCaretIntoView;
    /// <summary>Top left point of a character position, relative to the control (EM_POSFROMCHAR).</summary>
    function  OffsetToPoint(AOffset: Integer): TPoint;
    /// <summary>Character position closest to the point (EM_CHARFROMPOS).</summary>
    function  PointToOffset(const APoint: TPoint): Integer;
    /// <summary>Area where the text is visible, relative to the control (EM_GETRECT).</summary>
    function  TextArea: TRect;
    procedure ClearUndo;
    /// <summary>Deletes the character before the caret (Backspace). With a selection, deletes the selection.</summary>
    procedure DeleteBackward;
    /// <summary>Deletes the character after the caret (Delete). With a selection, deletes the selection.</summary>
    procedure DeleteForward;
    /// <summary>Selects all the text.</summary>
    procedure SelectAll;

    /// <summary>Sets an error reason (a string) or clears it (an empty string): <c>IErrorState</c>.</summary>
    /// <param name="AValue">Reason shown to the user. An empty string returns to the normal state.</param>
    /// <remarks>Warning: <c>TValidator</c> sets the reason through this path. The value can also be read and written
    ///   with <see cref="ErrorText"/>.</remarks>
    procedure SetErrorText(const AValue: string);
    /// <summary>Error reason currently set: <c>IErrorState</c>. An empty string if none.</summary>
    /// <returns>Error reason.</returns>
    function  GetErrorText: string;
    /// <summary>
    ///   Evaluates <c>Required</c> and <c>OnValidate</c> (<c>IValidatable</c>). Only judges; does not show an error.
    ///   The item name comes from the caption of the <c>TLabel</c> whose <c>FocusControl</c> points to this memo.
    /// </summary>
    /// <param name="AError">Failure reason.</param>
    /// <returns>True if it passes.</returns>
    function  ValidateInput(out AError: string): Boolean;
    /// <summary>Copies the selection to the clipboard.</summary>
    procedure CopyToClipboard;
    /// <summary>Cuts the selection to the clipboard.</summary>
    procedure CutToClipboard;
    /// <summary>Pastes the clipboard text at the current caret position.</summary>
    procedure PasteFromClipboard;
    // IEditTarget - used when toolbars and menus command standard editing on the focused control.
    /// <summary>True when there is selected text and not <c>ReadOnly</c>.</summary>
    function  CanCut: Boolean;
    /// <summary>True if there is selected text.</summary>
    function  CanCopy: Boolean;
    /// <summary>True when not <c>ReadOnly</c> and the clipboard has Unicode text.</summary>
    function  CanPaste: Boolean;
    /// <summary>True when there is selected text and not <c>ReadOnly</c>.</summary>
    function  CanDelete: Boolean;
    /// <summary>True if there is at least one character.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>Calls <see cref="CutToClipboard"/>.</summary>
    procedure EditCut;
    /// <summary>Calls <see cref="CopyToClipboard"/>.</summary>
    procedure EditCopy;
    /// <summary>Calls <see cref="PasteFromClipboard"/>.</summary>
    procedure EditPaste;
    /// <summary>Deletes the selected characters (the clipboard is not touched).</summary>
    procedure EditDelete;
    /// <summary>Calls <c>SelectAll</c>.</summary>
    procedure EditSelectAll;

    /// <summary>Cancels the last editing operation.</summary>
    procedure Undo;
    /// <summary>Redoes a canceled editing operation.</summary>
    procedure Redo;
    /// <summary>True if there is an operation that can be undone.</summary>
    function  CanUndo: Boolean;
    /// <summary>True if there is an operation that can be redone.</summary>
    function  CanRedo: Boolean;
    /// <summary>Calls <see cref="Undo"/> (<c>IUndoTarget</c>).</summary>
    procedure EditUndo;
    /// <summary>Calls <see cref="Redo"/> (<c>IUndoTarget</c>).</summary>
    procedure EditRedo;

    /// <summary>
    ///   Returns the index of the <c>visual row</c> that <paramref name="APos"/> belongs to.
    /// </summary>
    /// <param name="APos">Logical line and column position.</param>
    /// <returns>Visual row index (0-based). Same as the line number when <c>WordWrap</c> is off.</returns>
    /// <remarks>
    ///   Warning: it is <c>a visual row, not a logical line</c>: a line wrapped by <c>WordWrap</c> is one logical line
    ///   in several visual rows. To get the screen Y, pass this value to <see cref="RowToY"/>.
    /// </remarks>
    function  CaretToRow(const APos: TMemoPos): Integer;
    /// <summary>
    ///   Converts a caret position to <c>client pixel coordinates</c> (scroll and alignment applied).
    /// </summary>
    /// <param name="APos">Logical line and column position.</param>
    /// <returns>Client coordinates of the top left corner of the character. The height is the line height.</returns>
    /// <remarks>
    ///   Warning: screen coordinates with the scroll position <c>already subtracted</c>: a place scrolled off screen
    ///   gives negative or out-of-control coordinates. <see cref="Alignment"/> is applied too.
    /// </remarks>
    function  CaretToPixel(const APos: TMemoPos): TPoint;
    /// <summary>
    ///   Converts client pixel coordinates to the nearest caret position.
    /// </summary>
    /// <param name="AX">Client X.</param>
    /// <param name="AY">Client Y.</param>
    /// <returns>Nearest logical line and column. Out-of-range coordinates come back <c>clipped to the edge</c>.</returns>
    /// <remarks>
    ///   Warning: <c>it is exposed to move "where it was dropped" to the caret in drag and drop</c>: use this instead
    ///   of poking through with a derived class hack (<c>class(TMemo)</c>). Convert coordinates first with
    ///   <c>ScreenToClient</c>.
    /// </remarks>
    function  PixelToCaret(AX, AY: Integer): TMemoPos;
    /// <summary>
    ///   Converts a visual row index to a <c>content-relative</c> Y coordinate (px).
    /// </summary>
    /// <param name="ARow">Visual row index (0-based).</param>
    /// <returns>Y (px) from the top of the content.</returns>
    /// <remarks>
    ///   Warning: <c>not a client coordinate</c>: the scroll is not subtracted. If you need screen coordinates, add
    ///   <c>ScrollViewportRect.Top - ScrollTop</c> or use <see cref="CaretToPixel"/>.
    /// </remarks>
    function  RowToY(ARow: Integer): Integer;

    /// <summary>Shows the standard edit menu (cut, copy, paste…) at screen coordinates.</summary>
    /// <param name="AScreenPos"><c>Screen</c> coordinates where the menu goes.</param>
    /// <remarks>Works regardless of <c>AutoPopupMenu</c>.</remarks>
    procedure ShowEditMenu(const AScreenPos: TPoint);

    /// <summary>
    ///   Caret position: <c>X</c> is the column, <c>Y</c> the line (both from 0). Corresponds to VCL
    ///   <c>TMemo.CaretPos</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: out-of-range values go in <c>clipped</c> (no exception): safe without the caller checking the line
    ///   count and line length again.
    /// </remarks>
    property CaretPos: TPoint read GetCaretPos write SetCaretPos;
    /// <summary>
    ///   Whether the content changed (corresponds to VCL <c>TMemo.Modified</c>). Reset to <c>False</c> after saving.
    /// </summary>
    /// <remarks>
    ///   Warning: filling <c>Lines</c> by code also counts as a change, as in VCL. Right after loading, the caller
    ///   must set it to <c>False</c> so that "do you want to save" does not appear needlessly.
    /// </remarks>
    property Modified: Boolean read FModified write FModified default False;
    /// <summary>Absolute offset of the selection start. Writing moves the caret and clears the selection.</summary>
    property SelStart: Integer read GetSelStart write SetSelStart;
    /// <summary>Number of selected characters. Writing sets the selection range from the current SelStart.</summary>
    property SelLength: Integer read GetSelLength write SetSelLength;
    /// <summary>Selected text. Writing replaces the selection.</summary>
    property SelText: string read GetSelText write SetSelText;

    /// <summary>Whole text (joined with CRLF).</summary>
    property Text: string read GetText write SetText;
    /// <summary>
    ///   Placeholder text. The <c>same value</c> as <see cref="Placeholder"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: the edit family (<c>TCustomEdit</c>) exposes the same thing as <c>TextHint</c>, the VCL standard
    ///   name: siblings with different names trip up every code port. However, forms already saved <c>Placeholder</c>
    ///   in the form file, so <c>only that one is published</c> and this alias is code-only (public). If both were
    ///   published, the same value would be stored twice in the form file.
    /// </remarks>
    property TextHint: string read FPlaceholder write SetPlaceholder;

  published
    /// <summary>
    ///   Background color. If not set, the theme's, and it is not written to the form file.
    /// </summary>
    /// <remarks>
    ///   The order relative to <c>Style</c> and CSS is in <see cref="TCustomControl.ChosenBackground"/>. <c>clWindow</c>
    ///   is the same as not set.
    /// </remarks>
    property Color;
    /// <summary>
    ///   Horizontal alignment of the text (corresponds to VCL <c>TMemo.Alignment</c>). Default <c>taLeftJustify</c>.
    /// </summary>
    /// <remarks>
    ///   <para>Rendering, caret and selection <c>all</c> follow this value: editing centered text does not make the
    ///   characters jump left.</para>
    ///   <para>Warning: <c>the shift differs per line</c>: alignment is computed per line, so deleting one character
    ///   moves the whole line. There is no justified paragraph alignment.</para>
    ///   <para>Warning: if a line is <c>longer than the viewport, the alignment disappears</c> (there is no room to
    ///   shift, so it is left based). This happens for long lines with <c>WordWrap</c> off.</para>
    /// </remarks>
    property Alignment: TAlignment read FAlignment write SetAlignment default taLeftJustify;
    /// <summary>List of lines. Accessed from outside through the TStrings interface.</summary>
    property Lines: TStrings read GetLines write SetLines;
    /// <summary>Whether read-only. If True, keyboard input is ignored (Task 3 editing implementation).</summary>
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;
    /// <summary>
    ///   Input method state to set on receiving focus. Default <c>imDontCare</c> (not touched).
    /// </summary>
    /// <remarks>For multiline input, <c>imDontCare</c> or <c>imOpen</c> is usually right.</remarks>
    property ImeMode: TImeMode read FImeMode write SetImeMode default imDontCare;
    /// <summary>
    ///   Guide text shown instead when the text <c>is empty</c>. If empty (default), nothing is drawn.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>it replaces a label outside the box.</c> A label beside saying "what to write here" keeps taking
    ///   up that line even after the text is written: the guide is needed only when needed (when empty). Removing the
    ///   label shortens the dialog by one line.
    ///   Warning: <c>the guide is not text</c>: it is not in <c>Text</c> and not saved, and it shows as long as the
    ///   text is empty even with focus (disappears when input starts).
    /// </remarks>
    property Placeholder: string read FPlaceholder write SetPlaceholder;
    /// <summary>
    ///   If True, required input: the border is shown in the theme token 'required.border' color (the same rules as
    ///   <c>TCustomEdit</c>: kept even with a value, the error color wins, none when disabled), and
    ///   <c>TCustomForm.ValidateInputs</c> catches an empty memo.
    /// </summary>
    property Required: Boolean read FRequired write SetRequired default False;
    /// <summary>App rule. Called after <c>Required</c> passes; filling <c>AError</c> means failure.</summary>
    property OnValidate: TValidateInputEvent read FOnValidate write FOnValidate;

    /// <summary>
    ///   Error reason. If not empty, the border is drawn in the <c>status.danger</c> color and the reason shows as a
    ///   hint.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>TValidator</c> sets this value through <see cref="IErrorState"/>: a balloon appears once and
    ///   disappears, so <c>the state must remain on the border</c> to know which field was the problem.
    /// </remarks>
    property ErrorText: string read FErrorText write SetErrorText;

    /// <summary>If off, Enter goes to the dialog's default button, and lines are broken with Ctrl+Enter.</summary>
    property WantReturns: Boolean read FWantReturns write FWantReturns default True;
    property CharCase: TEditCharCase read FCharCase write FCharCase default ecNormal;
    /// <summary>If off, the selection stays visible even without focus.</summary>
    property HideSelection: Boolean read FHideSelection write SetHideSelection default True;
    /// <summary>Extra space left and right of the text (96DPI logical pixels).</summary>
    property LeftMargin: Integer read FLeftMargin write SetLeftMargin default 0;
    property RightMargin: Integer read FRightMargin write SetRightMargin default 0;
    /// <summary>
    ///   Inner padding around the text (96DPI logical px). The default is 8 left and right and 4 top and bottom; with
    ///   0 the text touches the edge.
    /// </summary>
    /// <remarks>
    ///   Warning: wrap width, scroll range, caret, selection and hit testing all follow this padding.
    ///   <c>LeftMargin</c> and <c>RightMargin</c> are <c>added</c> to it.
    ///   Warning: left at the default, it follows the stylesheet's <c>padding</c> (sides the style does not set use the
    ///   default). Changing even one side makes this property win over the style.
    ///   Warning: the border (1px) is drawn inside, not outside, the padding: with 0 the text touches the border line,
    ///   so when used like a cell editor it is usual to turn off <c>Border.Visible</c> too.
    /// </remarks>
    property ContentPadding: TPadding read FContentPadding write SetContentPadding;
    /// <summary>
    ///   If True, the Tab key inserts a tab character into the text. Default False: Tab/Shift+Tab move focus to other
    ///   controls in the form (same meaning as VCL <c>TMemo.WantTabs</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: why the default is False: when the memo is one of several fields on a form, trapping Tab leaves no
    ///   keyboard way to reach the next field. Turn it on only for memos editing code or tables.
    ///   The implementation is <c>DLGC_WANTTAB</c> of <c>WM_GETDLGCODE</c>: VCL asks with this bit whether to turn Tab
    ///   into form navigation. Enter is still received by the memo (<see cref="WantReturns"/>). Esc goes to the
    ///   dialog's cancel button.
    /// </remarks>
    property WantTabs: Boolean read FWantTabs write FWantTabs default False;
    /// <summary>
    ///   <c>Extra</c> space between lines (96DPI logical px). Default 0: the font height as is.
    /// </summary>
    /// <remarks>
    ///   Warning: text made of consecutive short lines (lyrics, poems, lists) spaced at only the font height looks like
    ///    a block and the eye loses the line. 2~6 is enough.
    ///   Warning: <c>caret, selection and hit test all go through <c>LineHeight</c></c>, so this one value moves all
    ///    three together: widening only the drawing would misalign the clicked place and the caret.
    ///   Warning: the characters sit in the <c>middle</c> of the enlarged line (the space is split half above, half
    ///    below).
    /// </remarks>
    property LineSpacing: Integer read FLineSpacing write SetLineSpacing default 0;

    /// <summary>
    ///   Whether to wrap long lines to the width (default True). Off, there is a horizontal scroll.
    /// </summary>
    property WordWrap: Boolean read FWordWrap write SetWordWrap default True;
    /// <summary>Scroll bar display policy. Delegated to ScrollBarVisible through the TScrollStyle mapping.</summary>
    property ScrollBars: System.UITypes.TScrollStyle read FScrollStyle write SetScrollStyle default ssNone;
    /// <summary>Maximum number of characters that can be entered. 0 means unlimited (default). A line break counts as 1
/// character.</summary>
    property MaxLength: Integer read FMaxLength write FMaxLength default 0;
    /// <summary>
    ///   Whether right click shows the standard edit menu (undo, cut, copy, paste, delete, select all).
    ///   Default True.
    /// </summary>
    /// <remarks>
    ///   Warning: if <c>PopupMenu</c> is set, that one wins - the default menu must not take over a menu the app
    ///   chose. To remove the menu entirely, set this to False.
    /// </remarks>
    property AutoPopupMenu: Boolean read FAutoPopupMenu write FAutoPopupMenu default True;
    property PopupMenu;
    property Font;
    property Align;
    property Anchors;
    property TabOrder;
    property TabStop default True;
    /// <summary>
    ///   Fires when something dragged is dropped on this (VCL <c>TControl.OnDragDrop</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: drawing moved to D2D, but drag and drop uses VCL's message path as is: publishing it makes it work
    ///   just like a standard control. Without publishing, the <c>OnDragDrop</c> wiring of the form file
    ///   <c>silently disappears</c>.
    /// </remarks>
    property OnDragDrop;
    /// <summary>Fires while something dragged passes over this (decides whether to accept it).</summary>
    property OnDragOver;
    /// <summary>Fires when Lines changes.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  /// <summary>Several lines of text: <c>Lines</c>, <c>OnChange</c>, <c>ReadOnly</c>, <c>WordWrap</c>, <c>ScrollBars</c>.</summary>
  [ComponentPlatforms(pfidWindows)]
  TMemo = class(TCustomMemo)
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Clipbrd,
  Vcl.Forms,
  System.Lang,           { SLangDef — 검증 기본 문구 }
  Vcl.InputStyle,     { InputMarkedBorderColor — 오류·필수 테두리색 }
  Vcl.Labels;         { TLabel.CaptionFor — 검증 문구의 항목 이름 }
{$ENDREGION}

const
  // 캐럿 깜빡임 타이머 ID
  CARET_TIMER_ID = 1;
  // 끌어서 고르는 중 컨트롤 밖에서 자동 스크롤하는 타이머 ID와 간격(ms)
  SELSCROLL_TIMER_ID = 2;
  SELSCROLL_INTERVAL = 50;

{$REGION 'TMemoStrings'}

constructor TMemoStrings.Create(AMemo: TCustomMemo);
begin
  inherited Create;
  FMemo := AMemo;
  FList := TStringList.Create;
end;

destructor TMemoStrings.Destroy;
begin
  FreeAndNil(FList);
  inherited;
end;

function TMemoStrings.Get(AIndex: Integer): string;
begin
  Result := FList[AIndex];
end;

function TMemoStrings.GetCount: Integer;
begin
  Result := FList.Count;
end;

function TMemoStrings.GetObject(AIndex: Integer): TObject;
begin
  Result := FList.Objects[AIndex];
end;

class function TMemoStrings.SplitToLines(const AStr: string): TArray<string>;
begin
  { 흔한 쪽(개행 없음)에서 문자열 복사·분해를 하지 않는다 — 편집 중 줄마다 지나는 길이다. }
  if (AStr.IndexOf(#10) < 0) and (AStr.IndexOf(#13) < 0) then
  begin
    Result := [AStr];

    Exit;
  end;

  Result := AStr.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
end;

procedure TMemoStrings.Put(AIndex: Integer; const AStr: string);
begin
  var LParts := SplitToLines(AStr);
  FList[AIndex] := LParts[0];

  { 남은 줄은 뒤에 끼운다 — 표준 TMemo 에서 Lines[i] 에 여러 줄을 넣었을 때와 같다. }
  for var I := 1 to High(LParts) do
  begin
    FList.Insert(AIndex + I, LParts[I]);
  end;

  if UpdateCount = 0 then
  begin
    FMemo.LinesChanged;
  end;
end;

procedure TMemoStrings.PutObject(AIndex: Integer; AObject: TObject);
begin
  FList.Objects[AIndex] := AObject;
end;

procedure TMemoStrings.Clear;
begin
  FList.Clear;
  if UpdateCount = 0 then
  begin
    FMemo.LinesChanged;
  end;
end;

procedure TMemoStrings.Delete(AIndex: Integer);
begin
  FList.Delete(AIndex);
  if UpdateCount = 0 then
  begin
    FMemo.LinesChanged;
  end;
end;

procedure TMemoStrings.Insert(AIndex: Integer; const AStr: string);
begin
  var LParts := SplitToLines(AStr);
  for var I := 0 to High(LParts) do
  begin
    FList.Insert(AIndex + I, LParts[I]);
  end;

  if UpdateCount = 0 then
  begin
    FMemo.LinesChanged;
  end;
end;

procedure TMemoStrings.SetUpdateState(AUpdating: Boolean);
begin
  if not AUpdating then
  begin
    // EndUpdate 시점 — 배치 변경을 1회 반영
    FMemo.LinesChanged;
  end;
end;

{$ENDREGION}

{$REGION 'TMemo'}

class procedure TMemoPadding.InitDefaults(Margins: TMargins);
begin
  Margins.SetBounds(CMemoPaddingX, CMemoPaddingY, CMemoPaddingX, CMemoPaddingY);
end;

constructor TCustomMemo.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 뷰포트(ScrollViewportRect)가 이 값을 읽는다 — 아래의 배치보다 먼저 만든다.
    조상 생성자 안에서 불릴 때는 아직 없으므로 ContentPaddingPx 가 기본값으로 답한다. }
  FContentPadding := TMemoPadding.Create(Self);
  FContentPadding.OnChange := ContentPaddingChanged;

  { 주의: <b>「그린다」가 이 컨트롤의 기본이다.</b> <c>TBorder</c> 의 공장 기본은
    <c>Visible = False</c> 인데 여기는 늘 그려 왔다 — Paint 가 그 값을 보게 되면서
    기본을 <b>여기서 선언</b>하지 않으면 <b>모든 메모의 테두리가 사라진다</b>.
    주의: <c>InitDefaults</c> 는 현재값과 기본값을 함께 세운다 — <c>stored</c> 판정이
      「기본과 다른가」라 <c>.dfm</c> 에 군더더기가 안 실린다. }
  Border.InitDefaults(True, bscRounded, clNone, 0);

  FLines := TMemoStrings.Create(Self);
  FWantReturns := True;
  FHideSelection := True;
  FRows := TList<TMemoRow>.Create;
  FWrapCache := TDictionary<string, TArray<TMemoRow>>.Create;
  FWidthCache := TDictionary<string, Integer>.Create;
  FUndo := TList<TMemoUndoRec>.Create;
  FRedo := TList<TMemoUndoRec>.Create;
  FWordWrap := True;
  FMaxLength := 0;
  FImeMode := imDontCare;
  FAutoPopupMenu := True;
  FScrollStyle := ssNone;
  TabStop := True;
  ScrollBarAutoHide := False;   // 메모는 내용이 넘치면 스크롤바를 항상 표시(에디터 관례)
  Width := 185;
  Height := 89;
  ApplyScrollBars;
  // 캐럿 초기 위치 (0, 0), 선택 없음
  FCaret.Line := 0;
  FCaret.Col := 0;
  FSelAnchor.Line := -1;
  FSelAnchor.Col := 0;
  FCaretOn := False;
  FMouseSel := False;
  FDesiredX := -1;
  FWordClickLine := -1;
  RebuildLayout;
end;

destructor TCustomMemo.Destroy;
begin
  if HandleAllocated then
  begin
    KillTimer(Handle, CARET_TIMER_ID);
    KillTimer(Handle, SELSCROLL_TIMER_ID);
  end;

  { 포커스를 쥔 채 파괴될 수 있다 — 그때도 컨텍스트는 돌려준다. }
  ImeRestore(WindowHandle, FImeSavedContext);

  FreeAndNil(FUndo);
  FreeAndNil(FRedo);
  FreeAndNil(FRows);
  FreeAndNil(FWrapCache);
  FreeAndNil(FWidthCache);
  FreeAndNil(FLines);
  FreeAndNil(FContentPadding);
  inherited;
end;

procedure TCustomMemo.Clear;
begin
  FCaret.Line := 0;
  FCaret.Col := 0;
  FSelAnchor.Line := -1;
  FLines.Clear;   // LinesChanged 가 불변식 복원 + 재레이아웃
end;

procedure TCustomMemo.CreateParams(var AParams: TCreateParams);
begin
  inherited;
  AParams.Style := AParams.Style or WS_TABSTOP;
end;

procedure TCustomMemo.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  // 방향키·문자를 직접 받는다. Enter 는 CMWantSpecialKey 가 답한다 — DLGC_WANTALLKEYS 는 Enter 와 함께 Esc 까지
  // 가져와, 메모에 있으면 대화상자를 Esc 로 닫지 못하고 WantReturns 를 꺼도 Enter 가 기본 단추로 가지 못한다.
  // 주의: Tab 은 WantTabs 일 때만 — VCL(TWinControl.CNKeyDown)은 Tab 에 대해 DLGC_WANTTAB 비트만 보고
  //   포커스 이동(CM_DIALOGKEY)으로 돌릴지 정한다.
  AMsg.Result := DLGC_WANTARROWS or DLGC_WANTCHARS;
  if FWantTabs then
  begin
    AMsg.Result := AMsg.Result or DLGC_WANTTAB;
  end;
end;

procedure TCustomMemo.CMWantSpecialKey(var AMsg: TWMKey);
begin
  inherited;

  { Enter 로 줄을 바꾸는 메모의 Ctrl+Enter 는 KeyEntry 를 켠 폼에서 기본 단추의 것이다. Enter 가 칸을 떠나는 메모
    (WantReturns 를 끈)에서는 줄을 바꾸는 단 하나의 키라 어디서나 메모의 것이다. }
  var LControl := GetKeyState(VK_CONTROL) < 0;
  if (AMsg.CharCode = VK_RETURN) and (if FWantReturns then not LControl or not Vcl.Forms.UsesKeyEntry(Self) else LControl) then
  begin
    AMsg.Result := 1;
  end;
end;

function TCustomMemo.GetLines: TStrings;
begin
  Result := FLines;
end;

function TCustomMemo.GetText: string;
begin
  Result := MessageText;
end;

function TCustomMemo.SetDisplayText(const AValue: string): Boolean;
begin
  Text := AValue;
  Result := True;
end;

procedure TCustomMemo.SetText(const AValue: string);
begin
  { 줄바꿈으로 끝나는 글은 빈 줄 하나로 끝난다 — 넣은 글을 그대로 돌려주고, 캐럿도 그 줄에 설 수 있다. }
  if (AValue <> '') and CharInSet(AValue[Length(AValue)], [#10, #13]) then
    FLines.Text := AValue + #13#10
  else
    FLines.Text := AValue;
end;

procedure TCustomMemo.SetLines(const AValue: TStrings);
begin
  FLines.Assign(AValue);
end;

function TCustomMemo.TextBaseline: Single;
begin
  { 주의: 재기 전용 캔버스로 잰다 — 설계 중에는 핸들·D2D 가 아직 없을 수 있다(TCustomEdit.TextBaseline 과 같음). }
  var LD2D := TD2DCanvas.Create;
  try
    LD2D.PPI := CurrentPPI;
    LD2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);

    var LLineHeight, LBaseline: Single;
    LD2D.MeasureTextLine(LLineHeight, LBaseline);
    if LLineHeight <= 0 then
    begin
      Exit(inherited TextBaseline);
    end;

    Result := ScrollViewportRect.Top + LineSpacingPx div 2 + LBaseline;
  finally
    LD2D.Free;
  end;
end;

function TCustomMemo.HeightForLines(ACount: Integer): Integer;
begin
  { 주의: 재기 전용 캔버스로 잰다 — 배치는 창이 생기기 전에도 묻는다(LineHeight 는 그때 어림값이다). }
  var LLineHeight, LBaseline: Single;
  var LCanvas := MeasureBegin(CurrentPPI);
  try
    LCanvas.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
    LCanvas.MeasureTextLine(LLineHeight, LBaseline);
  finally
    MeasureEnd;
  end;

  var LPadding := ContentPaddingPx;
  Result := LPadding.Top + LPadding.Bottom + ACount * (Max(Ceil(LLineHeight), LineHeight - LineSpacingPx) + LineSpacingPx);
end;

function TCustomMemo.UsualLines: Integer;
begin
  Result := 3;
end;

function TCustomMemo.LineHeight: Integer;
begin
  if D2D <> nil then
  begin
    D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
    Result := D2D.TextHeight('Ag');
  end
  else
  begin
    Result := MulDiv(16, CurrentPPI, 96);
  end;

  { 주의: 여백은 <b>행 높이에</b> 더한다 — 캐럿·선택·히트테스트가 전부 여기를 거친다 }
  Inc(Result, LineSpacingPx);

  if Result <= 0 then
  begin
    Result := MulDiv(16, CurrentPPI, 96);
  end;
end;

function TCustomMemo.RowCount: Integer;
begin
  Result := FRows.Count;
end;

procedure TCustomMemo.RebuildLayout;
begin
  { 주의: 재는 캔버스를 여기서 준비한다 — 줄바꿈(WrapLine)과 줄 폭이 그것으로 잰다. 없으면 줄바꿈이 한 줄로 물러나고,
    캔버스를 만들던 내용 폭 계산을 건너뛰는 줄바꿈 모드에서는 그리기까지 캔버스 없이 들어갔다. }
  InitD2D;

  { 줄마다 묻지 않고 한 번만 잰다 — WrapLine 이 이 폭으로 접는다. }
  FLayoutWidth := ScrollViewportRect.Width;

  FRows.Clear;

  for var I := 0 to FLines.Count - 1 do
  begin
    if FWordWrap then
    begin
      // WordWrap=True: 논리줄 → 다중 시각행
      for var LRow in WrapLine(I) do
      begin
        FRows.Add(LRow);
      end;
    end
    else
    begin
      // WordWrap=False: 논리줄 1개 = 시각행 1개
      var LRow: TMemoRow;
      LRow.Line := I;
      LRow.StartCol := 0;
      LRow.Len := Length(FLines[I]);
      FRows.Add(LRow);
    end;
  end;

  // 빈 메모도 최소 1행 유지 (센티넬)
  if FRows.Count = 0 then
  begin
    var LEmpty: TMemoRow;
    LEmpty.Line := 0;
    LEmpty.StartCol := 0;
    LEmpty.Len := 0;
    FRows.Add(LEmpty);
  end;

  { WordWrap=True 이면 콘텐츠 폭 = 뷰포트 폭(수평 스크롤 없음). 주의: 그때는 줄 폭을 재지 않는다 — 버릴 값을 얻으려고
    글자 하나마다 모든 줄을 재고 있었다. }
  var LContentW: Integer;
  if FWordWrap then
  begin
    LContentW := FLayoutWidth;
  end
  else
  begin
    LContentW := ContentTextWidth;
  end;

  SetContentSize(LContentW, FRows.Count * LineHeight);
end;

function TCustomMemo.LineWidth(const AText: string): Integer;
begin
  { 주의: 글자 하나를 칠 때마다 모든 줄을 다시 배치한다 — 그때마다 줄 폭을 DirectWrite 로 다시 재면 2만 줄 문서에서 키 하나에
    0.7초(줄바꿈이면 1.4초)가 걸렸다. 바뀐 줄의 글만 새로 재고, 나머지는 기억한 폭을 쓴다. 글꼴·배율이 바뀌면 통째로 버리고,
    지운 줄의 폭이 쌓이지 않게 줄 수의 몇 배를 넘으면 비운다. }
  // 생성자가 기억 장소를 만들기 전(조상 생성자의 글꼴 변경 등)이나 해제 뒤에도 불린다 — 그때는 그냥 잰다.
  if FWidthCache = nil then
  begin
    Exit(D2D.TextWidth(AText));
  end;

  var LSig := System.SysUtils.Format('%s|%d|%d|%d', [Font.Name, Font.Size, Byte(Font.Style), CurrentPPI]);
  if (LSig <> FWidthCacheSig) or (FWidthCache.Count > 4 * FLines.Count + 4096) then
  begin
    FWidthCache.Clear;
    FWidthCacheSig := LSig;
  end;

  if FWidthCache.TryGetValue(AText, Result) then
  begin
    Exit;
  end;

  Result := D2D.TextWidth(AText);
  FWidthCache.Add(AText, Result);
end;

function TCustomMemo.WrapLine(ALineIdx: Integer): TArray<TMemoRow>;
begin
  var LLine := FLines[ALineIdx];

  // D2D 없이 생성자 중 호출되면 단일행으로 돌려보냄
  if D2D = nil then
  begin
    var LRow: TMemoRow;
    LRow.Line := ALineIdx;
    LRow.StartCol := 0;
    LRow.Len := Length(LLine);
    Result := TArray<TMemoRow>.Create(LRow);
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
  var LMaxW := FLayoutWidth;   // RebuildLayout 이 잰 뷰포트 폭

  // 빠른 경로: 빈 줄 · 전체 폭이 들어오는 줄 · 뷰포트 폭 ≤ 0
  if (LLine = '') or (LMaxW <= 0) or (LineWidth(LLine) <= LMaxW) then
  begin
    var LRow: TMemoRow;
    LRow.Line := ALineIdx;
    LRow.StartCol := 0;
    LRow.Len := Length(LLine);
    Result := TArray<TMemoRow>.Create(LRow);
    Exit;
  end;

  { 주의: 접히는 줄의 결과를 글자로 기억한다. 글자 하나를 칠 때마다 모든 줄을 다시 배치하는데, 접히는 줄은
    줄마다 히트테스트를 여러 번 해서 긴 문서에서는 키 입력이 밀린다. 바뀌지 않은 줄은 기억한 것을 쓴다.
    폭·글꼴·배율이 달라지면 통째로 버린다. }
  var LSig := System.SysUtils.Format('%d|%s|%d|%d|%d', [LMaxW, Font.Name, Font.Size,
    Byte(Font.Style), CurrentPPI]);
  if LSig <> FWrapCacheSig then
  begin
    FWrapCache.Clear;
    FWrapCacheSig := LSig;
  end;

  var LCached: TArray<TMemoRow>;
  if FWrapCache.TryGetValue(LLine, LCached) then
  begin
    Result := Copy(LCached);
    for var I := 0 to High(Result) do
    begin
      Result[I].Line := ALineIdx;
    end;

    Exit;
  end;

  var LRows: TList<TMemoRow>;
  LRows := TList<TMemoRow>.Create;
  try
    var LStart := 0;
    while LStart < Length(LLine) do
    begin
      { 뷰포트 폭 이내에 들어오는 최대 글자 수. 주의: 한 글자씩 늘려 가며 매번 <b>문자열을
        잘라</b> 재면 긴 줄에서 레이아웃을 N 개 만들고, 이모지 중간을 갈라 재 폭이 실제와
        달라진다. 그래서 캔버스에 "이 X 에 오는 위치가 어디냐"고 한 번 묻는다. }
      var LRest := Copy(LLine, LStart + 1, Length(LLine) - LStart);
      var LCount := D2D.ColumnFromX(LRest, LMaxW);

      { 주의: 히트테스트는 <b>가장 가까운</b> 경계를 준다 — 글자 절반쯤 넘겨도 그 뒤를 가리킬
        수 있다. 줄바꿈은 "넘지 않는 최대"여야 하므로 넘었으면 한 글자 되돌린다. }
      if (LCount > 0) and (D2D.TextPrefixWidth(LRest, LCount) > LMaxW) then
      begin
        Dec(LCount);
      end;

      if LCount < 1 then
      begin
        LCount := 1;   // 최소 1글자 — 폭 초과해도 진행 보장(무한루프 방지)
      end;

      // 단어 경계(공백)에서 우선 분할 — 없으면 문자 단위 분할
      var LBreak := LCount;
      { 주의: 남은 글이 다 들어오면 자르지 않는다. 이 확인이 없을 때는 마지막 행에서도 마지막 공백을 찾아 잘라,
        넉넉히 들어오는 마지막 낱말이 홀로 다음 줄로 떨어졌다. }
      if (LCount < Length(LRest)) and (LRest[LCount + 1] = ' ') then
      begin
        { 낱말이 폭 끝에 꼭 맞게 끝나고 바로 뒤가 공백이면 그 공백까지 이 행에 둔다(앞 낱말로 되돌아가지 않는다). }
        LBreak := LCount + 1;
      end
      else
      if LCount < Length(LRest) then
      begin
        for var K := LCount downto 1 do
        begin
          if LLine[LStart + K] = ' ' then
          begin
            LBreak := K;
            Break;
          end;
        end;
      end;

      var LRow: TMemoRow;
      LRow.Line := ALineIdx;
      LRow.StartCol := LStart;
      LRow.Len := LBreak;
      LRows.Add(LRow);
      Inc(LStart, LBreak);   // LBreak >= 1 이므로 LStart 는 반드시 전진
    end;

    Result := LRows.ToArray;

    if FWrapCache.Count >= 4096 then
    begin
      FWrapCache.Clear;
    end;

    FWrapCache.AddOrSetValue(LLine, Copy(Result));
  finally
    LRows.Free;
  end;
end;

function TCustomMemo.ContentTextWidth: Integer;
begin
  Result := 0;

  { 주의: 재기 전용 캔버스라도 만들어서 잰다 — 형제 컨트롤(Vcl.ListView·Vcl.TreeView·Vcl.Bar)과 같은
    규칙이다. 여기서 0 을 돌려주면 그 값이 그대로 SetContentSize 로 가 <b>가로 스크롤
    범위가 0</b> 이 되는데, Paint 는 레이아웃을 다시 계산하지 않아 크기를 바꾸거나 글을
    고치기 전까지 그대로 남는다. }
  InitD2D;
  if D2D = nil then
  begin
    Exit;
  end;

  // FLines.Count = 0 인 경우 센티넬 행(Line=0)에 접근 금지 — 빈 메모는 폭 0
  if FLines.Count = 0 then
  begin
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
  for var LRow in FRows do
  begin
    var LStr := Copy(LineStr(LRow.Line), LRow.StartCol + 1, LRow.Len);
    var LW := LineWidth(LStr);
    if LW > Result then
    begin
      Result := LW;
    end;
  end;
end;

function TCustomMemo.IsEmptyText: Boolean;
begin
  Result := (FLines.Count = 0) or ((FLines.Count = 1) and (FLines[0] = ''));
end;

function TCustomMemo.LineStr(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FLines.Count) then
  begin
    Result := FLines[AIndex];
  end
  else
  begin
    Result := '';
  end;
end;

procedure TCustomMemo.LinesChanged;
begin
  // 재진입 방지 — OnChange 핸들러의 Lines 변경이 무한 재귀를 일으키지 않도록 가드.
  // 가드 중 들어온 호출은 즉시 종료한다.
  if FInLinesChanged then
  begin
    { 주의: 그냥 버리면 안 된다. OnChange 안에서 줄 수를 줄이는 코드(「N줄을 넘으면 첫 줄을 지운다」)가 흔한데,
      버리면 캐럿이 없는 줄을 가리킨 채 남아 다음 키 입력이 범위를 벗어난다. 표시해 두고 바깥 호출이 마저 맞춘다. }
    FLinesDirty := True;
    Exit;
  end;

  FInLinesChanged := True;
  try
    { 주의: 실행 취소 기록은 (줄, 열) 좌표를 들고 있다. 코드가 Lines 를 바꾸면(Clear, 대입, Add/Delete) 그 좌표는
      더 이상 맞지 않는다 — 남겨 두면 Ctrl+Z 가 없는 줄을 찾거나 엉뚱한 자리를 고친다. 메모 자신의 편집이 아니면 비운다. }
    var LOwnEdit := FOwnEdit;
    FOwnEdit := False;
    if not LOwnEdit then
    begin
      KeepEdit;
      FUndo.Clear;
      FRedo.Clear;
    end;

    // 모델 변경으로 무효해진 캐럿/선택을 새 줄 수에 맞춰 재클램프
    FCaret := ClampPos(FCaret);
    if FSelAnchor.Line >= 0 then
    begin
      FSelAnchor := ClampPos(FSelAnchor);
    end;

    RebuildLayout;
    Invalidate;
    DoChange;

    // OnChange 안에서 줄이 또 바뀌었다 — 캐럿과 배치를 한 번 더 맞춘다(이벤트는 다시 내지 않는다).
    if FLinesDirty then
    begin
      FLinesDirty := False;
      FUndo.Clear;
      FRedo.Clear;

      FCaret := ClampPos(FCaret);
      if FSelAnchor.Line >= 0 then
      begin
        FSelAnchor := ClampPos(FSelAnchor);
      end;

      RebuildLayout;
      Invalidate;
    end;
  finally
    FInLinesChanged := False;
    FOwnEdit := False;
  end;
end;

procedure TCustomMemo.DoChange;
begin
  FModified := True;

  Change;
end;

procedure TCustomMemo.Change;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TCustomMemo.ApplyScrollBars;
begin
  case FScrollStyle of
    ssVertical:
    begin
      ScrollBarVisible := sbvVertical;
    end;
    ssHorizontal:
    begin
      ScrollBarVisible := sbvHorizontal;
    end;
    ssBoth:
    begin
      ScrollBarVisible := sbvBoth;
    end;
  else
  begin
    ScrollBarVisible := sbvNone;
  end;
  end;

  // WordWrap=True 면 수평 스크롤 무의미 → 수평 성분 제거
  if FWordWrap and (ScrollBarVisible in [sbvHorizontal, sbvBoth]) then
  begin
    if ScrollBarVisible = sbvBoth then
    begin
      ScrollBarVisible := sbvVertical;
    end
    else
    begin
      ScrollBarVisible := sbvNone;
    end;
  end;
end;

procedure TCustomMemo.SetScrollStyle(AValue: System.UITypes.TScrollStyle);
begin
  if FScrollStyle <> AValue then
  begin
    FScrollStyle := AValue;
    ApplyScrollBars;
    Invalidate;
  end;
end;

function TCustomMemo.LineSpacingPx: Integer;
begin
  Result := MulDiv(FLineSpacing, CurrentPPI, 96);
end;

procedure TCustomMemo.SetLineSpacing(AValue: Integer);
begin
  AValue := Max(0, AValue);

  if FLineSpacing <> AValue then
  begin
    FLineSpacing := AValue;

    { 행 높이가 바뀌면 스크롤 범위와 시각행 배치가 함께 바뀐다 }
    ApplyScrollBars;
    RebuildLayout;
    Invalidate;
  end;
end;

procedure TCustomMemo.SetWordWrap(AValue: Boolean);
begin
  if FWordWrap <> AValue then
  begin
    FWordWrap := AValue;
    ApplyScrollBars;
    RebuildLayout;
    Invalidate;
  end;
end;

procedure TCustomMemo.SetAlignment(AValue: TAlignment);
begin
  if FAlignment <> AValue then
  begin
    FAlignment := AValue;

    { 레이아웃(행 나누기)은 정렬과 무관하다 — 미는 양만 달라지므로 다시 그리기만 하면 된다. }
    Invalidate;
  end;
end;

function TCustomMemo.AlignOffsetX(const AText: string): Integer;
begin
  Result := 0;

  { 왼쪽 정렬이 기본이자 대다수 경로다 — 여기서 곧바로 나가 재는 비용을 들이지 않는다. }
  if FAlignment = taLeftJustify then
  begin
    Exit;
  end;

  { 주의: 캔버스는 첫 페인트 전에 nil 이다(BeginD2DPaint 전). 그때는 잴 수 없으므로 왼쪽 기준. }
  if D2D = nil then
  begin
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
  var LFree := ScrollViewportRect.Width - D2D.TextWidth(AText);
  if LFree <= 0 then
  begin
    Exit;
  end;

  if FAlignment = taCenter then
  begin
    Result := LFree div 2;
  end
  else
  begin
    Result := LFree;
  end;
end;

function TCustomMemo.RowOriginX(ARowIdx: Integer): Integer;
begin
  Result := ScrollViewportRect.Left - ScrollLeft;

  if (FAlignment = taLeftJustify) or (ARowIdx < 0) or (ARowIdx > FRows.Count - 1) then
  begin
    Exit;
  end;

  var LRow := FRows[ARowIdx];
  Inc(Result, AlignOffsetX(Copy(LineStr(LRow.Line), LRow.StartCol + 1, LRow.Len)));
end;

procedure TCustomMemo.SetReadOnly(AValue: Boolean);
begin
  if FReadOnly <> AValue then
  begin
    FReadOnly := AValue;
    Invalidate;
  end;
end;

function TCustomMemo.ScrollViewportRect: TRect;
begin
  // 핸들 생성 전(생성자/스트리밍 중)에 ClientRect 를 읽으면 TWinControl.GetClientRect 가
  // Handle 을 강제 생성하고, Parent 가 아직 없으면 "Control has no parent window"(EInvalidOperation)
  // 가 발생한다. 핸들이 없으면 경계 기반 사각형으로 폴백한다(런타임엔 실제 ClientRect 사용).
  if HandleAllocated then
  begin
    Result := ClientRect;
  end
  else
  begin
    Result := Rect(0, 0, Width, Height);
  end;

  var LPadding := ContentPaddingPx;
  Inc(Result.Left, LPadding.Left + MulDiv(FLeftMargin, CurrentPPI, 96));
  Inc(Result.Top, LPadding.Top);
  Dec(Result.Right, LPadding.Right + MulDiv(FRightMargin, CurrentPPI, 96));
  Dec(Result.Bottom, LPadding.Bottom);
end;

function TCustomMemo.ContentPaddingPx: TRect;
begin
  var LLeft := CMemoPaddingX;
  var LTop := CMemoPaddingY;
  var LRight := CMemoPaddingX;
  var LBottom := CMemoPaddingY;

  // 조상 생성자 안·해제 중에는 아직(이미) 없다 — 그때는 기본값이다.
  if FContentPadding <> nil then
  begin
    LLeft := FContentPadding.Left;
    LTop := FContentPadding.Top;
    LRight := FContentPadding.Right;
    LBottom := FContentPadding.Bottom;

    { 속성을 손대지 않았으면 스타일시트의 padding 을 따른다(정하지 않은 변은 < 0 — 기본값 그대로). }
    if (LLeft = CMemoPaddingX) and (LTop = CMemoPaddingY) and (LRight = CMemoPaddingX) and (LBottom = CMemoPaddingY) then
    begin
      var LSheet := ResolvedStyle(ssNormal);
      if LSheet.PadLeft >= 0 then
      begin
        LLeft := LSheet.PadLeft;
      end;

      if LSheet.PadTop >= 0 then
      begin
        LTop := LSheet.PadTop;
      end;

      if LSheet.PadRight >= 0 then
      begin
        LRight := LSheet.PadRight;
      end;

      if LSheet.PadBottom >= 0 then
      begin
        LBottom := LSheet.PadBottom;
      end;
    end;
  end;

  Result.Left := MulDiv(Max(0, LLeft), CurrentPPI, 96);
  Result.Top := MulDiv(Max(0, LTop), CurrentPPI, 96);
  Result.Right := MulDiv(Max(0, LRight), CurrentPPI, 96);
  Result.Bottom := MulDiv(Max(0, LBottom), CurrentPPI, 96);
end;

function TCustomMemo.ScrollBarBoundsRect: TRect;
begin
  // 스크롤바는 텍스트 패딩과 무관하게 컨트롤 안쪽 가장자리(테두리 바로 안쪽)에 붙인다.
  if HandleAllocated then
  begin
    Result := ClientRect;
  end
  else
  begin
    Result := Rect(0, 0, Width, Height);
  end;

  var LInset := MulDiv(2, CurrentPPI, 96);
  InflateRect(Result, -LInset, -LInset);
end;

procedure TCustomMemo.Resize;
begin
  inherited;
  RebuildLayout;
  Invalidate;
end;

procedure TCustomMemo.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;
  RebuildLayout;
  Invalidate;
end;

// ---- Task 2: 좌표 변환 ----

function TCustomMemo.RowToY(ARow: Integer): Integer;
begin
  Result := ARow * LineHeight;
end;

function TCustomMemo.CaretToRow(const APos: TMemoPos): Integer;
begin
  Result := 0;
  for var I := 0 to FRows.Count - 1 do
  begin
    var LRow := FRows[I];
    if LRow.Line <> APos.Line then
    begin
      Continue;
    end;

    if (APos.Col >= LRow.StartCol) and (APos.Col <= LRow.StartCol + LRow.Len) then
    begin
      Exit(I);
    end;

    // 같은 논리줄의 마지막 후보(끝 오프셋 대비)
    Result := I;
  end;
end;

function TCustomMemo.CaretToPixel(const APos: TMemoPos): TPoint;
begin
  // 빈 모델 — 뷰포트 좌상단 반환
  if FLines.Count = 0 then
  begin
    var LVP0 := ScrollViewportRect;
    Result.X := LVP0.Left - ScrollLeft;
    Result.Y := LVP0.Top - ScrollTop;
    Exit;
  end;

  var LVP := ScrollViewportRect;
  var LRowIdx := CaretToRow(APos);
  var LRow := FRows[LRowIdx];
  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
  var LPrefix := Copy(LineStr(APos.Line), LRow.StartCol + 1, APos.Col - LRow.StartCol);

  { 주의: 행 시작 X 는 정렬에 따라 행마다 다르다 — 렌더와 <b>같은 함수</b>에 물어야 캐럿이
    글자 위에 선다(따로 계산하면 가운데 정렬에서 둘이 어긋난다). }
  Result.X := RowOriginX(LRowIdx) + D2D.TextWidth(LPrefix);
  Result.Y := LVP.Top - ScrollTop + LRowIdx * LineHeight;
end;

function TCustomMemo.PixelToCaret(AX, AY: Integer): TMemoPos;
begin
  var LVP := ScrollViewportRect;

  // 빈 모델 — (0, 0) 반환
  if FLines.Count = 0 then
  begin
    Result.Line := 0;
    Result.Col := 0;
    Exit;
  end;

  var LLineH := LineHeight;
  var LRowIdx := (AY - LVP.Top + ScrollTop) div LLineH;
  if LRowIdx < 0 then
  begin
    LRowIdx := 0;
  end;

  if LRowIdx > FRows.Count - 1 then
  begin
    LRowIdx := FRows.Count - 1;
  end;

  var LRow := FRows[LRowIdx];
  Result.Line := LRow.Line;

  { 시각행 내 X → 열. 주의: 글자마다 접두 폭을 재면 클릭 한 번에 레이아웃을 N 개 만들고,
    서로게이트 페어 중간을 갈라 재 이모지에서 캐럿이 어긋난다. 그래서 캔버스가 DirectWrite 히트테스트 한 번으로 답한다(한 줄 에디트와 같은 길). }
  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);
  var LTargetX := AX - RowOriginX(LRowIdx);
  var LLine := LineStr(LRow.Line);
  var LRowText := Copy(LLine, LRow.StartCol + 1, LRow.Len);
  Result.Col := LRow.StartCol + D2D.ColumnFromX(LRowText, LTargetX);
end;

// ---- Task 2: 선택 정규화 ----

function TCustomMemo.HasSel: Boolean;
begin
  Result := (FSelAnchor.Line >= 0) and
            ((FSelAnchor.Line <> FCaret.Line) or (FSelAnchor.Col <> FCaret.Col));
end;

function TCustomMemo.PosToAbsolute(const APos: TMemoPos): Integer;
begin
  // 줄 길이 합 + 줄당 개행 1. 선택 비교/정렬용 단조 증가 값.
  Result := 0;
  for var I := 0 to APos.Line - 1 do
  begin
    Inc(Result, Length(LineStr(I)) + 1);
  end;

  Inc(Result, APos.Col);
end;

function TCustomMemo.NormSelLo: TMemoPos;
begin
  if PosToAbsolute(FSelAnchor) <= PosToAbsolute(FCaret) then
  begin
    Result := FSelAnchor;
  end
  else
  begin
    Result := FCaret;
  end;
end;

function TCustomMemo.NormSelHi: TMemoPos;
begin
  if PosToAbsolute(FSelAnchor) <= PosToAbsolute(FCaret) then
  begin
    Result := FCaret;
  end
  else
  begin
    Result := FSelAnchor;
  end;
end;

function TCustomMemo.AbsoluteToPos(AAbs: Integer): TMemoPos;
begin
  Result.Line := 0;
  Result.Col := 0;
  var LRem := AAbs;
  for var I := 0 to FLines.Count - 1 do
  begin
    var LLen := Length(FLines[I]) + 1;   // +1 = 개행
    if LRem <= LLen - 1 then
    begin
      Result.Line := I;
      Result.Col := LRem;
      Exit;
    end;

    Dec(LRem, LLen);
  end;

  // 범위 초과면 마지막 줄 끝
  if FLines.Count > 0 then
  begin
    Result.Line := FLines.Count - 1;
    Result.Col := Length(FLines[Result.Line]);
  end;
end;

// ---- Task 2: 캐럿 이동 ----

function TCustomMemo.ClampPos(const APos: TMemoPos): TMemoPos;
begin
  Result := APos;

  // 빈 모델은 (0, 0) 고정
  if FLines.Count = 0 then
  begin
    Result.Line := 0;
    Result.Col := 0;
    Exit;
  end;

  if Result.Line < 0 then
  begin
    Result.Line := 0;
  end;

  if Result.Line > FLines.Count - 1 then
  begin
    Result.Line := FLines.Count - 1;
  end;

  if Result.Col < 0 then
  begin
    Result.Col := 0;
  end;

  if Result.Col > Length(LineStr(Result.Line)) then
  begin
    Result.Col := Length(LineStr(Result.Line));
  end;
end;

function MakePos(ALine, ACol: Integer): TMemoPos;
begin
  Result.Line := ALine;
  Result.Col := ACol;
end;

function TCustomMemo.DesiredX: Integer;
begin
  if FDesiredX < 0 then
  begin
    FDesiredX := CaretToPixel(FCaret).X;
  end;

  Result := FDesiredX;
end;

function TCustomMemo.PrevWordPos(const APos: TMemoPos): TMemoPos;
begin
  Result := APos;
  if APos.Col = 0 then
  begin
    // 줄 맨 앞: 앞 줄의 끝
    if APos.Line > 0 then
    begin
      Dec(Result.Line);
      Result.Col := Length(LineStr(Result.Line));
    end;
    Exit;
  end;

  Result.Col := PrevWordStart(LineStr(APos.Line), APos.Col);
end;

function TCustomMemo.NextWordPos(const APos: TMemoPos): TMemoPos;
begin
  Result := APos;
  if APos.Col >= Length(LineStr(APos.Line)) then
  begin
    // 줄 끝: 다음 줄의 시작
    if APos.Line < FLines.Count - 1 then
    begin
      Inc(Result.Line);
      Result.Col := 0;
    end;
    Exit;
  end;

  Result.Col := NextWordStart(LineStr(APos.Line), APos.Col);
end;

procedure TCustomMemo.DeleteWord(AForward: Boolean);
begin
  if FReadOnly then
  begin
    Exit;
  end;

  if not HasSel then
  begin
    var LTarget := if AForward then NextWordPos(FCaret) else PrevWordPos(FCaret);
    if (LTarget.Line = FCaret.Line) and (LTarget.Col = FCaret.Col) then
    begin
      Exit;
    end;

    // 캐럿에서 낱말 시작까지를 고른 뒤 지운다 — 되돌리기 기록은 선택 삭제의 것을 쓴다.
    MoveCaret(LTarget, True);
  end;

  DeleteSelection;
end;

procedure TCustomMemo.MoveCaret(const ANew: TMemoPos; AExtend: Boolean);
begin
  if AExtend then
  begin
    if FSelAnchor.Line < 0 then
    begin
      FSelAnchor := FCaret;   // 선택 시작
    end;
  end
  else
  begin
    FSelAnchor.Line := -1;   // 선택 해제
  end;

  FCaret := ANew;
  FCaretOn := True;
  FTypingRun := False;   // 캐럿을 옮겼으면 이어 치기가 끊긴다
  if not FKeepX then
  begin
    FDesiredX := -1;   // 위·아래 이동이 아닌 이동은 기억한 가로 위치를 버린다
  end;
  EnsureCaretVisible;
  Invalidate;
end;

procedure TCustomMemo.EnsureCaretVisible;
begin
  // 배치 업데이트 중이면 레이아웃이 아직 갱신되지 않았으므로 스킵 — EndUpdate 후 호출부가 재실행
  if FLines.UpdateCount > 0 then
  begin
    Exit;
  end;

  // 빈 모델은 스크롤 조정 불필요
  if FLines.Count = 0 then
  begin
    Exit;
  end;

  var LVP := ScrollViewportRect;
  var LLineH := LineHeight;
  var LRowIdx := CaretToRow(FCaret);

  // 수직 스크롤
  var LRowTop := LRowIdx * LLineH;
  if LRowTop < ScrollTop then
  begin
    ScrollTop := LRowTop;
  end;

  if LRowTop + LLineH > ScrollTop + LVP.Height then
  begin
    ScrollTop := LRowTop + LLineH - LVP.Height;
  end;

  // 수평 스크롤 (WordWrap=False 시 유효)
  var LPix := CaretToPixel(FCaret);
  var LCaretX := LPix.X - (LVP.Left - ScrollLeft);   // 콘텐츠 기준 X
  if LCaretX < ScrollLeft then
  begin
    ScrollLeft := LCaretX;
  end;

  if LCaretX > ScrollLeft + LVP.Width then
  begin
    ScrollLeft := LCaretX - LVP.Width;
  end;
end;

// ---- Task 2: 키보드 내비 ----

function TCustomMemo.ArrowKeysMoveSelection: Boolean;
begin
  Result := True;
end;

function TCustomMemo.EditsWithKey(AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := TextEditingKey(AKey, AShift, FReadOnly, True);
end;

procedure TCustomMemo.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  var LExtend := ssShift in Shift;
  var LNew := FCaret;
  var LKeepX := False;

  case Key of
    VK_RETURN:
      begin
        { WantReturns 를 끄면 Enter 는 남겨 둔다 — 창이 기본 단추로 돌린다. }
        if not FWantReturns and not (ssCtrl in Shift) then
        begin
          Exit;
        end;

        if not FReadOnly then
        begin
          InsertText(#13#10);
        end;
        Key := 0;
        Exit;
      end;
    VK_DELETE:
      begin
        if (ssShift in Shift) and not (ssCtrl in Shift) then   // Shift+Delete: 잘라내기
        begin
          if not FReadOnly then
          begin
            CutToClipboard;
          end;
        end
        else
        if not FReadOnly then
        begin
          if ssCtrl in Shift then
          begin
            DeleteWord(True);   // Ctrl+Delete: 다음 낱말 시작까지
          end
          else
          begin
            DeleteForward;
          end;
        end;
        Key := 0;
        Exit;
      end;
    VK_INSERT:
      begin
        // 옛 클립보드 키: Ctrl+Insert 복사, Shift+Insert 붙여넣기
        if (ssCtrl in Shift) and not (ssShift in Shift) then
        begin
          CopyToClipboard;
          Key := 0;
        end
        else
        if (ssShift in Shift) and not (ssCtrl in Shift) then
        begin
          if not FReadOnly then
          begin
            PasteFromClipboard;
          end;
          Key := 0;
        end;
        Exit;
      end;
    VK_TAB:
      begin
        // WantTabs 가 아니면 VCL 이 이미 포커스 이동으로 돌려 여기 오지 않는다. 와도 넣지 않는다.
        if not FWantTabs then
        begin
          Exit;
        end;

        { 탭 문자를 치는 메모에서도 Ctrl+Tab 은 다음 칸(Shift 와 함께면 앞 칸)이다 — 키보드로 나갈 길이 없으면 안 된다 }
        if ssCtrl in Shift then
        begin
          Key := 0;
          var LWindow := WindowControl;
          if Assigned(LWindow) and LeaveByKey then
          begin
            LWindow.FocusNext(ssShift in Shift);
          end;

          Exit;
        end;

        if not FReadOnly then
        begin
          InsertText(#9);
        end;
        Key := 0;
        Exit;
      end;
    Ord('A'):
      begin
        if (ssCtrl in Shift) and not (ssAlt in Shift) then   // AltGr(Ctrl+Alt) 글자는 단축키가 아니다
        begin
          SelectAll;
          Key := 0;
        end;
        Exit;
      end;
    Ord('C'):
      begin
        if (ssCtrl in Shift) and not (ssAlt in Shift) then   // AltGr(Ctrl+Alt) 글자는 단축키가 아니다
        begin
          CopyToClipboard;
          Key := 0;
        end;
        Exit;
      end;
    Ord('X'):
      begin
        if (ssCtrl in Shift) and not (ssAlt in Shift) then   // AltGr(Ctrl+Alt) 글자는 단축키가 아니다
        begin
          if not FReadOnly then
          begin
            CutToClipboard;
          end;
          Key := 0;
        end;
        Exit;
      end;
    Ord('V'):
      begin
        if (ssCtrl in Shift) and not (ssAlt in Shift) then   // AltGr(Ctrl+Alt) 글자는 단축키가 아니다
        begin
          if not FReadOnly then
          begin
            PasteFromClipboard;
          end;
          Key := 0;
        end;
        Exit;
      end;
    Ord('Z'):
      begin
        if (ssCtrl in Shift) and not (ssAlt in Shift) then   // AltGr(Ctrl+Alt) 글자는 단축키가 아니다
        begin
          if not FReadOnly then
          begin
            if ssShift in Shift then
            begin
              Redo;   // Ctrl+Shift+Z
            end
            else
            begin
              Undo;
            end;
          end;
          Key := 0;
        end;
        Exit;
      end;
    Ord('Y'):
      begin
        if (ssCtrl in Shift) and not (ssAlt in Shift) then   // AltGr(Ctrl+Alt) 글자는 단축키가 아니다
        begin
          if not FReadOnly then
          begin
            Redo;
          end;
          Key := 0;
        end;
        Exit;
      end;
    VK_LEFT:
      begin
        if ssCtrl in Shift then
        begin
          LNew := PrevWordPos(FCaret);   // Ctrl+←: 앞 낱말 시작
        end
        else
        if HasSel and (not (ssShift in Shift)) then
        begin
          LNew := NormSelLo;   // 선택이 있으면 시작으로 접는다
        end
        else
        if FCaret.Col > 0 then
        begin
          { 코드 유닛이 아니라 <b>글자 묶음</b> 단위로 옮긴다 — 이모지 한가운데에 서지 않는다. }
          LNew.Col := PrevTextPos(LineStr(FCaret.Line), FCaret.Col);
        end
        else
        if FCaret.Line > 0 then
        begin
          Dec(LNew.Line);
          LNew.Col := Length(LineStr(LNew.Line));
        end;
      end;
    VK_RIGHT:
      begin
        if ssCtrl in Shift then
        begin
          LNew := NextWordPos(FCaret);   // Ctrl+→: 다음 낱말 시작
        end
        else
        if HasSel and (not (ssShift in Shift)) then
        begin
          LNew := NormSelHi;   // 선택이 있으면 끝으로 접는다
        end
        else
        if FCaret.Col < Length(LineStr(FCaret.Line)) then
        begin
          LNew.Col := NextTextPos(LineStr(FCaret.Line), FCaret.Col);
        end
        else
        if FCaret.Line < FLines.Count - 1 then
        begin
          Inc(LNew.Line);
          LNew.Col := 0;
        end;
      end;
    VK_UP:
      begin
        var LR := CaretToRow(FCaret);
        if LR > 0 then
        begin
          LNew := PixelToCaret(
            DesiredX,
            ScrollViewportRect.Top + (LR - 1) * LineHeight - ScrollTop + LineHeight div 2
          );
          LKeepX := True;
        end;
      end;
    VK_DOWN:
      begin
        var LR := CaretToRow(FCaret);
        if LR < FRows.Count - 1 then
        begin
          LNew := PixelToCaret(
            DesiredX,
            ScrollViewportRect.Top + (LR + 1) * LineHeight - ScrollTop + LineHeight div 2
          );
          LKeepX := True;
        end;
      end;
    VK_HOME:
      begin
        if ssCtrl in Shift then
        begin
          LNew.Line := 0;   // Ctrl+Home: 문서 처음
          LNew.Col := 0;
        end
        else
        begin
          LNew.Col := FRows[CaretToRow(FCaret)].StartCol;   // 줄바꿈된 행의 처음
        end;
      end;
    VK_END:
      begin
        if (ssCtrl in Shift) and (FLines.Count > 0) then
        begin
          LNew.Line := FLines.Count - 1;   // Ctrl+End: 문서 끝
          LNew.Col := Length(LineStr(LNew.Line));
        end
        else
        begin
          var LEndRow := FRows[CaretToRow(FCaret)];
          LNew.Col := LEndRow.StartCol + LEndRow.Len;   // 줄바꿈된 행의 끝
        end;
      end;
    VK_PRIOR:
      begin
        var LRows := ScrollViewportRect.Height div LineHeight;
        var LR := CaretToRow(FCaret) - LRows;
        if LR < 0 then
        begin
          LR := 0;
        end;

        LNew := PixelToCaret(
          DesiredX,
          ScrollViewportRect.Top + LR * LineHeight - ScrollTop + LineHeight div 2
        );
        LKeepX := True;
      end;
    VK_NEXT:
      begin
        var LRows := ScrollViewportRect.Height div LineHeight;
        var LR := CaretToRow(FCaret) + LRows;
        if LR > FRows.Count - 1 then
        begin
          LR := FRows.Count - 1;
        end;

        LNew := PixelToCaret(
          DesiredX,
          ScrollViewportRect.Top + LR * LineHeight - ScrollTop + LineHeight div 2
        );
        LKeepX := True;
      end;
  else
    begin
      Exit;
    end;
  end;

  Key := 0;
  FKeepX := LKeepX;
  try
    MoveCaret(ClampPos(LNew), LExtend);
  finally
    FKeepX := False;
  end;
end;

// ---- Task 2: 마우스 hit-test/드래그 선택 + 포커스/캐럿 깜빡임 ----

procedure TCustomMemo.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;   // 스크롤바 처리
  if FreedInEvent then
  begin
    Exit;
  end;

  if IsScrollDragging or IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  { 오른쪽 클릭 — 메뉴는 WM_CONTEXTMENU 에서 뜬다. 여기서는 <b>메뉴가 뜨기 전에</b>
    포커스와 캐럿을 정리한다. }
  if AButton = mbRight then
  begin
    if CanFocus and (not Focused) then
    begin
      SetFocus;
    end;

    { 주의: 선택 <b>밖</b>을 눌렀을 때만 캐럿을 옮긴다. 선택해 두고 오른쪽 클릭해 "복사"를
      고르는 것이 이 메뉴의 가장 흔한 쓰임이라, 그 선택을 지우면 메뉴가 무의미해진다. }
    var LHit := PosToAbsolute(PixelToCaret(AX, AY));
    if (LHit < PosToAbsolute(NormSelLo)) or (LHit > PosToAbsolute(NormSelHi)) then
    begin
      MoveCaret(PixelToCaret(AX, AY), False);
    end;

    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if CanFocus then
  begin
    SetFocus;
  end;

  var LPos := PixelToCaret(AX, AY);

  { 트리플클릭: 더블클릭 직후(더블클릭 간격 안) 같은 줄을 다시 누르면 그 줄 전체(줄바꿈 포함)를 고른다. }
  if (FWordClickLine = LPos.Line) and (GetTickCount - FWordClickTick <= GetDoubleClickTime) then
  begin
    FWordClickLine := -1;
    FSelAnchor.Line := LPos.Line;
    FSelAnchor.Col := 0;
    if LPos.Line < FLines.Count - 1 then
    begin
      MoveCaret(MakePos(LPos.Line + 1, 0), True);
    end
    else
    begin
      MoveCaret(MakePos(LPos.Line, Length(LineStr(LPos.Line))), True);
    end;
    Exit;
  end;

  MoveCaret(LPos, ssShift in AShift);
  FMouseSel := True;
  FWordDrag := False;
  FLastMouseX := AX;
  FLastMouseY := AY;
  SetTimer(Handle, SELSCROLL_TIMER_ID, SELSCROLL_INTERVAL, nil);
end;

procedure TCustomMemo.WordBoundsAt(ALine, ACol: Integer; out AStart, AEnd: Integer);
begin
  var LText := LineStr(ALine);
  AStart := 0;
  AEnd := 0;
  if LText = '' then
  begin
    Exit;
  end;

  { 줄 끝을 눌렀으면 마지막 글자 쪽 }
  var LAt := EnsureRange(ACol, 0, Length(LText) - 1);
  var LKind := WordCharClass(LText[LAt + 1]);
  AStart := LAt;
  while (AStart > 0) and (WordCharClass(LText[AStart]) = LKind) do
  begin
    Dec(AStart);
  end;

  AEnd := LAt + 1;
  while (AEnd < Length(LText)) and (WordCharClass(LText[AEnd + 1]) = LKind) do
  begin
    Inc(AEnd);
  end;
end;

procedure TCustomMemo.SelScrollTick;
begin
  { 끌어서 고르는 중 마우스가 보이는 영역 밖에 머물면 그쪽으로 한 줄씩 넘기며 선택을 넓힌다 }
  if not FMouseSel then
  begin
    KillTimer(Handle, SELSCROLL_TIMER_ID);

    Exit;
  end;

  var LVP := ScrollViewportRect;
  if (FLastMouseY < LVP.Top) or (FLastMouseY >= LVP.Bottom) then
  begin
    var LOutside := FLastMouseY - LVP.Top;
    if FLastMouseY >= LVP.Bottom then
    begin
      LOutside := FLastMouseY - LVP.Bottom + 1;
    end;

    { 멀리 나갈수록 빨리 — 나간 거리만큼 줄을 더한다 }
    var LRows := 1 + Abs(LOutside) div System.Math.Max(1, LineHeight * 2);
    if LOutside < 0 then
    begin
      ScrollTop := System.Math.Max(0, ScrollTop - LRows * LineHeight);
    end
    else
    begin
      ScrollTop := ScrollTop + LRows * LineHeight;
    end;

    MoveCaret(PixelToCaret(FLastMouseX, FLastMouseY), True);
  end;
end;

procedure TCustomMemo.DoubleClick(X, Y: Single);
begin
  inherited;

  if FreedInEvent then
  begin
    Exit;
  end;

  var LPos := PixelToCaret(Round(X), Round(Y));
  if LineStr(LPos.Line) = '' then
  begin
    Exit;
  end;

  { 같은 종류(공백·낱말·기호)가 이어지는 구간을 고른다. 줄 끝을 눌렀으면 마지막 글자 쪽. }
  var LStart := 0;
  var LEnd := 0;
  WordBoundsAt(LPos.Line, LPos.Col, LStart, LEnd);

  FSelAnchor.Line := LPos.Line;
  FSelAnchor.Col := LStart;
  MoveCaret(MakePos(LPos.Line, LEnd), True);

  { 더블클릭한 채 끌면 낱말 단위로 넓힌다(MouseMove) }
  FMouseSel := True;
  FWordDrag := True;
  FWordLoCol := LStart;
  FWordHiCol := LEnd;
  FLastMouseX := Round(X);
  FLastMouseY := Round(Y);
  SetTimer(Handle, SELSCROLL_TIMER_ID, SELSCROLL_INTERVAL, nil);

  FWordClickLine := LPos.Line;
  FWordClickTick := GetTickCount;
end;

procedure TCustomMemo.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  if IsScrollDragging then
  begin
    Exit;
  end;

  if FMouseSel and (ssLeft in AShift) then
  begin
    FLastMouseX := AX;
    FLastMouseY := AY;
    var LHit := PixelToCaret(AX, AY);
    if FWordDrag then
    begin
      { 고른 낱말을 기준으로 마우스가 앞에 있으면 앞 낱말 시작까지, 뒤에 있으면 뒤 낱말 끝까지 }
      var LWordStart := 0;
      var LWordEnd := 0;
      WordBoundsAt(LHit.Line, LHit.Col, LWordStart, LWordEnd);
      if (LHit.Line < FWordClickLine) or ((LHit.Line = FWordClickLine) and (LHit.Col < FWordLoCol)) then
      begin
        FSelAnchor := MakePos(FWordClickLine, FWordHiCol);
        MoveCaret(MakePos(LHit.Line, LWordStart), True);
      end
      else
      begin
        FSelAnchor := MakePos(FWordClickLine, FWordLoCol);
        MoveCaret(MakePos(LHit.Line, LWordEnd), True);
      end;
    end
    else
    begin
      MoveCaret(LHit, True);
    end;
  end;
end;

procedure TCustomMemo.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  if AButton = mbLeft then
  begin
    FMouseSel := False;
    FWordDrag := False;
    KillTimer(Handle, SELSCROLL_TIMER_ID);
  end;
end;

procedure TCustomMemo.RememberBefore;
begin
  if not FBeforeKept then
  begin
    FBeforeKept := True;
    FBeforeText := MessageText;
    FBeforeModified := FModified;
  end;
end;

procedure TCustomMemo.KeepEdit;
begin
  FBeforeKept := False;
  FBeforeText := '';
end;

function TCustomMemo.UndoEdit: Boolean;
begin
  if not FBeforeKept or IsLocked or (MessageText = FBeforeText) then
  begin
    Exit(inherited UndoEdit);
  end;

  Result := True;
  var LModified := FBeforeModified;
  SelectAll;
  if FBeforeText = '' then
  begin
    DeleteSelection;
  end
  else
  begin
    InsertText(FBeforeText);
  end;
  FModified := LModified;
end;

procedure TCustomMemo.DoEnter;
begin
  KeepEdit;

  inherited;

  FCaretOn := True;
  SetTimer(Handle, CARET_TIMER_ID, GetCaretBlinkTime, nil);
  Invalidate;
end;

function TCustomMemo.FinishEdit: Boolean;
begin
  { 조합 중인 글자는 아직 본문에 없다 }
  CommitVisibleComposition;

  Result := inherited FinishEdit;
end;

procedure TCustomMemo.DoExit;
begin
  inherited;

  { the focus has moved already: an input method asked to complete would send the text to the next control }
  CommitVisibleComposition;

  { 떼어낸 입력 컨텍스트를 반드시 돌려준다(Vcl.Edit 와 같은 사정). }
  ImeRestore(WindowHandle, FImeSavedContext);

  KillTimer(Handle, CARET_TIMER_ID);
  KillTimer(Handle, SELSCROLL_TIMER_ID);
  FMouseSel := False;
  FCaretOn := False;
  Invalidate;
end;

procedure TCustomMemo.WMTimer(var AMsg: TWMTimer);
begin
  if AMsg.TimerID = CARET_TIMER_ID then
  begin
    FCaretOn := not FCaretOn;
    Invalidate;
  end
  else
  if AMsg.TimerID = SELSCROLL_TIMER_ID then
  begin
    SelScrollTick;
  end
  else
  begin
    inherited;
  end;
end;

// ---- Paint (Task 1 확장 — Task 2 선택 배경 + 캐럿) ----

function TCustomMemo.DrawsLiteralText: Boolean;
begin
  Result := True;
end;

procedure TCustomMemo.DrawRowText(const AText: string; AX, AY: Integer;
  AColor: TColor; ALine, AStartCol: Integer);
begin
  D2D.DrawText(AText, AX, AY, AColor);
end;

function TCustomMemo.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

function TCustomMemo.IsDefaultColor(AValue: TColor): Boolean;
begin
  Result := inherited IsDefaultColor(AValue) or (AValue = clWindow);
end;

procedure TCustomMemo.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  // a flat look keeps its corners square, except where this memo's own style asks for round ones
  var LSquare := BeginStyledCorners(ResolvedStyle(ssNormal).Radius);
  try
    PaintMemoD2D(ACanvas);
  finally
    EndStyledCorners(LSquare);
  end;
end;

procedure TCustomMemo.PaintMemoD2D(ACanvas: TD2DCanvas);
begin
  { 상태 산정 — 비활성 > 포커스 > 일반 }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if Focused then
  begin
    LState := ssFocus;
  end;

  var LStyle := ResolvedStyle(LState);

  // 배경 — 미지정 시 기존 리터럴(회귀 0)
  var LBg: TColor;
  ResolveStyleColor(LStyle.Bg, Theme(if Enabled then 'bg.input' else 'bg.disabled'), LBg);
  D2D.FillRect(ClientRect, LBg);

  // 테두리 — 전역 radius
  var LBorderColor: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('input.border'), LBorderColor);

  { 주의: 오류 > 필수 > 보통 — 에디트·날짜 선택기와 같은 규칙을 한 곳(Vcl.InputStyle)에서 고른다.
    예전에는 필수가 검증에만 쓰이고 테두리에는 나타나지 않았다. }
  LBorderColor := InputMarkedBorderColor(LBorderColor, Enabled, FRequired, FErrorText <> '');

  { 주의: <b><c>Border.Visible</c> 을 본다.</b> 다른 상자(탭 시트·카드·패널) 안에 끼워 넣으면
    선이 겹쳐 보이므로 끌 수 있어야 한다.
    주의: <b>모양·반경은 이 컨트롤이 스스로 정한다</b>(전역 radius) — <c>Border</c> 에서는
      <b>표시 여부만</b> 본다. }
  if Border.Visible then
  begin
    var LRadius := ControlRadius(ResolvedStyle(ssNormal).Radius, CurrentPPI);
    if LRadius > 0 then
    begin
      D2D.DrawRoundRectOutline(ClientRect, LRadius, LBorderColor, 1.0, 1.0);
    end
    else
    begin
      D2D.DrawRect(ClientRect, LBorderColor, 1.0, 1.0);
    end;
  end;

  D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style, fsItalic in Font.Style);

  var LVP := ScrollViewportRect;

  { 스타일시트가 여백을 바꾸면 알림 없이 뷰포트 폭만 달라진다 — 접은 줄을 그 폭으로 다시 배치한다.
    (속성·크기·배율이 바뀔 때는 이미 배치를 다시 했으므로 폭이 같아 지나간다.) }
  if FWordWrap and (LVP.Width <> FLayoutWidth) then
  begin
    RebuildLayout;
  end;

  var LLineH := LineHeight;

  D2D.PushClip(LVP);
  try
    var LScrollY := ScrollTop;
    var LScrollX := ScrollLeft;

    { 늘린 행에서 글자를 가운데로 내리는 양. 여백이 0 이면 0 이다 }
    var LTextDY := LineSpacingPx div 2;

    // 화면에 보이는 첫/끝 시각행
    var LFirst := LScrollY div LLineH;
    if LFirst < 0 then
    begin
      LFirst := 0;
    end;

    var LLast := (LScrollY + LVP.Height) div LLineH;
    if LLast > FRows.Count - 1 then
    begin
      LLast := FRows.Count - 1;
    end;

    { 본문 글자색 — 주의: <b>빈 줄 가드 밖</b>에서 해석한다. 캐럿도 이 색을 쓰는데, 캐럿은
      글자가 없을 때도 그려야 하기 때문이다(아래 참조). }
    var LFgColor: TColor;
    ResolveStyleColor(LStyle.Fg, Theme(if Enabled then 'input.fg' else 'text.disabled'), LFgColor);

    // FLines.Count = 0 면 센티넬 행 스킵 — 빈 메모는 텍스트 없음
    if FLines.Count > 0 then
    begin
      { 선택/IME 하이라이트 배경 — 루프 밖에서 1회만 해석해 재사용
        (TCustomEdit::selection 과 같은 개념의 파트 재사용). }
      var LSelColor := ImeHighlightColor(LState, LBg);

      // 선택 정규화(루프 밖에서 1회 계산)
      var LHasSel := HasSel and (Focused or not FHideSelection);
      var LLo: TMemoPos;
      var LHi: TMemoPos;
      if LHasSel then
      begin
        LLo := NormSelLo;
        LHi := NormSelHi;
      end;

      for var I := LFirst to LLast do
      begin
        var LRow := FRows[I];
        var LStr := Copy(FLines[LRow.Line], LRow.StartCol + 1, LRow.Len);
        var LY := LVP.Top + I * LLineH - LScrollY;

        { 행 시작 X — 정렬을 반영한다. 캐럿(CaretToPixel)·히트테스트(PixelToCaret)와
          같은 함수를 쓰므로 셋이 언제나 같은 자리를 가리킨다. }
        var LRowX := RowOriginX(I);

        // 선택 배경 (DrawText 직전)
        if LHasSel and (LRow.Line >= LLo.Line) and (LRow.Line <= LHi.Line) then
        begin
          var LSelStart := LRow.StartCol;
          if LRow.Line = LLo.Line then
          begin
            LSelStart := Max(LRow.StartCol, LLo.Col);
          end;

          var LSelEnd := LRow.StartCol + LRow.Len;
          if LRow.Line = LHi.Line then
          begin
            LSelEnd := Min(LRow.StartCol + LRow.Len, LHi.Col);
          end;

          if LSelEnd > LSelStart then
          begin
            { 주의: 잘라 재면 커닝이 경계에서 끊겨 선택 배경이 글자와 1~2px 어긋난다 —
              캐럿(ColumnFromX)과 <b>같은 레이아웃</b>에 물어야 둘이 맞는다. }
            var LRowText := Copy(FLines[LRow.Line], LRow.StartCol + 1, LRow.Len);
            var LX1 := LRowX + Round(D2D.TextPrefixWidth(LRowText, LSelStart - LRow.StartCol));
            var LX2 := LRowX + Round(D2D.TextPrefixWidth(LRowText, LSelEnd - LRow.StartCol));
            D2D.FillRect(Rect(LX1, LY, LX2, LY + LLineH), LSelColor, 0.40);
          end;
        end;

        {
          주의: 여백을 위아래로 반씩 나눠 글자를 행 가운데에 둔다 — 전부 아래로 몰면
           글자가 윗줄에 붙어 보여 벌린 뜻이 없어진다.
          주의: <b>이 자리를 쓰는 곳이 둘이다</b> — 본문과 <b>IME 조합 글자</b>. 한쪽만
           내리면 한글을 조합하는 동안 그 글자만 행 위쪽에 떠 있다.
        }
        var LTextY := LY + LTextDY;

        { 조합 중인 글자는 캐럿 행의 본문 사이에 끼워 보인다. 주의: 캐럿 위치에 덧그리기만 하면 줄 중간에서 조합할 때
          뒤 글자와 같은 자리에 겹쳐 둘 다 읽을 수 없다 — 캐럿 뒤의 본문을 조합 글자 폭만큼 밀어 그린다. }
        if (FImeComp <> '') and
           (LRow.Line = FCaret.Line) and
           (FCaret.Col >= LRow.StartCol) and
           (FCaret.Col <= LRow.StartCol + LRow.Len) then
        begin
          var LSplit := FCaret.Col - LRow.StartCol;
          var LHead := Copy(LStr, 1, LSplit);
          var LTail := Copy(LStr, LSplit + 1, MaxInt);
          DrawRowText(LHead, LRowX, LTextY, LFgColor, LRow.Line, LRow.StartCol);
          if LTail <> '' then
          begin
            var LTailX := LRowX + Round(D2D.TextPrefixWidth(LStr, LSplit)) + Round(D2D.TextWidth(FImeComp));
            DrawRowText(LTail, LTailX, LTextY, LFgColor, LRow.Line, LRow.StartCol + LSplit);
          end;

          PaintImeComposition(LY, LTextY, LLineH, LSelColor, LFgColor);
        end
        else
        begin
          DrawRowText(LStr, LRowX, LTextY, LFgColor, LRow.Line, LRow.StartCol);
        end;
      end;

    end;

    { 주의: <b>빈 메모에서도 조합 글자를 그린다</b>. 위의 <c>if FLines.Count &gt; 0</c>
      <b>안</b>에서만 그리면 빈 메모에 첫 글자를 조합하는 동안은 그 블록에 닿지 않아, 확정되어
      <c>InsertText</c> 가 첫 줄을 만든 뒤에야 보인다.
      주의: <b>아래 캐럿과 같은 이유로 가드 밖에 둔다.</b> 그 가드의 뜻은 「<b>본문</b> 글자가 없으면 본문을 그리지 말라」이지 「입력 중인 글자도 그리지
      말라」가 아니다.
      주의: 빈 메모의 자리는 센티넬 행(0행)이다 — 본문 루프와 <b>같은 식</b>으로 잰다. }
    if (FLines.Count = 0) and (FImeComp <> '') and (FRows.Count > 0) then
    begin
      var LEmptyY := LVP.Top - LScrollY;
      PaintImeComposition(LEmptyY, LEmptyY + LTextDY, LLineH,
        ImeHighlightColor(LState, LBg), LFgColor);
    end;

    // 캐럿 렌더 (본문 루프 후, 포커스 && 깜빡임 on 일 때)
    // 주의: <b>글자 그리기 가드 밖에 둔다.</b> <c>if FLines.Count &gt; 0</c> 안에 두면
    // <b>빈 메모에는 캐럿이 아예 그려지지 않아</b>, 빈 칸으로 열리는 입력창이 포커스를 받고도
    // 커서가 없다. 그 가드의 뜻은 "글자가 없으면 <b>글자</b>를 그리지 말라" 이다.
    // 캐럿은 글자가 없을 때야말로 있어야 한다.
    // 주의: <c>FRows</c> 는 빈 메모에도 센티넬 행이 하나 있어(RebuildLayout) 언제나 1 이상이지만,
    // <c>CaretToPixel</c> 이 <c>FRows[..]</c> 를 읽으므로 가드는 남겨 둔다.
    { 주의: 비었을 때만 보이는 안내 문구. <b>캐럿보다 먼저</b> 그린다 — 캐럿이 안내 위에
      보여야 "여기에 치면 된다" 가 읽힌다.
      주의: 색은 <c>TEdit</c> 와 <b>같은 토큰</b>(<c>input.placeholder</c>)을 쓴다. 없는 키
        (예: <c>text.dim</c>)는 조용히 <c>bg</c> 로 떨어지므로(<c>ResolveColor</c> 끝)
        <b>흰 바탕에 흰 글씨</b>가 되어 안내가 그려지는데도 안 보인다.
        주의: 토큰 이름은 짐작하지 말고 이미 쓰이는 것을 따라갈 것. }
    { 주의: <b>조합 중에는 안내 문구를 그리지 않는다.</b> 빈 메모에 첫 글자를 조합하는 동안은
      본문이 아직 비어 있어(<c>IsEmptyText</c>) 안내 문구가 그대로 그려지는데, 그러면
      <b>조합 글자와 안내 문구가 한자리에 겹친다</b> — 위에서 빈 메모에도 조합 글자를
      그리게 한 뒤로 생기는 일이라 함께 막는다. }
    if (FPlaceholder <> '') and IsEmptyText and (FImeComp = '') then
    begin
      var LDim: TColor;
      ResolveStyleColor(ResolvedPartStyle('placeholder', LState).Fg, Theme('input.placeholder'), LDim);
      D2D.DrawText(FPlaceholder, LVP.Left - LScrollX + AlignOffsetX(FPlaceholder), LVP.Top, LDim);
    end;

    if (FRows.Count > 0) and Focused and FCaretOn then
    begin
      var LPix := CaretToPixel(FCaret);
      if FImeComp <> '' then
      begin
        Inc(LPix.X, Round(D2D.TextPrefixWidth(FImeComp, FImeCursor)));
      end;

      var LCaretW := MulDiv(1, CurrentPPI, 96) + 1;
      D2D.FillRect(Rect(LPix.X, LPix.Y, LPix.X + LCaretW, LPix.Y + LLineH), LFgColor);
    end;
  finally
    D2D.PopClip;
  end;

  PaintScrollBars(D2D);
end;

function TCustomMemo.ImeHighlightColor(AState: TControlStyleState; ABg: TColor): TColor;
begin
  ResolveStyleColor(ResolvedPartStyle('selection', AState).Bg, Theme('input.border.focus'), Result);

  { 주의: <c>UseTheme := False</c> 로 두면 라이브러리 공통 규칙(<c>ApplyNoTheme</c>)이
    <b>지정 없는 모든 파트의 배경</b>을 <c>Color</c> 로 메운다 — 선택 배경까지 바탕색과
    같아져 <b>선택한 글이 선택되지 않은 것처럼 보인다</b>. 배경색만 바꾸려던 것이
    선택 표시를 지우면 안 되므로, 둘이 같아지면 선택색만 테마로 되돌린다. }
  if Result = ABg then
  begin
    Result := Theme('input.border.focus');
  end;
end;

procedure TCustomMemo.PaintImeComposition(ALineTop, ATextY, ALineH: Integer;
  AHighlight, AFg: TColor);
begin
  var LCaretPix := CaretToPixel(FCaret);
  var LCompW := D2D.TextWidth(FImeComp);

  // 조합 중 배경 강조
  D2D.FillRect(
    Rect(LCaretPix.X, ALineTop, LCaretPix.X + LCompW, ALineTop + ALineH),
    AHighlight, if FImeTargetLength > 0 then 0.12 else 0.30);
  if FImeTargetLength > 0 then
  begin
    var LTarget := LCaretPix.X + Round(D2D.TextPrefixWidth(FImeComp, FImeTarget));
    var LTargetEnd := LCaretPix.X + Round(D2D.TextPrefixWidth(FImeComp, FImeTarget + FImeTargetLength));
    D2D.FillRect(Rect(LTarget, ALineTop, LTargetEnd, ALineTop + ALineH), AHighlight, 0.30);
  end;

  { 배경·밑줄은 행 전체에, 글자는 본문과 <b>같은 줄</b>에 }
  D2D.DrawText(FImeComp, LCaretPix.X, ATextY, AFg);

  // 밑줄 (1px DPI 스케일)
  var LUndH := Max(1, MulDiv(1, CurrentPPI, 96));
  D2D.FillRect(
    Rect(LCaretPix.X, ALineTop + ALineH - LUndH, LCaretPix.X + LCompW, ALineTop + ALineH),
    AFg);
end;

procedure TCustomMemo.SetPlaceholder(const AValue: string);
begin
  if FPlaceholder = AValue then
  begin
    Exit;
  end;

  FPlaceholder := AValue;

  // 비어 있을 때만 보이는 글이므로, 글이 있으면 다시 그릴 것이 없다.
  if IsEmptyText then
  begin
    Invalidate;
  end;
end;

// ---- Task 3: 내부 편집 헬퍼 ----

procedure TCustomMemo.DeleteRange(const ALo, AHi: TMemoPos);
begin
  // ALo..AHi 구간 삭제. 모델만 수정(undo 기록은 호출부). 캐럿=ALo, 선택 해제.
  if (ALo.Line = AHi.Line) and (ALo.Col = AHi.Col) then
  begin
    Exit;   // 빈 범위 — no-op
  end;

  if ALo.Line = AHi.Line then
  begin
    var LLine := FLines[ALo.Line];
    System.Delete(LLine, ALo.Col + 1, AHi.Col - ALo.Col);
    FLines[ALo.Line] := LLine;
  end
  else
  begin
    var LHead := Copy(LineStr(ALo.Line), 1, ALo.Col);
    var LTail := Copy(LineStr(AHi.Line), AHi.Col + 1, MaxInt);
    for var I := AHi.Line downto ALo.Line + 1 do
    begin
      FLines.Delete(I);
    end;
    FLines[ALo.Line] := LHead + LTail;
  end;

  FCaret := ALo;
  FSelAnchor.Line := -1;
end;

procedure TCustomMemo.InsertRaw(const APos: TMemoPos; const AStr: string; out AEnd: TMemoPos);
begin
  // APos 에 AStr(CRLF/CR/LF 포함 가능) 삽입. AEnd = 삽입 후 캐럿 위치.
  // undo 기록 없음 — 호출부가 BeginUpdate/EndUpdate 로 감싼다.
  var LNorm := AStr.Replace(#13#10, #10).Replace(#13, #10);
  var LParts := LNorm.Split([#10]);

  var LLine := FLines[APos.Line];
  var LHead := Copy(LLine, 1, APos.Col);
  var LTail := Copy(LLine, APos.Col + 1, MaxInt);

  if Length(LParts) <= 1 then
  begin
    FLines[APos.Line] := LHead + LNorm + LTail;
    AEnd.Line := APos.Line;
    AEnd.Col := APos.Col + Length(LNorm);
  end
  else
  begin
    FLines[APos.Line] := LHead + LParts[0];
    for var I := 1 to High(LParts) do
    begin
      FLines.Insert(APos.Line + I, LParts[I]);
    end;
    AEnd.Line := APos.Line + High(LParts);
    AEnd.Col := Length(LParts[High(LParts)]);
    FLines[AEnd.Line] := FLines[AEnd.Line] + LTail;
  end;
end;

function TCustomMemo.PosAfter(const AStart: TMemoPos; const AStr: string): TMemoPos;
begin
  // AStart 에 AStr 을 삽입했을 때의 끝 위치(순수 함수 — 모델 불변).
  if AStr = '' then
  begin
    Result := AStart;
    Exit;
  end;

  var LNorm := AStr.Replace(#13#10, #10).Replace(#13, #10);
  var LParts := LNorm.Split([#10]);

  if Length(LParts) <= 1 then
  begin
    Result.Line := AStart.Line;
    Result.Col := AStart.Col + Length(LNorm);
  end
  else
  begin
    Result.Line := AStart.Line + High(LParts);
    Result.Col := Length(LParts[High(LParts)]);
  end;
end;

// ---- Task 3: SelStart / SelLength / SelText 접근자 ----

function TCustomMemo.GetCaretPos: TPoint;
begin
  Result := Point(FCaret.Col, FCaret.Line);
end;

procedure TCustomMemo.SetCaretPos(const AValue: TPoint);
begin
  var LPos: TMemoPos;
  LPos.Line := AValue.Y;
  LPos.Col := AValue.X;

  { 범위 밖은 잘라 준다 — 호출자가 줄 길이를 다시 세지 않아도 되게. }
  FCaret := ClampPos(LPos);

  { 주의: 캐럿을 옮기면 선택을 푼다 — 옛 기준점을 남기면 「줄로 이동」 이 옛 기준점부터 그 줄까지를 고른 상태로 만들고,
    다음 글자 하나가 그 범위 전체를 덮어쓴다. 옮긴 자리가 보이게 굴린다. }
  FSelAnchor := FCaret;
  EnsureCaretVisible;
  Invalidate;
end;

function TCustomMemo.PosToTextOffset(const APos: TMemoPos): Integer;
begin
  { 이전 줄마다 개행이 2글자(CR+LF)이므로 PosToAbsolute 에 줄 수만큼 더한다 }
  Result := PosToAbsolute(APos) + APos.Line;
end;

function TCustomMemo.TextOffsetToPos(AOffset: Integer): TMemoPos;
begin
  Result.Line := 0;
  Result.Col := 0;
  var LRem := System.Math.Max(0, AOffset);
  for var I := 0 to FLines.Count - 1 do
  begin
    var LLen := Length(FLines[I]);
    if (LRem <= LLen) or (I = FLines.Count - 1) then
    begin
      Result.Line := I;
      Result.Col := System.Math.Min(LRem, LLen);
      Exit;
    end;

    { CR 과 LF 사이를 가리키면 다음 줄 머리로 본다 }
    LRem := System.Math.Max(0, LRem - (LLen + 2));
    if LRem = 0 then
    begin
      Result.Line := I + 1;
      Result.Col := 0;
      Exit;
    end;
  end;
end;

function TCustomMemo.GetSelStart: Integer;
begin
  if HasSel then
  begin
    Result := PosToTextOffset(NormSelLo);
  end
  else
  begin
    Result := PosToTextOffset(FCaret);
  end;
end;

procedure TCustomMemo.SetSelStart(AValue: Integer);
begin
  FCaret := ClampPos(TextOffsetToPos(AValue));
  FSelAnchor.Line := -1;
  EnsureCaretVisible;
  Invalidate;
end;

function TCustomMemo.GetSelLength: Integer;
begin
  if not HasSel then
  begin
    Result := 0;
    Exit;
  end;

  Result := PosToTextOffset(NormSelHi) - PosToTextOffset(NormSelLo);
end;

procedure TCustomMemo.SetSelLength(AValue: Integer);
begin
  var LStart := GetSelStart;
  if AValue <= 0 then
  begin
    FCaret := ClampPos(TextOffsetToPos(LStart));
    FSelAnchor.Line := -1;
    Invalidate;
    Exit;
  end;

  FSelAnchor := ClampPos(TextOffsetToPos(LStart));
  FCaret := ClampPos(TextOffsetToPos(LStart + AValue));
  Invalidate;
end;

function TCustomMemo.GetSelText: string;
begin
  Result := ChosenText;
end;

function TCustomMemo.ChosenText: string;
begin
  if not HasSel then
  begin
    Result := '';
    Exit;
  end;

  var LLo := NormSelLo;
  var LHi := NormSelHi;

  if LLo.Line = LHi.Line then
  begin
    Result := Copy(LineStr(LLo.Line), LLo.Col + 1, LHi.Col - LLo.Col);
    Exit;
  end;

  var LSB := TStringBuilder.Create;
  try
    LSB.Append(Copy(LineStr(LLo.Line), LLo.Col + 1, MaxInt));
    for var I := LLo.Line + 1 to LHi.Line - 1 do
    begin
      LSB.Append(#13#10).Append(LineStr(I));
    end;
    LSB.Append(#13#10).Append(Copy(LineStr(LHi.Line), 1, LHi.Col));
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

procedure TCustomMemo.SetSelText(const AStr: string);
begin
  ReplaceSelection(AStr);
end;

// ---- Task 3: 사용자 편집 진입점 (undo 기록 포함) ----

procedure TCustomMemo.DeleteSelection;
begin
  if IsLocked then
  begin
    Exit;
  end;

  if not HasSel then
  begin
    Exit;
  end;

  var LLo := NormSelLo;
  var LHi := NormSelHi;

  var LRec: TMemoUndoRec;
  LRec.Caret := FCaret;
  LRec.Anchor := FSelAnchor;
  LRec.InsertedText := '';
  LRec.DeletedText := ChosenText;
  LRec.DeletedAt := LLo;
  FUndo.Add(LRec);
  FRedo.Clear;

  RememberBefore;
  FOwnEdit := True;
  FLines.BeginUpdate;
  try
    DeleteRange(LLo, LHi);
  finally
    FLines.EndUpdate;
  end;

  EnsureCaretVisible;
end;

procedure TCustomMemo.InsertText(const AStr: string);
begin
  if IsLocked then
  begin
    Exit;
  end;

  // MaxLength 적용 — 0이면 무제한
  var LToInsert := AStr;
  case FCharCase of
    ecUpperCase: LToInsert := AnsiUpperCase(LToInsert);
    ecLowerCase: LToInsert := AnsiLowerCase(LToInsert);
  end;
  if FMaxLength > 0 then
  begin
    var LDocLen: Integer;
    if FLines.Count = 0 then
    begin
      LDocLen := 0;
    end
    else
    begin
      var LLastPos: TMemoPos;
      LLastPos.Line := FLines.Count - 1;
      LLastPos.Col := Length(LineStr(FLines.Count - 1));
      LDocLen := PosToAbsolute(LLastPos);
    end;

    var LSelLen := 0;
    if HasSel then
    begin
      LSelLen := PosToAbsolute(NormSelHi) - PosToAbsolute(NormSelLo);
    end;

    var LRoom := FMaxLength - (LDocLen - LSelLen);
    if LRoom <= 0 then
    begin
      Exit;
    end;

    if Length(LToInsert) > LRoom then
    begin
      LToInsert := Copy(LToInsert, 1, LRoom);

      // 두 단위 글자의 앞 반쪽이나 줄바꿈(CR+LF)의 CR 에서 잘렸으면 그것도 뺀다 — 반쪽만 남기지 않는다.
      if (LToInsert <> '') and
         (((LToInsert[Length(LToInsert)] >= #$D800) and (LToInsert[Length(LToInsert)] <= #$DBFF)) or
          (LToInsert[Length(LToInsert)] = #13)) then
      begin
        SetLength(LToInsert, Length(LToInsert) - 1);
      end;
    end;
  end;

  var LEnd: TMemoPos;
  var LHadSel := HasSel;
  RememberBefore;
  FOwnEdit := True;
  FLines.BeginUpdate;
  try
    if LHadSel then
    begin
      // 내부 EndUpdate는 카운터를 1로 줄임 — LinesChanged 미발화; EnsureCaretVisible도 UpdateCount>0 이라 no-op
      DeleteSelection;
    end;

    { 이어 치는 글자(줄바꿈 아님·선택 교체 아님)는 직전 입력 기록에 합친다 — Windows 는 한 번 되돌리면
      이어 친 글자를 한꺼번에 걷어낸다(글자마다 한 단계가 아니다). 캐럿이 그 기록의 끝에 있을 때만 합친다. }
    var LMerged := False;
    if FTypingRun and (not LHadSel) and (FUndo.Count > 0) and (Length(LToInsert) = 1) and
       (LToInsert <> #10) and (LToInsert <> #13) then
    begin
      var LLast := FUndo.Last;
      if (LLast.DeletedText = '') and (LLast.InsertedText <> '') then
      begin
        var LAfter := PosAfter(LLast.DeletedAt, LLast.InsertedText);
        if (LAfter.Line = FCaret.Line) and (LAfter.Col = FCaret.Col) then
        begin
          LLast.InsertedText := LLast.InsertedText + LToInsert;
          FUndo[FUndo.Count - 1] := LLast;
          LMerged := True;
        end;
      end;
    end;

    { 고른 글을 바꿔 쓴 것은 한 단계다 — 지운 기록에 넣은 글을 함께 적는다. }
    if LHadSel and (FUndo.Count > 0) then
    begin
      var LReplaced := FUndo.Last;
      LReplaced.InsertedText := LToInsert;
      FUndo[FUndo.Count - 1] := LReplaced;
      LMerged := True;
    end;

    if not LMerged then
    begin
      var LRec: TMemoUndoRec;
      LRec.Caret := FCaret;
      LRec.Anchor.Line := -1;
      LRec.Anchor.Col := 0;
      LRec.InsertedText := LToInsert;
      LRec.DeletedText := '';
      LRec.DeletedAt := FCaret;
      FUndo.Add(LRec);
    end;

    FTypingRun := (not LHadSel) and (Length(LToInsert) = 1) and (LToInsert <> #10) and (LToInsert <> #13);
    FRedo.Clear;

    // 빈 메모에 첫 입력 시 첫 줄 생성(UpdateCount>0 이라 LinesChanged 미발화)
    if FLines.Count = 0 then
    begin
      FLines.Add('');
    end;

    InsertRaw(FCaret, LToInsert, LEnd);
    FCaret := LEnd;
    FSelAnchor.Line := -1;
  finally
    FLines.EndUpdate;   // 1회만 LinesChanged → RebuildLayout + OnChange
  end;

  EnsureCaretVisible;   // UpdateCount=0 → 갱신된 레이아웃 기준으로 실행
end;

procedure TCustomMemo.DeleteBackward;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  // 빈 모델 — no-op
  if FLines.Count = 0 then
  begin
    Exit;
  end;

  if HasSel then
  begin
    DeleteSelection;
    Exit;
  end;

  // 맨 앞 — no-op
  if (FCaret.Col = 0) and (FCaret.Line = 0) then
  begin
    Exit;
  end;

  var LLo: TMemoPos;
  var LHi: TMemoPos;
  var LDelText: string;

  if FCaret.Col > 0 then
  begin
    // 같은 줄 — 캐럿 앞 한 글자 삭제
    // 주의: 코드 유닛 하나가 아니라 <b>글자 묶음</b>을 지운다. 이모지는 UTF-16 2유닛이라
    //   하나만 지우면 반쪽이 남아 깨진 문자가 된다.
    LLo.Line := FCaret.Line;
    LLo.Col := BackspaceTextPos(LineStr(FCaret.Line), FCaret.Col);
    LHi := FCaret;
    LDelText := Copy(LineStr(FCaret.Line), LLo.Col + 1, FCaret.Col - LLo.Col);
  end
  else
  begin
    // 줄 시작 — 이전 줄과 병합(개행 문자 삭제)
    LLo.Line := FCaret.Line - 1;
    LLo.Col := Length(LineStr(FCaret.Line - 1));
    LHi := FCaret;
    LDelText := #10;
  end;

  var LRec: TMemoUndoRec;
  LRec.Caret := FCaret;
  LRec.Anchor := FSelAnchor;
  LRec.InsertedText := '';
  LRec.DeletedText := LDelText;
  LRec.DeletedAt := LLo;
  FUndo.Add(LRec);
  FRedo.Clear;

  RememberBefore;
  FOwnEdit := True;
  FLines.BeginUpdate;
  try
    DeleteRange(LLo, LHi);
  finally
    FLines.EndUpdate;
  end;

  EnsureCaretVisible;
end;

procedure TCustomMemo.DeleteForward;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  // 빈 모델 — no-op
  if FLines.Count = 0 then
  begin
    Exit;
  end;

  if HasSel then
  begin
    DeleteSelection;
    Exit;
  end;

  // 마지막 줄 끝 — no-op
  if (FCaret.Line = FLines.Count - 1) and (FCaret.Col = Length(LineStr(FCaret.Line))) then
  begin
    Exit;
  end;

  var LLo := FCaret;
  var LHi: TMemoPos;
  var LDelText: string;

  if FCaret.Col < Length(LineStr(FCaret.Line)) then
  begin
    // 같은 줄 — 캐럿 위치 문자 삭제
    // 주의: 삭제 단위는 코드 유닛이 아니라 <b>글자 묶음</b>이다(이모지·결합 문자).
    LHi.Line := FCaret.Line;
    LHi.Col := NextTextPos(LineStr(FCaret.Line), FCaret.Col);
    LDelText := Copy(LineStr(FCaret.Line), FCaret.Col + 1, LHi.Col - FCaret.Col);
  end
  else
  begin
    // 줄 끝 — 다음 줄과 병합(개행 문자 삭제)
    LHi.Line := FCaret.Line + 1;
    LHi.Col := 0;
    LDelText := #10;
  end;

  var LRec: TMemoUndoRec;
  LRec.Caret := FCaret;
  LRec.Anchor := FSelAnchor;
  LRec.InsertedText := '';
  LRec.DeletedText := LDelText;
  LRec.DeletedAt := LLo;
  FUndo.Add(LRec);
  FRedo.Clear;

  RememberBefore;
  FOwnEdit := True;
  FLines.BeginUpdate;
  try
    DeleteRange(LLo, LHi);
  finally
    FLines.EndUpdate;
  end;

  EnsureCaretVisible;
end;

function TCustomMemo.GetErrorText: string;
begin
  Result := FErrorText;
end;

procedure TCustomMemo.SetErrorText(const AValue: string);
begin
  if FErrorText = AValue then
  begin
    Exit;
  end;

  FErrorText := AValue;

  { 사유를 힌트로도 걸어 둔다 — 테두리 색만으로는 무엇이 잘못됐는지 알 수 없다.
    주의: 앱의 힌트는 보관했다가 되돌린다(Vcl.Edit 와 같은 결함이 있었다). }
  if FErrorText <> '' then
  begin
    if not FHintSaved then
    begin
      FSavedHint := Hint;
      FSavedShowHint := ShowHint;
      FSavedParentShowHint := ParentShowHint;
      FHintSaved := True;
    end;

    Hint := FErrorText;
    ShowHint := True;
  end
  else
  if FHintSaved then
  begin
    Hint := FSavedHint;
    ShowHint := FSavedShowHint;
    ParentShowHint := FSavedParentShowHint;
    FHintSaved := False;
  end;

  Invalidate;
end;

procedure TCustomMemo.SetRequired(AValue: Boolean);
begin
  if FRequired <> AValue then
  begin
    FRequired := AValue;
    Invalidate;
  end;
end;

function TCustomMemo.ValidateInput(out AError: string): Boolean;
begin
  AError := '';

  if FRequired and (Trim(Text) = '') then
  begin
    var LName := TLabel.CaptionFor(Self);
    if LName = '' then
    begin
      LName := FPlaceholder;
    end;

    if LName = '' then
    begin
      LName := Name;
    end;

    AError := LName + ': ' + SLangDef('input.required', '필수 입력 항목입니다.');
  end;

  if (AError = '') and Assigned(FOnValidate) then
  begin
    FOnValidate(Self, AError);
  end;

  Result := AError = '';
end;

procedure TCustomMemo.SelectAll;
begin
  if FLines.Count = 0 then
  begin
    Exit;
  end;

  FSelAnchor.Line := 0;
  FSelAnchor.Col := 0;
  FCaret.Line := FLines.Count - 1;
  FCaret.Col := Length(LineStr(FCaret.Line));
  Invalidate;
end;

// ---- Task 3: 클립보드 ----

procedure TCustomMemo.CopyToClipboard;
begin
  if HasSel then
  begin
    Clipboard.AsText := ChosenText;
  end;
end;

procedure TCustomMemo.CutToClipboard;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  if HasSel then
  begin
    CopyToClipboard;
    DeleteSelection;
  end;
end;

procedure TCustomMemo.PasteFromClipboard;
begin
  if FReadOnly then
  begin
    Exit;
  end;

  InsertText(Clipboard.AsText);
end;

function TCustomMemo.EditMenuCommands: TEditMenuCommands;
begin
  Result := [];

  if CanUndo and (not FReadOnly) then
  begin
    Include(Result, emcUndo);
  end;

  if HasSel then
  begin
    Include(Result, emcCopy);

    if not FReadOnly then
    begin
      Include(Result, emcCut);
      Include(Result, emcDelete);
    end;
  end;

  if (not FReadOnly) and Clipboard.HasFormat(CF_UNICODETEXT) then
  begin
    Include(Result, emcPaste);
  end;

  { 주의: 전체 텍스트를 만들어 비교하지 않는다 — 수만 줄짜리 메모에서 메뉴를 열 때마다
    전체를 한 문자열로 잇게 된다. 줄 수와 첫 줄만 보면 충분하다. }
  if (FLines.Count > 1) or (LineStr(0) <> '') then
  begin
    Include(Result, emcSelectAll);
  end;
end;

procedure TCustomMemo.ExecEditMenuCommand(ACommand: TEditMenuCommand);
begin
  { 메뉴가 떠 있는 동안 포커스를 잃었으므로 되찾는다 — 사용자는 메뉴를 고른 뒤
    이어서 입력하려 한다. }
  if CanFocus and (not Focused) then
  begin
    SetFocus;
  end;

  case ACommand of
    emcUndo:
      begin
        Undo;
      end;
    emcCut:
      begin
        CutToClipboard;
      end;
    emcCopy:
      begin
        CopyToClipboard;
      end;
    emcPaste:
      begin
        PasteFromClipboard;
      end;
    emcDelete:
      begin
        { 메모의 DeleteSelection 은 ReadOnly 검사와 되돌리기 기록을 스스로 한다
          (에디트의 동명 헬퍼와 다르다). }
        DeleteSelection;
      end;
    emcSelectAll:
      begin
        SelectAll;
      end;
  end;
end;

procedure TCustomMemo.ShowEditMenu(const AScreenPos: TPoint);
begin
  PopupEditMenu(AScreenPos, EditMenuCommands, ExecEditMenuCommand);
end;

procedure TCustomMemo.WMContextMenu(var AMsg: TWMContextMenu);
begin
  { 앱이 지정한 PopupMenu·OnContextPopup 이 먼저다. 처리했으면 Result 가 0 이 아니다. }
  inherited;

  if AMsg.Result <> 0 then
  begin
    Exit;
  end;

  if not FAutoPopupMenu then
  begin
    Exit;
  end;

  { 주의: 키보드(메뉴 키·Shift+F10)로 부르면 좌표가 -1 로 온다. 그때는 캐럿 아래에 띄운다. }
  var LPos := Point(AMsg.XPos, AMsg.YPos);
  if (AMsg.XPos = -1) and (AMsg.YPos = -1) then
  begin
    var LCaretPt := CaretToPixel(FCaret);
    LPos := ClientToScreen(Point(LCaretPt.X, LCaretPt.Y + LineHeight));
  end;

  ShowEditMenu(LPos);
  AMsg.Result := 1;
end;

// ---- Task 3: Undo / Redo ----

function TCustomMemo.CanUndo: Boolean;
begin
  Result := FUndo.Count > 0;
end;

function TCustomMemo.CanRedo: Boolean;
begin
  Result := FRedo.Count > 0;
end;

procedure TCustomMemo.EditUndo;
begin
  Undo;
end;

procedure TCustomMemo.EditRedo;
begin
  Redo;
end;

procedure TCustomMemo.Undo;
begin
  if FUndo.Count = 0 then
  begin
    Exit;
  end;

  FTypingRun := False;
  var LRec := FUndo.Last;
  FUndo.Delete(FUndo.Count - 1);

  RememberBefore;
  FOwnEdit := True;
  FLines.BeginUpdate;
  try
    // 삽입 취소 — 삽입된 범위를 삭제
    if LRec.InsertedText <> '' then
    begin
      var LHi := PosAfter(LRec.DeletedAt, LRec.InsertedText);
      DeleteRange(LRec.DeletedAt, LHi);
    end;

    // 삭제 취소 — 삭제된 텍스트를 재삽입
    if LRec.DeletedText <> '' then
    begin
      var LEnd: TMemoPos;
      InsertRaw(LRec.DeletedAt, LRec.DeletedText, LEnd);
    end;
  finally
    FLines.EndUpdate;
  end;

  FCaret := LRec.Caret;
  FSelAnchor := LRec.Anchor;
  FRedo.Add(LRec);
  EnsureCaretVisible;
  Invalidate;
end;

procedure TCustomMemo.Redo;
begin
  if FRedo.Count = 0 then
  begin
    Exit;
  end;

  FTypingRun := False;
  var LRec := FRedo.Last;
  FRedo.Delete(FRedo.Count - 1);

  RememberBefore;
  FOwnEdit := True;
  FLines.BeginUpdate;
  try
    // 삭제 재실행 — 재삽입된 텍스트를 다시 삭제
    if LRec.DeletedText <> '' then
    begin
      var LHi := PosAfter(LRec.DeletedAt, LRec.DeletedText);
      DeleteRange(LRec.DeletedAt, LHi);
    end;

    // 삽입 재실행 — 삽입 텍스트를 다시 삽입
    if LRec.InsertedText <> '' then
    begin
      var LEnd: TMemoPos;
      InsertRaw(LRec.DeletedAt, LRec.InsertedText, LEnd);
      FCaret := LEnd;
    end;
  finally
    FLines.EndUpdate;
  end;

  FSelAnchor.Line := -1;
  FUndo.Add(LRec);
  EnsureCaretVisible;
  Invalidate;
end;

// ---- Task 3: KeyPress ----

procedure TCustomMemo.KeyPress(var Key: Char);
begin
  inherited;
  if FreedInEvent then
  begin
    Exit;
  end;

  if FReadOnly then
  begin
    Exit;
  end;

  // Backspace — DeleteBackward 로 처리
  if Key = #8 then
  begin
    DeleteBackward;
    Key := #0;
    Exit;
  end;

  // Ctrl+Backspace (#127): 앞 낱말 시작까지 지운다
  if Key = #127 then
  begin
    DeleteWord(False);
    Key := #0;
    Exit;
  end;

  // 그 외 제어문자(Enter=#13, Tab=#9 등)는 KeyDown 에서 처리
  if Ord(Key) < 32 then
  begin
    Key := #0;
    Exit;
  end;

  InsertText(Key);
  Key := #0;
end;

// ---- Task 5: IME 헬퍼 ----

/// <summary>IME 컨텍스트에서 AType 문자열(GCS_COMPSTR/GCS_RESULTSTR)을 읽어 반환합니다.</summary>
function TCustomMemo.GetImeStr(AType: DWORD): string;
begin
  Result := ImeGetString(Handle, AType);
end;

/// <summary>조합창·후보창 위치를 현재 캐럿 픽셀 좌표로 갱신합니다.</summary>
procedure TCustomMemo.UpdateImePosition;
begin
  var LPix := CaretToPixel(FCaret);
  var LTarget := LPix;
  if FImeComp <> '' then
  begin
    Inc(LTarget.X, Round(D2D.TextPrefixWidth(FImeComp, FImeTarget)));
  end;

  ImeSetCompositionPos(Handle, LPix, LTarget, LineHeight, ClientRect);
end;

procedure TCustomMemo.ApplyImeMode;
begin
  if not HandleAllocated or (FImeMode = imDontCare) then
  begin
    Exit;
  end;

  ImeApply(Handle, FImeMode, FImeSavedContext);
end;

procedure TCustomMemo.SetIme(AWindow: HWND);
begin
  ApplyImeMode;
end;

procedure TCustomMemo.ResetIme(AWindow: HWND);
begin
  ImeRestore(WindowHandle, FImeSavedContext);
end;

procedure TCustomMemo.SetImeMode(AValue: TImeMode);
begin
  if FImeMode = AValue then
  begin
    Exit;
  end;

  if HandleAllocated then
  begin
    ImeRestore(Handle, FImeSavedContext);
  end;

  FImeMode := AValue;

  if Focused then
  begin
    ApplyImeMode;
  end;
end;

procedure TCustomMemo.WMInputLangChange(var AMsg: TMessage);
begin
  inherited;

  if Focused then
  begin
    ApplyImeMode;
  end;
end;

// ---- Task 5: IME 메시지 핸들러 ----

procedure TCustomMemo.WMImeStartComposition(var AMsg: TMessage);
begin
  FImeComp := '';
  if HasSel then
  begin
    DeleteSelection;   // 조합 시작 시 선택 내용을 먼저 대체
  end;

  UpdateImePosition;
  AMsg.Result := 0;   // 기본 IME 조합 창 억제(인라인 직접 렌더링)
end;

procedure TCustomMemo.WMImeComposition(var AMsg: TMessage);
begin
  if (AMsg.LParam and GCS_RESULTSTR) <> 0 then   // 확정 문자열 삽입
  begin
    var LS := GetImeStr(GCS_RESULTSTR);
    FImeComp := '';
    if LS <> '' then
    begin
      LS := AskedText(LS);
      if FreedInEvent then
      begin
        Exit;
      end;

      if LS <> '' then
      begin
        InsertText(LS);
      end;
    end;
  end;

  if (AMsg.LParam and GCS_COMPSTR) <> 0 then      // 조합 중 문자열 갱신
  begin
    { nothing is put in a text that only shows }
    FImeComp := if IsLocked then '' else GetImeStr(GCS_COMPSTR);
    FImeCursor := ImeCursor(Handle, Length(FImeComp));
    ImeTarget(Handle, FImeTarget, FImeTargetLength);
    EnsureCaretVisible;
    UpdateImePosition;
  end;

  Invalidate;
  AMsg.Result := 0;
end;

procedure TCustomMemo.WMImeEndComposition(var AMsg: TMessage);
begin
  { 주의: <b>END 를 RESULTSTR 보다 먼저 보내는 입력기가 있다.</b> 그런 입력기에서
    <c>TCustomTextEditor</c> 는 여기서 미확정 임시 텍스트를 지워야 한다(그쪽은 조합 글자를
    문서에 진짜 넣어서, 안 지우면 뒤따르는 RESULTSTR 이 또 넣어 중복된다).

    <b>이 컨트롤에는 그 방어가 필요 없다</b> — <c>FImeComp</c> 는 <c>Paint</c> 에서만 쓰는
    <b>화면 겹침</b>이고 본문에는 들어가지 않는다. 본문은 RESULTSTR 이 InsertText 로
    한 번만 넣는다. 주의: TextEditor 의 가드를 여기 옮겨 오면 죽은 코드가 된다. }
  FImeComp := '';
  Invalidate;
  AMsg.Result := 0;
end;

function TCustomMemo.TakesComposedText: Boolean;
begin
  Result := FImeMode <> imDisable;
end;

procedure TCustomMemo.EndComposition(AKeeps: Boolean);
begin
  if AKeeps then
  begin
    CommitVisibleComposition;
  end;

  if FImeComp <> '' then
  begin
    FImeComp := '';
    if HandleAllocated then
    begin
      ImeCancel(Handle);
    end;

    Invalidate;
  end;
end;

procedure TCustomMemo.CommitVisibleComposition;
begin
  if FImeComp = '' then
  begin
    Exit;
  end;

  var LText := FImeComp;
  FImeComp := '';
  if HandleAllocated then
  begin
    ImeCancel(Handle);
  end;

  LText := AskedText(LText);
  if LText <> '' then
  begin
    InsertText(LText);
  end;

  Invalidate;
end;

procedure TCustomMemo.WMImeRequest(var AMsg: TMessage);
begin
  if IsLocked then
  begin
    AMsg.Result := 0;
    Exit;
  end;

  var LFrom := if HasSel then NormSelLo else FCaret;
  var LTo := if HasSel then NormSelHi else FCaret;
  var LStart := LFrom.Col;
  var LLength := if LTo.Line = LFrom.Line then LTo.Col - LFrom.Col else MaxInt;
  if ImeReconverts(AMsg, LineStr(LFrom.Line), LStart, LLength) then
  begin
    LFrom.Col := LStart;
    LTo.Line := LFrom.Line;
    LTo.Col := LStart + LLength;
    SelectRange(PosToTextOffset(LFrom), PosToTextOffset(LTo));
  end;
end;

procedure TCustomMemo.WMImeChar(var AMsg: TMessage);
begin
  // 확정 문자는 GCS_RESULTSTR 에서 이미 삽입 → WM_CHAR 중복 삽입 방지를 위해 소거
  AMsg.Result := 0;
end;

// ---- Task 5: 호환 shim (WndProc) ----

/// <summary>
///   소비처의 raw EM_* 메시지를 자체 스크롤/레이아웃 API 로 변환합니다.
///   EM_LINESCROLL, EM_SCROLLCARET, EM_GETLINECOUNT 를 흡수하고 나머지는 inherited 에 위임합니다.
/// </summary>
{ 마지막 자리다 — 자손이 선언한 message 메서드가 먼저이고, 거기서 inherited 로 넘긴 것이 여기로 온다 }
procedure TCustomMemo.DefaultHandler(var AMessage);
begin
  if not HandleEditMessage(Self, TMessage(AMessage)) then
    inherited DefaultHandler(AMessage);
end;

{ 끝에 줄바꿈을 붙이지 않는다 — Lines.Text 와 다른 점이고, Win32 에디트·VCL 의 Text 와 같다. }
function TCustomMemo.MessageText: string;
begin
  Result := '';
  if FLines.Count = 0 then
    Exit;
  var LSB := TStringBuilder.Create;
  try
    LSB.Append(FLines[0]);
    for var I := 1 to FLines.Count - 1 do
      LSB.Append(#13#10).Append(FLines[I]);
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

procedure TCustomMemo.SetMessageText(const AValue: string);
begin
  if MessageText = AValue then
    Exit;
  SetText(AValue);
  FModified := False;
end;

procedure TCustomMemo.SelectRange(AStart, AEnd: Integer);
begin
  FCaret := ClampPos(TextOffsetToPos(AEnd));
  FSelAnchor := ClampPos(TextOffsetToPos(AStart));
  if (FSelAnchor.Line = FCaret.Line) and (FSelAnchor.Col = FCaret.Col) then
    FSelAnchor.Line := -1;
  FCaretOn := True;
  FTypingRun := False;
  FDesiredX := -1;
  Invalidate;
end;

{ 읽기 전용은 사람의 입력만 막는다 — 프로그램은 SelText·EM_REPLACESEL 로 바꿀 수 있다(Win32 와 같다). }
procedure TCustomMemo.ReplaceSelection(const AText: string);
begin
  var LOuter := FByProgram;
  FByProgram := True;
  try
    { 앞서 친 글자와 한 단계로 합쳐지지 않게 }
    FTypingRun := False;
    if AText = '' then
      DeleteSelection
    else
      InsertText(AText);
    FTypingRun := False;
  finally
    FByProgram := LOuter;
  end;
end;

procedure TCustomMemo.ClearSelection;
begin
  DeleteSelection;
end;

function TCustomMemo.IsLocked: Boolean;
begin
  Result := FReadOnly and not FByProgram;
end;

procedure TCustomMemo.ClearUndo;
begin
  FUndo.Clear;
  FRedo.Clear;
  FTypingRun := False;
end;

{ 여러 줄에는 가리는 글자가 없다. }
function TCustomMemo.GetPasswordChar: Char;
begin
  Result := #0;
end;

procedure TCustomMemo.SetPasswordChar(AValue: Char);
begin
end;

procedure TCustomMemo.SetLeftMargin(AValue: Integer);
begin
  if FLeftMargin <> AValue then
  begin
    FLeftMargin := AValue;
    RebuildLayout;
    Invalidate;
  end;
end;

procedure TCustomMemo.SetRightMargin(AValue: Integer);
begin
  if FRightMargin <> AValue then
  begin
    FRightMargin := AValue;
    RebuildLayout;
    Invalidate;
  end;
end;

procedure TCustomMemo.SetContentPadding(const AValue: TPadding);
begin
  FContentPadding.Assign(AValue);
end;

procedure TCustomMemo.ContentPaddingChanged(ASender: TObject);
begin
  RebuildLayout;
  Invalidate;
end;

procedure TCustomMemo.SetHideSelection(AValue: Boolean);
begin
  if FHideSelection <> AValue then
  begin
    FHideSelection := AValue;
    Invalidate;
  end;
end;

function TCustomMemo.GetModified: Boolean;
begin
  Result := FModified;
end;

procedure TCustomMemo.SetModified(AValue: Boolean);
begin
  FModified := AValue;
end;

function TCustomMemo.GetMaxLength: Integer;
begin
  Result := FMaxLength;
end;

procedure TCustomMemo.SetMaxLength(AValue: Integer);
begin
  FMaxLength := AValue;
end;

function TCustomMemo.GetTextHint: string;
begin
  Result := FPlaceholder;
end;

procedure TCustomMemo.SetTextHint(const AValue: string);
begin
  SetPlaceholder(AValue);
end;

function TCustomMemo.GetMargins: TPoint;
begin
  Result := Point(MulDiv(FLeftMargin, CurrentPPI, 96), MulDiv(FRightMargin, CurrentPPI, 96));
end;

procedure TCustomMemo.SetMargins(ALeft, ARight: Integer);
begin
  LeftMargin := MulDiv(ALeft, 96, CurrentPPI);
  RightMargin := MulDiv(ARight, 96, CurrentPPI);
end;

function TCustomMemo.GetSelTextBuf(ABuffer: PChar; ABufSize: Integer): Integer;
begin
  if ABufSize <= 0 then
    Exit(0);
  var LChosen := Copy(SelText, 1, ABufSize - 1);
  Result := Length(LChosen);
  if Result > 0 then
    Move(PChar(LChosen)^, ABuffer^, Result * SizeOf(Char));
  ABuffer[Result] := #0;
end;

procedure TCustomMemo.SetSelTextBuf(ABuffer: PChar);
begin
  ReplaceSelection(string(ABuffer));
end;

function TCustomMemo.IsMultiLine: Boolean;
begin
  Result := True;
end;

function TCustomMemo.RowStart(ARow: Integer): Integer;
begin
  if (ARow < 0) or (ARow >= FRows.Count) then
    Exit(0);
  Result := PosToTextOffset(MakePos(FRows[ARow].Line, FRows[ARow].StartCol));
end;

function TCustomMemo.RowLength(ARow: Integer): Integer;
begin
  Result := if (ARow < 0) or (ARow >= FRows.Count) then 0 else FRows[ARow].Len;
end;

function TCustomMemo.RowText(ARow: Integer): string;
begin
  Result := if (ARow < 0) or (ARow >= FRows.Count) then ''
    else Copy(LineStr(FRows[ARow].Line), FRows[ARow].StartCol + 1, FRows[ARow].Len);
end;

{ 접힌 줄의 경계에 있는 자리는 뒤 행의 처음이다(Win32 와 같다) — 캐럿을 그릴 때(CaretToRow)는 앞 행의 끝으로 본다. }
function TCustomMemo.RowOfOffset(AOffset: Integer): Integer;
begin
  Result := CaretToRow(ClampPos(TextOffsetToPos(AOffset)));
  while (Result + 1 < FRows.Count) and (FRows[Result + 1].Line = FRows[Result].Line) and
    (RowStart(Result + 1) <= AOffset) do
    Inc(Result);
  { CR 과 LF 사이는 그 줄바꿈이 끝내는 행이다 }
  if (Result > 0) and (AOffset >= 0) and (RowStart(Result) > AOffset) then
    Dec(Result);
end;

function TCustomMemo.FirstVisible: Integer;
begin
  Result := ScrollTop div LineHeight;
end;

procedure TCustomMemo.ScrollRows(AColumns, ARows: Integer);
begin
  if ARows <> 0 then
    ScrollTop := ScrollTop + ARows * LineHeight;
  if AColumns <> 0 then
  begin
    InitD2D;
    ScrollLeft := ScrollLeft + AColumns * LineWidth('x');
  end;
  Invalidate;
end;

function TCustomMemo.RowsInView: Integer;
begin
  Result := Max(1, ScrollViewportRect.Height div LineHeight);
end;

procedure TCustomMemo.ScrollCaretIntoView;
begin
  EnsureCaretVisible;
  Invalidate;
end;

function TCustomMemo.OffsetToPoint(AOffset: Integer): TPoint;
begin
  InitD2D;
  Result := CaretToPixel(ClampPos(TextOffsetToPos(AOffset)));
end;

function TCustomMemo.PointToOffset(const APoint: TPoint): Integer;
begin
  InitD2D;
  Result := PosToTextOffset(PixelToCaret(APoint.X, APoint.Y));
end;

function TCustomMemo.TextArea: TRect;
begin
  Result := ScrollViewportRect;
end;

function TCustomMemo.UIARole: TUIARole;
begin
  Result := urEdit;
end;

function TCustomMemo.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomMemo.UIAValue: string;
begin
  Result := GetText;
end;

function TCustomMemo.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue, upScroll];
end;

function TCustomMemo.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomMemo.UIAInvoke;
begin
  // Invoke 패턴 미지원(Value 로 노출) — 무동작.
end;

function TCustomMemo.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomMemo.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function TCustomMemo.UIAReadOnly: Boolean;
begin
  Result := FReadOnly;
end;

procedure TCustomMemo.UIASetValue(const AValue: string);
begin
  if not FReadOnly then
  begin
    Text := AValue;
  end;
end;

function TCustomMemo.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TCustomMemo.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TCustomMemo.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TCustomMemo.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TCustomMemo.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCustomMemo.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCustomMemo.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TCustomMemo.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TCustomMemo.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCustomMemo.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCustomMemo.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TMemo (IEditTarget)'}
function TCustomMemo.CanCut: Boolean;
begin
  Result := CanCopy and not FReadOnly;
end;

function TCustomMemo.CanCopy: Boolean;
begin
  Result := SelText <> '';
end;

function TCustomMemo.CanPaste: Boolean;
begin
  { 클립보드에 글자가 있는지까지 본다 — 없는데 단추가 켜져 있으면 눌러도 아무 일이 없다. }
  Result := not FReadOnly and Clipboard.HasFormat(CF_UNICODETEXT);
end;

function TCustomMemo.CanDelete: Boolean;
begin
  Result := (SelText <> '') and not FReadOnly;
end;

function TCustomMemo.CanSelectAll: Boolean;
begin
  Result := Text <> '';
end;

procedure TCustomMemo.EditCut;
begin
  CutToClipboard;
end;

procedure TCustomMemo.EditCopy;
begin
  CopyToClipboard;
end;

procedure TCustomMemo.EditPaste;
begin
  PasteFromClipboard;
end;

procedure TCustomMemo.EditDelete;
begin
  DeleteSelection;
end;

procedure TCustomMemo.EditSelectAll;
begin
  SelectAll;
end;
{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TMemo]);

end.
