unit Vcl.TextEditor.Types;

{$I Vcl.TextEditor.Defines.inc}

interface

uses
  Winapi.Windows, System.Classes, System.Generics.Collections, System.SysUtils, Vcl.WinControls, Vcl.ExtCtrls, Vcl.WinForms, Vcl.Graphics,
  Vcl.Direct2D,   { TD2DCanvas: the canvas an overlay hook receives (TTextEditorPaintEvent) }
  Vcl.TextEditor.Consts, Vcl.TextEditor.Marks;

type
  IAutoCursor = interface(IInterface)
    ['{B291F81E-29FB-453E-B3AF-51D4EC1352CF}']
    procedure BeginCursor(const ACursor: TCursor);
    procedure EndCursor;
  end;

  { Lines }
  TTextEditorLinesRange = Pointer;

  TTextEditorStringFlag = (sfHasTabs, sfHasNoTabs, sfExpandedLengthUnknown, sfEmptyLine, sfModify,
    sfLineBreakCR, sfLineBreakLF, sfLineStateNormal, sfLineStateModified);
  TTextEditorStringFlags = set of TTextEditorStringFlag;

  TTextEditorSortOption = (soAsc, soDesc, soIgnoreCase, soNatural, soRandom);
  TTextEditorSortOptions = set of TTextEditorSortOption;

  TTextEditorLineState = (lsNone, lsNormal, lsModified);
  TTextEditorLineBreak = (lbCRLF, lbLF, lbCR);

  PTextEditorStringRecord = ^TTextEditorStringRecord;
  TTextEditorStringRecord = record
    ExpandedLength: Integer;
    Flags: TTextEditorStringFlags;
    OriginalLineNumber: Integer;
    Range: TTextEditorLinesRange;
    TextLine: string;
  end;

  TTextEditorArrayOfString = array of string;
  TTextEditorArrayOfSingle = array of Single;

  TStringListChangeEvent = procedure(ASender: TObject; const AIndex: Integer; const ACount: Integer) of object;

  { Editor painting }
  TTextEditorStateFlag = (sfCaretChanged, sfLinesChanging, sfIgnoreNextChar, sfCaretVisible, sfDblClicked,
    sfWaitForDragging, sfCodeFoldingCollapseMarkClicked, sfInSelection, sfDragging);
  TTextEditorStateFlags = set of TTextEditorStateFlag;

  PTextEditorTextPosition = ^TTextEditorTextPosition;
  TTextEditorTextPosition = record
    Char: Integer;
    Line: Integer;
  end;

  PTextEditorViewPosition = ^TTextEditorViewPosition;
  TTextEditorViewPosition = record
    Column: Integer;
    Row: Integer;
  end;

  PTextEditorMultiCaretRecord = ^TTextEditorMultiCaretRecord;
  TTextEditorMultiCaretRecord = record
    ViewPosition: TTextEditorViewPosition;
    SelectionStart: TTextEditorTextPosition;
  end;

  TTextEditorEmptySpace = (esNone, esControlCharacter, esNonBreakingSpace, esSpace, esNull, esTab, esZeroWidthSpace);

  TTextEditorUnderline = (ulNone, ulDoubleUnderline, ulUnderline, ulWaveLine, ulWavyZigzag);

  TTextEditorMoveDirection = (mdNone, mdUp, mdDown, mdLeft, mdRight);
  TTextEditorProgressType = (ptNone, ptProcessing, ptLoading);

  PTextEditorQuadColor = ^TTextEditorQuadColor;
  TTextEditorQuadColor = record
  case Boolean of
    True: (Blue, Green, Red, Alpha: Byte);
    False: (Quad: Cardinal);
  end;

  { Caret }
  TTextEditorCaretStyle = (csVerticalLine, csThinVerticalLine, csHorizontalLine, csThinHorizontalLine, csHalfBlock, csBlock);

  TTextEditorCaretOption = (coRightMouseClickMove);
  TTextEditorCaretOptions = set of TTextEditorCaretOption;

  TTextEditorCaretMultiEditOption = (meoShowActiveLine, meoShowGhost);
  TTextEditorCaretMultiEditOptions = set of TTextEditorCaretMultiEditOption;

  { Replace }
  TTextEditorReplaceAction = (raCancel, raSkip, raReplace, raReplaceAll);
  TTextEditorReplaceChanges = (rcEngineUpdate);
  TTextEditorReplaceOption = (roBackwards, roCaseSensitive, roEntireScope, roPrompt, roReplaceAll, roSelectedOnly,
    roWholeWordsOnly);
  TTextEditorReplaceOptions = set of TTextEditorReplaceOption;
  TTextEditorReplaceTextAction = (rtaAddLineBreak, rtaDeleteLine, rtaReplace);

  TTextEditorReplaceTextParams = record
    AddLineBreak: Boolean;
    Backwards: Boolean;
    Char: Integer;
    DeleteLine: Boolean;
    Line: Integer;
    Prompt: Boolean;
    ReplaceAll: Boolean;
    ReplaceText: string;
    ReplaceTextAction: TTextEditorReplaceTextAction;
    SearchText: string;
  end;

  { Completion proposal }
  TCompletionProposalOptions = record
    AddHighlighterKeywords: Boolean;
    AddSnippets: Boolean;
    CodeInsight: Boolean;
    ParseItemsFromText: Boolean;
    ShowDescription: Boolean;
    SortByDescription: Boolean;
    SortByKeyword: Boolean;
    Triggered: Boolean;
    Manual: Boolean;  // Explicit user invocation such as Ctrl+Space. True bypasses the minimum character count gate.
    // [SC] Whether to narrow the list by the characters typed in this invocation. It holds cpoFiltered on entry,
    //   and the host can turn it off in OnCompletionProposalExecute.
    //   Warning: filtering goes by the leading characters of the item Keyword: if it is left on while the
    //     host offers items "shaped differently from what was typed" (emoji: typing '웃' offers '😀'), the whole
    //     list becomes empty. In such a place the host has already filtered by itself, so there is no reason to
    //     filter again here.
    Filtered: Boolean;
    // [SC] Whether to draw one item as two lines: the glyph large and the name and description stacked.
    //   Warning: used for lists where the character itself is a picture, like emoji: drawn small one cannot
     //   tell what it is, and joining name and search words on one line makes it long, so the eye runs sideways.
    TwoLine: Boolean;
    // [SC] Takes a space as a filtering character: Space does not insert the selection. Turn it on when picking
    //   candidates whose names contain spaces (a document name "회의 기록"). When off (default) Space confirms.
    SpaceInWord: Boolean;
    // [SC] Filters by containment instead of the leading characters: to find "회의 기록" by typing "기록".
    MatchAnywhere: Boolean;
    // [SC] In addition to the leading characters, also accepts the start of word parts: after "_" and at capital
    //   boundaries (id of customer_id, Date of OrderDate).
    //   Warning: differs from MatchAnywhere: accepting any position made total_orders appear for the single letter
    //     's'. Only starts of parts are accepted, and matches by leading characters are listed first.
    MatchWordParts: Boolean;
  end;

  TTextEditorCompletionProposalOption = (cpoAddHighlighterKeywords, cpoAutoConstraints, cpoAutoInvoke, cpoCaseSensitive,
    cpoFiltered, cpoParseItemsFromText, cpoShowBorder, cpoShowShadow);
  TTextEditorCompletionProposalOptions = set of TTextEditorCompletionProposalOption;

  TTextEditorCompletionProposalKeywordCase = (kcUpperCase, kcLowerCase, kcSentenceCase);

  // Kind of completion item: shows in the popup what each row is (keyword/function/table/column/snippet).
  TTextEditorCompletionItemKind = (
    cikNone,
    cikKeyword,
    cikFunction,
    cikTable,
    cikColumn,
    cikSnippet,
    // [SC] Emoji and symbols: lumping them as "keyword" does not tell what will be inserted.
    cikEmoji
  );

  TTextEditorCompletionProposalItem = record
    Keyword: string;
    Description: string;
    // [SC] Third column that follows the description behind (search words, type name and so on). If empty the
    //   column counts as absent.
    //   Warning: why a separate column instead of appending to the description: joined on one line, the
    //     start of the latter text is ragged depending on the length of the former, and there is no baseline
    //     for the eye to scan along.
    Detail: string;
    SnippetIndex: Integer;
    Kind: TTextEditorCompletionItemKind;
    // [SC] Text to insert instead when picked. If empty, Keyword is inserted.
    //   Warning: filtering and display use Keyword: if a name that needs quotes ("Order Details") were put into
    //     Keyword with them, typing "Ord" without quotes would not filter it. That is why the shown name and the
    //     inserted text are separate.
    InsertText: string;
  end;
  TTextEditorCompletionProposalItems = TList<TTextEditorCompletionProposalItem>;

  // Input indicator of a snippet tab stop placeholder (the host gives the position → PaintD2D renders a D2D box).
  //   A "type here" guide: works around the OS caret being invisible because it conflicts with the D2D buffer and
  //   selection.
  TTextEditorSnippetMark = record
    Line: Integer;     // 0-based line
    Char: Integer;     // 1-based start column
    Len: Integer;      // placeholder length (characters)
    IsCurrent: Boolean; // whether it is the current (being edited) placeholder: for telling the highlight color apart
  end;
  TTextEditorSnippetMarks = TArray<TTextEditorSnippetMark>;

  { Editor options }
  TTextEditorOption = (eoAddHTMLCodeToClipboard, eoAutoIndent, eoDragDropEditing, eoDropFiles,
    eoLoadColors, eoLoadFontNames, eoLoadFontSizes, eoLoadFontStyles, eoShowControlCharacters,
    eoShowLineNumbersInHTMLExport, eoShowNonBreakingSpaces, eoShowNullCharacters
    {$IFDEF TEXT_EDITOR_SPELL_CHECK}, eoSpellCheck{$ENDIF}, eoShowZeroWidthSpaces, eoTrimTrailingSpaces,
    eoTrailingLineBreak);
  TTextEditorOptions = set of TTextEditorOption;

  TTextEditorOvertypeMode = (omInsert, omOverwrite);

  /// <summary>D2D code lens inline action: a clickable button above a line (run, ask AI and so on, Monaco
