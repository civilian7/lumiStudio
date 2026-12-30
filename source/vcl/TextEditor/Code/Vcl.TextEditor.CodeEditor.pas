unit Vcl.TextEditor.CodeEditor;

{$I Vcl.TextEditor.Defines.inc}

(*
  TextEditor.SCCodeEditor — TCodeEditor
  ============================================
  Native implementation of the SCEditor core API based on TTextEditor.
  Demonstrates natively replacing the TCustomEditor editor-core of Monaco (SCEditor).

  Coordinate mapping rules (important)
  ---------------------
  SCEditor/Monaco  →  TTextEditor
  Line   : 1-base  →  Line : 0-base   (editor.Line := monacoLine - 1)
  Column : 1-base  →  Char : 1-base   (editor.Char := monacoCol)
  So when returning GetCursorPosition:
    Result.Line   := TextPosition.Line + 1
    Result.Column := TextPosition.Char

  JS escape hatches: cannot be replaced natively (JS/WebView2 only)
  -----------------------------------------------------------
  The methods below are only for executing Monaco/WebView2 JS and
  are not provided by the TTextEditor-based native implementation:
    • ExecuteScript(const AScript: string)
    • ExecuteScriptSync(const AScript: string): string
    • CallJS(const AFunc: string; const AArgs: array of Variant): Variant
    • Eval(const AExpr: string): Variant
    • SetVar(const AName: string; const AValue: Variant)
*)

{$REGION 'uses'}
interface

uses
  Vcl.EditTarget,
  Vcl.ActionTargets,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,   { TComparer: problem places in line and column order }
  System.IOUtils,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.Menus,
  System.Async,          { IAliveToken: so that worker callbacks do not touch a dead editor }
  Vcl.Bar,
  Vcl.UIAProvider,
  Vcl.TextEditor,
  Vcl.TextEditor.Types,
  Vcl.TextEditor.Lines,
  Vcl.TextEditor.KeyCommands,
  Vcl.TextEditor.Highlighter,
  Vcl.TextEditor.CompletionProposal.Snippets,
  Vcl.TextEditor.MacroRecorder,
  Vcl.TextEditor.Painthelper,
  Vcl.TextEditor.Monarch.Converter,
  Vcl.TextEditor.Find,        { TEditorFindController: state and behavior of find }
  Vcl.TextEditor.FindDialog;  { TEditorFindDialog: the built-in find window }
{$ENDREGION}

var
  /// <summary>
  ///   Folder to look for highlight definitions (<c>&lt;language&gt;.json</c>). If empty, searched automatically.
  /// </summary>
  /// <remarks>
  ///   Warning: <b>automatic search fails in a deployed app</b>: it used to look only at
  ///   <c>..\..\Highlighters</c> and <c>..\..\..\..\Highlighters</c> relative to the executable, and if missing opened
  ///   <b>without highlighting, silently</b>. Those paths happen to fit only when run inside the source tree.
  ///   Now <b><c>Highlighters\</c> next to the executable</b> is looked at first, and if the app put it elsewhere,
  ///   tell it with this variable.
  /// </remarks>
  HighlighterDir: string = '';

type
  /// <summary>Function by which the app separately tells the highlight definition file of a language id (empty string:
/// unknown).</summary>
  THighlighterLookup = reference to function(const ALangId: string): string;

var
  /// <summary>
  ///   Place asked before looking in folders: languages the app registered (highlight definitions of plugins) come from
  ///   here.
  /// </summary>
  HighlighterLookup: THighlighterLookup;

/// <summary>Finds the highlight definition file for a language id.</summary>
/// <param name="ALangId">Language id: file name in the <c>Highlighters</c> folder (without extension).</param>
/// <returns>Full path of the found file. An empty string if none.</returns>
function FindHighlighterFile(const ALangId: string): string;

// ---------------------------------------------------------------------------
// Mirror types (values MUST match SCEditor.Types)
// ---------------------------------------------------------------------------
type
  TEditorPosition = record
    Line: Integer;
    Column: Integer;
  end;

  TEditorRange = record
    StartLine, StartColumn, EndLine, EndColumn: Integer;
  end;

  TEditorMarkerSeverity = (esHint = 1, esInfo = 2, esWarning = 4, esError = 8);

  /// <summary>An edit that fixes one problem: replaces a range with new text (quick fix).</summary>
  TEditorMarkerFix = record
    /// <summary>Name shown in the menu ('IS NULL 로 바꾸기').</summary>
    Title: string;
    /// <summary>Range to replace. Lines and columns both from 1, <b>the end column is not included</b>. If start and end
/// are the same, it is an insertion.</summary>
    Range: TEditorRange;
    NewText: string;
  end;

  /// <summary>Line mark in the gutter mark column: override mark (up: overrides the ancestor's, down: a descendant
/// overrides).</summary>
  TEditorLineGlyph = record
    /// <summary>Line (from 0).</summary>
    Line: Integer;
    Overrides, Overridden: Boolean;
    /// <summary>Text shown when resting over the mark.</summary>
    Hint: string;
  end;

  TEditorRunMarkKind = (rmNotRun, rmRunning, rmPassed, rmFailed, rmSkipped);

  /// <summary>Run mark in the right half of the gutter mark column: a runnable line (test) and its last result.</summary>
  TEditorRunMark = record
    /// <summary>Line (from 0).</summary>
    Line: Integer;
    Kind: TEditorRunMarkKind;
    /// <summary>A result from before the text was edited: drawn faintly.</summary>
    IsOld: Boolean;
    Hint: string;
  end;

  /// <summary>Result text attached at the line end (the two values of a failed check). On a line with problem mark text,
/// that one wins.</summary>
  TEditorLineNote = record
    /// <summary>Line (from 0).</summary>
    Line: Integer;
    Text: string;
    IsOld: Boolean;
  end;

  /// <summary>Host mark on the scroll bar: line (from 0) and color (breakpoint, execution position, place of a
/// name).</summary>
  TEditorOverviewMark = record
    Line: Integer;
    Color: TColor;
  end;

  TEditorMarker = record
    Range: TEditorRange;
    /// <summary>Ways to fix this problem: if empty, there is no quick fix.</summary>
    Fixes: TArray<TEditorMarkerFix>;
    /// <summary>One sentence giving the reason: what is wrong and why it is a problem.</summary>
    Message: string;
    /// <summary>Short name: only this is used <b>where there is no room</b>, such as the line end display. May be
/// empty.</summary>
    /// <remarks>Warning: the reason it is kept <b>separate</b> from <c>Message</c>: hover has room to show both but the
    ///   line end does not. Putting everything in one field would cut one side.</remarks>
    Title: string;
    Severity: TEditorMarkerSeverity;
    /// <summary>Unused code: draws the text faintly instead of a squiggle.</summary>
    Faded: Boolean;
  end;

  /// <summary>One round of lint: takes text and produces markers.</summary>
  /// <param name="ALines">Lines to check. It is a <b>copy of that moment</b>, so it is safe even if the editor
  /// changes.</param>
  /// <param name="ACancelled">Ask now and then. If True, return right away (the result is discarded).</param>
  /// <returns>Markers to draw. An empty array if none.</returns>
  /// <remarks>
  ///   Warning: <b>called on a worker thread: do not touch VCL.</b> Running all rules on a large document often takes
  ///   tens of ms, and doing it on the main thread between keystrokes <b>makes typing lag</b>.
  ///   Look only at <paramref name="ALines"/> and do not read the editor, form or global state.
  ///   <para>Warning: <b>rules are not written here.</b> This hook is <b>the whole of the base</b>, and what counts as
  ///   a problem differs per editor: the markdown editor plugs in markdown rules and the code editor the rules of its
  ///   language. When there are many rules with names and settings, raise one layer to <c>ILinter</c> of
  ///   <c>TextEditor.SCLint</c> (that side knows this side).</para>
  /// </remarks>
  TLintProc = reference to function(const ALines: TArray<string>;
    const ACancelled: TFunc<Boolean>): TArray<TEditorMarker>;

  /// <summary>One round of completion candidates: looks at the position and builds the list.</summary>
  /// <param name="AParams">List and options the popup will use. Put items in and adjust options.</param>
  /// <remarks>
  ///   Warning: <b>it had to be an anonymous method.</b> The core's <c>OnCompletionProposalExecute</c> is
  ///   <c>of object</c> so a closure cannot be attached, but the provider layer must <b>capture interfaces</b> to keep
  ///   their lifetime (the same circumstance as <see cref="TLintProc"/>).
  ///   <para>Warning: <b>rules are not written here.</b> This hook is the whole of the base, and what to offer differs
  ///   per editor. Position judgment and grouping providers are raised one layer by <c>TextEditor.SCComplete</c> (that
  ///   side knows this side: reversing the order makes the units circular).</para>
  ///   <para>Warning: <b>main thread, synchronous</b>: the popup draws this list right away.</para>
  /// </remarks>
  TCompleteProc = reference to procedure(var AParams: TCompletionProposalParams);

  TEditorCompletionKind = (
    eckMethod    = 0,
    eckFunction  = 1,
    eckField     = 3,
    eckVariable  = 4,
    eckClass     = 5,
    eckInterface = 7,
    eckModule    = 8,
    eckProperty  = 9,
    eckKeyword   = 13,
    eckSnippet   = 14,
    eckText      = 18,
    eckValue     = 19,
    eckEnum      = 15,
    eckFolder    = 23,
    eckReference = 17,
    eckOperator  = 11
  );

  TEditorCompletionItem = record
    Caption, Detail, InsertText: string;
    Kind: TEditorCompletionKind;
    SortText: string;
    IsSnippet: Boolean;
  end;

  TEditorTheme = (etDark, etLight, etHighContrast);

  IEditor = interface
    ['{7A3F2C91-8D5E-4B6A-92F4-0C1D2E3F4A5B}']
    function  GetText: string;
    procedure SetText(const AValue: string);
    function  GetSelectedText: string;
    function  GetReady: Boolean;
    procedure InsertText(const AText: string);
    procedure FocusEditor;
    property  Text: string read GetText write SetText;
    property  Ready: Boolean read GetReady;
  end;

  // -------------------------------------------------------------------------
  // Decoration record
  // -------------------------------------------------------------------------
  TDecoration = record
    StartLine, StartColumn, EndLine, EndColumn: Integer;
    ClassName: string;
  end;

  // -------------------------------------------------------------------------
  // Cursor-change callback (Monaco-style coords: 1-based line, 1-based col)
  // -------------------------------------------------------------------------
  TEditorCursorChangeEvent = procedure(const ASender: TObject;
    const ALine, AColumn: Integer) of object;

  // -------------------------------------------------------------------------
  // Context-menu customization callback
  // -------------------------------------------------------------------------
  /// <summary>
  ///   Callback to customize the built-in context menu. Called right before the menu is shown, after the default items
  ///   have been filled in (when <see cref="TCodeEditor.IncludeDefaultItems"/>=True).
  /// </summary>
  /// <param name="AMenu">The themed popup menu about to be shown. Items can be added or removed.</param>
  /// <param name="ACaret">Screen coordinates where the menu will be shown (right-click point, or below the caret for a
  /// keyboard call).</param>
  /// <param name="AHandled">Set to True to skip the built-in display (the consumer handles it).</param>
  /// <remarks>
  ///   • Adding items to AMenu appends them to the default menu (addition).
  ///   • Calling AMenu.Clear and then adding items replaces it completely (the theme stays).
  ///   • Called on every display, so items can be composed dynamically according to state.
  /// </remarks>
  TEditorContextMenuEvent = reference to procedure(ASender: TObject;
    AMenu: TPopupMenu; const ACaret: TPoint; var AHandled: Boolean);

  /// <summary>Asks for the text to show at the place where the mouse rests (hover).</summary>
  /// <param name="ASender">Editor.</param>
  /// <param name="APosition">Text coordinate where the mouse rests (<b>0-based</b>).</param>
  /// <param name="AProbe">If True, asks <b>only whether there is something to show</b>: comes every time the mouse
  ///   moves. Returning any non-empty text means "yes", and do not do expensive work (file reads). If False, asks for
  ///   the text to actually show.</param>
  /// <param name="AInfo">Text to show. If left empty, nothing is shown. If it starts with <c>&lt;html&gt;</c>,
  /// formatting (<c>&lt;b&gt;</c>, <c>&lt;br&gt;</c>…) is read.</param>
  TEditorHoverEvent = procedure(ASender: TObject; const APosition: TTextEditorTextPosition;
    AProbe: Boolean; var AInfo: string) of object;

  /// <summary>Category of one changed-line mark in the margin: the result of comparing a base version (such as the last
/// commit) with the current text.</summary>
  TLineChangeKind = (
    lckAdded,
    lckModified,
    lckDeleted
  );

  /// <summary>One changed-line mark in the margin (the gutter color bar of VS Code).</summary>
  TLineChange = record
    Kind: TLineChangeKind;
    /// <summary>First line (0-based). If deleted, the deleted lines were <b>before this line</b>: equal to the line count
/// means after the end.</summary>
    Line: Integer;
    /// <summary>Number of lines covered. If deleted, the number of deleted lines (the mark is one place between
/// lines).</summary>
    Count: Integer;
  end;

  TLineChanges = TArray<TLineChange>;

  /// <summary>A changed-line mark was pressed.</summary>
  /// <param name="AIndex">Order in <c>LineChanges</c>.</param>
  /// <param name="AScreenPoint">Pressed screen coordinates: where to show a menu.</param>
  TLineChangeClickEvent = procedure(ASender: TObject; AIndex: Integer; const AScreenPoint: TPoint) of object;
  /// <summary>A line mark was pressed: lines are from 0.</summary>
  TLineGlyphClickEvent = procedure(ASender: TObject; ALine: Integer; const AScreenPoint: TPoint) of object;

  /// <summary>The mouse rested over a changed-line mark: asks for text to show (if left empty, nothing is
/// shown).</summary>
  TLineChangeHintEvent = procedure(ASender: TObject; AIndex: Integer; var AHint: string) of object;

  /// <summary>Asks for text to attach faintly at the line end: called only when there is no problem mark (lint) on that
/// line.</summary>
  /// <param name="ALine">Line (0-based).</param>
  /// <param name="AText">Text to attach. If empty, nothing is attached.</param>
  TLineEndTextEvent = procedure(ASender: TObject; ALine: Integer; var AText: string) of object;

  /// <summary>The text attached with <see cref="TLineEndTextEvent"/> was pressed.</summary>
  /// <param name="ALine">Line (0-based).</param>
  TLineEndClickEvent = procedure(ASender: TObject; ALine: Integer) of object;

  // =========================================================================
  //  TCodeEditor
  // =========================================================================
  // IThemeObserver is already implemented by TCustomControl (ancestor of TCustomTextEditor), so
  // it is not listed again here: ThemeChanged is redefined with override.

  /// <summary>
  ///   Native implementation of the SCEditor core API based on TTextEditor.
  ///   Aims to be a drop-in replacement for the editor-core of Monaco (TCustomEditor).
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TCodeEditor = class(TTextEditor, IEditor, IAccessibleControl, IViewTarget, IFindTarget, IEditTarget, IUndoTarget)
  strict private
    { ── Sharing highlight definitions (opt-in) ──
      Warning: building one definition is costly. If there are several editors using the same language, <b>the very same
        thing</b> is rebuilt that many times.
      Warning: <c>FDefOwners</c> <b>owns</b> the definition. It must not be left unowned:
        <c>Highlighter.Clear</c> calls <c>FEditor.ClearMatchingPair</c>, so if the owner dies first, a dead editor is
        touched at shutdown. }
    class var FShareDefs: Boolean;
    class var FDefOwners: TObjectDictionary<string, TCodeEditor>;
  strict private
    { whether this instance is a <b>hidden editor that owns a definition</b>: that one does not borrow from the cache.
      Warning: declare it <b>after <u>closing</u> the <c>class var</c> section</b>. If written right after it, this too
        <b>becomes a class variable</b>, because <c>class var</c> continues until the next visibility specifier. Then the
        moment one hidden owner sets it to True, <b>all editors become owners</b> and nobody borrows. }
    FIsDefOwner: Boolean;

    class destructor Destroy;
    class function SharedHighlighter(const APath: string): TTextEditorHighlighter; static;
  private
    { ── Last edited place ──
      Warning: <b>it is the most frequent move in a long text</b>: going up to read and coming back to "where I was
        writing". Finding it again by scrolling means counting with your eyes how far you had written. }
    FLastEditPos: TTextEditorTextPosition;
    FHasLastEdit: Boolean;
    /// <summary>Place <b>before leaving</b> for the last edit place: pressing once more returns here.</summary>
    FReturnPos: TTextEditorTextPosition;
    FHasReturn: Boolean;

    // --- marker storage ---
    FMarkers: TDictionary<Integer, TList<TEditorMarker>>;
    /// <summary>Line (0-based) the scroll bar mark tooltip points to now. -1 if none.</summary>
    /// <remarks>Warning: held <b>so as not to rebuild over the same mark</b>. Without this value, every time the mouse
    ///   moves 1px, <c>Hint</c> is assigned again and <c>CancelHint</c> called, so the tooltip <b>repeatedly disappears
    ///   as soon as it appears</b>.</remarks>
    FOverviewHintLine: Integer;

    // --- lint ---
    FOnLint: TLintProc;
    /// <summary>Whether to run lint. If there is no hook, nothing happens regardless of this value.</summary>
    FLintEnabled: Boolean;
    /// <summary>Generation of the check running now. It goes up every time a new check is queued.</summary>
    /// <remarks>
    ///   Warning: <b>both cancel and discarding late results are done with this one number.</b> A worker holds the
    ///   generation at start and compares it with the current generation every time: if different, it is looking at
    ///   <b>old text</b>. As typing continues, a new check is queued every 400ms, so without this device <b>an earlier
    ///   result arrives late and overwrites the new one</b> (in a document with fewer lines, underlines remain on wrong
    ///   lines).
    /// </remarks>
    FLintGeneration: Integer;
    /// <summary>Mark that blocks worker callbacks arriving after destruction.</summary>
    /// <remarks>Warning: <c>TThread.RemoveQueuedEvents(nil)</c> removes nothing: the answer is not "so that it does not
    ///   run" but <b>"so that even if it runs it touches nothing"</b> (CLAUDE.md).</remarks>
    FLintAlive: IAliveToken;
    /// <summary>Whether to draw problem marks in the gutter.</summary>
    FGutterIssueIcons: Boolean;
    FIssueInlineMessage: Boolean;
    FOnIssuesChanged: TNotifyEvent;

    // --- changed-line marks ---
    FLineChanges: TLineChanges;
    /// <summary>Line (0-based) → order of the added/modified mark covering that line (-1 if none). Kept so that the list is
/// not scanned for every row when drawing.</summary>
    FLineChangeOf: TArray<Integer>;
    /// <summary>Line (0-based, up to the line count) → order of the deleted mark before that line (-1 if none).</summary>
    FLineDeletedOf: TArray<Integer>;
    /// <summary>Horizontal position of the bar: decided when drawing and read by hit testing (because the gutter width is
/// a private value of the core).</summary>
    FLineChangeBarLeft: Integer;
    FLineChangeBarRight: Integer;
    /// <summary>The mark the tooltip points to now (-1 = none): so that the tooltip is not rebuilt over the same
/// mark.</summary>
    FLineChangeHintIndex: Integer;
    FOnLineChangeClick: TLineChangeClickEvent;
    FOnLineChangeHint: TLineChangeHintEvent;

    // --- host line end text ---
    /// <summary>The line the host text was last given for (0-based, -1 = none) and where that text was drawn.</summary>
    FLineEndHostLine: Integer;
    FLineEndHitLine: Integer;
    FLineEndHitRect: TRect;
    FOnLineEndClick: TLineEndClickEvent;
    { gutter light bulb: if the caret line has a quick fix, drawn in the mark column (the place to press), and pressing it
  notifies }
    FOnLightBulbClick: TNotifyEvent;
    FBulbLine: Integer;
    FBulbRect: TRect;
    FQuickFixHint: string;
    FOnLineEndText: TLineEndTextEvent;
    { line marks: the marks, the horizontal position of the drawn column (read by hit testing), the line the tooltip points
  to (-1 = none) }
    FLineGlyphs: TArray<TEditorLineGlyph>;
    FOverviewMarks: TArray<TEditorOverviewMark>;
    FGlyphLeft, FGlyphRight: Integer;
    FGlyphHintLine: Integer;
    FOnLineGlyphClick: TLineGlyphClickEvent;

    { run marks and result texts at line end: in line order. The drawn column and text position, the line the tooltip
  points to (-1 = none) }
    FRunMarks: TArray<TEditorRunMark>;
    FLineNotes: TArray<TEditorLineNote>;
    FLineNoteRects: TArray<TRect>;
    FRunMarkLeft, FRunMarkRight: Integer;
    FRunHintLine: Integer;
    FPaintedNote: Integer;
    FOnRunMarkClick: TLineGlyphClickEvent;
    FOnLineNoteClick: TLineEndClickEvent;

    // --- auto completion ---
    FOnComplete: TCompleteProc;

    // --- find ---
    /// <summary>State and behavior of find. Created on first use.</summary>
    FFindController: TEditorFindController;
    /// <summary>Built-in find window. Created when first shown and kept alive when closed (the search term
/// stays).</summary>
    FFindDialog: TEditorFindDialog;
    /// <summary>What kind of window to create.</summary>
    FFindDialogClass: TEditorFindDialogClass;

    // --- decoration storage ---
    FDecorations: TDictionary<Integer, TDecoration>;
    FNextDecoId: Integer;

    // --- link (Ctrl+hover) underline highlight: only one range is kept ---
    FLinkLine: Integer;       // 0-based line, -1 = none
    FLinkStartChar: Integer;  // 1-based start (inclusive)
    FLinkEndChar: Integer;    // 1-based end (exclusive)

    // --- pretty comment (special comment color highlighting) ---
    FPrettyComments: Boolean;

    // --- keyboard macro record/playback ---
    FMacro: TTextEditorMacroRecorder;

    // --- ready flag ---
    FReady: Boolean;

    // --- built-in context menu ---
    FInternalPopup: TPopupMenu;
    FUseInternalPopupMenu: Boolean;
    FIncludeDefaultItems: Boolean;

    // --- published events ---
    FOnReady: TNotifyEvent;
    FOnCursorChange: TEditorCursorChangeEvent;
    FOnContextMenu: TEditorContextMenuEvent;

    // --- original event slots (chain) ---
    FOnColorsRebuilt: TNotifyEvent;
    FOnHoverInfo: TEditorHoverEvent;
    FOrigOnCustomTokenAttribute: TTextEditorCustomTokenAttributeEvent;
    FOrigOnCustomLineColors: TTextEditorCustomLineColorsEvent;
    FOrigOnCaretChanged: TTextEditorCaretChangedEvent;

    // internal handlers
    procedure HandleCustomTokenAttribute(const ASender: TObject; const AText: string;
      const ALine: Integer; const AChar: Integer;
      var AForegroundColor: TColor; var ABackgroundColor: TColor;
      var AStyles: TFontStyles;
      var AUnderline: TTextEditorUnderline; var AUnderlineColor: TColor);

    /// <summary>Finds an included highlight definition (<c>"File"</c>) by name and opens it as a stream.</summary>
    /// <remarks>Warning: found by the same rule as <see cref="FindHighlighterFile"/>: if not found, leaves
    ///   <c>nil</c> so that the importer skips only that include (the body stays alive).</remarks>
    procedure HandleCreateHighlighterStream(const ASender: TObject; const AName: string;
      var AStream: TStream);
    procedure HandleCustomLineColors(const ASender: TObject; const ALine: Integer;
      var AUseColors: Boolean; var AForeground: TColor; var ABackground: TColor);

    procedure HandleCaretChanged(const ASender: TObject; const X, Y, AOffset: Integer);

    function ClassNameToColor(const AClassName: string): TColor;
    /// <summary>Queues one round of lint: copies the lines, sends them to a worker and only receives and places the
/// result.</summary>
    function  GetFindController: TEditorFindController;
    procedure RunLint;
    /// <summary>Places that have markers (1-based), in line and column order.</summary>
    function  IssuePositions: TArray<TEditorPosition>;
    procedure SetGutterIssueIcons(const AValue: Boolean);
    procedure SetIssueInlineMessage(const AValue: Boolean);
    /// <summary>Problem text of the caret line (line end). An empty string if none.</summary>
    function  IssueLineEndText(const ALine: Integer; var AColor: TColor; var ABackColor: TColor): string;
    procedure SetLineChanges(const AValue: TLineChanges);
    /// <summary>Fits the changed-line tooltip to the current position. False if not over a mark (leaves it to other
/// tooltips).</summary>
    function  UpdateLineChangeHint(const X, Y: Integer): Boolean;

    // pretty comment: detects the line comment marker prefix and applies color and style (True if applied).
    function ApplyPrettyComment(const AComment: string; var AForeground: TColor;
      var AStyles: TFontStyles): Boolean;
    // Returns the 0-based position of '//' (start of line comment) outside strings in a line. -1 if none.
    function FindLineCommentStart(const ALineText: string): Integer;


    // built-in context menu: fill in the default edit items + show
    procedure BuildDefaultContextItems(AMenu: TPopupMenu);
    procedure ShowInternalContextMenu(const AScreenX, AScreenY: Integer);

    // IInterface (no-ref for VCL component)
    function  _AddRef: Integer; stdcall;
    function  _Release: Integer; stdcall;
  strict private
    { The sub-setting groups right after creation (borders, folding, completion …) captured in the form file form, in the order of
  PartOf.
      Warning: values a descendant (TSQLEditor and so on) changed in its constructor are also defaults. The ancestor's
        default specifiers do not know that, so a group equal to this is not written at all: writing it would leave the
        same lines in the .dfm for every newly placed editor. }
    FPartDefaults: array[0..7] of TBytes;
    function  PartOf(const AIndex: Integer): TPersistent;
    function  PartBytes(const APart: TPersistent): TBytes;
    function  IsPartStored(const AIndex: Integer): Boolean;
    function  IsBorderStored: Boolean;
    function  IsCodeFoldingStored: Boolean;
    function  IsCompletionProposalStored: Boolean;
    function  IsLeftMarginStored: Boolean;
    function  IsMatchingPairsStored: Boolean;
    function  IsRightMarginStored: Boolean;
    function  IsSelectionStored: Boolean;
    function  IsTabsStored: Boolean;
    function  GetEditorLines: TTextEditorLines;
    procedure SetEditorLines(const AValue: TTextEditorLines);
    { Paints the theme colors and takes those colors as the default: theme colors are not written to the form file. }
    procedure ApplyThemeColors;
  protected
    /// <summary>400ms after typing stops: lint is queued here.</summary>
    /// <remarks>Warning: the core already has a debounce timer (<c>FLanguageTimer</c>): we do not add another timer.
    ///   With two, the intervals diverge and only one gets turned off.</remarks>
    procedure DoLanguageRescan; override;
    /// <summary>If there is a marker where the mouse stopped, shows its description.</summary>
    /// <remarks>
    ///   Warning: <b>underlining without saying why is not lint.</b> Until now the <c>Message</c> of
    ///   <c>TEditorMarker</c> was only stored and appeared nowhere on screen.
    ///   Warning: found by <b>position</b>, not by word (<c>HoverTextPosition</c>): a marker may be a range unrelated to
    ///     word boundaries (one table row, two blank lines).
    /// </remarks>
    function  GetHoverInfo(const AWord: string): string; override;
    /// <summary>Messages of the markers at that place. An empty string if none.</summary>
    /// <param name="ATextPosition">Text coordinates (<b>0-based</b>).</param>
    /// <returns>If several overlap, joined with line breaks.</returns>
    /// <remarks>Warning: extracted so that hover judges "whether to show" and "what to show" with the <b>same
    /// function</b>.</remarks>
    function  MarkerMessagesAt(const ATextPosition: TTextEditorTextPosition): string;
    /// <summary>Messages of the markers on that line: used by the overview tooltip. An empty string if none.</summary>
    /// <param name="ALine">Line number (<b>0-based</b>: the same as the key of <see cref="FMarkers"/>).</param>
    /// <returns>If several overlap, joined with line breaks. The line number is written at the front.</returns>
    /// <remarks>Warning: the only difference from <see cref="MarkerMessagesAt"/> is that it <b>does not look at
    ///   columns</b>: a scroll bar has no columns.</remarks>
    function  MarkerMessagesForLine(const ALine: Integer): string;
    /// <summary>Whether that place is over a mark of the overview strip: if so, returns its line (0-based).</summary>
    /// <remarks>Warning: <b>does not check the horizontal lane of the mark.</b> A lane is 3px, so accepting only it
    ///   makes hitting too hard: on the bar it is accepted if only the <b>height</b> matches.</remarks>
    function  OverviewMarkerLineAt(const X, Y: Integer; out ALine: Integer): Boolean;
    /// <summary>Fits the overview mark tooltip to the current position.</summary>
    procedure UpdateOverviewHint(const X, Y: Integer);
    function  HasHoverInfoAt(const ATextPosition: TTextEditorTextPosition): Boolean; override;
    function  DoGetLineEndText(const ALine: Integer; var AColor: TColor;
      var ABackColor: TColor): string; override;
    procedure Loaded; override;
    /// <summary>Changes the name: the text is not touched even at design time.</summary>
    /// <remarks>Warning: the ancestor changes the text to the new name at design time if the text equals the name. The
    ///   text is carried in the form file by <see cref="Lines"/>, so leaving it would keep one "SCCodeEditor1" line in every
    ///   newly placed editor.</remarks>
    procedure SetName(const AValue: TComponentName); override;
    /// <summary>The text changed: records the <b>edited place</b> (<see cref="GoToLastEditPosition"/>).</summary>
    procedure DoChange; override;
    // Right click or menu key → built-in themed context menu (when enabled). With an external VCL PopupMenu, the existing behavior stays.
    procedure WMContextMenu(var AMessage: TWMContextMenu); message WM_CONTEXTMENU;

    // pretty comment: D2D painting calls it with the line text for every token. Returns color and style according to
    // the line comment marker (safe for multi-token comments).
    function DoGetPrettyCommentColor(const ALineText: string; const ATokenPos: Integer;
      const ADefault: TColor; var AStyles: TFontStyles; out AApplied: Boolean): TColor; override;

    /// <summary>The <b>worst</b> severity on that line. False if there is no marker.</summary>
    /// <param name="ALine">Line number counted from 1.</param>
    /// <param name="ASeverity">If found, the highest severity on the line.</param>
    /// <returns>True if the line has at least one marker.</returns>
    /// <remarks>
    ///   Warning: only <b>one</b> is drawn in the gutter: with three warnings and one error on a line, what a person
    ///   needs to know is "this line has an error". The underlines and list tell the rest.
    ///   Warning: the reason it is <c>protected</c>: a descendant that wants to change the mark shape must be able to
    ///     override only <c>DoPaintLineGutter</c> and still ask <b>how bad which line is</b>: otherwise code scanning
    ///     the marker dictionary appears once per descendant.
    /// </remarks>
    function  LineWorstSeverity(const ALine: Integer; out ASeverity: TEditorMarkerSeverity): Boolean;
    /// <summary>Draws the problem mark of this line in the gutter mark column.</summary>
    procedure DoPaintLineGutter(const ALine: Integer; const ARect: TRect); override;
    /// <summary>Draws the changed-line bar for each gutter row (<see cref="LineChanges"/>).</summary>
    /// <remarks>
    ///   Warning: <b>the position is the left end of the empty strip between gutter and body (<c>GutterGap</c>)</b>: the
    ///   mark column (bookmarks, problem dots) and the line number and folding columns already have owners. If the empty
    ///   strip is narrower than the bar, it borrows the right end of the folding column.
    ///   Warning: painted on <b>wrapped rows too</b>: if a change on one line showed only on the first row, the rows
    ///   below would read as unchanged.
    /// </remarks>
    procedure DoPaintGutterRow(const ALine: Integer; const ARowRect: TRect; const AIsFirstRow, AIsLastRow: Boolean); override;
    /// <summary>Records where the host text was drawn: to receive presses.</summary>
    procedure DoLineEndTextPainted(const ALine: Integer; const ARect: TRect); override;
    procedure DoLinesShifted(const AIndex, ACount: Integer); override;
    /// <summary>If the press is on a changed-line bar or host line end text, only raises that event and skips the editor's
/// press handling.</summary>
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer); override;
    /// <summary>Marks problem places of the <b>whole document</b> on the overview strip of the vertical scroll
