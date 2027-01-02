{$WARN WIDECHAR_REDUCED OFF} // CharInSet is slow in loops
unit Vcl.TextEditor;

(*
  Warning: this code is cut off from upstream (TTextEditor): do not sync.

  The relationship with the original project was ended. Upstream is not watched, received or merged. Features that
  are needed are made in this repository.

  · There is no common ancestor history, so git merge, rebase and cherry-pick are all impossible.
  · Rendering was replaced with D2D (TextEditor.D2DRenderer + TD2DCanvas), so the units that the paint path touches
    are structured differently from the original.
  · The result of the last full comparison (99 units) and "what was not taken and why" are in ../README.md.
    Read that record instead of repeating the same survey.

  Original copyright: Lasse Markus Rautiainen, MIT License, see ../LICENSE.
*)

{$I Vcl.TextEditor.Defines.inc}

interface

uses
  Winapi.Messages, Winapi.Windows, System.Classes, System.Contnrs, System.Generics.Collections, System.Math, System.SysUtils,
  System.UITypes, Vcl.WinControls, Vcl.Dialogs, Vcl.ExtCtrls, Vcl.WinForms, Vcl.Graphics, Vcl.StdCtrls,
  Vcl.TextEditor.ActiveLine, Vcl.TextEditor.Border, Vcl.TextEditor.Caret, Vcl.TextEditor.CodeFolding, Vcl.TextEditor.CodeFolding.Hint.Form,
  Vcl.TextEditor.CodeFolding.Ranges, Vcl.TextEditor.CodeFolding.Regions, Vcl.TextEditor.Colors, Vcl.TextEditor.CompletionProposal,
  Vcl.TextEditor.CompletionProposal.PopupWindow, Vcl.TextEditor.CompletionProposal.Snippets, Vcl.TextEditor.Consts, Vcl.TextEditor.Fonts, Vcl.TextEditor.Glyph,
  Vcl.Printers,        { IPrintable, TPrintPageInfo: the editor sits on the common SC printing }
  Vcl.Canvas,       { TCanvasBase: the canvas that printing receives (common to screen/printer/PDF) }
  Vcl.TextEditor.Highlighter, Vcl.TextEditor.Highlighter.Attributes, Vcl.TextEditor.HighlightLine,
  Vcl.TextEditor.KeyboardHandler, Vcl.TextEditor.KeyCommands, Vcl.TextEditor.LeftMargin, Vcl.TextEditor.Lines, Vcl.TextEditor.MacroRecorder, Vcl.TextEditor.Marks,
  Vcl.TextEditor.D2DRenderer, Vcl.TextEditor.MatchingPairs, Vcl.TextEditor.Minimap, Vcl.TextEditor.PaintHelper, Vcl.TextEditor.PartialLoad, Vcl.TextEditor.Replace, Vcl.TextEditor.RightMargin,
  Vcl.TextEditor.Ruler, Vcl.TextEditor.Scroll, Vcl.TextEditor.Search, Vcl.TextEditor.Search.Base, Vcl.TextEditor.Selection, Vcl.TextEditor.SkipRegions,
  Vcl.TextEditor.SpecialChars, Vcl.TextEditor.SyncEdit, Vcl.TextEditor.Tabs, Vcl.TextEditor.Types, Vcl.TextEditor.Undo, Vcl.TextEditor.Undo.List,
  Vcl.TextEditor.UnknownChars, Vcl.TextEditor.Utils, Vcl.TextEditor.WordWrap,
  Vcl.TextEditor.RowLayout,   { SC: pixel scrolling: row layout layer (line ↔ pixel) }
  Vcl.TextEditor.WrapRows,    { SC: word wrap: break computation and row range table }
  Vcl.Controls,
  Vcl.ScrollBarRenderer,
  Vcl.ScrollController,
  System.AtomicFile,
  Vcl.HintWindow
{$IFDEF TEXT_EDITOR_SPELL_CHECK}
  , Vcl.TextEditor.SpellCheck
{$ENDIF}
{$IFDEF ALPHASKINS}
  , acSBUtils, sCommonData
{$ENDIF};

const
  // Word wrap. A window message of the editor itself that defers OnWrapChanged to the message loop (not sent to
//   other windows).
  WM_SC_TEXTEDITOR_WRAPCHANGED = WM_APP + $2D1;

type
  TTextEditorDefaults = record
  const
    CanChangeSize = True;
    Cursor = crIBeam;
    FileMaxReadBufferSize = 524288;
    FileMinShowProgressSize = 4194304;
    Height = 150;
    LineSpacing = 0;
    MaxLength = 0;
    Options = [eoAutoIndent, eoDragDropEditing, eoLoadColors, eoLoadFontNames, eoLoadFontSizes, eoLoadFontStyles, eoShowNullCharacters, eoShowControlCharacters];
    OvertypeMode = omInsert;
    ParentColor = False;
    ParentFont = False;
    ReadOnly = False;
    TabStop = True;
    WantReturns = True;
    Width = 200;
    ZoomDivider = 0;
    ZoomPercentage = 100;
  end;

  /// <summary>Split box of the scroll bar: which way the handle for splitting is shown.</summary>
  /// <remarks>"Horizontal/vertical split" is not used because it is unclear whether it means the line or the panes:
  ///   they are named after how the panes are laid out.</remarks>
  TEditorSplitMode = (
    esmNone,
    esmTopBottom,
    esmLeftRight,
    esmBoth
  );

  /// <summary>Split direction: top/bottom (horizontal split line), left/right (vertical split line).</summary>
  TEditorSplitDirection = (
    esdTopBottom,
    esdLeftRight
  );

  /// <summary>The split box was dragged and dropped.</summary>
  /// <param name="ASender">The editor.</param>
  /// <param name="ADirection">Direction to split.</param>
  /// <param name="APosition">Where to put the split line, in editor client coordinates (Y for top/bottom, X for
  ///   left/right).</param>
  TEditorSplitBoxDropEvent = procedure(ASender: TObject; ADirection: TEditorSplitDirection;
    APosition: Integer) of object;

  { sync edit: a name of the block and where it is first }
  TSyncEditName = record
    Text: string;
    Position: TTextEditorTextPosition;
  end;

  TTextEditorAutoClosed = record
    Line: Integer;
    Tail: Integer;
    Token: Char;
  end;

  TCustomTextEditor = class abstract(TCustomControl, IPrintable)
  strict private type
    TTextEditorCaretHelper = record
      ShowAlways: Boolean;
      Offset: TPoint;
    end;

    TTextEditorCharacterCount = record
      Calculate: Boolean;
      Value: Integer;
    end;

    TTextEditorCodeFoldings = record
      AllRanges: TTextEditorAllCodeFoldingRanges;
      AnyCollapsed: Boolean;
      CollapsedBackup: TList<Integer>;
      DelayTimer: TTextEditorTimer;
      Exists: Boolean;
      HintForm: TTextEditorCodeFoldingHintForm;
      RangeFromLine: array of TTextEditorCodeFoldingRange;
      RangeToLine: array of TTextEditorCodeFoldingRange;
      Rescan: Boolean;
      TreeLine: array of Boolean;
    end;

    TTextEditorEvents = record
      OnAdditionalKeywords: TTextEditorAdditionalKeywordsEvent;
      OnAfterBookmarkPlaced: TTextEditorBookmarkPlacedEvent;
      OnAfterLoadFromStream: TTextEditorLoadFromStreamEvent;
      OnAfterDeleteBookmark: TTextEditorBookmarkDeletedEvent;
      OnAfterDeleteLine: TNotifyEvent;
      OnAfterDeleteMark: TNotifyEvent;
      OnAfterDeleteSelection: TNotifyEvent;
      OnAfterLineBreak: TNotifyEvent;
      OnAfterMarkPlaced: TNotifyEvent;
      OnBeforeDeleteMark: TTextEditorMarkEvent;
      OnBeforeMarkPlaced: TTextEditorMarkEvent;
      OnBeforeSaveToFile: TTextEditorSaveToFileEvent;
      OnCaretChanged: TTextEditorCaretChangedEvent;
      OnMinimapClose: TNotifyEvent;
      OnChainLinesChanged: TNotifyEvent;
      OnChainLinesChanging: TNotifyEvent;
      OnChainLinesCleared: TNotifyEvent;
      OnChainLinesDeleted: TStringListChangeEvent;
      OnChainLinesInserted: TStringListChangeEvent;
      OnChainLinesPutted: TStringListChangeEvent;
      OnChainRedoAdded: TNotifyEvent;
      OnChainUndoAdded: TNotifyEvent;
      OnChange: TNotifyEvent;
      OnChangeScale: TTexteditorChangeScaleEvent;
      OnCommandProcessed: TTextEditorProcessCommandEvent;
      OnCompletionProposalCanceled: TNotifyEvent;
      OnCompletionProposalExecute: TOnCompletionProposalExecute;
      OnCompletionProposalInserted: TOnCompletionProposalInserted;
      OnConceal: TTextEditorConcealEvent;
      OnConcealEx: TTextEditorConcealExEvent; // [SC] conceal that gives replacement characters
      OnCreateHighlighterStream: TTextEditorCreateHighlighterStreamEvent;
      OnCustomLineColors: TTextEditorCustomLineColorsEvent;
      OnCustomTokenAttribute: TTextEditorCustomTokenAttributeEvent;
      OnDropFiles: TTextEditorDropFilesEvent;
      OnFoldChanged: TNotifyEvent; // SC: synchronized folding of the left and right sides of the compare view
      OnHideProgressDialog: TNotifyEvent;
      OnKeyPressW: TTextEditorKeyPressWEvent;
      OnLeftMarginClick: TLeftMarginClickEvent;
      OnLinesDeleted: TStringListChangeEvent;
      OnLinesInserted: TStringListChangeEvent;
      OnLinesPutted: TStringListChangeEvent;
      OnLineInset: TTextEditorLineInsetEvent; // [SC]
      OnLineScale: TTextEditorLineScaleEvent; // [SC]
      OnLineSpans: TTextEditorLineSpansEvent; // [SC]
      OnLinkClick: TTextEditorLinkClickEvent;
      OnLoadingProgress: TTextEditorLoadingProgressEvent;
      OnModified: TNotifyEvent;
      OnMultiCaretChanged: TNotifyEvent;
      OnPaint: TTextEditorPaintEvent;
      OnPaintLineOverlay: TTextEditorLineOverlayEvent; // [SC]
      OnProcessCommand: TTextEditorProcessCommandEvent;
      OnProcessUserCommand: TTextEditorProcessCommandEvent;
      OnReplaceSearchCount: TTextEditorReplaceSearchCountEvent;
      OnReplaceText: TTextEditorReplaceTextEvent;
      OnRightMarginMouseUp: TNotifyEvent;
      OnSave: TNotifyEvent;
      OnScroll: TTextEditorScrollEvent;
      OnSearchEngineChanged: TNotifyEvent;
      OnSelectionChanged: TNotifyEvent;
      OnShowProgressDialog: TNotifyEvent;
      OnSnippetExecute: TTextEditorSnippetExecuteEvent;
    end;

    TTextEditorFile = record
      DateTime: TDateTime;
      FullName: string;
      HotName: string;
      Loaded: Boolean;
      MaxReadBufferSize: Integer;
      MinShowProgressSize: Int64;
      Name: string;
      Path: string;
      Saved: Boolean;
    end;


    TTextEditorLast = record
      DblClick: Cardinal;
      DeletedLine: Integer;
      Key: Word;
      LineNumberCount: Integer;
      MouseMovePoint: TPoint;
      Row: Integer;
      ShiftState: TShiftState;
      TopLine: Integer;
      ViewPosition: TTextEditorViewPosition;
    end;

    TTextEditorLineNumbers = record
      Cache: array of Integer;
      Count: Integer;
      ResetCache: Boolean;
      TopLine: Integer;
      VisibleCount: Integer;
    end;

    TTextEditorMatchingPairMatch = record
      CloseToken: string;
      CloseTokenPos: TTextEditorTextPosition;
      OpenToken: string;
      OpenTokenPos: TTextEditorTextPosition;
      TokenAttribute: TTextEditorHighlighterAttribute;
    end;

    TTextEditorMatchingPairTokenMatch = record
      Position: TTextEditorTextPosition;
      Token: string;
    end;

    TTextEditorMatchingPair = record
      MatchStack: array of TTextEditorMatchingPairTokenMatch;
      OpenDuplicate, CloseDuplicate: array of Integer;
      Current: TTextEditorMatchingTokenResult;
      CurrentMatch: TTextEditorMatchingPairMatch;
    end;

    // The minimap is drawn with D2D: the buffer, shadow and indicator bitmap fields of the GDI days are gone.
    TTextEditorMinimapHelper = record
      ClickOffsetY: Integer;
      Left: Integer;
      Right: Integer;
    end;

    /// <summary>
    ///   A range the host pointed out as "a word you can jump from". Shown with an underline and a hand cursor.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>Line</c> 0 means none. Character positions are 1-based, <c>EndChar</c> is exclusive.
    /// </remarks>
    TTextEditorLinkWord = record
      Line: Integer;
      StartChar: Integer;
      EndChar: Integer;
    end;

    TTextEditorMouse = record
      Down: TPoint;
      DownInText: Boolean;
      { Whether this press started in the empty area below the last line: used to tell whether dragging takes a
        block. Warning: <c>DownInText</c> cannot replace it: it is not updated on a press on the left gutter, so
        the value of an earlier press remains. }
      DownPastEnd: Boolean;
      IsScrolling: Boolean;
      OverURI: Boolean;
      ScrollCursors: array [0 .. 7] of HCursor;
      ScrollingPoint: TPoint;
      ScrollTimer: TTextEditorTimer;
      WheelAccumulator: Integer;
    end;

    TTextEditorMultiEdit = record
      Carets: TList<PTextEditorMultiCaretRecord>;
      Draw: Boolean;
      Position: TTextEditorViewPosition;
      SelectionAvailable: Boolean;
      Timer: TTextEditorTimer;
    end;

    TTextEditorOriginal = record
      Lines: TTextEditorLines;
      RedoList: TTextEditorUndoList;
      UndoList: TTextEditorUndoList;
    end;

    TTextEditorPosition = record
      CompletionProposal: TTextEditorViewPosition;
      SelectionStart: TTextEditorTextPosition;
      SelectionEnd: TTextEditorTextPosition;
      Text: TTextEditorTextPosition;
    end;



    // Native D2D scroll bar input state (thumb drag/hover). The GetV/HScrollBarRect family is the single source of
// geometry.
    TTextEditorScrollBarsState = record
      ControlHot: Boolean;      // Whether the pointer is anywhere over the control: for deciding the auto-hide display
      DragOffset: Integer;     // pointer offset inside the thumb at drag start (pixels along the scroll axis)
      HBarAreaHot: Boolean;     // horizontal track area (whole, including thumb) hovered: for deciding the expand stage
      HThumbDragging: Boolean;
      HThumbHot: Boolean;
      VBarAreaHot: Boolean;     // vertical track area (whole, including thumb) hovered: for deciding the auto-hide display
      VThumbDragging: Boolean;
      VThumbHot: Boolean;
    end;

    TTextEditorScrollHelper = record
      Delta: TPoint;
      HorizontalNeeded: Boolean;   // whether a horizontal bar is needed (overflow and FScroll.Bars allows): independent of auto-hide, the basis for
// rect/hit test/reservation decisions
      HorizontalPosition: Integer;
      HorizontalScrollMax: Integer;
      HorizontalVisible: Boolean;  // effective visibility of the horizontal bar (to draw) = Needed and (not auto-hide, or focus/track hover/drag):
// paint only
      IsScrolling: Boolean;
      PageWidth: Integer;
      Timer: TTextEditorTimer;
      VerticalNeeded: Boolean;     // whether a vertical bar is needed (overflow and FScroll.Bars allows): independent of auto-hide
      VerticalVisible: Boolean;    // effective visibility of the vertical bar (to draw): paint only
{$IFDEF ALPHASKINS}
      Wnd: TacScrollWnd;
{$ENDIF}
    end;

    TTextEditorState = record
      AltDown: Boolean;
      CanChangeSize: Boolean;
      ExecutingSelectionCommand: Boolean;
      Flags: TTextEditorStateFlags;
      Modified: Boolean;
      ReadOnly: Boolean;
      ReplaceCanceled: Boolean;
      UnknownChars: TTextEditorUnknownChars;
      URIOpener: Boolean;
      WantReturns: Boolean;
    end;

    TTextEditorSystemMetrics = record
      HorizontalDrag: Integer;
      VerticalDrag: Integer;
      VerticalScroll: Integer;
    end;

    TTextEditorToggleCase = record
      Cycle: TTextEditorCase;
      Text: string;
    end;

    TTextEditorTokenHelper = record
      Background: TColor;
      Border: TColor;
      CharsBefore: Integer;
      CustomBackgroundColor: Boolean;
      EmptySpace: TTextEditorEmptySpace;
      ExpandedCharsBefore: Integer;
      FontStyle: TFontStyles;
      Foreground: TColor;
      Length: Integer;
      Overhang: Boolean;
      RightToLeftToken: Boolean;
      Text: string;
      Underline: TTextEditorUnderline;
      UnderlineColor: TColor;
    end;

    // Diagnostic (syntax error and so on) wavy underline record: rendered directly in the D2D paint (loaded with
// AddDiagnostic).
    TTextEditorDiagnostic = record
      Line0: Integer;     // 0-based text line
      StartCol: Integer;  // 0-based start column
      EndCol: Integer;    // 0-based end column (exclusive)
      Color: TColor;
      Fade: Boolean;      // fade the text instead of a wavy line (unused code): covers it with a translucent background color
    end;

    TTextEditorZoom = record
      Divider: Integer;
      Percentage: Integer;
      Return: Boolean;
      InProgress: Boolean; // True during a Zoom() call: identifies things excluded from zoom, such as the minimap
    end;

    TTextEditorWordWrapLine = record
      ViewLength: array of Integer;
      Length: array of Integer;
      Width: array of Integer;
    end;

  strict private
    // class-level instance registry (CLAUDE.md convention: strict private + class var + class ctor/dtor)
    class var FInstances: TList<TCustomTextEditor>;
    class var FActiveEditor: TCustomTextEditor;
    class constructor Create;
    class destructor Destroy;
    class function GetEditor(const AIndex: Integer): TCustomTextEditor; static;
    class function GetEditorCount: Integer; static;
  strict private
    FActiveLine: TTextEditorActiveLine;
    FBookmarkAnimLine: Integer;        // line to pulse additionally (0-based), -1 = inactive
    FBookmarkAnimStartTick: Cardinal;  // pulse start time (GetTickCount)
    FBookmarkAnimTimer: TTextEditorTimer; // timer driving the pulse
    FBookmarkList: TTextEditorMarkList;
    FBorder: TTextEditorBorder;
{$IFDEF ALPHASKINS}
    FBoundLabel: TsBoundLabel;
{$ENDIF}
    FCaret: TTextEditorCaret;
    FCaretHelper: TTextEditorCaretHelper;
    FChainedEditor: TCustomTextEditor;
    FCharacterCount: TTextEditorCharacterCount;
    { the closing characters put in by themselves (MatchingPairs.AutoComplete) and not typed yet: the last one first out.
      Each by its line and what follows it there, itself included - typing before it does not move that }
    FAutoClosed: TArray<TTextEditorAutoClosed>;
    FCodeFolding: TTextEditorCodeFolding;
    FCodeFoldings: TTextEditorCodeFoldings;
    FColors: TTextEditorColors;
    FCompareLineNumberOffsetCache: array of Integer;
    FCompletionProposal: TTextEditorCompletionProposal;
    FCompletionProposalPopupWindow: TTextEditorCompletionProposalPopupWindow;
    FCompletionProposalTimer: TTextEditorTimer;
    FDiagnostics: TList<TTextEditorDiagnostic>; // load a syntax diagnostic wavy underline (rendered directly in the D2D paint)
    FDoubleClickTime: Cardinal;
    FEvents: TTextEditorEvents;
    FFile: TTextEditorFile;
    FFonts: TTextEditorFonts;
    FFontStyles: TTextEditorFontStyles;
    FHighlightedFoldRange: TTextEditorCodeFoldingRange;
    FHighlighter: TTextEditorHighlighter;
    { Warning: while borrowing through <c>ShareHighlighter</c>, the destructor does not free it. }
    FHighlighterShared: Boolean;
    FHighlightLine: TTextEditorHighlightLine;
    FHookedCommandHandlers: TObjectList;

    { Print layout: PreparePrint measures and PrintPage uses. If the two diverge the pages drift. }
    FPrintFontSize: Integer;
    FPrintHeaderFooter: Boolean;
    FPrintRowsPerPage: Integer;
    FPrintRowHeight: Single;
    FPrintTitle: string;
    FKeyboardHandler: TTextEditorKeyboardHandler;
    FKeyCommands: TTextEditorKeyCommands;
    FLast: TTextEditorLast;
    FLeftMargin: TTextEditorLeftMargin;
    FLeftMarginCharWidth: Integer;
    FLeftMarginRemeasure: Boolean;   // the font changed while there was no window: the gutter is measured again in CreateWnd
    FGutterGap: Integer;
    FLeftMarginWidth: Integer;
    FLineNumbers: TTextEditorLineNumbers;
    FLines: TTextEditorLines;
    FLineSpacing: Integer;
    FMacroRecorder: TTextEditorMacroRecorder;
    FMarkList: TTextEditorMarkList;
    FMatchingPair: TTextEditorMatchingPair;
    FMatchingPairs: TTextEditorMatchingPairs;
    FLinkWord: TTextEditorLinkWord;
    FCtrlClickLinks: Boolean;
    { Positions of the same names: Top = line (from 0), Left and Right = column (from 1, Right not included) }
    FNameSpots: TArray<TRect>;
    FMaxLength: Integer;
    FMinimap: TTextEditorMinimap;
    FMinimapHelper: TTextEditorMinimapHelper;
    FMouse: TTextEditorMouse;
    FMultiEdit: TTextEditorMultiEdit;
    { the caret drawn with the text: the control has no window of its own (its Handle is a message-only window),
      so Windows' caret (CreateCaret) never showed - the code editor had no caret (2026-12-07) }
    FDrawnCaretTimer: TTextEditorTimer;
    FDrawnCaretOn: Boolean;
    FDrawnCaretSize: TPoint;
    FDrawnCaretAt: TTextEditorViewPosition;
    FOptions: TTextEditorOptions;
    FOriginal: TTextEditorOriginal;
    FOvertypeMode: TTextEditorOvertypeMode;
    FPaintHelper: TTextEditorPaintHelper;
    FPaintLock: Integer;
    FPartialLoad: TTextEditorPartialLoad;
    FPosition: TTextEditorPosition;
    FRedoList: TTextEditorUndoList;
    FReplace: TTextEditorReplace;
    FRightMargin: TTextEditorRightMargin;
    FRightMarginMovePosition: Integer;
    // Pixel scrolling: row layout cache and vertical scroll state (px). FScrollY changes only through SetScrollY.
    FRowLayout: TRowLayout;
    // Pixel scrolling: horizontal bar reservation when the layout was built. The margin past the end of the document
// looks at it, so rebuild when it changes.
    FRowLayoutHorizontalReserved: Boolean;
    FRowLayoutValid: Boolean;
    // character scale per line (answers of OnLineScale, 0-based text lines). If empty, every line is 1: the uniform
    //   row path.
    //   Warning: if the length differs from FLines.Count it is stale and not used (asked again when the line number
    //   cache is rebuilt).
    FLineScales: TArray<Single>;
    // row height when the system caret was created: moving to a row of another height recreates the caret.
    FCaretRowHeight: Integer;
    // Compare view: whether to reserve the horizontal bar space regardless of overflow / whether it actually
// overflowed at the last bar update (regardless of reservation)
    FReserveHorizontalScrollBar: Boolean;
    FHorizontalOverflow: Boolean;
    // Pixel scrolling: text line anchor of the top row. When rebuilding the layout, return to this text line, not to
// the view row.
    FScrollAnchor: TScrollAnchor;
    // Pixel scrolling: from the text top of the anchor row to FScrollY (negative if inside a zone). Not the value
    //   clipped by the layout but that of the position last scrolled to, so that deleting and re-inserting view zones
    //   returns to the same place.
    FScrollAnchorOffset: Integer;
    // shared buffer: someone else changed lines with a batched (Updating) edit. The editing side rebuilds in its
    //   own EndUpdate, but this side does not take that path, so it rebuilds the line number cache, layout and folds
    //   in the LinesChanged at the end of the batch.
    FChainRebuildPending: Boolean;
    // Pixel scrolling: a layout rebuild (anchor restore) moved FScrollY but it has not been reported yet
    FScrollYChangedByLayout: Boolean;
    // Pixel scrolling: whether inside PaintD2D (OnScroll is not called during painting)
    FPaintingD2D: Integer;
    // Pixel scrolling: nesting count of BeginViewZoneUpdate
    FViewZoneUpdateCount: Integer;
    // Pixel scrolling: a view zone change deferred the bar update to the next paint
    FScrollBarsPending: Boolean;
    FRuler: TTextEditorRuler;
    FRulerMovePosition: Integer;
    FSaveScrollOption: Boolean;
    FSaveSelectionMode: TTextEditorSelectionMode;
    FScroll: TTextEditorScroll;
    FScrollBars: TTextEditorScrollBarsState; // native D2D scroll bar input state (drag/hover)
    FScrollHelper: TTextEditorScrollHelper;
    { Line of the tooltip now shown on a bookmark tick of the scroll bar. -1 = none. }
    FScrollHintLine: Integer;
    FScrollY: Integer; // SC: pixel scrolling: the only source of the vertical position (px)
    // split box: the handle to show, and the direction and position being dragged (editor client coordinates).
    FSplitBoxMode: TEditorSplitMode;
    FSplitDragActive: Boolean;
    FSplitDragDirection: TEditorSplitDirection;
    FSplitDragPosition: Integer;
    FOnSplitBoxDrop: TEditorSplitBoxDropEvent;
    FSearch: TTextEditorSearch;
    FSearchEngine: TTextEditorSearchBase;
    FSearchString: string;
    FSelection: TTextEditorSelection;
    FSimpleMode: Boolean;
{$IFDEF ALPHASKINS}
    FSkinData: TsScrollWndData;
{$ENDIF}
    FSpecialChars: TTextEditorSpecialChars;
{$IFDEF TEXT_EDITOR_SPELL_CHECK}
    FSpellCheck: TTextEditorSpellCheck;
{$ENDIF}
    FD2DRenderer: TTextEditorD2DRenderer;
    FD2DLigatures: Boolean;
    { conceal (hiding characters): turns on the ranges given by OnConceal <only while measuring>.
      Warning: when starting to measure a line call BeginConceal, and be sure to revert with EndConceal when done.
        Measuring another line, the minimap or a ruler with it left on throws all those widths off. }
    FConcealLine: Integer;              // line being measured now (0-based). -1 = not hiding
    FConcealSpans: TTextEditorConcealSpans;      // [SC] ranges to hide or replace in that line (ascending start position)
    FConcealCacheLine: Integer;         // line the cache holds
    FConcealCacheText: string;          // line content at that time: asked again if it differs
    FConcealCacheSpans: TTextEditorConcealSpans; // [SC]
    FConcealReveal: TTextEditorConcealReveal;    // [SC]
    FConcealRevealFrom: Integer;        // [SC] expanded range last repainted for (0-based lines): Invalidate only when changed
    FConcealRevealTo: Integer;          // [SC]
    FConcealRevealCaret: Integer;       // [SC] caret line at that time: kept separately because the caret may be outside the selection
    FConcealRevealCaretChar: Integer;   // [SC] crHost: caret column at that time. Even moving within a line changes the ranges to reveal
    FConcealRevealSelEnd: TTextEditorTextPosition;   // [SC] crHost: selection end at that time
    FConcealRevealSelStart: TTextEditorTextPosition; // [SC] crHost: selection start at that time
    FViewZones: TTextEditorViewZones;
    FHiddenRanges: TTextEditorHiddenRanges;   // [SC] line hiding ranges (tables of the live preview)
    FHiddenActive: TArray<Boolean>;           // [SC] ranges the line number cache is hiding now
    FHiddenZoneShown: TArray<Boolean>;        // [SC] whether to place the picture area of a hidden range (not placed if the first line is folded)
    FHiddenRevealFrom: Integer;               // [SC] line range to expand (caret line + selection): ranges touching it are not hidden
    FHiddenRevealTo: Integer;                 // [SC]
    FHiddenRangeReveal: Boolean;              // [SC] whether to expand hiding ranges the caret or selection touches (default True)
    FInlineHints: TTextEditorInlineHints;
    FDiffLines: TTextEditorDiffLines;
    FCodeLensStyle: TTextEditorCodeLensStyle;
    FHoverLensZone: Integer;
    FHoverLensAction: Integer;
    FD2DActiveRangeFrom: Integer;  // line-range highlight (e.g. the current SQL statement). -1 = none
    FD2DActiveRangeTo: Integer;
    FD2DActiveRangeColor: TColor;
    FD2DGhostLine: Integer;        // inline ghost text (Copilot style). -1 = none
    FD2DGhostChar: Integer;        // 1-base
    FD2DGhostText: string;
    FD2DCollapsedFoldLines: TArray<Integer>; // start lines of folded user folds remembered by ClearD2DFoldRanges: restored by RebuildD2DFoldCache
    FMinimapHot: Boolean;          // the mouse is over the minimap: show the visible section darker
    FD2DMinimapCloseRect: TRect;   // for hit testing the close button at the top right of the minimap (updated by PaintD2D every frame)
    FLanguageTimer: TTextEditorTimer; // debounce timer of language analysis (descendants use it through DoLanguageRescan)
    FHoverTimer: TTextEditorTimer;    // hover delay: descendants give the content through GetHoverInfo
    FHoverHint: TCustomHintWindow;          // hover popup (TCustomHintWindow, the standard tooltip look)
    FHoverWord: string;               // last hovered word (avoids duplicate triggering)
    { Whether there is something to show at that position that is not a word: descendants answer with
      HasHoverInfoAt.
      Warning: without it the hover never appears for wavy underlines on trailing spaces or empty lines (there is no
      word there). }
    FHoverHasInfo: Boolean;
    FHoverDelay: Integer;             // milliseconds a word hover waits (what is at the position does not wait)
    FHoverPoint: TPoint;              // hover start position (basis for showing the popup)
    FHoverTextPosition: TTextEditorTextPosition; // text coordinates of the hovered word (for context analysis by descendants)
    FImeComposing: Boolean;
    FImeCompStart: TTextEditorTextPosition;
    FImeCompLength: Integer;
    { in the composition: where the part being converted starts }
    FImeTarget: Integer;
    FState: TTextEditorState;
    FSyncEdit: TTextEditorSyncEdit;
    FSystemMetrics: TTextEditorSystemMetrics;
    FTabs: TTextEditorTabs;
    FTheme: TTextEditorTheme;
    FToggleCase: TTextEditorToggleCase;
    FUndo: TTextEditorUndo;
    FUndoList: TTextEditorUndoList;
    FUnknownChars: TTextEditorUnknownChars;
    FViewPosition: TTextEditorViewPosition;
    { Warning: what vertical movement (↑↓, PageUp/Down) must keep is the screen x, not Column.
        Column is a character count, so between lines mixed with Korean (two cells) the same value points to
        different places. The caret drifting off the column as it moves down is that trace.
      Warning: why x is remembered: passing a short line cuts the column there, and without memory it cannot
        come back (the goal column of common editors). It is carried over only when the caret is still where the
        last vertical movement ended, so it is released by itself after horizontal movement or edits. }
    FVerticalMoveGoalX: Integer;
    FVerticalMoveRow: Integer;      // 0 = nothing to carry over (rows are 1-based)
    FVerticalMoveColumn: Integer;
    FWordWrap: TTextEditorWordWrap;
    // Word wrap: FLineNumbers.Cache and FWordWrapLine.* are derived caches filled from this table (filled only in
// FillWrapRowCaches).
    FWordWrapLine: TTextEditorWordWrapLine;
    // Word wrap: row range table (rows and lines 0-based). Empty when word wrap is off.
    FWrapRows: TWrapRows;
    // Word wrap: whether the caret stands at the end of the preceding row on a row boundary (end of the preceding
// row = start of the next). Decided by SetViewPosition.
    FCaretAtRowEnd: Boolean;
    // Word wrap: whether it was toggled in a hidden (or parentless) editor so the caret must be set again from
// FPosition.Text after the next rebuild.
    FWrapCaretResyncPending: Boolean;
    // Word wrap: whether the row counts per line changed and OnWrapChanged must be called / whether that message has
// already been posted (coalescing mark).
    FWrapChangedPending: Boolean;
    FWrapChangedPosted: Boolean;
    // Word wrap: whether the table was built with one row per line while widths could not be measured (hidden, width
// 0). Rebuilt when measuring becomes possible.
    FWrapRowsUnmeasured: Boolean;
    // Word wrap: line text → split result. Reused only when the measurement conditions (FWrapMeasureKey: width, font,
// tabs) are the same.
    FWrapMeasureCache: TDictionary<string, TWrapLineMeasure>;
    FWrapMeasureKey: string;
    FWrapConcealed: Boolean; // [SC] word wrap splits by the width after concealing (WrapConcealed)
    FWrapConcealQuery: Integer; // [SC] WrapConcealed: calling the conceal hook while measuring lines (nesting depth)
    // Word wrap: per-line results of the last rebuild (in line order). Unchanged lines at the start and end are
    //   reused without going through FWrapMeasureCache.
    FWrapSlots: TArray<TWrapLineSlot>;
    // Word wrap: body font when the table was last built by measuring. SizeOrFontChanged checks whether the font
// changed.
    FWrapFontKey: string;
    FOnWrapChanged: TNotifyEvent;
    FZoom: TTextEditorZoom;
    function AddSnippet(const AExecuteWith: TTextEditorSnippetExecuteWith; const ATextPosition: TTextEditorTextPosition): Boolean;
    function AllWhiteUpToTextPosition(const ATextPosition: TTextEditorTextPosition; const ALine: string; const ALength: Integer): Boolean;
    function AreTextPositionsEqual(const ATextPosition1: TTextEditorTextPosition; const ATextPosition2: TTextEditorTextPosition): Boolean; inline;
    function CharIndexToTextPosition(const ACharIndex: Integer): TTextEditorTextPosition; overload;
    function CharIndexToTextPosition(const ACharIndex: Integer; const ATextBeginPosition: TTextEditorTextPosition; const ACountLineBreak: Boolean = True): TTextEditorTextPosition; overload;
    function CodeFoldingCollapsableFoldRangeForLine(const ALine: Integer): TTextEditorCodeFoldingRange;
    function CodeFoldingFoldRangeForLineTo(const ALine: Integer): TTextEditorCodeFoldingRange; inline;
    function CodeFoldingLineInsideRange(const ALine: Integer): TTextEditorCodeFoldingRange; inline;
    function CodeFoldingRangeForLine(const ALine: Integer): TTextEditorCodeFoldingRange; inline;
    function CodeFoldingTreeEndForLine(const ALine: Integer): Boolean; inline;
    function CodeFoldingTreeLineForLine(const ALine: Integer): Boolean; inline;
    function DoOnCodeFoldingHintClick(const APoint: TPoint): Boolean;
    function FindHookedCommandEvent(const AHookedCommandEvent: TTextEditorHookedCommandEvent): Integer;
    function GetCanPaste: Boolean;
    function GetCanRedo: Boolean;
    function GetCanUndo: Boolean;
    function GetCaretIndex: Integer;
    function GetCharAtCursor: Char;
    function GetCharAtTextPosition(const ATextPosition: TTextEditorTextPosition; const ASelect: Boolean = False): Char;
    function GetCharWidth: Integer;
    function GetFixedPitchFont: Boolean;
    function GetEndOfLine(const ALine: PChar): PChar;
{$IFDEF TEXT_EDITOR_SPELL_CHECK}
    function GetFirstSpellCheckIndex(const AMinimap: Boolean): Integer;
{$ENDIF}
    function GetFoldingOnCurrentLine: Boolean;
    function GetHighlighterAttributeAtRowColumn(const ATextPosition: TTextEditorTextPosition; var AToken: string; var ATokenType: TTextEditorRangeType; var AStart: Integer; var AHighlighterAttribute: TTextEditorHighlighterAttribute): Boolean;
    function GetHookedCommandHandlersCount: Integer;
    function GetHorizontalScrollMax: Integer;
    function GetInlineSelectionAvailable: Boolean;
    function GetLastWordFromCursor: string;
    function GetLeadingExpandedLength(const AText: string; const ABorder: Integer = 0): Integer;
    function GetLeftMarginWidth: Integer;
    function GetLineHeight: Integer; inline;
    function GetContentHeight: Integer; // SC: pixel scrolling
    procedure RebuildRowLayout; // SC: pixel scrolling
    function  CaretRowHeight: Integer; // [SC] variable row heights
    function  QueryLineScale(const ALine: Integer): Single; // [SC] variable row heights
    function  RefreshLineScales: Boolean; // [SC] variable row heights
    function  ScaledRowHeight(const AScale: Single): Integer; // [SC] variable row heights
    procedure SetOnLineScale(const AValue: TTextEditorLineScaleEvent); // [SC] variable row heights
    function  WrapMeasureCacheKey(const ALine: Integer; const AText: string): string; // [SC] variable row heights
    function  WrapConcealKey(const ALine: Integer; const AText: string): string; // [SC] WrapConcealed: conceal fingerprint of a line
    procedure SetWrapConcealed(const AValue: Boolean); // [SC]
    function  GetScrollY: Integer; // SC: pixel scrolling
    procedure SetScrollY(const AValue: Integer); // SC: pixel scrolling
    procedure SyncTopLineFromScrollY(const AKeepOffset: Boolean); // SC: pixel scrolling
    procedure SyncMinimapTopLine; // SC: pixel scrolling
    procedure NotifyScrollYChangedByLayout; // SC: pixel scrolling
    procedure ViewZonesChanged; // SC: pixel scrolling
    function GetVisibleLineCountFresh: Integer;
    function GetPastEndOfFileLines(const AVisibleCount: Integer): Integer;
    function GetLineIndentLevel(const ALine: Integer): Integer; inline;
    function GetMatchingToken(const AViewPosition: TTextEditorViewPosition; var AMatch: TTextEditorMatchingPairMatch): TTextEditorMatchingTokenResult;
    function GetMouseScrollCursorIndex: Integer;
    function GetMouseScrollCursors(const AIndex: Integer): HCursor;
    function GetMultiCaretSelectedText: string;
    function GetPreviousCharAtCursor: Char;
    function GetRowCountFromPixel(const AY: Integer): Integer;
    function GetScrollPageWidth: Integer;
    // Native D2D scroll bar: paint and hit test share exactly the same geometry (not shown = empty rectangle)
    function GetScrollBarSize: Integer;
    function GetVScrollBarRect: TRect;
    function GetVScrollBarHitRect: TRect;
    function GetVScrollThumbRect: TRect;
    function GetHScrollBarRect: TRect;
    function GetHScrollBarHitRect: TRect;
    function GetHScrollThumbRect: TRect;
    function GetSelectedText: string;
    function GetSelectionAvailable: Boolean;
    function GetSelectionStartPosition: TTextEditorTextPosition;
    function GetSelectionEndPosition: TTextEditorTextPosition;
    function GetSelectionLength: Integer;
    function GetSelectionLineCount: Integer;
    function GetSelectionStart: Integer;
    function GetTabText(var ATextPosition: TTextEditorTextPosition): string;
    function GetText: string;
    function GetTextBetween(const ATextBeginPosition: TTextEditorTextPosition; const ATextEndPosition: TTextEditorTextPosition): string;
    function GetTextPosition: TTextEditorTextPosition;
    function GetTokenCharCount(const AToken: string; const ACharsBefore: Integer): Integer; inline;
    function GetTokenWidth(const AToken: string; const ALength: Integer; const ACharsBefore: Integer; const AMinimap: Boolean = False; const ARTLReading: Boolean = False): Integer; inline;
    function GetTokenWidthConcealed(const AToken: string; const ALength: Integer; const ACharsBefore: Integer; const ARTLReading: Boolean): Integer;
    function GetTokenWidthRaw(const AToken: string; const ALength: Integer; const ACharsBefore: Integer; const AMinimap: Boolean = False; const ARTLReading: Boolean = False): Integer;
    function BeginConceal(const ALine: Integer; const ALineText: string): Boolean;
    procedure EndConceal;
    function ConcealSpanAt(const AChar: Integer): Integer; // [SC] replaces IsConcealedChar: range number, -1 if none
    function QueryConcealSpans(const ALine: Integer; const ALineText: string): TTextEditorConcealSpans; // [SC] asks the hook and corrects the order
    class procedure SortConcealSpans(var ASpans: TTextEditorConcealSpans); static; // [SC]
    function IsConcealRevealedLine(const ALine: Integer): Boolean; // [SC]
    procedure GetConcealRevealRange(out AFrom, ATo: Integer); // [SC]
    procedure InvalidateConcealReveal; // [SC]
    procedure SetConcealReveal(const AValue: TTextEditorConcealReveal); // [SC]
    procedure SetHiddenRangeReveal(const AValue: Boolean); // [SC]
    function GetViewLineNumber(const AViewLineNumber: Integer): Integer;
    function GetViewTextLineNumber(const AViewLineNumber: Integer): Integer;
    function GetVisibleChars(const ARow: Integer; const ALineText: string = ''): Integer;
    function IsAnyFoldingCollapsed: Boolean;
    function IsCodeFoldingVisible: Boolean; inline;
    function IsRulerVisible: Boolean; inline;
    function IsScrollAutoHide: Boolean; inline;
    function GetHasHorizontalOverflow: Boolean; // SC: compare view
    procedure SetReserveHorizontalScrollBar(const AValue: Boolean); // SC: compare view: forced reservation of the horizontal bar space
    function IsTextPositionInSearchBlock(const ATextPosition: TTextEditorTextPosition): Boolean;
    function LeftSpaceCount(const ALine: string): Integer;
    function NextWordPosition(const ATextPosition: TTextEditorTextPosition): TTextEditorTextPosition; overload;
    function NextWordPosition: TTextEditorTextPosition; overload;
    function OpenClipboard: Boolean;
    function PaintLocked: Boolean; inline;
    function PrintBodyFontSize: Integer;
    function PreviousWordPosition(const ATextPosition: TTextEditorTextPosition): TTextEditorTextPosition; overload;
    function PreviousWordPosition: TTextEditorTextPosition; overload;
    function ScanHighlighterRangesFrom(const AIndex: Integer): Integer;
    function SelectSearchItem(const AIndex: Integer): Boolean;
    function ShortCutPressed: Boolean;
    function StringWordEnd(const ALine: string; var AStart: Integer): Integer;
    function StringWordStart(const ALine: string; var AStart: Integer): Integer;
    function WordWrapWidth: Integer;
    procedure ActiveLineChanged(ASender: TObject);
    procedure AddHighlighterKeywords(const AItems: TTextEditorCompletionProposalItems; const AAddDescription: Boolean = False);
    procedure AddSnippets(const AItems: TTextEditorCompletionProposalItems; const AAddDescription: Boolean = False);
    procedure AddUndoDelete(const ACaretPosition: TTextEditorTextPosition; const ASelectionStartPosition, ASelectionEndPosition: TTextEditorTextPosition; const AChangeText: string; SelectionMode: TTextEditorSelectionMode; AChangeBlockNumber: Integer = 0);
    procedure AddUndoInsert(const ACaretPosition: TTextEditorTextPosition; const ASelectionStartPosition, ASelectionEndPosition: TTextEditorTextPosition; const AChangeText: string; SelectionMode: TTextEditorSelectionMode; AChangeBlockNumber: Integer = 0);
    procedure AddUndoPaste(const ACaretPosition: TTextEditorTextPosition; const ASelectionStartPosition, ASelectionEndPosition: TTextEditorTextPosition; const AChangeText: string; SelectionMode: TTextEditorSelectionMode; AChangeBlockNumber: Integer = 0);
    procedure AfterSetText(ASender: TObject);
    procedure AssignSearchEngine(const AEngine: TTextEditorSearchEngine);
    procedure BeforeSetText(ASender: TObject);
    procedure BookmarkAnimStart(const ALine: Integer);
    procedure BookmarkAnimTick(ASender: TObject);
    procedure BookmarkListChanged(ASender: TObject);
    procedure BorderChanged(ASender: TObject);
    procedure BorderStyleChanged(ASender: TObject);
    procedure CMGestureManagerChanged(var AMessage: TMessage); message CM_GESTUREMANAGERCHANGED;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    procedure CaretChanged(ASender: TObject);
    procedure ChainLinesChanged(ASender: TObject);
    procedure ChainLinesChanging(ASender: TObject);
    procedure ChainLinesCleared(ASender: TObject);
    procedure ChainLinesDeleted(ASender: TObject; const AIndex: Integer; const ACount: Integer);
    procedure ChainLinesInserted(ASender: TObject; const AIndex: Integer; const ACount: Integer);
    procedure ChainLinesPutted(ASender: TObject; const AIndex: Integer; const ACount: Integer);
    procedure ChainUndoRedoAdded(ASender: TObject);
    procedure CheckIfAtMatchingKeywords;
    procedure CodeFoldingCollapse(const AFoldRange: TTextEditorCodeFoldingRange);
    procedure CodeFoldingExpand(const AFoldRange: TTextEditorCodeFoldingRange);
    procedure CodeFoldingLinesDeleted(const AFirstLine: Integer; const ACount: Integer);
    procedure CodeFoldingOnChange(const AEvent: TTextEditorCodeFoldingChanges);
    procedure CodeFoldingResetCaches;
    procedure ColorsChanged(ASender: TObject);
    procedure CompletionProposalTimerHandler(ASender: TObject);
    procedure ComputeScroll(const APoint: TPoint);

    procedure CreateCollapsedBackup;
    procedure CreateLineNumbersCache(const AReset: Boolean = False);
    // Word wrap: builds the row range table (RebuildWrapRows) and fills the derived caches from it
// (FillWrapRowCaches).
    procedure FillWrapRowCaches(const AViewLengths: TArray<Integer>; const AWidths: TArray<Integer>);
    procedure FillWrapRowCachesFromSlots(const AHidden: TArray<Boolean>);
    procedure RebuildWrapRows(const ACollapsed: array of Boolean);
    // Word wrap: edits re-split only the changed lines (RewrapLines). Separated per line so it uses the same
// measuring and splitting as a full rebuild.
    function  PrepareWrapMeasure(out AMaxWidth: Integer): Boolean;
    procedure RewrapLines(const AFromLine, AToLine: Integer);
    // Word wrap: caret and hit test read the row range table directly (they do not add up preceding row lengths).
    function  IsWrapRowEndView(const AViewPosition: TTextEditorViewPosition): Boolean;
    function  IsWrapTextPosition(const ATextPosition: TTextEditorTextPosition): Boolean;
    function  PrepareWrapRows: Boolean;
    function  UnwrappedViewToTextPosition(const AViewPosition: TTextEditorViewPosition): TTextEditorTextPosition;
    // Word wrap: if the row counts per line changed, calls OnWrapChanged once at a safe point (outside painting).
    procedure NotifyWrapChanged;
    procedure PaintD2DMinimapWrappedRows(const AStartRow, ALeft, ALineHeight: Integer);
    function  WrapColumnToChar(const ARow: TWrapRow; const AText: string; const AColumn: Integer): Integer;
    function  WrapLineOffsets(const ALine: Integer): TArray<Integer>;
    function  WrapTextToView(const ATextPosition: TTextEditorTextPosition; const APreferRowEnd: Boolean): TTextEditorViewPosition;
    function  WrapViewCells(const AText: string; const AChars: Integer): Integer;
    procedure ResyncWrapCaret;
    procedure WrapLine(const ALine: Integer; const ACanBreak: Boolean; const AMaxWidth: Integer;
      out ABreaks: TArray<Integer>; out AIndent: Integer; const AViewLengths, AWidths: TList<Integer>);
    // Word wrap: the body that measures and splits one line (MeasureWrapLine) is reused by the rebuild, cached by
    //   line text. When hidden then shown (CMVisibleChanged), a table built without measuring is rebuilt.
    function  IsWrapCollapsedHeader(const ALine: Integer): Boolean;
    function  IsSameWrapSlot(const ASlot: TWrapLineSlot; const ALine: Integer): Boolean;
    function  MeasureWrapLine(const ALine: Integer; const ACanBreak: Boolean; const AMaxWidth: Integer;
      const AIsCollapsedHeader: Boolean): TWrapLineMeasure;
    function  WrapFontKey: string;
    procedure CMVisibleChanged(var AMessage: TMessage); message CM_VISIBLECHANGED;
    procedure DecCharacterCount(const AText: string);
    procedure DeflateMinimapAndSearchMapRect(var ARect: TRect);
    procedure DeleteChar;
    procedure DeleteLine;
{$IFDEF TEXT_EDITOR_SPELL_CHECK}
    procedure DeleteSpellCheckItems(const AFromLine: Integer; const AToLine: Integer);
{$ENDIF}
    procedure DeleteText(const ACommand: TTextEditorCommand);
    procedure DoBackspace;
    function TypeOverAutoClosed(const AChar: Char): Boolean;
    procedure DoBlockComment;
    procedure DoChar(const AChar: Char);
    procedure DoCutToClipboard;
    procedure DoEditorBottom(const ACommand: TTextEditorCommand);
    procedure DoEditorTop(const ACommand: TTextEditorCommand);
    procedure DoEndKey(const ASelection: Boolean);
    procedure DoHomeKey(const ASelection: Boolean);
    procedure DoImeStr(const AData: Pointer);
    procedure DoInsertText(const AText: string);
    procedure DoLeftMarginAutoSize;
    procedure DoLineBreak(const AAddSpaceBuffer: Boolean = True);
    procedure DoLineComment;
    procedure DoOnBookmarkPopup(Sender: TObject);
    procedure DoPageLeftOrRight(const ACommand: TTextEditorCommand);
    procedure DoPageTopOrBottom(const ACommand: TTextEditorCommand);
    procedure DoPageUpOrDown(const ACommand: TTextEditorCommand);
    procedure DoPasteFromClipboard;
    procedure DoScroll(const ACommand: TTextEditorCommand); overload; // SC: pixel scrolling: overload because it overlaps with the notification DoScroll(TScrollBarKind)
    procedure DoSelectedText(const APasteMode: TTextEditorSelectionMode; const AValue: PChar; const AAddToUndoList: Boolean; const ATextPosition: TTextEditorTextPosition; const AChangeBlockNumber: Integer = 0); overload;
    procedure DoSelectedText(const AValue: string); overload;
    procedure DoSetBookmark(const ACommand: TTextEditorCommand; const AData: Pointer);
    procedure DoShiftTabKey;
    procedure DoSyncEdit;
    procedure DoTabKey;
    procedure DoToggleBookmark(const AImageIndex: Integer = -1);
    procedure DoToggleMark;
    procedure DoToggleSelectedCase(const ACommand: TTextEditorCommand);
    procedure DoTrimTrailingSpaces(const ATextLine: Integer; const AForceTrim: Boolean = False);
    procedure DoWordLeft(const ACommand: TTextEditorCommand);
    procedure DoWordRight(const ACommand: TTextEditorCommand);
    procedure DragMinimap(const AY: Integer);
    procedure EnsureCaretPositionInsideLines(const ATextPosition: TTextEditorTextPosition);
    procedure FindWords(const AWord: string; const AList: TList; const ACaseSensitive: Boolean; const AWholeWordsOnly: Boolean);
    procedure FontChanged(ASender: TObject);
    procedure FreeMultiCarets;
    procedure GetCommentAtTextPosition(const ATextPosition: TTextEditorTextPosition; var AComment: string);
    procedure GetMinimapLeftRight(var ALeft: Integer; var ARight: Integer);
    procedure IncCharacterCount(const AText: string);
    procedure InsertLine; overload;
    procedure LinesChanged(ASender: TObject);
    procedure LinesChanging(ASender: TObject);
    procedure LinesCleared(ASender: TObject);
    procedure LinesDeleted(ASender: TObject; const AIndex: Integer; const ACount: Integer);
    procedure LinesHookChanged;
    procedure LinesInserted(ASender: TObject; const AIndex: Integer; const ACount: Integer);
    procedure LinesPutted(ASender: TObject; const AIndex: Integer; const ACount: Integer);
    procedure MinimapChanged(ASender: TObject);
    procedure MouseScrollTimerHandler(ASender: TObject);
    // Word wrap: AAtRowEnd: on a boundary, place it at the end of the preceding row (End, up/down).
    procedure MoveCaretAndSelection(const ABeforeTextPosition, AAfterTextPosition: TTextEditorTextPosition; const ASelectionCommand: Boolean;
      const AAtRowEnd: Boolean = False);
    procedure MoveCaretHorizontally(const X: Integer; const ASelectionCommand: Boolean);
    procedure MoveCaretVertically(const Y: Integer; const ASelectionCommand: Boolean);
    procedure MoveLinesDown;
    procedure MoveLinesUp;
{$IFDEF TEXT_EDITOR_SPELL_CHECK}
    procedure MoveSpellCheckItems(const ALine: Integer; const ACount: Integer);
{$ENDIF}
    procedure MultiCaretTimerHandler(ASender: TObject);
    procedure DrawnCaretTimerHandler(ASender: TObject);
    { the caret in this paint: shown (focused, blinking on, in the text area), where }
    function DrawnCaretRect(out ARect: TRect): Boolean;
    procedure OnCodeFoldingDelayTimer(ASender: TObject);
    procedure OpenLink(const AURI: string);
    procedure ReplaceChanged(const AEvent: TTextEditorReplaceChanges);
    procedure RestoreCollapsedBackup;
    procedure RightMarginChanged(ASender: TObject);
    procedure RulerChanged(ASender: TObject);
    procedure ScanCodeFoldingMatchingPair;
{$IFDEF TEXT_EDITOR_SPELL_CHECK}
    procedure ScanSpellCheck(const AFromLine: Integer; const AToLine: Integer);
{$ENDIF}
    procedure ScanMatchingPair;
    procedure ScanTagMatchingPair;
    procedure ScrollTimerHandler(ASender: TObject);
    procedure ScrollingChanged(ASender: TObject);
    procedure SearchChanged(const AEvent: TTextEditorSearchChanges);
    procedure SelectionChanged(ASender: TObject);
    procedure SetActiveLine(const AValue: TTextEditorActiveLine);
    procedure SetCaretIndex(const AValue: Integer);
    procedure SetCodeFolding(const AValue: TTextEditorCodeFolding);
    procedure SetCompletionProposalPopupWindowLocation;
    procedure SetDefaultKeyCommands;
    procedure SetFileMaxReadBufferSize(const AValue: Integer);
    procedure SetFileMinShowProgressSize(const AValue: Int64);
    procedure SetFullFilename(const AName: string);
    procedure SetHighlightLine(const AValue: TTextEditorHighlightLine);
    procedure SetHorizontalScrollPosition(const AValue: Integer);
    procedure SetKeyCommands(const AValue: TTextEditorKeyCommands);
    procedure SetGutterGap(const AValue: Integer);
    procedure SetLeftMargin(const AValue: TTextEditorLeftMargin);
    procedure SetLine(const ALine: Integer; const ALineText: string); inline;
    procedure SetLineSpacing(const AValue: Integer); // SC: pixel scrolling
    procedure SetModified(const AValue: Boolean);
    procedure SetMouseScrollCursors(const AIndex: Integer; const AValue: HCursor);
    procedure SetOptions(const AValue: TTextEditorOptions);
    procedure SetOvertypeMode(const AValue: TTextEditorOvertypeMode);
    procedure SetRightMargin(const AValue: TTextEditorRightMargin);
    procedure SetScroll(const AValue: TTextEditorScroll);
    procedure SetSearch(const AValue: TTextEditorSearch);
    procedure SetSelectedText(const AValue: string);
    procedure SetSelectedWord;
    procedure SetSelection(const AValue: TTextEditorSelection);
    procedure SetSelectionEndPosition(const AValue: TTextEditorTextPosition);
    procedure SetSelectionLength(const AValue: Integer);
    procedure SetSelectionStart(const AValue: Integer);
    procedure SetSelectionStartPosition(const AValue: TTextEditorTextPosition);
    procedure SetSimpleMode(const AValue: Boolean);
    procedure SetSpecialChars(const AValue: TTextEditorSpecialChars);
    procedure SetSyncEdit(const AValue: TTextEditorSyncEdit);
    procedure SetTabs(const AValue: TTextEditorTabs);
    procedure SetText(const AValue: string);
    procedure SetTextBetween(const ATextBeginPosition: TTextEditorTextPosition; const ATextEndPosition: TTextEditorTextPosition; const AValue: string);
    procedure SetTextCaretX(const AValue: Integer);
    procedure SetTextCaretY(const AValue: Integer);
    procedure SetTextPosition(const AValue: TTextEditorTextPosition);
    procedure SetTopLine(const AValue: Integer);
    procedure SetUndo(const AValue: TTextEditorUndo);
    procedure SetUnknownChars(const AValue: TTextEditorUnknownChars);
    procedure SetWordBlock(const ATextPosition: TTextEditorTextPosition);
    procedure SetWordWrap(const AValue: TTextEditorWordWrap);
    procedure ShowCodeFoldingHint(const X, Y: Integer);
    procedure ShowMovingHint;
    procedure ShowRulerLegerLine(const X, Y: Integer);
    procedure SpecialCharsChanged(ASender: TObject);
    procedure SplitTextIntoWords(const AItems: TTextEditorCompletionProposalItems; const AAddDescription: Boolean = False);
    procedure SwapInt(var ALeft: Integer; var ARight: Integer); inline;
    procedure SyncEditChanged(ASender: TObject);
    function SyncEditNames: TArray<TSyncEditName>;
    procedure SyncEditActivate(const AName: TSyncEditName);
    function SyncEditNext(ABackward: Boolean): Boolean;
    function SyncEditClick(const APosition: TTextEditorTextPosition): Boolean;
    procedure TabsChanged(ASender: TObject);
    procedure UndoRedoAdded(ASender: TObject);
    procedure UnknownCharsChanged(ASender: TObject);
    procedure UpdateCollapsedBackup(const AIndex: Integer; const ACount: Integer);
    procedure UpdateFoldingRanges(const ACurrentLine: Integer; const ALineCount: Integer); overload;
    procedure UpdateFoldingRanges(const AFoldRanges: TTextEditorCodeFoldingRanges; const ALineCount: Integer); overload;
    procedure UpdateScrollBars;
    procedure UpdateScrollBarsVisibility; // Recomputes only effective visibility from Needed, focus, track hover and drag (no layout recalculation)
{$IFDEF TEXT_EDITOR_SPELL_CHECK}
    procedure UpdateSpellCheckItems(const ALine: Integer; const ACount: Integer);
{$ENDIF}
    procedure UpdateWordWrap(const AValue: Boolean);
    procedure ValidateMultiCarets;
    procedure WMCaptureChanged(var AMessage: TMessage); message WM_CAPTURECHANGED;
    procedure WMChar(var AMessage: TWMChar); message WM_CHAR;
    procedure WMClear(var AMessage: TMessage); message WM_CLEAR;
    procedure WMCopy(var AMessage: TMessage); message WM_COPY;
    procedure WMCut(var AMessage: TMessage); message WM_CUT;
    procedure WMDropFiles(var AMessage: TMessage); message WM_DROPFILES;
    procedure WMEraseBkgnd(var AMessage: TWMEraseBkgnd); message WM_ERASEBKGND;
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure WMGetText(var AMessage: TWMGetText); message WM_GETTEXT;
    procedure WMGetTextLength(var AMessage: TWMGetTextLength); message WM_GETTEXTLENGTH;
    procedure WMHScroll(var AMessage: TWMScroll); message WM_HSCROLL;
    procedure WMIMEChar(var AMessage: TMessage); message WM_IME_CHAR;
    procedure WMIMEComposition(var AMessage: TMessage); message WM_IME_COMPOSITION;
    procedure WMIMEStartComposition(var AMessage: TMessage); message WM_IME_STARTCOMPOSITION;
    procedure WMIMEEndComposition(var AMessage: TMessage); message WM_IME_ENDCOMPOSITION;
    function GetImeCompositionString(const AFlag: DWORD): string;
    procedure UpdateImeComposition(const AComposition: string);
    procedure DeleteImeComposition;
    procedure CompleteImeComposition;
    procedure WMIMENotify(var AMessage: TMessage); message WM_IME_NOTIFY;
    procedure WMIMERequest(var AMessage: TMessage); message WM_IME_REQUEST;
    { the finished text, asked of OnKeyPress, goes in as one command }
    procedure PutImeText(const AText: string);
    procedure WMKillFocus(var AMessage: TWMKillFocus); message WM_KILLFOCUS;
    procedure WMNCCalcSize(var AMessage: TWMNCCalcSize); message WM_NCCALCSIZE;

    procedure WMPaint(var AMessage: TWMPaint); message WM_PAINT;
    procedure WMPaste(var AMessage: TMessage); message WM_PASTE;
    procedure WMSetCursor(var AMessage: TWMSetCursor); message WM_SETCURSOR;
    procedure WMSetFocus(var AMessage: TWMSetFocus); message WM_SETFOCUS;
    procedure WMSetText(var AMessage: TWMSetText); message WM_SETTEXT;
    procedure WMSize(var AMessage: TWMSize); message WM_SIZE;
    procedure WMUndo(var AMessage: TMessage); message WM_UNDO;
    procedure WMVScroll(var AMessage: TWMScroll); message WM_VSCROLL;
    procedure WMWrapChanged(var AMessage: TMessage); message WM_SC_TEXTEDITOR_WRAPCHANGED; // SC: word wrap
    procedure WordWrapChanged(ASender: TObject);
    // Internal handlers of the language-aware infrastructure (descendants never need to call them directly)
    procedure LanguageTimerTick(ASender: TObject);
    procedure UpdateGhostSuggestion;
    procedure AcceptGhost;
    procedure HoverTimerTick(ASender: TObject);
    procedure HideHoverHint;
    procedure PaintD2DScrollBars;      // Renders track+thumb at the end of the D2D paint pass (one frame atomic with the text)
    // split box
    procedure FinishSplitDrag(const AAccept: Boolean);
    procedure PaintD2DSplitBoxes;
    procedure ReleaseHighlighterBorrowers;
    procedure SetSplitBoxMode(const AValue: TEditorSplitMode);
    function  SplitBoxLength: Integer;
    procedure PaintD2DScrollBarBookmarks(const ABarRect: TRect);
    function ScrollBarBookmarkAt(const APoint: TPoint; out ALine: Integer; out ASlot: Integer): Boolean;
    procedure UpdateScrollBarBookmarkHint(const APoint: TPoint; const AOverBar: Boolean);
    procedure ShowVerticalScrollHint;  // target line hint while dragging the vertical thumb (parity with the old WMVScroll SB_THUMBTRACK)
  protected
    // Compare view: moved from strict private to protected so that a test can check through a descendant class that
    //   the text areas of the two editors subtract the bar space equally (behavior unchanged).
    /// <summary>The right edge up to which text may be drawn: excludes the vertical bar, minimap and search
    /// map that reserved space.</summary>
    /// <remarks>
    ///   Warning: using <c>ClientWidth</c> as is lays text <u>under</u> the scroll bar. That is right for an
    ///   overlay (<c>soAutoHide</c>), but when the bar has reserved space, that space does not belong to text.
    ///   <para>Warning: it must be the same calculation as <c>GetScrollPageWidth</c>: if the scroll range and
    ///   the drawing range diverge, there are places where "the last character cannot be seen even when scrolled to
    ///   the end".</para>
    /// </remarks>
    function TextAreaRight: Integer;
    /// <summary>The bottom edge up to which text may be drawn: excludes the horizontal bar that reserved
///   space.</summary>
    function TextAreaBottom: Integer;
    procedure DoEnter; override; // update ActiveEditor on focus entry
    /// <summary>Called after text changes stop (debounce). Descendants do per-language analysis (statement
    /// splitting/codelens/folding/AST and so on).</summary>
    procedure DoLanguageRescan; virtual;
    /// <summary>Keyword list for ghost auto completion. An empty array by default. Descendants provide per-language
///   keywords.</summary>
    function GetCompletionKeywords: TArray<string>; virtual;
    /// <summary>The "current execution unit" invoked by F5 and the like. No action by default. Descendants define
///   running the current statement or function.</summary>
    procedure ExecuteCurrentUnit; virtual;
    /// <summary>Called when the caret moved. By default updates the ghost. Descendants call inherited and add work
///   (highlighting the current statement and so on).</summary>
    procedure DoCaretMoved; virtual;
    /// <summary>Runs the auto completion popup (internal direct entry point). Use it to show completion without
    ///  synthesizing KeyDown: no mutual recursion arises even if descendant or compatibility layers override
    ///  KeyDown.</summary>
    procedure DoExecuteCompletionProposal(const ATriggered: Boolean = False; const AManual: Boolean = False);
    /// <summary>If True, suppresses the ghost auto completion preview. Default False. Descendants override it, e.g.
///   during a snippet session.</summary>
    function IsGhostSuppressed: Boolean; virtual;
    /// <summary>Information to show on mouse hover (table/column/function and so on). Returning an empty string shows
    ///  no popup. Descendants give rich information through per-language analysis (SQL: schema lookup / JS: AST and
    ///  so on).</summary>
    function GetHoverInfo(const AWord: string): string; virtual;
    /// <summary>Whether there is something to show at that position regardless of words.</summary>
    /// <param name="ATextPosition">Text coordinates under the mouse (0-based).</param>
    /// <returns>True if there is: the hover timer runs. Default False.</returns>
    /// <remarks>
    ///   Warning: a hover originally appeared only "over a word". So on wavy underlines drawn on trailing
    ///   spaces or empty lines nothing ever appeared: there is no word there (markdownlint's MD009 and
    ///   MD012). A descendant that has something to judge by position overrides this.
    ///   <para>Warning: called on every mouse movement: answer cheaply.</para>
    /// </remarks>
    function HasHoverInfoAt(const ATextPosition: TTextEditorTextPosition): Boolean; virtual;
    /// <summary>Text coordinates of the hovered word, for analyzing context (that statement or block) in
///   GetHoverInfo.</summary>
    property HoverTextPosition: TTextEditorTextPosition read FHoverTextPosition;
    /// <summary>Milliseconds a word hover waits (default 500).</summary>
    /// <remarks>
    ///   Warning: at places where <see cref="HasHoverInfoAt"/> is True (values already in hand, such as lint
    ///   marks) this value is not used and it appears at once: there is no reason to wait.
    /// </remarks>
    property HoverDelay: Integer read FHoverDelay write FHoverDelay;
    function DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    function DoOnReplaceText(const AParams: TTextEditorReplaceTextParams): TTextEditorReplaceAction;
    function DoSearchMatchNotFoundWraparoundDialog: Boolean; virtual;
    function GetReadOnly: Boolean; virtual;
    function PixelAndRowToViewPosition(const X, ARow: Integer; const ALineText: string = ''): TTextEditorViewPosition;
    function PixelsToViewPosition(const X, Y: Integer): TTextEditorViewPosition;
    function TextPositionToCharIndex(const ATextPosition: TTextEditorTextPosition): Integer;
    procedure ChangeScale(AMultiplier, ADivider: Integer; AIsDpiChange: Boolean); override;
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure CreateWnd; override;
    procedure DblClick; override;
    procedure DestroyWnd; override;
    procedure DoBlockIndent;
    procedure DoBlockUnindent;
    procedure DoChange; virtual;
    procedure DoCopyToClipboard(const AText: string);
    procedure DoGetGestureOptions(var Gestures: TInteractiveGestures; var Options: TInteractiveGestureOptions); override;
    procedure DoKeyPressW(var AMessage: TWMKey);
    procedure BeginImeComposition;
    procedure PlaceImeCandidates;
    { The turn for asking for completion candidates: by default fires <c>OnCompletionProposalExecute</c>.

      Warning: the event slot is <u>one</u> and cannot be shared. If an app uses it and the library adds a
        provider layer, one of the two gets pushed out: with a virtual method in between, a descendant keeps the
        event alive with <c>inherited</c> and adds its own part (<c>TCodeEditor</c> does so).
      Warning: synchronous. The popup draws the list right after this call, so it cannot be postponed here:
        slow candidates (file lists, language servers) require the provider to keep its own cache. }
    procedure DoCompletionProposalExecute(var AParams: TCompletionProposalParams); virtual;
    procedure DoOnCommandProcessed(ACommand: TTextEditorCommand; const AChar: Char; const AData: Pointer);
    procedure DoOnLeftMarginClick(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);
    procedure DoOnMinimapClick(const Y: Integer);
    procedure DoOnPaint;
    { Draws one line's share in the mark column (MarksPanel) of the gutter. Does nothing by default.

      Warning: this cannot be done with an overlay (<c>OnPaint</c>). An overlay receives only screen
        coordinates after the body frame is closed, so "which line is this y" must be solved again: that
        calculation, tangled with folding, view zones and word wrap, was already done by the row loop of
        <c>PaintD2D</c>, and two copies would some day disagree so that only the icon is off by a line. So the
        hook is placed inside that loop.
      Warning: called <u>before</u> the bookmarks: they share the column, so when both are on one line the
        bookmark is on top. A mark the user placed being hidden by an automatic mark reads as "what I placed
        disappeared", while the reverse is covered by the underline and the problem list.
      Warning: drawn in the <u>same frame</u> as the body: do not call <c>BeginD2DPaint</c> again here (it is
        already open). Just use <c>D2D</c>. }
    /// <param name="ALine">Line to draw: counted from 1 (like markers and lint).</param>
    /// <param name="ARect">Rectangle this line occupies in the mark column. Do not go outside it.</param>
    procedure DoPaintLineGutter(const ALine: Integer; const ARect: TRect); virtual;
    { Draws extra on one gutter row (including wrapped continuation rows). Does nothing by default.
      Warning: difference from <c>DoPaintLineGutter</c>: that is called only for the first row of a line, inside
        the mark column. This one is called per row, after everything up to the fold column is drawn, and gives
        the whole gutter width (including the empty band before the body), so that a mark covering one line
        vertically (changed line band) is not broken on wrapped rows. }
    /// <param name="ALine">Line to draw: counted from 1.</param>
    /// <param name="ARowRect">Rectangle this row occupies in the whole gutter: its right end is where the body
    ///   starts (includes <c>GutterGap</c>).</param>
    /// <param name="AIsFirstRow">Whether it is the first row of the line.</param>
    /// <param name="AIsLastRow">Whether it is the last row of the line.</param>
    procedure DoPaintGutterRow(const ALine: Integer; const ARowRect: TRect; const AIsFirstRow, AIsLastRow: Boolean); virtual;
    { Reports where the line end text (<c>DoGetLineEndText</c>) was drawn: a descendant must know the place to
      make that text clickable. Does nothing by default. }
    /// <param name="ALine">Line drawn: counted from 1.</param>
    /// <param name="ARect">Rectangle the text occupies (client coordinates).</param>
    procedure DoLineEndTextPainted(const ALine: Integer; const ARect: TRect); virtual;
    { Lines were inserted (ACount > 0) or removed (< 0): AIndex is the first line (from 0). Descendants holding things
      tied to lines move their positions.
      Warning: also called inside a batched update: do not paint. }
    procedure DoLinesShifted(const AIndex, ACount: Integer); virtual;
    { Draws extra on one body row. By default calls <c>OnPaintLineOverlay</c>.
      Warning: for the same reason as <c>DoPaintLineGutter</c>, it is drawn inside the row loop in the same
        frame: drawing it separately as an overlay would require solving "which line is this y" again, and some day
        they would disagree. }
    /// <param name="ALine">Line to draw: counted from 0 (like conceal and range styles).</param>
    procedure DoPaintLineOverlay(const ALine: Integer; const ALayer: TTextEditorLinePaintLayer; const ARowRect: TRect;
      const AOffsets: TArray<Integer>; const AConcealed, AIsFirstRow, AIsLastRow: Boolean); virtual;
    /// <summary>Text appended at the end of a line, given by a descendant. An empty string by default (draws
///   nothing).</summary>
    /// <param name="ALine">Line to draw: counted from 1 (like <see cref="DoPaintLineGutter"/>).</param>
    /// <param name="AColor">Text color. On entry it is the same color as inlay hints.</param>
    /// <param name="ABackColor">Plate color, laid faintly behind the text.
    ///   <c>TColors.SysNone</c> (default) lays no plate.</param>
    /// <returns>The text to append. An empty string draws nothing.</returns>
    /// <remarks>
    ///   Warning: it is <u>asked for</u>, not pushed in: keeping state separately would require updating it
    ///   every time the caret moves, and missing that sync once leaves old text.
    ///   <para>Warning: it does not push character columns (no effect on caret or clicks). It is inside the line clip,
    ///   so overflow is cut.</para>
    ///   <para>Warning: give text and plate <u>different colors</u>. With the same color, same-colored text on a
    ///   faint plate loses contrast: only the plate shows and the text is unreadable. It is the plate
    ///   that states the grade by color; the text must be readable first.</para>
    /// </remarks>
    function DoGetLineEndText(const ALine: Integer; var AColor: TColor;
      var ABackColor: TColor): string; virtual;
    { Draws extra on the overview band of the vertical scroll bar. Does nothing by default.

      Warning: gutter marks exist only for <u>lines now visible</u>. If there is an error on line five hundred
        of a thousand-line document, one has to scroll past it to know: that is why VS Code has an overview ruler.
        The scroll bar holds the whole document on one scale, so "what is where in the document" stands here.
        (For the same reason bookmarks are already drawn here: <c>PaintD2DScrollBarBookmarks</c>.)
      Warning: get line → y with <c>ScrollBarBookmarkY</c>. With two rulers, bookmarks and problems stand
        at different heights on the same line, and that drift shows only in long documents and is hard to find.
      Warning: drawn over the thumb: overlapping is better than being hidden. A mark is not decoration but the
        information "there is something there".
      Warning: inside the body frame, so do not call <c>BeginD2DPaint</c> again. }
    /// <param name="ABarRect">Rectangle of the whole vertical scroll bar.</param>
    /// <param name="ATrack">Band for placing marks (without the up and down arrow places).</param>
    procedure DoPaintScrollBarOverview(const ABarRect, ATrack: TRect); virtual;
    /// <summary>The y (pixels) where that line is placed on the overview band.</summary>
    /// <param name="ATrack">Band for placing marks.</param>
    /// <param name="ALine">Line number counted from 0.</param>
    /// <returns>A y coordinate inside the band.</returns>
    /// <remarks>
    ///   Warning: raised from private: a descendant overriding <see cref="DoPaintScrollBarOverview"/> must
    ///   measure with the same ruler as the bookmarks. With two rulers the same line stands at different
    ///   heights, and that drift shows only in long documents and is hard to find.
    /// </remarks>
    function ScrollBarBookmarkY(const ATrack: TRect; const ALine: Integer): Integer;
    /// <summary>The band for placing marks: the scroll bar rectangle without the up and down arrow
///   places.</summary>
    /// <returns>The band. An empty rectangle if there is no vertical bar or it is too shallow.</returns>
    /// <remarks>
    ///   Warning: it does not look at bookmarks: the band exists even without bookmarks. That is the only
    ///   difference from <see cref="ScrollBarBookmarkTrack"/>.
    /// </remarks>
    function ScrollBarOverviewTrack: TRect;
    /// <summary>The band for placing bookmarks: an empty rectangle if there is no bookmark.</summary>
    /// <returns>The band. An empty rectangle if there are no bookmarks.</returns>
    function ScrollBarBookmarkTrack: TRect;
    /// <summary>The lane used by bookmarks (horizontal range) on the overview band. The vertical extent is set
///   by the band.</summary>
    /// <param name="ABarRect">Rectangle of the whole vertical scroll bar.</param>
    /// <returns>The left half.</returns>
    function ScrollBarBookmarkLane(const ABarRect: TRect): TRect;
    /// <summary>The lane used by problem marks (horizontal range) on the overview band. The vertical extent is
///   set by the band.</summary>
    /// <param name="ABarRect">Rectangle of the whole vertical scroll bar.</param>
    /// <returns>The right half: does not overlap <see cref="ScrollBarBookmarkLane"/>.</returns>
    /// <remarks>
    ///   Warning: these two functions are the only rulers that split the lanes. If each drawing side had its
    ///   own calculation, fixing only one would make one cover the other on the same line. Non-overlap is
    ///   guaranteed only here.
    /// </remarks>
    function ScrollBarOverviewLane(const ABarRect: TRect): TRect;
    // position of the snippet placeholder input indicator: the host (app) subclass provides it by override.
    //   PaintD2D draws a D2D box for each mark to show a "type here" guide (bypasses the OS caret). Empty array by
    //   default.
    function GetSnippetMarks: TTextEditorSnippetMarks; virtual;
    procedure DoOnProcessCommand(var ACommand: TTextEditorCommand; var AChar: Char; const AData: Pointer); virtual;
    procedure DoOnSearchMapClick(const Y: Integer);
    procedure DoSearchStringNotFoundDialog; virtual;
    procedure DoTripleClick;
    procedure DragCanceled; override;
    procedure DragOver(ASource: TObject; X, Y: Integer; AState: TDragState; var AAccept: Boolean); override;
    procedure FreeCompletionProposalPopupWindow;
    procedure FreeHintForm;
    procedure HideCaret;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure KeyPressW(var AKey: Char);
    procedure AskCharacter(var AKey: Char); override;
    procedure KeyUp(var AKey: Word; AShift: TShiftState); override;
    procedure Loaded; override;
    procedure MarkListChange(ASender: TObject);
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(AShift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer); override;
    procedure NotifyHookedCommandHandlers(const AAfterProcessing: Boolean; var ACommand: TTextEditorCommand; var AChar: Char; const AData: Pointer);
    // pretty comment hook: the D2D token paint calls it with the line text and token positions. A descendant class
    // returns the foreground color and style according to the line comment marker (AApplied=True when applied).
    // No-op by default.
    function DoGetPrettyCommentColor(const ALineText: string; const ATokenPos: Integer;
      const ADefault: TColor; var AStyles: TFontStyles; out AApplied: Boolean): TColor; virtual;
    function D2DCharOffsets(const ALine: string): TArray<Integer>;
    /// <summary>Character offsets of one text line: <c>D2DCharOffsets</c> multiplied by the line's scale
///   (<see cref="LineScale"/>).</summary>
    /// <param name="ALine">0-based text line: decides the scale.</param>
    /// <param name="AText">Text to measure (usually the line's text, the summary for a folded header line). The
    ///   caller turns conceal on.</param>
    /// <returns>Result[i] = width of the first i characters (px).</returns>
    /// <remarks>Warning: drawing, caret, hit test and wrap measuring all use this: measuring without the scale
    ///   anywhere makes the caret drift from the text on large lines.</remarks>
    function D2DLineOffsets(const ALine: Integer; const AText: string): TArray<Integer>;
    function D2DCollapsedFoldText(const AFoldRange: TTextEditorCodeFoldingRange): string;
    function D2DDiffKindForLine(const ATextLine: Integer): TTextEditorDiffKind;
    // Pixel scrolling: row layout layer. protected so that descendants and tests ask line ↔ pixel from the same
    //   source.
    /// <summary>Returns the row layout. If invalidated, rebuilds it together with the line number cache.</summary>
    function  RowLayout: TRowLayout;
    /// <summary>Invalidates the row layout. The next <see cref="RowLayout"/> call rebuilds it.</summary>
    procedure InvalidateRowLayout;
    /// <summary>Current height of one view zone (px): line count × line height + DPI conversion of logical
///   px.</summary>
    /// <param name="AIndex">Index into the view zone array.</param>
    function  ViewZonePixelHeight(const AIndex: Integer): Integer;
    /// <summary>Picture area height of one line hiding range (px): computed like a view zone.</summary>
    function  HiddenRangePixelHeight(const AIndex: Integer): Integer;
    /// <summary>Decides again the line range to expand (caret line + lines the selection covers).</summary>
    /// <param name="ACaretLine">Line where the caret will stand (0-based).</param>
    /// <returns>True if the ranges to hide changed: the line number cache was then rebuilt at once (row numbers
    ///   changed).</returns>
    function  UpdateHiddenReveal(const ACaretLine: Integer): Boolean;
    /// <summary>Whether one range should be hidden now (it does not touch the expanded line range and its lines are
///   inside the document).</summary>
    function  HiddenRangeWanted(const AIndex: Integer): Boolean;
    /// <summary>Whether moving the caret one row would skip a hiding range.</summary>
    /// <param name="ACurrent">Current view position of the caret.</param>
    /// <param name="AY">+1 (down), -1 (up). Anything else always returns -1 (page movement skips).</param>
    /// <returns>The line to enter (the first line of the range going down, the last going up). -1 if none.</returns>
    function  HiddenRangeCrossed(const ACurrent: TTextEditorViewPosition; const AY: Integer): Integer;
    /// <summary>Moves the hiding ranges by as many lines as were inserted or deleted (counted like
///   bookmarks).</summary>
    /// <param name="AIndex">First line inserted or deleted (0-based).</param>
    /// <param name="ACount">Positive if inserted, negative if deleted.</param>
    procedure ShiftHiddenRanges(const AIndex, ACount: Integer);
    function  IsLinesShared: Boolean; // [SC] shared buffer
    procedure ShiftChainedPositions(const AIndex, ACount: Integer); // [SC] shared buffer
    procedure UnchainDependents; // [SC] shared buffer
    function  FindChainSuccessor: TCustomTextEditor; // [SC] shared buffer
    // Word wrap: protected so that descendants and tests ask row ranges from the same source.
    /// <summary>The range of one screen row (from which character of which line, how many characters, indent px of
    /// continuation rows).</summary>
    /// <param name="ARow">Screen row (0-based). Meaningful only when word wrap is on.</param>
    /// <returns>That row of the row range table. An empty record (Line = -1) if out of range.</returns>
    function  WrapRowAt(const ARow: Integer): TWrapRow;
    // Word wrap: which section of a line painting draws where, per row. Tests look at this instead of painting.
    /// <summary>Gets the line section and horizontal shift that one screen row draws. When word wrap is off or the
    ///   line is one row, the section is the whole line and the shift is 0.</summary>
    /// <param name="ARow">Screen row (0-based).</param>
    /// <param name="AStart">Start character of the section (0-based in the line).</param>
    /// <param name="ALength">Number of characters in the section.</param>
    /// <param name="AXShift">Value added to the character X (text origin + offset) =
    ///   <c>IndentPx - Offsets[AStart]</c>. The offsets are <c>D2DCharOffsets</c> (conceal not applied).</param>
    /// <param name="AIsFirst">Whether it is the first row of the line: gutter line number, bookmarks and fold glyph
    ///   only here.</param>
    /// <param name="AIsLast">Whether it is the last row of the line: line end decorations (fold characters, end
    ///   inlay) only here.</param>
    /// <returns>False if the row is out of range.</returns>
    function  RowPaintSegment(const ARow: Integer; out AStart, ALength, AXShift: Integer;
      out AIsFirst, AIsLast: Boolean): Boolean; overload;
    /// <summary>For painting: receives the offsets for drawing that line (conceal applied) and counts the shift with
///   them.</summary>
    /// <param name="ARow">Screen row (0-based).</param>
    /// <param name="ALine">Text line drawn on that row (0-based). If it differs from the table's line (stale table),
    ///   falls back to the whole line.</param>
    /// <param name="AOffsets">Character offsets of the text to draw. Length = text length + 1.</param>
    /// <param name="AStart">Start character of the section (0-based).</param>
    /// <param name="ALength">Number of characters in the section.</param>
    /// <param name="AXShift"><c>IndentPx - AOffsets[AStart]</c>.</param>
    /// <param name="AIsFirst">Whether it is the first row of the line.</param>
    /// <param name="AIsLast">Whether it is the last row of the line.</param>
    procedure RowPaintSegment(const ARow, ALine: Integer; const AOffsets: TArray<Integer>;
      out AStart, ALength, AXShift: Integer; out AIsFirst, AIsLast: Boolean); overload;
    // Word wrap: separated from painting and protected so that tests ask directly.
    /// <summary>Position of the minimap viewport (the part now visible). With word wrap on it is in screen
    /// rows.</summary>
    /// <param name="ATopRow">Number of rows from the first minimap row to the top of the viewport.</param>
    /// <param name="ARowCount">Viewport height (rows). 0 or more.</param>
    procedure MinimapViewportRows(out ATopRow, ARowCount: Integer);
    procedure SetMinimapHot(const AHot: Boolean);
    procedure PaintD2DMinimapMarks(const AStart, ALeft, ARight, ALineHeight: Integer; const AWrapped: Boolean);
    /// <summary>Caret X drawn on the ruler (px, client coordinates). With word wrap on, the X on the row where the
    ///   caret is drawn (including the indent of continuation rows).</summary>
    function  RulerCaretX: Integer;
    /// <summary>X of the selection start side of the ruler selection band (px, client coordinates). Same coordinate
    ///   system as <c>RulerCaretX</c>: with word wrap on, the X on the row where the selection start character is
    ///   drawn.</summary>
    function  RulerSelectionStartX: Integer;
    // Pixel scrolling: vertical scroll limit and notification
    /// <summary>Height (px) of the vertical area where text is placed: minus the top margin, ruler and reserved
    /// horizontal bar.</summary>
    function  GetTextAreaHeight: Integer;
    /// <summary>Maximum of <c>ScrollY</c> (px). 0 if the content is shorter than the text area.</summary>
    function  GetMaxScrollY: Integer;
    // Pixel scrolling: protected so that tests can ask the bar state (px) directly.
    /// <summary>Builds the state passed to the platform scroll bar renderer (the renderer decides geometry and
    /// stages).</summary>
    function  ScrollBarState(const AVertical: Boolean): TScrollBarState;
    // Pixel scrolling: protected so that descendants and tests ask the pixel→row conversion from the same source
    //   (RowLayout).
    /// <summary>View row (1-based, clamped to the document) that the client Y coordinate falls on.</summary>
    function  GetSelectedRow(const AY: Integer): Integer;
    // Pixel scrolling: keeps MouseDown's "outside/inside text" decision in one place so that tests ask the same
    //   function.
    /// <summary>Whether client Y is below the bottom of the last view row (the empty area past the end of the
    /// document).</summary>
    /// <param name="AY">Client Y coordinate.</param>
    /// <returns>True if below the last line. False over the text of the last line.</returns>
    function  IsPastEndOfFileY(const AY: Integer): Boolean;
    /// <summary>Whether a client coordinate is over an actual text line: for hover decisions.</summary>
    /// <remarks>The gutter, chip band (view zone) and below the last line are not over a line.</remarks>
    /// <param name="X">Client X coordinate.</param>
    /// <param name="Y">Client Y coordinate.</param>
    /// <param name="AOnText">True if over a line and left of the end of that line's text. With word wrap on, only
    ///   whether it is over a line is checked.</param>
    /// <returns>True if over a line.</returns>
    function  IsPointOnTextRow(const X, Y: Integer; out AOnText: Boolean): Boolean;
    /// <summary>Calls <c>OnScroll</c>. Called only from setters where the scroll position actually changed.</summary>
    /// <param name="AScrollBar">Direction that changed.</param>
    procedure DoScroll(const AScrollBar: TScrollBarKind); overload; virtual;
    // Synchronized folding of the left and right sides of the compare view
    /// <summary>Calls <c>OnFoldChanged</c>. Called after a fold or unfold operation finishes.</summary>
    procedure DoFoldChanged; virtual;
    // Pixel scrolling: the row Y used by the paint loop. A test checks it is the same calculation as the caret
//   (ViewPositionToPixels).
    /// <summary>Client Y where the text area starts: the top margin and (if shown) the ruler height.</summary>
    /// <returns>px.</returns>
    function  PaintTopOffset: Integer;
    /// <summary>Client Y of the top of a view row's area (including the view zones above that row).</summary>
    /// <param name="ALayout">Row layout settled for this paint (<see cref="RowLayout"/> received first in a separate
    ///   statement).</param>
    /// <param name="AViewRow0">0-based view row.</param>
    /// <returns>px. With partial scrolling it can go above the text area and be negative.</returns>
    function  RowPaintTop(const ALayout: TRowLayout; const AViewRow0: Integer): Integer;
    /// <summary>Client Y of the text top of a view row: the <c>LY</c> of the paint loop.</summary>
    /// <param name="ALayout">Row layout settled for this paint.</param>
    /// <param name="AViewRow0">0-based view row.</param>
    /// <returns>px.</returns>
    /// <remarks>Outside simple mode it must equal the Y of <see cref="ViewPositionToPixels"/>.</remarks>
    function  RowPaintY(const ALayout: TRowLayout; const AViewRow0: Integer): Integer;
    /// <summary>Stacks and draws the view zones attached above one row, from the top. Also updates the hit rectangles of
///   code lens buttons.</summary>
    /// <param name="AZones">View zones of that row (<c>TRowLayout.ZonesAt</c>).</param>
    /// <param name="ATop">Client Y of the top of the first view zone.</param>
    /// <param name="ATextX0">Origin X of the text area with horizontal scrolling applied.</param>
    procedure PaintD2DViewZones(const AZones: TRowZones; const ATop, ATextX0: Integer);
    /// <summary>Whether a view row covers even one pixel of the text area: also true for partial rows cut at the top or
///   bottom.</summary>
    /// <param name="AViewRow1">1-based view row.</param>
    /// <returns>True if it does. Generously true even for a row just touching the lower boundary (the clip cuts the
    ///   drawing).</returns>
    /// <remarks><c>TopLine + VisibleCount</c> is rounded down, so it misses the partial bottom row when partially
    ///   scrolled.</remarks>
    function  IsViewRowOnScreen(const AViewRow1: Integer): Boolean;
    function PaintD2D: Boolean;
    procedure Paint; override;

    procedure PaintProgress(Sender: TObject);
    procedure PaintProgressBar;
    procedure RedoItem;
    procedure ResetCaret;
    procedure ScanCodeFoldingRanges; virtual;
    procedure SetAlwaysShowCaret(const AValue: Boolean);
    procedure SetName(const AValue: TComponentName); override;
    procedure SetReadOnly(const AValue: Boolean); virtual;
    procedure SetViewPosition(const AValue: TTextEditorViewPosition);
    procedure ShowCaret;
    procedure UndoItem;
    procedure UpdateMouseCursor;
    { the pointer for where it is now (0: none of the editor's) - UpdateMouseCursor sets it, and the window asks
      for it (CursorHandleAt): the editor's Handle is a message-only window, its WM_SETCURSOR never comes }
    function MouseCursorHandle: HCURSOR;
  public
    function TakesComposedText: Boolean; override;
    procedure EndComposition(AKeeps: Boolean); override;
    { the pointer over APoint (client coordinates) }
    function MouseCursorHandleAt(const APoint: TPoint): HCURSOR;
    function CursorHandleAt(X, Y: Single): HCURSOR; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    // class-level access: the editor that most recently received focus and the list of all instances
    class property ActiveEditor: TCustomTextEditor read FActiveEditor;
    class property EditorCount: Integer read GetEditorCount;
    class property Editors[const AIndex: Integer]: TCustomTextEditor read GetEditor;

    /// <summary>Carries the look and helpers over from another editor: for making a second pane that views the same
///   document the same as the source.</summary>
    /// <param name="ASource">Editor to copy from. If nil or itself, nothing happens.</param>
    /// <remarks>
    ///   <para>Carried over: highlight definitions (borrowed, see <see cref="ShareHighlighter"/>), font, font style,
    ///   colors, zoom, options, line spacing, overrides, current line, bracket pair, special characters, unknown
    ///   characters, search, replace, selection, tab, undo and sync edit settings, left margin (line numbers,
    ///   bookmark column), right margin, ruler, minimap, scroll, word wrap, folding settings, auto completion
    ///   settings, key commands, read-only, always show caret, border, cursor.</para>
    ///   <para>Warning: not carried over: state separate per pane: caret, selection, scroll position, folded
    ///   sections, bookmarks, marks, multi-carets, hidden ranges. The text (lines, undo) is shared by
    ///   <c>ChainEditor</c>. Event handlers the app hooked are not carried over either, because telling which editor
    ///   an event came from is the app's job.</para>
    ///   <para>A descendant <c>override</c>s it to add its own fields and calls <c>inherited</c> first.</para>
    /// </remarks>
    procedure AssignEditorSettings(const ASource: TCustomTextEditor); virtual;
    /// <summary>If a split box is being dragged, stops (removes the preview line). Does nothing if not
///   dragging.</summary>
    procedure CancelSplitDrag;
    /// <summary>Whether the split box of that direction is visible (whether <see cref="SplitBoxMode"/> contains
///   it).</summary>
    /// <param name="ADirection">Direction asked about.</param>
    /// <returns>True if visible.</returns>
    function  HasSplitBox(const ADirection: TEditorSplitDirection): Boolean;
    /// <summary>Whether the split line may be put at that position: false if too close to an edge (dropping there
///   does not split).</summary>
    /// <param name="ADirection">Direction to split.</param>
    /// <param name="APosition">Position in editor client coordinates (Y for top/bottom, X for left/right).</param>
    /// <returns>True if both panes keep at least 40px at 96DPI.</returns>
    function  IsSplitPositionValid(const ADirection: TEditorSplitDirection; const APosition: Integer): Boolean;
    /// <summary>Whether the point is over a split box.</summary>
    /// <param name="APoint">Editor client coordinates.</param>
    /// <param name="ADirection">If over one, the direction of that box.</param>
    /// <returns>True if over a visible split box.</returns>
    function  SplitBoxAt(const APoint: TPoint; out ADirection: TEditorSplitDirection): Boolean;
    /// <summary>Position of the split box (editor client coordinates). An empty rectangle if that direction is
///   off.</summary>
    /// <param name="ADirection">Direction of the box.</param>
    /// <returns>The top/bottom box is at the top right corner (top of the vertical bar); the left/right box is at the
    ///   right end of the horizontal bar, or, without a horizontal bar (word wrap and so on), at the bottom of the
    ///   vertical bar's place.</returns>
    /// <remarks>Even when the bar is auto-hidden the box is always there: a handle that "shows only when you hover",
    ///   like a hidden bar, could not be found.</remarks>
    function  SplitBoxRect(const ADirection: TEditorSplitDirection): TRect;

    /// <summary>Split box to show on the scroll bar. Default <c>esmNone</c> (no box: the scroll bar looks and works
///   as before).</summary>
    /// <remarks>Dragging and dropping the box only raises <see cref="OnSplitBoxDrop"/>: the receiver
    ///   (<c>TSplitEditorHost</c>) does the actual splitting. In already split panes the receiver sets it back to
    ///   <c>esmNone</c>.</remarks>
    property SplitBoxMode: TEditorSplitMode read FSplitBoxMode write SetSplitBoxMode;
    /// <summary>Whether a split box is being dragged.</summary>
    property SplitDragging: Boolean read FSplitDragActive;
    /// <summary>Comes once when the position the split box was dropped at is acceptable
    ///   (<see cref="IsSplitPositionValid"/>). Double-clicking the box gives the middle position.</summary>
    property OnSplitBoxDrop: TEditorSplitBoxDropEvent read FOnSplitBoxDrop write FOnSplitBoxDrop;

    function CanFocus: Boolean; override;
    function CaretInView: Boolean;
    function CharacterCount(const ASelected: Boolean = False): Integer;
    function CreateHighlighterStream(const AName: string): TStream; virtual;
    function DeleteBookmark(const ALine: Integer; const AIndex: Integer): Boolean; overload;
    function FindFirst: Boolean;
    function FindLast: Boolean;
    function FindNext(const AHandleNotFound: Boolean = True): Boolean;
    function FindPrevious(const AHandleNotFound: Boolean = True): Boolean;
    function GetBookmark(const AIndex: Integer; var ATextPosition: TTextEditorTextPosition): Boolean;
    function GetClipboardText: string;
    function GetCompareLineNumberOffsetCache(const ALine: Integer): Integer;
    function GetNextBreakPosition(const ATextPosition: TTextEditorTextPosition): TTextEditorTextPosition;
    function GetPreviousBreakPosition(const ATextPosition: TTextEditorTextPosition): TTextEditorTextPosition;
    function GetTextPositionOfMouse(out ATextPosition: TTextEditorTextPosition): Boolean;
    function GetWordAtPixels(const X, Y: Integer): string;
    function IsCaretOnFirstLine: Boolean;
    function IsCaretOnLastLine: Boolean;
    function IsCommentAtCaretPosition: Boolean;
    function IsCommentChar(const AChar: Char): Boolean;
    function IsEmpty: Boolean;
    function IsKeywordAtCaretPosition(const APOpenKeyWord: PBoolean = nil): Boolean;
    function IsKeywordAtCaretPositionOrAfter(const ATextPosition: TTextEditorTextPosition): Boolean;
    /// <summary>
    ///   Answers which area of the editor a coordinate (client relative) is in.
    /// </summary>
    /// <param name="X">Client X.</param>
    /// <param name="Y">Client Y.</param>
    /// <returns>The area at that position. <c>ehtText</c> for the body.</returns>
    /// <remarks>
    ///   Warning: this is for whoever intercepts the mouse. For a descendant or host to use clicks its own way
    ///   (e.g. <c>Ctrl</c>+click for "go to declaration"), it must know "is the clicked spot the body", but the values
    ///   used for that test (<c>FLeftMarginWidth</c>, minimap sides, search map width) are all <c>strict private</c>,
    ///   so it had to be recomputed outside: with two copies of the rule, some day only one gets fixed.
    ///   <para>Warning: the order of the tests is the same as <see cref="MouseDown"/>: if which side catches
    ///   first differed between the two where areas overlap, the minimap could react where the hit test answered
    ///   "body".</para>
    ///   <para>Warning: the body boundary is 4px lenient like <c>MouseDown</c> (<c>X + 4 &gt; left
    ///   margin</c>): slack to make the first character easy to grab, and it must be here too for both places to
    ///   answer the same.</para>
    /// </remarks>
    function HitTest(const X, Y: Integer): TTextEditorHitTest;
    /// <summary>
    ///   Marks one word as a link: underlines it and changes the mouse cursor to a hand.
    /// </summary>
    /// <param name="ALine">1-based line number.</param>
    /// <param name="AStartChar">1-based start character.</param>
    /// <param name="AEndChar">1-based end character (exclusive: this position is not included).</param>
    /// <remarks>
    ///   Warning: the editor does not know what a link is. "Is there somewhere to go with this name" can be
    ///   answered only by the host holding the outline and symbol index. So the decision is made outside and
    ///   the editor only marks: the usage is that a host moving the mouse with <c>Ctrl</c> held calls this
    ///   each time the word changes.
    ///   <para>Warning: giving the same range again does nothing: redrawing on every mouse movement would make the
    ///   editor flicker.</para>
    /// </remarks>
    procedure SetLinkWord(const ALine, AStartChar, AEndChar: Integer);
    /// <summary>Removes the link mark (when <c>Ctrl</c> is released or the pointer leaves the word).</summary>
    procedure ClearLinkWord;
    /// <summary>
    ///   With <see cref="CtrlClickLinks"/>, marks as a link the code word under the pointer (client coordinates X, Y)
    ///   while only <c>Ctrl</c> is pressed. Removes it if another modifier or button is pressed or it is not a word
    ///   (comment, string, number, reserved word, symbol, past the end of the line).
    /// </summary>
    procedure UpdateCtrlLink(const AShift: TShiftState; const X, Y: Integer);
    /// <summary>Faintly paints the positions of the same name (the name at the caret): Top = line (from 0), Left and
///   Right = column (from 1, Right excluded). An empty array removes them.</summary>
    procedure SetNameSpots(const ASpots: TArray<TRect>);
    function NameSpots: TArray<TRect>;
    /// <summary>Whether a word is marked as a link now.</summary>
    function  HasLinkWord: Boolean;
    function IsMultiEditCaretFound(const ALine: Integer): Boolean;
    function IsTextPositionInSelection(const ATextPosition: TTextEditorTextPosition): Boolean;
    function IsWordBreakChar(const AChar: Char): Boolean; inline;
    function IsWordSelected: Boolean;
    // Word wrap. Number of screen rows per line, used by the compare view to align the rows of two editors.
    /// <summary>Returns the number of rows one line takes on screen. With word wrap on, the number of split rows;
    /// off, 1 for a visible line. A folded hidden line is 0. A deferred re-split is finished first.</summary>
    /// <remarks>If the editor is not visible (<c>Visible = False</c>) or has no width yet, the break width cannot be
    ///   measured, so even with wrap on every visible line is 1. When visible again it re-splits, and
    ///   <c>OnWrapChanged</c> is called if the row count changed.</remarks>
    /// <param name="ALine">Line number (1-based).</param>
    /// <returns>Number of screen rows. 0 if the line number is out of range.</returns>
    function LineRowCount(const ALine: Integer): Integer;
    /// <summary>Returns the screen row counts of all lines at once. The rules are the same as <c>LineRowCount</c>.</summary>
    /// <returns>An array as long as the line count (0-based: index i is line number i + 1). A new copy on every
    ///   call.</returns>
    function LineRowCounts: TArray<Integer>;
    function PixelsToTextPosition(const X, Y: Integer): TTextEditorTextPosition; overload;
    // Word wrap
    /// <summary>Converts a pixel position into a text position, and also tells whether it is past the end of a row
    /// (the preceding-row side of a boundary).</summary>
    /// <param name="X">Client X (px).</param>
    /// <param name="Y">Client Y (px).</param>
    /// <param name="AAtRowEnd">True if word wrap is on and the point is past the end of a row that has a
    ///   continuation row. Pass it to <c>SetCaretTextPosition</c> when placing the caret there.</param>
    /// <returns>Text position (line 0-based, character 1-based).</returns>
    function PixelsToTextPosition(const X, Y: Integer; out AAtRowEnd: Boolean): TTextEditorTextPosition; overload;
    /// <summary>Finds the replacement characters (<c>Replacement</c> of <c>OnConcealEx</c>) drawn under a
///   client point.</summary>
    /// <param name="X">Client X (px).</param>
    /// <param name="Y">Client Y (px).</param>
    /// <param name="ALine">If found, that line (0-based), otherwise -1.</param>
    /// <param name="ASpan">The range found (Start is 1-based).</param>
    /// <returns>True if the point is on replacement characters.</returns>
    /// <remarks>Warning: expanded lines (caret, selection) draw no replacement characters, so it is always False
    ///   there. Ranges that only hide (width 0) cannot be pointed at either.
    ///   Use it to intercept a click before the caret moves (checkbox toggle): once the caret enters, the line
    ///   expands and the glyph disappears.</remarks>
    function ConcealReplacementAt(const X, Y: Integer; out ALine: Integer; out ASpan: TTextEditorConcealSpan): Boolean;
    // Word wrap: raised from protected so that outsiders (compare view and so on) can place the caret with the
//   row-end result of PixelsToTextPosition.
    /// <summary>Moves the caret to a text position. If it is a row boundary (end of the preceding row = start of the
    /// next), chooses which row to stand on. Assigning <c>TextPosition</c> is the same as calling this with
    /// <c>AAtRowEnd = False</c>.</summary>
    /// <param name="AValue">New caret position (line 0-based, character 1-based).</param>
    /// <param name="AAtRowEnd">True places it at the end of the preceding row on a boundary (same as the End key or a
    ///   click past the row end). Not used if the position is not a boundary or word wrap is off.</param>
    procedure SetCaretTextPosition(const AValue: TTextEditorTextPosition; const AAtRowEnd: Boolean);
    /// <summary>Whether the caret stands at the end of the preceding row on a row boundary (went to the row end with
///   End or clicked past it). The row where the caret is drawn is the one chosen by this value. Always False when
///   word wrap is off.</summary>
    property CaretAtRowEnd: Boolean read FCaretAtRowEnd;
    function ReplaceSelectedText(const AReplaceText: string; const ASearchText: string; const AAction: TTextEditorReplaceTextAction = rtaReplace): Boolean;
    function ReplaceText(const ASearchText: string; const AReplaceText: string; const AReplaceAll: Boolean = True; const APageIndex: Integer = -1): Integer;
    function SaveToFile(const AFilename: string; const AEncoding: System.SysUtils.TEncoding = nil): Boolean;
    /// <summary>Searches the whole document and collects positions in <c>Search.Items</c> (changes nothing).</summary>
    /// <param name="ASearchText">The text to find. If empty, <c>Search.SearchText</c> is used.</param>
    /// <returns>True if there is at least one match.</returns>
    /// <remarks>
    ///   Warning: raised from protected: "how many places match" is what a find screen always asks (it shows
    ///   "n matches" each time a character is typed), but there was no way to ask from outside, so users wrote their
    ///   own document-scanning code again. Counting is done once, here.
    ///   Warning: the result stays in <c>Search.Items</c>: the count is its <c>Count</c>.
    /// </remarks>
    function SearchAll(const ASearchText: string = ''): Boolean;
    function SearchStatus: string;
    function TextToHTML(const AClipboardFormat: Boolean = False): string;
    function TextToViewPosition(const ATextPosition: TTextEditorTextPosition): TTextEditorViewPosition; overload;
    // Word wrap
    /// <summary>Converts a text position into a view position (screen row, column in the row). Chooses which row a
    /// row boundary counts as.</summary>
    /// <param name="ATextPosition">Text position (line 0-based, character 1-based).</param>
    /// <param name="APreferRowEnd">True takes a boundary (end of the preceding row = start of the next) as the end of
    ///   the preceding row; False as the start of the next. Not used when word wrap is off.</param>
    /// <returns>View position (row and column 1-based). The column is the tab-expanded cell counted from the first
    ///   character of that row.</returns>
    function TextToViewPosition(const ATextPosition: TTextEditorTextPosition;
      const APreferRowEnd: Boolean): TTextEditorViewPosition; overload;
    function TranslateKeyCode(const ACode: Word; const AShift: TShiftState): TTextEditorCommand;
    function ViewPositionToPixels(const AViewPosition: TTextEditorViewPosition; const ALineText: string = ''): TPoint;
    function ViewToTextPosition(const AViewPosition: TTextEditorViewPosition): TTextEditorTextPosition;
    /// <summary>The text line (0-based) that a point on the minimap (client coordinates) points to. -1 outside the
///   minimap.</summary>
    /// <remarks>Opened for minimap previews (a window showing the code under the mouse).</remarks>
    function MinimapTextLineAt(const X, Y: Integer): Integer;
    function WordAtCursor: string;
    /// <summary>Shows the hover information at the caret: the same window and content as mouse hover (for keyboard
///   users).</summary>
    /// <remarks>If there is no information, nothing is shown. Closes on the next key press or mouse movement.</remarks>
    procedure ShowHoverInfoAtCaret;
    function WordAtMouse(const ASelect: Boolean = False): string;
    function WordAtTextPosition(const ATextPosition: TTextEditorTextPosition; const ASelect: Boolean = False; const AAllowedBreakChars: TSysCharSet = []): string;
    function WordCount(const ASelected: Boolean = False): Integer;
    function WordEnd(const ATextPosition: TTextEditorTextPosition): TTextEditorTextPosition; overload;
    function WordEnd: TTextEditorTextPosition; overload;
    function WordStart(const ATextPosition: TTextEditorTextPosition): TTextEditorTextPosition; overload;
    function WordStart: TTextEditorTextPosition; overload;
    procedure AddCaret(const AViewPosition: TTextEditorViewPosition);
    /// <summary>
    ///   Multiple carets: with no selection, selects the word at the caret; with one (within a line), adds a caret and
    ///   selection at the next occurrence of that text (wraps from the end to the start). With AAll, all occurrences.
    ///   Input goes into each selection. True if something was added.
    /// </summary>
    function SelectNextOccurrence(const AAll: Boolean = False): Boolean;
    /// <summary>Adds a caret at the same column on the line above (or below) the caret (from the topmost or bottommost of
///   the carets).</summary>
    procedure AddCaretVertically(const ADown: Boolean);
    /// <summary>Number of multiple carets (0 if none).</summary>
    function MultiCaretCount: Integer;
    /// <summary>Adds one syntax diagnostic wavy underline and repaints. Coordinates are 0-based (line/column), and the
///   column range is [AStartCol, AEndCol), exclusive.</summary>
    /// <param name="ALine0">0-based text line of the diagnostic</param>
    /// <param name="AStartCol">0-based start column</param>
    /// <param name="AEndCol">0-based end column (exclusive)</param>
    /// <param name="AColor">Wave color</param>
    procedure AddDiagnostic(const ALine0, AStartCol, AEndCol: Integer; const AColor: TColor; const AFade: Boolean = False);
    procedure AddKeyCommand(const ACommand: TTextEditorCommand; const AShift: TShiftState; const AKey: Word; const ASecondaryShift: TShiftState = []; const ASecondaryKey: Word = 0);
    procedure AddKeyDownHandler(AHandler: TKeyEvent);
    procedure AddKeyPressHandler(AHandler: TTextEditorKeyPressWEvent);
    procedure AddKeyUpHandler(AHandler: TKeyEvent);
    procedure AddMouseCursorHandler(AHandler: TTextEditorMouseCursorEvent);
    procedure AddMouseDownHandler(AHandler: TMouseEvent);
    procedure AddMouseUpHandler(AHandler: TMouseEvent);
    procedure AddMultipleCarets(const AViewPosition: TTextEditorViewPosition);
    procedure AfterConstruction; override;
    procedure Assign(ASource: TPersistent); override;
    procedure BeginUndoBlock;
    // Pixel scrolling: batched view zone update
    /// <summary>Starts a batched view zone update. Until the matching <see cref="EndViewZoneUpdate"/>, adding or
    /// removing view zones only invalidates the layout and requests repaint, and the scroll bars are updated once at
    /// the end.</summary>
    /// <remarks>Wrap with this when adding several view zones or removing and re-adding them. At the end the bars and
    ///   layout are matched at once, and <c>OnScroll</c> comes once then if the layout moved the scroll position.
    ///   Without wrapping, the bar update is deferred to the next paint and the bar state is stale meanwhile
    ///   (<c>ContentHeight</c> and <c>ScrollY</c> are always right since their getters build the layout).
    ///   It can be nested, and the outermost <see cref="EndViewZoneUpdate"/> applies it. Pair it with
    ///   <c>try..finally</c>.</remarks>
    procedure BeginViewZoneUpdate;
    /// <summary>Ends a batched view zone update. On the outermost call, updates the scroll bars once and repaints.</summary>
    /// <remarks>If the layout rebuild moved the scroll position to keep the viewed line, <c>OnScroll</c> is called
    ///   once here. Calling it without a match does nothing.</remarks>
    procedure EndViewZoneUpdate;
    procedure AddD2DCodeLensAction(const ALine: Integer; const ACaption: string; const AOnClick: TProc);
    procedure AddD2DDiffLine(const ALine: Integer; const AKind: TTextEditorDiffKind);
    procedure AddD2DInlineHint(const ALine: Integer; const AText: string);
    procedure AddD2DViewZone(const ALine, AHeight: Integer; const AText: string);
    // Pixel scrolling: a view zone whose height is given as a line count
    /// <summary>Attaches a caller-drawn view zone above a text line.</summary>
    /// <param name="ALine">0-based text line. If equal to the line count, it is attached below the last line.</param>
    /// <param name="ALineCount">Height (line count). Follows the line height on zoom and DPI changes.</param>
    /// <param name="APaint">Callback that draws the area. nil leaves it blank.</param>
    procedure AddD2DViewZonePainter(const ALine, ALineCount: Integer; const APaint: TTextEditorViewZonePaintProc); overload;
    /// <summary>Attaches a caller-drawn view zone with a height of a multiple of the line height plus logical
///   px.</summary>
    /// <param name="ALine">0-based text line. If equal to the line count, it is attached below the last line.</param>
    /// <param name="ALineCount">Multiple of the line height (0 or more).</param>
    /// <param name="AHeightPx96">Height to add (96DPI logical px, 0 or more). The layout scales it to the current
    ///   scale.</param>
    /// <param name="APaint">Callback that draws the area. nil leaves it blank.</param>
    /// <remarks>Warning: use it for areas whose height is unrelated to the line height, such as pictures: given only
    ///   as a line count, a picture area would grow and shrink with font size changes.</remarks>
    procedure AddD2DViewZonePainter(const ALine, ALineCount, AHeightPx96: Integer;
      const APaint: TTextEditorViewZonePaintProc); overload;
    // Compare view: asks line positions in pixels from outside (change navigation, center connector band)
    /// <summary>Returns the top of the first view row of a text line in content px, including the view zones above
    /// that line.</summary>
    /// <param name="ATextLine">0-based text line. At or beyond the line count, the end of the document (top of the
    ///   end view zone).</param>
    /// <returns>px from the top of the content. Screen Y is this value minus <c>ScrollY</c> plus the top margin of
    ///   the text area.</returns>
    /// <remarks>For a folded hidden line, gives the top of the fold header row that hides it. Rebuilds the layout if
    ///   needed.</remarks>
    function  LineTopY(const ATextLine: Integer): Integer;
    /// <summary>Replaces all line hiding ranges: hides lines independently of folding and puts a picture area in
///   their place.</summary>
    /// <param name="ARanges">The ranges. A range with lines outside the document or <c>FromLine &gt; ToLine</c> is
    ///   not hidden. Give ranges that do not overlap.</param>
    /// <remarks>
    ///   Warning: a range touching the line with the caret or lines covered by the selection is not hidden: when the
    ///   caret enters a range (up/down arrows, find, bookmark, go to line, clicking the picture), the editor expands
    ///   it by itself and hides it again when it leaves.
    ///   Warning: inserting and deleting lines moves the ranges. After rescanning the source, give them again with
    ///   this.
    ///   Warning: if the first line is folded, no picture area is placed either. The caret position (source) does not
    ///   change.
    /// </remarks>
    procedure SetHiddenRanges(const ARanges: TTextEditorHiddenRanges);
    /// <summary>Removes all line hiding ranges (<c>SetHiddenRanges(nil)</c>).</summary>
    procedure ClearHiddenRanges;
    /// <summary>Whether a line is covered by a hiding range now (lines hidden by folding do not count).</summary>
    /// <param name="ALine">0-based text line.</param>
    function  IsLineInHiddenRange(const ALine: Integer): Boolean;
    /// <summary>Finds the hiding range picture area under a client point.</summary>
    /// <param name="X">Client X (px).</param>
    /// <param name="Y">Client Y (px).</param>
    /// <param name="AIndex">If found, the range index, otherwise -1.</param>
    /// <param name="ARect">If found, the rectangle of the picture area (same client coordinates as the drawing
    ///   callback receives).</param>
    /// <returns>True if the point is on a picture area.</returns>
    function  HiddenRangeAtPixel(const X, Y: Integer; out AIndex: Integer; out ARect: TRect): Boolean;
    /// <summary>The line hiding ranges now set (values moved by inserted and deleted lines).</summary>
    property HiddenRanges: TTextEditorHiddenRanges read FHiddenRanges;
    function GetD2DCodeLensText(const ALine: Integer): string;
    procedure SetD2DActiveLineRange(const AFromLine, AToLine: Integer; const AColor: TColor);
    procedure ClearD2DActiveLineRange;
    procedure AddD2DFoldRange(const AFromLine, AToLine: Integer; const ACollapsedText: string = '';
      const AFoldRangeLevel: Integer = 0);
    procedure ClearD2DFoldRanges;
    procedure RebuildD2DFoldCache;
    /// <summary>Folds the user-defined folds of level <c>1..AMaxLevel</c>.</summary>
    /// <param name="AMaxLevel">Folds up to here. 0 or less does nothing.</param>
    /// <remarks>
    ///   Warning: it is a different count from <c>CollapseAllByLevel</c>. That one takes the level of the
    ///   first fold met in the scanned range as 0 and counts relative to it: if the document starts with
    ///   <c>##</c> or a code block comes before a heading, the basis shifts wholesale. A caller for whom the level
    ///   has meaning, like "fold down to heading 2", cannot use that relative count.
    ///   <para>Warning: the level is the value passed to <see cref="AddD2DFoldRange"/> as is (absolute). A fold given
    ///   no level is 0 and is not caught by this method.</para>
    /// </remarks>
    procedure CollapseD2DFoldsByLevel(const AMaxLevel: Integer);
    procedure SetD2DGhostText(const ALine, AChar: Integer; const AText: string);
    /// <summary>The user explicitly invokes the auto completion popup (Ctrl+Space). Bypasses the minimum character count
///   gate and always shows it.</summary>
    { ── Printing (IPrintable): see the implementation comments ── }
    function  PreparePrint(const APage: TPrintPageInfo): Integer;
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
    /// <summary>Prints right away. <returns>Number of pages printed (0 means nothing to print or canceled).</returns></summary>
    function  Print(const ATitle: string = ''): Integer;
    /// <summary>Opens the preview window, which has printing and PDF export too.</summary>
    procedure PrintPreview(const ATitle: string = '');
    procedure ShowCompletion;
    /// <summary>Reports to the host after the picked candidate is inserted: called by the completion popup.</summary>
    /// <remarks>Warning: it must be public: the popup is in another unit and cannot reach protected.
    ///   It is virtual for the same reason as <c>DoCompletionProposalExecute</c>: the app uses the event slot, so a
    ///   descendant editor that wants to remember "recently picked" must keep the event alive with <c>inherited</c>
    ///   and add its own part.</remarks>
    procedure DoCompletionProposalInserted(const AKeyword: string); virtual;
    procedure ClearD2DGhostText;
    procedure BeginUpdate;
    procedure ChainEditor(const AEditor: TCustomTextEditor);
    procedure ClearMultiCarets;
    procedure ChangeObjectScale(const AMultiplier: Integer; const ADivider: Integer; const AIsDpiChange: Boolean);
    procedure Clear;
    procedure ClearBookmarks;
    procedure ClearCodeFolding(const AKeepCustomRanges: Boolean = False);
    /// <summary>Removes all loaded syntax diagnostic wavy underlines. Repaints only when some were loaded.</summary>
    procedure ClearDiagnostics;
    { [platform] how many wavy underlines are loaded (an IDE's Error Insight, tests) }
    function DiagnosticCount: Integer;
    function DiagnosticItem(const AIndex: Integer): TTextEditorDiagnostic;
    procedure ClearHighlightLine;
    procedure ClearMarks;
    procedure ClearMatchingPair;
    procedure ClearD2DDiffLines;
    procedure ClearD2DInlineHints;
    procedure ClearD2DViewZones;
    procedure ClearMinimapBuffer;
    procedure ClearSelection;
    procedure ClearUndo;
    procedure CollapseAll(const AFromLineNumber: Integer = -1; const AToLineNumber: Integer = -1);
    procedure CollapseAllByLevel(const AFromLevel: Integer; const AToLevel: Integer);
    procedure CommandProcessor(const ACommand: TTextEditorCommand; const AChar: Char; const AData: Pointer);
    /// <summary>Discards the conceal cache and repaints.</summary>
    /// <remarks>Warning: call it when the hiding decision changes while the line text does not (a fence block opening
    ///   or closing, a setting change): the core's cache key is only line number and line text, so it cannot know
    ///   of that change.</remarks>
    procedure ConcealChanged;
    /// <summary>Character indent width of one line (answer of <c>OnLineInset</c>).</summary>
    /// <param name="ALine">0-based text line.</param>
    /// <returns>Pixels. 0 if there is no <c>OnLineInset</c> or it is out of range.</returns>
    function  LineInsetPx(const ALine: Integer): Integer;
    /// <summary>Character scale of one line (the last answer of <c>OnLineScale</c>).</summary>
    /// <param name="ALine">0-based text line.</param>
    /// <returns>The scale. 1 if there is no <c>OnLineScale</c> or it is out of range.</returns>
    function  LineScale(const ALine: Integer): Single;
    /// <summary>Asks the scale of all lines again and, if changed, rebuilds row layout and word wrap and
///   repaints.</summary>
    /// <remarks>Warning: call it when the scale decision changes while the line text does not (fence blocks or
    ///   underline headings rescanned, a setting change): the editor asks again by itself only for edited lines.
    ///   Does nothing if nothing differs.</remarks>
    procedure LineScalesChanged;
    procedure CopyToClipboard(const AWithLineNumbers: Boolean = False);
    procedure CutToClipboard;
{$IFDEF BASENCODING}
    procedure Decode(const ACoding: TTextEditorCoding);
{$ENDIF}
    procedure DecPaintLock;
    procedure DeleteBookmark(ABookmark: TTextEditorMark); overload;
    procedure DeleteComments;
    procedure DeleteEmptyLines;
    procedure DeleteLines(const ALineNumber: Integer; const ACount: Integer);
    procedure DeleteMark(AMark: TTextEditorMark);
    procedure DeleteSelection;
    procedure DeleteWhitespace;
    procedure DoRedo;
{$IFDEF TEXT_EDITOR_SPELL_CHECK}
    procedure DoSpellCheck;
{$ENDIF}
    procedure DoUndo;
    procedure DragDrop(ASource: TObject; X, Y: Integer); override;
{$IFDEF BASENCODING}
    procedure Encode(const ACoding: TTextEditorCoding);
{$ENDIF}
    procedure EndUndoBlock;
    procedure EndUpdate;
    procedure EnsureCursorPositionVisible(const AForceToMiddle: Boolean = False; const AEvenIfVisible: Boolean = False);
    procedure ExecuteCommand(const ACommand: TTextEditorCommand; const AChar: Char; const AData: Pointer); virtual;
    procedure ExpandAll(const AFromLineNumber: Integer = -1; const AToLineNumber: Integer = -1);
    procedure ExpandAllByLevel(const AFromLevel: Integer; const AToLevel: Integer);
    procedure ExportToHTML(const AFilename: string; const ACharSet: string = ''; const AEncoding: System.SysUtils.TEncoding = nil); overload;
    procedure ExportToHTML(const AStream: TStream; const ACharSet: string = ''; const AEncoding: System.SysUtils.TEncoding = nil); overload;
    procedure FindAll;
    procedure FoldingCollapseLine;
    procedure FoldingExpandLine;
    procedure FoldingGoToNext;
    procedure FoldingGoToPrevious;

    procedure GoToBookmark(const AIndex: Integer);
    procedure GoToLine(const ALine: Integer);
    procedure GoToLineAndSetPosition(const ALine: Integer; const AChar: Integer = 1; const AResultPosition: TTextEditorResultPosition = rpMiddle);
    procedure GoToMatchingPair;
    procedure GoToNextBookmark;
    procedure GoToOriginalLineAndSetPosition(const ALine: Integer; const AChar: Integer; const AText: string = ''; const AResultPosition: TTextEditorResultPosition = rpMiddle);
    procedure GoToPreviousBookmark;
    procedure HookEditorLines(const ALines: TTextEditorLines; const AUndo, ARedo: TTextEditorUndoList);
    procedure IncPaintLock;
    procedure InitCodeFolding(const AKeepCustomRanges: Boolean = False);
    procedure InsertBlock(const ABlockBeginPosition, ABlockEndPosition: TTextEditorTextPosition; const AChangeStr: PChar; const AAddToUndoList: Boolean);
    procedure InsertLine(const ALineNumber: Integer; const AValue: string); overload;
    procedure InsertSnippet(const AItem: TTextEditorCompletionProposalSnippetItem; const ATextPosition: TTextEditorTextPosition);
    // Called by the completion popup when a snippet is accepted: fires OnSnippetExecute. If the host handles it,
    //   AHandled := True and the popup skips the native single insert (delegating multiple tab stops).
    procedure DoSnippetExecute(const ASnippetBody, AKeyword: string; var AHandled: Boolean);
    procedure InsertText(const AText: string);
    procedure LeftMarginChanged(ASender: TObject);
    procedure LoadFromFile(const AFilename: string; const AEncoding: System.SysUtils.TEncoding = nil);
    procedure LoadFromStream(const AStream: TStream; const AEncoding: System.SysUtils.TEncoding = nil);
    procedure LockUndo;
    procedure MoveCaretToBeginning;
    procedure MoveCaretToEnd;
    procedure MoveSelection(const ADirection: TTextEditorMoveDirection);
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure PasteFromClipboard;
    procedure RegisterCommandHandler(const AHookedCommandEvent: TTextEditorHookedCommandEvent; const AHandlerData: Pointer);
    procedure RemoveChainedEditor;
    procedure RemoveKeyDownHandler(AHandler: TKeyEvent);
    procedure RemoveKeyPressHandler(AHandler: TTextEditorKeyPressWEvent);
    procedure RemoveKeyUpHandler(AHandler: TKeyEvent);
    procedure RemoveMouseCursorHandler(AHandler: TTextEditorMouseCursorEvent);
    procedure RemoveMouseDownHandler(AHandler: TMouseEvent);
    procedure RemoveMouseUpHandler(AHandler: TMouseEvent);
    procedure ReplaceLine(const ALineNumber: Integer; const AValue: string; const AFlags: TTextEditorStringFlags);
    procedure RescanCodeFoldingRanges;
    /// <summary>Borrows the highlight definition another editor built: this editor does not free it.</summary>
    /// <remarks>
    ///   Warning: why it exists: building one definition takes about 31ms (Markdown is a
    ///   <c>MultiHighlighter</c> and weaves in 35 sub-definitions for code blocks). Rebuilding the same
    ///   definition for each tab is 0.37 s with twelve tabs.
    ///   <para>Warning: why sharing is all right: the per-line scan state is held by the editor
    ///   (<c>FLines.Ranges</c>). The highlighter's <c>FRange</c> is a cursor used only while scanning one line, and
    ///   <c>SetRange</c> fills it every time right before scanning.</para>
    ///   <para>Warning: colors are put on the definition: borrowing also shares the colors. Do not use
    ///   it on a screen that gives editors different colors.</para>
    ///   <para>Warning: a kind whose definition varies by document (YAML) cannot be shared: it pulls reserved
    ///   words from the document's text and modifies the rules (<c>PrepareYAMLHighlighter</c>). The lender
    ///   must filter that out.</para>
    /// </remarks>
    procedure ShareHighlighter(const AValue: TTextEditorHighlighter);
    procedure RescanHighlighterRanges;
    procedure ResetCharacterCount;
    procedure SaveToStream(const AStream: TStream; const AEncoding: System.SysUtils.TEncoding = nil; const AChangeModified: Boolean = True);
    procedure SelectAll;
    procedure SetBookmark(const AIndex: Integer; const ATextPosition: TTextEditorTextPosition; const AImageIndex: Integer = -1);
    procedure SetClipboardText(const AText: string; const AHTML: string = '');
    procedure SetFocus; override;
    procedure SetMark(const AIndex: Integer; const ATextPosition: TTextEditorTextPosition; const AImageIndex: Integer; const AColor: TColor = TColors.SysNone);
    procedure SetOption(const AOption: TTextEditorOption; const AEnabled: Boolean);
    procedure SetSelectedTextEmpty(const AChangeString: string = '');
    procedure SetTextPositionAndSelection(const ATextPosition, ABlockBeginPosition, ABlockEndPosition: TTextEditorTextPosition);
    procedure SizeOrFontChanged(const AFontChanged: Boolean = True);
    procedure Sort(const AOptions: TTextEditorSortOptions);
{$IFDEF TEXT_EDITOR_SPELL_CHECK}
    procedure SpellCheckFindNextError;
    procedure SpellCheckFindPreviousError;
{$ENDIF}
    procedure ToggleBookmark(const AIndex: Integer = -1);
    procedure ToggleSelectedCase(const ACase: TTextEditorCase = cNone);
    procedure TrimBeginning;
    procedure TrimEnd;
    procedure TrimText(const ATrimStyle: TTextEditorTrimStyle);
    procedure TrimTrailingSpaces;
    procedure UnhookEditorLines;
    procedure UnlockUndo;
    procedure UnregisterCommandHandler(AHookedCommandEvent: TTextEditorHookedCommandEvent);
    procedure UpdateCaret;
    procedure UpdateColors;
    procedure WndProc(var AMessage: TMessage); override;
    procedure Zoom(const APercentage: Integer);
    procedure ZoomIn;    // current zoom +10% (max 400%)
    procedure ZoomOut;   // current zoom -10% (min 30%)
    procedure ZoomReset; // 100%
    property Action;
    property ActiveLine: TTextEditorActiveLine read FActiveLine write SetActiveLine;
    property AllCodeFoldingRanges: TTextEditorAllCodeFoldingRanges read FCodeFoldings.AllRanges;
    property AlwaysShowCaret: Boolean read FCaretHelper.ShowAlways write SetAlwaysShowCaret;
    property Bookmarks: TTextEditorMarkList read FBookmarkList;
    property Border: TTextEditorBorder read FBorder write FBorder;
{$IFDEF ALPHASKINS}
    property BoundLabel: TsBoundLabel read FBoundLabel write FBoundLabel;
{$ENDIF}
    property CanChangeSize: Boolean read FState.CanChangeSize write FState.CanChangeSize default TTextEditorDefaults.CanChangeSize;
    property CanPaste: Boolean read GetCanPaste;
    property CanRedo: Boolean read GetCanRedo;
    property CanUndo: Boolean read GetCanUndo;
    property Canvas;
    property Caret: TTextEditorCaret read FCaret write FCaret;
    property CaretIndex: Integer read GetCaretIndex write SetCaretIndex;
    property CharAtCursor: Char read GetCharAtCursor;
    property CharWidth: Integer read GetCharWidth;
    /// <summary>Whether the current font is fixed width.</summary>
    /// <remarks>
    ///   Warning: the editor already knew this answer but told no one. Font measuring
    ///   (<c>TTextEditorFontStock</c>) had long decided it by comparing the <c>'W'</c> and <c>'!'</c> widths, but
    ///   there was no way to get it out, so consumers worked it out from scratch again with
    ///   <c>EnumFontFamiliesEx</c>. Two copies of the same answer diverge some day.
    ///   <para>Warning: with a proportional font everything that assumes <u>cells</u> loses its meaning: the
    ///   right margin guide, ruler ticks and caret past the end of line hold only if "columns are of equal width".
    ///   An editor that can take proportional fonts must look at this value and turn those off or tell the user.</para>
    /// </remarks>
    property FixedPitchFont: Boolean read GetFixedPitchFont;
    property CodeFolding: TTextEditorCodeFolding read FCodeFolding write SetCodeFolding;
    property Colors: TTextEditorColors read FColors write FColors;
    /// <summary>Width (px) left empty between the gutter (line numbers, folding) and the body. Default 0.</summary>
    /// <remarks>
    ///   Warning: this value keeps the gutter color and the body background from touching. At 0, lines drawn
    ///   with a background, such as code blocks and quotes, stick right to the gutter and the two colors look
    ///   like one lump.
    ///   <para>Warning: this width is attached to the body side, not the gutter side: it stays the editor
    ///   background, so it has the same color as the body whatever the theme.</para>
    ///   <para>Warning: physical pixels (not 96DPI logical values): the user applies the scale.</para>
    /// </remarks>
    property GutterGap: Integer read FGutterGap write SetGutterGap default 0;
    property CompletionProposal: TTextEditorCompletionProposal read FCompletionProposal write FCompletionProposal;
    /// <summary>Lines to keep expanded as source without conceal. Default <c>crCaretLine</c>.</summary>
    /// <remarks>Changing it discards the conceal cache and repaints.</remarks>
    property ConcealReveal: TTextEditorConcealReveal read FConcealReveal write SetConcealReveal default crCaretLine;
    /// <summary>Decides word wrap break positions by the width after concealing (default off: source
///   width).</summary>
    /// <remarks>When on, it wraps by the width of the text seen on screen: in the live preview it does not break
    ///   earlier than in a web preview because of hidden text such as link addresses.
    ///   Warning: the price: a line expanded because the caret entered is re-split by the source width and may gain
    ///   rows (same as Obsidian).
    ///   When the conceal answer changes (<see cref="ConcealChanged"/>) it re-splits at the next paint: the conceal
    ///   hook is called once more per line.</remarks>
    property WrapConcealed: Boolean read FWrapConcealed write SetWrapConcealed default False;
    /// <summary>Whether to expand as source the line hiding ranges (<see cref="SetHiddenRanges"/>) that the caret or
///   selection touches. Default True.</summary>
    /// <remarks>If False, ranges always stay as picture areas: up/down arrows skip them and clicking does not expand.
    ///   Use it on read-only screens (live preview of a read-only document). Changing it folds or expands at
    ///   once.</remarks>
    property HiddenRangeReveal: Boolean read FHiddenRangeReveal write SetHiddenRangeReveal default True;
    // Pixel scrolling
    /// <summary>Vertical content height (px): rows, view zones and the margin past the end of the document
    /// together.</summary>
    property ContentHeight: Integer read GetContentHeight;
    // Pixel scrolling
    /// <summary>Vertical scroll position (px from the top of the content). Writing clamps it to 0..maximum and
    /// repaints.</summary>
    /// <remarks><c>OnScroll</c> is called once only when the value actually changes: when matching two editors to each
    ///   other, the caller puts a feedback guard.</remarks>
    property ScrollY: Integer read GetScrollY write SetScrollY;
    property Cursor default TTextEditorDefaults.Cursor;
    property FileDateTime: TDateTime read FFile.DateTime write FFile.DateTime;
    property FileMaxReadBufferSize: Integer read FFile.MaxReadBufferSize write SetFileMaxReadBufferSize default TTextEditorDefaults.FileMaxReadBufferSize;
    property FileMinShowProgressSize: Int64 read FFile.MinShowProgressSize write SetFileMinShowProgressSize default TTextEditorDefaults.FileMinShowProgressSize;
    property FilePath: string read FFile.Path write FFile.Path;
    property Filename: string read FFile.Name write FFile.Name;
    property FoldingExists: Boolean read FCodeFoldings.Exists;
    property FoldingOnCurrentLine: Boolean read GetFoldingOnCurrentLine;
    property FontStyles: TTextEditorFontStyles read FFontStyles write FFontStyles;
    property Fonts: TTextEditorFonts read FFonts write FFonts;
    property FullFilename: string read FFile.FullName write SetFullFilename;
    property HighlightLine: TTextEditorHighlightLine read FHighlightLine write SetHighlightLine;
    property Highlighter: TTextEditorHighlighter read FHighlighter write FHighlighter;
    property HorizontalScrollPosition: Integer read FScrollHelper.HorizontalPosition write SetHorizontalScrollPosition;
    // Compare view: the horizontal position setter discards values over the limit, so whoever matches needs to know
//   the limit to clamp
    /// <summary>The boundary above the largest value (px) that <c>HorizontalScrollPosition</c> accepts: the width of
    /// the longest line.</summary>
    /// <remarks>No side effects. The setter accepts only values less than this, so when matching clamp to
    ///   <c>Max(value - 1, 0)</c>.</remarks>
    property HorizontalScrollMax: Integer read GetHorizontalScrollMax;
    // Compare view: if bar reservation differs by overflow, the text area heights of two editors differ and 1:1
//   scrolling drifts at the bottom
    /// <summary>Whether the text overflowed horizontally at the last bar update (whether the horizontal bar has a
    /// distance to scroll).</summary>
    /// <remarks>Looks only at overflow, regardless of <c>ReserveHorizontalScrollBar</c>. If a view zone change
    ///   deferred the bar update to the next paint, that is done first (<c>OnScroll</c> may fire if the position is
    ///   clamped then).
    ///   It is the channel by which whoever matches the reservations of several editors, like the compare view, asks
    ///   "who really needs a bar".</remarks>
    property HasHorizontalOverflow: Boolean read GetHasHorizontalOverflow;
    /// <summary>Whether to reserve the horizontal bar space even when the text fits the width (default False).</summary>
    /// <remarks>
    ///   When on, the bar track is drawn without overflow (no thumb) and the text area height is reduced by that much.
    ///   With auto-hide (<c>soAutoHide</c>) the bar takes no space, so it has no effect. It also has no effect if
    ///   <c>Scroll.Bars</c> does not allow horizontal. Changing it re-measures the bars and layout at once.
    ///   <para>Use it to make the text area heights of several editors equal: if only the overflowing side subtracts
    ///   the bar space, their maximum vertical scroll positions differ.</para>
    /// </remarks>
    property ReserveHorizontalScrollBar: Boolean read FReserveHorizontalScrollBar write SetReserveHorizontalScrollBar;
    property HotFilename: string read FFile.HotName write FFile.HotName;
    property InlineSelectionAvailable: Boolean read GetInlineSelectionAvailable;
    property IsScrolling: Boolean read FScrollHelper.IsScrolling;
    property KeyCommands: TTextEditorKeyCommands read FKeyCommands write SetKeyCommands stored False;
    property LeftMargin: TTextEditorLeftMargin read FLeftMargin write SetLeftMargin;
    property LineHeight: Integer read GetLineHeight;
    property LineNumbersCount: Integer read FLineNumbers.Count;
    property LineSpacing: Integer read FLineSpacing write SetLineSpacing default TTextEditorDefaults.LineSpacing; // SC: pixel scrolling: through the setter
    property Lines: TTextEditorLines read FLines;
    property MacroRecorder: TTextEditorMacroRecorder read FMacroRecorder write FMacroRecorder;
    property Marks: TTextEditorMarkList read FMarkList;
    property MatchingPairs: TTextEditorMatchingPairs read FMatchingPairs write FMatchingPairs;
    property MaxLength: Integer read FMaxLength write FMaxLength default TTextEditorDefaults.MaxLength;
    property Minimap: TTextEditorMinimap read FMinimap write FMinimap;
    property Modified: Boolean read FState.Modified write SetModified;
    property MouseScrollCursors[const AIndex: Integer]: HCursor read GetMouseScrollCursors write SetMouseScrollCursors;
    property OnAdditionalKeywords: TTextEditorAdditionalKeywordsEvent read FEvents.OnAdditionalKeywords write FEvents.OnAdditionalKeywords;
    property OnAfterBookmarkPlaced: TTextEditorBookmarkPlacedEvent read FEvents.OnAfterBookmarkPlaced write FEvents.OnAfterBookmarkPlaced;
    property OnAfterDeleteBookmark: TTextEditorBookmarkDeletedEvent read FEvents.OnAfterDeleteBookmark write FEvents.OnAfterDeleteBookmark;
    property OnAfterDeleteLine: TNotifyEvent read FEvents.OnAfterDeleteLine write FEvents.OnAfterDeleteLine;
    property OnAfterDeleteMark: TNotifyEvent read FEvents.OnAfterDeleteMark write FEvents.OnAfterDeleteMark;
    property OnAfterDeleteSelection: TNotifyEvent read FEvents.OnAfterDeleteSelection write FEvents.OnAfterDeleteSelection;
    property OnAfterLineBreak: TNotifyEvent read FEvents.OnAfterLineBreak write FEvents.OnAfterLineBreak;
    property OnAfterLoadFromStream: TTextEditorLoadFromStreamEvent read FEvents.OnAfterLoadFromStream write FEvents.OnAfterLoadFromStream;
    property OnAfterMarkPlaced: TNotifyEvent read FEvents.OnAfterMarkPlaced write FEvents.OnAfterMarkPlaced;
    property OnBeforeDeleteMark: TTextEditorMarkEvent read FEvents.OnBeforeDeleteMark write FEvents.OnBeforeDeleteMark;
    property OnBeforeMarkPlaced: TTextEditorMarkEvent read FEvents.OnBeforeMarkPlaced write FEvents.OnBeforeMarkPlaced;
    property OnBeforeSaveToFile: TTextEditorSaveToFileEvent read FEvents.OnBeforeSaveToFile write FEvents.OnBeforeSaveToFile;
    property OnCaretChanged: TTextEditorCaretChangedEvent read FEvents.OnCaretChanged write FEvents.OnCaretChanged;
    /// <summary>Reports after the minimap is closed by pressing its [×]. Does not fire when hidden by code.</summary>
    property OnMinimapClose: TNotifyEvent read FEvents.OnMinimapClose write FEvents.OnMinimapClose;
    property OnChange: TNotifyEvent read FEvents.OnChange write FEvents.OnChange;
    property OnChangeScale: TTexteditorChangeScaleEvent read FEvents.OnChangeScale write FEvents.OnChangeScale;
    property OnCommandProcessed: TTextEditorProcessCommandEvent read FEvents.OnCommandProcessed write FEvents.OnCommandProcessed;
    property OnCompletionProposalCanceled: TNotifyEvent read FEvents.OnCompletionProposalCanceled write FEvents.OnCompletionProposalCanceled;
    property OnCompletionProposalExecute: TOnCompletionProposalExecute read FEvents.OnCompletionProposalExecute write FEvents.OnCompletionProposalExecute;
    /// <summary>After a picked candidate is inserted: see <see cref="TOnCompletionProposalInserted"/>.</summary>
    property OnCompletionProposalInserted: TOnCompletionProposalInserted read FEvents.OnCompletionProposalInserted write FEvents.OnCompletionProposalInserted;
    /// <summary>Asks for the character ranges to hide in a line (Vim's conceal). Not asked for the line with the
///   caret.</summary>
    property OnConceal: TTextEditorConcealEvent read FEvents.OnConceal write FEvents.OnConceal;
    /// <summary>conceal that gives replacement characters in addition to hiding: see
///   <see cref="TTextEditorConcealExEvent"/>.</summary>
    property OnConcealEx: TTextEditorConcealExEvent read FEvents.OnConcealEx write FEvents.OnConcealEx;
    property OnCreateHighlighterStream: TTextEditorCreateHighlighterStreamEvent read FEvents.OnCreateHighlighterStream write FEvents.OnCreateHighlighterStream;
    property OnCustomLineColors: TTextEditorCustomLineColorsEvent read FEvents.OnCustomLineColors write FEvents.OnCustomLineColors;
    property OnCustomTokenAttribute: TTextEditorCustomTokenAttributeEvent read FEvents.OnCustomTokenAttribute write FEvents.OnCustomTokenAttribute;
    property OnDropFiles: TTextEditorDropFilesEvent read FEvents.OnDropFiles write FEvents.OnDropFiles;
    // Synchronized folding of the left and right sides of the compare view
    /// <summary>Called after a fold section is folded or unfolded (gutter click, key, <c>CollapseAll</c>/
    /// <c>ExpandAll</c> and so on).</summary>
    /// <remarks>Among operations that fold several sections at once, some (<c>CollapseD2DFoldsByLevel</c>) call it
    ///   once per section.</remarks>
    property OnFoldChanged: TNotifyEvent read FEvents.OnFoldChanged write FEvents.OnFoldChanged;
    property OnHideProgressDialog: TNotifyEvent read FEvents.OnHideProgressDialog write FEvents.OnHideProgressDialog;
    property OnKeyDown;
    property OnKeyPress: TTextEditorKeyPressWEvent read FEvents.OnKeyPressW write FEvents.OnKeyPressW;
    property OnLeftMarginClick: TLeftMarginClickEvent read FEvents.OnLeftMarginClick write FEvents.OnLeftMarginClick;
    property OnLinesDeleted: TStringListChangeEvent read FEvents.OnLinesDeleted write FEvents.OnLinesDeleted;
    property OnLinesInserted: TStringListChangeEvent read FEvents.OnLinesInserted write FEvents.OnLinesInserted;
    property OnLinesPutted: TStringListChangeEvent read FEvents.OnLinesPutted write FEvents.OnLinesPutted;
    /// <summary>Per-line character scale: the row height, character size and width of the line follow it (see
    ///   <see cref="TTextEditorLineScaleEvent"/>). Assigning or removing it asks all lines again at once.</summary>
    property OnLineScale: TTextEditorLineScaleEvent read FEvents.OnLineScale write SetOnLineScale;
    /// <summary>Per-line character indent width: see <see cref="TTextEditorLineInsetEvent"/>.</summary>
    property OnLineInset: TTextEditorLineInsetEvent read FEvents.OnLineInset write FEvents.OnLineInset;
    /// <summary>Puts color, style and chip background on ranges unrelated to highlighter tokens: see
///   <see cref="TTextEditorLineSpansEvent"/>.</summary>
    property OnLineSpans: TTextEditorLineSpansEvent read FEvents.OnLineSpans write FEvents.OnLineSpans;
    property OnLinkClick: TTextEditorLinkClickEvent read FEvents.OnLinkClick write FEvents.OnLinkClick;
    property OnLoadingProgress: TTextEditorLoadingProgressEvent read FEvents.OnLoadingProgress write FEvents.OnLoadingProgress;
    property OnModified: TNotifyEvent read FEvents.OnModified write FEvents.OnModified;
    property OnMultiCaretChanged: TNotifyEvent read FEvents.OnMultiCaretChanged write FEvents.OnMultiCaretChanged;
    property OnPaint: TTextEditorPaintEvent read FEvents.OnPaint write FEvents.OnPaint;
    /// <summary>Draws extra on one body row in two layers, behind and over the text: see
///   <see cref="TTextEditorLineOverlayEvent"/>.</summary>
    property OnPaintLineOverlay: TTextEditorLineOverlayEvent read FEvents.OnPaintLineOverlay write FEvents.OnPaintLineOverlay;
    property OnProcessCommand: TTextEditorProcessCommandEvent read FEvents.OnProcessCommand write FEvents.OnProcessCommand;
    property OnProcessUserCommand: TTextEditorProcessCommandEvent read FEvents.OnProcessUserCommand write FEvents.OnProcessUserCommand;
    property OnReplaceSearchCount: TTextEditorReplaceSearchCountEvent read FEvents.OnReplaceSearchCount write FEvents.OnReplaceSearchCount;
    property OnReplaceText: TTextEditorReplaceTextEvent read FEvents.OnReplaceText write FEvents.OnReplaceText;
    property OnRightMarginMouseUp: TNotifyEvent read FEvents.OnRightMarginMouseUp write FEvents.OnRightMarginMouseUp;
    /// <summary>Save shortcut such as Ctrl+S. The host connects it to file saving.</summary>
    property OnSave: TNotifyEvent read FEvents.OnSave write FEvents.OnSave;
    property OnScroll: TTextEditorScrollEvent read FEvents.OnScroll write FEvents.OnScroll;
    property OnSearchEngineChanged: TNotifyEvent read FEvents.OnSearchEngineChanged write FEvents.OnSearchEngineChanged;
    property OnSelectionChanged: TNotifyEvent read FEvents.OnSelectionChanged write FEvents.OnSelectionChanged;
    property OnShowProgressDialog: TNotifyEvent read FEvents.OnShowProgressDialog write FEvents.OnShowProgressDialog;
    property OnSnippetExecute: TTextEditorSnippetExecuteEvent read FEvents.OnSnippetExecute write FEvents.OnSnippetExecute;
    // Word wrap
    /// <summary>Called once when the per-line row counts of word wrap (<c>LineRowCounts</c>) have changed: when the
    /// result of re-splitting after a width or font change, an edit, or folding and unfolding differs from before.
    /// Not called if re-splitting gave the same result.</summary>
    /// <remarks>Called once from the message loop after the change is done, so the receiver may modify this editor.
    ///   Multiple changes before it is handled are merged into one. Called once when word wrap is turned off (when row
    ///   counts return to one line = one row), and not after it is off. Without a window it is called after the window
    ///   is created, and not on a destroyed editor.</remarks>
    property OnWrapChanged: TNotifyEvent read FOnWrapChanged write FOnWrapChanged;
    property Options: TTextEditorOptions read FOptions write SetOptions default TTextEditorDefaults.Options;
    property PaintLock: Integer read FPaintLock write FPaintLock;
    property ParentColor default TTextEditorDefaults.ParentColor;
    property ParentFont default TTextEditorDefaults.ParentFont;
    property PartialLoad: TTextEditorPartialLoad read FPartialLoad write FPartialLoad;
    property PreviousCharAtCursor: Char read GetPreviousCharAtCursor;
    /// <summary>Character size (pt) of the printed body. 0 uses the editor font size (<c>Fonts.Text.Size</c>).</summary>
    /// <remarks>Warning: the line height is derived from this size too: the number of lines per page changes with
    ///   it.</remarks>
    property PrintFontSize: Integer read FPrintFontSize write FPrintFontSize default 0;
    /// <summary>Whether to print the header (title, underline) and footer (page number). Default True.</summary>
    /// <remarks>When off, the body uses that space: more lines fit on a page.</remarks>
    property PrintHeaderFooter: Boolean read FPrintHeaderFooter write FPrintHeaderFooter default True;
    property ReadOnly: Boolean read GetReadOnly write SetReadOnly default TTextEditorDefaults.ReadOnly;
    /// <summary>Ligature/shaping rendering in D2D (per-line DirectWrite layout). Default off (cell grid).</summary>
    property D2DLigatures: Boolean read FD2DLigatures write FD2DLigatures default False;
    /// <summary>Style of code lens inline action buttons (color customization). A color of SysNone uses the default theme
///   color.</summary>
    property D2DCodeLens: TTextEditorCodeLensStyle read FCodeLensStyle write FCodeLensStyle;
    property RedoList: TTextEditorUndoList read FRedoList;
    property Replace: TTextEditorReplace read FReplace write FReplace;
    property ReplaceCanceled: Boolean read FState.ReplaceCanceled;
    property RightMargin: TTextEditorRightMargin read FRightMargin write SetRightMargin;
    property Ruler: TTextEditorRuler read FRuler write FRuler;
    property Scroll: TTextEditorScroll read FScroll write SetScroll;
    property Search: TTextEditorSearch read FSearch write SetSearch;
    property SearchString: string read FSearchString write FSearchString;
    property SelectedText: string read GetSelectedText write SetSelectedText;
    property Selection: TTextEditorSelection read FSelection write SetSelection;
    /// <summary>Whether a character is being composed with an IME now (Korean, Japanese, Chinese input).</summary>
    /// <remarks>
    ///   Warning: <see cref="SelectionAvailable"/> is True during composition: to show how far the composed
    ///   characters reach, <c>UpdateImeComposition</c> displays that range as a selection. So whoever pops
    ///   something up looking only at "is there selected text" cannot tell what the person selected from what is
    ///   being composed: a floating toolbar follows along while Korean is typed.
    ///   <para>Warning: composition could be drawn some way other than a selection, but then the composition range
    ///   would not show. Drawing it as a selection while reporting that composition is in progress is the
    ///   cheaper price.</para>
    /// </remarks>
    property ImeComposing: Boolean read FImeComposing;
    property SelectionAvailable: Boolean read GetSelectionAvailable;
    property SelectionStartPosition: TTextEditorTextPosition read GetSelectionStartPosition write SetSelectionStartPosition;
    property SelectionEndPosition: TTextEditorTextPosition read GetSelectionEndPosition write SetSelectionEndPosition;
    property SelectionLength: Integer read GetSelectionLength write SetSelectionLength;
    property SelectionLineCount: Integer read GetSelectionLineCount;
    property SelectionStart: Integer read GetSelectionStart write SetSelectionStart;
    property SimpleMode: Boolean read FSimpleMode write SetSimpleMode default False;
{$IFDEF ALPHASKINS}
    property SkinData: TsScrollWndData read FSkinData write FSkinData;
{$ENDIF}
    property SpecialChars: TTextEditorSpecialChars read FSpecialChars write SetSpecialChars;
{$IFDEF TEXT_EDITOR_SPELL_CHECK}
    property SpellCheck: TTextEditorSpellCheck read FSpellCheck write FSpellCheck;
{$ENDIF}
    property SyncEdit: TTextEditorSyncEdit read FSyncEdit write SetSyncEdit;
    property OvertypeMode: TTextEditorOvertypeMode read FOvertypeMode write SetOvertypeMode default TTextEditorDefaults.OvertypeMode;
    property Tabs: TTextEditorTabs read FTabs write SetTabs;
    property TabStop default TTextEditorDefaults.TabStop;
    property Text: string read GetText write SetText;
    property TextBetween[const ATextBeginPosition: TTextEditorTextPosition; const ATextEndPosition: TTextEditorTextPosition]: string read GetTextBetween write SetTextBetween;
    property TextPosition: TTextEditorTextPosition read GetTextPosition write SetTextPosition;
    property Theme: TTextEditorTheme read FTheme write FTheme;
    property TopLine: Integer read FLineNumbers.TopLine write SetTopLine;
    property Undo: TTextEditorUndo read FUndo write SetUndo;
    property UndoList: TTextEditorUndoList read FUndoList;
    property UnknownChars: TTextEditorUnknownChars read FUnknownChars write SetUnknownChars;
    property URIOpener: Boolean read FState.URIOpener write FState.URIOpener;
    { Ctrl held: the word of code under the pointer is underlined and the pointer is the hand - the host takes the
      Ctrl+click (go to the declaration, as in Delphi) }
    property CtrlClickLinks: Boolean read FCtrlClickLinks write FCtrlClickLinks;
    property ViewPosition: TTextEditorViewPosition read FViewPosition write SetViewPosition;
    property VisibleLineCount: Integer read FLineNumbers.VisibleCount;
    property WantReturns: Boolean read FState.WantReturns write FState.WantReturns default TTextEditorDefaults.WantReturns;
    property WordWrap: TTextEditorWordWrap read FWordWrap write SetWordWrap;
    property ZoomDivider: Integer read FZoom.Divider write FZoom.Divider default TTextEditorDefaults.ZoomDivider;
    property ZoomPercentage: Integer read FZoom.Percentage write FZoom.Percentage default TTextEditorDefaults.ZoomPercentage;
  end;

  /// <summary>A text editor with syntax highlighting, folding and a minimap.</summary>
  [ComponentPlatformsAttribute(pidWin32 or pidWin64)]
  TTextEditor = class(TCustomTextEditor)
  published
    property ActiveLine;
    property Align;
    property Anchors;
    property Border;
{$IFDEF ALPHASKINS}
    property BoundLabel;
{$ENDIF}
    property Caret;
    property CodeFolding;
    property Colors;
    property CompletionProposal;
    property Constraints;
    property Ctl3D;
    property Cursor;
    property Enabled;
    property FileMaxReadBufferSize;
    property FileMinShowProgressSize;
    property FontStyles;
    property Fonts;
    property Height;
    property HighlightLine;
    property Highlighter;
    property ImeMode;
    property ImeName;
    property KeyCommands;
    property LeftMargin;
    property LineSpacing;
    property MatchingPairs;
    property MaxLength;
    property Minimap;
    property Name;
    property OnAdditionalKeywords;
    property OnAfterBookmarkPlaced;
    property OnAfterDeleteBookmark;
    property OnAfterDeleteMark;
    property OnAfterLoadFromStream;
    property OnAfterMarkPlaced;
    property OnBeforeDeleteMark;
    property OnBeforeMarkPlaced;
    property OnBeforeSaveToFile;
    property OnCaretChanged;
    property OnChange;
    property OnChangeScale;
    property OnClick;
    property OnCommandProcessed;
    property OnCompletionProposalCanceled;
    property OnCompletionProposalExecute;
    property OnConceal;
    property OnConcealEx; // [SC]
    property OnCreateHighlighterStream;
    property OnCustomLineColors;
    property OnCustomTokenAttribute;
    property OnDblClick;
    property OnDragDrop;
    property OnDragOver;
    property OnDropFiles;
    property OnEndDock;
    property OnEndDrag;
    property OnEnter;
    property OnExit;
    property OnFoldChanged; // SC: synchronized folding of the left and right sides of the compare view
    property OnHideProgressDialog;
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;
    property OnLeftMarginClick;
    property OnLineInset; // [SC]
    property OnLineScale; // [SC]
    property OnLineSpans; // [SC]
    property OnLinkClick;
    property OnLoadingProgress;
    property OnModified;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnMouseWheel;
    property OnMouseWheelDown;
    property OnMouseWheelUp;
    property OnPaint;
    property OnPaintLineOverlay; // [SC]
    property OnProcessCommand;
    property OnProcessUserCommand;
    property OnReplaceSearchCount;
    property OnReplaceText;
    property OnRightMarginMouseUp;
    property OnSave;
    property OnScroll;
    property OnSearchEngineChanged;
    property OnSelectionChanged;
    property OnShowProgressDialog;
    property OnStartDock;
    property OnStartDrag;
    property OnWrapChanged; // SC: word wrap
    property Options;
    property OvertypeMode;
    property ParentColor;
    property ParentCtl3D;
    property ParentShowHint;
    property PartialLoad;
    property PopupMenu;
    property ReadOnly;
    property Replace;
    property RightMargin;
    property Ruler;
    property Scroll;
    property Search;
    property Selection;
    property ShowHint;
    property SimpleMode;
{$IFDEF ALPHASKINS}
    property SkinData;
{$ENDIF}
    property SpecialChars;
{$IFDEF TEXT_EDITOR_SPELL_CHECK}
    property SpellCheck;
{$ENDIF}
    property StyleElements;
    property SyncEdit;
    property TabOrder;
    property Tabs;
    property TabStop;
    property Tag;
    property Theme;
    property Touch;
    property Undo;
    property UnknownChars;
    property Visible;
    property WantReturns;
    property Width;
    property WordWrap;
    property ZoomPercentage;
  end;

  ETextEditorBaseException = class(Exception);
  ETextEditorOpenClipboardException = class(Exception);

implementation

{$R Vcl.TextEditor.res}

uses
  Winapi.Imm, Winapi.ShellAPI, Vcl.Ime, System.Character, System.Generics.Defaults, System.RegularExpressions, System.Types, Vcl.Clipbrd,
  Vcl.ImgList, Vcl.Menus, Vcl.ToolWin, Vcl.Bar, Vcl.TextEditor.Encoding, Vcl.TextEditor.Export.HTML, Vcl.TextEditor.Highlighter.Rules, Vcl.TextEditor.Language,
  Vcl.TextEditor.LeftMargin.Border, Vcl.TextEditor.LeftMargin.LineNumbers, Vcl.TextEditor.Search.Map, Vcl.TextEditor.Search.Normal,
  Vcl.TextEditor.Search.RegularExpressions, Vcl.TextEditor.Search.WildCard, Vcl.TextEditor.Undo.Item, System.Utils, System.ShellExecute,
  Vcl.Themes,         { [SC] 분할 상자 색 — 클래스의 Theme 프로퍼티와 이름이 같아 Vcl.Themes.Theme 로 부른다 }
  Vcl.PrintPreview   { TPrintPreviewForm — 미리보기·인쇄·PDF 내보내기를 다 갖고 있다 }
{$IFDEF ALPHASKINS}
  , acGlow, sConst, sMessages, sSkinManager, sStyleSimply, sVCLUtils
{$ENDIF}
;

type
  { 진단 물결 밑줄 한 토막 — 줄 루프가 모아 두었다가 <b>루프가 끝난 뒤</b> 한꺼번에 그린다.
    주의: 그래야 아랫줄 배경에 덮이지 않는다(PaintD2D 의 LWaves 주석 참조). }
  TTextEditorWaveSegment = record
    X1: Integer;
    X2: Integer;
    Y: Integer;
    Amplitude: Integer;
    Color: TColor;
  end;

const
  { 주의: <b>호버 지연을 둘로 나눈다.</b> 낱말 호버는 파생이 <b>무언가를 찾아야</b> 하는 일이라
      (SQL 스키마 조회·AST 분석) 마우스가 지나갈 때마다 부르면 안 되고, 그래서 사람이 멈춘
      것을 확인하는 만큼 기다린다. 반면 린트 표식은 <b>이미 손에 들고 있는 값</b>이라 기다릴
      까닭이 없다 — 「호버 반응이 너무 느리다」는 신고는 이쪽이었다(2026-09-15).
    주의: <b>0 으로 두지 않는다.</b> 타이머가 0 이면 마우스가 스쳐 지나가는 동안에도 팝업이
      번쩍이고, 그 창이 다음 마우스 이벤트를 가로채 호버가 <b>깜빡이는 고리</b>에 빠진다. }
  HOVER_DELAY_WORD = 500;    // 낱말 호버 — 찾는 값이 비쌀 수 있다
  HOVER_DELAY_AT_HAND = 40;  // 자리에 이미 있는 것(린트 표식 등) — 사실상 즉시

  // [SC] 분할 상자 — 모두 96DPI 기준 논리 px.
  SPLIT_BOX_LENGTH = 14;  // 상자의 길이(막대 방향). 화살촉+선이 들어갈 만큼(96DPI 논리값). 두께는 스크롤바 두께
  SPLIT_EDGE_MARGIN = 40; // 이보다 가장자리에 가까이 놓으면 나누지 않는다(두 줄 남짓)
  SPLIT_LINE_WIDTH = 2;   // 끄는 중의 미리보기 선

  BOOKMARK_ANIM_DURATION_MS = 200;  // 북마크 추가 펄스 전체 지속(ms)
  BOOKMARK_ANIM_SCALE_MAX   = 1.6;  // 펄스 시작 배율
  BOOKMARK_ANIM_INTERVAL_MS = 15;   // 펄스 타이머 틱(~60fps)

  { 인쇄 배치(96DPI 논리 단위) — 자세한 것은 PreparePrint 주석 참조.
    주의: 머리글·바닥글은 <b>매 쪽에 되풀이</b>되므로 본문 높이에서 먼저 뗀다. }
  PRINT_HEADER_H = 26;
  PRINT_FOOTER_H = 20;
  PRINT_HEAD_PT  = 11;
  PRINT_FOOT_PT  = 8;

var
  GHintWindow: TCustomHintWindow;

function GetHintWindow: TCustomHintWindow;
begin
  if not Assigned(GHintWindow) then
  begin
    GHintWindow := TCustomHintWindow.Create(Application);
    GHintWindow.DoubleBuffered := True;
  end;

  Result := GHintWindow;
end;

{ TCustomEditor }

constructor TCustomTextEditor.Create(AOwner: TComponent);
begin
{$IFDEF ALPHASKINS}
  FSkinData := TsScrollWndData.Create(Self, True);
  FSkinData.COC := COC_TsMemo;
  FSkinData.CustomColor := True;
  FSkinData.CustomFont := True;
  StyleElements := [seBorder];
{$ENDIF}

  inherited Create(AOwner);

  FInstances.Add(Self); // 클래스 레지스트리 등록

  FPrintHeaderFooter := True;

  // 언어 분석 디바운스 타이머(자식이 DoLanguageRescan 으로 활용)
  FLanguageTimer := TTextEditorTimer.Create(Self);
  FLanguageTimer.Interval := 400;
  FLanguageTimer.OnTimer := LanguageTimerTick;
  FLanguageTimer.Enabled := False;

  // 호버 지연 타이머(자식이 GetHoverInfo 로 내용 제공 — 마우스가 멈추면 팝업)
  FHoverDelay := HOVER_DELAY_WORD;
  FHoverTimer := TTextEditorTimer.Create(Self);
  FHoverTimer.Interval := FHoverDelay;
  FHoverTimer.OnTimer := HoverTimerTick;
  FHoverTimer.Enabled := False;

  // 북마크 추가 펄스 타이머(거터 글리프 1.6->1.0 ease-out, ~200ms)
  FBookmarkAnimLine := -1;
  FBookmarkAnimTimer := TTextEditorTimer.Create(Self);
  FBookmarkAnimTimer.Interval := BOOKMARK_ANIM_INTERVAL_MS;
  FBookmarkAnimTimer.OnTimer := BookmarkAnimTick;
  FBookmarkAnimTimer.Enabled := False;

  // 구문 진단 물결 밑줄 적재 리스트(D2D 페인트에서 직접 렌더)
  FDiagnostics := TList<TTextEditorDiagnostic>.Create;

  Height := TTextEditorDefaults.Height;
  Width := TTextEditorDefaults.Width;
  Cursor := TTextEditorDefaults.Cursor;
  Color := TColors.SysWindow;
  DoubleBuffered := False;
  // [SC] csSetCaption 을 두지 않는다 — 편집기의 글은 제목이 아니다. 두면 코드에서 Name 을 다는 순간(AddControl 이 그렇게
  //   한다 — UIA AutomationId) 그 이름이 문서 내용이 되어, 새 문서가 빈 채로 열리지 않았다(실측 2026-10-06, LumiIss).
  ControlStyle := ControlStyle + [csOpaque, csNeedsBorderPaint];

  FState.CanChangeSize := TTextEditorDefaults.CanChangeSize;
  FFile.Loaded := False;
  FFile.Saved := False;
  FFile.MaxReadBufferSize := TTextEditorDefaults.FileMaxReadBufferSize;
  FFile.MinShowProgressSize := TTextEditorDefaults.FileMinShowProgressSize;

  FSystemMetrics.HorizontalDrag := GetSystemMetrics(SM_CXDRAG);
  FSystemMetrics.VerticalDrag := GetSystemMetrics(SM_CYDRAG);
  FSystemMetrics.VerticalScroll := GetSystemMetrics(SM_CYVSCROLL);

  FDoubleClickTime := GetDoubleClickTime;
  FLineNumbers.ResetCache := True;
  FMaxLength := TTextEditorDefaults.MaxLength;
  FToggleCase.Text := '';
  FState.URIOpener := False;
  FState.ReadOnly := TTextEditorDefaults.ReadOnly;
  FMultiEdit.Position.Row := -1;
  FSimpleMode := False;
  { Zoom }
  FZoom.Divider := TTextEditorDefaults.ZoomDivider;
  FZoom.Percentage := TTextEditorDefaults.ZoomPercentage;
  FZoom.Return := False;
  { Border }
  FBorder := TTextEditorBorder.Create;
  FBorder.OnChange := BorderChanged;
  FBorder.OnStyleChange := BorderStyleChanged;
  { Character count }
  ResetCharacterCount;
  { Code folding }
  FCodeFolding := TTextEditorCodeFolding.Create;
  FCodeFolding.OnChange := CodeFoldingOnChange;

  FCodeFoldings.AllRanges := TTextEditorAllCodeFoldingRanges.Create;
  FCodeFoldings.AnyCollapsed := False;
  FCodeFoldings.DelayTimer := TTextEditorTimer.Create(Self);
  FCodeFoldings.DelayTimer.OnTimer := OnCodeFoldingDelayTimer;
  { Colors }
  FColors := TTextEditorColors.Create;
  FColors.OnChange := ColorsChanged;

  FD2DRenderer := TTextEditorD2DRenderer.Create;
  FHoverLensZone := -1;
  FHoverLensAction := -1;
  FD2DActiveRangeFrom := -1;
  FD2DActiveRangeTo := -1;
  FD2DActiveRangeColor := TColors.SysNone;
  FD2DGhostLine := -1;
  FD2DGhostChar := 0;
  FD2DGhostText := '';
  { 주의: −1 로 시작한다 — 0 은 「첫 줄」이라는 뜻이 있어, 그대로 두면 1줄의 캐시가 늘 맞는 것으로 보인다. }
  FConcealLine := -1;
  FConcealCacheLine := -1;
  FConcealRevealFrom := -1; // [SC]
  FHiddenRevealFrom := 0; // [SC] 캐럿이 처음 서는 줄
  FHiddenRevealTo := 0;
  FHiddenRangeReveal := True; // [SC]
  FConcealRevealTo := -1;   // [SC]
  FConcealRevealCaret := -1; // [SC]
  FConcealRevealCaretChar := -1; // [SC]
  FD2DMinimapCloseRect := TRect.Empty;
  // 코드렌즈 스타일 기본값(색 SysNone → 렌더 시 테마색 폴백)
  FCodeLensStyle.Background := TColors.SysNone;
  FCodeLensStyle.Border := TColors.SysNone;
  FCodeLensStyle.Text := TColors.SysNone;
  FCodeLensStyle.HoverBackground := TColors.SysNone;
  FCodeLensStyle.HoverText := TColors.SysNone;
  FCodeLensStyle.BackgroundAlpha := 0.20;
  FColors.InDesign := csDesigning in ComponentState;
  { Matching pair }
  FMatchingPairs := TTextEditorMatchingPairs.Create;
  { Line spacing }
  FLineSpacing := TTextEditorDefaults.LineSpacing;
  { Special chars }
  FSpecialChars := TTextEditorSpecialChars.Create;
  FSpecialChars.OnChange := SpecialCharsChanged;
  { Caret }
  FCaret := TTextEditorCaret.Create;
  FCaret.OnChange := CaretChanged;
  { Lines }
  FLines := TTextEditorLines.Create(Self);
  FLines.PaintProgress := PaintProgress;
  FOriginal.Lines := FLines;

  with FLines do
  begin
    OnBeforeSetText := BeforeSetText;
    OnAfterSetText := AfterSetText;
    OnChange := LinesChanged;
    OnChanging := LinesChanging;
    OnCleared := LinesCleared;
    OnDeleted := LinesDeleted;
    OnInserted := LinesInserted;
    OnPutted := LinesPutted;
  end;

  { Partial load }
  FPartialLoad := TTextEditorPartialLoad.Create;
  { Unknown chars }
  FUnknownChars := TTextEditorUnknownChars.Create;
  FUnknownChars.OnChange := UnknownCharsChanged;
  { Fonts }
  FFonts := TTextEditorFonts.Create;
  FFonts.CodeFoldingHint.OnChange := FontChanged;
  FFonts.CompletionProposal.OnChange := FontChanged;
  FFonts.LineNumbers.OnChange := FontChanged;
  FFonts.Minimap.OnChange := FontChanged;
  FFonts.Ruler.OnChange := FontChanged;
  FFonts.Text.OnChange := FontChanged;
  FFontStyles := TTextEditorFontStyles.Create;
  { Painting }
  FPaintHelper := TTextEditorPaintHelper.Create([], FFonts.Text);
  ParentColor := TTextEditorDefaults.ParentColor;
  ParentFont := TTextEditorDefaults.ParentFont;
  { Undo & Redo }
  FUndo := TTextEditorUndo.Create;
  FUndoList := TTextEditorUndoList.Create;
  FUndoList.OnAddedUndo := UndoRedoAdded;
  FOriginal.UndoList := FUndoList;
  FRedoList := TTextEditorUndoList.Create;
  FRedoList.OnAddedUndo := UndoRedoAdded;
  FOriginal.RedoList := FRedoList;
  { Active line, selection }
  FSelection := TTextEditorSelection.Create;
  FSelection.OnChange := SelectionChanged;
  { Bookmarks }
  FBookmarkList := TTextEditorMarkList.Create(Self);
  FBookmarkList.OnChange := BookmarkListChanged;
  { Marks }
  FMarkList := TTextEditorMarkList.Create(Self);
  FMarkList.OnChange := MarkListChange;
  FScrollHintLine := -1;   { 0 은 첫 줄이라 「없음」으로 쓸 수 없다 }
  { Right edge }
  FRightMargin := TTextEditorRightMargin.Create;
  FRightMargin.OnChange := RightMarginChanged;
  { Ruler }
  FRuler := TTextEditorRuler.Create;
  FRuler.OnChange := RulerChanged;
  { Tabs }
  TabStop := TTextEditorDefaults.TabStop;
  FTabs := TTextEditorTabs.Create;
  FTabs.OnChange := TabsChanged;
  { Text }
  FOvertypeMode := TTextEditorDefaults.OvertypeMode;
  FKeyboardHandler := TTextEditorKeyboardHandler.Create;
  FKeyCommands := TTextEditorKeyCommands.Create(Self);
  SetDefaultKeyCommands;
  FState.WantReturns := TTextEditorDefaults.WantReturns;
  FLineNumbers.TopLine := 1;
  FViewPosition.Column := 1;
  FViewPosition.Row := 1;
  FPosition.SelectionStart.Char := 1;
  FPosition.SelectionStart.Line := 1;
  FPosition.SelectionEnd := FPosition.SelectionStart;
  FOptions := TTextEditorDefaults.Options;
  { Scroll }
  FScrollHelper.HorizontalPosition := 0;


  FScrollHelper.Timer := TTextEditorTimer.Create(Self);
  FScrollHelper.Timer.Enabled := False;
  FScrollHelper.Timer.Interval := 100;
  FScrollHelper.Timer.OnTimer := ScrollTimerHandler;
  FMouse.ScrollTimer := TTextEditorTimer.Create(Self);
  FMouse.ScrollTimer.Enabled := False;
  FMouse.ScrollTimer.Interval := 100;
  FMouse.ScrollTimer.OnTimer := MouseScrollTimerHandler;
  { Completion proposal }
  FCompletionProposal := TTextEditorCompletionProposal.Create(Self);
  FCompletionProposalTimer := TTextEditorTimer.Create(Self);
  FCompletionProposalTimer.Enabled := False;
  FCompletionProposalTimer.OnTimer := CompletionProposalTimerHandler;
  { Search }
  FSearch := TTextEditorSearch.Create;
  FSearch.OnChange := SearchChanged;
  AssignSearchEngine(FSearch.Engine);
  FReplace := TTextEditorReplace.Create;
  FReplace.OnChange := ReplaceChanged;
  { Scroll }
  FScroll := TTextEditorScroll.Create;
  FScroll.OnChange := ScrollingChanged;

  { Minimap }
  FMinimap := TTextEditorMinimap.Create;
  FMinimap.OnChange := MinimapChanged;
  { Active line }
  FActiveLine := TTextEditorActiveLine.Create;
  FActiveLine.OnChange := ActiveLineChanged;
  { Word wrap }
  FWordWrap := TTextEditorWordWrap.Create;
  FWordWrap.OnChange := WordWrapChanged;
  { Sync edit }
  FSyncEdit := TTextEditorSyncEdit.Create;
  FSyncEdit.OnChange := SyncEditChanged;
  { LeftMargin }
  FLeftMargin := TTextEditorLeftMargin.Create(Self);
  FLeftMargin.OnChange := LeftMarginChanged;
  FLeftMarginCharWidth := FPaintHelper.CharWidth;
  FLeftMarginWidth := GetLeftMarginWidth;
  { Highlight line }
  FHighlightLine := TTextEditorHighlightLine.Create(Self);
  { Highlighter }
  FHighlighter := TTextEditorHighlighter.Create(Self);
  FHighlighter.Lines := FLines;

  { Theme }
  if csDesigning in ComponentState then
    FTheme := TTextEditorTheme.Create(FHighlighter);

  { Mouse wheel scroll cursors: this unit's resources }
  for var LIndex := 0 to 7 do
    FMouse.ScrollCursors[LIndex] := LoadCursor(HInstance, PChar(TResourceBitmap.MouseMoveScroll + IntToStr(LIndex)));

  { Update character constraints }
  SizeOrFontChanged;
  TabsChanged(nil);
{$IFDEF ALPHASKINS}
  FBoundLabel := TsBoundLabel.Create(Self, FSkinData);
{$ENDIF}
end;

destructor TCustomTextEditor.Destroy;
begin
  // 펄스 타이머 정지 — teardown 중 틱(Invalidate) 진입 방지. 타이머 객체는 Owner=Self 라
  // inherited(TWinControl.Destroy)에서 자동 해제된다(명시적 Free 시 이중 해제 위험).
  if Assigned(FBookmarkAnimTimer) then
    FBookmarkAnimTimer.Enabled := False;

  // 클래스 레지스트리에서 제외 — ActiveEditor 가 자기 자신이면 해제
  if FActiveEditor = Self then
    FActiveEditor := nil;
  if Assigned(FInstances) then
    FInstances.Remove(Self);

{$IFDEF ALPHASKINS}
  if Assigned(FScrollHelper.Wnd) then
    FScrollHelper.Wnd.Free;

  if Assigned(FSkinData) then
    FSkinData.Free;
{$ENDIF}

  // [SC] 주의: 나에게 묶인 편집기를 먼저 푼다. 그들이 받는 해제 알림(opRemove)은 inherited(TComponent.Destroy)에서
  //   오는데, 그때는 아래에서 줄·실행 취소 목록을 이미 풀어 그들의 UnhookEditorLines 가 풀린 객체에 쓴다.
  UnchainDependents;

  if Assigned(FChainedEditor) then
    RemoveChainedEditor;

  FBorder.Free;

  ClearCodeFolding;

  FCodeFolding.Free;
  FCodeFoldings.DelayTimer.Free;
  FColors.Free;
  FD2DRenderer.Free;
  FCodeFoldings.AllRanges.Free;
  FFonts.Free;
  FFontStyles.Free;
  FreeAndNil(FWrapMeasureCache); // SC: 줄 바꿈
  FHighlightLine.Free;
  FHighlightLine := nil;
  if not FHighlighterShared then
  begin
    // [SC] 주의: 내 정의를 빌려 간 편집기(나눈 칸)에 빈 정의를 쥐여 준 뒤 푼다 — 안 그러면 그쪽이 풀린 정의를 든다.
    ReleaseHighlighterBorrowers;
    FHighlighter.Free;
  end;

  if Assigned(FTheme) then
    FTheme.Free;

  FreeCompletionProposalPopupWindow;

  { Do not use FreeAndNil, it first nils and then frees causing problems with code accessing FHookedCommandHandlers
    while destruction }
  FHookedCommandHandlers.Free;
  FHookedCommandHandlers := nil;

  FBookmarkList.Free;
  FMarkList.Free;
  FKeyCommands.Free;
  FKeyboardHandler.Free;
  FSelection.Free;
  FOriginal.UndoList.Free;
  FOriginal.RedoList.Free;

  FLeftMargin.Free;
  FLeftMargin := nil; { Notification has a check }

  FMinimap.Free;
  FRuler.Free;
  FWordWrap.Free;
  FOriginal.Lines.Free;
  FActiveLine.Free;
  FRightMargin.Free;
  FScroll.Free;
  FSearch.Free;
  FReplace.Free;
  FTabs.Free;
  FUndo.Free;
  FSpecialChars.Free;
  FPartialLoad.Free;
  FUnknownChars.Free;
  FCaret.Free;
  FreeMultiCarets;
  FMatchingPairs.Free;
  FCompletionProposal.Free;
  FSyncEdit.Free;


  if Assigned(FSearchEngine) then
    FSearchEngine.Free;

  if Assigned(FCodeFoldings.HintForm) then
    FCodeFoldings.HintForm.Free;

  if Length(FWordWrapLine.Length) > 0 then
    SetLength(FWordWrapLine.Length, 0);

  if Length(FWordWrapLine.ViewLength) > 0 then
    SetLength(FWordWrapLine.ViewLength, 0);

  if Length(FWordWrapLine.Width) > 0 then
    SetLength(FWordWrapLine.Width, 0);

{$IFDEF ALPHASKINS}
  FBoundLabel.Free;
{$ENDIF}

  FPaintHelper.Free;
  FPaintHelper := nil;



  inherited Destroy;

  // KI-1: 자식 컨트롤 파괴 흐름(Notification/Invalidate→Paint)이 접근할 수 있는 자료구조는
  // inherited(TWinControl.Destroy) 이후에 해제한다. FreeAndNil 로 후속 Paint 의 nil 가드를 보장.
  FreeAndNil(FDiagnostics);
end;

class constructor TCustomTextEditor.Create;
begin
  FInstances := TList<TCustomTextEditor>.Create;
end;

class destructor TCustomTextEditor.Destroy;
begin
  FreeAndNil(FInstances);
  FActiveEditor := nil;
end;

class function TCustomTextEditor.GetEditorCount: Integer;
begin
  if Assigned(FInstances) then
  begin
    Result := FInstances.Count;
  end
  else
  begin
    Result := 0;
  end;
end;

class function TCustomTextEditor.GetEditor(const AIndex: Integer): TCustomTextEditor;
begin
  if Assigned(FInstances) and (AIndex >= 0) and (AIndex < FInstances.Count) then
    Result := FInstances[AIndex]
  else
    Result := nil;
end;

procedure TCustomTextEditor.DoEnter;
begin
  inherited;
  FActiveEditor := Self; // 포커스 진입 시 활성 에디터 갱신
end;

// ─── 언어-인식 hook (자식 클래스에서 override) ───────────────────────────────
procedure TCustomTextEditor.DoLanguageRescan;
begin
  // 기본 동작 없음 — 자식이 언어별 분석을 수행(예: TSQLEditor 가 SplitSQLStatements 호출).
end;

function TCustomTextEditor.GetCompletionKeywords: TArray<string>;
begin
  Result := nil; // 기본 빈 배열 — 자식이 언어별 키워드 제공.
end;

procedure TCustomTextEditor.ExecuteCurrentUnit;
begin
  // 기본 무동작 — 자식이 "현재 문장/함수 실행" 정의.
end;

procedure TCustomTextEditor.DoCaretMoved;
begin
  // 기본: 캐럿 이동 시 고스트 자동완성 갱신. 자식은 inherited 후 추가 작업.
  UpdateGhostSuggestion;
  InvalidateConcealReveal; // [SC] 펼친 줄이 옮겨 갔으면 다시 그린다
end;

function TCustomTextEditor.GetHoverInfo(const AWord: string): string;
begin
  Result := ''; // 기본: 자식이 override
end;

function TCustomTextEditor.HasHoverInfoAt(const ATextPosition: TTextEditorTextPosition): Boolean; //FI:O804
begin
  Result := False; // 기본: 자식이 override
end;

function TCustomTextEditor.DoGetLineEndText(const ALine: Integer; var AColor: TColor;
  var ABackColor: TColor): string; //FI:O804
begin
  Result := ''; // 기본: 자식이 override
end;

procedure TCustomTextEditor.HideHoverHint;
begin
  FHoverTimer.Enabled := False;
  FHoverWord := '';
  FHoverHasInfo := False;
  FScrollHintLine := -1;   // 스크롤바 북마크 툴팁도 같은 창을 쓴다
  if Assigned(FHoverHint) then
    FHoverHint.ReleaseHandle;
end;

procedure TCustomTextEditor.ShowHoverInfoAtCaret;
begin
  HideHoverHint;

  var LPos := TextPosition;
  FHoverWord := WordAtTextPosition(LPos);
  FHoverHasInfo := HasHoverInfoAt(LPos);
  FHoverTextPosition := LPos;
  // 마우스 자리 대신 캐럿 자리 — HoverTimerTick 이 그 아래에 띄운다.
  FHoverPoint := ViewPositionToPixels(TextToViewPosition(LPos));
  HoverTimerTick(nil);
end;

procedure TCustomTextEditor.HoverTimerTick(ASender: TObject);
begin
  FHoverTimer.Enabled := False;

  { 주의: 단어가 없어도 <b>자리에 볼거리가 있으면</b> 간다 — 줄 끝 공백의 물결 밑줄이 그런 자리다
    (<see cref="HasHoverInfoAt"/>). 예전엔 여기서 바로 돌아가 아무것도 뜨지 않았다. }
  if (FHoverWord = '') and not FHoverHasInfo then
    Exit;

  var LInfo := GetHoverInfo(FHoverWord);
  if LInfo = '' then
    Exit;

  if not Assigned(FHoverHint) then
  begin
    // SC HTML 힌트 — <html> 마크업(<b>/<i>/<kbd>/<hr>/<table>)을 렌더한다.
    // 자식의 GetHoverInfo 가 평문을 주면 표준 툴팁과 동일하게 표시된다.
    FHoverHint := THintWindow.Create(Self);
  end;
  THintWindow(FHoverHint).WrapContent := True;

  // 마우스 살짝 아래 표시(겹치지 않게). ClientToScreen 으로 화면 좌표 변환.
  var LScreen := ClientToScreen(Point(FHoverPoint.X + 12, FHoverPoint.Y + 18));
  var LMaxWidth := MulDiv(440, CurrentPPI, 96);
  var LMonitor := Screen.MonitorFromPoint(LScreen);
  if Assigned(LMonitor) then
    LMaxWidth := Min(LMaxWidth, LMonitor.WorkareaRect.Width);
  var LRect := FHoverHint.CalcHintRect(LMaxWidth, LInfo, nil);
  OffsetRect(LRect, LScreen.X, LScreen.Y);
  FHoverHint.ActivateHint(LRect, LInfo);
end;

procedure TCustomTextEditor.LanguageTimerTick(ASender: TObject);
begin
  FLanguageTimer.Enabled := False;
  DoLanguageRescan;
end;

procedure TCustomTextEditor.UpdateGhostSuggestion;

  function IsIdent(const ACh: Char): Boolean; inline;
  begin
    Result := (ACh = '_') or ((ACh >= 'A') and (ACh <= 'Z')) or ((ACh >= 'a') and (ACh <= 'z')) or
      ((ACh >= '0') and (ACh <= '9'));
  end;

  function MatchCase(const ATail, ATyped: string): string;
  begin
    if (ATyped <> '') and (ATyped = ATyped.ToLower) then
      Result := ATail.ToLower
    else
      Result := ATail.ToUpper;
  end;

begin
  // 스니펫 세션 등에서는 placeholder 기본값('value' 등)이 키워드('VALUES')와 겹쳐 고스트가
  //   잘못 떠 잔상('s')을 남긴다 — 억제 요청 시 즉시 제거.
  if IsGhostSuppressed then
  begin
    FD2DGhostText := '';
    ClearD2DGhostText;
    Exit;
  end;

  // 자식이 GetCompletionKeywords 로 키워드를 제공하면, 캐럿 앞 단어와 prefix 매칭해 고스트 표시.
  var LKeywords := GetCompletionKeywords;
  if Length(LKeywords) = 0 then
  begin
    FD2DGhostText := '';
    ClearD2DGhostText;
    Exit;
  end;

  var LTextPosition := TextPosition;
  if (LTextPosition.Line < 0) or (LTextPosition.Line >= FLines.Count) then
  begin
    ClearD2DGhostText;
    Exit;
  end;

  var LLineText := FLines[LTextPosition.Line];
  var LStart := LTextPosition.Char;
  while (LStart > 1) and (LStart - 1 <= LLineText.Length) and IsIdent(LLineText[LStart - 1]) do
    Dec(LStart);

  var LWord := Copy(LLineText, LStart, LTextPosition.Char - LStart);
  if LWord.Length < 2 then
  begin
    ClearD2DGhostText;
    Exit;
  end;

  var LLower := LWord.ToLower;
  for var LKW in LKeywords do
    if (LKW.Length > LWord.Length) and LKW.ToLower.StartsWith(LLower) then
    begin
      SetD2DGhostText(LTextPosition.Line, LTextPosition.Char, MatchCase(Copy(LKW, LWord.Length + 1, MaxInt), LWord));
      Exit;
    end;

  ClearD2DGhostText;
end;

procedure TCustomTextEditor.AcceptGhost;
begin
  // 현재 고스트 텍스트를 캐럿 위치에 Char 커맨드로 삽입 → undo/하이라이트 일관 처리.
  var LText := FD2DGhostText;
  ClearD2DGhostText;
  for var LChar in LText do
    CommandProcessor(TKeyCommands.Char, LChar, nil);
end;

procedure TCustomTextEditor.ZoomIn;
begin
  var LPercentage := FZoom.Percentage;
  if LPercentage <= 0 then
    LPercentage := 100;
  Zoom(Min(LPercentage + 10, 400));
end;

procedure TCustomTextEditor.ZoomOut;
begin
  var LPercentage := FZoom.Percentage;
  if LPercentage <= 0 then
    LPercentage := 100;
  Zoom(Max(LPercentage - 10, 30));
end;

procedure TCustomTextEditor.ZoomReset;
begin
  Zoom(100);
end;


{ Private declarations }

function TCustomTextEditor.AddSnippet(const AExecuteWith: TTextEditorSnippetExecuteWith; const ATextPosition: TTextEditorTextPosition): Boolean;
var
  LTextPosition: TTextEditorTextPosition;
  LKeyword: string;
  LSnippetItem: TTextEditorCompletionProposalSnippetItem;
begin
  Result := False;

  if FCompletionProposal.Snippets.Items.Count = 0 then
    Exit;

  LTextPosition := ATextPosition;

  Dec(LTextPosition.Char);

  LKeyword := WordAtTextPosition(LTextPosition).Trim;

  if LKeyword.IsEmpty then
    LKeyword := GetCharAtTextPosition(LTextPosition);

  if LKeyword.IsEmpty then
    Exit;

  for var LIndex := 0 to FCompletionProposal.Snippets.Items.Count - 1 do
  begin
    LSnippetItem := FCompletionProposal.Snippets.Item[LIndex];

    if (LSnippetItem.ExecuteWith = AExecuteWith) and (LSnippetItem.Keyword.Trim = LKeyword) then
    begin
      InsertSnippet(LSnippetItem, LTextPosition);
      Exit(True);
    end;
  end;
end;

function TCustomTextEditor.AllWhiteUpToTextPosition(const ATextPosition: TTextEditorTextPosition; const ALine: string; const ALength: Integer): Boolean;
var
  LIndex: Integer;
begin
  if (ALength = 0) or (ATextPosition.Char = 1) then
    Exit(True);

  Result := False;

  LIndex := 1;

  while (LIndex <= ALength) and (LIndex < ATextPosition.Char) do
  begin
    if ALine[LIndex] > TCharacters.Space then
      Exit;

    Inc(LIndex);
  end;

  Result := True;
end;

function TCustomTextEditor.AreTextPositionsEqual(const ATextPosition1: TTextEditorTextPosition;
  const ATextPosition2: TTextEditorTextPosition): Boolean;
begin
  Result := (ATextPosition1.Line = ATextPosition2.Line) and (ATextPosition1.Char = ATextPosition2.Char);
end;

function TCustomTextEditor.CharIndexToTextPosition(const ACharIndex: Integer): TTextEditorTextPosition;
begin
  Result := CharIndexToTextPosition(ACharIndex, GetBOFPosition);
end;

function TCustomTextEditor.CharIndexToTextPosition(const ACharIndex: Integer;
  const ATextBeginPosition: TTextEditorTextPosition; const ACountLineBreak: Boolean = True): TTextEditorTextPosition;
var
  LBeginChar, LCharIndex: Integer;
  LLineLength: Integer;
begin
  Result.Line := ATextBeginPosition.Line;

  LBeginChar := ATextBeginPosition.Char;
  LCharIndex := ACharIndex;

  for var LIndex := ATextBeginPosition.Line to FLines.Count - 1 do
  begin
    LLineLength := FLines.TextLines[LIndex].Length - LBeginChar + 1;

    if ACountLineBreak then
      Inc(LLineLength, FLines.LineBreakLength(LIndex));

    if LCharIndex <= LLineLength then
    begin
      Result.Char := LBeginChar + LCharIndex;

      Break;
    end
    else
    begin
      Inc(Result.Line);
      Dec(LCharIndex, LLineLength - 1);
    end;

    LBeginChar := 0;
  end;
end;

function TCustomTextEditor.CodeFoldingRangeForLine(const ALine: Integer): TTextEditorCodeFoldingRange;
begin
  Result := nil;

  if (ALine > 0) and (ALine < Length(FCodeFoldings.RangeFromLine)) then
    Result := FCodeFoldings.RangeFromLine[ALine];
end;

function TCustomTextEditor.CodeFoldingCollapsableFoldRangeForLine(const ALine: Integer): TTextEditorCodeFoldingRange;
var
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
begin
  Result := nil;

  LCodeFoldingRange := CodeFoldingRangeForLine(ALine);

  if Assigned(LCodeFoldingRange) and LCodeFoldingRange.Collapsable then
    Result := LCodeFoldingRange;
end;

function TCustomTextEditor.CodeFoldingFoldRangeForLineTo(const ALine: Integer): TTextEditorCodeFoldingRange;
var
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
begin
  Result := nil;

  if (ALine > 0) and (ALine < Length(FCodeFoldings.RangeToLine)) then
  begin
    LCodeFoldingRange := FCodeFoldings.RangeToLine[ALine];

    if Assigned(LCodeFoldingRange) and (LCodeFoldingRange.ToLine = ALine) and not LCodeFoldingRange.ParentCollapsed then
      Result := LCodeFoldingRange;
  end;
end;

function TCustomTextEditor.CodeFoldingLineInsideRange(const ALine: Integer): TTextEditorCodeFoldingRange;
var
  LLine: Integer;
  LLength: Integer;
begin
  Result := nil;

  LLine := ALine;
  LLength := Length(FCodeFoldings.RangeFromLine) - 1;

  if LLine > LLength then
    LLine := LLength;

  while (LLine > 0) and not Assigned(FCodeFoldings.RangeFromLine[LLine]) do
    Dec(LLine);

  if (LLine > 0) and Assigned(FCodeFoldings.RangeFromLine[LLine]) then
    Result := FCodeFoldings.RangeFromLine[LLine];
end;

function TCustomTextEditor.CodeFoldingTreeEndForLine(const ALine: Integer): Boolean;
begin
  Result := False;

  if (ALine > 0) and (ALine < Length(FCodeFoldings.RangeToLine)) then
    // 트리선 없는 fold(이름 있는 region)는 끝 분기(└)도 그리지 않는다.
    Result := Assigned(FCodeFoldings.RangeToLine[ALine]) and FCodeFoldings.RangeToLine[ALine].TreeLineVisible;
end;

function TCustomTextEditor.CodeFoldingTreeLineForLine(const ALine: Integer): Boolean;
begin
  Result := False;

  if (ALine > 0) and (ALine < Length(FCodeFoldings.TreeLine)) then
    Result := FCodeFoldings.TreeLine[ALine];
end;

function TCustomTextEditor.DoOnCodeFoldingHintClick(const APoint: TPoint): Boolean;
var
  LFoldRange: TTextEditorCodeFoldingRange;
  LCollapseMarkRect: TRect;
begin
  Result := True;

  LFoldRange := CodeFoldingCollapsableFoldRangeForLine(GetViewTextLineNumber(GetSelectedRow(APoint.Y)));

  if Assigned(LFoldRange) and LFoldRange.Collapsed then
  begin
    LCollapseMarkRect := LFoldRange.CollapseMarkRect;

    OffsetRect(LCollapseMarkRect, -FLeftMarginWidth, 0);

    if LCollapseMarkRect.Right > FLeftMarginWidth then
      if PtInRect(LCollapseMarkRect, APoint) then
      begin
        FreeHintForm;
        CodeFoldingExpand(LFoldRange);

        Exit;
      end;
  end;

  Result := False;
end;

function TCustomTextEditor.FindHookedCommandEvent(const AHookedCommandEvent: TTextEditorHookedCommandEvent): Integer;
var
  LHandler: TTextEditorHookedCommandHandler;
begin
  Result := GetHookedCommandHandlersCount - 1;

  while Result >= 0 do
  begin
    LHandler := TTextEditorHookedCommandHandler(FHookedCommandHandlers[Result]);

    if LHandler.Equals(AHookedCommandEvent) then
      Break;

    Dec(Result);
  end;
end;

procedure TCustomTextEditor.DoTrimTrailingSpaces(const ATextLine: Integer; const AForceTrim: Boolean = False);
begin
  if (eoTrimTrailingSpaces in FOptions) or AForceTrim then
    FLines.DoTrimTrailingSpaces(ATextLine);
end;

procedure TCustomTextEditor.TrimTrailingSpaces;
begin
  for var LLine := 0 to FLines.Count - 1 do
    DoTrimTrailingSpaces(LLine, True);

  Invalidate;
end;

procedure TCustomTextEditor.DoWordLeft(const ACommand: TTextEditorCommand);
var
  LTextPosition, LCaretNewPosition: TTextEditorTextPosition;
begin
  LTextPosition := TextPosition;

  FUndoList.BeginBlock;
  try
    FUndoList.AddChange(crCaret, LTextPosition, LTextPosition, LTextPosition, '', smNormal);

    LCaretNewPosition := WordStart;

    if AreTextPositionsEqual(LCaretNewPosition, LTextPosition) or (ACommand = TKeyCommands.WordLeft) then
      LCaretNewPosition := PreviousWordPosition;

    MoveCaretAndSelection(LTextPosition, LCaretNewPosition, ACommand = TKeyCommands.SelectionWordLeft);
  finally
    FUndoList.EndBlock;
  end;
end;

procedure TCustomTextEditor.DoWordRight(const ACommand: TTextEditorCommand);
var
  LTextPosition, LCaretNewPosition: TTextEditorTextPosition;
begin
  LTextPosition := TextPosition;

  FUndoList.BeginBlock;
  try
    FUndoList.AddChange(crCaret, LTextPosition, LTextPosition, LTextPosition, '', smNormal);

    LCaretNewPosition := WordEnd;

    if AreTextPositionsEqual(LCaretNewPosition, LTextPosition) or (ACommand = TKeyCommands.WordRight) then
      LCaretNewPosition := NextWordPosition;

    MoveCaretAndSelection(LTextPosition, LCaretNewPosition, ACommand = TKeyCommands.SelectionWordRight);
  finally
    FUndoList.EndBlock;
  end;
end;

procedure TCustomTextEditor.DragMinimap(const AY: Integer);
var
  LTemp, LTemp2, LTopLine: Integer;
begin
  LTemp := FLineNumbers.Count - FMinimap.VisibleLineCount;
  LTemp2 := Max(AY div FMinimap.CharHeight - FMinimapHelper.ClickOffsetY, 0);

  FMinimap.TopLine := Max(1, Trunc((LTemp / Max(FMinimap.VisibleLineCount - FLineNumbers.VisibleCount, 1)) * LTemp2));

  if (LTemp > 0) and (FMinimap.TopLine > LTemp) then
    FMinimap.TopLine := LTemp;

  LTopLine := Max(1, FMinimap.TopLine + LTemp2);

  if TopLine <> LTopLine then
  begin
    TopLine := LTopLine;

    SyncMinimapTopLine; // SC: 픽셀 스크롤

    Repaint;
  end;
end;

{ 주의: <b>PaintBorder 를 지웠다</b>(2026-09-11). 창의 <b>비클라이언트</b> 영역에 GDI 로 색 테두리를
  긋고, WMNCCalcSize 로 그만큼 자리를 미리 빼 두던 갈래다. 지운 까닭은 둘이다:
    ① <b>SC 의 방식이 아니다.</b> SC 컨트롤은 테두리를 <b>클라이언트 안</b>에 D2D 로 그린다
       (TBorderedControl 의 Border·BorderEdges). 비클라이언트로 나가면 DPI·테마·둥근 모서리가
       전부 따로 놀고, 그리는 길이 두 벌이 된다.
    ② <b>켜는 곳이 없다.</b> Border.ColoredEdges 의 기본은 [] 이고 저장소 어디에서도 대입하지
       않는다 — 값을 넣어야만 도는 코드가 아무도 값을 넣지 않은 채로 남아 있었다.
  주의: 색 테두리가 다시 필요해지면 TBorderedControl 파생으로 옮기거나 PaintD2D 안에서
    ClientRect 가장자리에 긋는다. 비클라이언트로는 돌아가지 않는다. }
function TCustomTextEditor.GetCanPaste: Boolean;
begin
  Result := not ReadOnly and (IsClipboardFormatAvailable(CF_TEXT) or IsClipboardFormatAvailable(CF_UNICODETEXT));
end;

function TCustomTextEditor.GetCanRedo: Boolean;
begin
  Result := not ReadOnly and FRedoList.CanUndo;
end;

function TCustomTextEditor.GetCanUndo: Boolean;
begin
  Result := not ReadOnly and FUndoList.CanUndo;
end;

function TCustomTextEditor.GetCaretIndex: Integer;
var
  LPText: PChar;
  LTextPosition: TTextEditorTextPosition;
  LLine: Integer;
  LLineBreak: Boolean;
begin
  Result := 0;

  LPText := PChar(Text);
  LTextPosition := TextPosition;
  LLine := 0;

  while LPText^ <> TControlCharacters.Null do
  begin
    if LLine = LTextPosition.Line then
    begin
      Inc(Result, LTextPosition.Char);
      Exit;
    end;

    LLineBreak := IsLineTerminatorCharacter(LPText^);

    if LPText^ = TControlCharacters.CarriageReturn then
    begin
      Inc(Result);
      Inc(LPText);
    end;

    if LPText^ = TControlCharacters.Linefeed then
    begin
      Inc(Result);
      Inc(LPText);
    end;

    if LLineBreak then
      Inc(LLine)
    else
    begin
      Inc(Result);
      Inc(LPText);
    end;
  end;
end;

function TCustomTextEditor.GetCharAtCursor: Char;
begin
  Result := GetCharAtTextPosition(TextPosition);
end;

function TCustomTextEditor.GetCharAtTextPosition(const ATextPosition: TTextEditorTextPosition; const ASelect: Boolean = False): Char;
var
  LTextLine: string;
  LLength: Integer;
begin
  Result := TControlCharacters.Null;

  LTextLine := FLines[ATextPosition.Line];
  LLength := LTextLine.Length;

  if LLength = 0 then
    Exit;

  if ATextPosition.Char <= LLength then
    Result := LTextLine[ATextPosition.Char];

  if ASelect then
  begin
    FPosition.SelectionStart := ATextPosition;
    FPosition.SelectionEnd := ATextPosition;

    Inc(FPosition.SelectionEnd.Char);
  end;
end;

function TCustomTextEditor.GetPreviousCharAtCursor: Char;
var
  LTextPosition: TTextEditorTextPosition;
  LTextLine: string;
  LPosition, LLength: Integer;
begin
  Result := TControlCharacters.Null;

  LTextPosition := TextPosition;
  LTextLine := FLines[LTextPosition.Line];
  LLength := LTextLine.Length;

  if LLength = 0 then
    Exit;

  LPosition := LTextPosition.Char - 1;

  if (LPosition > 0) and (LPosition <= LLength) then
    Result := LTextLine[LPosition];
end;

procedure TCustomTextEditor.GetCommentAtTextPosition(const ATextPosition: TTextEditorTextPosition; var AComment: string);
var
  LTextPosition: TTextEditorTextPosition;
  LTextLine: string;
  LPosition, LLength: Integer;
begin
  AComment := '';

  LTextPosition := ATextPosition;
  LTextLine := FLines[LTextPosition.Line];
  LLength := LTextLine.Length;

  if LLength = 0 then
    Exit;

  if (LTextPosition.Char >= 1) and (LTextPosition.Char <= LLength) and IsCommentChar(LTextLine[LTextPosition.Char]) then
  begin
    LPosition := LTextPosition.Char;

    while (LPosition <= LLength) and IsCommentChar(LTextLine[LPosition]) do
      Inc(LPosition);

    while (LTextPosition.Char > 1) and IsCommentChar(LTextLine[LTextPosition.Char - 1]) do
      Dec(LTextPosition.Char);

    if LPosition > LTextPosition.Char then
      AComment := Copy(LTextLine, LTextPosition.Char, LPosition - LTextPosition.Char);
  end;
end;

function TCustomTextEditor.GetCharWidth: Integer;
begin
  Result := FPaintHelper.CharWidth;
end;

function TCustomTextEditor.GetFixedPitchFont: Boolean;
begin
  Result := FPaintHelper.FixedSizeFont;
end;

function TCustomTextEditor.GetViewLineNumber(const AViewLineNumber: Integer): Integer;
var
  LLength: Integer;
  LFirst, LLast, LPivot: Integer;
begin
  Result := AViewLineNumber;

  LLength := Length(FLineNumbers.Cache);

  if Assigned(FLineNumbers.Cache) and (LLength > 0) and (AViewLineNumber > FLineNumbers.Cache[LLength - 1]) then
    CreateLineNumbersCache(True);

  if Assigned(FLineNumbers.Cache) and (AViewLineNumber < Length(FLineNumbers.Cache)) and
    (FLineNumbers.Cache[AViewLineNumber] = AViewLineNumber) then
    Result := AViewLineNumber
  else
  begin
    LFirst := 1;
    LLast := FLineNumbers.Count;

    while LFirst <= LLast do
    begin
      LPivot := (LFirst + LLast) shr 1;

      if FLineNumbers.Cache[LPivot] > AViewLineNumber then
        LLast := LPivot - 1
      else
      if FLineNumbers.Cache[LPivot] < AViewLineNumber then
        LFirst := LPivot + 1
      else
      begin
        Result := LPivot;

        if FWordWrap.Active then
        begin
          Dec(LPivot);

          while FLineNumbers.Cache[LPivot] = AViewLineNumber do
          begin
            Result := LPivot;
            Dec(LPivot);
          end;
        end;

        Exit;
      end;
    end;
  end;
end;

function TCustomTextEditor.GetEndOfLine(const ALine: PChar): PChar;
begin
  Result := ALine;

  while Result^ <> TControlCharacters.Null do
  if IsLineTerminatorCharacter(Result^) then
    Break
  else
    Inc(Result);
end;

function TCustomTextEditor.GetFoldingOnCurrentLine: Boolean;
begin
  Result := Assigned(CodeFoldingRangeForLine(FPosition.Text.Line + 1));
end;

function TCustomTextEditor.GetHighlighterAttributeAtRowColumn(const ATextPosition: TTextEditorTextPosition;
  var AToken: string; var ATokenType: TTextEditorRangeType; var AStart: Integer;
  var AHighlighterAttribute: TTextEditorHighlighterAttribute): Boolean;
var
  LPositionX, LPositionY, LEnd: Integer;
  LTextLine: string;
  LTokenType: TTextEditorRangeType;
  LToken: string;
begin
  Result := False;

  if FSimpleMode then
    Exit;

  LPositionY := ATextPosition.Line;

  if (LPositionY >= 0) and (LPositionY < FLines.Count) then
  begin
    LTextLine := FLines.TextLines[LPositionY];

    if LPositionY = 0 then
      FHighlighter.ResetRange
    else
      FHighlighter.SetRange(FLines.Ranges[LPositionY - 1]);

    FHighlighter.SetLine(LTextLine);

    LPositionX := ATextPosition.Char;

    if (LPositionX > 0) and (LPositionX <= LTextLine.Length) then
    begin
      while not FHighlighter.EndOfLine do
      begin
        AToken := '';
        AStart := FHighlighter.TokenPosition + 1;
        LEnd := AStart;
        LTokenType := FHighlighter.TokenType;

        AHighlighterAttribute := FHighlighter.TokenAttribute;

        while not FHighlighter.EndOfLine and (LTokenType = FHighlighter.TokenType) do
        begin
          FHighlighter.GetToken(LToken);

          Inc(LEnd, LToken.Length);
          AToken := AToken + LToken;

          FHighlighter.Next;
        end;

        if (LPositionX >= AStart) and (LPositionX < LEnd) then
        begin
          ATokenType := LTokenType;

          Exit(True);
        end;
      end;
    end;
  end;

  AToken := '';
  AHighlighterAttribute := nil;
end;

function TCustomTextEditor.GetHookedCommandHandlersCount: Integer;
begin
  if Assigned(FHookedCommandHandlers) then
  begin
    Result := FHookedCommandHandlers.Count;
  end
  else
  begin
    Result := 0;
  end;
end;

function TCustomTextEditor.GetHorizontalScrollMax: Integer;
begin
  { 주의: <b>글자 수가 아니라 표시 셀 수</b>로 잰다. 한글·한자·가나는 격자에서 두 칸을
    차지하고 렌더도 그렇게 그리는데(FixedCellWidth), 예전에는 글자 수 × CharWidth 로 재서
    한글이 많은 줄의 폭을 <b>최대 절반으로 과소평가</b>했다. 그래서 내용이 분명히 넘치는데도
    가로 스크롤바가 나타나지 않다가, 창을 훨씬 더 좁혀야 그제서야 나타났다. }
  var LWidth := FLines.GetCellWidthOfLongestLine * FPaintHelper.CharWidth;

  { 주의: <b>가변폭 글꼴에서는 <u>셀 폭</u> 쪽이 같은 결함을 낸다</b>(실측 2026-09-15). 셀 수는
    맞는데 <c>CharWidth</c> 가 <c>'!'</c> 폭(가장 좁은 글자)이라, 줄이 실제로 차지하는 폭의
    절반쯤으로 잡힌다 — 117셀 한 줄에서 Segoe UI 468px(실제 918) · 맑은 고딕 585(950) ·
    Times New Roman 468(868). <b>긴 줄의 40~50%를 오른쪽 끝까지 굴려도 볼 수 없다.</b>
    위 주석이 적은 증상과 <b>똑같고</b>, 그때는 셀 수만 고치고 셀 폭은 그대로 두었다.
    주의: 고정폭이면 격자가 곧 진실이라 재지 않는다 — 실측 결과 200열까지 차이가 0 이었다.
    주의: <b>한 줄만 잰다</b>(셀이 가장 많은 줄). 모든 줄을 DirectWrite 로 재면 큰 파일에서
      페인트마다 수천 번이 된다. 셀이 가장 많은 줄이 픽셀로도 가장 넓지 <b>않을</b> 수는
      있지만(좁은 글자만 긴 줄), 그때도 <c>Max</c> 로 격자 값이 바닥을 받쳐 준다. }
  if not FPaintHelper.FixedSizeFont then
  begin
    { 주의: <b>셀이 가장 많은 줄 하나만 재면 모자란다</b>(실측 2026-09-15). 가변폭에서는 <b>짧지만
      넓은 줄</b>이 이긴다 — <c>'W'</c> 40자(600px)가 보통 문장 71자(508px)보다 넓었다.
      그래서 <b>글자 수가 최대의 절반 이상인 줄</b>을 후보로 삼아 재고 가장 큰 것을 쓴다.
      절반으로 자르는 근거: 한 글자의 폭이 가장 좁은 것과 가장 넓은 것 사이에서 대체로 2배
      안쪽이라, 그보다 짧은 줄이 이기기 어렵다. <b>보장은 아니다</b> — 뒤에 걸어 둔 <c>Max</c>
      가 격자 값을 바닥으로 받치고, 못 닿는 몫이 남더라도 옛 40~50%가 아니라 몇 %다.
      주의: <b>세는 줄에 상한을 둔다</b> — 만 줄짜리 파일에서 페인트마다 수천 번 재면 안 된다.
        (DirectWrite 레이아웃은 렌더러가 글마다 캐시하므로 두 번째부터는 싸다.) }
    const MEASURE_LIMIT = 200;

    { 주의: <b>후보는 줄 기록의 길이로 고른다</b>(2026-10-06). 예전에는 줄마다 펼친 글을 꺼낸 뒤 길이를 봤는데,
      짧은 줄이 대부분이면 후보가 모자라 문서 끝까지 줄마다 문자열을 만들고 버렸다 — 이 함수는 편집 한 번에도
      여러 번 불려 5만 줄에서 글자 하나 2ms · 줄 나누기 5ms 였다. 「길이 × 2 ≥ 최대」 는 「길이 ≥ ⌈최대 / 2⌉」. }
    var LMaxLength := FLines.GetLengthOfLongestLine;

    for var LIndex in FLines.IndexesOfLinesAtLeast((LMaxLength + 1) div 2, MEASURE_LIMIT) do
    begin
      var LText := FLines.ExpandedStrings[LIndex];
      LWidth := Max(LWidth, GetTokenWidthRaw(LText, LText.Length, 0));
    end;
  end;

  Result := Max(LWidth, FScrollHelper.PageWidth);

  if soPastEndOfLine in FScroll.Options then
    Result := Result + FScrollHelper.PageWidth;
end;

function TCustomTextEditor.GetInlineSelectionAvailable: Boolean;
begin
  Result := FSelection.Visible and (FPosition.SelectionStart.Char <> FPosition.SelectionEnd.Char) and (FPosition.SelectionStart.Line = FPosition.SelectionEnd.Line);
end;

function TCustomTextEditor.GetTextPosition: TTextEditorTextPosition;
begin
  // [SC] WrapConcealed — 표를 짓는 한가운데서 감춤 훅이 캐럿을 묻는다. 여기서 표를 다시 지으면 끝없이 재귀하고
  //   (실측: 기동하자마자 EStackOverflow), 반쯤 지은 표로 뷰 위치를 풀면 캐럿이 틀린다. 재구축이 끝에서 기준으로 삼는 텍스트 위치를 준다.
  if FWrapConcealQuery > 0 then
  begin
    Exit(FPosition.Text);
  end;

  // SC: 줄 바꿈 — 뷰 위치를 읽기 전에 미뤄 둔 재구축을 끝낸다(그 끝에서 뷰 위치가 새 표에 맞춰진다).
  //   읽은 뒤에 끝나면 옛 표의 좌표를 새 표로 풀게 된다.
  PrepareWrapRows;
  Result := ViewToTextPosition(ViewPosition);

  FPosition.Text := Result;
end;

function TCustomTextEditor.GetLeadingExpandedLength(const AText: string; const ABorder: Integer = 0): Integer;
var
  LChar: PChar;
  LLength: Integer;
begin
  Result := 0;

  LChar := PChar(AText);
  if ABorder > 0 then
  begin
    LLength := Min(PInteger(LChar - 2)^, ABorder);
  end
  else
  begin
    LLength := PInteger(LChar - 2)^;
  end;

  while LLength > 0 do
  begin
    if LChar^ = TControlCharacters.Tab then
      Inc(Result, FTabs.Width - (Result mod FTabs.Width))
    else
    if (LChar^ = TCharacters.Space) or (LChar^ = TControlCharacters.Substitute) then
      Inc(Result)
    else
      Exit;

    Inc(LChar);
    Dec(LLength);
  end;
end;

procedure TCustomTextEditor.SetGutterGap(const AValue: Integer);
begin
  var LValue := AValue;

  if LValue < 0 then
  begin
    LValue := 0;
  end;

  if FGutterGap = LValue then
  begin
    Exit;
  end;

  FGutterGap := LValue;

  { 본문 시작 X 가 달라졌다 — 폭을 다시 재고 다시 그린다. }
  FLeftMarginWidth := GetLeftMarginWidth;

  Invalidate;
end;

function TCustomTextEditor.GetLeftMarginWidth: Integer;
begin
  Result := FLeftMargin.GetWidth;

  if not FSimpleMode then
    Inc(Result, FCodeFolding.GetWidth);

  if FMinimap.Align = maLeft then
    Inc(Result, FMinimap.GetWidth);

  if FSearch.Map.Align = saLeft then
    Inc(Result, FSearch.Map.GetWidth);

  { 주의: <b>맨 마지막에 더한다</b> — 거터와 본문 사이의 빈 띠다. 여기 있어야 본문·선택·캐럿이
    함께 오른쪽으로 밀리고, 줄 배경(코드 블록·인용·활성 줄)도 그만큼 뒤에서 시작한다.
    주의: 그리는 쪽에서는 <b>이 값을 도로 빼서</b> 거터를 칠한다 — 그래야 그 띠가 편집기 배경으로
    남는다(Vcl.TextEditor.pas 의 거터 그리기 자리). }
  Inc(Result, FGutterGap);
end;

function TCustomTextEditor.GetLineHeight: Integer;
begin
  Result := FPaintHelper.CharHeight + FLineSpacing;
end;

{ 마지막 줄 뒤로 더 굴릴 줄 수. <c>soPastEndOfFileMarker</c> 가 꺼져 있으면 0.

  주의: <b>0 을 돌려주는 것과 「설정이 0」은 다른 뜻이다.</b> <c>Scroll.PastEndOfFileLines</c> 의
    0 은 「정하지 않음」이라 <b>예전 동작(한 화면)</b>으로 간다 — 이 값을 새로 둔 2026-09-14
    이전에 쓰던 앱들이 조용히 달라지지 않게 하려는 것이다. 「여유를 두지 않겠다」는
    <c>soPastEndOfFileMarker</c> 를 빼서 말한다. }
function TCustomTextEditor.GetPastEndOfFileLines(const AVisibleCount: Integer): Integer;
begin
  if not (soPastEndOfFileMarker in FScroll.Options) then
    Exit(0);

  Result := FScroll.PastEndOfFileLines;

  if Result <= 0 then
    Result := AVisibleCount - 1;
end;

function TCustomTextEditor.GetVisibleLineCountFresh: Integer;
begin
  // 현재 ClientHeight 기준으로 완전히 보이는 줄 수를 즉시 산출한다.
  // 스크롤바는 클라이언트 내부에 D2D 로 직접 그리므로(비클라이언트 아님) 가로 바가 표시 중이면
  // 그 예약 높이를 직접 차감한다. SetTopLine 클램프·SizeOrFontChanged·UpdateScrollBars 가
  // 모두 이 헬퍼를 쓰므로 마지막 줄이 가로 바 위로 항상 완전히 올라온다.
  // 룰러 표시 시 한 줄을 빼는 규칙은 기존과 동일.

  { 주의: 아래 <c>ClientHeight</c> 는 <c>GetClientRect</c>→<c>Handle</c> 로 <b>창을 만든다</b>.
    <c>SetText</c>→<c>TopLine := 1</c>→<c>SetTopLine</c> 이 이 헬퍼를 부르므로, Parent 를
    붙이기 전에 텍스트를 넣으면 <c>EInvalidOperation: Control has no parent window</c> 로
    죽는다 — 실측 2026-09-10: 갤러리의 SC Editor 데모가 이것 때문에 열리지 않았다
    (데모 프레임은 부모 없이 만들어진 뒤 나중에 붙는다).
    창이 없으면 높이를 잴 수 없으니 0 을 돌려준다. 호출자는 이미 0 을 「모름」으로 다뤄
    <c>FLineNumbers.VisibleCount</c> 로 되돌아간다(<see cref="SetTopLine"/> 참조). }
  if not HandleAllocated then
  begin
    Exit(0);
  end;

  var LLineHeight := GetLineHeight;
  if LLineHeight <= 0 then
    LLineHeight := 1;

  var LHeight := ClientHeight;
  if FScrollHelper.HorizontalNeeded and not IsScrollAutoHide then
    Dec(LHeight, GetScrollBarSize);

  Result := LHeight div LLineHeight;
  if IsRulerVisible then
    Dec(Result);

  if Result < 0 then
    Result := 0;
end;

function TCustomTextEditor.GetLineIndentLevel(const ALine: Integer): Integer;
var
  LPLine: PChar;
begin
  Result := 0;

  if ALine >= FLines.Count then
    Exit;

  LPLine := PChar(FLines.TextLines[ALine]);

  while (LPLine^ <> TControlCharacters.Null) and (LPLine^ in [TControlCharacters.Tab, TCharacters.Space, TControlCharacters.Substitute]) do
  begin
    if LPLine^ = TControlCharacters.Tab then
    begin
      if FLines.Columns then
      begin
        Inc(Result, FTabs.Width - Result mod FTabs.Width);
      end
      else
      begin
        Inc(Result, FTabs.Width);
      end;
    end
    else
    begin
      Inc(Result);
    end;

    Inc(LPLine);
  end;
end;


function TCustomTextEditor.GetMatchingToken(const AViewPosition: TTextEditorViewPosition;
  var AMatch: TTextEditorMatchingPairMatch): TTextEditorMatchingTokenResult;
var
  LToken: string;
  LOpenDuplicateLength, LCloseDuplicateLength: Integer;

  function IsOpenToken: Boolean;
  begin
    Result := True;

    for var LIndex := 0 to LOpenDuplicateLength - 1 do
    if LToken = PTextEditorMatchingPairToken(FHighlighter.MatchingPairs[FMatchingPair.OpenDuplicate[LIndex]])^.OpenToken then
      Exit;

    Result := False;
  end;

  function IsCloseToken: Boolean;
  begin
    Result := True;

    for var LIndex := 0 to LCloseDuplicateLength - 1 do
    if LToken = PTextEditorMatchingPairToken(FHighlighter.MatchingPairs[FMatchingPair.CloseDuplicate[LIndex]])^.CloseToken then
      Exit;

    Result := False;
  end;

  var
    LLevel: Integer;
    LTextPosition: TTextEditorTextPosition;
    LIsBlockComment: Boolean;
    LTokenType: TTextEditorRangeType;

  function CheckToken: Boolean;
  begin
    with FHighlighter do
    if LIsBlockComment or (TokenType = LTokenType) then
    begin
      GetToken(LToken);
      LToken := LowerCase(LToken);

      if IsCloseToken then
        Dec(LLevel)
      else
      if IsOpenToken then
        Inc(LLevel);

      if LLevel = 0 then
      begin
        GetMatchingToken := trOpenAndCloseTokenFound;
        GetToken(AMatch.CloseToken);

        AMatch.CloseTokenPos.Line := LTextPosition.Line;
        AMatch.CloseTokenPos.Char := TokenPosition + 1;

        Result := True;
      end
      else
      begin
        Next;

        Result := False;
      end;
    end
    else
    begin
      Next;

      Result := False;
    end;
  end;

  var
    LMatchStackID: Integer;

  procedure CheckTokenBack;
  begin
    with FHighlighter do
    begin
      if LIsBlockComment or (TokenType = LTokenType) then
      begin
        GetToken(LToken);
        LToken := LowerCase(LToken);

        if IsOpenToken then
        begin
          Inc(LLevel);
          Inc(LMatchStackID);

          if LMatchStackID >= Length(FMatchingPair.MatchStack) then
            SetLength(FMatchingPair.MatchStack, Length(FMatchingPair.MatchStack) + 32);

          GetToken(FMatchingPair.MatchStack[LMatchStackID].Token);

          FMatchingPair.MatchStack[LMatchStackID].Position.Line := LTextPosition.Line;
          FMatchingPair.MatchStack[LMatchStackID].Position.Char := TokenPosition + 1;
        end
        else
        if IsCloseToken then
        begin
          Dec(LLevel);

          if LMatchStackID >= 0 then
            Dec(LMatchStackID);
        end;
      end;

      Next;
    end;
  end;

  procedure InitializeCurrentLine;
  begin
    if LTextPosition.Line = 0 then
      FHighlighter.ResetRange
    else
      FHighlighter.SetRange(FLines.Ranges[LTextPosition.Line - 1]);

    FHighlighter.SetLine(FLines[LTextPosition.Line]);
  end;

  function CheckComment(const AToken: string; const AComment: string): Boolean; inline;
  var
    LPComment, LPCommentAtCursor: PChar;
  begin
    LPComment := PChar(AComment);
    LPCommentAtCursor := PChar(AToken);

    while (LPComment^ <> TControlCharacters.Null) and (LPCommentAtCursor^ <> TControlCharacters.Null) and (LPCommentAtCursor^ = LPComment^) do
    begin
      Inc(LPComment);
      Inc(LPCommentAtCursor);
    end;

    Result := LPComment^ = TControlCharacters.Null;
  end;

  function IsBlockComment(const AToken: string): Boolean;
  var
    LIndex: Integer;
  begin
    Result := False;

    LIndex := 0;

    while LIndex < Length(FHighlighter.Comments.BlockComments) do
    begin
      if CheckComment(AToken, FHighlighter.Comments.BlockComments[LIndex]) then
        Exit(True);

      if CheckComment(AToken, FHighlighter.Comments.BlockComments[LIndex + 1]) then
        Exit(True);

      Inc(LIndex, 2);
    end;
  end;

var
  LIndex: Integer;
  LCheckOnlyOneLine: Boolean;
  LCount: Integer;
  LOriginalToken: string;
  LMatchingPairToken: TTextEditorMatchingPairToken;
  LTempToken: string;
  LTokenCount: Integer;
  LTokenMatch: PTextEditorMatchingPairToken;
  LDeltaLevel: Integer;
begin
  Result := trNotFound;

  if not FHighlighter.Loaded then
    Exit;

  LTextPosition := ViewToTextPosition(AViewPosition);

  with FHighlighter do
  begin
    InitializeCurrentLine;

    while not EndOfLine and (LTextPosition.Char > TokenPosition + TokenLength) do
      Next;

    if EndOfLine then
      Exit;

    LIndex := 0;
    LCheckOnlyOneLine := False;
    LCount := FHighlighter.MatchingPairs.Count;

    GetToken(LOriginalToken);
    LToken := Vcl.TextEditor.Utils.Trim(LowerCase(LOriginalToken));

    if LToken.IsEmpty then
      Exit;

    LTokenType := TokenType;
    LIsBlockComment := IsBlockComment(LToken);

    if not (LTokenType in [ttReservedWord, ttSymbol]) and not (LIsBlockComment and (LTokenType = ttBlockComment)) then
      Exit;

    while LIndex < LCount do
    begin
      LMatchingPairToken := PTextEditorMatchingPairToken(FHighlighter.MatchingPairs[LIndex])^;

      if (LToken = LMatchingPairToken.OpenToken) and (LToken = LMatchingPairToken.CloseToken) then
      begin
        LCheckOnlyOneLine := True;
        InitializeCurrentLine;
        LTokenCount := 0;

        while not EndOfLine and (LTextPosition.Char > TokenPosition + TokenLength) do
        begin
          GetToken(LTempToken);

          if LOriginalToken = LTempToken then
            Inc(LTokenCount);

          Next;
        end;

        if LTokenCount mod 2 = 0 then
        begin
          Result := trOpenTokenFound;

          AMatch.OpenToken := LOriginalToken;
          AMatch.OpenTokenPos.Line := LTextPosition.Line;
          AMatch.OpenTokenPos.Char := TokenPosition + 1;

          Break;
        end
        else
        begin
          Result := trCloseTokenFound;

          AMatch.CloseToken := LOriginalToken;
          AMatch.CloseTokenPos.Line := LTextPosition.Line;
          AMatch.CloseTokenPos.Char := TokenPosition + 1;

          Break;
        end;
      end
      else
      if LToken = LMatchingPairToken.OpenToken then
      begin
        Result := trOpenTokenFound;

        AMatch.OpenToken := LOriginalToken;
        AMatch.OpenTokenPos.Line := LTextPosition.Line;
        AMatch.OpenTokenPos.Char := TokenPosition + 1;

        Break;
      end
      else
      if LToken = LMatchingPairToken.CloseToken then
      begin
        Result := trCloseTokenFound;

        AMatch.CloseToken := LOriginalToken;
        AMatch.CloseTokenPos.Line := LTextPosition.Line;
        AMatch.CloseTokenPos.Char := TokenPosition + 1;

        Break;
      end;
      Inc(LIndex);
    end;

    if Result = trNotFound then
      Exit;

    LTokenMatch := FHighlighter.MatchingPairs.Items[LIndex];
    AMatch.TokenAttribute := TokenAttribute;

    if LCount > Length(FMatchingPair.OpenDuplicate) then
    begin
      SetLength(FMatchingPair.OpenDuplicate, LCount);
      SetLength(FMatchingPair.CloseDuplicate, LCount);
    end;

    LOpenDuplicateLength := 0;
    LCloseDuplicateLength := 0;

    for LIndex := 0 to LCount - 1 do
    begin
      LMatchingPairToken := PTextEditorMatchingPairToken(FHighlighter.MatchingPairs[LIndex])^;

      if LTokenMatch^.OpenToken = LMatchingPairToken.OpenToken then
      begin
        FMatchingPair.CloseDuplicate[LCloseDuplicateLength] := LIndex;
        Inc(LCloseDuplicateLength);
      end;

      if LTokenMatch^.CloseToken = LMatchingPairToken.CloseToken then
      begin
        FMatchingPair.OpenDuplicate[LOpenDuplicateLength] := LIndex;
        Inc(LOpenDuplicateLength);
      end;
    end;

    if Result = trOpenTokenFound then
    begin
      LLevel := 1;

      Next;

      while True do
      begin
        while not EndOfLine do
        if CheckToken then
          Exit;

        if LCheckOnlyOneLine then
          Break;

        Inc(LTextPosition.Line);

        if LTextPosition.Line > FLines.Count then
          Break;

        InitializeCurrentLine;
      end;
    end
    else
    begin
      if Length(FMatchingPair.MatchStack) < 32 then
        SetLength(FMatchingPair.MatchStack, 32);

      LMatchStackID := -1;
      LLevel := -1;

      InitializeCurrentLine;

      while not EndOfLine and (TokenPosition < AMatch.CloseTokenPos.Char - 1) do
        CheckTokenBack;

      if LMatchStackID > -1 then
      begin
        Result := trCloseAndOpenTokenFound;

        with FMatchingPair.MatchStack[LMatchStackID] do
        begin
          AMatch.OpenToken := Token;
          AMatch.OpenTokenPos := Position;
        end;
      end
      else
      begin
        while LTextPosition.Line > 0 do
        begin
          if LCheckOnlyOneLine then
            Break;

          LDeltaLevel := -LLevel - 1;
          Dec(LTextPosition.Line);

          InitializeCurrentLine;

          LMatchStackID := -1;

          while not EndOfLine do
            CheckTokenBack;

          if LDeltaLevel <= LMatchStackID then
          begin
            Result := trCloseAndOpenTokenFound;

            with FMatchingPair.MatchStack[LMatchStackID - LDeltaLevel] do
            begin
              AMatch.OpenToken := Token;
              AMatch.OpenTokenPos := Position;
            end;

            Exit;
          end;
        end;
      end;
    end;
  end;
end;

function TCustomTextEditor.GetMouseScrollCursors(const AIndex: Integer): HCursor;
begin
  Result := 0;

  if (AIndex >= Low(FMouse.ScrollCursors)) and (AIndex <= High(FMouse.ScrollCursors)) then
    Result := FMouse.ScrollCursors[AIndex];
end;

function TCustomTextEditor.GetMouseScrollCursorIndex: Integer;
var
  LCursorPoint: TPoint;
  LLeftX, LRightX, LTopY, LBottomY: Integer;
begin
  Result := scNone;

  Winapi.Windows.GetCursorPos(LCursorPoint);
  LCursorPoint := ScreenToClient(LCursorPoint);

  { 주의: <b>가운데 단추 스크롤의 죽은 구역은 <u>닻 둘레로 대칭</u>이다.</b> 예전에는 왼쪽·위를
    <c>Indicator.Width/Height</c>(닻 아이콘의 크기)로 잡았는데, 그 아이콘을 D2D 로 옮기면서
    비트맵이 사라져 <b>그 값이 줄곧 0 이었다</b> — 오른쪽·아래만 4 픽셀이고 왼쪽·위는 0 인
    <b>한쪽으로 쏠린 구역</b>이 되어, 닻에서 왼쪽으로 1 픽셀만 움직여도 스크롤이 시작됐다.
    네 방향을 같은 값으로 둔다. }
  LLeftX := FMouse.ScrollingPoint.X - 4;
  LRightX := FMouse.ScrollingPoint.X + 4;
  LTopY := FMouse.ScrollingPoint.Y - 4;
  LBottomY := FMouse.ScrollingPoint.Y + 4;

  if LCursorPoint.Y < LTopY then
  begin
    if LCursorPoint.X < LLeftX then
      Exit(TMouseWheelScrollCursors.NorthWest)
    else
    if (LCursorPoint.X >= LLeftX) and (LCursorPoint.X <= LRightX) then
      Exit(TMouseWheelScrollCursors.North)
    else
      Exit(TMouseWheelScrollCursors.NorthEast);
  end;

  if LCursorPoint.Y > LBottomY then
  begin
    if LCursorPoint.X < LLeftX then
      Exit(TMouseWheelScrollCursors.SouthWest)
    else
    if (LCursorPoint.X >= LLeftX) and (LCursorPoint.X <= LRightX) then
      Exit(TMouseWheelScrollCursors.South)
    else
      Exit(TMouseWheelScrollCursors.SouthEast);
  end;

  if LCursorPoint.X < LLeftX then
    Exit(TMouseWheelScrollCursors.West);

  if LCursorPoint.X > LRightX then
    Exit(TMouseWheelScrollCursors.East);
end;

function TCustomTextEditor.GetScrollPageWidth: Integer;
begin
  Result := Max(ClientRect.Right - FLeftMargin.GetWidth - FCodeFolding.GetWidth - 2 - FMinimap.GetWidth - FSearch.Map.GetWidth, 0);

  // 세로 스크롤바가 공간을 예약 중이면(= 필요 and auto-hide 아님) 텍스트 페이지 폭에서 제외한다.
  // auto-hide(기본)면 오버레이라 예약 0 — 포커스/호버 전환에도 폭이 리플로우되지 않는다.
  if FScrollHelper.VerticalNeeded and not IsScrollAutoHide then
    Result := Max(Result - GetScrollBarSize, 0);
end;

function TCustomTextEditor.TextAreaRight: Integer;
begin
  Result := ClientWidth - FMinimap.GetWidth - FSearch.Map.GetWidth;

  { 예약 중인 세로 바만 뺀다 — 오버레이(auto-hide)는 자리를 차지하지 않으므로 그대로 둔다
    (GetScrollPageWidth 와 같은 판정). }
  if FScrollHelper.VerticalNeeded and not IsScrollAutoHide then
  begin
    Dec(Result, GetScrollBarSize);
  end;

  Result := Max(Result, FLeftMarginWidth);
end;

function TCustomTextEditor.TextAreaBottom: Integer;
begin
  Result := ClientHeight;

  if FScrollHelper.HorizontalNeeded and not IsScrollAutoHide then
  begin
    Dec(Result, GetScrollBarSize);
  end;

  Result := Max(Result, 0);
end;

function TCustomTextEditor.GetSelectionAvailable: Boolean;
begin
  Result := FSelection.Visible and ((FPosition.SelectionStart.Char <> FPosition.SelectionEnd.Char) or
    ((FPosition.SelectionStart.Line <> FPosition.SelectionEnd.Line) and (FSelection.ActiveMode <> smColumn)));
end;

procedure TCustomTextEditor.SwapInt(var ALeft: Integer; var ARight: Integer);
var
  LTemp: Integer;
begin
  LTemp := ARight;

  ARight := ALeft;
  ALeft := LTemp;
end;

function TCustomTextEditor.GetSelectedText: string;

  function CopyPadded(const AValue: string; const AIndex: Integer; const ACount: Integer): string;
  var
    LSourceLength, LDestinationLength: Integer;
    LPResult: PChar;
  begin
    LSourceLength := AValue.Length;
    LDestinationLength := AIndex + ACount;

    if LSourceLength >= LDestinationLength then
      Result := Copy(AValue, AIndex, ACount)
    else
    begin
      SetLength(Result, LDestinationLength);

      LPResult := PChar(Result);

      StrCopy(LPResult, PChar(Copy(AValue, AIndex, ACount)));

      Inc(LPResult, AValue.Length);

      for var LIndex := 0 to LDestinationLength - LSourceLength - 1 do
        LPResult[LIndex] := TCharacters.Space;
    end;
  end;

  procedure CopyAndForward(const AValue: string; AIndex: Integer; const ACount: Integer; var APResult: PChar);
  var
    LSourceLength: Integer;
    LPSource: PChar;
    LDestinationLength: Integer;
  begin
    LSourceLength := AValue.Length;

    if (AIndex <= LSourceLength) and (ACount > 0) then
    begin
      Dec(AIndex);

      LPSource := PChar(AValue) + AIndex;
      LDestinationLength := Min(LSourceLength - AIndex, ACount);

      Move(LPSource^, APResult^, LDestinationLength * SizeOf(Char));
      Inc(APResult, LDestinationLength);
      APResult^ := TControlCharacters.Null;
    end;
  end;

  function CopyPaddedAndForward(const AValue: string; const AIndex: Integer; const ACount: Integer; var APResult: PChar): Integer;
  var
    LPResult: PChar;
    LLength: Integer;
  begin
    Result := 0;

    LPResult := APResult;

    CopyAndForward(AValue, AIndex, ACount, APResult);

    LLength := ACount - (APResult - LPResult);

    if not (eoTrimTrailingSpaces in Options) and (APResult - LPResult > 0) then
    begin
      for var LIndex := 0 to LLength - 1 do
        APResult[LIndex] := TCharacters.Space;

      Inc(APResult, LLength);
    end
    else
      Result := LLength;
  end;

  function DoGetSelectedText: string;
  var
    LColumnFrom, LFirstLine, LColumnTo, LLastLine: Integer;
    LTotalLength: Integer;
    LItem: TTextEditorStringRecord;
    LPResult: PChar;
    LLeftCharPosition, LRightCharPosition: Integer;
    LLineText: string;
    LTextPosition: TTextEditorTextPosition;
    LViewPosition: TTextEditorViewPosition;
    LTrimCount: Integer;
  begin
    LColumnFrom := SelectionStartPosition.Char;
    LFirstLine := SelectionStartPosition.Line;
    LColumnTo := SelectionEndPosition.Char;
    LLastLine := SelectionEndPosition.Line;

    case FSelection.ActiveMode of
      smNormal:
        begin
          if LFirstLine = LLastLine then
            Result := Copy(FLines[LFirstLine], LColumnFrom, LColumnTo - LColumnFrom)
          else
          begin
            LTotalLength := Max(0, FLines[LFirstLine].Length - LColumnFrom + 1);

            Inc(LTotalLength, FLines.LineBreakLength(LFirstLine));

            for var LLine := LFirstLine + 1 to LLastLine - 1 do
            begin
              LItem := FLines.Items^[LLine];

              Inc(LTotalLength, LItem.TextLine.Length);

              if not (sfEmptyLine in LItem.Flags) then
                Inc(LTotalLength, FLines.LineBreakLength(LLine));
            end;

            Inc(LTotalLength, LColumnTo - 1);

            SetLength(Result, LTotalLength);

            LPResult := PChar(Result);

            CopyAndForward(FLines[LFirstLine], LColumnFrom, LTotalLength, LPResult);
            CopyAndForward(FLines.GetLineBreak(LFirstLine), 1, LTotalLength, LPResult);

            for var LLine := LFirstLine + 1 to LLastLine - 1 do
            begin
              LItem := FLines.Items^[LLine];

              CopyAndForward(LItem.TextLine, 1, LTotalLength, LPResult);

              if not (sfEmptyLine in LItem.Flags) then
                CopyAndForward(FLines.GetLineBreak(LLine), 1, LTotalLength, LPResult);
            end;

            CopyAndForward(FLines[LLastLine], 1, LColumnTo - 1, LPResult);
          end;
        end;
      smColumn:
        begin
          with TextToViewPosition(SelectionStartPosition) do
          begin
            LFirstLine := Row;
            LColumnFrom := Column;
          end;

          with TextToViewPosition(SelectionEndPosition) do
          begin
            LLastLine := Row;
            LColumnTo := Column;
          end;

          if LColumnFrom > LColumnTo then
            SwapInt(LColumnFrom, LColumnTo);

          LTotalLength := ((LColumnTo - LColumnFrom) + FLines.DefaultLineBreak.Length) * (LLastLine - LFirstLine + 1);

          SetLength(Result, LTotalLength);

          LPResult := PChar(Result);

          LTotalLength := 0;

          for var LRow := LFirstLine to LLastLine do
          begin
            LViewPosition.Row := LRow;
            LViewPosition.Column := LColumnFrom;
            LTextPosition := ViewToTextPosition(LViewPosition);

            LLeftCharPosition := LTextPosition.Char;

            LLineText := FLines.TextLines[LTextPosition.Line];

            LViewPosition.Column := LColumnTo;
            LRightCharPosition := ViewToTextPosition(LViewPosition).Char;

            LTrimCount := CopyPaddedAndForward(LLineText, LLeftCharPosition, LRightCharPosition - LLeftCharPosition, LPResult);

            LTotalLength := LTotalLength + (LRightCharPosition - LLeftCharPosition) - LTrimCount + FLines.LineBreakLength(LTextPosition.Line);

            CopyAndForward(FLines.GetLineBreak(LTextPosition.Line), 1, LTotalLength, LPResult);
          end;

          SetLength(Result, Max(LTotalLength, 0));
        end;
    end;
  end;

begin
  Result := '';

  if GetSelectionAvailable then
    Result := DoGetSelectedText;
end;

function TCustomTextEditor.GetSelectionStartPosition: TTextEditorTextPosition;
var
  LLineLength: Integer;
begin
  if (FPosition.SelectionEnd.Line < FPosition.SelectionStart.Line) or
    ((FPosition.SelectionEnd.Line = FPosition.SelectionStart.Line) and
     (FPosition.SelectionEnd.Char < FPosition.SelectionStart.Char)) then
  begin
    Result := FPosition.SelectionEnd;
  end
  else
  begin
    Result := FPosition.SelectionStart;
  end;

  if FSelection.Mode = smNormal then
  begin
    LLineLength := FLines[Result.Line].Length;

    if Result.Char > LLineLength then
      Result.Char := LLineLength + 1;
  end;
end;

function TCustomTextEditor.GetSelectionEndPosition: TTextEditorTextPosition;
var
  LLineLength: Integer;
begin
  if (FPosition.SelectionEnd.Line < FPosition.SelectionStart.Line) or
    ((FPosition.SelectionEnd.Line = FPosition.SelectionStart.Line) and
     (FPosition.SelectionEnd.Char < FPosition.SelectionStart.Char)) then
  begin
    Result := FPosition.SelectionStart;
  end
  else
  begin
    Result := FPosition.SelectionEnd;
  end;

  if FSelection.Mode = smNormal then
  begin
    LLineLength := FLines[Result.Line].Length;

    if Result.Char > LLineLength then
      Result.Char := LLineLength + 1;
  end;
end;

function TCustomTextEditor.IsRulerVisible: Boolean;
begin
  Result := FRuler.Visible and not FSimpleMode;
end;

function TCustomTextEditor.IsScrollAutoHide: Boolean;
begin
  // 스크롤바 자동 숨김 — 켜져 있으면 포커스 보유 또는 트랙 영역 호버(또는 썸 드래그) 시에만 그린다.
  Result := soAutoHide in FScroll.Options;
end;

// SC: 비교 화면 — 뷰 존 변경은 막대 갱신을 다음 그리기로 미룬다. 그 사이 넘침을 물으면 옛 폭·옛 세로 막대로
//   잰 값이 나가므로 미뤄 둔 갱신부터 치른다(RowLayout 이 배치를 늦게 짓는 것과 같은 꼴).
function TCustomTextEditor.GetHasHorizontalOverflow: Boolean;
begin
  if FScrollBarsPending then
  begin
    UpdateScrollBars;
  end;

  Result := FHorizontalOverflow;
end;

// SC: 비교 화면
procedure TCustomTextEditor.SetReserveHorizontalScrollBar(const AValue: Boolean);
begin
  if FReserveHorizontalScrollBar = AValue then
  begin
    Exit;
  end;

  FReserveHorizontalScrollBar := AValue;
  // 예약이 바뀌면 글 영역 높이·최대 세로 위치가 바뀐다 — UpdateScrollBars 가 배치 재구축과 위치 자르기까지 한다.
  UpdateScrollBars;
  Invalidate;
end;

const
  CEDITOR_TOP_MARGIN = 4;  // 텍스트 영역 상단 여백(px) — 첫 줄이 위 가장자리에 붙지 않게. 좌표 3곳에 일관 적용.
  // [SC] 행 배치의 칸 인덱스 — 이 값 아래(음수)는 줄 숨김 범위의 그림 칸이다(HIDDEN_ZONE_BASE - 범위 인덱스).
  HIDDEN_ZONE_BASE = -2;

function TCustomTextEditor.GetRowCountFromPixel(const AY: Integer): Integer;
begin
  var LY := AY - CEDITOR_TOP_MARGIN;
  if IsRulerVisible then
  begin
    Dec(LY, FRuler.Height);
  end;

  // SC: 픽셀 스크롤 — RowLayout 을 먼저 별도 문장으로 확정한다. 델파이는 한 식 안의 평가 순서를
  //   보장하지 않아, 배치가 무효 상태면 재구축(앵커 복원)이 FScrollY·TopLine 을 바꿀 수 있는데
  //   그 뒤에야 읽힐지 앞서 읽힐지 문장만으로는 정할 수 없다.
  var LLayout := RowLayout;
  var LContentY := LY + FScrollY;
  // SC: 픽셀 스크롤 — 주의: 마지막 행 아랫변 아래는 행 수를 넘는 값을 준다(원본 `LY div LineHeight` 의 무경계 성질).
  //   RowAtY 는 끝 너머를 마지막 행으로 자르는데, 그러면 MouseDown 의 DownPastEnd 가 늘 거짓이 되어 문서 끝
  //   빈 자리를 눌러도 마지막 줄이 잡힌다(LumiMD 사용자 신고 2026-09-14 로 막은 동작). 자르기는 GetSelectedRow 만.
  var LEndY := LLayout.RowTop(LLayout.RowCount);
  if (LLayout.RowCount > 0) and (LContentY >= LEndY) then
  begin
    Result := LLayout.RowCount + (LContentY - LEndY) div LLayout.LineHeight - (TopLine - 1);
    Exit;
  end;

  // SC: 픽셀 스크롤 — 배치 층의 역변환. 뷰 존 칸 위는 그 칸이 붙은(아래) 줄로 간다.
  Result := LLayout.RowAtY(LContentY) - (TopLine - 1);
end;

function TCustomTextEditor.GetSelectedRow(const AY: Integer): Integer;
begin
  // SC: 픽셀 스크롤 — 배치를 다시 지을 수 있는 호출을 먼저 끝내고 TopLine 을 읽는다(평가 순서 미보장).
  var LRowOffset := GetRowCountFromPixel(AY);
  Result := Max(1, Min(TopLine + LRowOffset, FLineNumbers.Count));
end;

// SC: 픽셀 스크롤 — 배치를 다시 지을 수 있는 호출을 먼저 끝내고 TopLine 을 읽는다(평가 순서 미보장).
function TCustomTextEditor.IsPastEndOfFileY(const AY: Integer): Boolean;
begin
  var LRowOffset := GetRowCountFromPixel(AY);
  Result := TopLine + LRowOffset > FLineNumbers.Count;
end;

function TCustomTextEditor.IsPointOnTextRow(const X, Y: Integer; out AOnText: Boolean): Boolean;
begin
  AOnText := False;
  Result := False;

  if (FLines.Count = 0) or (X < FLeftMarginWidth) or (X >= TextAreaRight) or IsPastEndOfFileY(Y) then
  begin
    Exit;
  end;

  var LView := PixelsToViewPosition(X, Y);

  if (LView.Row < 1) or (LView.Row > FLineNumbers.Count) then
  begin
    Exit;
  end;

  { 칩 띠는 줄 위가 아니다 — 행 변환은 띠를 이웃 줄로 넘겨 버리므로 그 줄의 글자 세로 범위와 견준다. }
  var LLayout := RowLayout;
  var LTop := RowPaintY(LLayout, LView.Row - 1);

  if (Y < LTop) or (Y >= LTop + LineHeight) then
  begin
    Exit;
  end;

  Result := True;

  if FWordWrap.Active then
  begin
    AOnText := True;
    Exit;
  end;

  var LLineText := FLines.ExpandedStrings[ViewToTextPosition(LView).Line];
  var LEndView := LView;
  LEndView.Column := LLineText.Length + 1;
  AOnText := X < ViewPositionToPixels(LEndView, LLineText).X;
end;

function TCustomTextEditor.GetSelectionStart: Integer;
begin
  Result := TextPositionToCharIndex(SelectionStartPosition);
end;

function TCustomTextEditor.GetText: string;
begin
  if csDestroying in ComponentState then
  begin
    Result := '';
  end
  else
  begin
    Result := FLines.Text;
  end;
end;

function TCustomTextEditor.GetTextBetween(const ATextBeginPosition: TTextEditorTextPosition; const ATextEndPosition: TTextEditorTextPosition): string;
var
  LSelectionMode: TTextEditorSelectionMode;
begin
  LSelectionMode := FSelection.Mode;

  FSelection.Mode := smNormal;
  FPosition.SelectionStart := ATextBeginPosition;
  FPosition.SelectionEnd := ATextEndPosition;

  Result := SelectedText;

  FSelection.Mode := LSelectionMode;
end;

function TCustomTextEditor.WordWrapWidth: Integer;
begin
  case FWordWrap.Width of
    wwwPage:
      Result := FScrollHelper.PageWidth;
    wwwRightMargin:
      Result := FRightMargin.Position * FPaintHelper.CharWidth;
  else
    Result := 0;
  end;
end;

function TCustomTextEditor.GetTokenCharCount(const AToken: string; const ACharsBefore: Integer): Integer;
var
  LPToken: PChar;
begin
  LPToken := PChar(AToken);

  if LPToken^ = TControlCharacters.Tab then
  begin
    if FLines.Columns then
    begin
      Result := FTabs.Width - ACharsBefore mod FTabs.Width;
    end
    else
    begin
      Result := FTabs.Width;
    end;
  end
  else
  begin
    Result := AToken.Length;
  end;
end;

function TCustomTextEditor.ConcealSpanAt(const AChar: Integer): Integer;
begin
  Result := -1;

  for var LI := 0 to High(FConcealSpans) do
  begin
    { 범위는 시작 자리 오름차순이므로, 시작을 지나쳤으면 더 볼 것이 없다. }
    if FConcealSpans[LI].Start > AChar then
    begin
      Exit;
    end;

    if AChar < FConcealSpans[LI].Start + FConcealSpans[LI].Length then
    begin
      Exit(LI);
    end;
  end;
end;

{ [SC] 줄당 구간이 수십 개 이하라 삽입 정렬로 충분하다 — 제네릭 정렬을 들이려고 uses 를 늘리지 않는다.
  주의: 정렬이 필요한 까닭: ConcealSpanAt 이 시작 자리 오름차순을 믿고 일찍 끝낸다. }
class procedure TCustomTextEditor.SortConcealSpans(var ASpans: TTextEditorConcealSpans);
begin
  for var LI := 1 to High(ASpans) do
  begin
    var LItem := ASpans[LI];
    var LJ := LI - 1;

    while (LJ >= 0) and (ASpans[LJ].Start > LItem.Start) do
    begin
      ASpans[LJ + 1] := ASpans[LJ];
      Dec(LJ);
    end;

    ASpans[LJ + 1] := LItem;
  end;
end;

procedure TCustomTextEditor.ConcealChanged;
begin
  FConcealCacheLine := -1;
  FConcealCacheText := '';
  FConcealCacheSpans := nil;

  // [SC] WrapConcealed — 끊는 자리가 감춤 답에 달렸다. 다음 그리기에서 한 번에 다시 나눈다(답이 그대로인 줄은 지문이 같아
  //   잰 결과를 다시 쓴다). 곧바로 짓지 않는 까닭: 호스트가 그림을 다 구울 때마다 부르므로 여러 번이 한 번으로 모인다.
  if FWrapConcealed and FWordWrap.Active then
  begin
    FLineNumbers.ResetCache := True;
  end;

  Invalidate;
end;

// [SC] 가변 행 높이 — 배율 하나를 묻고 자른다. 걸린 훅이 없으면 1.
function TCustomTextEditor.QueryLineScale(const ALine: Integer): Single;
begin
  Result := 1;

  if not Assigned(FEvents.OnLineScale) or (ALine < 0) or (ALine >= FLines.Count) then
  begin
    Exit;
  end;

  FEvents.OnLineScale(Self, ALine, FLines[ALine], Result);
  Result := EnsureRange(Result, 0.5, 4);
end;

// [SC] 가변 행 높이 — 모든 줄을 다시 묻는다. 모두 1 이면 배열을 비워 균일 행 경로로 돌아간다. 달라졌으면 True.
function TCustomTextEditor.RefreshLineScales: Boolean;
begin
  var LScales: TArray<Single> := nil;

  if Assigned(FEvents.OnLineScale) then
  begin
    for var LLine := 0 to FLines.Count - 1 do
    begin
      var LScale := QueryLineScale(LLine);

      if (LScale <> 1) and (Length(LScales) = 0) then
      begin
        SetLength(LScales, FLines.Count);
        for var LPrev := 0 to LLine - 1 do
        begin
          LScales[LPrev] := 1;
        end;

      end;

      if Length(LScales) > 0 then
      begin
        LScales[LLine] := LScale;
      end;

    end;

  end;

  Result := (Length(LScales) <> Length(FLineScales)) or ((Length(LScales) > 0) and
    not CompareMem(Pointer(LScales), Pointer(FLineScales), Length(LScales) * SizeOf(Single)));
  FLineScales := LScales;
end;

function TCustomTextEditor.LineInsetPx(const ALine: Integer): Integer;
begin
  Result := 0;

  if not Assigned(FEvents.OnLineInset) or (ALine < 0) or (ALine >= FLines.Count) then
  begin
    Exit;
  end;

  FEvents.OnLineInset(Self, ALine, Result);
  Result := Max(Result, 0);
end;

function TCustomTextEditor.LineScale(const ALine: Integer): Single;
begin
  if (Length(FLineScales) = 0) or (Length(FLineScales) <> FLines.Count) or (ALine < 0) or
    (ALine >= Length(FLineScales)) then
  begin
    Exit(1);
  end;

  Result := FLineScales[ALine];
end;

procedure TCustomTextEditor.LineScalesChanged;
begin
  if not RefreshLineScales then
  begin
    Exit;
  end;

  // 줄 바꿈이 켜져 있으면 큰 줄은 폭이 달라 끊는 자리가 바뀐다 — 표부터 다시 짓는다.
  if FWordWrap.Active then
  begin
    FLineNumbers.ResetCache := True;
  end;

  InvalidateRowLayout;
  FScrollBarsPending := True;

  // 배율을 모두 뗀 경우는 UpdateCaret 이 더는 높이를 보지 않으므로 여기서 캐럿을 다시 만든다.
  if HandleAllocated then
  begin
    ResetCaret;
  end;

  Invalidate;
end;

// [SC] 가변 행 높이 — 글자 상자만 키우고 줄 간격은 그대로 둔다. 그래야 글자 윗변(LY + 간격/2)이 보통 행과 같은 식이다.
function TCustomTextEditor.ScaledRowHeight(const AScale: Single): Integer;
begin
  if AScale = 1 then
  begin
    Exit(GetLineHeight);
  end;

  Result := Max(Round(FPaintHelper.CharHeight * AScale) + FLineSpacing, 1);
end;

procedure TCustomTextEditor.SetOnLineScale(const AValue: TTextEditorLineScaleEvent);
begin
  FEvents.OnLineScale := AValue;
  LineScalesChanged;
end;

// [SC] 가변 행 높이 — 캐럿이 선 행의 높이. 배율이 없으면 줄 높이 그대로다(기본 경로 무변경).
function TCustomTextEditor.CaretRowHeight: Integer;
begin
  if Length(FLineScales) = 0 then
  begin
    Exit(GetLineHeight);
  end;

  Result := RowLayout.RowHeight(FViewPosition.Row - 1);
end;

// [SC] 가변 행 높이 — 줄 바꿈 측정 캐시의 열쇠. 같은 글이라도 배율이 다르면 끊는 자리가 다르다
//   (밑줄식 제목은 다음 줄에 달렸고, 울타리 안의 # 은 제목이 아니다 — 줄 글만으로 정해지지 않는다).
function TCustomTextEditor.WrapMeasureCacheKey(const ALine: Integer; const AText: string): string;
begin
  var LScale := LineScale(ALine);
  // [SC] WrapConcealed — 같은 글이라도 감춤 답(펼친 줄·그림 폭)이 다르면 나눈 결과가 다르다.
  var LConceal := WrapConcealKey(ALine, AText);

  if (LScale = 1) and (LConceal = '') then
  begin
    Exit(AText);
  end;

  Result := #1 + IntToStr(Round(LScale * 1000)) + #2 + LConceal + #0 + AText;
end;

{ [SC] WrapConcealed — 그 줄의 감춤 답을 글로. 꺼져 있거나 감출 것이 없으면 빈 글.
  주의: 그리기 도중에 불려도 그쪽 감춤 상태를 건드리지 않게 되돌려 놓는다. }
function TCustomTextEditor.WrapConcealKey(const ALine: Integer; const AText: string): string;
begin
  Result := '';

  if not FWrapConcealed or (not Assigned(FEvents.OnConceal) and not Assigned(FEvents.OnConcealEx)) then
  begin
    Exit;
  end;

  var LSavedLine := FConcealLine;
  var LSavedSpans := FConcealSpans;
  Inc(FWrapConcealQuery);
  try
    if not BeginConceal(ALine, AText) then
    begin
      Exit;
    end;

    var LBuilder := TStringBuilder.Create;
    try
      for var LSpan in FConcealSpans do
      begin
        LBuilder.Append(LSpan.Start).Append(':').Append(LSpan.Length).Append(':').Append(LSpan.Replacement);

        if Assigned(LSpan.InlineObject) then
        begin
          LBuilder.Append(':#').Append(LSpan.InlineObject.Width96);
        end;

        LBuilder.Append(#3);
      end;

      Result := LBuilder.ToString;
    finally
      LBuilder.Free;
    end;
  finally
    EndConceal;
    FConcealLine := LSavedLine;
    FConcealSpans := LSavedSpans;
    Dec(FWrapConcealQuery);
  end;
end;

procedure TCustomTextEditor.SetWrapConcealed(const AValue: Boolean);
begin
  if FWrapConcealed = AValue then
  begin
    Exit;
  end;

  FWrapConcealed := AValue;

  // 끄는 쪽도 다시 나눠야 한다 — ConcealChanged 는 켜져 있을 때만 나누기를 다시 세운다.
  if FWordWrap.Active then
  begin
    FLineNumbers.ResetCache := True;
  end;

  ConcealChanged;
end;

// [SC] 실시간 미리보기 — 글리프의 좌우 끝을 캐럿 X 와 같은 길(ViewPositionToPixels)로 잰다. 그리기와 갈리면 누른 자리와 토글이 어긋난다.
function TCustomTextEditor.ConcealReplacementAt(const X, Y: Integer; out ALine: Integer;
  out ASpan: TTextEditorConcealSpan): Boolean;
begin
  Result := False;
  ALine := -1;
  ASpan := Default(TTextEditorConcealSpan);

  if not Assigned(FEvents.OnConcealEx) then
  begin
    Exit;
  end;

  var LPos := PixelsToTextPosition(X, Y);

  if (LPos.Line < 0) or (LPos.Line >= FLines.Count) then
  begin
    Exit;
  end;

  var LSpans: TTextEditorConcealSpans := nil;

  if BeginConceal(LPos.Line, FLines[LPos.Line]) then
  begin
    try
      LSpans := Copy(FConcealSpans);
    finally
      EndConceal;
    end;
  end;

  for var LSpan in LSpans do
  begin
    if LSpan.Replacement = '' then
    begin
      Continue;
    end;

    var LLeftView := TextToViewPosition(GetPosition(LSpan.Start, LPos.Line));
    var LLeft := ViewPositionToPixels(LLeftView);
    var LRight := ViewPositionToPixels(TextToViewPosition(GetPosition(LSpan.Start + 1, LPos.Line)));
    var LRowHeight := RowLayout.RowHeight(LLeftView.Row - 1);

    if (Y >= LLeft.Y) and (Y < LLeft.Y + LRowHeight) and (X >= LLeft.X) and (X < LRight.X) then
    begin
      ALine := LPos.Line;
      ASpan := LSpan;

      Exit(True);
    end;
  end;
end;

{ [SC] 선택이 걸친 줄의 범위(0-base, 양끝 포함). 선택이 없거나 crCaretLine 이면 캐럿 줄 하나.
  선택 끝이 다음 줄 첫 칸이면 그 줄은 고른 글이 없으므로 넣지 않는다.
  주의: 캐럿 줄은 여기 섞지 않는다 — 코드로 선택을 세우면 캐럿이 선택 밖에 남을 수 있는데, 둘을 한 범위로
    합치면 그 사이의 고르지도 않은 줄까지 펼쳐진다. 캐럿 줄은 IsConcealRevealedLine 이 따로 본다. }
procedure TCustomTextEditor.GetConcealRevealRange(out AFrom, ATo: Integer);
begin
  AFrom := FPosition.Text.Line;
  ATo := AFrom;

  if not (FConcealReveal in [crSelectionLines, crHost]) or not GetSelectionAvailable then
  begin
    Exit;
  end;

  var LStart := GetSelectionStartPosition;
  var LEnd := GetSelectionEndPosition;
  var LEndLine := LEnd.Line;

  if (LEnd.Char = 1) and (LEndLine > LStart.Line) then
  begin
    Dec(LEndLine);
  end;

  AFrom := LStart.Line;
  ATo := LEndLine;
end;

function TCustomTextEditor.IsConcealRevealedLine(const ALine: Integer): Boolean;
begin
  if ALine = FPosition.Text.Line then
  begin
    Exit(True);
  end;

  var LFrom: Integer;
  var LTo: Integer;
  GetConcealRevealRange(LFrom, LTo);
  Result := (ALine >= LFrom) and (ALine <= LTo);
end;

{ [SC] 펼침 범위가 바뀌면 다시 그린다 — 옛 줄은 다시 감추고 새 줄은 펼쳐야 한다. 활성 줄 강조를 끈
  편집기에서는 캐럿 이동이 그 두 줄을 다시 그린다는 보장이 없다. }
procedure TCustomTextEditor.InvalidateConcealReveal;
begin
  if not Assigned(FEvents.OnConceal) and not Assigned(FEvents.OnConcealEx) then
  begin
    Exit;
  end;

  var LFrom: Integer;
  var LTo: Integer;
  GetConcealRevealRange(LFrom, LTo);
  var LCaretLine := FPosition.Text.Line;

  { [SC] crHost 면 줄 안의 움직임도 본다 — 캐럿이 굵게 하나를 벗어나기만 해도 그 표기를 다시 감춰야 한다.
    줄 단위 갈래는 줄이 바뀔 때만 다시 그린다(캐럿 칸은 늘 -1 로 둔다). }
  var LCaretChar := -1;
  var LSelStart := Default(TTextEditorTextPosition);
  var LSelEnd := Default(TTextEditorTextPosition);

  if FConcealReveal = crHost then
  begin
    LCaretChar := FPosition.Text.Char;

    if GetSelectionAvailable then
    begin
      LSelStart := GetSelectionStartPosition;
      LSelEnd := GetSelectionEndPosition;
    end;
  end;

  if (LFrom = FConcealRevealFrom) and (LTo = FConcealRevealTo) and (LCaretLine = FConcealRevealCaret) and
    (LCaretChar = FConcealRevealCaretChar) and (LSelStart.Line = FConcealRevealSelStart.Line) and
    (LSelStart.Char = FConcealRevealSelStart.Char) and (LSelEnd.Line = FConcealRevealSelEnd.Line) and
    (LSelEnd.Char = FConcealRevealSelEnd.Char) then
  begin
    Exit;
  end;

  // [SC] WrapConcealed — 펼친 줄은 원문 폭, 다시 감춘 줄은 감춘 폭으로 나뉜다. 옛 펼침과 새 펼침의 줄을 다시 나눈다.
  //   주의: 줄 하나씩이라 싸다(RewrapLines 는 1부터 센다). 줄 수가 바뀐 편집 직후라 표가 맞지 않으면 그쪽이 알아서 미룬다.
  if FWrapConcealed and FWordWrap.Active then
  begin
    if (FConcealRevealFrom >= 0) and (FConcealRevealTo >= FConcealRevealFrom) then
    begin
      RewrapLines(FConcealRevealFrom + 1, FConcealRevealTo + 1);
    end;

    if FConcealRevealCaret >= 0 then
    begin
      RewrapLines(FConcealRevealCaret + 1, FConcealRevealCaret + 1);
    end;

    if (LFrom >= 0) and (LTo >= LFrom) then
    begin
      RewrapLines(LFrom + 1, LTo + 1);
    end;

    if LCaretLine >= 0 then
    begin
      RewrapLines(LCaretLine + 1, LCaretLine + 1);
    end;
  end;

  FConcealRevealFrom := LFrom;
  FConcealRevealTo := LTo;
  FConcealRevealCaret := LCaretLine;
  FConcealRevealCaretChar := LCaretChar;
  FConcealRevealSelStart := LSelStart;
  FConcealRevealSelEnd := LSelEnd;
  Invalidate;
end;

procedure TCustomTextEditor.SetConcealReveal(const AValue: TTextEditorConcealReveal);
begin
  if FConcealReveal = AValue then
  begin
    Exit;
  end;

  FConcealReveal := AValue;
  ConcealChanged;
end;

function TCustomTextEditor.BeginConceal(const ALine: Integer; const ALineText: string): Boolean;
begin
  FConcealLine := -1;
  FConcealSpans := nil;

  Result := False;

  if not Assigned(FEvents.OnConceal) and not Assigned(FEvents.OnConcealEx) then
  begin
    Exit;
  end;

  { 주의: 드러낼 줄은 펼쳐 둔다. 감춘 글자 위에 캐럿이 서면 어디에 있는지 보이지 않고,
    지우기·넣기가 눈에 안 보이는 글자에 걸린다. Vim 의 concealcursor 와 같은 판단이다.
    [SC] 선택이 걸친 줄까지 넓힐지는 ConcealReveal 이 정한다. crHost 면 펼치지 않고 훅이 정한다. }
  var LHostReveal := IsConcealRevealedLine(ALine);

  if LHostReveal and (FConcealReveal <> crHost) then
  begin
    Exit;
  end;

  { 주의: 탭이 있는 줄은 건너뛴다 — 폭 계산이 넘겨받는 ACharsBefore 는 글자 자리가 아니라
    탭을 펼친 <셀 수>라, 탭 뒤부터 감출 자리를 한 칸도 못 맞춘다. }
  if ALineText.Contains(TControlCharacters.Tab) then
  begin
    Exit;
  end;

  var LSpans: TTextEditorConcealSpans;

  if LHostReveal then
  begin
    { [SC] 주의: 캐럿·선택에 달린 답이다 — 줄 글만 열쇠인 캐시에 넣으면 캐럿이 떠난 뒤에도 드러낸 채로 남는다. }
    LSpans := QueryConcealSpans(ALine, ALineText);
  end
  else
  begin
    if (FConcealCacheLine <> ALine) or (FConcealCacheText <> ALineText) then
    begin
      FConcealCacheSpans := QueryConcealSpans(ALine, ALineText);
      FConcealCacheLine := ALine;
      FConcealCacheText := ALineText;
    end;

    LSpans := FConcealCacheSpans;
  end;

  if Length(LSpans) = 0 then
  begin
    Exit;
  end;

  FConcealLine := ALine;
  FConcealSpans := LSpans;

  Result := True;
end;

function TCustomTextEditor.QueryConcealSpans(const ALine: Integer; const ALineText: string): TTextEditorConcealSpans;
begin
  Result := nil;

  if Assigned(FEvents.OnConcealEx) then
  begin
    FEvents.OnConcealEx(Self, ALine, ALineText, Result);
  end
  else
  begin
    { [SC] 옛 이벤트의 범위는 「감추기만」인 구간으로 옮겨 담는다 — 아래 길은 하나만 둔다. }
    var LHidden: TArray<TPoint> := nil;
    FEvents.OnConceal(Self, ALine, ALineText, LHidden);
    SetLength(Result, Length(LHidden));

    for var LI := 0 to High(LHidden) do
    begin
      Result[LI].Start := LHidden[LI].X;
      Result[LI].Length := LHidden[LI].Y;
      Result[LI].Replacement := '';
      Result[LI].Color := TColors.SysNone;
    end;
  end;

  SortConcealSpans(Result);
end;

procedure TCustomTextEditor.EndConceal;
begin
  FConcealLine := -1;
  FConcealSpans := nil;
end;

{ 주의: <b>갈림만 두고 <u>일은 하지 않는다</u></b> — 이 자리는 <c>D2DCharOffsets</c> 가
  <b>글자마다</b> 부르는 뜨거운 자리다. 감추는 계산을 여기 두면 conceal 을 안 쓰는 앱까지
  줄마다 글자 수만큼 그 몫을 낸다. 몸통이 작아야 <c>inline</c> 이 실제로 걸린다. }
function TCustomTextEditor.GetTokenWidth(const AToken: string; const ALength: Integer; const ACharsBefore: Integer; const AMinimap: Boolean = False; const ARTLReading: Boolean = False): Integer;
begin
  if (FConcealLine < 0) or AMinimap then
  begin
    Result := GetTokenWidthRaw(AToken, ALength, ACharsBefore, AMinimap, ARTLReading);
  end
  else
  begin
    Result := GetTokenWidthConcealed(AToken, ALength, ACharsBefore, ARTLReading);
  end;
end;

{ 감춘 글자는 폭 0 이다. 한 글자씩 재서 <보이는 것만> 더한다 — 느리지만 conceal 을
  켠 줄에서만 돌고, 이 하나를 고치면 글리프 오프셋·캐럿·히트테스트·선택이 모두 따라온다. }
function TCustomTextEditor.GetTokenWidthConcealed(const AToken: string; const ALength: Integer; const ACharsBefore: Integer; const ARTLReading: Boolean): Integer;
begin
  Result := 0;

  var LCount := ALength;
  if LCount > AToken.Length then
  begin
    LCount := AToken.Length;
  end;

  for var LI := 1 to LCount do
  begin
    var LChar := ACharsBefore + LI;
    var LSpan := ConcealSpanAt(LChar);

    if LSpan < 0 then
    begin
      Inc(Result, GetTokenWidthRaw(AToken[LI], 1, LChar - 1, False, ARTLReading));

      Continue;
    end;

    // [SC] 대체 구간은 첫 글자 자리가 대체 글(또는 그림 물체)의 폭을 맡고, 나머지 글자는 폭 0 이다.
    if (LChar = FConcealSpans[LSpan].Start) and Assigned(FConcealSpans[LSpan].InlineObject) then
    begin
      Inc(Result, MulDiv(Max(FConcealSpans[LSpan].InlineObject.Width96, 0), CurrentPPI, 96));
    end
    else
    if (LChar = FConcealSpans[LSpan].Start) and (FConcealSpans[LSpan].Replacement <> '') then
    begin
      var LReplacement := FConcealSpans[LSpan].Replacement;
      Inc(Result, GetTokenWidthRaw(LReplacement, LReplacement.Length, LChar - 1, False, ARTLReading));
    end;
  end;
end;

function TCustomTextEditor.GetTokenWidthRaw(const AToken: string; const ALength: Integer; const ACharsBefore: Integer; const AMinimap: Boolean = False; const ARTLReading: Boolean = False): Integer;

  function GetTokenWidth(const AToken: string; const ATokenLength: Integer = -1): Integer;
  var
    LLength: Integer;
    LFormat: Cardinal;
    LRect: TRect;
  begin
    if ATokenLength = -1 then
    begin
      LLength := ALength;
    end
    else
    begin
      LLength := ATokenLength;
    end;

    // 측정 엔진을 렌더 엔진과 일치시킨다 — GDI 로 재고 DirectWrite 로 그리면 한글 등
    // 비ASCII 구간에서 글리프와 캐럿/선택 좌표가 어긋난다(두 엔진의 advance 가 다름).
    // RTL 은 DirectWrite TextWidth 로 표현할 수 없어(DT_RTLREADING 상당 없음) GDI 경로를 유지한다.
    if not ARTLReading and Assigned(FD2DRenderer) and FD2DRenderer.CanMeasure then
    begin
      Result := FD2DRenderer.TextWidth(Copy(AToken, 1, LLength));
      Exit;
    end;

    LFormat := DT_LEFT or DT_CALCRECT or DT_NOCLIP or DT_NOPREFIX or DT_SINGLELINE;

    if ARTLReading then
      LFormat := LFormat or DT_RTLREADING;

    DrawText(FPaintHelper.StockBitmap.Canvas.Handle, AToken, LLength, LRect, LFormat);

    Result := LRect.Width;
  end;

  var
    LChar: Char;
    LToken: string;
    LIsFixedSizeFont: Boolean;
    LCharWidth: Integer;

  function GetControlCharacterWidth: Integer;
  var
    LLength: Integer;
  begin
    LToken := ControlCharacterToName(LChar);

    LLength := LToken.Length;

    if LIsFixedSizeFont or AMinimap then
    begin
      Result := LCharWidth * LLength;
    end
    else
    begin
      Result := GetTokenWidth(LToken, LLength);
    end;
    Result := (Result + 3) * ALength;
  end;

  function IsASCII(const AValue: string): Boolean;
  var
    LPChar: PChar;
  begin
    Result := False;

    LPChar := PChar(AValue);

    while LPChar^ <> TControlCharacters.Null do
    begin
      if Ord(LPChar^) > TCharacters.AnsiCharHigh then
        Exit;

      Inc(LPChar);
    end;

    Result := True;
  end;

  // 모노스페이스 격자 폭(픽셀) — East-Asian-Wide(한글/한자/가나/전각) 문자는 2셀, 그 외는 1셀로 누적.
  // GDI 실측(DT_CALCRECT) 대신 일관된 셀 폭을 반환해 페인트 advance·캐럿·히트테스트가 서로 어긋나지 않게 함.
  function FixedCellWidth: Integer;
  begin
    Result := 0;

    var LCount := ALength;
    if LCount > AToken.Length then
      LCount := AToken.Length;

    for var LI := 1 to LCount do
    begin
      if IsWideChar(AToken[LI]) then
        Inc(Result, LCharWidth * 2)
      else
        Inc(Result, LCharWidth);
    end;
  end;

begin
  Result := 0;

  if AToken.IsEmpty or (ALength = 0) then
    Exit;

  LChar := AToken[1];
  LCharWidth := FPaintHelper.FontStock.CharWidth;
  LIsFixedSizeFont := FPaintHelper.FixedSizeFont and (Ord(LChar) <= TCharacters.AnsiCharHigh);

  if ARTLReading then
  begin
    if IsASCII(AToken) then
    begin
      Result := LCharWidth * ALength;
    end
    else
    begin
      Result := GetTokenWidth(AToken);
    end;
    Exit;
  end;

  case LChar of
    TControlCharacters.NonBreakingSpace:
      if eoShowNonBreakingSpaces in Options then
        Exit(GetControlCharacterWidth);
    TCharacters.Space:
      Exit(LCharWidth * ALength);
    TControlCharacters.Substitute:
      if eoShowNullCharacters in Options then
        Exit(GetControlCharacterWidth);
    TControlCharacters.Tab:
      begin
        if FLines.Columns then
        begin
          Result := FTabs.Width - ACharsBefore mod FTabs.Width;
        end
        else
        begin
          Result := FTabs.Width;
        end;
        Exit(Result * LCharWidth + (ALength - 1) * LCharWidth * FTabs.Width);
      end;
    TControlCharacters.ZeroWidthSpace:
      if eoShowZeroWidthSpaces in Options then
        Exit(GetControlCharacterWidth);
  else
    if (eoShowControlCharacters in Options) and (LChar in TControlCharacters.AsSet) then
      Exit(GetControlCharacterWidth);
  end;

  if AMinimap then
    Exit(LCharWidth * ALength);

  if LIsFixedSizeFont then
    Exit(FixedCellWidth);

  if not FPaintHelper.FixedSizeFont then
    Exit(GetTokenWidth(AToken));

  // 고정폭 폰트 + 비ASCII(한글 등) 시작 토큰 — 전각=2셀로 일관 계산(GDI 실측 대신).
  if IsASCII(AToken) then
  begin
    Result := LCharWidth * ALength;
  end
  else
  begin
    Result := FixedCellWidth;
  end;
end;

procedure TCustomTextEditor.CreateLineNumbersCache(const AReset: Boolean = False);
var
  LCacheLength: Integer;
  LLineNumbersCacheLength: Int64;
  LCurrentLine: Integer;

  // SC: 줄 바꿈 — 랩 행은 RebuildWrapRows 가 표에서 채운다. 여기는 줄 하나 = 행 하나(꺼진 상태)만 남는다.
  //   옛 AddWrappedLineNumberIntoCache(하이라이터 토큰마다 재며 행을 직접 쌓던 것)와 그 배열 키우기는 걷었다.
  procedure AddLineNumberIntoCache;
  begin
    FLineNumbers.Cache[LCacheLength] := LCurrentLine;

    Inc(LCacheLength);
  end;

var
  LCollapsedCodeFolding: array of Boolean;
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
  LCompareMode: Boolean;
  LCompareOffset: Integer;
begin
  if not Assigned(Parent) or FLines.Streaming or FHighlighter.Loading then
    Exit;

  if FLineNumbers.ResetCache or AReset then
  begin
    FLineNumbers.ResetCache := False;
    // [SC] 가변 행 높이 — 줄 번호가 밀렸을 수 있으니 배율도 다시 묻는다. 줄 바꿈 측정(아래)과 행 배치가 이것을 쓴다.
    RefreshLineScales;

    if FCodeFolding.Visible then
    begin
      SetLength(LCollapsedCodeFolding, FLines.Count + 1);

      for var LIndex := 0 to FCodeFoldings.AllRanges.AllCount - 1 do
      begin
        LCodeFoldingRange := FCodeFoldings.AllRanges[LIndex];

        // 보존된 사용자 fold 가 편집 직후 일시적으로 줄 범위를 벗어날 수 있다 — 배열(0..Count) 경계로 클램프
        if Assigned(LCodeFoldingRange) and LCodeFoldingRange.Collapsed then
        for var LLine := Max(LCodeFoldingRange.FromLine + 1, 1) to Min(LCodeFoldingRange.ToLine, FLines.Count) do
          LCollapsedCodeFolding[LLine] := True;
      end;
    end;

    // [SC] 줄 숨김 범위 — 접기 표시 여부와 무관하다. 그림 칸을 놓을지는 접기만 본 상태에서 정한다
    //   (첫 줄이 접힌 범위는 접기 머리 아래에 표가 혼자 남지 않게 칸도 감춘다).
    SetLength(FHiddenActive, Length(FHiddenRanges));
    SetLength(FHiddenZoneShown, Length(FHiddenRanges));
    for var LRange := 0 to High(FHiddenRanges) do
    begin
      FHiddenActive[LRange] := HiddenRangeWanted(LRange);
      FHiddenZoneShown[LRange] := False;
      if not FHiddenActive[LRange] then
      begin
        Continue;
      end;

      if Length(LCollapsedCodeFolding) = 0 then
      begin
        SetLength(LCollapsedCodeFolding, FLines.Count + 1);
      end;

      FHiddenZoneShown[LRange] := not LCollapsedCodeFolding[FHiddenRanges[LRange].FromLine + 1];
    end;

    for var LRange := 0 to High(FHiddenRanges) do
    begin
      if FHiddenActive[LRange] then
      begin
        for var LLine := FHiddenRanges[LRange].FromLine + 1 to FHiddenRanges[LRange].ToLine + 1 do
        begin
          LCollapsedCodeFolding[LLine] := True;
        end;

      end;

    end;

    LCompareMode := lnoCompareMode in FLeftMargin.LineNumbers.Options;

    SetLength(FLineNumbers.Cache, 0);
    SetLength(FWordWrapLine.Length, 0);
    SetLength(FWordWrapLine.ViewLength, 0);
    SetLength(FWordWrapLine.Width, 0);

    if LCompareMode then
      SetLength(FCompareLineNumberOffsetCache, 0);

    LLineNumbersCacheLength := FLines.Count + 1;

    SetLength(FLineNumbers.Cache, LLineNumbersCacheLength);

    if LCompareMode then
      SetLength(FCompareLineNumberOffsetCache, LLineNumbersCacheLength);

    LCurrentLine := 1;
    LCacheLength := 1;
    LCompareOffset := 0;

    for var LIndex := 1 to FLines.Count do
    begin
      // [SC] 접기가 꺼져 있어도 숨김 범위가 있으면 배열이 있다 — 표시 여부가 아니라 배열로 가른다.
      if Length(LCollapsedCodeFolding) > 0 then
      while (LCurrentLine <= FLines.Count) and LCollapsedCodeFolding[LCurrentLine] do { Skip collapsed lines }
        Inc(LCurrentLine);

      if LCurrentLine > FLines.Count then
        Break;

      // SC: 줄 바꿈 — 켜져 있으면 행은 루프 뒤 RebuildWrapRows 가 한 번에 채운다(비교 모드 오프셋은 여기서 그대로 센다).
      if not FWordWrap.Active then
      begin
        AddLineNumberIntoCache;
      end;

      Inc(LCurrentLine);

      if LCompareMode then
      begin
        if sfEmptyLine in FLines.Flags[LIndex - 1] then
          Inc(LCompareOffset);

        FCompareLineNumberOffsetCache[LIndex] := LCompareOffset;
      end;
    end;

    // SC: 줄 바꿈 — 켜져 있으면 표를 짓고 FLineNumbers.Cache·FWordWrapLine.* 를 그 표에서 채운다.
    if FWordWrap.Active then
    begin
      RebuildWrapRows(LCollapsedCodeFolding);
    end
    else
    begin
      // SC: 줄 바꿈 — 켜져 있던 표를 비우면 줄별 행 수가 n → 1 로 바뀐 것이다(끌 때 한 번 알린다).
      if FWrapRows.LineCount > 0 then
      begin
        FWrapChangedPending := True;
      end;

      FWrapRows := Default(TWrapRows);
      FWrapSlots := nil;

      if LCacheLength <> Length(FLineNumbers.Cache) then
      begin
        SetLength(FLineNumbers.Cache, LCacheLength);
      end;

    end;

    if FCodeFolding.Visible then
      SetLength(LCollapsedCodeFolding, 0);

    FLineNumbers.Count := Length(FLineNumbers.Cache) - 1;
    InvalidateRowLayout; // SC: 픽셀 스크롤 — 배치 무효화
    ResyncWrapCaret; // SC: 줄 바꿈
    // SC: 줄 바꿈 — 숨은 편집기에서 끈 경우: 뷰 위치는 옛 랩 좌표다. 토글 때 정해 둔 텍스트 위치에서 다시 세운다
    //   (켠 경우는 바로 위 ResyncWrapCaret 이 같은 일을 한다). 표시를 먼저 내려 아래 변환이 다시 들어와도 한 번만.
    if FWrapCaretResyncPending then
    begin
      FWrapCaretResyncPending := False;
      if not FWordWrap.Active and (FLines.Count > 0) then
      begin
        var LCaretText := FPosition.Text;
        LCaretText.Line := EnsureRange(LCaretText.Line, 0, FLines.Count - 1);
        FViewPosition := TextToViewPosition(LCaretText);
        FCaretAtRowEnd := False;
      end;

    end;

    NotifyWrapChanged; // SC: 줄 바꿈
  end;
end;

// SC: 줄 바꿈 — 파생 캐시를 행 구간 표에서 채우는 유일한 곳. 같은 정보를 두 벌로 따로 고치지 않게 한다.
//   캐시는 1 기반(0 번은 비운다) — 옛 배열을 읽는 곳들이 뷰 행 번호를 그대로 색인으로 쓴다.
procedure TCustomTextEditor.FillWrapRowCaches(const AViewLengths: TArray<Integer>; const AWidths: TArray<Integer>);
begin
  var LRowCount := FWrapRows.RowCount;
  SetLength(FLineNumbers.Cache, LRowCount + 1);
  SetLength(FWordWrapLine.Length, LRowCount + 1);
  SetLength(FWordWrapLine.ViewLength, LRowCount + 1);
  SetLength(FWordWrapLine.Width, LRowCount + 1);
  FLineNumbers.Cache[0] := 0;
  FWordWrapLine.Length[0] := 0;
  FWordWrapLine.ViewLength[0] := 0;
  FWordWrapLine.Width[0] := 0;

  for var LRow := 0 to LRowCount - 1 do
  begin
    var LSegment := FWrapRows.Row(LRow);
    FLineNumbers.Cache[LRow + 1] := LSegment.Line + 1;
    FWordWrapLine.Length[LRow + 1] := LSegment.Length;
    FWordWrapLine.ViewLength[LRow + 1] := AViewLengths[LRow];
    FWordWrapLine.Width[LRow + 1] := AWidths[LRow];
  end;
end;

// SC: 줄 바꿈 — FillWrapRowCaches 와 같은 캐시를 표 재구축의 줄별 기록에서 바로 채운다. 행마다 값을 한 줄로 이어 붙인
//   중간 배열을 만들지 않는다(5만 줄에서 그 배열 둘을 채우는 것만으로 재구축의 한 몫이었다).
procedure TCustomTextEditor.FillWrapRowCachesFromSlots(const AHidden: TArray<Boolean>);
begin
  var LRowCount := FWrapRows.RowCount;
  SetLength(FLineNumbers.Cache, LRowCount + 1);
  SetLength(FWordWrapLine.Length, LRowCount + 1);
  SetLength(FWordWrapLine.ViewLength, LRowCount + 1);
  SetLength(FWordWrapLine.Width, LRowCount + 1);
  FLineNumbers.Cache[0] := 0;
  FWordWrapLine.Length[0] := 0;
  FWordWrapLine.ViewLength[0] := 0;
  FWordWrapLine.Width[0] := 0;

  var LRow := 1;
  for var LLine := 0 to High(FWrapSlots) do
  begin
    if AHidden[LLine] then
    begin
      Continue;
    end;

    var LSlot: PWrapLineSlot := @FWrapSlots[LLine];
    var LWrapCount := Length(LSlot.Measure.Breaks) + 1;
    var LStart := 0;
    for var W := 0 to LWrapCount - 1 do
    begin
      var LEnd := LSlot.Text.Length;
      if W < LWrapCount - 1 then
      begin
        LEnd := LSlot.Measure.Breaks[W];
      end;

      FLineNumbers.Cache[LRow] := LLine + 1;
      FWordWrapLine.Length[LRow] := LEnd - LStart;
      FWordWrapLine.ViewLength[LRow] := LSlot.Measure.ViewLengths[W];
      FWordWrapLine.Width[LRow] := LSlot.Measure.Widths[W];
      LStart := LEnd;
      Inc(LRow);
    end;

  end;
end;

// SC: 줄 바꿈 — 보이는 줄마다 WrapLine 으로 끊김을 구해 행 구간 표를 처음부터 짓는다.
procedure TCustomTextEditor.RebuildWrapRows(const ACollapsed: array of Boolean);
begin
  var LLineCount := FLines.Count;
  var LHidden: TArray<Boolean>;
  SetLength(LHidden, LLineCount);

  var LMaxWidth: Integer;
  var LCanBreak := PrepareWrapMeasure(LMaxWidth);
  // SC: 줄 바꿈 — 못 재고 지은 표는 잴 수 있게 되면(보이게 되면) 버린다(CMVisibleChanged).
  FWrapRowsUnmeasured := not LCanBreak;
  if LCanBreak then
  begin
    FWrapFontKey := WrapFontKey;
  end;

  // SC: 줄 바꿈 — 줄별 재사용. 주의: IME 조합·Enter·붙여넣기·실행 취소는 EndUpdate 로 표 전체를 다시 짓는데, 줄마다
  //   글자 폭을 재면(한글은 글자마다 DirectWrite 측정) 2만 줄에서 한 번에 수십 ms 가 든다. 나눈 결과는 줄 글과
  //   측정 조건만으로 정해지므로 줄 글을 열쇠로 다시 쓴다 — 줄 번호가 밀리는 삽입·삭제에도 그대로 맞는다.
  //   접힌 머리 줄은 요약 글로 한 행이라 넣지도 꺼내지도 않는다.
  var LMeasureKey := Format('%s|%d|%d|%d|%d|%d|%d', [FWrapFontKey, LMaxWidth, Ord(LCanBreak), FTabs.Width,
    Ord(FLines.Columns), FPaintHelper.CharWidth, Ord(FSimpleMode)]);
  if not Assigned(FWrapMeasureCache) then
  begin
    FWrapMeasureCache := TDictionary<string, TWrapLineMeasure>.Create;
  end;

  if LMeasureKey <> FWrapMeasureKey then
  begin
    FWrapMeasureCache.Clear;
    FWrapSlots := nil;
    FWrapMeasureKey := LMeasureKey;
  end;

  // 주의: 줄 하나를 나누거나 붙이는 편집도 표 전체를 다시 짓는다. 줄마다 글을 해시해 사전에서 찾으면 그것만으로 5만 줄에서
  //   한 번에 약 14ms 였다(표본 추적: 사전 조회·해시·레코드 복사가 99%). 지난 표의 줄별 기록과 앞뒤로 같은 줄
  //   (같은 글 인스턴스·같은 배율)은 그 기록을 그대로 쓰고, 사이에 낀 줄만 사전을 거친다.
  var LOldSlotCount := Length(FWrapSlots);
  var LSameLimit := Min(LOldSlotCount, LLineCount);
  var LPrefix := 0;
  while (LPrefix < LSameLimit) and IsSameWrapSlot(FWrapSlots[LPrefix], LPrefix) do
  begin
    Inc(LPrefix);
  end;

  var LSuffix := 0;
  while (LSuffix < LSameLimit - LPrefix) and
    IsSameWrapSlot(FWrapSlots[LOldSlotCount - 1 - LSuffix], LLineCount - 1 - LSuffix) do
  begin
    Inc(LSuffix);
  end;

  SpliceWrapSlots(FWrapSlots, LPrefix, LSuffix, LLineCount);

  var LFoldingVisible := IsCodeFoldingVisible;
  for var LLine := 0 to LLineCount - 1 do
  begin
    // ACollapsed 는 1 기반 줄 번호로 매긴 배열이다(CreateLineNumbersCache 의 것 그대로). 접기가 꺼져 있으면 비어 있다.
    LHidden[LLine] := (LLine + 1 <= High(ACollapsed)) and ACollapsed[LLine + 1];
    var LSlot: PWrapLineSlot := @FWrapSlots[LLine];
    var LKept := (LLine < LPrefix) or (LLine >= LLineCount - LSuffix);
    if not LKept then
    begin
      LSlot.Text := FLines.Items^[LLine].TextLine;
      LSlot.Scale := LineScale(LLine);
      LSlot.Conceal := WrapConcealKey(LLine, LSlot.Text);
      LSlot.Reusable := False;
    end;

    if LHidden[LLine] then
    begin
      Continue;
    end;

    if LFoldingVisible and IsWrapCollapsedHeader(LLine) then
    begin
      var LMeasure := MeasureWrapLine(LLine, LCanBreak, LMaxWidth, True);
      LSlot := @FWrapSlots[LLine];
      LSlot.Measure := LMeasure;
      LSlot.Reusable := False;
    end
    else
    if not LSlot.Reusable then
    begin
      var LCacheKey := WrapMeasureCacheKey(LLine, LSlot.Text);
      if FWrapMeasureCache.TryGetValue(LCacheKey, LSlot.Measure) then
      begin
        LSlot.Reusable := True;
      end
      else
      begin
        var LMeasure := MeasureWrapLine(LLine, LCanBreak, LMaxWidth, False);
        LSlot := @FWrapSlots[LLine];
        LSlot.Measure := LMeasure;
        // 그리기 도중(conceal 이 걸렸거나 렌더러 글꼴이 그리기 것)에 잰 결과는 다른 줄·다음 재구축에 물려주지 않는다.
        LSlot.Reusable := (FConcealLine < 0) and (FPaintingD2D = 0);
        if LSlot.Reusable then
        begin
          FWrapMeasureCache.Add(LCacheKey, LSlot.Measure);
        end;

      end;

    end;

  end;

  // 편집마다 옛 글이 쌓인다 — 문서보다 한참 커지면 지금 줄들의 것만 남긴다.
  if FWrapMeasureCache.Count > 2 * LLineCount + 1024 then
  begin
    var LKeptCache := TDictionary<string, TWrapLineMeasure>.Create(LLineCount);
    for var LLine := 0 to LLineCount - 1 do
    begin
      var LKeptMeasure: TWrapLineMeasure;
      var LKeptKey := WrapMeasureCacheKey(LLine, FLines[LLine]);
      if FWrapMeasureCache.TryGetValue(LKeptKey, LKeptMeasure) then
      begin
        LKeptCache.AddOrSetValue(LKeptKey, LKeptMeasure);
      end;

    end;

    FWrapMeasureCache.Free;
    FWrapMeasureCache := LKeptCache;
  end;

  // SC: 줄 바꿈 — 줄별 행 수가 앞과 같으면(같은 폭으로 다시 나눔) OnWrapChanged 를 부르지 않는다.
  var LOldCounts := FWrapRows.RowCounts;
  FWrapRows.Build(FWrapSlots, LHidden);
  FillWrapRowCachesFromSlots(LHidden);
  var LNewCounts := FWrapRows.RowCounts;
  if (Length(LOldCounts) <> Length(LNewCounts)) or
    not CompareMem(Pointer(LOldCounts), Pointer(LNewCounts), Length(LNewCounts) * SizeOf(Integer)) then
  begin
    FWrapChangedPending := True;
  end;

end;

// SC: 줄 바꿈 — 나누기 전에 그리기(PaintD2D 첫머리)와 같은 글꼴을 세운다. 끊을 수 있는 상태인지 돌려준다.
function TCustomTextEditor.PrepareWrapMeasure(out AMaxWidth: Integer): Boolean;
begin
  AMaxWidth := WordWrapWidth;
  // 폭이 아직 없으면(배치 전) 끊지 않는다 — 0 폭으로 나누면 글자마다 한 행이 된다.
  Result := Visible and not FSimpleMode and (AMaxWidth > 0);

  // 그리기 도중이면 그쪽 상태(미니맵 글꼴 등)를 건드리지 않는다.
  if FPaintingD2D = 0 then
  begin
    FPaintHelper.SetBaseFont(FFonts.Text);

    if Assigned(FD2DRenderer) then
    begin
      var LSizeDip: Single := Abs(FFonts.Text.Height);
      if LSizeDip = 0 then
      begin
        LSizeDip := FFonts.Text.Size * 96 / 72;
      end;

      FD2DRenderer.SetFont(FFonts.Text.Name, LSizeDip, FFonts.Text.Style);
    end;

  end;
end;

// SC: 줄 바꿈 — 나누기 측정에 쓰는 본문 글꼴(PrepareWrapMeasure 가 세우는 것)의 열쇠.
function TCustomTextEditor.WrapFontKey: string;
begin
  Result := Format('%s|%d|%d|%d', [FFonts.Text.Name, FFonts.Text.Height, Byte(FFonts.Text.Style),
    FFonts.Text.PixelsPerInch]);
end;

// SC: 줄 바꿈 — 숨은 동안 지은 표는 폭을 재지 못해 줄마다 한 행이다. 주의: 폭이 그대로면 보이게 돼도 아무도 다시
//   나누지 않아(크기 변경 경로는 폭이 바뀔 때만 다시 짓는다) 긴 줄이 한 행으로 남고 가로 스크롤도 막힌다.
//   LumiMD 는 미리보기 모드에서 소스 편집기를 숨긴 채 다시 불러오기·MCP 편집을 한다.
procedure TCustomTextEditor.CMVisibleChanged(var AMessage: TMessage);
begin
  inherited;

  if Visible and FWordWrap.Active and FWrapRowsUnmeasured and Assigned(Parent) and HandleAllocated then
  begin
    CreateLineNumbersCache(True);
    UpdateScrollBars;
    Invalidate;
  end;

end;

// SC: 줄 바꿈 — 바뀐 줄(1 기반 포함 범위)만 다시 나눠 표를 고치고, 파생 캐시는 FillWrapRowCaches 로 다시 채운다.
//   주의: 옛 증분 경로는 캐시(FWordWrapLine.*)만 고치고 표를 두어 둘이 갈렸고, 넘침 판정도 PageWidth 로 해
//   들여쓰기·오른쪽 여백 폭을 몰랐다. 나누기를 전체 재구축과 같은 WrapLine 으로 하면 그 판정이 따로 필요 없다.
//   줄 수가 바뀐 편집은 여기 오지 않는다 — LinesInserted/LinesDeleted 가 전체를 다시 짓는다.
// SC: 줄 바꿈 — 1 기반 행 캐시(0 번은 비운다)에서 [AOldStart, AOldEnd) 행을 AMiddle 로 갈아 끼운 0 기반 배열.
function SpliceWrapRowValues(const AOld: TArray<Integer>; const AOldStart, AOldEnd: Integer;
  const AMiddle: TList<Integer>): TArray<Integer>;
begin
  var LTailCount := Length(AOld) - 1 - AOldEnd;
  SetLength(Result, AOldStart + AMiddle.Count + LTailCount);
  if AOldStart > 0 then
  begin
    Move(AOld[1], Result[0], AOldStart * SizeOf(Integer));
  end;

  if AMiddle.Count > 0 then
  begin
    Move(AMiddle.List[0], Result[AOldStart], AMiddle.Count * SizeOf(Integer));
  end;

  if LTailCount > 0 then
  begin
    Move(AOld[AOldEnd + 1], Result[AOldStart + AMiddle.Count], LTailCount * SizeOf(Integer));
  end;

end;

procedure TCustomTextEditor.RewrapLines(const AFromLine, AToLine: Integer);
begin
  if not FWordWrap.Active or FLineNumbers.ResetCache then
  begin
    Exit;
  end;

  // 불러오는 중이거나 표가 글과 줄 수부터 다르면(줄 삽입·삭제 뒤 재구축이 미뤄진 상태) 끝난 뒤 전체로 미룬다.
  var LOldRowCount := FWrapRows.RowCount;
  if not Assigned(Parent) or FLines.Streaming or FHighlighter.Loading or (FWrapRows.LineCount <> FLines.Count) or
    (Length(FWordWrapLine.ViewLength) <> LOldRowCount + 1) or (Length(FWordWrapLine.Width) <> LOldRowCount + 1) then
  begin
    FLineNumbers.ResetCache := True;
    Exit;
  end;

  var LFrom := Max(AFromLine, 1) - 1;
  var LTo := Min(AToLine, FLines.Count) - 1;
  if LFrom > LTo then
  begin
    Exit;
  end;

  var LOldStart := FWrapRows.FirstRowOf(LFrom);
  var LOldEnd := FWrapRows.FirstRowOf(LTo) + FWrapRows.RowCountOf(LTo);
  var LMaxWidth: Integer;
  var LCanBreak := PrepareWrapMeasure(LMaxWidth);
  // SC: 줄 바꿈 — 못 재고 한 행으로 고친 줄이 섞였다 — 잴 수 있게 되면 표 전체를 다시 짓는다(CMVisibleChanged).
  if not LCanBreak then
  begin
    FWrapRowsUnmeasured := True;
  end;

  var LDelta := 0;

  // 바뀐 줄의 행만 새로 재고, 앞뒤 행은 옛 캐시에서 통째로 옮긴다 — 행마다 목록에 하나씩 더하면 5만 줄에서
  //   글자 하나에 0.5ms 가 넘게 들었다(줄 나누기는 이 경로를 거친 뒤 표를 다시 지어 두 번 치렀다).
  var LViewLengths := TList<Integer>.Create;
  try
    var LWidths := TList<Integer>.Create;
    try
      for var LLine := LFrom to LTo do
      begin
        // 접혀 숨은 줄은 행이 없다 — 펼 때 전체 재구축이 나눈다.
        if FWrapRows.RowCountOf(LLine) = 0 then
        begin
          Continue;
        end;

        var LBreaks: TArray<Integer>;
        var LIndent: Integer;
        WrapLine(LLine, LCanBreak, LMaxWidth, LBreaks, LIndent, LViewLengths, LWidths);
        var LLineDelta := FWrapRows.ReplaceLine(LLine, FLines[LLine].Length, LBreaks, LIndent);
        Inc(LDelta, LLineDelta);
        // SC: 줄 바꿈 — 합이 0 이어도(한 줄 +1, 다른 줄 -1) 줄별 행 수는 바뀌었다.
        if LLineDelta <> 0 then
        begin
          FWrapChangedPending := True;
        end;

      end;

      FillWrapRowCaches(SpliceWrapRowValues(FWordWrapLine.ViewLength, LOldStart, LOldEnd, LViewLengths),
        SpliceWrapRowValues(FWordWrapLine.Width, LOldStart, LOldEnd, LWidths));
    finally
      LWidths.Free;
    end;
  finally
    LViewLengths.Free;
  end;

  FLineNumbers.Count := Length(FLineNumbers.Cache) - 1;
  ResyncWrapCaret;

  if LDelta <> 0 then
  begin
    InvalidateRowLayout;
    UpdateScrollBars;
  end;

  NotifyWrapChanged;
end;

// SC: 줄 바꿈 — 보이는 줄 하나를 그리기와 같은 글자 오프셋(D2DCharOffsets)으로 나누고 행마다 뷰 열 수·폭을 쌓는다.
//   주의: 측정은 그리기와 같은 함수여야 한다 — 끊는 자리와 그리는 자리가 같은 오프셋에서 나와야 탭·넓은 글자가
//   섞여도 어긋나지 않는다. D2DCharOffsets 는 하이라이터 글꼴 스타일(굵게 등)을 반영하지 않고 기본 글꼴 하나로
//   잰다. 그리기도 같은 함수로 글자 자리를 정하므로 둘은 서로 일치한다.
//   conceal(글자 감추기)은 기본으로 반영하지 않는다 — 캐럿이 있는 줄만 펼치므로 캐럿을 옮길 때마다 끊김이 흔들린다.
//   감춘 줄은 실제보다 넓게 재게 되어 행이 짧아질 뿐 한도를 넘지는 않는다.
//   [SC] WrapConcealed 를 켜면 반영한다 — 화면 글 폭대로 꺾고, 펼침이 옮겨 가면 그 줄만 다시 나눈다(InvalidateConcealReveal).
procedure TCustomTextEditor.WrapLine(const ALine: Integer; const ACanBreak: Boolean; const AMaxWidth: Integer;
  out ABreaks: TArray<Integer>; out AIndent: Integer; const AViewLengths, AWidths: TList<Integer>);
begin
  // SC: 줄 바꿈 — 본체는 MeasureWrapLine(재구축이 줄 글로 캐시해 다시 쓴다).
  var LMeasure := MeasureWrapLine(ALine, ACanBreak, AMaxWidth, IsWrapCollapsedHeader(ALine));
  ABreaks := LMeasure.Breaks;
  AIndent := LMeasure.Indent;
  AViewLengths.AddRange(LMeasure.ViewLengths);
  AWidths.AddRange(LMeasure.Widths);
end;

// SC: 줄 바꿈 — 접힌 머리 줄은 그리기가 요약 글로 바꿔 한 행에 그린다 — 원문으로 나누면 행 수가 어긋난다.
// SC: 줄 바꿈 — 지난 재구축의 기록이 이 줄의 것인가. 글은 내용이 아니라 인스턴스로 견준다(해시·비교 없이 끝난다).
//   배율은 정확히 같아야 한다 — 사전 열쇠(천분율 반올림)보다 엄격하니 다시 쓰는 쪽으로 틀릴 일은 없다.
function TCustomTextEditor.IsSameWrapSlot(const ASlot: TWrapLineSlot; const ALine: Integer): Boolean;
begin
  // Items 로 바로 읽는다 — FLines[] 는 줄마다 임시 문자열을 만들고 풀어 이 비교보다 비싸다.
  Result := (Pointer(ASlot.Text) = Pointer(FLines.Items^[ALine].TextLine)) and (ASlot.Scale = LineScale(ALine));

  // [SC] WrapConcealed — 글이 같아도 감춤 답(펼친 줄·그림 폭)이 바뀌었으면 다시 잰다.
  if Result and FWrapConcealed then
  begin
    Result := ASlot.Conceal = WrapConcealKey(ALine, ASlot.Text);
  end;
end;

function TCustomTextEditor.IsWrapCollapsedHeader(const ALine: Integer): Boolean;
begin
  Result := False;
  if IsCodeFoldingVisible then
  begin
    var LFold := CodeFoldingCollapsableFoldRangeForLine(ALine + 1);
    Result := Assigned(LFold) and LFold.Collapsed and not LFold.ParentCollapsed;
  end;

end;

// SC: 줄 바꿈 — 결과는 줄 글과 측정 조건(폭·글꼴·탭, 접힌 머리 줄 여부)만으로 정해진다 — 재구축의 줄별 재사용이
//   이것에 기댄다. 줄 글 밖의 상태(하이라이터·conceal·캐럿)를 읽게 고치면 그 캐시 열쇠도 함께 고쳐야 한다.
//   [SC] 줄 배율(LineScale)과, WrapConcealed 면 감춤 답(WrapConcealKey)을 읽는다 — 그래서 열쇠가 WrapMeasureCacheKey 다.
function TCustomTextEditor.MeasureWrapLine(const ALine: Integer; const ACanBreak: Boolean; const AMaxWidth: Integer;
  const AIsCollapsedHeader: Boolean): TWrapLineMeasure;
begin
  Result.Breaks := nil;
  Result.Indent := 0;
  var LText := FLines[ALine];
  var LOffsets: TArray<Integer>;

  // [SC] WrapConcealed — 그리기와 같은 감춘 오프셋(WrapLineOffsets 와 같은 셈)으로 나눈다. 그리기 도중의 감춤 상태는 되돌린다.
  if FWrapConcealed and not AIsCollapsedHeader then
  begin
    var LSavedLine := FConcealLine;
    var LSavedSpans := FConcealSpans;
    Inc(FWrapConcealQuery);
    try
      BeginConceal(ALine, LText);
      LOffsets := D2DLineOffsets(ALine, LText);
    finally
      EndConceal;
      FConcealLine := LSavedLine;
      FConcealSpans := LSavedSpans;
      Dec(FWrapConcealQuery);
    end;
  end
  else
  begin
    LOffsets := D2DLineOffsets(ALine, LText);
  end;

  if ACanBreak and not AIsCollapsedHeader and (LOffsets[LText.Length] > AMaxWidth) then
  begin
    Result.Indent := WrapIndent(LText, LOffsets, AMaxWidth);
    Result.Breaks := WrapBreaks(LText, LOffsets, AMaxWidth, Result.Indent);
  end;

  var LBreaks := Result.Breaks;
  SetLength(Result.ViewLengths, Length(LBreaks) + 1);
  SetLength(Result.Widths, Length(LBreaks) + 1);

  // 뷰 열은 탭을 펼친 칸 수다 — 탭 칸은 줄 처음부터 센 칸에 따라 정한다(GetTokenCharCount 규칙).
  var LStart := 0;
  var LCells := 0;
  for var LWrap := 0 to Length(LBreaks) do
  begin
    var LEnd := LText.Length;
    if LWrap < Length(LBreaks) then
    begin
      LEnd := LBreaks[LWrap];
    end;

    var LViewLength := 0;
    for var LChar := LStart + 1 to LEnd do
    begin
      var LCount := 1;
      if LText[LChar] = TControlCharacters.Tab then
      begin
        LCount := GetTokenCharCount(TControlCharacters.Tab, LCells);
      end;

      Inc(LViewLength, LCount);
      Inc(LCells, LCount);
    end;

    Result.ViewLengths[LWrap] := LViewLength;
    Result.Widths[LWrap] := LOffsets[LEnd] - LOffsets[LStart];
    LStart := LEnd;
  end;
end;

procedure TCustomTextEditor.DecCharacterCount(const AText: string);
var
  LPText: PChar;
begin
  LPText := PChar(AText);

  while LPText^ <> TControlCharacters.Null do
  begin
    if LPText^ > TCharacters.Space then
      Dec(FCharacterCount.Value);

    Inc(LPText);
  end;
end;

// 주의: 줄의 화면 Y 는 ViewPositionToPixels 에서만 얻는다. 뷰 존 높이를 손으로 더하지 않는다.
function TCustomTextEditor.ViewPositionToPixels(const AViewPosition: TTextEditorViewPosition; const ALineText: string = ''): TPoint;
var
  LRow: Integer;
  LLineText: string;
  LCurrentRow: Integer;
  LLength, LCharsBefore: Integer;
  LFontStyles, LPreviousFontStyles: TFontStyles;
  LToken, LNextTokenText: string;
  LHighlighterAttribute: TTextEditorHighlighterAttribute;
  LTokenLength: Integer;
begin
  LRow := AViewPosition.Row;
  // SC: 픽셀 스크롤 — RowLayout 을 먼저 별도 문장으로 확정한다. 델파이는 한 식 안의 평가 순서를
  //   보장하지 않아, 배치가 무효 상태면 재구축(앵커 복원)이 FScrollY 를 바꿀 수 있는데 그 뒤에야
  //   읽힐지 앞서 읽힐지 문장만으로는 정할 수 없다.
  var LLayout := RowLayout;
  // SC: 픽셀 스크롤 — 줄의 화면 Y 는 배치 층에서만 얻는다. 뷰 존·부분 스크롤이 여기서 한 번에 들어간다.
  Result.Y := LLayout.RowTextTop(LRow - 1) - FScrollY;
  // [SC] 접힌 범위 아래에서는 뷰 행 ≠ 글줄이다 — 글·강조 상태·conceal 을 글줄로 읽어야 다른 줄의 글로 재지 않는다.
  LRow := GetViewTextLineNumber(LRow);

  if ALineText.IsEmpty then
  begin
    LLineText := FLines.ExpandedStrings[LRow - 1];
  end
  else
  begin
    LLineText := ALineText;
  end;

  if FSimpleMode then
  begin
    Result.X := FLeftMarginWidth + (AViewPosition.Column - 1) * FPaintHelper.CharWidth;

    if FScrollHelper.HorizontalPosition <> 0 then
      Result.X := Result.X - FScrollHelper.HorizontalPosition + FScrollHelper.HorizontalPosition mod FPaintHelper.CharWidth;

    Exit;
  end;

  if IsRulerVisible then
    Inc(Result.Y, FRuler.Height);

  Inc(Result.Y, CEDITOR_TOP_MARGIN);  // 상단 여백 — 캐럿/완성팝업이 텍스트와 동일하게 내려오도록

  Result.X := 0;

  // SC: 줄 바꿈 — X 는 그리기(RowPaintSegment)와 같은 식: 글 원점 + 오프셋[글자] + (IndentPx - 오프셋[행 시작]).
  //   토큰을 걸으며 앞 행 길이를 빼 가던 길은 표가 낡았을 때만 탄다.
  if PrepareWrapRows and (AViewPosition.Row >= 1) and (AViewPosition.Row <= FWrapRows.RowCount) then
  begin
    var LWrapRow := FWrapRows.Row(AViewPosition.Row - 1);
    var LWrapText := FLines[LWrapRow.Line];
    var LCharIndex := WrapColumnToChar(LWrapRow, LWrapText, AViewPosition.Column);
    var LOffsets := WrapLineOffsets(LWrapRow.Line);
    var LStart := EnsureRange(LWrapRow.Start, 0, LWrapText.Length);
    Result.X := FLeftMarginWidth - FScrollHelper.HorizontalPosition + LOffsets[LCharIndex] + LWrapRow.IndentPx -
      LOffsets[LStart] + LineInsetPx(LWrapRow.Line);
    Exit;
  end;

  // [SC] 가변 행 높이 — 큰 줄은 토큰 폭(본문 크기)으로 재지 않고 그리기와 같은 오프셋(D2DLineOffsets)으로 잰다.
  //   줄 끝 너머 칸은 그 줄 배율의 글자 폭으로 센다.
  if ALineText.IsEmpty and (LineScale(LRow - 1) <> 1) then
  begin
    var LScaledText := FLines[LRow - 1];
    var LScaledOffsets := WrapLineOffsets(LRow - 1);
    var LScaledTarget := Max(AViewPosition.Column, 1) - 1;
    var LScaledCells := 0;
    var LScaledChar := 0;
    while (LScaledChar < LScaledText.Length) and (LScaledCells < LScaledTarget) do
    begin
      if LScaledText[LScaledChar + 1] = TControlCharacters.Tab then
      begin
        Inc(LScaledCells, GetTokenCharCount(TControlCharacters.Tab, LScaledCells));
      end
      else
      begin
        Inc(LScaledCells);
      end;

      Inc(LScaledChar);
    end;

    var LScaledCharWidth := Round(FPaintHelper.CharWidth * LineScale(LRow - 1));
    Result.X := FLeftMarginWidth - FScrollHelper.HorizontalPosition + LScaledOffsets[LScaledChar] +
      Max(LScaledTarget - LScaledCells, 0) * LScaledCharWidth + LineInsetPx(LRow - 1);
    Exit;
  end;

  if LRow = 1 then
    FHighlighter.ResetRange
  else
    FHighlighter.SetRange(FLines.Ranges[LRow - 2]);

  FHighlighter.SetLine(LLineText);

  LCurrentRow := AViewPosition.Row;

  if FWordWrap.Active then
  while (LCurrentRow > 1) and (GetViewTextLineNumber(LCurrentRow - 1) = LRow) do
    Dec(LCurrentRow);

  LLength := 0;
  LCharsBefore := 0;
  LFontStyles := [];
  LPreviousFontStyles := [];

  { 캐럿 x 도 감춘 글자를 빼고 재야 글리프와 같은 자리에 선다. }
  BeginConceal(LRow - 1, LLineText);
  try

  while not FHighlighter.EndOfLine do
  begin
    if LNextTokenText.IsEmpty then
      FHighlighter.GetToken(LToken)
    else
      LToken := LNextTokenText;

    LNextTokenText := '';

    LHighlighterAttribute := FHighlighter.TokenAttribute;

    if Assigned(LHighlighterAttribute) then
      LFontStyles := LHighlighterAttribute.FontStyles;

    if LFontStyles <> LPreviousFontStyles then
    begin
      FPaintHelper.SetStyle(LFontStyles);
      LPreviousFontStyles := LFontStyles;
    end;

    LTokenLength := LToken.Length;

    if FWordWrap.Active then
      if (LCurrentRow < AViewPosition.Row) and (LLength + LTokenLength > FWordWrapLine.Length[LCurrentRow]) then
      begin
        LNextTokenText := Copy(LToken, FWordWrapLine.Length[LCurrentRow] - LLength + 1, LTokenLength);
        LTokenLength := FWordWrapLine.Length[LCurrentRow] - LLength;
        LToken := Copy(LToken, 1, LTokenLength);

        Inc(LCurrentRow);
        LLength := 0;
        Inc(LCharsBefore, GetTokenCharCount(LToken, LCharsBefore));

        Continue;
      end;

    if LCurrentRow = AViewPosition.Row then
    begin
      if LLength + LTokenLength >= AViewPosition.Column - 1 then
      begin
        if FHighlighter.RightToLeftToken then
        begin
          Inc(Result.X, GetTokenWidth(LToken, LTokenLength, LCharsBefore, False, True));
          Dec(Result.X, GetTokenWidth(LToken, AViewPosition.Column - LLength - 1, LCharsBefore, False, True));
        end
        else
          Inc(Result.X, GetTokenWidth(LToken, AViewPosition.Column - LLength - 1, LCharsBefore));

        Inc(LLength, LTokenLength);

        Break;
      end;

      Inc(Result.X, GetTokenWidth(LToken, LToken.Length, LCharsBefore));
    end;

    Inc(LLength, LTokenLength);
    Inc(LCharsBefore, GetTokenCharCount(LToken, LCharsBefore));

    FHighlighter.Next;
  end;

  finally
    EndConceal;
  end;

  if LLength < AViewPosition.Column then
    Inc(Result.X, (AViewPosition.Column - LLength - 1) * FPaintHelper.CharWidth);

  Inc(Result.X, FLeftMarginWidth - FScrollHelper.HorizontalPosition + LineInsetPx(LRow - 1));
end;

function TCustomTextEditor.GetViewTextLineNumber(const AViewLineNumber: Integer): Integer;
begin
  Result := AViewLineNumber;

  CreateLineNumbersCache;

  if Assigned(FLineNumbers.Cache) and (Result <= FLineNumbers.Count) then
    Result := FLineNumbers.Cache[Result];
end;

function TCustomTextEditor.WordAtCursor: string;
begin
  Result := WordAtTextPosition(TextPosition);
end;

function TCustomTextEditor.WordAtMouse(const ASelect: Boolean = False): string;
var
  LTextPosition: TTextEditorTextPosition;
begin
  Result := '';

  if GetTextPositionOfMouse(LTextPosition) then
    Result := WordAtTextPosition(LTextPosition, ASelect);
end;

function TCustomTextEditor.IsWordBreakChar(const AChar: Char): Boolean;
begin
  Result := AChar in TCharacterSets.WordBreak - FHighlighter.ExcludedWordBreakCharacters;
end;

function TCustomTextEditor.WordAtTextPosition(const ATextPosition: TTextEditorTextPosition; const ASelect: Boolean = False; const AAllowedBreakChars: TSysCharSet = []): string;
var
  LTextPosition: TTextEditorTextPosition;
  LTextLine: string;
  LLength: Integer;
  LChar: Integer;
begin
  Result := '';

  LTextPosition := ATextPosition;
  LTextLine := FLines[LTextPosition.Line];
  LLength := LTextLine.Length;

  if LLength = 0 then
    Exit;

  if (LTextPosition.Char >= 1) and (LTextPosition.Char <= LLength) and not IsWordBreakChar(LTextLine[LTextPosition.Char]) then
  begin
    LChar := LTextPosition.Char;

    while (LChar <= LLength) and (not IsWordBreakChar(LTextLine[LChar]) or (LTextLine[LChar] in AAllowedBreakChars)) do
      Inc(LChar);

    while (LTextPosition.Char > 1) and (not IsWordBreakChar(LTextLine[LTextPosition.Char - 1]) or
      (LTextLine[LTextPosition.Char - 1] in AAllowedBreakChars)) do
      Dec(LTextPosition.Char);

    if soExpandRealNumbers in FSelection.Options then
    while (LTextPosition.Char > 0) and (LTextLine[LTextPosition.Char] in TCharacterSets.RealNumbers) do
      Dec(LTextPosition.Char);

    if soExpandPrefix in FSelection.Options then
    while (LTextPosition.Char > 0) and CharInString(LTextLine[LTextPosition.Char - 1], FSelection.PrefixCharacters) do
      Dec(LTextPosition.Char);

    if LChar > LTextPosition.Char then
      Result := Copy(LTextLine, LTextPosition.Char, LChar - LTextPosition.Char);

    if ASelect then
    begin
      FPosition.SelectionStart := GetPosition(LTextPosition.Char, LTextPosition.Line);
      FPosition.SelectionEnd := GetPosition(LChar, LTextPosition.Line);
    end;
  end;
end;

function TCustomTextEditor.IsCodeFoldingVisible: Boolean;
begin
  Result := not FSimpleMode and FCodeFolding.Visible;
end;

function TCustomTextEditor.GetVisibleChars(const ARow: Integer; const ALineText: string = ''): Integer;
var
  LRect: TRect;
begin
  LRect := ClientRect;

  DeflateMinimapAndSearchMapRect(LRect);

  Result := PixelAndRowToViewPosition(LRect.Right, ARow, ALineText).Column;

  if FWordWrap.Active and (FWordWrap.Width = wwwRightMargin) then
    Result := FRightMargin.Position;
end;

function TCustomTextEditor.IsCaretOnFirstLine: Boolean;
begin
  Result := TextPosition.Line = 0;
end;

function TCustomTextEditor.IsCaretOnLastLine: Boolean;
begin
  Result := TextPosition.Line = FLines.Count - 1;
end;

function TCustomTextEditor.IsCommentAtCaretPosition: Boolean;
var
  LCommentAtCursor: string;

  function CheckComment(const AComment: string): Boolean;
  var
    LPComment, LPCommentAtCursor: PChar;
  begin
    LPComment := PChar(AComment);
    LPCommentAtCursor := PChar(LCommentAtCursor);

    while (LPComment^ <> TControlCharacters.Null) and (LPCommentAtCursor^ <> TControlCharacters.Null) and (LPCommentAtCursor^ = LPComment^) do
    begin
      Inc(LPComment);
      Inc(LPCommentAtCursor);
    end;

    Result := LPComment^ = TControlCharacters.Null;
  end;

var
  LTextPosition: TTextEditorTextPosition;
  LIndex: Integer;
begin
  Result := False;

  if not IsCodeFoldingVisible or FCodeFolding.TextFolding.Active then
    Exit;

  if (Length(FHighlighter.Comments.BlockComments) = 0) and (Length(FHighlighter.Comments.LineComments) = 0) then
    Exit;

  if FHighlighter.Loaded then
  begin
    LTextPosition := FPosition.Text;

    Dec(LTextPosition.Char);
    GetCommentAtTextPosition(LTextPosition, LCommentAtCursor);

    if not LCommentAtCursor.IsEmpty then
    begin
      LIndex := 0;

      while LIndex < Length(FHighlighter.Comments.BlockComments) do
      begin
        if CheckComment(FHighlighter.Comments.BlockComments[LIndex]) then
          Exit(True);

        if CheckComment(FHighlighter.Comments.BlockComments[LIndex + 1]) then
          Exit(True);

        Inc(LIndex, 2);
      end;

      for LIndex := 0 to Length(FHighlighter.Comments.LineComments) - 1 do
      if CheckComment(FHighlighter.Comments.LineComments[LIndex]) then
        Exit(True);
    end;
  end;
end;

function TCustomTextEditor.IsKeywordAtCaretPosition(const APOpenKeyWord: PBoolean = nil): Boolean;
var
  LPLine, LPLineStart: PChar;

  function CheckToken(const AKeyword: string; const ABeginWithBreakChar: Boolean): Boolean;
  var
    LPWordAtCursor: PChar;

    function AreKeywordsSame(APKeyword: PChar): Boolean;
    begin
      while (APKeyword^ <> TControlCharacters.Null) and (LPWordAtCursor^ <> TControlCharacters.Null) and
        (CaseUpper(LPWordAtCursor^) = APKeyword^) do
      begin
        Inc(APKeyword);
        Inc(LPWordAtCursor);
      end;

      Result := APKeyword^ = TControlCharacters.Null;
    end;

  begin
    Result := False;

    LPWordAtCursor := LPLine;

    if ABeginWithBreakChar and (LPWordAtCursor > LPLineStart) then
      Dec(LPWordAtCursor);

    if AreKeywordsSame(PChar(AKeyword)) then
      Result := True;

    if Result and Assigned(APOpenKeyWord) then
      APOpenKeyWord^ := True;
  end;

var
  LCaretPosition: TTextEditorTextPosition;
  LLineText: string;
  LIndex1, LIndex2: Integer;
  LFoldRegion: TTextEditorCodeFoldingRegion;
  LFoldRegionItem: TTextEditorCodeFoldingRegionItem;
  LLength: Integer;
begin
  Result := False;

  if not IsCodeFoldingVisible or FCodeFolding.TextFolding.Active or (Length(FHighlighter.CodeFoldingRegions) = 0) then
    Exit;

  if FHighlighter.Loaded then
  begin
    LCaretPosition := FPosition.Text;
    LLineText := FLines[LCaretPosition.Line];

    if Vcl.TextEditor.Utils.Trim(LLineText).IsEmpty then
      Exit;

    LPLine := PChar(LLineText);
    LPLineStart := LPLine;

    Inc(LPLine, LCaretPosition.Char - 2);

    if FHighlighter.FoldTags then
    while (LCaretPosition.Char > 0) and not (LPLine^ in [TCharacters.TagClose, TCharacters.TagOpen]) do
    begin
      Dec(LPLine);
      Dec(LCaretPosition.Char);
    end
    else
    if not IsWordBreakChar(LPLine^) then
    begin
      while not IsWordBreakChar(LPLine^) and (LCaretPosition.Char > 0) do
      begin
        Dec(LPLine);
        Dec(LCaretPosition.Char);
      end;

      Inc(LPLine);
    end;

    LIndex1 := 0;
    LLength := Length(FHighlighter.CodeFoldingRegions);

    while LIndex1 < LLength do
    begin
      LFoldRegion := FHighlighter.CodeFoldingRegions[LIndex1];

      LIndex2 := 0;

      while LIndex2 < LFoldRegion.Count do
      begin
        LFoldRegionItem := LFoldRegion.Items[LIndex2];

        if CheckToken(LFoldRegionItem.OpenToken, LFoldRegionItem.BeginWithBreakChar) then
          Exit(True);

        if not LFoldRegionItem.OpenTokenCanBeFollowedBy.IsEmpty then
          if CheckToken(LFoldRegionItem.OpenTokenCanBeFollowedBy, LFoldRegionItem.BeginWithBreakChar) then
            Exit(True);

        if CheckToken(LFoldRegionItem.CloseToken, LFoldRegionItem.BeginWithBreakChar) then
          Exit(True);

        Inc(LIndex2);
      end;

      Inc(LIndex1);
    end;
  end;
end;

function TCustomTextEditor.IsKeywordAtCaretPositionOrAfter(const ATextPosition: TTextEditorTextPosition): Boolean;

  function IsWholeWord(const AFirstChar: PChar; const ALastChar: PChar): Boolean; inline;
  begin
    Result := not (AFirstChar^ in TCharacterSets.ValidKeyword) and not (ALastChar^ in TCharacterSets.ValidKeyword);
  end;

var
  LCaretPosition: TTextEditorTextPosition;
  LLineText: string;
  LPLine: PChar;
  LLength: Integer;
  LIndex1, LIndex2: Integer;
  LFoldRegion: TTextEditorCodeFoldingRegion;
  LFoldRegionItem: TTextEditorCodeFoldingRegionItem;
  LPKeyWord, LPBookmarkText, LPText: PChar;
begin
  Result := False;

  if not IsCodeFoldingVisible or FCodeFolding.TextFolding.Active or (Length(FHighlighter.CodeFoldingRegions) = 0) then
    Exit;

  LCaretPosition := ATextPosition;
  LLineText := FLines[LCaretPosition.Line];

  if Vcl.TextEditor.Utils.Trim(LLineText).IsEmpty then
    Exit;

  LPLine := PChar(LLineText);

  if LCaretPosition.Char > 1 then
    Inc(LPLine, LCaretPosition.Char - 2);

  if not IsWordBreakChar(LPLine^) then
  begin
    while not IsWordBreakChar(LPLine^) and (LCaretPosition.Char > 0) do
    begin
      Dec(LPLine);
      Dec(LCaretPosition.Char);
    end;

    Inc(LPLine);
  end;

  if LPLine^ = TControlCharacters.Null then
    Exit;

  if FHighlighter.Loaded then
  begin
    LLength := Length(FHighlighter.CodeFoldingRegions);
    LIndex1 := 0;

    while LIndex1 < LLength do
    begin
      LFoldRegion := FHighlighter.CodeFoldingRegions[LIndex1];
      LIndex2 := 0;

      while LIndex2 < LFoldRegion.Count do
      begin
        LFoldRegionItem := LFoldRegion.Items[LIndex2];
        LPText := LPLine;

        if LFoldRegionItem.BeginWithBreakChar then
          Dec(LPText);

        while LPText^ <> TControlCharacters.Null do
        begin
          while (LPText^ < TCharacters.ExclamationMark) and (LPText^ <> TControlCharacters.Null) do
            Inc(LPText);

          LPBookmarkText := LPText;
          { Check if the open keyword found }
          LPKeyWord := PChar(LFoldRegionItem.OpenToken);

          while (LPText^ <> TControlCharacters.Null) and (LPKeyWord^ <> TControlCharacters.Null) and
            (CaseUpper(LPText^) = LPKeyWord^) do
          begin
            Inc(LPText);
            Inc(LPKeyWord);
          end;

          if LPKeyWord^ = TControlCharacters.Null then { If found, pop skip region from the stack }
          begin
            if IsWholeWord(LPBookmarkText - 1, LPText) then { Not interested in partial hits }
              Exit(True)
            else
              LPText := LPBookmarkText; { Skip region close not found, return pointer back }
          end
          else
            LPText := LPBookmarkText; { Skip region close not found, return pointer back }

          { Check if the close keyword found }
          LPKeyWord := PChar(LFoldRegionItem.CloseToken);

          while (LPText^ <> TControlCharacters.Null) and (LPKeyWord^ <> TControlCharacters.Null) and
            (CaseUpper(LPText^) = LPKeyWord^) do
          begin
            Inc(LPText);
            Inc(LPKeyWord);
          end;

          if LPKeyWord^ = TControlCharacters.Null then { If found, pop skip region from the stack }
          begin
            if IsWholeWord(LPBookmarkText - 1, LPText) then { Not interested in partial hits }
              Exit(True)
            else
              LPText := LPBookmarkText; { Skip region close not found, return pointer back }
          end
          else
            LPText := LPBookmarkText; { Skip region close not found, return pointer back }

          Inc(LPText);

          { Skip until next word }
          while (LPText^ <> TControlCharacters.Null) and ((LPText - 1)^ in TCharacterSets.ValidKeyword) do
            Inc(LPText);
        end;

        Inc(LIndex2);
      end;

      Inc(LIndex1);
    end;
  end;
end;

procedure TCustomTextEditor.SetLinkWord(const ALine, AStartChar, AEndChar: Integer);
begin
  { 같은 구간이면 다시 그리지 않는다 — 마우스가 1px 움직일 때마다 무효화하면 깜빡인다. }
  if (FLinkWord.Line = ALine) and (FLinkWord.StartChar = AStartChar) and
     (FLinkWord.EndChar = AEndChar) then
  begin
    Exit;
  end;

  FLinkWord.Line := ALine;
  FLinkWord.StartChar := AStartChar;
  FLinkWord.EndChar := AEndChar;

  Invalidate;
  UpdateMouseCursor;
end;

procedure TCustomTextEditor.SetNameSpots(const ASpots: TArray<TRect>);
begin
  if (Length(ASpots) = 0) and (Length(FNameSpots) = 0) then
  begin
    Exit;
  end;

  FNameSpots := Copy(ASpots);
  Invalidate;
end;

function TCustomTextEditor.NameSpots: TArray<TRect>;
begin
  Result := FNameSpots;
end;

procedure TCustomTextEditor.ClearLinkWord;
begin
  if FLinkWord.Line = 0 then
  begin
    Exit;
  end;

  FLinkWord.Line := 0;
  FLinkWord.StartChar := 0;
  FLinkWord.EndChar := 0;

  Invalidate;
  UpdateMouseCursor;
end;

function TCustomTextEditor.HasLinkWord: Boolean;
begin
  Result := (FLinkWord.Line > 0) and (FLinkWord.EndChar > FLinkWord.StartChar);
end;

procedure TCustomTextEditor.UpdateCtrlLink(const AShift: TShiftState; const X, Y: Integer);
const
  NotCode = [ttAssemblerComment, ttBlockComment, ttLineComment, ttString, ttCharacter, ttNumber, ttHexNumber,
    ttReservedWord, ttAssemblerReservedWord, ttSymbol, ttDirective, ttWebLink, ttMailtoLink];
begin
  if not FCtrlClickLinks or (AShift * [ssCtrl, ssShift, ssAlt, ssLeft, ssRight, ssMiddle] <> [ssCtrl]) or
    FMouse.OverURI or (X <= FLeftMarginWidth) or not PtInRect(ClientRect, Point(X, Y)) then
  begin
    ClearLinkWord;
    Exit;
  end;

  var Position := PixelsToTextPosition(X, Y);
  if (Position.Line < 0) or (Position.Line >= FLines.Count) then
  begin
    ClearLinkWord;
    Exit;
  end;

  { the character under the pointer: a word's, not past the line's end }
  var LineText := FLines[Position.Line];
  if (Position.Char < 1) or (Position.Char > LineText.Length) or IsWordBreakChar(LineText[Position.Char]) then
  begin
    ClearLinkWord;
    Exit;
  end;

  var WordFirst := Position.Char;
  while (WordFirst > 1) and not IsWordBreakChar(LineText[WordFirst - 1]) do
    Dec(WordFirst);

  var WordAfter := Position.Char;
  while (WordAfter <= LineText.Length) and not IsWordBreakChar(LineText[WordAfter]) do
    Inc(WordAfter);

  { what the highlighter made of it: a name, not a comment, a string, a number or a reserved word }
  var Token := '';
  var TokenType := ttUnspecified;
  var TokenStart := 0;
  var Attribute: TTextEditorHighlighterAttribute := nil;
  if GetHighlighterAttributeAtRowColumn(GetPosition(WordFirst, Position.Line), Token, TokenType, TokenStart, Attribute) and
    (TokenType in NotCode) then
  begin
    ClearLinkWord;
    Exit;
  end;

  SetLinkWord(Position.Line + 1, WordFirst, WordAfter);
end;

function TCustomTextEditor.HitTest(const X, Y: Integer): TTextEditorHitTest;
begin
  { 주의: 차례가 <b>MouseDown 과 같아야</b> 한다 — 겹치는 자리에서 먼저 잡는 쪽이 다르면
    "본문"이라 답한 자리에서 미니맵이 반응하는 어긋남이 생긴다. }
  if FScrollHelper.VerticalVisible and PtInRect(GetVScrollBarHitRect, Point(X, Y)) then
    Exit(ehtScrollBar);

  if FScrollHelper.HorizontalVisible and PtInRect(GetHScrollBarHitRect, Point(X, Y)) then
    Exit(ehtScrollBar);

  if FSearch.Map.Visible and
    ((FSearch.Map.Align = saRight) and (X > Width - FSearch.Map.GetWidth) or
     (FSearch.Map.Align = saLeft) and (X <= FSearch.Map.GetWidth)) then
    Exit(ehtSearchMap);

  if FMinimap.Visible then
  begin
    var LMinimapLeft: Integer;
    var LMinimapRight: Integer;

    GetMinimapLeftRight(LMinimapLeft, LMinimapRight);

    if InRange(X, LMinimapLeft, LMinimapRight) then
      Exit(ehtMinimap);
  end;

  if IsRulerVisible and (Y <= FRuler.Height) then
    Exit(ehtRuler);

  { 주의: 4px 은 <b>일부러 둔 여유</b>다(MouseDown 과 같은 식) — 여백 경계에 걸친 클릭도 첫 글자를
    집게 하려는 것이고, 그 여유가 여기에도 있어야 두 곳의 답이 같다. }
  if X + 4 > FLeftMarginWidth then
    Exit(ehtText);

  Result := ehtLeftMargin;
end;

function TCustomTextEditor.IsMultiEditCaretFound(const ALine: Integer): Boolean;
var
  LIndex: Integer;
begin
  Result := False;

  if (meoShowActiveLine in FCaret.MultiEdit.Options) and Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0) then
  begin
    LIndex := 0;

    while LIndex < FMultiEdit.Carets.Count do
    begin
      if FMultiEdit.Carets[LIndex].ViewPosition.Row = ALine then
        Exit(True);

      Inc(LIndex);
    end;
  end;
end;

function TCustomTextEditor.IsWordSelected: Boolean;
var
  LLineText: string;
  LPText: PChar;
  LIndex: Integer;
begin
  Result := False;

  if FPosition.SelectionStart.Line <> FPosition.SelectionEnd.Line then
    Exit;

  LLineText := FLines[FPosition.SelectionStart.Line];

  if LLineText.IsEmpty then
    Exit;

  LPText := PChar(LLineText);
  LIndex := FPosition.SelectionStart.Char;

  Inc(LPText, LIndex - 1);

  while (LPText^ <> TControlCharacters.Null) and (LIndex < FPosition.SelectionEnd.Char) do
  begin
    if IsWordBreakChar(LPText^) then
      Exit;

    Inc(LPText);
    Inc(LIndex);
  end;

  Result := True;
end;

function TCustomTextEditor.LeftSpaceCount(const ALine: string): Integer;
var
  LPLine: PChar;
begin
  Result := 0;

  if ALine.IsEmpty then
    Exit;

  LPLine := PChar(ALine);

  while (LPLine^ > TControlCharacters.Null) and (LPLine^ <= TCharacters.Space) do
  begin
    if LPLine^ = TControlCharacters.Tab then
    begin
      if FLines.Columns then
      begin
        Inc(Result, FTabs.Width - Result mod FTabs.Width);
      end
      else
      begin
        Inc(Result, FTabs.Width);
      end;
    end
    else
    begin
      Inc(Result);
    end;

    Inc(LPLine);
  end;
end;

function TCustomTextEditor.NextWordPosition: TTextEditorTextPosition;
begin
  Result := NextWordPosition(TextPosition);
end;

function TCustomTextEditor.OpenClipboard: Boolean;
var
  LDelayStepMs: Integer;
begin
  Result := False;

  LDelayStepMs := TClipboardDefaults.DelayStepMs;

  for var LRetryCount := 1 to TClipboardDefaults.MaxRetries do
  try
    Clipboard.Open;
    Exit(True);
  except
    on Exception do
    if LRetryCount = TClipboardDefaults.MaxRetries then
      raise ETextEditorOpenClipboardException.Create(STextEditorCannotOpenClipboard + sDoubleLineBreak + SysErrorMessage(GetLastError))
    else
    begin
      Sleep(LDelayStepMs);
      Inc(LDelayStepMs, TClipboardDefaults.DelayStepMs);
    end;
  end;
end;

function TCustomTextEditor.NextWordPosition(const ATextPosition: TTextEditorTextPosition): TTextEditorTextPosition;
var
  LLine: string;

  function NextWord(var ATextPosition: TTextEditorTextPosition): Boolean;
  begin
    Inc(ATextPosition.Line);
    ATextPosition.Char := 1;

    LLine := FLines[ATextPosition.Line];

    Result := LLine.IsEmpty or IsWordBreakChar(LLine[ATextPosition.Char]);
  end;

var
  LLength: Integer;
begin
  Result := ATextPosition;

  if (Result.Line >= 0) and (Result.Line < FLines.Count) then
  begin
    LLine := FLines.TextLines[Result.Line];

    LLength := LLine.Length;

    if Result.Char > LLength then
    begin
      if NextWord(Result) then
        Result := NextWordPosition(Result);
    end
    else
    begin
      while (Result.Char <= LLength) and not IsWordBreakChar(LLine[Result.Char]) do
        Inc(Result.Char);

      if (Result.Char > LLength + 1) and (Result.Line < FLines.Count) then
      begin
        if NextWord(Result) then
          Result := NextWordPosition(Result);
      end
      else
      while (Result.Char <= LLength) and IsWordBreakChar(LLine[Result.Char]) do
        Inc(Result.Char);
    end;
  end
  else
  if not GetSelectionAvailable then
    Result := GetPosition(1, 0);
end;

function TCustomTextEditor.PixelsToViewPosition(const X, Y: Integer): TTextEditorViewPosition;
begin
  Result := PixelAndRowToViewPosition(X, GetSelectedRow(Y));
end;

function TCustomTextEditor.PixelAndRowToViewPosition(const X, ARow: Integer; const ALineText: string = ''): TTextEditorViewPosition;
var
  LRow, LCurrentRow, LXInEditor: Integer;
  LLineText: string;
  LFontStyles, LPreviousFontStyles: TFontStyles;
  LTextWidth, LCharsBefore, LLength: Integer;
  LHighlighterAttribute: TTextEditorHighlighterAttribute;
  LToken, LNextTokenText: string;
  LTokenWidth, LTokenLength: Integer;
  LPToken: PChar;
  LPreviousCharCount, LCharCount: Integer;
begin
  Result.Row := ARow;
  Result.Column := 1;

  if (FScrollHelper.HorizontalPosition = 0) and (X < FLeftMarginWidth) then
    Exit;

  LRow := ARow;
  LXInEditor := X + FScrollHelper.HorizontalPosition - FLeftMarginWidth + FPaintHelper.CharWidth shr 1 + 1;

  if FSimpleMode then
  begin
    Result.Column := LXInEditor div FPaintHelper.CharWidth + 1;
    Result.Row := ARow;
    Exit;
  end;

  // SC: 줄 바꿈 — 그 행 구간 안에서 그리기와 같은 오프셋으로 가장 가까운 글자 경계를 고른다. 행 끝 너머는 행 끝
  //   (이어지는 행이 있으면 경계 = 「행 끝 쪽」). 결합 문자·서로게이트 짝 가운데에는 서지 않는다.
  if PrepareWrapRows and (ARow >= 1) and (ARow <= FWrapRows.RowCount) then
  begin
    var LWrapRow := FWrapRows.Row(ARow - 1);
    var LWrapText := FLines[LWrapRow.Line];
    var LOffsets := WrapLineOffsets(LWrapRow.Line);
    var LStart := EnsureRange(LWrapRow.Start, 0, LWrapText.Length);
    var LEnd := EnsureRange(LWrapRow.Start + LWrapRow.Length, LStart, LWrapText.Length);
    if LWrapRow.WrapIndex >= FWrapRows.RowCountOf(LWrapRow.Line) - 1 then
    begin
      LEnd := LWrapText.Length;
    end;

    var LX := X + FScrollHelper.HorizontalPosition - FLeftMarginWidth - LWrapRow.IndentPx + LOffsets[LStart] -
      LineInsetPx(LWrapRow.Line);
    var LChar := LStart;
    while LChar < LEnd do
    begin
      var LNext := LChar + 1;
      while (LNext < LEnd) and (IsCombiningCharacter(@LWrapText[LNext + 1]) or LWrapText[LNext + 1].IsLowSurrogate) do
      begin
        Inc(LNext);
      end;

      if LX < (LOffsets[LChar] + LOffsets[LNext]) div 2 then
      begin
        Break;
      end;

      LChar := LNext;
    end;

    Result.Column := WrapViewCells(LWrapText, LChar) - WrapViewCells(LWrapText, LStart) + 1;
    Exit;
  end;

  // [SC] 접힌 범위 아래에서는 뷰 행 ≠ 글줄이다(줄 바꿈과 무관) — ViewPositionToPixels 와 같은 까닭.
  LRow := GetViewTextLineNumber(LRow);
  // [SC] 줄 들여 그리기(OnLineInset) — 글자가 그만큼 오른쪽에 그려졌으므로 누른 X 도 그만큼 당겨 잰다.
  var LInset := LineInsetPx(LRow - 1);
  Dec(LXInEditor, LInset);

  // [SC] 가변 행 높이 — 큰 줄은 ViewPositionToPixels 와 같은 오프셋으로 가장 가까운 글자 경계를 고른다.
  //   줄 끝 너머는 원래 길처럼 남은 폭을 (그 줄 배율의) 글자 폭으로 나눠 칸을 더한다.
  if ALineText.IsEmpty and (LRow >= 1) and (LRow <= FLines.Count) and (LineScale(LRow - 1) <> 1) then
  begin
    var LScaledText := FLines[LRow - 1];
    var LScaledOffsets := WrapLineOffsets(LRow - 1);
    var LScaledX := X + FScrollHelper.HorizontalPosition - FLeftMarginWidth - LInset;
    var LScaledChar := 0;
    while LScaledChar < LScaledText.Length do
    begin
      var LNext := LScaledChar + 1;
      while (LNext < LScaledText.Length) and (IsCombiningCharacter(@LScaledText[LNext + 1]) or
        LScaledText[LNext + 1].IsLowSurrogate) do
      begin
        Inc(LNext);
      end;

      if LScaledX < (LScaledOffsets[LScaledChar] + LScaledOffsets[LNext]) div 2 then
      begin
        Break;
      end;

      LScaledChar := LNext;
    end;

    Result.Column := WrapViewCells(LScaledText, LScaledChar) + 1;

    var LScaledCharWidth := Max(Round(FPaintHelper.CharWidth * LineScale(LRow - 1)), 1);
    if (LScaledChar = LScaledText.Length) and (LScaledX > LScaledOffsets[LScaledChar]) then
    begin
      Inc(Result.Column, (LScaledX - LScaledOffsets[LScaledChar]) div LScaledCharWidth);
    end;

    Exit;
  end;

  if ALineText.IsEmpty then
  begin
    LLineText := FLines.ExpandedStrings[LRow - 1];
  end
  else
  begin
    LLineText := ALineText;
  end;

  if LRow = 1 then
    FHighlighter.ResetRange
  else
    FHighlighter.SetRange(FLines.Ranges[LRow - 2]);

  FHighlighter.SetLine(LLineText);

  LCurrentRow := ARow;

  if FWordWrap.Active then
  while (LCurrentRow > 1) and (GetViewTextLineNumber(LCurrentRow - 1) = LRow) do
    Dec(LCurrentRow);

  LFontStyles := [];
  LPreviousFontStyles := [];
  LTextWidth := 0;
  LCharsBefore := 0;
  LLength := 0;
  LHighlighterAttribute := FHighlighter.TokenAttribute;

  if Assigned(LHighlighterAttribute) then
    LPreviousFontStyles := LHighlighterAttribute.FontStyles;

  FPaintHelper.SetStyle(LPreviousFontStyles);

  { 히트테스트도 같은 폭 모델을 써야 감춘 태그 위를 눌렀을 때 엉뚱한 글자를 짚지 않는다. }
  BeginConceal(LRow - 1, LLineText);
  try

  while not FHighlighter.EndOfLine do
  begin
    if LNextTokenText.IsEmpty then
      FHighlighter.GetToken(LToken)
    else
      LToken := LNextTokenText;

    LNextTokenText := '';
    LTokenLength := LToken.Length;

    LHighlighterAttribute := FHighlighter.TokenAttribute;

    if Assigned(LHighlighterAttribute) then
      LFontStyles := LHighlighterAttribute.FontStyles;

    if LFontStyles <> LPreviousFontStyles then
    begin
      FPaintHelper.SetStyle(LFontStyles);
      LPreviousFontStyles := LFontStyles;
    end;

    if FWordWrap.Active and (LCurrentRow < ARow) and (LLength + LTokenLength > FWordWrapLine.Length[LCurrentRow]) then
    begin
      LNextTokenText := Copy(LToken, FWordWrapLine.Length[LCurrentRow] - LLength + 1, LTokenLength);
      LTokenLength := FWordWrapLine.Length[LCurrentRow] - LLength;
      LToken := Copy(LToken, 1, LTokenLength);

      Inc(LCurrentRow);

      LLength := 0;
      LTextWidth := 0;

      Inc(LCharsBefore, GetTokenCharCount(LToken, LCharsBefore));

      Continue;
    end;

    if LCurrentRow = ARow then
    begin
      LTokenWidth := GetTokenWidth(LToken, LTokenLength, LCharsBefore);

      if (LXInEditor > 0) and (LTextWidth + LTokenWidth > LXInEditor) then
      begin
        LPToken := PChar(LToken);
        LCharCount := 0;
        LPreviousCharCount := 0;
        LTokenWidth := 0;

        { This is not an optimal solution but avoids unnecessary complexity. }
        while LTextWidth + LTokenWidth < LXInEditor do
        begin
          LPreviousCharCount := LCharCount;
          Inc(LCharCount);

          while True do
          begin
            Inc(LPToken);

            if (LPToken^ <> TControlCharacters.Null) and IsCombiningCharacter(LPToken) then
              Inc(LCharCount)
            else
              Break;
          end;

          LTokenWidth := GetTokenWidth(LToken, LCharCount, LCharsBefore, False, FHighlighter.RightToLeftToken);
        end;

        if FHighlighter.RightToLeftToken then
          Inc(Result.Column, LTokenLength - LPreviousCharCount)
        else
          Inc(Result.Column, LPreviousCharCount);

        Exit;
      end
      else
      begin
        LTextWidth := LTextWidth + LTokenWidth;
        Inc(Result.Column, LTokenLength);
      end;
    end;

    Inc(LLength, LTokenLength);
    Inc(LCharsBefore, GetTokenCharCount(LToken, LCharsBefore));

    FHighlighter.Next;
  end;

  if not FWordWrap.Active then
    Inc(Result.Column, (X + FScrollHelper.HorizontalPosition - FLeftMarginWidth - LTextWidth) div FPaintHelper.CharWidth);

  finally
    EndConceal;
  end;
end;

function TCustomTextEditor.PixelsToTextPosition(const X, Y: Integer): TTextEditorTextPosition;
var
  LViewPosition: TTextEditorViewPosition;
  LWordWrapLineLength: Integer;
begin
  LViewPosition := PixelsToViewPosition(X, Y);

  LViewPosition.Row := EnsureRange(LViewPosition.Row, 1, Max(FLineNumbers.Count, 1));

  if FWordWrap.Active and (Length(FWordWrapLine.ViewLength) > LViewPosition.Row) then
  begin
    LWordWrapLineLength := FWordWrapLine.ViewLength[LViewPosition.Row];

    if LWordWrapLineLength <> 0 then
      LViewPosition.Column := EnsureRange(LViewPosition.Column, 1, LWordWrapLineLength + 1);
  end;

  Result := ViewToTextPosition(LViewPosition);

  // 리거처(비례 셰이핑) 모드: 셀그리드 컬럼이 어긋나므로 X→컬럼을 DirectWrite 히트테스트로 재계산.
  // D2DLigatures 일 때만(셀그리드 무영향).
  if FD2DLigatures and not FWordWrap.Active and Assigned(FD2DRenderer) and
    (Result.Line >= 0) and (Result.Line < FLines.Count) then
  begin
    var LHitLine := FLines[Result.Line];
    var LRelX := X + FScrollHelper.HorizontalPosition - FLeftMarginWidth;
    if LRelX < 0 then
      LRelX := 0;
    Result.Char := EnsureRange(FD2DRenderer.XToCharIndex(LHitLine, LRelX) + 1, 1, LHitLine.Length + 1);
  end;
end;

function TCustomTextEditor.PreviousWordPosition: TTextEditorTextPosition;
begin
  Result := PreviousWordPosition(TextPosition);
end;

function TCustomTextEditor.PreviousWordPosition(const ATextPosition: TTextEditorTextPosition): TTextEditorTextPosition;
var
  LTextLine: string;
begin
  Result := ATextPosition;

  if (Result.Line >= 0) and (Result.Line < FLines.Count) then
  begin
    LTextLine := FLines.TextLines[Result.Line];

    Result.Char := Min(Result.Char, LTextLine.Length) - 1;

    if Result.Char <= 1 then
    begin
      if Result.Line > 0 then
        Dec(Result.Line)
      else
      if not GetSelectionAvailable then
        Result.Line := FLines.Count - 1;

      Result.Char := FLines.TextLines[Result.Line].Length + 1;
    end
    else
    begin
      while (Result.Char > 0) and IsWordBreakChar(LTextLine[Result.Char]) do
        Dec(Result.Char);

      if (Result.Char = 0) and (Result.Line > 0) then
      begin
        Dec(Result.Line);

        Result.Char := FLines.TextLines[Result.Line].Length;
        Result := PreviousWordPosition(Result);
      end
      else
      begin
        while (Result.Char > 1) and not IsWordBreakChar(LTextLine[Result.Char]) do
          Dec(Result.Char);

        if Result.Char > 1 then
          Inc(Result.Char);
      end;
    end;
  end;
end;

function TCustomTextEditor.ScanHighlighterRangesFrom(const AIndex: Integer): Integer;
var
  LProgress, LProgressInc: Int64;
  LProgressPositionInc: Integer;
  LCancelled: Boolean;
  LRange: TTextEditorRange;
begin
  Result := AIndex;

  if Result > FLines.Count then
    Exit;

  if Result = 0 then
    FHighlighter.ResetRange
  else
    FHighlighter.SetRange(FLines.Ranges[Result - 1]);

  LProgress := 0;
  LProgressInc := 0;
  LProgressPositionInc := 1;
  LCancelled := False;

  if FLines.ShowProgress then
  begin
    FLines.ProgressPosition := 0;
    FLines.ProgressType := ptProcessing;

    LProgressInc := Max(FLines.Count div 100, 1);
    LProgressPositionInc := Max(Round(100 / FLines.Count), 1);
  end;

  if FLines.Count > 0 then
  begin
    repeat
      with FLines.Items^[Result] do
      begin
        FHighlighter.SetLine(TextLine);
        FHighlighter.NextToEndOfLine;

        LRange := FHighlighter.Range;

        if Range = LRange then
          Exit;

        Range := LRange;
      end;

      Inc(Result);

      if FLines.ShowProgress and (Result > LProgress) then
      begin
        FLines.ProgressPosition := FLines.ProgressPosition + LProgressPositionInc;

        if Assigned(FEvents.OnLoadingProgress) then
          FEvents.OnLoadingProgress(Self, LCancelled)
        else
          Paint;

        if LCancelled then
          Exit;

        Inc(LProgress, LProgressInc);
      end;
    until Result >= FLines.Count;
  end;

  Dec(Result);
end;

procedure TCustomTextEditor.ShareHighlighter(const AValue: TTextEditorHighlighter);
begin
  if (AValue = nil) or (AValue = FHighlighter) then
  begin
    Exit;
  end;

  { 내 것이었으면 놓는다 — 빌린 것이었으면 남의 것이라 건드리지 않는다. }
  if not FHighlighterShared then
  begin
    FreeAndNil(FHighlighter);
  end;

  FHighlighter := AValue;
  FHighlighterShared := True;

  { 주의: <c>Lines</c> 는 <b>빌려 준 쪽의 것</b>으로 둔다 — 그것을 읽는 곳은
    <c>PrepareYAMLHighlighter</c> 하나뿐이고, 그 갈래는 애초에 나눠 쓸 수 없다
    (빌려 주는 쪽이 거른다). 여기서 내 Lines 로 덮으면 <b>다른 편집기의 정의가</b>
    내 글을 보고 바뀐다. }

  { 정의를 갈아 끼웠으니 이미 실린 글은 다시 훑는다 — 정의를 파일에서 읽을 때
    (<c>LoadFromStream</c> 의 끝) 하던 일과 같다. 빈 문서면 할 일이 없다. }
  if not Text.IsEmpty then
  begin
    RescanHighlighterRanges;
    InitCodeFolding;
  end;

  Invalidate;
end;

procedure TCustomTextEditor.RescanHighlighterRanges;
var
  LLastScan: Integer;
begin
  if FSimpleMode then
    Exit;

  LLastScan := 0;

  repeat
    LLastScan := ScanHighlighterRangesFrom(LLastScan);

    Inc(LLastScan);
  until LLastScan >= FLines.Count;

  { all of it is done: nothing is left for the next EndUpdate }
  var LFirstDirty, LLastDirty: Integer;
  FLines.TakeDirty(LFirstDirty, LLastDirty);
end;

function TCustomTextEditor.TextPositionToCharIndex(const ATextPosition: TTextEditorTextPosition): Integer;
var
  LLineCount, LIndex: Integer;
  LItem: TTextEditorStringRecord;
begin
  Result := 0;

  LLineCount := Min(FLines.Count, ATextPosition.Line);
  LIndex := 0;

  while LIndex < LLineCount do
  begin
    LItem := FLines.Items^[LIndex];

    Inc(Result, LItem.TextLine.Length);

    if sfLineBreakCR in LItem.Flags then
      Inc(Result);

    if sfLineBreakLF in LItem.Flags then
      Inc(Result);

    Inc(LIndex);
  end;

  Inc(Result, ATextPosition.Char - 1);
end;

procedure TCustomTextEditor.ActiveLineChanged(ASender: TObject);
begin
  if not (csLoading in ComponentState) then
    if (ASender is TTextEditorActiveLine) or (ASender is TTextEditorGlyph) then
      Invalidate;
end;

procedure TCustomTextEditor.AssignSearchEngine(const AEngine: TTextEditorSearchEngine);
begin
  if Assigned(FSearchEngine) and (FSearchEngine.Engine = AEngine) then
    Exit;

  if Assigned(FSearchEngine) then
  begin
    FSearchEngine.Free;
    FSearchEngine := nil;
  end;

  case AEngine of
    seNormal, seExtended:
      FSearchEngine := TTextEditorNormalSearch.Create(AEngine = seExtended);
    seRegularExpression:
      FSearchEngine := TTextEditorRegexSearch.Create;
    seWildCard:
      FSearchEngine := TTextEditorWildCardSearch.Create;
  end;

  FSearchEngine.Engine := AEngine;
end;

procedure TCustomTextEditor.AfterSetText(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  InitCodeFolding;
end;

procedure TCustomTextEditor.BeforeSetText(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  ClearCodeFolding;
end;

procedure TCustomTextEditor.BookmarkListChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  Invalidate;
end;

procedure TCustomTextEditor.BorderStyleChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  RecreateWnd;
end;

procedure TCustomTextEditor.BorderChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  BorderWidth := FBorder.Width;

  Invalidate;
end;

procedure TCustomTextEditor.CaretChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  FreeMultiCarets;
  ResetCaret;
end;

procedure TCustomTextEditor.CheckIfAtMatchingKeywords;
var
  LOpenKeyWord: Boolean;
  LIsKeyWord: Boolean;
  LNewFoldRange: TTextEditorCodeFoldingRange;
  LLine: Integer;
begin
  LIsKeyWord := IsKeywordAtCaretPosition(@LOpenKeyWord);
  LNewFoldRange := nil;
  LLine := FPosition.Text.Line + 1;

  if LIsKeyWord and LOpenKeyWord then
    LNewFoldRange := CodeFoldingRangeForLine(LLine)
  else
  if LIsKeyWord and not LOpenKeyWord then
    LNewFoldRange := CodeFoldingFoldRangeForLineTo(LLine);

  if LNewFoldRange <> FHighlightedFoldRange then
    FHighlightedFoldRange := LNewFoldRange;
end;

procedure TCustomTextEditor.CodeFoldingCollapse(const AFoldRange: TTextEditorCodeFoldingRange);
begin
  ClearMatchingPair;
  FLineNumbers.ResetCache := True;

  with AFoldRange do
  begin
    Collapsed := True;
    SetParentCollapsedOfSubCodeFoldingRanges(True, FoldRangeLevel);
  end;

  FCodeFoldings.AnyCollapsed := True;

  CheckIfAtMatchingKeywords;
  UpdateScrollBars;
  Repaint;
  DoFoldChanged; // SC: 비교 화면 좌우 접기 동기
end;

function TCustomTextEditor.IsAnyFoldingCollapsed: Boolean;
var
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
begin
  Result := False;

  for var LIndex := 0 to Length(FCodeFoldings.RangeFromLine) - 1 do
  begin
    LCodeFoldingRange := FCodeFoldings.RangeFromLine[LIndex];

    if Assigned(LCodeFoldingRange) and LCodeFoldingRange.Collapsed then
      Exit(True);
  end;
end;

procedure TCustomTextEditor.CodeFoldingExpand(const AFoldRange: TTextEditorCodeFoldingRange);
begin
  ClearMatchingPair;
  FLineNumbers.ResetCache := True;

  with AFoldRange do
  begin
    Collapsed := False;
    SetParentCollapsedOfSubCodeFoldingRanges(False, FoldRangeLevel);
  end;

  FCodeFoldings.AnyCollapsed := IsAnyFoldingCollapsed;

  CheckIfAtMatchingKeywords;
  UpdateScrollBars;
  Repaint;
  DoFoldChanged; // SC: 비교 화면 좌우 접기 동기
end;

procedure TCustomTextEditor.CodeFoldingLinesDeleted(const AFirstLine: Integer; const ACount: Integer);
var
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
begin
  if ACount > 0 then
  begin
    for var LIndex := AFirstLine + ACount - 1 downto AFirstLine do
    begin
      LCodeFoldingRange := CodeFoldingRangeForLine(LIndex);

      if Assigned(LCodeFoldingRange) then
        FCodeFoldings.AllRanges.Delete(LCodeFoldingRange);
    end;

    { 주의: <b>캐시 배열을 <u>통째로</u> 비운다</b>(크래시 2026-09-28: <c>D2DCollapsedFoldText</c> 에서 해제된
      fold 를 읽어 AV — ClearD2DFoldRanges 의 2026-09-16 크래시와 같은 모양). 위에서 해제한 fold 를
      <c>RangeFromLine</c>·<c>RangeToLine</c> 이 그대로 가리키고 있어, 다시 짓기 전에 <c>WM_PAINT</c> 가
      오면 그 칸을 읽었다. 문서를 크게 갈아 끼우는 편집(AI 도구·자동 교정·표 정렬·되돌리기)이 줄을
      지웠다 넣으며 이 조건을 만들었다.
      주의: 비운 뒤 <b>줄 번호를 옮기고 나서</b> 다시 짓는다 — 옮기기 전에 지으면 옛 줄 칸에 들어간다. }
    SetLength(FCodeFoldings.TreeLine, 0);
    SetLength(FCodeFoldings.RangeFromLine, 0);
    SetLength(FCodeFoldings.RangeToLine, 0);

    UpdateFoldingRanges(AFirstLine, -ACount);
    CodeFoldingResetCaches;
    LeftMarginChanged(Self);
  end;
end;

procedure TCustomTextEditor.UpdateColors;
begin
  Color := FColors.EditorBackground;

  FFonts.CodeFoldingHint.Color := FColors.CodeFoldingHintText;
  FFonts.CompletionProposal.Color := FColors.CompletionProposalForeground;
  FFonts.LineNumbers.Color := FColors.LeftMarginLineNumbers;
  FFonts.Ruler.Color := FColors.RulerNumbers;
  FFonts.Text.Color := FColors.EditorForeground;
end;

procedure TCustomTextEditor.ColorsChanged(ASender: TObject); //FI:O804: Method parameter 'ASender' is declared but never used
begin
  UpdateColors;

  Invalidate;
end;

procedure TCustomTextEditor.CodeFoldingResetCaches;
var
  LLength: Integer;
  LShowTreeLine: Boolean;
  LIndex: Integer;
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
begin
  if not IsCodeFoldingVisible then
    Exit;

  FCodeFoldings.Exists := False;

  LLength := FLines.Count + 1;

  SetLength(FCodeFoldings.TreeLine, 0);

  LShowTreeLine := cfoShowTreeLine in FCodeFolding.Options;

  if LShowTreeLine then
    SetLength(FCodeFoldings.TreeLine, LLength);

  SetLength(FCodeFoldings.RangeFromLine, 0);
  SetLength(FCodeFoldings.RangeFromLine, LLength);
  SetLength(FCodeFoldings.RangeToLine, 0);
  SetLength(FCodeFoldings.RangeToLine, LLength);

  LIndex := FCodeFoldings.AllRanges.AllCount - 1;

  while LIndex >= 0 do
  begin
    LCodeFoldingRange := FCodeFoldings.AllRanges[LIndex];

    // 배열 길이는 LLength(유효 인덱스 0..LLength-1) — 보존된 사용자 fold 가 편집(줄 삭제) 직후
    // 일시적으로 줄 범위를 벗어날 수 있으므로 FromLine/ToLine 모두 엄격히 경계 검사한다
    if Assigned(LCodeFoldingRange) and not LCodeFoldingRange.ParentCollapsed and (LCodeFoldingRange.FromLine <> LCodeFoldingRange.ToLine) and
      (LCodeFoldingRange.FromLine > 0) and (LCodeFoldingRange.FromLine < LLength) then
    begin
      FCodeFoldings.RangeFromLine[LCodeFoldingRange.FromLine] := LCodeFoldingRange;
      FCodeFoldings.Exists := True;

      if LCodeFoldingRange.Collapsable and (LCodeFoldingRange.ToLine > 0) and (LCodeFoldingRange.ToLine < LLength) then
        FCodeFoldings.RangeToLine[LCodeFoldingRange.ToLine] := LCodeFoldingRange;
    end;

    Dec(LIndex);
  end;

  if LShowTreeLine then
  begin
    LIndex := 1;

    while LIndex < LLength do
    begin
      LCodeFoldingRange := FCodeFoldings.RangeFromLine[LIndex];

      Inc(LIndex);

      // 이름 있는 region fold 는 트리선을 그리지 않는다(글리프만) — 문장 폴딩 선과의 겹침 방지.
      if Assigned(LCodeFoldingRange) and LCodeFoldingRange.TreeLineVisible then
      while (LIndex < LLength) and (FCodeFoldings.RangeToLine[LIndex] <> LCodeFoldingRange) do
      begin
        FCodeFoldings.TreeLine[LIndex] := True;
        Inc(LIndex);
      end;
    end;
  end;
end;

procedure TCustomTextEditor.CodeFoldingOnChange(const AEvent: TTextEditorCodeFoldingChanges);
begin
  if AEvent = fcVisible then
  begin
    if IsCodeFoldingVisible then
      InitCodeFolding
    else
      ExpandAll;
  end;

  FLeftMarginWidth := GetLeftMarginWidth;
  FCodeFoldings.DelayTimer.Interval := FCodeFolding.DelayInterval;

  Invalidate;
end;

procedure TCustomTextEditor.CompletionProposalTimerHandler(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  FCompletionProposalTimer.Enabled := False;

  DoExecuteCompletionProposal(True);
end;

procedure TCustomTextEditor.ComputeScroll(const APoint: TPoint);
var
  LCursorIndex: Integer;
  LScrollBoundsLeft, LScrollBoundsRight: Integer;
  LScrollBounds: TRect;
begin
  if FMouse.IsScrolling then
  begin
    if not PtInRect(ClientRect, APoint) then
    begin
      FMouse.ScrollTimer.Enabled := False;
      Exit;
    end;

    LCursorIndex := GetMouseScrollCursorIndex;

    case LCursorIndex of
      TMouseWheelScrollCursors.NorthWest, TMouseWheelScrollCursors.West, TMouseWheelScrollCursors.SouthWest:
        FScrollHelper.Delta.X := (APoint.X - FMouse.ScrollingPoint.X) div FPaintHelper.CharWidth - 1;
      TMouseWheelScrollCursors.NorthEast, TMouseWheelScrollCursors.East, TMouseWheelScrollCursors.SouthEast:
        FScrollHelper.Delta.X := (APoint.X - FMouse.ScrollingPoint.X) div FPaintHelper.CharWidth + 1;
    else
      FScrollHelper.Delta.X := 0;
    end;

    case LCursorIndex of
      TMouseWheelScrollCursors.NorthWest, TMouseWheelScrollCursors.North, TMouseWheelScrollCursors.NorthEast:
        FScrollHelper.Delta.Y := (APoint.Y - FMouse.ScrollingPoint.Y) div GetLineHeight - 1;
      TMouseWheelScrollCursors.SouthWest, TMouseWheelScrollCursors.South, TMouseWheelScrollCursors.SouthEast:
        FScrollHelper.Delta.Y := (APoint.Y - FMouse.ScrollingPoint.Y) div GetLineHeight + 1;
    else
      FScrollHelper.Delta.Y := 0;
    end;

    FMouse.ScrollTimer.Enabled := (FScrollHelper.Delta.X <> 0) or (FScrollHelper.Delta.Y <> 0);
  end
  else
  begin
    if not MouseCapture and not Dragging then
    begin
      FScrollHelper.Timer.Enabled := False;
      Exit;
    end;

    LScrollBoundsLeft := FLeftMarginWidth;
    LScrollBoundsRight := LScrollBoundsLeft + FScrollHelper.PageWidth + 4;
    LScrollBounds := Bounds(LScrollBoundsLeft, 0, LScrollBoundsRight, FLineNumbers.VisibleCount * GetLineHeight);

    DeflateMinimapAndSearchMapRect(LScrollBounds);

    if FBorder.Style = bsNone then
      InflateRect(LScrollBounds, -2, -2);

    if APoint.X < LScrollBounds.Left then
      FScrollHelper.Delta.X := (APoint.X - LScrollBounds.Left) div FPaintHelper.CharWidth - 1
    else
      if APoint.X >= LScrollBounds.Right then
      begin
        FScrollHelper.Delta.X := (APoint.X - LScrollBounds.Right) div FPaintHelper.CharWidth + 1;
      end
      else
      begin
        FScrollHelper.Delta.X := 0;
      end;

    if APoint.Y < LScrollBounds.Top then
      FScrollHelper.Delta.Y := (APoint.Y - LScrollBounds.Top) div GetLineHeight - 1
    else
      if APoint.Y >= LScrollBounds.Bottom then
      begin
        FScrollHelper.Delta.Y := (APoint.Y - LScrollBounds.Bottom) div GetLineHeight + 1;
      end
      else
      begin
        FScrollHelper.Delta.Y := 0;
      end;

    FScrollHelper.Timer.Enabled := (FScrollHelper.Delta.X <> 0) or (FScrollHelper.Delta.Y <> 0);
  end;
end;

procedure TCustomTextEditor.DeflateMinimapAndSearchMapRect(var ARect: TRect);
begin
  if FMinimap.Align = maRight then
    ARect.Right := Width - FMinimap.GetWidth
  else
    ARect.Left := FMinimap.GetWidth;

  if FSearch.Map.Align = saRight then
    Dec(ARect.Right, FSearch.Map.GetWidth)
  else
    Inc(ARect.Left, FSearch.Map.GetWidth);
end;

procedure TCustomTextEditor.SetLine(const ALine: Integer; const ALineText: string);
begin
  if eoTrimTrailingSpaces in Options then
  begin
    FLines[ALine] := Vcl.TextEditor.Utils.TrimRight(ALineText);
  end
  else
  begin
    FLines[ALine] := ALineText;
  end;
end;

// SC: 픽셀 스크롤 — 줄 간격은 줄 높이의 일부라 행 배치가 캐시한 줄 위치를 낡게 만든다. 필드 직접 쓰기였던 것을
//   세터로 바꿔 배치를 무효화한다(SizeOrFontChanged 가 맨 앞에서 무효화하고 보이는 줄 수·스크롤바도 다시 잰다).
procedure TCustomTextEditor.SetLineSpacing(const AValue: Integer);
begin
  if FLineSpacing = AValue then
  begin
    Exit;
  end;

  FLineSpacing := AValue;
  SizeOrFontChanged(False);
  Invalidate;
end;

procedure TCustomTextEditor.AddUndoDelete(const ACaretPosition: TTextEditorTextPosition;
  const ASelectionStartPosition, ASelectionEndPosition: TTextEditorTextPosition;
  const AChangeText: string; SelectionMode: TTextEditorSelectionMode; AChangeBlockNumber: Integer = 0);
begin
  DecCharacterCount(AChangeText);

  FUndoList.AddChange(crDelete, ACaretPosition, ASelectionStartPosition, ASelectionEndPosition, AChangeText,
    SelectionMode, AChangeBlockNumber);
end;

procedure TCustomTextEditor.AddUndoInsert(const ACaretPosition: TTextEditorTextPosition;
  const ASelectionStartPosition, ASelectionEndPosition: TTextEditorTextPosition;
  const AChangeText: string; SelectionMode: TTextEditorSelectionMode; AChangeBlockNumber: Integer = 0);
begin
  IncCharacterCount(AChangeText);

  FUndoList.AddChange(crInsert, ACaretPosition, ASelectionStartPosition, ASelectionEndPosition, AChangeText,
    SelectionMode, AChangeBlockNumber);
end;

procedure TCustomTextEditor.AddUndoPaste(const ACaretPosition: TTextEditorTextPosition;
  const ASelectionStartPosition, ASelectionEndPosition: TTextEditorTextPosition;
  const AChangeText: string; SelectionMode: TTextEditorSelectionMode; AChangeBlockNumber: Integer = 0);
begin
  IncCharacterCount(AChangeText);

  FUndoList.AddChange(crPaste, ACaretPosition, ASelectionStartPosition, ASelectionEndPosition, AChangeText,
    SelectionMode, AChangeBlockNumber);
end;

procedure TCustomTextEditor.DeleteChar;
var
  LTextPosition: TTextEditorTextPosition;
  LLineText, LOriginalLineText, LHelper, LSpaceBuffer: string;
  LLength, LSpaceCount: Integer; // SC: 줄 바꿈 — 옛 증분 블록만 쓰던 LWidth·LCharAtCursor 를 뺐다
begin
  LTextPosition := TextPosition;

  if GetSelectionAvailable then
  begin
    SetSelectedTextEmpty;
    FLineNumbers.ResetCache := True;
  end
  else
  begin
    LLineText := FLines[LTextPosition.Line];
    LOriginalLineText := LLineText;
    LLength := LLineText.Length;

    if LTextPosition.Char <= LLength then
    begin
      LHelper := Copy(LLineText, LTextPosition.Char, 1);

      Delete(LLineText, LTextPosition.Char, 1);
      SetLine(LTextPosition.Line, LLineText);

      AddUndoDelete(LTextPosition, LTextPosition, GetPosition(LTextPosition.Char + 1, LTextPosition.Line), LHelper, smNormal);
      // SC: 줄 바꿈 — 행 정보를 직접 고치던 블록을 걷었다. SetLine 의 LinesPutted 가 그 줄을 다시 나눈다(RewrapLines).
    end
    else
    if LTextPosition.Line < FLines.Count - 1 then
    begin
      FUndoList.BeginBlock;
      try
        LSpaceCount := LTextPosition.Char - 1 - LLength;
        LSpaceBuffer := StringOfChar(TCharacters.Space, LSpaceCount);

        if LSpaceCount > 0 then
          AddUndoInsert(LTextPosition, GetPosition(LTextPosition.Char - LSpaceCount, LTextPosition.Line),
            GetPosition(LTextPosition.Char, LTextPosition.Line), '', smNormal);

        with LTextPosition do
        begin
          Char := 1;
          Line := Line + 1;
        end;

        AddUndoDelete(LTextPosition, TextPosition, LTextPosition, FLines.GetLineBreak(LTextPosition.Line), smNormal);

        FLines[LTextPosition.Line - 1] := LLineText + LSpaceBuffer + FLines[LTextPosition.Line];
        FLines.LineState[LTextPosition.Line - 1] := lsModified;
        FLines.Delete(LTextPosition.Line);
      finally
        FUndoList.EndBlock;
      end;

      FLineNumbers.ResetCache := True;
    end;

    if FSearch.Enabled and not FSearch.SearchText.IsEmpty and
      ((Pos(FSearch.SearchText, LOriginalLineText) > 0) or (Pos(FSearch.SearchText, LLineText) > 0)) then
      SearchAll;
  end;
end;

procedure TCustomTextEditor.DeleteLine;
var
  LTextPosition: TTextEditorTextPosition;
  LTextLine: string;
  LTextBeginPosition, LTextEndPosition: TTextEditorTextPosition;
begin
  BeginUpdate;
  try
    LTextPosition := TextPosition;

    FUndoList.BeginBlock;
    try
      FUndoList.AddChange(crCaret, LTextPosition, SelectionStartPosition, SelectionEndPosition, '', smNormal);

      LTextLine := FLines[LTextPosition.Line];

      if FLines.Count = 1 then
      begin
        LTextBeginPosition := GetPosition(1, LTextPosition.Line);
        LTextEndPosition := GetPosition(LTextLine.Length + 1, LTextPosition.Line);
      end
      else
      if LTextPosition.Line < FLines.Count - 1 then
      begin
        LTextBeginPosition := GetPosition(1, LTextPosition.Line);
        LTextEndPosition := GetPosition(1, LTextPosition.Line + 1);
        LTextLine := LTextLine + FLines.DefaultLineBreak
      end
      else
      begin
        LTextBeginPosition := GetPosition(FLines.StringLength(LTextPosition.Line - 1) + 1,
          Max(LTextPosition.Line - 1, 0));
        LTextEndPosition := GetPosition(LTextLine.Length + 1, LTextPosition.Line);
        LTextLine := FLines.DefaultLineBreak + LTextLine;
      end;

      FLines.Delete(LTextPosition.Line);

      LTextPosition.Line := Min(Max(LTextPosition.Line, 0), FLines.Count - 1);
      LTextPosition.Char := FLines[LTextPosition.Line].Length + 1;

      TextPosition := LTextPosition;

      AddUndoDelete(LTextPosition, LTextBeginPosition, LTextEndPosition, LTextLine, smNormal);

      SetSelectionStartPosition(LTextPosition);
    finally
      FUndoList.EndBlock;
    end;

    if Assigned(FEvents.OnAfterDeleteLine) then
      FEvents.OnAfterDeleteLine(Self);
  finally
    EndUpdate;
  end;
end;

procedure TCustomTextEditor.DeleteText(const ACommand: TTextEditorCommand);

  function DeleteWord(const ATextPosition: TTextEditorTextPosition): TTextEditorTextPosition;
  var
    LPChar: PChar;

    function SelectNextLine(var ATextPosition: TTextEditorTextPosition): Boolean;
    begin
      Result := True;

      if not Assigned(LPChar) or (LPChar^ = TControlCharacters.Null) then
      begin
        if ATextPosition.Line + 1 < FLines.Count then
        begin
          Inc(ATextPosition.Line);
          ATextPosition.Char := 1;
        end;

        Exit;
      end;

      Result := False;
    end;

  var
    LTextLine: string;
  begin
    Result := ATextPosition;

    if (Result.Char >= 1) and (Result.Line < FLines.Count) then
    begin
      LTextLine := FLines[Result.Line];

      if Result.Char > LTextLine.Length then
        Exit;

      LPChar := @LTextLine[Result.Char];

      if SelectNextLine(Result) then
        Exit;

      if IsWordBreakChar(LPChar^) then
      begin
        while (LPChar^ <> TControlCharacters.Null) and IsWordBreakChar(LPChar^) do
        begin
          Inc(LPChar);
          Inc(Result.Char);
        end;

        SelectNextLine(Result);
      end
      else
      while (LPChar^ <> TControlCharacters.Null) and not IsWordBreakChar(LPChar^) do
      begin
        Inc(LPChar);
        Inc(Result.Char);
      end;
    end;
  end;

var
  LTextPosition: TTextEditorTextPosition;
  LBeginCaretPosition, LEndCaretPosition: TTextEditorTextPosition;
  LSelectionStartPosition, LSelectionEndPosition: TTextEditorTextPosition;
  LLineText, LHelper: string;
  LIndex: Integer;
begin
  LTextPosition := TextPosition;
  LBeginCaretPosition := LTextPosition;
  LSelectionStartPosition := SelectionStartPosition;
  LSelectionEndPosition := SelectionEndPosition;
  LLineText := FLines[LBeginCaretPosition.Line];

  case ACommand of
    TKeyCommands.DeleteWord:
      begin
        LBeginCaretPosition := LTextPosition;
        LEndCaretPosition := DeleteWord(LTextPosition);
      end;
    TKeyCommands.DeleteWordBackward:
      begin
        LBeginCaretPosition := WordStart(LTextPosition);
        LEndCaretPosition := LTextPosition;
      end;
    TKeyCommands.DeleteWordForward:
      begin
        LBeginCaretPosition := LTextPosition;
        LEndCaretPosition := WordEnd(LTextPosition);
      end;
    TKeyCommands.DeleteWhitespaceBackward:
      begin
        LBeginCaretPosition := LTextPosition;
        LIndex := LBeginCaretPosition.Char - 1;

        while (LIndex > 0) and LLineText[LIndex].IsWhiteSpace do
        begin
          Dec(LBeginCaretPosition.Char);
          Dec(LIndex);
        end;

        LEndCaretPosition := LTextPosition;
      end;
    TKeyCommands.DeleteWhitespaceForward:
      begin
        LBeginCaretPosition := LTextPosition;
        LEndCaretPosition := LTextPosition;
        LIndex := LEndCaretPosition.Char;

        while (LIndex <= LLineText.Length) and LLineText[LIndex].IsWhiteSpace do
        begin
          Inc(LEndCaretPosition.Char);
          Inc(LIndex);
        end;
      end;
    TKeyCommands.DeleteBeginningOfLine:
      begin
        LBeginCaretPosition.Char := 1;
        LEndCaretPosition := LTextPosition;
      end;
  else
    LEndCaretPosition.Char := LLineText.Length + 1;
    LEndCaretPosition.Line := LBeginCaretPosition.Line;
  end;

  if not IsSamePosition(LBeginCaretPosition, LEndCaretPosition) then
  begin
    FUndoList.BeginBlock;
    try
      SetSelectionStartPosition(LBeginCaretPosition);
      SetSelectionEndPosition(LEndCaretPosition);
      FSelection.ActiveMode := smNormal;

      LHelper := SelectedText;

      DoSelectedText('');

      FUndoList.AddChange(crSelection, LTextPosition, LSelectionStartPosition, LSelectionEndPosition, '', smNormal);
      AddUndoDelete(LBeginCaretPosition, LBeginCaretPosition, LEndCaretPosition, LHelper, smNormal);
    finally
      FUndoList.EndBlock;

      SelectionEndPosition := SelectionStartPosition;
    end;
  end;
end;

procedure TCustomTextEditor.DoBackspace;
var
  LTextPosition, LCaretNewPosition: TTextEditorTextPosition;
  LLineText, LOriginalLineText: string;
  LLength: Integer;
  LSpaceCount1, LSpaceCount2: Integer;
  LBackCounterLine: Integer;
  LViewPosition: TTextEditorViewPosition;
  LFoldRange: TTextEditorCodeFoldingRange;
  LVisualSpaceCount1, LVisualSpaceCount2: Integer;
  LText, LSpaceBuffer: string;
  LCharPosition: Integer;
  LChar: Char; // SC: 줄 바꿈 — 옛 증분 블록만 쓰던 LCharAtCursor·LWidth 를 뺐다
begin
  BeginUpdate;
  try
    LTextPosition := TextPosition;

    FUndoList.BeginBlock;
    try
      FUndoList.AddChange(crCaret, LTextPosition, SelectionStartPosition, SelectionEndPosition, '', smNormal);

      if GetSelectionAvailable or FMultiEdit.SelectionAvailable then
      begin
        if FSyncEdit.Visible then
        begin
          if LTextPosition.Char < FSyncEdit.EditBeginPosition.Char then
            Exit;

          FSyncEdit.MoveEndPositionChar(-FPosition.SelectionEnd.Char + FPosition.SelectionStart.Char);
        end;

        SetSelectedTextEmpty;

        FLineNumbers.ResetCache := True;
      end
      else
      begin
        if FSyncEdit.Visible then
        begin
          if LTextPosition.Char <= FSyncEdit.EditBeginPosition.Char then
            Exit;

          FSyncEdit.MoveEndPositionChar(-1);
        end;

        LLineText := FLines[LTextPosition.Line];
        LOriginalLineText := LLineText;
        LLength := LLineText.Length;

        if LTextPosition.Char > LLength + 1 then
        begin
          if LLength > 0 then
            SetTextCaretX(LLength + 1)
          else
          begin
            LSpaceCount1 := LTextPosition.Char - 1;
            LSpaceCount2 := 0;

            if LSpaceCount1 > 0 then
            begin
              LBackCounterLine := LTextPosition.Line;

              if (eoTrimTrailingSpaces in Options) and (LLength = 0) then
              while LBackCounterLine >= 0 do
              begin
                LSpaceCount2 := LeftSpaceCount(FLines[LBackCounterLine]);

                if LSpaceCount2 < LSpaceCount1 then
                  Break;

                Dec(LBackCounterLine);
              end
              else
              while LBackCounterLine >= 0 do
              begin
                LSpaceCount2 := LeftSpaceCount(FLines[LBackCounterLine]);

                if LSpaceCount2 < LSpaceCount1 then
                  Break;

                Dec(LBackCounterLine);
              end;

              if (LBackCounterLine = -1) and (LSpaceCount2 > LSpaceCount1) then
                LSpaceCount2 := 0;
            end;

            if LSpaceCount2 = LSpaceCount1 then
              LSpaceCount2 := 0;

            SetTextCaretX(LTextPosition.Char - (LSpaceCount1 - LSpaceCount2));
            FLineNumbers.ResetCache := True;
          end;
        end
        else
        if LTextPosition.Char = 1 then
        begin
          if LTextPosition.Line > 0 then
          begin
            LCaretNewPosition.Line := LTextPosition.Line - 1;
            LCaretNewPosition.Char := FLines[LTextPosition.Line - 1].Length + 1;

            AddUndoDelete(LTextPosition, LCaretNewPosition, LTextPosition, FLines.GetLineBreak(LTextPosition.Line), smNormal);

            if eoTrimTrailingSpaces in Options then
              LLineText := Vcl.TextEditor.Utils.TrimRight(LLineText);

            FLines[LCaretNewPosition.Line] := FLines[LCaretNewPosition.Line] + LLineText;
            FLines.Delete(LTextPosition.Line);

            LViewPosition := TextToViewPosition(LCaretNewPosition);
            LFoldRange := CodeFoldingFoldRangeForLineTo(LViewPosition.Row);

            if Assigned(LFoldRange) and LFoldRange.Collapsed then
            begin
              LCaretNewPosition.Line := LFoldRange.FromLine - 1;

              Inc(LCaretNewPosition.Char, FLines[LCaretNewPosition.Line].Length + 1);
            end;

            TextPosition := LCaretNewPosition;
            FLineNumbers.ResetCache := True;
          end;
        end
        else
        begin
          LSpaceCount1 := LeftSpaceCount(LLineText);
          LSpaceCount2 := 0;

          if (LLineText[LTextPosition.Char - 1] <= TCharacters.Space) and (LSpaceCount1 = LTextPosition.Char - 1) and
            not (Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0)) then
          begin
            // 멀티캐럿일 때는 스마트 언인덴트(탭 단위 삭제)를 건너뛰고 plain 1칸 삭제 → 줄마다 균일.
            LVisualSpaceCount1 := GetLeadingExpandedLength(LLineText);
            LVisualSpaceCount2 := 0;
            LBackCounterLine := LTextPosition.Line - 1;

            while LBackCounterLine >= 0 do
            begin
              LText := FLines.TextLines[LBackCounterLine];
              LVisualSpaceCount2 := GetLeadingExpandedLength(LText);

              if LVisualSpaceCount2 < LVisualSpaceCount1 then
              begin
                LSpaceCount2 := LeftSpaceCount(LText);
                Break;
              end;

              Dec(LBackCounterLine);
            end;

            if (LBackCounterLine = -1) and (LSpaceCount2 > LSpaceCount1) then
              LSpaceCount2 := 0;

            if LSpaceCount2 = LSpaceCount1 then
              LSpaceCount2 := 0;

            if LSpaceCount2 > 0 then
            begin
              LCharPosition := LTextPosition.Char - 2;

              LLength := GetLeadingExpandedLength(LLineText, LCharPosition);

              while (LCharPosition > 0) and (LLength > LVisualSpaceCount2) do
              begin
                Dec(LCharPosition);
                LLength := GetLeadingExpandedLength(LLineText, LCharPosition);
              end;

              LText := Copy(LLineText, LCharPosition + 1, LSpaceCount1 - LCharPosition);

              Delete(LLineText, LCharPosition + 1, LSpaceCount1 - LCharPosition);

              AddUndoDelete(LTextPosition, GetPosition(LCharPosition + 1, LTextPosition.Line), LTextPosition, LText, smNormal);

              LSpaceBuffer := '';

              if LVisualSpaceCount2 - LLength > 0 then
                LSpaceBuffer := StringOfChar(TCharacters.Space, LVisualSpaceCount2 - LLength);

              Insert(LSpaceBuffer, LLineText, LCharPosition + 1);

              FLines[LTextPosition.Line] := LLineText;

              SetTextCaretX(LCharPosition + LSpaceBuffer.Length + 1);
            end
            else
            begin
              LVisualSpaceCount2 := LVisualSpaceCount1 - (LVisualSpaceCount1 mod FTabs.Width);

              if LVisualSpaceCount2 = LVisualSpaceCount1 then
                LVisualSpaceCount2 := Max(LVisualSpaceCount2 - FTabs.Width, 0);

              LCharPosition := LTextPosition.Char - 2;
              LLength := GetLeadingExpandedLength(LLineText, LCharPosition);

              while (LCharPosition > 0) and (LLength > LVisualSpaceCount2) do
              begin
                Dec(LCharPosition);
                LLength := GetLeadingExpandedLength(LLineText, LCharPosition);
              end;

              LText := Copy(LLineText, LCharPosition + 1, LSpaceCount1 - LCharPosition);
              Delete(LLineText, LCharPosition + 1, LSpaceCount1 - LCharPosition);

              AddUndoDelete(LTextPosition, GetPosition(LCharPosition + 1, LTextPosition.Line), LTextPosition, LText, smNormal);

              FLines[LTextPosition.Line] := LLineText;

              SetTextCaretX(LCharPosition + 1);
            end;

            FLineNumbers.ResetCache := True;
          end
          else
          begin
            LChar := LLineText[LTextPosition.Char - 1];
            LCharPosition := 1;

            if LChar.IsSurrogate then
              LCharPosition := 2;

            LText := Copy(LLineText, LTextPosition.Char - LCharPosition, LCharPosition);

            AddUndoDelete(LTextPosition, GetPosition(LTextPosition.Char - LCharPosition, LTextPosition.Line), LTextPosition,
              LText, smNormal);

            Delete(LLineText, LTextPosition.Char - LCharPosition, LCharPosition);
            FLines[LTextPosition.Line] := LLineText;

            // SC: 줄 바꿈 — 행 정보를 직접 고치던 블록 대신 그 줄만 다시 나눈다. BeginUpdate 안이라 LinesPutted 가
            //   건너뛰므로 여기서 부른다 — 아래 TextPosition 이 새 행으로 캐럿 자리를 잡아야 한다.
            RewrapLines(LTextPosition.Line + 1, LTextPosition.Line + 1);

            if GetKeyState(vkShift) >= 0 then
            begin
              Dec(LTextPosition.Char, LCharPosition);
              TextPosition := LTextPosition;
            end;
          end;
        end;

        if FSearch.Enabled and not FSearch.SearchText.IsEmpty and
          ((Pos(FSearch.SearchText, LOriginalLineText) > 0) or (Pos(FSearch.SearchText, LLineText) > 0)) then
          SearchAll;
      end;

      if FSyncEdit.Visible then
        DoSyncEdit;
    finally
      FUndoList.EndBlock;
    end;
  finally
    EndUpdate;
  end;
end;

procedure TCustomTextEditor.DoBlockComment;
var
  LLength: Integer;
  LTextPosition: TTextEditorTextPosition;
  LSelectionStartPosition, LSelectionEndPosition: TTextEditorTextPosition;
  LBeginLine, LEndLine: Integer;
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
  LIndex, LCommentIndex: Integer;
  LLineText, LSpaces: string;
  LSpaceCount: Integer;
  LDeleteComment: Boolean;
  LComment: string;
  LPosition: Integer;
begin
  LLength := Length(FHighlighter.Comments.BlockComments);

  if LLength > 0 then
  begin
    BeginUpdate;
    try
      LTextPosition := TextPosition;
      LSelectionStartPosition := SelectionStartPosition;
      LSelectionEndPosition := SelectionEndPosition;

      if GetSelectionAvailable then
      begin
        LBeginLine := LSelectionStartPosition.Line;
        LEndLine := LSelectionEndPosition.Line;
      end
      else
      begin
        LBeginLine := LTextPosition.Line;
        LEndLine := LTextPosition.Line;
      end;

      for LIndex := LBeginLine to LEndLine do
      begin
        LCodeFoldingRange := CodeFoldingRangeForLine(LIndex + 1);

        if Assigned(LCodeFoldingRange) and LCodeFoldingRange.Collapsed then
          CodeFoldingExpand(LCodeFoldingRange);
      end;

      LIndex := 0;
      LCommentIndex := -2;
      LLineText := FLines.TextLines[LBeginLine];
      LSpaceCount := LeftSpaceCount(LLineText);
      LSpaces := Copy(LLineText, 1, LSpaceCount);

      LLineText := Vcl.TextEditor.Utils.TrimLeft(LLineText);

      if not LLineText.IsEmpty then
      while LIndex < LLength - 1 do
      begin
        if Pos(FHighlighter.Comments.BlockComments[LIndex], LLineText) = 1 then
        begin
          LCommentIndex := LIndex;
          Break;
        end;

        Inc(LIndex, 2);
      end;

      FUndoList.BeginBlock;
      try
        FUndoList.AddChange(crCaret, LTextPosition, LTextPosition, LTextPosition, '', smNormal);

        LDeleteComment := False;

        if LCommentIndex <> -2 then
        begin
          LDeleteComment := True;
          LComment := FHighlighter.Comments.BlockComments[LCommentIndex];

          AddUndoDelete(LTextPosition, GetPosition(LSpaceCount + 1, LBeginLine),
            GetPosition(LSpaceCount + LComment.Length + 1, LBeginLine), LComment, FSelection.ActiveMode);

          LLineText := Copy(LLineText, LComment.Length + 1, LLineText.Length);
        end;

        Inc(LCommentIndex, 2);

        LComment := '';

        if LCommentIndex < LLength - 1 then
          LComment := FHighlighter.Comments.BlockComments[LCommentIndex];

        LLineText := LSpaces + LComment + LLineText;

        FLines.Strings[LBeginLine] := LLineText;

        AddUndoInsert(LTextPosition, GetPosition(1 + LSpaceCount, LBeginLine), GetPosition(1 + LSpaceCount + LComment.Length, LBeginLine), '', FSelection.ActiveMode);

        Inc(LCommentIndex);

        LLineText := FLines.TextLines[LEndLine];
        LSpaceCount := LeftSpaceCount(LLineText);
        LSpaces := Copy(LLineText, 1, LSpaceCount);
        LLineText := Vcl.TextEditor.Utils.TrimLeft(LLineText);

        if LDeleteComment and not LLineText.IsEmpty then
        begin
          LComment := FHighlighter.Comments.BlockComments[LCommentIndex - 2];

          LPosition := LLineText.Length - LComment.Length + 1;

          if (LPosition > 0) and (Pos(LComment, LLineText) = LPosition) then
          begin
            AddUndoDelete(LTextPosition, GetPosition(LSpaceCount + LLineText.Length - LComment.Length + 1, LEndLine),
              GetPosition(LSpaceCount + LLineText.Length + 1, LEndLine), LComment, FSelection.ActiveMode);

            LLineText := Copy(LLineText, 1, LLineText.Length - LComment.Length);
          end;
        end;

        if (LCommentIndex > 0) and (LCommentIndex < LLength) then
        begin
          LComment := FHighlighter.Comments.BlockComments[LCommentIndex];
        end
        else
        begin
          LComment := '';
        end;

        LLineText := LSpaces + LLineText + LComment;
        FLines.Strings[LEndLine] := LLineText;

        AddUndoInsert(LTextPosition, GetPosition(LLineText.Length - LComment.Length + 1, LEndLine),
          GetPosition(LLineText.Length + LComment.Length + 1, LEndLine), '', FSelection.ActiveMode);
      finally
        FUndoList.EndBlock;
      end;

      TextPosition := LTextPosition;
      FPosition.SelectionStart := LSelectionStartPosition;
      FPosition.SelectionEnd := LSelectionEndPosition;
    finally
      EndUpdate;
    end;
  end;
end;

{ the closing character typed where it was put in by itself: the caret goes past it, no second one ('a' was 'a'') }
function TCustomTextEditor.TypeOverAutoClosed(const AChar: Char): Boolean;
begin
  Result := False;

  if (FAutoClosed = nil) or (FOvertypeMode <> omInsert) or GetSelectionAvailable or FSyncEdit.Visible or
    (Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0)) then
    Exit;

  var LPosition := TextPosition;
  var LLine := FLines[LPosition.Line];
  var LTail := LLine.Length - LPosition.Char + 1;

  while FAutoClosed <> nil do
  begin
    var LClosed := FAutoClosed[High(FAutoClosed)];

    { left behind: on another line, or the caret is past it }
    if (LClosed.Line <> LPosition.Line) or (LClosed.Tail > LTail) then
    begin
      SetLength(FAutoClosed, Length(FAutoClosed) - 1);
      Continue;
    end;

    if (LClosed.Tail = LTail) and (LClosed.Token = AChar) and (LTail > 0) and (LLine[LPosition.Char] = AChar) then
    begin
      SetLength(FAutoClosed, Length(FAutoClosed) - 1);
      LPosition.Char := LPosition.Char + 1;
      TextPosition := LPosition;
      Result := True;
    end;

    Exit;
  end;
end;

procedure TCustomTextEditor.DoChar(const AChar: Char);
var
  LTextPosition: TTextEditorTextPosition;

  procedure InitializeCurrentLine;
  begin
    if LTextPosition.Line = 0 then
      FHighlighter.ResetRange
    else
      FHighlighter.SetRange(FLines.Ranges[LTextPosition.Line - 1]);

    FHighlighter.SetLine(FLines[LTextPosition.Line]);
  end;

var
  LSelectionAvailable: Boolean;
  LLineText: string;
  LLength, LSpaceCount1: Integer;
  LSpaceBuffer: string;
  LCharCount: Integer;
  LBlockStartPosition: TTextEditorTextPosition;
  LCloseToken: string;
  LMatchingPairToken: TTextEditorMatchingPairToken;
  LTokenCount: Integer;
  LToken, LHelper: string; // SC: 줄 바꿈 — 옛 증분 블록만 쓰던 LWidth·LCharAtCursor 를 뺐다
begin
  LTextPosition := TextPosition;

  if (AChar = TCharacters.Space) and AddSnippet(seSpace, LTextPosition) then
    Exit;

  if AChar > TCharacters.Space then
    Inc(FCharacterCount.Value);

  if TypeOverAutoClosed(AChar) then
    Exit;

  LSelectionAvailable := GetSelectionAvailable or FMultiEdit.SelectionAvailable;

  if LSelectionAvailable then
    BeginUpdate;

  FUndoList.BeginBlock(3);
  try
    if LSelectionAvailable then
    begin
      if FSyncEdit.Visible then
        FSyncEdit.MoveEndPositionChar(-FPosition.SelectionEnd.Char + FPosition.SelectionStart.Char + 1);

      SetSelectedTextEmpty(AChar);
    end
    else
    begin
      if (rmoAutoLineBreak in FRightMargin.Options) and (FViewPosition.Column > FRightMargin.Position) then
      begin
        DoLineBreak;
        LTextPosition.Char := 1;
        Inc(LTextPosition.Line);
      end;

      if FSyncEdit.Visible then
        FSyncEdit.MoveEndPositionChar(1);

      LLineText := FLines[LTextPosition.Line];
      LLength := LLineText.Length;
      LSpaceCount1 := 0;

      if LLength < LTextPosition.Char - 1 then
      begin
        LCharCount := LTextPosition.Char - LLength - 1 - Ord(FOvertypeMode);

        if toTabsToSpaces in FTabs.Options then
          LSpaceBuffer := StringOfChar(TCharacters.Space, LCharCount)
        else
        if AllWhiteUpToTextPosition(LTextPosition, LLineText, LLength) then
          LSpaceBuffer := StringOfChar(TControlCharacters.Tab, LCharCount div FTabs.Width) +
            StringOfChar(TCharacters.Space, LCharCount mod FTabs.Width)
        else
          LSpaceBuffer := StringOfChar(TCharacters.Space, LCharCount);

        LSpaceCount1 := LSpaceBuffer.Length;
      end;

      LBlockStartPosition := LTextPosition;

      if FOvertypeMode = omInsert then
      begin
        LCloseToken := '';

        if FMatchingPairs.AutoComplete then
        begin
          for var LIndex := 0 to FHighlighter.MatchingPairs.Count - 1 do
          begin
            LMatchingPairToken := PTextEditorMatchingPairToken(FHighlighter.MatchingPairs[LIndex])^;

            if (LMatchingPairToken.OpenToken = AChar) and (LMatchingPairToken.CloseToken = AChar) then
            begin
              InitializeCurrentLine;

              LTokenCount := 0;

              with FHighlighter do
              while not EndOfLine and (LTextPosition.Char > TokenPosition + TokenLength) do
              begin
                GetToken(LToken);

                if AChar = LToken then
                  Inc(LTokenCount);

                Next;
              end;

              if LTokenCount mod 2 = 0 then
              begin
                LCloseToken := LMatchingPairToken.CloseToken;
                Break;
              end;
            end
            else
            if LMatchingPairToken.OpenToken = AChar then
            begin
              LCloseToken := LMatchingPairToken.CloseToken;
              Break;
            end
            else
            if (LMatchingPairToken.OpenToken.Length > 1) and
              (LMatchingPairToken.OpenToken[LMatchingPairToken.OpenToken.Length] = AChar) and
              (WordAtTextPosition(GetPosition(LTextPosition.Char - 1, LTextPosition.Line)) + AChar = LMatchingPairToken.OpenToken) then
            begin
              LCloseToken := LMatchingPairToken.CloseToken;
              Break;
            end;
          end;
        end;

        if LSpaceCount1 > 0 then
          LLineText := LLineText + LSpaceBuffer + AChar + LCloseToken
        else
          Insert(AChar + LCloseToken, LLineText, LTextPosition.Char);

        FLines[LTextPosition.Line] := LLineText;
        FLines.ExcludeFlag(LTextPosition.Line, sfEmptyLine);

        if LSpaceCount1 > 0 then
        begin
          LTextPosition.Char := LLength + LSpaceCount1 + 2;
          AddUndoInsert(GetPosition(LLength + 1, LTextPosition.Line), GetPosition(LLength + 1, LTextPosition.Line),
            GetPosition(LLength + LSpaceCount1 + 2  + LCloseToken.Length, LTextPosition.Line), '', smNormal);
          FLines.LineState[LTextPosition.Line] := lsModified;
        end
        else
        begin
          LTextPosition.Char := LTextPosition.Char + 1;
          AddUndoInsert(LBlockStartPosition, LBlockStartPosition,
            GetPosition(LTextPosition.Char + LCloseToken.Length, LTextPosition.Line), '', smNormal);
          FLines.LineState[LTextPosition.Line] := lsModified;
        end;

        if LCloseToken.Length = 1 then
        begin
          var LClosed: TTextEditorAutoClosed;
          LClosed.Line := LTextPosition.Line;
          LClosed.Tail := FLines[LTextPosition.Line].Length - LTextPosition.Char + 1;
          LClosed.Token := LCloseToken[1];
          FAutoClosed := FAutoClosed + [LClosed];
        end;

        FUndoList.AddChange(crSelection, LTextPosition, LBlockStartPosition, LBlockStartPosition, '', smNormal);
      end
      else
      begin
        LHelper := '';

        if LTextPosition.Char <= LLength then
          LHelper := Copy(LLineText, LTextPosition.Char, 1);

        if LTextPosition.Char <= LLength then
          LLineText[LTextPosition.Char] := AChar
        else
        if LSpaceCount1 > 0 then
        begin
          LSpaceBuffer[LSpaceCount1] := AChar;
          LLineText := LLineText + LSpaceBuffer;
        end
        else
          LLineText := LLineText + AChar;

        FLines[LTextPosition.Line] := LLineText;
        FLines.ExcludeFlag(LTextPosition.Line, sfEmptyLine);

        if LSpaceCount1 > 0 then
        begin
          LTextPosition.Char := LLength + LSpaceCount1 + 1;

          AddUndoInsert(LTextPosition, GetPosition(LLength + 1, LTextPosition.Line),
            GetPosition(LLength + LSpaceCount1 + 1, LTextPosition.Line), '', smNormal);

          FLines.LineState[LTextPosition.Line] := lsModified;
        end
        else
        begin
          LTextPosition.Char := LTextPosition.Char + 1;

          AddUndoInsert(LTextPosition, LBlockStartPosition, LTextPosition, LHelper, smNormal);

          FLines.LineState[LTextPosition.Line] := lsModified;
        end;
      end;

      // SC: 줄 바꿈 — 행 정보를 직접 고치던 블록(넘침을 PageWidth 로 판정해 들여쓰기·오른쪽 여백 폭을 몰랐다)을
      //   걷었다. FLines[] 대입의 LinesPutted 가 그 줄을 다시 나눈다(RewrapLines).
      TextPosition := LTextPosition;
    end;
  finally
    FUndoList.EndBlock;

    if LSelectionAvailable then
      EndUpdate
    else
    begin
      if FSearch.Enabled and not FSearch.SearchText.IsEmpty and (Pos(FSearch.SearchText, LLineText) > 0) then
        SearchAll;

      if FSyncEdit.Visible then
        DoSyncEdit;
    end;
  end;
end;

procedure TCustomTextEditor.DoCutToClipboard;
var
  LText: string;
begin
  if not ReadOnly and (GetSelectionAvailable or FMultiEdit.SelectionAvailable) then
  begin
    AutoCursor;

    BeginUpdate;
    FUndoList.BeginBlock;
    try
      if FMultiEdit.SelectionAvailable then
      begin
        LText := GetMultiCaretSelectedText;
      end
      else
      begin
        LText := SelectedText;
      end;

      DoCopyToClipboard(LText);
      SetSelectedTextEmpty;
    finally
      FUndoList.EndBlock;
      EndUpdate;
    end;
  end;
end;

procedure TCustomTextEditor.DoEditorBottom(const ACommand: TTextEditorCommand);
var
  LTextPosition, LCaretNewPosition: TTextEditorTextPosition;
begin
  LTextPosition := TextPosition;

  with LCaretNewPosition do
  begin
    Char := 1;
    Line := FLines.Count - 1;

    if Line > 0 then
      Char := FLines.TextLines[Line].Length + 1;
  end;

  MoveCaretAndSelection(LTextPosition, LCaretNewPosition, ACommand = TKeyCommands.SelectionEditorBottom);
end;

procedure TCustomTextEditor.DoEditorTop(const ACommand: TTextEditorCommand);
var
  LTextPosition, LCaretNewPosition: TTextEditorTextPosition;
begin
  LCaretNewPosition := GetPosition(1, 0);

  MoveCaretAndSelection(LTextPosition, LCaretNewPosition, ACommand = TKeyCommands.SelectionEditorTop);
end;

procedure TCustomTextEditor.DoToggleSelectedCase(const ACommand: TTextEditorCommand);

  procedure AnsiKeywordsCase(const AValue: string; const ACommand: TTextEditorCommand);
  var
    LStringList: TStringList;
    LOldPattern, LNewPattern: string;
    LSearchItem: PTextEditorSearchItem;
  begin
    FReplace.Options := [roReplaceAll, roWholeWordsOnly];
    FReplace.Engine := seNormal;

    FUndoList.BeginBlock(7);

    LStringList := TStringList.Create;
    try
      FHighlighter.GetKeywords(LStringList);

      for var LIndex := LStringList.Count - 1 downto 0 do
      begin
        LOldPattern := LStringList[LIndex];

        case ACommand of
          TKeyCommands.KeywordsUpperCase:
            LNewPattern := AnsiUpperCase(LOldPattern);
          TKeyCommands.KeywordsLowerCase:
            LNewPattern := AnsiLowerCase(LOldPattern);
          TKeyCommands.KeywordsTitleCase:
            LNewPattern := TitleCase(LOldPattern);
        end;

        SearchAll(LOldPattern);

        for var LItemIndex := FSearch.Items.Count - 1 downto 0 do
        begin
          LSearchItem := PTextEditorSearchItem(FSearch.Items.Items[LItemIndex]);

          SelectionStartPosition := LSearchItem.BeginTextPosition;
          SelectionEndPosition := LSearchItem.EndTextPosition;

          ReplaceSelectedText(LNewPattern, LOldPattern);
        end;
      end;
    finally
      LStringList.Free;

      FSearch.ClearItems;
      FUndoList.EndBlock;
    end;
  end;

var
  LOldBlockBeginPosition, LOldBlockEndPosition, LOldCaretPosition: TTextEditorTextPosition;
  LSelectedText: string;
begin
  Assert((ACommand >= TKeyCommands.UpperCase) and (ACommand <= TKeyCommands.KeywordsTitleCase));

  LOldBlockBeginPosition := SelectionStartPosition;
  LOldBlockEndPosition := SelectionEndPosition;
  LOldCaretPosition := TextPosition;
  try
    LSelectedText := SelectedText;

    if not LSelectedText.IsEmpty then
    begin
      case ACommand of
        TKeyCommands.UpperCase, TKeyCommands.UpperCaseBlock:
          LSelectedText := AnsiUpperCase(LSelectedText);
        TKeyCommands.LowerCase, TKeyCommands.LowerCaseBlock:
          LSelectedText := AnsiLowerCase(LSelectedText);
        TKeyCommands.AlternatingCase, TKeyCommands.AlternatingCaseBlock:
          LSelectedText := ToggleCase(LSelectedText);
        TKeyCommands.SentenceCase:
          LSelectedText := AnsiUpperCase(LSelectedText[1]) + AnsiLowerCase(Copy(LSelectedText, 2));
        TKeyCommands.TitleCase:
          LSelectedText := TitleCase(LSelectedText);
        TKeyCommands.KeywordsUpperCase, TKeyCommands.KeywordsLowerCase, TKeyCommands.KeywordsTitleCase:
          AnsiKeywordsCase(LSelectedText, ACommand);
      end;

      if ACommand <= TKeyCommands.TitleCase then
      begin
        FUndoList.BeginBlock;
        try
          SetSelectedTextEmpty(LSelectedText);
        finally
          FUndoList.EndBlock;
        end;
      end;
    end;
  finally
    SelectionStartPosition := LOldBlockBeginPosition;
    SelectionEndPosition := LOldBlockEndPosition;
    TextPosition := LOldCaretPosition;
  end;
end;

procedure TCustomTextEditor.DoEndKey(const ASelection: Boolean);
var
  LTextPosition, LEndOfLineCaretPosition: TTextEditorTextPosition;
  LLineText: string;
  LPLine: PChar;
  LChar: Integer;
begin
  LTextPosition := TextPosition;

  // SC: 줄 바꿈 — End 두 단계: 이어지는 행이 있는 행에서는 먼저 그 행 끝(행 끝 쪽), 이미 거기면 아래 줄 끝 규칙.
  if PrepareWrapRows and (ViewPosition.Row >= 1) and (ViewPosition.Row <= FWrapRows.RowCount) then
  begin
    var LWrapRow := FWrapRows.Row(ViewPosition.Row - 1);
    var LIsLastRow := LWrapRow.WrapIndex >= FWrapRows.RowCountOf(LWrapRow.Line) - 1;
    if not LIsLastRow and not FCaretAtRowEnd then
    begin
      MoveCaretAndSelection(LTextPosition, GetPosition(LWrapRow.Start + LWrapRow.Length + 1, LWrapRow.Line), ASelection,
        True);
      Exit;
    end;

  end;

  LLineText := FLines[LTextPosition.Line];
  LEndOfLineCaretPosition := GetPosition(LLineText.Length + 1, LTextPosition.Line);
  LPLine := PChar(LLineText);

  Inc(LPLine, LEndOfLineCaretPosition.Char - 2);

  LChar := LEndOfLineCaretPosition.Char;

  while (LPLine^ > TControlCharacters.Null) and (LPLine^ <= TCharacters.Space) do
  begin
    Dec(LChar);
    Dec(LPLine);
  end;

  if LTextPosition.Char < LChar then
    LEndOfLineCaretPosition.Char := LChar;

  MoveCaretAndSelection(LTextPosition, LEndOfLineCaretPosition, ASelection);
end;

{$IFDEF BASENCODING}
procedure TCustomTextEditor.Decode(const ACoding: TTextEditorCoding);
var
  LText: string;
  LBytes: TBytes;
begin
  BeginUpdate;
  FUndoList.BeginBlock;
  try
    FUndoList.AddChange(crCaret, TextPosition, SelectionStartPosition, SelectionStartPosition, '',
      FSelection.ActiveMode);

    if not SelectionAvailable then
      SelectAll;

    case ACoding of
      eASCIIDecimal:
        LText := TNetEncoding.ASCIIDecimal.Decode(SelectedText);
      eBase32:
        LText := TNetEncoding.Base32.Decode(SelectedText);
      eBase64:
        LText := TNetEncoding.Base64NoLineBreaks.Decode(SelectedText);
      eBase64WithLineBreaks:
        LBytes := TNetEncoding.Base64.Decode(FLines.Encoding.GetBytes(SelectedText));
      eBase85:
        LText := TNetEncoding.Base85.Decode(SelectedText);
      eBase91:
        LText := TNetEncoding.Base91.Decode(SelectedText);
      eBase128:
        LText := TNetEncoding.Base128.Decode(SelectedText);
      eBase256:
        LText := TNetEncoding.Base256.Decode(SelectedText);
      eBase1024:
        LText := TNetEncoding.Base1024.Decode(SelectedText);
      eBase4096:
        LText := TNetEncoding.Base4096.Decode(SelectedText);
      eBinary:
        LText := TNetEncoding.Binary.Decode(SelectedText);
      eHex:
        if FLines.Encoding = TEncoding.BigEndianUnicode then
          LText := TNetEncoding.HexBigEndian.Decode(SelectedText)
        else
        if FLines.Encoding = TEncoding.Unicode then
          LText := TNetEncoding.HexLittleEndian.Decode(SelectedText)
        else
          LText := TNetEncoding.Hex.Decode(SelectedText);
      eHexWithoutSpaces:
        if FLines.Encoding = TEncoding.BigEndianUnicode then
          LText := TNetEncoding.HexBigEndianWithoutSpaces.Decode(SelectedText)
        else
        if FLines.Encoding = TEncoding.Unicode then
          LText := TNetEncoding.HexLittleEndianWithoutSpaces.Decode(SelectedText)
        else
          LText := TNetEncoding.HexWithoutSpaces.Decode(SelectedText);
      eHTML:
        LBytes := TNetEncoding.HTML.Decode(FLines.Encoding.GetBytes(SelectedText));
      eOctal:
        LText := TNetEncoding.Octal.Decode(SelectedText);
      eRotate5:
        LText := TNetEncoding.Rotate5.Decode(SelectedText);
      eRotate13:
        LText := TNetEncoding.Rotate13.Decode(SelectedText);
      eRotate18:
        LText := TNetEncoding.Rotate18.Decode(SelectedText);
      eRotate47:
        LText := TNetEncoding.Rotate47.Decode(SelectedText);
      eURL:
        LBytes := TNetEncoding.URL.Decode(FLines.Encoding.GetBytes(SelectedText));
    end;

    case ACoding of
      eBase64WithLineBreaks, eHTML, eURL:
        LText := FLines.Encoding.GetString(LBytes);
    end;

    if not LText.IsEmpty then
      SetSelectedTextEmpty(LText);
  finally
    FUndoList.EndBlock;
    EndUpdate;
  end;
end;

procedure TCustomTextEditor.Encode(const ACoding: TTextEditorCoding);
var
  LText: string;
  LBytes: TBytes;
begin
  BeginUpdate;
  FUndoList.BeginBlock;
  try
    FUndoList.AddChange(crCaret, TextPosition, SelectionStartPosition, SelectionStartPosition, '',
      FSelection.ActiveMode);

    if not SelectionAvailable then
      SelectAll;

    case ACoding of
      eASCIIDecimal:
        LText := TNetEncoding.ASCIIDecimal.Encode(SelectedText);
      eBase32:
        LText := TNetEncoding.Base32.Encode(SelectedText);
      eBase64:
        LText := TNetEncoding.Base64NoLineBreaks.Encode(SelectedText);
      eBase64WithLineBreaks:
        LBytes := TNetEncoding.Base64.Encode(FLines.Encoding.GetBytes(SelectedText));
      eBase85:
        LText := TNetEncoding.Base85.Encode(SelectedText);
      eBase91:
        LText := TNetEncoding.Base91.Encode(SelectedText);
      eBase128:
        LText := TNetEncoding.Base128.Encode(SelectedText);
      eBase256:
        LText := TNetEncoding.Base256.Encode(SelectedText);
      eBase1024:
        LText := TNetEncoding.Base1024.Encode(SelectedText);
      eBase4096:
        LText := TNetEncoding.Base4096.Encode(SelectedText);
      eBinary:
        LText := TNetEncoding.Binary.Encode(SelectedText);
      eHex:
        if FLines.Encoding = TEncoding.BigEndianUnicode then
          LText := TNetEncoding.HexBigEndian.Encode(SelectedText)
        else
        if FLines.Encoding = TEncoding.Unicode then
          LText := TNetEncoding.HexLittleEndian.Encode(SelectedText)
        else
          LText := TNetEncoding.Hex.Encode(SelectedText);
      eHexWithoutSpaces:
        if FLines.Encoding = TEncoding.BigEndianUnicode then
          LText := TNetEncoding.HexBigEndianWithoutSpaces.Encode(SelectedText)
        else
        if FLines.Encoding = TEncoding.Unicode then
          LText := TNetEncoding.HexLittleEndianWithoutSpaces.Encode(SelectedText)
        else
          LText := TNetEncoding.HexWithoutSpaces.Encode(SelectedText);
      eHTML:
        LBytes := TNetEncoding.HTML.Encode(FLines.Encoding.GetBytes(SelectedText));
      eOctal:
        LText := TNetEncoding.Octal.Encode(SelectedText);
      eRotate5:
        LText := TNetEncoding.Rotate5.Encode(SelectedText);
      eRotate13:
        LText := TNetEncoding.Rotate13.Encode(SelectedText);
      eRotate18:
        LText := TNetEncoding.Rotate18.Encode(SelectedText);
      eRotate47:
        LText := TNetEncoding.Rotate47.Encode(SelectedText);
      eURL:
        LBytes := TNetEncoding.URL.Encode(FLines.Encoding.GetBytes(SelectedText));
    end;

    case ACoding of
      eBase64WithLineBreaks, eHTML, eURL:
        LText := FLines.Encoding.GetString(LBytes);
    end;

    if not LText.IsEmpty then
      SetSelectedTextEmpty(LText);
  finally
    FUndoList.EndBlock;
    EndUpdate;
  end;
end;
{$ENDIF}

procedure TCustomTextEditor.GoToMatchingPair;
begin
  if not FMatchingPairs.Active or FSyncEdit.Visible or FMatchingPairs.Active and (FMatchingPair.Current = trNotFound) then
    Exit;

  if IsSamePosition(FMatchingPair.CurrentMatch.OpenTokenPos, TextPosition) then
  begin
    TextPosition := FMatchingPair.CurrentMatch.CloseTokenPos;
  end
  else
  begin
    TextPosition := FMatchingPair.CurrentMatch.OpenTokenPos;
  end;
end;

procedure TCustomTextEditor.GoToNextBookmark;
var
  LTextPosition: TTextEditorTextPosition;
  LMark: TTextEditorMark;
begin
  LTextPosition := TextPosition;

  for var LIndex := 0 to FBookmarkList.Count - 1 do
  begin
    LMark := FBookmarkList.Items[LIndex];

    if (LMark.Line > LTextPosition.Line) or (LMark.Line = LTextPosition.Line) and (LMark.Char > LTextPosition.Char) then
    begin
      GoToBookmark(LMark.Index);
      Exit;
    end;
  end;

  if FBookmarkList.Count > 0 then
    GoToBookmark(FBookmarkList.Items[0].Index);
end;

procedure TCustomTextEditor.GoToPreviousBookmark;
var
  LTextPosition: TTextEditorTextPosition;
  LMark: TTextEditorMark;
begin
  LTextPosition := TextPosition;

  for var LIndex := FBookmarkList.Count - 1 downto 0 do
  begin
    LMark := FBookmarkList.Items[LIndex];

    if (LMark.Line < LTextPosition.Line) or (LMark.Line = LTextPosition.Line) and (LMark.Char < LTextPosition.Char) then
    begin
      GoToBookmark(LMark.Index);
      Exit;
    end;
  end;

  if FBookmarkList.Count > 0 then
  begin
    LMark := TTextEditorMark(FBookmarkList.Items[FBookmarkList.Count - 1]);
    GoToBookmark(LMark.Index);
  end;
end;

procedure TCustomTextEditor.DoHomeKey(const ASelection: Boolean);
var
  LAfterTextPosition, LBeforeTextPosition: TTextEditorTextPosition;
  LViewPosition: TTextEditorViewPosition;
  LLineText: string;
  LChar: Integer;
begin
  LBeforeTextPosition := TextPosition;

  // SC: 줄 바꿈 — Home 두 단계(원장 판정): 이어지는 행에서는 먼저 그 행 처음, 이미 거기거나 첫 행이면
  //   기존 스마트 Home(들여쓰기 뒤 → 들여쓰기 처음, 그 앞 → 줄 처음). 행 처음으로만 가던 옛 분기는 줄 처음에
  //   닿을 길이 없었다.
  LViewPosition := ViewPosition;
  var LWrapRow := Default(TWrapRow);
  if PrepareWrapRows and (LViewPosition.Row >= 1) and (LViewPosition.Row <= FWrapRows.RowCount) then
  begin
    LWrapRow := FWrapRows.Row(LViewPosition.Row - 1);
  end;

  if (LWrapRow.WrapIndex > 0) and (LBeforeTextPosition.Char - 1 <> LWrapRow.Start) then
  begin
    LAfterTextPosition := GetPosition(LWrapRow.Start + 1, LWrapRow.Line);
  end
  else
  begin
    LLineText := FLines[LBeforeTextPosition.Line];

    LChar := 1;

    while (LChar <= LLineText.Length) and LLineText[LChar].IsWhiteSpace do
      Inc(LChar);

    if LBeforeTextPosition.Char <= LChar then
      LChar := 1;

    LAfterTextPosition := GetPosition(LChar, LBeforeTextPosition.Line);
  end;

  MoveCaretAndSelection(LBeforeTextPosition, LAfterTextPosition, ASelection);
end;

procedure TCustomTextEditor.DoImeStr(const AData: Pointer);
var
  LLength: Integer;
  LValue: string;
begin
  LLength := StrLen(PChar(AData));

  SetString(LValue, PChar(AData), LLength);

  InsertText(LValue);
end;

procedure TCustomTextEditor.DoLeftMarginAutoSize;
var
  LWidth: Integer;
begin
  if not Assigned(Parent) then
    Exit;

  if FLeftMargin.Autosize then
  begin
    if FLeftMargin.LineNumbers.Visible then
      FLeftMargin.AutosizeDigitCount(FLines.Count);

    FPaintHelper.SetBaseFont(FFonts.LineNumbers);

    LWidth := FLeftMargin.RealLeftMarginWidth(FPaintHelper.CharWidth);

    FLeftMarginCharWidth := FPaintHelper.CharWidth;

    FPaintHelper.SetBaseFont(FFonts.Text);

    if FLeftMargin.Width <> LWidth then
    begin
      FLeftMargin.OnChange := nil;
      FLeftMargin.Width := LWidth;
      FLeftMargin.OnChange := LeftMarginChanged;

      FScrollHelper.PageWidth := GetScrollPageWidth;

      if HandleAllocated then
      begin
        if FWordWrap.Active then
        begin
          FLineNumbers.ResetCache := True;

          UpdateScrollBars;
        end;

        // 거터 폭이 바뀌면 텍스트 시작 X 가 이동 — 즉시 다시 그려 낡은 레이아웃 잔상을 막는다.
        Invalidate;
      end;
    end;

    FLeftMarginWidth := GetLeftMarginWidth;
  end;
end;

procedure TCustomTextEditor.DoLineBreak(const AAddSpaceBuffer: Boolean = True);

  function GetSpaceBuffer(const ASpaceCount: Integer): string;
  begin
    Result := '';

    if eoAutoIndent in FOptions then
    begin
      if toTabsToSpaces in FTabs.Options then
      begin
        Result := StringOfChar(TCharacters.Space, ASpaceCount);
      end
      else
      begin
        Result := StringOfChar(TControlCharacters.Tab, ASpaceCount div FTabs.Width) +
          StringOfChar(TCharacters.Space, ASpaceCount mod FTabs.Width);
      end;
    end;
  end;

var
  LTextPosition: TTextEditorTextPosition;
  LLineText: string;
  LLength: Integer;
  LSpaceCount1: Integer;
  LSpaceBuffer: string;
begin
  LTextPosition := TextPosition;

  if AddSnippet(seEnter, LTextPosition) then
    Exit;

  FUndoList.BeginBlock(4);
  try
    if GetSelectionAvailable then
    begin
      SetSelectedTextEmpty;
      LTextPosition := TextPosition;
    end;

    FUndoList.AddChange(crCaret, LTextPosition, LTextPosition, LTextPosition, '', smNormal);

    LLineText := FLines[LTextPosition.Line];
    LLength := LLineText.Length;

    DoTrimTrailingSpaces(LTextPosition.Line);

    if LLength > 0 then
    begin
      with FLines.Items^[LTextPosition.Line] do
      begin
        if FLines.LineBreak in [lbCRLF, lbCR] then
          Include(Flags, sfLineBreakCR);

        if FLines.LineBreak in [lbCRLF, lbLF] then
          Include(Flags, sfLineBreakLF);
      end;

      if LLength >= LTextPosition.Char then
      begin
        if LTextPosition.Char > 1 then
        begin
          { A line break after the first char and before the end of the line. }
          LSpaceCount1 := LeftSpaceCount(LLineText);
          if AAddSpaceBuffer then
          begin
            LSpaceBuffer := GetSpaceBuffer(LSpaceCount1);
          end
          else
          begin
            LSpaceBuffer := '';
          end;

          FLines[LTextPosition.Line] := Copy(LLineText, 1, LTextPosition.Char - 1);

          LLineText := Copy(LLineText, LTextPosition.Char, MaxInt);

          AddUndoDelete(LTextPosition, LTextPosition, GetPosition(LTextPosition.Char + LLineText.Length, LTextPosition.Line), LLineText, smNormal);

          if (eoAutoIndent in FOptions) and (LSpaceCount1 > 0) then
            LLineText := LSpaceBuffer + LLineText;

          FLines.Insert(LTextPosition.Line + 1, LLineText);

          FUndoList.AddChange(crLineBreak, GetPosition(1, LTextPosition.Line + 1), LTextPosition, GetPosition(1, LTextPosition.Line + 1), '', smNormal);

          AddUndoInsert(GetPosition(LSpaceBuffer.Length + 1, LTextPosition.Line + 1), GetPosition(1, LTextPosition.Line + 1),
            GetPosition(LLineText.Length + 1, LTextPosition.Line + 1), LLineText, smNormal);

          with FLines do
          begin
            LineState[LTextPosition.Line] := lsModified;
            LineState[LTextPosition.Line + 1] := lsModified;
          end;

          LTextPosition.Char := LSpaceBuffer.Length + 1;
          Inc(LTextPosition.Line);
          FUndoList.AddChange(crCaret, LTextPosition, LTextPosition, LTextPosition, '', smNormal);
        end
        else
        begin
          { A line break at the first char. }
          FLines.Insert(LTextPosition.Line, '');
          FUndoList.AddChange(crLineBreak, LTextPosition, LTextPosition, LTextPosition, '', smNormal);
          Inc(LTextPosition.Line);
          FLines.LineState[LTextPosition.Line] := lsModified;
        end;
      end
      else
      begin
        { A line break after the end of the line. }
        if eoAutoIndent in FOptions then
        begin
          LSpaceCount1 := LeftSpaceCount(LLineText);
        end
        else
        begin
          LSpaceCount1 := 0;
        end;
        LSpaceBuffer := '';

        if AAddSpaceBuffer then
          LSpaceBuffer := GetSpaceBuffer(LSpaceCount1);

        FLines.Insert(LTextPosition.Line + 1, LSpaceBuffer);

        if LTextPosition.Char > LLength + 1 then
          LTextPosition.Char := LLength + 1;

        FUndoList.AddChange(crLineBreak, LTextPosition, LTextPosition, GetPosition(1, LTextPosition.Line + 1), '', smNormal);

        LTextPosition.Char := LSpaceBuffer.Length + 1;
        Inc(LTextPosition.Line);

        AddUndoInsert(GetPosition(LSpaceBuffer.Length + 1, LTextPosition.Line), GetPosition(1, LTextPosition.Line),
          GetPosition(LSpaceBuffer.Length + 1, LTextPosition.Line), LSpaceBuffer, smNormal);

        FUndoList.AddChange(crCaret, LTextPosition, LTextPosition, LTextPosition, '', smNormal);

        FLines.LineState[LTextPosition.Line] := lsModified;
      end;
    end
    else
    begin
      { A line break at the empty line. }
      if FLines.Count = 0 then
        FLines.Add('');

      FLines.Insert(LTextPosition.Line, '');
      FLines.LineState[LTextPosition.Line] := lsModified;

      LTextPosition.Line := Min(LTextPosition.Line + 1, FLines.Count);
      LTextPosition.Char := 1;

      FUndoList.AddChange(crLineBreak, LTextPosition, LTextPosition, GetPosition(1, LTextPosition.Line), '', smNormal);
      FUndoList.AddChange(crCaret, LTextPosition, LTextPosition, LTextPosition, '', smNormal);
    end;

    SelectionStartPosition := LTextPosition;
    SelectionEndPosition := LTextPosition;
    TextPosition := LTextPosition;

    EnsureCursorPositionVisible;

    if Assigned(FEvents.OnAfterLineBreak) then
      FEvents.OnAfterLineBreak(Self);
  finally
    UndoList.EndBlock;
  end;
end;

procedure TCustomTextEditor.DoLineComment;
var
  LLength: Integer;
  LTextPosition: TTextEditorTextPosition;
  LSelectionStartPosition, LSelectionEndPosition: TTextEditorTextPosition;
  LStartLine, LEndLine: Integer;
  LIndex2: Integer;
  LCommentIndex: Integer;
  LSpaceCount: Integer;
  LSpaces: string;
  LLineText: string;
  LComment: string;
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
begin
  LLength := Length(FHighlighter.Comments.LineComments);

  if LLength > 0 then
  begin
    BeginUpdate;
    try
      LTextPosition := TextPosition;
      LSelectionStartPosition := SelectionStartPosition;
      LSelectionEndPosition := SelectionEndPosition;

      if GetSelectionAvailable then
      begin
        LStartLine := LSelectionStartPosition.Line;
        LEndLine := LSelectionEndPosition.Line;
      end
      else
      begin
        LStartLine := LTextPosition.Line;
        LEndLine := LStartLine;
      end;

      FUndoList.BeginBlock;
      try
        for var LIndex1 := LStartLine to LEndLine do
        begin
          LCodeFoldingRange := CodeFoldingRangeForLine(LIndex1 + 1);

          if Assigned(LCodeFoldingRange) and LCodeFoldingRange.Collapsed then
            CodeFoldingExpand(LCodeFoldingRange);

          LIndex2 := 0;
          LCommentIndex := -1;
          LLineText := FLines.TextLines[LIndex1];
          LSpaceCount := LeftSpaceCount(LLineText);
          LSpaces := Copy(LLineText, 1, LSpaceCount);
          LLineText := Vcl.TextEditor.Utils.TrimLeft(LLineText);

          if not LLineText.IsEmpty then
          while LIndex2 < LLength do
          begin
            if Pos(FHighlighter.Comments.LineComments[LIndex2], LLineText) = 1 then
            begin
              LCommentIndex := LIndex2;
              Break;
            end;

            Inc(LIndex2);
          end;

          if LCommentIndex <> -1 then
          begin
            LComment := FHighlighter.Comments.LineComments[LCommentIndex];

            AddUndoDelete(LTextPosition, GetPosition(1 + LSpaceCount, LIndex1), GetPosition(LComment.Length + 1 + LSpaceCount, LIndex1), LComment, smNormal);

            LLineText := Copy(LLineText, Length(FHighlighter.Comments.LineComments[LCommentIndex]) + 1, LLineText.Length);
          end;

          Inc(LCommentIndex);
          LComment := '';

          if LCommentIndex < LLength then
            LComment := FHighlighter.Comments.LineComments[LCommentIndex];

          LLineText := LComment + LSpaces + LLineText;

          FLines.Strings[LIndex1] := LLineText;

          AddUndoInsert(LTextPosition, GetPosition(1, LIndex1), GetPosition(LComment.Length + 1, LIndex1), '', smNormal);

          if not GetSelectionAvailable then
          begin
            Inc(LTextPosition.Line);
            TextPosition := LTextPosition;
          end;
        end;
      finally
        FUndoList.EndBlock;
      end;

      FPosition.SelectionStart := LSelectionStartPosition;
      FPosition.SelectionEnd := LSelectionEndPosition;

      if GetSelectionAvailable then
        TextPosition := LTextPosition;
    finally
      EndUpdate;
    end;
  end;
end;

procedure TCustomTextEditor.DoPageLeftOrRight(const ACommand: TTextEditorCommand);
var
  LVisibleChars: Integer;
begin
  LVisibleChars := GetVisibleChars(FViewPosition.Row);

  if ACommand in [TKeyCommands.PageLeft, TKeyCommands.SelectionPageLeft] then
    LVisibleChars := -LVisibleChars;

  MoveCaretHorizontally(LVisibleChars, ACommand in [TKeyCommands.SelectionPageLeft, TKeyCommands.SelectionPageRight]);
end;

procedure TCustomTextEditor.DoPageTopOrBottom(const ACommand: TTextEditorCommand);
var
  LTextPosition, LCaretNewPosition: TTextEditorTextPosition;
  LLineCount: Integer;
begin
  LTextPosition := TextPosition;
  if ACommand in [TKeyCommands.PageBottom, TKeyCommands.SelectionPageBottom] then
  begin
    LLineCount := FLineNumbers.VisibleCount - 1;
  end
  else
  begin
    LLineCount := 0;
  end;
  LCaretNewPosition := ViewToTextPosition(GetViewPosition(FViewPosition.Column, TopLine + LLineCount));

  MoveCaretAndSelection(LTextPosition, LCaretNewPosition, ACommand in [TKeyCommands.SelectionPageTop, TKeyCommands.SelectionPageBottom]);
end;

procedure TCustomTextEditor.DoPageUpOrDown(const ACommand: TTextEditorCommand);
begin
  // SC: 픽셀 스크롤 — 한 페이지 = 글자 영역 높이 px. 행 개수로 옮기면 뷰 존이 낀 페이지에서
  //   화면이 한 페이지보다 덜 움직였다. 캐럿은 화면에서 같은 높이에 남는다.
  var LDelta := GetTextAreaHeight shr Ord(soHalfPage in FScroll.Options);

  if ACommand in [TKeyCommands.PageUp, TKeyCommands.SelectionPageUp] then
  begin
    LDelta := -LDelta;
  end;

  var LLayout := RowLayout;
  var LCaretRow := FViewPosition.Row;
  // SC: 픽셀 스크롤 — 주의: 브리프의 「옮긴 뒤 화면의 같은 높이(FScrollY + LCaretY)」 대신 「캐럿 윗변 + 한 페이지」를
  //   목표로 잡는다. 스크롤이 막히지 않으면 둘은 같은 값이고, 문서 끝·처음에서 막히면 원본처럼 캐럿이
  //   한 페이지 움직인다(브리프 식은 그때 캐럿이 제자리에 남는다).
  var LTargetY := LLayout.RowTextTop(LCaretRow - 1) + LDelta;
  ScrollY := FScrollY + LDelta;

  // SC: 픽셀 스크롤 — 목표 행의 글자가 새 창 안에 완전히 들지 않으면 가장 가까운 「완전히 드는」 행으로 옮긴다.
  //   안 그러면 캐럿 이동 끝의 자동 「캐럿 보이게」가 스크롤을 한 번 더 밀어 한 페이지가 깨진다.
  //   한 행만 옮기던 보정은 목표 행 옆에 한 줄보다 큰 뷰 존이 있으면 여전히 창 밖 행을 골랐다.
  var LNewRow := LLayout.RowAtY(LTargetY);
  var LLineHeight := GetLineHeight;
  var LViewTop := FScrollY;
  var LViewBottom := FScrollY + GetTextAreaHeight;
  var LCandidate := LNewRow;

  if LLayout.RowTextTop(LCandidate) + LLineHeight > LViewBottom then
  begin
    while (LCandidate > 0) and (LLayout.RowTextTop(LCandidate) + LLineHeight > LViewBottom) do
    begin
      Dec(LCandidate);
    end;
  end
  else
  if LLayout.RowTextTop(LCandidate) < LViewTop then
  begin
    while (LCandidate < LLayout.RowCount - 1) and (LLayout.RowTextTop(LCandidate) < LViewTop) do
    begin
      Inc(LCandidate);
    end;
  end;

  if (LLayout.RowTextTop(LCandidate) >= LViewTop) and (LLayout.RowTextTop(LCandidate) + LLineHeight <= LViewBottom) then
  begin
    LNewRow := LCandidate;
  end
  else
  begin
    // 창이 한 줄보다 낮거나 뷰 존이 창보다 커서 완전히 드는 행이 없는 극단 — 글자 윗변이라도 창 안에 드는
    //   첫 행, 그것도 없으면 원래 행. 주의: 이때는 「정확히 한 페이지」를 보장하지 않는다(캐럿 보이게가 다시 민다).
    var LRow := LLayout.RowAtY(LViewTop);
    while (LRow < LLayout.RowCount) and (LLayout.RowTextTop(LRow) < LViewBottom) do
    begin
      if LLayout.RowTextTop(LRow) >= LViewTop then
      begin
        LNewRow := LRow;
        Break;
      end;

      Inc(LRow);
    end;
  end;

  MoveCaretVertically(LNewRow + 1 - LCaretRow, ACommand in [TKeyCommands.SelectionPageUp, TKeyCommands.SelectionPageDown]);
end;

procedure TCustomTextEditor.DoPasteFromClipboard;
begin
  if not ReadOnly then
  begin
    AutoCursor;
    DoInsertText(GetClipboardText);
  end;
end;

procedure TCustomTextEditor.DoInsertText(const AText: string);
var
  LTextPosition: TTextEditorTextPosition;
  LSelectionStartPosition, LSelectionEndPosition: TTextEditorTextPosition;
  LPasteMode: TTextEditorSelectionMode;
begin
  if FMultiEdit.SelectionAvailable then
  begin
    SetSelectedTextEmpty(AText);
    Exit;
  end;

  LTextPosition := TextPosition;
  LSelectionStartPosition := SelectionStartPosition;
  LSelectionEndPosition := SelectionEndPosition;
  LPasteMode := FSelection.Mode;

  BeginUpdate;
  FUndoList.BeginBlock;
  try
    FUndoList.AddChange(crCaret, LTextPosition, LSelectionStartPosition, SelectionEndPosition, '', smNormal);

    if GetSelectionAvailable then
    begin
      AddUndoDelete(LTextPosition, SelectionStartPosition, SelectionEndPosition, GetSelectedText, FSelection.ActiveMode);

      FPosition.SelectionStart := LSelectionStartPosition;
      FPosition.SelectionEnd := LSelectionEndPosition;

      if FSyncEdit.Visible then
        FSyncEdit.MoveEndPositionChar(-FPosition.SelectionEnd.Char + FPosition.SelectionStart.Char + AText.Length);
    end
    else
    begin
      FSelection.ActiveMode := Selection.Mode;

      LSelectionStartPosition := LTextPosition;

      if FSyncEdit.Visible then
        FSyncEdit.MoveEndPositionChar(AText.Length);
    end;

    DoSelectedText(LPasteMode, PChar(AText), True, TextPosition);

    FPosition.SelectionStart := FPosition.SelectionEnd;

    IncCharacterCount(AText);

    AddUndoPaste(LTextPosition, LSelectionStartPosition, TextPosition, '', LPasteMode);
  finally
    FUndoList.EndBlock;
    EndUpdate;
  end;
end;

procedure TCustomTextEditor.DoScroll(const ACommand: TTextEditorCommand);
var
  LCaretRow: Integer;
begin
  LCaretRow := FViewPosition.Row;

  if (LCaretRow >= TopLine) and (LCaretRow < TopLine + FLineNumbers.VisibleCount) then
  begin
    if ACommand = TKeyCommands.ScrollUp then
    begin
      TopLine := TopLine - 1;

      if LCaretRow > TopLine + FLineNumbers.VisibleCount - 1 then
        MoveCaretVertically((TopLine + FLineNumbers.VisibleCount - 1) - LCaretRow, False);
    end
    else
    begin
      TopLine := TopLine + 1;

      if LCaretRow < TopLine then
        MoveCaretVertically(TopLine - LCaretRow, False);
    end;
  end;

  EnsureCursorPositionVisible;
end;

procedure TCustomTextEditor.DoSetBookmark(const ACommand: TTextEditorCommand; const AData: Pointer);
var
  LTextPosition: TTextEditorTextPosition;
  LIndex: Integer;
begin
  LTextPosition := TextPosition;
  LIndex := ACommand - TKeyCommands.SetBookmark1;

  if Assigned(AData) then
    LTextPosition := TTextEditorTextPosition(AData^);

  if not DeleteBookmark(LTextPosition.Line, LIndex) then
    SetBookmark(LIndex, LTextPosition);
end;

procedure TCustomTextEditor.DoShiftTabKey;
var
  LTextPosition: TTextEditorTextPosition;
  LTabWidth: Integer;
  LNewX: Integer;
  LOldSelectedText: string;
  LTextLine: string;
  LChangeScrollPastEndOfLine: Boolean;
begin
  if (toSelectedBlockIndent in FTabs.Options) and GetSelectionAvailable then
  begin
    DoBlockUnindent;
    Exit;
  end;

  LTextPosition := TextPosition;

  if (toTabsToSpaces in FTabs.Options) and ((LTextPosition.Char - 1) mod FTabs.Width <> 0) then
    Exit;

  if toTabsToSpaces in FTabs.Options then
  begin
    LTabWidth := FTabs.Width;
  end
  else
  begin
    LTabWidth := 1;
  end;
  LNewX := TextPosition.Char - LTabWidth;

  if LNewX < 1 then
    LNewX := 1;

  if LNewX <> TextPosition.Char then
  begin
    LOldSelectedText := Copy(FLines[LTextPosition.Line], LNewX, LTabWidth);

    if toTabsToSpaces in FTabs.Options then
    begin
      if LOldSelectedText <> StringOfChar(TCharacters.Space, FTabs.Width) then
        Exit;
    end
    else
    if LOldSelectedText <> TControlCharacters.Tab then
      Exit;

    LTextLine := FLines[LTextPosition.Line];

    Delete(LTextLine, LNewX, LTabWidth);
    FLines[LTextPosition.Line] := LTextLine;

    LChangeScrollPastEndOfLine := not (soPastEndOfLine in FScroll.Options);
    try
      if LChangeScrollPastEndOfLine then
        FScroll.SetOption(soPastEndOfLine, True);

      SetTextCaretX(LNewX);
    finally
      if LChangeScrollPastEndOfLine then
        FScroll.SetOption(soPastEndOfLine, False);
    end;

    AddUndoDelete(LTextPosition, TextPosition, LTextPosition, LOldSelectedText, smNormal, 2);
  end;
end;

procedure TCustomTextEditor.DoSyncEdit;
var
  LTextPosition: TTextEditorTextPosition;
  LEditText: string;
  LDifference: Integer;
  LIndex2: Integer;
  LOldText: string;
  LTextBeginPosition, LTextEndPosition, LTextSameLinePosition: TTextEditorTextPosition;
  LLine: string;
begin
  LTextPosition := TextPosition;
  LEditText := Copy(FLines[FSyncEdit.EditBeginPosition.Line], FSyncEdit.EditBeginPosition.Char,
    FSyncEdit.EditEndPosition.Char - FSyncEdit.EditBeginPosition.Char);
  LDifference := LEditText.Length - FSyncEdit.EditWidth;

  FLines.BeginUpdate;
  try
    for var LIndex1 := 0 to FSyncEdit.SyncItems.Count - 1 do
    begin
      LTextBeginPosition := PTextEditorTextPosition(FSyncEdit.SyncItems.Items[LIndex1])^;

      if (LTextBeginPosition.Line = FSyncEdit.EditBeginPosition.Line) and (LTextBeginPosition.Char < FSyncEdit.EditBeginPosition.Char) then
      begin
        FSyncEdit.MoveBeginPositionChar(LDifference);
        FSyncEdit.MoveEndPositionChar(LDifference);
        Inc(LTextPosition.Char, LDifference);
      end;

      if (LTextBeginPosition.Line = FSyncEdit.EditBeginPosition.Line) and (LTextBeginPosition.Char > FSyncEdit.EditBeginPosition.Char) then
      begin
        Inc(LTextBeginPosition.Char, LDifference);
        PTextEditorTextPosition(FSyncEdit.SyncItems.Items[LIndex1])^.Char := LTextBeginPosition.Char;
      end;

      LTextEndPosition := LTextBeginPosition;
      Inc(LTextEndPosition.Char, FSyncEdit.EditWidth);
      LOldText := Copy(FLines[LTextBeginPosition.Line], LTextBeginPosition.Char, FSyncEdit.EditWidth);

      AddUndoDelete(LTextPosition, LTextBeginPosition, LTextEndPosition, '', FSelection.ActiveMode);

      LTextEndPosition := LTextBeginPosition;
      Inc(LTextEndPosition.Char, LEditText.Length);

      AddUndoInsert(LTextPosition, LTextBeginPosition, LTextEndPosition, LOldText, FSelection.ActiveMode);

      LLine := FLines[LTextBeginPosition.Line];

      FLines[LTextBeginPosition.Line] := Copy(LLine, 1, LTextBeginPosition.Char - 1) + LEditText + Copy(LLine, LTextBeginPosition.Char + FSyncEdit.EditWidth);

      LIndex2 := LIndex1 + 1;

      if LIndex2 < FSyncEdit.SyncItems.Count then
      begin
        LTextSameLinePosition := PTextEditorTextPosition(FSyncEdit.SyncItems.Items[LIndex2])^;

        while (LIndex2 < FSyncEdit.SyncItems.Count) and (LTextSameLinePosition.Line = LTextBeginPosition.Line) do
        begin
          PTextEditorTextPosition(FSyncEdit.SyncItems.Items[LIndex2])^.Char := LTextSameLinePosition.Char + LDifference;

          Inc(LIndex2);

          if LIndex2 < FSyncEdit.SyncItems.Count then
            LTextSameLinePosition := PTextEditorTextPosition(FSyncEdit.SyncItems.Items[LIndex2])^;
        end;
      end;
    end;
  finally
    FLines.EndUpdate;
  end;

  // SC: 줄 바꿈 — 위 FLines[] 대입은 Updating 이라 LinesPutted(바뀐 줄 다시 나누기)를 건너뛴다. 줄 수는 그대로라
  //   PrepareWrapRows 의 줄 수 검사도 통과해 낡은 구간이 남는다 — 캐럿을 세우기 전에 다시 짓게 한다.
  if FWordWrap.Active then
  begin
    FLineNumbers.ResetCache := True;
  end;

  FSyncEdit.EditWidth := FSyncEdit.EditEndPosition.Char - FSyncEdit.EditBeginPosition.Char;
  { the block's end stays on its text }
  if FSyncEdit.BlockSelected then
    FSyncEdit.BlockEndPosition := GetPosition(FLines[FSyncEdit.BlockEndPosition.Line].Length - FSyncEdit.BlockTail,
      FSyncEdit.BlockEndPosition.Line);
  TextPosition := LTextPosition;

  // SC: 줄 바꿈 — 행 수가 바뀌었을 수 있다(EndUpdate 밖에서 부르는 경로는 막대를 다시 맞추지 않는다).
  if FWordWrap.Active then
  begin
    UpdateScrollBars;
    Invalidate;
  end;
end;

function TCustomTextEditor.GetTabText(var ATextPosition: TTextEditorTextPosition): string;
var
  LViewPosition: TTextEditorViewPosition;
  LLengthAfterLine: Integer;
  LCharCount: Integer;
  LPreviousLine, LPreviousLineCharCount: Integer;
begin
  LViewPosition := ViewPosition;
  LLengthAfterLine := Max(LViewPosition.Column - FLines.ExpandedStringLengths[ATextPosition.Line], 1);
  if LLengthAfterLine > 1 then
  begin
    LCharCount := LLengthAfterLine;
  end
  else
  begin
    LCharCount := FTabs.Width;
  end;

  if toPreviousLineIndent in FTabs.Options then
    if Vcl.TextEditor.Utils.Trim(FLines[ATextPosition.Line]).IsEmpty then
    begin
      LPreviousLine := ATextPosition.Line - 1;

      while (LPreviousLine >= 0) and FLines.TextLines[LPreviousLine].IsEmpty do
        Dec(LPreviousLine);

      LPreviousLineCharCount := LeftSpaceCount(FLines[LPreviousLine]);

      if LPreviousLineCharCount > ATextPosition.Char then
        LCharCount := LPreviousLineCharCount - LeftSpaceCount(FLines.TextLines[ATextPosition.Line]);
    end;

  if LLengthAfterLine > 1 then
    ATextPosition.Char := FLines[ATextPosition.Line].Length + 1;

  if toTabsToSpaces in FTabs.Options then
  begin
    if FLines.Columns then
      Dec(LCharCount, (LViewPosition.Column - 1) mod FTabs.Width);

    Result := StringOfChar(TCharacters.Space, LCharCount);
  end
  else
    Result := StringOfChar(TControlCharacters.Tab, LCharCount div FTabs.Width) + StringOfChar(TCharacters.Space, LCharCount mod FTabs.Width);
end;

procedure TCustomTextEditor.DoTabKey;
var
  LTextPosition, LNewTextPosition: TTextEditorTextPosition;
  LTextLine, LTabText: string;
  LChangeScrollPastEndOfLine: Boolean; // SC: 줄 바꿈 — 옛 증분 블록만 쓰던 LWidth·LLength 를 뺐다
begin
  if GetSelectionAvailable and (FPosition.SelectionStart.Line <> FPosition.SelectionEnd.Line) and (toSelectedBlockIndent in FTabs.Options) then
  begin
    DoBlockIndent;
    Exit;
  end;

  FUndoList.BeginBlock(1);
  try
    LTextPosition := TextPosition;

    if GetSelectionAvailable then
    begin
      AddUndoDelete(LTextPosition, SelectionStartPosition, SelectionEndPosition, GetSelectedText, FSelection.ActiveMode);
      DoSelectedText('');
      LTextPosition := SelectionStartPosition;
    end;

    LTextLine := FLines[LTextPosition.Line];
    LTabText := GetTabText(LTextPosition);

    Insert(LTabText, LTextLine, LTextPosition.Char);
    FLines[LTextPosition.Line] := LTextLine;
    // SC: 줄 바꿈 — 행 정보를 직접 고치던 블록을 걷었다. FLines[] 대입의 LinesPutted 가 그 줄을 다시 나눈다(RewrapLines).

    LChangeScrollPastEndOfLine := soPastEndOfLine in FScroll.Options;

    if LChangeScrollPastEndOfLine then
      FScroll.SetOption(soPastEndOfLine, False);

    SetTextCaretX(LTextPosition.Char + LTabText.Length);

    if LChangeScrollPastEndOfLine then
      FScroll.SetOption(soPastEndOfLine, True);

    EnsureCursorPositionVisible;

    if GetSelectionAvailable then
    begin
      LNewTextPosition := SelectionStartPosition;
      Inc(LNewTextPosition.Char);
      SetTextPositionAndSelection(LNewTextPosition, LNewTextPosition, LNewTextPosition);
    end
    else
      LNewTextPosition := TextPosition;

    AddUndoInsert(LTextPosition, LTextPosition, LNewTextPosition, '', FSelection.ActiveMode);
    FUndoList.AddChange(crSelection, LNewTextPosition, LNewTextPosition, LNewTextPosition, '', FSelection.ActiveMode);
  finally
    FUndoList.EndBlock;
  end;
end;

procedure TCustomTextEditor.DoToggleBookmark(const AImageIndex: Integer = -1);
var
  LTextPosition: TTextEditorTextPosition;
  LMark: TTextEditorMark;
  LUsed: array[0..9] of Boolean;
begin
  LTextPosition := TextPosition;
  FillChar(LUsed, SizeOf(LUsed), 0);

  // 같은 줄에 북마크가 있으면 제거(토글). 동시에 0~9 사용 여부를 수집.
  for var LIndex := 0 to FBookmarkList.Count - 1 do
  begin
    LMark := FBookmarkList.Items[LIndex];

    if LMark.Line = LTextPosition.Line then
    begin
      DeleteBookmark(LMark);
      if AImageIndex <> -1 then
        Break;
      Exit;
    end;

    if (LMark.Index >= 0) and (LMark.Index <= 9) then
      LUsed[LMark.Index] := True;
  end;

  // 추가 — 0~9 중 가장 낮은 빈 인덱스. 모두 차 있으면 추가 안 함(10개 한계).
  for var LFree := 0 to 9 do
    if not LUsed[LFree] then
    begin
      SetBookmark(LFree, LTextPosition, AImageIndex);
      Exit;
    end;
end;

procedure TCustomTextEditor.DoToggleMark;
var
  LTextPosition: TTextEditorTextPosition;
  LMarkIndex: Integer;
  LMark: TTextEditorMark;
begin
  LTextPosition := TextPosition;
  LMarkIndex := 0;

  for var LIndex := 0 to FMarkList.Count - 1 do
  begin
    LMark := FMarkList.Items[LIndex];

    if LMark.Line = LTextPosition.Line then
    begin
      DeleteMark(LMark);
      Exit;
    end;

    if LMark.Index > LMarkIndex then
      LMarkIndex := LMark.Index;
  end;

  Inc(LMarkIndex);
  SetMark(LMarkIndex, LTextPosition, FLeftMargin.Marks.DefaultImageIndex);
end;

function TCustomTextEditor.IsTextPositionInSearchBlock(const ATextPosition: TTextEditorTextPosition): Boolean;
var
  LSelectionStartPosition, LSelectionEndPosition: TTextEditorTextPosition;
begin
  Result := False;

  LSelectionStartPosition := FSearch.InSelection.SelectionStartPosition;
  LSelectionEndPosition := FSearch.InSelection.SelectionEndPosition;

  if FSelection.ActiveMode = smNormal then
    Result :=
      ((ATextPosition.Line > LSelectionStartPosition.Line) or
       (ATextPosition.Line = LSelectionStartPosition.Line) and (ATextPosition.Char >= LSelectionStartPosition.Char))
      and
      ((ATextPosition.Line < LSelectionEndPosition.Line) or
       (ATextPosition.Line = LSelectionEndPosition.Line) and (ATextPosition.Char < LSelectionEndPosition.Char))
  else
  if FSelection.ActiveMode = smColumn then
    Result := ((ATextPosition.Line >= LSelectionStartPosition.Line) and (ATextPosition.Char >= LSelectionStartPosition.Char))
      and ((ATextPosition.Line <= LSelectionEndPosition.Line) and (ATextPosition.Char < LSelectionEndPosition.Char));
end;

function TCustomTextEditor.SearchAll(const ASearchText: string = ''): Boolean;
type
  TCommentPositionsRec = record
    BeginTextPosition: TTextEditorTextPosition;
    EndTextPosition: TTextEditorTextPosition;
  end;
var
  LLine: Integer;
  LSelectionStartPosition, LSelectionEndPosition:  TTextEditorTextPosition;
  LSelectedOnly: Boolean;
  LBeginTextPosition, LEndTextPosition: TTextEditorTextPosition;
  LCommentPositions: TList<TCommentPositionsRec>;

  function IsLineInSearch: Boolean;
  begin
    Result := not FSearch.InSelection.Active
      or
      LSelectedOnly and IsTextPositionInSelection(LSelectionStartPosition) and IsTextPositionInSelection(LSelectionEndPosition)
      or
      FSearch.InSelection.Active and
      (FSearch.InSelection.SelectionStartPosition.Line <= LLine) and
      (FSearch.InSelection.SelectionEndPosition.Line >= LLine);
  end;

  procedure GetCommentPositions;
  var
    LInBlockComment: Boolean;
    LText: string;
    LCommentPosition, LBlockCommentPosition: TCommentPositionsRec;
  begin
    if not FHighlighter.Loaded or FSimpleMode then
      Exit;

    LInBlockComment := False;

    for var LLine := 0 to FLines.Count - 1 do
    begin
      if LLine = 0 then
        FHighlighter.ResetRange
      else
        FHighlighter.SetRange(FLines.Ranges[LLine - 1]);

      LText := FLines.TextLines[LLine];

      FHighlighter.SetLine(LText);

      while not FHighlighter.EndOfLine do
      begin
        if FHighlighter.TokenType = ttLineComment then
        begin
          LCommentPosition.BeginTextPosition.Line := LLine;
          LCommentPosition.BeginTextPosition.Char := FHighlighter.TokenPosition + 1;
          LCommentPosition.EndTextPosition.Line := LLine;
          LCommentPosition.EndTextPosition.Char := LText.Length;

          LCommentPositions.Add(LCommentPosition);

          Break;
        end
        else
        if not LInBlockComment and (FHighlighter.TokenType = ttBlockComment) then
        begin
          LBlockCommentPosition.BeginTextPosition.Line := LLine;
          LBlockCommentPosition.BeginTextPosition.Char := FHighlighter.TokenPosition + 1;

          LInBlockComment := True;
        end
        else
        if LInBlockComment and (FHighlighter.TokenType <> ttBlockComment) then
        begin
          LBlockCommentPosition.EndTextPosition.Line := LLine;
          LBlockCommentPosition.EndTextPosition.Char := FHighlighter.TokenPosition + FHighlighter.TokenLength + 1;

          LCommentPositions.Add(LBlockCommentPosition);

          LInBlockComment := False;
        end;

        FHighlighter.Next;
      end;
    end;

    if LInBlockComment then
    begin
      LBlockCommentPosition.EndTextPosition.Line := FLines.Count - 1;
      LBlockCommentPosition.EndTextPosition.Char := FLines.TextLines[FLines.Count - 1].Length;

      LCommentPositions.Add(LBlockCommentPosition);
    end;
  end;

  function IsTextPositionInComment: Boolean;
  var
    LIndex: Integer;
    LCommentPosition: TCommentPositionsRec;
  begin
    Result := False;

    LIndex := 0;

    while LIndex < LCommentPositions.Count do
    begin
      LCommentPosition := LCommentPositions[LIndex];

      Result := ((LBeginTextPosition.Line > LCommentPosition.BeginTextPosition.Line) or
        (LBeginTextPosition.Line = LCommentPosition.BeginTextPosition.Line) and (LBeginTextPosition.Char >= LCommentPosition.BeginTextPosition.Char))
        and
        ((LBeginTextPosition.Line < LCommentPosition.EndTextPosition.Line) or
        (LBeginTextPosition.Line = LCommentPosition.EndTextPosition.Line) and (LBeginTextPosition.Char < LCommentPosition.EndTextPosition.Char));

      if Result then
        Exit;

      Inc(LIndex);
    end;
  end;

  function CanAddResult: Boolean;
  begin
    Result := not FSearch.InSelection.Active
      or
      LSelectedOnly and IsTextPositionInSelection(LSelectionStartPosition) and IsTextPositionInSelection(LSelectionEndPosition)
      or
      FSearch.InSelection.Active and
      ((FSearch.InSelection.SelectionStartPosition.Line < LLine) and (FSearch.InSelection.SelectionEndPosition.Line > LLine) or
      IsTextPositionInSearchBlock(LBeginTextPosition) and IsTextPositionInSearchBlock(LEndTextPosition));

    if soIgnoreComments in FSearch.Options then
      Result := Result and not IsTextPositionInComment;
  end;

var
  LSearchText: string;
  LSearchTextUpper: string;
  LWords: TArray<string>;
  LPosition: Integer;
  LMaxDistance: Integer;
  LResultIndex: Integer;
  LSearchAllCount: Integer;
  LCurrentLineLength: Integer;
  LTextPosition: Integer;
  LPSearchItem: PTextEditorSearchItem;
  LSearchLength: Integer;
begin
  Result := False;

  FSearch.ClearItems;

  if not FSearch.Enabled then
    Exit;

  if ASearchText.IsEmpty then
  begin
    LSearchText := FSearch.SearchText;
  end
  else
  begin
    LSearchText := ASearchText;
  end;

  if LSearchText.IsEmpty then
    Exit;

  if FSearch.NearOperator.Enabled then
  begin
    LSearchTextUpper := LSearchText.ToUpperInvariant;

    if (Pos(' NEAR ', LSearchTextUpper) > 0) or (Pos(' NEAR:', LSearchTextUpper) > 0) then
    begin
      LWords := LSearchText.Split([' '], TStringSplitOptions.ExcludeEmpty);

      if Length(LWords) = 3 then
      begin
        LPosition := Pos(':', LWords[1]);
        if LPosition > 0 then
        begin
          LMaxDistance := StrToIntDef(Copy(LWords[1], LPosition + 1), FSearch.NearOperator.MaxDistance);
        end
        else
        begin
          LMaxDistance := FSearch.NearOperator.MaxDistance;
        end;

        LSearchText := Format('\b(?:%s(?:\W+\w+){%d,%d}?\W+%s|%s(?:\W+\w+){%d,%d}?\W+%s)\b', [LWords[0],
          FSearch.NearOperator.MinDistance, LMaxDistance, LWords[2], LWords[2], FSearch.NearOperator.MinDistance,
          LMaxDistance, LWords[0]]);

        AssignSearchEngine(seRegularExpression);
      end
      else
        AssignSearchEngine(FSearch.Engine);
    end
    else
      AssignSearchEngine(FSearch.Engine);
  end;

  LSelectedOnly := False;

  FSearchEngine.Pattern := LSearchText;

  if ASearchText.IsEmpty then
  begin
    FSearchEngine.CaseSensitive := soCaseSensitive in FSearch.Options;
    FSearchEngine.WholeWordsOnly := soWholeWordsOnly in FSearch.Options;

    FPosition.SelectionStart := FPosition.SelectionEnd;
  end
  else
  begin
    FSearchEngine.CaseSensitive := roCaseSensitive in FReplace.Options;
    FSearchEngine.WholeWordsOnly := roWholeWordsOnly in FReplace.Options;

    LSelectionStartPosition := SelectionStartPosition;
    LSelectionEndPosition := SelectionEndPosition;
    LSelectedOnly := roSelectedOnly in FReplace.Options;
  end;

  LResultIndex := 0;
  LSearchAllCount := FSearchEngine.SearchAll(FLines);

  if LSearchAllCount > 0 then
  begin
    LLine := 0;

    LCurrentLineLength := FLines.TextLines[LLine].Length + FLines.LineBreakLength(LLine);
    LTextPosition := 0;

    LCommentPositions := nil;

    if soIgnoreComments in FSearch.Options then
    begin
      LCommentPositions := TList<TCommentPositionsRec>.Create;
      GetCommentPositions;
    end;

    while (LLine < FLines.Count) and (LResultIndex < LSearchAllCount) do
    begin
      if IsLineInSearch then
      begin
        while (LLine < FLines.Count) and (LResultIndex < LSearchAllCount) and
          (FSearchEngine.Results[LResultIndex] <= LTextPosition + LCurrentLineLength) do
        begin
          LBeginTextPosition.Char := FSearchEngine.Results[LResultIndex] - LTextPosition;
          LBeginTextPosition.Line := LLine;

          LSearchLength := FSearchEngine.Lengths[LResultIndex] + LBeginTextPosition.Char;

          while (LLine < FLines.Count) and (LSearchLength > LCurrentLineLength) do
          begin
            Dec(LSearchLength, LCurrentLineLength);
            Inc(LLine);
            Inc(LTextPosition, LCurrentLineLength);

            LCurrentLineLength := FLines.StringLength(LLine) + FLines.LineBreakLength(LLine);
          end;

          LEndTextPosition.Char := LSearchLength;
          LEndTextPosition.Line := LLine;

          if CanAddResult then
          begin
            New(LPSearchItem);

            LPSearchItem^.BeginTextPosition := LBeginTextPosition;
            LPSearchItem^.EndTextPosition := LEndTextPosition;

            FSearch.Items.Add(LPSearchItem);
          end;

          Inc(LResultIndex);
        end;
      end;

      Inc(LLine);
      Inc(LTextPosition, LCurrentLineLength);

      LCurrentLineLength := FLines.StringLength(LLine) + FLines.LineBreakLength(LLine);
    end;

    if soIgnoreComments in FSearch.Options then
      LCommentPositions.Free;
  end;

  Result := True;
end;

procedure TCustomTextEditor.FindWords(const AWord: string; const AList: TList; const ACaseSensitive: Boolean;
  const AWholeWordsOnly: Boolean);

  function AreCharsSame(const APChar1, APChar2: PChar): Boolean;
  begin
    if ACaseSensitive then
    begin
      Result := APChar1^ = APChar2^;
    end
    else
    begin
      Result := CaseUpper(APChar1^) = CaseUpper(APChar2^);
    end;
  end;

  function IsWholeWord(const AFirstChar, ALastChar: PChar): Boolean;
  begin
    Result := IsWordBreakChar(AFirstChar^) and IsWordBreakChar(ALastChar^);
  end;

var
  LFirstLine, LFirstChar, LLastLine, LLastChar: Integer;
  LLineText: string;
  LPText, LPTextBegin, LPKeyword, LPBookmarkText: PChar;
  LPTextPosition: PTextEditorTextPosition;
begin
  if FSearch.InSelection.Active then
  begin
    LFirstLine := FSearch.InSelection.SelectionStartPosition.Line;
    LFirstChar := FSearch.InSelection.SelectionStartPosition.Char - 1;
    LLastLine := FSearch.InSelection.SelectionEndPosition.Line;
    LLastChar := FSearch.InSelection.SelectionEndPosition.Char;
  end
  else
  begin
    LFirstLine := 0;
    LFirstChar := 0;
    LLastLine := FLines.Count - 1;
    LLastChar := 0;
  end;

  for var LLine := LFirstLine to LLastLine do
  begin
    LLineText := FLines.TextLines[LLine];
    LPText := PChar(LLineText);
    LPTextBegin := LPText;

    if (LLine = LFirstLine) and (LFirstChar > 0) then
      Inc(LPText, LFirstChar);

    while LPText^ <> TControlCharacters.Null do
    begin
      if AreCharsSame(LPText, PChar(AWord)) then { If the first character is a match }
      begin
        LPKeyWord := PChar(AWord);
        LPBookmarkText := LPText;

        { Check if the keyword found }
        while (LPText^ <> TControlCharacters.Null) and (LPKeyWord^ <> TControlCharacters.Null) and
          AreCharsSame(LPText, LPKeyWord) do
        begin
          Inc(LPText);
          Inc(LPKeyWord);
        end;

        if (LPKeyWord^ = TControlCharacters.Null) and
          (not AWholeWordsOnly or AWholeWordsOnly and IsWholeWord(LPBookmarkText - 1, LPText)) then
        begin
          Dec(LPText);
          New(LPTextPosition);
          LPTextPosition^.Char := LPBookmarkText - PChar(LLineText) + 1;
          LPTextPosition^.Line := LLine;

          AList.Add(LPTextPosition)
        end
        else
          LPText := LPBookmarkText; { Not found, return pointer back }
      end;

      Inc(LPText);

      if (LLine = LLastLine) and (LLastChar > 0) then
        if LPTextBegin - LPText > LLastChar then
          Break;
    end;
  end;
end;


procedure TCustomTextEditor.FreeMultiCarets;
begin
  FMultiEdit.SelectionAvailable := False;

  if Assigned(FMultiEdit.Carets) then
  begin
    FMultiEdit.Timer.Enabled := False;
    FreeAndNil(FMultiEdit.Timer);

    for var LCaret in FMultiEdit.Carets do
      Dispose(LCaret);

    FMultiEdit.Carets.Clear;
    FreeAndNil(FMultiEdit.Carets);
  end;

  ResetCaret;
end;

procedure TCustomTextEditor.ClearMultiCarets;
begin
  // 멀티캐럿을 프로그램적으로 해제(공개 API). 내부적으로 FreeMultiCarets 사용.
  FreeMultiCarets;
  Invalidate;
end;

procedure TCustomTextEditor.FontChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  // SC: 줄 바꿈 — 본문 글꼴이 바뀌면 같은 폭에 드는 글자 수가 달라진다. 치수를 다시 재고(SizeOrFontChanged 가
  //   글꼴 열쇠를 보고 다시 나눈다) 캐럿을 같은 글자에 둔다. 줌은 끝에서 SizeOrFontChanged(True) 를 한 번 부르므로
  //   도중의 글꼴 변경마다 다시 나누지 않는다. 꺼져 있으면 옛 동작(다시 그리기만) 그대로.
  if (ASender = FFonts.Text) and FWordWrap.Active and not FZoom.InProgress then
  begin
    SizeOrFontChanged(True);
  end;

  { 주의: 본문·줄 번호 글꼴이 바뀌면 거터 폭과 글자 치수를 <b>바로</b> 다시 잰다. 예전에는 다시 그리기만 해서
    다음 크기 변화(SizeOrFontChanged)를 받은 편집기만 새 글꼴로 맞춰졌다 — 그래서 같은 내용인데도
    보이던 탭과 숨어 있던 탭의 거터 폭·줄 높이가 달랐다(실측 2026-10-03 LumiQuery, ApplyEditorFont).
    DoLeftMarginAutoSize 는 줄 번호 글꼴로 재고 끝에 본문 글꼴을 다시 세우므로 본문 치수도 함께 맞는다.
    줌은 끝에서 SizeOrFontChanged(True) 를 한 번 부르므로 도중에는 건너뛴다.
    주의: 창이 없으면 지금 재지 않고 CreateWnd 로 미룬다 — DoLeftMarginAutoSize 가 ClientRect 를 읽어
    핸들을 만들려 들고, 아직 폼에 붙지 않은 부모(생성 중인 쿼리 탭)에서는 "has no parent window" 가 난다. }
  if ((ASender = FFonts.Text) or (ASender = FFonts.LineNumbers)) and not FZoom.InProgress and
    Assigned(FLeftMargin) and Assigned(FPaintHelper) and Assigned(FHighlighter) then
  begin
    if HandleAllocated then
    begin
      LeftMarginChanged(Self);
      InvalidateRowLayout;
    end
    else
    begin
      FLeftMarginRemeasure := True;
    end;
  end;

  Invalidate;
end;

procedure TCustomTextEditor.GetMinimapLeftRight(var ALeft: Integer; var ARight: Integer);
begin
  if FMinimap.Align = maRight then
  begin
    ALeft := Width - FMinimap.GetWidth;
    ARight := Width;
  end
  else
  begin
    ALeft := 0;
    ARight := FMinimap.GetWidth;
  end;

  if FSearch.Map.Align = saRight then
  begin
    Dec(ALeft, FSearch.Map.GetWidth);
    Dec(ARight, FSearch.Map.GetWidth);
  end
  else
  begin
    Inc(ALeft, FSearch.Map.GetWidth);
    Inc(ARight, FSearch.Map.GetWidth);
  end;

  // 우측 정렬 미니맵은 세로 스크롤바가 공간을 예약 중일 때만(auto-hide 오버레이면 예약 없음) 그 폭만큼
  // 왼쪽으로 이동해 겹침을 막는다.
  if (FMinimap.Align = maRight) and FScrollHelper.VerticalNeeded and not IsScrollAutoHide then
  begin
    Dec(ALeft, GetScrollBarSize);
    Dec(ARight, GetScrollBarSize);
  end;
end;

procedure TCustomTextEditor.InitCodeFolding(const AKeepCustomRanges: Boolean = False);
begin
  if FLines.Updating then
    Exit;

  // AKeepCustomRanges: 언어 계층(AddD2DFoldRange) 소유 fold 를 보존한 채 하이라이터 fold 만 재스캔.
  // 편집 명령(BeginUpdate/EndUpdate) 경로에서 사용 — 키 입력마다 가이드/트리선이 사라지는 깜빡임 방지.
  ClearCodeFolding(AKeepCustomRanges);

  if Visible then
    CreateLineNumbersCache(True)
  else
  if FWordWrap.Active then
  begin
    // SC: 줄 바꿈 — 숨은 채 끝난 편집(EndUpdate)은 여기서 다시 짓지 않는다. 줄 수가 같으면 낡은 표가 맞는 것처럼
    //   남으므로 다시 짓게 표시하고, 보이게 되면(CMVisibleChanged) 잰 폭으로 짓게 한다.
    FLineNumbers.ResetCache := True;
    FWrapRowsUnmeasured := True;
  end;

  if IsCodeFoldingVisible then
  begin
    ScanCodeFoldingRanges;
    CodeFoldingResetCaches;
  end;
end;

procedure TCustomTextEditor.IncCharacterCount(const AText: string);
var
  LPText: PChar;
begin
  LPText := PChar(AText);

  while LPText^ <> TControlCharacters.Null do
  begin
    if LPText^ > TCharacters.Space then
      Inc(FCharacterCount.Value);

    Inc(LPText);
  end;
end;

procedure TCustomTextEditor.InsertLine;
var
  LTextPosition: TTextEditorTextPosition;
  LLineText: string;
  LLength: Integer;
begin
  LTextPosition := TextPosition;

  FUndoList.BeginBlock;
  try
    FUndoList.AddChange(crCaret, LTextPosition, LTextPosition, LTextPosition, '', smNormal);

    LLineText := FLines[LTextPosition.Line];
    LLength := LLineText.Length;

    FLines.Insert(LTextPosition.Line + 1, '');

    AddUndoInsert(LTextPosition, GetPosition(LLength + 1, LTextPosition.Line), GetPosition(1, LTextPosition.Line + 1), '', smNormal);

    FLines.LineState[LTextPosition.Line + 1] := lsModified;
  finally
    FUndoList.EndBlock;

    Invalidate;
  end;
end;

procedure TCustomTextEditor.InsertText(const AText: string);
begin
  DoInsertText(AText);
end;

procedure TCustomTextEditor.LinesChanging(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  Include(FState.Flags, sfLinesChanging);
end;

procedure TCustomTextEditor.ClearMinimapBuffer;
begin
  // 미니맵은 D2D 로 그린다 — 비울 GDI 버퍼 비트맵이 더는 없다.
  // 주의: public 이라 외부 호출자를 깨지 않으려고 시그니처만 남긴다(다음 API 정리 때 제거 대상).
end;

procedure TCustomTextEditor.CMGestureManagerChanged(var AMessage: TMessage);
begin
  if not (csDestroying in ComponentState) then
  begin
    if Assigned(Touch.GestureManager) then
    begin
      ControlStyle := ControlStyle + [csGestures];
    end
    else
    begin
      ControlStyle := ControlStyle - [csGestures];
    end;

    if HandleAllocated then
      RecreateWnd;
  end;
end;

procedure TCustomTextEditor.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  FreeHintForm;
  HideHoverHint;
  ClearLinkWord;
  SetMinimapHot(False);

  // 네이티브 스크롤바 — 포인터가 컨트롤을 떠나면 썸 호버 강조를 해제한다.
  if FScrollBars.VThumbHot or FScrollBars.HThumbHot then
  begin
    FScrollBars.VThumbHot := False;
    FScrollBars.HThumbHot := False;
    Invalidate;
  end;

  // 트랙 영역 호버도 해제 — auto-hide 면 여기서 실효 가시성이 다시 숨김으로 바뀔 수 있다.
  if FScrollBars.VBarAreaHot or FScrollBars.HBarAreaHot or FScrollBars.ControlHot then
  begin
    FScrollBars.VBarAreaHot := False;
    FScrollBars.HBarAreaHot := False;
    FScrollBars.ControlHot := False;
    UpdateScrollBarsVisibility;

    { 확장 단계가 풀렸으므로 다시 그린다(위 MouseMove 의 주석 참조). }
    Invalidate;
  end;
end;

procedure TCustomTextEditor.MinimapChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used

  procedure Validate;
  begin
    FLeftMarginWidth := GetLeftMarginWidth;
    SizeOrFontChanged;

    Invalidate;
  end;

begin
  // 미니맵은 D2D 로 그린다. 예전에는 여기서 버퍼·그림자 비트맵을 준비했고, 미니맵을 끌 때는
  // 주의: 그 비트맵이 있었는지로 「직전에 켜져 있었다」를 판정해 Validate 를 건너뛰었다.
  // 비트맵이 사라져 그 판정 근거가 없으므로 항상 Validate 한다 — 끌 때 폭 재계산을 빠뜨리면
  // 미니맵이 차지하던 자리가 그대로 남는다.
  Validate;
end;

procedure TCustomTextEditor.MouseScrollTimerHandler(ASender: TObject); //FI:O804 Method parameter is declared but never used
var
  LCursorPoint: TPoint;
begin
  IncPaintLock;
  try
    Winapi.Windows.GetCursorPos(LCursorPoint);
    LCursorPoint := ScreenToClient(LCursorPoint);

    if FScrollHelper.Delta.X <> 0 then
      SetHorizontalScrollPosition(FScrollHelper.HorizontalPosition + FScrollHelper.Delta.X);

    if FScrollHelper.Delta.Y <> 0 then
      if GetKeyState(vkShift) < 0 then
      begin
        TopLine := TopLine + FScrollHelper.Delta.Y * FLineNumbers.VisibleCount;
      end
      else
      begin
        TopLine := TopLine + FScrollHelper.Delta.Y;
      end;

    ComputeScroll(LCursorPoint);
  finally
    DecPaintLock;
  end;
end;

procedure TCustomTextEditor.MoveCaretAndSelection(const ABeforeTextPosition, AAfterTextPosition: TTextEditorTextPosition; const ASelectionCommand: Boolean;
  const AAtRowEnd: Boolean = False);
var
  LReason: TTextEditorChangeReason;
  LSelectionAvailable: Boolean;
begin
  IncPaintLock;

  if not (uoGroupUndo in FUndo.Options) and UndoList.CanUndo then
    FUndoList.AddGroupBreak;

  FUndoList.BeginBlock(5);
  try
    if GetSelectionAvailable then
    begin
      LReason := crSelection;
    end
    else
    begin
      LReason := crCaret;
    end;

    FUndoList.AddChange(LReason, FPosition.Text, SelectionStartPosition, SelectionEndPosition, '', FSelection.ActiveMode);

    LSelectionAvailable := GetSelectionAvailable;

    if ASelectionCommand then
    begin
      if not LSelectionAvailable then
        SetSelectionStartPosition(ABeforeTextPosition);

      SetSelectionEndPosition(AAfterTextPosition);
    end
    else
    begin
      SetSelectionStartPosition(AAfterTextPosition);

      if LSelectionAvailable then
        SetSelectionEndPosition(AAfterTextPosition);
    end;

    SetCaretTextPosition(AAfterTextPosition, AAtRowEnd); // SC: 줄 바꿈
  finally
    FUndoList.EndBlock;

    DecPaintLock;
  end;
end;

procedure TCustomTextEditor.MoveCaretHorizontally(const X: Integer; const ASelectionCommand: Boolean);
var
  LTextPosition, LDestinationPosition: TTextEditorTextPosition;
  LCurrentLineLength: Integer;
  LChangeY: Boolean;
  LPLine: PChar;
begin
  LTextPosition := TextPosition;

  if not GetSelectionAvailable then
  begin
    FPosition.SelectionStart := LTextPosition;
    FPosition.SelectionEnd := LTextPosition;
  end;

  if not (uoGroupUndo in FUndo.Options) and UndoList.CanUndo then
    FUndoList.AddGroupBreak;

  LDestinationPosition := LTextPosition;
  LCurrentLineLength := FLines[LTextPosition.Line].Length;
  LChangeY := not (soPastEndOfLine in FScroll.Options) or FWordWrap.Active;

  if LChangeY and (X = -1) and (LTextPosition.Char = 1) and (LTextPosition.Line >= 1) then
  with LDestinationPosition do
  begin
    Line := Line - 1;
    Char := FLines.StringLength(Line) + 1;
  end
  else
  if LChangeY and (X = 1) and (LTextPosition.Char > LCurrentLineLength) and
    (LTextPosition.Line < FLines.Count) then
  with LDestinationPosition do
  begin
    if LDestinationPosition.Line + 1 >= FLines.Count then
      Exit;

    Line := LDestinationPosition.Line + 1;
    Char := 1;
  end
  else
  begin
    LDestinationPosition.Char := Max(1, LDestinationPosition.Char + X);

    if (X > 0) and LChangeY then
      LDestinationPosition.Char := Min(LDestinationPosition.Char, LCurrentLineLength + 1);

    { Skip combined and non-spacing marks }
    if LDestinationPosition.Char <= FLines.StringLength(LDestinationPosition.Line) then
    begin
      LPLine := PChar(FLines.TextLines[LDestinationPosition.Line]);

      Inc(LPLine, LDestinationPosition.Char - 1);

      while (LPLine^ <> TControlCharacters.Null) and (IsCombiningCharacter(LPLine) or
        not (eoShowNullCharacters in Options) and (LPLine^ = TControlCharacters.Substitute) or
        not (eoShowControlCharacters in Options) and (LPLine^ < TCharacters.Space) and (LPLine^ in TControlCharacters.AsSet) or
        not (eoShowZeroWidthSpaces in Options) and (LPLine^ = TControlCharacters.ZeroWidthSpace) or
        not (eoShowNonBreakingSpaces in Options) and (LPLine^ = TControlCharacters.NonBreakingSpace)) do
      if X > 0 then
      begin
        Inc(LPLine);
        Inc(LDestinationPosition.Char);
      end
      else
      begin
        Dec(LPLine);
        Dec(LDestinationPosition.Char);
      end;
    end;
  end;

  if not ASelectionCommand and (LDestinationPosition.Line <> LTextPosition.Line) then
  begin
    DoTrimTrailingSpaces(LTextPosition.Line);
    DoTrimTrailingSpaces(LDestinationPosition.Line);
  end;

  MoveCaretAndSelection(FPosition.SelectionStart, LDestinationPosition, ASelectionCommand);
end;

procedure TCustomTextEditor.MoveCaretVertically(const Y: Integer; const ASelectionCommand: Boolean);
var
  LDestinationPosition: TTextEditorViewPosition;
  LDestinationLineChar: TTextEditorTextPosition;
  LCurrentPosition: TTextEditorViewPosition;
  LGoalX: Integer;
  LClamped: Boolean;
begin
  LCurrentPosition := ViewPosition;
  LDestinationPosition := LCurrentPosition;

  { 직전 세로 이동이 남긴 x 를 이어받는다 — 그 사이에 캐럿이 움직였으면 다시 잰다.
    (필드 선언부의 설명 참조) }
  if (FVerticalMoveRow = LCurrentPosition.Row) and (FVerticalMoveColumn = LCurrentPosition.Column) then
    LGoalX := FVerticalMoveGoalX
  else
    LGoalX := ViewPositionToPixels(LCurrentPosition).X;

  LClamped := False;

  // [SC] 줄 숨김 범위 — 한 행 이동이 숨긴 범위를 건너뛰려 하면 그 범위를 펼치고 첫 줄(아래로)·끝 줄(위로)에 선다.
  //   건너뛰게 두면 표를 키보드로 고칠 길이 없다.
  var LHiddenTarget := HiddenRangeCrossed(LCurrentPosition, Y);
  if LHiddenTarget >= 0 then
  begin
    UpdateHiddenReveal(LHiddenTarget);
    if Y > 0 then
    begin
      LDestinationPosition := TextToViewPosition(GetPosition(1, LHiddenTarget));
    end
    else
    begin
      LDestinationPosition := TextToViewPosition(GetPosition(FLines.StringLength(LHiddenTarget) + 1, LHiddenTarget),
        True);
    end;

  end
  else
  begin
    Inc(LDestinationPosition.Row, Y);
  end;

  // 숨김 범위로 들어간 경우 행이 이미 문서 안이라 아래 두 갈래는 타지 않는다.
  if Y >= 0 then
  begin
    if LDestinationPosition.Row > FLineNumbers.Count then
    begin
      LDestinationPosition.Row := Max(1, FLineNumbers.Count);
      // SC: 줄 바꿈 — 행 번호는 줄 번호가 아니다. 마지막 행 끝 = 마지막 줄 끝.
      if PrepareWrapRows then
      begin
        LDestinationPosition := TextToViewPosition(GetPosition(FLines.StringLength(FLines.Count - 1) + 1,
          FLines.Count - 1));
      end
      else
      begin
        LDestinationPosition.Column := FLines.StringLength(LDestinationPosition.Row - 1) + 1;
      end;

      LClamped := True;
    end;
  end
  else
  if LDestinationPosition.Row < 1 then
    LDestinationPosition.Row := 1;

  { 주의: 마지막 줄 끝으로 붙는 경우는 위에서 Column 을 이미 정했다 — 다시 재면 그것을 덮는다. }
  if not LClamped then
    LDestinationPosition.Column := PixelAndRowToViewPosition(LGoalX, LDestinationPosition.Row).Column;

  LDestinationLineChar := ViewToTextPosition(LDestinationPosition);

  if not ASelectionCommand and (LDestinationLineChar.Line <> FPosition.SelectionStart.Line) then
  begin
    DoTrimTrailingSpaces(FPosition.SelectionStart.Line);
    DoTrimTrailingSpaces(LDestinationLineChar.Line);
  end;

  // SC: 줄 바꿈 — 짧은 행으로 내려와 행 끝(경계)에 붙었으면 그 행에 남는다. 다음 행 처음으로 넘기면 한 행을 건너뛴다.
  MoveCaretAndSelection(FPosition.SelectionStart, LDestinationLineChar, ASelectionCommand,
    IsWrapRowEndView(LDestinationPosition));

  { 다음 세로 이동이 이 x 를 이어받도록 도착한 자리와 함께 적어 둔다. }
  LCurrentPosition := ViewPosition;

  FVerticalMoveGoalX := LGoalX;
  FVerticalMoveRow := LCurrentPosition.Row;
  FVerticalMoveColumn := LCurrentPosition.Column;
end;

procedure TCustomTextEditor.MoveLinesDown;
var
  LTextPosition: TTextEditorTextPosition;
  LSelectionAvailable: Boolean;
  LSelectionStartPosition, LSelectionEndPosition: TTextEditorTextPosition;
begin
  LTextPosition := TextPosition;
  LSelectionAvailable := SelectionAvailable;

  BeginUpdate;
  try
    if LSelectionAvailable then
    begin
      LSelectionStartPosition := SelectionStartPosition;
      LSelectionEndPosition := SelectionEndPosition;

      SelectionStartPosition := GetPosition(1, LSelectionStartPosition.Line);
      SelectionEndPosition := GetPosition(FLines[LSelectionEndPosition.Line + 1].Length + 1, LSelectionEndPosition.Line + 1);
    end
    else
    begin
      LSelectionStartPosition := LTextPosition;
      LSelectionEndPosition := LTextPosition;

      SelectionStartPosition := GetPosition(1, LTextPosition.Line);
      SelectionEndPosition := GetPosition(FLines[LTextPosition.Line + 1].Length + 1, LTextPosition.Line + 1);
    end;

    if LSelectionEndPosition.Line + 1 < FLines.Count  then
    begin
      FUndoList.BeginBlock;
      try
        FUndoList.AddChange(crSelection, LTextPosition, LTextPosition, LTextPosition, '', FSelection.ActiveMode);
        FUndoList.AddChange(crDelete, LTextPosition, SelectionStartPosition, SelectionEndPosition, SelectedText, FSelection.ActiveMode);

        for var LLine := SelectionEndPosition.Line - 1 downto SelectionStartPosition.Line do
          FLines.SwapLines(LLine, LLine + 1);

        SelectionEndPosition := GetPosition(FLines[LSelectionEndPosition.Line + 1].Length + 1, LSelectionEndPosition.Line + 1);

        FUndoList.AddChange(crInsert, LTextPosition, SelectionStartPosition, SelectionEndPosition, '', FSelection.ActiveMode);

        FLines.SetLineStates(SelectionStartPosition.Line, SelectionEndPosition.Line, lsModified);
      finally
        FUndoList.EndBlock;
      end;
    end;
  finally
    EndUpdate;

    if LSelectionAvailable then
    begin
      SelectionStartPosition := GetPosition(1, LSelectionStartPosition.Line + 1);
      SelectionEndPosition := GetPosition(FLines[LSelectionEndPosition.Line + 1].Length + 1, LSelectionEndPosition.Line + 1);
    end
    else
      ClearSelection;

    Inc(LTextPosition.Line);
    TextPosition := LTextPosition;
  end;
end;

procedure TCustomTextEditor.MoveLinesUp;
var
  LTextPosition: TTextEditorTextPosition;
  LSelectionAvailable: Boolean;
  LSelectionStartPosition, LSelectionEndPosition: TTextEditorTextPosition;
begin
  LTextPosition := TextPosition;
  LSelectionAvailable := SelectionAvailable;

  BeginUpdate;
  try
    if LSelectionAvailable then
    begin
      LSelectionStartPosition := SelectionStartPosition;
      LSelectionEndPosition := SelectionEndPosition;
      SelectionStartPosition := GetPosition(1, LSelectionStartPosition.Line - 1);
      SelectionEndPosition := GetPosition(FLines[LSelectionEndPosition.Line].Length + 1, LSelectionEndPosition.Line);
    end
    else
    begin
      LSelectionStartPosition := LTextPosition;
      LSelectionEndPosition := LTextPosition;
      SelectionStartPosition := GetPosition(1, LTextPosition.Line - 1);
      SelectionEndPosition := GetPosition(FLines[LTextPosition.Line].Length + 1, LTextPosition.Line);
    end;

    if LSelectionStartPosition.Line - 1 >= 0 then
    begin
      FUndoList.BeginBlock;
      try
        FUndoList.AddChange(crSelection, LTextPosition, LTextPosition, LTextPosition, '', FSelection.ActiveMode);
        FUndoList.AddChange(crDelete, LTextPosition, SelectionStartPosition, SelectionEndPosition, SelectedText, FSelection.ActiveMode);

        for var LLine := SelectionStartPosition.Line to SelectionEndPosition.Line - 1 do
          FLines.SwapLines(LLine, LLine + 1);

        SelectionEndPosition := GetPosition(FLines[LSelectionEndPosition.Line].Length + 1, LSelectionEndPosition.Line);

        FUndoList.AddChange(crInsert, LTextPosition, SelectionStartPosition, SelectionEndPosition, '', FSelection.ActiveMode);

        FLines.SetLineStates(SelectionStartPosition.Line, SelectionEndPosition.Line, lsModified);
      finally
        FUndoList.EndBlock;
      end;
    end;
  finally
    EndUpdate;

    if LSelectionAvailable then
    begin
      SelectionStartPosition := GetPosition(1, LSelectionStartPosition.Line - 1);
      SelectionEndPosition := GetPosition(FLines[LSelectionEndPosition.Line - 1].Length + 1, LSelectionEndPosition.Line - 1);
    end
    else
      ClearSelection;

    Dec(LTextPosition.Line);
    TextPosition := LTextPosition;
  end;
end;

procedure TCustomTextEditor.BookmarkAnimStart(const ALine: Integer); //FI:O804
begin
  { 주의: <b>펄스를 없앴다</b>(사용자 지시 2026-09-09). 북마크는 찍고 나서 <b>가만히 있어야</b>
    눈이 그 자리를 기억한다 — 커졌다 작아지는 것은 찍는 순간에만 즐겁고, 그 뒤로는 스크롤할
    때마다 타이머가 화면을 다시 그리게 만든다.
    주의: 함수와 타이머는 <b>남겨 둔다</b> — 부르는 자리가 여럿이고, 되살릴 일이 생기면 여기
    한 곳만 고치면 된다. 지금은 다시 그리기만 한다(찍힌 캡이 바로 보이도록). }
  Invalidate;
end;

procedure TCustomTextEditor.BookmarkAnimTick(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  // 지속을 넘으면 종료, 아니면 재그리기로 다음 프레임 진행.
  if GetTickCount - FBookmarkAnimStartTick >= BOOKMARK_ANIM_DURATION_MS then
  begin
    FBookmarkAnimTimer.Enabled := False;
    FBookmarkAnimLine := -1;
  end;

  Invalidate;
end;

procedure TCustomTextEditor.MultiCaretTimerHandler(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  FMultiEdit.Draw := not FMultiEdit.Draw;

  Invalidate;
end;

procedure TCustomTextEditor.DrawnCaretTimerHandler(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  { focus gone: off until a paint with the focus starts it again }
  if not (Focused or FCaretHelper.ShowAlways) then
  begin
    FDrawnCaretTimer.Enabled := False;
    FDrawnCaretOn := False;
    Invalidate;

    Exit;
  end;

  FDrawnCaretOn := not FDrawnCaretOn;
  Invalidate;
end;

function TCustomTextEditor.DrawnCaretRect(out ARect: TRect): Boolean;
begin
  ARect := TRect.Empty;
  Result := False;
  if (csDesigning in ComponentState) or not FCaret.Visible or FCaret.NonBlinking.Active or FImeComposing or
    (Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0)) or not (Focused or FCaretHelper.ShowAlways) then
  begin
    Exit;
  end;

  { blinking: the timer made on the first paint with the focus; a caret moved shows at once and blinks from there }
  if FDrawnCaretTimer = nil then
  begin
    FDrawnCaretTimer := TTextEditorTimer.Create(Self);
    FDrawnCaretTimer.Interval := GetCaretBlinkTime;
    FDrawnCaretTimer.OnTimer := DrawnCaretTimerHandler;
  end;

  var LViewPosition := ViewPosition;
  if not FDrawnCaretTimer.Enabled or (LViewPosition.Row <> FDrawnCaretAt.Row) or
    (LViewPosition.Column <> FDrawnCaretAt.Column) then
  begin
    FDrawnCaretAt := LViewPosition;
    FDrawnCaretOn := True;
    FDrawnCaretTimer.Enabled := False;
    FDrawnCaretTimer.Enabled := True;
  end;

  if not FDrawnCaretOn or not IsViewRowOnScreen(LViewPosition.Row) then
  begin
    Exit;
  end;

  var LPoint := ViewPositionToPixels(LViewPosition);
  var LSize := FDrawnCaretSize;
  if (LSize.X <= 0) or (LSize.Y <= 0) then
  begin
    { the size ResetCaret works out, when it has not run: Delphi's line }
    LSize := Point(2, CaretRowHeight);
  end;

  ARect := Rect(LPoint.X + FCaretHelper.Offset.X, LPoint.Y + FCaretHelper.Offset.Y,
    LPoint.X + FCaretHelper.Offset.X + LSize.X, LPoint.Y + FCaretHelper.Offset.Y + LSize.Y);

  var LTextArea := ClientRect;
  DeflateMinimapAndSearchMapRect(LTextArea);
  Inc(LTextArea.Left, FLeftMargin.GetWidth);
  if not FSimpleMode then
  begin
    Inc(LTextArea.Left, FCodeFolding.GetWidth);
  end;

  Result := LTextArea.Contains(ARect.TopLeft);
end;

procedure TCustomTextEditor.OnCodeFoldingDelayTimer(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  FCodeFoldings.DelayTimer.Enabled := False;

  if FCodeFoldings.Rescan then
    RescanCodeFoldingRanges;
end;

procedure TCustomTextEditor.OpenLink(const AURI: string);
begin
  // 동사를 빈 문자열로 — 대상의 기본 동사를 쓴다(예전 nil 인자와 같다).
  System.ShellExecute.ShellOpen(AURI, '', '', '');
end;

procedure TCustomTextEditor.ValidateMultiCarets;
var
  LPMultiCaretRecord1, LPMultiCaretRecord2: PTextEditorMultiCaretRecord;
begin
  if Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0) then
  begin
    { Remove duplicate multi carets }
    for var LIndex1 := 0 to FMultiEdit.Carets.Count - 1 do
      for var LIndex2 := FMultiEdit.Carets.Count - 1 downto LIndex1 + 1 do
      begin
        LPMultiCaretRecord1 := FMultiEdit.Carets[LIndex1];
        LPMultiCaretRecord2 := FMultiEdit.Carets[LIndex2];

        if (LPMultiCaretRecord1^.ViewPosition.Row = LPMultiCaretRecord2^.ViewPosition.Row) and
          (LPMultiCaretRecord1^.ViewPosition.Column = LPMultiCaretRecord2^.ViewPosition.Column) then
        begin
          Dispose(LPMultiCaretRecord2);
          FMultiEdit.Carets.Delete(LIndex2);
        end;
      end;

    { Remove carets after line count }
    for var LIndex1 := FMultiEdit.Carets.Count - 1 downto 0 do
    begin
      LPMultiCaretRecord1 := FMultiEdit.Carets[LIndex1];

      if LPMultiCaretRecord1^.ViewPosition.Row > FLineNumbers.Count then
      begin
        Dispose(LPMultiCaretRecord1);
        FMultiEdit.Carets.Delete(LIndex1);
      end;
    end;

    if FMultiEdit.Carets.Count <= 1 then
      FreeMultiCarets;
  end;
end;

procedure TCustomTextEditor.ReplaceChanged(const AEvent: TTextEditorReplaceChanges);
begin
  if AEvent = rcEngineUpdate then
    AssignSearchEngine(FReplace.Engine);
end;

procedure TCustomTextEditor.RestoreCollapsedBackup;
var
  LLength: Integer;
  LLineNumber: Integer;
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
begin
  if not IsCodeFoldingVisible or not FCodeFoldings.AnyCollapsed then
    Exit;

  if Assigned(FCodeFoldings.CollapsedBackup) then
  begin
    LLength := Length(FCodeFoldings.RangeFromLine);

    for var LIndex := 0 to FCodeFoldings.CollapsedBackup.Count - 1 do
    begin
      LLineNumber := FCodeFoldings.CollapsedBackup[LIndex];

      if LLineNumber < LLength then
      begin
        LCodeFoldingRange := FCodeFoldings.RangeFromLine[LLineNumber];

        if Assigned(LCodeFoldingRange) then
          CodeFoldingCollapse(LCodeFoldingRange);
      end;
    end;

    FCodeFoldings.CollapsedBackup.Free;
    FCodeFoldings.CollapsedBackup := nil;
  end;
end;

procedure TCustomTextEditor.RightMarginChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  if FWordWrap.Active and (FWordWrap.Width = wwwRightMargin) then
    FLineNumbers.ResetCache := True;

  if not (csLoading in ComponentState) then
    Invalidate;
end;

procedure TCustomTextEditor.RulerChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  if not (csLoading in ComponentState) and FFile.Loaded then
    SizeOrFontChanged(False);

  if not (csLoading in ComponentState) then
    Invalidate;
end;

procedure TCustomTextEditor.ScanCodeFoldingRanges;
const
  DEFAULT_CODE_FOLDING_RANGE_INDEX = 0;

  function IsWholeWord(const AFirstChar, ALastChar: PChar): Boolean; inline;
  begin
    Result := not (AFirstChar^ in TCharacterSets.ValidFoldingWord) and not (ALastChar^ in TCharacterSets.ValidFoldingWord);
  end;

  function CountCharsBefore(const APText: PChar; const ACharacter: Char): Integer;
  var
    LPText: PChar;
  begin
    Result := 0;

    LPText := APText - 1;

    while LPText^ = ACharacter do
    begin
      Inc(Result);
      Dec(LPText);
    end;
  end;

  var
    LCurrentCodeFoldingRegion: TTextEditorCodeFoldingRegion;

  function OddCountOfStringEscapeChars(const APText: PChar): Boolean;
  begin
    Result := False;

    if LCurrentCodeFoldingRegion.StringEscapeChar <> TControlCharacters.Null then
      Result := Odd(CountCharsBefore(APText, LCurrentCodeFoldingRegion.StringEscapeChar));
  end;

  function EscapeChar(const APText: PChar): Boolean;
  begin
    Result := False;

    if LCurrentCodeFoldingRegion.EscapeChar <> TControlCharacters.Null then
      Result := APText^ = LCurrentCodeFoldingRegion.EscapeChar;
  end;

  function IsNextSkipChar(const APText: PChar; const ASkipRegionItem: TTextEditorSkipRegionItem): Boolean; inline;
  begin
    Result := False;

    if ASkipRegionItem.SkipIfNextCharIsNot <> TControlCharacters.Null then
      Result := APText^ = ASkipRegionItem.SkipIfNextCharIsNot;
  end;

  var
    LPText, LPKeyWord, LPBookmarkText, LPLineStart: PChar;
    LOpenTokenSkipFoldRangeList: TList;

  function SkipRegionsClose: Boolean;
  var
    LSkipRegionItem: TTextEditorSkipRegionItem;
  begin
    Result := False;

    { Note! Check Close before Open because close and open keys might be same. }
    if (LOpenTokenSkipFoldRangeList.Count > 0) and (LPText^ in FHighlighter.SkipCloseKeyChars) and not OddCountOfStringEscapeChars(LPText) then
    begin
      LSkipRegionItem := LOpenTokenSkipFoldRangeList.Last;

      LPKeyWord := PChar(LSkipRegionItem.CloseToken);
      LPBookmarkText := LPText;

      { Check if the close keyword found }
      while (LPText^ <> TControlCharacters.Null) and (LPKeyWord^ <> TControlCharacters.Null) and
        ((LPText^ = LPKeyWord^) or (LSkipRegionItem.SkipEmptyChars and (LPText^ < TCharacters.ExclamationMark))) do
      begin
        if not (LPText^ in [TCharacters.Space, TControlCharacters.Tab, TControlCharacters.Substitute]) then
          Inc(LPKeyWord);

        Inc(LPText);
      end;

      if LPKeyWord^ = TControlCharacters.Null then { If found, pop skip region from the stack }
      begin
        LOpenTokenSkipFoldRangeList.Delete(LOpenTokenSkipFoldRangeList.Count - 1);

        Result := True;
      end
      else
        LPText := LPBookmarkText; { Skip region close not found, return pointer back }
    end;
  end;

  function SkipRegionsOpen: Boolean;
  var
    LIndex: Integer;
    LSkipRegionItem: TTextEditorSkipRegionItem;
  begin
    Result := False;

    if (LPText^ in FHighlighter.SkipOpenKeyChars) and (LOpenTokenSkipFoldRangeList.Count = 0) then
    begin
      LIndex := 0;

      while LIndex < LCurrentCodeFoldingRegion.SkipRegions.Count do
      begin
        LSkipRegionItem := LCurrentCodeFoldingRegion.SkipRegions[LIndex];

        if (LPText^ = PChar(LSkipRegionItem.OpenToken)^) and not OddCountOfStringEscapeChars(LPText) and
          not IsNextSkipChar(LPText + LSkipRegionItem.OpenToken.Length, LSkipRegionItem) and
          not FollowsText(LPLineStart, LPText, LSkipRegionItem.NotAfter) then
        begin
          LPKeyWord := PChar(LSkipRegionItem.OpenToken);
          LPBookmarkText := LPText;

          { Check, if the open keyword found }
          while (LPText^ <> TControlCharacters.Null) and (LPKeyWord^ <> TControlCharacters.Null) and
            ((LPText^ = LPKeyWord^) or (LSkipRegionItem.SkipEmptyChars and (LPText^ < TCharacters.ExclamationMark))) do
          begin
            if not LSkipRegionItem.SkipEmptyChars or
              (LSkipRegionItem.SkipEmptyChars and not (LPText^ in [TCharacters.Space, TControlCharacters.Tab, TControlCharacters.Substitute])) then
              Inc(LPKeyWord);

            Inc(LPText);
          end;

          if LPKeyWord^ = TControlCharacters.Null then { If found, skip single line comment or push skip region into stack }
          begin
            if LSkipRegionItem.RegionType = ritSingleLineString then
            begin
              LPKeyWord := PChar(LSkipRegionItem.CloseToken);

              while (LPText^ <> TControlCharacters.Null) and
                ((LPText^ <> LPKeyWord^) or (LPText^ = LPKeyWord^) and OddCountOfStringEscapeChars(LPText)) do
                Inc(LPText);

              Inc(LPText);
            end
            else
            if LSkipRegionItem.RegionType = ritSingleLineComment then
              { Single line comment skip until next line }
              Exit(True)
            else
              LOpenTokenSkipFoldRangeList.Add(LSkipRegionItem);

            Dec(LPText); { The end of the while loop will increase }
            Break;
          end
          else
            LPText := LPBookmarkText; { Skip region open not found, return pointer back }
        end;

        Inc(LIndex);
      end;
    end;
  end;

  var
    LLine, LFoldCount: Integer;
    LBeginningOfLine: Boolean;
    LOpenTokenFoldRangeList: TList;

  procedure RegionItemsClose;

    procedure SetCodeFoldingRangeToLine(const ACodeFoldingRange: TTextEditorCodeFoldingRange);
    var
      LIndex: Integer;
    begin
      if ACodeFoldingRange.RegionItem.TokenEndIsPreviousLine then
      begin
        LIndex := LLine - 1;

        while (LIndex > 0) and FLines[LIndex - 1].IsEmpty do
          Dec(LIndex);

        ACodeFoldingRange.ToLine := LIndex
      end
      else
        ACodeFoldingRange.ToLine := LLine;
    end;

  var
    LIndexDecrease: Integer;
    LIndex: Integer;
    LCodeFoldingRange, LCodeFoldingRangeLast: TTextEditorCodeFoldingRange;

    { the closing brace at LPText ends a directive: the text of one is scanned for $REGION and $IFDEF }
    function IsDirectiveEnd: Boolean;
    begin
      var LBack := LPText;
      while (LBack > LPLineStart) and not CharInSet((LBack - 1)^, ['{', '}']) do
        Dec(LBack);
      Result := (LBack > LPLineStart) and ((LBack - 1)^ = '{') and (LBack^ = '$');
    end;

    function CheckCloseRegion(const ACloseToken: string): Boolean;
    begin
      Result := False;

      if (ACloseToken = '}') and (LCodeFoldingRange.RegionItem.OpenToken = '{') and IsDirectiveEnd then
      begin
        LPBookmarkText := LPText;
        Exit;
      end;

      LPKeyWord := PChar(ACloseToken);
      LPBookmarkText := LPText;

      { Check if the close keyword found }
      while (LPText^ <> TControlCharacters.Null) and (LPKeyWord^ <> TControlCharacters.Null) and (CaseUpper(LPText^) = LPKeyWord^) do
      begin
        Inc(LPText);
        Inc(LPKeyWord);
      end;

      if LPKeyWord^ = TControlCharacters.Null then { If found, pop skip region from the stack }
      begin
        if not LCodeFoldingRange.RegionItem.BreakCharFollows or
          LCodeFoldingRange.RegionItem.BreakCharFollows and IsWholeWord(LPBookmarkText - 1, LPText) then
        begin
          LOpenTokenFoldRangeList.RemoveItem(LCodeFoldingRange, TList.TDirection.FromEnd);

          Dec(LFoldCount);

          if not LCodeFoldingRange.IsExtraTokenFound and not LCodeFoldingRange.RegionItem.BreakIfNotFoundBeforeNextRegion.IsEmpty then
          begin
            LPText := LPBookmarkText;
            Result := True;
          end;

          SetCodeFoldingRangeToLine(LCodeFoldingRange);

          { Check if the code folding ranges have shared close }
          if FHighlighter.IsSharedCloseFound and (LOpenTokenFoldRangeList.Count > 0) then
          for var LItemIndex := LOpenTokenFoldRangeList.Count - 1 downto 0 do
          begin
            LCodeFoldingRangeLast := LOpenTokenFoldRangeList.Items[LItemIndex];

            if Assigned(LCodeFoldingRangeLast.RegionItem) and LCodeFoldingRangeLast.RegionItem.SharedClose then
            begin
              LPKeyWord := PChar(LCodeFoldingRangeLast.RegionItem.CloseToken);
              LPText := LPBookmarkText;

              while (LPText^ <> TControlCharacters.Null) and (LPKeyWord^ <> TControlCharacters.Null) and
                (CaseUpper(LPText^) = LPKeyWord^) do
              begin
                Inc(LPText);
                Inc(LPKeyWord);
              end;

              if LPKeyWord^ = TControlCharacters.Null then
              begin
                SetCodeFoldingRangeToLine(LCodeFoldingRangeLast);
                LOpenTokenFoldRangeList.RemoveItem(LCodeFoldingRangeLast, TList.TDirection.FromEnd);
                Dec(LFoldCount);
              end;
            end;
          end;

          if LCodeFoldingRange.RegionItem.SharedClose or LCodeFoldingRange.RegionItem.OpenIsClose then
            LPText := LPBookmarkText; { Go back where we were }
        end
        else
          LPText := LPBookmarkText; { Region close not found, return pointer back }
      end
      else
        LPText := LPBookmarkText; { Region close not found, return pointer back }
    end;

  begin
    if (LOpenTokenSkipFoldRangeList.Count <> 0) or (LOpenTokenFoldRangeList.Count <= 0) then
      Exit;

    if CaseUpper(LPText^) in FHighlighter.FoldCloseKeyChars then
    begin
      LIndexDecrease := 1;

      repeat
        LIndex := LOpenTokenFoldRangeList.Count - LIndexDecrease;

        if LIndex < 0 then
          Break;

        LCodeFoldingRange := LOpenTokenFoldRangeList.Items[LIndex];

        if LCodeFoldingRange.RegionItem.CloseTokenBeginningOfLine and not LBeginningOfLine then
          Exit;

        if CheckCloseRegion(LCodeFoldingRange.RegionItem.CloseToken) then
          Exit;

        if (LPText = LPBookmarkText) and not LCodeFoldingRange.RegionItem.AlternativeCloseToken.IsEmpty then
          if CheckCloseRegion(LCodeFoldingRange.RegionItem.AlternativeCloseToken) then
            Exit;

        Inc(LIndexDecrease);
      until Assigned(LCodeFoldingRange) and (LCodeFoldingRange.RegionItem.BreakIfNotFoundBeforeNextRegion.IsEmpty or
        (LOpenTokenFoldRangeList.Count - LIndexDecrease < 0));
    end;
  end;

  function RegionItemsOpen: Boolean;
  var
    LCodeFoldingRange: TTextEditorCodeFoldingRange;
    LRegionItem: TTextEditorCodeFoldingRegionItem;
    LPTempText, LPTempKeyWord: PChar;
    LTemp: string;
    LLength, LPosition: Integer;
    LSkipIfFoundAfterOpenToken: Boolean;
    LPBookmarkText2: PChar;
    LFoldRanges: TTextEditorCodeFoldingRanges;
  begin
    Result := False;

    if LOpenTokenSkipFoldRangeList.Count <> 0 then
      Exit;

    if CaseUpper(LPText^) in FHighlighter.FoldOpenKeyChars then
    begin
      LCodeFoldingRange := nil;

      if LOpenTokenFoldRangeList.Count > 0 then
        LCodeFoldingRange := LOpenTokenFoldRangeList.Last;

      if Assigned(LCodeFoldingRange) and LCodeFoldingRange.RegionItem.NoSubs then
        Exit;

      for var LIndex := 0 to LCurrentCodeFoldingRegion.Count - 1 do
      begin
        LRegionItem := LCurrentCodeFoldingRegion[LIndex];

        if LRegionItem.SingleInstance and LRegionItem.Processed then
          Continue;

        if (LRegionItem.OpenTokenBeginningOfLine and LBeginningOfLine) or not LRegionItem.OpenTokenBeginningOfLine then
        begin
          { Check if extra token found }
          if Assigned(LCodeFoldingRange) then
          begin
            if not LCodeFoldingRange.RegionItem.BreakIfNotFoundBeforeNextRegion.IsEmpty then
              if LPText^ = PChar(LCodeFoldingRange.RegionItem.BreakIfNotFoundBeforeNextRegion)^ then { If first character match }
              begin
                LPKeyWord := PChar(LCodeFoldingRange.RegionItem.BreakIfNotFoundBeforeNextRegion);
                LPBookmarkText := LPText;

                { Check if open keyword found }
                while (LPText^ <> TControlCharacters.Null) and (LPKeyWord^ <> TControlCharacters.Null) and
                  ((CaseUpper(LPText^) = LPKeyWord^) or (LPText^ in [TCharacters.Space,  TControlCharacters.Tab, TControlCharacters.Substitute])) do
                begin
                  if (LPKeyWord^ in [TCharacters.Space, TControlCharacters.Tab, TControlCharacters.Substitute]) or
                    not (LPText^ in [TCharacters.Space, TControlCharacters.Tab, TControlCharacters.Substitute]) then
                    Inc(LPKeyWord);

                  Inc(LPText);
                end;

                if LPKeyWord^ = TControlCharacters.Null then
                begin
                  LCodeFoldingRange.IsExtraTokenFound := True;
                  Continue;
                end
                else
                  LPText := LPBookmarkText; { Region not found, return pointer back }
              end;
          end;

          { First word after newline }
          if (CaseUpper(LPText^) = PChar(LRegionItem.OpenToken)^) and { If first character match }
            ((LRegionItem.After = '') or FollowsText(LPLineStart, LPText, LRegionItem.After)) and
            ((LRegionItem.NextCharIsNot = '') or ((LPText + LRegionItem.OpenToken.Length)^ <> LRegionItem.NextCharIsNot[1])) then
          begin
            LPKeyWord := PChar(LRegionItem.OpenToken);
            LPBookmarkText := LPText;

            { Check if open keyword found }
            while (LPText^ <> TControlCharacters.Null) and (LPKeyWord^ <> TControlCharacters.Null) and (CaseUpper(LPText^) = LPKeyWord^) do
            begin
              Inc(LPText);
              Inc(LPKeyWord);
            end;

            if not LRegionItem.OpenTokenCanBeFollowedBy.IsEmpty then
              if CaseUpper(LPText^) = PChar(LRegionItem.OpenTokenCanBeFollowedBy)^ then
              begin
                LPTempText := LPText;
                LPTempKeyWord := PChar(LRegionItem.OpenTokenCanBeFollowedBy);

                while (LPTempText^ <> TControlCharacters.Null) and (LPTempKeyWord^ <> TControlCharacters.Null) and (CaseUpper(LPTempText^) = LPTempKeyWord^) do
                begin
                  Inc(LPTempText);
                  Inc(LPTempKeyWord);
                end;

                if LPTempKeyWord^ = TControlCharacters.Null then
                  LPText := LPTempText;
              end;

            if LPKeyWord^ = TControlCharacters.Null then
            begin
              if (not LRegionItem.BreakCharFollows or LRegionItem.BreakCharFollows and IsWholeWord(LPBookmarkText - 1, LPText)) and
                not EscapeChar(LPBookmarkText - 1) then { Not interested in partial hits }
              begin
                { Check if special rule found }
                LSkipIfFoundAfterOpenToken := False;

                if FHighlighter.FoldTags then
                begin
                  LPTempText := LPText;

                  while LPTempText^ <> TControlCharacters.Null do
                  begin
                    if LPTempText^ = TCharacters.TagClose then
                      Break
                    else
                    if (LPTempText^ = TCharacters.Slash) and ((LPTempText + 1)^ = TCharacters.TagClose) then
                    begin
                      LSkipIfFoundAfterOpenToken := True;
                      Break;
                    end;

                    Inc(LPTempText);
                  end;
                end;

                if LSkipIfFoundAfterOpenToken then
                begin
                  LPText := LPBookmarkText; { Skip found, return pointer back }
                  Continue;
                end;

                if LRegionItem.SkipIfFoundAfterOpenTokenArrayCount > 0 then
                begin
                  LPBookmarkText := LPText;

                  while (LPText^ <> TControlCharacters.Null) and not LSkipIfFoundAfterOpenToken do
                  begin
                    if not LPText^.IsWhiteSpace then
                    for var LArrayIndex := 0 to LRegionItem.SkipIfFoundAfterOpenTokenArrayCount - 1 do
                    begin
                      LPKeyWord := PChar(LRegionItem.SkipIfFoundAfterOpenTokenArray[LArrayIndex]);

                      LPBookmarkText2 := LPText;

                      if CaseUpper(LPText^) = LPKeyWord^ then { If first character match }
                      begin
                        while (LPText^ <> TControlCharacters.Null) and (LPKeyWord^ <> TControlCharacters.Null) and (CaseUpper(LPText^) = LPKeyWord^) do
                        begin
                          Inc(LPText);
                          Inc(LPKeyWord);
                        end;

                        if LPKeyWord^ = TControlCharacters.Null then
                        begin
                          LSkipIfFoundAfterOpenToken := True;
                          Break; { for }
                        end
                        else
                          LPText := LPBookmarkText2; { Region not found, return pointer back }
                      end;
                    end;

                    Inc(LPText);
                  end;

                  if LSkipIfFoundAfterOpenToken then
                    Continue
                  else
                    LPText := LPBookmarkText;
                end;

                { Visual Basic has one liner if statements, skip if found. }
                if LRegionItem.CheckIfThenOneLiner then
                begin
                  LPTempText := LPText;
                  LLength := 0;

                  while LPText^ <> TControlCharacters.Null do
                  begin
                    Inc(LLength);
                    Inc(LPText);
                  end;

                  LPText := LPTempText;
                  SetString(LTemp, LPText, LLength + 1); { +1 from #0 }
                  LTemp := Vcl.TextEditor.Utils.Trim(LTemp);
                  LPosition := Pos('THEN', UpperCase(LTemp));

                  if (LPosition > 0) and (LPosition + 4 < LTemp.Length) then
                  begin
                    LPText := LPBookmarkText; { Skip found, return pointer back }
                    Continue;
                  end;
                end;

                if Assigned(LCodeFoldingRange) and not LCodeFoldingRange.RegionItem.BreakIfNotFoundBeforeNextRegion.IsEmpty and
                  not LCodeFoldingRange.IsExtraTokenFound and not LRegionItem.RemoveRange then
                begin
                  LOpenTokenFoldRangeList.RemoveItem(LCodeFoldingRange, TList.TDirection.FromEnd);
                  Dec(LFoldCount);
                end;

                if LOpenTokenFoldRangeList.Count > 0 then
                  LFoldRanges := TTextEditorCodeFoldingRange(LOpenTokenFoldRangeList.Last).SubCodeFoldingRanges
                else
                  LFoldRanges := FCodeFoldings.AllRanges;

                LCodeFoldingRange := LFoldRanges.Add(FCodeFoldings.AllRanges, LLine, GetLineIndentLevel(LLine - 1), LFoldCount, LRegionItem, LLine);

                { Open keyword found }
                LRegionItem.Processed := True;
                LOpenTokenFoldRangeList.Add(LCodeFoldingRange);
                Inc(LFoldCount);
                Dec(LPText); { The end of the while loop will increase }

                Result := LRegionItem.OpenTokenBreaksLine;

                if LRegionItem.OpenTokenBreaksLine and LRegionItem.RemoveRange then
                begin
                  LOpenTokenFoldRangeList.RemoveItem(LCodeFoldingRange, TList.TDirection.FromEnd);
                  Dec(LFoldCount);
                end;

                Break;
              end
              else
                LPText := LPBookmarkText; { Region not found, return pointer back }
            end
            else
              LPText := LPBookmarkText; { Region not found, return pointer back }
          end;
        end;
      end;
    end;
  end;

  var
    LCodeFoldingRangeIndexList: TList;

  function MultiHighlighterOpen: Boolean;
  var
    LChar: Char;
    LCodeFoldingRegion: TTextEditorCodeFoldingRegion;
  begin
    Result := False;

    if LOpenTokenSkipFoldRangeList.Count <> 0 then
      Exit;

    LChar := CaseUpper(LPText^);
    LPBookmarkText := LPText;

    for var LIndex := 1 to Highlighter.CodeFoldingRangeCount - 1 do { First (0) is the default range }
    begin
      LCodeFoldingRegion := Highlighter.CodeFoldingRegions[LIndex];

      if LChar = PChar(LCodeFoldingRegion.OpenToken)^ then { If first character match }
      begin
        LPKeyWord := PChar(LCodeFoldingRegion.OpenToken);

        { Check if open keyword found }
        while (LPText^ <> TControlCharacters.Null) and (LPKeyWord^ <> TControlCharacters.Null) and (CaseUpper(LPText^) = LPKeyWord^) do
        begin
          Inc(LPText);
          Inc(LPKeyWord);
        end;

        LPText := LPBookmarkText; { Return pointer always back }

        if LPKeyWord^ = TControlCharacters.Null then
        begin
          LCodeFoldingRangeIndexList.Add(Pointer(LIndex));
          LCurrentCodeFoldingRegion := Highlighter.CodeFoldingRegions[LIndex];

          Exit(True);
        end;
      end;
    end;
  end;

  procedure MultiHighlighterClose;
  var
    LChar: Char;
    LCodeFoldingRegion: TTextEditorCodeFoldingRegion;
  begin
    if LOpenTokenSkipFoldRangeList.Count <> 0 then
      Exit;

    LChar := CaseUpper(LPText^);
    LPBookmarkText := LPText;

    for var LIndex := 1 to Highlighter.CodeFoldingRangeCount - 1 do { First (0) is the default range }
    begin
      LCodeFoldingRegion := Highlighter.CodeFoldingRegions[LIndex];

      if LChar = PChar(LCodeFoldingRegion.CloseToken)^ then { If first character match }
      begin
        LPKeyWord := PChar(LCodeFoldingRegion.CloseToken);

        { Check if close keyword found }
        while (LPText^ <> TControlCharacters.Null) and (LPKeyWord^ <> TControlCharacters.Null) and
          (CaseUpper(LPText^) = LPKeyWord^) do
        begin
          Inc(LPText);
          Inc(LPKeyWord);
        end;

        LPText := LPBookmarkText; { Return pointer always back }

        if LPKeyWord^ = TControlCharacters.Null then
        begin
          if LCodeFoldingRangeIndexList.Count > 0 then
            LCodeFoldingRangeIndexList.Delete(LCodeFoldingRangeIndexList.Count - 1);

          if LCodeFoldingRangeIndexList.Count > 0 then
            LCurrentCodeFoldingRegion := Highlighter.CodeFoldingRegions[Integer(LCodeFoldingRangeIndexList.Last)]
          else
            LCurrentCodeFoldingRegion := Highlighter.CodeFoldingRegions[DEFAULT_CODE_FOLDING_RANGE_INDEX];

          Exit;
        end;
      end;
    end;
  end;

  procedure AddTagFolds;
  var
    LDefaultRegion: TTextEditorCodeFoldingRegion;
    LPText: PChar;
    LAdded: Boolean;
    LTokenName: string;
    LOpenToken, LCloseToken: string;
    LRegionItem: TTextEditorCodeFoldingRegionItem;
    LOpenTokenEndChar: Char;
  begin
    LDefaultRegion := FHighlighter.CodeFoldingRegions[DEFAULT_CODE_FOLDING_RANGE_INDEX];
    LPText := PChar(FLines.Text);
    LAdded := False;

    while LPText^ <> TControlCharacters.Null do
    begin
      if LPText^ = TCharacters.TagOpen then
      begin
        Inc(LPText);

        if not (LPText^ in [TCharacters.QuestionMark, TCharacters.ExclamationMark, TCharacters.Slash]) then
        begin
          LTokenName := '';

          while (LPText^ <> TControlCharacters.Null) and not (LPText^ in [TControlCharacters.Tab, TCharacters.Space, TCharacters.TagClose]) do
          begin
            if IsLineTerminatorCharacter(LPText^) then
              Break;

            LTokenName := LTokenName + CaseUpper(LPText^);

            Inc(LPText);
          end;

          LOpenTokenEndChar := LPText^;

          if not Highlighter.InCodeFoldingVoidElements(LTokenname) then
          begin
            if LPText^ in [TCharacters.Space, TControlCharacters.Tab] then
            while (LPText^ <> TControlCharacters.Null) and not (LPText^ in [TCharacters.Slash, TCharacters.TagClose]) do
            begin
              if IsLineTerminatorCharacter(LPText^) then
                Break;

              Inc(LPText);

              if LPText^ in ['"', ''''] then
              begin
                Inc(LPText);

                while (LPText^ <> TControlCharacters.Null) and not (LPText^ in ['"', '''']) do
                  Inc(LPText);
              end;
            end;

            if not LTokenName.IsEmpty and (LPText^ = TCharacters.TagClose) and ((LPText - 1)^ <> TCharacters.Slash) then
            begin
              LOpenToken := TCharacters.TagOpen + LTokenName;

              if not LDefaultRegion.Contains(LOpenToken) then
              begin
                LOpenToken := LOpenToken.Trim + LOpenTokenEndChar;
                LCloseToken := TCharacters.CloseTagOpen + LTokenName + TCharacters.TagClose;

                LRegionItem := LDefaultRegion.Add(LOpenToken, LCloseToken);
                LRegionItem.BreakCharFollows := False;
                LRegionItem.ShowGuideLine := FCodeFolding.GuideLines.Visible;

                LAdded := True;
              end;
            end;
          end;
        end;
      end;

      Inc(LPText);
    end;

    if LAdded then
    begin
      FHighlighter.AddKeyChar(ctFoldOpen, TCharacters.TagOpen);
      FHighlighter.AddKeyChar(ctFoldClose, TCharacters.TagOpen);
    end;
  end;

  var
    LLastFoldRange: TTextEditorCodeFoldingRange;

  { runs of two or more shown lines starting with the highlighter's FoldCommentRuns (Pascal's /// XML documentation:
    the scan skips line comments, so no region item can open there): a fold each, under the innermost fold around it }
  procedure AddCommentRunFolds;
  var
    LRunStart, LRunEnd: Integer;

    procedure AddRun;
    begin
      if LRunEnd > LRunStart then
      begin
        var LParent: TTextEditorCodeFoldingRange := nil;

        for var LRangeIndex := 0 to FCodeFoldings.AllRanges.AllCount - 1 do
        begin
          var LRange := FCodeFoldings.AllRanges[LRangeIndex];

          if Assigned(LRange) and (LRange.FromLine < LRunStart) and (LRange.ToLine >= LRunEnd) and
            (not Assigned(LParent) or (LRange.FromLine > LParent.FromLine)) then
            LParent := LRange;
        end;

        if Assigned(LParent) then
          LParent.SubCodeFoldingRanges.Add(FCodeFoldings.AllRanges, LRunStart, GetLineIndentLevel(LRunStart - 1),
            LParent.FoldRangeLevel + 1, FHighlighter.CommentRunRegionItem, LRunEnd)
        else
          FCodeFoldings.AllRanges.Add(FCodeFoldings.AllRanges, LRunStart, GetLineIndentLevel(LRunStart - 1), 0,
            FHighlighter.CommentRunRegionItem, LRunEnd);
      end;

      LRunStart := 0;
      LRunEnd := 0;
    end;

  begin
    LRunStart := 0;
    LRunEnd := 0;

    for var LIndex := 1 to Length(FLineNumbers.Cache) - 1 do
    begin
      var LLineNumber := FLineNumbers.Cache[LIndex];

      { a collapsed fold (this kind kept from before, or another) is not made again }
      var LCollapsed := (LLineNumber < Length(FCodeFoldings.RangeFromLine)) and
        Assigned(FCodeFoldings.RangeFromLine[LLineNumber]) and FCodeFoldings.RangeFromLine[LLineNumber].Collapsed;

      var LIsRunLine := not LCollapsed and (LLineNumber <= FLines.Count) and
        Vcl.TextEditor.Utils.Trim(FLines[LLineNumber - 1]).StartsWith(FHighlighter.FoldCommentRuns);

      if LIsRunLine and (LRunEnd > 0) and (LLineNumber = LRunEnd + 1) then
        LRunEnd := LLineNumber
      else
      begin
        AddRun;

        if LIsRunLine then
        begin
          LRunStart := LLineNumber;
          LRunEnd := LLineNumber;
        end;
      end;
    end;

    AddRun;
  end;

  { a class's or a record's sections (the highlighter's FoldSections: Pascal's private, public, published ...): a fold
    each, from its line to the line before the next section or the end - under the class's (a class folds with no
    folds of its own scanned inside, NoSubs) }
  procedure AddSectionFolds;

    function IsSectionLine(const ALine: string): Boolean;
    begin
      var LText := LowerCase(Vcl.TextEditor.Utils.Trim(ALine));

      { a comment after the word: public // the API }
      for var LMark in ['//', '{', '(*'] do
        if Pos(LMark, LText) > 0 then
          LText := Vcl.TextEditor.Utils.Trim(Copy(LText, 1, Pos(LMark, LText) - 1));

      while Pos('  ', LText) > 0 do
        LText := StringReplace(LText, '  ', ' ', [rfReplaceAll]);

      Result := False;

      for var LSection in FHighlighter.FoldSections do
        if LText = LSection then
          Exit(True);
    end;

    procedure AddSection(const AOwner: TTextEditorCodeFoldingRange; const AFromLine, AToLine: Integer);
    begin
      if (AFromLine = 0) or (AToLine <= AFromLine) then
        Exit;

      { a collapsed fold there (this kind kept from before, or another) is not made again }
      if (AFromLine < Length(FCodeFoldings.RangeFromLine)) and Assigned(FCodeFoldings.RangeFromLine[AFromLine]) and
        FCodeFoldings.RangeFromLine[AFromLine].Collapsed then
        Exit;

      AOwner.SubCodeFoldingRanges.Add(FCodeFoldings.AllRanges, AFromLine, GetLineIndentLevel(AFromLine - 1),
        AOwner.FoldRangeLevel + 1, FHighlighter.SectionRegionItem, AToLine);
    end;

  begin
    { the classes and records first: the sections' folds are added to the same list }
    var LOwners: TArray<TTextEditorCodeFoldingRange> := nil;

    for var LRangeIndex := 0 to FCodeFoldings.AllRanges.AllCount - 1 do
    begin
      var LRange := FCodeFoldings.AllRanges[LRangeIndex];

      if Assigned(LRange) and Assigned(LRange.RegionItem) and not LRange.Collapsed and
        (SameText(LRange.RegionItem.OpenToken, 'CLASS') or SameText(LRange.RegionItem.OpenToken, 'RECORD')) then
        LOwners := LOwners + [LRange];
    end;

    for var LOwner in LOwners do
    begin
      var LSectionLine := 0;

      for var LLineNumber := LOwner.FromLine + 1 to Min(LOwner.ToLine - 1, FLines.Count) do
        if IsSectionLine(FLines[LLineNumber - 1]) then
        begin
          AddSection(LOwner, LSectionLine, LLineNumber - 1);
          LSectionLine := LLineNumber;
        end;

      AddSection(LOwner, LSectionLine, LOwner.ToLine - 1);
    end;
  end;

  procedure ScanCodeFolds;
  var
    LPreviousLine: Integer;
    LProgress: Int64;
    LProgressPosition: Int64;
    LProgressInc: Int64;
    LLength: Int64;
    LProgressPositionInc: Integer;
    LCancelled: Boolean;
    LCodeFoldingRange: TTextEditorCodeFoldingRange;
    LCharSet: TTextEditorCharSet;
  begin
    LFoldCount := 0;
    LOpenTokenSkipFoldRangeList := TList.Create;
    LOpenTokenFoldRangeList := TList.Create;
    LCodeFoldingRangeIndexList := TList.Create;
    try
      if FHighlighter.FoldTags then
        AddTagFolds;

      { Go through the text line by line, character by character }
      LPreviousLine := -1;

      LCodeFoldingRangeIndexList.Add(Pointer(DEFAULT_CODE_FOLDING_RANGE_INDEX));

      if Highlighter.CodeFoldingRangeCount > 0 then
        LCurrentCodeFoldingRegion := Highlighter.CodeFoldingRegions[DEFAULT_CODE_FOLDING_RANGE_INDEX];

      for var LIndex := 0 to LCurrentCodeFoldingRegion.Count - 1 do
        LCurrentCodeFoldingRegion[LIndex].Processed := False;

      LProgress := 0;
      LProgressPosition := 0;
      LProgressInc := 0;
      LProgressPositionInc := 1;
      LCancelled := False;

      if FLines.ShowProgress then
      begin
        FLines.ProgressPosition := 0;
        FLines.ProgressType := ptProcessing;

        LLength := Length(FLineNumbers.Cache) - 1;
        LProgressInc := Max(LLength div 100, 1);
        LProgressPositionInc := Max(Round(100 / LLength), 1);
      end;

      LCharSet := FHighlighter.FoldCloseKeyChars + FHighlighter.FoldOpenKeyChars;

      for var LIndex := 1 to Length(FLineNumbers.Cache) - 1 do
      begin
        LLine := FLineNumbers.Cache[LIndex];

        LCodeFoldingRange := nil;

        if LLine < Length(FCodeFoldings.RangeFromLine) then
          LCodeFoldingRange := FCodeFoldings.RangeFromLine[LLine];

        if Assigned(LCodeFoldingRange) and LCodeFoldingRange.Collapsed then
        begin
          LPreviousLine := LLine;
          Continue;
        end;

        if LPreviousLine <> LLine then
        begin
          LPText := PChar(FLines[LLine - 1]); { 0-based }
          LPLineStart := LPText;
          LBeginningOfLine := True;

          while LPText^ <> TControlCharacters.Null do
          begin
            { SkipEmptySpace }
            while (LPText^ <> TControlCharacters.Null) and (LPText^ < TCharacters.ExclamationMark) do
              Inc(LPText);

            if LPText^ = TControlCharacters.Null then
              Break;

            if hoMultiHighlighter in Highlighter.Options then
              if not MultiHighlighterOpen then
                MultiHighlighterClose;

            if SkipRegionsClose then
              Continue; { while LPText^ <> TControlCharacters.Null do }

            if SkipRegionsOpen then
              Break; { Line comment breaks }

            { SkipEmptySpace }
            while (LPText^ <> TControlCharacters.Null) and (LPText^ < TCharacters.ExclamationMark) do
              Inc(LPText);

            if LPText^ = TControlCharacters.Null then
              Break;

            if LOpenTokenSkipFoldRangeList.Count = 0 then
            begin
              RegionItemsClose;

              if RegionItemsOpen then
                Break; { OpenTokenBreaksLine region item option breaks }
            end;

            if LPText^ <> TControlCharacters.Null then
              Inc(LPText);

            { Skip rest of the word }
            while (LPText^ <> TControlCharacters.Null) and not IsWordBreakChar(LPText^) do
              Inc(LPText);

            LBeginningOfLine := False; { Not in the beginning of the line anymore }
          end;
        end;

        LPreviousLine := LLine;

        if FLines.ShowProgress then
        begin
          Inc(LProgressPosition);

          if LProgressPosition > LProgress then
          begin
            FLines.ProgressPosition := FLines.ProgressPosition + LProgressPositionInc;

            if Assigned(FEvents.OnLoadingProgress) then
              FEvents.OnLoadingProgress(Self, LCancelled)
            else
              Paint;

            if LCancelled then
              Exit;

            Inc(LProgress, LProgressInc);
          end;
        end;
      end;

      { Check the last not empty line }
      LLine := FLines.Count - 1;

      while (LLine >= 0) and FLines[LLine].Trim.IsEmpty do
        Dec(LLine);

      if LLine >= 0 then
      begin
        LPText := PChar(FLines[LLine]);
        LPLineStart := LPText;

        while LOpenTokenFoldRangeList.Count > 0 do
        begin
          LLastFoldRange := LOpenTokenFoldRangeList.Last;

          if Assigned(LLastFoldRange) then
          begin
            Inc(LLine);
            LLine := Min(LLine, FLines.Count);

            if LLastFoldRange.RegionItem.OpenIsClose then
              LLastFoldRange.ToLine := LLine;

            LOpenTokenFoldRangeList.RemoveItem(LLastFoldRange, TList.TDirection.FromEnd);
            Dec(LFoldCount);
            RegionItemsClose;
          end;
        end;
      end;

      if not FHighlighter.FoldCommentRuns.IsEmpty then
        AddCommentRunFolds;

      if Length(FHighlighter.FoldSections) > 0 then
        AddSectionFolds;
    finally
      LCodeFoldingRangeIndexList.Free;
      LOpenTokenSkipFoldRangeList.Free;
      LOpenTokenFoldRangeList.Free;
    end;
  end;

  procedure ScanTextFolds;

    function LeftCharCount(const ALine: string; const AChar: Char): Integer;
    begin
      Result := 0;

      for var LIndex := 1 to ALine.Length do
      if ALine[LIndex] = AChar then
        Inc(Result)
      else
        Break;
    end;

  var
    LPreviousLine, LPreviousCharCount, LBlockCommentIndex: Integer;
    LInsideBlockComment, LCancelled: Boolean;
    LFoldRangeList: TList;
    LProgress, LProgressPosition, LProgressInc: Int64;
    LCodeFoldingRange: TTextEditorCodeFoldingRange;
    LTextLine: string;
    LCharCount: Integer;
    LFoldRange: TTextEditorCodeFoldingRange;
    LCommentIndex, LLength: Integer;
    LCommentFound: Boolean;
    LFoldRanges: TTextEditorCodeFoldingRanges;
  begin
    LPreviousLine := -1;
    LPreviousCharCount := -1;
    LBlockCommentIndex := 0;
    LInsideBlockComment := False;
    LFoldRangeList := TList.Create;
    try
      LProgress := 0;
      LProgressPosition := 0;
      LProgressInc := 0;
      LCancelled := False;

      if FLines.ShowProgress then
      begin
        FLines.ProgressPosition := 0;
        FLines.ProgressType := ptProcessing;
        LProgressInc := (Length(FLineNumbers.Cache) - 1) div 100;
      end;

      for var LIndex := 1 to Length(FLineNumbers.Cache) - 1 do
      begin
        LLine := FLineNumbers.Cache[LIndex];

        if LLine < Length(FCodeFoldings.RangeFromLine) then
          LCodeFoldingRange := FCodeFoldings.RangeFromLine[LLine]
        else
          Break;

        if Assigned(LCodeFoldingRange) and LCodeFoldingRange.Collapsed then
        begin
          LPreviousLine := LLine;
          Continue;
        end;

        LTextLine := Vcl.TextEditor.Utils.Trim(FLines[LLine - 1]);

        if FCodeFolding.Outlining and not LTextLine.IsEmpty then
        begin
          if LInsideBlockComment then
          begin
            LInsideBlockComment := Pos(FHighlighter.Comments.BlockComments[LBlockCommentIndex], LTextLine) = 0;

            if LInsideBlockComment then
              Continue;
          end
          else
          begin
            LCommentFound := False;
            LCommentIndex := 0;
            LLength := Length(FHighlighter.Comments.LineComments);

            while LCommentIndex < LLength do
            begin
              if Pos(FHighlighter.Comments.LineComments[LCommentIndex], LTextLine) = 1 then
              begin
                LCommentFound := True;
                Break;
              end;

              Inc(LCommentIndex);
            end;

            if LCommentFound then
              Continue;

            if not (cfoFoldMultilineComments in FCodeFolding.Options) then
            begin
              LInsideBlockComment := False;
              LCommentIndex := 0;
              LLength := Length(FHighlighter.Comments.BlockComments);

              while LCommentIndex < LLength do
              begin
                if (Pos(FHighlighter.Comments.BlockComments[LCommentIndex], LTextLine) <> 0) and
                  (Pos(FHighlighter.Comments.BlockComments[LCommentIndex + 1], LTextLine) = 0)then
                begin
                  LInsideBlockComment := True;
                  LBlockCommentIndex := LCommentIndex + 1;
                  Break;
                end;

                Inc(LCommentIndex, 2);
              end;

              if LInsideBlockComment then
                Continue;
            end;
          end;
        end;

        if LPreviousLine <> LLine then
        begin
          LTextLine := FLines[LLine - 1];
          if FCodeFolding.TextFolding.OutlinedBySpacesAndTabs then
          begin
            LCharCount := LeftSpaceCount(LTextLine);
          end
          else
          begin
            LCharCount := LeftCharCount(LTextLine, FCodeFolding.TextFolding.OutlineCharacter);
          end;

          if LFoldRangeList.Count > 0 then
          begin
            LLastFoldRange := TTextEditorCodeFoldingRange(LFoldRangeList.Last);
            LFoldRanges := LLastFoldRange.SubCodeFoldingRanges
          end
          else
          begin
            LLastFoldRange := nil;
            LFoldRanges := FCodeFoldings.AllRanges;
          end;

          if Vcl.TextEditor.Utils.Trim(LTextLine).IsEmpty then
          while LFoldRangeList.Count > 0 do
          begin
            LLastFoldRange.ToLine := LLine - 1;
            LFoldRangeList.RemoveItem(LLastFoldRange, TList.TDirection.FromEnd);

            if LFoldRangeList.Count > 0 then
              LLastFoldRange := TTextEditorCodeFoldingRange(LFoldRangeList.Last);
          end
          else
          if LCharCount > LPreviousCharCount then
            LFoldRangeList.Add(LFoldRanges.Add(FCodeFoldings.AllRanges, LLine, 0, LCharCount, nil, LLine))
          else
          if (LCharCount < LPreviousCharCount) and (LFoldRangeList.Count > 0) then
          begin
            while (LFoldRangeList.Count > 0) and (LLastFoldRange.FoldRangeLevel > LCharCount) do
            begin
              LLastFoldRange.ToLine := LLine - 1;
              LFoldRangeList.RemoveItem(LLastFoldRange, TList.TDirection.FromEnd);

              if LFoldRangeList.Count > 0 then
                LLastFoldRange := TTextEditorCodeFoldingRange(LFoldRangeList.Last);
            end;

            if (LFoldRangeList.Count = 0) or (TTextEditorCodeFoldingRange(LFoldRangeList.Last).FoldRangeLevel <> LCharCount) then
              LFoldRangeList.Add(LFoldRanges.Add(FCodeFoldings.AllRanges, LLine, 0, LCharCount, nil, LLine));
          end
          else
          if not Vcl.TextEditor.Utils.Trim(LTextLine).IsEmpty and (LFoldRangeList.Count = 0) then
            LFoldRangeList.Add(LFoldRanges.Add(FCodeFoldings.AllRanges, LLine, 0, LCharCount, nil, LLine));

          LPreviousCharCount := LCharCount;
        end;

        LPreviousLine := LLine;

        if FLines.ShowProgress then
        begin
          Inc(LProgressPosition);

          if LProgressPosition > LProgress then
          begin
            FLines.ProgressPosition := FLines.ProgressPosition + 1;

            if Assigned(FEvents.OnLoadingProgress) then
              FEvents.OnLoadingProgress(Self, LCancelled)
            else
              Paint;

            if LCancelled then
              Exit;

            Inc(LProgress, LProgressInc);
          end;
        end;
      end;

      LLine := FLines.Count - 1;

      while (LLine >= 0) and Vcl.TextEditor.Utils.Trim(FLines[LLine]).IsEmpty do
        Dec(LLine);

      if LLine >= 0 then
      while LFoldRangeList.Count > 0 do
      begin
        LFoldRange := TTextEditorCodeFoldingRange(LFoldRangeList.First);

        if Assigned(LFoldRange) then
        begin
          Inc(LLine);
          LLine := Min(LLine, FLines.Count);
          LFoldRange.ToLine := LLine;
          LFoldRangeList.RemoveItem(LFoldRange, TList.TDirection.FromEnd);
        end;
      end;
    finally
      LFoldRangeList.Free;
    end;
  end;

begin
  if FSimpleMode or not Assigned(FLineNumbers.Cache) or not IsCodeFoldingVisible or (FLines.Count <= 1) or FHighlighter.Loading then
    Exit;

  if FCodeFolding.TextFolding.Active then
    ScanTextFolds
  else
  if FHighlighter.CodeFoldingRangeCount > 0 then
    ScanCodeFolds;  // 하이라이터에 코드폴딩 영역이 없으면 스캔 생략(nil 영역 AV 방지)
end;

{ 주의: <b>가로 스크롤 그림자의 GDI 절반을 지웠다</b>(2026-09-15). <c>TBitmap</c> 하나와 힙 버퍼
  (<c>ReallocMem</c>)를 만들고 폭만큼 루프를 돌며 알파 표를 채웠는데, <b>읽는 곳이 한 군데도
  없었다</b> — 그림자는 <c>PaintD2D</c> 가 <c>FillRect</c> 를 폭만큼 겹쳐 그린다. 스크롤 설정을
  건드릴 때마다(<c>ScrollingChanged</c>) 그 표를 다시 계산하고 있었다. }

procedure TCustomTextEditor.ScrollingChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  // SC: 픽셀 스크롤 — 배치 무효화. soPastEndOfFileMarker·PastEndOfFileLines 의 세터가 이 OnChange 로 온다.
  InvalidateRowLayout;
  UpdateScrollBars;
end;

procedure TCustomTextEditor.ScrollTimerHandler(ASender: TObject); //FI:O804 Method parameter is declared but never used
var
  LCursorPoint: TPoint;
  LViewPosition: TTextEditorViewPosition;
  LTextPosition: TTextEditorTextPosition;
  LLine: Integer;
begin
  IncPaintLock;
  try
    Winapi.Windows.GetCursorPos(LCursorPoint);
    LCursorPoint := ScreenToClient(LCursorPoint);

    LViewPosition := PixelsToViewPosition(LCursorPoint.X, LCursorPoint.Y);

    LViewPosition.Row := EnsureRange(LViewPosition.Row, 1, Max(FLineNumbers.Count, 1));

    if LCursorPoint.Y > ClientRect.Height then
      LViewPosition.Column := FLines.ExpandedStringLengths[LViewPosition.Row - 1] + 1;

    if FScrollHelper.Delta.X <> 0 then
      SetHorizontalScrollPosition(FScrollHelper.HorizontalPosition + FScrollHelper.Delta.X);

    if FScrollHelper.Delta.Y <> 0 then
    begin
      if GetKeyState(vkShift) < 0 then
      begin
        TopLine := TopLine + FScrollHelper.Delta.Y * FLineNumbers.VisibleCount;
      end
      else
      begin
        TopLine := TopLine + FScrollHelper.Delta.Y;
      end;

      LLine := TopLine;

      if FScrollHelper.Delta.Y > 0 then
        Inc(LLine, FLineNumbers.VisibleCount - 1);

      LViewPosition.Row := EnsureRange(LLine, 1, Max(FLineNumbers.Count, 1));
    end;

    if not FMouse.IsScrolling then
    begin
      LTextPosition := ViewToTextPosition(LViewPosition);

      if not IsSamePosition(TextPosition, LTextPosition) then
      begin
        TextPosition := LTextPosition;

        if MouseCapture then
          SetSelectionEndPosition(LTextPosition);
      end;
    end;

    ComputeScroll(LCursorPoint);
  finally
    DecPaintLock;
  end;
end;

function TCustomTextEditor.GetPreviousBreakPosition(const ATextPosition: TTextEditorTextPosition): TTextEditorTextPosition;
var
  LPLine: PChar;
begin
  Result := ATextPosition;

  LPLine := PChar(FLines.TextLines[ATextPosition.Line]);

  Inc(LPLine, ATextPosition.Char - 1);

  if not IsWordBreakChar(LPLine^) then
  begin
    while not IsWordBreakChar(LPLine^) and (Result.Char > 0) do
    begin
      Dec(LPLine);
      Dec(Result.Char);
    end;

    Inc(Result.Char);
  end;
end;

function TCustomTextEditor.GetNextBreakPosition(const ATextPosition: TTextEditorTextPosition): TTextEditorTextPosition;
var
  LTextLine: string;
  LLength: Integer;
  LPLine: PChar;
begin
  Result := ATextPosition;

  LTextLine := FLines.TextLines[ATextPosition.Line];
  LLength := LTextLine.Length;
  LPLine := PChar(LTextLine);

  Inc(LPLine, ATextPosition.Char - 1);

  if (ATextPosition.Char > 1) and not IsWordBreakChar((LPLine - 1)^) then
  begin
    while not IsWordBreakChar(LPLine^) and (Result.Char < LLength) do
    begin
      Inc(LPLine);
      Inc(Result.Char);
    end;

    Dec(Result.Char);
  end;
end;

procedure TCustomTextEditor.SearchChanged(const AEvent: TTextEditorSearchChanges);
begin
  case AEvent of
    scEngineUpdate:
      begin
        AssignSearchEngine(FSearch.Engine);

        SearchAll;

        if Assigned(FEvents.OnSearchEngineChanged) then
          FEvents.OnSearchEngineChanged(Self);
      end;
    scSearch:
      if FSearch.Enabled and SearchAll then
      begin
        if not Assigned(Parent) then
          Exit;

        if FSearch.InSelection.Active and
          not IsSamePosition(FSearch.InSelection.SelectionStartPosition, FSearch.InSelection.SelectionEndPosition) then
        begin
          TextPosition := FSearch.InSelection.SelectionStartPosition;
        end
        else
        begin
          TextPosition := GetBOFPosition;
        end;

        if SelectionAvailable then
          TextPosition := SelectionStartPosition;

        FindNext;
      end;
    scInSelectionActive:
      begin
        if FSearch.InSelection.Active then
        begin
          FSearch.InSelection.SelectionStartPosition := GetPreviousBreakPosition(SelectionStartPosition);
          FSearch.InSelection.SelectionEndPosition := GetNextBreakPosition(SelectionEndPosition);
          FPosition.SelectionStart := TextPosition;
          FPosition.SelectionEnd := FPosition.SelectionStart;
        end;

        SearchAll;
      end;
    scVisible:
      SizeOrFontChanged(False);
  end;

  FLeftMarginWidth := GetLeftMarginWidth;
  ClearMinimapBuffer;

  Invalidate;
end;

procedure TCustomTextEditor.SelectionChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  Invalidate;
end;

procedure TCustomTextEditor.SetActiveLine(const AValue: TTextEditorActiveLine);
begin
  FActiveLine.Assign(AValue);
end;

procedure TCustomTextEditor.SetCaretIndex(const AValue: Integer);
var
  LPText: PChar;
  LIndex: Integer;
  LTextPosition: TTextEditorTextPosition;
  LLineBreak: Boolean;
begin
  LPText := PChar(Text);
  LIndex := 0;
  LTextPosition := GetPosition(1, 0);

  while (LPText^ <> TControlCharacters.Null) and (LIndex < AValue) do
  begin
    LLineBreak := IsLineTerminatorCharacter(LPText^);

    if LPText^ = TControlCharacters.CarriageReturn then
    begin
      Inc(LIndex);
      Inc(LPText);
    end;

    if LPText^ = TControlCharacters.Linefeed then
    begin
      Inc(LIndex);
      Inc(LPText);
    end;

    if LLineBreak then
    begin
      LTextPosition.Char := 1;
      LTextPosition.Line := LTextPosition.Line + 1;
    end
    else
    begin
      LTextPosition.Char := LTextPosition.Char + 1;

      Inc(LIndex);
      Inc(LPText);
    end;
  end;

  TextPosition := LTextPosition;
end;

procedure TCustomTextEditor.SetCodeFolding(const AValue: TTextEditorCodeFolding);
begin
  FCodeFolding.Assign(AValue);

  if AValue.Visible then
    InitCodeFolding;
end;

procedure TCustomTextEditor.SetDefaultKeyCommands;
begin
  FKeyCommands.ResetDefaults;
end;

procedure TCustomTextEditor.SetFileMaxReadBufferSize(const AValue: Integer);
begin
  if AValue > TMinValues.FileReadBufferSize then
  begin
    FFile.MaxReadBufferSize := AValue;
  end
  else
  begin
    FFile.MaxReadBufferSize := TMinValues.FileReadBufferSize;
  end;
end;

procedure TCustomTextEditor.SetFileMinShowProgressSize(const AValue: Int64);
begin
  if AValue > TMinValues.FileShowProgressSize then
  begin
    FFile.MinShowProgressSize := AValue;
  end
  else
  begin
    FFile.MinShowProgressSize := TMinValues.FileShowProgressSize;
  end;
end;

procedure TCustomTextEditor.SetOvertypeMode(const AValue: TTextEditorOvertypeMode);
begin
  if FOvertypeMode <> AValue then
  begin
    FOvertypeMode := AValue;

    ResetCaret;
    ShowCaret;
  end;
end;

procedure TCustomTextEditor.SetTextCaretX(const AValue: Integer);
var
  LTextPosition: TTextEditorTextPosition;
begin
  LTextPosition.Char := AValue;
  LTextPosition.Line := TextPosition.Line;

  TextPosition := LTextPosition;
end;

procedure TCustomTextEditor.SetTextCaretY(const AValue: Integer);
var
  LTextPosition: TTextEditorTextPosition;
begin
  LTextPosition.Char := TextPosition.Char;
  LTextPosition.Line := AValue;

  TextPosition := LTextPosition;
end;

procedure TCustomTextEditor.SetHorizontalScrollPosition(const AValue: Integer);
var
  LValue: Integer;
begin
  if AValue > FScrollHelper.HorizontalScrollMax then
    Exit;

  LValue := AValue;

  if FWordWrap.Active or (LValue < 0) then
    LValue := 0;

  if FScrollHelper.HorizontalPosition <> LValue then
  begin
    FScrollHelper.HorizontalPosition := LValue;

    UpdateScrollBars;

    // D2D: 가로 스크롤도 전체 무효화(부분 갱신으로 인한 잔상/빈 영역 방지). SetTopLine 과 동일.
    Invalidate;
    DoScroll(sbHorizontal); // SC: 픽셀 스크롤 — 프로그램 스크롤도 알린다(비교 화면 가로 동기)
  end;
end;

procedure TCustomTextEditor.SetKeyCommands(const AValue: TTextEditorKeyCommands);
begin
  if Assigned(AValue) then
    FKeyCommands.Assign(AValue)
  else
    FKeyCommands.Clear;
end;

procedure TCustomTextEditor.SetLeftMargin(const AValue: TTextEditorLeftMargin);
begin
  FLeftMargin.Assign(AValue);
end;

procedure TCustomTextEditor.SetModified(const AValue: Boolean);
begin
  if FState.Modified <> AValue then
  begin
    FState.Modified := AValue;

    if AValue and Assigned(FEvents.OnModified) then
      FEvents.OnModified(Self);

    if (uoGroupUndo in FUndo.Options) and UndoList.CanUndo and not AValue then
      FUndoList.AddGroupBreak;

    if not FState.Modified then
    begin
      FLines.SetLineStates(0, FLines.Count - 1, lsNormal);

      Invalidate;
    end;
  end;
end;

procedure TCustomTextEditor.SetMouseScrollCursors(const AIndex: Integer; const AValue: HCursor);
begin
  if (AIndex >= Low(FMouse.ScrollCursors)) and (AIndex <= High(FMouse.ScrollCursors)) then
    FMouse.ScrollCursors[AIndex] := AValue;
end;

procedure TCustomTextEditor.SetOptions(const AValue: TTextEditorOptions);
begin
  if FOptions <> AValue then
  begin
    FOptions := AValue;

    if (eoDropFiles in FOptions) <> (eoDropFiles in AValue) and not (csDesigning in ComponentState) and HandleAllocated then
      DragAcceptFiles(Handle, eoDropFiles in FOptions);

    Invalidate;
  end;
end;

procedure TCustomTextEditor.SetTextPosition(const AValue: TTextEditorTextPosition);
begin
  // SC: 줄 바꿈 — 보통 이동은 경계를 다음 행 처음으로 본다. 행 끝 쪽은 SetCaretTextPosition 으로만.
  SetCaretTextPosition(AValue, False);
end;

procedure TCustomTextEditor.SetRightMargin(const AValue: TTextEditorRightMargin);
begin
  FRightMargin.Assign(AValue);
end;

procedure TCustomTextEditor.SetScroll(const AValue: TTextEditorScroll);
begin
  FScroll.Assign(AValue);
end;

procedure TCustomTextEditor.SetSearch(const AValue: TTextEditorSearch);
begin
  FSearch.Assign(AValue);
end;

procedure TCustomTextEditor.SetSelectedText(const AValue: string);
var
  LUpdating: Boolean;
  LTextPosition: TTextEditorTextPosition;
begin
  LUpdating := FLines.Updating or FUndoList.InsideUndoBlock;

  if not LUpdating then
    ClearCodeFolding;

  LTextPosition := TextPosition;

  if GetSelectionAvailable then
    AddUndoDelete(LTextPosition, SelectionStartPosition, SelectionEndPosition, GetSelectedText, FSelection.ActiveMode)
  else
    FSelection.ActiveMode := FSelection.Mode;

  DoSelectedText(AValue);

  if not AValue.IsEmpty and (FSelection.ActiveMode <> smColumn) then
    AddUndoInsert(TextPosition, SelectionStartPosition, SelectionEndPosition, '', FSelection.ActiveMode);

  if not LUpdating then
  begin
    InitCodeFolding;
    SearchAll;
  end;
end;

procedure TCustomTextEditor.SetSelectedWord;
begin
  SetWordBlock(TextPosition);
end;

procedure TCustomTextEditor.SetSelection(const AValue: TTextEditorSelection);
begin
  FSelection.Assign(AValue);
end;

procedure TCustomTextEditor.SetSelectionStartPosition(const AValue: TTextEditorTextPosition);
var
  LValue: TTextEditorTextPosition;
begin
  FSelection.ActiveMode := Selection.Mode;

  LValue := AValue;

  LValue.Line := EnsureRange(LValue.Line, 0, Max(FLines.Count - 1, 0));
  if FSelection.Mode = smNormal then
  begin
    LValue.Char := EnsureRange(LValue.Char, 1, FLines.StringLength(LValue.Line) + 1);
  end
  else
  begin
    LValue.Char := Max(LValue.Char, 1);
  end;

  FPosition.SelectionStart := LValue;
  FPosition.SelectionEnd := LValue;

  Invalidate;
end;

procedure TCustomTextEditor.SetSimpleMode(const AValue: Boolean);
begin
  if FSimpleMode <> AValue then
  begin
    FSimpleMode := AValue;

    if FFile.Loaded then
    begin
      if FSimpleMode then
        ClearCodeFolding
      else
      if FHighlighter.Loaded then
      begin
        RescanHighlighterRanges;
        InitCodeFolding;
      end;
    end;

    Invalidate;
  end;
end;

procedure TCustomTextEditor.SetSelectionEndPosition(const AValue: TTextEditorTextPosition);
var
  LValue: TTextEditorTextPosition;
  LSelectionStartPosition, LSelectionEndPosition: TTextEditorTextPosition;
begin
  FSelection.ActiveMode := Selection.Mode;

  LValue := AValue;

  if FSelection.Visible then
  begin
    if LValue.Line < 0 then
      LValue.Line := 0;

    if (FLines.Count > 0) and (LValue.Line > FLines.Count - 1) then
    begin
      LValue.Line := FLines.Count - 1;
      LValue.Char := FLines.StringLength(LValue.Line) + 1;
    end;

    if FSelection.Mode = smNormal then
    begin
      LValue.Char := EnsureRange(LValue.Char, 1, FLines.StringLength(LValue.Line) + 1);
    end
    else
    begin
      LValue.Char := Max(LValue.Char, 1);
    end;

    if not IsSamePosition(LValue, FPosition.SelectionEnd) then
    begin
      FPosition.SelectionEnd := LValue;

      Invalidate;
    end;

    if Assigned(FEvents.OnSelectionChanged) then
      FEvents.OnSelectionChanged(Self);

    if FState.ExecutingSelectionCommand and (soAutoCopyToClipboard in FSelection.Options) then
    begin
      LSelectionStartPosition := FPosition.SelectionStart;
      LSelectionEndPosition := FPosition.SelectionEnd;

      CopyToClipboard;

      FPosition.SelectionStart := LSelectionStartPosition;
      FPosition.SelectionEnd := LSelectionEndPosition;
    end;
  end;
end;

procedure TCustomTextEditor.SetSelectionLength(const AValue: Integer);
begin
  SelectionEndPosition := CharIndexToTextPosition(AValue, SelectionStartPosition, False);
end;

procedure TCustomTextEditor.SetSelectionStart(const AValue: Integer);
begin
  SelectionStartPosition := CharIndexToTextPosition(AValue);
end;

procedure TCustomTextEditor.SetSpecialChars(const AValue: TTextEditorSpecialChars);
begin
  FSpecialChars.Assign(AValue);
end;

procedure TCustomTextEditor.SetSyncEdit(const AValue: TTextEditorSyncEdit);
begin
  FSyncEdit.Assign(AValue);
end;

procedure TCustomTextEditor.SetTabs(const AValue: TTextEditorTabs);
begin
  FTabs.Assign(AValue);
end;

procedure TCustomTextEditor.SetText(const AValue: string);
begin
  FLines.Text := AValue;
  TopLine := 1;
  MoveCaretToBeginning;
  ClearUndo;

  // 프로그램적 텍스트 설정(파일 로드 등)은 DoChange 를 타지 않아 언어 재분석이
  // 시작되지 않는다 — 디바운스 타이머를 직접 재시작해 문장/region 폴딩·codelens 가
  // 첫 로딩부터 그려지게 한다.
  if Assigned(FLanguageTimer) then
  begin
    FLanguageTimer.Enabled := False;
    FLanguageTimer.Enabled := True;
  end;
end;

procedure TCustomTextEditor.SetTextBetween(const ATextBeginPosition: TTextEditorTextPosition; const ATextEndPosition: TTextEditorTextPosition; const AValue: string);
var
  LSelectionMode: TTextEditorSelectionMode;
begin
  LSelectionMode := FSelection.Mode;

  FSelection.Mode := smNormal;

  FUndoList.BeginBlock;
  try
    FUndoList.AddChange(crCaret, TextPosition, FPosition.SelectionStart, FPosition.SelectionStart, '', FSelection.ActiveMode);
    // SC: 빈 범위(삽입)는 선택이 없어 SelectedText 가 캐럿 자리에 넣는다 - 캐럿을 그 자리로 먼저 옮긴다
    //   (editor.insertText 가 줄 인자를 무시하고 캐럿에 넣던 원인)
    if (ATextBeginPosition.Line = ATextEndPosition.Line) and (ATextBeginPosition.Char = ATextEndPosition.Char) then
      TextPosition := ATextBeginPosition;
    FPosition.SelectionStart := ATextBeginPosition;
    FPosition.SelectionEnd := ATextEndPosition;

    SelectedText := AValue;
  finally
    FUndoList.EndBlock;
    FSelection.Mode := LSelectionMode;
  end;

  { 주의: <b>블록이 끝난 뒤에 강조 범위를 다시 훑는다.</b> 갱신(Lines.Updating)이 undo 블록 안에서 끝나면
    EndUpdate·줄 삭제 알림이 다시 훑기를 건너뛴다(블록이 끝나면 하겠거니 하고) — 그런데 이 자리가 그 블록의
    끝이라, 글 전체를 바꾸는 포맷·리팩터링 뒤에 <c>unit</c> 만 색이 남고 접기 표시도 사라졌다. }
  if not FUndoList.InsideUndoBlock and FHighlighter.Loaded then
  begin
    RescanHighlighterRanges;
    InitCodeFolding(True);
    Invalidate;
  end;
end;

// SC: 픽셀 스크롤 — TopLine 은 ScrollY 의 파생이다. 행 번호로 옮기면 그 행 위 뷰 존까지 보이는 자리로 간다.
//   원본의 클램프(가시 줄 수·문서 끝 여백·선택 중 예외)는 GetMaxScrollY 가 맡는다.
procedure TCustomTextEditor.SetTopLine(const AValue: Integer);
begin
  // SC: 픽셀 스크롤 — 배치(와 줄 번호 캐시)를 별도 문장으로 먼저 맞춘 뒤 행 수로 자른다(평가 순서 미보장).
  var LLayout := RowLayout;
  var LRow := EnsureRange(AValue, 1, Max(FLineNumbers.Count, 1));
  SetScrollY(LLayout.RowTop(LRow - 1));
end;

// SC: 픽셀 스크롤 — 읽기 전에 배치를 맞춘다. 무효화된 배치가 재구축되면 앵커 복원으로 FScrollY 가
//   바뀌므로, 필드를 그대로 읽으면 옛 값을 돌려받아 `ScrollY := ScrollY + N` 이 앵커를 되돌린다.
function TCustomTextEditor.GetScrollY: Integer;
begin
  RowLayout;
  Result := FScrollY;
end;

// SC: 픽셀 스크롤 — 세로 위치의 유일한 세터. 값이 실제로 바뀔 때만 다시 그리고 알린다.
procedure TCustomTextEditor.SetScrollY(const AValue: Integer);
begin
  RowLayout;
  var LValue := EnsureRange(AValue, 0, GetMaxScrollY);
  if LValue = FScrollY then
  begin
    // 배치가 바뀌어 TopLine 캐시만 어긋났을 수 있다 — 알리지 않고 조용히 맞춘다.
    //   스크롤한 것이 아니므로 기억해 둔 앵커 오프셋(배치가 잘라 낸 것일 수 있다)은 지킨다.
    SyncTopLineFromScrollY(True);
    Exit;
  end;

  FScrollY := LValue;
  SyncTopLineFromScrollY(False);
  // SC: 픽셀 스크롤 — 아래 DoScroll 이 재구축이 옮긴 몫까지 함께 알린다(두 번 알리지 않게 먼저 내린다)
  FScrollYChangedByLayout := False;

  if FMinimap.Visible and not FScroll.Dragging then
  begin
    SyncMinimapTopLine; // SC: 픽셀 스크롤
  end;

  UpdateScrollBars;

  // D2D 렌더는 WM_PAINT 클립(rcPaint)에 잘리므로 스크롤 시 전체를 무효화한다(GDI ScrollWindow 블릿 대체).
  Invalidate;
  DoScroll(sbVertical);
end;

// SC: 픽셀 스크롤 — FScrollY 에서 TopLine 을 다시 풀고, 배치 재구축 때 돌아갈 글줄 앵커를 적어 둔다.
//   주의: 현재 FRowLayout 과 줄 번호 캐시가 서로 맞는 시점에만 부른다(SetScrollY·RebuildRowLayout 끝).
//   AKeepOffset: 스크롤이 아니라 배치가 바뀐 것뿐이면 True — 앵커 글줄이 그대로인 한 기억한 오프셋을 지킨다.
procedure TCustomTextEditor.SyncTopLineFromScrollY(const AKeepOffset: Boolean);
begin
  var LRow := FRowLayout.RowAtY(FScrollY);
  FLineNumbers.TopLine := LRow + 1;
  var LAnchor := TRowLayout.AnchorAt(FLineNumbers.Cache, LRow);
  if not AKeepOffset or (LAnchor.TextLine <> FScrollAnchor.TextLine) or (LAnchor.WrapRow <> FScrollAnchor.WrapRow) then
  begin
    FScrollAnchorOffset := FScrollY - FRowLayout.RowTextTop(LRow);
  end;

  FScrollAnchor := LAnchor;
end;

// SC: 픽셀 스크롤 — 미니맵 첫 줄을 본문 TopLine 에 맞추는 식이 세 곳(DragMinimap·SetScrollY·
//   SizeOrFontChanged)에 복사돼 있었다. 하나로 모은다.
procedure TCustomTextEditor.SyncMinimapTopLine;
begin
  FMinimap.TopLine := Max(FLineNumbers.TopLine - Abs(Trunc((FMinimap.VisibleLineCount - FLineNumbers.VisibleCount) *
    (FLineNumbers.TopLine / Max(Max(FLineNumbers.Count, 1) - FLineNumbers.VisibleCount, 1)))), 1);
end;

// SC: 픽셀 스크롤 — 글자가 놓이는 세로 영역. 그리기의 LTopOffset 과 같은 셈이어야 한다.
function TCustomTextEditor.GetTextAreaHeight: Integer;
begin
  // 주의: ClientHeight 는 창을 만든다 — 부모가 붙기 전(SetText→TopLine)에는 잴 수 없으니 0 을 준다.
  if not HandleAllocated then
  begin
    Exit(0);
  end;

  Result := ClientHeight - CEDITOR_TOP_MARGIN;
  if IsRulerVisible then
  begin
    Dec(Result, FRuler.Height);
  end;

  if FScrollHelper.HorizontalNeeded and not IsScrollAutoHide then
  begin
    Dec(Result, GetScrollBarSize);
  end;

  Result := Max(Result, 0);
end;

// SC: 픽셀 스크롤
function TCustomTextEditor.GetMaxScrollY: Integer;
begin
  var LLayout := RowLayout;
  var LTextAreaHeight := GetTextAreaHeight;
  Result := Max(LLayout.ContentHeight - LTextAreaHeight, 0);

  // 선택 중에는 문서 끝 여백으로 새로 밀려 나가지 않는다. 다만 이미 여백 안에 있던 자리는 그대로 둔다 —
  // 원본 SetTopLine 이 「선택 중이라도 TopLine 이 그대로면 여백 한계」를 쓰던 것과 같은 뜻이다.
  if sfInSelection in FState.Flags then
  begin
    var LNoPastEnd := LLayout.RowTop(LLayout.RowCount) + LLayout.ZoneHeightAbove(LLayout.RowCount);
    Result := Max(Max(LNoPastEnd - LTextAreaHeight, 0), Min(FScrollY, Result));
  end;
end;

// SC: 픽셀 스크롤 — OnScroll 은 WM_*SCROLL·휠 끝이 아니라 위치 세터에서 부른다(프로그램 스크롤도 알리게).
procedure TCustomTextEditor.DoScroll(const AScrollBar: TScrollBarKind);
begin
  if Assigned(FEvents.OnScroll) then
  begin
    FEvents.OnScroll(Self, AScrollBar);
  end;
end;

// SC: 비교 화면 좌우 접기 동기 — 한쪽에서 편 구간을 다른 쪽도 펴야 두 편집기 높이가 맞는다.
procedure TCustomTextEditor.DoFoldChanged;
begin
  if Assigned(FEvents.OnFoldChanged) then
  begin
    FEvents.OnFoldChanged(Self);
  end;
end;

procedure TCustomTextEditor.SetUndo(const AValue: TTextEditorUndo);
begin
  FUndo.Assign(AValue);
end;

procedure TCustomTextEditor.SetUnknownChars(const AValue: TTextEditorUnknownChars);
begin
  FUnknownChars.Assign(AValue);
end;

procedure TCustomTextEditor.SetWordBlock(const ATextPosition: TTextEditorTextPosition);
var
  LTextPosition: TTextEditorTextPosition;
  LBlockBeginPosition: TTextEditorTextPosition;
  LBlockEndPosition: TTextEditorTextPosition;
  LTempString: string;
  LLength: Integer;

  procedure CharScan;
  var
    LIndex: Integer;
  begin
    LBlockEndPosition.Char := LLength;

    for LIndex := LTextPosition.Char to LLength do
    if IsWordBreakChar(LTempString[LIndex]) then
    begin
      LBlockEndPosition.Char := LIndex;
      Break;
    end;

    LBlockBeginPosition.Char := 1;

    for LIndex := LTextPosition.Char - 1 downto 1 do
    if IsWordBreakChar(LTempString[LIndex]) then
    begin
      LBlockBeginPosition.Char := LIndex + 1;
      Break;
    end;

    if soExpandRealNumbers in FSelection.Options then
      if LTempString[LBlockBeginPosition.Char] in TCharacterSets.Numbers then
      begin
        LIndex := LTextPosition.Char;

        while (LIndex > 0) and (LTempString[LIndex] in TCharacterSets.RealNumbers) do
          Dec(LIndex);

        LBlockBeginPosition.Char := LIndex + 1;
        LIndex := LTextPosition.Char;

        while (LIndex < LLength) and (LTempString[LIndex] in TCharacterSets.RealNumbers) do
          Inc(LIndex);

        LBlockEndPosition.Char := LIndex;
      end;

    if soExpandPrefix in FSelection.Options then
    begin
      LIndex := LBlockBeginPosition.Char - 1;

      while (LIndex > 0) and CharInString(LTempString[LIndex], FSelection.PrefixCharacters) do
        Dec(LIndex);

      LBlockBeginPosition.Char := LIndex + 1;
    end;
  end;

begin
  LTextPosition.Char := Max(ATextPosition.Char, 1);
  LTextPosition.Line := EnsureRange(ATextPosition.Line, 0, Max(FLines.Count - 1, 0));
  LTempString := FLines[LTextPosition.Line] + TControlCharacters.Null;
  LLength := LTempString.Length;

  if LTextPosition.Char > LLength then
  begin
    TextPosition := GetPosition(LLength, LTextPosition.Line);
    Exit;
  end;

  FState.ExecutingSelectionCommand := True;

  CharScan;

  LBlockBeginPosition.Line := LTextPosition.Line;
  LBlockEndPosition.Line := LTextPosition.Line;
  SetTextPositionAndSelection(LBlockEndPosition, LBlockBeginPosition, LBlockEndPosition);

  Invalidate;
end;

procedure TCustomTextEditor.SetWordWrap(const AValue: TTextEditorWordWrap);
begin
  FWordWrap.Assign(AValue);
end;

procedure TCustomTextEditor.SizeOrFontChanged(const AFontChanged: Boolean);
var
  LScrollPageWidth, LVisibleLineCount: Integer;
  LWidthChanged: Boolean;
  LOldTextPosition: TTextEditorTextPosition;
begin
  // SC: 픽셀 스크롤 — 배치 무효화. 끝이 아니라 맨 앞에 둔다: 아래 조기 Exit 경로(변화 없음 판정)에서도
  //   글꼴·줄 간격이 바뀌었을 수 있고, 무효화는 값싸다.
  InvalidateRowLayout;

  if FHighlighter.Loading then
    Exit;

  if Visible and HandleAllocated and (FPaintHelper.CharWidth <> 0) and FState.CanChangeSize then
  begin
    FPaintHelper.SetBaseFont(FFonts.Text);

    LScrollPageWidth := GetScrollPageWidth;
    // 가로 스크롤바 예약 높이를 반영한 단일 계산식(GetVisibleLineCountFresh) 사용 — SetTopLine
    // 클램프와 동일한 값을 쓰지 않으면 마지막 줄이 가로 바 뒤에 가린다.
    LVisibleLineCount := GetVisibleLineCountFresh;

    LWidthChanged := LScrollPageWidth <> FScrollHelper.PageWidth;
    // SC: 줄 바꿈 — 표를 잰 글꼴과 지금 글꼴이 다르면 다시 나눈다(글꼴·확대·DPI). 「글꼴이 바뀌었다」 인자는
    //   미니맵 설정 등에서도 참으로 오므로 그것만으로 다시 나누지 않고 실제 글꼴을 견준다.
    var LWrapFontChanged := FWordWrap.Active and not FWrapRowsUnmeasured and (FWrapFontKey <> WrapFontKey);

    // SC: 미니맵을 켰는데 글자 높이를 아직 안 쟀으면 「변화 없음」이어도 아래로 간다 — 쪽 폭이 그대로인
    //   좁은 편집기에서 미니맵을 켜면 글자 높이가 0 으로 남아 줄 계산이 안 됐다.
    if not FHighlighter.Changed and not LWidthChanged and not LWrapFontChanged and
      (LVisibleLineCount = FLineNumbers.VisibleCount) and not (FMinimap.Visible and (FMinimap.CharHeight <= 0)) then
      Exit;

    GetMinimapLeftRight(FMinimapHelper.Left, FMinimapHelper.Right);
    FScrollHelper.PageWidth := LScrollPageWidth;
    FLineNumbers.VisibleCount := LVisibleLineCount;

    if FMinimap.Visible then
    begin
      FPaintHelper.SetBaseFont(FFonts.Minimap);

      FMinimap.CharHeight := FPaintHelper.CharHeight - 1;
      FMinimap.VisibleLineCount := ClientHeight div FMinimap.CharHeight;
      SyncMinimapTopLine; // SC: 픽셀 스크롤

      FPaintHelper.SetBaseFont(FFonts.Text);
    end;

    if FWordWrap.Active and (LWidthChanged or LWrapFontChanged) then // SC: 줄 바꿈
    begin
      LOldTextPosition := TextPosition;
      // SC: 줄 바꿈 — End 로 행 끝에 선 캐럿은 폭이 바뀌어도(그 자리가 여전히 경계면) 행 끝에 남는다.
      var LOldAtRowEnd := FCaretAtRowEnd;
      CreateLineNumbersCache(True);
      SetCaretTextPosition(LOldTextPosition, LOldAtRowEnd);
    end;

    if AFontChanged then
    begin
      if LeftMargin.LineNumbers.Visible then
        LeftMarginChanged(Self);

      ResetCaret;
      Exclude(FState.Flags, sfCaretChanged);
    end;

    if cfoAutoWidth in FCodeFolding.Options then
    begin
      FCodeFolding.Width := FPaintHelper.CharHeight;

      if Odd(FCodeFolding.Width) then
        FCodeFolding.Width := FCodeFolding.Width - 1;
    end;

    if cfoAutoPadding in FCodeFolding.Options then
      FCodeFolding.Padding := 2; // TODO: Scaling?

    DoLeftMarginAutoSize;

    UpdateScrollBars;
  end;
end;

procedure TCustomTextEditor.SpecialCharsChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  Invalidate;
end;

procedure TCustomTextEditor.UnknownCharsChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  FLines.UnknownCharsVisible := FUnknownChars.Visible;
end;

{ the names (not reserved words, comments, strings) that come more than once in the sync edit's block, each where it is
  first, in that order }
function TCustomTextEditor.SyncEditNames: TArray<TSyncEditName>;
begin
  Result := nil;
  var Counts: TArray<Integer> := nil;
  var First := FSyncEdit.BlockBeginPosition;
  var Last := FSyncEdit.BlockEndPosition;
  for var LineIndex := First.Line to Min(Last.Line, FLines.Count - 1) do
  begin
    var LineText := FLines[LineIndex];
    var StopAt := if LineIndex = Last.Line then Min(Last.Char - 1, LineText.Length) else LineText.Length;
    var At := if LineIndex = First.Line then First.Char else 1;
    while At <= StopAt do
    begin
      if IsWordBreakChar(LineText[At]) then
      begin
        Inc(At);
        Continue;
      end;
      var Start := At;
      while (At <= StopAt) and not IsWordBreakChar(LineText[At]) do
        Inc(At);
      if CharInSet(LineText[Start], ['0'..'9', '$', '#']) then
        Continue;

      var Name: TSyncEditName;
      Name.Text := Copy(LineText, Start, At - Start);
      Name.Position := GetPosition(Start, LineIndex);
      var Token: string;
      var TokenType: TTextEditorRangeType;
      var TokenStart: Integer;
      var Attribute: TTextEditorHighlighterAttribute;
      if GetHighlighterAttributeAtRowColumn(Name.Position, Token, TokenType, TokenStart, Attribute) and
        (TokenType in [ttReservedWord, ttBlockComment, ttLineComment, ttString, ttDirective]) then
        Continue;

      var Known := -1;
      for var Index := 0 to High(Result) do
        if (if seCaseSensitive in FSyncEdit.Options then Result[Index].Text = Name.Text else SameText(Result[Index].Text, Name.Text)) then
          Known := Index;
      if Known >= 0 then
        Inc(Counts[Known])
      else
      begin
        Result := Result + [Name];
        Counts := Counts + [1];
      end;
    end;
  end;

  for var Index := High(Result) downto 0 do
    if Counts[Index] < 2 then
      Delete(Result, Index, 1);
end;

{ the block's edit goes to AName }
procedure TCustomTextEditor.SyncEditActivate(const AName: TSyncEditName);
begin
  { ending the edit of the name before forgets the block }
  FSyncEdit.Visible := False;
  FSyncEdit.BlockSelected := True;
  TextPosition := AName.Position;
  SelectionStartPosition := AName.Position;
  SelectionEndPosition := GetPosition(AName.Position.Char + AName.Text.Length, AName.Position.Line);
  FSyncEdit.Visible := True;
  Invalidate;
end;

{ Tab, Shift+Tab: the block's next name, the one before }
function TCustomTextEditor.SyncEditNext(ABackward: Boolean): Boolean;
begin
  var Names := SyncEditNames;
  Result := Length(Names) > 0;
  if not Result then
    Exit;
  var LineText := FLines[FSyncEdit.EditBeginPosition.Line];
  var Current := Copy(LineText, FSyncEdit.EditBeginPosition.Char, FSyncEdit.EditEndPosition.Char - FSyncEdit.EditBeginPosition.Char);
  var At := if ABackward then 0 else -1;
  for var Index := 0 to High(Names) do
    if SameText(Names[Index].Text, Current) then
      At := Index;
  SyncEditActivate(Names[(At + (if ABackward then -1 else 1) + Length(Names)) mod Length(Names)]);
end;

{ a click on a name of the block: that one is edited, from where it was clicked }
function TCustomTextEditor.SyncEditClick(const APosition: TTextEditorTextPosition): Boolean;
begin
  Result := False;
  if not FSyncEdit.BlockSelected or not FSyncEdit.IsTextPositionInBlock(APosition) then
    Exit;
  var LineText := FLines[APosition.Line];
  var Start := APosition.Char;
  while (Start > 1) and (Start - 1 <= LineText.Length) and not IsWordBreakChar(LineText[Start - 1]) do
    Dec(Start);
  var Stop := Start;
  while (Stop <= LineText.Length) and not IsWordBreakChar(LineText[Stop]) do
    Inc(Stop);
  for var Name in SyncEditNames do
    if SameText(Name.Text, Copy(LineText, Start, Stop - Start)) then
    begin
      var Clicked := Name;
      Clicked.Text := Copy(LineText, Start, Stop - Start);
      Clicked.Position := GetPosition(Start, APosition.Line);
      SyncEditActivate(Clicked);
      Exit(True);
    end;
end;

procedure TCustomTextEditor.SyncEditChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
var
  LTextPosition: TTextEditorTextPosition;
  LSelectionAvailable, LIsWordSelected: Boolean;
  LIndex: Integer;
begin
  FSyncEdit.ClearSyncItems;

  if FSyncEdit.Visible then
  begin
    FWordWrap.Active := False;

    LSelectionAvailable := GetSelectionAvailable;
    LIsWordSelected := IsWordSelected;

    if LIsWordSelected and FSyncEdit.WordLimited then
    begin
      FSyncEdit.BlockTail := FLines[FSyncEdit.BlockEndPosition.Line].Length - FSyncEdit.BlockEndPosition.Char;
      FSyncEdit.BlockSelected := True;
    end;
    FSyncEdit.WordLimited := False;

    { a block selected: its first name that comes again is edited, in the block only; none: nothing to edit }
    if LSelectionAvailable and not LIsWordSelected then
    begin
      FSyncEdit.BlockBeginPosition := SelectionStartPosition;
      FSyncEdit.BlockEndPosition := SelectionEndPosition;
      FSyncEdit.BlockTail := FLines[FSyncEdit.BlockEndPosition.Line].Length - FSyncEdit.BlockEndPosition.Char;
      var LNames := SyncEditNames;
      FSyncEdit.BlockSelected := Length(LNames) > 0;
      if FSyncEdit.BlockSelected then
      begin
        TextPosition := LNames[0].Position;
        SelectionStartPosition := LNames[0].Position;
        SelectionEndPosition := GetPosition(LNames[0].Position.Char + LNames[0].Text.Length, LNames[0].Position.Line);
        LIsWordSelected := True;
      end;
    end;

    if LSelectionAvailable and LIsWordSelected then
    begin
      FUndoList.BeginBlock;

      FSyncEdit.InEditor := True;
      FSyncEdit.EditBeginPosition := SelectionStartPosition;
      FSyncEdit.EditEndPosition := SelectionEndPosition;
      FSyncEdit.EditWidth := FSyncEdit.EditEndPosition.Char - FSyncEdit.EditBeginPosition.Char;

      FindWords(SelectedText, FSyncEdit.SyncItems, seCaseSensitive in FSyncEdit.Options, True);

      LIndex := 0;

      while LIndex < FSyncEdit.SyncItems.Count do
      begin
        LTextPosition := PTextEditorTextPosition(FSyncEdit.SyncItems.Items[LIndex])^;

        if IsSamePosition(LTextPosition, FSyncEdit.EditBeginPosition) or
          FSyncEdit.BlockSelected and not FSyncEdit.IsTextPositionInBlock(LTextPosition) then
        begin
          Dispose(PTextEditorTextPosition(FSyncEdit.SyncItems.Items[LIndex]));
          FSyncEdit.SyncItems.Delete(LIndex);
        end
        else
          Inc(LIndex);
      end;
    end
    else
      FSyncEdit.Abort;
  end
  else
  begin
    FSyncEdit.BlockSelected := False;

    if FSyncEdit.InEditor then
    begin
      FSyncEdit.InEditor := False;

      FUndoList.EndBlock;
    end;
  end;

  Invalidate;
end;

procedure TCustomTextEditor.TabsChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  FLines.TabWidth := FTabs.Width;
  FLines.Columns := toColumns in FTabs.Options;

  if FWordWrap.Active then
    FLineNumbers.ResetCache := True;

  Invalidate;
end;

procedure TCustomTextEditor.UndoRedoAdded(ASender: TObject);
var
  LUndoItem: TTextEditorUndoItem;
begin
  LUndoItem := nil;

  if ASender = FUndoList then
    LUndoItem := FUndoList.PeekItem;

  if UndoList.Changed then
    SetModified(True);

  if not FUndoList.InsideRedo and Assigned(LUndoItem) and not (LUndoItem.ChangeReason in [crCaret, crGroupBreak]) then
    FRedoList.Clear;
end;

procedure TCustomTextEditor.UpdateCollapsedBackup(const AIndex: Integer; const ACount: Integer);
begin
  if not IsCodeFoldingVisible or not FCodeFoldings.AnyCollapsed then
    Exit;

  if Assigned(FCodeFoldings.CollapsedBackup) then
  for var LIndex := 0 to FCodeFoldings.CollapsedBackup.Count - 1 do
  if FCodeFoldings.CollapsedBackup[LIndex] >= AIndex then
    FCodeFoldings.CollapsedBackup[LIndex] := FCodeFoldings.CollapsedBackup[LIndex] + ACount;
end;

procedure TCustomTextEditor.UpdateFoldingRanges(const ACurrentLine: Integer; const ALineCount: Integer);
var
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
begin
  for var LIndex := 0 to FCodeFoldings.AllRanges.AllCount - 1 do
  begin
    LCodeFoldingRange := FCodeFoldings.AllRanges[LIndex];

    if not LCodeFoldingRange.ParentCollapsed then
    begin
      if LCodeFoldingRange.FromLine > ACurrentLine then
      begin
        LCodeFoldingRange.MoveBy(ALineCount);

        if LCodeFoldingRange.Collapsed then
          UpdateFoldingRanges(LCodeFoldingRange.SubCodeFoldingRanges, ALineCount);

        Continue;
      end
      else
      if LCodeFoldingRange.FromLine = ACurrentLine then
      begin
        LCodeFoldingRange.MoveBy(ALineCount);
        Continue;
      end;

      if not LCodeFoldingRange.Collapsed and (LCodeFoldingRange.ToLine >= ACurrentLine) then
        LCodeFoldingRange.Widen(ALineCount);
    end;
  end;
end;

procedure TCustomTextEditor.UpdateFoldingRanges(const AFoldRanges: TTextEditorCodeFoldingRanges; const ALineCount: Integer);
var
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
begin
  if Assigned(AFoldRanges) then
  for var LIndex := 0 to AFoldRanges.Count - 1 do
  begin
    LCodeFoldingRange := AFoldRanges[LIndex];

    UpdateFoldingRanges(LCodeFoldingRange.SubCodeFoldingRanges, ALineCount);
    LCodeFoldingRange.MoveBy(ALineCount);
  end;
end;

function TCustomTextEditor.PaintLocked: Boolean;
begin
  Result := FPaintLock > 0;
end;

function TCustomTextEditor.GetScrollBarSize: Integer;
begin
  // 스크롤바 두께 — UI 크롬이므로 에디터 줌과 무관하게 <b>이 컨트롤이 놓인 모니터의</b> DPI 만 반영한다.
  // 모양 값은 SC 와 공유하는 단일 출처(TScrollBarMetrics)에서 가져온다.
  Result := MulDiv(TScrollBarMetrics.Width, CurrentPPI, 96);
end;

function TCustomTextEditor.GetVScrollBarRect: TRect;
var
  LSize: Integer;
begin
  // 세로 스크롤바 트랙 기하 — Needed(스크롤 필요) 기준. auto-hide 로 실제로 그려지지 않아도(Visible=False)
  // 트랙 rect 는 반환한다 — 호버 hit-test(트랙 영역 진입 감지)가 이 rect 를 그대로 재사용하기 때문.
  // 그려질지는 PaintD2DScrollBars 가 Visible 로 별도 판단한다.
  Result := TRect.Empty;

  if not FScrollHelper.VerticalNeeded then
    Exit;

  LSize := GetScrollBarSize;
  Result := Rect(ClientWidth - LSize, 0, ClientWidth, ClientHeight);

  if FScrollHelper.HorizontalNeeded then
    Dec(Result.Bottom, LSize);

  // [SC] 분할 상자가 차지한 끝은 막대에서 뺀다 — 겹치면 상자를 누르려다 썸을 잡는다.
  if HasSplitBox(esdTopBottom) then
  begin
    // 상자 아래부터 — 룰러 아래에 놓인 상자의 아랫변까지가 막대에서 빠지는 자리다.
    Result.Top := Max(Result.Top, SplitBoxRect(esdTopBottom).Bottom);
  end;

  if HasSplitBox(esdLeftRight) and not FScrollHelper.HorizontalNeeded then
  begin
    Dec(Result.Bottom, SplitBoxLength);
  end;
end;

function TCustomTextEditor.ScrollBarState(const AVertical: Boolean): TScrollBarState;
begin
  // SC 스크롤바 렌더러에 넘길 상태 — 기하·단계·색을 전부 렌더러가 정하므로
  // 여기서는 "무엇을 얼마나 보고 있는가" 만 채운다.
  Result := Default(TScrollBarState);
  Result.PPI := CurrentPPI;
  Result.ShowArrows := True;

  if AVertical then
  begin
    Result.Orientation := sboVertical;
    Result.Bounds := GetVScrollBarRect;

    // SC: 픽셀 스크롤 — 막대의 전체·보기·위치를 px 로. 뷰 존이 썸 크기에 들어간다.
    Result.ContentSize := Max(ContentHeight, 1);
    Result.ViewSize := Max(GetTextAreaHeight, 1);
    Result.Offset := FScrollY;

    Result.Expanded := FScrollBars.VBarAreaHot or FScrollBars.VThumbDragging;
    Result.ThumbHot := FScrollBars.VThumbHot;
    Result.Dragging := FScrollBars.VThumbDragging;

    Exit;
  end;

  Result.Orientation := sboHorizontal;
  Result.Bounds := GetHScrollBarRect;
  Result.ContentSize := Max(FScrollHelper.HorizontalScrollMax, 1);
  Result.ViewSize := Max(FScrollHelper.PageWidth, 1);
  Result.Offset := Max(FScrollHelper.HorizontalPosition, 0);

  Result.Expanded := FScrollBars.HBarAreaHot or FScrollBars.HThumbDragging;
  Result.ThumbHot := FScrollBars.HThumbHot;
  Result.Dragging := FScrollBars.HThumbDragging;
end;

function TCustomTextEditor.GetVScrollThumbRect: TRect;
begin
  { 주의: 기하를 직접 계산하지 않고 SC 렌더러에 맡긴다 — 그래야 다른 컨트롤과
    썬 두께·반경·화살표 자리가 <b>정의상</b> 같아진다. 손으로 맞추던 때는 띄 폭 전체를
    칠해 굵었고, 화살표 영역을 빼지 않아 확장 단계에서 썬이 화살표와 겹쳤다. }
  Result := TScrollBarRenderer.ThumbRect(ScrollBarState(True));
end;

function TCustomTextEditor.GetHScrollBarRect: TRect;
var
  LSize: Integer;
begin
  // 가로 스크롤바 트랙 기하 — Needed 기준(GetVScrollBarRect 와 동일 원칙).
  Result := TRect.Empty;

  if not FScrollHelper.HorizontalNeeded then
    Exit;

  LSize := GetScrollBarSize;
  Result := Rect(0, ClientHeight - LSize, ClientWidth, ClientHeight);

  if FScrollHelper.VerticalNeeded then
    Dec(Result.Right, LSize);

  // [SC] 좌우 분할 상자는 가로 막대의 오른쪽 끝이다.
  if HasSplitBox(esdLeftRight) then
  begin
    Dec(Result.Right, SplitBoxLength);
  end;
end;

function TCustomTextEditor.GetHScrollThumbRect: TRect;
begin
  Result := TScrollBarRenderer.ThumbRect(ScrollBarState(False));
end;

{ [SC] 마우스 판정용 막대 영역 — 확장(호버·끌기) 중에는 안쪽으로 넓어진 띠다. 자리를 차지하는
  GetVScrollBarRect 로 재면 넓어진 쪽으로 옮기는 순간 접히고, 겹친 자리의 클릭이 글로 샌다. }
function TCustomTextEditor.GetVScrollBarHitRect: TRect;
begin
  Result := TScrollBarRenderer.ActiveBounds(ScrollBarState(True));
end;

function TCustomTextEditor.GetHScrollBarHitRect: TRect;
begin
  Result := TScrollBarRenderer.ActiveBounds(ScrollBarState(False));
end;

procedure TCustomTextEditor.PaintD2DScrollBars;
begin
  // D2D 페인트 패스의 마지막 — 트랙/썸이 텍스트·미니맵 위에 텍스트와 같은 프레임으로 원자 출력된다.
  // (비클라이언트 스크롤바의 테마 erase 가 일으키던 흰색 깜빡임이 구조적으로 불가능해진다.)
  //
  // 그리기는 SC 컨트롤과 <b>같은 렌더러</b>에 맡긴다 — 두께 단계, 모서리 반경, 트랙 표시 조건,
  // 확장 시 화살표까지 한 곳에서 나오므로 "모양이 다르다" 가 구조적으로 생기지 않는다.
  var LVBarRect := GetVScrollBarRect;
  var LHBarRect := GetHScrollBarRect;

  // rect getter 는 Needed 기준(auto-hide 로 숨어도 non-empty)이므로 그릴지는 Visible 로 명시 게이트한다.
  if FScrollHelper.VerticalVisible and not LVBarRect.IsEmpty then
  begin
    TScrollBarRenderer.Paint(D2D, ScrollBarState(True));
    PaintD2DScrollBarBookmarks(LVBarRect);

    { [SC] 파생이 같은 띠에 덧그릴 기회 — 문제 표식이 여기로 온다(선언부 주석). }
    DoPaintScrollBarOverview(LVBarRect, ScrollBarOverviewTrack);
  end;

  if FScrollHelper.HorizontalVisible and not LHBarRect.IsEmpty then
    TScrollBarRenderer.Paint(D2D, ScrollBarState(False));

  PaintD2DSplitBoxes;

  // 주의: 우하단 코너도 <b>칠하지 않는다</b>(2026-09-04). 렌더러가 호버 시 트랙 배경을
  //   그리지 않기로 바뀌었으므로(Vcl.ScrollBarRenderer.Paint 주석 참조), 코너만 남기면
  //   <b>두 바 사이에 회색 사각형 하나만</b> 떠 있게 된다 — 이 줄이 원래 「트랙과 같은
  //   조건으로 묶는다」였던 이유가 그것이고, 그 조건이 이제 「안 칠함」이다.
end;

// [SC] 분할 상자 ----------------------------------------------------------------

procedure TCustomTextEditor.AssignEditorSettings(const ASource: TCustomTextEditor);
begin
  if not Assigned(ASource) or (ASource = Self) then
  begin
    Exit;
  end;

  // 주의: 정의는 빌린다 — 나눈 칸은 같은 줄을 훑으므로 정의가 같아야 줄마다의 스캔 상태(Ranges)가 서로의 것과 맞는다.
  //   빌려 준 쪽이 먼저 풀리면 ReleaseHighlighterBorrowers 가 빈 정의를 쥐여 준다.
  ShareHighlighter(ASource.FHighlighter);

  Font := ASource.Font;
  FFonts.Assign(ASource.FFonts);
  FFontStyles.Assign(ASource.FFontStyles);
  FColors.Assign(ASource.FColors);
  FZoom := ASource.FZoom;

  Options := ASource.Options;
  LineSpacing := ASource.LineSpacing;
  OvertypeMode := ASource.OvertypeMode;
  ReadOnly := ASource.ReadOnly;
  AlwaysShowCaret := ASource.AlwaysShowCaret;
  ConcealReveal := ASource.ConcealReveal;
  GutterGap := ASource.GutterGap;
  WantReturns := ASource.WantReturns;
  MaxLength := ASource.MaxLength;
  HoverDelay := ASource.HoverDelay;
  Cursor := ASource.Cursor;

  FBorder.Assign(ASource.FBorder);
  FActiveLine.Assign(ASource.FActiveLine);
  FCaret.Assign(ASource.FCaret);
  FCompletionProposal.Assign(ASource.FCompletionProposal);
  FHighlightLine.Assign(ASource.FHighlightLine);
  FLeftMargin.Assign(ASource.FLeftMargin);
  FMatchingPairs.Assign(ASource.FMatchingPairs);
  FMinimap.Assign(ASource.FMinimap);
  FReplace.Assign(ASource.FReplace);
  FRightMargin.Assign(ASource.FRightMargin);
  FRuler.Assign(ASource.FRuler);
  FScroll.Assign(ASource.FScroll);
  FSearch.Assign(ASource.FSearch);
  FSelection.Assign(ASource.FSelection);
  FSpecialChars.Assign(ASource.FSpecialChars);
  FSyncEdit.Assign(ASource.FSyncEdit);
  FTabs.Assign(ASource.FTabs);
  FUndo.Assign(ASource.FUndo);
  FUnknownChars.Assign(ASource.FUnknownChars);
  FKeyCommands.Assign(ASource.FKeyCommands);
  FWordWrap.Assign(ASource.FWordWrap);
  // 접기는 세터로 — 켜져 있으면 구간을 다시 짓는다.
  CodeFolding := ASource.FCodeFolding;

  SizeOrFontChanged(True);
  Invalidate;
end;

procedure TCustomTextEditor.CancelSplitDrag;
begin
  FinishSplitDrag(False);
end;

procedure TCustomTextEditor.FinishSplitDrag(const AAccept: Boolean);
begin
  if not FSplitDragActive then
  begin
    Exit;
  end;

  // 주의: 먼저 내린다 — 아래 캡처 해제가 WM_CAPTURECHANGED 로 다시 이리 들어온다.
  FSplitDragActive := False;
  var LDirection := FSplitDragDirection;
  var LPosition := FSplitDragPosition;

  if MouseCapture then
  begin
    MouseCapture := False;
  end;

  Invalidate;

  if AAccept and IsSplitPositionValid(LDirection, LPosition) and Assigned(FOnSplitBoxDrop) then
  begin
    FOnSplitBoxDrop(Self, LDirection, LPosition);
  end;
end;

function TCustomTextEditor.HasSplitBox(const ADirection: TEditorSplitDirection): Boolean;
begin
  case ADirection of
    esdTopBottom:
      begin
        Result := FSplitBoxMode in [esmTopBottom, esmBoth];
      end;
    esdLeftRight:
      begin
        Result := FSplitBoxMode in [esmLeftRight, esmBoth];
      end;
  else
    begin
      Result := False;
    end;
  end;
end;

function TCustomTextEditor.IsSplitPositionValid(const ADirection: TEditorSplitDirection;
  const APosition: Integer): Boolean;
begin
  var LMargin := MulDiv(SPLIT_EDGE_MARGIN, CurrentPPI, 96);
  var LExtent := ClientHeight;

  if ADirection = esdLeftRight then
  begin
    LExtent := ClientWidth;
  end;

  Result := (APosition >= LMargin) and (APosition <= LExtent - LMargin);
end;

procedure TCustomTextEditor.PaintD2DSplitBoxes;
begin
  var LThumb := Vcl.Themes.Theme('scrollbar.thumb');
  var LBar := Max(MulDiv(1, CurrentPPI, 96), 1);
  var LHalfWidth := Max(MulDiv(3, CurrentPPI, 96), 2);
  var LHeadHeight := Max(MulDiv(3, CurrentPPI, 96), 2);
  var LGap := Max(MulDiv(2, CurrentPPI, 96), 1);

  for var LDirection := Low(TEditorSplitDirection) to High(TEditorSplitDirection) do
  begin
    var LRect := SplitBoxRect(LDirection);

    if LRect.IsEmpty then
    begin
      Continue;
    end;

    var LActive := FSplitDragActive and (FSplitDragDirection = LDirection);
    var LFillAlpha: Single := 0.25;

    if LActive then
    begin
      LFillAlpha := 0.6;
    end;

    // 주의: 막대가 없을 때는 글 위에 얹히므로 바탕을 깐다 — 손잡이가 글자와 섞여 보이지 않게.
    D2D.FillRect(LRect, LThumb, LFillAlpha);

    // 가운데 분할선과 양쪽 화살촉 — 「이 선을 끌어 양쪽으로 나눈다」는 모양. 두 줄(═)은 무엇인지 알아보기 어려웠다.
    var LMidX := (LRect.Left + LRect.Right) div 2;
    var LMidY := (LRect.Top + LRect.Bottom) div 2;

    if LDirection = esdTopBottom then
    begin
      D2D.FillRect(Rect(LMidX - LHalfWidth, LMidY - LBar div 2, LMidX + LHalfWidth, LMidY - LBar div 2 + LBar), LThumb);
      D2D.FillTriangle(Point(LMidX, LMidY - LGap - LHeadHeight), Point(LMidX - LHalfWidth, LMidY - LGap),
        Point(LMidX + LHalfWidth, LMidY - LGap), LThumb);
      D2D.FillTriangle(Point(LMidX, LMidY + LGap + LHeadHeight), Point(LMidX - LHalfWidth, LMidY + LGap),
        Point(LMidX + LHalfWidth, LMidY + LGap), LThumb);
    end
    else
    begin
      D2D.FillRect(Rect(LMidX - LBar div 2, LMidY - LHalfWidth, LMidX - LBar div 2 + LBar, LMidY + LHalfWidth), LThumb);
      D2D.FillTriangle(Point(LMidX - LGap - LHeadHeight, LMidY), Point(LMidX - LGap, LMidY - LHalfWidth),
        Point(LMidX - LGap, LMidY + LHalfWidth), LThumb);
      D2D.FillTriangle(Point(LMidX + LGap + LHeadHeight, LMidY), Point(LMidX + LGap, LMidY - LHalfWidth),
        Point(LMidX + LGap, LMidY + LHalfWidth), LThumb);
    end;
  end;

  if not FSplitDragActive then
  begin
    Exit;
  end;

  // 끄는 중의 미리보기 선 — 놓으면 취소될 자리면 흐리게 보여 「여기서는 안 나뉜다」를 알린다.
  var LThick := Max(MulDiv(SPLIT_LINE_WIDTH, CurrentPPI, 96), 1);
  var LAlpha: Single := 1.0;

  if not IsSplitPositionValid(FSplitDragDirection, FSplitDragPosition) then
  begin
    LAlpha := 0.35;
  end;

  var LStart := FSplitDragPosition - LThick div 2;

  if FSplitDragDirection = esdTopBottom then
  begin
    D2D.FillRect(Rect(0, LStart, ClientWidth, LStart + LThick), Vcl.Themes.Theme('accent'), LAlpha);
  end
  else
  begin
    D2D.FillRect(Rect(LStart, 0, LStart + LThick, ClientHeight), Vcl.Themes.Theme('accent'), LAlpha);
  end;
end;

procedure TCustomTextEditor.ReleaseHighlighterBorrowers;
begin
  if not Assigned(FInstances) or not Assigned(FHighlighter) then
  begin
    Exit;
  end;

  for var LEditor in FInstances do
  begin
    if (LEditor <> Self) and LEditor.FHighlighterShared and (LEditor.FHighlighter = FHighlighter) then
    begin
      LEditor.FHighlighter := TTextEditorHighlighter.Create(LEditor);
      LEditor.FHighlighter.Lines := LEditor.FLines;
      LEditor.FHighlighterShared := False;
    end;

  end;
end;

procedure TCustomTextEditor.SetSplitBoxMode(const AValue: TEditorSplitMode);
begin
  if FSplitBoxMode = AValue then
  begin
    Exit;
  end;

  CancelSplitDrag;
  FSplitBoxMode := AValue;
  Invalidate;
end;

function TCustomTextEditor.SplitBoxAt(const APoint: TPoint; out ADirection: TEditorSplitDirection): Boolean;
begin
  ADirection := esdTopBottom;
  Result := False;

  for var LDirection := Low(TEditorSplitDirection) to High(TEditorSplitDirection) do
  begin
    if PtInRect(SplitBoxRect(LDirection), APoint) then
    begin
      ADirection := LDirection;

      Exit(True);
    end;

  end;
end;

function TCustomTextEditor.SplitBoxLength: Integer;
begin
  Result := Max(MulDiv(SPLIT_BOX_LENGTH, CurrentPPI, 96), 4);
end;

function TCustomTextEditor.SplitBoxRect(const ADirection: TEditorSplitDirection): TRect;
begin
  Result := TRect.Empty;

  if not HasSplitBox(ADirection) then
  begin
    Exit;
  end;

  var LSize := GetScrollBarSize;
  var LLength := SplitBoxLength;

  if ADirection = esdTopBottom then
  begin
    // 주의: 룰러 아래에서 시작한다 — 0 에서 시작하면 상자가 룰러 눈금 위에 그려져 겹친다(스크롤바는 룰러보다 나중에 그려진다).
    var LTop := 0;

    if IsRulerVisible then
    begin
      LTop := FRuler.Height;
    end;

    Exit(Rect(ClientWidth - LSize, LTop, ClientWidth, LTop + LLength));
  end;

  if FScrollHelper.HorizontalNeeded then
  begin
    var LRight := ClientWidth;

    if FScrollHelper.VerticalNeeded then
    begin
      Dec(LRight, LSize);
    end;

    Exit(Rect(LRight - LLength, ClientHeight - LSize, LRight, ClientHeight));
  end;

  // 가로 막대가 없으면(줄 바꿈·짧은 줄) 세로 막대 자리의 맨 아래 — 오른쪽 아래 모서리는 늘 같은 자리다.
  Result := Rect(ClientWidth - LSize, ClientHeight - LLength, ClientWidth, ClientHeight);
end;

{ 눈금이 설 <b>트랙</b> — 위아래 화살표 자리를 뺀 부분. 비었으면 눈금을 세울 곳이 없다.
  주의: <b>그리기와 히트테스트가 이 하나를 함께 쓴다</b> — 따로 계산하면 언젠가 어긋나서
    「보이는 자리와 툴팁이 뜨는 자리가 다르다」가 된다. }
{ 오버뷰 띠의 <b>순수한 기하</b> — 무엇을 찍을지는 가리지 않는다.

  주의: <b>북마크 사정을 여기서 보지 않는다</b>(2026-09-15에 갈랐다). 예전에는 이 함수가
    「북마크가 하나도 없으면 빈 사각형」을 내고 있었는데, 그것은 <b>기하가 아니라 북마크의
    사정</b>이다 — 문제 표식을 같은 띠에 얹으려 하자 <b>북마크가 없는 문서에서 띠가 통째로
    비어</b> 아무것도 안 그려졌다(실측: <c>track=(0,0,0,0)</c>). 가림막은 부르는 쪽에 둔다. }
function TCustomTextEditor.ScrollBarOverviewTrack: TRect;
begin
  Result := TRect.Empty;

  if (FLines.Count < 1) or not FScrollHelper.VerticalVisible then
  begin
    Exit;
  end;

  var LBar := GetVScrollBarRect;

  if LBar.IsEmpty then
  begin
    Exit;
  end;

  // [SC] 화살표 길이는 막대 두께가 아니다 — 띠가 얇아진 뒤로는 둘이 달라 렌더러에게 묻는다.
  var LArrow := TScrollBarRenderer.ArrowExtent(ScrollBarState(True));

  Result := Rect(LBar.Left, LBar.Top + LArrow, LBar.Right, LBar.Bottom - LArrow);

  if Result.Height < 4 then
  begin
    Result := TRect.Empty;
  end;
end;

function TCustomTextEditor.ScrollBarBookmarkTrack: TRect;
begin
  Result := TRect.Empty;

  { 북마크가 없으면 북마크 쪽은 그릴 것도 누를 것도 없다(기하는 위 함수가 낸다). }
  if FBookmarkList.Count = 0 then
  begin
    Exit;
  end;

  Result := ScrollBarOverviewTrack;
end;

function TCustomTextEditor.ScrollBarBookmarkY(const ATrack: TRect; const ALine: Integer): Integer;
begin
  Result := ATrack.Top + MulDiv(ALine, ATrack.Height, FLines.Count);
end;

{ 주의: <b>「최소 3픽셀」 같은 바닥값을 두지 않는다.</b> 두면 바가 6픽셀보다 좁을 때 두 레인이
  <b>서로를 파고든다</b> — 겹치지 않는 것이 이 함수들의 존재 이유이므로 그 보장을 깨는
  편의는 두지 않는다. 그만큼 좁은 바에서는 표식이 안 보이는 편이 맞다. }
function TCustomTextEditor.ScrollBarBookmarkLane(const ABarRect: TRect): TRect;
begin
  Result := ABarRect;
  Result.Right := ABarRect.Left + ABarRect.Width div 2;
end;

function TCustomTextEditor.ScrollBarOverviewLane(const ABarRect: TRect): TRect;
begin
  Result := ABarRect;
  Result.Left := ABarRect.Right - ABarRect.Width div 2;
end;

{ 그 자리에 북마크 눈금이 있는가. }
function TCustomTextEditor.ScrollBarBookmarkAt(const APoint: TPoint; out ALine: Integer;
  out ASlot: Integer): Boolean;
begin
  ALine := 0;
  ASlot := 0;
  Result := False;

  var LTrack := ScrollBarBookmarkTrack;

  if LTrack.IsEmpty or not PtInRect(GetVScrollBarHitRect, APoint) then
  begin
    Exit;
  end;

  { 눈금은 두어 픽셀이라 그것만 노리게 하면 잡히지 않는다 — 위아래로 조금 넉넉히 본다. }
  var LReach := Max(MulDiv(4, FCurrentPPI, 96), 4);
  var LBest := MaxInt;

  for var LIndex := 0 to FBookmarkList.Count - 1 do
  begin
    var LMark := FBookmarkList.Items[LIndex];

    if not LMark.Visible then
    begin
      Continue;
    end;

    var LDistance := Abs(ScrollBarBookmarkY(LTrack, LMark.Line) - APoint.Y);

    if (LDistance <= LReach) and (LDistance < LBest) then
    begin
      LBest := LDistance;
      ALine := LMark.Line;
      ASlot := LMark.ImageIndex + 1;
      Result := True;
    end;
  end;
end;

{ 눈금 위에 올라가면 <b>몇 번 북마크가 어느 줄이며 거기 무엇이 있는지</b>를 띄운다.
  주의: <b>말은 넣지 않는다</b> — 이 유닛은 번역 대상이 아니라(SCResStrings 에 없다) 영어를 넣으면
    한국어 앱에 영어로 나온다. 번호·줄·그 줄의 글이면 「어디로 데려가나」에 그대로 답한다.
  주의: <c>&lt;</c> 를 <b>반드시 막는다</b> — 힌트 창이 마크업을 읽으므로, 문서에 든 <c>&lt;div&gt;</c>
    같은 글자가 태그로 먹혀 툴팁이 통째로 사라진다. }
procedure TCustomTextEditor.UpdateScrollBarBookmarkHint(const APoint: TPoint; const AOverBar: Boolean);
begin
  var LLine := 0;
  var LSlot := 0;

  if not AOverBar or not ScrollBarBookmarkAt(APoint, LLine, LSlot) then
  begin
    if FScrollHintLine >= 0 then
    begin
      FScrollHintLine := -1;

      if Assigned(FHoverHint) then
      begin
        FHoverHint.ReleaseHandle;
      end;
    end;

    Exit;
  end;

  if FScrollHintLine = LLine then
  begin
    Exit;
  end;

  FScrollHintLine := LLine;

  var LText := '';

  if LLine < FLines.Count then
  begin
    LText := FLines[LLine].Trim;
  end;

  if LText.Length > 60 then
  begin
    LText := LText.Substring(0, 60) + '…';
  end;

  LText := LText.Replace('&', '&amp;', [rfReplaceAll]).Replace('<', '&lt;', [rfReplaceAll])
    .Replace('>', '&gt;', [rfReplaceAll]);

  var LHint := Format('<b>%d</b>   %d', [LSlot, LLine + 1]);

  if LText <> '' then
  begin
    LHint := LHint + ': ' + LText;
  end;

  if not Assigned(FHoverHint) then
  begin
    FHoverHint := THintWindow.Create(Self);
  end;

  { 눈금 <b>왼쪽</b>에 띄운다 — 스크롤바는 창의 오른쪽 끝이라 오른쪽에 두면 화면을 넘는다. }
  var LRect := FHoverHint.CalcHintRect(520, LHint, nil);
  var LScreen := ClientToScreen(Point(GetVScrollBarRect.Left - LRect.Width - 6, APoint.Y + 14));

  OffsetRect(LRect, LScreen.X, LScreen.Y);
  FHoverHint.ActivateHint(LRect, LHint);
end;

procedure TCustomTextEditor.PaintD2DScrollBarBookmarks(const ABarRect: TRect);
begin
  { 주의: <b>북마크를 스크롤바에도 얹는다</b>(사용자 지시 2026-09-10). 거터의 표식은 <b>지금 보이는
      줄</b>에만 있어, 표시를 해 둔 자리가 화면 밖으로 나가면 <b>어디에 두었는지 알 길이 없다</b>.
      스크롤바는 문서 전체를 한 자에 담으므로 그 자리가 여기 서야 한다.
    주의: 스크롤바를 <b>우리가 D2D 로 직접 그리므로</b>(PaintD2DScrollBars) 이것이 가능하다 —
      Win32 스크롤바였다면 못 얹는다.
    주의: 썸 <b>위에</b> 그린다. 가려서 안 보이는 것보다 겹쳐 보이는 편이 낫다 — 표식은 장식이
      아니라 「거기에 무엇이 있다」는 정보다. }
  if (FBookmarkList.Count = 0) or (FLines.Count < 1) then
  begin
    Exit;
  end;

  var LColor := FColors.MinimapBookmark;

  if LColor = TColors.SysNone then
  begin
    LColor := FColors.EditorForeground;
  end;

  { 위아래 화살표 자리는 뺀다 — 거기에 찍으면 눌러야 할 자리를 가린다.
    주의: 히트테스트(<c>ScrollBarBookmarkAt</c>)와 <b>같은 함수</b>로 자리를 잡는다. }
  var LTrack := ScrollBarBookmarkTrack;

  if LTrack.IsEmpty then
  begin
    Exit;
  end;

  var LThick := Max(MulDiv(2, FCurrentPPI, 96), 2);
  { 주의: 레인은 <c>ScrollBarBookmarkLane</c> 이 정한다 — 여기서 절반을 다시 세지 않는다
    (문제 표식이 쓰는 <c>ScrollBarOverviewLane</c> 과 짝이라, 한쪽만 고치면 겹친다). }
  var LLane := ScrollBarBookmarkLane(ABarRect);

  if LLane.Width < 1 then
  begin
    Exit;
  end;

  for var LIndex := 0 to FBookmarkList.Count - 1 do
  begin
    var LMark := FBookmarkList.Items[LIndex];

    if not LMark.Visible then
    begin
      Continue;
    end;

    var LY := ScrollBarBookmarkY(LTrack, LMark.Line);

    D2D.FillRect(Rect(LLane.Left, LY, LLane.Right, LY + LThick), LColor);
  end;
end;

procedure TCustomTextEditor.ShowVerticalScrollHint;
var
  LScrollHintWindow: TCustomHintWindow;
  LScrollHintRect: TRect;
  LScrollHintPoint: TPoint;
  LScrollHint: string;
begin
  // 구 WMVScroll SB_THUMBTRACK 의 스크롤 힌트 패리티 — 네이티브 썸 드래그 중 대상 줄을 표시한다.
  if not (soShowVerticalScrollHint in FScroll.Options) then
    Exit;

  LScrollHintWindow := GetHintWindow;

  if FScroll.Hint.Format = shfTopLineOnly then
  begin
    LScrollHint := Format(STextEditorScrollInfoTopLine, [TopLine]);
  end
  else
  begin
    LScrollHint := Format(STextEditorScrollInfo,
      [TopLine, TopLine + Min(FLineNumbers.VisibleCount, FLineNumbers.Count - TopLine)]);
  end;

  LScrollHintRect := LScrollHintWindow.CalcHintRect(200, LScrollHint, nil);

  if soHintFollows in FScroll.Options then
  begin
    // 썸 세로 중앙을 따라간다(네이티브 썸 기하 기준).
    var LThumbRect := GetVScrollThumbRect;
    LScrollHintPoint := ClientToScreen(Point(GetVScrollBarRect.Left - LScrollHintRect.Right - 4,
      LThumbRect.Top + ((LThumbRect.Height - LScrollHintRect.Height) div 2)));
  end
  else
    LScrollHintPoint := ClientToScreen(Point(GetVScrollBarRect.Left - LScrollHintRect.Right - 4, 4));

  OffsetRect(LScrollHintRect, LScrollHintPoint.X, LScrollHintPoint.Y);
  LScrollHintWindow.ActivateHint(LScrollHintRect, LScrollHint);
  LScrollHintWindow.Update;
end;

procedure TCustomTextEditor.UpdateScrollBars;
var
  LVerticalNeeded: Boolean;
  LHorizontalNeeded: Boolean;
  // SC: 픽셀 스크롤 — 줄 수 기준 VerticalMaxFor 는 px 판정으로 바뀌어 지웠다.
begin
  // 스크롤바는 클라이언트 내부 D2D 페인트(PaintD2DScrollBars)로 그린다 — Win32 스크롤바 API
  // (ShowScrollBar/SetScrollInfo/EnableScrollBar) 호출 없음. 여기서는 내부 상태(가시성/범위)만
  // 갱신한다. 가드는 기존과 동일(핸들/페인트락/스트리밍/하이라이터 로딩/미니맵 드래그).
  if not HandleAllocated or PaintLocked or FLines.Streaming or FHighlighter.Loading or FScroll.Dragging and
    not (moMinimapDragsScrollBar in FMinimap.Options) then
    Exit;

  FScrollBarsPending := False; // SC: 픽셀 스크롤 — 미뤄 둔 막대 갱신을 여기서 치른다

  // Reserved(공간 예약) = Needed and auto-hide 아님 — 갱신 전 옛 값을 먼저 캡처(레이아웃 재계산 트리거 판정용).
  var LOldVerticalReserved := FScrollHelper.VerticalNeeded and not IsScrollAutoHide;
  var LOldHorizontalReserved := FScrollHelper.HorizontalNeeded and not IsScrollAutoHide;
  // SC: 픽셀 스크롤 — 아래에서 가로 위치를 0 으로 되돌렸는가. 세터를 부르면 세터가 이 함수를 다시 부르므로
  //   필드에 쓰고 끝에서 세터와 같은 알림(다시 그리기·가로 OnScroll)만 한 번 한다.
  var LHorizontalReset := False;

  if FLines.Count = 0 then
  begin
    // 빈 문서 — 두 바 모두 불필요(구 ShowScrollBar(SB_BOTH, False) 대체).
    FScrollHelper.VerticalNeeded := False;
    // SC: 비교 화면 — 빈 쪽도 예약은 따라야 맞은편과 글 영역 높이가 같다
    FHorizontalOverflow := False;
    FScrollHelper.HorizontalNeeded := FReserveHorizontalScrollBar and (FScroll.Bars in [ssBoth, ssHorizontal]);
  end
  else
  begin
    if FWordWrap.Active and (FScrollHelper.HorizontalPosition <> 0) then // SC: 픽셀 스크롤 — 알림용 표시
    begin
      FScrollHelper.HorizontalPosition := 0;
      LHorizontalReset := True;
    end;

    // --- Needed 2-pass: 세로 바 ↔ 페이지 폭 ↔ 가로 바 ↔ 가시 줄 수의 상호 의존 해소 ---
    // (Needed 는 auto-hide 와 무관 — overflow 여부만 판정. 레이아웃 예약은 GetScrollPageWidth/
    // GetVisibleLineCountFresh 가 Needed and not auto-hide 로 별도 판단한다.)
    // 1차: 가로 바가 없다고 가정한 전체 높이로 세로 필요 여부를 판정한다.
    FScrollHelper.HorizontalNeeded := False;
    FScrollHelper.VerticalNeeded := False;

    // SC: 픽셀 스크롤 — 세로 필요 판정은 줄 수가 아니라 px(뷰 존 포함)이다. GetMaxScrollY 와 같은 셈이어야
    //   짧은 문서 + 큰 뷰 존(비교 화면)에서 대입한 ScrollY 가 아래 TopLine := 1 로 0 에 되돌려지지 않는다.
    //   GetTextAreaHeight 가 FScrollHelper.HorizontalNeeded 를 보므로 두 패스 구조는 그대로 먹는다.
    LVerticalNeeded := RowLayout.ContentHeight > GetTextAreaHeight;
    FScrollHelper.VerticalNeeded := LVerticalNeeded and (FScroll.Bars in [ssBoth, ssVertical]);

    // 세로 바 폭을 반영한 페이지 폭으로 가로 필요 여부를 판정한다(워드랩이면 항상 꺼짐).
    FScrollHelper.PageWidth := GetScrollPageWidth;
    LHorizontalNeeded := False;

    if not FWordWrap.Active then
    begin
      FScrollHelper.HorizontalScrollMax := Max(GetHorizontalScrollMax - 1, 0);
      LHorizontalNeeded := FScrollHelper.HorizontalScrollMax > FScrollHelper.PageWidth;
    end;

    // SC: 비교 화면 — 강제 예약이면 넘치지 않아도 「필요」로 세워 2차 세로 판정·글 영역 높이가 그 자리를 뺀다
    FScrollHelper.HorizontalNeeded := (LHorizontalNeeded or FReserveHorizontalScrollBar)
      and (FScroll.Bars in [ssBoth, ssHorizontal]);

    // 2차: 가로 바 높이를 뺀 줄 수로 세로를 재판정한다(가로 바 등장 → 높이 감소 → 세로 바 필요 가능).
    LVerticalNeeded := RowLayout.ContentHeight > GetTextAreaHeight; // SC: 픽셀 스크롤 — px 판정(1차와 같은 이유)
    FScrollHelper.VerticalNeeded := LVerticalNeeded and (FScroll.Bars in [ssBoth, ssVertical]);

    // 마무리: 2차에서 세로 바가 새로 켜졌으면 폭이 줄었으므로 가로도 재판정한다(이후 단조 수렴).
    FScrollHelper.PageWidth := GetScrollPageWidth;

    if not FWordWrap.Active then
    begin
      FScrollHelper.HorizontalScrollMax := Max(GetHorizontalScrollMax - 1, 0);
      LHorizontalNeeded := FScrollHelper.HorizontalScrollMax > FScrollHelper.PageWidth;
      FScrollHelper.HorizontalNeeded := (LHorizontalNeeded or FReserveHorizontalScrollBar) // SC: 비교 화면 — 위와 같다
        and (FScroll.Bars in [ssBoth, ssHorizontal]);
    end;

    FHorizontalOverflow := LHorizontalNeeded and (FScroll.Bars in [ssBoth, ssHorizontal]); // SC: 비교 화면

    // SC: 픽셀 스크롤 — 문서 끝 여백(GetVisibleLineCountFresh)과 글자 영역 높이가 가로 막대 예약을 본다.
    //   배치를 지을 때와 달라졌으면 다시 짓는다(아래 SetScrollY(GetScrollY) 가 새 배치로 자른다).
    if FRowLayoutValid and (FRowLayoutHorizontalReserved <> (FScrollHelper.HorizontalNeeded and not IsScrollAutoHide)) then
    begin
      InvalidateRowLayout;
    end;

    // 가시 줄 수를 최종 Needed 기준으로 동기화한다(PaintD2D 행 루프 상한·세로 페이지 크기).
    var LFreshVisibleCount := GetVisibleLineCountFresh;
    if (LFreshVisibleCount > 0) and (LFreshVisibleCount <> FLineNumbers.VisibleCount) then
      FLineNumbers.VisibleCount := LFreshVisibleCount;

    // 스크롤이 불필요해지면 위치를 리셋한다(구 SIF_DISABLENOSCROLL 분기와 동일 의미).
    if not LVerticalNeeded then
      TopLine := 1;

    // SC: 픽셀 스크롤 — 편집으로 콘텐츠가 줄면 최대값도 준다. 같은 값이면 알리지 않고 TopLine 만 맞춘다.
    //   주의: FScrollY 가 아니라 GetScrollY 다 — 배치 재구축(앵커 복원)이 값을 바꾸므로 그 뒤의 값을 넘겨야 한다.
    SetScrollY(GetScrollY);

    if not LHorizontalNeeded and (FScrollHelper.HorizontalPosition <> 0) then // SC: 픽셀 스크롤 — 알림용 표시
    begin
      FScrollHelper.HorizontalPosition := 0;
      LHorizontalReset := True;
    end;
  end;

  // Visible(그릴지) 재계산 — Needed and (auto-hide 아니거나 포커스/트랙호버/드래그). 변경 시 자체 Invalidate.
  UpdateScrollBarsVisibility;

  // Reserved 토글 = 텍스트 메트릭(페이지 폭/가시 줄 수) 변화 — 구 NC 시절 WM_SIZE 에 해당하는 보정.
  // auto-hide 고정 상태에서는 Reserved 가 항상 상수(0)이므로 포커스/호버 전환으로는 여기 들어오지 않는다
  // — 텍스트 폭 리플로우가 발생하지 않는다는 핵심 불변식.
  var LNewVerticalReserved := FScrollHelper.VerticalNeeded and not IsScrollAutoHide;
  var LNewHorizontalReserved := FScrollHelper.HorizontalNeeded and not IsScrollAutoHide;

  if (LNewVerticalReserved <> LOldVerticalReserved) or (LNewHorizontalReserved <> LOldHorizontalReserved) then
  begin
    // 미니맵 드래그 히트테스트 캐시 갱신(우측 미니맵은 세로 바 예약 폭만큼 왼쪽으로 이동).
    GetMinimapLeftRight(FMinimapHelper.Left, FMinimapHelper.Right);

    // 워드랩은 페이지 폭에 의존 — 예약 토글로 폭이 바뀌었으면 다시 래핑한다(SizeOrFontChanged 의
    // 워드랩 분기와 동일). 재래핑으로 줄 수가 바뀌어 Needed 가 또 달라지는 경계 사례는 다음
    // UpdateScrollBars 호출(SetTopLine/텍스트 변경 등)에서 수렴한다.
    if FWordWrap.Active then
    begin
      var LOldTextPosition := TextPosition;
      var LOldAtRowEnd := FCaretAtRowEnd; // SC: 줄 바꿈
      CreateLineNumbersCache(True);
      SetCaretTextPosition(LOldTextPosition, LOldAtRowEnd); // SC: 줄 바꿈
    end;

    Invalidate;
  end;

  // SC: 픽셀 스크롤 — 가로 위치를 되돌렸으면 SetHorizontalScrollPosition 과 같게 알린다(비교 화면 가로 동기)
  if LHorizontalReset then
  begin
    Invalidate;
    DoScroll(sbHorizontal);
  end;

  // SC: 픽셀 스크롤 — 위 재구축(앵커 복원)이 세로 위치를 옮겼으면 여기서 한 번 알린다
  NotifyScrollYChangedByLayout;
end;

procedure TCustomTextEditor.UpdateScrollBarsVisibility;
begin
  // 경량 경로 — Needed·포커스·트랙호버·드래그로부터 실효 가시성(그릴지)만 재계산한다.
  // UpdateScrollBars 의 2-pass 레이아웃 계산은 다시 돌리지 않는다(Reserved 는 auto-hide 고정 상태에서
  // 불변이므로 포커스/호버 전환마다 이 경로만 타도 텍스트 폭이 리플로우되지 않는다).
  var LOldVerticalVisible := FScrollHelper.VerticalVisible;
  var LOldHorizontalVisible := FScrollHelper.HorizontalVisible;

  { 주의: 표시 조건에 <b>컨트롤 호버</b>를 넣는다 — SC 컨트롤(TScrollController)이 그렇다.
    예전에는 포커스이거나 17px 띠 위에 정확히 올라와야만 보였다. 그래서 읽기 전용이라
    포커스를 받지 않는 뷰(갤러리 소스 탭 등)에서는 <b>내용이 넘쳐도 바가 나타나지 않았다</b> —
    특히 가로 바는 아래 끝에 있어 우연히 지나갈 일도 없었다. }
  var LHot := FScrollBars.ControlHot or Focused;

  FScrollHelper.VerticalVisible := FScrollHelper.VerticalNeeded and (not IsScrollAutoHide or LHot or
    FScrollBars.VBarAreaHot or FScrollBars.VThumbDragging);
  FScrollHelper.HorizontalVisible := FScrollHelper.HorizontalNeeded and (not IsScrollAutoHide or LHot or
    FScrollBars.HBarAreaHot or FScrollBars.HThumbDragging);

  if (FScrollHelper.VerticalVisible <> LOldVerticalVisible) or
    (FScrollHelper.HorizontalVisible <> LOldHorizontalVisible) then
    Invalidate;
end;

procedure TCustomTextEditor.UpdateWordWrap(const AValue: Boolean);
var
  LShowCaret: Boolean;
  LOldTopLine: Integer;
begin
  if FWordWrap.Active <> AValue then
  begin
    LShowCaret := CaretInView;
    LOldTopLine := TopLine;

    if AValue then
    begin
      SetHorizontalScrollPosition(0);

      if FWordWrap.Width = wwwRightMargin then
        FRightMargin.Visible := True;
    end;

    TopLine := LOldTopLine;

    if soPastEndOfLine in FScroll.Options then
    begin
      SetSelectionStartPosition(SelectionStartPosition);
      SetSelectionEndPosition(SelectionEndPosition);
    end;

    if LShowCaret then
      EnsureCursorPositionVisible;
  end;
end;

procedure TCustomTextEditor.WMCaptureChanged(var AMessage: TMessage);
begin
  FScrollHelper.Timer.Enabled := False;

  // [SC] 주의: VCL 은 단추를 뗄 때 MouseUp 보다 <b>먼저</b> 캡처를 푼다 — 단추가 떼어져 있으면 정상 끝(놓은 자리에서 나눈다),
  //   눌린 채 캡처를 빼앗겼으면(다른 창이 가로챔) 그만둔다.
  if FSplitDragActive then
  begin
    FinishSplitDrag((GetAsyncKeyState(VK_LBUTTON) and $8000) = 0);
  end;

  inherited;
end;

procedure TCustomTextEditor.WMChar(var AMessage: TWMChar);
begin
  DoKeyPressW(AMessage);
end;

procedure TCustomTextEditor.WMClear(var AMessage: TMessage);
begin
  if not ReadOnly then
    SelectedText := '';
end;

procedure TCustomTextEditor.WMCopy(var AMessage: TMessage);
begin
  CopyToClipboard;

  AMessage.Result := Ord(True);
end;

procedure TCustomTextEditor.WMCut(var AMessage: TMessage);
begin
  if not ReadOnly then
    CutToClipboard;

  AMessage.Result := Ord(True);
end;

procedure TCustomTextEditor.WMDropFiles(var AMessage: TMessage);
var
  LFilesList: TStringList;
  LPoint: TPoint;
  LNumberDropped: Cardinal;
  LFilename: array [0 .. MAX_PATH - 1] of Char;
begin
  try
    if Assigned(FEvents.OnDropFiles) then
    begin
      LFilesList := TStringList.Create;
      try
        DragQueryPoint(THandle(AMessage.wParam), LPoint);

        LNumberDropped := DragQueryFile(THandle(AMessage.wParam), Cardinal(-1), nil, 0);

        for var LIndex := 0 to LNumberDropped - 1 do
        begin
          DragQueryFileW(THandle(AMessage.wParam), LIndex, LFilename, SizeOf(LFilename) shr 1);
          LFilesList.Add(LFilename);
        end;

        FEvents.OnDropFiles(Self, LPoint, LFilesList);
      finally
        LFilesList.Free;
      end;
    end;
  finally
    AMessage.Result := 0;
    DragFinish(THandle(AMessage.wParam));
  end;
end;

procedure TCustomTextEditor.WMEraseBkgnd(var AMessage: TWMEraseBkgnd);
begin
  AMessage.Result := 1;
end;

procedure TCustomTextEditor.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  inherited;

  AMessage.Result := AMessage.Result or DLGC_WANTARROWS or DLGC_WANTCHARS;

  if FTabs.WantTabs then
    AMessage.Result := AMessage.Result or DLGC_WANTTAB;

  if FState.WantReturns then
    AMessage.Result := AMessage.Result or DLGC_WANTALLKEYS;
end;

procedure TCustomTextEditor.WMGetText(var AMessage: TWMGetText);
begin
  StrLCopy(PChar(AMessage.Text), PChar(Text), AMessage.TextMax - 1);
  AMessage.Result := StrLen(PChar(AMessage.Text));
end;

procedure TCustomTextEditor.WMGetTextLength(var AMessage: TWMGetTextLength);
begin
  if (csDocking in ControlState) or (csDestroying in ComponentState) then
  begin
    AMessage.Result := 0;
  end
  else
  begin
    AMessage.Result := FLines.GetTextLength;
  end;
end;

procedure TCustomTextEditor.WMHScroll(var AMessage: TWMScroll);
var
  LHorizontalScrollMax: Integer;
begin
  AMessage.Result := 0;

  inherited;

  case AMessage.ScrollCode of
    SB_LEFT:
      SetHorizontalScrollPosition(0);
    SB_RIGHT:
      SetHorizontalScrollPosition(FLines.GetLengthOfLongestLine);
    SB_LINERIGHT:
      SetHorizontalScrollPosition(FScrollHelper.HorizontalPosition + FPaintHelper.CharWidth);
    SB_LINELEFT:
      SetHorizontalScrollPosition(FScrollHelper.HorizontalPosition - FPaintHelper.CharWidth);
    SB_PAGERIGHT:
      SetHorizontalScrollPosition(FScrollHelper.HorizontalPosition + GetVisibleChars(FViewPosition.Row));
    SB_PAGELEFT:
      SetHorizontalScrollPosition(FScrollHelper.HorizontalPosition - GetVisibleChars(FViewPosition.Row));
    SB_THUMBPOSITION, SB_THUMBTRACK:
      try
        FScrollHelper.IsScrolling := True;

        LHorizontalScrollMax := GetHorizontalScrollMax;

        if LHorizontalScrollMax > TMaxValues.ScrollRange then
          SetHorizontalScrollPosition(MulDiv(LHorizontalScrollMax, AMessage.Pos, TMaxValues.ScrollRange))
        else
          SetHorizontalScrollPosition(AMessage.Pos);
      finally
        Repaint;
      end;
    SB_ENDSCROLL:
      FScrollHelper.IsScrolling := False;
  end;

  case AMessage.ScrollCode of
    SB_LEFT, SB_RIGHT, SB_LINERIGHT, SB_LINELEFT, SB_PAGERIGHT, SB_PAGELEFT:
      Invalidate;
  end;

  // SC: 픽셀 스크롤 — OnScroll 은 SetHorizontalScrollPosition 이 부른다(여기서 또 부르면 두 번이 된다).
end;

procedure TCustomTextEditor.WMIMEChar(var AMessage: TMessage);
begin //FI:W519 Method is empty
  { Do nothing here, the IME string is retrieved in WMIMEComposition.
    Handling the WM_IME_CHAR message stops Windows from sending WM_CHAR messages while using the IME. }
end;

function TCustomTextEditor.GetImeCompositionString(const AFlag: DWORD): string;
begin
  Result := ImeGetString(Handle, AFlag);
end;

procedure TCustomTextEditor.DeleteImeComposition;
var
  LEnd: TTextEditorTextPosition;
begin
  if FImeCompLength <= 0 then
    Exit;

  LockUndo;
  BeginUpdate;
  try
    LEnd := FImeCompStart;
    Inc(LEnd.Char, FImeCompLength);
    SelectionStartPosition := FImeCompStart;
    SelectionEndPosition := LEnd;
    SelectedText := '';
    TextPosition := FImeCompStart;
  finally
    EndUpdate;
    UnlockUndo;
  end;
  FImeCompLength := 0;
end;

procedure TCustomTextEditor.UpdateImeComposition(const AComposition: string);
var
  LEnd: TTextEditorTextPosition;
begin
  if not FImeComposing then
  begin
    if AComposition = '' then
      Exit; // 빈 조합으로 새 조합을 시작하지 않음(RESULTSTR+빈 COMPSTR 동시 메시지 방지)

    BeginImeComposition;
  end;

  LockUndo;
  BeginUpdate;
  try
    // 이전 조합 문자열 제거
    if FImeCompLength > 0 then
    begin
      LEnd := FImeCompStart;
      Inc(LEnd.Char, FImeCompLength);
      SelectionStartPosition := FImeCompStart;
      SelectionEndPosition := LEnd;
      SelectedText := '';
    end;

    FImeCompLength := Length(AComposition);

    // 새 조합 문자열 삽입
    TextPosition := FImeCompStart;
    SelectionStartPosition := FImeCompStart;
    SelectionEndPosition := FImeCompStart;
    if AComposition <> '' then
      SelectedText := AComposition;

    { the composition is shown as the selection: the part being converted when the input method has one (Japanese) }
    if FImeCompLength > 0 then
    begin
      var LTarget, LTargetLength: Integer;
      ImeTarget(Handle, LTarget, LTargetLength);
      if (LTargetLength = 0) or (LTarget + LTargetLength > FImeCompLength) then
      begin
        LTarget := 0;
        LTargetLength := FImeCompLength;
      end;

      FImeTarget := LTarget;
      var LFrom := FImeCompStart;
      Inc(LFrom.Char, LTarget);
      LEnd := LFrom;
      Inc(LEnd.Char, LTargetLength);
      SelectionStartPosition := LFrom;
      SelectionEndPosition := LEnd;
    end;
  finally
    EndUpdate;
    UnlockUndo;
  end;

  PlaceImeCandidates;
end;

procedure TCustomTextEditor.BeginImeComposition;
begin
  { what is composed takes the selection's place, as a typed letter does; undone as an edit of its own }
  if GetSelectionAvailable then
  begin
    SelectedText := '';
    DoChange;
  end;

  FImeComposing := True;
  FImeCompStart := TextPosition;
  FImeCompLength := 0;
  FImeTarget := 0;
end;

procedure TCustomTextEditor.PlaceImeCandidates;
begin
  if FImeCompLength = 0 then
    Exit;

  var LFrom := ViewPositionToPixels(TextToViewPosition(FImeCompStart));
  var LTargetPosition := FImeCompStart;
  Inc(LTargetPosition.Char, FImeTarget);
  ImeSetCompositionPos(Handle, LFrom, ViewPositionToPixels(TextToViewPosition(LTargetPosition)), CaretRowHeight, ClientRect);
end;

procedure TCustomTextEditor.PutImeText(const AText: string);
begin
  var LText := AskedText(AText);
  if FreedInEvent or (LText = '') then
    Exit;

  { several carets: each takes it, as a typed letter }
  if Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0) then
  begin
    for var LChar in LText do
      CommandProcessor(TKeyCommands.Char, LChar, nil);
  end
  else
    CommandProcessor(TKeyCommands.ImeStr, TControlCharacters.Null, PChar(LText));
end;

{ What is being composed goes into the text now, before a click or the loss of the focus. The input method is not asked
  for it: once the focus has moved it would send the text to the next control. }
procedure TCustomTextEditor.CompleteImeComposition;
begin
  if not FImeComposing then
    Exit;

  var LText := '';
  if FImeCompLength > 0 then
    LText := Copy(FLines[FImeCompStart.Line], FImeCompStart.Char, FImeCompLength);
  DeleteImeComposition;
  FImeComposing := False;
  ImeCancel(Handle);
  PutImeText(LText);
end;

function TCustomTextEditor.TakesComposedText: Boolean;
begin
  Result := ImeMode <> imDisable;
end;

procedure TCustomTextEditor.EndComposition(AKeeps: Boolean);
begin
  if AKeeps then
    CompleteImeComposition
  else if FImeComposing then
  begin
    DeleteImeComposition;
    FImeComposing := False;
    ImeCancel(Handle);
  end;
end;

procedure TCustomTextEditor.AskCharacter(var AKey: Char);
begin
  if Assigned(FEvents.OnKeyPressW) then
    FEvents.OnKeyPressW(Self, AKey);
end;

{ the Hanja key on a word, and a Japanese input method converting a finished one again }
procedure TCustomTextEditor.WMIMERequest(var AMessage: TMessage);
begin
  AMessage.Result := 0;
  if ReadOnly or (FLines.Count = 0) then
    Exit;

  var LFrom := TextPosition;
  var LLength := 0;
  if GetSelectionAvailable then
  begin
    LFrom := SelectionStartPosition;
    LLength := if SelectionEndPosition.Line = LFrom.Line then SelectionEndPosition.Char - LFrom.Char else MaxInt;
  end;
  var LStart := LFrom.Char - 1;
  if ImeReconverts(AMessage, FLines[LFrom.Line], LStart, LLength) then
  begin
    LFrom.Char := LStart + 1;
    var LTo := LFrom;
    Inc(LTo.Char, LLength);
    TextPosition := LTo;
    SelectionStartPosition := LFrom;
    SelectionEndPosition := LTo;
  end;
end;

procedure TCustomTextEditor.WMIMEStartComposition(var AMessage: TMessage);
begin
  { nothing is composed into a text that only shows }
  if ReadOnly then
  begin
    AMessage.Result := 0;
    Exit;
  end;

  BeginImeComposition;
  HideCaret; // 조합 시작 즉시 캐럿 숨김(균형 메서드 — 표시 중일 때만 1회 숨김)
  inherited;
end;

procedure TCustomTextEditor.WMIMEEndComposition(var AMessage: TMessage);
begin
  if FImeComposing then
  begin
    // 이 IME 는 END 를 RESULTSTR(WM_IME_COMPOSITION) 보다 먼저 보냄. 여기서 미확정 temp 를
    // 제거해야 뒤따르는 RESULTSTR 이 결과를 새로 삽입할 때 중복되지 않음(확정 텍스트는 아직 없음).
    // RESULTSTR 이 먼저 온 경우엔 이미 FImeComposing=False 라 진입하지 않음.
    DeleteImeComposition;
    FImeComposing := False;
  end;
  inherited;
end;

procedure TCustomTextEditor.WMIMEComposition(var AMessage: TMessage);
begin
  if ReadOnly then
  begin
    AMessage.Result := 0;
    Exit;
  end;

  // 결과 확정 — 임시 조합 제거 후 결과 문자열 커밋.
  // (RESULTSTR 와 COMPSTR 가 한 메시지에 함께 올 수 있어 Exit 하지 않고 아래에서 새 조합 처리)
  if (AMessage.LParam and GCS_RESULTSTR) <> 0 then
  begin
    DeleteImeComposition;
    FImeComposing := False;
    var LResult := GetImeCompositionString(GCS_RESULTSTR);
    if LResult <> '' then
      PutImeText(LResult);
    if FreedInEvent then
      Exit;
  end;

  // 조합 중 — 조합 문자열을 인라인 삽입 + 블럭 선택
  if (AMessage.LParam and GCS_COMPSTR) <> 0 then
  begin
    UpdateImeComposition(GetImeCompositionString(GCS_COMPSTR));
    Exit;
  end;

  // RESULTSTR 만 처리한 경우 — 소비(OS 기본 합성창 억제, 우리가 인라인 렌더)
  if (AMessage.LParam and GCS_RESULTSTR) <> 0 then
    Exit;

  inherited;
end;

procedure TCustomTextEditor.WMIMENotify(var AMessage: TMessage);
var
  LIMCHandle: HIMC;
  LLogFontW: TLogFontW;
begin
  with AMessage do
  if wParam = IMN_SETOPENSTATUS then
  begin
    LIMCHandle := ImmGetContext(Handle);

    if LIMCHandle <> 0 then
    begin
      GetObjectW(FFonts.Text.Handle, SizeOf(TLogFontW), @LLogFontW);
      ImmSetCompositionFontW(LIMCHandle, @LLogFontW);
      ImmReleaseContext(Handle, LIMCHandle);
    end;
  end;

  inherited;
end;

procedure TCustomTextEditor.WMKillFocus(var AMessage: TWMKillFocus);
begin
  if FImeComposing then
    CompleteImeComposition; // 포커스 이동 전 조합 확정

  inherited;

  { Ctrl released elsewhere: no KeyUp comes here }
  ClearLinkWord;

  // auto-hide 스크롤바 — 포커스 상실로 표시가 바뀔 수 있으므로 조건부 Exit 이전에 항상 갱신한다.
  UpdateScrollBarsVisibility;

  if FMultiEdit.Position.Row <> -1 then
  begin
    FMultiEdit.Position.Row := -1;

    Invalidate;
  end;

  if Focused or FCaretHelper.ShowAlways then
    Exit;

  HideCaret;
  Winapi.Windows.DestroyCaret;

  Invalidate;
end;

procedure TCustomTextEditor.WMNCCalcSize(var AMessage: TWMNCCalcSize);
begin
  inherited;

  { 주의: <b>색 테두리 몫을 빼던 자리</b> — 그 테두리를 지웠으므로 여기서 뺄 것도 없다
    (PaintBorder 를 지운 까닭은 그 자리의 주석 참조). }
end;


procedure TCustomTextEditor.WMPaint(var AMessage: TWMPaint);
begin
  if PaintLocked or FHighlighter.Loading then
  begin
    Exit;
  end;

  { 주의: <b>GDI 더블버퍼를 걷어냈다</b>(2026-09-11). 예전에는 페인트마다 <b>창 크기 비트맵</b>과
    호환 DC 를 새로 만들어 거기에 그린 뒤 <c>BitBlt</c> 로 옮겼다 — GDI 로 그리던 시절의
    깜빡임 방지책이다.
    주의: <b>D2D 에서는 이 층이 하는 일이 없다.</b> <c>ID2D1DCRenderTarget</c> 은 BeginDraw~EndDraw
      사이를 <b>한 번에</b> 내보내므로 반쯤 그려진 화면이 나오지 않는다. 남겨 두면 프레임마다
      ①비트맵 할당·해제 ②화면 전체 복사를 <b>공짜로 더 하는</b> 셈이었다.
    주의: 깜빡임이 돌아오지 않는 근거는 세 가지다: <c>csOpaque</c>(생성자), <c>DoubleBuffered=False</c>,
      그리고 <c>WMEraseBkgnd</c> 가 1 을 돌려줘 <b>배경을 지우지 않는다</b>. 셋 중 하나라도
      풀리면 그때는 깜빡임이 난다 — 여기가 아니라 그쪽을 본다. }
  inherited;
end;

procedure TCustomTextEditor.WMPaste(var AMessage: TMessage);
begin
  if not ReadOnly then
    PasteFromClipboard;

  AMessage.Result := Ord(True);
end;

procedure TCustomTextEditor.WMSetCursor(var AMessage: TWMSetCursor);
begin
  if (AMessage.HitTest = HTCLIENT) and (AMessage.CursorWnd = Handle) and not (csDesigning in ComponentState) then
    UpdateMouseCursor
  else
    inherited;
end;

procedure TCustomTextEditor.WMSetFocus(var AMessage: TWMSetFocus);
begin
  ResetCaret;

  // auto-hide 스크롤바 — 포커스 획득으로 표시가 바뀔 수 있으므로 항상 갱신한다.
  UpdateScrollBarsVisibility;

  if not Selection.Visible and GetSelectionAvailable then
    Invalidate;
end;

procedure TCustomTextEditor.WMSetText(var AMessage: TWMSetText);
begin
  AMessage.Result := 1;
  try
    // [SC] ANSI 로 읽는 것은 「ANSI 창」일 때뿐이다. 핸들이 없을 때(TControl.SetText 가 Perform 으로 보낸다) 글은 UTF-16 인데
    //   예전에는 그때도 ANSI 로 읽어 첫 글자만 남았다('edtScript' → 'e').
    if HandleAllocated and not IsWindowUnicode(Handle) then
    begin
      Text := string(PAnsiChar(AMessage.Text));
    end
    else
    begin
      Text := PChar(AMessage.Text);
    end;
  except
    AMessage.Result := 0;

    raise;
  end;
end;

procedure TCustomTextEditor.WMSize(var AMessage: TWMSize);
begin
  inherited;

  InvalidateRowLayout; // SC: 픽셀 스크롤 — 배치 무효화(높이가 바뀌면 문서 끝 여백이 달라진다)
  SizeOrFontChanged(False);

  // SC: 주의: 통째로 다시 그린다 — Windows 는 넓어질 때 새로 드러난 띠만 무효화해, 옛 오른쪽 끝(스크롤바 자리·옆 판의
  //   경계선)이 본문 한가운데 잔상으로 남았다(실측 2026-10-05, LumiMD 창 크기 조절).
  Invalidate;
end;

procedure TCustomTextEditor.WMUndo(var AMessage: TMessage);
begin
  DoUndo;
end;

procedure TCustomTextEditor.WMVScroll(var AMessage: TWMScroll);
var
  LScrollButtonHeight: Integer;
  LScrollInfo: TScrollInfo;
  LScrollHintWindow: TCustomHintWindow;
  LScrollHintRect: TRect;
  LScrollHintPoint: TPoint;
  LScrollHint: string;
begin
  AMessage.Result := 0;

  // SC: 픽셀 스크롤 — 네이티브 스크롤 메시지도 px 로. (WS_VSCROLL 을 CreateParams 에서 뺐으므로
  //   이 핸들러는 사실상 죽은 경로지만, 남아 있는 한 다른 세로 이동과 같은 단위를 쓴다.)
  case AMessage.ScrollCode of
    SB_TOP:
      ScrollY := 0;
    SB_BOTTOM:
      ScrollY := GetMaxScrollY;
    SB_LINEDOWN:
      begin
        // SC: 픽셀 스크롤 — FScrollY 를 직접 읽지 않는다(아래 SB_PAGEUP 까지 동일 이유).
        //   ScrollY(프로퍼티)가 배치를 먼저 맞춘 뒤에 읽어야 무효화된 배치의 앵커 복원을
        //   놓치지 않는다(GetScrollY 경고 참조).
        var LScrollY := ScrollY;
        ScrollY := LScrollY + GetLineHeight;
      end;
    SB_LINEUP:
      begin
        var LScrollY := ScrollY;
        ScrollY := LScrollY - GetLineHeight;
      end;
    SB_PAGEDOWN:
      begin
        var LScrollY := ScrollY;
        ScrollY := LScrollY + GetTextAreaHeight;
      end;
    SB_PAGEUP:
      begin
        var LScrollY := ScrollY;
        ScrollY := LScrollY - GetTextAreaHeight;
      end;
    SB_THUMBPOSITION, SB_THUMBTRACK:
      begin
        try
          FScrollHelper.IsScrolling := True;

          ScrollY := MulDiv(GetMaxScrollY, Min(Abs(AMessage.Pos), TMaxValues.ScrollRange), TMaxValues.ScrollRange);

          if soShowVerticalScrollHint in FScroll.Options then
          begin
            LScrollHintWindow := GetHintWindow;
            if FScroll.Hint.Format = shfTopLineOnly then
            begin
              LScrollHint := Format(STextEditorScrollInfoTopLine, [TopLine]);
            end
            else
            begin
              LScrollHint := Format(STextEditorScrollInfo,
                [TopLine, TopLine + Min(FLineNumbers.VisibleCount, FLineNumbers.Count - TopLine)]);
            end;

            LScrollHintRect := LScrollHintWindow.CalcHintRect(200, LScrollHint, nil);

            if soHintFollows in FScroll.Options then
            begin
              LScrollButtonHeight := FSystemMetrics.VerticalScroll;

              FillChar(LScrollInfo, SizeOf(LScrollInfo), 0);
              LScrollInfo.cbSize := SizeOf(LScrollInfo);
              LScrollInfo.fMask := SIF_ALL;
              GetScrollInfo(Handle, SB_VERT, LScrollInfo);

              LScrollHintPoint := ClientToScreen(Point(ClientRect.Right - LScrollHintRect.Right - 4,
                ((LScrollHintRect.Bottom - LScrollHintRect.Top) shr 1) +
                Round((LScrollInfo.nTrackPos / LScrollInfo.nMax) * (ClientHeight - LScrollButtonHeight * 2)) - 2));
            end
            else
              LScrollHintPoint := ClientToScreen(Point(ClientRect.Right - LScrollHintRect.Right - 4, 4));

            OffsetRect(LScrollHintRect, LScrollHintPoint.X, LScrollHintPoint.Y);
            LScrollHintWindow.ActivateHint(LScrollHintRect, LScrollHint);
            LScrollHintWindow.Update;
          end;
        finally
          Repaint;
        end;
      end;
    SB_ENDSCROLL:
      begin
        FScrollHelper.IsScrolling := False;

        if soShowVerticalScrollHint in FScroll.Options then
          GetHintWindow.ReleaseHandle;
      end;
  end;

  case AMessage.ScrollCode of
    SB_TOP, SB_BOTTOM, SB_LINEDOWN, SB_LINEUP, SB_PAGEDOWN, SB_PAGEUP:
      Invalidate;
  end;

  // SC: 픽셀 스크롤 — OnScroll 은 SetScrollY 가 부른다(여기서 또 부르면 두 번이 된다).
end;

procedure TCustomTextEditor.SetCompletionProposalPopupWindowLocation;
var
  LPoint: TPoint;
begin
  if Assigned(FCompletionProposalPopupWindow) then
  begin
    LPoint := ViewPositionToPixels(FPosition.CompletionProposal);
    // SC: 픽셀 스크롤 — view zone(codelens) 높이는 이제 ViewPositionToPixels 가 이미 반영한다. 손 보정 삭제.

    LPoint := ClientToScreen(LPoint);

    Inc(LPoint.Y, CaretRowHeight); // [SC] 가변 행 높이

    FCompletionProposalPopupWindow.Left := LPoint.X;
    FCompletionProposalPopupWindow.Top := LPoint.Y;
  end;
end;

procedure TCustomTextEditor.WordWrapChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
var
  LOldTextPosition: TTextEditorTextPosition;
begin
  // SC: 줄 바꿈 — D2D 그리기가 행 구간을 그리게 되어 「켜지면 강제로 끈다」던 가드를 걷었다.
  //   표가 있으면 직전까지 켜져 있던 것이다(꺼진 상태의 재구축은 표를 비운다).
  var LWasWrapped := FWrapRows.LineCount > 0;
  var LModeChanged := LWasWrapped <> FWordWrap.Active;

  // SC: 줄 바꿈 — 캐럿 텍스트 위치는 「직전 모드」의 좌표로 풀어야 한다. TextPosition 은 지금 모드로 푼다.
  //   주의: 끌 때: 뷰 위치는 랩 좌표(행 안 열)라 꺼진 셈으로 풀면 다른 글자로 간다 — 늘 맞춰 두는 FPosition.Text 를 쓴다.
  //   주의: 켤 때: 꺼진 상태의 이동(SetViewPosition)은 FPosition.Text 를 고치지 않는다. TextPosition 은 표를 먼저 지어
  //   (ResyncWrapCaret) 그 낡은 값으로 뷰 위치를 덮으므로, 표를 짓기 전에 꺼진 셈으로 푼다.
  //   주의: 숨은 상태에서 앞서 토글했으면 그때 정해 둔 FPosition.Text 가 맞다(뷰 위치는 아직 다시 세우지 않았다).
  var LHasOldTextPosition := True;
  if FWrapCaretResyncPending or (LWasWrapped and not FWordWrap.Active) then
  begin
    LOldTextPosition := FPosition.Text;
    LOldTextPosition.Line := EnsureRange(LOldTextPosition.Line, 0, Max(FLines.Count - 1, 0));
  end
  else
  if FWordWrap.Active and not LWasWrapped and (FLines.Count > 0) then
  begin
    var LOldViewPosition := FViewPosition;
    LOldTextPosition := UnwrappedViewToTextPosition(LOldViewPosition);
  end
  else
  begin
    LHasOldTextPosition := False;
  end;

  if not Visible or not Assigned(Parent) then
  begin
    // SC: 줄 바꿈 — 여기서 다시 짓지 못하면 옛 모드의 행 캐시와 뷰 위치가 남는다. 텍스트 위치를 지금 정해 두고
    //   다음 재구축이 새 모드로 지은 뒤 그 위치에서 캐럿을 다시 세우게 한다(CreateLineNumbersCache 끝).
    if LModeChanged or FWrapCaretResyncPending then
    begin
      if LHasOldTextPosition then
      begin
        FPosition.Text := LOldTextPosition;
      end;

      FCaretAtRowEnd := False;
      FWrapCaretResyncPending := True;
      FLineNumbers.ResetCache := True;
    end;

    Exit;
  end;

  FScrollHelper.PageWidth := GetScrollPageWidth;

  if not LHasOldTextPosition then
  begin
    LOldTextPosition := TextPosition;
  end;

  // SC: 줄 바꿈 — 켜고 끌 때 첫 보이는 줄을 지킨다. 행 번호를 그대로 두면 행 수가 바뀐 만큼 다른 줄이 맨 위에 온다.
  //   행 캐시(줄 번호)를 직접 읽는다 — 변환 함수는 새 모드로 재구축부터 한다.
  var LOldTopLine := 0;
  if LModeChanged and (TopLine >= 1) and (TopLine < Length(FLineNumbers.Cache)) then
  begin
    LOldTopLine := FLineNumbers.Cache[TopLine];
  end;

  var LOldAtRowEnd := FCaretAtRowEnd; // SC: 줄 바꿈

  CreateLineNumbersCache(True);

  if (LOldTopLine >= 1) and (LOldTopLine <= FLines.Count) then
  begin
    TopLine := GetViewLineNumber(LOldTopLine);
  end;

  SetCaretTextPosition(LOldTextPosition, LOldAtRowEnd); // SC: 줄 바꿈

  if not (csLoading in ComponentState) then
    Invalidate;
end;

{ Protected declarations }

function TCustomTextEditor.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  if Assigned(FCompletionProposalPopupWindow) then
  begin
    FCompletionProposalPopupWindow.MouseWheel(AShift, AWheelDelta);
    Exit(False);
  end;

  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);

  if Result then
    Exit;

  // Ctrl + 휠 = 줌 인/아웃(Alt 미포함). DirectWrite 가 각 배율을 선명하게 셰이핑.
  if (ssCtrl in AShift) and not (ssAlt in AShift) then
  begin
    var LPercentage := FZoom.Percentage;
    if LPercentage <= 0 then
      LPercentage := 100;

    if AWheelDelta > 0 then
      LPercentage := Min(LPercentage + 10, 400)
    else
      LPercentage := Max(LPercentage - 10, 30);

    Zoom(LPercentage);
    Exit(True);
  end;

  { 휠(수정자 없음) = 시스템 설정 줄 수만큼 스크롤 }
  // SC: 픽셀 스크롤 — 한 칸의 양은 원본과 같게(줄 수 × 줄 높이), 120 미만 값은 비례 px.
  //   누산기는 쓰지 않는다 — 고해상도 휠의 작은 값을 버리지 않으려는 것이다.
  // 한 칸의 양은 윈도우 마우스 설정(보통 3줄)을 따른다. 설정이 '한 화면'(-1)이거나
  //   화면 줄 수보다 크면 한 화면(soHalfPage 면 반 화면)까지만 간다.
  var LPageLines := FLineNumbers.VisibleCount shr Ord(soHalfPage in FScroll.Options);
  var LLinesToScroll := Mouse.WheelScrollLines;
  if (LLinesToScroll <= 0) or (LLinesToScroll > LPageLines) then
    LLinesToScroll := LPageLines;
  if LLinesToScroll < 1 then
  begin
    LLinesToScroll := 1;
  end;

  // SC: 픽셀 스크롤 — FScrollY 를 직접 읽지 않는다. 무효화된 배치가 여기서 처음 재구축되면
  //   앵커 복원이 FScrollY 를 옮기는데, 필드를 그대로 읽으면 그 전의 옛 값을 잡아 델타가 엉뚱한
  //   자리에 붙는다(GetScrollY 의 경고와 같은 안티패턴). ScrollY(프로퍼티)로 배치를 먼저 맞춘다.
  var LCurrentScrollY := ScrollY;
  ScrollY := LCurrentScrollY - MulDiv(AWheelDelta, LLinesToScroll * GetLineHeight, WHEEL_DELTA);
  Result := True;
end;

function TCustomTextEditor.DoOnReplaceText(const AParams: TTextEditorReplaceTextParams): TTextEditorReplaceAction;
begin
  Result := raCancel;

  if Assigned(FEvents.OnReplaceText) then
    FEvents.OnReplaceText(Self, AParams, Result);
end;

function TCustomTextEditor.DoSearchMatchNotFoundWraparoundDialog: Boolean;
begin
  Result := MessageDialog(Format(STextEditorSearchMatchNotFound, [sDoubleLineBreak]), mtConfirmation, [mbYes, mbNo], mbYes) = mrYes;
end;

function TCustomTextEditor.GetReadOnly: Boolean;
begin
  Result := FState.ReadOnly or FPartialLoad.Enabled;
end;

function TCustomTextEditor.GetSelectionLength: Integer;
begin
  if GetSelectionAvailable then
  begin
    Result := TextPositionToCharIndex(SelectionEndPosition) - TextPositionToCharIndex(SelectionStartPosition);
  end
  else
  begin
    Result := 0;
  end;
end;

function TCustomTextEditor.GetSelectionLineCount: Integer;
begin
  if GetSelectionAvailable then
  begin
    Result := SelectionEndPosition.Line - SelectionStartPosition.Line + 1;
  end
  else
  begin
    Result := 0;
  end;
end;

function TCustomTextEditor.TranslateKeyCode(const ACode: Word; const AShift: TShiftState): TTextEditorCommand;
var
  LIndex: Integer;
begin
  LIndex := KeyCommands.FindKeyCodes(FLast.Key, FLast.ShiftState, ACode, AShift);

  if LIndex >= 0 then
    Result := KeyCommands[LIndex].Command
  else
  begin
    LIndex := KeyCommands.FindKeycode(ACode, AShift);

    if LIndex >= 0 then
    begin
      Result := KeyCommands[LIndex].Command;
    end
    else
    begin
      Result := TKeyCommands.None;
    end;
  end;

  if (Result = TKeyCommands.None) and (ACode >= vkAccept) and (ACode <= vkScroll) then
  begin
    FLast.Key := ACode;
    FLast.ShiftState := AShift;
  end
  else
  begin
    FLast.Key := 0;
    FLast.ShiftState := [];
  end;
end;

procedure TCustomTextEditor.ChainLinesChanged(ASender: TObject);
begin
  if Assigned(FEvents.OnChainLinesChanged) then
    FEvents.OnChainLinesChanged(ASender);

  FOriginal.Lines.OnChange(ASender);
end;

procedure TCustomTextEditor.ChainLinesChanging(ASender: TObject);
begin
  if Assigned(FEvents.OnChainLinesChanging) then
    FEvents.OnChainLinesChanging(ASender);

  FOriginal.Lines.OnChanging(ASender);
end;

procedure TCustomTextEditor.ChainLinesCleared(ASender: TObject);
begin
  if Assigned(FEvents.OnChainLinesCleared) then
    FEvents.OnChainLinesCleared(ASender);

  FOriginal.Lines.OnCleared(ASender);
end;

procedure TCustomTextEditor.ChainLinesDeleted(ASender: TObject; const AIndex: Integer; const ACount: Integer);
begin
  if Assigned(FEvents.OnChainLinesDeleted) then
    FEvents.OnChainLinesDeleted(ASender, AIndex, ACount);

  FOriginal.Lines.OnDeleted(ASender, AIndex, ACount);
end;

procedure TCustomTextEditor.ChainLinesInserted(ASender: TObject; const AIndex: Integer; const ACount: Integer);
begin
  if Assigned(FEvents.OnChainLinesInserted) then
    FEvents.OnChainLinesInserted(ASender, AIndex, ACount);

  FOriginal.Lines.OnInserted(ASender, AIndex, ACount);
end;

procedure TCustomTextEditor.ChainLinesPutted(ASender: TObject; const AIndex: Integer; const ACount: Integer);
begin
  if Assigned(FEvents.OnChainLinesPutted) then
    FEvents.OnChainLinesPutted(ASender, AIndex, ACount);

  FOriginal.Lines.OnPutted(ASender, AIndex, ACount);
end;

procedure TCustomTextEditor.ChainUndoRedoAdded(ASender: TObject);
var
  LUndoList: TTextEditorUndoList;
  LNotifyEvent: TNotifyEvent;
begin
  if ASender = FUndoList then
  begin
    LUndoList := FOriginal.UndoList;
    LNotifyEvent := FEvents.OnChainUndoAdded;
  end
  else
  begin
    LUndoList := FOriginal.RedoList;
    LNotifyEvent := FEvents.OnChainRedoAdded;
  end;

  if Assigned(LNotifyEvent) then
    LNotifyEvent(ASender);

  LUndoList.OnAddedUndo(ASender);
end;

procedure TCustomTextEditor.ChangeObjectScale(const AMultiplier: Integer; const ADivider: Integer; const AIsDpiChange: Boolean);
begin
  if (AMultiplier = ADivider) and not AIsDpiChange then
    Exit;

  FPixelsPerInch := AMultiplier;

  if Assigned(FEvents.OnChangeScale) and not FZoom.Return then
    FEvents.OnChangeScale(Self, AMultiplier, ADivider, AIsDpiChange);

  if Assigned(FFonts) then
    FFonts.ChangeScale(AMultiplier, ADivider, AIsDpiChange);

  if Assigned(FLeftMargin) then
    FLeftMargin.ChangeScale(AMultiplier, ADivider);

  if Assigned(FActiveLine) then
    FActiveLine.Indicator.ChangeScale(AMultiplier, ADivider);

  if Assigned(FScroll) then
    FScroll.Indicator.ChangeScale(AMultiplier, ADivider);

  if Assigned(FSyncEdit) then
    FSyncEdit.Activator.ChangeScale(AMultiplier, ADivider);

  if Assigned(FWordWrap) then
    FWordWrap.Indicator.ChangeScale(AMultiplier, ADivider);

  // 룰러도 사용자 줌 대상에서 제외(높이 고정 — 안의 눈금 간격은 CharWidth 변화로 자동 반영).
  if Assigned(FRuler) and not FZoom.InProgress then
    FRuler.ChangeScale(AMultiplier, ADivider);

  if Assigned(FCodeFolding) then
    FCodeFolding.ChangeScale(AMultiplier, ADivider);

  if Assigned(FCompletionProposal) then
    FCompletionProposal.ChangeScale(AMultiplier, ADivider);

  // 미니맵은 사용자 줌 대상에서 제외(개요용 — 항상 동일 크기 유지). DPI 변경 등 비-Zoom 경로에서는 스케일.
  if Assigned(FMinimap) and not FZoom.InProgress then
    FMinimap.ChangeScale(AMultiplier, ADivider);

  if Assigned(FSearch.Map) then
    FSearch.Map.ChangeScale(AMultiplier, ADivider);

  // SC: 픽셀 스크롤 — 뷰 존 높이는 더 저장하지 않으므로(줄 수 + 논리 px) 스케일할 값이 없다.
  //   대신 배치를 무효화해 줄 높이·DPI 가 바뀐 값으로 다시 계산하게 한다.
  InvalidateRowLayout;

  // 줄 간격(픽셀)도 함께 스케일 → CharHeight(폰트 스케일 반영)와 같은 디바이스 픽셀 공간을 유지.
  // 줌은 "이전 배율 리셋 → 새 배율 적용" 2단계라 baseline 을 매번 복원하므로 정수 반올림이 누적되지 않는다.
  if ADivider <> 0 then
    FLineSpacing := MulDiv(FLineSpacing, AMultiplier, ADivider);


end;

procedure TCustomTextEditor.ChangeScale(AMultiplier, ADivider: Integer; AIsDpiChange: Boolean);
begin
  if csDesigning in ComponentState then
    Exit;

  ChangeObjectScale(AMultiplier, ADivider, AIsDpiChange);

  inherited ChangeScale(AMultiplier, ADivider, AIsDpiChange);

  { 주의: 배율이 바뀌면 <b>글자 치수를 다시 잰다</b> — 글꼴 높이만 바뀌고 문자 폭·줄 높이·보이는 줄 수가
    옛 값으로 남아, 모니터를 옮겨도 화면이 따라가지 않았다(실측 2026-09-23 LumiMD). 줌(Zoom)은
    이미 끝에서 이것을 부르고 있었고 DPI 경로만 빠져 있었다. }
  if AIsDpiChange and (AMultiplier <> ADivider) then
  begin
    { 줌이 기억하는 「지금 배율」도 같은 비로 옮긴다 — 안 옮기면 다음 줌이 옛 배율에서 되돌려 글자가 튄다. }
    if FZoom.Divider <> 0 then
    begin
      FZoom.Divider := MulDiv(FZoom.Divider, AMultiplier, ADivider);
    end;

    SizeOrFontChanged(True);
    InvalidateRowLayout; // SC: 픽셀 스크롤 — 배치 무효화
    Invalidate;
  end;
end;

procedure TCustomTextEditor.CreateParams(var AParams: TCreateParams);
const
  BorderStyles: array[TBorderStyle] of DWORD = (0, WS_BORDER);
begin
  StrDispose(WindowText);
  WindowText := nil;

  inherited CreateParams(AParams);

  with AParams do
  begin
    Style := Style or BorderStyles[FBorder.Style];

    // 네이티브 D2D 스크롤바 — 비클라이언트 Win32 스크롤바를 쓰지 않으므로 스타일에서 확실히 제거.
    // (이후 ShowScrollBar/SetScrollInfo 호출이 전혀 없어 런타임에 다시 켜질 일도 없다.)
    Style := Style and not (WS_VSCROLL or WS_HSCROLL);

    if NewStyleControls and Ctl3D and (FBorder.Style = bsSingle) then
    begin
      Style := Style and not WS_BORDER;
      ExStyle := ExStyle or WS_EX_CLIENTEDGE;
    end;
  end;
end;

procedure TCustomTextEditor.CreateWnd;
begin
  inherited;

  if (eoDropFiles in FOptions) and not (csDesigning in ComponentState) then
    DragAcceptFiles(Handle, True);

  // SC: 줄 바꿈 — 창이 없어 보내지 못했거나 옛 창과 함께 버려진 알림을 새 창으로 보낸다.
  FWrapChangedPosted := False;
  NotifyWrapChanged;

  if FLeftMarginRemeasure then
  begin
    FLeftMarginRemeasure := False;
    LeftMarginChanged(Self);
    InvalidateRowLayout;
  end;
end;

procedure TCustomTextEditor.DblClick;
var
  LCursorPoint: TPoint;
  LTextLinesLeft, LTextLinesRight: Integer;
begin
  Winapi.Windows.GetCursorPos(LCursorPoint);
  LCursorPoint := ScreenToClient(LCursorPoint);

  LTextLinesLeft := FLeftMargin.GetWidth + FCodeFolding.GetWidth;
  LTextLinesRight := Width;

  if FMinimap.Align = maLeft then
    Inc(LTextLinesLeft, FMinimap.GetWidth)
  else
    Dec(LTextLinesRight, FMinimap.GetWidth);

  if FSearch.Map.Align = saLeft then
    Inc(LTextLinesLeft, FSearch.Map.GetWidth)
  else
    Dec(LTextLinesRight, FSearch.Map.GetWidth);

  if (LCursorPoint.X >= LTextLinesLeft) and (LCursorPoint.X < LTextLinesRight) then
  begin
    if FSelection.Visible and FMouse.DownInText then
      SetWordBlock(TextPosition);

    inherited;

    Include(FState.Flags, sfDblClicked);
    MouseCapture := False;
  end
  else
    inherited;
end;

procedure TCustomTextEditor.DecPaintLock;
begin
  Assert(FPaintLock > 0);
  Dec(FPaintLock);

  if FPaintLock = 0 then
  begin
    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomTextEditor.DestroyWnd;
begin
  if (eoDropFiles in FOptions) and not (csDesigning in ComponentState) then
    DragAcceptFiles(Handle, False);

  // SC: 줄 바꿈 — 이 창에 쌓인 알림은 창과 함께 버려진다. 표시를 남기면 새 창에서 다시 보내지 못한다.
  FWrapChangedPosted := False;

  inherited;
end;

procedure TCustomTextEditor.DoBlockIndent;
var
  LOldSelectionMode: TTextEditorSelectionMode;
  LOldCaretPosition: TTextEditorTextPosition;
  LStringToInsert: string;
  LTab: string;
  LBlockBeginPosition, LBlockEndPosition: TTextEditorTextPosition;
  LEndOfLine, LIndex: Integer;
  LInsertionPosition: TTextEditorTextPosition;
begin
  LOldSelectionMode := FSelection.ActiveMode;
  LOldCaretPosition := TextPosition;
  LStringToInsert := '';
  try
    if GetSelectionAvailable then
    begin
      LBlockBeginPosition := SelectionStartPosition;
      LBlockEndPosition := SelectionEndPosition;
    end
    else
    begin
      LBlockBeginPosition := LOldCaretPosition;
      LBlockEndPosition := LOldCaretPosition;
    end;

    LEndOfLine := LBlockEndPosition.Line;

    if LBlockEndPosition.Char = 1 then
      Dec(LEndOfLine);

    if toTabsToSpaces in FTabs.Options then
    begin
      LTab := StringOfChar(TCharacters.Space, FTabs.Width);
    end
    else
    begin
      LTab := TControlCharacters.Tab;
    end;

    LIndex := LBlockBeginPosition.Line;

    while LIndex < LEndOfLine do
    begin
      LStringToInsert := LStringToInsert + LTab + FLines.DefaultLineBreak;

      Inc(LIndex);
    end;

    LStringToInsert := LStringToInsert + LTab;

    FUndoList.BeginBlock(1);
    try
      FUndoList.AddChange(crSelection, LOldCaretPosition, LBlockBeginPosition, LBlockEndPosition, '',
        LOldSelectionMode);

      LInsertionPosition.Line := LBlockBeginPosition.Line;
      if FSelection.ActiveMode = smColumn then
      begin
        LInsertionPosition.Char := LBlockBeginPosition.Char;
      end
      else
      begin
        LInsertionPosition.Char := 1;
      end;

      InsertBlock(LInsertionPosition, LInsertionPosition, PChar(LStringToInsert), True);

      FUndoList.AddChange(crIndent, LOldCaretPosition, LBlockBeginPosition, LBlockEndPosition, '', smColumn);
    finally
      FUndoList.EndBlock;
    end;
  finally
    LBlockBeginPosition := GetPosition(LBlockBeginPosition.Char + LTab.Length, LBlockBeginPosition.Line);
    LBlockEndPosition := GetPosition(LBlockEndPosition.Char + LTab.Length, LBlockEndPosition.Line);
    SetTextPositionAndSelection(LBlockEndPosition, LBlockBeginPosition, LBlockEndPosition);
    FSelection.ActiveMode := LOldSelectionMode;

    if FWordWrap.Active then
      CreateLineNumbersCache(True);
  end;
end;

procedure TCustomTextEditor.DoBlockUnindent;
var
  LLine: PChar;
  LSomethingToDelete: Boolean;

  function GetDeletionLength: Integer;
  var
    LRun: PChar;
  begin
    Result := 0;

    LRun := LLine;

    if LRun[0] = TControlCharacters.Tab then
    begin
      Result := 1;
      LSomethingToDelete := True;
      Exit;
    end;

    while (LRun[0] = TCharacters.Space) and (Result < FTabs.Width) do
    begin
      Inc(Result);
      Inc(LRun);

      LSomethingToDelete := True;
    end;

    if (LRun[0] = TControlCharacters.Tab) and (Result < FTabs.Width) then
      Inc(Result);
  end;

var
  LOldSelectionMode: TTextEditorSelectionMode;
  LLength: Integer;
  LLastIndent: Integer;
  LBlockBeginPosition, LBlockEndPosition, LOldCaretPosition: TTextEditorTextPosition;
  LCaretPositionX: Integer;
  LLastLine: Integer;
  LStringToDeleteIndex: Integer;
  LStringToDelete: TTextEditorArrayOfString;
  LDeletionLength: Integer;
  LFirstIndent: Integer;
  LFullStringToDelete: string;
  LDeleteIndex: Integer;
  LLineText: string;
begin
  LOldSelectionMode := FSelection.ActiveMode;
  LLength := 0;
  LLastIndent := 0;

  if GetSelectionAvailable then
  begin
    LBlockBeginPosition := SelectionStartPosition;
    LBlockEndPosition := SelectionEndPosition;
    LOldCaretPosition := TextPosition;
    LCaretPositionX := LOldCaretPosition.Char;
    if SelectionEndPosition.Char = 1 then
    begin
      LLastLine := LBlockEndPosition.Line - 1;
    end
    else
    begin
      LLastLine := LBlockEndPosition.Line;
    end;
    LSomethingToDelete := False;
    LStringToDeleteIndex := 0;

    SetLength(LStringToDelete, LLastLine - LBlockBeginPosition.Line + 1);

    for var LIndex := LBlockBeginPosition.Line to LLastLine do
    begin
      LLine := PChar(FLines[LIndex]);

      if FSelection.ActiveMode = smColumn then
        Inc(LLine, MinIntValue([LBlockBeginPosition.Char - 1, LBlockEndPosition.Char - 1, FLines[LIndex].Length]));

      LDeletionLength := GetDeletionLength;
      LStringToDelete[LStringToDeleteIndex] := Copy(LLine, 1, LDeletionLength);

      Inc(LStringToDeleteIndex);

      if (LOldCaretPosition.Line = LIndex) and (LCaretPositionX <> 1) then
        LCaretPositionX := LCaretPositionX - LDeletionLength;
    end;

    LFirstIndent := -1;
    LFullStringToDelete := '';

    if LSomethingToDelete then
    begin
      for var LIndex := 0 to Length(LStringToDelete) - 2 do
        LFullStringToDelete := LFullStringToDelete + LStringToDelete[LIndex] + FLines.DefaultLineBreak;

      LFullStringToDelete := LFullStringToDelete + LStringToDelete[Length(LStringToDelete) - 1];
      SetTextCaretY(LBlockBeginPosition.Line);

      if FSelection.ActiveMode = smColumn then
      begin
        LDeleteIndex := Min(LBlockBeginPosition.Char, LBlockEndPosition.Char);
      end
      else
      begin
        LDeleteIndex := 1;
      end;

      LStringToDeleteIndex := 0;

      for var LIndex := LBlockBeginPosition.Line to LLastLine do
      begin
        LLength := Length(LStringToDelete[LStringToDeleteIndex]);
        Inc(LStringToDeleteIndex);

        if LFirstIndent = -1 then
          LFirstIndent := LLength;

        LLineText := FLines.TextLines[LIndex];

        Delete(LLineText, LDeleteIndex, LLength);

        FLines[LIndex] := LLineText;
      end;

      LLastIndent := LLength;

      FUndoList.BeginBlock(2);
      try
        FUndoList.AddChange(crSelection, LOldCaretPosition, LBlockBeginPosition, LBlockEndPosition, '', LOldSelectionMode);
        FUndoList.AddChange(crUnindent, LOldCaretPosition, LBlockBeginPosition, LBlockEndPosition, LFullStringToDelete, FSelection.ActiveMode);
      finally
        FUndoList.EndBlock;
      end;
    end;

    if LFirstIndent = -1 then
      LFirstIndent := 0;

    if FSelection.ActiveMode = smColumn then
      SetTextPositionAndSelection(LOldCaretPosition, LBlockBeginPosition, LBlockEndPosition)
    else
    begin
      LOldCaretPosition.Char := LCaretPositionX;
      Dec(LBlockBeginPosition.Char, LFirstIndent);
      Dec(LBlockEndPosition.Char, LLastIndent);

      SetTextPositionAndSelection(LOldCaretPosition, LBlockBeginPosition, LBlockEndPosition);
    end;

    FSelection.ActiveMode := LOldSelectionMode;
  end;

  if FWordWrap.Active then
    CreateLineNumbersCache(True);
end;

procedure TCustomTextEditor.DoChange;
begin
  FUndoList.Changed := False;
  FRedoList.Changed := False;

  // 디바운스 타이머 재시작 — 입력이 멈춘 후 DoLanguageRescan 1회 호출(자식이 분석 수행).
  if Assigned(FLanguageTimer) then
  begin
    FLanguageTimer.Enabled := False;
    FLanguageTimer.Enabled := True;
  end;

  UpdateGhostSuggestion; // 입력 즉시 고스트 갱신

  if Assigned(FEvents.OnChange) then
    FEvents.OnChange(Self);
end;

procedure TCustomTextEditor.DoCopyToClipboard(const AText: string);
var
  LHTML: string;
begin
  if AText.IsEmpty then
    Exit;

  AutoCursor;

  LHTML := '';

  if (eoAddHTMLCodeToClipboard in FOptions) and not FMultiEdit.SelectionAvailable and (SelectionStartPosition.Line <> SelectionEndPosition.Line) then
    LHTML := TextToHTML(True);

  SetClipboardText(AText, LHTML);
end;

function TCustomTextEditor.GetLastWordFromCursor: string;
var
  LTextPosition: TTextEditorTextPosition;
  LLineText: string;
begin
  Result := '';

  LTextPosition := TextPosition;
  LLineText := FLines[LTextPosition.Line];

  Dec(LTextPosition.Char);

  if LTextPosition.Char <= LLineText.Length then
  begin
    while (LTextPosition.Char > 0) and IsWordBreakChar(LLineText[LTextPosition.Char]) do
      Dec(LTextPosition.Char);

    Result := WordAtTextPosition(LTextPosition);
  end;
end;

procedure TCustomTextEditor.DoGetGestureOptions(var Gestures: TInteractiveGestures; var Options: TInteractiveGestureOptions);
begin
  inherited DoGetGestureOptions(Gestures, Options);

  if (igPan in Gestures) and ((FScroll.Bars = ssNone) or (FScroll.Bars = ssHorizontal)) then
    Gestures := Gestures - [igPan];
end;

procedure TCustomTextEditor.DoCompletionProposalExecute(var AParams: TCompletionProposalParams);
begin
  if Assigned(FEvents.OnCompletionProposalExecute) then
  begin
    FEvents.OnCompletionProposalExecute(Self, AParams);
  end;
end;

procedure TCustomTextEditor.DoCompletionProposalInserted(const AKeyword: string);
begin
  if Assigned(FEvents.OnCompletionProposalInserted) then
  begin
    FEvents.OnCompletionProposalInserted(Self, AKeyword);
  end;
end;

procedure TCustomTextEditor.DoExecuteCompletionProposal(const ATriggered: Boolean = False; const AManual: Boolean = False);
var
  LPoint: TPoint;
  LParams: TCompletionProposalParams;
begin
  LPoint := ViewPositionToPixels(ViewPosition);
  // SC: 픽셀 스크롤 — view zone(codelens) 높이는 이제 ViewPositionToPixels 가 이미 반영한다. 손 보정 삭제.

  LPoint := ClientToScreen(LPoint);

  Inc(LPoint.Y, CaretRowHeight); // [SC] 가변 행 높이

  FreeCompletionProposalPopupWindow;

  FCompletionProposalPopupWindow := TTextEditorCompletionProposalPopupWindow.Create(Self);

  with FCompletionProposalPopupWindow do
  begin
    Assign(FCompletionProposal);

    Lines := FLines;

    LParams.Options.Triggered := ATriggered;
    LParams.Options.Manual := AManual;
    LParams.Options.ParseItemsFromText := True;
    LParams.Options.AddHighlighterKeywords := True;
    LParams.Options.AddSnippets := FCompletionProposal.Snippets.Active;
    LParams.Options.ShowDescription := LParams.Options.AddSnippets and (FCompletionProposal.Snippets.Items.Count > 0);
    LParams.Options.SortByKeyword := True;
    LParams.Options.SortByDescription := False;
    LParams.Options.CodeInsight := False;
    // [SC] 호스트가 이 자리에서 거르기를 끌 수 있다 — TCompletionProposalOptions.Filtered 참조.
    LParams.Options.Filtered := cpoFiltered in FCompletionProposal.Options;
    LParams.Options.TwoLine := False;
    LParams.Options.SpaceInWord := False;
    LParams.Options.MatchAnywhere := False;
    LParams.Options.MatchWordParts := False;

    Items.Clear;

    LParams.Items := Items;
    LParams.LastWord := GetLastWordFromCursor;
    LParams.PreviousCharAtCursor := PreviousCharAtCursor;

    DoCompletionProposalExecute(LParams);

    ShowDescription := LParams.Options.ShowDescription;
    CodeInsight := LParams.Options.CodeInsight;
    // [SC] Execute 보다 먼저 세운다 — 거르기는 CurrentString 을 넣는 순간 한 번 돈다.
    Filtered := LParams.Options.Filtered;
    TwoLine := LParams.Options.TwoLine;
    SpaceInWord := LParams.Options.SpaceInWord;
    MatchAnywhere := LParams.Options.MatchAnywhere;
    MatchWordParts := LParams.Options.MatchWordParts;

    if LParams.Options.ParseItemsFromText and (cpoParseItemsFromText in FCompletionProposal.Options) then
      SplitTextIntoWords(Items, ShowDescription);

    if LParams.Options.AddHighlighterKeywords and (cpoAddHighlighterKeywords in FCompletionProposal.Options) then
      AddHighlighterKeywords(Items, ShowDescription);

    if LParams.Options.AddSnippets then
      AddSnippets(Items, ShowDescription);

    { the word being typed is no choice: the text's words had it, first in the list, and Enter took it -
      "Ret" + Ctrl+Space + Enter stayed "Ret" }
    var LTyped := GetCurrentInput;
    if LTyped <> '' then
      for var LIndex := Items.Count - 1 downto 0 do
        if Items[LIndex].Keyword = LTyped then
          Items.Delete(LIndex);

    FPosition.CompletionProposal := ViewPosition;

    if Items.Count > 0 then
    begin
      FCompletionProposal.Visible := True;
      Execute(GetCurrentInput, LPoint, LParams.Options);
    end
    else
      FreeCompletionProposalPopupWindow;
  end;
end;

procedure TCustomTextEditor.ShowCompletion;
begin
  // 사용자 명시 호출(Ctrl+Space) — Manual=True 로 최소 글자수 게이트를 우회한다.
  DoExecuteCompletionProposal(True, True);
end;

function TCustomTextEditor.IsGhostSuppressed: Boolean;
begin
  Result := False;
end;

procedure TCustomTextEditor.DoUndo;

  procedure RemoveGroupBreak;
  var
    LUndoItem: TTextEditorUndoItem;
  begin
    if FUndoList.LastChangeReason = crGroupBreak then
    begin
      LUndoItem := FUndoList.PopItem;

      LUndoItem.Free;
      FRedoList.AddGroupBreak;
    end;
  end;

var
  LChangeTrim: Boolean;
  LLastChangeBlockNumber: Integer;
  LLastChangeReason: TTextEditorChangeReason;
  LLastChangeString: string;
  LIsPasteAction: Boolean;
  LUndoItem: TTextEditorUndoItem;
  LIsKeepGoing: Boolean;
begin
  if ReadOnly then
    Exit;

  LChangeTrim := eoTrimTrailingSpaces in Options;

  if LChangeTrim then
    Exclude(FOptions, eoTrimTrailingSpaces);

  BeginUpdate;
  try
    RemoveGroupBreak;

    LLastChangeBlockNumber := FUndoList.LastChangeBlockNumber;
    LLastChangeReason := FUndoList.LastChangeReason;
    LLastChangeString := FUndoList.LastChangeString;
    LIsPasteAction := LLastChangeReason = crPaste;
    LUndoItem := FUndoList.PeekItem;

    if Assigned(LUndoItem) then
    begin
      AutoCursor;

      repeat
        UndoItem;

        LUndoItem := FUndoList.PeekItem;
        LIsKeepGoing := False;

        if Assigned(LUndoItem) then
        begin
          if uoGroupUndo in FUndo.Options then
            LIsKeepGoing := LIsPasteAction and (FUndoList.LastChangeString = LLastChangeString) or
              (LLastChangeReason = LUndoItem.ChangeReason) and (LUndoItem.ChangeBlockNumber = LLastChangeBlockNumber) or
              (LUndoItem.ChangeBlockNumber <> 0) and (LUndoItem.ChangeBlockNumber = LLastChangeBlockNumber);

          LLastChangeReason := LUndoItem.ChangeReason;
          LIsPasteAction := LLastChangeReason = crPaste;
        end;
      until not LIsKeepGoing;
    end;
  finally
    if LChangeTrim then
      Include(FOptions, eoTrimTrailingSpaces);

    EndUpdate;
  end;
end;

procedure TCustomTextEditor.DoKeyPressW(var AMessage: TWMKey);
var
  LKey: Char;
begin
  LKey := Char(AMessage.CharCode);

  if FCompletionProposal.Active and FCompletionProposal.Trigger.Active then
  begin
    if Pos(LKey, FCompletionProposal.Trigger.Chars) > 0 then
    begin
      FCompletionProposalTimer.Interval := FCompletionProposal.Trigger.Interval;
      FCompletionProposalTimer.Enabled := True;
    end
    else
      FCompletionProposalTimer.Enabled := False;
  end;

  if csNoStdEvents in ControlStyle then
    Exit;

  if Assigned(FEvents.OnKeyPressW) then
    FEvents.OnKeyPressW(Self, LKey);

  if LKey <> TControlCharacters.Null then
    KeyPressW(LKey);
end;

procedure TCustomTextEditor.DoOnCommandProcessed(ACommand: TTextEditorCommand; const AChar: Char; const AData: Pointer);

  function IsPreviousFoldTokenEndPreviousLine(const ALine: Integer): Boolean;
  var
    LIndex: Integer;
    LFoldingRange: TTextEditorCodeFoldingRange;
    LRegionItem:TTextEditorCodeFoldingRegionItem;
  begin
    Result := False;

    if Length(FCodeFoldings.RangeToLine) = 0 then
      Exit;

    LIndex := ALine;

    while (LIndex > 0) and not Assigned(FCodeFoldings.RangeToLine[LIndex]) do
    begin
      if Assigned(FCodeFoldings.RangeFromLine[LIndex]) then
        Exit(False);

      Dec(LIndex);
    end;

    LFoldingRange := FCodeFoldings.RangeToLine[LIndex];
    if Assigned(LFoldingRange) and Assigned(LFoldingRange.RegionItem) then
    begin
      LRegionItem := LFoldingRange.RegionItem;
    end
    else
    begin
      LRegionItem := nil;
    end;

    Result := Assigned(LRegionItem) and LRegionItem.TokenEndIsPreviousLine;
  end;

var
  LTextPosition: TTextEditorTextPosition;
begin
  if IsCodeFoldingVisible then
  begin
    LTextPosition := FPosition.Text;

    if ((ACommand = TKeyCommands.Char) or (ACommand = TKeyCommands.DeleteChar) or
      (ACommand = TKeyCommands.LineBreak)) and IsKeywordAtCaretPositionOrAfter(TextPosition) or
      FHighlighter.FoldTags and (ACommand = TKeyCommands.Char) and (AChar = '>') then
      FCodeFoldings.Rescan := True;
  end;

  if FMatchingPairs.Active and not FSyncEdit.Visible then
  case ACommand of
    TKeyCommands.Paste, TKeyCommands.Undo, TKeyCommands.Redo, TKeyCommands.Backspace, TKeyCommands.Tab,
      TKeyCommands.Left, TKeyCommands.Right, TKeyCommands.Up, TKeyCommands.Down, TKeyCommands.PageUp,
      TKeyCommands.PageDown, TKeyCommands.PageTop, TKeyCommands.PageBottom, TKeyCommands.EditorTop,
      TKeyCommands.EditorBottom, TKeyCommands.GoToXY, TKeyCommands.BlockIndent, TKeyCommands.BlockUnindent,
      TKeyCommands.ShiftTab, TKeyCommands.InsertLine, TKeyCommands.Char, TKeyCommands.Text, TKeyCommands.LineBreak,
      TKeyCommands.DeleteChar, TKeyCommands.DeleteWord, TKeyCommands.DeleteWordForward, TKeyCommands.DeleteWordBackward,
      TKeyCommands.DeleteBeginningOfLine, TKeyCommands.DeleteEndOfLine, TKeyCommands.DeleteLine, TKeyCommands.Clear,
      TKeyCommands.WordLeft, TKeyCommands.WordRight:
      ScanMatchingPair;
  end;

  if FCodeFolding.GuideLines.Visible then
  case ACommand of
    TKeyCommands.Cut, TKeyCommands.Paste, TKeyCommands.Undo, TKeyCommands.Redo, TKeyCommands.Backspace, TKeyCommands.DeleteChar:
      CheckIfAtMatchingKeywords;
  end;

  if Assigned(FEvents.OnCommandProcessed) then
    FEvents.OnCommandProcessed(Self, ACommand, AChar, AData);

  if IsCodeFoldingVisible then
  begin
    if FCodeFolding.TextFolding.Active then
    case ACommand of
      TKeyCommands.DeleteChar, TKeyCommands.DeleteWord, TKeyCommands.DeleteWordForward,
        TKeyCommands.DeleteWordBackward, TKeyCommands.DeleteLine, TKeyCommands.Clear, TKeyCommands.LineBreak,
        TKeyCommands.Char, TKeyCommands.Text, TKeyCommands.ImeStr, TKeyCommands.Cut, TKeyCommands.Paste,
        TKeyCommands.BlockIndent, TKeyCommands.BlockUnindent, TKeyCommands.Tab:
        FCodeFoldings.Rescan := True;
    end
    else
    if ((ACommand = TKeyCommands.Char) or (ACommand = TKeyCommands.LineBreak)) and IsPreviousFoldTokenEndPreviousLine(LTextPosition.Line) then
      FCodeFoldings.Rescan := True;
  end;
end;

procedure TCustomTextEditor.DoOnBookmarkPopup(Sender: TObject);
begin
  { 주의: Sender 는 TMenuItem 이다. VCL TMenuItem 으로 검사하면 조건이 늘 False 가 되어
    항목을 눌러도 아무 일도 일어나지 않는다(컴파일은 통과한다). }
  if Sender is TMenuItem then
    DoToggleBookmark(TMenuItem(Sender).Tag);
end;

procedure TCustomTextEditor.DoOnLeftMarginClick(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);

  { 팝업 견본에 쓸 북마크 색 — <b>거터가 실제로 그릴 때 쓰는 그 값</b>이다.
    주의: <b>예전에는 리소스 비트맵에서 가운데 픽셀을 뽑았다</b>: 96DPI BMP 스프라이트를 GDI 로
      한 칸 복사해 그리고 픽셀 하나를 읽은 뒤 버렸다. 그런데 <b>거터는 그 비트맵을 쓰지
      않는다</b> — <c>DrawShortcutText</c> 으로 단축키 캡을 그리고 색은 여기 이 값에서 온다.
      즉 「팝업과 여백을 맞추려고」 둔 장치가 정작 <b>둘을 어긋나게</b> 하고 있었다
      (팝업=옛 BMP 색, 거터=테마 색). 그리는 쪽과 같은 자리에서 뽑으면 저절로 맞는다. }
  function BookmarkGlyphColor: TColor;
  begin
    Result := TColor($00C08000);

    if FColors.MinimapBookmark <> TColors.SysNone then
    begin
      Result := FColors.MinimapBookmark;
    end;
  end;

  procedure ShowBookmarkColorsPopup;
  var
    LPopupMenu: TPopupMenu;
    LBookmarkColors: TTextEditorArrayOfString;
    LMenuItem: TMenuItem;
    LPoint: TPoint;
  begin


    LBookmarkColors := [STextEditorBookmarkYellow, STextEditorBookmarkRed, STextEditorBookmarkGreen, STextEditorBookmarkBlue, STextEditorBookmarkPurple];

    { 주의: Owner 를 주지 않고 여기서 해제한다 — Owner=Self 로 두면 여백을 누를 때마다 메뉴가
      하나씩 쌓여 에디터가 살아 있는 동안 계속 늘어난다(옛 코드의 누수). Popup 은 팝업이
      닫힐 때까지 돌아오지 않으므로(ShowBarPopup 이 ShowAt 뒤에 창을 Free 한다) 반환된
      뒤 해제하는 것이 안전하다. }
    LPopupMenu := TPopupMenu.Create(nil);
    try
      for var LIndex := 0 to Length(LBookmarkColors) - 1 do
      begin
        LMenuItem := LPopupMenu.AddItem(LBookmarkColors[LIndex], nil, '', 'bookmark');
        LMenuItem.Color := BookmarkGlyphColor;
        LMenuItem.Tag := 9 + LIndex;
        LMenuItem.OnClick := DoOnBookmarkPopup;
      end;

      LPoint := ClientToScreen(Point(X, Y));

      LPopupMenu.Popup(LPoint.X, LPoint.Y);
    finally
      LPopupMenu.Free;
    end;
  end;

var
  LSelectedRow, LLine: Integer;
  LTextPosition: TTextEditorTextPosition;
  LCodeFoldingRegion: Boolean;
  LFoldRange: TTextEditorCodeFoldingRange;
  LMark: TTextEditorMark;
begin
  LSelectedRow := GetSelectedRow(Y);
  LLine := GetViewTextLineNumber(LSelectedRow);
  LTextPosition := ViewToTextPosition(GetViewPosition(1, LSelectedRow));

  TextPosition := LTextPosition;

  if ssShift in AShift then
    SelectionEndPosition := LTextPosition
  else
  begin
    SelectionStartPosition := LTextPosition;
    SelectionEndPosition := FPosition.SelectionStart;
  end;

  if LeftMargin.Bookmarks.Visible and (X < LeftMargin.MarksPanel.Width) then
  begin
    // 거터 좌클릭이 캐럿을 안 옮기던 문제 → 클릭 줄로 캐럿 이동(가시 행 → 텍스트 줄 변환, 폴딩 반영)
    // SC: 픽셀 스크롤 — 배치를 다시 지을 수 있는 호출을 먼저 끝내고 TopLine 을 읽는다(평가 순서 미보장).
    var LRowOffset := GetRowCountFromPixel(Y);
    var LViewRow := TopLine + LRowOffset;
    if (LViewRow >= 1) and (LViewRow <= FLineNumbers.Count) then
    begin
      var LTextLine := GetViewTextLineNumber(LViewRow) - 1; // 0-base 텍스트 줄
      if (LTextLine >= 0) and (LTextLine < FLines.Count) then
      begin
        TextPosition := GetPosition(1, LTextLine); // 거터는 줄 시작으로 충분
        case AButton of
          mbLeft:
            // Ctrl+클릭 = 자동 번호 북마크 토글(실수 클릭 방지를 위해 일반 클릭은 무동작).
            // 옵션(bpoToggleBookmarkByClick)이 꺼져 있어도 Ctrl+클릭은 항상 토글한다.
            if (ssCtrl in AShift) or (bpoToggleBookmarkByClick in LeftMargin.MarksPanel.Options) then
              DoToggleBookmark
            else
            if bpoToggleMarkByClick in LeftMargin.MarksPanel.Options then
              DoToggleMark;
          mbRight:
            if bpoShowBookmarkColorsPopup in LeftMargin.MarksPanel.Options then
              ShowBookmarkColorsPopup;
        end;
        Exit; // 거터 클릭은 일반 텍스트 영역 처리 건너뜀
      end;
    end;
  end;

  LCodeFoldingRegion := (X >= FLeftMarginWidth - FGutterGap - FCodeFolding.GetWidth) and
    (X <= FLeftMarginWidth - FGutterGap);

  if IsCodeFoldingVisible and LCodeFoldingRegion and (FLines.Count > 0) then
  begin
    LFoldRange := CodeFoldingCollapsableFoldRangeForLine(LLine);

    if (cfoShowCollapseMarkAtTheEnd in FCodeFolding.Options) and not Assigned(LFoldRange) then
    begin
      LFoldRange := CodeFoldingFoldRangeForLineTo(LLine);

      if Assigned(LFoldRange) then
      begin
        LTextPosition := GetPosition(1, LFoldRange.FromLine - 1);
        SelectionStartPosition := LTextPosition;
        SelectionEndPosition := FPosition.SelectionStart;
        TextPosition := LTextPosition;
        Include(FState.Flags, sfCodeFoldingCollapseMarkClicked);
      end;
    end;

    if Assigned(LFoldRange) then
    begin
      if LFoldRange.Collapsed then
        CodeFoldingExpand(LFoldRange)
      else
        CodeFoldingCollapse(LFoldRange);

      Invalidate;
      Exit;
    end;
  end;

  if Assigned(FEvents.OnLeftMarginClick) and (LLine - 1 < FLines.Count) then
  begin
    LMark := nil;

    for var LIndex := 0 to FMarkList.Count - 1 do
    begin
      LMark := FMarkList.Items[LIndex];

      if LMark.Line = LLine - 1 then
        Break
      else
        LMark := nil;
    end;

    FEvents.OnLeftMarginClick(Self, AButton, X, Y, LLine - 1, LMark);
  end;
end;

function TCustomTextEditor.MinimapTextLineAt(const X, Y: Integer): Integer;
begin
  Result := -1;
  // 주의: FMinimapHelper 의 좌우는 크기·글꼴이 바뀔 때만 갱신되는 캐시라 막 켠 미니맵에서는 낡았다 — 새로 잰다.
  var LLeft, LRight: Integer;
  GetMinimapLeftRight(LLeft, LRight);
  if not FMinimap.Visible or (FMinimap.CharHeight <= 0) or (X <= LLeft) or (X >= LRight) or
    (Y < 0) or (Y >= ClientHeight) or (FLines.Count = 0) then
    Exit;

  var LRow := Max(1, FMinimap.TopLine + Y div FMinimap.CharHeight);
  Result := EnsureRange(ViewToTextPosition(GetViewPosition(1, LRow)).Line, 0, FLines.Count - 1);
end;

procedure TCustomTextEditor.DoOnMinimapClick(const Y: Integer);
var
  LPreviousLine: Integer;
  LNewLine: Integer;
  LStep: Integer;
begin
  FMinimap.Clicked := True;

  LPreviousLine := -1;
  LNewLine := Max(1, FMinimap.TopLine + Y div FMinimap.CharHeight);

  if (LNewLine >= TopLine) and (LNewLine <= TopLine + FLineNumbers.VisibleCount) then
  begin
    // SC: 줄 바꿈 — 행만 바꾸면 텍스트 위치(FPosition.Text)가 옛 자리에 남아 표가 바뀌거나 끌 때 캐럿이 되돌아간다.
    //   세터를 거쳐 함께 맞춘다. 꺼진 상태는 원래대로 둔다.
    if FWordWrap.Active then
    begin
      SetViewPosition(GetViewPosition(FViewPosition.Column, LNewLine));
    end
    else
    begin
      FViewPosition.Row := LNewLine;
    end;

  end
  else
  begin
    LNewLine := LNewLine - FLineNumbers.VisibleCount shr 1;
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

  FMinimapHelper.ClickOffsetY := LNewLine - TopLine;
end;

procedure TCustomTextEditor.DoOnSearchMapClick(const Y: Integer);
var
  LHeight: Double;
begin
  LHeight := ClientHeight / Max(FLines.Count, 1);

  GoToLineAndSetPosition(Round(Y / LHeight));
end;

procedure TCustomTextEditor.DoOnPaint;
begin
  if not Assigned(FEvents.OnPaint) then
  begin
    Exit;
  end;

  { 주의: <b>프레임을 여기서 연다.</b> 본문(PaintD2D)은 이미 닫혔으므로 오버레이는 <b>새 프레임</b>에
    그린다 — DC 렌더타깃은 지우지 않고 시작하므로 이미 그려진 본문 위에 얹힌다.
    주의: 글꼴을 본문과 맞춰 준다: 훅이 글자를 그릴 때 따로 정하지 않아도 본문과 같아 보여야 한다. }
  if not BeginD2DPaint then
  begin
    Exit;
  end;

  try
    D2D.SetFont(FFonts.Text.Name, FFonts.Text.Size, fsBold in FFonts.Text.Style,
      fsItalic in FFonts.Text.Style);

    FEvents.OnPaint(Self, D2D);
  finally
    D2D.EndDraw;
  end;
end;

procedure TCustomTextEditor.DoPaintLineGutter(const ALine: Integer; const ARect: TRect); //FI:O804
begin
  // 기본: 아무것도 그리지 않는다(선언부 주석).
end;

procedure TCustomTextEditor.DoPaintGutterRow(const ALine: Integer; const ARowRect: TRect; //FI:O804
  const AIsFirstRow, AIsLastRow: Boolean);
begin
  // 기본: 아무것도 그리지 않는다(선언부 주석).
end;

procedure TCustomTextEditor.DoLinesShifted(const AIndex, ACount: Integer); //FI:O804
begin
end;

procedure TCustomTextEditor.DoLineEndTextPainted(const ALine: Integer; const ARect: TRect); //FI:O804
begin
  // 기본: 아무것도 하지 않는다(선언부 주석).
end;

procedure TCustomTextEditor.DoPaintLineOverlay(const ALine: Integer; const ALayer: TTextEditorLinePaintLayer;
  const ARowRect: TRect; const AOffsets: TArray<Integer>; const AConcealed, AIsFirstRow, AIsLastRow: Boolean);
begin
  if Assigned(FEvents.OnPaintLineOverlay) then
  begin
    FEvents.OnPaintLineOverlay(Self, D2D, ALine, ALayer, ARowRect, AOffsets, AConcealed, AIsFirstRow, AIsLastRow);
  end;
end;

procedure TCustomTextEditor.DoPaintScrollBarOverview(const ABarRect, ATrack: TRect); //FI:O804
begin
  // 기본: 아무것도 그리지 않는다(선언부 주석).
end;

function TCustomTextEditor.GetSnippetMarks: TTextEditorSnippetMarks;
begin
  // 기본: 표시 없음. 호스트(앱) 서브클래스가 override 로 스니펫 placeholder 위치를 제공한다.
  Result := [];
end;

procedure TCustomTextEditor.DoOnProcessCommand(var ACommand: TTextEditorCommand; var AChar: Char; const AData: Pointer);
begin
  if ACommand < TKeyCommands.UserFirst then
  begin
    if Assigned(FEvents.OnProcessCommand) then
      FEvents.OnProcessCommand(Self, ACommand, AChar, AData);
  end
  else
  if Assigned(FEvents.OnProcessUserCommand) then
    FEvents.OnProcessUserCommand(Self, ACommand, AChar, AData);

  if Assigned(FMacroRecorder) and (FMacroRecorder.State = msRecording) then
    FMacroRecorder.AddEvent(ACommand, AChar, AData);
end;

procedure TCustomTextEditor.DoSearchStringNotFoundDialog;
begin
  MessageDialog(Format(STextEditorSearchStringNotFound, [FSearch.SearchText]), mtInformation, [mbOK], mbOK);
end;

procedure TCustomTextEditor.DoTripleClick;
begin
  SelectionStartPosition := GetPosition(1, FPosition.Text.Line);
  SelectionEndPosition := GetPosition(FLines[FPosition.Text.Line].Length + 1, FPosition.Text.Line);

  FLast.DblClick := 0;

  if Assigned(FEvents.OnCaretChanged) then
    FEvents.OnCaretChanged(Self, FPosition.Text.Char, FPosition.Text.Line, 0);
  DoCaretMoved; // 자식이 캐럿 이동 후처리(현재 문장 하이라이트 등)
end;

procedure TCustomTextEditor.DragCanceled;
begin
  FScrollHelper.Timer.Enabled := False;
  Exclude(FState.Flags, sfDragging);

  inherited;
end;

procedure TCustomTextEditor.DragOver(ASource: TObject; X, Y: Integer; AState: TDragState; var AAccept: Boolean);
begin
  inherited;

  if (ASource is TCustomTextEditor) and not ReadOnly then
  begin
    AAccept := True;

    if Dragging then
    begin
      if AState = dsDragLeave then
        TextPosition := PixelsToTextPosition(FMouse.Down.X, FMouse.Down.Y)
      else
      begin
        TextPosition := PixelsToTextPosition(X, Y);

        ComputeScroll(Point(X, Y));

        if FCaret.NonBlinking.Active then
          Invalidate
        else
          UpdateCaret;
      end;
    end
    else
      TextPosition := PixelsToTextPosition(X, Y);
  end;
end;

procedure TCustomTextEditor.FreeHintForm;
begin
  if Assigned(FCodeFoldings.HintForm) then
  with FCodeFoldings do
  begin
    HintForm.Hide;
    HintForm.ItemList.Clear;
    FreeAndNil(HintForm);
  end;

  FCodeFolding.MouseOverHint := False;
  UpdateMouseCursor;
end;

procedure TCustomTextEditor.FreeCompletionProposalPopupWindow;
var
  LCompletionProposalPopupWindow: TTextEditorCompletionProposalPopupWindow;
begin
  if Assigned(FCompletionProposalPopupWindow) then
  begin
    LCompletionProposalPopupWindow := FCompletionProposalPopupWindow;

    FCompletionProposalPopupWindow := nil; { Prevent WMKillFocus to free it again }
    LCompletionProposalPopupWindow.Free;

    FCompletionProposal.Visible := False;
  end;
end;

procedure TCustomTextEditor.HideCaret;
begin
  if (sfCaretVisible in FState.Flags) and Winapi.Windows.HideCaret(Handle) then
    Exclude(FState.Flags, sfCaretVisible);
end;

procedure TCustomTextEditor.IncPaintLock;
begin
  Inc(FPaintLock);
end;

procedure TCustomTextEditor.KeyDown(var AKey: Word; AShift: TShiftState);
var
  LShortCutKey: Word;
  LShortCutShift: TShiftState;

  function ExecuteCompletionProposal: Boolean;
  begin
    Result := False;

    var LIsShortCut := (AShift = LShortCutShift) and (AKey = LShortCutKey);

    if LIsShortCut or (AKey <> LShortCutKey) and not (ssAlt in AShift) and
      not (ssCtrl in AShift) and (cpoAutoInvoke in FCompletionProposal.Options) and Chr(AKey).IsLetter then
    begin
      // [SC] 단축키는 사용자 명시 호출 — ShowCompletion 과 같게(최소 글자수 게이트 우회).
      DoExecuteCompletionProposal(LIsShortCut, LIsShortCut);

      // [SC] 주의: 단축키의 글자는 자동 호출이 켜져 있어도 막는다 — Ctrl+Space 의 공백이 들어가면 공백이
      //   CloseChars 라 방금 연 팝업이 바로 닫힌다(LumiIss 실측 2026-10-06).
      if LIsShortCut or not (cpoAutoInvoke in FCompletionProposal.Options) then
      begin
        AKey := 0;
        Include(FState.Flags, sfIgnoreNextChar);

        Result := True;
      end;
    end;
  end;

  function ExecuteCompletionProposalSnippet: Boolean;
  var
    LSnippetItem: TTextEditorCompletionProposalSnippetItem;
  begin
    Result := False;

    for var LIndex := 0 to FCompletionProposal.Snippets.Items.Count - 1 do
    begin
      LSnippetItem := FCompletionProposal.Snippets.Item[LIndex];

      if LSnippetItem.ShortCut <> scNone then
      begin
        ShortCutToKey(LSnippetItem.ShortCut, LShortCutKey, LShortCutShift);

        if (AShift = LShortCutShift) and (AKey = LShortCutKey) then
          InsertSnippet(LSnippetItem, TextPosition);
      end;
    end;
  end;

var
  LTextPosition: TTextEditorTextPosition;
  LCursorPoint: TPoint;
  LToken: string;
  LRangeType: TTextEditorRangeType;
  LStart: Integer;
  LHighlighterAttribute: TTextEditorHighlighterAttribute;
  LData: Pointer;
  LChar: Char;
  LEditorCommand: TTextEditorCommand;
begin
  // [SC] 분할 상자를 끄는 중 Esc — 나누지 않고 그만둔다. 앱의 OnKeyDown 으로도 보내지 않는다.
  if FSplitDragActive and (AKey = VK_ESCAPE) then
  begin
    CancelSplitDrag;
    AKey := 0;

    Exit;
  end;

  inherited;

  if AKey = 0 then // 소비처 OnKeyDown 가 이미 소비
    Exit;

  // Tab → 활성 고스트 수락(자동완성)
  if (AKey = VK_TAB) and (AShift = []) and (FD2DGhostText <> '') then
  begin
    AcceptGhost;
    AKey := 0;
    Exit;
  end;

  // Esc → 활성 고스트 취소
  if (AKey = VK_ESCAPE) and (FD2DGhostText <> '') then
  begin
    ClearD2DGhostText;
    AKey := 0;
    Exit;
  end;

  { 주의: <b>글쇠 표가 이 조합을 알고 있으면 <u>표가 이긴다</u>.</b> 아래 두 갈래(Ctrl+S ·
    Ctrl+Shift+숫자)는 표보다 <b>먼저</b> 돌면서 묻지 않고 삼켰다 — 그래서 사용자가 배치를
    바꾸거나 그 글쇠를 다른 명령에 줘도 <b>여기서 가로채</b> 아무 일도 일어나지 않았다
    (키맵을 넣으며 드러났다: 비주얼 스튜디오 배치는 번호 붙은 북마크를 떼어 내는데
    Ctrl+Shift+1 이 여전히 북마크를 찍었다).
    주의: <b>표에 없는 것만</b> 아래로 내려간다 — 숫자패드와 <c>Ctrl+Shift+0</c> 이 그것이다.
    주의: 두 벌 조합의 <b>둘째 벌을 기다리는 중</b>(<c>FLast</c>)이면 무조건 표에 넘긴다. }
  var LKeyBound := FKeyCommands.IsBound(AKey, AShift) or (FLast.Key <> 0);

  // Ctrl+S → OnSave 이벤트(호스트가 파일 저장 등으로 연결)
  if not LKeyBound and (AKey = Ord('S')) and (AShift = [ssCtrl]) then
  begin
    if Assigned(FEvents.OnSave) then
      FEvents.OnSave(Self);
    AKey := 0;
    Exit;
  end;

  // Shift+Ctrl + 1..9,0 → 북마크 토글. 동일 위치 = 해제, 다른 곳 = 이동, 없으면 추가.
  // 부분집합 검사(다른 모디파이어가 같이 켜져 있어도 무관) + Alt 제외.
  //
  // 주의: <b>글쇠의 숫자와 <u>슬롯 번호</u>는 한 칸 다르다.</b> 글쇠 줄은 1…9 다음 0 이고
  //   슬롯은 0 부터다 — 그래서 <c>Ctrl+Shift+1</c> 이 슬롯 <b>0</b>, <c>Ctrl+Shift+0</c> 이
  //   슬롯 <b>9</b> 다. 예전에는 <c>AKey - Ord('0')</c> 로 <b>숫자를 그대로</b> 슬롯에 넣어,
  //   <c>Ctrl+Shift+1</c> 을 눌렀는데 거터에는 <b>2</b> 가 찍혔다(사용자 신고 2026-09-09).
  //   주의: 거터 표식과 화면의 번호는 <c>ImageIndex + 1</c> 이라 슬롯 0 이 「1」이다. 즉 어긋난
  //   것은 표시가 아니라 <b>이 매핑</b>이었다.
  //
  // 주의: <b>이 블록이 KeyCommands 표(SetBookmark1..9)를 앞지른다</b> — 여기서 Exit 하므로
  //   TranslateKeyCode 까지 가지 않는다. 두 벌이 살아 있는 것 자체가 이 결함의 씨앗이었다.
  //   그래도 남겨 두는 까닭은 이쪽만 <b>숫자패드</b>와 <c>0</c>(표에 없다)을 받기 때문이다.
  //   주의: <b>2026-09-11: 표가 아는 글쇠는 이 블록을 지나간다</b>(위 <c>LKeyBound</c>). 그러니
  //     <c>Ctrl+Shift+1..9</c> 는 이제 <b>표의 SetBookmark1..9</b> 가 처리한다 — 동작은 같다
  //     (그쪽도 「있으면 지우고 없으면 찍는」 토글이다). 여기 남는 것은 표에 없는 것뿐이다.
  if not LKeyBound and
     ([ssCtrl, ssShift] * AShift = [ssCtrl, ssShift]) and not (ssAlt in AShift) then
  begin
    var LBookmarkDigit := -1;
    case AKey of
      Ord('0')..Ord('9'): LBookmarkDigit := AKey - Ord('0');
      VK_NUMPAD0..VK_NUMPAD9: LBookmarkDigit := AKey - VK_NUMPAD0;
    end;
    if LBookmarkDigit >= 0 then
    begin
      // 1…9 → 슬롯 0…8, 0 → 슬롯 9.
      if LBookmarkDigit = 0 then
        ToggleBookmark(9)
      else
        ToggleBookmark(LBookmarkDigit - 1);
      AKey := 0;
      Exit;
    end;
  end;

  // F5 → 현재 실행 단위(자식 override)
  if (AKey = VK_F5) and (AShift = []) then
  begin
    ExecuteCurrentUnit;
    AKey := 0;
    Exit;
  end;

  // Ctrl + +/-/0 = 줌 인/아웃/리셋
  if ssCtrl in AShift then
    case AKey of
      VK_ADD, VK_OEM_PLUS:
        begin ZoomIn; AKey := 0; Exit; end;
      VK_SUBTRACT, VK_OEM_MINUS:
        begin ZoomOut; AKey := 0; Exit; end;
      Ord('0'), VK_NUMPAD0:
        begin ZoomReset; AKey := 0; Exit; end;
    end;

  if (FMaxLength > 0) and (AKey <> TControlCharacterKeys.Backspace) and not (AKey in TCharacters.Arrows) and
    (FLines.GetTextLength > FMaxLength) then
  begin
    Include(FState.Flags, sfIgnoreNextChar);
    AKey := 0;
    Exit;
  end;

  if (soALTSetsColumnMode in FSelection.Options) and (ssAlt in AShift) and not (ssCtrl in AShift) and not FState.AltDown then
  begin
    FSaveSelectionMode := FSelection.Mode;
    FSaveScrollOption := soPastEndOfLine in FScroll.Options;
    FScroll.SetOption(soPastEndOfLine, True);
    FSelection.Mode := smColumn;
    FState.AltDown := True;

    { 주의: <b>여기서 선택을 접지 않는다.</b> 예전에는 <c>SelectionStartPosition := TextPosition</c>
      이 있었는데, 그 세터는 시작과 <b>끝을 함께</b> 대입하므로(<c>SetSelectionStartPosition</c>)
      <b>Alt 를 누르는 것만으로 고른 영역이 사라졌다</b>.

      주의: <b>증상</b>(사용자 신고 2026-09-13): 여러 줄을 블록으로 잡고 <c>Alt+7</c>(글머리 기호)를
      누르면 <b>한 줄만</b> 먹었다. 툴바 단추로는 멀쩡했다 — 그쪽은 Alt 를 거치지 않기 때문이다.
      키 차례가 ①Alt 눌림 → 여기서 선택 소멸 ②'7' 눌림 → 셸이 명령 실행 → 그때는 이미
      <c>SelectionAvailable = False</c> 라 캐럿 한 줄만 대상이 된다. 마크다운 편집기의 서식
      단축키가 전부 Alt 계열이라 <b>Alt+0~9 · Alt+Q · Alt+K …</b> 가 모두 함께 앓았다.

      주의: <b>지워도 컬럼 선택은 멀쩡하다</b> — 진짜 Alt+끌기는 <c>MouseDown</c> 이 <c>TextPosition</c>
      과 <c>SelectionStartPosition</c> 을 <b>제가 다시 잡는다</b>. 이 줄은 그 자리를 미리 앞당겨
      놓던 것이라, 끌기에는 보태는 것이 없고 단축키만 망가뜨렸다. }
  end;

  if AKey = 0 then
  begin
    Include(FState.Flags, sfIgnoreNextChar);
    Exit;
  end;

  if FCaret.MultiEdit.Active and Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0) and
    (AKey in [TControlCharacterKeys.CarriageReturn, TControlCharacterKeys.Escape]) then
  begin
    FreeMultiCarets;

    Invalidate;
    Exit;
  end;

  if FSyncEdit.Active then
  begin
    if FSyncEdit.Visible and (AKey in [TControlCharacterKeys.CarriageReturn, TControlCharacterKeys.Escape]) then
    begin
      FSyncEdit.Visible := False;
      AKey := 0;
      Exit;
    end;

    if FSyncEdit.Visible and FSyncEdit.BlockSelected and (AKey = VK_TAB) and (AShift - [ssShift] = []) then
    begin
      SyncEditNext(ssShift in AShift);
      Include(FState.Flags, sfIgnoreNextChar);
      AKey := 0;
      Exit;
    end;

    ShortCutToKey(FSyncEdit.ShortCut, LShortCutKey, LShortCutShift);

    if (AShift = LShortCutShift) and (AKey = LShortCutKey) then
    begin
      FSyncEdit.Visible := not FSyncEdit.Visible;
      AKey := 0;
      Exit;
    end;
  end;

  FKeyboardHandler.ExecuteKeyDown(Self, AKey, AShift);

  { URI mouse over }
  if (ssCtrl in AShift) and not (ssAlt in AShift) and URIOpener then
  begin
    Winapi.Windows.GetCursorPos(LCursorPoint);
    LCursorPoint := ScreenToClient(LCursorPoint);
    LTextPosition := PixelsToTextPosition(LCursorPoint.X, LCursorPoint.Y);

    GetHighlighterAttributeAtRowColumn(LTextPosition, LToken, LRangeType, LStart, LHighlighterAttribute);

    FMouse.OverURI := LRangeType in [ttWebLink, ttMailtoLink];
  end;

  { Ctrl pressed while the pointer rests on a word: the link shows without a mouse move }
  if FCtrlClickLinks and (AKey = VK_CONTROL) then
  begin
    var LinkPoint: TPoint;
    Winapi.Windows.GetCursorPos(LinkPoint);
    LinkPoint := ScreenToClient(LinkPoint);
    UpdateCtrlLink(AShift, LinkPoint.X, LinkPoint.Y);
  end;

  LData := nil;
  LChar := TControlCharacters.Null;
  try
    LEditorCommand := TranslateKeyCode(AKey, AShift);

    if FSyncEdit.Visible then
    case LEditorCommand of
      TKeyCommands.Char, TKeyCommands.Backspace, TKeyCommands.Copy, TKeyCommands.Cut, TKeyCommands.Left,
        TKeyCommands.SelectionLeft, TKeyCommands.Right, TKeyCommands.SelectionRight:
        ;
      TKeyCommands.Paste:
        if Pos(TControlCharacters.CarriageReturn, GetClipboardText) <> 0 then
          LEditorCommand := TKeyCommands.None;
      TKeyCommands.LineBreak:
        FSyncEdit.Visible := False;
    else
      LEditorCommand := TKeyCommands.None;
    end;

    if LEditorCommand <> TKeyCommands.None then
    begin
      AKey := 0;
      Include(FState.Flags, sfIgnoreNextChar);
      CommandProcessor(LEditorCommand, LChar, LData);
    end
    else
      Exclude(FState.Flags, sfIgnoreNextChar);
  finally
    if Assigned(LData) then
      FreeMem(LData);
  end;

  if not ReadOnly and FCaret.MultiEdit.Active and not FMouse.OverURI and (ssCtrl in AShift) and (ssShift in AShift) and
    not (ssAlt in AShift) and (AKey in [VK_UP, VK_DOWN]) then
  begin
    AddCaret(ViewPosition);
    MoveCaretVertically(System.Math.IfThen(AKey = VK_DOWN, 1, -1), False);
    AddCaret(ViewPosition);
    Invalidate;
    Exit;
  end;

  if soALTSetsColumnMode in FSelection.Options then
    if not (ssAlt in AShift) and not (ssCtrl in AShift) and FState.AltDown then
    begin
      FSelection.Mode := FSaveSelectionMode;
      FScroll.SetOption(soPastEndOfLine, FSaveScrollOption);
      FState.AltDown := False;
    end;

  if Assigned(FCompletionProposalPopupWindow) and not FCompletionProposalPopupWindow.Visible then
    FreeCompletionProposalPopupWindow;

  if not ReadOnly and FCompletionProposal.Active and not Assigned(FCompletionProposalPopupWindow) then
  begin
    ShortCutToKey(FCompletionProposal.ShortCut, LShortCutKey, LShortCutShift);

    if ExecuteCompletionProposalSnippet then
      Exit;

    if ExecuteCompletionProposal then
      Exit;
  end;

  if IsCodeFoldingVisible and FCodeFoldings.Rescan then
    FCodeFoldings.DelayTimer.Restart;
end;

procedure TCustomTextEditor.KeyPressW(var AKey: Char);
begin
  if sfIgnoreNextChar in FState.Flags then
    Exclude(FState.Flags, sfIgnoreNextChar)
  else
  begin
    FKeyboardHandler.ExecuteKeyPress(Self, AKey);
    CommandProcessor(TKeyCommands.Char, AKey, nil);
  end;
end;

procedure TCustomTextEditor.KeyUp(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  { 주의: <b>Alt 를 놓으면 여기서 되돌린다.</b> 되돌리는 코드가 <c>KeyDown</c> 과 마우스 쪽에만
    있어서, <b>호스트가 Alt 단축키를 가로채면</b>(폼이 <c>AKey := 0</c> 으로 먹는다) 어느
    쪽에도 닿지 않아 편집기가 <c>smColumn</c> + <c>soPastEndOfLine</c> 인 채로 남았다 —
    그 다음에 고르는 것이 뜻밖에 <b>컬럼 선택</b>이 된다(사용자 신고 2026-09-13의 곁가지). }
  if soALTSetsColumnMode in FSelection.Options then
  begin
    if not (ssAlt in AShift) and FState.AltDown then
    begin
      FSelection.Mode := FSaveSelectionMode;
      FScroll.SetOption(soPastEndOfLine, FSaveScrollOption);
      FState.AltDown := False;
    end;
  end;

  if FMouse.OverURI then
    FMouse.OverURI := False;

  if AKey = VK_CONTROL then
    ClearLinkWord;

  if IsCodeFoldingVisible then
    CheckIfAtMatchingKeywords;

  FKeyboardHandler.ExecuteKeyUp(Self, AKey, AShift);

  if FMultiEdit.Position.Row <> -1 then
  begin
    FMultiEdit.Position.Row := -1;

    Invalidate;
  end;

  if IsCodeFoldingVisible and FCodeFoldings.Rescan then
    FCodeFoldings.DelayTimer.Restart;
end;

procedure TCustomTextEditor.LinesChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  Exclude(FState.Flags, sfLinesChanging);

  // [SC] 공유 버퍼 — 그림 잠금이 걸려 있으면 편집한 쪽이다(자기 EndUpdate 가 곧 다시 짓는다).
  if FChainRebuildPending and not FLines.Updating then
  begin
    FChainRebuildPending := False;

    if FPaintLock = 0 then
    begin
      FLineNumbers.ResetCache := True;
      InvalidateRowLayout;
      FScrollBarsPending := True;

      if IsCodeFoldingVisible then
      begin
        InitCodeFolding(True);
      end;

    end;

  end;

  if Visible and HandleAllocated then
  begin
    if FLeftMargin.LineNumbers.Visible and FLeftMargin.Autosize then
      FLeftMargin.AutosizeDigitCount(FLines.Count);

    UpdateScrollBars;
    Invalidate;
  end;
end;

procedure TCustomTextEditor.LinesHookChanged;
begin
  SetHorizontalScrollPosition(FScrollHelper.HorizontalPosition);
  UpdateScrollBars;
end;

procedure TCustomTextEditor.LinesCleared(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  // [SC] 원문이 통째로 바뀌었다 — 줄 숨김 범위는 옛 원문의 줄 번호다. 캐럿을 옮기기 전에 버린다(펼침 판정이 그것을 본다).
  FHiddenRanges := nil;
  FHiddenActive := nil;
  FHiddenZoneShown := nil;
  FAutoClosed := nil;
  MoveCaretToBeginning;
  ClearCodeFolding;
  ClearMatchingPair;
  FBookmarkList.Clear;
  FMarkList.Clear;
  FUndoList.Clear;
  FRedoList.Clear;
  FLineNumbers.ResetCache := True;
  SetModified(False);
end;

function CompareLines(AItem1, AItem2: Pointer): Integer;
var
  LTextPosition1, LTextPosition2: TTextEditorTextPosition;
begin
  LTextPosition1 := PTextEditorTextPosition(AItem1)^;
  LTextPosition2 := PTextEditorTextPosition(AItem2)^;

  Result := LTextPosition1.Line - LTextPosition2.Line;

  if Result = 0 then
    Result := LTextPosition1.Char - LTextPosition2.Char;
end;

{$IFDEF TEXT_EDITOR_SPELL_CHECK}
procedure TCustomTextEditor.DeleteSpellCheckItems(const AFromLine: Integer; const AToLine: Integer);
var
  LIndex: Integer;
begin
  LIndex := FSpellCheck.Items.Count - 1;

  while (LIndex >= 0) and (PTextEditorTextPosition(FSpellCheck.Items[LIndex]).Line <> AToLine) do
    Dec(LIndex);

  while (LIndex >= 0) and (PTextEditorTextPosition(FSpellCheck.Items[LIndex]).Line >= AFromLine) do
  begin
    Dispose(PTextEditorTextPosition(FSpellCheck.Items[LIndex]));
    FSpellCheck.Items.Delete(LIndex);
    Dec(LIndex);
  end;
end;

procedure TCustomTextEditor.MoveSpellCheckItems(const ALine: Integer; const ACount: Integer);
var
  LIndex: Integer;
  LPTextPosition: PTextEditorTextPosition;
begin
  LIndex := FSpellCheck.Items.Count - 1;

  while (LIndex >= 0) and (PTextEditorTextPosition(FSpellCheck.Items[LIndex]).Line >= ALine) do
  begin
    LPTextPosition := PTextEditorTextPosition(FSpellCheck.Items[LIndex]);
    LPTextPosition^.Line := LPTextPosition^.Line + ACount;
    Dec(LIndex);
  end;
end;

procedure TCustomTextEditor.UpdateSpellCheckItems(const ALine: Integer; const ACount: Integer);
begin
  if ACount = 0 then
  begin
    DeleteSpellCheckItems(ALine, ALine);
    ScanSpellCheck(ALine, ALine);
  end
  else
  if ACount > 0 then
  begin
    MoveSpellCheckItems(ALine, ACount);
    ScanSpellCheck(ALine, ALine + ACount - 1);
  end
  else
  begin
    DeleteSpellCheckItems(ALine, ALine - ACount - 1);
    MoveSpellCheckItems(ALine, ACount);
  end;

  if ACount >= 0 then
    FSpellCheck.Items.Sort(CompareLines);
end;

procedure TCustomTextEditor.ScanSpellCheck(const AFromLine: Integer; const AToLine: Integer);
var
  LCommentsFound: Boolean;
  LPWord: PChar;
  LWord: string;
  LIsWord: Boolean;
  LPTextPosition: PTextEditorTextPosition;
begin
  if FSimpleMode then
    Exit;

  LCommentsFound := FHighlighter.Comments.BlockCommentsFound or FHighlighter.Comments.LineCommentsFound;

  for var LLine := AFromLine to AToLine do
  begin
    if LLine = 0 then
      FHighlighter.ResetRange
    else
      FHighlighter.SetRange(FLines.Ranges[LLine - 1]);

    FHighlighter.SetLine(FLines.TextLines[LLine]);

    while not FHighlighter.EndOfLine do
    begin
      FHighlighter.GetToken(LWord);

      if LWord.Length > 1 then
        if LCommentsFound and (FHighlighter.TokenType in [ttBlockComment, ttLineComment, ttString]) or not LCommentsFound then
        begin
          LIsWord := True;
          LPWord := PChar(LWord);

          while LPWord^ <> TControlCharacters.Null do
          begin
            if not LPWord^.IsLetter then
            begin
              LIsWord := False;
              Break;
            end;

            Inc(LPWord);
          end;

          if LIsWord and not FSpellCheck.IsCorrectlyWritten(LWord) then
          begin
            New(LPTextPosition);
            LPTextPosition^.Line := LLine;
            LPTextPosition^.Char := FHighlighter.TokenPosition + 1;
            FSpellCheck.Items.Add(LPTextPosition);
          end;
        end;

      FHighlighter.Next;
    end;
  end;
end;

procedure TCustomTextEditor.DoSpellCheck;
var
  LTextPosition: TTextEditorTextPosition;
  LWord: string;
begin
  if not Assigned(FSpellCheck) then
    Exit;

  FSpellCheck.ClearItems;
  try
    if not (eoSpellCheck in FOptions) then
      Exit;

    ScanSpellCheck(0, FLines.Count - 1);

    if FSpellCheck.Items.Count > 0 then
    begin
      LTextPosition := PTextEditorTextPosition(FSpellCheck.Items[0])^;
      LWord := WordAtTextPosition(LTextPosition);

      TextPosition := GetPosition(LTextPosition.Char + LWord.Length, LTextPosition.Line);
    end;
  finally
    ClearMinimapBuffer;

    Invalidate;
  end;
end;
{$ENDIF}

procedure TCustomTextEditor.LinesDeleted(ASender: TObject; const AIndex: Integer; const ACount: Integer); //FI:O804 Method parameter is declared but never used
var
  LIndex: Integer;

  procedure UpdateMarks(AMarkList: TTextEditorMarkList);
  var
    LMark: TTextEditorMark;
  begin
    for var LMarkIndex := 0 to AMarkList.Count - 1 do
    begin
      LMark := AMarkList[LMarkIndex];

      if InRange(LMark.Line, LIndex, LIndex + ACount) then
        LMark.Line := LIndex
      else
      if LMark.Line > LIndex then
        LMark.Line := LMark.Line - ACount;

      LMark.Line := Min(LMark.Line, FLines.Count - 1);
    end;
  end;

begin
  LIndex := AIndex;

  // [SC] 공유 버퍼 — 캐럿 행을 옛 줄 번호 캐시로 읽어야 하므로 캐시를 건드리는 어떤 처리보다 먼저다.
  ShiftChainedPositions(AIndex, -ACount);

  if Assigned(FEvents.OnLinesDeleted) then
    FEvents.OnLinesDeleted(Self, LIndex, ACount);

  if IsCodeFoldingVisible then
    CodeFoldingLinesDeleted(LIndex + 1, ACount);

  UpdateMarks(FBookmarkList);
  UpdateMarks(FMarkList);
  ShiftHiddenRanges(AIndex, -ACount); // [SC]
  DoLinesShifted(AIndex, -ACount);

  if FLines.Updating then
  begin
    UpdateCollapsedBackup(AIndex, -ACount);
    FChainRebuildPending := IsLinesShared; // [SC]
    { the rows the line numbers cache counted are stale: the next layout (the paint's) builds them again. An update
      that ends inside an undo block (SetTextBetween) rebuilds nothing else - the paint stopped at the old count and
      the lines under an inserted XML doc comment were not drawn until a click (user 2026-12-09) }
    FLineNumbers.ResetCache := True;
    InvalidateRowLayout;
    FScrollBarsPending := True;
    Exit;
  end;

  if FHighlighter.Loaded then
    RescanHighlighterRanges;

  CreateLineNumbersCache(True);
  CodeFoldingResetCaches;
  EnsureCursorPositionVisible;
  SearchAll;

{$IFDEF TEXT_EDITOR_SPELL_CHECK}
  if eoSpellCheck in FOptions then
    UpdateSpellCheckItems(AIndex, -ACount);
{$ENDIF}

  Invalidate;
end;

procedure TCustomTextEditor.LinesInserted(ASender: TObject; const AIndex: Integer; const ACount: Integer); //FI:O804 Method parameter is declared but never used

  procedure UpdateMarks(const AMarkList: TTextEditorMarkList);
  var
    LMark: TTextEditorMark;
  begin
    for var LIndex := 0 to AMarkList.Count - 1 do
    begin
      LMark := AMarkList[LIndex];

      if LMark.Line >= AIndex then
        LMark.Line := LMark.Line + ACount;

      LMark.Line := Min(LMark.Line, FLines.Count - 1);
    end;
  end;

var
  LLastScan: Integer;
begin
  // [SC] 공유 버퍼 — 캐럿 행을 옛 줄 번호 캐시로 읽어야 하므로 캐시를 건드리는 어떤 처리보다 먼저다.
  if not FLines.Streaming then
  begin
    ShiftChainedPositions(AIndex, ACount);
  end;

  if not FLines.Streaming then
  begin
    UpdateMarks(FBookmarkList);
    UpdateMarks(FMarkList);
    ShiftHiddenRanges(AIndex, ACount); // [SC]
    DoLinesShifted(AIndex, ACount);
  end;

  if FLines.Updating then
  begin
    UpdateCollapsedBackup(AIndex, ACount);
    FChainRebuildPending := IsLinesShared; // [SC]
    { the rows the line numbers cache counted are stale: the next layout (the paint's) builds them again. An update
      that ends inside an undo block (SetTextBetween) rebuilds nothing else - the paint stopped at the old count and
      the lines under an inserted XML doc comment were not drawn until a click (user 2026-12-09) }
    FLineNumbers.ResetCache := True;
    InvalidateRowLayout;
    FScrollBarsPending := True;
    Exit;
  end;

  if not FLines.Streaming then
  begin
    if IsCodeFoldingVisible then
      UpdateFoldingRanges(AIndex + 1, ACount);

    if Assigned(FHighlighter.BeforePrepare) then
      FHighlighter.SetOption(hoExecuteBeforePrepare, True);
  end;

  if not FSimpleMode and FHighlighter.Loaded and (FLines.Count > 0) then
  begin
    LLastScan := AIndex;

    repeat
      LLastScan := ScanHighlighterRangesFrom(LLastScan);

      Inc(LLastScan);
    until LLastScan >= AIndex + ACount;
  end;

  CreateLineNumbersCache(True);
  CodeFoldingResetCaches;
  SearchAll;

{$IFDEF TEXT_EDITOR_SPELL_CHECK}
  if eoSpellCheck in FOptions then
    UpdateSpellCheckItems(AIndex, ACount);
{$ENDIF}

  Invalidate;
end;

procedure TCustomTextEditor.LinesPutted(ASender: TObject; const AIndex: Integer; const ACount: Integer); //FI:O804 Method parameter is declared but never used
var
  LIndex: Integer;
begin
  if FLines.Updating then
  begin
    FChainRebuildPending := FChainRebuildPending or IsLinesShared; // [SC]
    Exit;
  end;

  if not FSimpleMode and FHighlighter.Loaded and (FLines.Count > 0) then
  begin
    LIndex := AIndex;

    repeat
      LIndex := ScanHighlighterRangesFrom(LIndex);
      Inc(LIndex);
    until LIndex >= AIndex + ACount;
  end;

  // [SC] 가변 행 높이 — 고친 줄의 배율을 다시 묻는다(「# 」를 치면 그 자리에서 커진다). 주의: 다시 나누기보다 먼저다 —
  //   큰 줄은 폭이 달라 끊는 자리가 바뀐다. 줄 수가 낡았으면(미뤄 둔 재구축) 그때 전부 다시 묻는다.
  if Assigned(FEvents.OnLineScale) and ((Length(FLineScales) = 0) or (Length(FLineScales) = FLines.Count)) then
  begin
    var LScaleChanged := False;
    for var LLine := Max(AIndex, 0) to Min(AIndex + ACount, FLines.Count) - 1 do
    begin
      var LScale := QueryLineScale(LLine);
      if LScale = LineScale(LLine) then
      begin
        Continue;
      end;

      if Length(FLineScales) = 0 then
      begin
        SetLength(FLineScales, FLines.Count);
        for var LFill := 0 to High(FLineScales) do
        begin
          FLineScales[LFill] := 1;
        end;

      end;

      FLineScales[LLine] := LScale;
      LScaleChanged := True;
    end;

    if LScaleChanged then
    begin
      InvalidateRowLayout;
      FScrollBarsPending := True;
    end;

  end;

  // SC: 줄 바꿈 — 줄 수가 그대로인 편집은 바뀐 줄만 다시 나눈다. 꺼져 있으면 곧바로 돌아온다.
  RewrapLines(AIndex + 1, AIndex + ACount);

  if Assigned(FEvents.OnLinesPutted) then
    FEvents.OnLinesPutted(Self, AIndex, ACount);

  if Assigned(FHighlighter.BeforePrepare) then
    FHighlighter.SetOption(hoExecuteBeforePrepare, True);

{$IFDEF TEXT_EDITOR_SPELL_CHECK}
  if eoSpellCheck in FOptions then
    UpdateSpellCheckItems(AIndex, 0);
{$ENDIF}

  Invalidate;
end;

procedure TCustomTextEditor.AfterConstruction;
begin
  inherited AfterConstruction;

{$IFDEF ALPHASKINS}
  FSkinData.Loaded(False);

  if HandleAllocated then
    RefreshEditScrolls(SkinData, FScrollHelper.Wnd);
{$ENDIF}
end;

procedure TCustomTextEditor.Assign(ASource: TPersistent);
begin
  if Assigned(ASource) and (ASource is TCustomTextEditor) then
  with ASource as TCustomTextEditor do
  begin
    Self.FActiveLine.Assign(FActiveLine);
    Self.Align := Align;
    Self.AlignWithMargins := AlignWithMargins;
    Self.Anchors := Anchors;
    Self.FBorder.Assign(FBorder);
    Self.FCaret.Assign(FCaret);
    Self.FCodeFolding.Assign(FCodeFolding);
    Self.FColors.Assign(FColors);
    Self.FCompletionProposal.Assign(FCompletionProposal);
    Self.Constraints.Assign(Constraints);
    Self.Ctl3d := Ctl3d;
    Self.Cursor := Cursor;
    Self.CustomHint := CustomHint;
    Self.Enabled := Enabled;
    Self.FFonts.Assign(FFonts);
    Self.FFontStyles.Assign(FFontStyles);
    Self.FHighlightLine.Assign(FHighlightLine);
    Self.FLeftMargin.Assign(FLeftMargin);
    Self.LineSpacing := LineSpacing;
    Self.Margins.Assign(Margins);
    Self.FMatchingPairs.Assign(FMatchingPairs);
    Self.FMinimap.Assign(FMinimap);
    Self.FOptions := FOptions;
    Self.OvertypeMode := OvertypeMode;
    Self.ParentColor := ParentColor;
    Self.ParentCtl3D := ParentCtl3D;
    Self.ParentFont := ParentFont;
    Self.ParentCustomHint := ParentCustomHint;
    Self.ParentShowHint := ParentShowHint;
    Self.PopupMenu := PopupMenu;
    Self.ReadOnly := ReadOnly;
    Self.FReplace.Assign(FReplace);
    Self.FRightMargin.Assign(FRightMargin);
    Self.FRuler.Assign(FRuler);
    Self.FScroll.Assign(FScroll);
    Self.FSearch.Assign(FSearch);
    Self.FSelection.Assign(FSelection);
    Self.ShowHint := ShowHint;
    Self.FSpecialChars.Assign(FSpecialChars);
{$IFDEF TEXT_EDITOR_SPELL_CHECK}
    Self.SpellCheck := SpellCheck;
{$ENDIF}
    Self.StyleElements := StyleElements;
    Self.FSyncEdit.Assign(FSyncEdit);
    Self.FTabs.Assign(FTabs);
    Self.TabStop := TabStop;
    Self.Touch.Assign(Touch);
    Self.FUndo.Assign(FUndo);
    Self.FUnknownChars.Assign(FUnknownChars);
    Self.Visible := Visible;
    Self.WantReturns := WantReturns;
    Self.FWordWrap.Assign(FWordWrap);
  end
  else
    inherited Assign(ASource);
end;

procedure TCustomTextEditor.Loaded;
begin
  inherited Loaded;

  if not (csDesigning in ComponentState) then
    FHighlighter.LoadFromJSON;

  DoLeftMarginAutoSize;
{$IFDEF ALPHASKINS}
  FSkinData.Loaded(False);
{$ENDIF}
end;

procedure TCustomTextEditor.MarkListChange(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  Invalidate;
end;

procedure TCustomTextEditor.MouseDown(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);
var
  LSelectionAvailable: Boolean;
  LSelectedRow: Integer;
  LViewPosition: TTextEditorViewPosition;
  LTextPosition: TTextEditorTextPosition;
  LRowCount, LRow: Integer;
  LMinimapLeft, LMinimapRight: Integer;
begin
  { 주의: 이번 누름이 <b>마지막 줄 아래 빈 자리</b>에서 시작했는지를 맨 앞에서 못박는다 —
    아래 갈래들이 저마다 일찍 빠져나가므로 여기가 아니면 빠지는 길이 생긴다. }
  // SC: 픽셀 스크롤 — 판정은 IsPastEndOfFileY 한 곳(시험이 같은 함수를 묻는다)
  FMouse.DownPastEnd := (AButton = mbLeft) and not FScroll.ClickPastEndOfFile and IsPastEndOfFileY(Y);

  // [SC] 분할 상자 — 스크롤바보다 먼저(상자는 막대 끝에 붙어 있다). 캐럿·선택·앱의 OnMouseDown 으로 새지 않는다.
  if AButton = mbLeft then
  begin
    var LSplitDirection: TEditorSplitDirection;

    if SplitBoxAt(Point(X, Y), LSplitDirection) then
    begin
      FMouse.DownInText := False;

      if ssDouble in AShift then
      begin
        // 두 번 누르면 가운데에서 나눈다(워드·비주얼 스튜디오의 분할 상자와 같다).
        var LMiddle := ClientHeight div 2;

        if LSplitDirection = esdLeftRight then
        begin
          LMiddle := ClientWidth div 2;
        end;

        if Assigned(FOnSplitBoxDrop) and IsSplitPositionValid(LSplitDirection, LMiddle) then
        begin
          FOnSplitBoxDrop(Self, LSplitDirection, LMiddle);
        end;

        Exit;
      end;

      FSplitDragActive := True;
      FSplitDragDirection := LSplitDirection;
      FSplitDragPosition := Y;

      if LSplitDirection = esdLeftRight then
      begin
        FSplitDragPosition := X;
      end;

      // 주의: 캡처를 다시 걸지 않는다 — csCaptureMouse 로 VCL 이 이미 걸었고, 다시 걸면 풀었다 거는 사이의
      //   WM_CAPTURECHANGED 가 방금 시작한 끌기를 끝낸다.
      Invalidate;

      Exit;
    end;

  end;

  // 네이티브 스크롤바 — 텍스트/선택/IME 처리보다 먼저 가로챈다(캐럿 이동·조합 커밋 금지).
  // 구 비클라이언트 바 시절에도 NC 클릭은 MouseDown 에 도달하지 않았으므로 동일 의미.
  var LVBarRect := GetVScrollBarRect;
  var LHBarRect := GetHScrollBarRect;

  // auto-hide 로 숨겨진 바는 클릭을 가로채지 않는다(오버레이 영역은 실제 텍스트) — rect 는 Needed 기준이라
  // 항상 non-empty 이므로, 실제로 그려지는(Visible) 경우에만 스크롤바 클릭으로 처리한다.
  var LVBarHit := FScrollHelper.VerticalVisible and PtInRect(GetVScrollBarHitRect, Point(X, Y));
  var LHBarHit := FScrollHelper.HorizontalVisible and PtInRect(GetHScrollBarHitRect, Point(X, Y));

  if LVBarHit or LHBarHit then
  begin
    if CanFocus then
      SetFocus;

    FMouse.DownInText := False; // 바 더블클릭이 단어 선택(DblClick)으로 새지 않게

    if AButton = mbLeft then
    begin
      if LVBarHit then
      begin
        var LThumbRect := GetVScrollThumbRect;

        if PtInRect(LThumbRect, Point(X, Y)) then
        begin
          // 썸 드래그 시작 — 썸 내부 오프셋을 기억해 점프 없이 따라가게 한다.
          FScrollBars.VThumbDragging := True;
          FScrollBars.DragOffset := Y - LThumbRect.Top;
          FScrollHelper.IsScrolling := True;
          Invalidate;
        end
        else
        if ssShift in AShift then
        begin
          // Shift — 옛 동작(한 화면씩). TScrollController.TrackClick 과 같은 규칙이다.
          // SC: 픽셀 스크롤 — 한 화면 = 글자 영역 높이(px). TopLine 대입은 SetScrollY 가 대신한다.
          // SC: 픽셀 스크롤 — FScrollY 를 직접 읽지 않는다(무효화된 배치의 재구축이 먼저 옮길 수 있다)
          var LScrollY := ScrollY;
          if Y < LThumbRect.Top then
          begin
            ScrollY := LScrollY - GetTextAreaHeight;
          end
          else
          begin
            ScrollY := LScrollY + GetTextAreaHeight;
          end;
        end
        else
        begin
          { 주의: <b>누른 자리로 간다</b>(사용자 지시 2026-09-16) — 페이지 단위로만 움직이면 긴
            문서에서 원하는 데까지 여러 번 눌러야 한다. 같은 저장소의 <c>TScrollController</c>
            는 이미 이 규칙이었고(Shift 가 옛 동작), 편집기만 따르지 않아 <b>한 앱 안에서
            스크롤바마다 동작이 갈려</b> 있었다.
            주의: <b>썸 가운데를 잡은 것으로 친다</b> — 그러면 위치 계산을 여기서 다시 적지 않고
            <c>MouseMove</c> 의 드래그 역함수에 맡길 수 있고, 누른 채로 그대로 끌면 이어서
            스크롤된다(현대 편집기의 동작). }
          FScrollBars.VThumbDragging := True;
          FScrollBars.DragOffset := LThumbRect.Height div 2;
          FScrollHelper.IsScrolling := True;

          MouseMove(AShift, X, Y);
          Invalidate;
        end;
      end
      else
      begin
        var LThumbRect := GetHScrollThumbRect;

        if PtInRect(LThumbRect, Point(X, Y)) then
        begin
          FScrollBars.HThumbDragging := True;
          FScrollBars.DragOffset := X - LThumbRect.Left;
          FScrollHelper.IsScrolling := True;
          Invalidate;
        end
        else
        if ssShift in AShift then
        begin
          if X < LThumbRect.Left then
            SetHorizontalScrollPosition(FScrollHelper.HorizontalPosition - FScrollHelper.PageWidth)
          else
            SetHorizontalScrollPosition(FScrollHelper.HorizontalPosition + FScrollHelper.PageWidth);
        end
        else
        begin
          // 세로와 같은 규칙 — 누른 자리로 가고 그대로 끌 수 있다.
          FScrollBars.HThumbDragging := True;
          FScrollBars.DragOffset := LThumbRect.Width div 2;
          FScrollHelper.IsScrolling := True;

          MouseMove(AShift, X, Y);
          Invalidate;
        end;
      end;
    end;

    // inherited 금지 — 캐럿 이동/선택 시작/우클릭 메뉴 좌표 갱신을 모두 차단한다.
    // (csCaptureMouse 가 ControlStyle 기본값에 있어 버튼다운 시 마우스 캡처는 VCL 이 자동 처리.)
    Exit;
  end;

  // 조합 중 클릭 — 먼저 조합을 확정(제자리 커밋)한 뒤 클릭으로 캐럿 이동. 조합 잔상/캐럿 위치 어긋남 방지.
  if FImeComposing then
    CompleteImeComposition;

  // [SC] 줄 숨김 범위의 그림 클릭 = 펼치고 그 자리로. 주의: 아래 갈래로 넘기면 칸이 붙은 다음 줄로 캐럿이 가고,
  //   펼쳐진 뒤의 좌표로 선택을 시작해 엉뚱한 줄이 잡힌다.
  if (AButton = mbLeft) and (AShift * [ssShift, ssCtrl, ssAlt] = []) and (Length(FHiddenRanges) > 0) and
    FHiddenRangeReveal then
  begin
    var LHiddenIndex: Integer;
    var LHiddenRect: TRect;
    if HiddenRangeAtPixel(X, Y, LHiddenIndex, LHiddenRect) then
    begin
      if CanFocus then
        SetFocus;

      var LHiddenTarget := GetPosition(1, FHiddenRanges[LHiddenIndex].FromLine);
      if Assigned(FHiddenRanges[LHiddenIndex].HitTest) then
      begin
        var LHit := FHiddenRanges[LHiddenIndex].HitTest(LHiddenRect, Point(X, Y));
        LHiddenTarget.Line := EnsureRange(FHiddenRanges[LHiddenIndex].FromLine + LHit.Y,
          FHiddenRanges[LHiddenIndex].FromLine, FHiddenRanges[LHiddenIndex].ToLine);
        LHiddenTarget.Char := EnsureRange(LHit.X, 1, FLines.StringLength(LHiddenTarget.Line) + 1);
      end;

      ClearSelection;
      SetCaretTextPosition(LHiddenTarget, False);
      SelectionStartPosition := LHiddenTarget;
      Invalidate;
      Exit;
    end;

  end;

  // 코드렌즈 인라인 액션 버튼(Monaco 스타일) 클릭 — D2D 렌더 시 저장된 Bounds 로 히트테스트.
  if AButton = mbLeft then
    for var LZi := 0 to High(FViewZones) do
      for var LAi := 0 to High(FViewZones[LZi].Actions) do
        if FViewZones[LZi].Actions[LAi].Bounds.Contains(Point(X, Y)) then
        begin
          if Assigned(FViewZones[LZi].Actions[LAi].OnClick) then
            FViewZones[LZi].Actions[LAi].OnClick();
          Exit;
        end;

  LSelectionAvailable := GetSelectionAvailable;
  LSelectedRow := GetSelectedRow(Y);

  if AButton = mbLeft then
  begin
    FMouse.Down.X := X;

    if not FRuler.Visible or IsRulerVisible and (Y > FRuler.Height) then
      FMouse.Down.Y := Y;

    if FMinimap.Visible then
      ClearMinimapBuffer;

    if not ReadOnly and FCaret.MultiEdit.Active and not FMouse.OverURI then
    begin
      { 주의: <b>캐럿 추가는 Ctrl+Shift+클릭이다</b>(2026-09-07 변경, 예전에는 Ctrl+클릭).
        <c>Ctrl+클릭</c> 은 IDE 세계에서 <b>선언으로 가기</b>가 굳어진 자리다(비주얼 스튜디오·
        VS Code·델파이). 그 자리를 편집기가 쥐고 있으면 호스트가 그 뜻으로 쓸 수 없었다 —
        가로채려 해도 편집기가 먼저 캐럿을 하나 더 얹었고, 게다가 이 경로는 <c>ReadOnly</c>
        에서 통째로 건너뛰므로 <b>읽기 전용일 때만 되는 것처럼</b> 보였다.
        주의: 칸 범위로 여러 개를 한 번에 얹던 <c>Ctrl+Shift</c> 는 <c>Ctrl+Shift+Alt</c> 로 옮겼다 —
        같은 무리에 두되 드문 쪽에 보조키를 하나 더 준다. }
      if AShift * [ssCtrl, ssShift] = [ssCtrl, ssShift] then
      begin
        LViewPosition := PixelsToViewPosition(X, Y);

        if ssAlt in AShift then
          AddMultipleCarets(LViewPosition)
        else
        begin
          if not Assigned(FMultiEdit.Carets) then
            AddCaret(TextToViewPosition(TextPosition));

          AddCaret(LViewPosition);
        end;

        Invalidate;
        Exit;
      end
      else
        FreeMultiCarets;
    end;
  end;

  if FSearch.Map.Visible then
    if (FSearch.Map.Align = saRight) and (X > Width - FSearch.Map.GetWidth) or (FSearch.Map.Align = saLeft) and (X <= FSearch.Map.GetWidth) then
    begin
      DoOnSearchMapClick(Y);
      Exit;
    end;

  if not ReadOnly and FSyncEdit.Active and FSyncEdit.Activator.Visible and not FSyncEdit.Visible and LSelectionAvailable then
  begin
    LViewPosition := TextToViewPosition(SelectionEndPosition);

    if X < LeftMargin.MarksPanel.Width then
    begin
      LRowCount := GetRowCountFromPixel(Y);
      LRow := LViewPosition.Row - TopLine;

      if (LRowCount <= LRow) and (LRowCount > LRow - 1) then
      begin
        FSyncEdit.Visible := True;
        Exit;
      end;
    end;
  end;

  // SC: 줄 바꿈 — 행 끝 너머를 누르면 캐럿은 그 행 끝(행 끝 쪽)에 선다.
  var LHitAtRowEnd := False;
  if not FSimpleMode and not ReadOnly and FSyncEdit.Active or (X + 4 > FLeftMarginWidth) and ((AButton = mbLeft) or (AButton = mbRight)) then
    LTextPosition := PixelsToTextPosition(X, Y, LHitAtRowEnd);

  if not FSimpleMode and not ReadOnly and FSyncEdit.Active then
  begin
    if FSyncEdit.BlockSelected and not FSyncEdit.IsTextPositionInBlock(LTextPosition) then
      FSyncEdit.Visible := False;

    if FSyncEdit.Visible then
      if FSyncEdit.IsTextPositionInEdit(LTextPosition) then
      begin
        TextPosition := LTextPosition;
        SelectionStartPosition := TextPosition;
        Exit;
      end
      else if SyncEditClick(LTextPosition) then
        Exit
      else
        FSyncEdit.Visible := False;
  end;

  if FMinimap.Visible and not FScroll.Dragging then
  begin
    // 닫기 버튼[×] 우선 처리 — 영역 안이면 미니맵 숨김
    if (AButton = mbLeft) and not FD2DMinimapCloseRect.IsEmpty and
      FD2DMinimapCloseRect.Contains(Point(X, Y)) then
    begin
      FMinimap.Visible := False;
      FD2DMinimapCloseRect := TRect.Empty;
      Invalidate;
      if Assigned(FEvents.OnMinimapClose) then
        FEvents.OnMinimapClose(Self);
      Exit;
    end;

    GetMinimapLeftRight(LMinimapLeft, LMinimapRight);

    if InRange(X, LMinimapLeft, LMinimapRight) then
    begin
      DoOnMinimapClick(Y);

      Invalidate;
      Exit;
    end;
  end;

  inherited MouseDown(AButton, AShift, X, Y);

  if FRightMargin.Visible and (rmoMouseMove in FRightMargin.Options) then
    if (AButton = mbLeft) and (Abs(FRightMargin.Position * FPaintHelper.CharWidth + FLeftMarginWidth - X - FScrollHelper.HorizontalPosition) < 3) then
    begin
      FRightMargin.Moving := True;
      FRightMarginMovePosition := FRightMargin.Position * FPaintHelper.CharWidth + FLeftMarginWidth;

      Exit;
    end;

  if IsCodeFoldingVisible and (AButton = mbLeft) and FCodeFolding.Hint.Indicator.Visible and (cfoExpandByHintClick in FCodeFolding.Options) and (FLines.Count > 0) then
    if DoOnCodeFoldingHintClick(Point(X, Y)) then
    begin
      Include(FState.Flags, sfCodeFoldingCollapseMarkClicked);
      FCodeFolding.MouseOverHint := False;
      UpdateMouseCursor;

      Invalidate;
      Exit;
    end;

  SetFocus;

  if X + 4 > FLeftMarginWidth then
  begin
    if not FRuler.Visible or IsRulerVisible and (Y > FRuler.Height) then
    begin
      // SC: 픽셀 스크롤 — 판정은 IsPastEndOfFileY 한 곳
      FMouse.DownInText := not IsPastEndOfFileY(Y);

      if FMouse.DownInText then
      begin
        IncPaintLock;
        try
          FKeyboardHandler.ExecuteMouseDown(Self, AButton, AShift, X, Y);

          if (AButton = mbLeft) and (ssDouble in AShift) then
          begin
            FLast.DblClick := GetTickCount;
            FLast.Row := LSelectedRow;
            Exit;
          end
          else
          if (soTripleClickRowSelect in FSelection.Options) and (AShift = [ssLeft]) and (FLast.DblClick > 0) then
          begin
            if (GetTickCount - FLast.DblClick < FDoubleClickTime) and (FLast.Row = LSelectedRow) then
            begin
              DoTripleClick;

              Invalidate;
              Exit;
            end;
            FLast.DblClick := 0;
          end;

          if AButton = mbLeft then
          begin
            if (FLast.Row > 0) and (FLast.Row <= FLines.Count) then
              DoTrimTrailingSpaces(FLast.Row - 1);

            FLast.Row := LSelectedRow;

            FUndoList.AddChange(crCaret, TextPosition, SelectionStartPosition, SelectionEndPosition, '', FSelection.ActiveMode);
            SetCaretTextPosition(LTextPosition, LHitAtRowEnd); // SC: 줄 바꿈

            MouseCapture := True;
            Exclude(FState.Flags, sfWaitForDragging);

            if LSelectionAvailable and (eoDragDropEditing in FOptions) and (X > FLeftMarginWidth) and
              (FSelection.Mode = smNormal) and IsTextPositionInSelection(LTextPosition) then
              Include(FState.Flags, sfWaitForDragging);
          end
          else
          if AButton = mbRight then
          begin
            if (coRightMouseClickMove in FCaret.Options) and
              (LSelectionAvailable and not IsTextPositionInSelection(LTextPosition) or not LSelectionAvailable) then
            begin
              Invalidate;

              FPosition.SelectionEnd := FPosition.SelectionStart;
              TextPosition := LTextPosition;
            end
            else
              Exit;
          end;

          if FState.Flags * [sfWaitForDragging, sfDblClicked] = [] then
          begin
            if ssShift in AShift then
              SetSelectionEndPosition(TextPosition)
            else
            begin
              if soALTSetsColumnMode in FSelection.Options then
                if not (ssAlt in AShift) and not (ssCtrl in AShift) and FState.AltDown then
                begin
                  FSelection.Mode := FSaveSelectionMode;
                  FScroll.SetOption(soPastEndOfLine, FSaveScrollOption);
                  FState.AltDown := False;
                end;

              SetCaretTextPosition(LTextPosition, LHitAtRowEnd); // SC: 줄 바꿈
              SelectionStartPosition := LTextPosition;

              if LSelectionAvailable then
                SelectionEndPosition := LTextPosition;
            end;
          end;
        finally
          DecPaintLock;
        end;
      end
      else
      { 주의: 마지막 줄 <b>아래 빈 자리</b>를 누른 것이다. 호스트가 그 자리를 여백으로 두었으면
        (<c>Scroll.ClickPastEndOfFile = False</c>) 가만히 있는다 — 까닭은 그 프로퍼티에 적었다.
        주의: <b>포커스는 이미 잡았다</b>(위 <c>SetFocus</c>) — 눌러도 아무 일 없는 것처럼 보이되
          누른 편집기로 입력이 가는 것은 그대로다. }
      if FScroll.ClickPastEndOfFile then
      begin
        LTextPosition := GetPosition(FLines[LTextPosition.Line].Length + 1, FLines.Count - 1);
        TextPosition := LTextPosition;
        SelectionStartPosition := LTextPosition;
        SelectionEndPosition := LTextPosition;
      end;
    end
    else
    if IsRulerVisible and (Y <= FRuler.Height) then
    begin
      LTextPosition.Line := FPosition.Text.Line;
      TextPosition := LTextPosition;

      FRulerMovePosition := -1;
      FRuler.Moving := roShowGuideLine in FRuler.Options;

      ShowRulerLegerLine(X, Y);
      Exit;
    end;
  end;

  if soWheelClickMove in FScroll.Options then
    if (AButton = mbMiddle) and not FMouse.IsScrolling then
    begin
      FMouse.IsScrolling := True;
      FMouse.ScrollingPoint := Point(X, Y);

      Invalidate;
      Exit;
    end
    else
    if FMouse.IsScrolling then
    begin
      FMouse.IsScrolling := False;

      Invalidate;
      Exit;
    end;

  if (X + 4 < FLeftMarginWidth) and (not FRuler.Visible or IsRulerVisible and (Y > FRuler.Height)) then
    DoOnLeftMarginClick(AButton, AShift, X, Y);

  if FMatchingPairs.Active then
    ScanMatchingPair;
end;

function TCustomTextEditor.ShortCutPressed: Boolean;
var
  LKeyCommand: TTextEditorKeyCommand;
begin
  Result := False;

  for var LIndex := 0 to FKeyCommands.Count - 1 do
  begin
    LKeyCommand := FKeyCommands[LIndex];

    if (LKeyCommand.ShiftState = [ssCtrl, ssShift]) or (LKeyCommand.ShiftState = [ssCtrl]) then
      if GetKeyState(LKeyCommand.Key) < 0 then
        Exit(True);
  end;
end;

procedure TCustomTextEditor.ShowRulerLegerLine(const X, Y: Integer);
var
  LTextPosition: TTextEditorTextPosition;
  LHintWindow: TCustomHintWindow;
  LPositionText: string;
  LRect: TRect;
  LPoint: TPoint;
begin
  LTextPosition := PixelsToTextPosition(X, Y);

  FRulerMovePosition := FLeftMarginWidth + (LTextPosition.Char - 1) * FPaintHelper.CharWidth - FScrollHelper.HorizontalPosition;

  LHintWindow := GetHintWindow;
  LPositionText := Format(STextEditorRightMarginPosition, [LTextPosition.Char - 1]);
  LRect := LHintWindow.CalcHintRect(200, LPositionText, nil);
  LPoint := ClientToScreen(Point(ClientRect.Right - LRect.Right - 4, FRuler.Height + 4));

  OffsetRect(LRect, LPoint.X, LPoint.Y);
  LHintWindow.ActivateHint(LRect, LPositionText);
  LHintWindow.Invalidate;

  Invalidate;
end;

procedure TCustomTextEditor.ShowMovingHint;
var
  LHintWindow: TCustomHintWindow;
  LPositionText: string;
  LRect: TRect;
  LPoint: TPoint;
begin
  LHintWindow := GetHintWindow;
  LPositionText := Format(STextEditorRightMarginPosition, [(FRightMarginMovePosition - FLeftMarginWidth + FScrollHelper.HorizontalPosition) div FPaintHelper.CharWidth]);
  LRect := LHintWindow.CalcHintRect(200, LPositionText, nil);
  LPoint := ClientToScreen(Point(ClientRect.Right - LRect.Right - 4, 4));

  OffsetRect(LRect, LPoint.X, LPoint.Y);
  LHintWindow.ActivateHint(LRect, LPositionText);
  LHintWindow.Invalidate;
end;

procedure TCustomTextEditor.ShowCodeFoldingHint(const X, Y: Integer);
var
  LLine: Integer;
  LFoldRange: TTextEditorCodeFoldingRange;
  LPoint: TPoint;
  LRect: TRect;
begin
  LLine := GetViewTextLineNumber(GetSelectedRow(Y));
  LFoldRange := CodeFoldingCollapsableFoldRangeForLine(LLine);

  if Assigned(LFoldRange) and LFoldRange.Collapsed and not LFoldRange.ParentCollapsed then
  begin
    LPoint := Point(X, Y);
    LRect := LFoldRange.CollapseMarkRect;

    OffsetRect(LRect, -FLeftMarginWidth, 0);

    if LRect.Right > FLeftMarginWidth then
    begin
      FCodeFolding.MouseOverHint := False;

      if PtInRect(LRect, LPoint) then
      begin
        FCodeFolding.MouseOverHint := True;

        if not Assigned(FCodeFoldings.HintForm) then
        begin
          FCodeFoldings.HintForm := TTextEditorCodeFoldingHintForm.Create(Self);

          with FCodeFoldings.HintForm do
          begin
            BackgroundColor := FColors.CodeFoldingHintBackground;
            BorderColor := FColors.CodeFoldingHintBorder;
            Font.Assign(FFonts.CodeFoldingHint);
          end;

          LLine := LFoldRange.ToLine - LFoldRange.FromLine - 1;

          if LLine > FCodeFolding.Hint.RowCount then
            LLine := FCodeFolding.Hint.RowCount;

          for var LIndex := LFoldRange.FromLine - 1 to LFoldRange.FromLine + LLine do
            FCodeFoldings.HintForm.ItemList.Add(FLines.ExpandedStrings[LIndex]);

          if LLine = FCodeFolding.Hint.RowCount then
            FCodeFoldings.HintForm.ItemList.Add(TCharacters.ThreeDots);

          LPoint.X := FLeftMarginWidth;
          LPoint.Y := LRect.Bottom + 2;
          LPoint := ClientToScreen(LPoint);

          FCodeFoldings.HintForm.Execute(LPoint.X, LPoint.Y);
        end;
      end
      else
        FreeHintForm;
    end
    else
      FreeHintForm;
  end
  else
    FreeHintForm;
end;

procedure TCustomTextEditor.MouseMove(AShift: TShiftState; X, Y: Integer);
var
  LTextPosition: TTextEditorTextPosition;
  LMultiCaretPosition: TTextEditorViewPosition;
  LViewPosition: TTextEditorViewPosition;
  LRowCount, LRow: Integer;
begin
  if Dragging then
    Exit;

  SetMinimapHot(MinimapTextLineAt(X, Y) >= 0);

  // [SC] 분할 상자를 끄는 중 — 미리보기 선만 옮긴다.
  if FSplitDragActive then
  begin
    var LSplitPosition := EnsureRange(Y, 0, ClientHeight);

    if FSplitDragDirection = esdLeftRight then
    begin
      LSplitPosition := EnsureRange(X, 0, ClientWidth);
    end;

    if LSplitPosition <> FSplitDragPosition then
    begin
      FSplitDragPosition := LSplitPosition;
      Invalidate;
    end;

    Exit;
  end;

  // 네이티브 스크롤바 — 세로 썸 드래그: 포인터 위치를 TopLine 으로 역매핑(썸 기하의 역함수).
  if FScrollBars.VThumbDragging then
  begin
    { 주의: 썸이 움직일 수 있는 구간은 렌더러의 트랙이다 — 확장 단계에서는 양끝 화살표 자리가
      빠지므로, 예전처럼 바 전체에서 인셋만 뺀 사각형을 쓰면 <b>드래그가 그림과 어긋난다</b>. }
    var LInnerRect := TScrollBarRenderer.TrackRect(ScrollBarState(True));

    var LTrackRange := LInnerRect.Height - GetVScrollThumbRect.Height;

    if LTrackRange > 0 then
    begin
      // SC: 픽셀 스크롤 — 썸 위치 → ScrollY(px) 로 직접 역매핑. TopLine 은 SetScrollY 가 파생한다.
      var LMax := GetMaxScrollY;
      ScrollY := Round((Y - FScrollBars.DragOffset - LInnerRect.Top) * (LMax / LTrackRange));
      ShowVerticalScrollHint;
    end;

    Exit;
  end;

  // 가로 썸 드래그: 포인터 위치를 HorizontalPosition 으로 역매핑.
  if FScrollBars.HThumbDragging then
  begin
    var LInnerRect := TScrollBarRenderer.TrackRect(ScrollBarState(False));

    var LTrackRange := LInnerRect.Width - GetHScrollThumbRect.Width;

    if LTrackRange > 0 then
    begin
      var LMaxPosition := Max(FScrollHelper.HorizontalScrollMax - FScrollHelper.PageWidth, 0);
      SetHorizontalScrollPosition(EnsureRange(
        Round((X - FScrollBars.DragOffset - LInnerRect.Left) * (LMaxPosition / LTrackRange)), 0, LMaxPosition));
    end;

    Exit;
  end;

  // 바 위 호버 — 썸 hot 상태 및 트랙 영역 호버(auto-hide 표시 판정용) 갱신. 텍스트 호버 로직(토큰
  // 하이라이트/URI 등)은 생략한다.
  begin
    var LPoint := Point(X, Y);
    var LOverVBar := PtInRect(GetVScrollBarHitRect, LPoint);
    var LOverHBar := PtInRect(GetHScrollBarHitRect, LPoint);
    var LNewVHot := LOverVBar and PtInRect(GetVScrollThumbRect, LPoint);
    var LNewHHot := LOverHBar and PtInRect(GetHScrollThumbRect, LPoint);

    if (LNewVHot <> FScrollBars.VThumbHot) or (LNewHHot <> FScrollBars.HThumbHot) then
    begin
      FScrollBars.VThumbHot := LNewVHot;
      FScrollBars.HThumbHot := LNewHHot;
      Invalidate;
    end;

    // 포인터가 컨트롤 안에 있다 — auto-hide 라도 바를 드러낸다(위 UpdateScrollBarsVisibility 참조).
    if not FScrollBars.ControlHot then
    begin
      FScrollBars.ControlHot := True;
      UpdateScrollBarsVisibility;
    end;

    // 트랙 영역(썸 밖 포함) 호버 — <b>확장 단계</b>(굵게 + 트랙 + 화살표) 조건이다.
    if (LOverVBar <> FScrollBars.VBarAreaHot) or (LOverHBar <> FScrollBars.HBarAreaHot) then
    begin
      FScrollBars.VBarAreaHot := LOverVBar;
      FScrollBars.HBarAreaHot := LOverHBar;
      UpdateScrollBarsVisibility;

      { 주의: 다시 그려야 한다 — 이 값이 썸 두께·반경과 트랙 표시를 정한다. 예전에는 가시성만
        재계산해서, 바 위에 마우스를 올려도 <b>모양이 그대로였다</b>. }
      Invalidate;
    end;

    { 세로 바의 북마크 눈금 위 — 몇 번 북마크가 어느 줄인지 띄운다. }
    UpdateScrollBarBookmarkHint(LPoint, LOverVBar);

    if LOverVBar or LOverHBar then
      Exit;

    // [SC] 분할 상자 위 — 막대가 없어 글 위에 얹혔어도 글의 호버(낱말·링크)로 넘기지 않는다.
    var LSplitDirection: TEditorSplitDirection;

    if SplitBoxAt(LPoint, LSplitDirection) then
    begin
      Exit;
    end;

  end;

  // 코드렌즈 액션 버튼 호버 감지(강조 + 손 커서). 저장된 Bounds 사용.
  begin
    var LNewZone := -1;
    var LNewAction := -1;
    for var LZi := 0 to High(FViewZones) do
      for var LAi := 0 to High(FViewZones[LZi].Actions) do
        if FViewZones[LZi].Actions[LAi].Bounds.Contains(Point(X, Y)) then
        begin
          LNewZone := LZi;
          LNewAction := LAi;
          Break;
        end;

    if (LNewZone <> FHoverLensZone) or (LNewAction <> FHoverLensAction) then
    begin
      FHoverLensZone := LNewZone;
      FHoverLensAction := LNewAction;
      if LNewZone >= 0 then
      begin
        Cursor := crHandPoint;
      end
      else
      begin
        Cursor := TTextEditorDefaults.Cursor;
      end;
      Invalidate;
    end;

    if LNewZone >= 0 then
      Exit; // 버튼 위 — 텍스트 호버/선택 처리 생략
  end;

  if FCaret.MultiEdit.Active and Focused then
  begin
    if (AShift = [ssCtrl, ssShift]) or (AShift = [ssCtrl]) and not ShortCutPressed then
    begin
      LMultiCaretPosition := PixelsToViewPosition(X, Y);

      if not FMouse.OverURI and (meoShowGhost in FCaret.MultiEdit.Options) and (LMultiCaretPosition.Row <= FLines.Count) then
        if (FMultiEdit.Position.Row <> LMultiCaretPosition.Row) or
          (FMultiEdit.Position.Row = LMultiCaretPosition.Row) and (FMultiEdit.Position.Column <> LMultiCaretPosition.Column) then
        begin
          FMultiEdit.Position := LMultiCaretPosition;

          Invalidate;
        end;
    end;

    if Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0) then
      Exit;
  end;

  if FMouse.IsScrolling then
  begin
    ComputeScroll(Point(X, Y));
    Exit;
  end;

  if FMinimap.Visible and FMinimap.Clicked then
  begin
    if (X > FMinimapHelper.Left) and (X < FMinimapHelper.Right) then
    begin
      if FScroll.Dragging then
        DragMinimap(Y);

      if not FScroll.Dragging and (ssLeft in AShift) and MouseCapture and (Abs(FMouse.Down.Y - Y) >= FSystemMetrics.VerticalDrag) then
        FScroll.Dragging := True;
    end;

    Exit;
  end;

  if FSearch.Map.Visible then
    if (FSearch.Map.Align = saRight) and (X > Width - FSearch.Map.GetWidth) or
      (FSearch.Map.Align = saLeft) and (X <= FSearch.Map.GetWidth) then
      Exit;

  inherited MouseMove(AShift, X, Y);

  if FMouse.OverURI and not (ssCtrl in AShift) then
    FMouse.OverURI := False;

  if FCtrlClickLinks then
    UpdateCtrlLink(AShift, X, Y);

  if FRightMargin.Visible and (rmoMouseMove in FRightMargin.Options) then
  begin
    FRightMargin.MouseOver := Abs(FRightMargin.Position * FPaintHelper.CharWidth + FLeftMarginWidth - X -
      FScrollHelper.HorizontalPosition) < 3;

    if FRightMargin.Moving then
    begin
      if X > FLeftMarginWidth then
        FRightMarginMovePosition := X;

      if rmoShowMovingHint in FRightMargin.Options then
        ShowMovingHint;

      Invalidate;
      Exit;
    end;
  end;

  if FRuler.Moving and (X > FLeftMarginWidth) and (Y <= FRuler.Height) then
  begin
    ShowRulerLegerLine(X, Y);
    Exit;
  end;

  FRulerMovePosition := -1;

  if (AShift = []) and IsCodeFoldingVisible and FCodeFolding.Hint.Indicator.Visible and FCodeFolding.Hint.Visible then
    ShowCodeFoldingHint(X, Y);

  if MouseCapture then
  begin
    if sfWaitForDragging in FState.Flags then
    begin
      if (Abs(FMouse.Down.X - X) >= FSystemMetrics.HorizontalDrag) or (Abs(FMouse.Down.Y - Y) >= FSystemMetrics.VerticalDrag) then
      begin
        Exclude(FState.Flags, sfWaitForDragging);
        Include(FState.Flags, sfDragging);
        { the mouse has moved far enough here }
        BeginDrag(True);
      end;
    end
    else
    { 주의: 여백을 여백으로 두기로 한 화면(<c>Scroll.ClickPastEndOfFile = False</c>)에서는 <b>거기서
      시작한 끌기</b>도 블록을 잡지 않는다 — 누르는 것만 막고 끌기를 두면 「눌러도 아무 일
      없는데 조금 끌면 잡힌다」가 되어 더 얄궂다(사용자 신고 2026-09-14).
      주의: <b>글에서 시작해 여백으로 내려가는 끌기는 그대로 둔다</b>(<c>FMouse.DownInText</c>) —
        문서 끝까지 긁어 내리는 흔한 몸짓이고, 그때는 여백이 목적지이지 출발지가 아니다. }
    if (ssLeft in AShift) and not FMouse.DownPastEnd and
      ((X <> FLast.MouseMovePoint.X) or (Y <> FLast.MouseMovePoint.Y)) then
    begin
      if not FRuler.Visible or IsRulerVisible and (Y > FRuler.Height) then
      begin
        FLast.MouseMovePoint.X := X;
        FLast.MouseMovePoint.Y := Y;

        LViewPosition := PixelsToViewPosition(X, Y);
        LViewPosition.Row := EnsureRange(LViewPosition.Row, 1, Max(FLineNumbers.Count, 1));

        if FScrollHelper.Delta.X <> 0 then
          LViewPosition.Column := FViewPosition.Column;

        if FScrollHelper.Delta.Y <> 0 then
          LViewPosition.Row := FViewPosition.Row;

        if not (sfCodeFoldingCollapseMarkClicked in FState.Flags) then { No selection when info clicked }
        begin
          LRowCount := GetRowCountFromPixel(Y);
          LRow := LViewPosition.Row - TopLine;
          LTextPosition := ViewToTextPosition(LViewPosition);

          if LRowCount <= LRow then
          begin
            // SC: 줄 바꿈 — 끌어 선택도 클릭처럼 행 끝 너머면 그 행 끝(행 끝 쪽)에 캐럿을 둔다. 같은 글자 위치라도
            //   행이 바뀌면(다음 행 처음 ↔ 앞 행 끝) 다시 세운다.
            var LDragAtRowEnd := IsWrapRowEndView(LViewPosition);
            if not IsSamePosition(FPosition.Text, LTextPosition) or (LDragAtRowEnd <> FCaretAtRowEnd) then
            begin
              SetCaretTextPosition(LTextPosition, LDragAtRowEnd);

              if (uoGroupUndo in FUndo.Options) and UndoList.CanUndo then
                FUndoList.AddGroupBreak;
            end;

            FState.ExecutingSelectionCommand := False;

            if not IsSamePosition(FPosition.SelectionEnd, LTextPosition) then
            begin
              FState.ExecutingSelectionCommand := True;
              SelectionEndPosition := LTextPosition;
            end;
          end
          else
          if PtInRect(ClientRect, Point(X, Y)) then
          begin
            if Assigned(FLines.Items) then
            begin
              LTextPosition := GetPosition(FLines.TextLines[LTextPosition.Line].Length + 1, LTextPosition.Line);
            end
            else
            begin
              LTextPosition := GetBOFPosition;
            end;

            if not IsSamePosition(FPosition.Text, LTextPosition) then
              TextPosition := LTextPosition;

            if not IsSamePosition(FPosition.SelectionEnd, LTextPosition) then
              SelectionEndPosition := LTextPosition;
          end;
        end;

        ComputeScroll(FLast.MouseMovePoint);

        Include(FState.Flags, sfInSelection);
        Exclude(FState.Flags, sfCodeFoldingCollapseMarkClicked);

        Invalidate;
      end;
    end;
  end;

  // 호버 디텍션 — 마우스 위치의 단어 변화 시 지연 타이머 재시작
  if not (sfInSelection in FState.Flags) then
  begin
    { 주의: <b>포인터가 글자 위에 있을 때만</b> 묻는다. PixelsToTextPosition 은 캐럿을 놓으려고 줄 끝 너머·
      마지막 줄 아래·칩 띠를 <b>가장 가까운 칸으로 끌어당긴다</b> — 그 값을 그대로 쓰면 글에서 한참 떨어진
      빈 곳에서도 마지막 단어의 호버(테이블 정보 창)가 떴다(실측 2026-10-03 LumiQuery). }
    var LOnText := False;
    var LOnRow := IsPointOnTextRow(X, Y, LOnText);
    var LWord := '';
    var LHoverPos := PixelsToTextPosition(X, Y);

    if LOnText then
    begin
      LWord := WordAtTextPosition(LHoverPos);
    end;

    { 주의: <b>자리</b>로도 물어본다 — 단어가 없는 곳(줄 끝 공백·빈 줄)의 물결 밑줄은 이것만이
      잡아낸다. 그래서 글자 끝까지는 요구하지 않고 <b>그 줄 위</b>인지만 본다.
      마우스가 움직일 때마다 불리므로 파생은 싸게 답해야 한다. }
    var LHasInfo := LOnRow and HasHoverInfoAt(LHoverPos);

    if (LWord <> FHoverWord) or (LHasInfo <> FHoverHasInfo) then
    begin
      HideHoverHint;
      FHoverWord := LWord;
      FHoverHasInfo := LHasInfo;
      FHoverPoint := Point(X, Y);
      FHoverTextPosition := LHoverPos; // 자식의 컨텍스트(문장) 분석용

      if (LWord <> '') or LHasInfo then
      begin
        { 주의: 자리에 이미 있는 것(린트 표식)은 <b>기다리지 않는다</b> — 상수 주석 참조. }
        if LHasInfo then
        begin
          FHoverTimer.Interval := HOVER_DELAY_AT_HAND;
        end
        else
        begin
          FHoverTimer.Interval := FHoverDelay;
        end;

        FHoverTimer.Enabled := True;
      end;
    end
    else
    begin
      { 같은 단어 안에서 움직여도 <b>자리는 갱신한다</b> — 마커는 낱말 경계와 무관해서,
        옛 자리로 찾으면 한 낱말에 문제가 둘일 때 <b>늘 앞엣것만</b> 나온다. }
      FHoverTextPosition := LHoverPos;
    end;
  end;
end;

procedure TCustomTextEditor.MouseUp(AButton: TMouseButton; AShift: TShiftState; X, Y: Integer);
var
  LTextPosition: TTextEditorTextPosition;
  LCursorPoint: TPoint;
  LToken: string;
  LRangeType: TTextEditorRangeType;
  LStart: Integer;
  LHighlighterAttribute: TTextEditorHighlighterAttribute;
begin
  // [SC] 분할 상자 끌기 끝 — 놓은 자리가 받아들일 만하면 OnSplitBoxDrop.
  if FSplitDragActive then
  begin
    FinishSplitDrag(AButton = mbLeft);

    Exit;
  end;

  // 네이티브 스크롤바 — 썸 드래그 종료(스크롤 힌트 숨김 포함). 텍스트 클릭 후처리로 새지 않게 차단.
  if FScrollBars.VThumbDragging or FScrollBars.HThumbDragging then
  begin
    FScrollBars.VThumbDragging := False;
    FScrollBars.HThumbDragging := False;
    FScrollHelper.IsScrolling := False;

    if soShowVerticalScrollHint in FScroll.Options then
      GetHintWindow.ReleaseHandle;

    // auto-hide 면 드래그 종료 시 포커스/트랙호버가 없으면 실효 가시성이 숨김으로 바뀔 수 있다.
    UpdateScrollBarsVisibility;
    Invalidate;
    Exit;
  end;

  if FMinimap.Clicked then
  begin
    FMinimap.Clicked := False;
    Invalidate;
  end;

  FScroll.Dragging := False;

  Exclude(FState.Flags, sfInSelection);

  inherited MouseUp(AButton, AShift, X, Y);

  FKeyboardHandler.ExecuteMouseUp(Self, AButton, AShift, X, Y);

  if IsCodeFoldingVisible then
    CheckIfAtMatchingKeywords;

  if FMouse.OverURI and (AButton = mbLeft) and (X > FLeftMarginWidth) then
  begin
    Winapi.Windows.GetCursorPos(LCursorPoint);
    LCursorPoint := ScreenToClient(LCursorPoint);

    LTextPosition := PixelsToTextPosition(LCursorPoint.X, LCursorPoint.Y);

    GetHighlighterAttributeAtRowColumn(LTextPosition, LToken, LRangeType, LStart, LHighlighterAttribute);

    if Assigned(FEvents.OnLinkClick) then
      FEvents.OnLinkClick(Self, LToken)
    else
      OpenLink(LToken);

    Exit;
  end;

  if FRightMargin.Visible and FRightMargin.Moving and (rmoMouseMove in FRightMargin.Options) then
  begin
    FRightMargin.Moving := False;

    if rmoShowMovingHint in FRightMargin.Options then
      GetHintWindow.ReleaseHandle;

    FRightMargin.Position := (FRightMarginMovePosition - FLeftMarginWidth + FScrollHelper.HorizontalPosition) div FPaintHelper.CharWidth;

    if Assigned(FEvents.OnRightMarginMouseUp) then
      FEvents.OnRightMarginMouseUp(Self);

    Invalidate;
    Exit;
  end;

  if FRuler.Moving and IsRulerVisible then
  begin
    LTextPosition := PixelsToTextPosition(X, Y);

    LTextPosition.Line := FPosition.Text.Line;
    TextPosition := LTextPosition;
    GetHintWindow.ReleaseHandle;
    FRuler.Moving := False;

    Invalidate;
    Exit;
  end;

  FMouse.ScrollTimer.Enabled := False;
  FScrollHelper.Timer.Enabled := False;

  if Assigned(PopupMenu) and (AButton = mbRight) and (AShift = [ssRight]) then
    Exit;

  MouseCapture := False;

  if FState.Flags * [sfDblClicked, sfWaitForDragging] = [sfWaitForDragging] then
  begin
    // SC: 줄 바꿈 — 선택 안을 눌렀다 뗀 클릭도 MouseDown 과 같이 행 끝 쪽을 반영한다.
    var LUpAtRowEnd: Boolean;
    LTextPosition := PixelsToTextPosition(X, Y, LUpAtRowEnd);

    SetCaretTextPosition(LTextPosition, LUpAtRowEnd);

    if not (ssShift in AShift) then
      SetSelectionStartPosition(LTextPosition);

    SetSelectionEndPosition(LTextPosition);
    ClearMinimapBuffer;

    Exclude(FState.Flags, sfWaitForDragging);
  end;

  Exclude(FState.Flags, sfDblClicked);
end;

procedure TCustomTextEditor.NotifyHookedCommandHandlers(const AAfterProcessing: Boolean; var ACommand: TTextEditorCommand; var AChar: Char; const AData: Pointer);
var
  LHandled: Boolean;
begin
  LHandled := False;

  for var LIndex := 0 to GetHookedCommandHandlersCount - 1 do
    TTextEditorHookedCommandHandler(FHookedCommandHandlers[LIndex]).Event(Self, AAfterProcessing, LHandled, ACommand, AChar, AData);

  if LHandled then
    ACommand := TKeyCommands.None;
end;

function TCustomTextEditor.DoGetPrettyCommentColor(const ALineText: string; const ATokenPos: Integer;
  const ADefault: TColor; var AStyles: TFontStyles; out AApplied: Boolean): TColor;
begin
  // 기본은 no-op — 파생 클래스(TCodeEditor)가 pretty comment 를 구현한다.
  AApplied := False;
  Result := ADefault;
end;

function TCustomTextEditor.D2DCharOffsets(const ALine: string): TArray<Integer>;
begin
  // 각 문자 시작 x(픽셀, GDI 폭 모델). Result[i] = 첫 i 글자의 누적 폭.
  // GetTokenWidth 가 ASCII=셀폭, 한글=GDI 실측, 탭=탭폭을 반환 → GDI 렌더와 동일 좌표.
  // 탭 폭은 GetTokenWidth 가 (FTabs.Width - ACharsBefore mod FTabs.Width) 로 계산하므로
  // ACharsBefore 에는 raw 문자 인덱스가 아니라 expanded column(지금까지 소비한 셀 수)을 넘겨야
  // 캐럿(ViewPositionToPixels — 같은 expanded 모델)과 일치한다. raw 인덱스를 쓰면 탭이 2개 이상
  // 이거나 선행 탭이 있는 줄에서 글리프·선택이 캐럿과 어긋난다(D2D 전환 회귀 수정).
  SetLength(Result, ALine.Length + 1);
  Result[0] := 0;
  var LX := 0;
  var LCells := 0;  // expanded column(셀 누적) — 탭 스톱 계산 기준
  for var LI := 1 to ALine.Length do
  begin
    LX := LX + GetTokenWidth(ALine[LI], 1, LCells);

    if ALine[LI] = TControlCharacters.Tab then
    begin
      Inc(LCells, FTabs.Width);

      if FLines.Columns then
      begin
        Dec(LCells, LCells mod FTabs.Width);
      end;
    end
    else
    begin
      Inc(LCells, 1);
    end;

    Result[LI] := LX;
  end;
end;

function TCustomTextEditor.D2DLineOffsets(const ALine: Integer; const AText: string): TArray<Integer>;
begin
  Result := D2DCharOffsets(AText);

  var LScale := LineScale(ALine);
  if LScale = 1 then
  begin
    Exit;
  end;

  // 누적값을 반올림한다(폭을 반올림해 더하면 긴 줄 끝에서 오차가 쌓인다).
  for var LI := 1 to High(Result) do
  begin
    Result[LI] := Round(Result[LI] * LScale);
  end;
end;

// SC: 줄 바꿈
procedure TCustomTextEditor.SetCaretTextPosition(const AValue: TTextEditorTextPosition; const AAtRowEnd: Boolean);
begin
  FPosition.Text := AValue;
  // [SC] 줄 숨김 범위 — 숨긴 줄로 가면 먼저 펼친다. 숨긴 줄에는 행이 없어 뷰 위치로 바꿀 수 없다(찾기·책갈피·줄 이동).
  UpdateHiddenReveal(AValue.Line);

  SetViewPosition(TextToViewPosition(AValue, AAtRowEnd));
end;

// SC: 줄 바꿈
function TCustomTextEditor.PixelsToTextPosition(const X, Y: Integer; out AAtRowEnd: Boolean): TTextEditorTextPosition;
begin
  AAtRowEnd := False;
  Result := PixelsToTextPosition(X, Y);

  if PrepareWrapRows then
  begin
    var LViewPosition := PixelsToViewPosition(X, Y);
    LViewPosition.Row := EnsureRange(LViewPosition.Row, 1, Max(FLineNumbers.Count, 1));
    AAtRowEnd := IsWrapRowEndView(LViewPosition);
  end;

end;

// SC: 줄 바꿈 — 미뤄 둔 재구축을 먼저 끝내고, 표가 지금 글과 맞을 때만 True(아니면 옛 길로 물러선다).
//   주의: 옛 변환은 GetViewLineNumber·GetViewTextLineNumber 를 거치며 그 재구축을 저절로 불렀다(캐시 끝 너머 줄이면
//   강제 재구축). 표를 바로 읽으면서 그것을 빼먹으면 실행 취소 뒤 낡은 표로 행을 센다.
function TCustomTextEditor.PrepareWrapRows: Boolean;
begin
  // [SC] WrapConcealed — 줄을 재는 도중(감춤 훅 안)에는 표를 다시 짓지 않는다(GetTextPosition 참조).
  if FWrapConcealQuery > 0 then
  begin
    Exit(False);
  end;

  if not FWordWrap.Active or FSimpleMode then
  begin
    // 숨은 편집기에서 끈 뒤 미뤄 둔 재구축 — 뷰 위치를 읽기 전에 끝내야 캐럿이 꺼진 좌표로 다시 선다.
    if FWrapCaretResyncPending then
    begin
      CreateLineNumbersCache;
    end;

    Exit(False);
  end;

  if FWrapRows.LineCount <> FLines.Count then
  begin
    CreateLineNumbersCache(True);
  end
  else
  begin
    CreateLineNumbersCache;
  end;

  Result := (FWrapRows.RowCount > 0) and (FWrapRows.LineCount = FLines.Count);
end;

// SC: 줄 바꿈 — 줄 처음부터 AChars 글자가 차지하는 뷰 칸(탭 펼침, WrapLine 의 ViewLength 와 같은 규칙).
//   줄 끝 너머는 한 글자 한 칸.
function TCustomTextEditor.WrapViewCells(const AText: string; const AChars: Integer): Integer;
begin
  Result := 0;
  for var LChar := 1 to AChars do
  begin
    if (LChar <= AText.Length) and (AText[LChar] = TControlCharacters.Tab) then
    begin
      Inc(Result, GetTokenCharCount(TControlCharacters.Tab, Result));
    end
    else
    begin
      Inc(Result);
    end;

  end;
end;

// SC: 줄 바꿈 — 행 안 뷰 열(1 기반)을 줄 안 글자(0 기반)로. 행 구간 밖으로는 나가지 않는다 — 행 끝 너머 열은
//   그 행 끝(경계)에 붙는다. 탭 칸 가운데는 탭 뒤로 올린다(줄 바꿈이 꺼졌을 때의 ViewToTextPosition 과 같다).
function TCustomTextEditor.WrapColumnToChar(const ARow: TWrapRow; const AText: string;
  const AColumn: Integer): Integer;
begin
  var LEnd := Min(ARow.Start + ARow.Length, AText.Length);
  if ARow.WrapIndex >= FWrapRows.RowCountOf(ARow.Line) - 1 then
  begin
    LEnd := AText.Length;
  end;

  var LCells := WrapViewCells(AText, ARow.Start);
  var LTarget := LCells + Max(AColumn, 1) - 1;
  Result := Min(ARow.Start, LEnd);
  while (Result < LEnd) and (LCells < LTarget) do
  begin
    if AText[Result + 1] = TControlCharacters.Tab then
    begin
      Inc(LCells, GetTokenCharCount(TControlCharacters.Tab, LCells));
    end
    else
    begin
      Inc(LCells);
    end;

    Inc(Result);
  end;

  while (Result < LEnd) and (IsCombiningCharacter(@AText[Result + 1]) or AText[Result + 1].IsLowSurrogate) do
  begin
    Inc(Result);
  end;

end;

// SC: 줄 바꿈 — 그리기(PaintD2D)와 같은 오프셋: 기본 글꼴 셀그리드에 conceal 을 반영한다. 캐럿·히트 테스트가
//   이것을 써야 글리프와 같은 자리에 선다.
function TCustomTextEditor.WrapLineOffsets(const ALine: Integer): TArray<Integer>;
begin
  var LText := FLines[ALine];
  FPaintHelper.SetStyle([]);
  BeginConceal(ALine, LText);
  try
    Result := D2DLineOffsets(ALine, LText);
  finally
    EndConceal;
  end;
end;

// SC: 줄 바꿈 — 표에 행이 있는 줄인가(접혀 숨은 줄은 행이 없다). 표가 글과 맞는지는 부르는 쪽이 본다.
function TCustomTextEditor.IsWrapTextPosition(const ATextPosition: TTextEditorTextPosition): Boolean;
begin
  Result := (ATextPosition.Line >= 0) and (ATextPosition.Line < FLines.Count) and
    (ATextPosition.Line < FWrapRows.LineCount) and (FWrapRows.RowCountOf(ATextPosition.Line) > 0);
end;

// SC: 줄 바꿈 — 표만 읽는 텍스트 → 뷰 변환(재구축을 부르지 않는다 — 재구축 끝의 ResyncWrapCaret 이 쓴다).
function TCustomTextEditor.WrapTextToView(const ATextPosition: TTextEditorTextPosition;
  const APreferRowEnd: Boolean): TTextEditorViewPosition;
begin
  var LText := FLines[ATextPosition.Line];
  var LCharIndex := Max(ATextPosition.Char - 1, 0);
  var LRowIndex := FWrapRows.RowOf(ATextPosition.Line, LCharIndex, APreferRowEnd);
  var LRow := FWrapRows.Row(LRowIndex);
  Result.Row := LRowIndex + 1;
  Result.Column := WrapViewCells(LText, LCharIndex) - WrapViewCells(LText, LRow.Start) + 1;
end;

// SC: 줄 바꿈 — 행 구간 표가 바뀌면(재구축·바뀐 줄 다시 나누기) 캐럿 뷰 위치를 텍스트 위치에서 다시 구한다.
//   주의: 뷰 위치(행, 열)는 표에 매인 좌표라 캐럿 앞의 경계가 움직이면 다른 글자를 가리킨다 — Delete 처럼 편집 뒤
//   캐럿을 다시 세우지 않는 경로에서 캐럿이 엉뚱한 행에 그려졌다. 행 끝 쪽은 그 위치가 여전히 경계일 때만 남는다.
procedure TCustomTextEditor.ResyncWrapCaret;
begin
  if not FWordWrap.Active or (FWrapRows.RowCount = 0) or (FWrapRows.LineCount <> FLines.Count) or
    not IsWrapTextPosition(FPosition.Text) then
  begin
    Exit;
  end;

  var LOldViewPosition := FViewPosition;
  FViewPosition := WrapTextToView(FPosition.Text, FCaretAtRowEnd);
  FCaretAtRowEnd := IsWrapRowEndView(FViewPosition);
  // 캐럿이 다른 행·열로 옮겨졌으면 OS 캐럿·IME 창도 따라가야 한다(SetViewPosition 과 같은 표시).
  if (LOldViewPosition.Row <> FViewPosition.Row) or (LOldViewPosition.Column <> FViewPosition.Column) then
  begin
    Include(FState.Flags, sfCaretChanged);
  end;

end;

// SC: 줄 바꿈 — 미니맵을 화면 행 단위로 그린다. 토큰 색은 줄마다 한 번 구해 행 구간으로 잘라 쓴다
//   (줄 바꿈이 꺼진 미니맵 루프와 같은 하이라이터 셈). 이어지는 행 들여쓰기는 넣지 않는다 — 축소 지도라 모양만 보인다.
procedure TCustomTextEditor.PaintD2DMinimapWrappedRows(const AStartRow, ALeft, ALineHeight: Integer);
begin
  var LCachedLine := -1;
  var LLineRanges: TArray<TD2DColorRange> := [];
  for var LRowIndex := Max(AStartRow, 0) to FWrapRows.RowCount - 1 do
  begin
    var LY := (LRowIndex - AStartRow) * ALineHeight;
    if LY > ClientHeight then
    begin
      Break;
    end;

    var LRow := FWrapRows.Row(LRowIndex);
    var LLineStr := FLines[LRow.Line];
    var LStart := EnsureRange(LRow.Start, 0, LLineStr.Length);
    var LEnd := EnsureRange(LRow.Start + LRow.Length, LStart, LLineStr.Length);
    if LRow.WrapIndex >= FWrapRows.RowCountOf(LRow.Line) - 1 then
    begin
      LEnd := LLineStr.Length;
    end;

    if LEnd <= LStart then
    begin
      Continue;
    end;

    if LRow.Line <> LCachedLine then
    begin
      if LRow.Line = 0 then
      begin
        FHighlighter.ResetRange;
      end
      else
      begin
        FHighlighter.SetRange(FLines.Ranges[LRow.Line - 1]);
      end;

      FHighlighter.SetLine(LLineStr);
      LLineRanges := [];
      while not FHighlighter.EndOfLine do
      begin
        var LToken: string;
        FHighlighter.GetToken(LToken);
        var LAttribute := FHighlighter.TokenAttribute;
        if (LToken <> '') and Assigned(LAttribute) and (LAttribute.Foreground <> TColors.SysNone) then
        begin
          LLineRanges := LLineRanges + [TD2DColorRange.Make(FHighlighter.TokenPosition, LToken.Length,
            LAttribute.Foreground, [])];
        end;

        FHighlighter.Next;
      end;

      LCachedLine := LRow.Line;
    end;

    var LRanges: TArray<TD2DColorRange> := [];
    for var LRange in LLineRanges do
    begin
      var LFrom := Max(LRange.StartChar, LStart);
      var LTo := Min(LRange.StartChar + LRange.Length, LEnd);
      if LTo > LFrom then
      begin
        LRanges := LRanges + [TD2DColorRange.Make(LFrom - LStart, LTo - LFrom, LRange.Color, LRange.Style)];
      end;

    end;

    FD2DRenderer.DrawColoredText(Copy(LLineStr, LStart + 1, LEnd - LStart), ALeft + 2, LY, LRanges,
      FColors.EditorForeground);
  end;
end;

// SC: 줄 바꿈 — 알림은 메시지 루프로 미룬다. 주의: 여기를 부르는 자리는 편집(LinesPutted)·좌표 변환(SetViewPosition 의
//   PrepareWrapRows)·그리기 한가운데다 — 그 자리에서 동기로 부르면 받는 쪽이 이 편집기를 고칠 때 재진입한다.
//   이미 보냈으면 다시 보내지 않는다(한 번의 처리에 여러 변화가 합쳐진다). 창이 없으면 CreateWnd 가 다시 부른다.
procedure TCustomTextEditor.NotifyWrapChanged;
begin
  if not FWrapChangedPending or FWrapChangedPosted or not HandleAllocated then
  begin
    Exit;
  end;

  FWrapChangedPosted := PostMessage(Handle, WM_SC_TEXTEDITOR_WRAPCHANGED, 0, 0);
end;

// SC: 줄 바꿈 — 표시를 먼저 내린다. 받는 쪽이 이 편집기를 고쳐 다시 나누면 새 변화는 새 메시지로 한 번 더 온다.
//   파괴 뒤에는 창이 없어 이 메시지가 오지 않는다(창에 쌓인 메시지는 창과 함께 버려진다).
procedure TCustomTextEditor.WMWrapChanged(var AMessage: TMessage);
begin
  FWrapChangedPosted := False;
  if not FWrapChangedPending then
  begin
    Exit;
  end;

  FWrapChangedPending := False;
  if Assigned(FOnWrapChanged) then
  begin
    FOnWrapChanged(Self);
  end;

end;

// SC: 줄 바꿈 — 뷰 위치가 이어지는 행이 있는 행의 끝(= 다음 행 처음과 같은 글자)에 서 있는가.
function TCustomTextEditor.IsWrapRowEndView(const AViewPosition: TTextEditorViewPosition): Boolean;
begin
  Result := False;
  if not PrepareWrapRows or (AViewPosition.Row < 1) or (AViewPosition.Row > FWrapRows.RowCount) then
  begin
    Exit;
  end;

  var LRow := FWrapRows.Row(AViewPosition.Row - 1);
  if LRow.WrapIndex >= FWrapRows.RowCountOf(LRow.Line) - 1 then
  begin
    Exit;
  end;

  var LChar := WrapColumnToChar(LRow, FLines[LRow.Line], AViewPosition.Column);
  Result := LChar >= LRow.Start + LRow.Length;
end;

// SC: 줄 바꿈
function TCustomTextEditor.WrapRowAt(const ARow: Integer): TWrapRow;
begin
  if (ARow < 0) or (ARow >= FWrapRows.RowCount) then
  begin
    Result := Default(TWrapRow);
    Result.Line := -1;
    Exit;
  end;

  Result := FWrapRows.Row(ARow);
end;

// SC: 줄 바꿈
function TCustomTextEditor.RowPaintSegment(const ARow: Integer; out AStart, ALength, AXShift: Integer;
  out AIsFirst, AIsLast: Boolean): Boolean;
begin
  AStart := 0;
  ALength := 0;
  AXShift := 0;
  AIsFirst := True;
  AIsLast := True;

  if (ARow < 0) or (ARow >= FLineNumbers.Count) then
  begin
    Exit(False);
  end;

  var LLine := GetViewTextLineNumber(ARow + 1) - 1;
  if (LLine < 0) or (LLine >= FLines.Count) then
  begin
    Exit(False);
  end;

  RowPaintSegment(ARow, LLine, D2DLineOffsets(LLine, FLines[LLine]), AStart, ALength, AXShift, AIsFirst, AIsLast);
  Result := True;
end;

// SC: 줄 바꿈 — 구간 경계는 표(나누기와 같은 conceal 미반영 오프셋에서 나온 것)를 따르고, 이동량만 그릴 오프셋으로
//   센다. conceal 이 걸린 줄은 행 끝이 짧아질 뿐 넘치거나 다음 행과 겹치지 않는다.
procedure TCustomTextEditor.RowPaintSegment(const ARow, ALine: Integer; const AOffsets: TArray<Integer>;
  out AStart, ALength, AXShift: Integer; out AIsFirst, AIsLast: Boolean);
begin
  var LTextLength := Length(AOffsets) - 1;
  AStart := 0;
  ALength := Max(LTextLength, 0);
  AXShift := 0;
  AIsFirst := True;
  AIsLast := True;

  if not FWordWrap.Active or (ARow < 0) or (ARow >= FWrapRows.RowCount) then
  begin
    Exit;
  end;

  var LRow := FWrapRows.Row(ARow);
  var LRowCount := FWrapRows.RowCountOf(ALine);
  // 주의: 한 행인 줄은 그릴 글 전체를 그린다 — 접힌 머리 줄은 원문이 아니라 요약 글을 그리므로 표의 길이와 다르다.
  //   표의 줄이 다르면(전체 재구축이 미뤄진 사이) 겹쳐 그리느니 줄 전체로 물러선다.
  if (LRow.Line <> ALine) or (LRowCount <= 1) then
  begin
    Exit;
  end;

  AIsFirst := LRow.WrapIndex = 0;
  AIsLast := LRow.WrapIndex >= LRowCount - 1;
  AStart := EnsureRange(LRow.Start, 0, LTextLength);
  var LEnd := EnsureRange(LRow.Start + LRow.Length, AStart, LTextLength);
  // 마지막 행은 줄 끝까지 — 표가 글보다 짧게 낡았어도 글자가 사라지지 않게 한다.
  if AIsLast then
  begin
    LEnd := LTextLength;
  end;

  ALength := LEnd - AStart;
  AXShift := LRow.IndentPx - AOffsets[AStart];
end;

// SC: 줄 바꿈 — GDI 와 같은 자리 (TopLine - FMinimap.TopLine), 높이는 콘텐츠로 자른다.
//   줄 바꿈이면 미니맵도 화면 행을 그리므로 끝은 줄 수가 아니라 행 수로 자른다(줄 수로 자르면 아래쪽에서 사라진다).
procedure TCustomTextEditor.MinimapViewportRows(out ATopRow, ARowCount: Integer);
begin
  ATopRow := TopLine - FMinimap.TopLine;
  var LContentRows := FLines.Count;
  if FWordWrap.Active then
  begin
    LContentRows := FLineNumbers.Count;
  end;

  ARowCount := Max(Min(VisibleLineCount, LContentRows - (TopLine - 1)), 0);
end;

// 미니맵 위의 표시: 저장하지 않은 줄은 왼쪽 띠, 선택·찾은 글자·같은 이름·오류는 글자 자리에. 글자는 1px 남짓이라
//   짧은 것도 보이게 너비의 아래 한도를 둔다. 여러 줄에 걸친 것의 가운데 줄은 끝까지 칠한다(줄마다 재지 않는다).
procedure TCustomTextEditor.PaintD2DMinimapMarks(const AStart, ALeft, ARight, ALineHeight: Integer;
  const AWrapped: Boolean);

  { AFrom, ATo: 0-base 글자 자리, ATo 는 배타. ATo 가 MaxInt 면 줄 끝을 지나 오른쪽 끝까지 }
  procedure MarkText(ALine, AFrom, ATo: Integer; AColor: TColor; AAlpha: Single);
  begin
    if (ALine < 0) or (ALine >= FLines.Count) or (AColor = TColors.SysNone) then
    begin
      Exit;
    end;

    var LFirstRow := ALine;
    var LRowCount := 1;
    if AWrapped then
    begin
      LRowCount := FWrapRows.RowCountOf(ALine);
      LFirstRow := FWrapRows.FirstRowOf(ALine);
    end;

    var LText := FLines[ALine];
    for var LRowIndex := LFirstRow to LFirstRow + LRowCount - 1 do
    begin
      var LY := (LRowIndex - AStart) * ALineHeight;
      if (LY < 0) or (LY > ClientHeight) then
      begin
        Continue;
      end;

      var LRowStart := 0;
      var LRowEnd := LText.Length;
      if AWrapped then
      begin
        var LRow := FWrapRows.Row(LRowIndex);
        LRowStart := EnsureRange(LRow.Start, 0, LText.Length);
        LRowEnd := EnsureRange(LRow.Start + LRow.Length, LRowStart, LText.Length);
      end;

      var LFrom := EnsureRange(AFrom, LRowStart, LRowEnd);
      var LTo := EnsureRange(ATo, LRowStart, LRowEnd);
      if (LTo <= LFrom) and (ATo <> MaxInt) then
      begin
        Continue;
      end;

      var LX1 := ALeft + 2;
      var LX2 := ARight;
      if (LFrom > LRowStart) or (ATo <> MaxInt) then
      begin
        var LOffsets := FD2DRenderer.LineCharOffsets(Copy(LText, LRowStart + 1, LRowEnd - LRowStart));
        Inc(LX1, LOffsets[LFrom - LRowStart]);
        if ATo <> MaxInt then
        begin
          LX2 := Max(ALeft + 2 + LOffsets[LTo - LRowStart], LX1 + MulDiv(4, FCurrentPPI, 96));
        end;
      end;

      if LX1 < ARight then
      begin
        D2D.FillRect(Rect(LX1, LY, Min(LX2, ARight), LY + Max(ALineHeight, 2)), AColor, AAlpha);
      end;
    end;
  end;

begin
  var LFirst := AStart;
  var LLast := AStart + ClientHeight div ALineHeight + 1;
  if AWrapped then
  begin
    LFirst := FWrapRows.Row(EnsureRange(LFirst, 0, FWrapRows.RowCount - 1)).Line;
    LLast := FWrapRows.Row(EnsureRange(LLast, 0, FWrapRows.RowCount - 1)).Line;
  end;

  LLast := Min(LLast, FLines.Count - 1);
  if moShowModifiedLines in FMinimap.Options then
  begin
    var LWidth := Max(MulDiv(2, FCurrentPPI, 96), 2);
    for var LLine := LFirst to LLast do
    begin
      if FLines.LineState[LLine] <> lsModified then
      begin
        Continue;
      end;

      var LRow := LLine;
      var LRows := 1;
      if AWrapped then
      begin
        LRow := FWrapRows.FirstRowOf(LLine);
        LRows := FWrapRows.RowCountOf(LLine);
      end;

      var LY := (LRow - AStart) * ALineHeight;
      D2D.FillRect(Rect(ALeft, LY, ALeft + LWidth, LY + LRows * ALineHeight), FColors.LeftMarginLineStateModified);
    end;
  end;

  if (moShowSelection in FMinimap.Options) and GetSelectionAvailable then
  begin
    var LFrom := SelectionStartPosition;
    var LTo := SelectionEndPosition;
    var LColumns := FSelection.ActiveMode = smColumn;
    for var LLine := Max(LFrom.Line, LFirst) to Min(LTo.Line, LLast) do
    begin
      var LStartChar := if LColumns then Min(LFrom.Char, LTo.Char) - 1 else if LLine = LFrom.Line then LFrom.Char - 1 else 0;
      var LEndChar := if LColumns then Max(LFrom.Char, LTo.Char) - 1 else if LLine = LTo.Line then LTo.Char - 1 else MaxInt;
      MarkText(LLine, LStartChar, LEndChar, FColors.MinimapSelection, 0.35);
    end;
  end;

  if moShowSearchResults in FMinimap.Options then
  begin
    for var LSpot in FNameSpots do
    begin
      if (LSpot.Top >= LFirst) and (LSpot.Top <= LLast) then
      begin
        MarkText(LSpot.Top, LSpot.Left - 1, LSpot.Right - 1, FColors.MinimapSearchResult, 0.4);
      end;
    end;

    for var LItemIndex := 0 to FSearch.Items.Count - 1 do
    begin
      var LItem := PTextEditorSearchItem(FSearch.Items.Items[LItemIndex])^;
      { 지금 서 있는 일치는 더 진하게 }
      var LAlpha: Single := if LItemIndex = FSearch.ItemIndex then 1 else 0.6;
      for var LLine := Max(LItem.BeginTextPosition.Line, LFirst) to Min(LItem.EndTextPosition.Line, LLast) do
      begin
        MarkText(LLine, if LLine = LItem.BeginTextPosition.Line then LItem.BeginTextPosition.Char - 1 else 0,
          if LLine = LItem.EndTextPosition.Line then LItem.EndTextPosition.Char - 1 else MaxInt, FColors.MinimapSearchResult, LAlpha);
      end;
    end;
  end;

  if moShowDiagnostics in FMinimap.Options then
  begin
    for var LDiagnostic in FDiagnostics do
    begin
      if not LDiagnostic.Fade and (LDiagnostic.Line0 >= LFirst) and (LDiagnostic.Line0 <= LLast) then
      begin
        MarkText(LDiagnostic.Line0, LDiagnostic.StartCol, Max(LDiagnostic.EndCol, LDiagnostic.StartCol + 1),
          LDiagnostic.Color, 0.8);
      end;
    end;
  end;
end;

procedure TCustomTextEditor.SetMinimapHot(const AHot: Boolean);
begin
  if FMinimapHot = AHot then
  begin
    Exit;
  end;

  FMinimapHot := AHot;
  Invalidate;
end;

// SC: 줄 바꿈 — 켜져 있으면 캐럿을 그리는 자리(ViewPositionToPixels)와 같은 X — 행 안 열에 글자 폭을 곱하면
//   이어지는 행 들여쓰기·탭·넓은 글자를 놓친다.
function TCustomTextEditor.RulerCaretX: Integer;
begin
  if FWordWrap.Active then
  begin
    Exit(ViewPositionToPixels(FViewPosition).X);
  end;

  var LCharWidth := FPaintHelper.CharWidth;
  if LCharWidth <= 0 then
  begin
    LCharWidth := 1;
  end;

  Result := FLeftMarginWidth - FScrollHelper.HorizontalPosition + (FViewPosition.Column - 1) * LCharWidth;
end;

// SC: 줄 바꿈 — 꺼져 있으면 옛 식(선택 시작 글자 × 글자 폭) 그대로.
function TCustomTextEditor.RulerSelectionStartX: Integer;
begin
  var LStart := GetSelectionStartPosition;
  if FWordWrap.Active then
  begin
    Exit(ViewPositionToPixels(TextToViewPosition(LStart)).X);
  end;

  var LCharWidth := FPaintHelper.CharWidth;
  if LCharWidth <= 0 then
  begin
    LCharWidth := 1;
  end;

  Result := FLeftMarginWidth - FScrollHelper.HorizontalPosition + (LStart.Char - 1) * LCharWidth;
end;

// SC: 줄 바꿈
function TCustomTextEditor.LineRowCount(const ALine: Integer): Integer;
begin
  Result := 0;
  if (ALine < 1) or (ALine > FLines.Count) then
  begin
    Exit;
  end;

  if PrepareWrapRows then
  begin
    Exit(FWrapRows.RowCountOf(ALine - 1));
  end;

  // 꺼져 있으면 보이는 줄(행 캐시에 있는 줄)은 1 — 캐시는 줄 번호 오름차순이라 반으로 나눠 찾는다.
  CreateLineNumbersCache;
  var LFirst := 1;
  var LLast := FLineNumbers.Count;
  while LFirst <= LLast do
  begin
    var LPivot := (LFirst + LLast) shr 1;
    if FLineNumbers.Cache[LPivot] < ALine then
    begin
      LFirst := LPivot + 1;
    end
    else
    if FLineNumbers.Cache[LPivot] > ALine then
    begin
      LLast := LPivot - 1;
    end
    else
    begin
      Exit(1);
    end;

  end;
end;

// SC: 줄 바꿈
function TCustomTextEditor.LineRowCounts: TArray<Integer>;
begin
  if PrepareWrapRows then
  begin
    Exit(FWrapRows.RowCounts);
  end;

  SetLength(Result, FLines.Count);
  CreateLineNumbersCache;
  for var LRow := 1 to Min(FLineNumbers.Count, High(FLineNumbers.Cache)) do
  begin
    var LLine := FLineNumbers.Cache[LRow];
    if (LLine >= 1) and (LLine <= FLines.Count) then
    begin
      Result[LLine - 1] := 1;
    end;

  end;
end;

function TCustomTextEditor.D2DCollapsedFoldText(const AFoldRange: TTextEditorCodeFoldingRange): string;
begin
  // collapsed 폴딩 헤더 줄의 표시 텍스트(GDI 와 동일): open 토큰부 + '..' + close 줄.
  // (GDI 의 주석/문자열 내 OpenTokenEnd 예외 처리는 생략 — 일반 begin/end 케이스 대응)
  Result := '';
  if AFoldRange = nil then
    Exit;

  // 커스텀 접힘 텍스트(예: region 이름)가 지정돼 있으면 그것만 표시한다.
  if AFoldRange.IsCustom and (AFoldRange.CustomCollapsedText <> '') then
    Exit(AFoldRange.CustomCollapsedText);

  var LFromLineText := FLines.TextLines[AFoldRange.FromLine - 1];

  if FCodeFolding.TextFolding.Active then
  begin
    if LFromLineText.Length > FCodeFolding.CollapsedRowCharacterCount then
      Result := Copy(LFromLineText, 1, FCodeFolding.CollapsedRowCharacterCount) + TCharacters.ThreeDots
    else
      Result := LFromLineText;
    Exit;
  end;

  if not Assigned(AFoldRange.RegionItem) then
    Exit(LFromLineText);

  var LToLineText := FLines.TextLines[AFoldRange.ToLine - 1];
  var LOpenTokenEndPos := Pos(AFoldRange.RegionItem.OpenTokenEnd, AnsiUpperCase(LFromLineText));

  if not AFoldRange.RegionItem.OpenTokenEnd.IsEmpty and (LOpenTokenEndPos > 0) then
    Result := Copy(LFromLineText, 1, LOpenTokenEndPos + AFoldRange.RegionItem.OpenTokenEnd.Length - 1)
  else
    Result := Copy(LFromLineText, 1,
      AFoldRange.RegionItem.OpenToken.Length + Pos(AFoldRange.RegionItem.OpenToken, AnsiUpperCase(LFromLineText)) - 1);

  if (AFoldRange.RegionItem.OpenToken.Length > 0) and (AFoldRange.RegionItem.OpenToken[1] = '<') then
    Result := Result + '>';

  if not AFoldRange.RegionItem.CloseToken.IsEmpty then
    if Pos(AFoldRange.RegionItem.CloseToken, AnsiUpperCase(LToLineText)) <> 0 then
      Result := Result + '..' + Vcl.TextEditor.Utils.TrimLeft(LToLineText);
end;

procedure TCustomTextEditor.AddD2DCodeLensAction(const ALine: Integer; const ACaption: string; const AOnClick: TProc);
begin
  // Monaco 스타일 인라인 액션(코드 위 클릭 버튼). 같은 줄 액션 zone 있으면 버튼 추가, 없으면 생성.
  var LAction: TTextEditorCodeLensAction;
  LAction.Caption := ACaption;
  LAction.OnClick := AOnClick;
  LAction.Bounds := TRect.Empty;

  for var LI := 0 to High(FViewZones) do
    if (FViewZones[LI].Line = ALine) and (Length(FViewZones[LI].Actions) > 0) then
    begin
      FViewZones[LI].Actions := FViewZones[LI].Actions + [LAction];
      Invalidate;
      Exit;
    end;

  var LZone: TTextEditorViewZone;
  LZone.Line := ALine;
  // SC: 픽셀 스크롤 — 한 줄 + 논리 10px 로 저장한다(버튼 칩 위아래 여백 각 5px). 줌·DPI 는 배치가 따른다.
  LZone.HeightLines := 1;
  LZone.HeightPx96 := 10;
  LZone.Paint := nil;
  LZone.Text := '';
  LZone.Actions := [LAction];
  // SC: 픽셀 스크롤 — 늘려서 끝에 쓴다(`+ [x]` 는 매번 새 배열로 전부 베껴 수천 개에서 제곱이 된다)
  SetLength(FViewZones, Length(FViewZones) + 1);
  FViewZones[High(FViewZones)] := LZone;
  ViewZonesChanged; // SC: 픽셀 스크롤 — 배치 무효화(일괄 갱신 중이면 막대 갱신은 미룬다)
end;

function TCustomTextEditor.GetD2DCodeLensText(const ALine: Integer): string;
begin
  // 코드렌즈 버튼이 "가져갈" 텍스트를 결정한다(ALine 은 0-based).
  //  - 해당 줄에서 시작(또는 곧이어 begin 블록으로 이어지는) 폴딩 영역이 있으면 블록 전체를 반환
  //  - 없으면 그 한 줄만 반환
  // 예) Pascal 의 'function ...'(헤더) 다음 줄 'begin' 이 폴딩 시작이므로, 헤더부터 'end;' 까지 포함된다.
  // SQL/스크립트 에디터에서는 "문장 단위"로 폴딩 영역을 잡아두면 이 한 메서드로 실행 대상이 정해진다.
  Result := '';
  if (ALine < 0) or (ALine >= FLines.Count) then
    Exit;

  // ALine 에서 시작해, 빈 줄을 만나기 전까지 전방으로 폴딩 영역의 시작을 찾는다.
  var LFoldRange: TTextEditorCodeFoldingRange := nil;
  for var LScan := ALine to FLines.Count - 1 do
  begin
    if (LScan > ALine) and FLines.TextLines[LScan].Trim.IsEmpty then
      Break;

    LFoldRange := CodeFoldingRangeForLine(LScan + 1); // 폴딩 API 는 1-based
    if Assigned(LFoldRange) then
      Break;
  end;

  if Assigned(LFoldRange) then
  begin
    var LFrom := ALine; // 헤더(버튼이 달린 줄)부터 포함
    var LTo := LFoldRange.ToLine - 1; // 0-based
    if LTo > FLines.Count - 1 then
      LTo := FLines.Count - 1;

    var LBuilder := TStringBuilder.Create;
    try
      for var LIndex := LFrom to LTo do
      begin
        if LIndex > LFrom then
          LBuilder.AppendLine;

        LBuilder.Append(FLines.TextLines[LIndex]);
      end;

      Result := LBuilder.ToString;
    finally
      LBuilder.Free;
    end;

    Exit;
  end;

  Result := FLines.TextLines[ALine];
end;

procedure TCustomTextEditor.SetD2DActiveLineRange(const AFromLine, AToLine: Integer; const AColor: TColor);
begin
  // 범용 줄-범위 배경 하이라이트(예: SQL 현재 문장). 줄은 0-base.
  FD2DActiveRangeFrom := AFromLine;
  FD2DActiveRangeTo := AToLine;
  FD2DActiveRangeColor := AColor;
  Invalidate;
end;

procedure TCustomTextEditor.ClearD2DActiveLineRange;
begin
  if FD2DActiveRangeFrom = -1 then
    Exit;

  FD2DActiveRangeFrom := -1;
  FD2DActiveRangeTo := -1;
  FD2DActiveRangeColor := TColors.SysNone;
  Invalidate;
end;

procedure TCustomTextEditor.AddD2DFoldRange(const AFromLine, AToLine: Integer; const ACollapsedText: string = '';
  const AFoldRangeLevel: Integer = 0);
begin
  // 사용자 정의 폴딩 범위 추가(예: SQL 문장 단위). 줄은 0-base 입력 → 폴딩 시스템은 1-base.
  // RegionItem=nil → D2DCollapsedFoldText 가 FromLine 줄 텍스트로 표시(SQL 첫 줄). 호출 후 RebuildD2DFoldCache 필요.
  // AFoldRangeLevel: 호출자가 뜻을 정하는 수준(예: 마크다운 제목 1~6). CollapseD2DFoldsByLevel 이 이 값을 본다.
  if not IsCodeFoldingVisible then
    Exit;

  if (AFromLine < 0) or (AToLine <= AFromLine) or (AToLine >= FLines.Count) then
    Exit;

  var LFoldRange := FCodeFoldings.AllRanges.Add(FCodeFoldings.AllRanges, AFromLine + 1, 0,
    AFoldRangeLevel, nil, AToLine + 1);
  // 언어 계층 소유 표식 — 베이스 rescan(ClearCodeFolding(True)/RescanCodeFoldingRanges)이 이 fold 를 보존한다
  LFoldRange.IsCustom := True;
  LFoldRange.CustomCollapsedText := ACollapsedText; // 접힘 표시 텍스트(비면 시작 줄 원문)
end;

procedure TCustomTextEditor.ClearD2DFoldRanges;
var
  LFoldRange: TTextEditorCodeFoldingRange;
begin
  // AddD2DFoldRange 로 추가한 사용자 정의 fold 만 제거(하이라이터 fold 유지). 호출 후 RebuildD2DFoldCache 필요.
  // 베이스가 편집 키마다 fold 를 지우지 않으므로(깜빡임 방지 보존) 언어 계층이 재구축 직전에 직접 비운다.
  // 접힌 fold 의 시작 줄은 FD2DCollapsedFoldLines 에 기억 → RebuildD2DFoldCache 가 같은 줄의 새 fold 를 다시 접는다.
  FD2DCollapsedFoldLines := [];

  for var LIndex := FCodeFoldings.AllRanges.AllCount - 1 downto 0 do
  begin
    LFoldRange := FCodeFoldings.AllRanges[LIndex];

    if not Assigned(LFoldRange) or not LFoldRange.IsCustom then
    begin
      Continue;
    end;

    if LFoldRange.Collapsed then
    begin
      FD2DCollapsedFoldLines := FD2DCollapsedFoldLines + [LFoldRange.FromLine];
      // 접힌 fold 제거 — 숨겨졌던 줄을 다음 줄 번호 캐시 재구축에서 되살린다(고아 숨김 줄 방지)
      FLineNumbers.ResetCache := True;
    end;

    LFoldRange.Free;
    FCodeFoldings.AllRanges.List.Delete(LIndex);
  end;

  { 주의: <b>캐시 배열을 <u>통째로</u> 비운다</b>(크래시 2026-09-16: <c>D2DCollapsedFoldText</c> 에서
    해제된 fold 의 <c>CustomCollapsedText</c> 를 읽어 AV). 예전에는 fold 마다 <b>지금의
    <c>FromLine</c> 칸</b>이 그 fold 를 가리키는지 보고 끊었는데, 캐시가 만들어진 <b>뒤에</b> 줄이
    지워지거나 들어오면 편집기가 fold 의 <c>FromLine</c> 을 옮기고 캐시에는 <b>옛 줄 칸</b>에
    포인터가 남는다 — 비교가 어긋나 끊지 못한 채 해제되고, 재구축 전에 <c>WM_PAINT</c> 가
    오면 그 칸을 읽는다. 문서를 통째로 갈아 끼우는 편집(자동 교정·제목 번호·절 옮기기)이
    줄 번호를 크게 흔들어 이 조건을 만들었다.
    주의: <b>비워도 안전하다</b> — <c>CodeFoldingRangeForLine</c> 은 길이를 검사해 빈 배열에서 nil 을
      준다. 하이라이터 fold 의 캐시까지 함께 사라지지만 <c>RebuildD2DFoldCache</c>
      (이 함수 뒤에 반드시 부르라는 계약)가 곧 다시 짓는다 — 그 사이 접힘 표시가 한 번
      빠지는 것이 해제된 객체를 읽는 것보다 낫다. <c>ClearCodeFolding</c> 이 같은 이유로 이미
      그렇게 한다. }
  SetLength(FCodeFoldings.TreeLine, 0);
  SetLength(FCodeFoldings.RangeFromLine, 0);
  SetLength(FCodeFoldings.RangeToLine, 0);
end;

procedure TCustomTextEditor.CollapseD2DFoldsByLevel(const AMaxLevel: Integer);
begin
  if not IsCodeFoldingVisible or (AMaxLevel <= 0) then
  begin
    Exit;
  end;

  ClearMatchingPair;
  FLineNumbers.ResetCache := True;

  { 주의: 뒤에서 앞으로 돈다 — 바깥 fold 를 먼저 접으면 그 안쪽 fold 가 ParentCollapsed 로 잠겨
    Collapsable 이 꺼진다. 안쪽부터 접어야 바깥을 폈을 때 안쪽이 접힌 채로 남는다. }
  for var LIndex := FCodeFoldings.AllRanges.AllCount - 1 downto 0 do
  begin
    var LRange := FCodeFoldings.AllRanges[LIndex];

    if not Assigned(LRange) or not LRange.IsCustom then
    begin
      Continue;
    end;

    if (LRange.FoldRangeLevel < 1) or (LRange.FoldRangeLevel > AMaxLevel) then
    begin
      Continue;
    end;

    if not LRange.Collapsed and LRange.Collapsable then
    begin
      CodeFoldingCollapse(LRange);
    end;
  end;

  CheckIfAtMatchingKeywords;
  Invalidate;
  UpdateScrollBars;
end;

procedure TCustomTextEditor.RebuildD2DFoldCache;
begin
  // 사용자 정의 fold 범위들을 추가한 뒤 호출 → RangeFromLine/RangeToLine 인덱스 재구축.
  CodeFoldingResetCaches;

  // ClearD2DFoldRanges 가 기억해 둔 접힌 fold 복원 — 같은 시작 줄에 새 fold 가 있으면 다시 접는다.
  // (편집 후 재분석이 fold 를 새로 만들어도 사용자가 접어 둔 상태가 유지되도록)
  if Length(FD2DCollapsedFoldLines) > 0 then
  begin
    for var LLine in FD2DCollapsedFoldLines do
    begin
      var LFoldRange := CodeFoldingRangeForLine(LLine);

      if Assigned(LFoldRange) and not LFoldRange.Collapsed then
      begin
        CodeFoldingCollapse(LFoldRange);
      end;
    end;

    FD2DCollapsedFoldLines := [];
  end;

  Invalidate;
end;

procedure TCustomTextEditor.SetD2DGhostText(const ALine, AChar: Integer; const AText: string);
begin
  // 인라인 고스트(추천) 텍스트. 줄은 0-base, 문자는 1-base.
  FD2DGhostLine := ALine;
  FD2DGhostChar := AChar;
  FD2DGhostText := AText;
  Invalidate;
end;

procedure TCustomTextEditor.ClearD2DGhostText;
begin
  if FD2DGhostLine = -1 then
    Exit;

  FD2DGhostLine := -1;
  FD2DGhostChar := 0;
  FD2DGhostText := '';
  Invalidate;
end;

procedure TCustomTextEditor.AddD2DDiffLine(const ALine: Integer; const AKind: TTextEditorDiffKind);
begin
  var LDiff: TTextEditorDiffLine;
  LDiff.Line := ALine;
  LDiff.Kind := AKind;
  FDiffLines := FDiffLines + [LDiff];
  Invalidate;
end;

procedure TCustomTextEditor.ClearD2DDiffLines;
begin
  FDiffLines := [];
  Invalidate;
end;

function TCustomTextEditor.D2DDiffKindForLine(const ATextLine: Integer): TTextEditorDiffKind;
begin
  Result := dkNone;
  for var LI := 0 to High(FDiffLines) do
    if FDiffLines[LI].Line = ATextLine then
      Exit(FDiffLines[LI].Kind);
end;

procedure TCustomTextEditor.AddD2DInlineHint(const ALine: Integer; const AText: string);
begin
  var LHint: TTextEditorInlineHint;
  LHint.Line := ALine;
  LHint.Text := AText;
  FInlineHints := FInlineHints + [LHint];
  Invalidate;
end;

procedure TCustomTextEditor.ClearD2DInlineHints;
begin
  FInlineHints := [];
  Invalidate;
end;

procedure TCustomTextEditor.AddD2DViewZone(const ALine, AHeight: Integer; const AText: string);
begin
  var LZone: TTextEditorViewZone;
  LZone.Line := ALine;
  LZone.HeightLines := 0;
  LZone.HeightPx96 := AHeight; // SC: 픽셀 스크롤 — 논리 px 로 받는다(스케일은 배치가 한다)
  LZone.Text := AText;
  LZone.Actions := nil;
  LZone.Paint := nil;
  // SC: 픽셀 스크롤 — 늘려서 끝에 쓴다 + 배치 무효화(일괄 갱신 중이면 막대 갱신은 미룬다)
  SetLength(FViewZones, Length(FViewZones) + 1);
  FViewZones[High(FViewZones)] := LZone;
  ViewZonesChanged;
end;

// SC: 픽셀 스크롤 — 줄 수로 높이를 주는 뷰 존. 높이가 줄 높이를 따라가야 비교 화면의 빈 칸이 줌에서도 맞는다.
procedure TCustomTextEditor.AddD2DViewZonePainter(const ALine, ALineCount: Integer; const APaint: TTextEditorViewZonePaintProc);
begin
  AddD2DViewZonePainter(ALine, ALineCount, 0, APaint);
end;

// [SC] 실시간 미리보기 — 그림 칸은 높이가 그림에서 나온다(줄 수가 아니다).
procedure TCustomTextEditor.AddD2DViewZonePainter(const ALine, ALineCount, AHeightPx96: Integer;
  const APaint: TTextEditorViewZonePaintProc);
begin
  var LZone: TTextEditorViewZone;
  LZone.Line := ALine;
  LZone.HeightLines := Max(ALineCount, 0);
  LZone.HeightPx96 := Max(AHeightPx96, 0);
  LZone.Text := '';
  LZone.Actions := nil;
  LZone.Paint := APaint;
  SetLength(FViewZones, Length(FViewZones) + 1);
  FViewZones[High(FViewZones)] := LZone;
  ViewZonesChanged;
end;

// SC: 비교 화면 — 줄 → 뷰 행은 배치 재구축의 앵커 복원과 같은 셈(RowOfAnchor)이라 숨은 줄은 접기 머리 행이 된다.
//   GetViewLineNumber 는 숨은 줄에서 글줄 번호를 그대로 돌려줘 쓸 수 없다.
function TCustomTextEditor.LineTopY(const ATextLine: Integer): Integer;
begin
  // 주의: 배치를 먼저 별도 문장으로 받는다 — 재구축이 줄 번호 캐시를 다시 만들 수 있다.
  var LLayout := RowLayout;
  if ATextLine >= FLines.Count then
  begin
    Exit(LLayout.RowTop(LLayout.RowCount));
  end;

  var LAnchor: TScrollAnchor;
  LAnchor.TextLine := Max(ATextLine, 0) + 1;
  LAnchor.WrapRow := 0;
  Result := LLayout.RowTop(TRowLayout.RowOfAnchor(FLineNumbers.Cache, LLayout.RowCount, LAnchor));
end;

// [SC] 줄 숨김 범위 — 바뀌면 같은 행 번호가 다른 줄을 가리키므로 캐럿을 원문 자리에서 다시 세운다.
procedure TCustomTextEditor.SetHiddenRanges(const ARanges: TTextEditorHiddenRanges);
begin
  if (Length(ARanges) = 0) and (Length(FHiddenRanges) = 0) then
  begin
    Exit;
  end;

  var LCanRemap := Assigned(Parent) and (FLines.Count > 0) and not FLines.Streaming;
  var LCaret := FPosition.Text;
  if LCanRemap then
  begin
    LCaret := TextPosition;
  end;

  FHiddenRanges := Copy(ARanges);
  FHiddenActive := nil;
  FHiddenZoneShown := nil;

  if LCanRemap then
  begin
    // 줄 바꿈의 캐럿 되맞추기(ResyncWrapCaret)가 이것을 읽는다.
    FPosition.Text := LCaret;
  end;

  // 펼칠 줄 범위를 지금 캐럿·선택에서 다시 정한다. 모두 지운 경우는 달라진 것이 없다고 나오므로 캐시를 따로 버린다.
  if not UpdateHiddenReveal(LCaret.Line) then
  begin
    FLineNumbers.ResetCache := True;
    CreateLineNumbersCache;
  end;

  if LCanRemap then
  begin
    var LOldViewPosition := FViewPosition;
    FViewPosition := TextToViewPosition(LCaret, FCaretAtRowEnd);
    if (LOldViewPosition.Row <> FViewPosition.Row) or (LOldViewPosition.Column <> FViewPosition.Column) then
    begin
      Include(FState.Flags, sfCaretChanged);
    end;

  end;

  InvalidateRowLayout;
  FScrollBarsPending := True;
  Invalidate;
end;

procedure TCustomTextEditor.ClearHiddenRanges;
begin
  SetHiddenRanges(nil);
end;

procedure TCustomTextEditor.SetHiddenRangeReveal(const AValue: Boolean);
begin
  if FHiddenRangeReveal = AValue then
  begin
    Exit;
  end;

  FHiddenRangeReveal := AValue;

  // 같은 범위를 다시 준다 — 펼칠 구간을 새 규칙으로 다시 정하고 캐럿을 원문 자리에서 다시 세운다(SetHiddenRanges 가 한다).
  if Length(FHiddenRanges) > 0 then
  begin
    SetHiddenRanges(Copy(FHiddenRanges));
  end;
end;

function TCustomTextEditor.IsLineInHiddenRange(const ALine: Integer): Boolean;
begin
  CreateLineNumbersCache;

  if Length(FHiddenActive) = Length(FHiddenRanges) then
  begin
    for var I := 0 to High(FHiddenRanges) do
    begin
      if FHiddenActive[I] and InRange(ALine, FHiddenRanges[I].FromLine, FHiddenRanges[I].ToLine) then
      begin
        Exit(True);
      end;

    end;

  end;

  Result := False;
end;

function TCustomTextEditor.HiddenRangePixelHeight(const AIndex: Integer): Integer;
begin
  Result := Max(FHiddenRanges[AIndex].HeightLines, 0) * GetLineHeight +
    MulDiv(Max(FHiddenRanges[AIndex].HeightPx96, 0), CurrentPPI, 96);
end;

function TCustomTextEditor.HiddenRangeWanted(const AIndex: Integer): Boolean;
begin
  var LFrom := FHiddenRanges[AIndex].FromLine;
  var LTo := FHiddenRanges[AIndex].ToLine;
  Result := (LFrom >= 0) and (LFrom <= LTo) and (LTo < FLines.Count) and
    ((LTo < FHiddenRevealFrom) or (LFrom > FHiddenRevealTo));
end;

function TCustomTextEditor.HiddenRangeCrossed(const ACurrent: TTextEditorViewPosition; const AY: Integer): Integer;
begin
  Result := -1;

  // 펼치지 않는 모드에서는 범위로 들어가지 않는다 — 건너뛴다.
  if not FHiddenRangeReveal or (Abs(AY) <> 1) or (Length(FHiddenRanges) = 0) or (FLines.Count = 0) then
  begin
    Exit;
  end;

  CreateLineNumbersCache;
  if (Length(FHiddenActive) <> Length(FHiddenRanges)) or (Length(FHiddenZoneShown) <> Length(FHiddenRanges)) then
  begin
    Exit;
  end;

  var LRowCount := FLineNumbers.Count;
  if (ACurrent.Row < 1) or (ACurrent.Row > LRowCount) then
  begin
    Exit;
  end;

  var LLine := GetViewTextLineNumber(ACurrent.Row) - 1;
  var LNextRow := ACurrent.Row + AY;
  var LNextLine: Integer;
  if LNextRow < 1 then
  begin
    LNextLine := -1;
  end
  else
  if LNextRow > LRowCount then
  begin
    LNextLine := FLines.Count;
  end
  else
  begin
    LNextLine := GetViewTextLineNumber(LNextRow) - 1;
  end;

  // 주의: 칸을 놓지 않은 범위(첫 줄이 접힌 것)는 접기 안이다 — 그리로 들어가면 접힌 머리 아래에 표가 혼자 펼쳐진다.
  for var I := 0 to High(FHiddenRanges) do
  begin
    if not FHiddenActive[I] or not FHiddenZoneShown[I] then
    begin
      Continue;
    end;

    var LFrom := FHiddenRanges[I].FromLine;
    var LTo := FHiddenRanges[I].ToLine;
    if AY > 0 then
    begin
      if (LFrom > LLine) and (LTo < LNextLine) and ((Result < 0) or (LFrom < Result)) then
      begin
        Result := LFrom;
      end;

    end
    else
    if (LTo < LLine) and (LFrom > LNextLine) and (LTo > Result) then
    begin
      Result := LTo;
    end;

  end;
end;

function TCustomTextEditor.UpdateHiddenReveal(const ACaretLine: Integer): Boolean;
begin
  Result := False;
  var LFrom := ACaretLine;
  var LTo := ACaretLine;

  // 주의: 선택이 걸친 줄도 펼친다 — 표 안에서 끌어 선택하다 밖으로 나가는 순간 접히면 줄이 통째로 밀려 선택이 튄다.
  if GetSelectionAvailable then
  begin
    LFrom := Min(LFrom, Min(FPosition.SelectionStart.Line, FPosition.SelectionEnd.Line));
    LTo := Max(LTo, Max(FPosition.SelectionStart.Line, FPosition.SelectionEnd.Line));
  end;

  // 펼치지 않는 모드 — 어느 범위에도 닿지 않는 빈 구간으로 둔다(HiddenRangeWanted 가 모두 숨긴다).
  if not FHiddenRangeReveal then
  begin
    LFrom := -1;
    LTo := -2;
  end;

  FHiddenRevealFrom := LFrom;
  FHiddenRevealTo := LTo;

  if Length(FHiddenRanges) = 0 then
  begin
    Exit;
  end;

  if Length(FHiddenActive) <> Length(FHiddenRanges) then
  begin
    Result := True;
  end
  else
  begin
    for var I := 0 to High(FHiddenRanges) do
    begin
      if HiddenRangeWanted(I) <> FHiddenActive[I] then
      begin
        Result := True;

        Break;
      end;

    end;

  end;

  if Result then
  begin
    FLineNumbers.ResetCache := True;
    CreateLineNumbersCache;
    FScrollBarsPending := True;
    Invalidate;
  end;
end;

procedure TCustomTextEditor.ShiftHiddenRanges(const AIndex, ACount: Integer);

  function ShiftLine(const ALine: Integer): Integer;
  begin
    Result := ALine;
    if ACount > 0 then
    begin
      if ALine >= AIndex then
      begin
        Result := ALine + ACount;
      end;

    end
    else
    if ALine >= AIndex - ACount then
    begin
      Result := ALine + ACount;
    end
    else
    if ALine >= AIndex then
    begin
      Result := AIndex;
    end;
  end;

begin
  if (ACount = 0) or (Length(FHiddenRanges) = 0) then
  begin
    Exit;
  end;

  for var I := 0 to High(FHiddenRanges) do
  begin
    var LFrom := FHiddenRanges[I].FromLine;
    var LTo := FHiddenRanges[I].ToLine;
    if (LFrom < 0) or (LFrom > LTo) then
    begin
      Continue;
    end;

    if ACount > 0 then
    begin
      // 주의: 펼친 범위의 바로 아래에 넣은 줄은 범위에 붙인다 — 표 마지막 행 끝에서 Enter 를 치면 새 줄에 캐럿이 서는데,
      //   거기가 범위 밖이면 표가 그 자리에서 접혔다가 다시 훑은 뒤에 펼쳐진다.
      var LRevealed := (I <= High(FHiddenActive)) and not FHiddenActive[I];
      if AIndex <= LFrom then
      begin
        Inc(LFrom, ACount);
        Inc(LTo, ACount);
      end
      else
      if (AIndex <= LTo) or LRevealed and (AIndex = LTo + 1) then
      begin
        Inc(LTo, ACount);
      end;

    end
    else
    begin
      var LDelFrom := AIndex;
      var LDelTo := AIndex - ACount - 1;
      if LDelFrom <= LTo then
      begin
        if LFrom > LDelTo then
        begin
          Inc(LFrom, ACount);
          Inc(LTo, ACount);
        end
        else
        begin
          // 지운 줄과 겹친다 — 남은 줄만 범위로 둔다. 다 지워졌으면 비운다(인덱스는 그대로 — 그리기 콜백이 그것을 쥔다).
          if LFrom >= LDelFrom then
          begin
            LFrom := LDelFrom;
          end;

          if LTo > LDelTo then
          begin
            Inc(LTo, ACount);
          end
          else
          begin
            LTo := LDelFrom - 1;
          end;

          if LTo < LFrom then
          begin
            LFrom := -1;
            LTo := -1;
          end;

        end;

      end;

    end;

    FHiddenRanges[I].FromLine := LFrom;
    FHiddenRanges[I].ToLine := LTo;
  end;

  FHiddenRevealFrom := ShiftLine(FHiddenRevealFrom);
  FHiddenRevealTo := ShiftLine(FHiddenRevealTo);
  FLineNumbers.ResetCache := True;
end;

// [SC] 공유 버퍼 — 줄을 남과 나눠 쓰는가. 묶인 쪽은 FChainedEditor 가 있고, 원본은 자기 줄의 알림 자리를
//   묶인 편집기가 가로챘다(알림의 Data 가 자기가 아니다).
function TCustomTextEditor.IsLinesShared: Boolean;
begin
  Result := Assigned(FChainedEditor) or Assigned(FLines.OnInserted) and (TMethod(FLines.OnInserted).Data <> Pointer(Self));
end;

// [SC] 공유 버퍼 — 다른 편집기가 줄을 넣고 지우면 이 편집기의 캐럿·선택·맨 위 줄 앵커가 그 줄을 따라가게 한다.
//   주의: 묶이지 않은 편집기에서는 아무것도 하지 않는다 — 단독 편집의 캐럿 처리를 한 글자도 바꾸지 않으려는 것이다.
//   편집하는 쪽도 여기를 지나지만, 명령이 끝에서 캐럿을 제 셈으로 다시 놓으므로 결과는 같다(탐침 대조).
procedure TCustomTextEditor.ShiftChainedPositions(const AIndex, ACount: Integer);

  function ShiftLine(const ALine: Integer; out AMovedToStart: Boolean): Integer;
  begin
    Result := ALine;
    AMovedToStart := False;
    if ACount > 0 then
    begin
      if ALine >= AIndex then
      begin
        Result := ALine + ACount;
      end;

    end
    else
    if ALine >= AIndex - ACount then
    begin
      Result := ALine + ACount;
    end
    else
    if ALine >= AIndex then
    begin
      Result := AIndex;
      AMovedToStart := True;
    end;
  end;

  procedure ShiftPosition(var APosition: TTextEditorTextPosition);
  begin
    var LMovedToStart: Boolean;
    APosition.Line := ShiftLine(APosition.Line, LMovedToStart);
    if LMovedToStart then
    begin
      APosition.Char := 1;
    end;

    // 남이 지운 줄 너머에 남은 캐럿은 문서 안으로 끌어온다 — 그대로 두면 그 자리의 입력이 조용히 사라진다.
    if APosition.Line > FLines.Count - 1 then
    begin
      APosition.Line := Max(FLines.Count - 1, 0);
      APosition.Char := 1;
    end;

  end;

begin
  // 빈 문서에 처음 채우는 줄(다시 읽기)은 밀 것이 없다 — 밀면 캐럿이 새 글의 끝으로 간다.
  if (ACount = 0) or (ACount = FLines.Count) or not IsLinesShared then
  begin
    Exit;
  end;

  // 캐럿의 원본은 줄 바꿈이 꺼져 있으면 뷰 위치, 켜져 있으면 FPosition.Text 다(재구축 끝의 ResyncWrapCaret 이
  // 그것으로 뷰를 다시 세운다). 꺼진 쪽은 옛 캐시로 줄을 읽어 옮긴 만큼 행을 옮긴다 — 접힌·숨긴 구간이
  // 사이에 끼면 어림이지만, 다음 캐럿 이동에서 바로잡힌다.
  if not FWordWrap.Active and (FViewPosition.Row >= 1) then
  begin
    var LOldLine := GetViewTextLineNumber(FViewPosition.Row) - 1;
    var LMovedToStart: Boolean;
    var LNewLine := ShiftLine(LOldLine, LMovedToStart);
    LNewLine := Min(LNewLine, Max(FLines.Count - 1, 0));
    FViewPosition.Row := Max(FViewPosition.Row + LNewLine - LOldLine, 1);
    if LMovedToStart or (LNewLine <> ShiftLine(LOldLine, LMovedToStart)) then
    begin
      FViewPosition.Column := 1;
    end;

    if LNewLine <> LOldLine then
    begin
      Include(FState.Flags, sfCaretChanged);
    end;

  end;

  ShiftPosition(FPosition.Text);

  // 접힌 선택(시작 = 끝)은 단독 편집기에서도 낡은 채 두는 값이라 건드리지 않는다 — 편집하는 쪽의 결과가
  // 단독 편집기와 한 글자도 달라지지 않게.
  if not IsSamePosition(FPosition.SelectionStart, FPosition.SelectionEnd) then
  begin
    ShiftPosition(FPosition.SelectionStart);
    ShiftPosition(FPosition.SelectionEnd);
  end;

  // 앵커는 1 기반 글줄이다. 배치를 다시 지을 때 이 글줄로 돌아가므로 앵커만 옮기면 보던 자리가 지켜진다.
  if FScrollAnchor.TextLine >= 1 then
  begin
    var LMovedToStart: Boolean;
    FScrollAnchor.TextLine := ShiftLine(FScrollAnchor.TextLine - 1, LMovedToStart) + 1;
    if LMovedToStart then
    begin
      FScrollAnchor.WrapRow := 0;
    end;

  end;
end;

// [SC] 공유 버퍼 — 나를 원본으로 묶은 편집기를 모두 푼다.
procedure TCustomTextEditor.UnchainDependents;
begin
  if not Assigned(FInstances) then
  begin
    Exit;
  end;

  for var LIndex := FInstances.Count - 1 downto 0 do
  begin
    var LEditor := FInstances[LIndex];
    if LEditor.FChainedEditor = Self then
    begin
      LEditor.RemoveChainedEditor;
    end;

  end;
end;

// [SC] 공유 버퍼 — 나보다 뒤에 같은 줄에 묶인 편집기(내 Chain 처리기를 「앞 처리기」로 보관한 것).
function TCustomTextEditor.FindChainSuccessor: TCustomTextEditor;
begin
  Result := nil;
  if not Assigned(FInstances) then
  begin
    Exit;
  end;

  for var LEditor in FInstances do
  begin
    if (LEditor <> Self) and (TMethod(LEditor.FEvents.OnChainLinesInserted).Data = Pointer(Self)) then
    begin
      Exit(LEditor);
    end;

  end;
end;

function TCustomTextEditor.HiddenRangeAtPixel(const X, Y: Integer; out AIndex: Integer; out ARect: TRect): Boolean;
begin
  AIndex := -1;
  ARect := TRect.Empty;
  Result := False;

  if (Length(FHiddenRanges) = 0) or (X < FLeftMarginWidth) or (X >= TextAreaRight) then
  begin
    Exit;
  end;

  var LLayout := RowLayout;
  var LContentY := Y - PaintTopOffset + FScrollY;
  if (LContentY < 0) or (LLayout.RowCount = 0) then
  begin
    Exit;
  end;

  // 문서 끝의 칸은 마지막 행 글자 아래에 붙는다 — RowAtY 는 그 자리를 마지막 행으로 답한다.
  var LRow := LLayout.RowAtY(LContentY);
  if LContentY >= LLayout.RowTop(LLayout.RowCount) then
  begin
    LRow := LLayout.RowCount;
  end;

  var LTop := LLayout.RowTop(LRow);
  for var LZone in LLayout.ZonesAt(LRow) do
  begin
    if (LContentY >= LTop) and (LContentY < LTop + LZone.Height) then
    begin
      if LZone.ZoneIndex > HIDDEN_ZONE_BASE then
      begin
        Exit;
      end;

      AIndex := HIDDEN_ZONE_BASE - LZone.ZoneIndex;
      var LScreenTop := PaintTopOffset + LTop - FScrollY;
      ARect := Rect(FLeftMarginWidth - FScrollHelper.HorizontalPosition, LScreenTop, ClientWidth,
        LScreenTop + LZone.Height);
      Exit(True);
    end;

    Inc(LTop, LZone.Height);
  end;
end;

procedure TCustomTextEditor.ClearD2DViewZones;
begin
  FViewZones := [];
  ViewZonesChanged; // SC: 픽셀 스크롤 — 배치 무효화(일괄 갱신 중이면 막대 갱신은 미룬다)
end;

// SC: 픽셀 스크롤 — 뷰 존 일괄 갱신. 갱신 중에는 무효화·다시 그리기만 하고 막대 갱신(배치 재구축)은 끝에 한 번.
procedure TCustomTextEditor.BeginViewZoneUpdate;
begin
  Inc(FViewZoneUpdateCount);
end;

// SC: 픽셀 스크롤
procedure TCustomTextEditor.EndViewZoneUpdate;
begin
  if FViewZoneUpdateCount <= 0 then
  begin
    Exit;
  end;

  Dec(FViewZoneUpdateCount);
  if FViewZoneUpdateCount > 0 then
  begin
    Exit;
  end;

  UpdateScrollBars;
  // 막대 갱신이 가드(PaintLock 등)로 빠졌어도 재구축이 옮긴 스크롤은 여기서 알린다
  NotifyScrollYChangedByLayout;
  Invalidate;
end;

// SC: 픽셀 스크롤 — 뷰 존이 바뀐 뒤 공통 처리. 주의: 막대 갱신은 곧바로 하지 않는다 — 막대 갱신은 배치 재구축에
//   더해 줄 수만큼 도는 일(가장 긴 줄 재기)을 하므로, 추가마다 부르면 뷰 존 수 × 줄 수가 된다.
//   감싸지 않았으면 다음 그리기 앞에서, 감쌌으면 EndViewZoneUpdate 에서 한 번 한다.
//   ContentHeight·ScrollY 는 게터가 배치를 지으므로 곧바로 읽어도 맞다.
procedure TCustomTextEditor.ViewZonesChanged;
begin
  InvalidateRowLayout;
  FScrollBarsPending := True;
  Invalidate;
end;

// SC: 픽셀 스크롤 — 배치 재구축(앵커 복원)이 옮긴 스크롤을 한 번 알린다. 주의: 그리기 도중에는 부르지 않는다 —
//   알림 받는 쪽이 다른 편집기를 스크롤하면 그리기가 재진입할 수 있다. 그때는 PaintD2D 가 끝난 뒤 Paint 가 부른다.
procedure TCustomTextEditor.NotifyScrollYChangedByLayout;
begin
  if not FScrollYChangedByLayout or (FPaintingD2D > 0) then
  begin
    Exit;
  end;

  FScrollYChangedByLayout := False;
  if FMinimap.Visible and not FScroll.Dragging then
  begin
    SyncMinimapTopLine;
  end;

  Invalidate;
  DoScroll(sbVertical);
end;

// SC: 픽셀 스크롤 — 뷰 존 px 은 저장하지 않고 쓸 때마다 계산한다. 줌·DPI 가 바뀌어도 줄 높이를 따라가게.
function TCustomTextEditor.ViewZonePixelHeight(const AIndex: Integer): Integer;
begin
  Result := FViewZones[AIndex].HeightLines * GetLineHeight + MulDiv(FViewZones[AIndex].HeightPx96, CurrentPPI, 96);
end;

// SC: 픽셀 스크롤
procedure TCustomTextEditor.InvalidateRowLayout;
begin
  FRowLayoutValid := False;
end;

// SC: 픽셀 스크롤 — 줄 ↔ 픽셀의 유일한 원천. 캐시가 다시 만들어지면 여기도 다시 만든다.
function TCustomTextEditor.RowLayout: TRowLayout;
begin
  CreateLineNumbersCache;
  if not FRowLayoutValid then
  begin
    RebuildRowLayout;
  end;

  Result := FRowLayout;
end;

// SC: 픽셀 스크롤 — 줄 번호 캐시(보이는 행)와 뷰 존으로 행 배치를 다시 짓는다.
procedure TCustomTextEditor.RebuildRowLayout;
begin
  var LRowCount := Max(FLineNumbers.Count, 0);

  // 텍스트 줄(0기반) → 그 줄의 첫 뷰 행(0기반). 접혀 안 보이면 -1.
  var LFirstRow: TArray<Integer>;
  SetLength(LFirstRow, FLines.Count);
  for var I := 0 to High(LFirstRow) do
  begin
    LFirstRow[I] := -1;
  end;

  if Length(FLineNumbers.Cache) > 0 then
  begin
    for var LView := 1 to Min(LRowCount, High(FLineNumbers.Cache)) do
    begin
      var LText := FLineNumbers.Cache[LView] - 1;
      if (LText >= 0) and (LText < Length(LFirstRow)) and (LFirstRow[LText] < 0) then
      begin
        LFirstRow[LText] := LView - 1;
      end;
    end;
  end
  else
  begin
    for var I := 0 to Min(High(LFirstRow), LRowCount - 1) do
    begin
      LFirstRow[I] := I;
    end;
  end;

  // 미리 최대 길이로 잡고 채운 뒤 실제 길이로 줄인다 — 이어 붙이기는 뷰 존 수의 제곱이다.
  var LZones: TRowZones;
  SetLength(LZones, Length(FViewZones) + Length(FHiddenRanges));
  var LZoneCount := 0;

  // [SC] 줄 숨김 범위의 그림 칸 — 범위 다음의 첫 보이는 줄 위(없으면 문서 끝)에, 그 행의 다른 칸보다 <b>먼저</b> 넣는다
  //   (같은 행의 칸은 넣은 차례로 쌓인다 — 숨긴 줄 자리가 그 줄의 코드렌즈보다 위다). 인덱스는 음수로 가른다.
  if Length(FHiddenZoneShown) = Length(FHiddenRanges) then
  begin
    for var I := 0 to High(FHiddenRanges) do
    begin
      if not FHiddenZoneShown[I] then
      begin
        Continue;
      end;

      var LRow := LRowCount;
      for var LNext := FHiddenRanges[I].ToLine + 1 to High(LFirstRow) do
      begin
        if LFirstRow[LNext] >= 0 then
        begin
          LRow := LFirstRow[LNext];

          Break;
        end;

      end;

      var LZone: TRowZone;
      LZone.Row := LRow;
      LZone.Height := HiddenRangePixelHeight(I);
      LZone.ZoneIndex := HIDDEN_ZONE_BASE - I;
      LZones[LZoneCount] := LZone;
      Inc(LZoneCount);
    end;

  end;

  for var I := 0 to High(FViewZones) do
  begin
    var LRow := -1;
    if FViewZones[I].Line >= FLines.Count then
    begin
      LRow := LRowCount;
    end
    else
    if FViewZones[I].Line >= 0 then
    begin
      LRow := LFirstRow[FViewZones[I].Line];
    end;

    if LRow < 0 then
    begin
      // 접힌 줄의 뷰 존은 보이지 않는다
      Continue;
    end;

    var LZone: TRowZone;
    LZone.Row := LRow;
    LZone.Height := ViewZonePixelHeight(I);
    LZone.ZoneIndex := I;
    LZones[LZoneCount] := LZone;
    Inc(LZoneCount);
  end;

  SetLength(LZones, LZoneCount);

  var LVisible := Max(GetVisibleLineCountFresh, 1);
  var LPastEnd := GetPastEndOfFileLines(LVisible) * GetLineHeight;

  // 주의: 앵커 — 옛 배치에서 보던 글줄(FScrollAnchor)과 그 글줄의 글자 윗변에서의 오프셋(FScrollAnchorOffset)을
  //   새 배치에서 복원한다. 뷰 행이 아니라 글줄이다 — 위쪽이 접히면 뷰 행 번호가 통째로 밀려
  //   같은 행 번호가 전혀 다른 글줄을 가리킨다. 옛 줄 번호 캐시는 여기 올 때 이미 새것으로
  //   바뀌어 있을 수 있으므로 글줄은 SyncTopLineFromScrollY 가 적어 둔 값을 쓴다.
  // SC: 픽셀 스크롤 — 앵커를 글줄로(원장 결정). 오프셋은 행 윗변이 아니라 글자 윗변 기준이다 — 행 윗변 기준이면
  //   맨 위 행 위 칸(코드렌즈·빗금)을 지웠다 넣을 때마다 칸 높이만큼 잘려 화면이 튄다.
  // [SC] 가변 행 높이 — 행은 제 글줄의 배율을 따른다(줄 바꿈의 이어지는 행도 같은 배율). 배율이 없으면 균일.
  var LRowHeights: TArray<Integer> := nil;
  if (Length(FLineScales) > 0) and (Length(FLineScales) = FLines.Count) then
  begin
    SetLength(LRowHeights, LRowCount);
    for var LView := 0 to LRowCount - 1 do
    begin
      var LText := LView;
      if LView + 1 <= High(FLineNumbers.Cache) then
      begin
        LText := FLineNumbers.Cache[LView + 1] - 1;
      end;

      LRowHeights[LView] := ScaledRowHeight(LineScale(LText));
    end;

  end;

  var LOldScrollY := FScrollY;
  FRowLayout.Build(LRowCount, GetLineHeight, LZones, LPastEnd, LRowHeights);
  FRowLayoutValid := True;
  FRowLayoutHorizontalReserved := FScrollHelper.HorizontalNeeded and not IsScrollAutoHide;

  var LAnchorRow := TRowLayout.RowOfAnchor(FLineNumbers.Cache, FRowLayout.RowCount, FScrollAnchor);
  // 칸 안이면 음수 — 새 칸 높이와 글자 한 줄 안으로 자른다. 넘치면 다음 행이 맨 위가 된다.
  var LAnchorHeight := GetLineHeight;
  if FRowLayout.HasRowHeights then
  begin
    LAnchorHeight := FRowLayout.RowHeight(LAnchorRow);
  end;

  var LSub := EnsureRange(FScrollAnchorOffset, -FRowLayout.ZoneHeightAbove(LAnchorRow), LAnchorHeight - 1);
  FScrollY := EnsureRange(FRowLayout.RowTextTop(LAnchorRow) + LSub, 0, GetMaxScrollY);
  SyncTopLineFromScrollY(True);

  // 알림은 여기서 하지 않는다 — 그리기 도중일 수 있다. 안전한 지점(막대 갱신 끝·일괄 갱신 끝·그리기 뒤)에서 한 번.
  if FScrollY <> LOldScrollY then
  begin
    FScrollYChangedByLayout := True;
  end;
end;

// SC: 픽셀 스크롤
function TCustomTextEditor.GetContentHeight: Integer;
begin
  Result := RowLayout.ContentHeight;
end;

// SC: 픽셀 스크롤 — ViewPositionToPixels·GetRowCountFromPixel 과 같은 위 여백 셈. 셋이 어긋나면 캐럿이 글자와 따로 논다.
function TCustomTextEditor.PaintTopOffset: Integer;
begin
  Result := CEDITOR_TOP_MARGIN;
  if IsRulerVisible then
  begin
    Inc(Result, FRuler.Height);
  end;
end;

// SC: 픽셀 스크롤
function TCustomTextEditor.RowPaintTop(const ALayout: TRowLayout; const AViewRow0: Integer): Integer;
begin
  Result := PaintTopOffset + ALayout.RowTop(AViewRow0) - FScrollY;
end;

// SC: 픽셀 스크롤 — 그리기 루프의 LY. 뷰 존 높이를 손으로 더하지 않는다 — 배치 층이 이미 넣었다.
function TCustomTextEditor.RowPaintY(const ALayout: TRowLayout; const AViewRow0: Integer): Integer;
begin
  Result := PaintTopOffset + ALayout.RowTextTop(AViewRow0) - FScrollY;
end;

// SC: 픽셀 스크롤 — 가시 판정도 배치 층에서. 그리기 루프의 시작 행(RowAtY(FScrollY))과 같은 셈이다.
function TCustomTextEditor.IsViewRowOnScreen(const AViewRow1: Integer): Boolean;
begin
  var LLayout := RowLayout;
  var LFirstRow := LLayout.RowAtY(FScrollY) + 1;
  var LLastRow := LLayout.RowAtY(FScrollY + GetTextAreaHeight) + 1;
  Result := (AViewRow1 >= LFirstRow) and (AViewRow1 <= LLastRow);
end;

// SC: 픽셀 스크롤 — 원본 루프 안의 뷰 존 그리기를 떼어 왔다. 칸 사각형 하나가 기준이라 칸 높이가 바뀌어도 따라간다.
procedure TCustomTextEditor.PaintD2DViewZones(const AZones: TRowZones; const ATop, ATextX0: Integer);
begin
  var LZTop := ATop;
  for var LRowZone in AZones do
  begin
    var LIndex := LRowZone.ZoneIndex;
    // 칸의 논리 사각형 — 가로 스크롤을 반영한 x. 콜백에는 이것을 그대로 넘긴다.
    var LRect := Rect(ATextX0, LZTop, ClientWidth, LZTop + LRowZone.Height);
    // 주의: 그리는 자리는 글자 영역으로 자른다 — 가로 스크롤하면 LRect 왼쪽이 거터 밑으로, 오른쪽은 세로 막대·
    //   미니맵 밑으로 들어간다. 칸 전체를 채우는 그림(비교 화면의 빗금)이 그 위로 번지지 않게 한다.
    var LClip := Rect(Max(ATextX0, FLeftMarginWidth), LRect.Top, TextAreaRight, LRect.Bottom);
    // zone 띠 배경은 에디터 배경 그대로 둔다 — 끝까지 ActiveLine 색으로 칠하면
    // 띠 전체가 한 줄 강조처럼 보여 시야를 방해한다(버튼 칩은 자체 배경 보유).
    D2D.PushClip(LClip);
    try
      if LIndex <= HIDDEN_ZONE_BASE then
      begin
        // [SC] 줄 숨김 범위의 그림 칸
        var LRange := HIDDEN_ZONE_BASE - LIndex;
        if (LRange <= High(FHiddenRanges)) and Assigned(FHiddenRanges[LRange].Paint) then
        begin
          FHiddenRanges[LRange].Paint(D2D, LRect);
        end;

      end
      else
      if Assigned(FViewZones[LIndex].Paint) then
      begin
        FViewZones[LIndex].Paint(D2D, LRect);
      end
      else
      if Length(FViewZones[LIndex].Actions) > 0 then
      begin
        // 클릭 가능한 액션 버튼(Monaco 인라인 액션). 스타일/호버 반영, 영역 저장(히트테스트).
        var LLensBg := FColors.SelectionBackground;
        if FCodeLensStyle.Background <> TColors.SysNone then
        begin
          LLensBg := FCodeLensStyle.Background;
        end;
        var LLensBc := FColors.LeftMarginLineNumbers;
        if FCodeLensStyle.Border <> TColors.SysNone then
        begin
          LLensBc := FCodeLensStyle.Border;
        end;
        var LLensTx := FColors.EditorForeground;
        if FCodeLensStyle.Text <> TColors.SysNone then
        begin
          LLensTx := FCodeLensStyle.Text;
        end;
        var LLensHBg := FColors.SelectionBackground;
        if FCodeLensStyle.HoverBackground <> TColors.SysNone then
        begin
          LLensHBg := FCodeLensStyle.HoverBackground;
        end;
        var LLensHTx := FColors.SelectionForeground;
        if FCodeLensStyle.HoverText <> TColors.SysNone then
        begin
          LLensHTx := FCodeLensStyle.HoverText;
        end;

        // SC: 픽셀 스크롤 — 칩은 칸 사각형 기준이다. 칸 높이 = 한 줄 + 논리 10px(AddD2DCodeLens) 이므로
        //   위아래 여백 각 논리 5px 을 빼면 칩이 한 줄 높이가 된다. 옛 코드는 고정 5px 을 박아 배율에서 어긋났다.
        var LPadY := MulDiv(5, FCurrentPPI, 96);
        var LPadX := MulDiv(6, FCurrentPPI, 96);
        var LBx := ATextX0 + MulDiv(4, FCurrentPPI, 96);
        for var LAi := 0 to High(FViewZones[LIndex].Actions) do
        begin
          var LCap := FViewZones[LIndex].Actions[LAi].Caption;
          var LBw := FD2DRenderer.TextWidth(LCap) + 2 * LPadX;
          var LBtn := Rect(LBx, LRect.Top + LPadY, LBx + LBw, LRect.Bottom - LPadY);
          var LHovered := (LIndex = FHoverLensZone) and (LAi = FHoverLensAction);

          if LHovered then
          begin
            D2D.FillRect(LBtn, LLensHBg, 1.0);
          end
          else
          begin
            D2D.FillRect(LBtn, LLensBg, FCodeLensStyle.BackgroundAlpha);
          end;

          D2D.DrawLine(LBtn.Left, LBtn.Top, LBtn.Right, LBtn.Top, LLensBc);
          D2D.DrawLine(LBtn.Left, LBtn.Bottom, LBtn.Right, LBtn.Bottom, LLensBc);
          D2D.DrawLine(LBtn.Left, LBtn.Top, LBtn.Left, LBtn.Bottom, LLensBc);
          D2D.DrawLine(LBtn.Right, LBtn.Top, LBtn.Right, LBtn.Bottom, LLensBc);
          var LLensTxColor := LLensTx;
          if LHovered then
          begin
            LLensTxColor := LLensHTx;
          end;

          { 주의: 칩 안에서 세로 가운데 — 렌더러는 위쪽 정렬(NEAR)이라 글자가 [0, InkBottom] 만 차지하고 줄 간격으로
            늘어난 몫은 전부 아래에 남는다. 칩 윗변에 그대로 그리면 글자가 위로 치우쳤다(실측 2026-10-03). }
          var LTextY := LBtn.Top + (LBtn.Height - Round(FD2DRenderer.InkBottom)) div 2;
          FD2DRenderer.DrawText(LCap, LBx + LPadX, LTextY, LLensTxColor);
          // 히트테스트용. SC: 픽셀 스크롤 — 보이는 부분(글자 영역·칸 클립 안)만 적어 거터·룰러 밑으로 잘린 부분은 누를 수 없게 한다.
          FViewZones[LIndex].Actions[LAi].Bounds := TRect.Intersect(LBtn,
            Rect(LClip.Left, PaintTopOffset, LClip.Right, TextAreaBottom));
          LBx := LBx + LBw + LPadX;
        end;
      end
      else
      begin
        FD2DRenderer.DrawText(FViewZones[LIndex].Text, ATextX0 + 4, LZTop + 1, FColors.LeftMarginLineNumbers);
      end;
    finally
      D2D.PopClip;
    end;

    Inc(LZTop, LRowZone.Height);
  end;
end;

function TCustomTextEditor.PaintD2D: Boolean;

  // 폴딩 글리프 박스([-]/[+]) — 2컬럼 폴딩 거터의 바깥(--@region)/안쪽(SQL 문장) 컬럼이 공유.
  // ACenterX 중심·한 변 ABoxSize 의 정사각 박스(GDI PaintMark msSquare 시각 일치), ACollapsed=True 면 [+].
  procedure DrawFoldGlyph(const ACenterX, ATop, ALineHeight, ABoxSize: Integer; const ACollapsed: Boolean;
    const AColor: TColor);
  begin
    var LBoxL := ACenterX - (ABoxSize shr 1);
    var LBoxR := LBoxL + ABoxSize;
    var LBoxTop := ATop + ((ALineHeight - ABoxSize) shr 1) + 1;
    var LBoxBottom := LBoxTop + ABoxSize - 1;

    D2D.DrawLine(LBoxL, LBoxTop, LBoxR, LBoxTop, AColor);
    D2D.DrawLine(LBoxL, LBoxBottom, LBoxR, LBoxBottom, AColor);
    D2D.DrawLine(LBoxL, LBoxTop, LBoxL, LBoxBottom, AColor);
    D2D.DrawLine(LBoxR, LBoxTop, LBoxR, LBoxBottom, AColor);

    // 가운데 가로선(-), 접힘 상태면 세로선 추가([+])
    var LBoxCy := LBoxTop + ((LBoxBottom - LBoxTop) shr 1);
    D2D.DrawLine(LBoxL + ABoxSize div 4, LBoxCy, LBoxR - ABoxSize div 4, LBoxCy, AColor);

    if ACollapsed then
    begin
      D2D.DrawLine(LBoxL + (ABoxSize shr 1), LBoxTop + ABoxSize div 4, LBoxL + (ABoxSize shr 1),
        LBoxBottom - ABoxSize div 4, AColor);
    end;
  end;

begin
  { rbD2D 페인트. SC 캔버스(TD2DCanvas, DCRT)에 렌더 — 생명주기는 상속 BeginD2DPaint/EndDraw.
    좌표는 GDI 폭 모델(GetTokenWidth), DirectWrite 는 그 위치에 글리프 렌더(문자별). }
  Result := False;
  if FD2DRenderer = nil then
    Exit;

  FPaintHelper.SetBaseFont(FFonts.Text); // GetTokenWidth/CharWidth 측정용 폰트 설정

  // SC 캔버스 D2D 페인트 시작(폼의 프레임에 얹힌다). 실패 시 GDI 폴백.
  if not BeginD2DPaint then
    Exit;

  // 좌표는 논리 단위다. 렌더타깃은 창 전체의 것이라 DPI 를 바꾸지 않는다: 바꾸면 뒤에 그리는 컨트롤이 100% 배율로 나온다.
  FD2DRenderer.SetTarget(D2D.RenderTarget);

  // GDI 렌더와 동일 폰트(FFonts.Text). 크기는 픽셀 em(Abs(Height))을 DIP 로.
  var LSizeDip: Single := Abs(FFonts.Text.Height);
  if LSizeDip = 0 then
    LSizeDip := FFonts.Text.Size * 96 / 72;
  FD2DRenderer.SetFont(FFonts.Text.Name, LSizeDip, FFonts.Text.Style);

  FD2DRenderer.BeginDraw; // 클립 초기화 + ALIASED(선 선명)
  try
    // 배경/전경은 에디터 시맨틱 색(FColors). TControl.Color 가 아님(검정 방지).
    FD2DRenderer.Clear(FColors.EditorBackground);

    var LLineHeight := LineHeight;
    if LLineHeight <= 0 then
      LLineHeight := 1;
    FD2DRenderer.SetLineHeight(LLineHeight); // 줄 박스 세로 중앙 정렬(GDI 일치)
    // [SC] 가변 행 높이 — 행 루프는 LLineHeight 를 그 행의 높이로 바꿔 쓴다. 루프가 끝나면 이것으로 되돌린다.
    var LBaseLineHeight := LLineHeight;

    // SC: 픽셀 스크롤 — 상단 여백 + 룰러는 PaintTopOffset 한 곳에서 센다(캐럿·히트테스트·행 Y 와 같은 셈).
    var LTopOffset := PaintTopOffset;

    // 콘텐츠 가로 스크롤 원점(거터는 고정, 텍스트/선택/캐럿만 스크롤). GDI 와 동일.
    var LTextX0 := FLeftMarginWidth - FScrollHelper.HorizontalPosition;
    var LCharWidth := FPaintHelper.CharWidth;
    if LCharWidth <= 0 then
      LCharWidth := 1;

    // 좌측 거터 배경 (Task 5)
    D2D.FillRect(Rect(0, 0, FLeftMarginWidth - FGutterGap, ClientHeight), FColors.LeftMarginBackground);

    // 상단 룰러 (GDI PaintRuler 일치) — 숫자는 룰러 폰트로 잠시 전환 후 텍스트 폰트 복원
    if IsRulerVisible then
    begin
      var LRulerBottom := FRuler.Height - 1;
      D2D.FillRect(Rect(0, 0, ClientWidth, LRulerBottom), FColors.RulerBackground);
      D2D.DrawLine(0, LRulerBottom, ClientWidth, LRulerBottom, FColors.RulerBorder);

      var LRulerCaretX := RulerCaretX; // SC: 줄 바꿈 — 행 기준 X
      if (roShowSelection in FRuler.Options) and GetSelectionAvailable then
      begin
        var LRsX := RulerSelectionStartX; // SC: 줄 바꿈 — 캐럿 X 와 같은 좌표계
        D2D.FillRect(Rect(Min(LRsX, LRulerCaretX), 0, Max(LRsX, LRulerCaretX), LRulerBottom),
          FColors.RulerSelection);
      end;

      var LLongY := LRulerBottom - 4;
      var LShortY := LRulerBottom - 2;
      var LCharsBeforeView := FScrollHelper.HorizontalPosition div LCharWidth;
      var LLeft := FLeftMarginWidth - FScrollHelper.HorizontalPosition mod LCharWidth;

      var LRulerSizeDip: Single := Abs(FFonts.Ruler.Height);
      if LRulerSizeDip = 0 then
        LRulerSizeDip := FFonts.Ruler.Size * 96 / 72;
      FD2DRenderer.SetFont(FFonts.Ruler.Name, LRulerSizeDip, FFonts.Ruler.Style);

      for var LRulerIdx := LCharsBeforeView to FScrollHelper.PageWidth div LCharWidth + LCharsBeforeView + 10 do
      begin
        var LTickY := LShortY;
        if LRulerIdx mod 10 = 0 then
        begin
          LTickY := LLongY;
          var LNumStr := LRulerIdx.ToString;
          FD2DRenderer.DrawText(LNumStr, LLeft - (LNumStr.Length * LCharWidth) div 2, 0, FColors.RulerNumbers);
        end;
        D2D.DrawLine(LLeft, LTickY, LLeft, LRulerBottom, FColors.RulerLines);
        Inc(LLeft, LCharWidth);
      end;

      D2D.DrawLine(LRulerCaretX, 0, LRulerCaretX, LRulerBottom, FColors.RulerLines);
      FD2DRenderer.SetFont(FFonts.Text.Name, LSizeDip, FFonts.Text.Style); // 텍스트 폰트 복원
    end;

    CreateLineNumbersCache; // 뷰→텍스트 매핑 캐시 최신화(폴딩 반영; rbD2D 는 GDI 경로 미실행)

    // === 2컬럼 폴딩 거터 기하 + --@region 목록(행 불변 — 루프 밖 1회 계산, 페인터 핫패스) ===
    // 바깥 컬럼 = --@region(이름 있는 사용자 fold, TreeLineVisible=False), 안쪽 컬럼 = SQL 문장 폴딩.
    // 중심은 거터 폭 비례(0.27/0.73), 박스 한 변은 기준폭 30 비례 상한(11px@30) — 좁은 거터(기본
    // 14~20px)에서는 안쪽 중심이 우측 패딩 경계로 클램프되어 기존 단일 컬럼 위치·박스와 픽셀 일치한다.
    var LFoldLeft := FLeftMarginWidth - FGutterGap - FCodeFolding.GetWidth; // 폴딩 거터 좌단(빈 띠 제외)

    // 폴딩 컬럼 배경을 전체 높이로 먼저 칠한다. 행 루프의 per-line fill(아래)은 콘텐츠 줄에만
    // 적용되어, 마지막 행 이후 이 컬럼이 base LeftMarginBackground 로 남아 색 seam 이 생기던 것을
    // 방지한다(거터 배경을 균일하게 유지).
    // 주의: 위 끝은 LTopOffset 이 아니라 <룰러 바로 아래>다 — 상단 여백(CEDITOR_TOP_MARGIN) 띠를 빼면
    //   그 4px 만 base LeftMarginBackground 로 남아, 두 색이 다른 테마(SCCodeEditor: bg / bg.secondary)에서
    //   본문 좌상단에 거터색 조각이 뜬다(사용자 지적 2026-10-14).
    if FCodeFolding.Visible then
    begin
      D2D.FillRect(Rect(LFoldLeft, LTopOffset - CEDITOR_TOP_MARGIN, FLeftMarginWidth - FGutterGap, ClientHeight),
        FColors.CodeFoldingBackground);
    end;

    var LFoldPadR := FLeftMarginWidth - FGutterGap - FCodeFolding.Padding;  // 박스/└ 우측 한계(배타)
    var LFoldBox := 0;   // 글리프 박스 한 변
    var LInnerCx := 0;   // 안쪽 컬럼(문장) 중심 X
    var LOuterCx := 0;   // 바깥 컬럼(region) 중심 X
    var LRegionFolds: TArray<TTextEditorCodeFoldingRange> := nil; // --@region 프리빌드 목록
    var LRegionCount := 0;

    if FCodeFolding.Visible then
    begin
      var LFoldGutterW := FCodeFolding.GetWidth;
      var LFoldPadL := LFoldLeft + FCodeFolding.Padding;

      LFoldBox := (LFoldPadR - 1) - LFoldPadL; // 기존 단일 컬럼 박스 공식(GDI msSquare)
      var LFoldBoxCap := Max(11, MulDiv(11, LFoldGutterW, 30)); // 기준폭 30(SQL 2컬럼) 비례 — DPI/줌 추종

      if LFoldBox > LFoldBoxCap then
      begin
        LFoldBox := LFoldBoxCap;
      end;

      LOuterCx := LFoldLeft + Round(LFoldGutterW * 0.27);
      LInnerCx := LFoldLeft + Round(LFoldGutterW * 0.73);

      // 박스가 패딩 경계를 벗어나지 않게 중심 클램프(좁은 거터 = 기존 단일 컬럼 중심으로 수렴)
      var LBoxHalfL := LFoldBox shr 1;

      if LInnerCx + (LFoldBox - LBoxHalfL) > LFoldPadR - 1 then
      begin
        LInnerCx := (LFoldPadR - 1) - (LFoldBox - LBoxHalfL);
      end;

      if LOuterCx - LBoxHalfL < LFoldPadL then
      begin
        LOuterCx := LFoldPadL + LBoxHalfL;
      end;

      if LOuterCx > LInnerCx then
      begin
        LOuterCx := LInnerCx; // 거터가 매우 좁으면 두 컬럼이 한 컬럼으로 수렴(기존 모양)
      end;

      // --@region 목록 프리빌드 — 행 루프는 이 목록만 O(region 수) 스캔한다.
      // RangeToLine[] 단일 슬롯(문장 ToLine 과 충돌 가능)에 의존하지 않아 끝 코너 판정이 안전하다.
      var LAllFolds := FCodeFoldings.AllRanges;

      if Assigned(LAllFolds) and (LAllFolds.AllCount > 0) then
      begin
        SetLength(LRegionFolds, LAllFolds.AllCount);

        for var LRi := 0 to LAllFolds.AllCount - 1 do
        begin
          var LRg := LAllFolds[LRi];

          if Assigned(LRg) and not LRg.TreeLineVisible and not LRg.ParentCollapsed and
            (LRg.FromLine > 0) and (LRg.FromLine < LRg.ToLine) then
          begin
            LRegionFolds[LRegionCount] := LRg;
            Inc(LRegionCount);
          end;
        end;
      end;
    end;

    { 주의: <b>빈 문서에도 「1」은 나온다.</b> 아래 행 루프는 <c>FLineNumbers.Count</c> 가 0 이면
      <b>한 번도 돌지 않아</b> 거터가 통째로 비었다 — 캐럿은 1행에 서 있는데 번호가 없어
      「새 문서를 열면 거터가 고장난다」로 읽힌다(사용자 지적 2026-09-08).
      주의: 편집기는 글자가 없어도 <b>줄 하나</b>를 가진다. 루프 조건을 느슨하게 푸는 대신
      여기서 그 한 줄만 그린다 — 조건을 건드리면 접힌 줄이 딸려 나온다(루프 주석 참조). }
    if (FLines.Count = 0) and FLeftMargin.LineNumbers.Visible then
    begin
      var LEmptyNum := FLeftMargin.FormatLineNumber(1);

      if LEmptyNum <> '' then
      begin
        var LEmptyCw := FLeftMarginCharWidth;

        if LEmptyCw <= 0 then
        begin
          LEmptyCw := LCharWidth;
        end;

        var LEmptyRight := FLeftMargin.GetWidth - FLeftMargin.LineState.Width - 1 - LEmptyCw;

        FD2DRenderer.DrawText(LEmptyNum, LEmptyRight - FD2DRenderer.TextWidth(LEmptyNum),
          LTopOffset + FLineSpacing div 2, FColors.LeftMarginLineNumbers);
      end;
    end;

    { 주의: <b>물결 밑줄은 모아 두었다가 줄 루프가 <u>끝난 뒤</u> 그린다.</b> 물결은 글자 밑에
        서야 하는데 그 자리가 제 줄 상자 밖(아랫줄의 윗머리)이라, 줄 안에서 그리면
        <b>다음 줄이 제 배경을 칠하면서 지운다</b>. 배경색이 같을 땐 안 보이다가 캐럿이
        아랫줄로 가는 순간 <b>활성 줄 강조에 덮여 사라진다</b>(실측 2026-09-15). }
    var LWaves: TArray<TTextEditorWaveSegment> := nil;
    var LWaveCount := 0;

    // SC: 픽셀 스크롤 — ScrollY 가 걸친 행부터 글자 영역 아래까지 그린다. 첫 행은 위가 잘려 보일 수 있다.
    //   주의: 배치는 별도 문장으로 먼저 확정한다 — 재구축이 FScrollY 를 옮길 수 있어 그 뒤에 읽어야 한다.
    var LLayout := RowLayout;
    var LTop := LLayout.RowAtY(FScrollY) + 1; // 1-base 뷰 라인(원본 루프 변수와 같은 뜻)
    var LTextBottom := LTopOffset + GetTextAreaHeight;
    // SC: 픽셀 스크롤 — 이번에 그리지 않는(화면 밖) 코드렌즈 단추가 지난 자리로 눌리지 않게 비워 둔다.
    //   그려지는 단추만 PaintD2DViewZones 가 다시 채운다.
    for var LZi := 0 to High(FViewZones) do
    begin
      for var LAi := 0 to High(FViewZones[LZi].Actions) do
      begin
        FViewZones[LZi].Actions[LAi].Bounds := TRect.Empty;
      end;
    end;

    // 거터까지 이 클립 안이어야 부분 행이 룰러·위 여백으로 삐져나오지 않는다. 안쪽 클립은 D2D 가 교집합으로 쌓는다.
    // SC: 줄 바꿈 — 한 줄의 이어지는 행들은 같은 글·오프셋을 쓴다. 줄이 바뀔 때만 다시 구한다.
    var LOffsetsLine := -1;
    var LCacheText := '';
    var LCacheOffsets: TArray<Integer> := nil;
    var LCacheConcealed := False;
    var LCacheConcealSpans: TTextEditorConcealSpans := nil; // [SC] 대체 글자 — EndConceal 뒤에도 글자 루프가 본다
    var LCacheColFold: TTextEditorCodeFoldingRange := nil;

    D2D.PushClip(Rect(0, LTopOffset, ClientWidth, LTextBottom));
    try
      for var LRow := 0 to FLineNumbers.Count - LTop do
      begin
        var LViewRow0 := LTop + LRow - 1; // 0-base 뷰 행
        var LRowTopY := RowPaintTop(LLayout, LViewRow0);
        if LRowTopY >= LTextBottom then
        begin
          Break;
        end;

        // 표시행 → 실제 텍스트 줄(코드폴딩 collapsed 영역 건너뜀)
        var LIndex := GetViewTextLineNumber(LTop + LRow) - 1; // 0-base 텍스트 줄
        if (LIndex < 0) or (LIndex >= FLines.Count) then
        begin
          Continue;
        end;

        // SC: 픽셀 스크롤 — 이 행 위 뷰 존 칸(LRowTopY..LY)을 먼저 그리고, 글자는 배치 층이 준 Y 에 둔다.
        PaintD2DViewZones(LLayout.ZonesAt(LViewRow0), LRowTopY, LTextX0);
        var LY := RowPaintY(LLayout, LViewRow0);
        // 줄 상자 내 텍스트 수직 중앙 정렬 — LineSpacing 을 위/아래로 나눠 텍스트가 위로
        // 치우쳐 보이는 현상을 보정한다(배경 fill 은 LY 유지, 글리프/번호만 LTextY 사용).
        var LTextY := LY + FLineSpacing div 2;
        // [SC] 가변 행 높이 — 이 행의 높이·글자 배율. 주의: 아래의 행 칠하기(배경·선택·거터·클립)는 전부 LLineHeight 를
        //   읽으므로 여기서 한 번 바꾸면 따라온다. 균일 배치면 LBaseLineHeight 그대로다.
        if LLayout.HasRowHeights then
        begin
          LLineHeight := LLayout.RowHeight(LViewRow0);
        end;

        var LRowScale := LineScale(LIndex);

        // SC: 줄 바꿈 — 같은 줄의 이어지는 행이면 앞 행에서 구한 글·오프셋을 그대로 쓴다.
        if LIndex <> LOffsetsLine then
        begin
          LOffsetsLine := LIndex;
          LCacheText := FLines[LIndex];

          // collapsed 폴딩 헤더면 "open..close" 요약 텍스트로 대체(GDI 일치). 마크용으로 LColFold 보관.
          LCacheColFold := nil;
          if IsCodeFoldingVisible then
          begin
            var LCf := CodeFoldingCollapsableFoldRangeForLine(LIndex + 1);
            if (LCf <> nil) and LCf.Collapsed and not LCf.ParentCollapsed then
            begin
              LCacheColFold := LCf;
              LCacheText := D2DCollapsedFoldText(LCacheColFold);
            end;
          end;

          { conceal — 감춘 글자를 폭 0 으로 재 둔다. 여기 한 번이면 글리프·선택·칩 배경·
            찾은 글 강조·물결 밑줄이 <전부> LOffsets 를 쓰므로 저절로 따라온다.
            주의: 리거처 오프셋은 DirectWrite 셰이핑이라 conceal 을 모른다 — 감춘 줄만 셀그리드로 잰다.
            주의: 리거처 모드: DirectWrite 셰이핑 기준 오프셋(HitTest), 아니면 GDI 폭 모델 셀그리드. }
          LCacheConcealed := BeginConceal(LIndex, LCacheText);
          LCacheConcealSpans := FConcealSpans; // [SC]
          try
            // SC: 줄 바꿈 — 켜져 있으면 리거처 오프셋을 쓰지 않는다. 나누기가 셀그리드 오프셋으로 끊었다.
            // [SC] 큰 줄(LineScale)도 셀그리드다 — 리거처 경로는 줄 레이아웃을 그대로 그려 키울 수 없다.
            if FD2DLigatures and not LCacheConcealed and not FWordWrap.Active and (LineScale(LIndex) = 1) then
            begin
              LCacheOffsets := FD2DRenderer.LineCharOffsets(LCacheText);
            end
            else
            begin
              LCacheOffsets := D2DLineOffsets(LIndex, LCacheText);
            end;
          finally
            EndConceal;
          end;

        end;

        var LText := LCacheText;
        var LColFold := LCacheColFold;
        var LOffsets := LCacheOffsets;
        var LConcealed := LCacheConcealed;
        var LConcealSpans := LCacheConcealSpans; // [SC]

        // SC: 줄 바꿈 — 이 행이 그릴 구간 [LSegStart, LSegEnd) 과 가로 이동. 꺼져 있으면 줄 전체·이동 0 이라
        //   아래 셈이 원래와 같다. LRowX0 은 글자 X 원점(가이드·뷰 존처럼 줄 기준인 것은 LTextX0 그대로).
        var LSegStart: Integer;
        var LSegLength: Integer;
        var LXShift: Integer;
        var LIsFirstRow: Boolean;
        var LIsLastRow: Boolean;
        RowPaintSegment(LViewRow0, LIndex, LOffsets, LSegStart, LSegLength, LXShift, LIsFirstRow, LIsLastRow);
        var LSegEnd := LSegStart + LSegLength;
        // [SC] 줄 들여 그리기(OnLineInset) — 글자·선택·감춤 대체 글이 LRowX0 을 따르므로 여기 한 번 더하면 된다.
        var LRowX0 := LTextX0 + LXShift + LineInsetPx(LIndex);
        var LIsWrappedRow := not (LIsFirstRow and LIsLastRow);

        // === 거터(고정 좌표, 스크롤 영향 없음) ===
        // 활성 줄 거터 배경 강조(GDI PaintLineNumbers 일치)
        if (LIndex = TextPosition.Line) and FActiveLine.Visible and
          (FColors.LeftMarginActiveLineBackground <> TColors.SysNone) then
        begin
          var LGutterBg := FColors.LeftMarginActiveLineBackgroundUnfocused;
          if Focused then
          begin
            LGutterBg := FColors.LeftMarginActiveLineBackground;
          end;

          D2D.FillRect(Rect(0, LY, FLeftMarginWidth - FGutterGap, LY + LLineHeight), LGutterBg);
        end;

        { [SC] 파생이 표시 칸에 덧그릴 기회 — <b>북마크보다 먼저</b>다(DoPaintLineGutter 주석).
          주의: 조건이 <c>RealLeftMarginWidth</c> 와 <b>같아야</b> 한다: 셋 중 하나라도 켜져 있어야
            그 폭이 실제로 잡혀 있고, 아니면 그릴 자리가 없다(넘겨 주면 본문을 파고든다). }
        // SC: 줄 바꿈 — 줄 하나에 붙는 표식이라 이어지는 행에는 그리지 않는다(아래 책갈피·줄 번호·접기 글리프도).
        if LIsFirstRow and FLeftMargin.Visible and (FLeftMargin.MarksPanel.Visible or FLeftMargin.Bookmarks.Visible or
          FLeftMargin.Marks.Visible) then
        begin
          DoPaintLineGutter(LIndex + 1,
            Rect(0, LY, FLeftMargin.MarksPanel.Width, LY + LLineHeight));
        end;

        // 북마크/마커 (GDI PaintMarks 대응 — 네이티브 D2D 글리프: 색 박스 + 번호).
        // 매칭 규약: GDI 와 동일하게 Mark.Line(0-base) = LIndex.
        if LIsFirstRow and FLeftMargin.MarksPanel.Visible and FLeftMargin.Bookmarks.Visible then // SC: 줄 바꿈
        begin
          var LMpW := FLeftMargin.MarksPanel.Width;

          // 커스텀 마커(배경색 박스) — 북마크보다 먼저(아래 깔기)
          for var LMi := 0 to FMarkList.Count - 1 do
          begin
            var LMk := FMarkList.Items[LMi];
            if LMk.Visible and (LMk.Line = LIndex) and (LMk.Background <> TColors.SysNone) then
              D2D.FillRect(Rect(2, LY + 2, LMpW - 2, LY + LLineHeight - 2), LMk.Background);
          end;

          // 북마크(리본색 박스 + 번호)
          for var LBi := 0 to FBookmarkList.Count - 1 do
          begin
            var LBm := FBookmarkList.Items[LBi];
            if LBm.Visible and (LBm.Line = LIndex) then
            begin
              var LBmColor := TColor($00C08000);
              if FColors.MinimapBookmark <> TColors.SysNone then
              begin
                LBmColor := FColors.MinimapBookmark;
              end;
              var LBmX := FLeftMargin.Bookmarks.LeftMargin;

              // 주의: <b>메뉴의 단축키 캡과 같은 모양</b>으로 그린다(사용자 지시 2026-09-09).
              //   원·둥근 사각형을 거쳐 여기 왔다: 거터의 번호는 「누르는 키」와 짝이므로
              //   (<c>Ctrl+Shift+1</c> 로 찍고 <c>Ctrl+1</c> 로 간다) 메뉴에서 그 키를 보여 주는
              //   모양과 같아야 <b>같은 것</b>으로 읽힌다. 색과 크기·그림자는
              //   <see cref="DrawShortcutText"/> 한 곳이 정하므로 메뉴와 저절로 맞는다.
              // 주의: <b>애니메이션은 두지 않는다</b>(같은 지시) — 북마크는 찍고 나서 <b>가만히
              //   있어야</b> 눈이 자리를 기억한다. 펄스는 찍는 순간에만 즐겁고, 스크롤할 때마다
              //   다시 그려지면 거슬린다.
              var LBmNum := (LBm.ImageIndex + 1).ToString;

              // 주의: <b>캡 아래 2px 는 <u>그림자 몫</u>이다 — 그 자리를 남기지 않으면 그림자가
              //   <b>다음 줄의 영역</b>에 떨어진다.</b> 편집기는 바뀐 줄만 다시 그리므로(캐럿 이동·
              //   활성줄 강조) 그 줄이 다시 그려질 때 그림자가 지워졌다가, 북마크가 있는 줄이
              //   다시 그려질 때 되살아난다 — 「그림자가 깜빡인다」로 보인다(사용자 신고 2026-09-09).
              //   그림자는 DrawKbdCap 이 캡 사각형의 Bottom·Bottom+1 에 긋는다(Vcl.Direct2D).
              // 주의: 높이는 캔버스에 <b>묻는다</b> — 여기 16 을 박아 두면 캡 규격이 바뀔 때
              //   그림자 자리 계산만 옛 값으로 남아 같은 결함이 조용히 돌아온다.
              { 그림자 몫(캡 <b>바깥</b> 2px)과 캡 최소 높이(96DPI 기준). }
              const CAP_SHADOW_H = 2;
              const CAP_MIN_H_96 = 12;

              // 주의: <b>캡 높이를 줄 높이에 맞춘다</b>(사용자 지적 2026-09-09) — 캡의 기본 높이는
              //   96DPI 기준 16px 고정이라 <b>화면 배율만</b> 따라간다. 줄 높이는 글꼴 크기·확대
              //   배율로도 변하므로, 고정 크기로 두면 확대할수록 표식이 <b>줄 한가운데 작은
              //   점</b>이 되고 아주 작은 글꼴에서는 위아래 줄을 침범한다.
              // 주의: 그림자 몫 2px 를 뺀 나머지가 캡 몫이다 — 그림자는 캡 사각형의 Bottom·Bottom+1
              //   에 그어져 캡 <b>바깥</b>을 쓴다(Vcl.Direct2D.DrawKbdCap).
              var LCapH := Max(MulDiv(CAP_MIN_H_96, FCurrentPPI, 96), LLineHeight - CAP_SHADOW_H);
              var LCapW := D2D.MeasureKbdCap(LBmNum, LCapH);

              // 주의: <b>표식 칸을 넘치면 <u>줄여서라도 그린다</u></b> — 칸 너비는 소비자가 정하는
              //   고정값이라 확대하면 금세 모자란다. 예전처럼 「넘치면 안 그린다」로 두면
              //   <b>확대하는 순간 북마크가 통째로 사라진다</b>(표식이 있다는 사실 자체를 잃는다).
              //   높이를 넘친 비율만큼 줄이면 폭도 따라 줄어든다.
              if (LCapW > LMpW - LBmX) and (LCapW > 0) then
              begin
                LCapH := Max(MulDiv(CAP_MIN_H_96, FCurrentPPI, 96), MulDiv(LCapH, LMpW - LBmX, LCapW));
                LCapW := D2D.MeasureKbdCap(LBmNum, LCapH);
              end;

              var LCapY := LY + Max(0, (LLineHeight - (LCapH + CAP_SHADOW_H)) div 2);

              { 그래도 못 담으면 그리지 않는다 — 삐져나온 캡은 줄번호와 겹쳐 둘 다 못 읽게 만든다. }
              if LBmX + LCapW <= LMpW then
              begin
                DrawShortcutText(D2D, LBmX, LCapY, LBmNum, FColors.LeftMarginBackground, LBmColor, LCapH);
              end;
            end;
          end;
        end;

        // 줄번호(우측정렬, 폴딩 마진 제외). lnoIntens 옵션 시 핵심 줄만 번호·나머지는 대시(GDI 일치).
        if LIsFirstRow and FLeftMargin.LineNumbers.Visible then // SC: 줄 바꿈
        begin
          var LLineNo := LIndex + 1;
          var LIsCurrentLn := (LIndex = TextPosition.Line);
          var LLnCw := FLeftMarginCharWidth;
          if LLnCw <= 0 then
            LLnCw := LCharWidth;

          { 주의: 번호 오른쪽에 <b>한 글자만큼</b> 여백을 둔다 — 여백 폭을 재는
            <c>TTextEditorLeftMargin.RealLeftMarginWidth</c> 가 같은 값을 더해 두었다.
            한쪽만 고치면 번호가 잘리거나(폭만 늘림) 마크 패널을 파고든다(밀기만 함). }
          var LNumRight := FLeftMargin.GetWidth - FLeftMargin.LineState.Width - 1 - LLnCw;

          if (lnoIntens in FLeftMargin.LineNumbers.Options) and not LIsCurrentLn and (LLineNo mod 10 <> 0) and
            (LLineNo <> FLeftMargin.LineNumbers.StartFrom) then
          begin
            // 대시(짧은 선): 5단위는 긴 선, 그 외 1px
            var LDashRight := LNumRight - LLnCw shr 1;
            var LDashW := 1;
            if LLineNo mod 5 = 0 then
            begin
              LDashW := LLnCw shr 1;
            end;
            var LDashY := LY + LLineHeight div 2;
            D2D.DrawLine(LDashRight - LDashW, LDashY, LDashRight, LDashY, FColors.LeftMarginLineNumberLine);
          end
          else
          begin
            var LNum := FLeftMargin.FormatLineNumber(LLineNo);
            // [SC] 가변 행 높이 — 큰 줄의 번호는 본문 크기 그대로 두고 베이스라인만 큰 글자에 맞춰 내린다.
            var LNumY := LTextY;
            if LRowScale <> 1 then
            begin
              LNumY := LTextY + Round(FD2DRenderer.Baseline * (LRowScale - 1));
            end;

            if LNum <> '' then
              FD2DRenderer.DrawText(LNum, LNumRight - FD2DRenderer.TextWidth(LNum), LNumY, FColors.LeftMarginLineNumbers);
          end;
        end;

        // 코드 폴딩 영역 배경 + 마크 — 2컬럼 거터: 바깥 = --@region, 안쪽 = SQL 문장
        // (GDI PaintCodeFolding/PaintMark msSquare 파생. 기하는 행 루프 밖에서 1회 계산)
        if FCodeFolding.Visible then
        begin
          D2D.FillRect(Rect(LFoldLeft, LY, FLeftMarginWidth - FGutterGap, LY + LLineHeight), FColors.CodeFoldingBackground);

          // 마크/트리선 색: 기본 FoldingLine, 활성 범위면 Highlight (GDI cfoHighlightFoldingLine)
          var LMc := FColors.CodeFoldingFoldingLine;
          if cfoHighlightFoldingLine in FCodeFolding.Options then
          begin
            var LActive := CodeFoldingLineInsideRange(FViewPosition.Row);
            if (LActive <> nil) and (LIndex + 1 >= LActive.FromLine) and (LIndex + 1 <= LActive.ToLine) then
              LMc := FColors.CodeFoldingFoldingLineHighlight;
          end;

          var LMarkEnd := cfoShowCollapseMarkAtTheEnd in FCodeFolding.Options;

          // 안쪽 컬럼(SQL 문장): 이름 있는 region(--@region)은 바깥 컬럼 전담 — 안쪽 글리프에서 제외
          var LFold := CodeFoldingCollapsableFoldRangeForLine(LIndex + 1);

          if Assigned(LFold) and not LFold.TreeLineVisible then
          begin
            LFold := nil;
          end;

          if Assigned(LFold) and LFold.Collapsable and not LFold.ParentCollapsed then
          begin
            // 문장 시작 줄: 글리프 박스([-]/[+])
            // SC: 줄 바꿈 — 글리프는 첫 행에만. 펼친 폴드의 이어지는 행은 아래로 이어질 세로선만 긋는다.
            if LIsFirstRow then
            begin
              DrawFoldGlyph(LInnerCx, LY, LLineHeight, LFoldBox, LFold.Collapsed, LMc);
            end
            else
            if not LFold.Collapsed and (cfoShowTreeLine in FCodeFolding.Options) then
            begin
              D2D.DrawLine(LInnerCx, LY, LInnerCx, LY + LLineHeight, LMc);
            end;

          end
          else
          if cfoShowTreeLine in FCodeFolding.Options then
          begin
            // 거터 트리 연결선: 폴드 내부 줄 세로선 + 끝 줄 └ 분기 (GDI PaintCodeFoldingLine)
            var LTreeEnd := CodeFoldingTreeEndForLine(LIndex + 1);

            // [SC] 이 행 위에 뷰 존(실시간 미리보기의 표 그림 칸 등)이 있으면 세로선을 칸 윗변까지 올린다 —
            //   안 그러면 칸 높이만큼 트리선이 끊긴다. 바깥 컬럼(LRegTopY)과 같은 규칙이다.
            var LTreeTopY := LY;
            if LRowTopY < LY then
            begin
              LTreeTopY := LRowTopY;
            end;

            if CodeFoldingTreeLineForLine(LIndex + 1) and not (LMarkEnd and LTreeEnd) then
            begin
              D2D.DrawLine(LInnerCx, LTreeTopY, LInnerCx, LY + LLineHeight, LMc);
            end;

            // SC: 줄 바꿈 — └ 는 끝 줄의 마지막 행에만. 앞 행들은 세로선으로 잇는다.
            if LTreeEnd and not LMarkEnd and not LIsLastRow then
            begin
              D2D.DrawLine(LInnerCx, LTreeTopY, LInnerCx, LY + LLineHeight, LMc);
            end;

            if LTreeEnd and not LMarkEnd and LIsLastRow then
            begin
              var LBrY := LY + (LLineHeight - 4);
              D2D.DrawLine(LInnerCx, LTreeTopY, LInnerCx, LBrY, LMc);
              D2D.DrawLine(LInnerCx, LBrY, LFoldPadR - 1, LBrY, LMc);
            end;
          end;

          // 바깥 컬럼(--@region): 시작 글리프 / 내부 세로선 / 끝 └ — 프리빌드 목록 스캔(O(region 수)).
          // region 마커 줄은 문장 시작 줄과 겹치지 않으므로 두 컬럼이 구조적으로 분리된다.
          if LRegionCount > 0 then
          begin
            var LRegGlyph: TTextEditorCodeFoldingRange := nil;
            var LRegVert := False;
            var LRegEnd := False;

            for var LRi := 0 to LRegionCount - 1 do
            begin
              var LRg := LRegionFolds[LRi];

              if LRg.FromLine = LIndex + 1 then
              begin
                LRegGlyph := LRg;
              end
              else
              if not LRg.Collapsed then
              begin
                if LRg.ToLine = LIndex + 1 then
                begin
                  LRegEnd := True;
                end
                else
                if (LIndex + 1 > LRg.FromLine) and (LIndex + 1 < LRg.ToLine) then
                begin
                  LRegVert := True; // 중첩 region 이 겹쳐도 세로선은 1회(불리언 dedupe)
                end;
              end;
            end;

            // 이 줄 위에 view zone(codelens 띠)이 있으면 region 이 이어지는 행에서 세로선을
            // zone 띠 위(LRowTopY)까지 연장한다 — zone 띠는 문서 줄이 아니라 기본 루프가
            // 선을 긋지 않아 region 선이 끊겨 보였다(그리기 순서 문제 아님).
            // SC: 픽셀 스크롤 — 칸 윗변은 배치 층의 LRowTopY 다(뷰 존이 없으면 LY 와 같다).
            var LRegTopY := LY;
            if (LRowTopY < LY) and (LRegVert or LRegEnd) then
            begin
              LRegTopY := LRowTopY;
            end;

            if Assigned(LRegGlyph) then
            begin
              // region 시작 줄: 글리프만(접힘이면 [+]) — 글리프 줄에는 세로선을 긋지 않는다(안쪽 컬럼 관례 동일)
              // SC: 줄 바꿈 — 글리프는 첫 행에만. 펼친 region 의 이어지는 행은 세로선으로 잇는다.
              if LIsFirstRow then
              begin
                DrawFoldGlyph(LOuterCx, LY, LLineHeight, LFoldBox, LRegGlyph.Collapsed, LMc);
              end
              else
              if not LRegGlyph.Collapsed then
              begin
                D2D.DrawLine(LOuterCx, LRegTopY, LOuterCx, LY + LLineHeight, LMc);
              end;

            end
            else
            begin
              // 내부 줄 세로선(상위 region 이 끝 줄을 지나가면 끝 줄에도 이어진다 — 안쪽 컬럼과 동일 규칙)
              // SC: 줄 바꿈 — 끝 줄도 마지막 행 앞까지는 세로선으로 잇는다.
              if LRegVert or (LRegEnd and not LIsLastRow) then
              begin
                D2D.DrawLine(LOuterCx, LRegTopY, LOuterCx, LY + LLineHeight, LMc);
              end;

              if LRegEnd and LIsLastRow then // SC: 줄 바꿈
              begin
                // 끝 코너 └ — 분기 Y·가로 길이는 안쪽 └ 와 동일 규격(LFoldPadR - 1 - LInnerCx)
                var LBrY := LY + (LLineHeight - 4);
                D2D.DrawLine(LOuterCx, LRegTopY, LOuterCx, LBrY, LMc);
                D2D.DrawLine(LOuterCx, LBrY, LOuterCx + (LFoldPadR - 1 - LInnerCx), LBrY, LMc);
              end;
            end;
          end;
        end;

        // [SC] 파생이 거터 행마다 덧그린다 — 접기 칸까지 다 칠한 뒤라 그 위에 얹힌다. 이어지는 행에도 부른다.
        if FLeftMarginWidth > 0 then
        begin
          DoPaintGutterRow(LIndex + 1, Rect(0, LY, FLeftMarginWidth, LY + LLineHeight), LIsFirstRow, LIsLastRow);
        end;

        // === 콘텐츠(가로 스크롤 LTextX0 반영, 거터 침범 방지 클립) ===
        { 주의: 아래쪽도 같은 규칙이다(사용자 지시 2026-09-09) — 가로 바가 자리를 예약했으면 마지막
          줄이 그 밑으로 깔린다. 클립 하나로 잘라 두면 안쪽의 칠·글자가 모두 따라온다. }
        D2D.PushClip(Rect(FLeftMarginWidth, LY, TextAreaRight,
          Min(LY + LLineHeight, TextAreaBottom)));
        try
          // 줄-범위 하이라이트(예: SQL 현재 문장) — 가장 뒤 배경
          if (FD2DActiveRangeFrom >= 0) and (LIndex >= FD2DActiveRangeFrom) and (LIndex <= FD2DActiveRangeTo) and
            (FD2DActiveRangeColor <> TColors.SysNone) then
            D2D.FillRect(Rect(FLeftMarginWidth, LY, TextAreaRight, LY + LLineHeight), FD2DActiveRangeColor);

          // 편집형 diff 라인 배경(추가=녹/삭제=적/수정=청) — 활성줄/선택보다 먼저(가장 뒤)
          if Length(FDiffLines) > 0 then
          begin
            var LDiffKind := D2DDiffKindForLine(LIndex);
            if LDiffKind <> dkNone then
            begin
              var LDiffBg := FColors.EditorBackground;
              case LDiffKind of
                dkAdded: LDiffBg := TColor($00DCFFDC);    // 연녹
                dkRemoved: LDiffBg := TColor($00DCDCFF);  // 연적
                dkModified: LDiffBg := TColor($00FFF0DC); // 연청
              end;
              D2D.FillRect(Rect(FLeftMarginWidth, LY, TextAreaRight, LY + LLineHeight), LDiffBg);
            end;
          end;

          // 현재 줄 강조
          if (LIndex = TextPosition.Line) and FActiveLine.Visible and Focused and
            (FColors.ActiveLineBackground <> TColors.SysNone) then
            D2D.FillRect(Rect(FLeftMarginWidth, LY, TextAreaRight, LY + LLineHeight), FColors.ActiveLineBackground);

          // 사용자 지정 줄 배경(OnCustomLineColors) — 브레이크포인트/실행줄 등 전체 폭 밴드.
          // 활성줄 강조 뒤에 칠해 캐럿이 놓인 줄에서도 밴드가 보이게 한다(델파이 IDE 스타일).
          // ALine 은 0-based(LIndex). AForeground 를 주면 줄의 글자가 모두 그 색이다(아래 LLineForeground).
          var LLineForeground := TColors.SysNone;

          if Assigned(FEvents.OnCustomLineColors) then
          begin
            var LClcUse := False;
            var LClcFg := TColors.SysNone;
            var LClcBg := FColors.EditorBackground;
            FEvents.OnCustomLineColors(Self, LIndex, LClcUse, LClcFg, LClcBg);
            if LClcUse then
            begin
              D2D.FillRect(Rect(FLeftMarginWidth, LY, TextAreaRight, LY + LLineHeight), LClcBg);
              LLineForeground := LClcFg;
            end;
          end;

          // [SC] 줄 바탕 덧그리기 — 선택보다 먼저라 선택 영역이 그 위에 보인다(코드 블록 상자).
          if LColFold = nil then
          begin
            DoPaintLineOverlay(LIndex, lplBackground, Rect(LTextX0, LY, TextAreaRight, LY + LLineHeight), LOffsets,
              LConcealed, LIsFirstRow, LIsLastRow);
          end;

          { 주의: <b>HighlightLine — 패턴에 걸린 줄 전체를 그 색으로.</b>
            주의: <b>오래 죽어 있던 기능이다</b>(2026-09-07에 살렸다): 선언·JSON 적재·Assign·정리는
              다 있었는데 <b>그리는 코드가 한 번도 읽지 않았다</b>. 그래서 <c>HighlightLine</c> 을
              채워도 화면이 아무 반응이 없었다 — 컴파일도 통과하고 오류도 없어 「썼는데 안 되는」
              자리였다.
            주의: 배경은 여기서, 글자색은 아래 토큰 색을 <b>지우고</b> 준다(그래야 줄이 한 색이 된다). }
          var LHlItem := FHighlightLine.Find(LText);

          if Assigned(LHlItem) and (LHlItem.Background <> TColors.SysNone) then
          begin
            D2D.FillRect(Rect(FLeftMarginWidth, LY, TextAreaRight, LY + LLineHeight), LHlItem.Background);
          end;

          // 선택(블럭) — IME 조합 블럭도 이 경로
          if GetSelectionAvailable then
          begin
            var LSelStart := GetSelectionStartPosition;
            var LSelEnd := GetSelectionEndPosition;
            if (LIndex >= LSelStart.Line) and (LIndex <= LSelEnd.Line) then
            begin
              var LStartCol := 1;
              if LIndex = LSelStart.Line then
              begin
                LStartCol := LSelStart.Char;
              end;
              var LEndCol := LText.Length + 1;
              if LIndex = LSelEnd.Line then
              begin
                LEndCol := LSelEnd.Char;
              end;
              if LEndCol < LStartCol then
                LEndCol := LStartCol;
              // SC: 줄 바꿈 — 이 행 구간과 겹치는 부분만. 경계에 걸친 빈 선택은 다음 행(마지막 행이면 그 행) 몫이다.
              var LSelS := EnsureRange(LStartCol - 1, 0, LText.Length);
              var LSelE := EnsureRange(LEndCol - 1, 0, LText.Length);
              var LSelOnRow := True;
              if LIsWrappedRow then
              begin
                if LSelS = LSelE then
                begin
                  LSelOnRow := (LSelS >= LSegStart) and ((LSelS < LSegEnd) or LIsLastRow);
                end
                else
                begin
                  LSelOnRow := (LSelS < LSegEnd) and (LSelE > LSegStart);
                end;

              end;

              if LSelOnRow then
              begin
                var LSelX1 := LRowX0 + LOffsets[EnsureRange(LSelS, LSegStart, LSegEnd)];
                var LSelX2 := LRowX0 + LOffsets[EnsureRange(LSelE, LSegStart, LSegEnd)];
                if LSelX2 <= LSelX1 then
                  LSelX2 := LSelX1 + 2; // 빈 선택(조합 시작 직후)도 최소 폭
                var LSelBg := FColors.SelectionBackgroundUnfocused;
                if Focused then
                begin
                  LSelBg := FColors.SelectionBackground;
                end;
                // 반투명 선택 하이라이트 — 텍스트(아래 토큰 패스)가 위에 그려지므로 밴드를 알파로
                // 깔면 형광펜처럼 글자가 비쳐 보인다. SelectionAlpha<1 일 때만 알파 적용(기본 불투명).
                if (FColors.SelectionAlpha > 0) and (FColors.SelectionAlpha < 1.0) then
                  D2D.FillRect(Rect(LSelX1, LY, LSelX2, LY + LLineHeight), LSelBg, FColors.SelectionAlpha)
                else
                  D2D.FillRect(Rect(LSelX1, LY, LSelX2, LY + LLineHeight), LSelBg);
              end;

            end;
          end;

          // 코드 폴딩 가이드 세로선 (GDI PaintCodeFoldingGuides 일치, 단순화: solid 1px).
          // 미접힘 폴딩 범위 내부 행(FromLine<line<ToLine)에 indent 위치 세로선.
          if IsCodeFoldingVisible and FCodeFolding.GuideLines.Visible then
          begin
            var LGuideAll := AllCodeFoldingRanges;
            if LGuideAll <> nil then
              // AllCount(전체 리스트) 기준 순회 — Count 는 루트 리스트 길이라 사용자 정의 fold 가
              // 보존된 상태(편집 중)에서는 전체 리스트보다 짧아 가이드가 일부만 그려진다
              for var LGi := 0 to LGuideAll.AllCount - 1 do
              begin
                var LGr := LGuideAll[LGi];
                if (LGr <> nil) and not LGr.Collapsed and not LGr.ParentCollapsed and
                  (LGr.FromLine < LIndex + 1) and (LGr.ToLine > LIndex + 1) and
                  (not Assigned(LGr.RegionItem) or LGr.RegionItem.ShowGuideLine) then
                begin
                  // [SC] GuideLines.Options 를 지킨다 — D2D 로 옮기며 빠져, 들여쓰지 않는 폴드(Inno 의 [Code] 같은 섹션)에서
                  //   선이 1열 글자 위로 그어졌다(실측 2026-10-06, LumiIss). 강조 정의의 HideGuideLineAtFirstColumn 도 이것으로 산다.
                  var LGuideCol := GetLineIndentLevel(LGr.ToLine - 1);
                  var LGuideShown := True;
                  if (LGuideCol = 0) and (cfgHideAtFirstColumn in FCodeFolding.GuideLines.Options) then
                  begin
                    LGuideShown := False;
                  end
                  else
                  if (cfgHideOverText in FCodeFolding.GuideLines.Options) and (LIndex < FLines.Count) and
                    (Trim(FLines.TextLines[LIndex]) <> '') and (GetLineIndentLevel(LIndex) <= LGuideCol) then
                  begin
                    // 그 자리에 글자가 있다 — 선은 들여쓴 공백 안에서만 보인다
                    LGuideShown := False;
                  end;

                  var LGx := LTextX0 + LGuideCol * LCharWidth + FCodeFolding.GuideLines.Padding;
                  if LGuideShown and (LGx > FLeftMarginWidth) then
                  begin
                    // 캐럿이 든 폴드는 하이라이트 색/스타일(GDI CreateBitmap(True) 일치)
                    var LGuideHi := (TextPosition.Line + 1 > LGr.FromLine) and (TextPosition.Line + 1 < LGr.ToLine);
                    var LGuideColor := FColors.CodeFoldingIndent;
                    if LGuideHi then
                    begin
                      LGuideColor := FColors.CodeFoldingIndentHighlight;
                    end;
                    var LGuideStyle := FCodeFolding.GuideLines.Style;
                    if LGuideHi then
                    begin
                      LGuideStyle := FCodeFolding.GuideLines.HighlightStyle;
                    end;

                    if LGuideStyle = lsSolid then
                      D2D.DrawLine(LGx, LY, LGx, LY + LLineHeight, LGuideColor)
                    else
                    begin
                      // 대시(lsDash=3px)/점(lsDot=1px). GDI 비트맵(연속, y≡1 mod 2*seg 부터 on)과 동일 위상:
                      // 절대 y 기준 on 세그먼트 = [start, start+seg), start ≡ 1 (mod 2*seg). 줄 경계서 연속.
                      var LSeg := 1;
                      if LGuideStyle = lsDash then
                      begin
                        LSeg := 3;
                      end;
                      var LP := LSeg * 2;
                      var LStart := LY - (((LY - 1) mod LP + LP) mod LP); // LY 이하의 가장 가까운 on 시작
                      while LStart < LY + LLineHeight do
                      begin
                        var LGTop := Max(LStart, LY);
                        var LGBot := Min(LStart + LSeg, LY + LLineHeight);
                        if LGBot > LGTop then
                          D2D.DrawLine(LGx, LGTop, LGx, LGBot, LGuideColor);
                        Inc(LStart, LP);
                      end;
                    end;
                  end;
                end;
              end;
          end;

          // [SC] 줄 덧그리기(글자 뒤) — 배경 장식·글자보다 먼저. 접힌 머리 줄은 요약 글이라 건너뛴다.
          var LOverlayRect := Rect(LTextX0, LY, TextAreaRight, LY + LLineHeight);
          if LColFold = nil then
          begin
            DoPaintLineOverlay(LIndex, lplBehindText, LOverlayRect, LOffsets, LConcealed, LIsFirstRow, LIsLastRow);
          end;

          if LText <> '' then
          begin
            // 하이라이터 토큰 → 색 구간 수집(줄 간 상태 복원 후 순회)
            if LIndex = 0 then
              FHighlighter.ResetRange
            else
              FHighlighter.SetRange(FLines.Ranges[LIndex - 1]);
            FHighlighter.SetLine(LText);

            var LRanges: TArray<TD2DColorRange> := [];
            var LMpFills: TArray<TPoint> := []; // 매칭 페어 강조(startChar, length)

            // 커스텀 토큰 배경 — OnCustomTokenAttribute 가 준 ABackgroundColor.
            // 주의: 나란한 두 배열이다(자리 / 색) — 지역 레코드 타입을 선언할 수 없어서다.
            var LBgFills: TArray<TPoint> := [];
            var LBgColors: TArray<TColor> := [];

            while not FHighlighter.EndOfLine do
            begin
              var LToken: string;
              FHighlighter.GetToken(LToken);
              var LAttr := FHighlighter.TokenAttribute;

              // 하이라이터 기본 전경/스타일
              var LCol := FColors.EditorForeground;
              var LTkStyles: TFontStyles := [];
              if LAttr <> nil then
              begin
                if LAttr.Foreground <> TColors.SysNone then
                  LCol := LAttr.Foreground;
                LTkStyles := LAttr.FontStyles;
              end;

              var LHasHl := (LAttr <> nil) and
                ((LAttr.Foreground <> TColors.SysNone) or (LAttr.FontStyles <> []));

              // SC: 주의: 강조 요소의 <b>바탕색</b>도 칠한다 — 이 경로는 글자색·효과만 읽고 바탕은 훅이 준 것만
              //   칠해, 강조 정의(테마·앱)가 요소에 바탕을 줘도 화면에 한 번도 나오지 않았다(실측 2026-10-05,
              //   LumiMD: 인라인 코드의 바탕색을 설정에서 바꿔도 흰색 그대로). 「바탕 없음」(SysNone·SysWindow)과
              //   편집기 바탕과 같은 색은 칠하지 않는다 — 대부분의 요소가 그 값이라 칠해 봐야 같은 그림이다.
              if (LToken <> '') and (LAttr <> nil) and (LAttr.Background <> TColors.SysNone) and
                (LAttr.Background <> TColors.SysWindow) and (LAttr.Background <> FColors.EditorBackground) then
              begin
                LBgFills := LBgFills + [Point(FHighlighter.TokenPosition, LToken.Length)];
                LBgColors := LBgColors + [LAttr.Background];
              end;

              // 사용자 커스텀 훅(OnCustomTokenAttribute) — D2D 경로에서도 전경색/폰트스타일·
              // <b>배경색</b>을 재정의할 수 있게 발화한다(밑줄=fsUnderline·취소선=fsStrikeOut 은
              // 스타일로 반영). AUnderline enum 은 이 경로에서 전달하지 않는다.
              //
              // 주의: <b>배경은 오래 버려지고 있었다</b>(2026-09-05에 살렸다). 그래서
              //   <c>TCodeEditor.AddDecoration</c> 의 배경도 <b>아무 일도 하지 않았다</b> —
              //   데코레이션 핸들러는 <c>ABackgroundColor</c> 를 성실히 채우는데 여기서
              //   흘려보냈다. GDI 경로에서만 먹혀서 <b>겉보기로는 「되는 기능」</b>이었다.
              var LTkCustom := False;
              if (LToken <> '') and Assigned(FEvents.OnCustomTokenAttribute) then
              begin
                var LTkCol0 := LCol;
                var LTkStyles0 := LTkStyles;
                var LTkBg := TColors.SysNone;
                var LTkUl := ulNone;
                var LTkUlColor := TColors.SysNone;
                FEvents.OnCustomTokenAttribute(Self, LToken, LIndex, FHighlighter.TokenPosition,
                  LCol, LTkBg, LTkStyles, LTkUl, LTkUlColor);
                LTkCustom := (LCol <> LTkCol0) or (LTkStyles <> LTkStyles0);

                if LTkBg <> TColors.SysNone then
                begin
                  LBgFills := LBgFills + [Point(FHighlighter.TokenPosition, LToken.Length)];
                  LBgColors := LBgColors + [LTkBg];
                end;
              end;

              // pretty comment(줄 주석 마커 색상) — 줄 텍스트 문맥으로 판별(멀티 토큰 안전).
              var LPcApplied := False;
              LCol := DoGetPrettyCommentColor(LText, FHighlighter.TokenPosition, LCol, LTkStyles, LPcApplied);

              if (LToken <> '') and (LHasHl or LTkCustom or LPcApplied) then
              begin
                LRanges := LRanges + [TD2DColorRange.Make(FHighlighter.TokenPosition, LToken.Length, LCol, LTkStyles)];
              end;

              // 매칭 페어(괄호/begin-end 등) — 짝이 찾아진 경우 열기/닫기 토큰 배경 강조(GDI 일치)
              if FMatchingPairs.Active and not FSyncEdit.Visible and
                (FMatchingPair.Current in [trOpenAndCloseTokenFound, trCloseAndOpenTokenFound]) and
                (((FMatchingPair.CurrentMatch.OpenTokenPos.Line = LIndex) and
                  (FHighlighter.TokenPosition = FMatchingPair.CurrentMatch.OpenTokenPos.Char - 1)) or
                 ((FMatchingPair.CurrentMatch.CloseTokenPos.Line = LIndex) and
                  (FHighlighter.TokenPosition = FMatchingPair.CurrentMatch.CloseTokenPos.Char - 1))) then
                LMpFills := LMpFills + [Point(FHighlighter.TokenPosition, LToken.Length)];

              FHighlighter.Next;
            end;

            { 주의: <b>HighlightLine 이 걸린 줄은 토큰 색을 버린다</b> — 줄 전체가 한 색이어야
              「이 줄은 이런 줄이다」로 읽힌다. 아래에서 더해지는 <b>선택 글자색</b>은 그대로
              살아 남는다(선택은 지금 무엇을 고르고 있는지라 그쪽이 이겨야 한다). }
            if Assigned(LHlItem) and (LHlItem.Foreground <> TColors.SysNone) then
              LLineForeground := LHlItem.Foreground;

            if LLineForeground <> TColors.SysNone then
            begin
              { 주의: <b>색만 갈아 끼우고 <u>스타일은 남긴다</u>.</b> 구간을 통째로 버리면 굵게·기울임이
                함께 사라진다 — 마크다운 제목이 그 예다(제목 토큰은 <c>[fsBold]</c> 다). 이 기능이
                바꾸기로 한 것은 <b>색</b>이지 글꼴이 아니다. }
              for var LRi := 0 to High(LRanges) do
              begin
                LRanges[LRi].Color := LLineForeground;
              end;

              { 토큰이 덮지 못한 자리(공백·기호)까지 같은 색이 되도록 <b>맨 앞</b>에 바탕 구간을
                깐다 — 뒤의 구간이 이기므로 스타일 있는 자리는 위에서 다시 칠해진다. }
              var LBase: TArray<TD2DColorRange> := [TD2DColorRange.Make(0, LText.Length, LLineForeground, [])];

              LRanges := LBase + LRanges;
            end;

            { [SC] 구간 스타일 — 토큰 경계와 무관한 자리(굵게 표기 안의 내용, 링크 글)를 칠한다.
              주의: 선택 글자색보다 <b>먼저</b> 넣는다 — 선택은 지금 고르는 것이라 그쪽이 이겨야 한다.
              주의: 접힌 머리 줄은 요약 글이라 자리가 원문과 다르다 — 묻지 않는다. }
            if Assigned(FEvents.OnLineSpans) and (LColFold = nil) then
            begin
              var LLineSpans: TTextEditorLineSpans := nil;
              FEvents.OnLineSpans(Self, LIndex, LText, LLineSpans);

              for var LLsi := 0 to High(LLineSpans) do
              begin
                var LLs := LLineSpans[LLsi];

                if LLs.Length <= 0 then
                begin
                  Continue;
                end;

                if (LLs.Color <> TColors.SysNone) or (LLs.Style <> []) or (LLs.RemoveStyle <> []) then
                begin
                  LRanges := LRanges + [TD2DColorRange.Make(LLs.Start - 1, LLs.Length, LLs.Color, LLs.Style,
                    LLs.RemoveStyle)];
                end;

                if LLs.Background <> TColors.SysNone then
                begin
                  LBgFills := LBgFills + [Point(LLs.Start - 1, LLs.Length)];
                  LBgColors := LBgColors + [LLs.Background];
                end;
              end;
            end;

            // 커스텀 토큰 배경(텍스트 뒤) — 매칭 페어보다 <b>먼저</b> 칠한다.
            // 짝 강조는 「지금 캐럿이 여기」라는 일시적 신호라 그 위에 와야 보인다.
            //
            // 주의: <b>모서리를 둥글게, 위아래를 1px 안으로</b> 넣는다. 같은 배경이라도
            //   각진 전면 채움은 「선택 영역」처럼 보이고, 둥근 것은 <b>칩(꼬리표)</b>으로
            //   읽힌다 — 원고 편집기가 태그를 칩처럼 보이려고 쓰는 길이다.
            //   주의: 줄 높이가 3px 이하로 눌린 경우는 그냥 채운다(둥글릴 자리가 없다).
            // SC: 주의: <b>이어 붙은 같은 색 조각은 하나로 합친다</b> — 강조 요소의 바탕은 <b>글자 조각마다</b> 오므로
            //   (`` ` `` · 본문 · `` ` ``) 따로 둥글리면 조각 경계마다 홈이 파여 테두리가 울퉁불퉁했다(사용자 지적 2026-10-05).
            if Length(LBgFills) > 1 then
            begin
              var LMergedFills: TArray<TPoint> := [LBgFills[0]];
              var LMergedColors: TArray<TColor> := [LBgColors[0]];

              for var LMi := 1 to High(LBgFills) do
              begin
                var LLast := High(LMergedFills);

                if (LMergedColors[LLast] = LBgColors[LMi]) and
                  (LMergedFills[LLast].X + LMergedFills[LLast].Y = LBgFills[LMi].X) then
                begin
                  LMergedFills[LLast].Y := LMergedFills[LLast].Y + LBgFills[LMi].Y;
                end
                else
                begin
                  LMergedFills := LMergedFills + [LBgFills[LMi]];
                  LMergedColors := LMergedColors + [LBgColors[LMi]];
                end;
              end;

              LBgFills := LMergedFills;
              LBgColors := LMergedColors;
            end;

            for var LBi := 0 to High(LBgFills) do
            begin
              var LBgX1 := LRowX0 + LOffsets[EnsureRange(LBgFills[LBi].X, LSegStart, LSegEnd)]; // SC: 줄 바꿈 — 행 구간으로 자른다
              var LBgX2 := LRowX0 + LOffsets[EnsureRange(LBgFills[LBi].X + LBgFills[LBi].Y, LSegStart, LSegEnd)];
              if LBgX2 <= LBgX1 then
                Continue;

              if LLineHeight > 3 then
                D2D.FillRoundRect(Rect(LBgX1, LY + 1, LBgX2, LY + LLineHeight - 1), 3, LBgColors[LBi])
              else
                D2D.FillRect(Rect(LBgX1, LY, LBgX2, LY + LLineHeight), LBgColors[LBi]);
            end;

            // 매칭 페어 배경 강조(텍스트 뒤)
            if (Length(LMpFills) > 0) and (mpoUseMatchedColor in FMatchingPairs.Options) then
              for var LMi := 0 to High(LMpFills) do
              begin
                var LMpX1 := LRowX0 + LOffsets[EnsureRange(LMpFills[LMi].X, LSegStart, LSegEnd)]; // SC: 줄 바꿈
                var LMpX2 := LRowX0 + LOffsets[EnsureRange(LMpFills[LMi].X + LMpFills[LMi].Y, LSegStart, LSegEnd)];
                D2D.FillRect(Rect(LMpX1, LY, LMpX2, LY + LLineHeight), FColors.MatchingPairMatched);
                // [SC] 테두리 — 배경만으로는 어두운 테마에서 바탕과 거의 구분되지 않았다(accent.subtle).
                D2D.DrawRect(Rect(LMpX1, LY, LMpX2, LY + LLineHeight), FColors.MatchingPairUnderline, 1.0,
                  ScaleValue(1));
              end;

            // 검색 결과 강조(텍스트 뒤) — 이 줄의 FSearch.Items 매치 배경(GDI SearchHighlighterBackground)
            if Assigned(FSearch.Items) and (FSearch.Items.Count > 0) then
              for var LSi := 0 to FSearch.Items.Count - 1 do
              begin
                var LSearchItem := PTextEditorSearchItem(FSearch.Items.Items[LSi])^;
                if LSearchItem.BeginTextPosition.Line = LIndex then
                begin
                  var LsbS := EnsureRange(LSearchItem.BeginTextPosition.Char - 1, LSegStart, LSegEnd); // SC: 줄 바꿈
                  var LsbTo := LText.Length;
                  if LSearchItem.EndTextPosition.Line = LIndex then
                  begin
                    LsbTo := LSearchItem.EndTextPosition.Char - 1;
                  end;

                  var LsbE := EnsureRange(LsbTo, LSegStart, LSegEnd);

                  { 주의: <b>지금 서 있는 일치는 다른 색</b>으로 칠한다 — 여럿이 같은 색이면
                    「몇 번째에 있는지」를 셈(n/m)으로만 알 수 있다. 색을 정하지 않았으면
                    (SysNone) 보통 강조색을 그대로 써 기존 화면을 바꾸지 않는다. }
                  var LsbFill := FColors.SearchHighlighterBackground;

                  if (LSi = FSearch.ItemIndex) and (FColors.SearchHighlighterActive <> TColors.SysNone) then
                  begin
                    LsbFill := FColors.SearchHighlighterActive;
                  end;

                  if LsbE > LsbS then
                    D2D.FillRect(Rect(LRowX0 + LOffsets[LsbS], LY, LRowX0 + LOffsets[LsbE], LY + LLineHeight),
                      LsbFill);
                end;
              end;

            { [SC] 같은 이름의 자리: 검색 강조색을 옅게 }
            for var LSpot in FNameSpots do
            begin
              if LSpot.Top <> LIndex then
              begin
                Continue;
              end;

              var LNsS := EnsureRange(LSpot.Left - 1, LSegStart, LSegEnd);
              var LNsE := EnsureRange(LSpot.Right - 1, LSegStart, LSegEnd);

              if LNsE > LNsS then
              begin
                D2D.FillRect(Rect(LRowX0 + LOffsets[LNsS], LY, LRowX0 + LOffsets[LNsE], LY + LLineHeight),
                  FColors.SearchHighlighterBackground, 0.45);
              end;
            end;

            { 링크 낱말 밑줄 — 호스트가 <c>SetLinkWord</c> 로 지목한 「뛸 수 있는 자리」다.
              주의: <b>글자 색은 건드리지 않는다.</b> 색까지 바꾸면 구문 강조가 그 낱말에서만 끊겨
                무엇이 예약어이고 무엇이 이름인지 알 수 없게 된다 — 밑줄 하나면 「누를 수 있다」를
                말하는 데 모자람이 없다(브라우저의 링크가 그렇다).
              주의: 글자 <b>아래</b>(디센더 자리)에 긋는다 — 글자를 그리기 전이지만 겹치지 않는다. }
            if (FLinkWord.Line = LIndex + 1) and (FLinkWord.EndChar > FLinkWord.StartChar) then
            begin
              var LLkS := EnsureRange(FLinkWord.StartChar - 1, LSegStart, LSegEnd); // SC: 줄 바꿈
              var LLkE := EnsureRange(FLinkWord.EndChar - 1, LSegStart, LSegEnd);

              if LLkE > LLkS then
              begin
                var LLkH := Max(1, MulDiv(1, CurrentPPI, 96));
                var LLkY := LY + LLineHeight - LLkH - 1;

                D2D.FillRect(Rect(LRowX0 + LOffsets[LLkS], LLkY, LRowX0 + LOffsets[LLkE], LLkY + LLkH),
                  FColors.EditorForeground);
              end;
            end;

            // 선택 텍스트 전경색(GDI SelectionForeground 일치)
            if GetSelectionAvailable then
            begin
              var LSelStart := GetSelectionStartPosition;
              var LSelEnd := GetSelectionEndPosition;
              if (LIndex >= LSelStart.Line) and (LIndex <= LSelEnd.Line) then
              begin
                var LFgFrom := 0;
                if LIndex = LSelStart.Line then
                begin
                  LFgFrom := LSelStart.Char - 1;
                end;

                var LFgTo := LText.Length;
                if LIndex = LSelEnd.Line then
                begin
                  LFgTo := LSelEnd.Char - 1;
                end;

                var LFgStart := EnsureRange(LFgFrom, 0, LText.Length);
                var LFgEnd := EnsureRange(LFgTo, 0, LText.Length);
                if LFgEnd > LFgStart then
                begin
                  var LSelFg := FColors.SelectionForegroundUnfocused;
                  if Focused then
                  begin
                    LSelFg := FColors.SelectionForeground;
                  end;
                  // SelectionForeground=SysNone 이면 선택 글자색을 강제하지 않는다 — 반투명 하이라이트
                  // 위에서 구문 강조 색을 그대로 유지(형광펜처럼 비쳐 보이게).
                  if LSelFg <> TColors.SysNone then
                    LRanges := LRanges + [TD2DColorRange.Make(LFgStart, LFgEnd - LFgStart, LSelFg, [])];
                end;
              end;
            end;

            // 리거처 모드: 줄 전체를 단일 DirectWrite 레이아웃으로(글리프 결합 + 베이스라인 일치).
            // SC: 줄 바꿈 — 켜져 있으면 줄 전체 레이아웃을 그리는 이 경로를 타지 않는다(행 구간을 자를 수 없다).
            if FD2DLigatures and not LConcealed and not FWordWrap.Active and (LRowScale = 1) then
              FD2DRenderer.DrawColoredText(LText, LTextX0, LY, LRanges, FColors.EditorForeground)
            else
            begin
            // 셀그리드 모드: 글자 덩이별 글리프. 색=마지막 매칭 구간, 스타일=구간 합집합.
            //   주의: <b>코드유닛이 아니라 <u>덩이</u>로 자른다</b>(GlyphClusterLength) — 하나씩 그리면
            //     대리쌍이 반으로 쪼개져 <b>보충면 이모지가 아예 안 그려지고</b>(😀🚀), 변형
            //     선택자가 떨어져 나가 ⚠️ 가 흑백 세모가 된다(실측 2026-09-10).
            //   주의: for 가 아니라 while 인 까닭: 덩이 길이만큼 건너뛰어야 하기 때문이다.
            // SC: 줄 바꿈 — 이 행 구간의 글자만. 나누기는 덩이 한가운데서 끊지 않으므로 덩이가 경계를 걸치지 않는다.
            var LCi := LSegStart + 1;
            while LCi <= LSegEnd do
            begin
              var LRun := GlyphClusterLength(LText, LCi);
              if LRun < 1 then
              begin
                LRun := 1;
              end;

              // SC: 줄 바꿈 — 표가 낡아 덩이가 행 끝을 넘더라도 다음 행과 겹쳐 찍지 않게 행 끝에서 자른다.
              if LCi + LRun - 1 > LSegEnd then
              begin
                LRun := LSegEnd - LCi + 1;
              end;

              { [SC] 주의: 보이는 가로 범위 밖의 글자는 그리지 않는다 — 한 줄이 수십만 자(압축된 JSON·XML·로그)면 이 루프가 줄
                전체를 돌며 글자마다 색 구간 목록까지 훑어 <b>줄 길이의 제곱</b>으로 느려졌다(18만 자 한 줄에서 40초 넘게
                멎음, 실측 2026-11-02). 폭 오프셋은 단조 증가라 오른쪽 밖이면 남은 글자 전부가 밖이다. }
              if LRowX0 + LOffsets[LCi - 1] > ClientWidth + 64 then
              begin
                Break;
              end;

              if LRowX0 + LOffsets[LCi] < -64 then
              begin
                Inc(LCi, LRun);

                Continue;
              end;

              // [SC] 대체 구간의 첫 글자 자리 — 원문 글리프 대신 대체 글을 그린다. 나머지 글자는 폭 0 이라 아래에서 건너뛴다.
              if LConcealed then
              begin
                var LReplaced := False;

                for var LSi := 0 to High(LConcealSpans) do
                begin
                  // [SC] 그림 물체 — 폭은 글자 오프셋이 이미 잡아 두었다(GetTokenWidthConcealed). 행 높이 칸을 준다.
                  if (LConcealSpans[LSi].Start = LCi) and Assigned(LConcealSpans[LSi].InlineObject) then
                  begin
                    var LObjLeft := LRowX0 + LOffsets[LCi - 1];
                    var LObjWidth := MulDiv(Max(LConcealSpans[LSi].InlineObject.Width96, 0), CurrentPPI, 96);
                    LConcealSpans[LSi].InlineObject.Paint(D2D, Rect(LObjLeft, LY, LObjLeft + LObjWidth, LY + LLineHeight));
                    LReplaced := True;

                    Break;
                  end;

                  if (LConcealSpans[LSi].Start = LCi) and (LConcealSpans[LSi].Replacement <> '') then
                  begin
                    var LReplColor := LConcealSpans[LSi].Color;
                    if LReplColor = TColors.SysNone then
                    begin
                      LReplColor := FColors.EditorForeground;
                    end;

                    FD2DRenderer.DrawGlyph(LConcealSpans[LSi].Replacement, LRowX0 + LOffsets[LCi - 1], LTextY,
                      LReplColor, [], LRowScale);
                    LReplaced := True;

                    Break;
                  end;
                end;

                if LReplaced then
                begin
                  Inc(LCi, LRun);

                  Continue;
                end;
              end;

              { 폭 0 인 글자는 감춘 것이다 — 그리면 다음 글자와 같은 자리에 겹쳐 찍힌다.
                주의: conceal 을 켠 줄에서만 본다. 결합 문자(악센트 등)는 폭이 0 으로 재질 수
                  있어, 조건 없이 건너뛰면 <b>conceal 을 안 쓰는 앱에서 글자가 사라진다</b>. }
              if LConcealed and (LOffsets[LCi] = LOffsets[LCi - 1]) then
              begin
                Inc(LCi, LRun);

                Continue;
              end;

              var LChColor := FColors.EditorForeground;
              var LChStyle: TFontStyles := [];
              for var LRi := 0 to High(LRanges) do
                if (LCi - 1 >= LRanges[LRi].StartChar) and (LCi - 1 < LRanges[LRi].StartChar + LRanges[LRi].Length) then
                begin
                  // [SC] SysNone 은 「색은 그대로, 스타일만」인 구간이다(OnLineSpans) — 색을 덮지 않는다.
                  if LRanges[LRi].Color <> TColors.SysNone then
                  begin
                    LChColor := LRanges[LRi].Color;
                  end;

                  LChStyle := LChStyle + LRanges[LRi].Style;
                end;

              { [SC] 밑줄은 덩이에 맡기지 않는다 — DirectWrite 는 레이아웃 끝의 공백에 밑줄을 긋지 않아,
                공백 하나짜리 덩이는 밑줄 없이 그려져 링크 밑줄이 낱말 사이에서 끊겼다(사용자 신고 2026-10-07).
                아래에서 취소선처럼 구간마다 한 번 긋는다. }
              LChStyle := LChStyle - [fsUnderline];

              { a space has no ink (its underline and strikeout are drawn below, by the run): a third of a source's characters }
              if (LRun > 1) or (LText[LCi] <> TCharacters.Space) then
                FD2DRenderer.DrawGlyph(Copy(LText, LCi, LRun), LRowX0 + LOffsets[LCi - 1], LTextY, LChColor, LChStyle,
                  LRowScale); // SC: 줄 바꿈 · [SC] 가변 행 높이

              // 특수문자(기본형): 공백=가운데 점, 탭=가로선
              if FSpecialChars.Visible then
              begin
                var LSpColor := FColors.EditorForeground;
                if FSpecialChars.Color <> TColors.SysNone then
                begin
                  LSpColor := FSpecialChars.Color;
                end;
                var LSpX1 := LRowX0 + LOffsets[LCi - 1]; // SC: 줄 바꿈
                var LSpX2 := LRowX0 + LOffsets[LCi];
                if LText[LCi] = TCharacters.Space then
                begin
                  var LSpCx := (LSpX1 + LSpX2) div 2;
                  var LSpCy := LY + LLineHeight div 2;
                  D2D.FillRect(Rect(LSpCx, LSpCy, LSpCx + 2, LSpCy + 2), LSpColor);
                end
                else
                if LText[LCi] = TControlCharacters.Tab then
                  D2D.DrawLine(LSpX1 + 2, LY + LLineHeight div 2, LSpX2 - 2, LY + LLineHeight div 2, LSpColor);
              end;

              Inc(LCi, LRun);
            end;

            { [SC] 셀그리드 취소선 — 덩이마다 그으면 이음매가 보여 <b>구간마다 한 번</b> 긋는다
              (링크 밑줄과 같은 방식). 감춘 글자는 폭 0 이라 선이 그 자리를 건너뛰지 않고 이어진다. }
            for var LRi := 0 to High(LRanges) do
            begin
              if not (fsStrikeOut in LRanges[LRi].Style) then
              begin
                Continue;
              end;

              var LStS := EnsureRange(LRanges[LRi].StartChar, LSegStart, LSegEnd);
              var LStE := EnsureRange(LRanges[LRi].StartChar + LRanges[LRi].Length, LSegStart, LSegEnd);

              if LStE <= LStS then
              begin
                Continue;
              end;

              var LStColor := LRanges[LRi].Color;
              if LStColor = TColors.SysNone then
              begin
                LStColor := FColors.EditorForeground;
              end;

              var LStH := Max(1, MulDiv(1, CurrentPPI, 96));
              var LStY := LTextY + Round(FPaintHelper.CharHeight * LRowScale) div 2;
              D2D.FillRect(Rect(LRowX0 + LOffsets[LStS], LStY, LRowX0 + LOffsets[LStE], LStY + LStH), LStColor);
            end;

            { [SC] 셀그리드 밑줄 — 취소선과 같은 까닭으로 구간마다 한 번 긋는다(위 덩이 그리기 주석).
              주의: 감춘 글자는 폭 0 이라 선이 이어지고, 행 구간(LSegStart..LSegEnd) 밖은 다음 행이 긋는다. }
            for var LRi := 0 to High(LRanges) do
            begin
              if not (fsUnderline in LRanges[LRi].Style) then
              begin
                Continue;
              end;

              var LUlS := EnsureRange(LRanges[LRi].StartChar, LSegStart, LSegEnd);
              var LUlE := EnsureRange(LRanges[LRi].StartChar + LRanges[LRi].Length, LSegStart, LSegEnd);

              if LUlE <= LUlS then
              begin
                Continue;
              end;

              var LUlColor := LRanges[LRi].Color;
              if LUlColor = TColors.SysNone then
              begin
                LUlColor := FColors.EditorForeground;
              end;

              var LUlH := Max(1, MulDiv(1, CurrentPPI, 96));
              var LUlY := LTextY + Round(FPaintHelper.CharHeight * LRowScale) - LUlH - Max(1, MulDiv(1, CurrentPPI, 96));
              D2D.FillRect(Rect(LRowX0 + LOffsets[LUlS], LUlY, LRowX0 + LOffsets[LUlE], LUlY + LUlH), LUlColor);
            end;
            end;

            // 코드 폴딩 접힘 표시 — collapsed 헤더 줄 텍스트 뒤에 인디케이터(...) + collapsed 라인(옵션)
            if (LColFold <> nil) and LIsLastRow then // SC: 줄 바꿈 — 줄 끝 장식은 마지막 행에만
            begin
              if cfoShowCollapsedLine in FCodeFolding.Options then
                D2D.DrawLine(FLeftMarginWidth, LY + LLineHeight - 1, TextAreaRight, LY + LLineHeight - 1,
                  FColors.CodeFoldingCollapsedLine);

              if FCodeFolding.Hint.Indicator.Visible then
              begin
                { 주의: <c>Indicator.Width</c> 는 비트맵 폭이었고 그 비트맵은 없어졌다 — 늘 0 이라
                  아래 보정을 타고 24 가 됐다. 셈을 숨기지 말고 그 값을 그대로 적는다. }
                const MARK_W = 24;
                var LMarkX := LRowX0 + LOffsets[LText.Length] + FPaintHelper.CharWidth; // SC: 줄 바꿈
                var LMarkRect := Rect(LMarkX, LY + 2, LMarkX + MARK_W, LY + LLineHeight - 2);

                if FColors.EditorBackground <> FColors.CodeFoldingHintIndicatorBackground then
                  D2D.FillRect(LMarkRect, FColors.CodeFoldingHintIndicatorBackground);

                if hioShowBorder in FCodeFolding.Hint.Indicator.Options then
                begin
                  var LBc := FColors.CodeFoldingHintIndicatorBorder;
                  D2D.DrawLine(LMarkRect.Left, LMarkRect.Top, LMarkRect.Right, LMarkRect.Top, LBc);
                  D2D.DrawLine(LMarkRect.Left, LMarkRect.Bottom, LMarkRect.Right, LMarkRect.Bottom, LBc);
                  D2D.DrawLine(LMarkRect.Left, LMarkRect.Top, LMarkRect.Left, LMarkRect.Bottom, LBc);
                  D2D.DrawLine(LMarkRect.Right, LMarkRect.Top, LMarkRect.Right, LMarkRect.Bottom, LBc);
                end;

                if hioShowMark in FCodeFolding.Hint.Indicator.Options then
                begin
                  var LMc2 := FColors.CodeFoldingHintIndicatorMark;
                  var LDotSpace := (LMarkRect.Width - 8) div 4;
                  if LDotSpace < 2 then
                    LDotSpace := 2;
                  var LDotY := (LMarkRect.Top + LMarkRect.Bottom) div 2;
                  var LDotX := LMarkRect.Left + LDotSpace + (LMarkRect.Width - LDotSpace * 4 - 6) div 2;
                  for var LDot := 1 to 3 do
                  begin
                    D2D.FillRect(Rect(LDotX, LDotY, LDotX + 2, LDotY + 2), LMc2);
                    LDotX := LDotX + LDotSpace + 2;
                  end;
                end;
              end;
            end;
          end;

          if LColFold = nil then
          begin
            DoPaintLineOverlay(LIndex, lplAboveText, LOverlayRect, LOffsets, LConcealed, LIsFirstRow, LIsLastRow);
          end;

          // 인레이 힌트(줄 끝 인라인 주석) — Phase 5. 코드 컬럼 안 밀림(캐럿/클릭 무영향).
          for var LHi := 0 to High(FInlineHints) do
            if LIsLastRow and (FInlineHints[LHi].Line = LIndex) then // SC: 줄 바꿈 — 줄 끝에 붙으므로 마지막 행에만
              FD2DRenderer.DrawText(FInlineHints[LHi].Text, LRowX0 + LOffsets[LText.Length] + LCharWidth, LTextY,
                FColors.LeftMarginLineNumbers);

          { [SC] 파생이 줄 끝에 덧붙이는 글(린트 메시지 등) — 인레이 힌트와 같은 자리다. }
          var LEndColor := FColors.LeftMarginLineNumbers;
          var LEndBack := TColors.SysNone;
          // SC: 줄 바꿈 — 줄 끝 글은 마지막 행에만(이어지는 행에서는 묻지도 않는다).
          var LEndText := '';
          if LIsLastRow then
          begin
            LEndText := DoGetLineEndText(LIndex + 1, LEndColor, LEndBack);
          end;

          if LEndText <> '' then
          begin
            var LEndX := LRowX0 + LOffsets[LText.Length] + LCharWidth * 2;

            { 주의: <b>판만 옅게 깔고 글자는 또렷하게 쓴다</b>(사용자 지시 2026-09-15). 글자만
                놓으면 본문과 <b>같은 글</b>로 읽혀 어디까지가 문서이고 어디부터가 편집기가 한
                말인지 가려지지 않는다. 판이 그것을 가른다.
              주의: <b>글자를 판과 같은 색으로 두지 않는다</b> — 옅은 판 위에 같은 색 글자를 올리면
                <b>대비가 사라져 판만 보이고 글은 안 읽힌다</b>(실측). 등급을 말하는 것은 판이고,
                글자는 읽히는 것이 먼저다.
              주의: 알파를 낮게 잡는다 — 짙으면 그것이 강조가 되어 정작 본문 쪽 물결이 묻힌다.
              주의: 세로는 <b>글자 상자</b>에 맞춘다(줄 높이는 GDI 자라 글자와 어긋난다 — 물결 주석). }
            if LEndBack <> TColors.SysNone then
            begin
              var LEndW := FD2DRenderer.TextWidth(LEndText);
              var LEndPad := Max(LCharWidth div 2, 2);
              var LEndBox := Rect(LEndX - LEndPad, LTextY,
                LEndX + LEndW + LEndPad, LTextY + Ceil(FD2DRenderer.InkBottom));

              D2D.FillRoundRect(LEndBox, Max(MulDiv(3, FCurrentPPI, 96), 2), LEndBack, 0.16);
            end;

            FD2DRenderer.DrawText(LEndText, LEndX, LTextY, LEndColor);
            DoLineEndTextPainted(LIndex + 1,
              Rect(LEndX, LY, LEndX + FD2DRenderer.TextWidth(LEndText), LY + LLineHeight));
          end;

          // 인라인 고스트 텍스트(추천 미리보기) — 캐럿 위치 뒤에 흐린 색으로 표시. Tab 으로 수락(데모/소비처에서 처리).
          //   전경/배경을 40:60 으로 섞어 "여긴 입력 후보(아직 미확정)"임을 직관적으로 구분.
          // SC: 줄 바꿈 — 고스트 글은 캐럿 자리가 든 행에만(행 경계면 다음 행, 줄 끝이면 마지막 행).
          var LGhostChar0 := EnsureRange(FD2DGhostChar - 1, 0, LText.Length);
          if (LIndex = FD2DGhostLine) and (FD2DGhostText <> '') and (LGhostChar0 >= LSegStart) and
            ((LGhostChar0 < LSegEnd) or LIsLastRow) then
          begin
            var LGhostX := LRowX0 + LOffsets[LGhostChar0];
            var LGhostFg := ColorToRGB(FColors.EditorForeground);
            var LGhostBg := ColorToRGB(FColors.EditorBackground);
            var LGhostColor := TColor(RGB(
              (GetRValue(LGhostFg) * 2 + GetRValue(LGhostBg) * 3) div 5,
              (GetGValue(LGhostFg) * 2 + GetGValue(LGhostBg) * 3) div 5,
              (GetBValue(LGhostFg) * 2 + GetBValue(LGhostBg) * 3) div 5));
            FD2DRenderer.DrawText(FD2DGhostText, LGhostX, LTextY, LGhostColor);
          end;

        finally
          D2D.PopClip;
        end;

        { ── 진단 물결 밑줄(구문 오류) ── 좌표는 컬럼→픽셀 오프셋(LOffsets, 0..Length)을 사용 —
            글리프/선택/검색 강조와 동일 모델.

          주의: <b>여기서는 <u>자리만 적어 둔다</u>.</b> 물결은 글자 밑에 서야 하는데 그 자리가 줄 상자
            안에 없다 — 실측(D2Coding 10pt @96DPI)으로 줄 상자는 15px, 잉크 밑은 13.92px 라
            남는 자리가 1px 뿐이다. 줄 상자를 넘겨 그려야 하고, 그러면 <b>다음 줄이 제 배경을
            칠하면서 지운다</b>. 그래서 모아 두었다가 줄 루프가 끝난 뒤 한꺼번에 그린다. }
        if Assigned(FDiagnostics) and (FDiagnostics.Count > 0) then
        begin
          begin
            var LMaxCol := LText.Length;
            for var LDi := 0 to FDiagnostics.Count - 1 do
            begin
              var LDiag := FDiagnostics[LDi];
              if LDiag.Line0 <> LIndex then
              begin
                Continue;
              end;

              // 컬럼 구간을 줄 길이에 맞춰 안전하게 클램프([0, Length]). 빈 줄/폭 0 이면 건너뛴다.
              var LCol1 := EnsureRange(LDiag.StartCol, 0, LMaxCol);
              var LCol2 := EnsureRange(LDiag.EndCol, 0, LMaxCol);
              if LCol2 <= LCol1 then
              begin
                if LCol1 < LMaxCol then
                begin
                  LCol2 := LCol1 + 1; // 0-폭 진단도 글자 1개 폭으로 표시
                end
                else
                begin
                  Continue; // 줄 끝(폭 0) — 그릴 공간 없음
                end;
              end;

              // SC: 줄 바꿈 — 행 구간과 겹치는 부분만. 겹치지 않으면 다른 행 몫이다.
              LCol1 := Max(LCol1, LSegStart);
              LCol2 := Min(LCol2, LSegEnd);
              if LCol2 <= LCol1 then
              begin
                Continue;
              end;

              var LWaveX1 := LRowX0 + LOffsets[LCol1];
              var LWaveX2 := LRowX0 + LOffsets[LCol2];

              { 안 쓰는 코드: 글자를 흐리게 — 글자를 그린 뒤 배경색을 반만 덮는다(토큰 색은 그대로).
                줄 상자 안이라 다음 줄에 지워지지 않는다(물결과 달리 바로 그린다). }
              if LDiag.Fade then
              begin
                D2D.FillRect(Rect(LWaveX1, LY, LWaveX2, LY + LLineHeight), FColors.EditorBackground, 0.5);
                Continue;
              end;

              { 주의: <b>「글자 밑」을 줄 높이로 가늠하지 않는다.</b> 줄 높이는 PaintHelper 의 GDI
                  <c>tmHeight</c> 인데 글자는 <c>FD2DRenderer</c>(DirectWrite)가 그린다 — 자가 둘이라
                  값이 어긋난다. 예전 코드가 <c>LY + LLineHeight - 2</c>(=13) 에 그었는데 잉크는
                  13.92 까지 내려와 <b>글자 위에 겹쳐</b> 그려졌다. 한글은 디센더가 없어 잉크가
                  베이스라인에 딱 맞으므로 특히 들러붙어 보인다.
                주의: 진폭·간격도 96DPI 기준으로 올린다 — 예전엔 2px 고정이라 200% 에서 실처럼 가늘었다. }
              var LWaveAmp := Max(MulDiv(2, FCurrentPPI, 96), 2);

              { 주의: <b>잉크 밑에 <u>바로</u> 붙인다</b>(사용자 지시 2026-09-16: 「물결표시를 살짝 위로
                  올려야함」). 한때 잉크 밑에서 1px 더 띄웠는데, 줄 상자가 잉크 밑으로 1px 남짓뿐이라
                  그 간격만큼 물결이 <b>다음 줄 쪽으로</b> 내려가 어느 글자의 밑줄인지 흐려졌다.
                주의: <c>Ceil(InkBottom)</c> 은 잉크 <b>밑</b>이다 — 위의 예전 결함(줄 높이 − 2 로 가늠해
                  글자 위에 겹침)으로 돌아가지 않는다. }
              var LWaveY := LY + Ceil(FD2DRenderer.InkBottom * LRowScale);

              if LWaveCount >= Length(LWaves) then
              begin
                SetLength(LWaves, Max(16, LWaveCount * 2));
              end;

              LWaves[LWaveCount].X1 := LWaveX1;
              LWaves[LWaveCount].X2 := LWaveX2;
              LWaves[LWaveCount].Y := LWaveY;
              LWaves[LWaveCount].Amplitude := LWaveAmp;
              LWaves[LWaveCount].Color := LDiag.Color;
              Inc(LWaveCount);
            end;
          end;
        end;
      end;

      LLineHeight := LBaseLineHeight; // [SC] 가변 행 높이 — 행 루프가 바꿔 둔 것을 되돌린다

      // SC: 픽셀 스크롤 — 마지막 행 아래(문서 끝)에 붙은 뷰 존. 행 루프는 이 칸을 모른다.
      var LEndTop := RowPaintTop(LLayout, LLayout.RowCount);
      if LEndTop < LTextBottom then
      begin
        PaintD2DViewZones(LLayout.ZonesAt(LLayout.RowCount), LEndTop, LTextX0);
      end;
    finally
      D2D.PopClip;
    end;

    { ── 모아 둔 진단 물결 밑줄을 한꺼번에 그린다 ──
      주의: 줄 루프가 <b>모두 끝난 뒤</b>라야 아랫줄 배경에 덮이지 않는다(위 LWaves 주석). }
    if LWaveCount > 0 then
    begin
      D2D.PushClip(Rect(FLeftMarginWidth, LTopOffset, TextAreaRight, TextAreaBottom));
      try
        for var LWi := 0 to LWaveCount - 1 do
        begin
          var LSeg := LWaves[LWi];

          // 톱니선: 진폭만큼 가로로 가면서 Y 를 위/아래로 번갈아 — 물결(wavy) 근사.
          var LWaveUp := True;
          var LWaveX := LSeg.X1;

          while LWaveX < LSeg.X2 do
          begin
            var LWaveNextX := Min(LWaveX + LSeg.Amplitude, LSeg.X2);
            var LWaveY1 := LSeg.Y + System.Math.IfThen(LWaveUp, 0, LSeg.Amplitude);
            var LWaveY2 := LSeg.Y + System.Math.IfThen(LWaveUp, LSeg.Amplitude, 0);
            D2D.DrawLine(LWaveX, LWaveY1, LWaveNextX, LWaveY2, LSeg.Color);
            LWaveX := LWaveNextX;
            LWaveUp := not LWaveUp;
          end;
        end;
      finally
        D2D.PopClip;
      end;
    end;

    // 우측 마진 가이드 라인 (GDI PaintRightMargin 일치)
    if FRightMargin.Visible then
    begin
      var LRmX := LTextX0 + FRightMargin.Position * FPaintHelper.CharWidth;
      if LRmX > FLeftMarginWidth then
        D2D.DrawLine(LRmX, LTopOffset, LRmX, ClientHeight, FColors.RightMargin);
    end;

    // 가로 스크롤 그림자 (GDI PaintScrollShadow) — 텍스트 좌측에 검정 그라데이션(알파 rect 근사)
    if FScroll.Shadow.Visible and (FScrollHelper.HorizontalPosition <> 0) then
    begin
      var LShW := FScroll.Shadow.Width;
      if LShW < 1 then
        LShW := 8;
      for var LSx := 0 to LShW - 1 do
      begin
        var LSa: Single := (1 - LSx / LShW) * 0.35;
        D2D.FillRect(Rect(FLeftMarginWidth + LSx, LTopOffset, FLeftMarginWidth + LSx + 1, ClientHeight),
          TColor($000000), LSa);
      end;
    end;

    // caret — DCRT 가 HDC 에 출력하므로 단일 캐럿은 OS 캐럿(네이티브 블링킹)을 사용. UpdateCaret 가 위치/표시 담당.
    // (직접 그린 정적 캐럿 제거 → 블링킹 복원)

    // SC: 픽셀 스크롤 — 동기편집·멀티캐럿·스니펫 표시도 글자 영역으로 자른다. 위가 잘린 첫 행에 걸리면
    //   ViewPositionToPixels 의 Y 가 룰러·위 여백 쪽으로 올라가 그 위에 그려진다.
    D2D.PushClip(Rect(FLeftMarginWidth, LTopOffset, TextAreaRight, LTextBottom));
    try
      // 동기편집 박스 (GDI PaintSyncItems 대응 — 네이티브 D2D 사각 테두리).
      if FSyncEdit.Active and FSyncEdit.Visible and Assigned(FSyncEdit.SyncItems) then
      begin
        var LSeLen := FSyncEdit.EditEndPosition.Char - FSyncEdit.EditBeginPosition.Char;

        // 편집 기준 단어 테두리 + 동기 단어 테두리(첫 원소는 기준, 색 구분)
        for var LSeI := -1 to FSyncEdit.SyncItems.Count - 1 do
        begin
          var LSeTp: TTextEditorTextPosition;
          var LSeColor: TColor;
          if LSeI < 0 then
          begin
            LSeTp := FSyncEdit.EditBeginPosition;
            LSeColor := FColors.SyncEditEditBorder;
          end
          else
          begin
            LSeTp := PTextEditorTextPosition(FSyncEdit.SyncItems.Items[LSeI])^;
            LSeColor := FColors.SyncEditWordBorder;
          end;

          // SC: 픽셀 스크롤 — 가시 판정은 배치 기준(부분 행 포함). 옛 판정은 글줄을 뷰 행과 비교했고
          //   버림값 VisibleCount 라 맨 아래 걸친 행을 놓쳤다. 항목 순서를 가정하지 않게 Break 대신 Continue.
          var LSeVp := TextToViewPosition(LSeTp);
          if not IsViewRowOnScreen(LSeVp.Row) then
          begin
            Continue;
          end;

          var LSePt := ViewPositionToPixels(LSeVp);
          var LSeX1 := LSePt.X;
          var LSeY1 := LSePt.Y;
          LSeVp.Column := LSeVp.Column + LSeLen;
          var LSeX2 := ViewPositionToPixels(LSeVp).X;
          // SC: 픽셀 스크롤 — view zone 높이는 ViewPositionToPixels(LSePt) 가 이미 반영한다. 손 보정 삭제.

          var LSeRowH := LLineHeight;
          if Length(FLineScales) > 0 then
          begin
            LSeRowH := RowLayout.RowHeight(LSeVp.Row - 1); // [SC] 가변 행 높이
          end;

          var LSeY2 := LSeY1 + LSeRowH;
          D2D.DrawLine(LSeX1, LSeY1, LSeX2, LSeY1, LSeColor);
          D2D.DrawLine(LSeX1, LSeY2, LSeX2, LSeY2, LSeColor);
          D2D.DrawLine(LSeX1, LSeY1, LSeX1, LSeY2, LSeColor);
          D2D.DrawLine(LSeX2, LSeY1, LSeX2, LSeY2, LSeColor);
        end;
      end;

      // 멀티캐럿 (GDI PaintCaret 대응 — 네이티브 D2D 세로선). 타이머가 FMultiEdit.Draw 토글+Invalidate 로 블링킹.
      if Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0) and FMultiEdit.Draw and not GetSelectionAvailable then
      begin
        var LMcColor := FColors.EditorForeground;
        if FColors.CaretMultiEditBackground <> TColors.SysNone then
        begin
          LMcColor := FColors.CaretMultiEditBackground;
        end;

        for var LMcI := 0 to FMultiEdit.Carets.Count - 1 do
        begin
          var LMcRec := FMultiEdit.Carets[LMcI]^;
          // SC: 픽셀 스크롤 — 가시 판정은 배치 기준(부분 행 포함).
          if not IsViewRowOnScreen(LMcRec.ViewPosition.Row) then
          begin
            Continue;
          end;

          var LMcPt := ViewPositionToPixels(LMcRec.ViewPosition);
          // SC: 픽셀 스크롤 — view zone 높이는 ViewPositionToPixels 가 이미 반영한다. 손 보정 삭제.

          var LMcRowH := LLineHeight;
          if Length(FLineScales) > 0 then
          begin
            LMcRowH := RowLayout.RowHeight(LMcRec.ViewPosition.Row - 1); // [SC] 가변 행 높이
          end;

          D2D.FillRect(Rect(LMcPt.X, LMcPt.Y, LMcPt.X + 2, LMcPt.Y + LMcRowH), LMcColor);
        end;
      end;

      { the caret (Windows' own is not seen: no window of the control's own) }
      var LDrawnCaret: TRect;
      if DrawnCaretRect(LDrawnCaret) then
      begin
        D2D.FillRect(LDrawnCaret, FColors.EditorForeground);
      end;

      // [SC] 스니펫 placeholder 입력 표시 — 호스트가 제공한 마크에 D2D 박스(외곽선)를 그린다.
      //   "여기 입력" 가이드. view zone 보정 포함(텍스트 렌더와 동일 좌표) → OS 캐럿/BitBlt 충돌 없음.
      for var LSm in GetSnippetMarks do
      begin
        if LSm.Len <= 0 then
        begin
          Continue;
        end;

        var LSmVp := TextToViewPosition(GetPosition(LSm.Char, LSm.Line));
        // SC: 픽셀 스크롤 — 가시 판정은 배치 기준(부분 행 포함).
        if not IsViewRowOnScreen(LSmVp.Row) then
        begin
          Continue;
        end;

        var LSmP1 := ViewPositionToPixels(LSmVp);
        var LSmX2 := ViewPositionToPixels(TextToViewPosition(GetPosition(LSm.Char + LSm.Len, LSm.Line))).X;
        // SC: 픽셀 스크롤 — view zone 높이는 ViewPositionToPixels(LSmP1) 가 이미 반영한다. 손 보정 삭제.

        var LSmRowH := LLineHeight;
        if Length(FLineScales) > 0 then
        begin
          LSmRowH := RowLayout.RowHeight(LSmVp.Row - 1); // [SC] 가변 행 높이
        end;

        var LSmY2 := LSmP1.Y + LSmRowH;
        var LSmColor := TColor($00A08278);
        if LSm.IsCurrent then
        begin
          LSmColor := FColors.EditorForeground;
        end;

        D2D.DrawLine(LSmP1.X, LSmP1.Y, LSmX2, LSmP1.Y, LSmColor);
        D2D.DrawLine(LSmP1.X, LSmY2, LSmX2, LSmY2, LSmColor);
        D2D.DrawLine(LSmP1.X, LSmP1.Y, LSmP1.X, LSmY2, LSmColor);
        D2D.DrawLine(LSmX2, LSmP1.Y, LSmX2, LSmY2, LSmColor);
      end;
    finally
      D2D.PopClip;
    end;

    // 미니맵 (Task 7): 미니맵 폰트로 축소 텍스트 렌더(토큰 색) + 뷰포트 인디케이터. GDI 방식에 근접.
    if FMinimap.Visible then
    begin
      var LMmLeft := 0;
      var LMmRight := 0;
      GetMinimapLeftRight(LMmLeft, LMmRight);
      var LMmBg := FColors.EditorBackground;
      if FColors.MinimapBackground <> TColors.SysNone then
      begin
        LMmBg := FColors.MinimapBackground;
      end;
      D2D.FillRect(Rect(LMmLeft, 0, LMmRight, ClientHeight), LMmBg);

      var LMmLineH := FMinimap.CharHeight; // 미니맵 줄 높이(미니맵 폰트 기준)
      if LMmLineH < 1 then
        LMmLineH := 3;

      // 폰트 em 을 줄 높이에 맞춤(줄 간격보다 글자가 커서 벌어져 보이던 문제 방지 → GDI 처럼 촘촘).
      var LMmSizeDip: Single := LMmLineH;

      // 미니맵은 독립 패널 — 룰러 높이만큼 비우지 않고 클라이언트 최상단부터 채운다.
      D2D.PushClip(Rect(LMmLeft, 0, LMmRight, ClientHeight));
      try
        FD2DRenderer.SetLineHeight(LMmLineH);
        FD2DRenderer.SetFont(FFonts.Minimap.Name, LMmSizeDip, FFonts.Minimap.Style);

        // GDI 와 동일: FMinimap.TopLine 부터 렌더(미니맵 자체 스크롤)
        var LMmStart := FMinimap.TopLine - 1; // 0-base
        if LMmStart < 0 then
          LMmStart := 0;

        // SC: 줄 바꿈 — 켜져 있으면 화면 행마다 그 행 구간만 그린다(FMinimap.TopLine·뷰포트가 행 기준이다).
        //   표가 글과 어긋나 있으면(재구축이 미뤄진 사이) 이번 프레임은 옛 줄 단위로 물러선다.
        var LMmWrapped := FWordWrap.Active and (FWrapRows.RowCount > 0) and (FWrapRows.LineCount = FLines.Count);
        var LMmLastLine := FLines.Count - 1;
        if LMmWrapped then
        begin
          PaintD2DMinimapWrappedRows(LMmStart, LMmLeft, LMmLineH);
          LMmLastLine := -1;
        end;

        for var LL := LMmStart to LMmLastLine do
        begin
          var LMmY := (LL - LMmStart) * LMmLineH;
          if LMmY > ClientHeight then
            Break;

          var LLineStr := FLines[LL];
          if LLineStr = '' then
            Continue;

          if LL = 0 then
            FHighlighter.ResetRange
          else
            FHighlighter.SetRange(FLines.Ranges[LL - 1]);
          FHighlighter.SetLine(LLineStr);

          var LMmRanges: TArray<TD2DColorRange> := [];
          while not FHighlighter.EndOfLine do
          begin
            var LTk: string;
            FHighlighter.GetToken(LTk);
            var LAt := FHighlighter.TokenAttribute;
            if (LTk <> '') and (LAt <> nil) and (LAt.Foreground <> TColors.SysNone) then
              LMmRanges := LMmRanges + [TD2DColorRange.Make(FHighlighter.TokenPosition, LTk.Length, LAt.Foreground, [])];
            FHighlighter.Next;
          end;

          FD2DRenderer.DrawColoredText(LLineStr, LMmLeft + 2, LMmY, LMmRanges, FColors.EditorForeground);
        end;

        // 글자 자리를 미니맵 글꼴로 재므로 복원하기 전에 그린다.
        PaintD2DMinimapMarks(LMmStart, LMmLeft, LMmRight, LMmLineH, LMmWrapped);

        // 폰트/줄높이 복원(다음 프레임 텍스트 렌더용)
        FD2DRenderer.SetFont(FFonts.Text.Name, LSizeDip, FFonts.Text.Style);
        FD2DRenderer.SetLineHeight(LLineHeight);

        // 뷰포트 인디케이터: GDI 와 동일 위치 (TopLine - FMinimap.TopLine)*CharHeight, 콘텐츠로 클램프
        // SC: 줄 바꿈 — 뷰포트 셈은 MinimapViewportRows 로 뗐다(줄 바꿈이면 행 기준).
        var LVpTopRow: Integer;
        var LVpLines: Integer;
        MinimapViewportRows(LVpTopRow, LVpLines);
        var LVpTop := LVpTopRow * LMmLineH;
        // 글자 위에 비치는 회색 — 마우스를 올리거나 끄는 동안은 더 진하다.
        var LVpAlpha: Single := FMinimap.Indicator.AlphaBlending / 255;
        var LVpColor := FColors.MinimapVisibleRows;
        if not FMinimap.Indicator.Shaded then
        begin
          LVpColor := FColors.ActiveLineBackground;
        end
        else if FMinimapHot or FMinimap.Clicked then
        begin
          LVpAlpha := Min(LVpAlpha * 1.4, 1);
        end;

        D2D.FillRect(Rect(LMmLeft, LVpTop, LMmRight, LVpTop + LVpLines * LMmLineH),
          LVpColor, LVpAlpha);

        { 주의: <c>moShowBookmarks</c> 는 <b>선언만 있고 아무 데서도 읽지 않았다</b> — 옵션을 켜도
            아무 일이 없었다(실측 2026-09-10). GDI 미니맵 시절의 잔재로 보인다. 여기서 잇는다.
          주의: 왼쪽 가장자리에 <b>띠</b>로 긋는다 — 축소된 글자 위에 겹쳐도 읽는 것을 방해하지 않고,
            여러 개가 가까이 있어도 세로로 구분된다. }
        if moShowBookmarks in FMinimap.Options then
        begin
          var LMmBmColor := FColors.MinimapBookmark;

          if LMmBmColor = TColors.SysNone then
          begin
            LMmBmColor := FColors.EditorForeground;
          end;

          var LMmBmWidth := Max(MulDiv(3, FCurrentPPI, 96), 3);

          for var LBi := 0 to FBookmarkList.Count - 1 do
          begin
            var LBm := FBookmarkList.Items[LBi];

            if not LBm.Visible then
            begin
              Continue;
            end;

            var LBmY := (LBm.Line - LMmStart) * LMmLineH;
            // SC: 줄 바꿈 — 행 단위로 그렸으면 그 줄의 첫 행에 긋는다.
            //   접혀 숨은 줄은 행이 없다 — FirstRowOf 가 다음 보이는 줄을 주므로 남의 줄에 긋지 않게 건너뛴다.
            if LMmWrapped then
            begin
              var LBmLine := EnsureRange(LBm.Line, 0, FWrapRows.LineCount - 1);
              if FWrapRows.RowCountOf(LBmLine) = 0 then
              begin
                Continue;
              end;

              LBmY := (FWrapRows.FirstRowOf(LBmLine) - LMmStart) * LMmLineH;
            end;

            if (LBmY < 0) or (LBmY > ClientHeight) then
            begin
              Continue;
            end;

            D2D.FillRect(Rect(LMmLeft, LBmY, LMmLeft + LMmBmWidth, LBmY + Max(LMmLineH, 2)),
              LMmBmColor);
          end;
        end;

        // 미니맵 우상단 닫기 버튼[×] — 클릭 시 Minimap.Visible := False
        var LMmCloseW := 16;
        var LMmCloseH := 16;
        var LMmCloseTop := 2;
        var LMmCloseRight := LMmRight - 4; // 우측 여백(2 → 4)으로 살짝 안쪽 정렬
        FD2DMinimapCloseRect := Rect(LMmCloseRight - LMmCloseW, LMmCloseTop, LMmCloseRight, LMmCloseTop + LMmCloseH);

        D2D.FillRect(FD2DMinimapCloseRect, FColors.LeftMarginBackground, 0.85);
        D2D.DrawLine(FD2DMinimapCloseRect.Left, FD2DMinimapCloseRect.Top,
          FD2DMinimapCloseRect.Right, FD2DMinimapCloseRect.Top, FColors.LeftMarginLineNumbers);
        D2D.DrawLine(FD2DMinimapCloseRect.Left, FD2DMinimapCloseRect.Bottom,
          FD2DMinimapCloseRect.Right, FD2DMinimapCloseRect.Bottom, FColors.LeftMarginLineNumbers);
        D2D.DrawLine(FD2DMinimapCloseRect.Left, FD2DMinimapCloseRect.Top,
          FD2DMinimapCloseRect.Left, FD2DMinimapCloseRect.Bottom, FColors.LeftMarginLineNumbers);
        D2D.DrawLine(FD2DMinimapCloseRect.Right, FD2DMinimapCloseRect.Top,
          FD2DMinimapCloseRect.Right, FD2DMinimapCloseRect.Bottom, FColors.LeftMarginLineNumbers);

        // X 자(두 대각선)
        D2D.DrawLine(FD2DMinimapCloseRect.Left + 4, FD2DMinimapCloseRect.Top + 4,
          FD2DMinimapCloseRect.Right - 4, FD2DMinimapCloseRect.Bottom - 4, FColors.EditorForeground);
        D2D.DrawLine(FD2DMinimapCloseRect.Right - 4, FD2DMinimapCloseRect.Top + 4,
          FD2DMinimapCloseRect.Left + 4, FD2DMinimapCloseRect.Bottom - 4, FColors.EditorForeground);
      finally
        D2D.PopClip;
      end;
    end
    else
      FD2DMinimapCloseRect := TRect.Empty; // 미니맵 안 보이면 히트 영역 무효화

    // 네이티브 스크롤바 — 맨 마지막에 그려 미니맵/그림자/여백선 위에 얹는다. 텍스트와 같은
    // 프레임으로 원자 출력되므로 비클라이언트 시절의 흰색 깜빡임이 구조적으로 불가능하다.
    PaintD2DScrollBars;
  finally
    FD2DRenderer.EndDraw;   // 렌더러 클립 정리(실제 EndDraw 는 캔버스)
    D2D.EndDraw;            // SC 캔버스 DCRT → HDC 출력
  end;
  Result := True;
end;

procedure TCustomTextEditor.Paint;
var
  LCancelled: Boolean;
begin
  LCancelled := False;

  if FLines.ShowProgress then
  begin
    if Assigned(FEvents.OnLoadingProgress) then
      FEvents.OnLoadingProgress(Self, LCancelled)
    else
    if Assigned(Parent) then
      PaintProgressBar;

    FLines.LoadingCancelled := LCancelled;

    Exit;
  end;

  // OS 캐럿을 paint 전에 숨김(GDI 의 BeginPaint 자동 숨김과 동일 역할).
  // 안 숨기면 Windows 가 캐럿 아래 "이전 프레임" 저장 픽셀을 새 프레임 위에 복원 → 편집 후 잔상(틈) 발생.
  HideCaret;

  // SC: 픽셀 스크롤 — 뷰 존 변경이 미뤄 둔 막대 갱신. 그리기 전에 치러야 막대·가시 줄 수가 이번 프레임에 맞는다.
  if FScrollBarsPending then
  begin
    UpdateScrollBars;
  end;

  // SC: 픽셀 스크롤 — 그리기 도중 배치 재구축이 옮긴 스크롤은 그리기가 끝난 뒤에 알린다(재진입 방지)
  Inc(FPaintingD2D);
  try
    PaintD2D;
  finally
    Dec(FPaintingD2D);
  end;

  NotifyScrollYChangedByLayout;

  // [SC] OnPaint 오버레이(스니펫 탭스톱 마커 등) — 본문 프레임을 닫은 뒤 <b>새 D2D 프레임</b>으로
  //   텍스트 위에 얹는다(TTextEditorPaintEvent 주석 참조).
  DoOnPaint;

  if not FCaret.NonBlinking.Active and not Assigned(FMultiEdit.Carets) then
    UpdateCaret; // OS 캐럿 위치/표시(네이티브 블링킹) — 새 위치에 깨끗한 픽셀 저장
end;


procedure TCustomTextEditor.CreateCollapsedBackup;
var
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
begin
  if not IsCodeFoldingVisible or not FCodeFoldings.AnyCollapsed then
    Exit;

  FCodeFoldings.CollapsedBackup := TList<Integer>.Create;

  for var LIndex := 0 to Length(FCodeFoldings.RangeFromLine) - 1 do
  begin
    LCodeFoldingRange := FCodeFoldings.RangeFromLine[LIndex];

    if Assigned(LCodeFoldingRange) and LCodeFoldingRange.Collapsed then
      FCodeFoldings.CollapsedBackup.Add(LCodeFoldingRange.FromLine);
  end;
end;

procedure TCustomTextEditor.PaintProgress(Sender: TObject);
begin
  Paint;
end;

{ ── 인쇄(IPrintable) ───────────────────────────────────────────────────────
  주의: <b>SC 공용 인쇄에 얹는다.</b> 예전에는 편집기 옆에 붙이는 별도 컴포넌트
  (<c>TTextEditorPrint</c>)가 <c>Printer.Canvas</c> 에 GDI 로 찍고, 미리보기는 또 따로
  화면 DC 에 배율을 걸어 다시 그렸다 — 인쇄·미리보기·PDF 가 세 벌이었고 PDF 는 아예 없었다.
  <c>IPrintable</c> 하나만 채우면 그 셋이 <b>같은 코드</b>에서 나온다:
    · 인쇄     — TPrintJob → ID2D1PrintControl(벡터, XPS)
    · 미리보기 — TPrintPreviewForm → TD2DBitmapCanvas
    · PDF      — TPrintExport → SCPdfVectorCanvas(벡터)
  주의: 좌표는 <b>96DPI 논리 단위</b>다(TPrintPageInfo). 화면 DPI·확대 배율은 여기 오지 않는다 —
    그것을 섞으면 종이가 화면 배율을 따라 커진다. }

function TCustomTextEditor.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  Result := 0;

  FPrintRowsPerPage := 0;

  if (FLines = nil) or (FLines.Count = 0) or (APage.ContentRect.Height <= 0) then
  begin
    Exit;
  end;

  { 주의: <b>줄 높이를 글꼴에서 끌어낸다</b> — 상수를 박으면 글꼴을 바꿔도 종이는 그대로다.
    pt → 96DPI 논리 px 는 ×96/72. 1.35 배는 화면(LineHeight)보다 조금 촘촘한 값이다:
    종이는 스크롤이 없어 한 장에 더 담기는 편이 낫다. }
  FPrintRowHeight := System.Math.Max(1, PrintBodyFontSize * 96 / 72 * 1.35);

  { 머리글(제목)과 바닥글(쪽번호) 몫을 먼저 뗀다 — 매 쪽에 되풀이된다. }
  var LBodyHeight := APage.ContentRect.Height;

  if FPrintHeaderFooter then
  begin
    LBodyHeight := LBodyHeight - PRINT_HEADER_H - PRINT_FOOTER_H;
  end;

  if LBodyHeight <= FPrintRowHeight then
  begin
    Exit;
  end;

  FPrintRowsPerPage := Trunc(LBodyHeight / FPrintRowHeight);

  if FPrintRowsPerPage <= 0 then
  begin
    Exit;
  end;

  Result := (FLines.Count + FPrintRowsPerPage - 1) div FPrintRowsPerPage;
end;

function TCustomTextEditor.PrintBodyFontSize: Integer;
begin
  { 주의: PreparePrint(줄 높이)와 PrintPage(글꼴)가 <b>같은 값</b>을 써야 한다 — 갈리면 줄이 겹치거나 쪽이 빈다. }
  Result := FPrintFontSize;

  if Result <= 0 then
  begin
    Result := FFonts.Text.Size;
  end;
end;

procedure TCustomTextEditor.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
begin
  if (FPrintRowsPerPage <= 0) or (FLines = nil) then
  begin
    Exit;
  end;

  var LLeft := APage.ContentRect.Left;
  var LRight := APage.ContentRect.Right;
  var LInk := TColorArgb.FromColor(TColors.Black);
  var LFaint := TColorArgb.FromColor(TColors.Gray);

  var LY := APage.ContentRect.Top;

  { ── 머리글: 제목 + 밑줄 ── }
  if FPrintHeaderFooter then
  begin
    var LTitle := APage.Title;

    if LTitle = '' then
    begin
      LTitle := FPrintTitle;
    end;

    if LTitle <> '' then
    begin
      ACanvas.SetFont(FFonts.Text.Name, PRINT_HEAD_PT, True);
      ACanvas.DrawText(LTitle, LLeft, APage.ContentRect.Top, LInk);
    end;

    var LRule := APage.ContentRect.Top + PRINT_HEADER_H - 4;

    ACanvas.DrawLine(LLeft, LRule, LRight, LRule, LFaint, 1);

    LY := LY + PRINT_HEADER_H;
  end;

  { ── 본문 ── }
  ACanvas.SetFont(FFonts.Text.Name, PrintBodyFontSize);

  var LFirst := (APage.PageIndex - 1) * FPrintRowsPerPage;
  var LLast := System.Math.Min(LFirst + FPrintRowsPerPage - 1, FLines.Count - 1);
  var LTextX := LLeft;

  { 주의: 줄 번호 칸은 <b>마지막 줄 번호의 폭</b>으로 잡는다 — 자릿수가 늘어도 본문이 밀리지 않는다. }
  if FLeftMargin.LineNumbers.Visible then
  begin
    var LNumW := ACanvas.MeasureText(FLines.Count.ToString + ' ').cx;

    LTextX := LLeft + LNumW;
  end;

  for var LIndex := LFirst to LLast do
  begin
    if FLeftMargin.LineNumbers.Visible then
    begin
      { 오른쪽 맞춤 — 자릿수가 달라도 끝이 가지런하다. }
      ACanvas.DrawText((LIndex + 1).ToString, LTextX - 4, LY, LFaint, taRightJustify);
    end;

    ACanvas.DrawText(FLines.ExpandedStrings[LIndex], LTextX, LY, LInk);

    LY := LY + FPrintRowHeight;
  end;

  if not FPrintHeaderFooter then
  begin
    Exit;
  end;

  { ── 바닥글: 쪽번호(가운데) ── }
  ACanvas.SetFont(FFonts.Text.Name, PRINT_FOOT_PT);

  var LFootY := APage.ContentRect.Bottom - PRINT_FOOTER_H + 4;

  ACanvas.DrawText(Format('%d / %d', [APage.PageIndex, APage.PageCount]),
    (LLeft + LRight) / 2, LFootY, LFaint, taCenter);
end;

function TCustomTextEditor.Print(const ATitle: string): Integer;
begin
  FPrintTitle := ATitle;

  var LOptions := TPrintOptions.Default;

  LOptions.Title := ATitle;

  Result := TPrintJob.Print(Self as IPrintable, LOptions);
end;

procedure TCustomTextEditor.PrintPreview(const ATitle: string);
begin
  FPrintTitle := ATitle;

  { 주의: 미리보기 창이 인쇄·PDF 내보내기까지 갖고 있다 — 여기서 또 만들 것이 없다. }
  TPrintPreviewForm.Execute(Self as IPrintable, ATitle);
end;

procedure  TCustomTextEditor.PaintProgressBar;
begin
  { 주의: <b>GDI 를 걷어냈다</b> — 예전에는 <c>Canvas.Rectangle</c> 이었다. 큰 파일을 여는 동안
    <b>화면에 보이는 것이 이 막대 하나뿐</b>인데 그것만 GDI 로 그리면, 본문이 D2D 로 바뀌는
    순간 배경이 한 번 튄다.
    주의: <see cref="BeginD2DPaint"/> 를 열지 못하면 그냥 물러난다 — 진행 막대는 없어도 되는 것이고,
      여기서 예외를 내면 <b>파일 여는 일 자체가 실패</b>한다. }
  if not BeginD2DPaint then
  begin
    Exit;
  end;

  try
    D2D.Clear(FColors.EditorBackground);

    var LTop := ClientRect.Bottom - 14;
    var LRight := Round((FLines.ProgressPosition / 100) * ClientRect.Width) - 8;

    D2D.FillRect(Rect(4, LTop, LRight, LTop + 8), FColors.LeftMarginLineNumbers);
  finally
    D2D.EndDraw;
  end;
end;

{$IFDEF TEXT_EDITOR_SPELL_CHECK}
function TCustomTextEditor.GetFirstSpellCheckIndex(const AMinimap: Boolean): Integer;
var
  LTextPosition: TTextEditorTextPosition;
begin
  Result := -1;

  if not AMinimap and Assigned(FSpellCheck) and Assigned(FSpellCheck.Items) and (FSpellCheck.Items.Count > 0) then
  begin
    Result := 0;

    while Result < FSpellCheck.Items.Count do
    begin
      LTextPosition := PTextEditorTextPosition(FSpellCheck.Items.Items[Result])^;

      if LTextPosition.Line + 1 >= FLineNumbers.TopLine then
        Break
      else
        Inc(Result);
    end;

    if Result = FSpellCheck.Items.Count then
      Result := -1;
  end;
end;
{$ENDIF}

procedure TCustomTextEditor.RedoItem;
var
  LChangeScrollPastEndOfLine: Boolean;
  LUndoItem: TTextEditorUndoItem;
  LMultiCaretRecord: TTextEditorMultiCaretRecord;
  LTextPosition: TTextEditorTextPosition;
  LCharChange, LLineChange: Integer;
  LSelectionStartPosition, LSelectionEndPosition: TTextEditorTextPosition;
  LTempText: string;
  LStrToDelete: PChar;
  LBeginX: Integer;
  LRun: PChar;
  LLength: Integer;
begin
  LChangeScrollPastEndOfLine := not (soPastEndOfLine in FScroll.Options);
  LUndoItem := FRedoList.PopItem;

  if Assigned(LUndoItem) then
  try
    FSelection.ActiveMode := LUndoItem.ChangeSelectionMode;

    IncPaintLock;

    if LChangeScrollPastEndOfLine then
      FScroll.SetOption(soPastEndOfLine, True);

    FUndoList.InsideRedo := True;

    case LUndoItem.ChangeReason of
      crCaret:
        begin
          FUndoList.AddChange(LUndoItem.ChangeReason, LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition, '', FSelection.ActiveMode, LUndoItem.ChangeBlockNumber);

          TextPosition := LUndoItem.ChangeCaretPosition;
          SelectionStartPosition := LUndoItem.ChangeBeginPosition;
          SelectionEndPosition := LUndoItem.ChangeEndPosition;
        end;
      crMultiCaret:
        if Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0) then
        begin
          LMultiCaretRecord := FMultiEdit.Carets[0]^;
          LTextPosition := ViewToTextPosition(LMultiCaretRecord.ViewPosition);

          FUndoList.AddChange(LUndoItem.ChangeReason, LTextPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition, '', FSelection.ActiveMode, LUndoItem.ChangeBlockNumber);

          LCharChange := LUndoItem.ChangeCaretPosition.Char - LTextPosition.Char;
          LLineChange := LUndoItem.ChangeCaretPosition.Line - LTextPosition.Line;

          for var LIndex := 0 to FMultiEdit.Carets.Count - 1 do
          begin
            LMultiCaretRecord := FMultiEdit.Carets[LIndex]^;

            LTextPosition := ViewToTextPosition(LMultiCaretRecord.ViewPosition);
            Inc(LTextPosition.Char, LCharChange);
            Inc(LTextPosition.Line, LLineChange);
            LMultiCaretRecord.ViewPosition := TextToViewPosition(LTextPosition);
          end;
        end;
      crSelection:
        begin
          FUndoList.AddChange(LUndoItem.ChangeReason, LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition, '', LUndoItem.ChangeSelectionMode, LUndoItem.ChangeBlockNumber);

          SetTextPositionAndSelection(LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition);
        end;
      crInsert, crPaste, crDragDropInsert:
        begin
          LTextPosition := TextPosition;
          LSelectionStartPosition := SelectionStartPosition;
          LSelectionEndPosition := SelectionEndPosition;

          SetTextPositionAndSelection(LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeBeginPosition);

          DoSelectedText(LUndoItem.ChangeSelectionMode, PChar(LUndoItem.ChangeString), False,
            LUndoItem.ChangeBeginPosition, LUndoItem.ChangeBlockNumber);

          IncCharacterCount(LUndoItem.ChangeString);

          FUndoList.AddChange(LUndoItem.ChangeReason, LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition, '', LUndoItem.ChangeSelectionMode, LUndoItem.ChangeBlockNumber);

          TextPosition := LTextPosition;
          SelectionStartPosition := LSelectionStartPosition;
          SelectionEndPosition := LSelectionEndPosition;
        end;
      crDelete:
        begin
          LTextPosition := TextPosition;
          LSelectionStartPosition := SelectionStartPosition;
          LSelectionEndPosition := SelectionEndPosition;

          SetTextPositionAndSelection(LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition);

          LTempText := SelectedText;

          DoSelectedText(LUndoItem.ChangeSelectionMode, PChar(LUndoItem.ChangeString), False,
            LUndoItem.ChangeBeginPosition, LUndoItem.ChangeBlockNumber);

          FPosition.SelectionEnd := LUndoItem.ChangeEndPosition;

          DecCharacterCount(LTempText);

          FUndoList.AddChange(LUndoItem.ChangeReason, LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition, LTempText, LUndoItem.ChangeSelectionMode, LUndoItem.ChangeBlockNumber);

          TextPosition := LUndoItem.ChangeCaretPosition;
          SelectionStartPosition := LSelectionStartPosition;
          SelectionEndPosition := LSelectionEndPosition;
        end;
      crLineBreak:
        begin
          LTextPosition := LUndoItem.ChangeBeginPosition;

          SetTextPositionAndSelection(LTextPosition, LTextPosition, LTextPosition);
          DoLineBreak(False);
        end;
      crIndent:
        begin
          SetTextPositionAndSelection(LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition);

          FUndoList.AddChange(LUndoItem.ChangeReason, LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition, LUndoItem.ChangeString, LUndoItem.ChangeSelectionMode,
            LUndoItem.ChangeBlockNumber);
        end;
      crUnindent:
        begin
          LStrToDelete := PChar(LUndoItem.ChangeString);

          SetTextCaretY(LUndoItem.ChangeBeginPosition.Line);

          if LUndoItem.ChangeSelectionMode = smColumn then
          begin
            LBeginX := Min(LUndoItem.ChangeBeginPosition.Char, LUndoItem.ChangeEndPosition.Char);
          end
          else
          begin
            LBeginX := 1;
          end;

          repeat
            LRun := GetEndOfLine(LStrToDelete);

            if LRun <> LStrToDelete then
            begin
              LLength := LRun - LStrToDelete;

              if LLength > 0 then
              begin
                LTempText := FLines.TextLines[FPosition.Text.Line];

                Delete(LTempText, LBeginX, LLength);

                FLines[FPosition.Text.Line] := LTempText;
              end;
            end
            else
              LLength := 0;

            if IsLineTerminatorCharacter(LRun^) then
            begin
              Inc(LRun);

              if LRun^ = TControlCharacters.Linefeed then
                Inc(LRun);

              Inc(FPosition.Text.Line);
            end;

            LStrToDelete := LRun;
          until LRun^ = TControlCharacters.Null;

          if LUndoItem.ChangeSelectionMode = smColumn then
            SetTextPositionAndSelection(LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
              LUndoItem.ChangeEndPosition)
          else
          begin
            LTextPosition.Char := Max(LUndoItem.ChangeBeginPosition.Char - FTabs.Width, 1);
            LTextPosition.Line := LUndoItem.ChangeBeginPosition.Line;

            SetTextPositionAndSelection(LTextPosition, LTextPosition,
              GetPosition(LUndoItem.ChangeEndPosition.Char - LLength, LUndoItem.ChangeEndPosition.Line));
          end;

          FUndoList.AddChange(LUndoItem.ChangeReason, LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition, LUndoItem.ChangeString, LUndoItem.ChangeSelectionMode,
            LUndoItem.ChangeBlockNumber);
        end;
    end;
  finally
    if Assigned(FEvents.OnChange) then
      FEvents.OnChange(Self);

    FUndoList.InsideRedo := False;

    if LChangeScrollPastEndOfLine then
      FScroll.SetOption(soPastEndOfLine, False);

    LUndoItem.Free;
    DecPaintLock;
  end;
end;

procedure TCustomTextEditor.ResetCaret;
var
  LCaretStyle: TTextEditorCaretStyle;
  LHeight, LWidth: Integer;
begin
  if (csDesigning in ComponentState) or (csDestroying in ComponentState) then
    Exit;

  if Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0) then
    Exit;

  if FOvertypeMode = omInsert then
  begin
    LCaretStyle := FCaret.Styles.Insert;
  end
  else
  begin
    LCaretStyle := FCaret.Styles.Overwrite;
  end;
  LHeight := 1;
  LWidth := 1;

  FCaretHelper.Offset := Point(FCaret.Offsets.Left, FCaret.Offsets.Top);

  // [SC] 가변 행 높이 — 캐럿은 선 행의 높이로 만든다. 배율이 없으면 줄 높이·글자 폭 그대로다.
  var LRowHeight := CaretRowHeight;
  FCaretRowHeight := LRowHeight;
  var LCharWidth := FPaintHelper.CharWidth;
  if Length(FLineScales) > 0 then
  begin
    LCharWidth := Round(FPaintHelper.CharWidth * LineScale(FPosition.Text.Line));
  end;

  case LCaretStyle of
    csHorizontalLine, csThinHorizontalLine:
      begin
        LWidth := LCharWidth;

        if LCaretStyle = csHorizontalLine then
          LHeight := 2;

        FCaretHelper.Offset.Y := FCaretHelper.Offset.Y + LRowHeight;
      end;
    csHalfBlock:
      begin
        LWidth := LCharWidth;
        LHeight := LRowHeight shr 1;
        FCaretHelper.Offset.Y := FCaretHelper.Offset.Y + LHeight;
      end;
    csBlock:
      begin
        LWidth := LCharWidth;
        LHeight := LRowHeight;
      end;
    csVerticalLine, csThinVerticalLine:
      begin
        if LCaretStyle = csVerticalLine then
          LWidth := 2;

        LHeight := LRowHeight;
      end;
  end;

  Exclude(FState.Flags, sfCaretVisible);
  FDrawnCaretSize := Point(LWidth, LHeight);

  if Focused or FCaretHelper.ShowAlways then
  begin
    CreateCaret(Handle, 0, LWidth, LHeight);
    UpdateCaret;
  end;
end;

procedure TCustomTextEditor.ScanTagMatchingPair;
type
  TTagInfo = record
    Char: Integer;
    Length: Integer;
    Line: Integer;
    Name: string;
  end;
var
  LPChar: PChar;
  LLine: Integer;
  LChar: Integer;

  function LineChange: Boolean;
  begin
    Result := IsLineTerminatorCharacter(LPChar^);

    if Result then
    begin
      if LPChar^ = TControlCharacters.CarriageReturn then
        Inc(LPChar);

      if LPChar^ = TControlCharacters.Linefeed then
        Inc(LPChar);

      Inc(LLine);
      LChar := 1;
    end;
  end;

  procedure SkipComment;
  begin
    Inc(LPChar, 3);
    Inc(LChar, 3);

    while LPChar^ <> TControlCharacters.Null do
    begin
      if (LPChar^ = TCharacters.Hyphen) and ((LPChar + 1)^ = TCharacters.Hyphen) and ((LPChar + 2)^ = TCharacters.TagClose) then
      begin
        Inc(LPChar, 3);
        Inc(LChar, 3);
        Break;
      end;

      LineChange;

      Inc(LPChar);
      Inc(LChar);
    end;
  end;

  procedure SkipCData;
  begin
    Inc(LPChar, 3);
    Inc(LChar, 3);

    while LPChar^ <> TControlCharacters.Null do
    begin
      if (LPChar^ = TCharacters.SquareBracketClose) and ((LPChar + 1)^ = TCharacters.SquareBracketClose) and
        ((LPChar + 2)^ = TCharacters.TagClose) then
      begin
        Inc(LPChar, 3);
        Inc(LChar, 3);
        Break;
      end;

      LineChange;

      Inc(LPChar);
      Inc(LChar);
    end;
  end;

var
  LTextPosition: TTextEditorTextPosition;
  LLineText: string;
  LPStart: PChar;
  LCurrentTagName: string;
  LLength: Integer;
  LTagStack: TStack<TTagInfo>;
  LIsEndTag, LIsSelfClosing: Boolean;
  LTagName: string;
  LTagInfo: TTagInfo;
begin
  LTextPosition := TextPosition;
  LLineText := FLines[LTextPosition.Line];

  LPChar := PChar(LLineText);
  Inc(LPChar, LTextPosition.Char - 1);

  if LPChar^ = TCharacters.TagOpen then
    Exit;

  if LPChar^ = TCharacters.TagClose then
    Dec(LPChar);

  while LPChar^ <> TControlCharacters.Null do
  begin
    if LPChar^ = TCharacters.TagClose then
      Exit;

    if LPChar^ = TCharacters.TagOpen then
      Break;

    Dec(LPChar);
  end;

  if LPChar^ = TCharacters.TagOpen then
  begin
    Inc(LPChar);

    if LPChar^ = TCharacters.Slash then
      Inc(LPChar);
  end
  else
    Exit;

  LPStart := LPChar;

  while not (LPChar^ in [TCharacters.TagClose, TControlCharacters.Null, TControlCharacters.Tab, TCharacters.Space, TCharacters.Slash]) do
    Inc(LPChar);

  SetString(LCurrentTagName, LPStart, LPChar - LPStart);

  LLength := LCurrentTagName.Length;

  if LCurrentTagName.IsEmpty then
    Exit;

  LPChar := PChar(Text);
  LLine := 0;
  LChar := 1;

  LTagStack := TStack<TTagInfo>.Create;
  try
    while LPChar^ <> TControlCharacters.Null do
    begin
      if LPChar^ = TCharacters.TagOpen then
      begin
        if ((LPChar + 1)^ = TCharacters.ExclamationMark) and ((LPChar + 2)^ = TCharacters.SquareBracketOpen) and ((LPChar + 3)^ = 'C') then
        begin
          SkipCData;
          Continue;
        end;

        if ((LPChar + 1)^ = TCharacters.ExclamationMark) and ((LPChar + 2)^ = TCharacters.Hyphen) and ((LPChar + 3)^ = TCharacters.Hyphen) then
        begin
          SkipComment;
          Continue;
        end;

        LPStart := LPChar;

        Inc(LPChar);
        Inc(LChar);

        LIsEndTag := LPChar^ = TCharacters.Slash;

        if LIsEndTag then
        begin
          Inc(LPChar);
          Inc(LChar);
        end;

        while not (LPChar^ in [TCharacters.TagClose, TControlCharacters.Null, TControlCharacters.Tab, TCharacters.Space, TCharacters.Slash]) do
        begin
          Inc(LPChar);
          Inc(LChar);
        end;

        SetString(LTagName, LPStart + 1 + Ord(LIsEndTag), LPChar - LPStart - 1 - Ord(LIsEndTag));

        LIsSelfClosing := False;

        while not (LPChar^ in [TCharacters.TagClose, TControlCharacters.Null]) do
        begin
          if LPChar^ in ['"', ''''] then
          begin
            Inc(LPChar);
            Inc(LChar);

            while (LPChar^ <> TControlCharacters.Null) and not (LPChar^ in ['"', '''']) do
            begin
              LineChange;

              Inc(LPChar);
              Inc(LChar);
            end;
          end;

          if LPChar^ = TCharacters.Slash then
            LIsSelfClosing := True;

          Inc(LPChar);
          Inc(LChar);
        end;

        if LPChar^ = TCharacters.TagClose then
        begin
          Inc(LPChar);
          Inc(LChar);

          if LIsEndTag then
          begin
            if (LTagStack.Count > 0) and (LCurrentTagName = LTagName) then
            begin
              LTagInfo := LTagStack.Pop;

              if (LTextPosition.Line = LTagInfo.Line) and (LTextPosition.Char >= LTagInfo.Char) and
                (LTextPosition.Char <= LTagInfo.Char + LLength + LTagInfo.Length + 1) or
                (LTextPosition.Line = LLine) and (LTextPosition.Char >= LChar - LLength - 1) and
                (LTextPosition.Char <= LChar) then
              begin
                FMatchingPair.CurrentMatch.OpenToken := TCharacters.TagOpen + LTagInfo.Name;
                FMatchingPair.CurrentMatch.OpenTokenPos := GetPosition(LTagInfo.Char + 1, LTagInfo.Line);
                FMatchingPair.CurrentMatch.CloseToken := TCharacters.CloseTagOpen + LTagName;
                FMatchingPair.CurrentMatch.CloseTokenPos := GetPosition(LChar - (LPChar - LPStart) + 2, LLine);
                FMatchingPair.Current := trOpenAndCloseTokenFound;
                Exit;
              end;
            end;
          end
          else
          if not LIsSelfClosing and (LCurrentTagName = LTagName) then
          begin
            LTagInfo.Name := LTagName;
            LTagInfo.Line := LLine;
            LTagInfo.Char := LChar - (LPChar - LPStart);
            LTagInfo.Length := LChar;

            LTagStack.Push(LTagInfo);
          end;
        end;
      end
      else
      if not LineChange then
      begin
        Inc(LPChar);
        Inc(LChar);
      end;
    end;
  finally
    LTagStack.Free;
  end;
end;

procedure TCustomTextEditor.ScanCodeFoldingMatchingPair;
var
  LViewPosition: TTextEditorViewPosition;
  LLine: Integer;
  LFoldRange: TTextEditorCodeFoldingRange;
  LLineText, LOpenLineText: string;
  LTempPosition: Integer;
begin
  if cfoHighlightMatchingPair in FCodeFolding.Options then
  begin
    LViewPosition := ViewPosition;
    LLine := GetViewTextLineNumber(LViewPosition.Row);
    LFoldRange := CodeFoldingCollapsableFoldRangeForLine(LLine);

    if not Assigned(LFoldRange) then
      LFoldRange := CodeFoldingFoldRangeForLineTo(LLine);

    if Assigned(LFoldRange) and Assigned(LFoldRange.RegionItem) and IsKeywordAtCaretPosition then
    begin
      FMatchingPair.Current := trOpenAndCloseTokenFound;

      LLineText := FLines[LFoldRange.FromLine - 1];
      LOpenLineText := AnsiUpperCase(LLineText);
      LTempPosition := Pos(LFoldRange.RegionItem.OpenToken, LOpenLineText);

      FMatchingPair.CurrentMatch.OpenToken := System.Copy(LLineText, LTempPosition,
        Length(LFoldRange.RegionItem.OpenToken + LFoldRange.RegionItem.OpenTokenCanBeFollowedBy));

      if FHighlighter.FoldTags then
        Inc(LTempPosition); { +1 = < }

      FMatchingPair.CurrentMatch.OpenTokenPos := GetPosition(LTempPosition, LFoldRange.FromLine - 1);

      LLine := LFoldRange.ToLine;
      LLineText := FLines[LLine - 1];
      LTempPosition := Pos(LFoldRange.RegionItem.CloseToken, AnsiUpperCase(LLineText));

      if FHighlighter.FoldTags then
        Inc(LTempPosition, 2); { +2 = </ }

      FMatchingPair.CurrentMatch.CloseToken := System.Copy(LLineText, LTempPosition,
        LFoldRange.RegionItem.CloseToken.Length);

      if LFoldRange.Collapsed then
        FMatchingPair.CurrentMatch.CloseTokenPos :=
          GetPosition(FMatchingPair.CurrentMatch.OpenTokenPos.Char + FMatchingPair.CurrentMatch.OpenToken.Length +
          2 { +2 = '..' }, LFoldRange.FromLine - 1)
      else
        FMatchingPair.CurrentMatch.CloseTokenPos := GetPosition(LTempPosition, LLine - 1);
    end;
  end;
end;

procedure TCustomTextEditor.ScanMatchingPair;
var
  LViewPosition: TTextEditorViewPosition;
begin
  if not FHighlighter.MatchingPairHighlight or FSimpleMode then
    Exit;

  LViewPosition := ViewPosition;

  FMatchingPair.Current := GetMatchingToken(LViewPosition, FMatchingPair.CurrentMatch);

  if (mpoHighlightAfterToken in FMatchingPairs.Options) and (FMatchingPair.Current = trNotFound) and (LViewPosition.Column > 1) then
  begin
    Dec(LViewPosition.Column);
    FMatchingPair.Current := GetMatchingToken(LViewPosition, FMatchingPair.CurrentMatch);
  end;

  if FMatchingPair.Current <> trNotFound then
    Exit;

  if FHighlighter.FoldTags then
    ScanTagMatchingPair
  else
    ScanCodeFoldingMatchingPair;
end;

procedure TCustomTextEditor.SetAlwaysShowCaret(const AValue: Boolean);
begin
  if FCaretHelper.ShowAlways <> AValue then
  begin
    FCaretHelper.ShowAlways := AValue;

    if not (csDestroying in ComponentState) and not Focused then
      if AValue then
        ResetCaret
      else
      begin
        HideCaret;
        Winapi.Windows.DestroyCaret;
      end;
  end;
end;

procedure TCustomTextEditor.SetViewPosition(const AValue: TTextEditorViewPosition);
var
  LValue: TTextEditorViewPosition;
  LTextPosition: TTextEditorTextPosition;
  LLength: Integer;
begin
  LValue := AValue;
  // SC: 줄 바꿈 — 미뤄 둔 재구축을 먼저 끝낸다. 아래에서 끝나면 그 끝의 ResyncWrapCaret 이 막 세운 뷰 위치를 덮는다.
  PrepareWrapRows;

  IncPaintLock;
  try
    if LValue.Row < 1 then
      LValue.Row := 1
    else
    if LValue.Row > FLineNumbers.Count then
    begin
      LValue.Row := Max(FLineNumbers.Count, 1);
      LValue.Column := FLines[GetViewTextLineNumber(LValue.Row) - 1].Length + 1;
    end;

    // [SC] 줄 숨김 범위 — 캐럿이 펼친 범위를 벗어나면 다시 숨긴다. 그러면 행 번호가 밀리므로 원문 자리에서 다시 센다.
    if (Length(FHiddenRanges) > 0) and (FLines.Count > 0) then
    begin
      var LHiddenText := ViewToTextPosition(LValue);
      LHiddenText.Line := EnsureRange(LHiddenText.Line, 0, FLines.Count - 1);
      var LHiddenRowEnd := IsWrapRowEndView(LValue);
      var LOldText := FPosition.Text;
      // 다시 지을 때 줄 바꿈의 캐럿 되맞추기(ResyncWrapCaret)가 이것을 읽는다 — 바뀌지 않았으면 되돌린다.
      FPosition.Text := LHiddenText;
      if UpdateHiddenReveal(LHiddenText.Line) then
      begin
        LValue := TextToViewPosition(LHiddenText, LHiddenRowEnd);
      end
      else
      begin
        FPosition.Text := LOldText;
      end;

    end;

    if LValue.Column < 1 then
      LValue.Column := 1
    else
    if not (soPastEndOfLine in FScroll.Options) then
    begin
      LLength := FLines[GetViewTextLineNumber(LValue.Row) - 1].Length;
      LTextPosition := ViewToTextPosition(LValue);

      if LTextPosition.Char > LLength then
      begin
        LTextPosition.Char := LLength + 1;
        LValue.Column := TextToViewPosition(LTextPosition).Column;
      end;
    end;

    FViewPosition.Column := LValue.Column;
    FViewPosition.Row := LValue.Row;
    // SC: 줄 바꿈 — 뷰 위치가 곧 캐럿을 그리는 행이다. 그 행 끝(경계)에 서 있으면 「행 끝 쪽」.
    //   텍스트 위치도 함께 맞춘다 — 표가 바뀔 때 ResyncWrapCaret 이 그것에서 뷰 위치를 다시 구한다.
    FCaretAtRowEnd := IsWrapRowEndView(FViewPosition);
    if FWordWrap.Active then
    begin
      var LCaretText := ViewToTextPosition(FViewPosition);
      if IsWrapTextPosition(LCaretText) then
      begin
        FPosition.Text := LCaretText;
      end;

    end;


    EnsureCursorPositionVisible;

    Include(FState.Flags, sfCaretChanged);
  finally
    DecPaintLock;
  end;
end;

procedure TCustomTextEditor.SetName(const AValue: TComponentName);
var
  LTextToName: Boolean;
begin
  LTextToName := (ComponentState * [csDesigning, csLoading] = [csDesigning]) and (Vcl.TextEditor.Utils.TrimRight(Text) = Name);

  inherited SetName(AValue);

  if LTextToName then
    Text := AValue;
end;

procedure TCustomTextEditor.SetReadOnly(const AValue: Boolean);
begin
  if FState.ReadOnly <> AValue then
    FState.ReadOnly := AValue;
end;

procedure TCustomTextEditor.SetSelectedTextEmpty(const AChangeString: string = '');

  procedure SetSelectedText;
  var
    LTextPosition, LSelectionStartPosition: TTextEditorTextPosition;
    LSelectedText: string;
  begin
    LSelectionStartPosition := SelectionStartPosition;
    LSelectedText := GetSelectedText;

    AddUndoDelete(TextPosition, LSelectionStartPosition, SelectionEndPosition, LSelectedText, FSelection.ActiveMode);

    DoSelectedText(AChangeString);

    LTextPosition := TextPosition;

    if not AChangeString.IsEmpty then
      AddUndoInsert(LSelectionStartPosition, LSelectionStartPosition, LTextPosition, '', smNormal);

    FPosition.SelectionStart := LTextPosition;
    FPosition.SelectionEnd := LTextPosition;
  end;

  procedure SetMultiSelectedText;
  var
    LMultiCaretRecord: TTextEditorMultiCaretRecord;
    LLineSelectionStart, LLineSelectionEnd: Integer;
  begin
    if Assigned(FMultiEdit.Carets) then
    begin
      for var LIndex := FMultiEdit.Carets.Count - 1 downto 0 do
      begin
        LMultiCaretRecord := FMultiEdit.Carets[LIndex]^;

        LLineSelectionStart := LMultiCaretRecord.SelectionStart.Char;
        LLineSelectionEnd := LMultiCaretRecord.ViewPosition.Column;

        if LLineSelectionStart > LLineSelectionEnd then
          SwapInt(LLineSelectionStart, LLineSelectionEnd);

        SelectionStartPosition := GetPosition(LLineSelectionStart, LMultiCaretRecord.SelectionStart.Line);
        SelectionEndPosition := GetPosition(LLineSelectionEnd, LMultiCaretRecord.SelectionStart.Line);
        TextPosition := SelectionEndPosition;

        SetSelectedText;
      end;
    end;
  end;

begin
  if FMultiEdit.SelectionAvailable then
    SetMultiSelectedText
  else
    SetSelectedText;

  if Assigned(FEvents.OnAfterDeleteSelection) then
    FEvents.OnAfterDeleteSelection(Self);

  EnsureCursorPositionVisible;
end;

procedure TCustomTextEditor.DoSelectedText(const AValue: string);
begin
  DoSelectedText(FSelection.ActiveMode, PChar(AValue), True, TextPosition);
end;

procedure TCustomTextEditor.DoSelectedText(const APasteMode: TTextEditorSelectionMode; const AValue: PChar;
  const AAddToUndoList: Boolean; const ATextPosition: TTextEditorTextPosition; const AChangeBlockNumber: Integer = 0);
var
  LBeginTextPosition, LEndTextPosition: TTextEditorTextPosition;

  procedure DeleteSelection;
  var
    LTempString: string;
    LFirstLine, LLastLine, LCurrentLine: Integer;
    LDeletePosition, LViewDeletePosition, LDeletePositionEnd, LViewDeletePositionEnd: Integer;
  begin
    case FSelection.ActiveMode of
      smNormal:
        if FLines.Count > 0 then
        begin
          LTempString := Copy(FLines[LBeginTextPosition.Line], 1, LBeginTextPosition.Char - 1) +
            Copy(FLines[LEndTextPosition.Line], LEndTextPosition.Char);

          FLines.DeleteLines(LBeginTextPosition.Line, Min(LEndTextPosition.Line - LBeginTextPosition.Line,
            FLines.Count - LBeginTextPosition.Line));

          FLines[LBeginTextPosition.Line] := LTempString;

          if Assigned(FEvents.OnAfterDeleteSelection) then
            FEvents.OnAfterDeleteSelection(Self);
        end;
      smColumn:
        begin
          if LBeginTextPosition.Char > LEndTextPosition.Char then
            SwapInt(LBeginTextPosition.Char, LEndTextPosition.Char);

          with TextToViewPosition(LBeginTextPosition) do
          begin
            LFirstLine := Row;
            LViewDeletePosition := Column;
          end;

          with TextToViewPosition(LEndTextPosition) do
          begin
            LLastLine := Row;
            LViewDeletePositionEnd := Column;
          end;

          for var LLine := LFirstLine to LLastLine do
          begin
            with ViewToTextPosition(GetViewPosition(LViewDeletePosition, LLine)) do
            begin
              LDeletePosition := Char;
              LCurrentLine := Line;
            end;

            LDeletePositionEnd := ViewToTextPosition(GetViewPosition(LViewDeletePositionEnd, LLine)).Char;

            LTempString := FLines[LCurrentLine];

            Delete(LTempString, LDeletePosition, LDeletePositionEnd - LDeletePosition);

            FLines[LCurrentLine] := LTempString;
          end;
        end;
    end;
  end;

var
  LTextPosition: TTextEditorTextPosition;

  procedure InsertText;

    function CountLines(const APText: PChar): Integer;
    var
      LPText: PChar;
    begin
      Result := 0;

      LPText := APText;

      while LPText^ <> TControlCharacters.Null do
      begin
        if LPText^ = TControlCharacters.CarriageReturn then
          Inc(LPText);

        if LPText^ = TControlCharacters.Linefeed then
          Inc(LPText);

        Inc(Result);

        LPText := GetEndOfLine(LPText);
      end;
    end;

    function InsertNormal: Integer;
    var
      LLeftSide, LSpaces, LLineText, LRightSide, LLine: string;
      LLength, LCharCount: Integer;
      LBeginPosition, LEndPosition: TTextEditorTextPosition;
      LPStart, LPText: PChar;
      LTextLine, LTextLineStart: Integer;
    begin
      Result := 0;

      LLeftSide := Copy(FLines[LTextPosition.Line], 1, LTextPosition.Char - 1);
      LLength := LLeftSide.Length;

      if LTextPosition.Char > LLength + 1 then
      begin
        LCharCount := LTextPosition.Char - LLength - 1;

        if toTabsToSpaces in FTabs.Options then
          LSpaces := StringOfChar(TCharacters.Space, LCharCount)
        else
        if AllWhiteUpToTextPosition(LTextPosition, LLeftSide, LLength) then
          LSpaces := StringOfChar(TControlCharacters.Tab, LCharCount div FTabs.Width) + StringOfChar(TCharacters.Space, LCharCount mod FTabs.Width)
        else
          LSpaces := StringOfChar(TCharacters.Space, LCharCount);

        LLeftSide := LLeftSide + LSpaces;

        LEndPosition := LTextPosition;
        LBeginPosition := LEndPosition;

        Dec(LBeginPosition.Char);
        Dec(LBeginPosition.Char, LSpaces.Length - 1);

        AddUndoInsert(LTextPosition, LBeginPosition, LEndPosition, '', smNormal);
      end;

      LLineText := FLines[LTextPosition.Line];
      LRightSide := Copy(LLineText, LTextPosition.Char, LLineText.Length - (LTextPosition.Char - 1));

      { Insert the first line of Value into current line }
      LPStart := PChar(AValue);
      LPText := GetEndOfLine(LPStart);

      if LPText^ <> TControlCharacters.Null then
      begin
        LLine := LLeftSide + Copy(AValue, 1, LPText - LPStart);
        FLines[LTextPosition.Line] := LLine;
        FLines.InsertLines(LTextPosition.Line + 1, CountLines(LPText), True);
      end
      else
      begin
        LLine := LLeftSide + AValue + LRightSide;
        FLines[LTextPosition.Line] := LLine;
      end;

      // SC: 줄 바꿈 — 여기서 행 캐시를 텍스트 줄 번호로 고치던 줄을 걷었다(줄 바꿈된 줄 뒤에서는 엉뚱한 행을 덮었다).
      //   BeginUpdate 안이라 EndUpdate 의 InitCodeFolding 이 표와 캐시를 처음부터 다시 짓는다.

      { Insert left lines of Value }
      LTextLineStart := LTextPosition.Line;
      LTextLine := LTextLineStart + 1;

      while LPText^ <> TControlCharacters.Null do
      begin
        if LPText^ = TControlCharacters.CarriageReturn then
          Inc(LPText);

        if LPText^ = TControlCharacters.Linefeed then
          Inc(LPText);

        { the document's line end, not the inserted text's: a paste into an LF file made its line ends mixed }
        with FLines.Items^[LTextLine - 1] do
        begin
          Flags := Flags - [sfLineBreakCR, sfLineBreakLF];

          if FLines.LineBreak in [lbCRLF, lbCR] then
            Include(Flags, sfLineBreakCR);

          if FLines.LineBreak in [lbCRLF, lbLF] then
            Include(Flags, sfLineBreakLF);
        end;

        LPStart := LPText;
        LPText := GetEndOfLine(LPStart);

        if LPText = LPStart then
        begin
          if LPText^ = TControlCharacters.Null then
          begin
            LLine := LRightSide;
          end
          else
          begin
            LLine := '';
          end;
        end
        else
        begin
          SetString(LLine, LPStart, LPText - LPStart);

          if LPText^ = TControlCharacters.Null then
            LLine := LLine + LRightSide;
        end;

        FLines[LTextLine] := LLine;

        Inc(Result);
        Inc(LTextLine);
      end;

      LTextPosition := GetPosition(FLines[LTextLine - 1].Length - LRightSide.Length + 1, LTextLine - 1);

      SelectionStartPosition := GetPosition(LLeftSide.Length + 1, LTextLineStart);
      SelectionEndPosition := LTextPosition;
    end;

    function InsertColumn: Integer;
    var
      LStr: string;
      LPText: PChar;
      LLength: Integer;
      LCurrentLine: Integer;
      LPStart: PChar;
      LInsertPosition: Integer;
      LTempString: string;
      LLineBreakPosition: TTextEditorTextPosition;
    begin
      Result := 0;

      LCurrentLine := LTextPosition.Line;
      LPStart := PChar(AValue);

      repeat
        LInsertPosition := LTextPosition.Char;

        LPText := GetEndOfLine(LPStart);

        if LPText <> LPStart then
        begin
          SetLength(LStr, LPText - LPStart);
          Move(LPStart^, LStr[1], (LPText - LPStart) * SizeOf(Char));

          if LCurrentLine > FLines.Count then
          begin
            Inc(Result);

            if LPText - LPStart > 0 then
            begin
              LLength := LInsertPosition - 1;

              if toTabsToSpaces in FTabs.Options then
              begin
                LTempString := StringOfChar(TCharacters.Space, LLength);
              end
              else
              begin
                LTempString := StringOfChar(TControlCharacters.Tab, LLength div FTabs.Width) +
                  StringOfChar(TCharacters.Space, LLength mod FTabs.Width);
              end;

              LTempString := LTempString + LStr;
            end
            else
              LTempString := '';

            FLines.Add('');

            { Reflect changes in undo list }
            if AAddToUndoList then
            begin
              LLineBreakPosition := GetPosition(FLines[LCurrentLine - 1].Length + 1, LCurrentLine);

              FUndoList.AddChange(crLineBreak, LLineBreakPosition, LLineBreakPosition, LLineBreakPosition, '', smNormal, AChangeBlockNumber);
            end;
          end
          else
          begin
            LTempString := FLines[LCurrentLine];
            LLength := LTempString.Length;

            if (LLength > 0) and (LLength < LInsertPosition) and (LPText - LPStart > 0) then
              LTempString := LTempString + StringOfChar(TCharacters.Space, LInsertPosition - LLength - 1) + LStr
            else
              Insert(LStr, LTempString, LInsertPosition);
          end;

          FLines[LCurrentLine] := LTempString;
          // SC: 줄 바꿈 — 행 캐시를 텍스트 줄 번호로 고치던 줄을 걷었다(위 InsertNormal 과 같은 까닭).

          if AAddToUndoList then
            AddUndoInsert(LTextPosition, GetPosition(LTextPosition.Char, LCurrentLine),
              GetPosition(LTextPosition.Char + (LPText - LPStart), LCurrentLine), '', FSelection.ActiveMode,
              AChangeBlockNumber);
        end;

        if IsLineTerminatorCharacter(LPText^) then
        begin
          if LPText^ = TControlCharacters.CarriageReturn then
            Inc(LPText);

          if LPText^ = TControlCharacters.Linefeed then
            Inc(LPText);

          Inc(LCurrentLine);
          Inc(LTextPosition.Line);
        end;

        LPStart := LPText;
      until LPText^ = TControlCharacters.Null;

      Inc(LTextPosition.Char, LStr.Length);
    end;

  var
    LLine, LBeginLine: Integer;
    LInsertedLines: Integer;
  begin
    try
      if Length(AValue) = 0 then
      begin
        LTextPosition := LBeginTextPosition;
        Exit;
      end;

      if GetSelectionAvailable then
        LTextPosition := LBeginTextPosition;

      LBeginLine := LTextPosition.Line;

      case APasteMode of
        smNormal:
          LInsertedLines := InsertNormal;
        smColumn:
          LInsertedLines := InsertColumn;
      else
        LInsertedLines := 0;
      end;

      if (LInsertedLines > 0) and (eoTrimTrailingSpaces in Options) then
      for LLine := LBeginLine to LBeginLine + LInsertedLines do
        DoTrimTrailingSpaces(LLine);
    finally
      { Force caret reset }
      TextPosition := LTextPosition;
    end;
  end;

begin
  BeginUpdate;
  try
    LTextPosition := ATextPosition;
    LBeginTextPosition := SelectionStartPosition;
    LEndTextPosition := SelectionEndPosition;

    if not IsSamePosition(LBeginTextPosition, LEndTextPosition) then
    begin
      DeleteSelection;

      if AValue <> '' then
        LTextPosition := LBeginTextPosition
      else
        TextPosition := LBeginTextPosition;
    end;

    if AValue = '' then
      ClearSelection
    else
      InsertText;
  finally
    EndUpdate;
  end;
end;

procedure TCustomTextEditor.ShowCaret;
begin
  if csDesigning in ComponentState then
    Exit;

  // 조합 중에는 캐럿 숨김(조합 블럭이 위치 표시, Windows 표준). raw HideCaret 호출 금지(hide-count 불균형).
  // (rbD2D 도 이제 DCRT 가 HDC 에 출력하므로 OS 캐럿이 정상 표시·네이티브 블링킹됨 — 억제 제거)
  if FImeComposing then
    Exit;

  if FCaret.Visible and not FCaret.NonBlinking.Active and not (sfCaretVisible in FState.Flags) then
    if Winapi.Windows.ShowCaret(Handle) then
      Include(FState.Flags, sfCaretVisible);
end;

procedure TCustomTextEditor.UndoItem;
var
  LTextPosition, LTempPosition: TTextEditorTextPosition;
  LChangeScrollPastEndOfLine: Boolean;
  LUndoItem: TTextEditorUndoItem;
  LMultiCaretRecord: TTextEditorMultiCaretRecord;
  LCharChange, LLineChange, LBeginX: Integer;
  LTempText: string;
begin
  LChangeScrollPastEndOfLine := not (soPastEndOfLine in FScroll.Options);
  LUndoItem := FUndoList.PopItem;

  if Assigned(LUndoItem) then
  try
    FSelection.ActiveMode := LUndoItem.ChangeSelectionMode;
    IncPaintLock;

    if LChangeScrollPastEndOfLine then
      FScroll.SetOption(soPastEndOfLine, True);

    case LUndoItem.ChangeReason of
      crCaret:
        begin
          FRedoList.AddChange(LUndoItem.ChangeReason, LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition, '', FSelection.ActiveMode, LUndoItem.ChangeBlockNumber);

          TextPosition := LUndoItem.ChangeCaretPosition;
          SelectionStartPosition := LUndoItem.ChangeBeginPosition;
          SelectionEndPosition := LUndoItem.ChangeEndPosition;
        end;
      crMultiCaret:
        if Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0) then
        begin
          LMultiCaretRecord := FMultiEdit.Carets[0]^;
          LTextPosition := ViewToTextPosition(LMultiCaretRecord.ViewPosition);

          FRedoList.AddChange(LUndoItem.ChangeReason, LTextPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition, '', FSelection.ActiveMode, LUndoItem.ChangeBlockNumber);

          LCharChange := LUndoItem.ChangeCaretPosition.Char - LTextPosition.Char;
          LLineChange := LUndoItem.ChangeCaretPosition.Line - LTextPosition.Line;

          for var LIndex := 0 to FMultiEdit.Carets.Count - 1 do
          begin
            LMultiCaretRecord := FMultiEdit.Carets[LIndex]^;

            LTextPosition := ViewToTextPosition(LMultiCaretRecord.ViewPosition);
            Inc(LTextPosition.Char, LCharChange);
            Inc(LTextPosition.Line, LLineChange);
            LMultiCaretRecord.ViewPosition := TextToViewPosition(LTextPosition);
          end;
        end;
      crSelection:
        begin
          FRedoList.AddChange(LUndoItem.ChangeReason, LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition, '', LUndoItem.ChangeSelectionMode, LUndoItem.ChangeBlockNumber);

          SetTextPositionAndSelection(LUndoItem.ChangeBeginPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeBeginPosition);
        end;
      crInsert, crPaste, crDragDropInsert:
        begin
          SetTextPositionAndSelection(LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition, LUndoItem.ChangeEndPosition);

          LTempText := SelectedText;

          DoSelectedText(LUndoItem.ChangeSelectionMode, PChar(LUndoItem.ChangeString), False,
            LUndoItem.ChangeBeginPosition, LUndoItem.ChangeBlockNumber);

          DecCharacterCount(LTempText);

          FRedoList.AddChange(LUndoItem.ChangeReason, LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition, LTempText, LUndoItem.ChangeSelectionMode, LUndoItem.ChangeBlockNumber);
        end;
      crDelete:
        begin
          LTempPosition := LUndoItem.ChangeBeginPosition;

          while LTempPosition.Line > FLines.Count do
          begin
            LTempPosition := GetPosition(1, FLines.Count);
            FLines.Add('');
          end;

          FPosition.SelectionStart := LUndoItem.ChangeBeginPosition;
          FPosition.SelectionEnd := FPosition.SelectionStart;

          DoSelectedText(LUndoItem.ChangeSelectionMode, PChar(LUndoItem.ChangeString), False,
            LUndoItem.ChangeBeginPosition, LUndoItem.ChangeBlockNumber);

          IncCharacterCount(LUndoItem.ChangeString);

          FRedoList.AddChange(LUndoItem.ChangeReason, LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition, '', LUndoItem.ChangeSelectionMode, LUndoItem.ChangeBlockNumber);

          SetTextPositionAndSelection(LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition, LUndoItem.ChangeEndPosition);
          EnsureCursorPositionVisible;
        end;
      crLineBreak:
        begin
          TextPosition := LUndoItem.ChangeCaretPosition;

          LTempText := FLines.Strings[LUndoItem.ChangeBeginPosition.Line];

          if (LUndoItem.ChangeBeginPosition.Char - 1 > LTempText.Length) and (LeftSpaceCount(LUndoItem.ChangeString) = 0) then
            LTempText := LTempText + StringOfChar(TCharacters.Space, LUndoItem.ChangeBeginPosition.Char - 1 -
              LTempText.Length);

          SetLine(LUndoItem.ChangeBeginPosition.Line, LTempText + LUndoItem.ChangeString);
          FLines.Delete(LUndoItem.ChangeEndPosition.Line);

          FRedoList.AddChange(LUndoItem.ChangeReason, LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition, '', LUndoItem.ChangeSelectionMode, LUndoItem.ChangeBlockNumber);
        end;
      crIndent:
        begin
          SetTextPositionAndSelection(LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition);

          FRedoList.AddChange(LUndoItem.ChangeReason, LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition, LUndoItem.ChangeString, LUndoItem.ChangeSelectionMode,
            LUndoItem.ChangeBlockNumber);
        end;
      crUnindent:
        begin
          if LUndoItem.ChangeSelectionMode = smColumn then
          begin
            LBeginX := Min(LUndoItem.ChangeBeginPosition.Char, LUndoItem.ChangeEndPosition.Char);

            InsertBlock(GetPosition(LBeginX, LUndoItem.ChangeBeginPosition.Line),
              GetPosition(LBeginX, LUndoItem.ChangeEndPosition.Line), PChar(LUndoItem.ChangeString), False);
          end
          else
            InsertBlock(GetPosition(1, LUndoItem.ChangeBeginPosition.Line),
              GetPosition(1, LUndoItem.ChangeEndPosition.Line), PChar(LUndoItem.ChangeString), False);

          FRedoList.AddChange(LUndoItem.ChangeReason, LUndoItem.ChangeCaretPosition, LUndoItem.ChangeBeginPosition,
            LUndoItem.ChangeEndPosition, LUndoItem.ChangeString, LUndoItem.ChangeSelectionMode,
            LUndoItem.ChangeBlockNumber);
        end;
    end;
  finally
    if Assigned(FEvents.OnChange) then
      FEvents.OnChange(Self);

    if LChangeScrollPastEndOfLine then
      FScroll.SetOption(soPastEndOfLine, False);

    if not FFile.Saved and (FUndoList.ChangeCount = 0) then
      SetModified(False);

    LUndoItem.Free;
    DecPaintLock;
  end;
end;

function TCustomTextEditor.MouseCursorHandle: HCURSOR;
var
  LPoint: TPoint;
begin
  Winapi.Windows.GetCursorPos(LPoint);
  Result := MouseCursorHandleAt(ScreenToClient(LPoint));
end;

function TCustomTextEditor.MouseCursorHandleAt(const APoint: TPoint): HCURSOR;
var
  LCursorPoint: TPoint;
  LWidth: Integer;
  LMinimapLeft, LMinimapRight: Integer;
  LTextPosition: TTextEditorTextPosition;
  LCursorIndex: Integer;
  LSelectionAvailable: Boolean;
  LNewCursor: TCursor;
begin
  LCursorPoint := APoint;

  // [SC] 분할 상자 위(또는 끄는 중) — 나뉠 선의 방향 커서.
  begin
    var LSplitDirection := FSplitDragDirection;

    if FSplitDragActive or SplitBoxAt(LCursorPoint, LSplitDirection) then
    begin
      if LSplitDirection = esdTopBottom then
      begin
        Result := Screen.Cursors[crVSplit];
      end
      else
      begin
        Result := Screen.Cursors[crHSplit];
      end;

      Exit;
    end;

  end;

  // 네이티브 스크롤바 위(또는 썸 드래그 중) — I-beam 대신 표준 화살표 커서.
  if FScrollBars.VThumbDragging or FScrollBars.HThumbDragging or
    PtInRect(GetVScrollBarHitRect, LCursorPoint) or PtInRect(GetHScrollBarHitRect, LCursorPoint) then
  begin
    Exit(Screen.Cursors[crArrow]);
  end;

  Inc(LCursorPoint.X, 4);

  LWidth := 0;

  if FMinimap.Align = maLeft then
    Inc(LWidth, FMinimap.GetWidth);

  if FSearch.Map.Align = saLeft then
    Inc(LWidth, FSearch.Map.GetWidth);

  GetMinimapLeftRight(LMinimapLeft, LMinimapRight);

  if FMouse.IsScrolling then
  begin
    LCursorIndex := GetMouseScrollCursorIndex;

    // 주의: IfThen 으로 줄이지 않는다 — 함수라 두 인자가 모두 평가돼 LCursorIndex = -1 일 때
    //   ScrollCursors[-1] 을 읽는다. 조건이 인덱싱의 가드인 자리는 반드시 if 문이다.
    if LCursorIndex = -1 then
    begin
      Result := 0;
    end
    else
    begin
      Result := FMouse.ScrollCursors[LCursorIndex];
    end;
  end
  else
  if (LCursorPoint.X > LWidth) and (LCursorPoint.X < LWidth + FLeftMargin.GetWidth + FCodeFolding.GetWidth) then
    Result := Screen.Cursors[FLeftMargin.Cursor]
  else
  if FMinimap.Visible and (LCursorPoint.X > LMinimapLeft) and (LCursorPoint.X < LMinimapRight) then
    Result := Screen.Cursors[FMinimap.Cursor]
  else
  if FSearch.Map.Visible and ((FSearch.Map.Align = saRight) and
    (LCursorPoint.X > Width - FSearch.Map.GetWidth) or (FSearch.Map.Align = saLeft) and (LCursorPoint.X <= FSearch.Map.GetWidth)) then
    Result := Screen.Cursors[FSearch.Map.Cursor]
  else
  begin
    LSelectionAvailable := GetSelectionAvailable;

    if LSelectionAvailable then
      LTextPosition := PixelsToTextPosition(LCursorPoint.X, LCursorPoint.Y);

    if (eoDragDropEditing in FOptions) and not MouseCapture and LSelectionAvailable and IsTextPositionInSelection(LTextPosition) then
      LNewCursor := crArrow
    else
    if FRightMargin.Moving or FRightMargin.MouseOver then
      LNewCursor := FRightMargin.Cursor
    else
    if IsRulerVisible and (LCursorPoint.Y < FRuler.Height) then
      LNewCursor := FRuler.Cursor
    else
    if FMouse.OverURI or HasLinkWord then
      { 링크 낱말은 <b>마우스 밑에</b> 있을 때만 세워진다(호스트가 그렇게 부른다) — 그래서
        따로 자리를 다시 재지 않고 표시가 서 있는지만 본다. }
      LNewCursor := crHandPoint
    else
    if FCodeFolding.MouseOverHint then
      LNewCursor := FCodeFolding.Hint.Cursor
    else
      LNewCursor := Cursor;

    FKeyboardHandler.ExecuteMouseCursor(Self, LTextPosition, LNewCursor);
    Result := Screen.Cursors[LNewCursor];
  end;
end;

procedure TCustomTextEditor.UpdateMouseCursor;
begin
  SetCursor(MouseCursorHandle);
end;

function TCustomTextEditor.CursorHandleAt(X, Y: Single): HCURSOR;
begin
  if csDesigning in ComponentState then
    Result := inherited CursorHandleAt(X, Y)
  else
    Result := MouseCursorHandle;
end;

{ Public declarations }

function TCustomTextEditor.CanFocus: Boolean;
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

function TCustomTextEditor.CaretInView: Boolean;
var
  LCaretPoint: TPoint;
begin
  LCaretPoint := ViewPositionToPixels(ViewPosition);

  Result := PtInRect(ClientRect, LCaretPoint);
end;

function TCustomTextEditor.CreateHighlighterStream(const AName: string): TStream;
begin
  Result := nil;

  if Assigned(FEvents.OnCreateHighlighterStream) then
    FEvents.OnCreateHighlighterStream(Self, AName, Result);
end;

function TCustomTextEditor.ViewToTextPosition(const AViewPosition: TTextEditorViewPosition): TTextEditorTextPosition;
begin
  // SC: 줄 바꿈 — 행은 표에서 바로 찾고 열은 그 행 첫 글자부터 센다(앞 행 길이를 더해 가지 않는다).
  if PrepareWrapRows and (AViewPosition.Row >= 1) and (AViewPosition.Row <= FWrapRows.RowCount) then
  begin
    var LRow := FWrapRows.Row(AViewPosition.Row - 1);
    Result.Line := LRow.Line;
    Result.Char := WrapColumnToChar(LRow, FLines[LRow.Line], AViewPosition.Column) + 1;
    Exit;
  end;

  Result := UnwrappedViewToTextPosition(AViewPosition); // SC: 줄 바꿈
end;

// SC: 줄 바꿈 — 표를 읽지 않는 옛 변환(행 캐시 + 탭 펼침). ViewToTextPosition 에서 떼었다 — 줄 바꿈을 켜는 순간
//   표를 짓기 전에 꺼진 상태의 뷰 위치를 풀어야 한다(ViewToTextPosition 은 첫머리에서 표부터 짓는다).
function TCustomTextEditor.UnwrappedViewToTextPosition(const AViewPosition: TTextEditorViewPosition): TTextEditorTextPosition;
var
  LResultChar, LChar: Integer;
  LPLine: PChar;
begin
  Result := TTextEditorTextPosition(AViewPosition);
  Result.Line := GetViewTextLineNumber(Result.Line);

  Dec(Result.Line);

  LPLine := PChar(FLines[Result.Line]);
  LChar := 1;
  LResultChar := 1;

  while LChar < Result.Char do
  begin
    if LPLine^ = TControlCharacters.Null then
      Inc(LChar)
    else
    begin
      if LPLine^ = TControlCharacters.Tab then
      begin
        if FLines.Columns then
        begin
          Inc(LChar, FTabs.Width - (LChar - 1) mod FTabs.Width);
        end
        else
        begin
          Inc(LChar, FTabs.Width);
        end;
      end
      else
      begin
        Inc(LChar);
      end;

      Inc(LPLine);
    end;

    Inc(LResultChar);
  end;

  while (LPLine^ <> TControlCharacters.Null) and IsCombiningCharacter(LPLine) do
  begin
    Inc(LResultChar);
    Inc(LPLine);
  end;

  Result.Char := LResultChar;
end;

function TCustomTextEditor.SelectSearchItem(const AIndex: Integer): Boolean;
var
  LSearchItem: PTextEditorSearchItem;
begin
  Result := False;

  if (FSearch.Items.Count > 0) and (AIndex >= 0) and (AIndex < FSearch.Items.Count) then
  begin
    LSearchItem := PTextEditorSearchItem(FSearch.Items.Items[AIndex]);

    GoToLineAndSetPosition(LSearchItem.BeginTextPosition.Line, LSearchItem.BeginTextPosition.Char, FSearch.ResultPosition);

    SelectionStartPosition := LSearchItem.BeginTextPosition;
    SelectionEndPosition := LSearchItem.EndTextPosition;

    Result := True;
  end;
end;

function TCustomTextEditor.FindFirst: Boolean;
begin
  Result := SelectSearchItem(0);
end;

function TCustomTextEditor.FindLast: Boolean;
begin
  Result := SelectSearchItem(FSearch.Items.Count - 1);
end;

function TCustomTextEditor.FindPrevious(const AHandleNotFound: Boolean = True): Boolean;
var
  LSearchItem: PTextEditorSearchItem;
begin
  Result := False;

  FSearch.ItemIndex := FSearch.GetPreviousSearchItemIndex(TextPosition);

  if FSearch.ItemIndex = -1 then
  begin
    if not AHandleNotFound or AHandleNotFound and FSearch.SearchText.IsEmpty then
      Exit;

    if soBeepIfStringNotFound in FSearch.Options then
      Beep;

    if FSearch.Items.Count = 0 then
    begin
      if soShowSearchStringNotFound in FSearch.Options then
        DoSearchStringNotFoundDialog;
    end
    else
    if FSearch.Items.Count = 1 then
      Result := True
    else
    if soWrapAround in FSearch.Options then
    begin
      MoveCaretToEnd;

      Result := FindPrevious;
    end
  end
  else
  begin
    LSearchItem := PTextEditorSearchItem(FSearch.Items.Items[FSearch.ItemIndex]);

    GoToLineAndSetPosition(LSearchItem.BeginTextPosition.Line, LSearchItem.BeginTextPosition.Char, FSearch.ResultPosition);

    SelectionStartPosition := LSearchItem.BeginTextPosition;
    SelectionEndPosition := LSearchItem.EndTextPosition;

    Result := True;
  end;
end;

function TCustomTextEditor.FindNext(const AHandleNotFound: Boolean = True): Boolean;
var
  LSearchItem: PTextEditorSearchItem;
begin
  Result := False;

  FSearch.ItemIndex := FSearch.GetNextSearchItemIndex(TextPosition);

  if FSearch.ItemIndex = -1 then
  begin
    if not AHandleNotFound or AHandleNotFound and FSearch.SearchText.IsEmpty then
      Exit;

    if (soBeepIfStringNotFound in FSearch.Options) and not (soWrapAround in FSearch.Options) then
      Beep;

    if FSearch.Items.Count = 0 then
    begin
      if soShowSearchStringNotFound in FSearch.Options then
        DoSearchStringNotFoundDialog;
    end
    else
    if FSearch.Items.Count = 1 then
      Result := True
    else
    if (soWrapAround in FSearch.Options) or
      (soShowSearchMatchNotFound in FSearch.Options) and DoSearchMatchNotFoundWraparoundDialog then
    begin
      MoveCaretToBeginning;

      Result := FindNext;
    end
  end
  else
  begin
    LSearchItem := PTextEditorSearchItem(FSearch.Items.Items[FSearch.ItemIndex]);

    GoToLineAndSetPosition(LSearchItem.EndTextPosition.Line, LSearchItem.EndTextPosition.Char, FSearch.ResultPosition);

    SelectionStartPosition := LSearchItem.BeginTextPosition;
    SelectionEndPosition := LSearchItem.EndTextPosition;

    Result := True;
  end;
end;

{$IFDEF TEXT_EDITOR_SPELL_CHECK}
procedure TCustomTextEditor.SpellCheckFindNextError;
var
  LItemIndex: Integer;
  LTextPosition: TTextEditorTextPosition;
  LWord: string;
begin
  LItemIndex := FSpellCheck.GetNextErrorItemIndex(TextPosition);

  if LItemIndex <> -1 then
  begin
    LTextPosition := PTextEditorTextPosition(FSpellCheck.Items[LItemIndex])^;
    LWord := WordAtTextPosition(LTextPosition);

    TextPosition := GetPosition(LTextPosition.Char + LWord.Length, LTextPosition.Line);

    Invalidate;
    SetFocus;
  end;
end;

procedure TCustomTextEditor.SpellCheckFindPreviousError;
var
  LTextPosition: TTextEditorTextPosition;
  LWord: string;
  LItemIndex: Integer;
begin
  LTextPosition := TextPosition;

  Dec(LTextPosition.Char);

  LWord := WordAtTextPosition(LTextPosition);

  Dec(LTextPosition.Char, LWord.Length);

  LItemIndex := FSpellCheck.GetPreviousErrorItemIndex(LTextPosition);

  if LItemIndex <> -1 then
  begin
    LTextPosition := PTextEditorTextPosition(FSpellCheck.Items[LItemIndex])^;
    LWord := WordAtTextPosition(LTextPosition);
    TextPosition := GetPosition(LTextPosition.Char + LWord.Length, LTextPosition.Line);

    Invalidate;
    SetFocus;
  end;
end;
{$ENDIF}

function TCustomTextEditor.GetCompareLineNumberOffsetCache(const ALine: Integer): Integer;
begin
  Result := 0;

  if (lnoCompareMode in FLeftMargin.LineNumbers.Options) and
    (ALine >= 1) and (ALine <= Length(FCompareLineNumberOffsetCache)) then
    Result := FCompareLineNumberOffsetCache[ALine];
end;

function TCustomTextEditor.GetBookmark(const AIndex: Integer; var ATextPosition: TTextEditorTextPosition): Boolean;
var
  LBookmark: TTextEditorMark;
begin
  Result := False;

  LBookmark := FBookmarkList.Find(AIndex);

  if Assigned(LBookmark) then
  begin
    ATextPosition.Char := LBookmark.Char;
    ATextPosition.Line := LBookmark.Line;

    Result := True;
  end;
end;

function TCustomTextEditor.GetClipboardText: string;

  function AnsiStringToString(const AValue: AnsiString; const ACodePage: Word): string;
  var
    LInputLength, LOutputLength: Integer;
  begin
    LInputLength := Length(AValue);
    LOutputLength := MultiByteToWideChar(ACodePage, 0, PAnsiChar(AValue), LInputLength, nil, 0);

    SetLength(Result, LOutputLength);
    MultiByteToWideChar(ACodePage, 0, PAnsiChar(AValue), LInputLength, PChar(Result), LOutputLength);
  end;

  function CodePageFromLocale(const ALanguage: LCID): Integer;
  var
    LBuffer: array [0 .. 6] of Char;
  begin
    GetLocaleInfo(ALanguage, LOCALE_IDEFAULTANSICODEPAGE, LBuffer, 6);

    Result := StrToIntDef(LBuffer, GetACP);
  end;

var
  LGlobalMem: HGlobal;
  LLocaleID: Integer;
  LBytePointer: PByte;
begin
  Result := '';

  try
    if OpenClipboard then
    try
      if Clipboard.HasFormat(CF_UNICODETEXT) then
      begin
        LGlobalMem := Clipboard.GetAsHandle(CF_UNICODETEXT);

        if LGlobalMem <> 0 then
        try
          Result := PChar(GlobalLock(LGlobalMem));
        finally
          GlobalUnlock(LGlobalMem);
        end;
      end
      else
      begin
        LLocaleID := 0;

        LGlobalMem := Clipboard.GetAsHandle(CF_LOCALE);

        if LGlobalMem <> 0 then
        try
          LLocaleID := PInteger(GlobalLock(LGlobalMem))^;
        finally
          GlobalUnlock(LGlobalMem);
        end;

        LGlobalMem := Clipboard.GetAsHandle(CF_TEXT);

        if LGlobalMem <> 0 then
        try
          LBytePointer := GlobalLock(LGlobalMem);

          Result := AnsiStringToString(PAnsiChar(LBytePointer), CodePageFromLocale(LLocaleID));
        finally
          GlobalUnlock(LGlobalMem);
        end;
      end;
    finally
      Clipboard.Close;
    end;
  except
    on E: Exception do
      raise;
  end;
end;

function TCustomTextEditor.GetTextPositionOfMouse(out ATextPosition: TTextEditorTextPosition): Boolean;
var
  LCursorPoint: TPoint;
begin
  Result := False;

  Winapi.Windows.GetCursorPos(LCursorPoint);
  LCursorPoint := ScreenToClient(LCursorPoint);

  if (LCursorPoint.X < 0) or (LCursorPoint.Y < 0) or (LCursorPoint.X > Self.Width) or (LCursorPoint.Y > Self.Height) then
    Exit;

  ATextPosition := PixelsToTextPosition(LCursorPoint.X, LCursorPoint.Y);

  if (ATextPosition.Line = FLines.Count - 1) and (ATextPosition.Char > FLines.TextLines[FLines.Count - 1].Length) then
    Exit;

  Result := True;
end;

function TCustomTextEditor.GetWordAtPixels(const X, Y: Integer): string;
begin
  Result := WordAtTextPosition(PixelsToTextPosition(X, Y));
end;

function TCustomTextEditor.IsCommentChar(const AChar: Char): Boolean;
begin
  Result := FHighlighter.Loaded and (AChar in FHighlighter.Comments.Chars);
end;

function TCustomTextEditor.IsEmpty: Boolean;
begin
  Result := (FLines.Count = 0) or (FLines.Count = 1) and FLines[0].Trim.IsEmpty;
end;

function TCustomTextEditor.IsTextPositionInSelection(const ATextPosition: TTextEditorTextPosition): Boolean;
var
  LBeginTextPosition, LEndTextPosition: TTextEditorTextPosition;
begin
  LBeginTextPosition := SelectionStartPosition;
  LEndTextPosition := SelectionEndPosition;

  if IsSamePosition(LBeginTextPosition, LEndTextPosition) then
    Result := False
  else
  if FSelection.ActiveMode = smColumn then
  begin
    if LBeginTextPosition.Char > LEndTextPosition.Char then
      Result := (ATextPosition.Char >= LEndTextPosition.Char) and (ATextPosition.Char < LBeginTextPosition.Char)
    else
    if LBeginTextPosition.Char < LEndTextPosition.Char then
      Result := (ATextPosition.Char >= LBeginTextPosition.Char) and (ATextPosition.Char < LEndTextPosition.Char)
    else
      Result := False;
  end
  else
    Result :=
      ((ATextPosition.Line > LBeginTextPosition.Line) or (ATextPosition.Line = LBeginTextPosition.Line) and (ATextPosition.Char >= LBeginTextPosition.Char)) and
      ((ATextPosition.Line < LEndTextPosition.Line) or (ATextPosition.Line = LEndTextPosition.Line) and (ATextPosition.Char < LEndTextPosition.Char));
end;

function TCustomTextEditor.ReplaceSelectedText(const AReplaceText: string; const ASearchText: string; const AAction: TTextEditorReplaceTextAction = rtaReplace): Boolean;
var
  LReplaceText: string;
  LOptions: TRegExOptions;
begin
  Result := False;

  if not SelectionAvailable then
    Exit;

  LReplaceText := AReplaceText;

  BeginUndoBlock;

  case AAction of
    rtaAddLineBreak:
      begin
        SelectedText := '';
        ExecuteCommand(TKeyCommands.LineBreak, TControlCharacters.Null, nil);
      end;
    rtaDeleteLine:
      begin
        SelectedText := '';
        ExecuteCommand(TKeyCommands.DeleteLine, 'Y', nil);
      end;
    rtaReplace:
      case FReplace.Engine of
        seNormal, seWildcard:
          SelectedText := LReplaceText;
        seExtended:
          begin
            LReplaceText := StringReplace(LReplaceText, '\r', TControlCharacters.CarriageReturn, [rfReplaceAll]);
            LReplaceText := StringReplace(LReplaceText, '\' + TControlCharacters.CarriageReturn, '\r', [rfReplaceAll]);
            LReplaceText := StringReplace(LReplaceText, '\n', TControlCharacters.LineFeed, [rfReplaceAll]);
            LReplaceText := StringReplace(LReplaceText, '\' + TControlCharacters.LineFeed, '\n', [rfReplaceAll]);
            LReplaceText := StringReplace(LReplaceText, '\t', TControlCharacters.Tab, [rfReplaceAll]);
            LReplaceText := StringReplace(LReplaceText, '\' + TControlCharacters.Tab, '\t', [rfReplaceAll]);
            LReplaceText := StringReplace(LReplaceText, '\0', TControlCharacters.Null, [rfReplaceAll]);
            LReplaceText := StringReplace(LReplaceText, '\' + TControlCharacters.Null, '\0', [rfReplaceAll]);

            SelectedText := LReplaceText;
          end
      else
        LOptions := [roMultiLine, roNotEmpty];

        if not (roCaseSensitive in FReplace.Options) then
          Include(LOptions, roIgnoreCase);

        SelectedText := TRegEx.Replace(SelectedText, ASearchText, LReplaceText, LOptions);
      end;
  end;

  EndUndoBlock;
  ResetCharacterCount;

  Result := True;
end;

function TCustomTextEditor.ReplaceText(const ASearchText: string; const AReplaceText: string; const AReplaceAll: Boolean = True; const APageIndex: Integer = -1): Integer;
var
  LTextPosition, LOriginalTextPosition: TTextEditorTextPosition;
  LIsWrapAround: Boolean;
  LReplaceTextParams: TTextEditorReplaceTextParams;
  LActionReplace: TTextEditorReplaceAction;
  LFound: Boolean;
  LSearchItem: PTextEditorSearchItem;
begin
  if not Assigned(FSearchEngine) then
    raise ETextEditorBaseException.Create(STextEditorSearchEngineNotAssigned);

  Result := 0;

  FState.ReplaceCanceled := False;

  if ASearchText.Length = 0 then
    Exit;

  LOriginalTextPosition := TextPosition;
  LIsWrapAround := soWrapAround in FSearch.Options;

  with LReplaceTextParams do
  begin
    AddLineBreak := rtaAddLineBreak = FReplace.Action;
    Backwards := roBackwards in FReplace.Options;
    DeleteLine := rtaDeleteLine = FReplace.Action;
    Prompt := roPrompt in FReplace.Options;
    ReplaceAll := roReplaceAll in FReplace.Options;
    ReplaceText := AReplaceText;
    SearchText := ASearchText;

    if AddLineBreak then
      ReplaceTextAction := rtaAddLineBreak
    else
      if DeleteLine then
      begin
        ReplaceTextAction := rtaDeleteLine;
      end
      else
      begin
        ReplaceTextAction := rtaReplace;
      end;
  end;

  if LIsWrapAround then
    FSearch.SetOption(soWrapAround, False);

  ClearCodeFolding;

  SearchAll(ASearchText);

  Result := FSearch.Items.Count;

  if Assigned(FEvents.OnReplaceSearchCount) then
    FEvents.OnReplaceSearchCount(Self, Result, APageIndex);

  FUndoList.BeginBlock;
  try
    if roEntireScope in FReplace.Options then
    begin
      if LReplaceTextParams.Backwards then
        MoveCaretToEnd
      else
        MoveCaretToBeginning;
    end;

    if SelectionAvailable then
      TextPosition := SelectionStartPosition;

    if not LReplaceTextParams.Prompt then
      BeginUpdate;

    if AReplaceAll then
    begin
      LActionReplace := raReplaceAll;
    end
    else
    begin
      LActionReplace := raReplace;
    end;
    LFound := True;

    if LReplaceTextParams.Prompt then
      Result := 0;

    while LFound do
    begin
      if LReplaceTextParams.Backwards then
      begin
        LFound := FindPrevious(False);
      end
      else
      begin
        LFound := FindNext(False);
      end;

      if not LFound then
        Exit;

      if LReplaceTextParams.Prompt and Assigned(FEvents.OnReplaceText) then
      begin
        LTextPosition := TextPosition;

        with LReplaceTextParams do
        begin
          Char := LTextPosition.Char;
          Line := LTextPosition.Line;
        end;

        LActionReplace := DoOnReplaceText(LReplaceTextParams);

        case LActionReplace of
          raCancel:
            begin
              FState.ReplaceCanceled := True;
              Exit;
            end;
          raReplaceAll:
            begin
              SearchAll(ASearchText);

              LOriginalTextPosition := LTextPosition;
              Dec(LOriginalTextPosition.Char);
              LOriginalTextPosition.Char := Max(LOriginalTextPosition.Char, 1);
            end;
        end;
      end;

      case LActionReplace of
        raSkip:
          begin
            Dec(Result);
            Continue;
          end;
        raReplaceAll:
          begin
            FLast.DeletedLine := -1;

            for var LItemIndex := FSearch.Items.Count - 1 downto 0 do
            begin
              LSearchItem := PTextEditorSearchItem(FSearch.Items.Items[LItemIndex]);

              if not (roReplaceAll in FReplace.Options) then
                if not (roEntireScope in FReplace.Options) or LReplaceTextParams.Prompt then
                  if LReplaceTextParams.Backwards and
                    ((LSearchItem.BeginTextPosition.Line > LOriginalTextPosition.Line) or
                     (LSearchItem.BeginTextPosition.Line = LOriginalTextPosition.Line) and
                     (LSearchItem.BeginTextPosition.Char > LOriginalTextPosition.Char))
                    or not LReplaceTextParams.Backwards and
                    ((LSearchItem.BeginTextPosition.Line < LOriginalTextPosition.Line) or
                     (LSearchItem.BeginTextPosition.Line = LOriginalTextPosition.Line) and
                     (LSearchItem.BeginTextPosition.Char < LOriginalTextPosition.Char)) then
                    Continue;

              SelectionStartPosition := LSearchItem.BeginTextPosition;
              SelectionEndPosition := LSearchItem.EndTextPosition;

              if not LReplaceTextParams.DeleteLine or
                LReplaceTextParams.DeleteLine and (FLast.DeletedLine <> LSearchItem.BeginTextPosition.Line) then
                ReplaceSelectedText(AReplaceText, ASearchText, LReplaceTextParams.ReplaceTextAction);

              FLast.DeletedLine := LSearchItem.BeginTextPosition.Line;
            end;

            if FReplace.Engine = seExtended then
            begin
              if AReplaceText = '\r\n' then
                FLines.SetLineBreakFlags(lbCRLF)
              else
              if AReplaceText = '\n' then
                FLines.SetLineBreakFlags(lbLF)
              else
              if AReplaceText = '\r' then
                FLines.SetLineBreakFlags(lbCR);
            end;

            Exit;
          end;
      end;

      ReplaceSelectedText(AReplaceText, ASearchText, LReplaceTextParams.ReplaceTextAction);

      if (LActionReplace = raReplace) and LReplaceTextParams.Prompt then
      begin
        Inc(Result);
        SearchAll(ASearchText);
      end;

      if (LActionReplace = raReplace) and not LReplaceTextParams.Prompt then
        Exit;
    end;
  finally
    FSearch.ClearItems;

    if LIsWrapAround then
      FSearch.SetOption(soWrapAround, True);

    FUndoList.EndBlock;

    ResetCharacterCount;
    SelectionEndPosition := SelectionStartPosition;

    if LReplaceTextParams.Prompt then
    begin
      CreateLineNumbersCache(True);

      if FSyncEdit.Visible then
        DoSyncEdit;

      CodeFoldingResetCaches;
      EnsureCursorPositionVisible;
      ScanMatchingPair;
      SearchAll;

      DoChange;

      Invalidate;
    end
    else
      EndUpdate;
  end;
end;

function TCustomTextEditor.SearchStatus: string;
begin
  Result := FSearchEngine.Status;
end;

procedure TCustomTextEditor.SplitTextIntoWords(const AItems: TTextEditorCompletionProposalItems; const AAddDescription: Boolean = False);
var
  LSkipOpenKeyChars, LSkipCloseKeyChars: TTextEditorCharSet;

  procedure AddKeyChars;

    procedure Add(var AKeyChars: TTextEditorCharSet; APKey: PChar);
    begin
      while APKey^ <> TControlCharacters.Null do
      begin
        AKeyChars := AKeyChars + [APKey^];
        Inc(APKey);
      end;
    end;

  var
    LSkipRegionItem: TTextEditorSkipRegionItem;
  begin
    LSkipOpenKeyChars := [];
    LSkipCloseKeyChars := [];

    for var LIndex := 0 to FHighlighter.CompletionProposalSkipRegions.Count - 1 do
    begin
      LSkipRegionItem := FHighlighter.CompletionProposalSkipRegions[LIndex];
      Add(LSkipOpenKeyChars, PChar(LSkipRegionItem.OpenToken));
      Add(LSkipCloseKeyChars, PChar(LSkipRegionItem.CloseToken));
    end;
  end;

  procedure AddKeyword(const AKeyword: string);
  var
    LItem: TTextEditorCompletionProposalItem;
  begin
    LItem.Keyword := AKeyword;
    if AAddDescription then
    begin
      LItem.Description := STextEditorText;
    end
    else
    begin
      LItem.Description := '';
    end;
    LItem.SnippetIndex := -1;

    if not CompletionProposalItemFound(AItems, LItem) then
      AItems.Add(LItem);
  end;

var
  LOpenTokenSkipFoldRangeList: TList;
  LWord: string;
  LPText, LPKeyWord, LPBookmarkText: PChar;
  LSkipRegionItem: TTextEditorSkipRegionItem;
begin
  AddKeyChars;

  LOpenTokenSkipFoldRangeList := TList.Create;
  try
    for var Line := 0 to FLines.Count - 1 do
    begin
      LPText := PChar(FLines.TextLines[Line]);

      LWord := '';

      while LPText^ <> TControlCharacters.Null do
      begin
        { Skip regions - Close }
        if (LOpenTokenSkipFoldRangeList.Count > 0) and (LPText^ in LSkipCloseKeyChars) then
        begin
          LPKeyWord := PChar(TTextEditorSkipRegionItem(LOpenTokenSkipFoldRangeList.Last).CloseToken);
          LPBookmarkText := LPText;

          { Check if the close keyword found }
          while (LPText^ <> TControlCharacters.Null) and (LPKeyWord^ <> TControlCharacters.Null) and
            (LPText^ = LPKeyWord^) do
          begin
            Inc(LPText);
            Inc(LPKeyWord);
          end;

          if LPKeyWord^ = TControlCharacters.Null then { If found, pop skip region from the list }
          begin
            LOpenTokenSkipFoldRangeList.Delete(LOpenTokenSkipFoldRangeList.Count - 1);
            Continue; { while LPText^ <> TControlCharacters.Null do }
          end
          else
            LPText := LPBookmarkText; { Skip region close not found, return pointer back }
        end;

        { Skip regions - Open }
        if LPText^ in LSkipOpenKeyChars then
        for var LIndex := 0 to FHighlighter.CompletionProposalSkipRegions.Count - 1 do
        begin
          LSkipRegionItem := FHighlighter.CompletionProposalSkipRegions[LIndex];

          if (LPText^ = PChar(LSkipRegionItem.OpenToken)^) and { If the first character is a match }
            not FollowsText(PChar(FLines.TextLines[Line]), LPText, LSkipRegionItem.NotAfter) then
          begin
            LPKeyWord := PChar(LSkipRegionItem.OpenToken);
            LPBookmarkText := LPText;
            { Check if the open keyword found }
            while (LPText^ <> TControlCharacters.Null) and (LPKeyWord^ <> TControlCharacters.Null) and
              (LPText^ = LPKeyWord^) do
            begin
              Inc(LPText);
              Inc(LPKeyWord);
            end;

            if LPKeyWord^ = TControlCharacters.Null then { If found, skip single line comment or push skip region into stack }
            begin
              if LSkipRegionItem.RegionType = ritSingleLineComment then
              { Single line comment skip until next line }
              while LPText^ <> TControlCharacters.Null do
                Inc(LPText)
              else
                LOpenTokenSkipFoldRangeList.Add(LSkipRegionItem);

              Dec(LPText); { The end of the while loop will increase }
              Break; { for LIndex := 0 to Vcl.TextEditor.Highlighter.CompletionProposalSkipRegions... }
            end
            else
              LPText := LPBookmarkText; { Skip region open not found, return pointer back }
          end;
        end;

        if LOpenTokenSkipFoldRangeList.Count = 0 then
        begin
          if LWord.IsEmpty and (LPText^ in TCharacterSets.Characters + [TCharacters.Underscore]) or
            not LWord.IsEmpty and (LPText^ in TCharacterSets.CharactersandNumbers + [TCharacters.Underscore]) then
            LWord := LWord + LPText^
          else
          begin
            if not LWord.IsEmpty and (LWord.Length > 1) then
              AddKeyword(LWord);

            LWord := '';
          end;
        end;

        if LPText^ <> TControlCharacters.Null then
          Inc(LPText);
      end;

      if not LWord.IsEmpty and (LWord.Length > 1) then
        AddKeyword(LWord);
    end;
  finally
    LOpenTokenSkipFoldRangeList.Free;
  end;
end;

procedure TCustomTextEditor.AddHighlighterKeywords(const AItems: TTextEditorCompletionProposalItems; const AAddDescription: Boolean = False);
var
  LKeywordStringList: TStringList;
  LDescription: string;
  LKeyword: string;
  LChar: Char;
  LItem: TTextEditorCompletionProposalItem;
begin
  LKeywordStringList := TStringList.Create;
  try
    LDescription := '';

    if AAddDescription then
      LDescription := STextEditorKeyword;

    FHighlighter.GetKeywords(LKeywordStringList);

    for var LIndex := 0 to LKeywordStringList.Count - 1 do
    begin
      LKeyword := LKeywordStringList.Strings[LIndex];

      if LKeyword.Length > 1 then
      begin
        LChar := LKeyword[1];

        if LChar in TCharacterSets.Characters + [TCharacters.Underscore] then
        begin
          case FCompletionProposal.KeywordCase of
            kcUpperCase:
              LKeyword := AnsiUpperCase(LKeyword);
            kcLowerCase:
              LKeyword := AnsiLowerCase(LKeyword);
            kcSentenceCase:
              LKeyword := AnsiUpperCase(LKeyword[1]) + AnsiLowerCase(Copy(LKeyword, 2));
          end;

          LItem.Keyword := LKeyword;
          LItem.Description := LDescription;
          LItem.SnippetIndex := -1;

          if not CompletionProposalItemFound(AItems, LItem) then
            AItems.Add(LItem);
        end;
      end;
    end;
  finally
    LKeywordStringList.Free;
  end;
end;

procedure TCustomTextEditor.AddSnippets(const AItems: TTextEditorCompletionProposalItems; const AAddDescription: Boolean = False);
var
  LSnippetItem: TTextEditorCompletionProposalSnippetItem;
  LItem: TTextEditorCompletionProposalItem;
begin
  for var LIndex := 0 to FCompletionProposal.Snippets.Items.Count - 1 do
  begin
    LSnippetItem := FCompletionProposal.Snippets.Item[LIndex];
    LItem.Keyword := LSnippetItem.Keyword;

    if AAddDescription then
    begin
      if LSnippetItem.Description.IsEmpty then
      begin
        LItem.Description := STextEditorSnippet;
      end
      else
      begin
        LItem.Description := LSnippetItem.Description;
      end;
    end
    else
    begin
      LItem.Description := '';
    end;

    LItem.SnippetIndex := LIndex;

    if not CompletionProposalItemFound(AItems, LItem) then
      AItems.Add(LItem);
  end;
end;

function TCustomTextEditor.TextToViewPosition(const ATextPosition: TTextEditorTextPosition): TTextEditorViewPosition;
begin
  // SC: 줄 바꿈 — 경계는 다음 행 처음으로 본다(행 끝 쪽은 End·클릭이 따로 고른다).
  Result := TextToViewPosition(ATextPosition, False);
end;

// SC: 줄 바꿈 — 표에서 행을 고르고 열은 그 행 첫 글자부터 센다(앞 행 길이를 빼 가지 않는다).
function TCustomTextEditor.TextToViewPosition(const ATextPosition: TTextEditorTextPosition;
  const APreferRowEnd: Boolean): TTextEditorViewPosition;
var
  LChar, LResultChar: Integer;
  LPChar: PChar;
begin
  if PrepareWrapRows and IsWrapTextPosition(ATextPosition) then
  begin
    Result := WrapTextToView(ATextPosition, APreferRowEnd);
    Exit;
  end;

  Result.Column := ATextPosition.Char;
  Result.Row := GetViewLineNumber(ATextPosition.Line + 1);

  LPChar := PChar(FLines[ATextPosition.Line]);
  LResultChar := 1;
  LChar := 1;

  while LChar < ATextPosition.Char do
  begin
    if LPChar^ <> TControlCharacters.Null then
    begin
      if LPChar^ = TControlCharacters.Tab then
      begin
        if FLines.Columns then
          Inc(LResultChar, FTabs.Width - (LResultChar - 1) mod FTabs.Width)
        else
          Inc(LResultChar, FTabs.Width)
      end
      else
        Inc(LResultChar);

      Inc(LPChar);
    end
    else
      Inc(LResultChar);

    Inc(LChar);
  end;

  Result.Column := LResultChar;
end;

function TCustomTextEditor.WordEnd: TTextEditorTextPosition;
begin
  Result := WordEnd(TextPosition);
end;

function TCustomTextEditor.StringWordEnd(const ALine: string; var AStart: Integer): Integer;
var
  LPChar: PChar;
begin
  if (AStart > 0) and (AStart <= ALine.Length) then
  begin
    LPChar := PChar(@ALine[AStart]);
    repeat
      if IsWordBreakChar((LPChar + 1)^) and not IsWordBreakChar(LPChar^) then
        Exit(AStart + 1);

      Inc(LPChar);
      Inc(AStart);
    until LPChar^ = TControlCharacters.Null;
  end;

  Result := 0;
end;

function TCustomTextEditor.StringWordStart(const ALine: string; var AStart: Integer): Integer;
begin
  Result := 0;

  if (AStart > 0) and (AStart <= ALine.Length) then
  for var LIndex := AStart downto 2 do
  if IsWordBreakChar(ALine[LIndex - 1]) and not IsWordBreakChar(ALine[LIndex]) then
    Exit(LIndex);
end;

function TCustomTextEditor.WordEnd(const ATextPosition: TTextEditorTextPosition): TTextEditorTextPosition;
var
  LTextLine: string;
begin
  Result := ATextPosition;

  if (Result.Char >= 1) and (Result.Line < FLines.Count) then
  begin
    LTextLine := FLines.TextLines[Result.Line];

    if Result.Char <= LTextLine.Length then
    begin
      Result.Char := StringWordEnd(LTextLine, Result.Char);

      if Result.Char = 0 then
        Result.Char := LTextLine.Length + 1;
    end;
  end;
end;

function TCustomTextEditor.WordStart: TTextEditorTextPosition;
begin
  Result := WordStart(TextPosition);
end;

function TCustomTextEditor.WordStart(const ATextPosition: TTextEditorTextPosition): TTextEditorTextPosition;
var
  LTextLine: string;
begin
  Result := ATextPosition;

  if (Result.Line >= 0) and (Result.Line < FLines.Count) then
  begin
    LTextLine := FLines.TextLines[Result.Line];

    Result.Char := Min(Result.Char, LTextLine.Length);
    Result.Char := StringWordStart(LTextLine, Result.Char);

    if Result.Char = 0 then
      Result.Char := 1;
  end;
end;

function CompareCaretRecords(const AItem1, AItem2: PTextEditorMultiCaretRecord): Integer;
begin
  Result := AItem1^.ViewPosition.Row - AItem2^.ViewPosition.Row;

  if Result = 0 then
    Result := AItem1^.ViewPosition.Column - AItem2^.ViewPosition.Column;
end;

procedure TCustomTextEditor.AddCaret(const AViewPosition: TTextEditorViewPosition);
var
  LTextPosition: TTextEditorTextPosition;
  LNewCaret: PTextEditorMultiCaretRecord;
  LColumn, LLength: Integer;
begin
  if AViewPosition.Row > FLineNumbers.Count then
    Exit;

  if not Assigned(FMultiEdit.Carets) then
  begin
    FMultiEdit.Draw := True;
    FMultiEdit.Carets := TList<PTextEditorMultiCaretRecord>.Create;
    FMultiEdit.SelectionAvailable := False;
    FMultiEdit.Timer := TTextEditorTimer.Create(Self);
    FMultiEdit.Timer.Interval := GetCaretBlinkTime;
    FMultiEdit.Timer.OnTimer := MultiCaretTimerHandler;
    FMultiEdit.Timer.Enabled := True;
  end;

  for var LMultiCaretRecord in FMultiEdit.Carets do
  if (LMultiCaretRecord^.ViewPosition.Row = AViewPosition.Row) and (LMultiCaretRecord^.ViewPosition.Column = AViewPosition.Column) then
    Exit;

  New(LNewCaret);

  LColumn := AViewPosition.Column;

  if not (soPastEndOfLine in FScroll.Options) then
  begin
    LTextPosition := ViewToTextPosition(AViewPosition);
    LLength := FLines.ExpandedStringLengths[LTextPosition.Line] + 1;

    if LColumn > LLength then
      LColumn := LLength;
  end;

  LNewCaret^.ViewPosition.Column := LColumn;
  LNewCaret^.ViewPosition.Row := AViewPosition.Row;

  FMultiEdit.Carets.Add(LNewCaret);
  FMultiEdit.Carets.Sort(TComparer<PTextEditorMultiCaretRecord>.Construct(CompareCaretRecords));

  HideCaret;
end;

function TCustomTextEditor.MultiCaretCount: Integer;
begin
  Result := if Assigned(FMultiEdit.Carets) then FMultiEdit.Carets.Count else 0;
end;

function TCustomTextEditor.SelectNextOccurrence(const AAll: Boolean): Boolean;

  { the caret record at this text place (after AddCaret sorted the list), nil when none }
  function CaretAt(const ALine, AColumn: Integer): PTextEditorMultiCaretRecord;
  begin
    Result := nil;
    var LView := TextToViewPosition(GetPosition(AColumn, ALine));
    if Assigned(FMultiEdit.Carets) then
      for var LCaret in FMultiEdit.Carets do
        if (LCaret^.ViewPosition.Row = LView.Row) and (LCaret^.ViewPosition.Column = LView.Column) then
          Exit(LCaret);
  end;

  { a caret at the found text's end, its selection from its start }
  procedure AddSelection(const ALine, AStartChar, AEndChar: Integer);
  begin
    AddCaret(TextToViewPosition(GetPosition(AEndChar, ALine)));
    var LCaret := CaretAt(ALine, AEndChar);
    if Assigned(LCaret) then
      LCaret^.SelectionStart := GetPosition(AStartChar, ALine);
  end;

var
  LText: string;
  LFromLine, LFromChar: Integer;
begin
  Result := False;
  if FLines.Count = 0 then
    Exit;
  if Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0) and FMultiEdit.SelectionAvailable then
  begin
    { the last selection's text; the search from its end }
    var LLast := FMultiEdit.Carets.Last^;
    var LStart := LLast.SelectionStart.Char;
    var LEnd := ViewToTextPosition(LLast.ViewPosition).Char;
    if LStart > LEnd then
      SwapInt(LStart, LEnd);
    LText := Copy(FLines[LLast.SelectionStart.Line], LStart, LEnd - LStart);
    LFromLine := LLast.SelectionStart.Line;
    LFromChar := LEnd;
  end
  else
  begin
    { no selection: the word at the caret (the first press) }
    if not GetSelectionAvailable then
    begin
      var LWordStart := WordStart;
      var LWordEnd := WordEnd;
      if (LWordStart.Line <> LWordEnd.Line) or (LWordEnd.Char <= LWordStart.Char) then
        Exit;
      SelectionStartPosition := LWordStart;
      SelectionEndPosition := LWordEnd;
      TextPosition := LWordEnd;
      Invalidate;
      Exit(True);
    end;
    var LSelectionStart := SelectionStartPosition;
    var LSelectionEnd := SelectionEndPosition;
    if (LSelectionStart.Line <> LSelectionEnd.Line) or (LSelectionEnd.Char <= LSelectionStart.Char) then
      Exit;
    LText := Copy(FLines[LSelectionStart.Line], LSelectionStart.Char, LSelectionEnd.Char - LSelectionStart.Char);
    { the selection becomes the first caret's }
    FreeMultiCarets;
    AddSelection(LSelectionStart.Line, LSelectionStart.Char, LSelectionEnd.Char);
    FMultiEdit.SelectionAvailable := True;
    SelectionStartPosition := LSelectionEnd;
    SelectionEndPosition := LSelectionEnd;
    LFromLine := LSelectionEnd.Line;
    LFromChar := LSelectionEnd.Char;
  end;
  if LText.IsEmpty then
    Exit;
  { from there to the end, then from the top: the next place without a caret }
  var LLine := LFromLine;
  var LChar := LFromChar;
  var LWrapped := False;
  while True do
  begin
    var LFound := Pos(LText, FLines[LLine], LChar);
    if LFound > 0 then
    begin
      var LEndChar := LFound + LText.Length;
      { back where it started: all are taken }
      if Assigned(CaretAt(LLine, LEndChar)) then
        Break;
      AddSelection(LLine, LFound, LEndChar);
      Result := True;
      if not AAll then
      begin
        TextPosition := GetPosition(LEndChar, LLine);
        SelectionStartPosition := TextPosition;
        SelectionEndPosition := TextPosition;
        Break;
      end;
      LChar := LEndChar;
      Continue;
    end;
    Inc(LLine);
    LChar := 1;
    if LLine >= FLines.Count then
    begin
      if LWrapped then
        Break;
      LWrapped := True;
      LLine := 0;
    end;
    if LWrapped and (LLine > LFromLine) then
      Break;
  end;
  if Result then
  begin
    EnsureCursorPositionVisible;
    Invalidate;
  end;
end;

procedure TCustomTextEditor.AddCaretVertically(const ADown: Boolean);
begin
  var LView := ViewPosition;
  if not Assigned(FMultiEdit.Carets) or (FMultiEdit.Carets.Count = 0) then
    AddCaret(LView)
  else
  begin
    FMultiEdit.SelectionAvailable := False;
    LView := if ADown then FMultiEdit.Carets.Last^.ViewPosition else FMultiEdit.Carets.First^.ViewPosition;
  end;
  if ADown then
    Inc(LView.Row)
  else
    Dec(LView.Row);
  if (LView.Row < 1) or (LView.Row > FLineNumbers.Count) then
    Exit;
  AddCaret(LView);
  Invalidate;
end;

procedure TCustomTextEditor.AddDiagnostic(const ALine0, AStartCol, AEndCol: Integer; const AColor: TColor; const AFade: Boolean);
var
  LDiagnostic: TTextEditorDiagnostic;
begin
  LDiagnostic.Line0 := ALine0;
  LDiagnostic.StartCol := AStartCol;
  LDiagnostic.EndCol := AEndCol;
  LDiagnostic.Color := AColor;
  LDiagnostic.Fade := AFade;

  FDiagnostics.Add(LDiagnostic);
  Invalidate;
end;

procedure TCustomTextEditor.AddKeyCommand(const ACommand: TTextEditorCommand; const AShift: TShiftState; const AKey: Word; const ASecondaryShift: TShiftState = []; const ASecondaryKey: Word = 0);
var
  LKeyCommand: TTextEditorKeyCommand;
begin
  LKeyCommand := KeyCommands.NewItem;

  with LKeyCommand do
  begin
    Command := ACommand;
    Key := AKey;
    SecondaryKey := ASecondaryKey;
    ShiftState := AShift;
    SecondaryShiftState := ASecondaryShift;
  end;
end;

procedure TCustomTextEditor.AddKeyDownHandler(AHandler: TKeyEvent);
begin
  FKeyboardHandler.AddKeyDownHandler(AHandler);
end;

procedure TCustomTextEditor.AddKeyPressHandler(AHandler: TTextEditorKeyPressWEvent);
begin
  FKeyboardHandler.AddKeyPressHandler(AHandler);
end;

procedure TCustomTextEditor.AddKeyUpHandler(AHandler: TKeyEvent);
begin
  FKeyboardHandler.AddKeyUpHandler(AHandler);
end;

procedure TCustomTextEditor.AddMouseCursorHandler(AHandler: TTextEditorMouseCursorEvent);
begin
  FKeyboardHandler.AddMouseCursorHandler(AHandler);
end;

procedure TCustomTextEditor.AddMouseDownHandler(AHandler: TMouseEvent);
begin
  FKeyboardHandler.AddMouseDownHandler(AHandler);
end;

procedure TCustomTextEditor.AddMouseUpHandler(AHandler: TMouseEvent);
begin
  FKeyboardHandler.AddMouseUpHandler(AHandler);
end;

procedure TCustomTextEditor.AddMultipleCarets(const AViewPosition: TTextEditorViewPosition);
var
  LViewPosition: TTextEditorViewPosition;
  LBeginRow, LEndRow: Integer;
  LMultiCaretRecord: TTextEditorMultiCaretRecord;
begin
  LViewPosition := ViewPosition;

  if LViewPosition.Row > FLineNumbers.Count then
    Exit;

  if Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0) then
  begin
    LMultiCaretRecord := FMultiEdit.Carets.Last^;

    LBeginRow := LMultiCaretRecord.ViewPosition.Row;
    LViewPosition.Column := LMultiCaretRecord.ViewPosition.Column;
  end
  else
    LBeginRow := LViewPosition.Row;

  LEndRow := AViewPosition.Row;

  if LBeginRow > LEndRow then
    SwapInt(LBeginRow, LEndRow);

  for var LRow := LBeginRow to LEndRow do
  begin
    LViewPosition.Row := LRow;
    AddCaret(LViewPosition);
  end;
end;

procedure TCustomTextEditor.BeginUndoBlock;
begin
  FUndoList.BeginBlock;
end;

procedure TCustomTextEditor.BeginUpdate;
begin
  IncPaintLock;

  if not FLines.Updating and not FUndoList.InsideUndoBlock then
  begin
    CreateCollapsedBackup;
    // 사용자 정의 fold(SQL 문장/@block) 보존 — 백스페이스 등 편집 키마다 가이드/트리선이
    // 사라졌다가 디바운스 재분석(DoLanguageRescan, 400ms) 때 되살아나는 깜빡임의 원인 제거
    ClearCodeFolding(True);
  end;

  FLines.BeginUpdate;
end;

procedure TCustomTextEditor.MoveCaretToBeginning;
var
  LTextPosition: TTextEditorTextPosition;
begin
  LTextPosition := GetBOFPosition;

  FPosition.SelectionStart := LTextPosition;
  FPosition.SelectionEnd := LTextPosition;

  TextPosition := LTextPosition;
end;

procedure TCustomTextEditor.MoveCaretToEnd;
var
  LTextPosition: TTextEditorTextPosition;
begin
  LTextPosition := GetPosition(FLines[TextPosition.Line].Length + 1, FLines.Count - 1);

  FPosition.SelectionStart := LTextPosition;
  FPosition.SelectionEnd := LTextPosition;

  TextPosition := LTextPosition;
end;

procedure TCustomTextEditor.MoveSelection(const ADirection: TTextEditorMoveDirection);
var
  LSelectionStartPosition, LSelectionEndPosition: TTextEditorTextPosition;
  LIndex, LLength: Integer;
  LTrimTrailingSpaces: Boolean;
  LText: string;
  LStringList: TStringList;
  LEmptyBeginPosition, LEmptyEndPosition: TTextEditorTextPosition;
  LEmptyText, LUndoText: string;
begin
  LSelectionStartPosition := SelectionStartPosition;

  if (ADirection = mdUp) and (LSelectionStartPosition.Line = 0) or
    (ADirection = mdLeft) and (LSelectionStartPosition.Char = 1) then
    Exit;

  LSelectionEndPosition := SelectionEndPosition;
  LLength := LSelectionEndPosition.Char - LSelectionStartPosition.Char;

  if LLength < 1 then
    Exit;

  LTrimTrailingSpaces := eoTrimTrailingSpaces in FOptions;

  if LTrimTrailingSpaces then
    FOptions := FOptions - [eoTrimTrailingSpaces];

  LStringList := TStringList.Create;
  try
    LStringList.Text := SelectedText;

    for LIndex := 0 to LStringList.Count - 1 do
    begin
      LText := LStringList[LIndex];

      if LText.Length < LLength then
        LStringList[LIndex] := LText + StringOfChar(' ', LLength - LText.Length);
    end;
  finally
    LText := LStringList.Text;
    LStringList.Free;
  end;

  FUndoList.BeginBlock(6);
  try
    FUndoList.AddChange(crCaret, TextPosition, LSelectionStartPosition, LSelectionEndPosition, '', smColumn);

    case ADirection of
      mdUp:
        begin
          LEmptyBeginPosition := GetPosition(LSelectionStartPosition.Char, LSelectionEndPosition.Line);
          LEmptyEndPosition := LSelectionEndPosition;
          LEmptyText := StringOfChar(' ', LEmptyEndPosition.Char - LEmptyBeginPosition.Char);
          Dec(LSelectionStartPosition.Line);
          SelectionStartPosition := LSelectionStartPosition;
          SelectionEndPosition := LSelectionEndPosition;
          LUndoText := SelectedText;
          AddUndoDelete(TextPosition, LSelectionStartPosition, LSelectionEndPosition, LUndoText, smColumn);
          Dec(LSelectionEndPosition.Line);
        end;
      mdDown:
        begin
          LEmptyBeginPosition := LSelectionStartPosition;
          LEmptyEndPosition := GetPosition(LSelectionEndPosition.Char, LEmptyBeginPosition.Line);
          LEmptyText := StringOfChar(' ', LEmptyEndPosition.Char - LEmptyBeginPosition.Char);
          Inc(LSelectionEndPosition.Line);
          SelectionStartPosition := LSelectionStartPosition;
          SelectionEndPosition := LSelectionEndPosition;
          LUndoText := SelectedText;
          AddUndoDelete(TextPosition, LSelectionStartPosition, LSelectionEndPosition, LUndoText, smColumn);
          Inc(LSelectionStartPosition.Line);
        end;
      mdLeft:
        begin
          LEmptyBeginPosition := GetPosition(LSelectionEndPosition.Char - 1, LSelectionStartPosition.Line);
          LEmptyEndPosition := LSelectionEndPosition;

          LIndex := 0;

          while LIndex < LEmptyEndPosition.Line - LEmptyBeginPosition.Line do
          begin
            LEmptyText := ' ' + FLines.DefaultLineBreak;
            Inc(LIndex);
          end;

          LEmptyText := LEmptyText + ' ';
          Dec(LSelectionStartPosition.Char);
          SelectionStartPosition := LSelectionStartPosition;
          SelectionEndPosition := LSelectionEndPosition;
          LUndoText := SelectedText;
          AddUndoDelete(TextPosition, LSelectionStartPosition, LSelectionEndPosition, LUndoText, smColumn);
          Dec(LSelectionEndPosition.Char);
        end;
      mdRight:
        begin
          LEmptyBeginPosition := LSelectionStartPosition;
          LEmptyEndPosition := GetPosition(LSelectionStartPosition.Char + 1, LSelectionEndPosition.Line);

          LIndex := 0;

          while LIndex < LEmptyEndPosition.Line - LEmptyBeginPosition.Line do
          begin
            LEmptyText := ' ' + FLines.DefaultLineBreak;
            Inc(LIndex);
          end;

          LEmptyText := LEmptyText + ' ';
          Inc(LSelectionEndPosition.Char);
          SelectionStartPosition := LSelectionStartPosition;
          SelectionEndPosition := LSelectionEndPosition;
          LUndoText := SelectedText;
          AddUndoDelete(TextPosition, LSelectionStartPosition, LSelectionEndPosition, LUndoText, smColumn);
          Inc(LSelectionStartPosition.Char);
        end;
    end;

    AddUndoInsert(TextPosition, LEmptyBeginPosition, LEmptyEndPosition, '', smColumn);
    InsertBlock(LEmptyBeginPosition, LEmptyEndPosition, PChar(LEmptyText), False);

    AddUndoInsert(TextPosition, LSelectionStartPosition, LSelectionEndPosition, '', smColumn);
    InsertBlock(LSelectionStartPosition, LSelectionEndPosition, PChar(LText), False);

    SelectionStartPosition := LSelectionStartPosition;
    SelectionEndPosition := LSelectionEndPosition;
  finally
    FUndoList.EndBlock;
  end;

  if LTrimTrailingSpaces then
    FOptions := FOptions + [eoTrimTrailingSpaces];
end;

procedure TCustomTextEditor.ChainEditor(const AEditor: TCustomTextEditor);
begin
  HookEditorLines(AEditor.FLines, AEditor.UndoList, AEditor.RedoList);
  InitCodeFolding;
  FChainedEditor := AEditor;
  AEditor.FreeNotification(Self);
  UpdateScrollBars;
end;

procedure TCustomTextEditor.Clear;
begin
  FLines.Clear;
  SetHorizontalScrollPosition(0);
  CreateLineNumbersCache(True);
  UpdateScrollBars;
end;

procedure TCustomTextEditor.DeleteBookmark(ABookmark: TTextEditorMark);
begin
  if Assigned(ABookmark) then
  begin
    FBookmarkList.Remove(ABookmark);

    if Assigned(FEvents.OnAfterDeleteBookmark) then
      FEvents.OnAfterDeleteBookmark(Self, ABookmark);
  end;
end;

function TCustomTextEditor.DeleteBookmark(const ALine: Integer; const AIndex: Integer): Boolean;
var
  LIndex: Integer;
  LBookmark: TTextEditorMark;
begin
  Result := False;

  LIndex := 0;

  while LIndex < FBookmarkList.Count do
  begin
    LBookmark := FBookmarkList.Items[LIndex];

    if LBookmark.Line = ALine then
    begin
      if LBookmark.Index = AIndex then
        Result := True;

      DeleteBookmark(LBookmark);
    end
    else
      Inc(LIndex);
  end;
end;

procedure TCustomTextEditor.DeleteMark(AMark: TTextEditorMark);
begin
  if Assigned(AMark) then
  begin
    if Assigned(FEvents.OnBeforeDeleteMark) then
      FEvents.OnBeforeDeleteMark(Self, AMark);

    FMarkList.Remove(AMark);

    if Assigned(FEvents.OnAfterDeleteMark) then
      FEvents.OnAfterDeleteMark(Self);
  end;
end;

procedure TCustomTextEditor.ClearBookmarks;
begin
  while FBookmarkList.Count > 0 do
    DeleteBookmark(FBookmarkList[0]);
end;

function TCustomTextEditor.DiagnosticItem(const AIndex: Integer): TTextEditorDiagnostic;
begin
  Result := FDiagnostics[AIndex];
end;

function TCustomTextEditor.DiagnosticCount: Integer;
begin
  Result := if Assigned(FDiagnostics) then FDiagnostics.Count else 0;
end;

procedure TCustomTextEditor.ClearDiagnostics;
begin
  if FDiagnostics.Count > 0 then
  begin
    FDiagnostics.Clear;
    Invalidate;
  end;
end;

procedure TCustomTextEditor.ClearMarks;
begin
  while FMarkList.Count > 0 do
    DeleteMark(FMarkList[0]);
end;

procedure TCustomTextEditor.ClearCodeFolding(const AKeepCustomRanges: Boolean = False);
begin
  if FLines.Updating then
    Exit;

  // AKeepCustomRanges=True — 사용자 정의(IsCustom) fold 는 남기고 하이라이터 fold 만 해제.
  // 캐시 배열은 항상 비운다(해제된 fold 를 가리키는 dangling 방지) — CodeFoldingResetCaches 가 재구축.
  FCodeFoldings.AllRanges.ClearAll(AKeepCustomRanges);

  SetLength(FCodeFoldings.TreeLine, 0);
  SetLength(FCodeFoldings.RangeFromLine, 0);
  SetLength(FCodeFoldings.RangeToLine, 0);
end;

procedure TCustomTextEditor.ClearHighlightLine;
begin
  if Assigned(FHighlightLine) then
  for var LIndex := FHighlightLine.Items.Count - 1 downto 0 do
  if hlDeleteOnHighlighterLoad in FHighlightLine.Item[LIndex].Options then
    FHighlightLine.Items.Delete(LIndex);
end;

procedure TCustomTextEditor.ClearMatchingPair;
begin
  FMatchingPair.Current := trNotFound;
end;

procedure TCustomTextEditor.ClearSelection;
begin
  if GetSelectionAvailable then
    FPosition.SelectionEnd := FPosition.SelectionStart;
end;

procedure TCustomTextEditor.DeleteSelection;
begin
  if GetSelectionAvailable then
    SelectedText := '';
end;

procedure TCustomTextEditor.ClearUndo;
begin
  FUndoList.Clear;
  FRedoList.Clear;
end;

procedure TCustomTextEditor.FindAll;
begin
  if not FCaret.MultiEdit.Active then
    Exit;

  for var LIndex := 0 to FSearch.Items.Count - 1 do
    AddCaret(TextToViewPosition(PTextEditorSearchItem(FSearch.Items.Items[LIndex])^.EndTextPosition));

  FPosition.SelectionEnd := FPosition.SelectionStart;

  Invalidate;
  SetFocus;
end;

procedure TCustomTextEditor.EnsureCaretPositionInsideLines(const ATextPosition: TTextEditorTextPosition);
var
  LTextPosition: TTextEditorTextPosition;
begin
  LTextPosition := ATextPosition;

  if LTextPosition.Line > FLines.Count - 1 then
    LTextPosition.Line := FLines.Count - 1;

  TextPosition := LTextPosition;
end;

procedure TCustomTextEditor.CollapseAll(const AFromLineNumber: Integer = -1; const AToLineNumber: Integer = -1);
var
  LTextPosition: TTextEditorTextPosition;
  LFromLine, LToLine: Integer;
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
begin
  if AFromLineNumber = -1 then
  begin
    LFromLine := 1;
  end
  else
  begin
    LFromLine := AFromLineNumber;
  end;
  if AToLineNumber = -1 then
  begin
    LToLine := FLines.Count;
  end
  else
  begin
    LToLine := AToLineNumber;
  end;
  LTextPosition := TextPosition;

  ClearMatchingPair;
  FLineNumbers.ResetCache := True;

  for var LIndex := LFromLine to LToLine do
  begin
    LCodeFoldingRange := FCodeFoldings.RangeFromLine[LIndex];

    if Assigned(LCodeFoldingRange) and not LCodeFoldingRange.Collapsed and LCodeFoldingRange.Collapsable then
    begin
      LCodeFoldingRange.Collapsed := True;
      LCodeFoldingRange.SetParentCollapsedOfSubCodeFoldingRanges(True, LCodeFoldingRange.FoldRangeLevel);

      FCodeFoldings.AnyCollapsed := True;
    end;
  end;

  CheckIfAtMatchingKeywords;
  UpdateScrollBars;
  EnsureCaretPositionInsideLines(LTextPosition);
  DoFoldChanged; // SC: 비교 화면 좌우 접기 동기
end;

procedure TCustomTextEditor.CollapseAllByLevel(const AFromLevel: Integer; const AToLevel: Integer);
var
  LTextPosition: TTextEditorTextPosition;
  LFromLine, LToLine: Integer;
  LLevel: Integer;
  LRangeLevel: Integer;
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
begin
  if SelectionAvailable then
  begin
    LFromLine := SelectionStartPosition.Line;
    LToLine := SelectionEndPosition.Line;
  end
  else
  begin
    LFromLine := 1;
    LToLine := FLines.Count;
  end;

  LTextPosition := TextPosition;

  ClearMatchingPair;
  FLineNumbers.ResetCache := True;

  LLevel := -1;

  for var LIndex := LFromLine to LToLine do
  begin
    LCodeFoldingRange := FCodeFoldings.RangeFromLine[LIndex];

    if Assigned(LCodeFoldingRange) then
    begin
      if LLevel = -1 then
        LLevel := LCodeFoldingRange.FoldRangeLevel;

      LRangeLevel := LCodeFoldingRange.FoldRangeLevel - LLevel;

      if (LRangeLevel >= AFromLevel) and (LRangeLevel <= AToLevel) and not LCodeFoldingRange.Collapsed and
        LCodeFoldingRange.Collapsable then
      begin
        LCodeFoldingRange.Collapsed := True;
        LCodeFoldingRange.SetParentCollapsedOfSubCodeFoldingRanges(True, LCodeFoldingRange.FoldRangeLevel);

        FCodeFoldings.AnyCollapsed := True;
      end;
    end;
  end;

  CheckIfAtMatchingKeywords;
  UpdateScrollBars;
  EnsureCaretPositionInsideLines(LTextPosition);
  DoFoldChanged; // SC: 비교 화면 좌우 접기 동기
end;

procedure TCustomTextEditor.TrimText(const ATrimStyle: TTextEditorTrimStyle);
var
  LTextPosition: TTextEditorTextPosition;
  LBeginPosition, LEndPosition: TTextEditorTextPosition;
  LText: string;
  LSelectionAvailable: Boolean;
  LLines: TTextEditorLines;
  LTempTextPosition: TTextEditorTextPosition;
begin
  LTextPosition := TextPosition;

  LBeginPosition.Line := 0;
  LEndPosition.Line := FLines.Count - 1;

  LText := FLines.Text;
  LSelectionAvailable := GetSelectionAvailable;

  if LSelectionAvailable then
  begin
    LBeginPosition.Line := GetSelectionStartPosition.Line;
    LEndPosition := GetSelectionEndPosition;

    if LEndPosition.Char = 1 then
      Dec(LEndPosition.Line);

    LText := SelectedText;
  end;

  LBeginPosition.Char := 1;
  LEndPosition.Char := FLines.StringLength(LEndPosition.Line) + 1;

  FUndoList.BeginBlock;
  try
    if FSelection.ActiveMode = smNormal then
    begin
      if not LSelectionAvailable then
        FUndoList.AddChange(crSelection, LTextPosition, LTextPosition, LTextPosition, '', FSelection.ActiveMode);

      AddUndoDelete(LTextPosition, LBeginPosition, LEndPosition, LText, FSelection.ActiveMode);

      FLines.Trim(ATrimStyle, LBeginPosition.Line, LEndPosition.Line)
    end
    else
    begin
      if not LSelectionAvailable then
        SelectAll;

      LLines := TTextEditorLines.Create(nil);
      try
        LLines.Text := SelectedText;
        LLines.Trim(ATrimStyle, 0, LLines.Count - 1);
        SelectedText := LLines.Text;
      finally
        LLines.Free;
      end;
    end;

    LEndPosition.Char := FLines.StringLength(LEndPosition.Line) + 1;

    if FSelection.ActiveMode = smNormal then
    begin
      AddUndoInsert(LTextPosition, LBeginPosition, LEndPosition, '', FSelection.ActiveMode);

      if LSelectionAvailable then
      begin
        LTempTextPosition := GetSelectionStartPosition;

        LTempTextPosition.Char := 1;
        SelectionStartPosition := LTempTextPosition;
        SelectionEndPosition := LEndPosition;
      end;
    end;
  finally
    FUndoList.EndBlock;
  end;

  DoChange;
  Invalidate;
end;

procedure TCustomTextEditor.TrimBeginning;
begin
  while FLines.Count > 0 do
  if FLines[0].Trim.IsEmpty then
    FLines.Delete(0);
end;

procedure TCustomTextEditor.TrimEnd;
begin
  for var LIndex := FLines.Count - 1 downto 0 do
  if FLines[LIndex].Trim.IsEmpty then
    FLines.Delete(LIndex)
  else
    Break;
end;

procedure TCustomTextEditor.ExpandAll(const AFromLineNumber: Integer = -1; const AToLineNumber: Integer = -1);
var
  LFromLine, LToLine: Integer;
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
begin
  if AFromLineNumber = -1 then
  begin
    LFromLine := 0;
  end
  else
  begin
    LFromLine := AFromLineNumber;
  end;
  if AToLineNumber = -1 then
  begin
    LToLine := FLines.Count;
  end
  else
  begin
    LToLine := AToLineNumber;
  end;

  ClearMatchingPair;
  FLineNumbers.ResetCache := True;

  if Length(FCodeFoldings.RangeFromLine) > 0 then
  for var LIndex := LFromLine to LToLine do
  begin
    LCodeFoldingRange := FCodeFoldings.RangeFromLine[LIndex];

    if Assigned(LCodeFoldingRange) then
      if LCodeFoldingRange.Collapsed and LCodeFoldingRange.Collapsable then
      begin
        LCodeFoldingRange.Collapsed := False;
        LCodeFoldingRange.SetParentCollapsedOfSubCodeFoldingRanges(False, LCodeFoldingRange.FoldRangeLevel);
      end;
  end;

  FCodeFoldings.AnyCollapsed := False;

  CreateLineNumbersCache(True);

  UpdateScrollBars;
  Invalidate;
  DoFoldChanged; // SC: 비교 화면 좌우 접기 동기
end;

procedure TCustomTextEditor.ExpandAllByLevel(const AFromLevel: Integer; const AToLevel: Integer);
var
  LFromLine, LToLine: Integer;
  LLevel, LRangeLevel: Integer;
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
begin
  if SelectionAvailable then
  begin
    LFromLine := SelectionStartPosition.Line;
    LToLine := SelectionEndPosition.Line;
  end
  else
  begin
    LFromLine := 1;
    LToLine := FLines.Count;
  end;

  ClearMatchingPair;
  FLineNumbers.ResetCache := True;

  if Length(FCodeFoldings.RangeFromLine) > 0 then
  begin
    LLevel := -1;

    for var LIndex := LFromLine to LToLine do
    begin
      LCodeFoldingRange := FCodeFoldings.RangeFromLine[LIndex];

      if Assigned(LCodeFoldingRange) then
      begin
        if LLevel = -1 then
          LLevel := LCodeFoldingRange.FoldRangeLevel;

        LRangeLevel := LCodeFoldingRange.FoldRangeLevel - LLevel;

        if LCodeFoldingRange.Collapsed and LCodeFoldingRange.Collapsable and
          (LRangeLevel >= AFromLevel) and (LRangeLevel <= AToLevel) then
        begin
          LCodeFoldingRange.Collapsed := False;
          LCodeFoldingRange.SetParentCollapsedOfSubCodeFoldingRanges(False, LCodeFoldingRange.FoldRangeLevel);
        end;
      end;
    end;
  end;

  FCodeFoldings.AnyCollapsed := IsAnyFoldingCollapsed;

  CreateLineNumbersCache(True);

  UpdateScrollBars;
  Invalidate;
  DoFoldChanged; // SC: 비교 화면 좌우 접기 동기
end;

procedure TCustomTextEditor.CommandProcessor(const ACommand: TTextEditorCommand; const AChar: Char; const AData: Pointer);

  function CodeFoldingExpandLine(const ALine: Integer): Integer;
  var
    LCodeFoldingRange: TTextEditorCodeFoldingRange;
  begin
    Result := 0;

    if ALine < Length(FCodeFoldings.RangeFromLine) then
    begin
      LCodeFoldingRange := FCodeFoldings.RangeFromLine[ALine];

      if Assigned(LCodeFoldingRange) and LCodeFoldingRange.Collapsed then
      begin
        Result := LCodeFoldingRange.ToLine - LCodeFoldingRange.FromLine;

        CodeFoldingExpand(LCodeFoldingRange);
      end;
    end;
  end;

var
  LCommand: TTextEditorCommand;
  LChar: Char;
  LSelectionAvailable, LUndo: Boolean;
  LBackspaceCount, LCollapsedCount: Integer;
  LTextPosition: TTextEditorTextPosition;
  LViewPosition: TTextEditorViewPosition;
  LOldSelectionStartPosition, LOldSelectionEndPosition: TTextEditorTextPosition;
  LMultiCaretRecord: PTextEditorMultiCaretRecord;
  LLength, LRows, LPasteRows, LSpaceCount: Integer;
  LStringList: TStringList;
  LLineSelectionStart, LLineSelectionEnd: Integer;
  LLineText: string;
begin
  LCommand := ACommand;
  LChar := AChar;
  LSelectionAvailable := False;
  LBackspaceCount := 1;

  { First the program event handler gets a chance to process the command }
  DoOnProcessCommand(LCommand, LChar, AData);

  if LCommand <> TKeyCommands.None then
  begin
    { Notify hooked command handlers before the command is executed inside of the class }
    NotifyHookedCommandHandlers(False, LCommand, LChar, AData);

    if IsCodeFoldingVisible then
    begin
      FCodeFoldings.Rescan := (LCommand = TKeyCommands.Cut) or (LCommand = TKeyCommands.Paste) or (LCommand = TKeyCommands.DeleteLine) or
        GetSelectionAvailable and (LCommand = TKeyCommands.LineBreak) or
        IsKeywordAtCaretPosition and ((LCommand = TKeyCommands.Char) or (LCommand = TKeyCommands.Tab) or (LCommand = TKeyCommands.DeleteChar) or
        (LCommand = TKeyCommands.LineBreak)) or
        ((LCommand = TKeyCommands.Char) and (AChar in FHighlighter.SkipOpenKeyChars + FHighlighter.SkipCloseKeyChars));

      case LCommand of
        TKeyCommands.Backspace, TKeyCommands.DeleteChar, TKeyCommands.DeleteWord, TKeyCommands.DeleteWordForward,
        TKeyCommands.DeleteWordBackward, TKeyCommands.DeleteLine, TKeyCommands.Clear, TKeyCommands.LineBreak,
        TKeyCommands.Char, TKeyCommands.Text, TKeyCommands.ImeStr, TKeyCommands.Cut, TKeyCommands.Paste,
        TKeyCommands.BlockIndent, TKeyCommands.BlockUnindent, TKeyCommands.Tab:
          if GetSelectionAvailable then
          begin
            LOldSelectionStartPosition := GetSelectionStartPosition;
            LOldSelectionEndPosition := GetSelectionEndPosition;
            LCollapsedCount := 0;

            for var LLine := LOldSelectionStartPosition.Line to LOldSelectionEndPosition.Line do
              LCollapsedCount := CodeFoldingExpandLine(LLine + 1);

            FPosition.SelectionStart := LOldSelectionStartPosition;
            FPosition.SelectionEnd := LOldSelectionEndPosition;

            if LCollapsedCount <> 0 then
            begin
              Inc(FPosition.SelectionEnd.Line, LCollapsedCount);
              FPosition.SelectionEnd.Char := FLines[FPosition.SelectionEnd.Line].Length + 1;
            end;
          end
          else
            CodeFoldingExpandLine(FPosition.Text.Line + 1);
      end;
    end;

    if Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0) then
    begin
      LUndo := False;

      FUndoList.BeginBlock(8);
      try
        LMultiCaretRecord := FMultiEdit.Carets[0];
        LTextPosition := ViewToTextPosition(LMultiCaretRecord^.ViewPosition);

        FUndoList.AddChange(crMultiCaret, LTextPosition, LTextPosition, LTextPosition, '', smNormal);

        if FMultiEdit.SelectionAvailable then
        case LCommand of
          TKeyCommands.Tab:
            Exit;
          TKeyCommands.Copy:
            begin
              ExecuteCommand(LCommand, LChar, AData);
              Exit;
            end;
        end;

        case LCommand of
          TKeyCommands.Char, TKeyCommands.Backspace, TKeyCommands.Tab, TKeyCommands.LineBegin, TKeyCommands.LineEnd,
          TKeyCommands.Cut, TKeyCommands.Paste, TKeyCommands.Left, TKeyCommands.SelectionLeft, TKeyCommands.Right,
          TKeyCommands.SelectionRight, TKeyCommands.SelectionLineBegin, TKeyCommands.SelectionLineEnd:
            begin
              if FMultiEdit.SelectionAvailable then
              begin
                LLength := 0;
              end
              else
              begin
                LLength := 1;
              end;
              LRows := 0;

              if (LCommand = TKeyCommands.Paste) and CanPaste then
              begin
                LStringList := TStringList.Create;
                try
                  LStringList.Text := GetClipboardText;

                  if not Trim(LStringList.Text).IsEmpty then
                  begin
                    LRows := LStringList.Count - 1;
                    LLength := LStringList[LStringList.Count - 1].Length;
                  end;
                finally
                  LStringList.Free;
                end;
              end;

              LPasteRows := LRows;

              if (LCommand in [TKeyCommands.SelectionLeft, TKeyCommands.SelectionRight, TKeyCommands.SelectionLineBegin,
                TKeyCommands.SelectionLineEnd]) and not FMultiEdit.SelectionAvailable then
              begin
                FMultiEdit.SelectionAvailable := True;

                for var LIndex := 0 to FMultiEdit.Carets.Count - 1 do
                begin
                  LMultiCaretRecord := FMultiEdit.Carets[LIndex];

                  LTextPosition := ViewToTextPosition(LMultiCaretRecord^.ViewPosition);

                  LMultiCaretRecord^.SelectionStart.Char := LTextPosition.Char;
                  LMultiCaretRecord^.SelectionStart.Line := LTextPosition.Line;
                end;
              end
              else
              if LCommand in [TKeyCommands.Left, TKeyCommands.Right] then
                FMultiEdit.SelectionAvailable := False;

              for var LIndex1 := FMultiEdit.Carets.Count - 1 downto 0 do
              case LCommand of
                TKeyCommands.Char, TKeyCommands.Cut, TKeyCommands.Tab, TKeyCommands.Backspace, TKeyCommands.Paste:
                  begin
                    LMultiCaretRecord := FMultiEdit.Carets[LIndex1];

                    LViewPosition := LMultiCaretRecord^.ViewPosition;

                    ViewPosition := LViewPosition;
                    LBackspaceCount := LViewPosition.Column;

                    if LCommand = TKeyCommands.Tab then
                    begin
                      LTextPosition := ViewToTextPosition(LMultiCaretRecord^.ViewPosition);
                      LLength := GetTabText(LTextPosition).Length;
                    end;

                    ExecuteCommand(LCommand, LChar, AData);

                    Dec(LBackspaceCount, ViewPosition.Column);
                    LSelectionAvailable := FMultiEdit.SelectionAvailable;

                    if LSelectionAvailable then
                    begin
                      // SC: 주의: 같은 줄 앞쪽 캐럿이 지우고 넣은 글자만큼 뒤 캐럿을 민다 — 캐럿마다 자기 몫만 옮기면
                      //   한 줄에 선택이 둘 이상일 때 두 번째 글자부터 엉뚱한 곳에 들어갔다(o.id = o.x 의 두 o).
                      //   캐럿 목록은 (줄, 칸) 오름차순으로 정렬돼 있다.
                      var LShiftRow := -1;
                      var LShift := 0;
                      for var LIndex2 := 0 to FMultiEdit.Carets.Count - 1 do
                      begin
                        LMultiCaretRecord := FMultiEdit.Carets[LIndex2];
                        if LMultiCaretRecord^.ViewPosition.Row <> LShiftRow then
                        begin
                          LShiftRow := LMultiCaretRecord^.ViewPosition.Row;
                          LShift := 0;
                        end;

                        LLineSelectionStart := LMultiCaretRecord^.SelectionStart.Char;
                        LLineSelectionEnd := LMultiCaretRecord^.ViewPosition.Column;

                        if LLineSelectionStart > LLineSelectionEnd then
                          SwapInt(LLineSelectionStart, LLineSelectionEnd);

                        var LInserted := 0;
                        case LCommand of
                          TKeyCommands.Paste:
                            LInserted := LLength;
                          TKeyCommands.Char, TKeyCommands.Tab:
                            LInserted := 1;
                        end;

                        LMultiCaretRecord^.ViewPosition := GetViewPosition(LLineSelectionStart + LShift,
                          LMultiCaretRecord^.ViewPosition.Row);
                        Inc(LMultiCaretRecord^.ViewPosition.Column, LInserted);
                        Inc(LShift, LInserted - (LLineSelectionEnd - LLineSelectionStart));
                      end;

                      FMultiEdit.SelectionAvailable := False;
                      Break;
                    end;
                  end;
                TKeyCommands.Right, TKeyCommands.SelectionRight:
                  begin
                    LMultiCaretRecord := FMultiEdit.Carets[LIndex1];
                    Inc(LMultiCaretRecord^.ViewPosition.Column);
                  end;
                TKeyCommands.Left, TKeyCommands.SelectionLeft:
                  begin
                    LMultiCaretRecord := FMultiEdit.Carets[LIndex1];

                    if LMultiCaretRecord^.ViewPosition.Column > 1 then
                      Dec(LMultiCaretRecord^.ViewPosition.Column);
                  end;
              end;

              if FMultiEdit.Carets.Count > 0 then
              case LCommand of
                TKeyCommands.Char, TKeyCommands.Paste, TKeyCommands.Backspace, TKeyCommands.Tab, TKeyCommands.LineBegin,
                TKeyCommands.LineEnd, TKeyCommands.SelectionLineBegin, TKeyCommands.SelectionLineEnd:
                  begin
                    // SC: 주의: 같은 줄 앞쪽 캐럿이 넣거나 지운 글자만큼 더 민다(위 선택 분기와 같은 결함).
                    var LShiftRow := -1;
                    var LShift := 0;
                    for var LIndex2 := 0 to FMultiEdit.Carets.Count - 1 do
                    begin
                      LMultiCaretRecord := FMultiEdit.Carets[LIndex2];
                      if LMultiCaretRecord^.ViewPosition.Row <> LShiftRow then
                      begin
                        LShiftRow := LMultiCaretRecord^.ViewPosition.Row;
                        LShift := 0;
                      end;

                      case LCommand of
                        TKeyCommands.Char, TKeyCommands.Tab, TKeyCommands.Paste, TKeyCommands.Backspace:
                          case LCommand of
                            TKeyCommands.Char, TKeyCommands.Tab:
                              begin
                                Inc(LShift, LLength);
                                Inc(LMultiCaretRecord^.ViewPosition.Column, LShift);
                              end;
                            TKeyCommands.Backspace:
                              if not LSelectionAvailable and (LMultiCaretRecord^.ViewPosition.Column > 1) then
                              begin
                                Inc(LShift, LBackspaceCount);
                                Dec(LMultiCaretRecord^.ViewPosition.Column, LShift);
                              end;
                            TKeyCommands.Paste:
                              if LSelectionAvailable then
                              begin
                                // SC: 선택을 바꾼 붙여넣기는 위 선택 분기가 이미 자리를 잡았다.
                              end
                              else
                              if LPasteRows = 0 then
                              begin
                                // SC: 한 줄 붙여넣기 — 원본은 칸을 LLength + 1 로 덮어써 줄 머리로 보냈다.
                                Inc(LShift, LLength);
                                Inc(LMultiCaretRecord^.ViewPosition.Column, LShift);
                              end
                              else
                              begin
                                LMultiCaretRecord^.ViewPosition.Column := LLength + 1;
                                Inc(LMultiCaretRecord^.ViewPosition.Row, LRows);
                                Inc(LRows, LPasteRows);
                              end;
                          end;
                        TKeyCommands.LineBegin:
                          begin
                            LTextPosition := ViewToTextPosition(LMultiCaretRecord^.ViewPosition);

                            LLineText := FLines[LTextPosition.Line];
                            LSpaceCount := LeftSpaceCount(LLineText) + 1;

                            if LTextPosition.Char <= LSpaceCount then
                              LSpaceCount := 1;

                            LMultiCaretRecord^.ViewPosition.Column := LSpaceCount;
                          end;
                        TKeyCommands.SelectionLineBegin:
                          LMultiCaretRecord^.ViewPosition.Column := 1;
                        TKeyCommands.LineEnd, TKeyCommands.SelectionLineEnd:
                          LMultiCaretRecord^.ViewPosition.Column := FLines.ExpandedStringLengths[LMultiCaretRecord^.ViewPosition.Row - 1] + 1;
                      end;
                    end;

                    if Assigned(FEvents.OnMultiCaretChanged) then
                      FEvents.OnMultiCaretChanged(Self);
                  end;
              end;
            end;
          TKeyCommands.Undo:
            begin
              FreeMultiCarets;
              ExecuteCommand(LCommand, LChar, AData);
              LUndo := True;
            end;
        end;
      finally
        FUndoList.EndBlock;

        if LUndo then
        begin
          if FHighlighter.Loaded then
            RescanHighlighterRanges;

          // 멀티 캐럿 undo — 사용자 정의 fold 보존(편집 경로와 동일하게 깜빡임 방지)
          InitCodeFolding(True);
        end;
      end;

      ValidateMultiCarets;
      Invalidate;
    end
    else
    if LCommand < TKeyCommands.UserFirst then
      ExecuteCommand(LCommand, LChar, AData);

    { Notify hooked command handlers after the command was executed inside of the class }
    NotifyHookedCommandHandlers(True, LCommand, LChar, AData);
  end;

  DoOnCommandProcessed(LCommand, LChar, AData);

  case LCommand of
    TKeyCommands.Backspace, TKeyCommands.DeleteChar, TKeyCommands.DeleteWord, TKeyCommands.DeleteWhitespaceForward,
    TKeyCommands.DeleteWhitespaceBackward, TKeyCommands.DeleteWordForward, TKeyCommands.DeleteWordBackward,
    TKeyCommands.DeleteBeginningOfLine, TKeyCommands.DeleteEndOfLine, TKeyCommands.DeleteLine, TKeyCommands.Clear,
    TKeyCommands.LineBreak, TKeyCommands.InsertLine, TKeyCommands.Char, TKeyCommands.Text, TKeyCommands.ImeStr,
    TKeyCommands.Undo, TKeyCommands.Redo, TKeyCommands.Cut, TKeyCommands.Paste, TKeyCommands.BlockIndent,
    TKeyCommands.BlockUnindent, TKeyCommands.Tab, TKeyCommands.ShiftTab, TKeyCommands.UpperCase, TKeyCommands.LowerCase,
    TKeyCommands.AlternatingCase, TKeyCommands.SentenceCase, TKeyCommands.TitleCase, TKeyCommands.KeywordsUpperCase,
    TKeyCommands.KeywordsLowerCase, TKeyCommands.KeywordsTitleCase, TKeyCommands.UpperCaseBlock,
    TKeyCommands.LowerCaseBlock, TKeyCommands.AlternatingCaseBlock, TKeyCommands.MoveLinesUp, TKeyCommands.MoveLinesDown,
    TKeyCommands.LineComment, TKeyCommands.BlockComment:
      DoChange;
  end;
end;

function TCustomTextEditor.GetMultiCaretSelectedText: string;
var
  LLastLine, LIndex: Integer;
  LMultiCaretRecord: TTextEditorMultiCaretRecord;
  LLine, LChar: Integer;
begin
  Result := '';

  if Assigned(FMultiEdit.Carets) and FMultiEdit.SelectionAvailable and (FMultiEdit.Carets.Count > 0) then
  begin
    LLastLine := -1;
    LIndex := 0;

    while LIndex < FMultiEdit.Carets.Count do
    begin
      LMultiCaretRecord := FMultiEdit.Carets[LIndex]^;

      LLine := LMultiCaretRecord.SelectionStart.Line;
      LChar := LMultiCaretRecord.SelectionStart.Char;

      if LLastLine = -1 then
        LLastLine := LLine
      else
      if LLastLine <> LLine then
      begin
        Result := Result + sLineBreak;

        LLastLine := LLine;
      end;

      Result := Result + Copy(FLines[LLine], LChar, Abs(LChar - LMultiCaretRecord.ViewPosition.Column));

      Inc(LIndex);
    end;
  end;
end;

procedure TCustomTextEditor.CopyToClipboard(const AWithLineNumbers: Boolean = False);
var
  LText: string;
  LChangeTrim: Boolean;
  LSelectionStartPosition, LSelectionEndPosition, LOldSelectionEndPosition: TTextEditorTextPosition;
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
  LStringList: TStringList;
  LLineBreak: string;
  LLineNumber: Integer;
begin
  if FMultiEdit.SelectionAvailable then
  begin
    LText := GetMultiCaretSelectedText;

    DoCopyToClipboard(LText);
  end
  else
  if GetSelectionAvailable then
  begin
    AutoCursor;

    LChangeTrim := (FSelection.ActiveMode = smColumn) and (eoTrimTrailingSpaces in Options);
    LSelectionStartPosition := SelectionStartPosition;
    LSelectionEndPosition := SelectionEndPosition;
    try
      if LChangeTrim then
        Exclude(FOptions, eoTrimTrailingSpaces);

      LOldSelectionEndPosition := LSelectionEndPosition;

      if IsCodeFoldingVisible then
      begin
        LCodeFoldingRange := FCodeFoldings.RangeFromLine[LSelectionEndPosition.Line + 1];

        if Assigned(LCodeFoldingRange) and LCodeFoldingRange.Collapsed then
          FPosition.SelectionEnd := GetPosition(FLines[LCodeFoldingRange.ToLine - 1].Length + 1, LCodeFoldingRange.ToLine - 1);

        LSelectionEndPosition := FPosition.SelectionEnd;
      end;

      if (LSelectionStartPosition.Line = 0) and (LSelectionStartPosition.Char = 1) and
        (LSelectionEndPosition.Line = FLines.Count - 1) and
        (LSelectionEndPosition.Char = FLines[LSelectionEndPosition.Line].Length + 1) then
      begin
        LText := FLines.Text;
      end
      else
      begin
        LText := SelectedText;
      end;

      LText := StringReplace(LText, TControlCharacters.Substitute, TControlCharacters.Null, [rfReplaceAll]);

      if AWithLineNumbers then
      begin
        LStringList := TStringList.Create;
        try
          LStringList.Text := LText;
          LText := '';

          LLineBreak := FLines.DefaultLineBreak;
          LLineNumber := LSelectionStartPosition.Line + FLeftMargin.LineNumbers.StartFrom;

          for var LIndex := 0 to LStringList.Count - 1 do
          begin
            LText := LText + IntToStr(LLineNumber).PadLeft(LSelectionEndPosition.Line.ToString.Length) + ': ' +
              LStringList[LIndex];

            if (LIndex < LStringList.Count - 1) or
              (LIndex = LStringList.Count - 1) and (LSelectionEndPosition.Char = 1) then
              LText := LText + LLineBreak;

            Inc(LLineNumber);
          end;
        finally
          LStringList.Free;
        end;
      end;

      FPosition.SelectionStart := LSelectionStartPosition;
      FPosition.SelectionEnd := LOldSelectionEndPosition;
    finally
      if LChangeTrim then
        Include(FOptions, eoTrimTrailingSpaces);
    end;

    DoCopyToClipboard(LText);
  end;
end;

procedure TCustomTextEditor.CutToClipboard;
begin
  CommandProcessor(TKeyCommands.Cut, TControlCharacters.Null, nil);
end;

procedure TCustomTextEditor.DeleteLines(const ALineNumber: Integer; const ACount: Integer);
begin
  if ALineNumber + ACount - 1 < FLines.Count then
  begin
    FPosition.SelectionStart := GetPosition(1, ALineNumber - 1);
    FPosition.SelectionEnd := GetPosition(1, ALineNumber + ACount - 1);
  end
  else
  begin
    FPosition.SelectionStart := GetPosition(FLines.StringLength(ALineNumber - 2) + 1, ALineNumber - 2);
    FPosition.SelectionEnd := GetPosition(FLines.StringLength(FLines.Count - 1) + 1, FLines.Count - 1);
  end;

  BeginUpdate;
  try
    SetSelectedTextEmpty;
  finally
    EndUpdate;
  end;
end;

procedure TCustomTextEditor.DeleteWhitespace;
begin
  if ReadOnly then
    Exit;

  FUndoList.BeginBlock;
  try
    if GetSelectionAvailable then
      SelectedText := Vcl.TextEditor.Utils.DeleteWhitespace(SelectedText)
    else
    begin
      SelectAll;
      SelectedText := Vcl.TextEditor.Utils.DeleteWhitespace(Text);
    end;

    MoveCaretToBeginning;
  finally
    FUndoList.EndBlock;
    DoChange;
  end;
end;

procedure TCustomTextEditor.DragDrop(ASource: TObject; X, Y: Integer);
var
  LTextPosition, LNewCaretPosition: TTextEditorTextPosition;
  LDoDrop, LDropAfter, LDropMove: Boolean;
  LSelectionStartPosition, LSelectionEndPosition: TTextEditorTextPosition;
  LDragDropText: string;
  LLinesDeleted: Integer;
  LChangeScrollPastEndOfLine: Boolean;
begin
  if not ReadOnly and (ASource is TCustomTextEditor) and TCustomTextEditor(ASource).SelectionAvailable then
  begin
    IncPaintLock;
    try
      inherited;

      LNewCaretPosition := PixelsToTextPosition(X, Y);

      if ASource = Self then
      begin
        LDropMove := GetKeyState(vkControl) >= 0;
        LSelectionStartPosition := SelectionStartPosition;
        LSelectionEndPosition := SelectionEndPosition;
        LDropAfter := (LNewCaretPosition.Line > LSelectionEndPosition.Line) or
          ((LNewCaretPosition.Line = LSelectionEndPosition.Line) and
          ((LNewCaretPosition.Char > LSelectionEndPosition.Char) or
          (not LDropMove and (LNewCaretPosition.Char = LSelectionEndPosition.Char))));
        LDoDrop := LDropAfter or (LNewCaretPosition.Line < LSelectionStartPosition.Line) or
          ((LNewCaretPosition.Line = LSelectionStartPosition.Line) and
          ((LNewCaretPosition.Char < LSelectionStartPosition.Char) or
          (not LDropMove and (LNewCaretPosition.Char = LSelectionStartPosition.Char))));
      end
      else
      begin
        LDropMove := GetKeyState(vkShift) < 0;
        LDoDrop := True;
        LDropAfter := False;
      end;

      if LDoDrop then
      begin
        FUndoList.BeginBlock;
        try
          LTextPosition := TextPosition;

          FUndoList.AddChange(crCaret, LSelectionStartPosition, LSelectionStartPosition, LSelectionEndPosition, '',
            FSelection.ActiveMode);

          LDragDropText := TCustomTextEditor(ASource).SelectedText;

          if LDropMove then
          begin
            LLinesDeleted := LSelectionEndPosition.Line - LSelectionStartPosition.Line;

            if ASource = Self then
              SetSelectedTextEmpty
            else
            if ASource is TCustomTextEditor then
              TCustomTextEditor(ASource).SetSelectedTextEmpty;

            // [SC] 원본 be0ee0f — 칸을 당기는 것은 선택 끝 줄에 놓을 때뿐이다(다른 줄이면 그대로).
            // 여러 줄 선택이면 끝 줄이 시작 줄에 합쳐지므로 「끝 칸 - 시작 칸」만큼 당긴다.
            if LDropAfter then
            begin
              if LNewCaretPosition.Line = LSelectionEndPosition.Line then
                LNewCaretPosition.Char := LNewCaretPosition.Char - (LSelectionEndPosition.Char - LSelectionStartPosition.Char);

              LNewCaretPosition.Line := LNewCaretPosition.Line - LLinesDeleted;
            end;
          end;

          // [SC] 원본 be0ee0f — 줄 끝 너머에 놓으면 아래에서 soPastEndOfLine 을 잠시 켜는 탓에 공백이 채워진다.
          if not (soPastEndOfLine in FScroll.Options) and (LNewCaretPosition.Line < FLines.Count) then
            LNewCaretPosition.Char := Min(LNewCaretPosition.Char, FLines[LNewCaretPosition.Line].Length + 1);

          LChangeScrollPastEndOfLine := not (soPastEndOfLine in FScroll.Options);
          try
            if LChangeScrollPastEndOfLine then
              FScroll.SetOption(soPastEndOfLine, True);

            TextPosition := LNewCaretPosition;

            DoInsertText(LDragDropText);

            FPosition.SelectionStart := LNewCaretPosition;

            if LSelectionStartPosition.Line = LSelectionEndPosition.Line then
            begin
              FPosition.SelectionEnd.Char :=
                LNewCaretPosition.Char + LSelectionEndPosition.Char - LSelectionStartPosition.Char;
            end
            else
            begin
              FPosition.SelectionEnd.Char := LSelectionEndPosition.Char;
            end;

            FPosition.SelectionEnd.Line := LNewCaretPosition.Line + LSelectionEndPosition.Line - LSelectionStartPosition.Line;
          finally
            if LChangeScrollPastEndOfLine then
              FScroll.SetOption(soPastEndOfLine, False);
          end;
        finally
          FUndoList.EndBlock;
        end;
      end;
    finally
      DecPaintLock;
      Exclude(FState.Flags, sfDragging);
    end;
  end
  else
    inherited;
end;

procedure TCustomTextEditor.EndUndoBlock;
begin
  FUndoList.EndBlock;
end;

procedure TCustomTextEditor.EndUpdate;
begin
  FLines.EndUpdate;

  DecPaintLock;

  if not FLines.Updating and not FUndoList.InsideUndoBlock then
  begin
    if FSyncEdit.Visible then
      DoSyncEdit;

    { the lines the update changed, not the whole text (TTextEditorLines.NoteDirty): the scan itself goes on
      past them for as long as the state at a line's end changes }
    if FHighlighter.Loaded and not FSimpleMode then
    begin
      var LFirstDirty, LLastDirty: Integer;
      if FLines.TakeDirty(LFirstDirty, LLastDirty) then
      begin
        var LLastScan := LFirstDirty;
        repeat
          LLastScan := ScanHighlighterRangesFrom(LLastScan);
          Inc(LLastScan);
        until (LLastScan > LLastDirty) or (LLastScan >= FLines.Count);
      end;
    end;

    // 사용자 정의 fold 보존 — BeginUpdate 의 ClearCodeFolding(True) 와 짝(깜빡임 방지)
    InitCodeFolding(True);
    RestoreCollapsedBackup;

    EnsureCursorPositionVisible;
    ScanMatchingPair;
    SearchAll;

    DoChange;

    Invalidate;
  end
  else
  if not FLines.Updating and FWordWrap.Active then
  begin
    // SC: 줄 바꿈 — 실행 취소 블록이 열린 채 끝나는 업데이트(DeleteWhitespace 등)는 위 재구축을 건너뛴다. 그 사이
    //   FLines[] 대입은 Updating 이라 LinesPutted 도 빠졌으므로 표가 낡은 채 남는다 — 줄 수가 같으면 RewrapLines 의
    //   검사도 통과해 낡은 구간을 그린다. 지금 다시 짓고, 못 지으면(로딩 중 등) ResetCache 가 남아 다음에 짓는다.
    FLineNumbers.ResetCache := True;
    CreateLineNumbersCache;
    // SC: 줄 바꿈 — 위 DecPaintLock 의 막대 갱신·다시 그리기는 재구축 전 행 수로 했다. 새 행 수로 다시 맞춘다.
    UpdateScrollBars;
    Invalidate;
  end;

end;

procedure TCustomTextEditor.EnsureCursorPositionVisible(const AForceToMiddle: Boolean = False; const AEvenIfVisible: Boolean = False);
var
  LPoint: TPoint;
  LLeftMarginWidth, LCaretRow: Integer;
begin
  if (FScrollHelper.PageWidth <= 0) or not HandleAllocated then
    Exit;

  IncPaintLock;
  try
    LPoint := ViewPositionToPixels(ViewPosition);
    LLeftMarginWidth := GetLeftMarginWidth;
    LCaretRow := FViewPosition.Row;

    FScrollHelper.PageWidth := GetScrollPageWidth;

    // SC: 픽셀 스크롤 — 행 개수가 아니라 캐럿 줄의 픽셀 [윗변, 아랫변] 으로 판정한다.
    //   뷰 존이 캐럿 위에 끼면 행 개수로는 「보인다」고 오판해 캐럿이 창 아래로 잘렸다.
    var LLayout := RowLayout;
    var LCaretTop := LLayout.RowTextTop(LCaretRow - 1);
    // [SC] 가변 행 높이 — 큰 행은 그 높이 전체가 보여야 한다.
    var LCaretHeight := GetLineHeight;
    if LLayout.HasRowHeights then
    begin
      LCaretHeight := LLayout.RowHeight(LCaretRow - 1);
    end;

    var LCaretBottom := LCaretTop + LCaretHeight;
    var LViewH := GetTextAreaHeight;
    var LVisible := (LCaretTop >= FScrollY) and (LCaretBottom <= FScrollY + LViewH);

    if AForceToMiddle then
    begin
      if not LVisible or AEvenIfVisible then
      begin
        ScrollY := LCaretTop - (LViewH - LCaretHeight) div 2;
      end;
    end
    else
    if LCaretTop < FScrollY then
    begin
      // 위로 옮길 때는 그 줄 위에 붙은 뷰 존까지 보이게 한다
      ScrollY := LLayout.RowTop(LCaretRow - 1);
    end
    else
    if LCaretBottom > FScrollY + LViewH then
    begin
      ScrollY := LCaretBottom - LViewH;
    end;

    if (LPoint.X < LLeftMarginWidth) or (LPoint.X >= LLeftMarginWidth + FScrollHelper.PageWidth) then
      SetHorizontalScrollPosition(LPoint.X + FScrollHelper.HorizontalPosition - FLeftMarginWidth - FScrollHelper.PageWidth shr 1)
    else
    if LPoint.X = LLeftMarginWidth then
      SetHorizontalScrollPosition(0)
    else
      SetHorizontalScrollPosition(FScrollHelper.HorizontalPosition);
  finally
    DecPaintLock;
  end;
end;

procedure TCustomTextEditor.ExecuteCommand(const ACommand: TTextEditorCommand; const AChar: Char; const AData: Pointer);
begin
  FState.ExecutingSelectionCommand := ACommand in [TKeyCommands.Selection..TKeyCommands.SelectAll];

  case ACommand of
    TKeyCommands.Left, TKeyCommands.SelectionLeft:
      if not FSyncEdit.Visible or FSyncEdit.Visible and (TextPosition.Char > FSyncEdit.EditBeginPosition.Char) then
        MoveCaretHorizontally(-1, ACommand = TKeyCommands.SelectionLeft);
    TKeyCommands.Right, TKeyCommands.SelectionRight:
      if not FSyncEdit.Visible or FSyncEdit.Visible and (TextPosition.Char < FSyncEdit.EditEndPosition.Char) then
        MoveCaretHorizontally(1, ACommand = TKeyCommands.SelectionRight);
    TKeyCommands.PageLeft, TKeyCommands.SelectionPageLeft:
      DoPageLeftOrRight(ACommand);
    TKeyCommands.LineBegin, TKeyCommands.SelectionLineBegin:
      DoHomeKey(ACommand = TKeyCommands.SelectionLineBegin);
    TKeyCommands.LineEnd, TKeyCommands.SelectionLineEnd:
      DoEndKey(ACommand = TKeyCommands.SelectionLineEnd);
    TKeyCommands.Up, TKeyCommands.SelectionUp:
      MoveCaretVertically(-1, ACommand = TKeyCommands.SelectionUp);
    TKeyCommands.Down, TKeyCommands.SelectionDown:
      MoveCaretVertically(1, ACommand = TKeyCommands.SelectionDown);
    TKeyCommands.PageUp, TKeyCommands.SelectionPageUp, TKeyCommands.PageDown, TKeyCommands.SelectionPageDown:
      DoPageUpOrDown(ACommand);
    TKeyCommands.PageTop, TKeyCommands.SelectionPageTop, TKeyCommands.PageBottom, TKeyCommands.SelectionPageBottom:
      DoPageTopOrBottom(ACommand);
    TKeyCommands.EditorTop, TKeyCommands.SelectionEditorTop:
      DoEditorTop(ACommand);
    TKeyCommands.EditorBottom, TKeyCommands.SelectionEditorBottom:
      DoEditorBottom(ACommand);
    TKeyCommands.GoToXY, TKeyCommands.SelectionGoToXY:
      if Assigned(AData) then
        MoveCaretAndSelection(TextPosition, TTextEditorTextPosition(AData^), ACommand = TKeyCommands.SelectionGoToXY);
    TKeyCommands.ToggleBookmark:
      DoToggleBookmark;
    TKeyCommands.GoToMatchingPair:
      GoToMatchingPair;
    TKeyCommands.GoToNextBookmark:
      GoToNextBookmark;
    TKeyCommands.GoToPreviousBookmark:
      GoToPreviousBookmark;
    TKeyCommands.GoToBookmark1 .. TKeyCommands.GoToBookmark9:
      if FLeftMargin.Bookmarks.ShortCuts then
        GoToBookmark(ACommand - TKeyCommands.GoToBookmark1);
    TKeyCommands.SetBookmark1 .. TKeyCommands.SetBookmark9:
      if FLeftMargin.Bookmarks.ShortCuts then
        DoSetBookmark(ACommand, AData);
    TKeyCommands.WordLeft, TKeyCommands.SelectionWordLeft:
      DoWordLeft(ACommand);
    TKeyCommands.WordRight, TKeyCommands.SelectionWordRight:
      DoWordRight(ACommand);
    TKeyCommands.SelectionWord:
      SetSelectedWord;
    TKeyCommands.SelectAll:
      SelectAll;
    TKeyCommands.Backspace:
      if not ReadOnly then
        DoBackspace;
    TKeyCommands.DeleteChar:
      if not ReadOnly then
        DeleteChar;
    TKeyCommands.DeleteWord, TKeyCommands.DeleteWhitespaceBackward, TKeyCommands.DeleteWhitespaceForward,
    TKeyCommands.DeleteWordBackward, TKeyCommands.DeleteWordForward, TKeyCommands.DeleteBeginningOfLine,
    TKeyCommands.DeleteEndOfLine:
      if not ReadOnly then
        DeleteText(ACommand);
    TKeyCommands.DeleteLine:
      if not ReadOnly and (FLines.Count > 0) then
        DeleteLine;
    TKeyCommands.MoveLinesUp:
      MoveLinesUp;
    TKeyCommands.MoveLinesDown:
      MoveLinesDown;
    TKeyCommands.SearchNext:
      FindNext;
    TKeyCommands.SearchPrevious:
      FindPrevious;
    TKeyCommands.Clear:
      if not ReadOnly then
        Clear;
    TKeyCommands.InsertLine:
      if not ReadOnly then
        InsertLine;
    TKeyCommands.LineBreak:
      if not ReadOnly then
        DoLineBreak;
    TKeyCommands.Tab:
      if not ReadOnly then
        DoTabKey;
    TKeyCommands.ShiftTab:
      if not ReadOnly then
        DoShiftTabKey;
    TKeyCommands.Char:
      if not ReadOnly and (AChar >= TCharacters.Space) and (AChar <> TCharacters.CtrlBackspace) then
        DoChar(AChar);
    TKeyCommands.UpperCase, TKeyCommands.LowerCase, TKeyCommands.AlternatingCase, TKeyCommands.SentenceCase,
    TKeyCommands.TitleCase, TKeyCommands.UpperCaseBlock, TKeyCommands.LowerCaseBlock, TKeyCommands.AlternatingCaseBlock,
    TKeyCommands.KeywordsUpperCase, TKeyCommands.KeywordsLowerCase, TKeyCommands.KeywordsTitleCase:
      if not ReadOnly then
        DoToggleSelectedCase(ACommand);
    TKeyCommands.Undo:
      if not ReadOnly then
        DoUndo;
    TKeyCommands.Redo:
      if not ReadOnly then
        DoRedo;
    TKeyCommands.Cut:
      DoCutToClipboard;
    TKeyCommands.Copy:
      CopyToClipboard;
    TKeyCommands.Paste:
      DoPasteFromClipboard;
    TKeyCommands.ScrollUp, TKeyCommands.ScrollDown:
      DoScroll(ACommand);
    TKeyCommands.ScrollLeft:
      begin
        SetHorizontalScrollPosition(FScrollHelper.HorizontalPosition - 1);
        Update;
      end;
    TKeyCommands.ScrollRight:
      begin
        SetHorizontalScrollPosition(FScrollHelper.HorizontalPosition + 1);
        Update;
      end;
    TKeyCommands.InsertMode:
      OvertypeMode := omInsert;
    TKeyCommands.OverwriteMode:
      OvertypeMode := omOverwrite;
    TKeyCommands.ToggleMode:
      if FOvertypeMode = omInsert then
      begin
        OvertypeMode := omOverwrite;
      end
      else
      begin
        OvertypeMode := omInsert;
      end;
    TKeyCommands.BlockIndent:
      if not ReadOnly then
        DoBlockIndent;
    TKeyCommands.BlockUnindent:
      if not ReadOnly then
        DoBlockUnindent;
    TKeyCommands.BlockComment:
      if not ReadOnly then
        DoBlockComment;
    TKeyCommands.LineComment:
      if not ReadOnly then
        DoLineComment;
    TKeyCommands.ImeStr:
      if not ReadOnly then
        DoImeStr(AData);
    TKeyCommands.FoldingCollapseLine:
      FoldingCollapseLine;
    TKeyCommands.FoldingExpandLine:
      FoldingExpandLine;
    TKeyCommands.FoldingGoToNext:
      FoldingGoToNext;
    TKeyCommands.FoldingGoToPrevious:
      FoldingGoToPrevious;
  end;

  Invalidate;
end;

procedure TCustomTextEditor.FoldingCollapseLine;
var
  LFoldRange: TTextEditorCodeFoldingRange;
begin
  if not IsCodeFoldingVisible then
    Exit;

  if FLines.Count > 0 then
  begin
    LFoldRange := CodeFoldingCollapsableFoldRangeForLine(TextPosition.Line + 1);

    if Assigned(LFoldRange) then
    begin
      if not LFoldRange.Collapsed then
        CodeFoldingCollapse(LFoldRange);

      Invalidate;
    end;
  end;
end;

procedure TCustomTextEditor.FoldingExpandLine;
var
  LFoldRange: TTextEditorCodeFoldingRange;
begin
  if not IsCodeFoldingVisible then
    Exit;

  if FLines.Count > 0 then
  begin
    LFoldRange := CodeFoldingCollapsableFoldRangeForLine(TextPosition.Line + 1);

    if Assigned(LFoldRange) then
    begin
      if LFoldRange.Collapsed then
        CodeFoldingExpand(LFoldRange);

      Invalidate;
    end;
  end;
end;

procedure TCustomTextEditor.FoldingGoToNext;
var
  LTextPosition: TTextEditorTextPosition;
begin
  if not IsCodeFoldingVisible then
    Exit;

  LTextPosition := TextPosition;

  LTextPosition.Line := LTextPosition.Line + 1;

  while (LTextPosition.Line < FLines.Count) and Assigned(FCodeFoldings.RangeFromLine) and
    not Assigned(FCodeFoldings.RangeFromLine[LTextPosition.Line + 1]) do
    LTextPosition.Line := LTextPosition.Line + 1;

  TextPosition := LTextPosition;

  Invalidate;
end;

procedure TCustomTextEditor.FoldingGoToPrevious;
var
  LTextPosition: TTextEditorTextPosition;
begin
  if not IsCodeFoldingVisible then
    Exit;

  LTextPosition := TextPosition;

  LTextPosition.Line := LTextPosition.Line - 1;

  while (LTextPosition.Line < FLines.Count) and Assigned(FCodeFoldings.RangeFromLine) and
    not Assigned(FCodeFoldings.RangeFromLine[LTextPosition.Line + 1]) do
    LTextPosition.Line := LTextPosition.Line - 1;

  TextPosition := LTextPosition;

  Invalidate;
end;

procedure TCustomTextEditor.ExportToHTML(const AFilename: string; const ACharSet: string = ''; const AEncoding: System.SysUtils.TEncoding = nil);
var
  LFileStream: TFileStream;
begin
  LFileStream := TFileStream.Create(AFilename, fmCreate);
  try
    ExportToHTML(LFileStream, ACharSet, AEncoding);
  finally
    LFileStream.Free;
  end;
end;

procedure TCustomTextEditor.ExportToHTML(const AStream: TStream; const ACharSet: string = ''; const AEncoding: System.SysUtils.TEncoding = nil);
begin
  with TTextEditorExportHTML.Create(Self, FFonts.Text, ACharSet) do
  try
    SaveToStream(AStream, AEncoding);
  finally
    Free;
  end;
end;

function TCustomTextEditor.TextToHTML(const AClipboardFormat: Boolean = False): string;
begin
  with TTextEditorExportHTML.Create(Self, FFonts.Text, '') do
  try
    Result := AsText(AClipboardFormat);
  finally
    Free;
  end;
end;

procedure TCustomTextEditor.GoToBookmark(const AIndex: Integer);
var
  LTextPosition: TTextEditorTextPosition;
  LBookmark: TTextEditorMark;
begin
  LBookmark := FBookmarkList.Find(AIndex);

  if Assigned(LBookmark) then
  begin
    LTextPosition := GetPosition(LBookmark.Char, LBookmark.Line);

    GoToLineAndSetPosition(LTextPosition.Line, LTextPosition.Char);

    FPosition.SelectionStart := TextPosition;
    FPosition.SelectionEnd := FPosition.SelectionStart;

    Invalidate;
  end;
end;

procedure TCustomTextEditor.GoToLine(const ALine: Integer);
var
  LTextPosition: TTextEditorTextPosition;
begin
  LTextPosition := GetPosition(1, ALine - 1);

  SetTextPosition(LTextPosition);

  FPosition.SelectionStart := LTextPosition;
  FPosition.SelectionEnd := FPosition.SelectionStart;

  Invalidate;
end;

procedure TCustomTextEditor.GoToLineAndSetPosition(const ALine: Integer; const AChar: Integer = 1; const AResultPosition: TTextEditorResultPosition = rpMiddle);
var
  LTextPosition: TTextEditorTextPosition;
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
  LViewPosition: TTextEditorViewPosition;
begin
  if IsCodeFoldingVisible then
  begin
    for var LIndex := 0 to FCodeFoldings.AllRanges.AllCount - 1 do
    begin
      LCodeFoldingRange := FCodeFoldings.AllRanges[LIndex];

      if LCodeFoldingRange.FromLine > ALine then
        Break
      else
      if LCodeFoldingRange.Collapsed and (LCodeFoldingRange.FromLine <= ALine) then
        CodeFoldingExpand(LCodeFoldingRange);
    end;
  end;

  LTextPosition := GetPosition(AChar, ALine);

  SetTextPosition(LTextPosition);

  LViewPosition := TextToViewPosition(LTextPosition);

  if FLineNumbers.VisibleCount = 0 then
  begin
    FLineNumbers.VisibleCount := ClientHeight div GetLineHeight;

    if IsRulerVisible then
      Dec(FLineNumbers.VisibleCount);
  end;

  case AResultPosition of
    rpTop:
      TopLine := LViewPosition.Row;
    rpMiddle:
      TopLine := Max(LViewPosition.Row - FLineNumbers.VisibleCount shr 1 + 1, 1);
    rpBottom:
      TopLine := Max(LViewPosition.Row - FLineNumbers.VisibleCount + 1, 1);
  end;

  FPosition.SelectionStart := LTextPosition;
  FPosition.SelectionEnd := FPosition.SelectionStart;

  Invalidate;
end;

procedure TCustomTextEditor.HookEditorLines(const ALines: TTextEditorLines; const AUndo, ARedo: TTextEditorUndoList);
var
  LOldWrap: Boolean;
begin
  Assert(not Assigned(FChainedEditor));
  Assert(FLines = FOriginal.Lines);

  LOldWrap := FWordWrap.Active;

  UpdateWordWrap(False);

  if Assigned(FChainedEditor) then
    RemoveChainedEditor
  else
  if FLines <> FOriginal.Lines then
    UnhookEditorLines;

  FEvents.OnChainLinesCleared := ALines.OnCleared;
  ALines.OnCleared := ChainLinesCleared;

  FEvents.OnChainLinesDeleted := ALines.OnDeleted;
  ALines.OnDeleted := ChainLinesDeleted;

  FEvents.OnChainLinesInserted := ALines.OnInserted;
  ALines.OnInserted := ChainLinesInserted;

  FEvents.OnChainLinesPutted := ALines.OnPutted;
  ALines.OnPutted := ChainLinesPutted;

  FEvents.OnChainLinesChanging := ALines.OnChanging;
  ALines.OnChanging := ChainLinesChanging;

  FEvents.OnChainLinesChanged := ALines.OnChange;
  ALines.OnChange := ChainLinesChanged;

  FEvents.OnChainUndoAdded := AUndo.OnAddedUndo;
  AUndo.OnAddedUndo := ChainUndoRedoAdded;

  FEvents.OnChainRedoAdded := ARedo.OnAddedUndo;
  ARedo.OnAddedUndo := ChainUndoRedoAdded;

  FLines := ALines;
  FUndoList := AUndo;
  FRedoList := ARedo;

  UpdateWordWrap(LOldWrap);

  LinesHookChanged;
end;

procedure TCustomTextEditor.InsertLine(const ALineNumber: Integer; const AValue: string);
var
  LLineNumber: Integer;
  LTextPosition, LTextEndPosition: TTextEditorTextPosition;
begin
  BeginUpdate;
  try
    LLineNumber := ALineNumber;

    if LLineNumber > FLines.Count + 1 then
      LLineNumber := FLines.Count + 1;

    FUndoList.BeginBlock;
    try
      FUndoList.AddChange(crCaret, TextPosition, SelectionStartPosition, SelectionEndPosition, '', smNormal);

      LTextPosition := GetPosition(1, LLineNumber - 1);

      FLines.Insert(LTextPosition.Line, AValue);

      if LLineNumber < FLines.Count then
        LTextEndPosition := GetPosition(1, LTextPosition.Line + 1)
      else
      begin
        LTextEndPosition := GetPosition(AValue.Length + 1, LTextPosition.Line);
        LTextPosition := GetPosition(FLines.StringLength(LTextPosition.Line - 1) + 1, LTextPosition.Line - 1);
      end;

      AddUndoInsert(LTextPosition, LTextPosition, LTextEndPosition, '', smNormal);
    finally
      FUndoList.EndBlock;
    end;
  finally
    RescanHighlighterRanges;
    EndUpdate;
  end;
end;

procedure TCustomTextEditor.DoSnippetExecute(const ASnippetBody, AKeyword: string; var AHandled: Boolean);
begin
  AHandled := False;

  if Assigned(FEvents.OnSnippetExecute) then
  begin
    FEvents.OnSnippetExecute(Self, ASnippetBody, AKeyword, AHandled);
  end;
end;

procedure TCustomTextEditor.InsertSnippet(const AItem: TTextEditorCompletionProposalSnippetItem; const ATextPosition: TTextEditorTextPosition);
var
  LCharCount: Integer;

  function GetBeginChar(const ARow: Integer): Integer;
  begin
    if ARow = 1 then
    begin
      Result := SelectionStartPosition.Char;
    end
    else
    begin
      Result := LCharCount + 1;
    end;
  end;

var
  LStringList: TStringList;
  LText, LLineText: string;
  LPLineText: PChar;
  LIndex: Integer;
  LSpaces: string;
  LBeginChar: Integer;
  LSnippetPosition, LSnippetSelectionStartPosition, LSnippetSelectionEndPosition: TTextEditorTextPosition;
  LScrollPastEndOfLine: Boolean;
begin
  BeginUpdate;
  BeginUndoBlock;
  try
    WordAtTextPosition(ATextPosition, True);

    if not SelectionAvailable then
      GetCharAtTextPosition(ATextPosition, True);

    LStringList := TStringList.Create;
    try
      LStringList.TrailingLineBreak := False;

      LText := AItem.Snippet.Text;

      LText := StringReplace(LText, TSnippetReplaceTags.CurrentWord, WordAtCursor, [rfReplaceAll]);
      LText := StringReplace(LText, TSnippetReplaceTags.SelectedText, SelectedText, [rfReplaceAll]);
      LText := StringReplace(LText, TSnippetReplaceTags.Text, Text, [rfReplaceAll]);

      LStringList.Text := LText;

      LLineText := FLines[ATextPosition.Line];
      LCharCount := 0;

      LPLineText := PChar(LLineText);
      LIndex := 0;

      while LIndex < SelectionStartPosition.Char do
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

        Inc(LIndex);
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

      if AItem.Position.Active then
      begin
        LBeginChar := GetBeginChar(AItem.Position.Row);
        LSnippetPosition := GetPosition(LBeginChar + AItem.Position.Column - 1, SelectionStartPosition.Line +
          AItem.Position.Row - 1);
      end;

      if AItem.Selection.Active then
      begin
        LBeginChar := GetBeginChar(AItem.Selection.FromRow);
        LSnippetSelectionStartPosition := GetPosition(LBeginChar + AItem.Selection.FromColumn - 1,
          SelectionStartPosition.Line + AItem.Selection.FromRow - 1);
        LBeginChar := GetBeginChar(AItem.Selection.ToRow);
        LSnippetSelectionEndPosition := GetPosition(LBeginChar + AItem.Selection.ToColumn - 1,
          SelectionStartPosition.Line + AItem.Selection.ToRow - 1);
      end;

      SelectedText := LStringList.Text;

      SetFocus;

      LScrollPastEndOfLine := not (soPastEndOfLine in FScroll.Options);

      if LScrollPastEndOfLine then
        FScroll.SetOption(soPastEndOfLine, True);

      EnsureCursorPositionVisible;

      if AItem.Position.Active then
        TextPosition := LSnippetPosition
      else
      if AItem.Selection.Active then
        TextPosition := LSnippetSelectionEndPosition
      else
        TextPosition := SelectionEndPosition;

      if AItem.Selection.Active then
      begin
        SelectionStartPosition := LSnippetSelectionStartPosition;
        SelectionEndPosition := LSnippetSelectionEndPosition;
      end
      else
      begin
        SelectionStartPosition := TextPosition;
        SelectionEndPosition := SelectionStartPosition;
      end;

      if LScrollPastEndOfLine then
        FScroll.SetOption(soPastEndOfLine, False);
    finally
      LStringList.Free;
    end;
  finally
    EndUndoBlock;
    EndUpdate;
  end;
end;

procedure TCustomTextEditor.InsertBlock(const ABlockBeginPosition, ABlockEndPosition: TTextEditorTextPosition; const AChangeStr: PChar; const AAddToUndoList: Boolean);
var
  LSelectionMode: TTextEditorSelectionMode;
begin
  LSelectionMode := FSelection.ActiveMode;

  SetTextPositionAndSelection(ABlockBeginPosition, ABlockBeginPosition, ABlockEndPosition);
  FSelection.ActiveMode := smColumn;
  DoSelectedText(smColumn, AChangeStr, AAddToUndoList, TextPosition);
  FSelection.ActiveMode := LSelectionMode;
end;

procedure TCustomTextEditor.LeftMarginChanged(ASender: TObject); //FI:O804 Method parameter is declared but never used
begin
  if not (csLoading in ComponentState) and not FHighlighter.Loading then
    DoLeftMarginAutoSize;
end;

procedure TCustomTextEditor.LoadFromFile(const AFilename: string; const AEncoding: System.SysUtils.TEncoding = nil);
var
  LFileStream: TFileStream;
begin
  LFileStream := TFileStream.Create(AFilename, fmOpenRead or fmShareDenyNone);
  try
    LoadFromStream(LFileStream, AEncoding);
  finally
    LFileStream.Free;
  end;
end;

procedure TCustomTextEditor.LoadFromStream(const AStream: TStream; const AEncoding: System.SysUtils.TEncoding = nil);
var
  LWordWrapEnabled: Boolean;
begin
  ResetCharacterCount;
  try
    FFile.Loaded := False;

    LWordWrapEnabled := FWordWrap.Active;

    FWordWrap.Active := False;

    if Assigned(Parent) then
    begin
      ClearMatchingPair;
      ClearCodeFolding;
      ClearBookmarks;
    end;

    FLines.BufferSize := FFile.MaxReadBufferSize;
    FLines.ShowProgress := AStream.Size > FFile.MinShowProgressSize;

    if FLines.ShowProgress then
    begin
      FLines.ProgressPosition := 0;
      FLines.ProgressType := ptLoading;
      FLines.ProgressStep := AStream.Size div 100;

      if Assigned(FEvents.OnShowProgressDialog) then
        FEvents.OnShowProgressDialog(Self);
    end;

    FLines.TrailingLineBreak := eoTrailingLineBreak in FOptions;

    if FPartialLoad.Enabled then
      FLines.LoadPartFromStream(AStream, FPartialLoad.From, FPartialLoad.Rows, AEncoding)
    else
      FLines.LoadFromStream(AStream, AEncoding);

    if FLines.LoadingCancelled then
      Exit;

    if Assigned(FEvents.OnAfterLoadFromStream) then
      FEvents.OnAfterLoadFromStream(Self, AStream, AEncoding);

    if Assigned(FLines.OnInserted) then
      FLines.OnInserted(Self, 0, FLines.Count);

    if Assigned(FLines.OnChange) then
      FLines.OnChange(Self);

    if FLines.Count = 0 then
      FLines.Add(EmptyStr);

    if not Assigned(Parent) then
      Exit;

    InitCodeFolding;

    if LWordWrapEnabled and not FLines.ShowProgress and not FSimpleMode then
      FWordWrap.Active := LWordWrapEnabled;

    SizeOrFontChanged;

    if Assigned(FHighlighter.BeforePrepare) then
      FHighlighter.SetOption(hoExecuteBeforePrepare, True);

    FFile.Loaded := True;
  finally
    if FLines.ShowProgress and Assigned(FEvents.OnHideProgressDialog) then
      FEvents.OnHideProgressDialog(Self);

    FLines.ShowProgress := False;
    UpdateScrollBars;
  end;
end;

procedure TCustomTextEditor.LockUndo;
begin
  FUndoList.Lock;
  FRedoList.Lock;
end;

procedure TCustomTextEditor.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);

  if AOperation = opRemove then
  begin
    if AComponent = FChainedEditor then
      RemoveChainedEditor;

    { 주의: <b>북마크 이미지 리스트 해제 처리를 지웠다</b>(2026-09-11) — <c>Bookmarks.Images</c> 를
      쓰는 곳이 없어졌기 때문이다. 거터의 북마크는 <c>DrawShortcutText</c> 으로 그린다. }
  end;
end;

procedure TCustomTextEditor.PasteFromClipboard;
begin
  CommandProcessor(TKeyCommands.Paste, TControlCharacters.Null, nil);
end;

procedure TCustomTextEditor.DoRedo;

  procedure RemoveGroupBreak;
  var
    LRedoItem: TTextEditorUndoItem;
  begin
    if FRedoList.LastChangeReason = crGroupBreak then
    begin
      LRedoItem := FRedoList.PopItem;
      try
        FUndoList.AddGroupBreak;
      finally
        LRedoItem.Free;
      end;
    end;
  end;

var
  LChangeTrim, LPasteAction, LKeepGoing: Boolean;
  LLastChangeBlockNumber: Integer;
  LLastChangeReason: TTextEditorChangeReason;
  LLastChangeString: string;
  LRedoItem: TTextEditorUndoItem;
begin
  if ReadOnly then
    Exit;

  BeginUpdate;

  LChangeTrim := eoTrimTrailingSpaces in Options;

  if LChangeTrim then
    Exclude(FOptions, eoTrimTrailingSpaces);

  try
    LLastChangeBlockNumber := FRedoList.LastChangeBlockNumber;
    LLastChangeReason := FRedoList.LastChangeReason;
    LLastChangeString := FRedoList.LastChangeString;
    LPasteAction := LLastChangeReason = crPaste;
    LRedoItem := FRedoList.PeekItem;

    if Assigned(LRedoItem) then
    begin
      AutoCursor;

      repeat
        RedoItem;
        LRedoItem := FRedoList.PeekItem;
        LKeepGoing := False;

        if Assigned(LRedoItem) then
        begin
          if uoGroupUndo in FUndo.Options then
            LKeepGoing := LPasteAction and (FRedoList.LastChangeString = LLastChangeString) or
              (LLastChangeReason = LRedoItem.ChangeReason) and (LRedoItem.ChangeBlockNumber = LLastChangeBlockNumber) or
              (LRedoItem.ChangeBlockNumber <> 0) and (LRedoItem.ChangeBlockNumber = LLastChangeBlockNumber);

          LLastChangeReason := LRedoItem.ChangeReason;
          LPasteAction := LLastChangeReason = crPaste;
        end;
      until not LKeepGoing;

      RemoveGroupBreak;
    end;
  finally
    if LChangeTrim then
      Include(FOptions, eoTrimTrailingSpaces);

    EndUpdate;
  end;
end;

procedure TCustomTextEditor.RegisterCommandHandler(const AHookedCommandEvent: TTextEditorHookedCommandEvent;
  const AHandlerData: Pointer);
begin
  if not Assigned(AHookedCommandEvent) then
    Exit;

  if not Assigned(FHookedCommandHandlers) then
    FHookedCommandHandlers := TObjectList.Create;

  if FindHookedCommandEvent(AHookedCommandEvent) = -1 then
    FHookedCommandHandlers.Add(TTextEditorHookedCommandHandler.Create(AHookedCommandEvent, AHandlerData));
end;

procedure TCustomTextEditor.RemoveChainedEditor;
begin
  if Assigned(FChainedEditor) then
    RemoveFreeNotification(FChainedEditor);

  FChainedEditor := nil;

  UnhookEditorLines;
end;

procedure TCustomTextEditor.RemoveKeyDownHandler(AHandler: TKeyEvent);
begin
  FKeyboardHandler.RemoveKeyDownHandler(AHandler);
end;

procedure TCustomTextEditor.RemoveKeyPressHandler(AHandler: TTextEditorKeyPressWEvent);
begin
  FKeyboardHandler.RemoveKeyPressHandler(AHandler);
end;

procedure TCustomTextEditor.RemoveKeyUpHandler(AHandler: TKeyEvent);
begin
  FKeyboardHandler.RemoveKeyUpHandler(AHandler);
end;

procedure TCustomTextEditor.RemoveMouseCursorHandler(AHandler: TTextEditorMouseCursorEvent);
begin
  FKeyboardHandler.RemoveMouseCursorHandler(AHandler);
end;

procedure TCustomTextEditor.RemoveMouseDownHandler(AHandler: TMouseEvent);
begin
  FKeyboardHandler.RemoveMouseDownHandler(AHandler);
end;

procedure TCustomTextEditor.RemoveMouseUpHandler(AHandler: TMouseEvent);
begin
  FKeyboardHandler.RemoveMouseUpHandler(AHandler);
end;

procedure TCustomTextEditor.ReplaceLine(const ALineNumber: Integer; const AValue: string; const AFlags: TTextEditorStringFlags);
var
  LTextPosition: TTextEditorTextPosition;
  LLineBreak: string;
begin
  BeginUpdate;
  try
    LTextPosition := GetPosition(1, ALineNumber - 1);
    LLineBreak := '';

    if sfEmptyLine in AFlags then
      LLineBreak := FLines.DefaultLineBreak;

    AddUndoPaste(LTextPosition, GetPosition(1, ALineNumber - 1), GetPosition(AValue.Length + 1, ALineNumber - 1),
      FLines.Strings[ALineNumber - 1] + LLineBreak, FSelection.ActiveMode);

    FLines.Strings[ALineNumber - 1] := AValue;

    if sfEmptyLine in AFlags then
      FLines.IncludeFlag(ALineNumber - 1, sfEmptyLine)
    else
      FLines.ExcludeFlag(ALineNumber - 1, sfEmptyLine);
  finally
    EndUpdate;
  end;
end;

procedure TCustomTextEditor.RescanCodeFoldingRanges;
var
  LLengthCodeFoldingRangeFromLine, LLengthCodeFoldingRangeToLine: Integer;
  LCodeFoldingRange: TTextEditorCodeFoldingRange;
begin
  if not IsCodeFoldingVisible then
    Exit;

  FCodeFoldings.Rescan := False;

  LLengthCodeFoldingRangeFromLine := Length(FCodeFoldings.RangeFromLine);
  LLengthCodeFoldingRangeToLine := Length(FCodeFoldings.RangeToLine);

  { Delete all expanded folds }
  for var LIndex := FCodeFoldings.AllRanges.AllCount - 1 downto 0 do
  begin
    LCodeFoldingRange := FCodeFoldings.AllRanges[LIndex];

    if Assigned(LCodeFoldingRange) then
    begin
      // 사용자 정의(IsCustom) fold 는 하이라이터 rescan 대상이 아니다 — 보존(깜빡임 방지).
      // 수명은 언어 계층(ClearD2DFoldRanges/AddD2DFoldRange)이 관리한다.
      if not LCodeFoldingRange.IsCustom and not LCodeFoldingRange.Collapsed and not LCodeFoldingRange.ParentCollapsed then
      begin
        if (LCodeFoldingRange.FromLine > 0) and (LCodeFoldingRange.FromLine <= LLengthCodeFoldingRangeFromLine) then
          FCodeFoldings.RangeFromLine[LCodeFoldingRange.FromLine] := nil;

        if (LCodeFoldingRange.ToLine > 0) and (LCodeFoldingRange.ToLine <= LLengthCodeFoldingRangeToLine) then
          FCodeFoldings.RangeToLine[LCodeFoldingRange.ToLine] := nil;

        FreeAndNil(LCodeFoldingRange);
        FCodeFoldings.AllRanges.List.Delete(LIndex);
      end;
    end;
  end;

  ScanCodeFoldingRanges;
  CodeFoldingResetCaches;

  Invalidate;
end;

procedure TCustomTextEditor.ResetCharacterCount;
begin
  FCharacterCount.Calculate := True;
  FCharacterCount.Value := 0;
end;

function TCustomTextEditor.SaveToFile(const AFilename: string; const AEncoding: System.SysUtils.TEncoding = nil): Boolean;
var
  LCancel: Boolean;
  LEncoding: System.SysUtils.TEncoding;
  LMemoryStream: TMemoryStream;
  LBytes: TBytes;
begin
  Result := False;

  LCancel := False;
  LEncoding := AEncoding;

  if Assigned(FEvents.OnBeforeSaveToFile) then
    FEvents.OnBeforeSaveToFile(Self, AFilename, LEncoding, LCancel);

  if LCancel then
    Exit;

  { 원자적 저장 — 메모리에 완성한 뒤 임시파일→원본 교체(MoveFileEx)로 바꾼다.
    예전처럼 원본을 fmCreate 로 바로 열면 저장 도중 크래시·정전 시 사용자 파일이
    잘린 채 남는다. }
  LMemoryStream := TMemoryStream.Create;
  try
    SaveToStream(LMemoryStream, LEncoding);

    SetLength(LBytes, LMemoryStream.Size);
    if LMemoryStream.Size > 0 then
      Move(LMemoryStream.Memory^, LBytes[0], LMemoryStream.Size);

    TAtomicFile.WriteAllBytes(AFilename, LBytes);
  finally
    LMemoryStream.Free;
  end;

  Result := True;
end;

procedure TCustomTextEditor.SaveToStream(const AStream: TStream; const AEncoding: System.SysUtils.TEncoding = nil;
  const AChangeModified: Boolean = True);
begin
  AutoCursor;

  FLines.TrailingLineBreak := eoTrailingLineBreak in FOptions;
  FLines.TrimTrailingSpaces := eoTrimTrailingSpaces in FOptions;
  FLines.SaveToStream(AStream, AEncoding);

  if AChangeModified then
  begin
    SetModified(False);

    UndoList.Changed := False;

    if not (uoUndoAfterSave in FUndo.Options) then
      UndoList.Clear;

    FFile.Saved := True;
  end;
end;

procedure TCustomTextEditor.SelectAll;
var
  LOldCaretPosition, LLastTextPosition: TTextEditorTextPosition;
begin
  LOldCaretPosition := TextPosition;
  LLastTextPosition := GetPosition(1, Max(FLines.Count - 1, 0));

  if LLastTextPosition.Line >= 0 then
  begin
    // 주의: IfThen 으로 줄이지 않는다 — 조건이 FLines[...] 인덱싱의 가드다.
    if FSelection.Mode = smNormal then
    begin
      Inc(LLastTextPosition.Char, FLines[LLastTextPosition.Line].Length);
    end
    else
    begin
      Inc(LLastTextPosition.Char, FLines.GetLengthOfLongestLine);
    end;
  end;

  SetTextPositionAndSelection(LOldCaretPosition, GetBOFPosition, LLastTextPosition);
  FreeMultiCarets;
  TextPosition := LLastTextPosition;

  Invalidate;
end;

function CompareBookmarkLines(AItem1, AItem2: Pointer): Integer;
begin
  Result := TTextEditorMark(AItem1).Line - TTextEditorMark(AItem2).Line;
end;

procedure TCustomTextEditor.SetBookmark(const AIndex: Integer; const ATextPosition: TTextEditorTextPosition; const AImageIndex: Integer = -1);
var
  LBookmark: TTextEditorMark;
begin
  if (ATextPosition.Line >= 0) and (ATextPosition.Line <= Max(0, FLines.Count - 1)) then
  begin
    LBookmark := FBookmarkList.Find(AIndex);

    if Assigned(LBookmark) then
      DeleteBookmark(LBookmark);

    LBookmark := TTextEditorMark.Create(Self);

    with LBookmark do
    begin
      Line := ATextPosition.Line;
      Char := ATextPosition.Char;
      if AImageIndex = -1 then
      begin
        ImageIndex := Min(AIndex, 9);
      end
      else
      begin
        ImageIndex := AImageIndex;
      end;
      Index := AIndex;
      Visible := True;
    end;

    FBookmarkList.Add(LBookmark);
    FBookmarkList.Sort(CompareBookmarkLines);

    if Assigned(FEvents.OnAfterBookmarkPlaced) then
      FEvents.OnAfterBookmarkPlaced(Self, AIndex, AImageIndex, ATextPosition);

    BookmarkAnimStart(ATextPosition.Line);  // 추가 펄스 시작(거터 글리프 노티)
  end;
end;

procedure SetClipboardBuffer(const AFormat: UINT; var ABuffer; const ASize: NativeInt);
var
  LData: THandle;
  LDataPtr: Pointer;
begin
  LData := GlobalAlloc(GMEM_MOVEABLE or GMEM_DDESHARE, ASize);
  try
    LDataPtr := GlobalLock(LData);
    try
      Move(ABuffer, LDataPtr^, ASize);

      if SetClipboardData(AFormat, LData) = 0 then
        raise EOutOfResources.CreateRes(@STextEditorOutOfResources);
    finally
      GlobalUnlock(LData);
    end;
  except
    GlobalFree(LData);
    raise;
  end;
end;

procedure TCustomTextEditor.SetClipboardText(const AText: string; const AHTML: string);
var
  LText: string;
  LLength: Integer;
  LHTML: UTF8String;
begin
  if AText.IsEmpty then
    Exit;

  try
    if OpenClipboard then
    try
      Clipboard.Clear;

      LText := StringReplace(AText, TControlCharacters.Null, '', [rfReplaceAll]);
      LLength := LText.Length;

      { Set ANSI text only on Win9X, WinNT automatically creates ANSI from Unicode }
      if Win32Platform <> VER_PLATFORM_WIN32_NT then
        SetClipboardBuffer(CF_TEXT, PAnsiChar(AnsiString(LText))^, LLength + 1);

      { Set unicode text, this also works on Win9X, even if the clipboard-viewer
        can't show it, Word 2000+ can paste it including the unicode only characters }
      SetClipboardBuffer(CF_UNICODETEXT, PChar(LText)^, (LLength + 1) * SizeOf(Char));

      if not AHTML.IsEmpty then
      begin
        LHTML := FormatForClipboard(AHTML) + #0;

        SetClipboardBuffer(GetHTMLClipboardFormat, PAnsiChar(LHTML)^, Length(LHTML));
      end;
    finally
      Clipboard.Close;
    end;
  except
    on E: Exception do
      raise;
  end;
end;

procedure TCustomTextEditor.SetTextPositionAndSelection(const ATextPosition, ABlockBeginPosition, ABlockEndPosition: TTextEditorTextPosition);
var
  LOldSelectionMode: TTextEditorSelectionMode;
begin
  LOldSelectionMode := FSelection.ActiveMode;

  IncPaintLock;
  try
    TextPosition := ATextPosition;

    SetSelectionStartPosition(ABlockBeginPosition);
    SetSelectionEndPosition(ABlockEndPosition);
  finally
    FSelection.ActiveMode := LOldSelectionMode;
    DecPaintLock;
  end;
end;

procedure TCustomTextEditor.SetFocus;
begin
  if CanFocus then
  begin
    { the keyboard focus belongs to the window the editor is in: its own Handle is a message-only window (it has no
      window of its own), and focusing that took the focus off the IDE's window and gave it back - the window
      blinked inactive at every jump (Ctrl+Shift+Up held down) }
    var LWindow := WindowControl;

    if Assigned(LWindow) and (Winapi.Windows.GetFocus <> LWindow.Handle) then
      Winapi.Windows.SetFocus(LWindow.Handle);

    inherited;
  end;
end;

procedure TCustomTextEditor.SetMark(const AIndex: Integer; const ATextPosition: TTextEditorTextPosition;
  const AImageIndex: Integer; const AColor: TColor = TColors.SysNone);
var
  LMark: TTextEditorMark;
begin
  if (ATextPosition.Line >= 0) and (ATextPosition.Line <= Max(0, FLines.Count - 1)) then
  begin
    LMark := FMarkList.Find(AIndex);

    if Assigned(LMark) then
      DeleteMark(LMark);

    LMark := TTextEditorMark.Create(Self);

    with LMark do
    begin
      Line := ATextPosition.Line;
      Char := ATextPosition.Char;
      Background := AColor;
      ImageIndex := AImageIndex;
      Index := AIndex;
      Visible := True;
    end;

    if Assigned(FEvents.OnBeforeMarkPlaced) then
      FEvents.OnBeforeMarkPlaced(Self, LMark);

    FMarkList.Add(LMark);
    FMarkList.Sort(CompareBookmarkLines);

    if Assigned(FEvents.OnAfterMarkPlaced) then
      FEvents.OnAfterMarkPlaced(Self);
  end;
end;

procedure TCustomTextEditor.SetOption(const AOption: TTextEditorOption; const AEnabled: Boolean);
begin
  if AEnabled then
    Include(FOptions, AOption)
  else
    Exclude(FOptions, AOption);
end;

procedure TCustomTextEditor.Sort(const AOptions: TTextEditorSortOptions);
var
  LTextPosition: TTextEditorTextPosition;
  LBeginPosition, LEndPosition, LTempTextPosition: TTextEditorTextPosition;
  LText: string;
  LSelectionAvailable: Boolean;
  LLines: TTextEditorLines;
begin
  BeginUpdate;
  try
    LTextPosition := TextPosition;

    FLines.SortOptions := AOptions;

    if soRandom in AOptions then
      Randomize;

    LBeginPosition.Line := 0;
    LEndPosition.Line := FLines.Count - 1;

    LText := FLines.Text;
    LSelectionAvailable := GetSelectionAvailable;

    if LSelectionAvailable then
    begin
      LBeginPosition.Line := GetSelectionStartPosition.Line;
      LEndPosition := GetSelectionEndPosition;

      if LEndPosition.Char = 1 then
        Dec(LEndPosition.Line);

      LText := SelectedText;
    end;

    LBeginPosition.Char := 1;
    LEndPosition.Char := FLines.StringLength(LEndPosition.Line) + 1;

    FUndoList.BeginBlock;
    try
      if FSelection.ActiveMode = smNormal then
      begin
        if not LSelectionAvailable then
          FUndoList.AddChange(crSelection, LTextPosition, LTextPosition, LTextPosition, '', FSelection.ActiveMode);

        AddUndoDelete(LTextPosition, LBeginPosition, LEndPosition, LText, FSelection.ActiveMode);

        FLines.Sort(LBeginPosition.Line, LEndPosition.Line)
      end
      else
      begin
        if not LSelectionAvailable then
          SelectAll;

        LLines := TTextEditorLines.Create(nil);
        try
          LLines.SortOptions := AOptions;
          LLines.Text := SelectedText;
          LLines.Sort(0, LLines.Count - 1);
          SelectedText := LLines.Text;
        finally
          LLines.Free;
        end;
      end;

      LEndPosition.Char := FLines.StringLength(LEndPosition.Line) + 1;

      if FSelection.ActiveMode = smNormal then
      begin
        AddUndoInsert(LTextPosition, LBeginPosition, LEndPosition, '', FSelection.ActiveMode);

        if LSelectionAvailable then
        begin
          LTempTextPosition := GetSelectionStartPosition;

          LTempTextPosition.Char := 1;
          SelectionStartPosition := LTempTextPosition;
          SelectionEndPosition := LEndPosition;
        end;
      end;
    finally
      FUndoList.EndBlock;
    end;

    FLines.SetLineStates(LBeginPosition.Line, LEndPosition.Line, lsModified);
  finally
    EndUpdate;
  end;
end;

procedure TCustomTextEditor.DeleteComments;
var
  LTextPosition, LBeginPosition, LEndPosition: TTextEditorTextPosition;
  LText, LWord: string;
  LTokenType, LPreviousTokenType: TTextEditorRangeType;
begin
  LTextPosition := TextPosition;
  LBeginPosition := GetPosition(1, 0);

  LEndPosition.Line := FLines.Count - 1;
  LEndPosition.Char := FLines.StringLength(LEndPosition.Line) + 1;

  BeginUpdate;
  try
    FUndoList.BeginBlock;
    try
      FUndoList.AddChange(crCaret, LTextPosition, LTextPosition, LTextPosition, '', FSelection.ActiveMode);

      LText := '';

      for var LLine := LBeginPosition.Line to LEndPosition.Line do
      begin
        if LLine = 0 then
          FHighlighter.ResetRange
        else
          FHighlighter.SetRange(FLines.Ranges[LLine - 1]);

        FHighlighter.SetLine(FLines.TextLines[LLine]);

        LPreviousTokenType := ttUnspecified;

        while not FHighlighter.EndOfLine do
        begin
          FHighlighter.GetToken(LWord);

          LTokenType := FHighlighter.TokenType;

          if not (LTokenType in [ttBlockComment, ttLineComment]) and not (LPreviousTokenType in [ttBlockComment, ttLineComment]) then
            LText := LText + LWord;

          FHighlighter.Next;

          LPreviousTokenType := LTokenType;
        end;

        LText := LText + FLines.DefaultLineBreak;
      end;

      SelectAll;
      SelectedText := LText;
      SelectAll;

      LEndPosition.Char := FLines.StringLength(LEndPosition.Line) + 1;
      LEndPosition.Line := FLines.Count - 1;

      AddUndoInsert(LTextPosition, LBeginPosition, LEndPosition, '', FSelection.ActiveMode);

      MoveCaretToBeginning;
    finally
      FUndoList.EndBlock;
    end;

    DoChange;
  finally
    EndUpdate;
  end;
end;

procedure TCustomTextEditor.DeleteEmptyLines;
var
  LTextPosition: TTextEditorTextPosition;
begin
  if ReadOnly then
    Exit;

  BeginUpdate;
  try
    FUndoList.BeginBlock;
    try
      LTextPosition := TextPosition;

      FUndoList.AddChange(crCaret, LTextPosition, LTextPosition, LTextPosition, '', smNormal);

      LTextPosition.Char := 1;

      for var LIndex := FLines.Count - 1 downto 0 do
      if FLines[LIndex].Trim.IsEmpty then
      begin
        FLines.Delete(LIndex);
        LTextPosition.Line := LIndex;

        FUndoList.AddChange(crDelete, LTextPosition, LTextPosition, LTextPosition, FLines.GetLineBreak(LIndex), smNormal);
      end;
    finally
      FUndoList.EndBlock;
    end;
  finally
    EndUpdate;
  end;
end;

procedure TCustomTextEditor.ToggleBookmark(const AIndex: Integer = -1);
var
  LTextPosition: TTextEditorTextPosition;
begin
  if AIndex = -1 then
    DoToggleBookmark
  else
  begin
    LTextPosition := TextPosition;

    if not DeleteBookmark(LTextPosition.Line, AIndex) then
      SetBookmark(AIndex, LTextPosition);
  end;
end;

procedure TCustomTextEditor.UnhookEditorLines;
var
  LOldWrap: Boolean;
begin
  Assert(not Assigned(FChainedEditor));

  if FLines = FOriginal.Lines then
    Exit;

  LOldWrap := FWordWrap.Active;

  if not (csDestroying in ComponentState) then
    UpdateWordWrap(False);

  // [SC] 주의: 나보다 뒤에 묶인 편집기가 있으면 알림 자리는 그쪽 것이다. 자리에 내 보관본을 되돌리면 그 편집기의
  //   처리기가 사슬에서 떨어져 나가 다시는 알림을 못 받는다 — 그쪽이 보관한 「앞 처리기」(=나)를 내 보관본으로 바꾼다.
  var LSuccessor := FindChainSuccessor;
  if Assigned(LSuccessor) then
  begin
    LSuccessor.FEvents.OnChainLinesCleared := FEvents.OnChainLinesCleared;
    LSuccessor.FEvents.OnChainLinesDeleted := FEvents.OnChainLinesDeleted;
    LSuccessor.FEvents.OnChainLinesInserted := FEvents.OnChainLinesInserted;
    LSuccessor.FEvents.OnChainLinesPutted := FEvents.OnChainLinesPutted;
    LSuccessor.FEvents.OnChainLinesChanging := FEvents.OnChainLinesChanging;
    LSuccessor.FEvents.OnChainLinesChanged := FEvents.OnChainLinesChanged;
    LSuccessor.FEvents.OnChainUndoAdded := FEvents.OnChainUndoAdded;
    LSuccessor.FEvents.OnChainRedoAdded := FEvents.OnChainRedoAdded;
  end
  else
  begin
    FLines.OnCleared := FEvents.OnChainLinesCleared;
    FLines.OnDeleted := FEvents.OnChainLinesDeleted;
    FLines.OnInserted := FEvents.OnChainLinesInserted;
    FLines.OnPutted := FEvents.OnChainLinesPutted;
    FLines.OnChanging := FEvents.OnChainLinesChanging;
    FLines.OnChange := FEvents.OnChainLinesChanged;

    FUndoList.OnAddedUndo := FEvents.OnChainUndoAdded;
    FRedoList.OnAddedUndo := FEvents.OnChainRedoAdded;
  end;

  FEvents.OnChainLinesCleared := nil;
  FEvents.OnChainLinesDeleted := nil;
  FEvents.OnChainLinesInserted := nil;
  FEvents.OnChainLinesPutted := nil;
  FEvents.OnChainLinesChanging := nil;
  FEvents.OnChainLinesChanged := nil;
  FEvents.OnChainUndoAdded := nil;
  FEvents.OnChainRedoAdded := nil;

  FLines := FOriginal.Lines;
  FUndoList := FOriginal.UndoList;
  FRedoList := FOriginal.RedoList;

  UpdateWordWrap(LOldWrap);

  LinesHookChanged;
end;

procedure TCustomTextEditor.ToggleSelectedCase(const ACase: TTextEditorCase = cNone);
var
  LSelectionStart, LSelectionEnd: TTextEditorTextPosition;
  LCommand: TTextEditorCommand;
begin
  BeginUpdate;
  try
    if AnsiUpperCase(SelectedText) <> AnsiUpperCase(FToggleCase.Text) then
    begin
      FToggleCase.Cycle := cUpper;
      FToggleCase.Text := SelectedText;
    end;

    if ACase <> cNone then
      FToggleCase.Cycle := ACase;

    LSelectionStart := SelectionStartPosition;
    LSelectionEnd := SelectionEndPosition;
    LCommand := TKeyCommands.None;

    case FToggleCase.Cycle of
      cUpper:
        if FSelection.ActiveMode = smColumn then
        begin
          LCommand := TKeyCommands.UpperCaseBlock;
        end
        else
        begin
          LCommand := TKeyCommands.UpperCase;
        end;
      cLower:
        if FSelection.ActiveMode = smColumn then
        begin
          LCommand := TKeyCommands.LowerCaseBlock;
        end
        else
        begin
          LCommand := TKeyCommands.LowerCase;
        end;
      cAlternating:
        if FSelection.ActiveMode = smColumn then
        begin
          LCommand := TKeyCommands.AlternatingCaseBlock;
        end
        else
        begin
          LCommand := TKeyCommands.AlternatingCase;
        end;
      cSentence:
        LCommand := TKeyCommands.SentenceCase;
      cTitle:
        LCommand := TKeyCommands.TitleCase;
      cKeywordsUpper:
        LCommand := TKeyCommands.KeywordsUpperCase;
      cKeywordsLower:
        LCommand := TKeyCommands.KeywordsLowerCase;
      cKeywordsTitle:
        LCommand := TKeyCommands.KeywordsTitleCase;
    end;

    if FToggleCase.Cycle <> cOriginal then
      CommandProcessor(LCommand, TControlCharacters.Null, nil);

    SelectionStartPosition := LSelectionStart;
    SelectionEndPosition := LSelectionEnd;

    Inc(FToggleCase.Cycle);

    if FToggleCase.Cycle > cOriginal then
      FToggleCase.Cycle := cUpper;
  finally
    EndUpdate;
  end;
end;

procedure TCustomTextEditor.UnlockUndo;
begin
  FUndoList.Unlock;
  FRedoList.Unlock;
end;

procedure TCustomTextEditor.UnregisterCommandHandler(AHookedCommandEvent: TTextEditorHookedCommandEvent);
var
  LIndex: Integer;
begin
  if not Assigned(AHookedCommandEvent) then
    Exit;

  LIndex := FindHookedCommandEvent(AHookedCommandEvent);

  if LIndex > -1 then
    FHookedCommandHandlers.Delete(LIndex);
end;

procedure TCustomTextEditor.UpdateCaret;
var
  LViewPosition: TTextEditorViewPosition;
  LCaretStyle: TTextEditorCaretStyle;
  LCaretPoint: TPoint;
  LRect: TRect;
  LLine, LOffset: Integer;
begin
  if Assigned(FMultiEdit.Carets) and (FMultiEdit.Carets.Count > 0) then
    HideCaret
  else
  if (PaintLock <> 0) or not (Focused or FCaretHelper.ShowAlways) then
    Include(FState.Flags, sfCaretChanged)
  else
  begin
    Exclude(FState.Flags, sfCaretChanged);

    // SC: 줄 바꿈 — 뷰 위치의 행이 곧 캐럿을 그릴 행이다(경계에서 어느 행인지는 FCaretAtRowEnd 로 이미 골랐다).
    //   행 끝 열을 다음 행으로 넘기던 보정은 End 로 간 「행 끝 쪽」 캐럿을 다음 행으로 끌어내려 지웠다.
    //   편집으로 표가 바뀌면 ResyncWrapCaret 이 뷰 위치를 다시 구한다 — 미뤄 둔 재구축은 읽기 전에 끝낸다.
    PrepareWrapRows;
    LViewPosition := ViewPosition;

    // [SC] 가변 행 높이 — 시스템 캐럿은 만들 때 높이가 정해진다. 높이가 다른 행으로 옮겼으면 다시 만든다
    //   (ResetCaret 이 높이를 적고 다시 여기로 온다 — 두 번째에는 같으므로 돌지 않는다).
    if (Length(FLineScales) > 0) and (ComponentState * [csDesigning, csDestroying] = []) and
      (CaretRowHeight <> FCaretRowHeight) then
    begin
      ResetCaret;

      Exit;
    end;

    if FOvertypeMode = omInsert then
    begin
      LCaretStyle := FCaret.Styles.Insert;
    end
    else
    begin
      LCaretStyle := FCaret.Styles.Overwrite;
    end;
    LCaretPoint := ViewPositionToPixels(LViewPosition);

    LCaretPoint.X := LCaretPoint.X + FCaretHelper.Offset.X;

    if LCaretStyle in [csHorizontalLine, csThinHorizontalLine, csHalfBlock, csBlock] then
      LCaretPoint.X := LCaretPoint.X + 1;

    LCaretPoint.Y := LCaretPoint.Y + FCaretHelper.Offset.Y;
    // SC: 픽셀 스크롤 — view zone 높이는 ViewPositionToPixels 가 이미 반영한다. 손 보정 삭제.

    LRect := ClientRect;

    DeflateMinimapAndSearchMapRect(LRect);

    Inc(LRect.Left, FLeftMargin.GetWidth);

    if not FSimpleMode then
      Inc(LRect.Left, FCodeFolding.GetWidth);

    SetCaretPos(LCaretPoint.X, LCaretPoint.Y);

    if LRect.Contains(LCaretPoint) then
      ShowCaret
    else
      HideCaret;

    { 주의: 여기는 <b>ImmGetContext 를 부르고 풀지 않고</b> 있었다 — 캐럿이 움직일 때마다
      부르는 자리라 입력 컨텍스트가 계속 샜다. 같은 파일의 다른 자리(GetImeCompositionString·
      CompleteImeComposition 등)는 전부 try..finally 로 풀고 있어 여기만 빠진 것이다.
      겸사겸사 후보창 위치도 함께 잡는다 — 조합창만 잡으면 일본어·중국어에서 후보 목록이
      입력 지점을 덮는다(Vcl.Ime.pas 의 주의: 참조). }
    ImeSetCompositionPos(Handle, LCaretPoint, CaretRowHeight, LRect);

    if (FLast.ViewPosition.Row = LViewPosition.Row) and (FLast.ViewPosition.Column = LViewPosition.Column) then
      Exit;

    if Assigned(FEvents.OnCaretChanged) then
    begin
      LLine := FPosition.Text.Line + FLeftMargin.LineNumbers.StartFrom;
      LOffset := 0;

      if lnoCompareMode in FLeftMargin.LineNumbers.Options then
        LOffset := FCompareLineNumberOffsetCache[LLine];

      FEvents.OnCaretChanged(Self, FPosition.Text.Char, LLine, LOffset);
    end;
    DoCaretMoved; // 자식이 캐럿 이동 후처리(현재 문장 하이라이트 등)

    FLast.ViewPosition := LViewPosition;
  end;
end;

procedure TCustomTextEditor.WndProc(var AMessage: TMessage);
const
  ALT_KEY_DOWN = $20000000;
{$IFDEF ALPHASKINS}
var
  LPaintStruct: TPaintStruct;
{$ENDIF}
begin
  { Prevent Alt-Backspace from beeping }
  if (AMessage.Msg = WM_SYSCHAR) and (AMessage.wParam = vkBack) and (AMessage.LParam and ALT_KEY_DOWN <> 0) then
    AMessage.Msg := 0;

{$IFDEF ALPHASKINS}
  if AMessage.Msg = SM_ALPHACMD then
  case AMessage.WParamHi of
    AC_CTRLHANDLED:
      begin
        AMessage.Result := 1;
        Exit;
      end;
    AC_SETNEWSKIN:
      if ACUInt(AMessage.LParam) = ACUInt(SkinData.SkinManager) then
      begin
        CommonMessage(AMessage, FSkinData);
        Exit;
      end;
    AC_REMOVESKIN:
      if ACUInt(AMessage.LParam) = ACUInt(SkinData.SkinManager) then
      begin
        if Assigned(FScrollHelper.Wnd) then
        begin
          FreeAndNil(FScrollHelper.Wnd);
          RecreateWnd;
        end;

        Exit;
      end;
    AC_REFRESH:
      if RefreshNeeded(SkinData, AMessage) then
      begin
        RefreshEditScrolls(SkinData, FScrollHelper.Wnd);
        CommonMessage(AMessage, FSkinData);

        if HandleAllocated and Visible then
          RedrawWindow(Handle, nil, 0, RDWA_REPAINT);

        Exit;
      end;
    AC_GETDEFSECTION:
      begin
        AMessage.Result := 1;
        Exit;
      end;
    AC_GETDEFINDEX:
      begin
        if Assigned(FSkinData.SkinManager) then
          AMessage.Result := FSkinData.SkinManager.SkinCommonInfo.Sections[ssEdit] + 1;

        Exit;
      end;
    AC_SETGLASSMODE:
      begin
        CommonMessage(AMessage, FSkinData);
        Exit;
      end;
  end;

  if not ControlIsReady(Self) or not Assigned(FSkinData) or not FSkinData.Skinned then
    inherited
  else
  begin
    case AMessage.Msg of
      WM_ERASEBKGND:
        if (SkinData.SkinIndex >= 0) and InUpdating(FSkinData) then
          Exit;
      WM_PAINT:
        begin
          if InUpdating(FSkinData) then
          begin
            BeginPaint(Handle, LPaintStruct);
            EndPaint(Handle, LPaintStruct);
          end
          else
            inherited;

          Exit;
        end;
    end;

    if CommonWndProc(AMessage, FSkinData) then
      Exit;
{$ENDIF}

    inherited;

{$IFDEF ALPHASKINS}
    case AMessage.Msg of
      CM_SHOWINGCHANGED:
        begin
          RefreshEditScrolls(SkinData, FScrollHelper.Wnd);

          if Assigned(FScrollHelper.Wnd) then
            SetWindowPos(Handle, 0, 0, 0, 0, 0, SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
        end;
      CM_VISIBLECHANGED, CM_ENABLEDCHANGED, WM_SETFONT:
        FSkinData.Invalidate;
    end;
  end;

  if Assigned(FBoundLabel) then
    FBoundLabel.HandleOwnerMsg(AMessage, Self);
{$ENDIF}

  case AMessage.Msg of
    WM_IME_NOTIFY:
      if Assigned(FCompletionProposalPopupWindow) then
        SetCompletionProposalPopupWindowLocation;
    WM_KILLFOCUS, WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_VSCROLL, WM_HSCROLL:
      FreeCompletionProposalPopupWindow;

    WM_SIZE:
      Invalidate;
  end;
end;

procedure TCustomTextEditor.Zoom(const APercentage: Integer);
var
  LPixelsPerInch, LMultiplier: Integer;
  LSavedRulerHeight, LSavedRulerPPI: Integer;
  LSavedMinimapHeight, LSavedMinimapPPI: Integer;
begin
  FZoom.Percentage := APercentage;

  IncPaintLock;
  FZoom.InProgress := True; // Zoom 동안 켜져 ChangeObjectScale 에서 미니맵·룰러 등을 제외할 수 있게 함

  // 룰러·미니맵 폰트는 줌 대상이 아니므로 스냅샷 → 복원(FFonts.ChangeScale 이 모든 폰트를 스케일하므로 사후 원복)
  LSavedRulerHeight := FFonts.Ruler.Height;
  LSavedRulerPPI := FFonts.Ruler.PixelsPerInch;
  LSavedMinimapHeight := FFonts.Minimap.Height;
  LSavedMinimapPPI := FFonts.Minimap.PixelsPerInch;
  try
    LPixelsPerInch := {$IFDEF ALPHASKINS}GetPPI(SkinData){$ELSE}CurrentPPI{$ENDIF};   // 주의: 주 모니터가 아니라 이 컨트롤의 배율

    if FZoom.Divider = 0 then
      FZoom.Divider := LPixelsPerInch;

    LMultiplier := Round((FZoom.Percentage / 100) * LPixelsPerInch);

    FZoom.Return := True;
    ChangeObjectScale(LPixelsPerInch, FZoom.Divider, True);
    FZoom.Return := False;

    ChangeObjectScale(LMultiplier, LPixelsPerInch, True);

    FZoom.Divider := LMultiplier;
  finally
    // 룰러·미니맵 폰트 원복 — 줌과 무관하게 고정 유지
    FFonts.Ruler.Height := LSavedRulerHeight;
    FFonts.Ruler.PixelsPerInch := LSavedRulerPPI;
    FFonts.Minimap.Height := LSavedMinimapHeight;
    FFonts.Minimap.PixelsPerInch := LSavedMinimapPPI;

    FZoom.InProgress := False;

    // 줌으로 폰트/라인 높이가 바뀌었으므로 메트릭을 재계산한다. SizeOrFontChanged 가
    // FLineNumbers.VisibleCount(PaintD2D 행 루프 상한) · 캐럿 높이(ResetCaret) · 거터 폭을
    // 갱신한다. 누락 시 줌아웃 후 뷰포트 하단이 리사이즈 전까지 미페인트되고 캐럿 높이가
    // 옛값으로 남는다(미니맵·룰러 폰트 원복 뒤에 호출해야 미니맵 메트릭이 옳다).
    SizeOrFontChanged(True);
    InvalidateRowLayout; // SC: 픽셀 스크롤 — 배치 무효화(줌으로 줄 높이가 바뀌었다)

    DecPaintLock;
  end;
end;

procedure TCustomTextEditor.SetFullFilename(const AName: string);
begin
  FFile.FullName := AName;
  FFile.Path := ExtractFilePath(AName);
  FFile.Name := ExtractFileName(AName);
end;

procedure TCustomTextEditor.SetHighlightLine(const AValue: TTextEditorHighlightLine);
begin
  FHighlightLine.Assign(AValue);
end;

procedure TCustomTextEditor.GoToOriginalLineAndSetPosition(const ALine: Integer; const AChar: Integer;
  const AText: string = ''; const AResultPosition: TTextEditorResultPosition = rpMiddle);

  function GetOriginalLineNumber(const ALine: Integer): Integer;
  var
    LLow, LHigh, LMiddle, LLine: Integer;
  begin
    LLow := 0;
    LHigh := FLines.Count - 1;

    while LLow <= LHigh do
    begin
      LMiddle := (LLow + LHigh) shr 1;
      LLine := FLines.Items^[LMiddle].OriginalLineNumber;

      if LLine > ALine then
        LHigh := LMiddle - 1
      else
      if LLine < ALine then
        LLow := LMiddle + 1
      else
        Exit(LMiddle);
    end;

    Result := -1;
  end;

var
  LLine: Integer;
begin
  LLine := GetOriginalLineNumber(ALine);

  if LLine = -1 then
    Exit;

  if not AText.IsEmpty and not Modified then
    if CompareText(FLines[LLine], AText) <> 0 then
    begin
      LoadFromFile(FullFilename);
      LLine := GetOriginalLineNumber(ALine);
    end;

  GoToLineAndSetPosition(LLine, AChar, AResultPosition);
end;

function TCustomTextEditor.WordCount(const ASelected: Boolean = False): Integer;
var
  LPText: PChar;
  LIsWord: Boolean;
begin
  Result := 0;

  if ASelected then
  begin
    LPText := PChar(SelectedText);
  end
  else
  begin
    LPText := PChar(Text);
  end;

  while LPText^ <> TControlCharacters.Null do
  begin
    while (LPText^ <> TControlCharacters.Null) and ((LPText^ < TCharacters.ExclamationMark) or IsWordBreakChar(LPText^)) do
      Inc(LPText);

    if LPText^ = TControlCharacters.Null then
      Exit;

    LIsWord := True;

    while (LPText^ >= TCharacters.ExclamationMark) and (LPText^ <> TControlCharacters.Null) and not IsWordBreakChar(LPText^) do
    begin
      if not LPText^.IsLetter then
        LIsWord := False;

      Inc(LPText);
    end;

    if LIsWord then
      Inc(Result);
  end;
end;

function TCustomTextEditor.CharacterCount(const ASelected: Boolean = False): Integer;
var
  LPText: PChar;
begin
  if FCharacterCount.Calculate or ASelected then
  begin
    Result := 0;

    if ASelected then
    begin
      LPText := PChar(SelectedText);
    end
    else
    begin
      LPText := PChar(FLines.Text);
    end;

    while LPText^ <> TControlCharacters.Null do
    begin
      if LPText^ > TCharacters.Space then
        Inc(Result);

      Inc(LPText);
    end;

    if not ASelected then
    begin
      FCharacterCount.Calculate := False;
      FCharacterCount.Value := Result;
    end;
  end
  else
    Result := FCharacterCount.Value;
end;

end.