///   style).</summary>
  TTextEditorCodeLensAction = record
    Caption: string;       // button text (e.g. '▶ 실행', '✨ AI 질문')
    OnClick: TProc;        // click callback
    Bounds: TRect;         // client coordinate area computed at render time (for hit testing)
  end;
  TTextEditorCodeLensActions = TArray<TTextEditorCodeLensAction>;

  /// <summary>Style of the code lens inline action button (customizable). A color of SysNone uses the editor default
///   color.</summary>
  TTextEditorCodeLensStyle = record
    Background: TColor;       // button background
    Border: TColor;          // button border
    Text: TColor;            // caption color
    HoverBackground: TColor; // background on hover
    HoverText: TColor;       // caption color on hover
    BackgroundAlpha: Single; // background alpha (0~1)
  end;

  /// <summary>Callback by which the caller draws a view zone area itself.</summary>
  TTextEditorViewZonePaintProc = reference to procedure(ACanvas: TD2DCanvas; const ARect: TRect);

  /// <summary>D2D view zone (virtual line): inserts virtual height plus text or actions above the given line (basis of
///   codelens, inlay, sticky).</summary>
  // SC: pixel scrolling. The height is not stored in px but kept as a line count + 96DPI logical px. Computed when
  //   used, so it follows zoom and DPI changes.
  TTextEditorViewZone = record
    Line: Integer;                       // 0-based text line. Above this line. Line = line count means below the last line
    HeightLines: Integer;                // multiple of the line height
    HeightPx96: Integer;                 // additional height (96DPI logical px)
    Text: string;                        // display text (when Actions is empty)
    Actions: TTextEditorCodeLensActions; // clickable action buttons (if present, buttons are rendered + hit tested)
    Paint: TTextEditorViewZonePaintProc; // if present, the caller draws the area
  end;
  TTextEditorViewZones = TArray<TTextEditorViewZone>;

  /// <summary>[SC] Converts a clicked position on the picture of a hidden line range into a source position.</summary>
  /// <remarks>The returned <c>X</c> is a 1-based character, <c>Y</c> the line difference from the first line of the
  ///   range (0 = first line). <c>ARect</c> is the rectangle of the picture area (same as the drawing callback
  ///   receives).</remarks>
  TTextEditorHiddenRangeHitFunc = reference to function(const ARect: TRect; const APoint: TPoint): TPoint;

  /// <summary>[SC] A range that hides lines independently of folding and puts one picture area in their place: tables