/// bar.</summary>
    /// <remarks>
    ///   Warning: <b>gutter marks alone are not enough.</b> They exist only on <b>visible lines</b>, so an error on the
    ///   five hundredth line of a thousand-line document is known only after scrolling past. The overview strip holds
    ///   the whole document on one scale, so it shows <b>"what is where"</b> at a glance (this is what the VS Code
    ///   overview ruler does).
    ///   Warning: <b>errors are drawn last</b>: when a hint and an error overlap at the same y, <b>the urgent one must
    ///     be on top</b>. Three passes by severity lay hint, warning and error in that order.
    /// </remarks>
    procedure DoPaintScrollBarOverview(const ABarRect, ATrack: TRect); override;
    /// <summary>When the mouse comes over a mark of the overview strip, shows the problems of that line as a
/// tooltip.</summary>
    /// <remarks>
    ///   Warning: <b>a mark is only a colored dot and says nothing by itself.</b> You can see "something red is there",
    ///   but to know what it was you had to <b>scroll to it</b>: the effort the overview was meant to cut remained.
    ///   Warning: <b>uses the same text as the body hover</b> (the same shape as <see cref="MarkerMessagesAt"/>):
    ///   writing the same problem differently in two places leaves no way to know which is right.
    /// </remarks>
    procedure MouseMove(AShift: TShiftState; X, Y: Integer); override;
    /// <summary>Creates the find window: by default created with <see cref="FindDialogClass"/>.</summary>
    /// <param name="AMode">Find only, or find and replace.</param>
    /// <returns>The created window. If it gives <c>nil</c>, <see cref="ShowFindDialog"/> does nothing.</returns>
    /// <remarks>
    ///   Warning: <b>there are two ways to swap it.</b> To change only the <b>look</b> of the window, inherit
    ///   <c>TEditorFindDialog</c> and put it into <see cref="FindDialogClass"/> (one line); to change <b>how it is
    ///   made</b> too (showing a bar instead of a window and so on), override this method.
    ///   Warning: <b>the editor holds the controller</b>: it is passed to the window without transferring ownership. So
    ///     the search term and options remain after closing and reopening the window, and bars and sidebars use the
    ///     same one.
    /// </remarks>
    function CreateFindDialog(AMode: TFindDialogMode): TEditorFindDialog; virtual;
    /// <summary>Asks for completion candidates: fires the event first and calls <see cref="OnComplete"/>.</summary>
    /// <param name="AParams">List and options the popup will use.</param>
    /// <remarks>
    ///   Warning: <b>the order has meaning</b>: the event (designer and old code) comes first and the hook later, so
    ///   attaching a provider layer <b>does not kill apps already using the event</b>. With both, the hook that runs
    ///   later wins, because it overwrites the options.
    /// </remarks>
    procedure DoCompletionProposalExecute(var AParams: TCompletionProposalParams); override;

  public
    constructor Create(AOwner: TComponent); override;
    destructor  Destroy; override;
    /// <summary>Captures the colors and sub-settings the constructor set as the default: after the descendant's
/// constructor has also finished.</summary>
    procedure AfterConstruction; override;

    /// <summary>Brings over the appearance and helpers: besides the core ones, lint (provider and enabled),
    ///   completion provider, hover provider, comment decoration, issue display style, find dialog class and built-in
    ///   right-click menu settings.</summary>
    /// <param name="ASource">Editor to model on. If not <c>TCodeEditor</c>, only the core ones are moved.</param>
    /// <remarks>Lint results (marks), changed-line bar data and decorations are separate per pane and are not moved:
    /// this editor runs lint again by itself.</remarks>
    procedure AssignEditorSettings(const ASource: TCustomTextEditor); override;

    /// <summary>Color of one severity. The wavy underline, gutter icon and overview strip take the color <b>from this one
/// place</b>.</summary>
    /// <param name="ASeverity">Severity to paint.</param>
    /// <returns>Color of that severity (<c>TColor</c>).</returns>
    /// <remarks>
    ///   Warning: <b>two copies diverge someday</b>: if the underline is red but the gutter orange, the user reads them
    ///   as <b>different things</b>. A descendant that wants to change colors overrides only this.
    ///   <para>Warning: it was <b>raised</b> from <c>protected</c>: a problem list <u>outside</u> the editor must also
    ///   show severity in the same colors, but a non-descendant could not reach it, and <b>a second color table nearly
    ///   appeared in the app</b>. The warning above is exactly the reason.</para>
    /// </remarks>
    function  MarkerSeverityColor(const ASeverity: TEditorMarkerSeverity): TColor; virtual;

    // ---- IEditor implementation (public so callers can use directly) ----
    function  GetText: string;
    procedure SetText(const AValue: string);
    function  GetSelectedText: string;
    function  GetReady: Boolean;
    procedure InsertText(const AText: string);
    procedure FocusEditor;

    // ---- Text ----
    function  GetLineCount: Integer;
    function  GetLineText(const ALineIndex: Integer): string;
    procedure AppendText(const AText: string);
    procedure ReplaceSelection(const AText: string);

    // ---- Navigation ----
    /// <summary>
    ///   SCEditor/Monaco の 1-based line に移動する.
    ///   TTextEditor.GoToLine は 0-base line を受け取るため
    ///   ALine-1 を渡す.
    /// </summary>
    procedure GoToLine(const ALine: Integer); reintroduce;
    /// <summary>Goes to the <b>last edited place</b>. If already there, returns to the <b>place left from</b>.</summary>
    /// <returns>True if moved. False if nothing has been edited.</returns>
    /// <remarks>
    ///   Warning: <b>it is a back-and-forth toggle</b>: going only one way loses "where I was". Going up to read, coming
    ///   back, and going to read again is how this command is used.
    ///   <para>Warning: the document may have shrunk, so the position is <b>clamped</b>: going to a missing line puts
    ///   the caret somewhere odd and subsequent typing goes there.</para>
    ///   <para>Warning: when opening a new document, clear it with <see cref="ClearLastEditPosition"/>: if the previous
    ///   document's position remains, it jumps somewhere odd right after opening.</para>
    /// </remarks>
    function  GoToLastEditPosition: Boolean;
    /// <summary>Clears the remembered edit place: call when loading a new document.</summary>
    procedure ClearLastEditPosition;
    /// <summary>Whether there is an edit place to return to: used to lock the menu.</summary>
    function  HasLastEditPosition: Boolean;
    /// <summary>1-based Monaco line を表示範囲に収める.</summary>
    procedure RevealLine(const ALine: Integer);
    /// <summary>
    ///   Monaco 1-based (sl,sc,el,ec) でセレクション設定.
    ///   TTextEditor: Line=0-base, Char=1-base.
    ///   Mapping: editor.Line := monacoLine-1; editor.Char := monacoCol.
    /// </summary>
    procedure SetSelection(const AStartLine, AStartCol, AEndLine, AEndCol: Integer);
    /// <summary>カーソル位置を Monaco 1-based (Line, Column) で返す.</summary>
    function  GetCursorPosition: TEditorPosition;

    // ---- Edit ----
    procedure UndoEdit;
    procedure RedoEdit;
    procedure FoldAll;
    procedure UnfoldAll;
    /// <summary>
    ///   Toggles the line comment of the current line (or selection). Corresponds to Monaco's
    ///   editor.action.commentLine. Runs the native LineComment key command (TKeyCommands.LineComment) with the
    ///   CommandProcessor.
    /// </summary>
    procedure ToggleLineComment;
    /// <summary>
    ///   Forces the completion (suggestion) popup to show. Corresponds to Monaco's triggerSuggest. The native
    ///   DoExecuteCompletionProposal is strict private and cannot be called directly → injects
    ///   CompletionProposal.ShortCut (default Ctrl+Space) as KeyDown to take the same path.
    /// </summary>
    procedure ShowCompletion;
    /// <summary>テキスト検索. Monaco の findText に相当.</summary>
    procedure FindText(const AText: string);
    /// <summary>Document format (alignment). The editor has no formatter of its own, so it is a <b>no-op</b>.
    ///   A host that needs formatting makes the text with a formatter for the language and applies it with
    ///   <c>SetText</c>.</summary>
    procedure FormatDocument;

    // ---- Appearance ----
    function  GetFontSize: Integer;
    procedure SetFontSize(const ASize: Integer);
    /// <summary>Editors <b>share the same highlight definition</b> (off by default).</summary>
    /// <remarks>
    ///   Warning: <b>whoever turns it on must know what they do: colors are shared too.</b> Colors sit on the definition
    ///   object (<c>Highlighter.Colors.Elements</c>), so turning it on in a screen that gives editors <b>different
    ///   colors</b> merges them into one color. Turn it on only in screens using one theme (such as several document
    ///   tabs).
    ///   <para>Value: building one definition is costly, and sharing avoids rebuilding it per editor.</para>
    ///   <para>Warning: <b>a category whose definition differs by document (YAML) is not shared even when on</b>: it is
    ///   filtered below.</para>
    /// </remarks>
    class property ShareDefinitions: Boolean read FShareDefs write FShareDefs;

    /// <summary>
    ///   Sets the language ID and loads the highlighter.
    ///   Loads it if ..\..\Highlighters\&lt;ALangId&gt;.json exists.
    ///   Ignored if it does not exist.
    /// </summary>
    procedure SetLanguage(const ALangId: string);
    function  GetMinimapVisible: Boolean;
    procedure SetMinimapVisible(const AVisible: Boolean);
    function  GetWordWrapActive: Boolean;
    procedure SetWordWrapActive(const AActive: Boolean);
    function  GetReadOnly: Boolean; reintroduce;
    procedure SetReadOnly(const AValue: Boolean); reintroduce;
    /// <summary>
    ///   Applies a theme.
    ///   Loads the JSON file in the Themes folder with Highlighter.Colors.LoadFromFile (syntax highlighting only).
    ///   If there is no JSON file, falls back to <see cref="ApplyThemeFromSCTheme"/> and applies chrome based on the
    ///   Vcl.Themes global theme tokens instead: guarantees dark and light work properly without JSON.
    /// </summary>
    procedure SetTheme(const ATheme: TEditorTheme);
    /// <summary>
    ///   Fills the editor chrome (<see cref="Colors"/>) with Vcl.Themes (global theme) tokens. It is the Layer 1
    ///   implementation that makes the dark and light themes work by default without a JSON color file.
    ///   Syntax highlight foreground colors (Editor&lt;Type&gt;Foreground) are also driven by <c>Theme('syntax.*')</c>
    ///   tokens (Phase 2 complete): when the palette changes, syntax colors derive along and stay consistent.
    ///   When called: once in the constructor, then again in <see cref="ThemeChanged"/> (global theme change
    ///   notification).
    /// </summary>
    /// <remarks>
    ///   Warning: <b>it is <c>virtual</c>: a descendant <u>overrides it but calls <c>inherited</c> first</u></b>.
    ///   Previously three descendants (<c>SCEditor.Lite</c>, <c>JS</c>, <c>Code</c>) repainted <c>Colors</c> in their
    ///   own <c>ThemeChanged</c> <b>without calling</b> this function, each filling a <b>different subset</b> of what is
    ///   filled here (one left out the folding background, another hard-coded the selection color as <c>$0000E6FF</c>
    ///   and did not follow the theme). Paint everything with <c>inherited</c> and then lay on <b>only what is really
    ///   different</b>.
    /// </remarks>
    procedure ApplyThemeFromSCTheme; virtual;
    /// <summary>Applies the font and size chosen in settings to the editor.</summary>
    /// <param name="ASizePt">Font size (pt). <b>If 0, read from settings</b> (<c>editor.fontSize</c>, px) and converted
    /// to pt.</param>
    /// <remarks>
    ///   Warning: <c>editor.fontSize</c> is <b>px</b> (a value from the Monaco era). The editor's
    ///   <c>Fonts.Text.Size</c> is <b>pt</b>, so using it as is makes it about 1.33 times larger at 96DPI: convert with
    ///   <c>pt = px × 72/96</c>. The three descendants each wrote this conversion too.
    ///
    ///   Warning: <b>whether it is fixed pitch is checked <u>here</u>.</b> The three descendants each read
    ///   <c>TAppConfig.Default 'editor.fontFamily'</c> and wrote a <c>Cascadia Code</c>→<c>Consolas</c> fallback, but
    ///   all three only checked "is it installed" and <b>not whether it is fixed pitch</b>: if <c>Segoe UI</c> was in
    ///   settings it was applied as is, and then a large part of long lines could not be reached even by horizontal
    ///   scrolling (see <see cref="FixedPitchFont"/>).
    ///   Warning: <b>it does not block but falls back</b>: if a variable-pitch font comes, it drops to the fallback font
    ///     and logs it. What the user chose is neither silently discarded nor left broken.
    /// </remarks>
    procedure ApplyEditorFont(const ASizePt: Integer = 0); virtual;
    /// <summary>Reads a highlight definition and its color file as a pair.</summary>
    /// <param name="AName">Definition name (without extension). Does nothing if an empty string.</param>
    /// <returns>True if the definition was read. True even without a color file (the theme takes its place).</returns>
    /// <remarks>
    ///   Warning: reads <c>&lt;data&gt;\editor\highlighters\&lt;name&gt;.json</c> and its <c>colors\</c> counterpart of
    ///   the same name: the three descendants each wrote this assembly.
    ///   Warning: <b>without a color file, it leaves things as they are</b>: erasing what
    ///   <see cref="ApplyThemeFromSCTheme"/> already painted would return the screen to default colors.
    /// </remarks>
    function LoadHighlighter(const AName: string): Boolean; virtual;
    /// <summary>
    ///   Override of the IThemeObserver implementation (inherited from the TCustomControl ancestor).
    ///   Reapplies the chrome immediately when the global theme (Vcl.Themes) changes.
    /// </summary>
    procedure ThemeChanged; override;

    // ---- IAccessibleControl (UI Automation) ----
    // An interface 66 other platform controls already implement, but only the editor lacked it, so automation tools were
    // not shown the document contents or read-only state. The role is urDocument (code document).
    /// <summary>UIA role: <c>urDocument</c>, since it is a code document.</summary>
    function  UIARole: TUIARole;
    /// <summary>UIA Name: the Hint if there is one, otherwise the component Name.</summary>
    function  UIAName: string;
    /// <summary>UIA Value: the whole text being edited.</summary>
    function  UIAValue: string;
    /// <summary>Supported patterns: reading and writing the value, text, scroll.</summary>
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    /// <summary>Whether read-only: exposes the editor's ReadOnly as is.</summary>
    function  UIAReadOnly: Boolean;
    /// <summary>Replaces the whole text through UIA (ignored if read-only).</summary>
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
    function LineGlyphIndex(const ALine: Integer): Integer;
    function LineGlyphAt(const X, Y: Integer): Integer;
    function UpdateGlyphHint(const X, Y: Integer): Boolean;
    procedure SetLineGlyphs(const AGlyphs: TArray<TEditorLineGlyph>);
    function RunMarkIndex(const ALine: Integer): Integer;
    function LineNoteIndex(const ALine: Integer): Integer;
    function LineNoteAt(const X, Y: Integer): Integer;
    function UpdateRunMarkHint(const X, Y: Integer): Boolean;
    procedure PaintRunMark(const AMark: TEditorRunMark; const ARect: TRect);
    procedure SetRunMarks(const AMarks: TArray<TEditorRunMark>);
    procedure SetLineNotes(const ANotes: TArray<TEditorLineNote>);
    procedure SetOverviewMarks(const AMarks: TArray<TEditorOverviewMark>);

    // ---- Markers ----
    procedure SetMarkers(const AMarkers: TArray<TEditorMarker>);
    /// <summary>Collects the quick fixes of the problems covering the caret place.</summary>
    /// <param name="ALine">Line (from 0: <c>TextPosition.Line</c>).</param>
    /// <param name="AChar">Column (from 1: <c>TextPosition.Char</c>). The column right after the problem range is also
    /// accepted (end of the word just typed).</param>
    /// <returns>The fixes. An empty array if none.</returns>
    function  MarkerFixesAt(const ALine, AChar: Integer): TArray<TEditorMarkerFix>;
    /// <summary>Quick fixes of the problems on that line (from 0): columns are not looked at (gutter light