///   of the live preview.</summary>
  /// <remarks>Warning: when the caret or selection reaches the range, the editor expands it by itself, and hides it
  ///   again when they leave. Inserting and deleting lines moves it along, like bookmarks.</remarks>
  TTextEditorHiddenRange = record
    /// <summary>First line to hide (0-based).</summary>
    FromLine: Integer;
    /// <summary>Last line to hide (0-based, included).</summary>
    ToLine: Integer;
    /// <summary>Height of the picture area: a multiple of the line height.</summary>
    HeightLines: Integer;
    /// <summary>Height to add to the picture area (96DPI logical px).</summary>
    HeightPx96: Integer;
    /// <summary>Draws the picture area.</summary>
    Paint: TTextEditorViewZonePaintProc;
    /// <summary>Clicked position on the picture → source position. If absent, goes to the start of the first
///   line.</summary>
    HitTest: TTextEditorHiddenRangeHitFunc;
  end;
  TTextEditorHiddenRanges = TArray<TTextEditorHiddenRange>;

  /// <summary>D2D inlay hint: an inline annotation at the end of the given line (types, references and so on). Code
///   columns are not pushed.</summary>
  TTextEditorInlineHint = record
    Line: Integer;  // 0-based text line
    Text: string;   // hint shown at the end of the line
  end;
  TTextEditorInlineHints = TArray<TTextEditorInlineHint>;

  /// <summary>Line kind of the D2D editable diff: shown by line background color (added/deleted/modified). Alignment
///   gaps are view zones.</summary>
  TTextEditorDiffKind = (dkNone, dkAdded, dkRemoved, dkModified);
  TTextEditorDiffLine = record
    Line: Integer;
    Kind: TTextEditorDiffKind;
  end;
  TTextEditorDiffLines = TArray<TTextEditorDiffLine>;

  PTextEditorSelectionMode = ^TTextEditorSelectionMode;
  TTextEditorSelectionMode = (smColumn, smNormal);

  { Scroll }
  TTextEditorScrollOption = (soAutoDisableScrollButtons, soAutoHide, soHalfPage, soHintFollows, soPastEndOfFileMarker,
    soPastEndOfLine, soShowVerticalScrollHint, soWheelClickMove);
  TTextEditorScrollOptions = set of TTextEditorScrollOption;

  TTextEditorScrollHintFormat = (shfTopLineOnly, shfTopToBottom);

  { Tabs }
  TTextEditorTabOption = (toColumns, toPreviousLineIndent, toSelectedBlockIndent, toTabsToSpaces);
  TTextEditorTabOptions = set of TTextEditorTabOption;

  { Selection }
  TTextEditorSelectionOption = (soALTSetsColumnMode, soAutoCopyToClipboard, soExpandPrefix, soExpandRealNumbers, soHighlightSimilarTerms,
    soTermsCaseSensitive, soToEndOfLine, soTripleClickRowSelect);
  TTextEditorSelectionOptions = set of TTextEditorSelectionOption;

  { Search }
  TTextEditorResultPosition = (rpBottom, rpMiddle, rpTop);
  TTextEditorSearchChanges = (scRefresh, scSearch, scEngineUpdate, scInSelectionActive, scVisible);

  TTextEditorSearchOption = (soBeepIfStringNotFound, soCaseSensitive, soEntireScope, soHighlightResults,
    soIgnoreComments, soSearchOnTyping, soShowSearchStringNotFound, soShowSearchMatchNotFound, soWholeWordsOnly,
    soWrapAround);
  TTextEditorSearchOptions = set of TTextEditorSearchOption;

  TTextEditorSearchEngine = (seNormal, seExtended, seRegularExpression, seWildcard);

  PTextEditorSearchItem = ^TTextEditorSearchItem;
  TTextEditorSearchItem = record
    BeginTextPosition: TTextEditorTextPosition;
    EndTextPosition: TTextEditorTextPosition;
  end;

  TTextEditorSearchMapAlign = (saLeft, saRight);

  { Hit test: which area of the editor a coordinate is in. }
  /// <summary>
  ///   The answer of <see cref="TCustomTextEditor.HitTest"/>.
  /// </summary>
  /// <remarks>
  ///   Warning: needed by whoever intercepts the mouse. For a descendant or host to use clicks its own way it
  ///   must know "is the clicked spot the body text", but the values used for that test (left margin width, minimap
  ///   position, search map position) are all <c>strict private</c> and could not be recomputed from outside.
  ///   Letting them be recomputed would make two copies of the same rule, which drift apart some day.
  /// </remarks>
  TTextEditorHitTest = (
    /// The body area where text is placed.
    ehtText,
    /// Line numbers, bookmark panel, folding bar (left margin).
    ehtLeftMargin,
    /// The ruler at the top.
    ehtRuler,
    /// Minimap.
    ehtMinimap,
    /// Search result map.
    ehtSearchMap,
    /// Scroll bar.
    ehtScrollBar
  );

  { Sync edit }
  TTextEditorSyncEditOption = (seCaseSensitive);
  TTextEditorSyncEditOptions = set of TTextEditorSyncEditOption;

  { Ruler }
  TTextEditorRulerOption = (roShowGuideLine, roShowSelection);
  TTextEditorRulerOptions = set of TTextEditorRulerOption;

  { Search map }
  TTextEditorSearchMapOption = (moShowActiveLine);
  TTextEditorSearchMapOptions = set of TTextEditorSearchMapOption;

  { Left margin }
  TTextEditorLeftMarginBookmarkPanelOption = (bpoToggleBookmarkByClick, bpoToggleMarkByClick, bpoShowBookmarkColorsPopup);
  TTextEditorLeftMarginBookmarkPanelOptions = set of TTextEditorLeftMarginBookmarkPanelOption;

  TTextEditorLeftMarginLineNumberOption = (lnoIntens, lnoLeadingZeros, lnoAfterLastLine, lnoCompareMode);
  TTextEditorLeftMarginLineNumberOptions = set of TTextEditorLeftMarginLineNumberOption;

  TTextEditorLeftMarginBorderStyle = (mbsNone, mbsMiddle, mbsRight);
  TTextEditorLeftMarginLineStateAlign = (lsLeft, lsRight);

  { Right margin }
  TTextEditorRightMarginOption = (rmoAutoLineBreak, rmoMouseMove, rmoShowMovingHint);
  TTextEditorRightMarginOptions = set of TTextEditorRightMarginOption;

  { Matching pair }
  PTextEditorMatchingPairToken = ^TTextEditorMatchingPairToken;
  TTextEditorMatchingPairToken = record
    OpenToken: string;
    CloseToken: string;
  end;

  TTextEditorMatchingTokenResult = (trCloseAndOpenTokenFound, trCloseTokenFound, trNotFound, trOpenTokenFound,
    trOpenAndCloseTokenFound);

  TTextEditorMatchingPairOption = (mpoHighlightAfterToken, mpoHighlightUnmatched, mpoUnderline, mpoUseMatchedColor);
  TTextEditorMatchingPairOptions = set of TTextEditorMatchingPairOption;

  { Highlighter }
  TTextEditorBreakType = (btUnspecified, btAny, btTerm);

  TTextEditorRangeType = (ttUnspecified, ttAddress, ttAssemblerComment, ttAssemblerReservedWord, ttAttribute,
    ttBlockComment, ttCharacter, ttDirective, ttHexNumber, ttHighlightedBlock, ttHighlightedBlockSymbol, ttLineComment,
    ttMailtoLink, ttMethod, ttMethodName, ttNumber, ttReservedWord, ttString, ttSymbol, ttWebLink);

  TTextEditorKeyCharType = (ctFoldOpen, ctFoldClose, ctSkipOpen, ctSkipClose);

  TTextEditorHighlighterOption = (hoExecuteBeforePrepare, hoMultiHighlighter);
  TTextEditorHighlighterOptions = set of TTextEditorHighlighterOption;

  TTextEditorHighlightLineItemOption = (hlIgnoreCase, hlMultiline, hlDeleteOnHighlighterLoad);
  TTextEditorHighlightLineItemOptions = set of TTextEditorHighlightLineItemOption;
  { Special chars }
  TTextEditorSpecialCharsLineBreakStyle = (eolArrow, eolCRLF, eolEnter, eolPilcrow);

  TTextEditorSpecialCharsOption = (scoTextColor, scoMiddleColor, scoShowOnlyInSelection);
  TTextEditorSpecialCharsOptions = set of TTextEditorSpecialCharsOption;
  TTextEditorSpecialCharsStyle = (scsDot, scsSolid);

  { Minimap }
  TTextEditorMinimapOption = (moMinimapDragsScrollBar, moShowBookmarks, moShowSearchResults, moShowSelection, moShowSpecialChars,
    { Errors and warnings added by AddDiagnostic, unsaved lines }
    moShowDiagnostics, moShowModifiedLines);
  TTextEditorMinimapOptions = set of TTextEditorMinimapOption;
  TTextEditorMinimapAlign = (maLeft, maRight);
  TTextEditorMinimapIndicatorOption = (ioInvertBlending, ioShowBorder, ioUseBlending);
  TTextEditorMinimapIndicatorOptions = set of TTextEditorMinimapIndicatorOption;

  { Undo }
  TTextEditorUndoOption = (
    uoGroupUndo,
    uoUndoAfterSave
  );
  TTextEditorUndoOptions = set of TTextEditorUndoOption;

  TTextEditorChangeReason = (crInsert, crPaste, crDragDropInsert, crDelete, crLineBreak, crIndent, crUnindent, crCaret,
    crMultiCaret, crSelection, crNothing, crGroupBreak);

  { Case }
  TTextEditorCase = (cNone=-1, cUpper=0, cLower=1, cAlternating=2, cSentence=3, cTitle=4, cOriginal=5, cKeywordsUpper=6,
    cKeywordsLower=7, cKeywordsTitle=8);

  { Trim }
  TTextEditorTrimStyle = (tsBoth, tsLeft, tsRight);

  { Coding }
  TTextEditorCoding = (eASCIIDecimal, eBase32, eBase64, eBase85, eBase91, eBase128, eBase256, eBase1024,
    eBase4096, eBase64WithLineBreaks, eBinary, eHex, eHexWithoutSpaces, eHTML, eOctal, eRotate5, eRotate13, eRotate18,
    eRotate47, eURL, eNone);

  { Word wrap }
  TTextEditorWordWrapWidth = (wwwPage, wwwRightMargin);

  { Code folding }
  TTextEditorCodeFoldingGuideLineStyle = (lsDash, lsDot, lsSolid);
  TTextEditorCodeFoldingMarkStyle = (msCircle, msSquare, msTriangle);
  TTextEditorCodeFoldingHintIndicatorMarkStyle = (imsThreeDots, imsTriangle);
  TTextEditorCodeFoldingChanges = (fcRefresh, fcVisible);
  TTextEditorCodeFoldingHintIndicatorOption = (hioShowBorder, hioShowMark);
  TTextEditorCodeFoldingHintIndicatorOptions = set of TTextEditorCodeFoldingHintIndicatorOption;

  TTextEditorCodeFoldingOption = (cfoAutoPadding, cfoAutoWidth, cfoFoldMultilineComments, cfoHighlightFoldingLine,
    cfoHighlightMatchingPair, cfoShowCollapsedLine, cfoShowTreeLine, cfoShowCollapseMarkAtTheEnd, cfoExpandByHintClick);
  TTextEditorCodeFoldingOptions = set of TTextEditorCodeFoldingOption;

  TTextEditorCodeFoldingGuideLineOption = (cfgHideAtFirstColumn, cfgHideOverText, cgfHideInActiveRow, cfgHighlightIndentGuides);
  TTextEditorCodeFoldingGuideLineOptions = set of TTextEditorCodeFoldingGuideLineOption;

  TTextEditorCodeFoldingHintIndicatorPadding = class(TPadding)
  protected
    class procedure InitDefaults(Margins: TMargins); override;
  published
    property Left default 0;
    property Top default 1;
    property Right default 0;
    property Bottom default 1;
  end;

  { Completion proposal }
  TCompletionProposalParams = record
    Items: TTextEditorCompletionProposalItems;
    LastWord: string;
    Options: TCompletionProposalOptions;
    PreviousCharAtCursor: string;
  end;

  { Snippets }
  TTextEditorSnippetExecuteWith = (seListOnly = -1, seEnter = 0, seSpace = 1);

  { Partial load }
  TTextEditorPartialLoadFrom = (plfHead, plfTail);

  { Print }
  TTextEditorFrameType = (ftLine, ftBox, ftShaded);
  TTextEditorFrameTypes = set of TTextEditorFrameType;
  TTextEditorUnitSystem = (usMM, usCm, usInch, muThousandthsOfInches);
  TTextEditorPrintStatus = (psBegin, psNewPage, psEnd);
  TTextEditorPrintStatusEvent = procedure(ASender: TObject; const AStatus: TTextEditorPrintStatus; const APageNumber: Integer; var AAbort: Boolean) of object;
  TTextEditorPrintLineEvent = procedure(ASender: TObject; const ALineNumber: Integer; const APageNumber: Integer) of object;

  TTextEditorWrapPosition = class
  public
    Index: Integer;
  end;

  { Events }
  TOnCompletionProposalExecute = procedure(const ASender: TObject; var AParams: TCompletionProposalParams) of object;
  /// <summary>Occurs after a completion candidate has actually been inserted.</summary>
  /// <remarks>
  ///   Warning: this is the only way to know "what was just picked". The popup does the inserting itself, so
  ///   the host only offers candidates and did not see the result: this place is needed to record things like
  ///   "recently used".
  /// </remarks>
  TOnCompletionProposalInserted = procedure(const ASender: TObject; const AKeyword: string) of object;

  // [SC] Fired when a snippet is accepted in the completion popup. If the host handles it itself as a multi tab stop
  //   session, it sets AHandled := True → the popup's native single insert (body/Position/Selection) is skipped.
  TTextEditorSnippetExecuteEvent = procedure(const ASender: TObject; const ASnippetBody: string;
    const AKeyword: string; var AHandled: Boolean) of object;

  TTextEditorAdditionalKeywordsEvent = procedure(const ASender: TObject; const AHighlighterName: string; const AKeyword: TStrings) of object;
  TTextEditorBookmarkDeletedEvent = procedure(const ASender: TObject; const ABookmark: TTextEditorMark) of object;
  TTextEditorBookmarkPlacedEvent = procedure(const ASender: TObject; const AIndex: Integer; const AImageIndex: Integer; const ATextPosition: TTextEditorTextPosition) of object;
  TTextEditorCaretChangedEvent = procedure(const ASender: TObject; const X, Y: Integer; const AOffset: Integer) of object;
  TTextEditorCodeFoldingChangeEvent = procedure(const AEvent: TTextEditorCodeFoldingChanges) of object;
  TTexteditorChangeScaleEvent = procedure(const ASender: TObject; const AMultiplier, ADivider: Integer; const AIsDpiChange: Boolean) of object;
  TTextEditorContextHelpEvent = procedure(const ASender: TObject; const AWord: string) of object;
  TTextEditorCreateHighlighterStreamEvent = procedure(const ASender: TObject; const AName: string; var AStream: TStream) of object;
  TTextEditorCustomLineColorsEvent = procedure(const ASender: TObject; const ALine: Integer; var AUseColors: Boolean; var AForeground: TColor; var ABackground: TColor) of object;
  TTextEditorCustomTokenAttributeEvent = procedure(const ASender: TObject; const AText: string; const ALine: Integer; const AChar: Integer; var AForegroundColor: TColor; var ABackgroundColor: TColor; var AStyles: TFontStyles; var AUnderline: TTextEditorUnderline; var AUnderlineColor: TColor) of object;
  /// <summary>
  ///   Returns the character ranges to hide in that line (Vim's conceal). Hidden characters have width 0 and
  ///   disappear from the screen, but the text is unchanged: saving, search and composition all include them.
  ///   Each item of AHidden is <c>X = 1-based start position</c>, <c>Y = number of characters</c>.
  /// </summary>
  /// <remarks>
  ///   Warning: it is not called for lines to be revealed (the caret line by default, see
  ///   <c>ConcealReveal</c>): those lines are always shown expanded (which keeps editing safe).
  ///   Warning: it is not called for lines with tabs either (positions are counted by cells rather than characters,
  ///   so they would drift).
  /// </remarks>
  TTextEditorConcealEvent = procedure(const ASender: TObject; const ALine: Integer; const ALineText: string; var AHidden: TArray<TPoint>) of object;
  /// <summary>[SC] A picture object placed instead of characters at a conceal range: inline formulas of the