/// bulb).</summary>
    function  LineMarkerFixes(const ALine: Integer): TArray<TEditorMarkerFix>;
    /// <summary>Applies one quick fix: can be undone with one undo.</summary>
    /// <param name="AFix">Fix to apply. Does nothing if the range is outside the document.</param>
    procedure ApplyMarkerFix(const AFix: TEditorMarkerFix);
    procedure ClearMarkers;

    // ---- lint ----
    /// <summary>Queues lint right now (for places that <b>cannot wait</b>, such as saving).</summary>
    /// <remarks>Warning: does not go through the debounce. The check itself still runs on a worker and only the result
    /// comes back.</remarks>
    procedure Lint;
    /// <summary>Clears lint results: when detaching the hook or closing the document.</summary>
    procedure ClearLint;
    /// <summary>Moves the cursor to the next (or previous) problem.</summary>
    /// <param name="AForward">Whether to go forward. If False, backward.</param>
    /// <returns>True if moved. False if there is no problem at all.</returns>
    /// <remarks>
    ///   Warning: <b>wraps around at the end</b>. Pressing once more at the last problem goes to the first: otherwise
    ///   "there are no more" cannot be told apart from "the key does not work".
    ///   Warning: <b>markers at the same place count as one</b>: having to press twice to pass because two rules hit one
    ///     place only confuses the person counting.
    /// </remarks>
    function  GoToNextIssue(AForward: Boolean = True): Boolean;
    /// <summary>Number of problems held now (by marker places).</summary>
    function  IssueCount: Integer;
    /// <summary>Problems held now: in line and column order.</summary>
    /// <remarks>
    ///   Warning: <b>keeps a list panel from collecting them itself.</b> The editor already holds the markers, so
    ///   building another copy outside will one day <b>leave the two out of step</b> (especially when undo changes
    ///   lines). Asking is always right.
    ///   Warning: a marker spanning several lines was registered per line by <c>SetMarkers</c>, so here <b>only those
    ///     standing at the start line</b> are given: otherwise the same problem appears several times in the list.
    /// </remarks>
    function  Issues: TArray<TEditorMarker>;
    /// <summary>One round of lint. If <c>nil</c>, no lint (default).</summary>
    /// <remarks>
    ///   Warning: <b>this is the whole of the base.</b> The editor knows no rules, and what counts as a problem is
    ///   decided by the one plugging in: the markdown editor markdown rules, the code editor the rules of its language.
    ///   Warning: when there are many rules with names and settings, raise one layer with <c>ILinter</c> of
    ///     <c>TextEditor.SCLint</c> and <c>AttachLinter</c>. <b>The editor does not know that unit</b>: the side that
    ///     knows must always be that one so that units do not become circular.
    ///   Warning: <b>called on a worker thread</b>: see <see cref="TLintProc"/> for details.
    /// </remarks>
    property OnLint: TLintProc read FOnLint write FOnLint;
    /// <summary>Shows the find window (creates it the first time).</summary>
    /// <param name="AMode">Whether to show find only, or find and replace.</param>
    /// <param name="AInitialText">Text to prefill in the find field. If empty, the <b>currently selected text</b> is
    /// used.</param>
    /// <remarks>
    ///   Warning: <b>it is modeless</b>: returns right away. The editor holds the window and discards it together.
    ///   Warning: <b>not discarded when closed</b>: reopening must keep the search term and options.
    ///   Warning: being usable in one line is why this method exists: without the app making and wiring the controller
    ///     and window by hand, hooking only this to <c>Ctrl+F</c> gives find.
    /// </remarks>
    procedure ShowFindDialog(AMode: TFindDialogMode = sfmReplace;
      const AInitialText: string = '');
    /// <summary>Whether the view command can be done (IViewTarget).</summary>
    function  CanView(ACommand: TViewCommand): Boolean;
    /// <summary>Performs the view command (IViewTarget).</summary>
    procedure ExecuteView(ACommand: TViewCommand);
    /// <summary>Whether the find command can be done (IFindTarget).</summary>
    function  CanFind(ACommand: TFindCommand): Boolean;
    /// <summary>Performs the find command (IFindTarget).</summary>
    procedure ExecuteFind(ACommand: TFindCommand);
    // IEditTarget and IUndoTarget: so that the standard edit actions (TEditAction) reach this editor too.
    //   Warning: CanUndo, CanRedo and CanPaste are properties of the ancestor, so the contract methods are linked under other names.
    function  IEditTarget.CanPaste = EditCanPaste;
    function  IUndoTarget.CanUndo = EditCanUndo;
    function  IUndoTarget.CanRedo = EditCanRedo;
    /// <summary>True if there is a selection and it is not read-only.</summary>
    function  CanCut: Boolean;
    /// <summary>True if there is a selection.</summary>
    function  CanCopy: Boolean;
    /// <summary>True if not read-only and there is something to paste.</summary>
    function  EditCanPaste: Boolean;
    /// <summary>True if there is a selection and it is not read-only.</summary>
    function  CanDelete: Boolean;
    /// <summary>True if there is text.</summary>
    function  CanSelectAll: Boolean;
    /// <summary>Cuts the selection.</summary>
    procedure EditCut;
    /// <summary>Copies the selection.</summary>
    procedure EditCopy;
    /// <summary>Pastes.</summary>
    procedure EditPaste;
    /// <summary>Deletes the selection.</summary>
    procedure EditDelete;
    /// <summary>Selects all.</summary>
    procedure EditSelectAll;
    /// <summary>True if there is an edit to undo.</summary>
    function  EditCanUndo: Boolean;
    /// <summary>True if there is an edit to redo.</summary>
    function  EditCanRedo: Boolean;
    /// <summary>Undoes the last edit.</summary>
    procedure EditUndo;
    /// <summary>Redoes the undone edit.</summary>
    procedure EditRedo;

    /// <summary>State and behavior of find. Created on first read.</summary>
    /// <remarks>Warning: an app using <b>its own screen</b>, such as a bar or sidebar, uses only this without showing
    /// the window.</remarks>
    property FindController: TEditorFindController read GetFindController;
    /// <summary>What kind of find window to create. The default is the built-in <c>TEditorFindDialog</c>.</summary>
    /// <remarks>
    ///   Warning: <b>must be set <u>before</u> the window is created</b>: a window already made is used as is (since it
    ///   is kept alive when closed). Usually set once right after creating the editor.
    /// </remarks>
    property FindDialogClass: TEditorFindDialogClass read FFindDialogClass write FFindDialogClass;

    /// <summary>Hook that builds completion candidates. If <c>nil</c>, only the editor's default behavior runs.</summary>
    /// <remarks>
    ///   Warning: <b>do not plug it in by hand; use <c>AttachCompletion</c> (<c>TextEditor.SCComplete</c>)</b>: the
    ///   three traps of position judgment and "I build the list" are gathered there in one place.
    ///   Warning: it is <b>the main thread, not a worker</b> (<see cref="TCompleteProc"/>).
    /// </remarks>
    property OnComplete: TCompleteProc read FOnComplete write FOnComplete;
    /// <summary>Whether to run lint. Default True: without a hook nothing happens anyway.</summary>
    property LintEnabled: Boolean read FLintEnabled write FLintEnabled;
    /// <summary>Whether to draw problem marks in the gutter (mark column). Default True.</summary>
    /// <remarks>
    ///   Warning: the underline tells <b>the place</b> and the gutter mark tells <b>the line</b>: the gutter remains
    ///   even when folded or when scrolled horizontally so that the underline is off screen. So both are kept.
    ///   Warning: if the mark column is off (<c>LeftMargin.MarksPanel</c>), nothing is drawn regardless of this value:
    ///     there is no place to draw.
    /// </remarks>
    property GutterIssueIcons: Boolean read FGutterIssueIcons write SetGutterIssueIcons;
    /// <summary>Shows the problem of the caret line <b>as text at the line end</b> (on by default).</summary>
    /// <remarks>
    ///   Warning: <b>only the caret line</b>: the VS Code Error Lens extension attaches to every line, which suits code
    ///   but makes <b>prose unreadable</b>. Here, only the squiggle shows while reading, and going to the line to fix it
    ///   brings the reason up by itself.
    ///   <para>Warning: the point is that there is no need to hover: hover stays as a secondary means.</para>
    /// </remarks>
    property IssueInlineMessage: Boolean read FIssueInlineMessage write SetIssueInlineMessage;
    /// <summary>The problem list changed: when a check finished or it was cleared.</summary>
    /// <remarks>Warning: list panels and status bars redraw on this. Comes <b>on the main thread</b>.</remarks>
    property OnIssuesChanged: TNotifyEvent read FOnIssuesChanged write FOnIssuesChanged;

    /// <summary>Whether that place is over a changed-line bar: if so, the order in <see cref="LineChanges"/>, otherwise
/// -1.</summary>
    /// <param name="X">Client X.</param>
    /// <param name="Y">Client Y.</param>
    /// <remarks>Warning: the bar is about 3px, so hit testing accepts a wider area. It hits only after having been drawn
    /// at least once (the position is decided when drawing).</remarks>
    function  LineChangeAt(const X, Y: Integer): Integer;
    /// <summary>Changed-line marks in the margin: added (green bar), modified (blue bar), deleted (red wedge between
/// lines).</summary>
    /// <remarks>
    ///   Warning: <b>the value is pushed in</b>: the editor does not recompute by itself when the text changes. The one
    ///   who knows the comparison base (the host) puts it in again after edits. Meanwhile marks with shifted lines may
    ///   be seen briefly.
    ///   Warning: putting an empty array clears.
    /// </remarks>
    property LineChanges: TLineChanges read FLineChanges write SetLineChanges;
    /// <summary>A changed-line bar was pressed. Warning: the editor's press handling (moving the caret) is skipped: show a
/// menu after the press ends.</summary>
    property OnLineChangeClick: TLineChangeClickEvent read FOnLineChangeClick write FOnLineChangeClick;
    /// <summary>Asks for the tooltip text over a changed-line bar.</summary>
    property OnLineChangeHint: TLineChangeHintEvent read FOnLineChangeHint write FOnLineChangeHint;
    /// <summary>The host line end text (<see cref="OnLineEndText"/>) was pressed. Warning: the editor's press handling is
/// skipped.</summary>
    property OnLineEndClick: TLineEndClickEvent read FOnLineEndClick write FOnLineEndClick;
    /// <summary>The gutter light bulb was pressed: if set, the bulb is drawn when the caret line has a quick fix.</summary>
    property OnLightBulbClick: TNotifyEvent read FOnLightBulbClick write FOnLightBulbClick;
    /// <summary>Quick fix hint at the end of the problem tooltip: if empty, the default (SQuickFixHint). Write the host's
/// shortcut.</summary>
    property QuickFixHint: string read FQuickFixHint write FQuickFixHint;
    /// <summary>Line marks in the gutter mark column (override marks). On a line with a problem dot, the dot wins. An
/// empty array clears.</summary>
    property LineGlyphs: TArray<TEditorLineGlyph> read FLineGlyphs write SetLineGlyphs;
    /// <summary>Host marks to put on the scroll bar (below the problem marks). An empty array clears.</summary>
    property OverviewMarks: TArray<TEditorOverviewMark> read FOverviewMarks write SetOverviewMarks;
    /// <summary>A line mark was pressed. Warning: the editor's press handling is skipped.</summary>
    property OnLineGlyphClick: TLineGlyphClickEvent read FOnLineGlyphClick write FOnLineGlyphClick;
    /// <summary>Run marks (tests): in <b>line order</b>, one per line. In the right half of the mark column, so shown
    ///   together with problem dots, light bulbs and override marks. Moved along when lines increase or decrease. An
    ///   empty array clears.</summary>
    property RunMarks: TArray<TEditorRunMark> read FRunMarks write SetRunMarks;
    /// <summary>A run mark was pressed. Warning: the editor's press handling is skipped.</summary>
    property OnRunMarkClick: TLineGlyphClickEvent read FOnRunMarkClick write FOnRunMarkClick;
    /// <summary>The line (from 0) of the run mark at that place, -1 if none. One covered by a bookmark counts as
/// none.</summary>
    function RunMarkAt(const X, Y: Integer): Integer;
    /// <summary>Result text at line end: in <b>line order</b>, one per line.</summary>
    property LineNotes: TArray<TEditorLineNote> read FLineNotes write SetLineNotes;
    property OnLineNoteClick: TLineEndClickEvent read FOnLineNoteClick write FOnLineNoteClick;
    /// <summary>The text was edited: makes all run marks and result texts old (faint).</summary>
    procedure AgeRunMarks;
    /// <summary>Asks for text to attach faintly at the line end (blame and the like).</summary>
    /// <remarks>
    ///   Warning: <b>the problem display wins</b>: if the line has line end problem text, it is not asked. What needs
    ///   fixing comes first.
    ///   Warning: asked for every line drawn: answer cheaply. For a prose editor, answering only for the caret line is
    ///   recommended (<see cref="IssueInlineMessage"/>).
    /// </remarks>
    property OnLineEndText: TLineEndTextEvent read FOnLineEndText write FOnLineEndText;

    /// <summary>Raised <b>right after the highlight color table is rebuilt</b> because the theme changed.</summary>
    /// <remarks>
    ///   Warning: <b>element colors the host put in are <u>gone</u> at this moment</b>, because
    ///   <c>Highlighter.Colors.AddElements</c> empties the table and puts back <b>only the names it knows</b>. If the
    ///   app filled in elements itself (colors of the document grammar and so on), it <b>must put them in again</b> in
    ///   this event. Otherwise those colors silently disappear the moment the theme changes.
    ///   <para>Warning: repainting in the app's theme hook is not enough: depending on observer order, if that one runs
    ///   <b>first</b> it is erased again right away.</para>
    /// </remarks>
    property OnColorsRebuilt: TNotifyEvent read FOnColorsRebuilt write FOnColorsRebuilt;
    /// <summary>Asks for the text to show where the mouse rests: called only at places without a problem mark
/// (marker).</summary>
    /// <remarks>Warning: comes split into "whether to show" (<c>AProbe = True</c>, every time the mouse moves) and "what
    ///   to show" (<c>False</c>, once when showing): in the former do only a cheap check.</remarks>
    property OnHoverInfo: TEditorHoverEvent read FOnHoverInfo write FOnHoverInfo;
    // ---- Decorations ----
    function  AddDecoration(const AStartLine, AStartCol, AEndLine, AEndCol: Integer;
      const AClassName: string; const AOptionsJson: string = ''): Integer;
    procedure RemoveDecoration(const AId: Integer);
    procedure ClearDecorations;

    // ---- link (Ctrl+hover) underline ----
    /// <summary>
    ///   Shows a hyperlink-style straight underline on the given range (0-based line, 1-based [AStartChar, AEndChar)
    ///   character range). Used to highlight a reference that can be opened with Ctrl+hover (such as a require path).
    ///   Not redrawn for the same range.
    /// </summary>
    procedure SetLinkHighlight(const ALine0, AStartChar, AEndChar: Integer);
    /// <summary>Removes the link underline highlight.</summary>
    procedure ClearLinkHighlight;

    /// <summary>
    ///   Special comment color highlighting ("Better Comments" style). When on, the color varies by the prefix marker of
    ///   a line comment: <c>// !</c> red, <c>// ?</c> blue, <c>// *</c> green,
    ///   <c>// TODO/FIXME/HACK/NOTE/BUG</c> orange, <c>// //</c> (commented-out code) strikethrough + faint.
    ///   Ordinary comments stay as they are. Default False (opt-in).
    /// </summary>
    property PrettyComments: Boolean read FPrettyComments write FPrettyComments;

    // ---- Language registration ----
    /// <summary>
    ///   Monarch JSON を TTextEditor ハイライタ JSON に変換してロードする.
    ///   ConvertMonarch (Phase 1) を利用.
    /// </summary>
    procedure RegisterLanguage(const ALangId, AMonarchJson: string);
    /// <summary>テーマ JSON をロードする. 一時ファイル経由.</summary>
    procedure RegisterTheme(const AId, AJson: string);
    /// <summary>
    ///   スニペット JSON をパースして CompletionProposal.Snippets に追加する.
    ///   VSCode 形式: { "name": { "prefix": "kw", "body": ["line1"] } }
    ///   パース失敗時は無視する.
    /// </summary>
    procedure RegisterSnippets(const ALangId, ASnippetsJson: string);

    // ---- Events ----
    /// <summary>
    ///   ネイティブエディタは生成直後に即 ready となる.
    ///   Loaded/AfterConstruction 後に一度だけ発火するか,
    ///   フォーム側で MarkReady を呼ぶことでも発火できる.
    /// </summary>
    procedure MarkReady;

    property FontSize: Integer read GetFontSize write SetFontSize;
    // ---- Keyboard macro (record / playback): port of the SCEditor macro feature ----
    /// <summary>Stops if recording, otherwise starts recording key actions (toggle).</summary>
    procedure MacroRecordToggle;
    /// <summary>Plays back the recorded key actions.</summary>
    procedure MacroPlay;
    /// <summary>Stops recording or playback.</summary>
    procedure MacroStop;
    /// <summary>Current macro state (msStopped/msRecording/msPlaying/msPaused).</summary>
    function  MacroState: TTextEditorMacroState;
    /// <summary>True if there are no recorded events.</summary>
    function  MacroIsEmpty: Boolean;
    /// <summary>Saves the macro to a file.</summary>
    procedure MacroSaveToFile(const AFileName: string);
    /// <summary>Loads a macro from a file.</summary>
    procedure MacroLoadFromFile(const AFileName: string);
    /// <summary>Saves the macro of a slot (number): macro_slot_N.tmac in the executable folder.</summary>
    procedure MacroSaveSlot(const ASlot: Integer);
    /// <summary>Loads the macro from a slot (number). Ignored if there is no file.</summary>
    procedure MacroLoadSlot(const ASlot: Integer);

    // ---- Bookmarks (toggle and go per slot) ----
    /// <summary>Toggles the bookmark of the given slot (sets or clears at the current position). Delegates to the native
    /// ToggleBookmark(ASlot).</summary>
    procedure ToggleBookmarkSlot(const ASlot: Integer);
    /// <summary>Moves to the bookmark position of the given slot. Delegates to the native GoToBookmark(ASlot).</summary>
    procedure GoToBookmarkSlot(const ASlot: Integer);

    property MinimapVisible: Boolean read GetMinimapVisible write SetMinimapVisible;
    property WordWrapActive: Boolean read GetWordWrapActive write SetWordWrapActive;

    /// <summary>
    ///   Whether to use the built-in themed context menu. When True and no external VCL PopupMenu is assigned, the
    ///   default edit menu (undo, redo, cut, copy, paste, delete, select all) is shown with the platform theme on right click
    ///   or the menu key. Enabled and disabled state of items updates automatically with the editor state.
    ///   Default False (no regression: existing consumers keep using VCL PopupMenu).
    /// </summary>
    property UseInternalPopupMenu: Boolean read FUseInternalPopupMenu write FUseInternalPopupMenu default False;
    /// <summary>
    ///   Whether to include the default edit items when showing the built-in menu. If False, only items added in
    ///   <see cref="OnContextMenu"/> are shown ("only my items" can be composed without calling AMenu.Clear in code).
    ///   Default True.
    /// </summary>
    property IncludeDefaultItems: Boolean read FIncludeDefaultItems write FIncludeDefaultItems default True;
    property OnReady: TNotifyEvent read FOnReady write FOnReady;
    property OnCursorChange: TEditorCursorChangeEvent read FOnCursorChange write FOnCursorChange;
    /// <summary>
    ///   Event to customize the built-in context menu. Called right before the menu is shown (after the default items
    ///   are filled in). Adding items, replacing completely and suppressing are all possible. See
    ///   <see cref="TEditorContextMenuEvent"/>.
    /// </summary>
    property OnContextMenu: TEditorContextMenuEvent read FOnContextMenu write FOnContextMenu;
  published
    /// <summary>Text of the editor: text put in the form designer is carried in the form file.</summary>
    /// <remarks>
    ///   Written in the form file in the same form as <c>TMemo.Lines</c> (<c>Lines.Strings = (...)</c>). Not written if
    ///   empty.
    ///   Warning: assigning moves only the text (the same as <see cref="TCustomTextEditor.Text"/>): line states and
    ///   folding are not moved.
    /// </remarks>
    property Lines: TTextEditorLines read GetEditorLines write SetEditorLines;
    property Border stored IsBorderStored;
    property CodeFolding stored IsCodeFoldingStored;
    property CompletionProposal stored IsCompletionProposalStored;
    property LeftMargin stored IsLeftMarginStored;
    property MatchingPairs stored IsMatchingPairsStored;
    property RightMargin stored IsRightMarginStored;
    property Selection stored IsSelectionStored;
    property Tabs stored IsTabsStored;
  end;

resourcestring
  STextEditorCodeEditorIncludedHighlighterNotFound = '포함 강조 정의를 찾지 못했습니다: %s';
  STextEditorCodeEditorHighlighterNotFound = '강조 정의를 찾지 못했습니다: %s (HighlighterDir 로 폴더를 지정하십시오)';
  STextEditorCodeEditorFontNotMonospaceFormat = '「%s」는 고정폭이 아니라 코드 편집기에 맞지 않습니다 — 「%s」로 바꿉니다.';
  STextEditorCodeEditorHighlighterFileMissing = '강조 정의 파일이 없습니다: %s';
  STextEditorCodeEditorHighlighterReadFailed = '강조 정의를 읽지 못했습니다: %s (%s: %s)';
  STextEditorCodeEditorMarkerMessagesForLine = '<b>%d행</b><br>';
  SQuickFixHint = '빠른 수정: Ctrl+.';

implementation

{$REGION 'uses'}
uses
  System.Math,      { Max · Min — 마지막 편집 자리를 문서 범위 안으로 가둔다 }
  Vcl.WinForms,        { Screen.Fonts — 글꼴이 깔려 있나 }
  Vcl.Color,          { BlendColor — 변경 표시 띠 색을 누그러뜨린다 }
  System.AppInfo,        { TAppInfo.Paths.Resources — data\editor\… }
  System.Json,
  System.JsonHelpers,
  System.Lang,
  System.Log,
  System.Settings,       { editor.fontFamily — 파생 셋이 각자 읽던 자리 }
  Vcl.Themes,
  Vcl.TextEditor.Highlighter.Colors,
  Vcl.ControlEvents;
{$ENDREGION}

// ---------------------------------------------------------------------------
// className → background color mapping
// 簡略マッピング。unknown は light gray.
// ---------------------------------------------------------------------------
function TCodeEditor.ClassNameToColor(const AClassName: string): TColor;
begin
  if SameText(AClassName, 'error-line') then
    Result := $00CCE0FF  // pale red (BGR)
  else
  if SameText(AClassName, 'highlight') then
    Result := $0000FFFF  // yellow
  else
  if SameText(AClassName, 'current-line') then
    Result := $00FFE8CC  // light blue
  else
  // 디버거 줄 강조(델파이 IDE 스타일 — 줄 전체 밴드). 다크/라이트 양쪽에서 읽히는 밴드색.
  if SameText(AClassName, 'breakpoint-line') then
    Result := $001E1E82  // 진한 빨강 밴드 = 브레이크포인트 줄 (RGB 130,30,30)
  else
  if SameText(AClassName, 'exec-line') then
    Result := $00784623  // 파랑 밴드 = 현재 실행 줄 (RGB 35,70,120)
  else
    Result := $00E0E0E0; // light gray
end;

// ---------------------------------------------------------------------------
// IInterface — no-ref for VCL component (owned by parent/owner)
// ---------------------------------------------------------------------------
function TCodeEditor._AddRef: Integer;
begin
  Result := -1;
end;

function TCodeEditor._Release: Integer;
begin
  Result := -1;
end;

// ---------------------------------------------------------------------------
// constructor / destructor
// ---------------------------------------------------------------------------
constructor TCodeEditor.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FMarkers     := TDictionary<Integer, TList<TEditorMarker>>.Create;

  { -1 = 「지금 아무 표식도 가리키지 않는다」. 0 은 첫 줄이라 뜻이 있는 값이다. }
  FOverviewHintLine := -1;
  FLineChangeHintIndex := -1;
  FLineEndHostLine := -1;
  FLineEndHitLine := -1;

  { 주의: 린트는 <b>훅이 꽂혔을 때만</b> 돈다 — 기본값이 켬이어도 아무 비용이 없다. }
  FLintEnabled := True;
  FLintAlive   := TAsync.NewAliveToken;
  FGutterIssueIcons := True;
  FBulbLine := -1;
  FGlyphHintLine := -1;
  FRunHintLine := -1;
  FPaintedNote := -1;
  FIssueInlineMessage := True;

  { 주의: 기본은 <b>내장 창</b>이다 — 앱이 아무것도 하지 않아도 찾기가 선다. }
  FFindDialogClass := TEditorFindDialog;
  FDecorations := TDictionary<Integer, TDecoration>.Create;
  FNextDecoId  := 1;
  FReady       := False;

  FLinkLine      := -1;   // 링크 밑줄 없음
  FLinkStartChar := 0;
  FLinkEndChar   := 0;

  FPrettyComments := False;   // opt-in

  // 내장 컨텍스트 메뉴 — 기본 비활성(opt-in), 활성 시 기본 편집 항목 포함.
  FUseInternalPopupMenu := False;
  FIncludeDefaultItems  := True;

  // 우측 마진 컬럼 가이드(수직선)는 SC 에디터에서 기본 숨김. 필요 시 RightMargin.Visible := True.
  RightMargin.Visible := False;

  // 짝 괄호는 캐럿이 괄호 <b>바로 뒤</b>에 있어도 강조한다 — 괄호를 막 닫은 순간이 짝을 확인하고
  // 싶은 때인데, 엔진 기본은 캐럿이 괄호 앞에 있을 때만 칠했다.
  MatchingPairs.SetOption(mpoHighlightAfterToken, True);

  FMacro :=TTextEditorMacroRecorder.Create(Self); // 키 동작 기록/재생
  FMacro.Editor := Self; // 커맨드 후킹 설치(필수). RecordMacro 만으로는 후킹이 안 됨.

  // hook events (chain via stored originals if already assigned externally)
  FOrigOnCustomTokenAttribute := OnCustomTokenAttribute;
  FOrigOnCustomLineColors     := OnCustomLineColors;
  FOrigOnCaretChanged         := OnCaretChanged;

  OnCustomTokenAttribute := HandleCustomTokenAttribute;
  OnCustomLineColors     := HandleCustomLineColors;
  OnCaretChanged         := HandleCaretChanged;

  { 주의: <b>포함 강조 정의를 열어 주는 자리</b>(MultiHighlighter). 조상은 이 콜백이 없으면
    <c>CreateHighlighterStream</c> 이 <b>nil 을 돌려주고</b>, 임포터는 그것을 조용히 건너뛴다 —
    JSON 에 <c>"File"</c> 을 적어도 <b>아무 일도 일어나지 않는다</b>(오류도 없다).
    주의: 파일을 찾는 규칙은 <c>SetLanguage</c> 와 같다(<c>FindHighlighterFile</c>) — 두 경로가
    갈리면 「본체는 찾는데 포함이 안 되는」 상태가 생긴다. }
  if not Assigned(OnCreateHighlighterStream) then
  begin
    OnCreateHighlighterStream := HandleCreateHighlighterStream;
  end;

  // JSON 컬러 파일 없이도 다크/라이트가 정상 구동되도록 Vcl.Themes 토큰으로 크로마를 1회 적용.
  // (관찰자 등록/해제는 조상 TCustomControl.Create/Destroy 가 이미 수행 — 여기서 중복 등록하지 않는다)
  ApplyThemeFromSCTheme;
end;