///   live preview.</summary>
  /// <remarks>Warning: why it is an interface: it starts as nil even in existing code that fills the range
  ///   record field by field (an integer field would hold garbage).
  ///   Warning: the host decides the width; if larger than the row, shrink itself into the drawing rectangle (row
  ///   height).</remarks>
  ITextEditorConcealObject = interface
    ['{6B1E2C4A-8F3D-4B7E-9A51-2D7C0E4F8B13}']
    /// <summary>Width to occupy (96DPI logical px).</summary>
    function  Width96: Integer;
    /// <summary>Draws. <c>ARect</c> is the width the object occupies × the row height.</summary>
    procedure Paint(ACanvas: TD2DCanvas; const ARect: TRect);
  end;

  { [SC] conceal extension: in addition to hiding, draws replacement characters (list marker → •, to-do
    box → ☐).
    Warning: the width is that of the replacement text. The source is unchanged, so saving, search and copy get the
    source. }
  /// <summary>One character range to hide or draw replaced.</summary>
  TTextEditorConcealSpan = record
    /// <summary>1-based start position (counted like X of <see cref="TTextEditorConcealEvent"/>).</summary>
    Start: Integer;
    /// <summary>Number of characters.</summary>
    Length: Integer;
    /// <summary>If an empty string, only hides. Otherwise this text is drawn at the Start position instead.</summary>
    Replacement: string;
    /// <summary>Color of Replacement. <c>TColors.SysNone</c> means the body text color.</summary>
    Color: TColor;
    /// <summary>If present, this object takes its own width at the Start position instead of <c>Replacement</c> and
///   draws itself.</summary>
    InlineObject: ITextEditorConcealObject;
  end;
  TTextEditorConcealSpans = TArray<TTextEditorConcealSpan>;
  /// <summary>Extended version of <see cref="TTextEditorConcealEvent"/> that can give replacement characters.</summary>
  /// <remarks>
  ///   Warning: if both <c>OnConcealEx</c> and <c>OnConceal</c> are assigned, only <c>OnConcealEx</c> is called.
  ///   Warning: give ranges that do not overlap. The core sorts them by start position.
  ///   Warning: it is not called for revealed lines (<c>ConcealReveal</c>) and lines with tabs. With <c>crHost</c>,
  ///   however, it is called for lines to be revealed too.
  /// </remarks>
  TTextEditorConcealExEvent = procedure(const ASender: TObject; const ALine: Integer; const ALineText: string;
    var ASpans: TTextEditorConcealSpans) of object;
  /// <summary>[SC] Lines to keep expanded as source without conceal.</summary>
  TTextEditorConcealReveal = (
    /// <summary>Only the line with the caret (default). Same as Vim's concealcursor.</summary>
    crCaretLine,
    /// <summary>The caret line + all lines the selection covers: characters do not shake while drag-selecting.</summary>
    crSelectionLines,
    /// <summary>The editor does not expand: <c>OnConcealEx</c> is called for the caret line and selected lines too, and
    ///   the hook decides what to reveal by looking at <c>TextPosition</c> and the selection (revealing per syntax
    ///   element).</summary>
    /// <remarks>Warning: the hook must leave out the ranges that the caret or selection touches: otherwise
    ///   the caret stands inside hidden characters. Answers for the caret line and selected lines are not cached,
    ///   and they are redrawn when the caret or selection moves.</remarks>
    crHost
  );
  /// <summary>[SC] Color, style and background of one range unrelated to highlighter tokens.</summary>
  TTextEditorLineSpan = record
    /// <summary>1-based start position (counted like conceal).</summary>
    Start: Integer;
    /// <summary>Number of characters.</summary>
    Length: Integer;
    /// <summary>Text color. <c>TColors.SysNone</c> leaves the highlighter color there as is.</summary>
    Color: TColor;
    /// <summary>Style to add: merged with the highlighter style.</summary>
    Style: TFontStyles;
    /// <summary>Style to remove: takes away in this range what the highlighter gave (before <c>Style</c>). E.g. even if
    ///   the highlight definition italicizes quotes, the live preview sets them upright like GFM.</summary>
    /// <remarks>Warning: local records are not zero-initialized: be sure to fill this field too when creating a
    ///   range.</remarks>
    RemoveStyle: TFontStyles;
    /// <summary>Background. None if <c>TColors.SysNone</c>. Otherwise drawn as a rounded chip like a token