destructor TCodeEditor.Destroy;
begin
  { 주의: <b>가장 먼저 표식을 내린다.</b> 돌고 있는 린트 워커가 끝나면 메인 스레드로 결과를 보내는데,
    그때 이 편집기는 이미 없을 수 있다 — 토큰이 죽어 있으면 그 콜백은 아무것도 만지지 않고 물러난다.
    주의: <c>FLintGeneration</c> 도 올려 둔다: 아직 돌고 있는 워커가 다음에 물어볼 때 곧바로 그만둔다. }
  Inc(FLintGeneration);

  if Assigned(FLintAlive) then
  begin
    FLintAlive.Alive := False;
  end;

  { 주의: <b>창을 먼저, 컨트롤러를 나중에</b> — 창이 컨트롤러의 <c>OnStatus</c> 를 잡고 있다.
    거꾸로 하면 사라진 컨트롤러를 창 소멸자가 만진다. }
  FreeAndNil(FFindDialog);
  FreeAndNil(FFindController);
  // 테마 관찰자 등록/해제는 조상 TCustomControl 이 Create/Destroy 에서 전담한다
  // (inherited 호출 시 UnregisterThemeObserver(Self) 가 수행됨 — 여기서 중복 해제하지 않는다).
  if Assigned(FMacro) then
  begin
    FMacro.Stop;
    FMacro.Free;
  end;

  { 주의: 생성자가 도중에 예외를 내면 아직 만들지 않은 필드로 여기 온다 — nil 이면 건너뛴다. }
  if Assigned(FMarkers) then
    for var LList in FMarkers.Values do
      LList.Free;

  FMarkers.Free;
  FDecorations.Free;
  FreeAndNil(FInternalPopup);
  inherited;
end;

procedure TCodeEditor.AssignEditorSettings(const ASource: TCustomTextEditor);
begin
  inherited AssignEditorSettings(ASource);

  if not (ASource is TCodeEditor) or (ASource = Self) then
  begin
    Exit;
  end;

  var LSource := TCodeEditor(ASource);

  FOnLint := LSource.FOnLint;
  FLintEnabled := LSource.FLintEnabled;
  FOnComplete := LSource.FOnComplete;
  FOnHoverInfo := LSource.FOnHoverInfo;
  FPrettyComments := LSource.FPrettyComments;
  FFindDialogClass := LSource.FFindDialogClass;
  FUseInternalPopupMenu := LSource.FUseInternalPopupMenu;
  FIncludeDefaultItems := LSource.FIncludeDefaultItems;
  GutterIssueIcons := LSource.GutterIssueIcons;
  IssueInlineMessage := LSource.IssueInlineMessage;
end;

// ---------------------------------------------------------------------------
// Loaded — fire OnReady once after streaming
// ---------------------------------------------------------------------------
procedure TCodeEditor.Loaded;
begin
  inherited;
  MarkReady;
end;

procedure TCodeEditor.SetName(const AValue: TComponentName);
begin
  var LText := Text;

  inherited;

  if (csDesigning in ComponentState) and (Text <> LText) then
  begin
    Text := LText;
  end;
end;

procedure TCodeEditor.AfterConstruction;
begin
  inherited;

  Colors.MarkDefaults;

  for var LIndex := Low(FPartDefaults) to High(FPartDefaults) do
  begin
    FPartDefaults[LIndex] := PartBytes(PartOf(LIndex));
  end;
end;

procedure TCodeEditor.ApplyThemeColors;
begin
  ApplyThemeFromSCTheme;
  Colors.MarkDefaults;
end;

function TCodeEditor.PartOf(const AIndex: Integer): TPersistent;
begin
  case AIndex of
    0:
      Result := Border;
    1:
      Result := CodeFolding;
    2:
      Result := CompletionProposal;
    3:
      Result := LeftMargin;
    4:
      Result := MatchingPairs;
    5:
      Result := RightMargin;
    6:
      Result := Selection;
    7:
      Result := Tabs;
  else
    Result := nil;
  end;
end;

function TCodeEditor.PartBytes(const APart: TPersistent): TBytes;
begin
  var LStream := TBytesStream.Create;
  try
    { 주의: Root 를 주어야 한다 — 하위 묶음의 이벤트(CodeFolding.OnChange 등)를 쓸지 가릴 때 그 이름을 Root 에서 찾는다. }
    var LWriter := TWriter.Create(LStream, 1024);
    try
      LWriter.Root := Self;
      LWriter.WriteProperties(APart);
      LWriter.WriteListEnd;
    finally
      LWriter.Free;
    end;
    Result := Copy(LStream.Bytes, 0, LStream.Size);
  finally
    LStream.Free;
  end;
end;

function TCodeEditor.IsPartStored(const AIndex: Integer): Boolean;
begin
  var LDefault := FPartDefaults[AIndex];
  if LDefault = nil then
  begin
    Exit(True);
  end;

  var LNow := PartBytes(PartOf(AIndex));
  Result := (Length(LNow) <> Length(LDefault)) or not CompareMem(@LNow[0], @LDefault[0], Length(LNow));
end;

function TCodeEditor.IsBorderStored: Boolean;
begin
  Result := IsPartStored(0);
end;

function TCodeEditor.IsCodeFoldingStored: Boolean;
begin
  Result := IsPartStored(1);
end;

function TCodeEditor.IsCompletionProposalStored: Boolean;
begin
  Result := IsPartStored(2);
end;

function TCodeEditor.IsLeftMarginStored: Boolean;
begin
  Result := IsPartStored(3);
end;

function TCodeEditor.IsMatchingPairsStored: Boolean;
begin
  Result := IsPartStored(4);
end;

function TCodeEditor.IsRightMarginStored: Boolean;
begin
  Result := IsPartStored(5);
end;

function TCodeEditor.IsSelectionStored: Boolean;
begin
  Result := IsPartStored(6);
end;

function TCodeEditor.IsTabsStored: Boolean;
begin
  Result := IsPartStored(7);
end;

function TCodeEditor.GetEditorLines: TTextEditorLines;
begin
  Result := inherited Lines;
end;

procedure TCodeEditor.SetEditorLines(const AValue: TTextEditorLines);
begin
  if Assigned(AValue) and (AValue <> inherited Lines) then
  begin
    Text := AValue.Text;
  end;
end;

// ---------------------------------------------------------------------------
// MarkReady
// ---------------------------------------------------------------------------
procedure TCodeEditor.MarkReady;
begin
  if not FReady then
  begin
    FReady := True;

    if Assigned(FOnReady) then
      FOnReady(Self);
  end;
end;

// ---------------------------------------------------------------------------
// 내장 컨텍스트 메뉴
// ---------------------------------------------------------------------------
procedure TCodeEditor.BuildDefaultContextItems(AMenu: TPopupMenu);
begin
  // 각 항목의 활성/비활성은 표시 직전 OnUpdate 훅으로 편집기 상태에서 갱신한다.
  AMenu.AddItem(SLangDef('texteditor.ctx.undo', '실행 취소(&U)'),
    procedure(Sender: TObject)
    begin
      DoUndo;
    end, 'Ctrl+Z').OnUpdate := MapEvent(AMenu,
    procedure(AItem: TMenuItem)
    begin
      AItem.Enabled := CanUndo;
    end);

  AMenu.AddItem(SLangDef('texteditor.ctx.redo', '다시 실행(&R)'),
    procedure(Sender: TObject)
    begin
      DoRedo;
    end, 'Ctrl+Y').OnUpdate := MapEvent(AMenu,
    procedure(AItem: TMenuItem)
    begin
      AItem.Enabled := CanRedo;
    end);

  AMenu.AddSeparator;

  AMenu.AddItem(SLangDef('texteditor.ctx.cut', '잘라내기(&T)'),
    procedure(Sender: TObject)
    begin
      CutToClipboard;
    end, 'Ctrl+X').OnUpdate := MapEvent(AMenu,
    procedure(AItem: TMenuItem)
    begin
      AItem.Enabled := SelectionAvailable;
    end);

  AMenu.AddItem(SLangDef('texteditor.ctx.copy', '복사(&C)'),
    procedure(Sender: TObject)
    begin
      CopyToClipboard;
    end, 'Ctrl+C').OnUpdate := MapEvent(AMenu,
    procedure(AItem: TMenuItem)
    begin
      AItem.Enabled := SelectionAvailable;
    end);

  AMenu.AddItem(SLangDef('texteditor.ctx.paste', '붙여넣기(&P)'),
    procedure(Sender: TObject)
    begin
      PasteFromClipboard;
    end, 'Ctrl+V').OnUpdate := MapEvent(AMenu,
    procedure(AItem: TMenuItem)
    begin
      AItem.Enabled := CanPaste;
    end);

  AMenu.AddItem(SLangDef('texteditor.ctx.delete', '삭제(&D)'),
    procedure(Sender: TObject)
    begin
      DeleteSelection;
    end, 'Del').OnUpdate := MapEvent(AMenu,
    procedure(AItem: TMenuItem)
    begin
      AItem.Enabled := SelectionAvailable;
    end);

  AMenu.AddSeparator;

  AMenu.AddItem(SLangDef('texteditor.ctx.selectall', '모두 선택(&A)'),
    procedure(Sender: TObject)
    begin
      SelectAll;
    end, 'Ctrl+A');
end;

procedure TCodeEditor.ShowInternalContextMenu(const AScreenX, AScreenY: Integer);
begin
  if not Assigned(FInternalPopup) then
  begin
    FInternalPopup := TPopupMenu.Create(Self);
  end;

  // 매 표시 시 재구성 — 기본 항목(옵션) 후 소비자 이벤트로 추가/대체/억제.
  FInternalPopup.Clear;

  if FIncludeDefaultItems then
  begin
    BuildDefaultContextItems(FInternalPopup);
  end;

  var LHandled := False;
  if Assigned(FOnContextMenu) then
  begin
    FOnContextMenu(Self, FInternalPopup, Point(AScreenX, AScreenY), LHandled);
  end;

  if LHandled then
  begin
    Exit;
  end;

  if FInternalPopup.Items.Count = 0 then
  begin
    Exit;
  end;

  FInternalPopup.Popup(AScreenX, AScreenY);
end;

procedure TCodeEditor.WMContextMenu(var AMessage: TWMContextMenu);
var
  LPt: TPoint;
begin
  // 내장 메뉴 비활성이거나 외부 VCL PopupMenu 가 지정돼 있으면 기존(VCL) 동작 유지.
  if not FUseInternalPopupMenu or Assigned(PopupMenu) then
  begin
    inherited;
    Exit;
  end;

  if (AMessage.XPos = -1) and (AMessage.YPos = -1) then
  begin
    // 키보드(Shift+F10 / 메뉴 키) 호출 — 좌표가 없으므로 캐럿 바로 아래에 표시.
    var LView := TextToViewPosition(TextPosition);
    var LPixel := ViewPositionToPixels(LView);
    LPt := ClientToScreen(Point(LPixel.X, LPixel.Y + LineHeight));
  end
  else
  begin
    LPt := Point(AMessage.XPos, AMessage.YPos);

    // 좌측 마진(라인 번호·북마크·코드 폴딩) 우클릭은 편집 메뉴에서 제외 — 기존(VCL) 동작 유지.
    var LClient := ScreenToClient(LPt);
    if LClient.X < LeftMargin.GetWidth + CodeFolding.GetWidth then
    begin
      inherited;
      Exit;
    end;
  end;

  ShowInternalContextMenu(LPt.X, LPt.Y);
  AMessage.Result := 1;
end;

// ---------------------------------------------------------------------------
// Internal event handlers
// ---------------------------------------------------------------------------
procedure TCodeEditor.HandleCustomTokenAttribute(
  const ASender: TObject; const AText: string;
  const ALine: Integer; const AChar: Integer;
  var AForegroundColor: TColor; var ABackgroundColor: TColor;
  var AStyles: TFontStyles;
  var AUnderline: TTextEditorUnderline; var AUnderlineColor: TColor);
begin
  // chain original handler first
  if Assigned(FOrigOnCustomTokenAttribute) then
    FOrigOnCustomTokenAttribute(ASender, AText, ALine, AChar,
      AForegroundColor, ABackgroundColor, AStyles, AUnderline, AUnderlineColor);

  // pretty comment 는 줄 단위 문맥이 필요해(주석이 여러 토큰으로 쪼개짐) DoGetPrettyCommentColor
  // (D2D 페인트가 줄 텍스트와 함께 호출)에서 처리한다 — 여기서는 다루지 않는다.

  // --- marker underline ---
  // ALine, AChar are 0-based (TTextEditor convention).
  // SCEditor markers store 1-based line/col; convert: markerLine0 = marker.Range.StartLine-1.
  if FMarkers.Count > 0 then
  begin
    var LList: TList<TEditorMarker>;

    if FMarkers.TryGetValue(ALine, LList) then
    begin
      for var I := 0 to LList.Count - 1 do
      begin
        var LMarker := LList[I];
        // 멀티라인 마커: 현재 줄(ALine)에서의 유효 문자 구간을 계산한다.
        //   시작 줄: [StartColumn-1, ∞)  /  끝 줄: [0, EndColumn-1)  /  중간 줄: 줄 전체
        var LStartChar := 0;
        var LEndChar   := MaxInt;
        if ALine = LMarker.Range.StartLine - 1 then
          LStartChar := LMarker.Range.StartColumn - 1;
        if ALine = LMarker.Range.EndLine - 1 then
          LEndChar := LMarker.Range.EndColumn - 1;

        // 토큰 구간 [AChar, AChar+Len) 와 마커 구간 [LStartChar, LEndChar) 의 겹침 검사.
        // (토큰 시작만 검사하면 하이라이터 미로드 시 줄 전체가 한 토큰이라 매칭 실패)
        if (AChar < LEndChar) and (AChar + Length(AText) > LStartChar) then
        begin
          AUnderline := ulWaveLine;
          AUnderlineColor := MarkerSeverityColor(LMarker.Severity);
        end;
      end;
    end;
  end;

  // --- decoration background (character-range only) ---
  // whole-line 데코레이션(collapsed range, StartColumn=EndColumn<=1)은 HandleCustomLineColors가
  // 전담한다. 여기서는 실제 문자 범위를 가진 데코레이션만 토큰 단위로 칠해 줄 전체 오염을 막는다.
  if FDecorations.Count > 0 then
  begin
    for var LDeco in FDecorations.Values do
    begin
      if (LDeco.StartColumn <= 1) and (LDeco.EndColumn <= 1) then
        Continue; // whole-line → line-colors 담당

      var LDecoLine0Start := LDeco.StartLine - 1;
      var LDecoLine0End   := LDeco.EndLine - 1;
      if (ALine < LDecoLine0Start) or (ALine > LDecoLine0End) then
        Continue;

      // 해당 줄에서의 데코 문자 구간 [LStartChar, LEndChar) (0-base). 중간 줄은 줄 전체.
      var LStartChar := 0;
      var LEndChar   := MaxInt;
      if ALine = LDecoLine0Start then
        LStartChar := LDeco.StartColumn - 1;
      if ALine = LDecoLine0End then
        LEndChar := LDeco.EndColumn - 1;

      // 토큰 구간 [AChar, AChar+Len) 와 겹치면 배경 적용
      if (AChar < LEndChar) and (AChar + Length(AText) > LStartChar) then
        ABackgroundColor := ClassNameToColor(LDeco.ClassName);
    end;
  end;

  // --- 링크(Ctrl+hover) 밑줄 — 하이퍼링크식 직선 밑줄 + 링크색(파랑) ---
  // 링크 구간(1-based)을 토큰(0-based) 좌표로 변환해 겹치는 토큰만 강조한다.
  if (FLinkLine >= 0) and (ALine = FLinkLine) then
  begin
    var LLinkStart0 := FLinkStartChar - 1;
    var LLinkEnd0   := FLinkEndChar - 1;
    if (AChar < LLinkEnd0) and (AChar + Length(AText) > LLinkStart0) then
    begin
      // 링크 파랑 + 직선 밑줄. D2D 렌더러가 확실히 그리는 fsUnderline(폰트 스타일)로 밑줄을
      // 낸다(AUnderline enum 은 렌더 경로가 물결/진단용이라 직선 보장이 안 됨).
      AForegroundColor := TColor($00FF9437); // RGB(55,148,255) (BGR)
      AStyles := AStyles + [fsUnderline];
    end;
  end;
end;

procedure TCodeEditor.HandleCreateHighlighterStream(const ASender: TObject;
  const AName: string; var AStream: TStream);
begin
  var LPath := FindHighlighterFile(AName);

  if LPath = '' then
  begin
    { 주의: 못 찾은 것은 오류가 아니다 — 그 언어만 색 없이 나오고 본체는 그대로 산다.
      대신 로그에 남긴다: 조용히 빠지면 「왜 저 코드만 색이 없지」를 한참 뒤진다. }
    TLog.Instance.Warn(SRes(@STextEditorCodeEditorIncludedHighlighterNotFound, [AName]), 'Editor');

    Exit;
  end;

  { 주의: 공유 읽기로 연다 — 같은 파일을 여러 편집기가 동시에 읽는다. }
  AStream := TFileStream.Create(LPath, fmOpenRead or fmShareDenyWrite);
end;

procedure TCodeEditor.HandleCustomLineColors(
  const ASender: TObject; const ALine: Integer;
  var AUseColors: Boolean; var AForeground: TColor; var ABackground: TColor);
begin
  if Assigned(FOrigOnCustomLineColors) then
    FOrigOnCustomLineColors(ASender, ALine, AUseColors, AForeground, ABackground);

  // whole-line decoration background only (char-range 데코는 HandleCustomTokenAttribute가 담당)
  if FDecorations.Count > 0 then
  begin
    for var LDeco in FDecorations.Values do
    begin
      if not ((LDeco.StartColumn <= 1) and (LDeco.EndColumn <= 1)) then
        Continue; // char-range → 토큰 핸들러 담당

      // ALine is 0-based; decoration lines are Monaco 1-based
      var LDecoLine0Start := LDeco.StartLine - 1;
      var LDecoLine0End   := LDeco.EndLine - 1;

      if (ALine >= LDecoLine0Start) and (ALine <= LDecoLine0End) then
      begin
        AUseColors  := True;
        ABackground := ClassNameToColor(LDeco.ClassName);
      end;
    end;
  end;
end;

procedure TCodeEditor.HandleCaretChanged(
  const ASender: TObject; const X, Y, AOffset: Integer);
begin
  if Assigned(FOrigOnCaretChanged) then
    FOrigOnCaretChanged(ASender, X, Y, AOffset);

  if Assigned(FOnCursorChange) then
  begin
    // X = Char (1-based), Y = Line (0-based) → convert to Monaco 1-based
    FOnCursorChange(Self, Y + 1, X);
  end;
end;

// ---------------------------------------------------------------------------
// IEditor
// ---------------------------------------------------------------------------
function TCodeEditor.GetText: string;
begin
  Result := Lines.Text;
end;

procedure TCodeEditor.SetText(const AValue: string);
begin
  // TCustomTextEditor.SetText 경유 — 캐럿/언두 초기화 + 언어 재분석 타이머 시작까지 일임.
  // (Lines.Text 직접 대입은 SetText 의 재분석 트리거를 우회해 파일 첫 로딩 시
  //  문장/region 폴딩·codelens 가 첫 편집 전까지 그려지지 않았다.)
  inherited Text := AValue;
end;

function TCodeEditor.GetSelectedText: string;
begin
  Result := SelectedText;
end;

function TCodeEditor.GetReady: Boolean;
begin
  Result := True; // native editor is always ready
end;

procedure TCodeEditor.InsertText(const AText: string);
begin
  SelectedText := AText;
end;

procedure TCodeEditor.FocusEditor;
begin
  SetFocus;
end;

// ---------------------------------------------------------------------------
// Text helpers
// ---------------------------------------------------------------------------
function TCodeEditor.GetLineCount: Integer;
begin
  Result := Lines.Count;
end;

function TCodeEditor.GetLineText(const ALineIndex: Integer): string;
begin
  if (ALineIndex >= 0) and (ALineIndex < Lines.Count) then
    Result := Lines[ALineIndex]
  else
    Result := '';
end;

procedure TCodeEditor.AppendText(const AText: string);
begin
  Lines.Text := Lines.Text + AText;
end;

procedure TCodeEditor.ReplaceSelection(const AText: string);
begin
  SelectedText := AText;
end;

// ---------------------------------------------------------------------------
// Navigation
// ---------------------------------------------------------------------------
procedure TCodeEditor.GoToLine(const ALine: Integer);
begin
  { 주의: <b>빼지 않는다 — <c>TCustomTextEditor.GoToLine</c> 은 <u>1-based</u> 다.</b>
    여기 있던 주석은 「SCEditor 1-based → TTextEditor 0-based」라고 적고 <c>ALine - 1</c> 을
    넘겼는데, 물려받는 쪽 본문이 <c>GetPosition(1, ALine - 1)</c> 이다 — <b>제가 이미 뺀다</b>.
    두 번 빼는 바람에 <b>늘 한 줄 위로</b> 갔다(사용자 신고 2026-09-13: 「검색을 클릭하면
    자리가 잘못가는 것임」. 실측: <c>GoToLine(3)</c> 뒤 <c>TextPosition.Line</c> 이 2 가 아니라
    <b>1</b> 이었다).

    주의: <b>오래 숨어 있던 까닭</b>: 한 줄 차이는 화면에서 눈에 띄지 않는다 — 목차로 뛰든 나란히
    보기가 따라가든 「대충 그 근처」로 보인다. <b>찾기 결과 목록에 줄 번호가 나오고 나서야</b>
    비교할 기준이 생겨 드러났다.

    주의: <b>같은 클래스의 형제가 좌표계가 다르다</b>: <c>GoToLineAndSetPosition</c> 은 0-based 다
    (LumiSource 가 그렇게 쓰고 있다). 그쪽을 부를 때는 여전히 빼야 한다 — 혼동의 근원이므로
    새로 부를 때마다 어느 쪽인지 확인할 것. }
  inherited GoToLine(ALine);
end;

procedure TCodeEditor.DoChange;
begin
  inherited;

  { 주의: <b>고친 그 자리</b>를 적는다. 캐럿은 방금 고친 자리에 있다.
    주의: 새로 고쳤으면 「돌아올 자리」는 뜻을 잃는다 — 그 자리는 <u>이 편집으로부터</u> 떠나온
      자리여야 하는데, 편집이 새로 났으니 기준이 바뀌었다. }
  FLastEditPos := TextPosition;
  FHasLastEdit := True;
  FHasReturn := False;
end;

procedure TCodeEditor.ClearLastEditPosition;
begin
  FHasLastEdit := False;
  FHasReturn := False;
end;

function TCodeEditor.HasLastEditPosition: Boolean;
begin
  Result := FHasLastEdit;
end;

function TCodeEditor.GoToLastEditPosition: Boolean;
begin
  Result := FHasLastEdit;

  if not Result then
  begin
    Exit;
  end;

  var LNow := TextPosition;
  var LTo: TTextEditorTextPosition;

  { 이미 그 줄에 서 있으면 떠나온 자리로 되돌아간다. }
  if FHasReturn and (LNow.Line = FLastEditPos.Line) then
  begin
    LTo := FReturnPos;
    FHasReturn := False;
  end
  else
  begin
    FReturnPos := LNow;
    FHasReturn := True;
    LTo := FLastEditPos;
  end;

  { 주의: <b>가둔다</b> — 그 사이 문서가 줄었을 수 있다. }
  if Lines.Count = 0 then
  begin
    Exit(False);
  end;

  LTo.Line := System.Math.Max(0, System.Math.Min(LTo.Line, Lines.Count - 1));
  LTo.Char := System.Math.Max(1, System.Math.Min(LTo.Char, Length(Lines[LTo.Line]) + 1));

  SetTextPositionAndSelection(LTo, LTo, LTo);
  EnsureCursorPositionVisible(True);

  if CanFocus then
  begin
    SetFocus;
  end;
end;

procedure TCodeEditor.RevealLine(const ALine: Integer);
begin
  GoToLine(ALine);
  EnsureCursorPositionVisible;
end;

procedure TCodeEditor.SetSelection(
  const AStartLine, AStartCol, AEndLine, AEndCol: Integer);
var
  LStart: TTextEditorTextPosition;
  LEnd: TTextEditorTextPosition;
begin
  // SCEditor: 1-based line, 1-based col
  // TTextEditor: Line = 0-base, Char = 1-base
  LStart.Line := AStartLine - 1;
  LStart.Char := AStartCol;
  LEnd.Line   := AEndLine - 1;
  LEnd.Char   := AEndCol;

  // 주의: 캐럿부터 옮긴다 — 시작=끝(캐럿만 놓기)이면 선택이 생기지 않아 캐럿이 그대로 남았다
  //   (스크립트 editor.SetCursorPosition 이 줄만 바뀌고 칸은 제자리였다).
  TextPosition := LEnd;
  SelectionStartPosition := LStart;
  SelectionEndPosition   := LEnd;
end;

function TCodeEditor.GetCursorPosition: TEditorPosition;
begin
  // TTextEditor: Line 0-based, Char 1-based → Monaco: Line 1-based, Column 1-based
  Result.Line   := TextPosition.Line + 1;
  Result.Column := TextPosition.Char;
end;

// ---------------------------------------------------------------------------
// Edit
// ---------------------------------------------------------------------------
procedure TCodeEditor.UndoEdit;
begin
  DoUndo;
end;

procedure TCodeEditor.RedoEdit;
begin
  DoRedo;
end;

procedure TCodeEditor.FoldAll;
begin
  CollapseAll;
end;