///   background.</summary>
    Background: TColor;
  end;
  TTextEditorLineSpans = TArray<TTextEditorLineSpan>;
  /// <summary>[SC] Asks for range styles right before drawing a line. Not asked for folded header lines (summary
  ///   text).</summary>
  /// <remarks>Warning: asked for the caret line (expanded line) too: bold text looks bold on an expanded line as
  ///   well. It is called on every paint, so answer lightly.</remarks>
  TTextEditorLineSpansEvent = procedure(const ASender: TObject; const ALine: Integer; const ALineText: string;
    var ASpans: TTextEditorLineSpans) of object;
  /// <summary>[SC] Asks for the character scale of a line (heading sizes of the live preview). <c>AScale</c> comes in
  ///   as 1.</summary>
  /// <remarks>
  ///   Warning: the row height, character size and character width of that line all follow this scale. Wrapped rows
  ///   inherit the line's scale.
  ///   Warning: decide the scale only from the line text and the document structure: changing it with the
  ///     caret or selection makes all the lines below shake up and down every time the caret moves.
  ///   Warning: the editor holds the answer per line and asks again when that line is edited. If the answer changes
  ///     while the line text does not (a fence block opening or closing, underline headings), call
  ///     <c>LineScalesChanged</c>. There are times it asks the whole document again, so answer lightly.
  ///   Warning: clamped to 0.5 ~ 4. If not assigned, every line is 1 and drawing and layout stay as uniform rows.
  ///   <c>ALine</c> is 0-based.
  /// </remarks>
  TTextEditorLineScaleEvent = procedure(const ASender: TObject; const ALine: Integer; const ALineText: string;
    var AScale: Single) of object;
  /// <summary>[SC] Layers of extra drawing on body lines.</summary>
  TTextEditorLinePaintLayer = (
    /// <summary>Line underlay: right after the line background color (<c>OnCustomLineColors</c>), before the
    ///   selection. Draws backgrounds that the selection must show on top of, such as code block boxes.</summary>
    lplBackground,
    /// <summary>Before background decorations and text (behind the text). Drawn behind the selection.</summary>
    lplBehindText,
    /// <summary>After all text is drawn (on top of the text).</summary>
    lplAboveText
  );
  /// <summary>[SC] Draws extra on one body row: pictures that are not text, such as quote bars and horizontal
  ///   rules.</summary>
  /// <remarks>
  ///   Warning: <c>ARowRect.Left</c> is the line origin (also for continuation rows of word wrap, before the
  ///   horizontal shift), so that pictures attached to the line stand at the same X on each row. <c>AOffsets</c> is
  ///   relative to the line too (cumulative width of the first i characters, with hiding and replacement applied).
  ///   Warning: <c>AConcealed</c> is whether conceal applies to this line: false on expanded lines (caret,
  ///   selection).
  ///   Warning: not called for folded header lines (summary text). <c>ALine</c> is 0-based.
  /// </remarks>
  TTextEditorLineOverlayEvent = procedure(const ASender: TObject; const ACanvas: TD2DCanvas; const ALine: Integer;
    const ALayer: TTextEditorLinePaintLayer; const ARowRect: TRect; const AOffsets: TArray<Integer>;
    const AConcealed: Boolean; const AIsFirstRow: Boolean; const AIsLastRow: Boolean) of object;
  /// <summary>[SC] Asks for the width (pixels) by which to indent one line's text to the right: the inner padding of
  ///   code block boxes.</summary>
  /// <remarks>
  ///   Warning: the text is unchanged: drawing, caret, mouse hit test and selection all shift together by this
  ///   width. <c>ALine</c> is 0-based.
  ///   Warning: it is called on every paint and every caret measurement, so answer lightly. When the answer changes,
  ///   just repainting is enough (it is not cached).
  ///   Warning: the wrap width is not reduced: with word wrap on, the end of a row of a long line may run over to
  ///   the right by this width.
  /// </remarks>
  TTextEditorLineInsetEvent = procedure(const ASender: TObject; const ALine: Integer; var AInsetPx: Integer) of object;
  TTextEditorDropFilesEvent = procedure(const ASender: TObject; const APos: TPoint; const AFiles: TStrings) of object;
  TTextEditorHighlighterPrepare = procedure of object;
  TTextEditorKeyPressWEvent = procedure(const ASender: TObject; var AKey: Char) of object;
  TTextEditorLinkClickEvent = procedure(const ASender: TObject; const ALink: string) of object;
  TTextEditorLoadFromStreamEvent = procedure(const ASender: TObject; const AStream: TStream; const AEncoding: System.SysUtils.TEncoding) of object;
  TTextEditorLoadingProgressEvent = procedure(const ASender: TObject; var ACancelled: Boolean) of object;
  { Warning: three paint hooks that took a GDI <c>TCanvas</c> were removed:
    <c>TTextEditorLinePaintEvent</c>, <c>TTextEditorMarkPanelLinePaintEvent</c>,
    <c>TTextEditorMarkPanelPaintEvent</c>. Four events (<c>OnAfterLinePaint</c>, <c>OnMarkPanelLinePaint</c>,
    <c>OnBefore/AfterMarkPanelPaint</c>) were <c>published</c>, visible in the designer and assignable, but as the
    body moved to D2D no place that fired them remained.
    Warning: keeping them was worse: a hook that "does nothing when assigned" makes users doubt their own
      code for a long time.
    Warning: use instead: <see cref="TTextEditorPaintEvent"/> (D2D) for overlays on the body,
      <c>TCustomTextEditor.DoPaintLineGutter</c> (protected virtual) for one gutter line. }  TTextEditorMouseCursorEvent = procedure(const ASender: TObject; const ALineCharPos: TTextEditorTextPosition; var ACursor: TCursor) of object;
  /// <summary>A chance to draw on top after the body is drawn (overlay hook).</summary>
  /// <remarks>
  ///   Warning: the canvas is a <c>TD2DCanvas</c>. The body is drawn with D2D; a hook receiving GDI would draw
  ///   on a different surface, so what was added gets erased in the next frame or the font and antialiasing
  ///   look different from the body.
  ///   <para>Warning: coordinates are client relative, and the editor opens and closes the frame: do not call
  ///   <c>BeginDraw</c>/<c>EndDraw</c> in the hook.</para>
  /// </remarks>
  TTextEditorPaintEvent = procedure(const ASender: TObject; const AD2D: TD2DCanvas) of object;
  TTextEditorReplaceChangeEvent = procedure(const AEvent: TTextEditorReplaceChanges) of object;
  TTextEditorReplaceSearchCountEvent = procedure(const ASender: TObject; const ACount: Integer; const APageIndex: Integer) of object;
  TTextEditorReplaceTextEvent = procedure(const ASender: TObject; const AParams: TTextEditorReplaceTextParams; var AAction: TTextEditorReplaceAction) of object;
  TTextEditorSaveToFileEvent = procedure(const ASender: TObject; const AFilename: string; var AEncoding: TEncoding; var ACancel: Boolean) of object;
  TTextEditorScrollEvent = procedure(const ASender: TObject; const AScrollBar: TScrollBarKind) of object;
  TTextEditorSearchChangeEvent = procedure(const AEvent: TTextEditorSearchChanges) of object;

  { Defaults options }
  TTextEditorDefaultOptions = record
  const
    CodeFolding = [cfoAutoPadding, cfoAutoWidth, cfoHighlightMatchingPair, cfoShowTreeLine, cfoExpandByHintClick];
    CodeFoldingGuideLines = [cfgHideOverText];
    CodeFoldingHint = [hioShowBorder, hioShowMark];
    CompletionProposal = [cpoAutoConstraints, cpoAddHighlighterKeywords, cpoFiltered, cpoParseItemsFromText, cpoShowBorder, cpoShowShadow];
    HighlightLine = [hlIgnoreCase, hlDeleteOnHighlighterLoad];
    MultiEdit = [meoShowActiveLine, meoShowGhost];
  end;

  TTextEditorTimer = class(TTimer)
  public
    procedure Restart;
  end;

  { Highlighter color elements }
  TElement = record
  const
    AssemblerComment = 'AssemblerComment';
    AssemblerReservedWord = 'AssemblerReservedWord';
    Attribute = 'Attribute';
    Character = 'Character';
    Comment = 'Comment';
    CommentTagBang = 'CommentTagBang';         // --! comment tag (warning, important)
    CommentTagQuestion = 'CommentTagQuestion'; // --? comment tag (question, review)
    CommentTagStar = 'CommentTagStar';         // --* comment tag (emphasis)
    CommentTagTodo = 'CommentTagTodo';         // --TODO comment tag (to do)
    Directive = 'Directive';
    Editor = 'Editor';
    HexNumber = 'HexNumber';
    HighlightedBlock = 'HighlightedBlock';
    HighlightedBlockSymbol = 'HighlightedBlockSymbol';
    LogicalOperator = 'LogicalOperator';
    Method = 'Method';
    MethodItalic = 'MethodItalic';
    NameOfMethod = 'MethodName';
    Number = 'Number';
    ReservedWord = 'ReservedWord';
    StringOfCharacters = 'String';
    Symbol = 'Symbol';
    Value = 'Value';
    WebLink = 'WebLink';
  end;

  function SearchEngineAsText(const ASearchEngine: TTextEditorSearchEngine): string;
  function TextAsSearchEngine(const ASearchEngineName: string): TTextEditorSearchEngine;
  function CompletionProposalItemFound(const AItems: TTextEditorCompletionProposalItems; const AItem: TTextEditorCompletionProposalItem): Boolean;