procedure TCodeEditor.UnfoldAll;
begin
  ExpandAll;
end;

procedure TCodeEditor.ToggleLineComment;
begin
  // 네이티브 라인 주석 토글 — DoLineComment 은 strict private 이므로
  // public CommandProcessor 로 LineComment 키 명령을 실행한다.
  CommandProcessor(TKeyCommands.LineComment, #0, nil);
end;

procedure TCodeEditor.ShowCompletion;
begin
  // CompletionProposal 비활성 시 트리거해도 팝업이 뜨지 않으므로 가드.
  if not CompletionProposal.Active then
  begin
    Exit;
  end;

  // 완성 직접 실행. (구 구현은 ShortCut 을 KeyDown 으로 합성 주입했는데, 호스트가
  // KeyDown 을 오버라이드해 Ctrl+Space 에서 ShowCompletion 을 호출하면
  // KeyDown ↔ ShowCompletion 무한 상호 재귀 → EStackOverflow. 내부 진입점 직접 호출로 차단.)
  DoExecuteCompletionProposal(False);
end;

procedure TCodeEditor.FindText(const AText: string);
begin
  SearchString := AText;
  SearchAll(AText);
end;

procedure TCodeEditor.FormatDocument;
begin
  // 에디터 자체 포매터 없음 — no-op.
  // 호스트가 언어에 맞는 포매터로 텍스트를 만든 뒤 SetText 로 적용한다.
end;

// ---------------------------------------------------------------------------
// Appearance
// ---------------------------------------------------------------------------
function TCodeEditor.GetFontSize: Integer;
begin
  Result := Font.Size;
end;

procedure TCodeEditor.SetFontSize(const ASize: Integer);
begin
  Font.Size := ASize;
end;

function FindHighlighterFile(const ALangId: string): string;

  { 후보 하나를 시험한다 — 있으면 그 경로를 돌려주고 없으면 빈 문자열.
    주의: 이름을 <c>Try</c> 로 두면 예약어라 E2029 가 난다. }
  function Probe(const ADir: string): string;
  begin
    Result := '';
    if ADir = '' then
    begin
      Exit;
    end;

    var LPath := ExpandFileName(TPath.Combine(ADir, ALangId + '.json'));
    if TFile.Exists(LPath) then
    begin
      Result := LPath;
    end;
  end;

begin
  if ALangId = '' then
  begin
    Exit('');
  end;

  if Assigned(HighlighterLookup) then
  begin
    Result := HighlighterLookup(ALangId);
    if (Result <> '') and TFile.Exists(Result) then
    begin
      Exit;
    end;
  end;

  var LExeDir := ExtractFilePath(ParamStr(0));

  { ① 앱이 지정한 폴더 ② 실행 파일 옆 — 배포된 앱이 실제로 쓰는 두 경로다. }
  Result := Probe(HighlighterDir);
  if Result = '' then
  begin
    Result := Probe(LExeDir + 'Highlighters');
  end;

  { ③④ 소스 트리 안에서 돌릴 때의 옛 상대 경로(빌드 산출물 위치에 따라 깊이가 다르다). }
  if Result = '' then
  begin
    Result := Probe(LExeDir + '..\..\Highlighters');
  end;

  if Result = '' then
  begin
    Result := Probe(LExeDir + '..\..\..\..\Highlighters');
  end;
end;

class destructor TCodeEditor.Destroy;
begin
  { 소유자들을 놓으면 그들이 든 정의도 정상 경로로 간다(소멸자가 Clear 를 부를 때
    FEditor 가 <b>살아 있는</b> 자기 자신이라 안전하다). }
  FreeAndNil(FDefOwners);
end;

class function TCodeEditor.SharedHighlighter(const APath: string): TTextEditorHighlighter;
begin
  Result := nil;

  if FDefOwners = nil then
  begin
    FDefOwners := TObjectDictionary<string, TCodeEditor>.Create([doOwnsValues]);
  end;

  { 주의: 열쇠에 <b>고친 시각</b>을 넣는다 — 개발 중에 정의를 갈아 끼우면 새로 짓는다.
    안 넣으면 파일을 고쳐도 옛 정의가 프로세스가 끝날 때까지 남는다. }
  var LKey := APath.ToLower + '|' + DateTimeToStr(TFile.GetLastWriteTime(APath));
  var LOwner: TCodeEditor := nil;

  if not FDefOwners.TryGetValue(LKey, LOwner) then
  begin
    { 숨은 소유자 — 화면에 붙지 않고 정의만 든다. }
    LOwner := TCodeEditor.Create(nil);
    LOwner.FIsDefOwner := True;
    LOwner.Highlighter.LoadFromFile(APath);

    FDefOwners.Add(LKey, LOwner);
  end;

  { 주의: <b>문서에 따라 규칙이 달라지는 갈래는 나눠 쓸 수 없다.</b> YAML 은 <b>그 문서의
    글자에서</b> 예약어를 뽑아 규칙을 고친다(<c>PrepareYAMLHighlighter</c>) — 공유하면
    한 문서의 낱말이 다른 문서의 강조가 된다. 그런 정의는 빌려 주지 않는다. }
  if Assigned(LOwner.Highlighter.BeforePrepare) then
  begin
    Exit(nil);
  end;

  Result := LOwner.Highlighter;
end;

procedure TCodeEditor.SetLanguage(const ALangId: string);
begin
  var LPath := FindHighlighterFile(ALangId);
  if LPath = '' then
  begin
    { 주의: 찾지 못하면 <b>강조 없이</b> 열린다 — 예외를 던지지 않는다(문서 자체는 멀쩡하므로).
      대신 로그에 남긴다. 예전에는 이 실패가 아무 흔적도 남기지 않아, 배포한 앱에서
      강조가 통째로 빠진 것을 아무도 알아채지 못했다. }
    TLog.Instance.Warn(
      SRes(@STextEditorCodeEditorHighlighterNotFound, [ALangId]), 'Editor');

    Exit;
  end;

  { 공유가 켜져 있고, 내가 <b>소유자 자신이 아니면</b> 지어 둔 것을 빌린다. }
  if FShareDefs and not FIsDefOwner then
  begin
    var LShared := SharedHighlighter(LPath);

    if Assigned(LShared) then
    begin
      ShareHighlighter(LShared);

      Exit;
    end;
  end;

  Highlighter.LoadFromFile(LPath);
end;

function TCodeEditor.GetMinimapVisible: Boolean;
begin
  Result := Minimap.Visible;
end;

procedure TCodeEditor.SetMinimapVisible(const AVisible: Boolean);
begin
  Minimap.Visible := AVisible;
end;

function TCodeEditor.GetWordWrapActive: Boolean;
begin
  Result := WordWrap.Active;
end;

procedure TCodeEditor.SetWordWrapActive(const AActive: Boolean);
begin
  WordWrap.Active := AActive;
end;

function TCodeEditor.GetReadOnly: Boolean;
begin
  Result := inherited ReadOnly;
end;

procedure TCodeEditor.SetReadOnly(const AValue: Boolean);
begin
  inherited ReadOnly := AValue;
end;

procedure TCodeEditor.SetTheme(const ATheme: TEditorTheme);
const
  CThemesDir = '..\..\Themes\';
begin
  var LFileName: string;

  case ATheme of
    etDark:
      LFileName := 'Dark.json';
    etLight:
      LFileName := 'Default.json';
    etHighContrast:
      LFileName := 'Windows 11 Dark.json';
  end;

  var LBase := ExtractFilePath(ParamStr(0));
  var LPath := ExpandFileName(LBase + CThemesDir + LFileName);

  if not TFile.Exists(LPath) then
    LPath := ExpandFileName(LBase + '..\..\..\Themes\' + LFileName);

  if TFile.Exists(LPath) then
    Highlighter.Colors.LoadFromFile(LPath)
  else
    // JSON 파일이 없으면 Vcl.Themes 전역 테마 토큰 기반 크로마로 폴백 — JSON 없이도 정상 구동 보장.
    ApplyThemeColors;
end;

// ---------------------------------------------------------------------------
// ApplyThemeFromSCTheme — Vcl.Themes 전역 테마 토큰으로 크로마 구동 (Layer 1)
// 화면에 실제로 렌더되는 색은 전부 Vcl.Themes 토큰에서 파생시킨다. 매핑을 빠뜨리면 그 필드만
// 네이티브 기본값(대부분 밝은색)이 남아 다크 테마에서 해당 영역이 하얗게 뜨므로,
// 새 색상 필드를 쓰기 시작할 때는 여기 매핑도 함께 추가할 것.
// ---------------------------------------------------------------------------
procedure TCodeEditor.ApplyThemeFromSCTheme;
begin
  // --- 배경/전경 기본 ---
  Colors.EditorBackground := Vcl.Themes.Theme('editor.bg');
  Colors.CodeFoldingBackground := Vcl.Themes.Theme('editor.bg');
  Colors.MinimapBackground := Vcl.Themes.Theme('editor.bg');
  Colors.RulerBackground := Vcl.Themes.Theme('editor.bg');
  Colors.EditorForeground := Vcl.Themes.Theme('editor.fg');

  // --- 거터(좌측 여백) ---
  Colors.LeftMarginBackground := Vcl.Themes.Theme('editor.gutter.bg');
  Colors.CodeFoldingHintIndicatorBackground := Vcl.Themes.Theme('bg.secondary');
  Colors.LeftMarginLineNumbers := Vcl.Themes.Theme('editor.gutter.fg');
  Colors.LeftMarginActiveLineNumber := Vcl.Themes.Theme('editor.fg');
  // 거터 활성 라인 배경 — 미설정 시 네이티브 기본값($00E6FAFF/$00F0F0F0, 밝은색)이
  // 남아 다크 테마에서 현재 줄 거터가 밝게 뜬다. 거터 기본 배경과 동일 토큰으로 맞춰 균일하게.
  Colors.LeftMarginActiveLineBackground := Vcl.Themes.Theme('editor.line.active');
  Colors.LeftMarginActiveLineBackgroundUnfocused := Vcl.Themes.Theme('editor.line.active');

  // --- 선택 영역 ---
  Colors.SelectionBackground := Vcl.Themes.Theme('editor.selection.bg');
  Colors.SelectionForeground := Vcl.Themes.Theme('editor.selection.fg');

  // --- 활성 라인 ---
  Colors.ActiveLineBackground := Vcl.Themes.Theme('editor.line.active');
  Colors.ActiveLineForeground := clNone; // 배경만 강조, 글자색은 구문색 유지

  // --- 테두리 ---
  Colors.LeftMarginBorder := Vcl.Themes.Theme('border');
  Colors.RulerBorder := Vcl.Themes.Theme('border');
  Colors.RightMargin := Vcl.Themes.Theme('border.subtle');
  Colors.CodeFoldingHintBorder := Vcl.Themes.Theme('border');
  Colors.CodeFoldingHintIndicatorBorder := Vcl.Themes.Theme('border');

  // --- 스크롤바 --- (SC 컨트롤 TScrollController.Paint 와 동일한 색 배정)
  // hover 는 scrollbar.thumb.hover, accent 는 드래그 중에만 쓴다.
  Colors.ScrollBarThumb := Vcl.Themes.Theme('scrollbar.thumb');
  Colors.ScrollBarTrack := Vcl.Themes.Theme('scrollbar.track');
  Colors.ScrollBarThumbHot := Vcl.Themes.Theme('scrollbar.thumb.hover');
  Colors.ScrollBarThumbDrag := Vcl.Themes.Theme('accent');

  // --- 캐럿 / 매칭 페어 / 검색 / SyncEdit — accent 계열 ---
  Colors.CaretNonBlinkingBackground := Vcl.Themes.Theme('accent');
  Colors.CaretNonBlinkingForeground := Vcl.Themes.Theme('text.inverse');
  Colors.CaretMultiEditBackground := Vcl.Themes.Theme('accent');
  Colors.CaretMultiEditForeground := Vcl.Themes.Theme('text.inverse');
  Colors.MatchingPairMatched := Vcl.Themes.Theme('accent.subtle');
  Colors.MatchingPairUnderline := Vcl.Themes.Theme('accent');
  Colors.SearchHighlighterBackground := Vcl.Themes.Theme('accent.subtle');
  Colors.SearchInSelectionBackground := Vcl.Themes.Theme('accent.subtle');
  Colors.SyncEditBackground := Vcl.Themes.Theme('accent.subtle');
  Colors.SyncEditEditBorder := Vcl.Themes.Theme('accent');
  Colors.SyncEditWordBorder := Vcl.Themes.Theme('accent');

  // --- 자동완성(Completion Proposal) 팝업 ---
  Colors.CompletionProposalBackground := Vcl.Themes.Theme('bg.card');
  Colors.CompletionProposalForeground := Vcl.Themes.Theme('text');
  Colors.CompletionProposalBorder := Vcl.Themes.Theme('border');
  Colors.CompletionProposalSelectedBackground := Vcl.Themes.Theme('selection');
  Colors.CompletionProposalSelectedText := Vcl.Themes.Theme('selection.text');

  // --- 코드 폴딩 힌트 팝업(접힌 블록 미리보기) ---
  Colors.CodeFoldingHintBackground := Vcl.Themes.Theme('bg.card');
  Colors.CodeFoldingHintText := Vcl.Themes.Theme('text');

  // --- 구문색(Editor<타입>Foreground) — Vcl.Themes syntax 토큰 (Phase 2 완성) ---
  // 하드코딩 VS Code 팔레트 제거. 팔레트가 바뀌면 구문색도 함께 파생된다.
  var LKeyword := Vcl.Themes.Theme('syntax.keyword');
  var LString := Vcl.Themes.Theme('syntax.string');
  var LNumber := Vcl.Themes.Theme('syntax.number');
  var LFunction := Vcl.Themes.Theme('syntax.function');
  var LType := Vcl.Themes.Theme('syntax.type');
  var LOperator := Vcl.Themes.Theme('syntax.operator');
  var LVariable := Vcl.Themes.Theme('syntax.variable');
  var LDirective := Vcl.Themes.Theme('syntax.directive');
  var LComment := Vcl.Themes.Theme('syntax.comment'); // 정하지 않으면 text.secondary

  Colors.EditorReservedWordForeground := LKeyword;
  Colors.EditorStringForeground := LString;
  Colors.EditorCommentForeground := LComment;
  Colors.EditorNumberForeground := LNumber;
  Colors.EditorSymbolForeground := LOperator;
  Colors.EditorMethodForeground := LFunction;
  Colors.EditorDirectiveForeground := LDirective;

  // 근접 타입 재사용 (별도 팔레트 항목을 두지 않고 §8.1 그룹 매핑에 따라 공유)
  Colors.EditorHexNumberForeground := LNumber;
  Colors.EditorLogicalOperatorForeground := LKeyword;
  Colors.EditorMethodNameForeground := LFunction;
  Colors.EditorMethodItalicForeground := LFunction;
  Colors.EditorAttributeForeground := LVariable;
  Colors.EditorCharacterForeground := LString;
  Colors.EditorValueForeground := LVariable;
  Colors.EditorWebLinkForeground := Vcl.Themes.Theme('text.link');
  Colors.EditorAssemblerCommentForeground := LComment;
  Colors.EditorAssemblerReservedWordForeground := LKeyword;
  Colors.EditorHighlightedBlockForeground := LType;
  Colors.EditorHighlightedBlockSymbolForeground := LOperator;
  Colors.EditorHighlightedBlockBackground := Vcl.Themes.Theme('accent.subtle');
  Colors.EditorHighlightedBlockSymbolBackground := Vcl.Themes.Theme('accent.subtle');

  // 각 Editor<타입>Background 는 배경 상속(clNone) — EditorBackground 위에 구문색 글자만 얹는다.
  // (원래 기본값이 White 라 다크 테마에서 글자 뒤에 흰 상자가 뜨는 것을 방지)
  Colors.EditorReservedWordBackground := clNone;
  Colors.EditorStringBackground := clNone;
  Colors.EditorCommentBackground := clNone;
  Colors.EditorCommentTagQuestionBackground := clNone;
  Colors.EditorCommentTagBangBackground := clNone;
  Colors.EditorCommentTagStarBackground := clNone;
  Colors.EditorCommentTagTodoBackground := clNone;
  Colors.EditorNumberBackground := clNone;
  Colors.EditorHexNumberBackground := clNone;
  Colors.EditorSymbolBackground := clNone;
  Colors.EditorLogicalOperatorBackground := clNone;
  Colors.EditorMethodBackground := clNone;
  Colors.EditorMethodNameBackground := clNone;
  Colors.EditorMethodItalicBackground := clNone;
  Colors.EditorDirectiveBackground := clNone;
  Colors.EditorAttributeBackground := clNone;
  Colors.EditorCharacterBackground := clNone;
  Colors.EditorValueBackground := clNone;
  Colors.EditorWebLinkBackground := clNone;
  Colors.EditorAssemblerCommentBackground := clNone;
  Colors.EditorAssemblerReservedWordBackground := clNone;

  // --- 워드랩 표시(줄바꿈 화살표/보조선) ---
  Colors.WordWrapIndicatorArrow := Vcl.Themes.Theme('text.secondary');
  Colors.WordWrapIndicatorLines := Vcl.Themes.Theme('border.subtle');

  // --- 포커스 잃은 상태(Unfocused) — 포커스 시 색과 짝을 맞춘다 ---
  // 매핑이 없으면 네이티브 기본값(밝은색)이 남아 다크 테마에서 해당 영역만 하얗게 뜬다.
  Colors.ActiveLineBackgroundUnfocused := Vcl.Themes.Theme('editor.line.active');
  Colors.ActiveLineForegroundUnfocused := clNone;
  Colors.SelectionBackgroundUnfocused := Vcl.Themes.Theme('bg.tertiary'); // 포커스 시보다 흐리게
  Colors.SelectionForegroundUnfocused := Vcl.Themes.Theme('editor.fg');

  // --- 코드 폴딩 — 접힘 선/들여쓰기 가이드/힌트 마크 ---
  Colors.CodeFoldingActiveLineBackground := Vcl.Themes.Theme('editor.line.active');
  Colors.CodeFoldingActiveLineBackgroundUnfocused := Vcl.Themes.Theme('editor.line.active');
  Colors.CodeFoldingCollapsedLine := Vcl.Themes.Theme('border');
  Colors.CodeFoldingFoldingLine := Vcl.Themes.Theme('border.subtle');
  Colors.CodeFoldingFoldingLineHighlight := Vcl.Themes.Theme('accent');
  Colors.CodeFoldingIndent := Vcl.Themes.Theme('border.subtle');
  Colors.CodeFoldingIndentHighlight := Vcl.Themes.Theme('accent');
  Colors.CodeFoldingHintIndicatorMark := Vcl.Themes.Theme('text.secondary');

  // --- 주석 태그(? ! * TODO) — 일반 주석보다 눈에 띄게 상태색 계열 사용 ---
  Colors.EditorCommentTagQuestionForeground := Vcl.Themes.Theme('syntax.type');
  Colors.EditorCommentTagBangForeground := Vcl.Themes.Theme('status.danger');
  Colors.EditorCommentTagStarForeground := Vcl.Themes.Theme('status.warning');
  Colors.EditorCommentTagTodoForeground := Vcl.Themes.Theme('status.success');

  // --- 거터 — 북마크 패널/구분선/줄 상태 표시 ---
  Colors.LeftMarginBookmarkPanelBackground := Vcl.Themes.Theme('editor.gutter.bg');
  Colors.LeftMarginLineNumberLine := Vcl.Themes.Theme('border.subtle');
  Colors.LeftMarginLineStateModified := Vcl.Themes.Theme('status.warning'); // 수정됨(미저장)
  Colors.LeftMarginLineStateNormal := Vcl.Themes.Theme('status.success');   // 저장됨

  // --- 매칭 페어 실패 ---
  Colors.MatchingPairUnmatched := Vcl.Themes.Theme('status.danger');

  // --- 미니맵 ---
  Colors.MinimapBookmark := Vcl.Themes.Theme('accent');
  Colors.MinimapSearchResult := Vcl.Themes.Theme('status.warning');
  Colors.MinimapSelection := Vcl.Themes.Theme('accent');
  Colors.MinimapVisibleRows := Vcl.Themes.Theme('scrollbar.thumb.hover'); // 현재 보이는 구간 — 바탕색에 가까우면 비쳐 보일 때 사라진다

  // --- 눈금자(Ruler) / 이동 표시선 ---
  // RulerNumbers 는 아래에서 Fonts.Ruler.Color 로도 쓰이므로 반드시 매핑되어야 한다.
  Colors.RulerNumbers := Vcl.Themes.Theme('editor.gutter.fg');
  Colors.RulerLines := Vcl.Themes.Theme('border.subtle');
  Colors.RulerSelection := Vcl.Themes.Theme('accent.subtle');
  Colors.RulerMovingEdge := Vcl.Themes.Theme('accent');
  Colors.RightMovingEdge := Vcl.Themes.Theme('accent');

  // --- 검색 하이라이트 / 검색 맵 ---
  Colors.SearchHighlighterBorder := Vcl.Themes.Theme('accent');
  Colors.SearchHighlighterForeground := Vcl.Themes.Theme('editor.fg');
  Colors.SearchMapBackground := Vcl.Themes.Theme('bg.secondary');
  Colors.SearchMapForeground := Vcl.Themes.Theme('accent');
  Colors.SearchMapActiveLine := Vcl.Themes.Theme('accent.hover');

  // --- 북마크가 있는 줄 ---
  Colors.BookmarkLineBackground := Vcl.Themes.Theme('accent.subtle');

  // Highlighter.Colors.AddElements 는 (JSON 컬러 미로드 상태의) 기본 토큰 색상표를
  // Editor<타입>Foreground/Background 필드에서 다시 빌드한다 — 위에서 갱신한 구문색이
  // 실제 렌더링(FElements)에 반영되도록 강제 재빌드한다. (design-time 은 내부에서 자동 스킵)
  Highlighter.Colors.AddElements;
  Highlighter.UpdateAttributes;

  { 주의: <b>여기서 호스트에게 알린다.</b> 바로 위 <c>AddElements</c> 는 색표를 <b>비우고</b>
    아는 이름만 다시 담는다 — 호스트가 넣어 둔 요소(마크다운의 구문 색, 코드 블록 안
    언어별 색 따위)는 <b>그 순간 사라진다</b>. 테마를 바꾸면 그 색들이 조용히 없어지고,
    사용자에게는 「강조가 갑자기 풀렸다」로 보인다(실측 2026-09-08, LumiMD).
    주의: 알리는 자리가 여기라야 한다 — 호스트가 제 테마 훅에서 다시 칠하면 관찰자 순서에 따라
    <b>우리보다 먼저</b> 돌 수 있어 다시 지워진다. }
  if Assigned(FOnColorsRebuilt) then
  begin
    FOnColorsRebuilt(Self);
  end;

  // TTextEditorColors.DoChange 는 InDesign(csDesigning) 일 때만 OnChange 를 발화하므로
  // 런타임에는 여기서 TCustomTextEditor.UpdateColors + Invalidate 를 수동으로 재현한다.
  Color := Colors.EditorBackground;
  Fonts.Text.Color := Colors.EditorForeground;
  Fonts.CodeFoldingHint.Color := Colors.CodeFoldingHintText;
  Fonts.CompletionProposal.Color := Colors.CompletionProposalForeground;
  Fonts.LineNumbers.Color := Colors.LeftMarginLineNumbers;
  Fonts.Ruler.Color := Colors.RulerNumbers;
  Invalidate;
end;

{ ---- IAccessibleControl (UI Automation) ---- }

function TCodeEditor.UIARole: TUIARole;
begin
  Result := urDocument;
end;

function TCodeEditor.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCodeEditor.UIAValue: string;
begin
  Result := Text;
end;

function TCodeEditor.UIAPatterns: TUIAPatterns;
begin
  { 주의: upText 를 뺐다(2026-08-29). 프로바이더에 ITextProvider 구현이 없어,
    광고를 보고 TextPattern 을 요청한 클라이언트가 <b>있다고 믿고 실패</b>했다.
    조용히 이상해지는 종류다 — 광고는 약속이므로 지킬 수 있을 때만 한다.
    주의: TextPattern 을 구현하면 그때 다시 넣는다. 저시력 사용자에게
    "여기서부터 읽어줘"·"이 단락 다시"는 그것 없이는 불가능하다. }
  Result := [upValue, upScroll];
end;

function TCodeEditor.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCodeEditor.UIAInvoke;
begin
  // 문서는 Invoke 패턴 미지원 — 무동작.
end;

function TCodeEditor.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCodeEditor.UIAToggle;
begin
  // 문서는 Toggle 패턴 미지원 — 무동작.
end;

function TCodeEditor.UIAReadOnly: Boolean;
begin
  Result := ReadOnly;
end;

procedure TCodeEditor.UIASetValue(const AValue: string);
begin
  if not ReadOnly then
  begin
    SetText(AValue);
  end;
end;

function TCodeEditor.UIAElements: TUIAElements;
begin
  // 줄 단위 하위 요소는 노출하지 않는다 — 대용량 문서에서 요소 수가 폭증한다.
  // 내용은 UIAValue(Value 패턴)로 읽는다.
  Result := nil;
end;

procedure TCodeEditor.UIAElementInvoke(const AId: Integer);
begin
  // 하위 요소를 노출하지 않으므로 무동작.
end;

procedure TCodeEditor.UIAElementSelect(const AId: Integer);
begin
  // 하위 요소를 노출하지 않으므로 무동작.
end;

procedure TCodeEditor.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 하위 요소를 노출하지 않으므로 무동작.
end;

procedure TCodeEditor.UIAElementToggle(const AId: Integer);
begin
  // 하위 요소를 노출하지 않으므로 무동작.
end;

function TCodeEditor.UIASelected: Boolean;
begin
  Result := Focused;
end;

procedure TCodeEditor.UIASelectSelf;
begin
  if CanFocus then
  begin
    SetFocus;
  end;
end;

function TCodeEditor.UIARange: TUIARange;
begin
  // RangeValue 패턴 미지원(문서는 수치 범위가 아니다).
  Result := Default(TUIARange);
end;

procedure TCodeEditor.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCodeEditor.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCodeEditor.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;

procedure TCodeEditor.ApplyEditorFont(const ASizePt: Integer);
const
  { 설정이 비었을 때의 차례 — 앞엣것이 없으면 뒤로 내려간다. }
  FALLBACKS: array[0..2] of string = ('Cascadia Code', 'Consolas', 'Courier New');

  function FirstInstalled: string;
  begin
    for var LName in FALLBACKS do
    begin
      if Screen.Fonts.IndexOf(LName) >= 0 then
      begin
        Exit(LName);
      end;
    end;

    Result := FALLBACKS[High(FALLBACKS)];
  end;

begin
  var LSize := ASizePt;

  if LSize <= 0 then
  begin
    var LPx := TAppConfig.Default.ReadInteger('editor.fontSize', 14);

    if (LPx < 6) or (LPx > 48) then
    begin
      LPx := 14;
    end;

    LSize := Max(6, (LPx * 3) div 4);   { px -> pt }
  end;

  var LWanted := TAppConfig.Default.ReadString('editor.fontFamily', '');

  if (LWanted = '') or (Screen.Fonts.IndexOf(LWanted) < 0) then
  begin
    LWanted := FirstInstalled;
  end;

  Fonts.Text.Name := LWanted;
  Fonts.Text.Size := LSize;

  { 주의: <b>고정폭인지는 <u>입혀 본 뒤</u>라야 안다</b> — 글꼴 이름만으로는 알 수 없고,
    <see cref="FixedPitchFont"/> 는 편집기가 실제로 재어 둔 값이다(<c>'W'</c> 와 <c>'!'</c>).
    가변폭이면 셀 격자가 뜻을 잃어 긴 줄의 절반이 가로 스크롤로도 닿지 않는다. }
  if not FixedPitchFont then
  begin
    var LSafe := FirstInstalled;

    TLog.Instance.Warn(
      SRes(@STextEditorCodeEditorFontNotMonospaceFormat, [LWanted, LSafe]), 'Editor');

    Fonts.Text.Name := LSafe;
  end;

  Fonts.LineNumbers.Name := Fonts.Text.Name;
  Fonts.Minimap.Name := Fonts.Text.Name;
end;

function TCodeEditor.LoadHighlighter(const AName: string): Boolean;
begin
  Result := False;

  if AName = '' then
  begin
    Exit;
  end;

  var LPath := TPath.Combine(TPath.Combine(TAppInfo.Paths.Resources, 'editor', 'highlighters'),
    AName + '.json');

  if not TFile.Exists(LPath) then
  begin
    TLog.Instance.Warn(SRes(@STextEditorCodeEditorHighlighterFileMissing, [LPath]), 'Editor');

    Exit;
  end;

  { 주의: <b>읽다 실패해도 편집기를 무너뜨리지 않는다</b> — 강조는 <b>보조</b>이고, 정의 파일이
    깨졌다고 글을 못 고치게 만들 이유가 없다. 파생 셋이 저마다 <c>try..except</c> 로 감싸
    로그만 남기던 것을 여기로 옮겼다(그 동작을 바꾸지 않으려고 그대로 삼킨다 — 다시 던지면
    호출자가 전부 새 처리를 해야 한다). }
  try
    Highlighter.LoadFromFile(LPath);
    Result := True;

    { 주의: 색 파일은 <b>테마에 따라 둘</b>이다. 없으면 <c>ApplyThemeFromSCTheme</c> 가 칠해 둔
      것을 그대로 둔다 — 지우면 화면이 기본색으로 돌아간다. }
    var LColor := 'light.json';

    if IsDarkTheme then
    begin
      LColor := 'dark.json';
    end;

    var LColorPath := TPath.Combine(TPath.Combine(TAppInfo.Paths.Resources, 'editor', 'colors'), LColor);

    if TFile.Exists(LColorPath) then
    begin
      Highlighter.Colors.LoadFromFile(LColorPath);
    end;
  except
    on E: Exception do
    begin
      Result := False;

      TLog.Instance.Warn(SRes(@STextEditorCodeEditorHighlighterReadFailed, [LPath, E.ClassName, E.Message]), 'Editor');
    end;
  end;
end;

procedure TCodeEditor.ThemeChanged;
begin
  inherited; // TCustomControl.ThemeChanged (Invalidate)

  ApplyThemeColors;
end;

// ---------------------------------------------------------------------------
// Markers
// ---------------------------------------------------------------------------
// ---------------------------------------------------------------------------
// Lint
// ---------------------------------------------------------------------------

procedure TCodeEditor.DoCompletionProposalExecute(var AParams: TCompletionProposalParams);
begin
  inherited;

  if Assigned(FOnComplete) then
  begin
    FOnComplete(AParams);
  end;
end;

function TCodeEditor.GetFindController: TEditorFindController;
begin
  { 주의: <b>처음 쓸 때 만든다</b> — 찾지 않는 편집기에 만들어 둘 값이 없다. }
  if not Assigned(FFindController) then
  begin
    FFindController := TEditorFindController.Create(Self);
  end;

  Result := FFindController;
end;

function TCodeEditor.CreateFindDialog(AMode: TFindDialogMode): TEditorFindDialog;
begin
  { 주의: <c>AOwnsController = False</c> — 컨트롤러는 편집기가 쥔다(선언부 주석). }
  Result := FFindDialogClass.CreateFor(FindController, AMode, False);
end;

procedure TCodeEditor.ShowFindDialog(AMode: TFindDialogMode; const AInitialText: string);
begin
  { 주의: 모드가 바뀌면 창을 다시 짓는다 — 「찾기」로 연 창에는 바꿀 칸이 아예 없다. }
  if Assigned(FFindDialog) and (FFindDialog.Mode <> AMode) then
  begin
    FreeAndNil(FFindDialog);
  end;

  if not Assigned(FFindDialog) then
  begin
    FFindDialog := CreateFindDialog(AMode);
  end;

  if not Assigned(FFindDialog) then
  begin
    Exit;
  end;

  var LText := AInitialText;

  { 주의: <b>고른 글이 있으면 그것으로 연다</b> — 낱말을 고르고 Ctrl+F 를 누르는 손버릇이다.
    주의: 여러 줄이 고른 상태면 쓰지 않는다 — 찾을 말로 쓰기에 말이 안 된다. }
  if (LText = '') and SelectionAvailable and (SelectionStartPosition.Line = SelectionEndPosition.Line) then
  begin
    LText := SelectedText;
  end;

  FFindDialog.ShowFor(LText);
end;

procedure TCodeEditor.DoPaintScrollBarOverview(const ABarRect, ATrack: TRect);
const
  { 표식 두께·폭 — 96DPI 기준 논리값. 북마크(2px)보다 조금 굵게 해 눈에 먼저 들어오게 한다. }
  MARK_H_96 = 3;
  { 급한 차례대로 <b>나중에</b> 그린다 — 뒤엣것이 위에 온다. }
  ORDER: array[0..2] of TEditorMarkerSeverity = (esHint, esWarning, esError);
begin
  inherited;

  var LThick := Max(MulDiv(MARK_H_96, CurrentPPI, 96), 2);

  { 호스트 표식: 오른쪽 레인, 문제 표식보다 먼저(밑에) }
  if (Length(FOverviewMarks) > 0) and not ATrack.IsEmpty and (Lines.Count > 0) then
  begin
    var LHostLane := ScrollBarOverviewLane(ABarRect);

    if LHostLane.Width >= 1 then
    begin
      for var LMark in FOverviewMarks do
      begin
        var LMarkY := ScrollBarBookmarkY(ATrack, LMark.Line);
        D2D.FillRect(Rect(LHostLane.Left, LMarkY, LHostLane.Right, LMarkY + LThick), LMark.Color);
      end;
    end;
  end;

  if not FGutterIssueIcons or (FMarkers.Count = 0) or ATrack.IsEmpty or (Lines.Count < 1) then
  begin
    Exit;
  end;

  { 주의: <b>오른쪽 레인에 찍는다 — 왼쪽은 북마크가 쓴다.</b> 같은 자리에 얹으면 <b>둘 중 하나가
    덮인다</b>(처음에 그렇게 짰다가 프로브로 잡았다). VS Code 의 오버뷰 룰러도 표식 종류마다
    <b>레인</b>을 나눠 쓴다 — 같은 줄에 둘이 있어도 둘 다 보여야 한다.
    가르는 셈은 <c>ScrollBarOverviewLane</c> 하나에 있다(여기서 절반을 다시 세지 않는다). }
  var LLane := ScrollBarOverviewLane(ABarRect);

  if LLane.Width < 1 then
  begin
    Exit;
  end;

  for var LPass := Low(ORDER) to High(ORDER) do
  begin
    for var LPair in FMarkers do
    begin
      var LSeverity: TEditorMarkerSeverity;

      { 주의: <c>LPair.Key</c> 는 0 기준 줄이고 <see cref="LineWorstSeverity"/> 는 1 기준을 받는다. }
      if not LineWorstSeverity(LPair.Key + 1, LSeverity) or (LSeverity <> ORDER[LPass]) then
      begin
        Continue;
      end;

      var LY := ScrollBarBookmarkY(ATrack, LPair.Key);

      D2D.FillRect(Rect(LLane.Left, LY, LLane.Right, LY + LThick),
        MarkerSeverityColor(LSeverity));
    end;
  end;
end;

function TCodeEditor.MarkerMessagesForLine(const ALine: Integer): string;
begin
  Result := '';

  var LList: TList<TEditorMarker>;

  if not FMarkers.TryGetValue(ALine, LList) or (LList = nil) then
  begin
    Exit;
  end;

  for var LMarker in LList do
  begin
    if Result <> '' then
    begin
      Result := Result + '<br>';
    end;

    if LMarker.Title <> '' then
    begin
      Result := Result + '<b>' + LMarker.Title + '</b><br>';
    end;

    Result := Result + LMarker.Message;
  end;

  if Result = '' then
  begin
    Exit;
  end;

  { 주의: <b>몇 행인지 먼저 말한다.</b> 본문 호버는 가리키는 자리가 곧 답이지만, 스크롤바에서는
    그 표식이 문서 어디인지 알 길이 없다 — 그것을 안 적으면 「무슨 문제인가」는 알아도
    「어디로 가야 하나」는 여전히 모른다. }
  Result := SRes(@STextEditorCodeEditorMarkerMessagesForLine, [ALine + 1]) + Result;
end;

function TCodeEditor.OverviewMarkerLineAt(const X, Y: Integer; out ALine: Integer): Boolean;
begin
  Result := False;
  ALine := -1;

  if not FGutterIssueIcons or (FMarkers.Count = 0) then
  begin
    Exit;
  end;

  var LTrack := ScrollBarOverviewTrack;

  if LTrack.IsEmpty or not PtInRect(LTrack, Point(X, Y)) then
  begin
    Exit;
  end;

  { 표식 두께가 3px 이라 그것만 받으면 손이 떨리는 만큼 놓친다 — 위아래로 조금 넉넉히. }
  var LSlack := Max(MulDiv(4, CurrentPPI, 96), 3);
  var LBest := MaxInt;

  { 주의: <b>같은 자에 맞춘다</b> — 그리는 쪽(<see cref="DoPaintScrollBarOverview"/>)과 같은
    <c>ScrollBarBookmarkY</c> 를 쓴다. 여기서 비율을 다시 세면 보이는 자리와 반응하는 자리가
    어긋나고, 그 어긋남은 문서가 길어질수록 커진다. }
  for var LPair in FMarkers do
  begin
    var LDist := Abs(ScrollBarBookmarkY(LTrack, LPair.Key) - Y);

    if (LDist <= LSlack) and (LDist < LBest) then
    begin
      LBest := LDist;
      ALine := LPair.Key;
      Result := True;
    end;
  end;
end;

procedure TCodeEditor.UpdateOverviewHint(const X, Y: Integer);
begin
  var LLine := -1;

  if not OverviewMarkerLineAt(X, Y, LLine) then
  begin
    LLine := -1;
  end;

  { 같은 표식 위에서는 아무것도 하지 않는다 — 아래 CancelHint 가 툴팁을 걷으므로,
    움직일 때마다 지나가면 <b>뜨자마자 사라지기</b>를 되풀이한다. }
  if LLine = FOverviewHintLine then
  begin
    Exit;
  end;

  FOverviewHintLine := LLine;

  if LLine < 0 then
  begin
    Hint := '';
  end
  else
  begin
    Hint := MarkerMessagesForLine(LLine);
  end;

  ShowHint := Hint <> '';

  { 주의: 이미 떠 있는 툴팁은 <c>Hint</c> 를 갈아 끼워도 <b>스스로 바뀌지 않는다</b> — 한 번
    걷어야 다음 멈춤에서 새 글로 다시 뜬다. }
  Application.CancelHint;
end;

procedure TCodeEditor.MouseMove(AShift: TShiftState; X, Y: Integer);
begin
  inherited;

  if not UpdateRunMarkHint(X, Y) and not UpdateGlyphHint(X, Y) and not UpdateLineChangeHint(X, Y) then
  begin
    UpdateOverviewHint(X, Y);
  end;
end;

function TCodeEditor.LineGlyphIndex(const ALine: Integer): Integer;
begin
  for var LIndex := 0 to High(FLineGlyphs) do
  begin
    if FLineGlyphs[LIndex].Line = ALine then
    begin
      Exit(LIndex);
    end;
  end;

  Result := -1;
end;

{ 그 자리(거터 표시 칸)에 표식이 있는 줄(0부터), 없으면 -1 — 칸의 가로 자리는 마지막으로 그린 때의 것 }
function TCodeEditor.LineGlyphAt(const X, Y: Integer): Integer;
begin
  Result := -1;

  if (Length(FLineGlyphs) = 0) or (FGlyphRight <= FGlyphLeft) or (X < FGlyphLeft) or (X >= FGlyphRight) then
  begin
    Exit;
  end;

  var LLine := PixelsToTextPosition(FGlyphRight + 1, Y).Line;

  if LineGlyphIndex(LLine) >= 0 then
  begin
    Result := LLine;
  end;
end;

function TCodeEditor.UpdateGlyphHint(const X, Y: Integer): Boolean;
begin
  var LLine := LineGlyphAt(X, Y);
  Result := LLine >= 0;

  { 같은 표식 위에서는 아무것도 하지 않는다(UpdateLineChangeHint 와 같다) }
  if LLine = FGlyphHintLine then
  begin
    Exit;
  end;

  var LWasShown := FGlyphHintLine >= 0;
  FGlyphHintLine := LLine;

  if LLine < 0 then
  begin
    if LWasShown then
    begin
      Hint := '';
      ShowHint := False;
      Application.CancelHint;
    end;

    Exit;
  end;

  Hint := FLineGlyphs[LineGlyphIndex(LLine)].Hint;
  ShowHint := Hint <> '';
  Application.CancelHint;
end;

{ 줄 차례로 늘어선 것에서 찾는다 — 그리는 줄마다 묻는다 }
function TCodeEditor.RunMarkIndex(const ALine: Integer): Integer;
begin
  var LLow := 0;
  var LHigh := High(FRunMarks);

  while LLow <= LHigh do
  begin
    Result := (LLow + LHigh) div 2;

    if FRunMarks[Result].Line = ALine then
      Exit;

    if FRunMarks[Result].Line < ALine then
      LLow := Result + 1
    else
      LHigh := Result - 1;
  end;

  Result := -1;
end;

function TCodeEditor.LineNoteIndex(const ALine: Integer): Integer;
begin
  for var LIndex := 0 to High(FLineNotes) do
    if FLineNotes[LIndex].Line = ALine then
      Exit(LIndex);

  Result := -1;
end;

function TCodeEditor.RunMarkAt(const X, Y: Integer): Integer;
begin
  Result := -1;

  if (Length(FRunMarks) = 0) or (X < FRunMarkLeft) or (X >= FRunMarkRight) then
    Exit;

  var LLine := PixelsToTextPosition(LeftMargin.MarksPanel.Width + 1, Y).Line;

  if RunMarkIndex(LLine) < 0 then
    Exit;

  for var I := 0 to Bookmarks.Count - 1 do
    if Bookmarks[I].Visible and (Bookmarks[I].Line = LLine) then
      Exit;

  Result := LLine;
end;

function TCodeEditor.LineNoteAt(const X, Y: Integer): Integer;
begin
  Result := -1;

  for var I := 0 to High(FLineNotes) do
    if PtInRect(FLineNoteRects[I], Point(X, Y)) and (PixelsToTextPosition(X, Y).Line = FLineNotes[I].Line) then
      Exit(FLineNotes[I].Line);
end;

function TCodeEditor.UpdateRunMarkHint(const X, Y: Integer): Boolean;
begin
  var LLine := RunMarkAt(X, Y);
  Result := LLine >= 0;

  if LLine = FRunHintLine then
    Exit;

  FRunHintLine := LLine;
  { 옆의 표식들이 제 툴팁을 다시 걸게 한다 }
  FGlyphHintLine := -1;
  Hint := if Result then FRunMarks[RunMarkIndex(LLine)].Hint else '';
  ShowHint := Hint <> '';
  Application.CancelHint;
end;

procedure TCodeEditor.SetRunMarks(const AMarks: TArray<TEditorRunMark>);
begin
  if (Length(AMarks) = 0) and (Length(FRunMarks) = 0) then
    Exit;

  FRunMarks := Copy(AMarks);
  FRunHintLine := -1;
  Invalidate;
end;

procedure TCodeEditor.SetLineNotes(const ANotes: TArray<TEditorLineNote>);
begin
  if (Length(ANotes) = 0) and (Length(FLineNotes) = 0) then
    Exit;

  FLineNotes := Copy(ANotes);
  FLineNoteRects := nil;
  SetLength(FLineNoteRects, Length(FLineNotes));
  FPaintedNote := -1;
  Invalidate;
end;

procedure TCodeEditor.AgeRunMarks;
begin
  var LChanged := False;

  for var I := 0 to High(FRunMarks) do
    if not FRunMarks[I].IsOld and (FRunMarks[I].Kind in [rmPassed, rmFailed, rmSkipped]) then
    begin
      FRunMarks[I].IsOld := True;
      LChanged := True;
    end;

  for var I := 0 to High(FLineNotes) do
    if not FLineNotes[I].IsOld then
    begin
      FLineNotes[I].IsOld := True;
      LChanged := True;
    end;

  if LChanged then
    Invalidate;
end;

{ 다시 훑을 때까지의 자리 — 지운 줄의 것은 없앤다 }
procedure TCodeEditor.DoLinesShifted(const AIndex, ACount: Integer);

  function Moved(const ALine: Integer): Integer;
  begin
    if ALine < AIndex then
      Result := ALine
    else if (ACount < 0) and (ALine < AIndex - ACount) then
      Result := -1
    else
      Result := ALine + ACount;
  end;

begin
  inherited;

  if Length(FRunMarks) > 0 then
  begin
    var LKept := 0;
    for var I := 0 to High(FRunMarks) do
    begin
      var LLine := Moved(FRunMarks[I].Line);
      if LLine < 0 then
        Continue;
      FRunMarks[LKept] := FRunMarks[I];
      FRunMarks[LKept].Line := LLine;
      Inc(LKept);
    end;
    SetLength(FRunMarks, LKept);
  end;

  if Length(FLineNotes) > 0 then
  begin
    var LKept := 0;
    for var I := 0 to High(FLineNotes) do
    begin
      var LLine := Moved(FLineNotes[I].Line);
      if LLine < 0 then
        Continue;
      FLineNotes[LKept] := FLineNotes[I];
      FLineNotes[LKept].Line := LLine;
      Inc(LKept);
    end;
    SetLength(FLineNotes, LKept);
    FLineNoteRects := nil;
    SetLength(FLineNoteRects, LKept);
    FPaintedNote := -1;
  end;
end;

{ 돌린 적 없음: 빈 세모, 도는 중: 점, 통과: 체크, 실패: 가위표, 건너뜀: 줄 — 색이 안 보여도 모양으로 갈린다 }
procedure TCodeEditor.PaintRunMark(const AMark: TEditorRunMark; const ARect: TRect);
const
  SIZE_96 = 8;
  OLD_ALPHA = 0.4;
begin
  var LRight := ARect.Right - MulDiv(1, CurrentPPI, 96);
  var LSize := Min(Min(Max(MulDiv(SIZE_96, CurrentPPI, 96), ARect.Height * 2 div 5), ARect.Height), ARect.Width div 2);
  if LSize < 4 then
    Exit;

  FRunMarkLeft := ARect.Left + ARect.Width div 2;
  FRunMarkRight := ARect.Right;
  var LCenterX := LRight - LSize div 2 - 1;
  var LCenterY := ARect.Top + ARect.Height div 2;
  var LHalf := LSize div 2;
  var LAlpha: Single := if AMark.IsOld then OLD_ALPHA else 1.0;
  var LWidth: Single := Max(1.0, LSize / 6);
  var LPlain := Colors.LeftMarginLineNumbers;

  case AMark.Kind of
    rmNotRun:
      begin
        var LLeft := LCenterX - LHalf * 3 div 4;
        D2D.DrawLine(LLeft, LCenterY - LHalf, LLeft, LCenterY + LHalf, LPlain, 1.0, LWidth * 0.75);
        D2D.DrawLine(LLeft, LCenterY - LHalf, LCenterX + LHalf, LCenterY, LPlain, 1.0, LWidth * 0.75);
        D2D.DrawLine(LLeft, LCenterY + LHalf, LCenterX + LHalf, LCenterY, LPlain, 1.0, LWidth * 0.75);
      end;
    rmRunning:
      D2D.FillCircle(LCenterX, LCenterY, Max(2, LHalf * 2 div 3), Vcl.Themes.Theme('accent'));
    rmPassed:
      D2D.DrawCheckmark(LCenterX, LCenterY, LSize + 1, Vcl.Themes.Theme('status.success'), LAlpha, LWidth * 1.3);
    rmFailed:
      D2D.DrawClose(LCenterX, LCenterY, LSize, Vcl.Themes.Theme('status.danger'), LAlpha, LWidth * 1.3);
    rmSkipped:
      D2D.DrawLine(LCenterX - LHalf, LCenterY, LCenterX + LHalf, LCenterY, LPlain, LAlpha, LWidth * 1.3);
  end;
end;

procedure TCodeEditor.SetOverviewMarks(const AMarks: TArray<TEditorOverviewMark>);
begin
  if (Length(AMarks) = 0) and (Length(FOverviewMarks) = 0) then
  begin
    Exit;
  end;

  FOverviewMarks := Copy(AMarks);
  Invalidate;
end;

procedure TCodeEditor.SetLineGlyphs(const AGlyphs: TArray<TEditorLineGlyph>);
begin
  FLineGlyphs := Copy(AGlyphs);
  FGlyphHintLine := -1;
  Invalidate;
end;

procedure TCodeEditor.MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);
begin
  if (AButton = mbLeft) and (AShift * [ssShift, ssCtrl, ssAlt] = []) then
  begin
    var LIndex := -1;

    if Assigned(FOnLineChangeClick) then
    begin
      LIndex := LineChangeAt(X, Y);
    end;

    if LIndex >= 0 then
    begin
      FOnLineChangeClick(Self, LIndex, ClientToScreen(Point(X, Y)));

      Exit;
    end;

    { 실행 표시, 줄 끝의 결과 글 }
    if Assigned(FOnRunMarkClick) then
    begin
      var LRunLine := RunMarkAt(X, Y);
      if LRunLine >= 0 then
      begin
        FOnRunMarkClick(Self, LRunLine, ClientToScreen(Point(X, Y)));

        Exit;
      end;
    end;

    if Assigned(FOnLineNoteClick) then
    begin
      var LNoteLine := LineNoteAt(X, Y);
      if LNoteLine >= 0 then
      begin
        FOnLineNoteClick(Self, LNoteLine);

        Exit;
      end;
    end;

    { 줄 표식(재정의) }
    if Assigned(FOnLineGlyphClick) then
    begin
      var LGlyphLine := LineGlyphAt(X, Y);
      if LGlyphLine >= 0 then
      begin
        FOnLineGlyphClick(Self, LGlyphLine, ClientToScreen(Point(X, Y)));

        Exit;
      end;
    end;

    { 전구: 마지막으로 그린 자리, 캐럿이 그 줄에 있을 때만 }
    if Assigned(FOnLightBulbClick) and (FBulbLine >= 0) and (FBulbLine = TextPosition.Line) and
      PtInRect(FBulbRect, Point(X, Y)) then
    begin
      FOnLightBulbClick(Self);

      Exit;
    end;

    { 주의: 자리는 마지막으로 그린 때의 것이다 — 캐럿이 다른 줄로 갔으면 그 글은 이미 지워졌으므로 받지 않는다. }
    if Assigned(FOnLineEndClick) and (FLineEndHitLine >= 0) and (FLineEndHitLine = TextPosition.Line) and
      PtInRect(FLineEndHitRect, Point(X, Y)) then
    begin
      FOnLineEndClick(Self, FLineEndHitLine);

      Exit;
    end;
  end;

  inherited;
end;

function TCodeEditor.LineChangeAt(const X, Y: Integer): Integer;
begin
  Result := -1;

  if (Length(FLineChanges) = 0) or (FLineChangeBarRight <= FLineChangeBarLeft) then
  begin
    Exit;
  end;

  { 띠는 몇 px 라 그대로 받으면 맞히기 어렵다 — 양옆으로 넓혀 받는다(96DPI 기준 3px). }
  var LSlack := MulDiv(3, CurrentPPI, 96);

  if (X < FLineChangeBarLeft - LSlack) or (X >= FLineChangeBarRight + LSlack) then
  begin
    Exit;
  end;

  var LLine := PixelsToTextPosition(FLineChangeBarRight + 1, Y).Line;

  if (LLine >= 0) and (LLine <= High(FLineChangeOf)) and (FLineChangeOf[LLine] >= 0) then
  begin
    Exit(FLineChangeOf[LLine]);
  end;

  { 지운 표시는 줄 사이에 선다 — 그 줄의 위, 또는 바로 위 줄의 아래를 눌러도 받는다. }
  if (LLine >= 0) and (LLine <= High(FLineDeletedOf)) and (FLineDeletedOf[LLine] >= 0) then
  begin
    Exit(FLineDeletedOf[LLine]);
  end;

  if (LLine + 1 >= 0) and (LLine + 1 <= High(FLineDeletedOf)) and (FLineDeletedOf[LLine + 1] >= 0) then
  begin
    Exit(FLineDeletedOf[LLine + 1]);
  end;
end;

procedure TCodeEditor.SetLineChanges(const AValue: TLineChanges);
begin
  FLineChanges := Copy(AValue);
  FLineChangeOf := nil;
  FLineDeletedOf := nil;

  var LCount := Lines.Count;

  SetLength(FLineChangeOf, LCount);
  SetLength(FLineDeletedOf, LCount + 1);

  for var I := 0 to LCount - 1 do
  begin
    FLineChangeOf[I] := -1;
  end;

  for var I := 0 to LCount do
  begin
    FLineDeletedOf[I] := -1;
  end;

  for var I := 0 to High(FLineChanges) do
  begin
    var LChange := FLineChanges[I];

    if LChange.Kind = lckDeleted then
    begin
      if (LChange.Line >= 0) and (LChange.Line <= LCount) then
      begin
        FLineDeletedOf[LChange.Line] := I;
      end;

      Continue;
    end;

    for var LLine := System.Math.Max(0, LChange.Line) to System.Math.Min(LCount - 1, LChange.Line + LChange.Count - 1) do
    begin
      FLineChangeOf[LLine] := I;
    end;
  end;

  FLineChangeHintIndex := -1;
  Invalidate;
end;

function TCodeEditor.UpdateLineChangeHint(const X, Y: Integer): Boolean;
begin
  var LIndex := -1;

  if Assigned(FOnLineChangeHint) then
  begin
    LIndex := LineChangeAt(X, Y);
  end;

  Result := LIndex >= 0;

  { 같은 표시 위에서는 아무것도 하지 않는다 — 툴팁을 걷었다 다시 띄우기를 되풀이하지 않게(UpdateOverviewHint 와 같다). }
  if LIndex = FLineChangeHintIndex then
  begin
    Exit;
  end;

  var LWasShown := FLineChangeHintIndex >= 0;
  FLineChangeHintIndex := LIndex;

  if LIndex < 0 then
  begin
    if LWasShown then
    begin
      Hint := '';
      ShowHint := False;
      Application.CancelHint;
    end;

    Exit;
  end;

  var LHint := '';
  FOnLineChangeHint(Self, LIndex, LHint);
  Hint := LHint;
  ShowHint := LHint <> '';
  Application.CancelHint;
end;

procedure TCodeEditor.DoPaintGutterRow(const ALine: Integer; const ARowRect: TRect;
  const AIsFirstRow, AIsLastRow: Boolean);
const
  { 띠 폭·지운 표시의 반높이 — 96DPI 기준 논리값. }
  BAR_W_96 = 2;
  WEDGE_H_96 = 4;
begin
  inherited;

  var LBarW := System.Math.Max(1, MulDiv(BAR_W_96, CurrentPPI, 96));
  var LGapLeft := ARowRect.Right - GutterGap;
  var LLeft := LGapLeft;

  if GutterGap < LBarW + 1 then
  begin
    LLeft := LGapLeft - LBarW;
  end;

  FLineChangeBarLeft := LLeft;
  FLineChangeBarRight := LLeft + LBarW;

  if Length(FLineChanges) = 0 then
  begin
    Exit;
  end;

  var LIndex := ALine - 1;

  if (LIndex >= 0) and (LIndex <= High(FLineChangeOf)) and (FLineChangeOf[LIndex] >= 0) then
  begin
    var LColor := Vcl.Themes.Theme('accent');

    if FLineChanges[FLineChangeOf[LIndex]].Kind = lckAdded then
    begin
      LColor := Vcl.Themes.Theme('status.success');
    end;

    // 여백 바탕 쪽으로 절반 섞는다 — 상태색 그대로는 글보다 눈에 먼저 들어온다(사용자 지시 2026-10-09).
    LColor := BlendColor(LColor, Colors.LeftMarginBackground, 0.5);
    D2D.FillRect(Rect(LLeft, ARowRect.Top, LLeft + LBarW, ARowRect.Bottom), LColor);
  end;

  { 주의: 지운 표시는 <b>줄 사이</b>에 선 쐐기다 — 그 줄의 첫 행 윗변, 끝 뒤에서 지웠으면 마지막 줄의 마지막 행 아랫변.
    거터는 행마다 클립하지 않으므로 경계를 넘어 그려도 잘리지 않는다. }
  var LWedgeH := System.Math.Max(3, MulDiv(WEDGE_H_96, CurrentPPI, 96));
  var LWedgeW := LBarW * 2;
  var LDanger := Vcl.Themes.Theme('status.danger');

  if AIsFirstRow and (LIndex >= 0) and (LIndex <= High(FLineDeletedOf)) and (FLineDeletedOf[LIndex] >= 0) then
  begin
    D2D.FillTriangle(Point(LLeft, ARowRect.Top - LWedgeH), Point(LLeft + LWedgeW, ARowRect.Top),
      Point(LLeft, ARowRect.Top + LWedgeH), LDanger);
  end;

  if AIsLastRow and (LIndex = Lines.Count - 1) and (Lines.Count <= High(FLineDeletedOf)) and
    (FLineDeletedOf[Lines.Count] >= 0) then
  begin
    D2D.FillTriangle(Point(LLeft, ARowRect.Bottom - LWedgeH), Point(LLeft + LWedgeW, ARowRect.Bottom),
      Point(LLeft, ARowRect.Bottom + LWedgeH), LDanger);
  end;
end;

procedure TCodeEditor.DoLineEndTextPainted(const ALine: Integer; const ARect: TRect);
begin
  inherited;

  if (FPaintedNote >= 0) and (FPaintedNote <= High(FLineNotes)) and (FLineNotes[FPaintedNote].Line = ALine - 1) then
  begin
    FLineNoteRects[FPaintedNote] := ARect;
    FPaintedNote := -1;

    Exit;
  end;

  if ALine - 1 = FLineEndHostLine then
  begin
    FLineEndHitLine := ALine - 1;
    FLineEndHitRect := ARect;
  end
  else
  if ALine - 1 = FLineEndHitLine then
  begin
    { 이 줄의 끝 글이 이제 호스트 것이 아니다(문제 글이 이겼다) — 누름을 받지 않는다. }
    FLineEndHitLine := -1;
  end;
end;

function TCodeEditor.MarkerSeverityColor(const ASeverity: TEditorMarkerSeverity): TColor;
begin
  case ASeverity of
    esError:
      Result := clRed;
    esWarning:
      { 주의: <c>TColor</c> 는 <b>BGR</b> 이다 — 여기 웹 색 <c>$FFA500</c> 을 그대로 적으면 파랑이 된다. }
      Result := $0000A5FF;
  else
    Result := clBlue;
  end;
end;

function TCodeEditor.LineWorstSeverity(const ALine: Integer;
  out ASeverity: TEditorMarkerSeverity): Boolean;
begin
  Result := False;
  ASeverity := esHint;

  var LList: TList<TEditorMarker>;

  { 주의: <c>FMarkers</c> 의 열쇠는 <b>0 기준</b>이다(<c>SetMarkers</c> 가 그렇게 담는다). }
  if not FMarkers.TryGetValue(ALine - 1, LList) then
  begin
    Exit;
  end;

  for var LMarker in LList do
  begin
    { 주의: 열거형 값이 <b>1·2·4·8</b> 이라 그냥 견주면 나쁜 쪽이 크다(선언부 참조). }
    if not Result or (LMarker.Severity > ASeverity) then
    begin
      ASeverity := LMarker.Severity;
      Result := True;
    end;
  end;
end;

procedure TCodeEditor.SetIssueInlineMessage(const AValue: Boolean);
begin
  if FIssueInlineMessage = AValue then
  begin
    Exit;
  end;

  FIssueInlineMessage := AValue;
  Invalidate;
end;

procedure TCodeEditor.SetGutterIssueIcons(const AValue: Boolean);
begin
  if FGutterIssueIcons = AValue then
  begin
    Exit;
  end;

  FGutterIssueIcons := AValue;

  Invalidate;
end;

{ 거터의 표시 칸에 이 줄의 문제 표식을 그린다.

  주의: <b>글리프가 아니라 <u>점</u>이다.</b> 표시 칸은 96DPI 기준 20px 이고 그 자리는 이미
  북마크 캡이 쓰고 있다 — 거기에 느낌표·삼각형을 욱여넣으면 무슨 모양인지 알아볼 수 없는
  얼룩이 된다. 점은 <b>작아도 색이 읽힌다</b>(빨강·주황·파랑), 그리고 사용자가 알아야 할
  것은 「이 줄에 무엇이 있다」와 「얼마나 나쁜가」 둘뿐이다. 무엇인지는 밑줄에 마우스를
  올리면 말해 주고, 목록 패널이 한꺼번에 보여 준다.

  주의: <b>왼쪽에 붙인다</b> — 북마크 캡은 <c>Bookmarks.LeftMargin</c>(기본 2)부터 칸을 거의 다
  쓰므로, 겹치는 줄에서는 캡이 이 점을 덮는다(호출 순서로 그렇게 정했다 — 코어의
  <c>DoPaintLineGutter</c> 주석). 왼쪽 끝에 두면 캡의 둥근 모서리 바깥으로 <b>살짝 비쳐</b>
  둘 다 있다는 것이 그래도 읽힌다. }
procedure TCodeEditor.DoPaintLineGutter(const ALine: Integer; const ARect: TRect);
const
  { 점 지름·왼쪽 여백 — 96DPI 기준 논리값이다(쓰는 자리에서 배율로 올린다). }
  DOT_D_96 = 6;
  DOT_X_96 = 1;
  { 이보다 작아지면 점이 아니라 티끌이라 색도 안 읽힌다 — 그럴 바엔 그리지 않는다. }
  DOT_MIN = 3;
begin
  inherited;

  if Length(FRunMarks) > 0 then
  begin
    var LRun := RunMarkIndex(ALine - 1);
    if LRun >= 0 then
      PaintRunMark(FRunMarks[LRun], ARect);
  end;

  { 전구: 캐럿 줄에 고칠 수 있는 문제가 있으면 점 대신 — 노란 알과 회색 받침, 누를 자리를 적어 둔다 }
  if (ALine - 1 = TextPosition.Line) then
  begin
    FBulbLine := -1;
    var LFixable := False;
    var LList: TList<TEditorMarker>;
    if Assigned(FOnLightBulbClick) and FMarkers.TryGetValue(ALine - 1, LList) then
      for var LMarker in LList do
        if Length(LMarker.Fixes) > 0 then
          LFixable := True;
    if LFixable then
    begin
      var LSize := Min(ARect.Height - 2, Max(ARect.Width - 2, MulDiv(8, CurrentPPI, 96)));
      var LLeft := ARect.Left + 1;
      var LTop := ARect.Top + (ARect.Height - LSize) div 2;
      var LBulb := (LSize * 2) div 3;
      D2D.FillCircle(LLeft + LSize div 2, LTop + LBulb div 2 + 1, LBulb div 2 + 1, TColor($00C8F0));
      D2D.FillRect(Rect(LLeft + LSize div 2 - LBulb div 4, LTop + LBulb, LLeft + LSize div 2 + LBulb div 4 + 1, LTop + LSize),
        TColor($808080));
      FBulbLine := ALine - 1;
      FBulbRect := Rect(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom);
      Exit;
    end;
  end;

  { 주의: <b>줄 높이를 따라 키운다 — <c>CurrentPPI</c> 만으로는 모자란다.</b> 앱의 글자 확대는
    <c>ScaleBy</c> 로 오므로 <c>CurrentPPI</c> 를 <b>바꾸지 않는다</b>(Vcl.Controls 의 그 주석).
    DPI 만 보면 크게 키운 글자 사이에 <b>점만 옛 크기로</b> 남아 티끌이 된다. }
  var LX := ARect.Left + MulDiv(DOT_X_96, CurrentPPI, 96);
  var LD := Min(Max(MulDiv(DOT_D_96, CurrentPPI, 96), ARect.Height div 3), ARect.Right - LX);
  var LCenterX := LX + LD div 2;
  var LCenterY := ARect.Top + ARect.Height div 2;

  { 줄 표식(재정의): 문제 점이 없는 줄에 — 위 삼각형은 조상 것을 재정의, 아래는 후손이 재정의 }
  var LGlyph := LineGlyphIndex(ALine - 1);
  if LGlyph >= 0 then
  begin
    FGlyphLeft := ARect.Left;
    FGlyphRight := ARect.Right;
    var LDotted: TEditorMarkerSeverity;
    if not (FGutterIssueIcons and (FMarkers.Count > 0) and LineWorstSeverity(ALine, LDotted)) then
    begin
      if LD < DOT_MIN then
        Exit;
      var LHalf := LD div 2;
      var LBoth := FLineGlyphs[LGlyph].Overrides and FLineGlyphs[LGlyph].Overridden;
      var LGap := Max(1, MulDiv(1, CurrentPPI, 96));
      var LHeight := Min(ARect.Height, Max(2, LD * 3 div 4));
      if LBoth then
        LHeight := Min(LHeight, (ARect.Height - LGap) div 2);
      if LHeight < 2 then
        Exit;
      var LRadius := Min(CurrentPPI / 192, LHeight / 6);
      var LTop := LCenterY - LHeight div 2;
      if LBoth then
        LTop := LCenterY - LHeight - LGap div 2;
      if FLineGlyphs[LGlyph].Overrides then
        D2D.FillTriangleSoft(Point(LCenterX, LTop), Point(LCenterX + LHalf, LTop + LHeight),
          Point(LCenterX - LHalf, LTop + LHeight), TColor($C07830), LRadius);
      if FLineGlyphs[LGlyph].Overridden then
      begin
        if LBoth then
          Inc(LTop, LHeight + LGap);
        D2D.FillTriangleSoft(Point(LCenterX - LHalf, LTop), Point(LCenterX + LHalf, LTop),
          Point(LCenterX, LTop + LHeight), TColor($3C9A3C), LRadius);
      end;
      Exit;
    end;
  end;

  if not FGutterIssueIcons or (FMarkers.Count = 0) then
  begin
    Exit;
  end;

  var LSeverity: TEditorMarkerSeverity;

  if not LineWorstSeverity(ALine, LSeverity) then
  begin
    Exit;
  end;

  if LD < DOT_MIN then
  begin
    Exit;
  end;

  D2D.FillCircle(LCenterX, LCenterY, LD div 2,
    MarkerSeverityColor(LSeverity));
end;

{ 마커가 있는 자리들을 <b>줄·칸 차례</b>로 모은다. 같은 자리는 한 번만 담는다. }
function TCodeEditor.IssuePositions: TArray<TEditorPosition>;
begin
  Result := nil;

  for var LPair in FMarkers do
  begin
    for var LMarker in LPair.Value do
    begin
      var LPos: TEditorPosition;

      LPos.Line := LMarker.Range.StartLine;
      LPos.Column := LMarker.Range.StartColumn;

      var LFound := False;

      for var LHave in Result do
      begin
        if (LHave.Line = LPos.Line) and (LHave.Column = LPos.Column) then
        begin
          LFound := True;

          Break;
        end;
      end;

      if not LFound then
      begin
        Result := Result + [LPos];
      end;
    end;
  end;

  TArray.Sort<TEditorPosition>(Result, TComparer<TEditorPosition>.Construct(
    function(const A, B: TEditorPosition): Integer
    begin
      Result := A.Line - B.Line;

      if Result = 0 then
      begin
        Result := A.Column - B.Column;
      end;
    end));
end;

function TCodeEditor.Issues: TArray<TEditorMarker>;
begin
  Result := nil;

  for var LPair in FMarkers do
  begin
    for var LMarker in LPair.Value do
    begin
      { 주의: <b>시작 줄에 선 것만</b> 담는다 — 여러 줄짜리 마커는 줄마다 등록돼 있다(선언부 주석). }
      if LPair.Key = LMarker.Range.StartLine - 1 then
      begin
        Result := Result + [LMarker];
      end;
    end;
  end;

  TArray.Sort<TEditorMarker>(Result, TComparer<TEditorMarker>.Construct(
    function(const A, B: TEditorMarker): Integer
    begin
      Result := A.Range.StartLine - B.Range.StartLine;

      if Result = 0 then
      begin
        Result := A.Range.StartColumn - B.Range.StartColumn;
      end;
    end));
end;

function TCodeEditor.IssueCount: Integer;
begin
  Result := Length(IssuePositions);
end;

function TCodeEditor.GoToNextIssue(AForward: Boolean): Boolean;
begin
  var LAll := IssuePositions;

  Result := Length(LAll) > 0;

  if not Result then
  begin
    Exit;
  end;

  { 주의: <c>TextPosition</c> 은 0 기준, 마커는 1 기준이다 — 여기서 한 번만 맞춘다. }
  var LNow := TextPosition;
  var LLine := LNow.Line + 1;
  var LChar := LNow.Char + 1;
  var LPick := -1;

  if AForward then
  begin
    for var I := 0 to High(LAll) do
    begin
      if (LAll[I].Line > LLine) or ((LAll[I].Line = LLine) and (LAll[I].Column > LChar)) then
      begin
        LPick := I;

        Break;
      end;
    end;

    { 뒤에 없으면 <b>처음으로 되돌아 감는다</b>(선언부 주석). }
    if LPick < 0 then
    begin
      LPick := 0;
    end;
  end
  else
  begin
    for var I := High(LAll) downto 0 do
    begin
      if (LAll[I].Line < LLine) or ((LAll[I].Line = LLine) and (LAll[I].Column < LChar)) then
      begin
        LPick := I;

        Break;
      end;
    end;

    if LPick < 0 then
    begin
      LPick := High(LAll);
    end;
  end;

  { 주의: <b>화면 가운데</b>에 놓는다 — 문제만 보이고 그 앞뒤가 안 보이면 무엇이 잘못됐는지 모른다. }
  { 주의: <c>GoToLineAndSetPosition</c> 의 줄은 <b>0 기준</b>이다(<c>TextPosition.Line</c> 과 같다) — 마커는 1 기준이라
    빼서 넘긴다. 빼지 않아 늘 한 줄 아래로 갔다(실측 2026-10-06, LumiIss: 7행 오류에서 8행으로). }
  GoToLineAndSetPosition(LAll[LPick].Line - 1, LAll[LPick].Column, rpMiddle);
end;

procedure TCodeEditor.ClearLint;
begin
  { 주의: <b>세대를 올려 돌고 있는 검사를 버린다</b> — 그러지 않으면 방금 지운 마커를 그 검사가
    도로 앉힌다. }
  Inc(FLintGeneration);
  ClearMarkers;
end;

procedure TCodeEditor.DoLanguageRescan;
begin
  inherited;

  RunLint;
end;

procedure TCodeEditor.Lint;
begin
  RunLint;
end;

procedure TCodeEditor.RunLint;
var
  { 주의: <b>클로저가 잡는 변수는 <u>인라인 선언이 아니라</u> <c>var</c> 블록이다</b>(CLAUDE.md).
    인라인 변수를 익명 메서드가 캡처하면 컴파일이 막힌다.
    주의: <c>LProc</c> 에 <b>타입을 적는다</b> — <c>var LProc := FOnLint</c> 로 두면 델파이가
      「함수를 <b>부른</b> 결과」로 읽어 «Not enough actual parameters» 가 난다(실측). }
  LLines: TArray<string>;
  LGeneration: Integer;
  LToken: IAliveToken;
  LProc: TLintProc;
begin
  if not FLintEnabled or not Assigned(FOnLint) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  { 주의: <b>줄을 <u>지금</u> 베껴 둔다.</b> 워커는 잠시 뒤에 도는데 그때 <c>Lines</c> 는 이미
    다른 글일 수 있고, 무엇보다 <b>VCL 객체라 워커가 만지면 안 된다</b>. 배열 하나를 뜨는
    값은 규칙을 다 도는 값에 비하면 없는 것과 같다. }
  SetLength(LLines, Lines.Count);

  for var I := 0 to Lines.Count - 1 do
  begin
    LLines[I] := Lines[I];
  end;

  Inc(FLintGeneration);

  LGeneration := FLintGeneration;
  LToken := FLintAlive;
  LProc := FOnLint;

  { 주의: <c>System.Async.</c> 로 한정한다 — 다른 유닛에도 <c>Run</c> 이 있어 <c>E2250 no overloaded
    version of 'Run'</c> 이 난다(<c>System.Global</c>·<c>System.Settings</c> 를 uses 에 들이면서 드러났다).
    한정하면 그 다툼이 사라지고 어느 <c>Run</c> 인지도 읽는 사람에게 보인다. }
  System.Async.TAsync.Run(
    procedure
    begin
      { 주의: <b>취소는 <u>세대 비교</u>다</b> — 사람이 계속 치면 새 검사가 걸리고, 그 순간부터
        이 검사의 결과는 옛 글의 것이라 쓸 수 없다. 규칙이 긴 루프에서 이따금 물어본다. }
      var LMarkers: TArray<TEditorMarker> := LProc(LLines,
        function: Boolean
        begin
          Result := not LToken.Alive or (LGeneration <> FLintGeneration);
        end);

      TAsync.PostAlive(LToken,
        procedure
        begin
          { 주의: <b>늦게 도착한 결과는 버린다.</b> 이 검사가 도는 동안 사람이 더 쳤으면 세대가
            달라져 있다 — 그대로 앉히면 <b>앞의 결과가 새 결과를 덮어</b> 엉뚱한 줄에 밑줄이
            남는다(줄이 줄어든 문서에서 특히 눈에 띈다). }
          if LGeneration <> FLintGeneration then
          begin
            Exit;
          end;

          SetMarkers(LMarkers);
        end);
    end, nil);
end;

function TCodeEditor.MarkerMessagesAt(const ATextPosition: TTextEditorTextPosition): string;
begin
  Result := '';

  if FMarkers.Count = 0 then
  begin
    Exit;
  end;

  var LList: TList<TEditorMarker>;

  if not FMarkers.TryGetValue(ATextPosition.Line, LList) then
  begin
    Exit;
  end;

  { 주의: <b>줄·칸 셈이 두 가지다</b> — <c>TTextEditorTextPosition</c> 은 0 기준, 마커의
    <c>Range</c> 는 1 기준이다. 여기서 한 번만 맞춘다. }
  var LLine1 := ATextPosition.Line + 1;
  var LChar1 := ATextPosition.Char + 1;

  for var LMarker in LList do
  begin
    var LFrom := 1;
    var LTo := MaxInt;

    if LLine1 = LMarker.Range.StartLine then
    begin
      LFrom := LMarker.Range.StartColumn;
    end;

    if LLine1 = LMarker.Range.EndLine then
    begin
      LTo := LMarker.Range.EndColumn;
    end;

    if (LChar1 >= LFrom) and (LChar1 <= LTo) then
    begin
      { 주의: <b>겹친 마커는 줄을 바꿔 잇는다</b> — 한 자리에 문제가 둘일 수 있고, 먼저 찾은 것만
        보이면 나머지는 있는 줄도 모른다. }
      if Result <> '' then
      begin
        Result := Result + '<br>';
      end;

      { 주의: <b>이름과 까닭을 나눠 보인다</b>(사용자 지시 2026-09-15). 한 줄로 이어 붙이면
        「무슨 문제인가」와 「왜 문제인가」가 뭉개져, 급히 볼 때 어느 쪽도 눈에 안 들어온다.
        주의: <c>THintWindow</c> 가 <c>&lt;b&gt;</c>·<c>&lt;br&gt;</c> 를 렌더한다 — 평문 툴팁이면
        태그가 그대로 보이므로, 마크업을 쓰는 이상 <b>줄바꿈도 태그로</b> 맞춘다. }
      if LMarker.Title <> '' then
      begin
        Result := Result + '<b>' + LMarker.Title + '</b><br>';
      end;

      Result := Result + LMarker.Message;
      if Length(LMarker.Fixes) > 0 then
      begin
        Result := Result + '<br><i>' + (if FQuickFixHint <> '' then FQuickFixHint else SQuickFixHint) + '</i>';
      end;
    end;
  end;
end;

function TCodeEditor.LineMarkerFixes(const ALine: Integer): TArray<TEditorMarkerFix>;
begin
  Result := nil;
  var LList: TList<TEditorMarker>;
  if FMarkers.TryGetValue(ALine, LList) then
    for var LMarker in LList do
      Result := Result + LMarker.Fixes;
end;

function TCodeEditor.MarkerFixesAt(const ALine, AChar: Integer): TArray<TEditorMarkerFix>;
begin
  Result := nil;
  var LList: TList<TEditorMarker>;
  if not FMarkers.TryGetValue(ALine, LList) or (LList = nil) then
  begin
    Exit;
  end;

  var LLine1 := ALine + 1;
  for var LMarker in LList do
  begin
    if Length(LMarker.Fixes) = 0 then
    begin
      Continue;
    end;

    var LFrom := 1;
    var LTo := MaxInt;
    if LLine1 = LMarker.Range.StartLine then
    begin
      LFrom := LMarker.Range.StartColumn;
    end;

    if LLine1 = LMarker.Range.EndLine then
    begin
      LTo := LMarker.Range.EndColumn;
    end;

    if (AChar >= LFrom) and (AChar <= LTo) then
    begin
      Result := Result + LMarker.Fixes;
    end;
  end;
end;

procedure TCodeEditor.ApplyMarkerFix(const AFix: TEditorMarkerFix);
begin
  if (AFix.Range.StartLine < 1) or (AFix.Range.EndLine > Lines.Count) then
  begin
    Exit;
  end;

  BeginUndoBlock;
  try
    var LStart: TTextEditorTextPosition;
    LStart.Char := AFix.Range.StartColumn;
    LStart.Line := AFix.Range.StartLine - 1;
    var LEnd: TTextEditorTextPosition;
    LEnd.Char := AFix.Range.EndColumn;
    LEnd.Line := AFix.Range.EndLine - 1;
    // 주의: 캐럿부터 옮긴다 — 시작과 끝이 같은(끼워 넣기) 범위는 선택이 생기지 않아, 글이 지정한 자리가 아니라
    //   직전 캐럿 자리에 들어갔다(CTE 추출에서 WITH 가 문장 머리가 아닌 JOIN 뒤에 붙었다).
    TextPosition := LStart;
    SelectionStartPosition := LStart;
    SelectionEndPosition := LEnd;
    SelectedText := AFix.NewText;
  finally
    EndUndoBlock;
  end;
end;

function TCodeEditor.GetHoverInfo(const AWord: string): string;
begin
  Result := inherited GetHoverInfo(AWord);

  if Result <> '' then
  begin
    Exit;
  end;

  Result := MarkerMessagesAt(HoverTextPosition);

  if (Result = '') and Assigned(FOnHoverInfo) then
  begin
    FOnHoverInfo(Self, HoverTextPosition, False, Result);
  end;
end;

function TCodeEditor.HasHoverInfoAt(const ATextPosition: TTextEditorTextPosition): Boolean;
begin
  { 주의: <b>같은 함수로 찾는다</b> — 「뜰까」와 「무엇이 뜰까」가 다른 셈을 쓰면, 타이머는 도는데
    내용이 비어 <b>아무 일도 안 일어나는</b> 자리가 생긴다(반대도 마찬가지다). }
  Result := MarkerMessagesAt(ATextPosition) <> '';

  if not Result and Assigned(FOnHoverInfo) then
  begin
    var LInfo := '';
    FOnHoverInfo(Self, ATextPosition, True, LInfo);
    Result := LInfo <> '';
  end;
end;

function TCodeEditor.DoGetLineEndText(const ALine: Integer; var AColor: TColor;
  var ABackColor: TColor): string;
begin
  Result := inherited DoGetLineEndText(ALine, AColor, ABackColor);

  if Result = '' then
  begin
    Result := IssueLineEndText(ALine, AColor, ABackColor);
  end;

  if ALine - 1 = FLineEndHostLine then
  begin
    FLineEndHostLine := -1;
  end;

  FPaintedNote := -1;

  if (Result = '') and (Length(FLineNotes) > 0) then
  begin
    var LNote := LineNoteIndex(ALine - 1);
    if LNote >= 0 then
    begin
      Result := FLineNotes[LNote].Text;
      FPaintedNote := LNote;

      { 옛 결과는 줄 번호의 색으로, 판 없이 — 지금 것으로 읽히지 않게 }
      if not FLineNotes[LNote].IsOld then
      begin
        ABackColor := Vcl.Themes.Theme('status.danger');
        AColor := BlendColor(ABackColor, Colors.EditorForeground, 0.35);
      end;

      Exit;
    end;
  end;

  if (Result <> '') or not Assigned(FOnLineEndText) then
  begin
    Exit;
  end;

  FOnLineEndText(Self, ALine - 1, Result);

  if Result <> '' then
  begin
    FLineEndHostLine := ALine - 1;
  end;
end;

function TCodeEditor.IssueLineEndText(const ALine: Integer; var AColor: TColor;
  var ABackColor: TColor): string;
begin
  Result := '';

  if not FIssueInlineMessage or (FMarkers.Count = 0) then
  begin
    Exit;
  end;

  { 주의: <b>캐럿이 있는 줄만</b>(사용자 지시 2026-09-15). 모든 줄에 붙이는 방식(Error Lens 기본)은
      코드에는 맞아도 <b>산문에서는 글을 읽을 수 없게</b> 한다 — 문단마다 오른쪽에 글이 하나 더
      붙는 셈이다. 읽을 땐 물결만 보이고, 고치러 그 줄에 가면 까닭이 저절로 나온다. }
  if ALine <> TextPosition.Line + 1 then
  begin
    Exit;
  end;

  var LList: TList<TEditorMarker>;

  { 주의: <c>FMarkers</c> 의 열쇠는 <b>0 기준</b>이다. }
  if not FMarkers.TryGetValue(ALine - 1, LList) or (LList.Count = 0) then
  begin
    Exit;
  end;

  { 주의: <b>짧은 이름만 쓴다</b> — 줄 끝은 자리가 없다. 까닭은 호버와 문제 패널이 말한다.
    이름이 없는 마커(다른 린터)는 어쩔 수 없이 까닭을 쓴다. }
  for var LMarker in LList do
  begin
    if Result <> '' then
    begin
      Result := Result + ' · ';
    end;

    if LMarker.Title <> '' then
    begin
      Result := Result + LMarker.Title;
    end
    else
    begin
      Result := Result + LMarker.Message;
    end;
  end;

  var LSeverity: TEditorMarkerSeverity;

  if LineWorstSeverity(ALine, LSeverity) then
  begin
    { 주의: <b>색으로 등급을 말하는 것은 <u>판</u>이고, 글자는 읽히는 것이 먼저다.</b> 둘을 같은
      색으로 두면 옅은 판 위에 같은 색 글자가 올라가 <b>대비가 사라진다</b> — 판만 보이고
      글은 안 읽혔다(실측 2026-09-15). 글자는 본문 색을 그대로 쓴다. }
    ABackColor := MarkerSeverityColor(LSeverity);
    AColor := Colors.EditorForeground;
  end;
end;

procedure TCodeEditor.ClearMarkers;
begin
  for var LList in FMarkers.Values do
    LList.Free;

  FMarkers.Clear;
  Invalidate;

  { 주의: <c>SetMarkers</c> 도 이 함수를 먼저 부른다 — 거기서 다시 한 번 알리므로 <b>두 번</b> 오지만,
    「비었다 → 채워졌다」는 실제로 두 번 바뀐 것이 맞다(목록이 잠깐 비는 편이 거짓말보다 낫다). }
  if Assigned(FOnIssuesChanged) then
  begin
    FOnIssuesChanged(Self);
  end;
end;

procedure TCodeEditor.SetMarkers(const AMarkers: TArray<TEditorMarker>);
begin
  ClearMarkers;
  // 코어 D2D 진단 물결 밑줄도 함께 초기화 — 실제 렌더는 코어(TCustomTextEditor)가 담당한다.
  // (기존 FMarkers 표면은 OnCustomTokenAttribute 소비처 호환을 위해 그대로 유지한다.)
  ClearDiagnostics;

  for var LMarker in AMarkers do
  begin
    // 멀티라인 마커: 범위 내 모든 줄(0-base)에 등록해 각 줄에서 렌더되도록 한다.
    var LFrom := LMarker.Range.StartLine - 1;
    var LTo   := LMarker.Range.EndLine - 1;
    if LTo < LFrom then
      LTo := LFrom;

    var LWaveColor := MarkerSeverityColor(LMarker.Severity);

    for var LLine0 := LFrom to LTo do
    begin
      var LList: TList<TEditorMarker>;
      if not FMarkers.TryGetValue(LLine0, LList) then
      begin
        LList := TList<TEditorMarker>.Create;
        FMarkers.Add(LLine0, LList);
      end;

      LList.Add(LMarker);

      // 줄별 유효 컬럼 구간(0-base, 배타): 시작 줄 [StartColumn-1, 줄끝) / 끝 줄 [0, EndColumn-1) /
      // 중간 줄 [0, 줄끝). 끝(줄끝)은 코어 렌더가 줄 길이로 클램프하도록 MaxInt 로 넘긴다.
      var LStartCol := 0;
      var LEndCol := MaxInt;
      if LLine0 = LMarker.Range.StartLine - 1 then
        LStartCol := LMarker.Range.StartColumn - 1;
      if LLine0 = LMarker.Range.EndLine - 1 then
        LEndCol := LMarker.Range.EndColumn - 1;

      AddDiagnostic(LLine0, LStartCol, LEndCol, LWaveColor, LMarker.Faded);
    end;
  end;

  Invalidate;

  { 주의: <b>여기서 한 번 더 알린다.</b> 위에서 <c>ClearMarkers</c> 를 지나며 이미 한 번 갔지만
    그때는 <b>목록이 빈 상태</b>였다 — 그것만 믿는 쪽은 새 결과를 영영 못 본다.
    「비었다 → 채워졌다」는 실제로 두 번 바뀐 것이 맞다(목록이 한 프레임 비는 편이 거짓말보다 낫다). }
  if Assigned(FOnIssuesChanged) then
  begin
    FOnIssuesChanged(Self);
  end;
end;

// ---------------------------------------------------------------------------
// Decorations
// ---------------------------------------------------------------------------
function TCodeEditor.AddDecoration(
  const AStartLine, AStartCol, AEndLine, AEndCol: Integer;
  const AClassName: string; const AOptionsJson: string): Integer;
var
  LDeco: TDecoration;
begin
  LDeco.StartLine   := AStartLine;
  LDeco.StartColumn := AStartCol;
  LDeco.EndLine     := AEndLine;
  LDeco.EndColumn   := AEndCol;
  LDeco.ClassName   := AClassName;

  Result := FNextDecoId;
  Inc(FNextDecoId);

  FDecorations.Add(Result, LDeco);
  Invalidate;
end;

procedure TCodeEditor.RemoveDecoration(const AId: Integer);
begin
  FDecorations.Remove(AId);
  Invalidate;
end;

procedure TCodeEditor.ClearDecorations;
begin
  FDecorations.Clear;
  Invalidate;
end;

procedure TCodeEditor.SetLinkHighlight(const ALine0, AStartChar, AEndChar: Integer);
begin
  // 같은 구간이면 재그리기 생략(호버 이동 시 매 픽셀마다 Invalidate 되는 것 방지).
  if (FLinkLine = ALine0) and (FLinkStartChar = AStartChar) and (FLinkEndChar = AEndChar) then
  begin
    Exit;
  end;

  FLinkLine      := ALine0;
  FLinkStartChar := AStartChar;
  FLinkEndChar   := AEndChar;
  Invalidate;
end;

procedure TCodeEditor.ClearLinkHighlight;
begin
  if FLinkLine < 0 then
  begin
    Exit;
  end;

  FLinkLine      := -1;
  FLinkStartChar := 0;
  FLinkEndChar   := 0;
  Invalidate;
end;

function TCodeEditor.ApplyPrettyComment(const AComment: string; var AForeground: TColor;
  var AStyles: TFontStyles): Boolean;
const
  TAGS: array[0..4] of string = ('TODO', 'FIXME', 'HACK', 'NOTE', 'BUG');
begin
  Result := False;

  // AComment 는 '//' 부터 시작하는 줄 주석 텍스트.
  var LTrim := AComment.TrimLeft;
  if not LTrim.StartsWith('//') then
  begin
    Exit;
  end;

  // '//' 이후의 첫 의미 문자/키워드로 마커를 판별한다.
  var LRest := LTrim.Substring(2).TrimLeft;
  if LRest = '' then
  begin
    Exit;   // 빈 '//' 는 일반 주석
  end;

  // 주석 처리된 코드(// // ...) — 취소선 + 흐림
  if LRest.StartsWith('//') then
  begin
    AForeground := TColor($00787878);   // 회색 RGB(120,120,120)
    AStyles := AStyles + [fsStrikeOut];
    Result := True;
    Exit;
  end;

  case LRest.Chars[0] of
    '!':
    begin
      AForeground := TColor($003030E0);   // 빨강 RGB(224,48,48)
      Result := True;
    end;
    '?':
    begin
      AForeground := TColor($00E09030);   // 파랑 RGB(48,144,224)
      Result := True;
    end;
    '*':
    begin
      AForeground := TColor($005ABE5A);   // 초록 RGB(90,190,90)
      Result := True;
    end;
  end;

  if Result then
  begin
    Exit;
  end;

  // TODO/FIXME/HACK/NOTE/BUG (대소문자 무시) → 주황
  for var LTag in TAGS do
  begin
    if LRest.StartsWith(LTag, True) then
    begin
      AForeground := TColor($002896E6);   // 주황 RGB(230,150,40)
      Result := True;
      Exit;
    end;
  end;
end;

function TCodeEditor.FindLineCommentStart(const ALineText: string): Integer;
begin
  Result := -1;

  var LInStr := #0;   // 0 = 문자열 밖, 그 외 = 여는 따옴표 문자
  var I := 1;         // string 은 1-based
  while I <= ALineText.Length do
  begin
    var LCh := ALineText[I];
    if LInStr <> #0 then
    begin
      if LCh = '\' then
      begin
        Inc(I);   // 이스케이프 문자 건너뜀
      end
      else
      if LCh = LInStr then
      begin
        LInStr := #0;
      end;
    end
    else
    begin
      if (LCh = '"') or (LCh = '''') or (LCh = '`') then
      begin
        LInStr := LCh;
      end
      else
      if (LCh = '/') and (I < ALineText.Length) and (ALineText[I + 1] = '/') then
      begin
        Result := I - 1;   // 0-based 시작 위치
        Exit;
      end;
    end;

    Inc(I);
  end;
end;

function TCodeEditor.DoGetPrettyCommentColor(const ALineText: string; const ATokenPos: Integer;
  const ADefault: TColor; var AStyles: TFontStyles; out AApplied: Boolean): TColor;
begin
  AApplied := False;
  Result := ADefault;

  if not FPrettyComments then
  begin
    Exit;
  end;

  var LCommentCol := FindLineCommentStart(ALineText);   // 0-based, -1 = 없음
  if LCommentCol < 0 then
  begin
    Exit;   // 이 줄에 줄 주석 없음
  end;

  if ATokenPos < LCommentCol then
  begin
    Exit;   // 주석 시작 이전 토큰(코드) — 그대로
  end;

  // 주석 시작(//)부터의 텍스트로 마커를 판별한다.
  var LComment := ALineText.Substring(LCommentCol);
  var LFg := ADefault;
  if ApplyPrettyComment(LComment, LFg, AStyles) then
  begin
    AApplied := True;
    Result := LFg;
  end;
end;

// ---------------------------------------------------------------------------
// Language registration
// ---------------------------------------------------------------------------
procedure TCodeEditor.RegisterLanguage(const ALangId, AMonarchJson: string);
begin
  var LReport: string;
  var LConverted := ConvertMonarch(AMonarchJson, ALangId, LReport);

  var LStream := TStringStream.Create(LConverted, TEncoding.UTF8);
  try
    Highlighter.LoadFromStream(LStream);
  finally
    LStream.Free;
  end;
end;

procedure TCodeEditor.RegisterTheme(const AId, AJson: string);
begin
  var LTmpFile := TPath.GetTempFileName;
  try
    TFile.WriteAllText(LTmpFile, AJson, TEncoding.UTF8);
    Highlighter.Colors.LoadFromFile(LTmpFile);
  finally
    if TFile.Exists(LTmpFile) then
      TFile.Delete(LTmpFile);
  end;
end;

procedure TCodeEditor.RegisterSnippets(const ALangId, ASnippetsJson: string);
begin
  // VSCode snippet format:
  //   { "name": { "prefix": "keyword", "body": ["line1", "line2"], "description": "..." } }
  // Best-effort parse; on any exception, silently ignore.
  try
    var LObj := TJsonHelper.TryParseObj(ASnippetsJson);
    if not Assigned(LObj) then
      Exit;

    try
      for var LPair in LObj do
      begin
        if (LObj.Types[LPair.Name] <> jdtObject) then
          Continue;

        var LSnippetObj := LObj.O[LPair.Name];
        var LPrefix     := LSnippetObj.Str('prefix');
        var LDesc       := LSnippetObj.Str('description', LPair.Name);

        var LBodyText := '';

        { body 는 줄 배열이 표준이지만 한 줄 문자열로 적힌 것도 받아 준다. }
        if LSnippetObj.Contains('body') then
        begin
          if (LSnippetObj.Types['body'] = jdtArray) then
          begin
            var LBodyArr := LSnippetObj.A['body'];
            for var LI := 0 to LBodyArr.Count - 1 do
              LBodyText := LBodyText + LBodyArr.S[LI] + sLineBreak;
          end
          else
          begin
            LBodyText := LSnippetObj.S['body'];
          end;
        end;

        if LPrefix = '' then
          Continue;

        var LItem := CompletionProposal.Snippets.Items.Add;
        LItem.Keyword     := LPrefix;
        LItem.Description := LDesc;
        LItem.Snippet.Text := LBodyText;
      end;
    finally
      LObj.Free;
    end;
  except
    // パース失敗は無視
  end;
end;

// ---------------------------------------------------------------------------
// Keyboard macro (record / playback) — TTextEditorMacroRecorder 래핑
// SCEditor 의 매크로 기록/재생 기능을 네이티브로 이식.
// ---------------------------------------------------------------------------
procedure TCodeEditor.MacroRecordToggle;
begin
  if FMacro.State = msRecording then
    FMacro.Stop
  else
  begin
    if FMacro.State <> msStopped then
      FMacro.Stop;
    FMacro.RecordMacro(Self);
  end;
end;

procedure TCodeEditor.MacroPlay;
begin
  if FMacro.State <> msStopped then
    FMacro.Stop;

  if not FMacro.IsEmpty then
    FMacro.PlaybackMacro(Self);
end;

procedure TCodeEditor.MacroStop;
begin
  FMacro.Stop;
end;

function TCodeEditor.MacroState: TTextEditorMacroState;
begin
  Result := FMacro.State;
end;

function TCodeEditor.MacroIsEmpty: Boolean;
begin
  Result := FMacro.IsEmpty;
end;

procedure TCodeEditor.MacroSaveToFile(const AFileName: string);
begin
  FMacro.SaveToFile(AFileName);
end;

procedure TCodeEditor.MacroLoadFromFile(const AFileName: string);
begin
  if TFile.Exists(AFileName) then
    FMacro.LoadFromFile(AFileName);
end;

function MacroSlotPath(const ASlot: Integer): string;
begin
  Result := TPath.Combine(ExtractFilePath(ParamStr(0)),
    Format('macro_slot_%d.tmac', [ASlot]));
end;

procedure TCodeEditor.MacroSaveSlot(const ASlot: Integer);
begin
  MacroSaveToFile(MacroSlotPath(ASlot));
end;

procedure TCodeEditor.MacroLoadSlot(const ASlot: Integer);
begin
  MacroLoadFromFile(MacroSlotPath(ASlot));
end;

procedure TCodeEditor.ToggleBookmarkSlot(const ASlot: Integer);
begin
  // 현재 캐럿 위치에 해당 슬롯 북마크를 설정/해제(토글).
  ToggleBookmark(ASlot);
end;

procedure TCodeEditor.GoToBookmarkSlot(const ASlot: Integer);
begin
  // 해당 슬롯 북마크가 설정돼 있으면 그 위치로 이동(없으면 무동작).
  GoToBookmark(ASlot);
end;


{$REGION 'TCodeEditor (보기·찾기·편집 계약)'}
function TCodeEditor.CanView(ACommand: TViewCommand): Boolean;
begin
  Result := ACommand in [vwZoomIn, vwZoomOut, vwZoomReset, vwExpandAll, vwCollapseAll];
end;

procedure TCodeEditor.ExecuteView(ACommand: TViewCommand);
begin
  case ACommand of
    vwZoomIn:
      ZoomIn;
    vwZoomOut:
      ZoomOut;
    vwZoomReset:
      ZoomReset;
    vwExpandAll:
      ExpandAll;
    vwCollapseAll:
      CollapseAll;
  end;
end;

function TCodeEditor.CanFind(ACommand: TFindCommand): Boolean;
begin
  case ACommand of
    fdFind, fdFindNext, fdFindPrev, fdFindFirst:
      Result := Text <> '';
    fdReplace:
      Result := (Text <> '') and not ReadOnly;
  else
    Result := False;
  end;
end;

procedure TCodeEditor.ExecuteFind(ACommand: TFindCommand);
begin
  { 찾기 창을 닫으면 강조와 함께 찾던 말도 비워진다 — F3 은 그 말을 이어서 찾고, 강조는 다시 남기지 않는다 }
  if (ACommand in [fdFindNext, fdFindPrev]) and (SearchString = '') and Assigned(FFindController) and
    (FFindController.FindText <> '') then
  begin
    if ACommand = fdFindNext then
      FFindController.FindNext
    else
      FFindController.FindPrevious;
    if not (Assigned(FFindDialog) and FFindDialog.Visible) then
      FFindController.ClearHighlight;
    Exit;
  end;

  case ACommand of
    fdFind:
      ShowFindDialog(sfmFind);
    fdFindNext:
      FindNext;
    fdFindPrev:
      FindPrevious;
    fdReplace:
      ShowFindDialog(sfmReplace);
    fdFindFirst:
      if Search.SearchText = '' then
        ShowFindDialog(sfmFind)
      else
      begin
        MoveCaretToBeginning;
        FindNext;
      end;
  end;
end;

function TCodeEditor.CanCut: Boolean;
begin
  Result := SelectionAvailable and not ReadOnly;
end;

function TCodeEditor.CanCopy: Boolean;
begin
  Result := SelectionAvailable;
end;

function TCodeEditor.EditCanPaste: Boolean;
begin
  Result := not ReadOnly and CanPaste;
end;

function TCodeEditor.CanDelete: Boolean;
begin
  Result := SelectionAvailable and not ReadOnly;
end;

function TCodeEditor.CanSelectAll: Boolean;
begin
  Result := Text <> '';
end;

procedure TCodeEditor.EditCut;
begin
  CutToClipboard;
end;

procedure TCodeEditor.EditCopy;
begin
  CopyToClipboard;
end;

procedure TCodeEditor.EditPaste;
begin
  PasteFromClipboard;
end;

procedure TCodeEditor.EditDelete;
begin
  if CanDelete then
  begin
    DeleteSelection;
  end;
end;

procedure TCodeEditor.EditSelectAll;
begin
  SelectAll;
end;

function TCodeEditor.EditCanUndo: Boolean;
begin
  Result := not ReadOnly and CanUndo;
end;

function TCodeEditor.EditCanRedo: Boolean;
begin
  Result := not ReadOnly and CanRedo;
end;

procedure TCodeEditor.EditUndo;
begin
  DoUndo;
end;

procedure TCodeEditor.EditRedo;
begin
  DoRedo;
end;
{$ENDREGION}

var
  CodeEditorResStrings: array[0..6] of TResStringItem;

initialization
  CodeEditorResStrings[0].Res := @STextEditorCodeEditorIncludedHighlighterNotFound; CodeEditorResStrings[0].Name := 'STextEditorCodeEditorIncludedHighlighterNotFound';
  CodeEditorResStrings[1].Res := @STextEditorCodeEditorHighlighterNotFound; CodeEditorResStrings[1].Name := 'STextEditorCodeEditorHighlighterNotFound';
  CodeEditorResStrings[2].Res := @STextEditorCodeEditorFontNotMonospaceFormat; CodeEditorResStrings[2].Name := 'STextEditorCodeEditorFontNotMonospaceFormat';
  CodeEditorResStrings[3].Res := @STextEditorCodeEditorHighlighterFileMissing; CodeEditorResStrings[3].Name := 'STextEditorCodeEditorHighlighterFileMissing';
  CodeEditorResStrings[4].Res := @STextEditorCodeEditorHighlighterReadFailed; CodeEditorResStrings[4].Name := 'STextEditorCodeEditorHighlighterReadFailed';
  CodeEditorResStrings[5].Res := @STextEditorCodeEditorMarkerMessagesForLine; CodeEditorResStrings[5].Name := 'STextEditorCodeEditorMarkerMessagesForLine';
  CodeEditorResStrings[6].Res := @SQuickFixHint; CodeEditorResStrings[6].Name := 'SQuickFixHint';
  RegisterLangStrings('Vcl.TextEditor.CodeEditor', CodeEditorResStrings);

finalization
  UnregisterLangStrings(CodeEditorResStrings);

end.