implementation

function SearchEngineAsText(const ASearchEngine: TTextEditorSearchEngine): string;
begin
  case ASearchEngine of
    seNormal:
      Result := TSearchEngine.Normal;
    seExtended:
      Result := TSearchEngine.Extended;
    seRegularExpression:
      Result := TSearchEngine.RegularExpression;
    seWildcard:
      Result := TSearchEngine.Wildcard;
  end;
end;

function TextAsSearchEngine(const ASearchEngineName: string): TTextEditorSearchEngine;
begin
  if ASearchEngineName = TSearchEngine.Extended then
    Result := seExtended
  else
  if ASearchEngineName = TSearchEngine.RegularExpression then
    Result := seRegularExpression
  else
  if ASearchEngineName = TSearchEngine.Wildcard then
    Result := seWildcard
  else
    Result := seNormal;
end;

function CompletionProposalItemFound(const AItems: TTextEditorCompletionProposalItems; const AItem: TTextEditorCompletionProposalItem): Boolean;
var
  LItem: TTextEditorCompletionProposalItem;
begin
  Result := True;

  for var LIndex := 0 to AItems.Count - 1 do
  begin
    LItem := AItems[LIndex];

    if LItem.Keyword.Trim = AItem.Keyword.Trim then
      if LItem.Description.Trim = AItem.Description.Trim then
        Exit;
  end;

  Result := False;
end;

{ TTextEditorCodeFoldingHintIndicatorPadding }

class procedure TTextEditorCodeFoldingHintIndicatorPadding.InitDefaults(Margins: TMargins);
begin
  with Margins do
  begin
    Left := 0;
    Right := 0;
    Top := 1;
    Bottom := 1;
  end;
end;

{ TTextEditorTimer }

procedure TTextEditorTimer.Restart;
begin
  Enabled := False;
  Enabled := True;
end;

end.
