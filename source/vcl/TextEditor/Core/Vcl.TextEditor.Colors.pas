unit Vcl.TextEditor.Colors;

interface

uses
  System.Classes, System.UITypes, Vcl.TextEditor.Consts;

type
  /// <summary>Editor setting: every color of the editor: background, syntax elements, selection, margins and marks.</summary>
  TTextEditorColors = class(TPersistent)
  strict private
    FActiveLineBackground: TColor;
    FActiveLineBackgroundUnfocused: TColor;
    FActiveLineForeground: TColor;
    FActiveLineForegroundUnfocused: TColor;
    FBookmarkLineBackground: TColor;
    FCaretMultiEditBackground: TColor;
    FCaretMultiEditForeground: TColor;
    FCaretNonBlinkingBackground: TColor;
    FCaretNonBlinkingForeground: TColor;
    FCodeFoldingActiveLineBackground: TColor;
    FCodeFoldingActiveLineBackgroundUnfocused: TColor;
    FCodeFoldingBackground: TColor;
    FCodeFoldingCollapsedLine: TColor;
    FCodeFoldingFoldingLine: TColor;
    FCodeFoldingFoldingLineHighlight: TColor;
    FCodeFoldingHintBackground: TColor;
    FCodeFoldingHintBorder: TColor;
    FCodeFoldingHintIndicatorBackground: TColor;
    FCodeFoldingHintIndicatorBorder: TColor;
    FCodeFoldingHintIndicatorMark: TColor;
    FCodeFoldingHintText: TColor;
    FCodeFoldingIndent: TColor;
    FCodeFoldingIndentHighlight: TColor;
    FCompletionProposalBackground: TColor;
    FCompletionProposalBorder: TColor;
    FCompletionProposalForeground: TColor;
    FCompletionProposalSelectedBackground: TColor;
    FCompletionProposalSelectedText: TColor;
    FEditorAssemblerCommentBackground: TColor;
    FEditorAssemblerCommentForeground: TColor;
    FEditorAssemblerReservedWordBackground: TColor;
    FEditorAssemblerReservedWordForeground: TColor;
    FEditorAttributeBackground: TColor;
    FEditorAttributeForeground: TColor;
    FEditorBackground: TColor;
    FEditorCharacterBackground: TColor;
    FEditorCharacterForeground: TColor;
    FEditorCommentBackground: TColor;
    FEditorCommentForeground: TColor;
    FEditorCommentTagQuestionBackground: TColor;
    FEditorCommentTagQuestionForeground: TColor;
    FEditorCommentTagBangBackground: TColor;
    FEditorCommentTagBangForeground: TColor;
    FEditorCommentTagStarBackground: TColor;
    FEditorCommentTagStarForeground: TColor;
    FEditorCommentTagTodoBackground: TColor;
    FEditorCommentTagTodoForeground: TColor;
    FEditorDirectiveBackground: TColor;
    FEditorDirectiveForeground: TColor;
    FEditorForeground: TColor;
    FEditorHexNumberBackground: TColor;
    FEditorHexNumberForeground: TColor;
    FEditorHighlightedBlockBackground: TColor;
    FEditorHighlightedBlockForeground: TColor;
    FEditorHighlightedBlockSymbolBackground: TColor;
    FEditorHighlightedBlockSymbolForeground: TColor;
    FEditorLogicalOperatorBackground: TColor;
    FEditorLogicalOperatorForeground: TColor;
    FEditorMethodBackground: TColor;
    FEditorMethodForeground: TColor;
    FEditorMethodItalicBackground: TColor;
    FEditorMethodItalicForeground: TColor;
    FEditorMethodNameBackground: TColor;
    FEditorMethodNameForeground: TColor;
    FEditorNumberBackground: TColor;
    FEditorNumberForeground: TColor;
    FEditorReservedWordBackground: TColor;
    FEditorReservedWordForeground: TColor;
    FEditorStringBackground: TColor;
    FEditorStringForeground: TColor;
    FEditorSymbolBackground: TColor;
    FEditorSymbolForeground: TColor;
    FEditorValueBackground: TColor;
    FEditorValueForeground: TColor;
    FEditorWebLinkBackground: TColor;
    FEditorWebLinkForeground: TColor;
    FInDesign: Boolean;
    FLeftMarginActiveLineBackground: TColor;
    FLeftMarginActiveLineBackgroundUnfocused: TColor;
    FLeftMarginActiveLineNumber: TColor;
    FLeftMarginBackground: TColor;
    FLeftMarginBookmarkPanelBackground: TColor;
    FLeftMarginBorder: TColor;
    FLeftMarginLineNumberLine: TColor;
    FLeftMarginLineNumbers: TColor;
    FLeftMarginLineStateModified: TColor;
    FLeftMarginLineStateNormal: TColor;
    FMatchingPairMatched: TColor;
    FMatchingPairUnderline: TColor;
    FMatchingPairUnmatched: TColor;
    FMinimapBackground: TColor;
    FMinimapBookmark: TColor;
    FMinimapSearchResult: TColor;
    FMinimapSelection: TColor;
    FMinimapVisibleRows: TColor;
    FOnChange: TNotifyEvent;
    FRightMargin: TColor;
    FRightMovingEdge: TColor;
    FRulerBackground: TColor;
    FRulerBorder: TColor;
    FRulerLines: TColor;
    FRulerMovingEdge: TColor;
    FRulerNumbers: TColor;
    FRulerSelection: TColor;
    FScrollBarThumb: TColor;
    FScrollBarThumbDrag: TColor;
    FScrollBarThumbHot: TColor;
    FScrollBarTrack: TColor;
    FSearchHighlighterBackground: TColor;
    FSearchHighlighterActive: TColor;
    FSearchHighlighterBorder: TColor;
    FSearchHighlighterForeground: TColor;
    FSearchInSelectionBackground: TColor;
    FSearchMapActiveLine: TColor;
    FSearchMapBackground: TColor;
    FSearchMapForeground: TColor;
    FSelectionBackground: TColor;
    FSelectionBackgroundUnfocused: TColor;
    FSelectionForeground: TColor;
    FSelectionForegroundUnfocused: TColor;
    FSelectionAlpha: Single;
    FSyncEditBackground: TColor;
    FSyncEditEditBorder: TColor;
    FSyncEditWordBorder: TColor;
    FWordWrapIndicatorArrow: TColor;
    FWordWrapIndicatorLines: TColor;
    /// <summary>The value taken as "default": a color equal to it is not written to the form file
    ///   (<see cref="MarkDefaults"/>).</summary>
    FBaseline: TTextEditorColors;
    function IsActiveLineBackgroundStored: Boolean;
    function IsActiveLineBackgroundUnfocusedStored: Boolean;
    function IsActiveLineForegroundStored: Boolean;
    function IsActiveLineForegroundUnfocusedStored: Boolean;
    function IsBookmarkLineBackgroundStored: Boolean;
    function IsCaretMultiEditBackgroundStored: Boolean;
    function IsCaretMultiEditForegroundStored: Boolean;
    function IsCaretNonBlinkingBackgroundStored: Boolean;
    function IsCaretNonBlinkingForegroundStored: Boolean;
    function IsCodeFoldingActiveLineBackgroundStored: Boolean;
    function IsCodeFoldingActiveLineBackgroundUnfocusedStored: Boolean;
    function IsCodeFoldingBackgroundStored: Boolean;
    function IsCodeFoldingCollapsedLineStored: Boolean;
    function IsCodeFoldingFoldingLineStored: Boolean;
    function IsCodeFoldingFoldingLineHighlightStored: Boolean;
    function IsCodeFoldingHintBackgroundStored: Boolean;
    function IsCodeFoldingHintBorderStored: Boolean;
    function IsCodeFoldingHintIndicatorBackgroundStored: Boolean;
    function IsCodeFoldingHintIndicatorBorderStored: Boolean;
    function IsCodeFoldingHintIndicatorMarkStored: Boolean;
    function IsCodeFoldingHintTextStored: Boolean;
    function IsCodeFoldingIndentStored: Boolean;
    function IsCodeFoldingIndentHighlightStored: Boolean;
    function IsCompletionProposalBackgroundStored: Boolean;
    function IsCompletionProposalBorderStored: Boolean;
    function IsCompletionProposalForegroundStored: Boolean;
    function IsCompletionProposalSelectedBackgroundStored: Boolean;
    function IsCompletionProposalSelectedTextStored: Boolean;
    function IsEditorAssemblerCommentBackgroundStored: Boolean;
    function IsEditorAssemblerCommentForegroundStored: Boolean;
    function IsEditorAssemblerReservedWordBackgroundStored: Boolean;
    function IsEditorAssemblerReservedWordForegroundStored: Boolean;
    function IsEditorAttributeBackgroundStored: Boolean;
    function IsEditorAttributeForegroundStored: Boolean;
    function IsEditorBackgroundStored: Boolean;
    function IsEditorCharacterBackgroundStored: Boolean;
    function IsEditorCharacterForegroundStored: Boolean;
    function IsEditorCommentBackgroundStored: Boolean;
    function IsEditorCommentForegroundStored: Boolean;
    function IsEditorCommentTagQuestionBackgroundStored: Boolean;
    function IsEditorCommentTagQuestionForegroundStored: Boolean;
    function IsEditorCommentTagBangBackgroundStored: Boolean;
    function IsEditorCommentTagBangForegroundStored: Boolean;
    function IsEditorCommentTagStarBackgroundStored: Boolean;
    function IsEditorCommentTagStarForegroundStored: Boolean;
    function IsEditorCommentTagTodoBackgroundStored: Boolean;
    function IsEditorCommentTagTodoForegroundStored: Boolean;
    function IsEditorDirectiveBackgroundStored: Boolean;
    function IsEditorDirectiveForegroundStored: Boolean;
    function IsEditorForegroundStored: Boolean;
    function IsEditorHexNumberBackgroundStored: Boolean;
    function IsEditorHexNumberForegroundStored: Boolean;
    function IsEditorHighlightedBlockBackgroundStored: Boolean;
    function IsEditorHighlightedBlockForegroundStored: Boolean;
    function IsEditorHighlightedBlockSymbolBackgroundStored: Boolean;
    function IsEditorHighlightedBlockSymbolForegroundStored: Boolean;
    function IsEditorLogicalOperatorBackgroundStored: Boolean;
    function IsEditorLogicalOperatorForegroundStored: Boolean;
    function IsEditorMethodBackgroundStored: Boolean;
    function IsEditorMethodForegroundStored: Boolean;
    function IsEditorMethodItalicBackgroundStored: Boolean;
    function IsEditorMethodItalicForegroundStored: Boolean;
    function IsEditorMethodNameBackgroundStored: Boolean;
    function IsEditorMethodNameForegroundStored: Boolean;
    function IsEditorNumberBackgroundStored: Boolean;
    function IsEditorNumberForegroundStored: Boolean;
    function IsEditorReservedWordBackgroundStored: Boolean;
    function IsEditorReservedWordForegroundStored: Boolean;
    function IsEditorStringBackgroundStored: Boolean;
    function IsEditorStringForegroundStored: Boolean;
    function IsEditorSymbolBackgroundStored: Boolean;
    function IsEditorSymbolForegroundStored: Boolean;
    function IsEditorValueBackgroundStored: Boolean;
    function IsEditorValueForegroundStored: Boolean;
    function IsEditorWebLinkBackgroundStored: Boolean;
    function IsEditorWebLinkForegroundStored: Boolean;
    function IsLeftMarginActiveLineBackgroundStored: Boolean;
    function IsLeftMarginActiveLineBackgroundUnfocusedStored: Boolean;
    function IsLeftMarginActiveLineNumberStored: Boolean;
    function IsLeftMarginBackgroundStored: Boolean;
    function IsLeftMarginBookmarkPanelBackgroundStored: Boolean;
    function IsLeftMarginBorderStored: Boolean;
    function IsLeftMarginLineNumberLineStored: Boolean;
    function IsLeftMarginLineNumbersStored: Boolean;
    function IsLeftMarginLineStateModifiedStored: Boolean;
    function IsLeftMarginLineStateNormalStored: Boolean;
    function IsMatchingPairMatchedStored: Boolean;
    function IsMatchingPairUnderlineStored: Boolean;
    function IsMatchingPairUnmatchedStored: Boolean;
    function IsMinimapBackgroundStored: Boolean;
    function IsMinimapBookmarkStored: Boolean;
    function IsMinimapSearchResultStored: Boolean;
    function IsMinimapSelectionStored: Boolean;
    function IsMinimapVisibleRowsStored: Boolean;
    function IsRightMarginStored: Boolean;
    function IsRightMovingEdgeStored: Boolean;
    function IsRulerBackgroundStored: Boolean;
    function IsRulerBorderStored: Boolean;
    function IsRulerLinesStored: Boolean;
    function IsRulerMovingEdgeStored: Boolean;
    function IsRulerNumbersStored: Boolean;
    function IsRulerSelectionStored: Boolean;
    function IsScrollBarThumbStored: Boolean;
    function IsScrollBarThumbDragStored: Boolean;
    function IsScrollBarThumbHotStored: Boolean;
    function IsScrollBarTrackStored: Boolean;
    function IsSearchHighlighterBackgroundStored: Boolean;
    function IsSearchHighlighterActiveStored: Boolean;
    function IsSearchHighlighterBorderStored: Boolean;
    function IsSearchHighlighterForegroundStored: Boolean;
    function IsSearchInSelectionBackgroundStored: Boolean;
    function IsSearchMapActiveLineStored: Boolean;
    function IsSearchMapBackgroundStored: Boolean;
    function IsSearchMapForegroundStored: Boolean;
    function IsSelectionBackgroundStored: Boolean;
    function IsSelectionBackgroundUnfocusedStored: Boolean;
    function IsSelectionForegroundStored: Boolean;
    function IsSelectionForegroundUnfocusedStored: Boolean;
    function IsSyncEditBackgroundStored: Boolean;
    function IsSyncEditEditBorderStored: Boolean;
    function IsSyncEditWordBorderStored: Boolean;
    function IsWordWrapIndicatorArrowStored: Boolean;
    function IsWordWrapIndicatorLinesStored: Boolean;
    function IsSelectionAlphaStored: Boolean;
    constructor CreateBaseline(const ASource: TTextEditorColors);
    function SetColorDef(const AColor: TColor; const ADefault: TColor): TColor; inline;
    procedure DoChange;
    procedure SetActiveLineBackground(const AValue: TColor);
    procedure SetActiveLineBackgroundUnfocused(const AValue: TColor);
    procedure SetActiveLineForeground(const AValue: TColor);
    procedure SetActiveLineForegroundUnfocused(const AValue: TColor);
    procedure SetBookmarkLineBackground(const AValue: TColor);
    procedure SetCaretMultiEditBackground(const AValue: TColor);
    procedure SetCaretMultiEditForeground(const AValue: TColor);
    procedure SetCaretNonBlinkingBackground(const AValue: TColor);
    procedure SetCaretNonBlinkingForeground(const AValue: TColor);
    procedure SetCodeFoldingActiveLineBackground(const AValue: TColor);
    procedure SetCodeFoldingActiveLineBackgroundUnfocused(const AValue: TColor);
    procedure SetCodeFoldingBackground(const AValue: TColor);
    procedure SetCodeFoldingCollapsedLine(const AValue: TColor);
    procedure SetCodeFoldingFoldingLine(const AValue: TColor);
    procedure SetCodeFoldingFoldingLineHighlight(const AValue: TColor);
    procedure SetCodeFoldingHintBackground(const AValue: TColor);
    procedure SetCodeFoldingHintBorder(const AValue: TColor);
    procedure SetCodeFoldingHintIndicatorBackground(const AValue: TColor);
    procedure SetCodeFoldingHintIndicatorBorder(const AValue: TColor);
    procedure SetCodeFoldingHintIndicatorMark(const AValue: TColor);
    procedure SetCodeFoldingHintText(const AValue: TColor);
    procedure SetCodeFoldingIndent(const AValue: TColor);
    procedure SetCodeFoldingIndentHighlight(const AValue: TColor);
    procedure SetCompletionProposalBackground(const AValue: TColor);
    procedure SetCompletionProposalBorder(const AValue: TColor);
    procedure SetCompletionProposalForeground(const AValue: TColor);
    procedure SetCompletionProposalSelectedBackground(const AValue: TColor);
    procedure SetCompletionProposalSelectedText(const AValue: TColor);
    procedure SetEditorAssemblerCommentBackground(const AValue: TColor);
    procedure SetEditorAssemblerCommentForeground(const AValue: TColor);
    procedure SetEditorAssemblerReservedWordBackground(const AValue: TColor);
    procedure SetEditorAssemblerReservedWordForeground(const AValue: TColor);
    procedure SetEditorAttributeBackground(const AValue: TColor);
    procedure SetEditorAttributeForeground(const AValue: TColor);
    procedure SetEditorBackground(const AValue: TColor);
    procedure SetEditorCharacterBackground(const AValue: TColor);
    procedure SetEditorCharacterForeground(const AValue: TColor);
    procedure SetEditorCommentBackground(const AValue: TColor);
    procedure SetEditorCommentForeground(const AValue: TColor);
    procedure SetEditorCommentTagQuestionBackground(const AValue: TColor);
    procedure SetEditorCommentTagQuestionForeground(const AValue: TColor);
    procedure SetEditorCommentTagBangBackground(const AValue: TColor);
    procedure SetEditorCommentTagBangForeground(const AValue: TColor);
    procedure SetEditorCommentTagStarBackground(const AValue: TColor);
    procedure SetEditorCommentTagStarForeground(const AValue: TColor);
    procedure SetEditorCommentTagTodoBackground(const AValue: TColor);
    procedure SetEditorCommentTagTodoForeground(const AValue: TColor);
    procedure SetEditorDirectiveBackground(const AValue: TColor);
    procedure SetEditorDirectiveForeground(const AValue: TColor);
    procedure SetEditorForeground(const AValue: TColor);
    procedure SetEditorHexNumberBackground(const AValue: TColor);
    procedure SetEditorHexNumberForeground(const AValue: TColor);
    procedure SetEditorHighlightedBlockBackground(const AValue: TColor);
    procedure SetEditorHighlightedBlockForeground(const AValue: TColor);
    procedure SetEditorHighlightedBlockSymbolBackground(const AValue: TColor);
    procedure SetEditorHighlightedBlockSymbolForeground(const AValue: TColor);
    procedure SetEditorLogicalOperatorBackground(const AValue: TColor);
    procedure SetEditorLogicalOperatorForeground(const AValue: TColor);
    procedure SetEditorMethodBackground(const AValue: TColor);
    procedure SetEditorMethodForeground(const AValue: TColor);
    procedure SetEditorMethodItalicBackground(const AValue: TColor);
    procedure SetEditorMethodItalicForeground(const AValue: TColor);
    procedure SetEditorMethodNameBackground(const AValue: TColor);
    procedure SetEditorMethodNameForeground(const AValue: TColor);
    procedure SetEditorNumberBackground(const AValue: TColor);
    procedure SetEditorNumberForeground(const AValue: TColor);
    procedure SetEditorReservedWordBackground(const AValue: TColor);
    procedure SetEditorReservedWordForeground(const AValue: TColor);
    procedure SetEditorStringBackground(const AValue: TColor);
    procedure SetEditorStringForeground(const AValue: TColor);
    procedure SetEditorSymbolBackground(const AValue: TColor);
    procedure SetEditorSymbolForeground(const AValue: TColor);
    procedure SetEditorValueBackground(const AValue: TColor);
    procedure SetEditorValueForeground(const AValue: TColor);
    procedure SetEditorWebLinkBackground(const AValue: TColor);
    procedure SetEditorWebLinkForeground(const AValue: TColor);
    procedure SetLeftMarginActiveLineBackground(const AValue: TColor);
    procedure SetLeftMarginActiveLineBackgroundUnfocused(const AValue: TColor);
    procedure SetLeftMarginActiveLineNumber(const AValue: TColor);
    procedure SetLeftMarginBackground(const AValue: TColor);
    procedure SetLeftMarginBookmarkPanelBackground(const AValue: TColor);
    procedure SetLeftMarginBorder(const AValue: TColor);
    procedure SetLeftMarginLineNumberLine(const AValue: TColor);
    procedure SetLeftMarginLineNumbers(const AValue: TColor);
    procedure SetLeftMarginLineStateModified(const AValue: TColor);
    procedure SetLeftMarginLineStateNormal(const AValue: TColor);
    procedure SetMatchingPairMatched(const AValue: TColor);
    procedure SetMatchingPairUnderline(const AValue: TColor);
    procedure SetMatchingPairUnmatched(const AValue: TColor);
    procedure SetMinimapBackground(const AValue: TColor);
    procedure SetMinimapBookmark(const AValue: TColor);
    procedure SetMinimapSearchResult(const AValue: TColor);
    procedure SetMinimapSelection(const AValue: TColor);
    procedure SetMinimapVisibleRows(const AValue: TColor);
    procedure SetRightMargin(const AValue: TColor);
    procedure SetRightMovingEdge(const AValue: TColor);
    procedure SetRulerBackground(const AValue: TColor);
    procedure SetRulerBorder(const AValue: TColor);
    procedure SetRulerLines(const AValue: TColor);
    procedure SetRulerMovingEdge(const AValue: TColor);
    procedure SetRulerNumbers(const AValue: TColor);
    procedure SetRulerSelection(const AValue: TColor);
    procedure SetScrollBarThumb(const AValue: TColor);
    procedure SetScrollBarThumbDrag(const AValue: TColor);
    procedure SetScrollBarThumbHot(const AValue: TColor);
    procedure SetScrollBarTrack(const AValue: TColor);
    procedure SetSearchHighlighterBackground(const AValue: TColor);
    procedure SetSearchHighlighterActive(const AValue: TColor);
    procedure SetSearchHighlighterBorder(const AValue: TColor);
    procedure SetSearchHighlighterForeground(const AValue: TColor);
    procedure SetSearchInSelectionBackground(const AValue: TColor);
    procedure SetSearchMapActiveLine(const AValue: TColor);
    procedure SetSearchMapBackground(const AValue: TColor);
    procedure SetSearchMapForeground(const AValue: TColor);
    procedure SetSelectionBackground(const AValue: TColor);
    procedure SetSelectionBackgroundUnfocused(const AValue: TColor);
    procedure SetSelectionForeground(const AValue: TColor);
    procedure SetSelectionForegroundUnfocused(const AValue: TColor);
    procedure SetSyncEditBackground(const AValue: TColor);
    procedure SetSyncEditEditBorder(const AValue: TColor);
    procedure SetSyncEditWordBorder(const AValue: TColor);
    procedure SetWordWrapIndicatorArrow(const AValue: TColor);
    procedure SetWordWrapIndicatorLines(const AValue: TColor);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    procedure SetDefaults;
    /// <summary>Takes the current value as "default": a color equal to it is not written to the form file.</summary>
    /// <remarks>
    ///   Warning: called after the editor has painted the colors from the theme. If the theme's colors are not
    ///   taken as default, a newly placed editor writes some 120 color lines to the form file, and opening that form
    ///   under another theme overwrites with the theme colors of design time.
    ///   If not called, the values of <see cref="SetDefaults"/> are the default.
    /// </remarks>
    procedure MarkDefaults;
    property InDesign: Boolean read FInDesign write FInDesign;
  published
    property ActiveLineBackground: TColor read FActiveLineBackground write SetActiveLineBackground stored IsActiveLineBackgroundStored;
    property ActiveLineBackgroundUnfocused: TColor read FActiveLineBackgroundUnfocused write SetActiveLineBackgroundUnfocused stored IsActiveLineBackgroundUnfocusedStored;
    property ActiveLineForeground: TColor read FActiveLineForeground write SetActiveLineForeground stored IsActiveLineForegroundStored;
    property ActiveLineForegroundUnfocused: TColor read FActiveLineForegroundUnfocused write SetActiveLineForegroundUnfocused stored IsActiveLineForegroundUnfocusedStored;
    property BookmarkLineBackground: TColor read FBookmarkLineBackground write SetBookmarkLineBackground stored IsBookmarkLineBackgroundStored;
    property CaretMultiEditBackground: TColor read FCaretMultiEditBackground write SetCaretMultiEditBackground stored IsCaretMultiEditBackgroundStored;
    property CaretMultiEditForeground: TColor read FCaretMultiEditForeground write SetCaretMultiEditForeground stored IsCaretMultiEditForegroundStored;
    property CaretNonBlinkingBackground: TColor read FCaretNonBlinkingBackground write SetCaretNonBlinkingBackground stored IsCaretNonBlinkingBackgroundStored;
    property CaretNonBlinkingForeground: TColor read FCaretNonBlinkingForeground write SetCaretNonBlinkingForeground stored IsCaretNonBlinkingForegroundStored;
    property CodeFoldingActiveLineBackground: TColor read FCodeFoldingActiveLineBackground write SetCodeFoldingActiveLineBackground stored IsCodeFoldingActiveLineBackgroundStored;
    property CodeFoldingActiveLineBackgroundUnfocused: TColor read FCodeFoldingActiveLineBackgroundUnfocused write SetCodeFoldingActiveLineBackgroundUnfocused stored IsCodeFoldingActiveLineBackgroundUnfocusedStored;
    property CodeFoldingBackground: TColor read FCodeFoldingBackground write SetCodeFoldingBackground stored IsCodeFoldingBackgroundStored;
    property CodeFoldingCollapsedLine: TColor read FCodeFoldingCollapsedLine write SetCodeFoldingCollapsedLine stored IsCodeFoldingCollapsedLineStored;
    property CodeFoldingFoldingLine: TColor read FCodeFoldingFoldingLine write SetCodeFoldingFoldingLine stored IsCodeFoldingFoldingLineStored;
    property CodeFoldingFoldingLineHighlight: TColor read FCodeFoldingFoldingLineHighlight write SetCodeFoldingFoldingLineHighlight stored IsCodeFoldingFoldingLineHighlightStored;
    property CodeFoldingHintBackground: TColor read FCodeFoldingHintBackground write SetCodeFoldingHintBackground stored IsCodeFoldingHintBackgroundStored;
    property CodeFoldingHintBorder: TColor read FCodeFoldingHintBorder write SetCodeFoldingHintBorder stored IsCodeFoldingHintBorderStored;
    property CodeFoldingHintIndicatorBackground: TColor read FCodeFoldingHintIndicatorBackground write SetCodeFoldingHintIndicatorBackground stored IsCodeFoldingHintIndicatorBackgroundStored;
    property CodeFoldingHintIndicatorBorder: TColor read FCodeFoldingHintIndicatorBorder write SetCodeFoldingHintIndicatorBorder stored IsCodeFoldingHintIndicatorBorderStored;
    property CodeFoldingHintIndicatorMark: TColor read FCodeFoldingHintIndicatorMark write SetCodeFoldingHintIndicatorMark stored IsCodeFoldingHintIndicatorMarkStored;
    property CodeFoldingHintText: TColor read FCodeFoldingHintText write SetCodeFoldingHintText stored IsCodeFoldingHintTextStored;
    property CodeFoldingIndent: TColor read FCodeFoldingIndent write SetCodeFoldingIndent stored IsCodeFoldingIndentStored;
    property CodeFoldingIndentHighlight: TColor read FCodeFoldingIndentHighlight write SetCodeFoldingIndentHighlight stored IsCodeFoldingIndentHighlightStored;
    property CompletionProposalBackground: TColor read FCompletionProposalBackground write SetCompletionProposalBackground stored IsCompletionProposalBackgroundStored;
    property CompletionProposalBorder: TColor read FCompletionProposalBorder write SetCompletionProposalBorder stored IsCompletionProposalBorderStored;
    property CompletionProposalForeground: TColor read FCompletionProposalForeground write SetCompletionProposalForeground stored IsCompletionProposalForegroundStored;
    property CompletionProposalSelectedBackground: TColor read FCompletionProposalSelectedBackground write SetCompletionProposalSelectedBackground stored IsCompletionProposalSelectedBackgroundStored;
    property CompletionProposalSelectedText: TColor read FCompletionProposalSelectedText write SetCompletionProposalSelectedText stored IsCompletionProposalSelectedTextStored;
    property EditorAssemblerCommentBackground: TColor read FEditorAssemblerCommentBackground write SetEditorAssemblerCommentBackground stored IsEditorAssemblerCommentBackgroundStored;
    property EditorAssemblerCommentForeground: TColor read FEditorAssemblerCommentForeground write SetEditorAssemblerCommentForeground stored IsEditorAssemblerCommentForegroundStored;
    property EditorAssemblerReservedWordBackground: TColor read FEditorAssemblerReservedWordBackground write SetEditorAssemblerReservedWordBackground stored IsEditorAssemblerReservedWordBackgroundStored;
    property EditorAssemblerReservedWordForeground: TColor read FEditorAssemblerReservedWordForeground write SetEditorAssemblerReservedWordForeground stored IsEditorAssemblerReservedWordForegroundStored;
    property EditorAttributeBackground: TColor read FEditorAttributeBackground write SetEditorAttributeBackground stored IsEditorAttributeBackgroundStored;
    property EditorAttributeForeground: TColor read FEditorAttributeForeground write SetEditorAttributeForeground stored IsEditorAttributeForegroundStored;
    property EditorBackground: TColor read FEditorBackground write SetEditorBackground stored IsEditorBackgroundStored;
    property EditorCharacterBackground: TColor read FEditorCharacterBackground write SetEditorCharacterBackground stored IsEditorCharacterBackgroundStored;
    property EditorCharacterForeground: TColor read FEditorCharacterForeground write SetEditorCharacterForeground stored IsEditorCharacterForegroundStored;
    property EditorCommentBackground: TColor read FEditorCommentBackground write SetEditorCommentBackground stored IsEditorCommentBackgroundStored;
    property EditorCommentForeground: TColor read FEditorCommentForeground write SetEditorCommentForeground stored IsEditorCommentForegroundStored;
    // comment tags (--! / --? / --* / --TODO): highlight color by the first character right after the comment marker
    property EditorCommentTagQuestionBackground: TColor read FEditorCommentTagQuestionBackground write SetEditorCommentTagQuestionBackground stored IsEditorCommentTagQuestionBackgroundStored;
    property EditorCommentTagQuestionForeground: TColor read FEditorCommentTagQuestionForeground write SetEditorCommentTagQuestionForeground stored IsEditorCommentTagQuestionForegroundStored;
    property EditorCommentTagBangBackground: TColor read FEditorCommentTagBangBackground write SetEditorCommentTagBangBackground stored IsEditorCommentTagBangBackgroundStored;
    property EditorCommentTagBangForeground: TColor read FEditorCommentTagBangForeground write SetEditorCommentTagBangForeground stored IsEditorCommentTagBangForegroundStored;
    property EditorCommentTagStarBackground: TColor read FEditorCommentTagStarBackground write SetEditorCommentTagStarBackground stored IsEditorCommentTagStarBackgroundStored;
    property EditorCommentTagStarForeground: TColor read FEditorCommentTagStarForeground write SetEditorCommentTagStarForeground stored IsEditorCommentTagStarForegroundStored;
    property EditorCommentTagTodoBackground: TColor read FEditorCommentTagTodoBackground write SetEditorCommentTagTodoBackground stored IsEditorCommentTagTodoBackgroundStored;
    property EditorCommentTagTodoForeground: TColor read FEditorCommentTagTodoForeground write SetEditorCommentTagTodoForeground stored IsEditorCommentTagTodoForegroundStored;
    property EditorDirectiveBackground: TColor read FEditorDirectiveBackground write SetEditorDirectiveBackground stored IsEditorDirectiveBackgroundStored;
    property EditorDirectiveForeground: TColor read FEditorDirectiveForeground write SetEditorDirectiveForeground stored IsEditorDirectiveForegroundStored;
    property EditorForeground: TColor read FEditorForeground write SetEditorForeground stored IsEditorForegroundStored;
    property EditorHexNumberBackground: TColor read FEditorHexNumberBackground write SetEditorHexNumberBackground stored IsEditorHexNumberBackgroundStored;
    property EditorHexNumberForeground: TColor read FEditorHexNumberForeground write SetEditorHexNumberForeground stored IsEditorHexNumberForegroundStored;
    property EditorHighlightedBlockBackground: TColor read FEditorHighlightedBlockBackground write SetEditorHighlightedBlockBackground stored IsEditorHighlightedBlockBackgroundStored;
    property EditorHighlightedBlockForeground: TColor read FEditorHighlightedBlockForeground write SetEditorHighlightedBlockForeground stored IsEditorHighlightedBlockForegroundStored;
    property EditorHighlightedBlockSymbolBackground: TColor read FEditorHighlightedBlockSymbolBackground write SetEditorHighlightedBlockSymbolBackground stored IsEditorHighlightedBlockSymbolBackgroundStored;
    property EditorHighlightedBlockSymbolForeground: TColor read FEditorHighlightedBlockSymbolForeground write SetEditorHighlightedBlockSymbolForeground stored IsEditorHighlightedBlockSymbolForegroundStored;
    property EditorLogicalOperatorBackground: TColor read FEditorLogicalOperatorBackground write SetEditorLogicalOperatorBackground stored IsEditorLogicalOperatorBackgroundStored;
    property EditorLogicalOperatorForeground: TColor read FEditorLogicalOperatorForeground write SetEditorLogicalOperatorForeground stored IsEditorLogicalOperatorForegroundStored;
    property EditorMethodBackground: TColor read FEditorMethodBackground write SetEditorMethodBackground stored IsEditorMethodBackgroundStored;
    property EditorMethodForeground: TColor read FEditorMethodForeground write SetEditorMethodForeground stored IsEditorMethodForegroundStored;
    property EditorMethodItalicBackground: TColor read FEditorMethodItalicBackground write SetEditorMethodItalicBackground stored IsEditorMethodItalicBackgroundStored;
    property EditorMethodItalicForeground: TColor read FEditorMethodItalicForeground write SetEditorMethodItalicForeground stored IsEditorMethodItalicForegroundStored;
    property EditorMethodNameBackground: TColor read FEditorMethodNameBackground write SetEditorMethodNameBackground stored IsEditorMethodNameBackgroundStored;
    property EditorMethodNameForeground: TColor read FEditorMethodNameForeground write SetEditorMethodNameForeground stored IsEditorMethodNameForegroundStored;
    property EditorNumberBackground: TColor read FEditorNumberBackground write SetEditorNumberBackground stored IsEditorNumberBackgroundStored;
    property EditorNumberForeground: TColor read FEditorNumberForeground write SetEditorNumberForeground stored IsEditorNumberForegroundStored;
    property EditorReservedWordBackground: TColor read FEditorReservedWordBackground write SetEditorReservedWordBackground stored IsEditorReservedWordBackgroundStored;
    property EditorReservedWordForeground: TColor read FEditorReservedWordForeground write SetEditorReservedWordForeground stored IsEditorReservedWordForegroundStored;
    property EditorStringBackground: TColor read FEditorStringBackground write SetEditorStringBackground stored IsEditorStringBackgroundStored;
    property EditorStringForeground: TColor read FEditorStringForeground write SetEditorStringForeground stored IsEditorStringForegroundStored;
    property EditorSymbolBackground: TColor read FEditorSymbolBackground write SetEditorSymbolBackground stored IsEditorSymbolBackgroundStored;
    property EditorSymbolForeground: TColor read FEditorSymbolForeground write SetEditorSymbolForeground stored IsEditorSymbolForegroundStored;
    property EditorValueBackground: TColor read FEditorValueBackground write SetEditorValueBackground stored IsEditorValueBackgroundStored;
    property EditorValueForeground: TColor read FEditorValueForeground write SetEditorValueForeground stored IsEditorValueForegroundStored;
    property EditorWebLinkBackground: TColor read FEditorWebLinkBackground write SetEditorWebLinkBackground stored IsEditorWebLinkBackgroundStored;
    property EditorWebLinkForeground: TColor read FEditorWebLinkForeground write SetEditorWebLinkForeground stored IsEditorWebLinkForegroundStored;
    property LeftMarginActiveLineBackground: TColor read FLeftMarginActiveLineBackground write SetLeftMarginActiveLineBackground stored IsLeftMarginActiveLineBackgroundStored;
    property LeftMarginActiveLineBackgroundUnfocused: TColor read FLeftMarginActiveLineBackgroundUnfocused write SetLeftMarginActiveLineBackgroundUnfocused stored IsLeftMarginActiveLineBackgroundUnfocusedStored;
    property LeftMarginActiveLineNumber: TColor read FLeftMarginActiveLineNumber write SetLeftMarginActiveLineNumber stored IsLeftMarginActiveLineNumberStored;
    property LeftMarginBackground: TColor read FLeftMarginBackground write SetLeftMarginBackground stored IsLeftMarginBackgroundStored;
    property LeftMarginBookmarkPanelBackground: TColor read FLeftMarginBookmarkPanelBackground write SetLeftMarginBookmarkPanelBackground stored IsLeftMarginBookmarkPanelBackgroundStored;
    property LeftMarginBorder: TColor read FLeftMarginBorder write SetLeftMarginBorder stored IsLeftMarginBorderStored;
    property LeftMarginLineNumberLine: TColor read FLeftMarginLineNumberLine write SetLeftMarginLineNumberLine stored IsLeftMarginLineNumberLineStored;
    property LeftMarginLineNumbers: TColor read FLeftMarginLineNumbers write SetLeftMarginLineNumbers stored IsLeftMarginLineNumbersStored;
    property LeftMarginLineStateModified: TColor read FLeftMarginLineStateModified write SetLeftMarginLineStateModified stored IsLeftMarginLineStateModifiedStored;
    property LeftMarginLineStateNormal: TColor read FLeftMarginLineStateNormal write SetLeftMarginLineStateNormal stored IsLeftMarginLineStateNormalStored;
    property MatchingPairMatched: TColor read FMatchingPairMatched write SetMatchingPairMatched stored IsMatchingPairMatchedStored;
    property MatchingPairUnderline: TColor read FMatchingPairUnderline write SetMatchingPairUnderline stored IsMatchingPairUnderlineStored;
    property MatchingPairUnmatched: TColor read FMatchingPairUnmatched write SetMatchingPairUnmatched stored IsMatchingPairUnmatchedStored;
    property MinimapBackground: TColor read FMinimapBackground write SetMinimapBackground stored IsMinimapBackgroundStored;
    property MinimapBookmark: TColor read FMinimapBookmark write SetMinimapBookmark stored IsMinimapBookmarkStored;
    property MinimapSearchResult: TColor read FMinimapSearchResult write SetMinimapSearchResult stored IsMinimapSearchResultStored;
    property MinimapSelection: TColor read FMinimapSelection write SetMinimapSelection stored IsMinimapSelectionStored;
    property MinimapVisibleRows: TColor read FMinimapVisibleRows write SetMinimapVisibleRows stored IsMinimapVisibleRowsStored;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property RightMargin: TColor read FRightMargin write SetRightMargin stored IsRightMarginStored;
    property RightMovingEdge: TColor read FRightMovingEdge write SetRightMovingEdge stored IsRightMovingEdgeStored;
    property RulerBackground: TColor read FRulerBackground write SetRulerBackground stored IsRulerBackgroundStored;
    property RulerBorder: TColor read FRulerBorder write SetRulerBorder stored IsRulerBorderStored;
    property RulerLines: TColor read FRulerLines write SetRulerLines stored IsRulerLinesStored;
    property RulerMovingEdge: TColor read FRulerMovingEdge write SetRulerMovingEdge stored IsRulerMovingEdgeStored;
    property RulerNumbers: TColor read FRulerNumbers write SetRulerNumbers stored IsRulerNumbersStored;
    property RulerSelection: TColor read FRulerSelection write SetRulerSelection stored IsRulerSelectionStored;
    property ScrollBarThumb: TColor read FScrollBarThumb write SetScrollBarThumb stored IsScrollBarThumbStored;
    property ScrollBarThumbDrag: TColor read FScrollBarThumbDrag write SetScrollBarThumbDrag stored IsScrollBarThumbDragStored;
    property ScrollBarThumbHot: TColor read FScrollBarThumbHot write SetScrollBarThumbHot stored IsScrollBarThumbHotStored;
    property ScrollBarTrack: TColor read FScrollBarTrack write SetScrollBarTrack stored IsScrollBarTrackStored;
    property SearchHighlighterBackground: TColor read FSearchHighlighterBackground write SetSearchHighlighterBackground stored IsSearchHighlighterBackgroundStored;
    /// <summary>Background painted only on the match currently stood on, to tell it from the rest.</summary>
    /// <remarks>Warning: with <c>SysNone</c> (default) <see cref="SearchHighlighterBackground"/> is used as is:
    ///   screens of apps that do not know this color do not change.</remarks>
    property SearchHighlighterActive: TColor read FSearchHighlighterActive write SetSearchHighlighterActive stored IsSearchHighlighterActiveStored;
    property SearchHighlighterBorder: TColor read FSearchHighlighterBorder write SetSearchHighlighterBorder stored IsSearchHighlighterBorderStored;
    property SearchHighlighterForeground: TColor read FSearchHighlighterForeground write SetSearchHighlighterForeground stored IsSearchHighlighterForegroundStored;
    property SearchInSelectionBackground: TColor read FSearchInSelectionBackground write SetSearchInSelectionBackground stored IsSearchInSelectionBackgroundStored;
    property SearchMapActiveLine: TColor read FSearchMapActiveLine write SetSearchMapActiveLine stored IsSearchMapActiveLineStored;
    property SearchMapBackground: TColor read FSearchMapBackground write SetSearchMapBackground stored IsSearchMapBackgroundStored;
    property SearchMapForeground: TColor read FSearchMapForeground write SetSearchMapForeground stored IsSearchMapForegroundStored;
    property SelectionBackground: TColor read FSelectionBackground write SetSelectionBackground stored IsSelectionBackgroundStored;
    property SelectionBackgroundUnfocused: TColor read FSelectionBackgroundUnfocused write SetSelectionBackgroundUnfocused stored IsSelectionBackgroundUnfocusedStored;
    property SelectionForeground: TColor read FSelectionForeground write SetSelectionForeground stored IsSelectionForegroundStored;
    property SelectionForegroundUnfocused: TColor read FSelectionForegroundUnfocused write SetSelectionForegroundUnfocused stored IsSelectionForegroundUnfocusedStored;
    /// <summary>Selection background alpha (0..1). 1.0 (default) = opaque. With 0&lt;value&lt;1 the D2D selection band
    ///   is translucent, so text shows through like a highlighter. With SelectionForeground=SysNone the syntax
    ///   colors are kept.</summary>
    property SelectionAlpha: Single read FSelectionAlpha write FSelectionAlpha stored IsSelectionAlphaStored;
    property SyncEditBackground: TColor read FSyncEditBackground write SetSyncEditBackground stored IsSyncEditBackgroundStored;
    property SyncEditEditBorder: TColor read FSyncEditEditBorder write SetSyncEditEditBorder stored IsSyncEditEditBorderStored;
    property SyncEditWordBorder: TColor read FSyncEditWordBorder write SetSyncEditWordBorder stored IsSyncEditWordBorderStored;
    property WordWrapIndicatorArrow: TColor read FWordWrapIndicatorArrow write SetWordWrapIndicatorArrow stored IsWordWrapIndicatorArrowStored;
    property WordWrapIndicatorLines: TColor read FWordWrapIndicatorLines write SetWordWrapIndicatorLines stored IsWordWrapIndicatorLinesStored;
  end;

implementation

uses
  Vcl.TextEditor.Utils;

constructor TTextEditorColors.Create;
begin
  inherited Create;

  SetDefaults;
  FBaseline := TTextEditorColors.CreateBaseline(Self);
end;

constructor TTextEditorColors.CreateBaseline(const ASource: TTextEditorColors);
begin
  inherited Create;

  Assign(ASource);
end;

destructor TTextEditorColors.Destroy;
begin
  FBaseline.Free;

  inherited;
end;

procedure TTextEditorColors.MarkDefaults;
begin
  FBaseline.Assign(Self);
end;

function TTextEditorColors.IsActiveLineBackgroundStored: Boolean;
begin
  Result := FActiveLineBackground <> FBaseline.FActiveLineBackground;
end;

function TTextEditorColors.IsActiveLineBackgroundUnfocusedStored: Boolean;
begin
  Result := FActiveLineBackgroundUnfocused <> FBaseline.FActiveLineBackgroundUnfocused;
end;

function TTextEditorColors.IsActiveLineForegroundStored: Boolean;
begin
  Result := FActiveLineForeground <> FBaseline.FActiveLineForeground;
end;

function TTextEditorColors.IsActiveLineForegroundUnfocusedStored: Boolean;
begin
  Result := FActiveLineForegroundUnfocused <> FBaseline.FActiveLineForegroundUnfocused;
end;

function TTextEditorColors.IsBookmarkLineBackgroundStored: Boolean;
begin
  Result := FBookmarkLineBackground <> FBaseline.FBookmarkLineBackground;
end;

function TTextEditorColors.IsCaretMultiEditBackgroundStored: Boolean;
begin
  Result := FCaretMultiEditBackground <> FBaseline.FCaretMultiEditBackground;
end;

function TTextEditorColors.IsCaretMultiEditForegroundStored: Boolean;
begin
  Result := FCaretMultiEditForeground <> FBaseline.FCaretMultiEditForeground;
end;

function TTextEditorColors.IsCaretNonBlinkingBackgroundStored: Boolean;
begin
  Result := FCaretNonBlinkingBackground <> FBaseline.FCaretNonBlinkingBackground;
end;

function TTextEditorColors.IsCaretNonBlinkingForegroundStored: Boolean;
begin
  Result := FCaretNonBlinkingForeground <> FBaseline.FCaretNonBlinkingForeground;
end;

function TTextEditorColors.IsCodeFoldingActiveLineBackgroundStored: Boolean;
begin
  Result := FCodeFoldingActiveLineBackground <> FBaseline.FCodeFoldingActiveLineBackground;
end;

function TTextEditorColors.IsCodeFoldingActiveLineBackgroundUnfocusedStored: Boolean;
begin
  Result := FCodeFoldingActiveLineBackgroundUnfocused <> FBaseline.FCodeFoldingActiveLineBackgroundUnfocused;
end;

function TTextEditorColors.IsCodeFoldingBackgroundStored: Boolean;
begin
  Result := FCodeFoldingBackground <> FBaseline.FCodeFoldingBackground;
end;

function TTextEditorColors.IsCodeFoldingCollapsedLineStored: Boolean;
begin
  Result := FCodeFoldingCollapsedLine <> FBaseline.FCodeFoldingCollapsedLine;
end;

function TTextEditorColors.IsCodeFoldingFoldingLineStored: Boolean;
begin
  Result := FCodeFoldingFoldingLine <> FBaseline.FCodeFoldingFoldingLine;
end;

function TTextEditorColors.IsCodeFoldingFoldingLineHighlightStored: Boolean;
begin
  Result := FCodeFoldingFoldingLineHighlight <> FBaseline.FCodeFoldingFoldingLineHighlight;
end;

function TTextEditorColors.IsCodeFoldingHintBackgroundStored: Boolean;
begin
  Result := FCodeFoldingHintBackground <> FBaseline.FCodeFoldingHintBackground;
end;

function TTextEditorColors.IsCodeFoldingHintBorderStored: Boolean;
begin
  Result := FCodeFoldingHintBorder <> FBaseline.FCodeFoldingHintBorder;
end;

function TTextEditorColors.IsCodeFoldingHintIndicatorBackgroundStored: Boolean;
begin
  Result := FCodeFoldingHintIndicatorBackground <> FBaseline.FCodeFoldingHintIndicatorBackground;
end;

function TTextEditorColors.IsCodeFoldingHintIndicatorBorderStored: Boolean;
begin
  Result := FCodeFoldingHintIndicatorBorder <> FBaseline.FCodeFoldingHintIndicatorBorder;
end;

function TTextEditorColors.IsCodeFoldingHintIndicatorMarkStored: Boolean;
begin
  Result := FCodeFoldingHintIndicatorMark <> FBaseline.FCodeFoldingHintIndicatorMark;
end;

function TTextEditorColors.IsCodeFoldingHintTextStored: Boolean;
begin
  Result := FCodeFoldingHintText <> FBaseline.FCodeFoldingHintText;
end;

function TTextEditorColors.IsCodeFoldingIndentStored: Boolean;
begin
  Result := FCodeFoldingIndent <> FBaseline.FCodeFoldingIndent;
end;

function TTextEditorColors.IsCodeFoldingIndentHighlightStored: Boolean;
begin
  Result := FCodeFoldingIndentHighlight <> FBaseline.FCodeFoldingIndentHighlight;
end;

function TTextEditorColors.IsCompletionProposalBackgroundStored: Boolean;
begin
  Result := FCompletionProposalBackground <> FBaseline.FCompletionProposalBackground;
end;

function TTextEditorColors.IsCompletionProposalBorderStored: Boolean;
begin
  Result := FCompletionProposalBorder <> FBaseline.FCompletionProposalBorder;
end;

function TTextEditorColors.IsCompletionProposalForegroundStored: Boolean;
begin
  Result := FCompletionProposalForeground <> FBaseline.FCompletionProposalForeground;
end;

function TTextEditorColors.IsCompletionProposalSelectedBackgroundStored: Boolean;
begin
  Result := FCompletionProposalSelectedBackground <> FBaseline.FCompletionProposalSelectedBackground;
end;

function TTextEditorColors.IsCompletionProposalSelectedTextStored: Boolean;
begin
  Result := FCompletionProposalSelectedText <> FBaseline.FCompletionProposalSelectedText;
end;

function TTextEditorColors.IsEditorAssemblerCommentBackgroundStored: Boolean;
begin
  Result := FEditorAssemblerCommentBackground <> FBaseline.FEditorAssemblerCommentBackground;
end;

function TTextEditorColors.IsEditorAssemblerCommentForegroundStored: Boolean;
begin
  Result := FEditorAssemblerCommentForeground <> FBaseline.FEditorAssemblerCommentForeground;
end;

function TTextEditorColors.IsEditorAssemblerReservedWordBackgroundStored: Boolean;
begin
  Result := FEditorAssemblerReservedWordBackground <> FBaseline.FEditorAssemblerReservedWordBackground;
end;

function TTextEditorColors.IsEditorAssemblerReservedWordForegroundStored: Boolean;
begin
  Result := FEditorAssemblerReservedWordForeground <> FBaseline.FEditorAssemblerReservedWordForeground;
end;

function TTextEditorColors.IsEditorAttributeBackgroundStored: Boolean;
begin
  Result := FEditorAttributeBackground <> FBaseline.FEditorAttributeBackground;
end;

function TTextEditorColors.IsEditorAttributeForegroundStored: Boolean;
begin
  Result := FEditorAttributeForeground <> FBaseline.FEditorAttributeForeground;
end;

function TTextEditorColors.IsEditorBackgroundStored: Boolean;
begin
  Result := FEditorBackground <> FBaseline.FEditorBackground;
end;

function TTextEditorColors.IsEditorCharacterBackgroundStored: Boolean;
begin
  Result := FEditorCharacterBackground <> FBaseline.FEditorCharacterBackground;
end;

function TTextEditorColors.IsEditorCharacterForegroundStored: Boolean;
begin
  Result := FEditorCharacterForeground <> FBaseline.FEditorCharacterForeground;
end;

function TTextEditorColors.IsEditorCommentBackgroundStored: Boolean;
begin
  Result := FEditorCommentBackground <> FBaseline.FEditorCommentBackground;
end;

function TTextEditorColors.IsEditorCommentForegroundStored: Boolean;
begin
  Result := FEditorCommentForeground <> FBaseline.FEditorCommentForeground;
end;

function TTextEditorColors.IsEditorCommentTagQuestionBackgroundStored: Boolean;
begin
  Result := FEditorCommentTagQuestionBackground <> FBaseline.FEditorCommentTagQuestionBackground;
end;

function TTextEditorColors.IsEditorCommentTagQuestionForegroundStored: Boolean;
begin
  Result := FEditorCommentTagQuestionForeground <> FBaseline.FEditorCommentTagQuestionForeground;
end;

function TTextEditorColors.IsEditorCommentTagBangBackgroundStored: Boolean;
begin
  Result := FEditorCommentTagBangBackground <> FBaseline.FEditorCommentTagBangBackground;
end;

function TTextEditorColors.IsEditorCommentTagBangForegroundStored: Boolean;
begin
  Result := FEditorCommentTagBangForeground <> FBaseline.FEditorCommentTagBangForeground;
end;

function TTextEditorColors.IsEditorCommentTagStarBackgroundStored: Boolean;
begin
  Result := FEditorCommentTagStarBackground <> FBaseline.FEditorCommentTagStarBackground;
end;

function TTextEditorColors.IsEditorCommentTagStarForegroundStored: Boolean;
begin
  Result := FEditorCommentTagStarForeground <> FBaseline.FEditorCommentTagStarForeground;
end;

function TTextEditorColors.IsEditorCommentTagTodoBackgroundStored: Boolean;
begin
  Result := FEditorCommentTagTodoBackground <> FBaseline.FEditorCommentTagTodoBackground;
end;

function TTextEditorColors.IsEditorCommentTagTodoForegroundStored: Boolean;
begin
  Result := FEditorCommentTagTodoForeground <> FBaseline.FEditorCommentTagTodoForeground;
end;

function TTextEditorColors.IsEditorDirectiveBackgroundStored: Boolean;
begin
  Result := FEditorDirectiveBackground <> FBaseline.FEditorDirectiveBackground;
end;

function TTextEditorColors.IsEditorDirectiveForegroundStored: Boolean;
begin
  Result := FEditorDirectiveForeground <> FBaseline.FEditorDirectiveForeground;
end;

function TTextEditorColors.IsEditorForegroundStored: Boolean;
begin
  Result := FEditorForeground <> FBaseline.FEditorForeground;
end;

function TTextEditorColors.IsEditorHexNumberBackgroundStored: Boolean;
begin
  Result := FEditorHexNumberBackground <> FBaseline.FEditorHexNumberBackground;
end;

function TTextEditorColors.IsEditorHexNumberForegroundStored: Boolean;
begin
  Result := FEditorHexNumberForeground <> FBaseline.FEditorHexNumberForeground;
end;

function TTextEditorColors.IsEditorHighlightedBlockBackgroundStored: Boolean;
begin
  Result := FEditorHighlightedBlockBackground <> FBaseline.FEditorHighlightedBlockBackground;
end;

function TTextEditorColors.IsEditorHighlightedBlockForegroundStored: Boolean;
begin
  Result := FEditorHighlightedBlockForeground <> FBaseline.FEditorHighlightedBlockForeground;
end;

function TTextEditorColors.IsEditorHighlightedBlockSymbolBackgroundStored: Boolean;
begin
  Result := FEditorHighlightedBlockSymbolBackground <> FBaseline.FEditorHighlightedBlockSymbolBackground;
end;

function TTextEditorColors.IsEditorHighlightedBlockSymbolForegroundStored: Boolean;
begin
  Result := FEditorHighlightedBlockSymbolForeground <> FBaseline.FEditorHighlightedBlockSymbolForeground;
end;

function TTextEditorColors.IsEditorLogicalOperatorBackgroundStored: Boolean;
begin
  Result := FEditorLogicalOperatorBackground <> FBaseline.FEditorLogicalOperatorBackground;
end;

function TTextEditorColors.IsEditorLogicalOperatorForegroundStored: Boolean;
begin
  Result := FEditorLogicalOperatorForeground <> FBaseline.FEditorLogicalOperatorForeground;
end;

function TTextEditorColors.IsEditorMethodBackgroundStored: Boolean;
begin
  Result := FEditorMethodBackground <> FBaseline.FEditorMethodBackground;
end;

function TTextEditorColors.IsEditorMethodForegroundStored: Boolean;
begin
  Result := FEditorMethodForeground <> FBaseline.FEditorMethodForeground;
end;

function TTextEditorColors.IsEditorMethodItalicBackgroundStored: Boolean;
begin
  Result := FEditorMethodItalicBackground <> FBaseline.FEditorMethodItalicBackground;
end;

function TTextEditorColors.IsEditorMethodItalicForegroundStored: Boolean;
begin
  Result := FEditorMethodItalicForeground <> FBaseline.FEditorMethodItalicForeground;
end;

function TTextEditorColors.IsEditorMethodNameBackgroundStored: Boolean;
begin
  Result := FEditorMethodNameBackground <> FBaseline.FEditorMethodNameBackground;
end;

function TTextEditorColors.IsEditorMethodNameForegroundStored: Boolean;
begin
  Result := FEditorMethodNameForeground <> FBaseline.FEditorMethodNameForeground;
end;

function TTextEditorColors.IsEditorNumberBackgroundStored: Boolean;
begin
  Result := FEditorNumberBackground <> FBaseline.FEditorNumberBackground;
end;

function TTextEditorColors.IsEditorNumberForegroundStored: Boolean;
begin
  Result := FEditorNumberForeground <> FBaseline.FEditorNumberForeground;
end;

function TTextEditorColors.IsEditorReservedWordBackgroundStored: Boolean;
begin
  Result := FEditorReservedWordBackground <> FBaseline.FEditorReservedWordBackground;
end;

function TTextEditorColors.IsEditorReservedWordForegroundStored: Boolean;
begin
  Result := FEditorReservedWordForeground <> FBaseline.FEditorReservedWordForeground;
end;

function TTextEditorColors.IsEditorStringBackgroundStored: Boolean;
begin
  Result := FEditorStringBackground <> FBaseline.FEditorStringBackground;
end;

function TTextEditorColors.IsEditorStringForegroundStored: Boolean;
begin
  Result := FEditorStringForeground <> FBaseline.FEditorStringForeground;
end;

function TTextEditorColors.IsEditorSymbolBackgroundStored: Boolean;
begin
  Result := FEditorSymbolBackground <> FBaseline.FEditorSymbolBackground;
end;

function TTextEditorColors.IsEditorSymbolForegroundStored: Boolean;
begin
  Result := FEditorSymbolForeground <> FBaseline.FEditorSymbolForeground;
end;

function TTextEditorColors.IsEditorValueBackgroundStored: Boolean;
begin
  Result := FEditorValueBackground <> FBaseline.FEditorValueBackground;
end;

function TTextEditorColors.IsEditorValueForegroundStored: Boolean;
begin
  Result := FEditorValueForeground <> FBaseline.FEditorValueForeground;
end;

function TTextEditorColors.IsEditorWebLinkBackgroundStored: Boolean;
begin
  Result := FEditorWebLinkBackground <> FBaseline.FEditorWebLinkBackground;
end;

function TTextEditorColors.IsEditorWebLinkForegroundStored: Boolean;
begin
  Result := FEditorWebLinkForeground <> FBaseline.FEditorWebLinkForeground;
end;

function TTextEditorColors.IsLeftMarginActiveLineBackgroundStored: Boolean;
begin
  Result := FLeftMarginActiveLineBackground <> FBaseline.FLeftMarginActiveLineBackground;
end;

function TTextEditorColors.IsLeftMarginActiveLineBackgroundUnfocusedStored: Boolean;
begin
  Result := FLeftMarginActiveLineBackgroundUnfocused <> FBaseline.FLeftMarginActiveLineBackgroundUnfocused;
end;

function TTextEditorColors.IsLeftMarginActiveLineNumberStored: Boolean;
begin
  Result := FLeftMarginActiveLineNumber <> FBaseline.FLeftMarginActiveLineNumber;
end;

function TTextEditorColors.IsLeftMarginBackgroundStored: Boolean;
begin
  Result := FLeftMarginBackground <> FBaseline.FLeftMarginBackground;
end;

function TTextEditorColors.IsLeftMarginBookmarkPanelBackgroundStored: Boolean;
begin
  Result := FLeftMarginBookmarkPanelBackground <> FBaseline.FLeftMarginBookmarkPanelBackground;
end;

function TTextEditorColors.IsLeftMarginBorderStored: Boolean;
begin
  Result := FLeftMarginBorder <> FBaseline.FLeftMarginBorder;
end;

function TTextEditorColors.IsLeftMarginLineNumberLineStored: Boolean;
begin
  Result := FLeftMarginLineNumberLine <> FBaseline.FLeftMarginLineNumberLine;
end;

function TTextEditorColors.IsLeftMarginLineNumbersStored: Boolean;
begin
  Result := FLeftMarginLineNumbers <> FBaseline.FLeftMarginLineNumbers;
end;

function TTextEditorColors.IsLeftMarginLineStateModifiedStored: Boolean;
begin
  Result := FLeftMarginLineStateModified <> FBaseline.FLeftMarginLineStateModified;
end;

function TTextEditorColors.IsLeftMarginLineStateNormalStored: Boolean;
begin
  Result := FLeftMarginLineStateNormal <> FBaseline.FLeftMarginLineStateNormal;
end;

function TTextEditorColors.IsMatchingPairMatchedStored: Boolean;
begin
  Result := FMatchingPairMatched <> FBaseline.FMatchingPairMatched;
end;

function TTextEditorColors.IsMatchingPairUnderlineStored: Boolean;
begin
  Result := FMatchingPairUnderline <> FBaseline.FMatchingPairUnderline;
end;

function TTextEditorColors.IsMatchingPairUnmatchedStored: Boolean;
begin
  Result := FMatchingPairUnmatched <> FBaseline.FMatchingPairUnmatched;
end;

function TTextEditorColors.IsMinimapBackgroundStored: Boolean;
begin
  Result := FMinimapBackground <> FBaseline.FMinimapBackground;
end;

function TTextEditorColors.IsMinimapBookmarkStored: Boolean;
begin
  Result := FMinimapBookmark <> FBaseline.FMinimapBookmark;
end;

function TTextEditorColors.IsMinimapSearchResultStored: Boolean;
begin
  Result := FMinimapSearchResult <> FBaseline.FMinimapSearchResult;
end;

function TTextEditorColors.IsMinimapSelectionStored: Boolean;
begin
  Result := FMinimapSelection <> FBaseline.FMinimapSelection;
end;

function TTextEditorColors.IsMinimapVisibleRowsStored: Boolean;
begin
  Result := FMinimapVisibleRows <> FBaseline.FMinimapVisibleRows;
end;

function TTextEditorColors.IsRightMarginStored: Boolean;
begin
  Result := FRightMargin <> FBaseline.FRightMargin;
end;

function TTextEditorColors.IsRightMovingEdgeStored: Boolean;
begin
  Result := FRightMovingEdge <> FBaseline.FRightMovingEdge;
end;

function TTextEditorColors.IsRulerBackgroundStored: Boolean;
begin
  Result := FRulerBackground <> FBaseline.FRulerBackground;
end;

function TTextEditorColors.IsRulerBorderStored: Boolean;
begin
  Result := FRulerBorder <> FBaseline.FRulerBorder;
end;

function TTextEditorColors.IsRulerLinesStored: Boolean;
begin
  Result := FRulerLines <> FBaseline.FRulerLines;
end;

function TTextEditorColors.IsRulerMovingEdgeStored: Boolean;
begin
  Result := FRulerMovingEdge <> FBaseline.FRulerMovingEdge;
end;

function TTextEditorColors.IsRulerNumbersStored: Boolean;
begin
  Result := FRulerNumbers <> FBaseline.FRulerNumbers;
end;

function TTextEditorColors.IsRulerSelectionStored: Boolean;
begin
  Result := FRulerSelection <> FBaseline.FRulerSelection;
end;

function TTextEditorColors.IsScrollBarThumbStored: Boolean;
begin
  Result := FScrollBarThumb <> FBaseline.FScrollBarThumb;
end;

function TTextEditorColors.IsScrollBarThumbDragStored: Boolean;
begin
  Result := FScrollBarThumbDrag <> FBaseline.FScrollBarThumbDrag;
end;

function TTextEditorColors.IsScrollBarThumbHotStored: Boolean;
begin
  Result := FScrollBarThumbHot <> FBaseline.FScrollBarThumbHot;
end;

function TTextEditorColors.IsScrollBarTrackStored: Boolean;
begin
  Result := FScrollBarTrack <> FBaseline.FScrollBarTrack;
end;

function TTextEditorColors.IsSearchHighlighterBackgroundStored: Boolean;
begin
  Result := FSearchHighlighterBackground <> FBaseline.FSearchHighlighterBackground;
end;

function TTextEditorColors.IsSearchHighlighterActiveStored: Boolean;
begin
  Result := FSearchHighlighterActive <> FBaseline.FSearchHighlighterActive;
end;

function TTextEditorColors.IsSearchHighlighterBorderStored: Boolean;
begin
  Result := FSearchHighlighterBorder <> FBaseline.FSearchHighlighterBorder;
end;

function TTextEditorColors.IsSearchHighlighterForegroundStored: Boolean;
begin
  Result := FSearchHighlighterForeground <> FBaseline.FSearchHighlighterForeground;
end;

function TTextEditorColors.IsSearchInSelectionBackgroundStored: Boolean;
begin
  Result := FSearchInSelectionBackground <> FBaseline.FSearchInSelectionBackground;
end;

function TTextEditorColors.IsSearchMapActiveLineStored: Boolean;
begin
  Result := FSearchMapActiveLine <> FBaseline.FSearchMapActiveLine;
end;

function TTextEditorColors.IsSearchMapBackgroundStored: Boolean;
begin
  Result := FSearchMapBackground <> FBaseline.FSearchMapBackground;
end;

function TTextEditorColors.IsSearchMapForegroundStored: Boolean;
begin
  Result := FSearchMapForeground <> FBaseline.FSearchMapForeground;
end;

function TTextEditorColors.IsSelectionBackgroundStored: Boolean;
begin
  Result := FSelectionBackground <> FBaseline.FSelectionBackground;
end;

function TTextEditorColors.IsSelectionBackgroundUnfocusedStored: Boolean;
begin
  Result := FSelectionBackgroundUnfocused <> FBaseline.FSelectionBackgroundUnfocused;
end;

function TTextEditorColors.IsSelectionForegroundStored: Boolean;
begin
  Result := FSelectionForeground <> FBaseline.FSelectionForeground;
end;

function TTextEditorColors.IsSelectionForegroundUnfocusedStored: Boolean;
begin
  Result := FSelectionForegroundUnfocused <> FBaseline.FSelectionForegroundUnfocused;
end;

function TTextEditorColors.IsSyncEditBackgroundStored: Boolean;
begin
  Result := FSyncEditBackground <> FBaseline.FSyncEditBackground;
end;

function TTextEditorColors.IsSyncEditEditBorderStored: Boolean;
begin
  Result := FSyncEditEditBorder <> FBaseline.FSyncEditEditBorder;
end;

function TTextEditorColors.IsSyncEditWordBorderStored: Boolean;
begin
  Result := FSyncEditWordBorder <> FBaseline.FSyncEditWordBorder;
end;

function TTextEditorColors.IsWordWrapIndicatorArrowStored: Boolean;
begin
  Result := FWordWrapIndicatorArrow <> FBaseline.FWordWrapIndicatorArrow;
end;

function TTextEditorColors.IsWordWrapIndicatorLinesStored: Boolean;
begin
  Result := FWordWrapIndicatorLines <> FBaseline.FWordWrapIndicatorLines;
end;

function TTextEditorColors.IsSelectionAlphaStored: Boolean;
begin
  Result := FSelectionAlpha <> FBaseline.FSelectionAlpha;
end;

procedure TTextEditorColors.SetDefaults;
begin
  { Active line }
  FActiveLineBackground := TDefaultColors.ActiveLineBackground;
  FActiveLineBackgroundUnfocused := TDefaultColors.ActiveLineBackgroundUnfocused;
  FActiveLineForeground := TDefaultColors.ActiveLineForeground;
  FActiveLineForegroundUnfocused := TDefaultColors.ActiveLineForegroundUnfocused;
  { Bookmarks }
  FBookmarkLineBackground := TColors.SysNone;
  { Caret multiedit }
  FCaretMultiEditBackground := TColors.Black;
  FCaretMultiEditForeground := TColors.White;
  { Caret non-blinking }
  FCaretNonBlinkingBackground := TColors.Black;
  FCaretNonBlinkingForeground := TColors.White;
  { Code folding }
  FCodeFoldingActiveLineBackground := TDefaultColors.ActiveLineBackground;
  FCodeFoldingActiveLineBackgroundUnfocused := TDefaultColors.ActiveLineBackgroundUnfocused;
  FCodeFoldingBackground := TDefaultColors.LeftMarginBackground;
  FCodeFoldingCollapsedLine := TDefaultColors.LineNumbers;
  FCodeFoldingFoldingLine := TDefaultColors.LineNumbers;
  FCodeFoldingFoldingLineHighlight := TDefaultColors.LineNumbers;
  FCodeFoldingIndent := TDefaultColors.LineNumbers;
  FCodeFoldingIndentHighlight := TDefaultColors.LineNumbers;
  { Code folding hint }
  FCodeFoldingHintBackground := TColors.White;
  FCodeFoldingHintBorder := TDefaultColors.LineNumbers;
  FCodeFoldingHintText := TColors.Black;
  { Code folding hint indicator }
  FCodeFoldingHintIndicatorBackground := TDefaultColors.LeftMarginBackground;
  FCodeFoldingHintIndicatorBorder := TDefaultColors.LineNumbers;
  FCodeFoldingHintIndicatorMark := TDefaultColors.LineNumbers;
  { Completion proposal }
  FCompletionProposalBackground := TColors.White;
  FCompletionProposalBorder := TDefaultColors.LineNumbers;
  FCompletionProposalForeground := TColors.Black;
  FCompletionProposalSelectedBackground := TColors.SysHighlight;
  FCompletionProposalSelectedText := TColors.SysHighlightText;
  { Editor }
  FEditorAssemblerCommentBackground := TDefaultColors.BlockBackground;
  FEditorAssemblerCommentForeground := TColors.Green;
  FEditorAssemblerReservedWordBackground := TDefaultColors.BlockBackground;
  FEditorAssemblerReservedWordForeground := TColors.Navy;
  FEditorAttributeBackground := TColors.White;
  FEditorAttributeForeground := TColors.Maroon;
  FEditorBackground := TColors.White;
  FEditorCharacterBackground := TColors.White;
  FEditorCharacterForeground := TColors.Purple;
  FEditorCommentBackground := TColors.White;
  FEditorCommentForeground := TColors.Green;
  FEditorCommentTagQuestionBackground := TColors.White;
  FEditorCommentTagQuestionForeground := TColors.Deepskyblue;
  FEditorCommentTagBangBackground := TColors.White;
  FEditorCommentTagBangForeground := TColors.Crimson;
  FEditorCommentTagStarBackground := TColors.White;
  { 주의: 예전 기본값은 <c>Mediumseagreen</c> 이었는데 보통 주석(<c>Green</c>)과 눈으로 갈리지 않았다 —
    주석을 <b>가르려고</b> 둔 색이 갈라 주지 않으면 없는 것과 같다(2026-09-07 화면 확인).
    이 토큰을 내는 하이라이터가 그때까지 하나도 없어 <b>어느 앱도 이 색을 본 적이 없다</b> —
    그래서 기본값을 고치는 것이 안전하다. }
  FEditorCommentTagStarForeground := TColors.Mediumorchid;
  FEditorCommentTagTodoBackground := TColors.White;
  FEditorCommentTagTodoForeground := TColors.Orange;
  FEditorDirectiveBackground := TColors.White;
  FEditorDirectiveForeground := TColors.Teal;
  FEditorForeground := TColors.Black;
  FEditorHexNumberBackground := TColors.White;
  FEditorHexNumberForeground := TColors.Blue;
  FEditorHighlightedBlockBackground := TDefaultColors.BlockBackground;
  FEditorHighlightedBlockForeground := TColors.Black;
  FEditorHighlightedBlockSymbolBackground := TDefaultColors.BlockBackground;
  FEditorHighlightedBlockSymbolForeground := TColors.Navy;
  FEditorLogicalOperatorBackground := TColors.White;
  FEditorLogicalOperatorForeground := TColors.Navy;
  FEditorMethodBackground := TColors.SysNone;
  FEditorMethodForeground := TColors.Navy;
  FEditorMethodItalicBackground := TColors.SysNone;
  FEditorMethodItalicForeground := TColors.Navy;
  FEditorMethodNameBackground := TColors.SysNone;
  FEditorMethodNameForeground := TColors.Black;
  FEditorNumberBackground := TColors.White;
  FEditorNumberForeground := TColors.Blue;
  FEditorReservedWordBackground := TColors.White;
  FEditorReservedWordForeground := TColors.Navy;
  FEditorStringBackground := TColors.White;
  FEditorStringForeground := TColors.Blue;
  FEditorSymbolBackground := TColors.White;
  FEditorSymbolForeground := TColors.Navy;
  FEditorValueBackground := TColors.White;
  FEditorValueForeground := TColors.Navy;
  FEditorWebLinkBackground := TColors.White;
  FEditorWebLinkForeground := TColors.Blue;
  { Left margin }
  FLeftMarginActiveLineBackground := TDefaultColors.ActiveLineBackground;
  FLeftMarginActiveLineBackgroundUnfocused := TDefaultColors.ActiveLineBackgroundUnfocused;
  FLeftMarginActiveLineNumber := TDefaultColors.LineNumbers;
  FLeftMarginBackground := TDefaultColors.LeftMarginBackground;
  FLeftMarginBookmarkPanelBackground := TColors.White;
  FLeftMarginBorder := TDefaultColors.LeftMarginBackground;
  FLeftMarginLineNumberLine := TDefaultColors.LineNumbers;
  FLeftMarginLineNumbers := TDefaultColors.LineNumbers;
  FLeftMarginLineStateModified := TColors.Yellow;
  FLeftMarginLineStateNormal := TColors.Lime;
  { Matching pair }
  FMatchingPairMatched := TColors.Aqua;
  FMatchingPairUnderline := TDefaultColors.MatchingPairUnderline;
  FMatchingPairUnmatched := TColors.Yellow;
  { Minimap }
  FMinimapBackground := TColors.SysNone;
  FMinimapBookmark := TDefaultColors.MinimapBookmark;
  FMinimapSearchResult := TDefaultColors.MinimapSearchResult;
  FMinimapSelection := TDefaultColors.MinimapSelection;
  FMinimapVisibleRows := TDefaultColors.MinimapVisibleRows;
  { Right margin }
  FRightMargin := TDefaultColors.RightMargin;
  FRightMovingEdge := TColors.Silver;
  { Ruler }
  FRulerBackground := TDefaultColors.LeftMarginBackground;
  FRulerBorder := TDefaultColors.LineNumbers;
  FRulerLines := TDefaultColors.LineNumbers;
  FRulerMovingEdge := TColors.Silver;
  FRulerNumbers := TDefaultColors.LineNumbers;
  FRulerSelection := TDefaultColors.ActiveLineBackground;
  { Scroll bar }
  FScrollBarThumb := TDefaultColors.ScrollBarThumb;
  FScrollBarThumbDrag := TDefaultColors.ScrollBarThumbDrag;
  FScrollBarThumbHot := TDefaultColors.ScrollBarThumbHot;
  FScrollBarTrack := TDefaultColors.ScrollBarTrack;
  { Search highlighter }
  FSearchHighlighterBackground := TDefaultColors.SearchHighlighter;
  FSearchHighlighterActive := TColors.SysNone;
  FSearchHighlighterBorder := TColors.SysNone;
  FSearchHighlighterForeground := TColors.Black;
  { Search in selection }
  FSearchInSelectionBackground := TDefaultColors.SearchInSelectionBackground;
  { Search map }
  FSearchMapActiveLine := TDefaultColors.ActiveLineBackgroundUnfocused;
  FSearchMapBackground := TColors.SysNone;
  FSearchMapForeground := TDefaultColors.SearchHighlighter;
  { Selection }
  FSelectionBackground := TDefaultColors.Selection;
  FSelectionBackgroundUnfocused := TDefaultColors.SelectionUnfocused;
  FSelectionForeground := TColors.White;
  FSelectionForegroundUnfocused := TColors.White;
  FSelectionAlpha := 1.0; // 기본 불투명 — 호스트가 반투명을 원하면 0<값<1 로 설정
  { Sync edit }
  FSyncEditBackground := TDefaultColors.SearchInSelectionBackground;
  FSyncEditEditBorder := TColors.Black;
  FSyncEditWordBorder := TDefaultColors.Selection;
  { Word wrap indicator }
  FWordWrapIndicatorArrow := TDefaultColors.WordWrapIndicatorArrow;
  FWordWrapIndicatorLines := TDefaultColors.WordWrapIndicatorLines;
end;

procedure TTextEditorColors.Assign(ASource: TPersistent);
begin
  if Assigned(ASource) and (ASource is TTextEditorColors) then
  with ASource as TTextEditorColors do
  begin
    { Active line }
    Self.FActiveLineBackground := FActiveLineBackground;
    Self.FActiveLineBackgroundUnfocused := FActiveLineBackgroundUnfocused;
    Self.FActiveLineForeground := FActiveLineForeground;
    Self.FActiveLineForegroundUnfocused := FActiveLineForegroundUnfocused;
    { Bookmarks }
    Self.FBookmarkLineBackground := FBookmarkLineBackground;
    { Caret multiedit }
    Self.FCaretMultiEditBackground := FCaretMultiEditBackground;
    Self.FCaretMultiEditForeground := FCaretMultiEditForeground;
    { Caret non-blinking }
    Self.FCaretNonBlinkingBackground := FCaretNonBlinkingBackground;
    Self.FCaretNonBlinkingForeground := FCaretNonBlinkingForeground;
    { Code folding }
    Self.FCodeFoldingActiveLineBackground := FCodeFoldingActiveLineBackground;
    Self.FCodeFoldingActiveLineBackgroundUnfocused := FCodeFoldingActiveLineBackgroundUnfocused;
    Self.FCodeFoldingBackground := FCodeFoldingBackground;
    Self.FCodeFoldingCollapsedLine := FCodeFoldingCollapsedLine;
    Self.FCodeFoldingFoldingLine := FCodeFoldingFoldingLine;
    Self.FCodeFoldingFoldingLineHighlight := FCodeFoldingFoldingLineHighlight;
    Self.FCodeFoldingIndent := FCodeFoldingIndent;
    Self.FCodeFoldingIndentHighlight := FCodeFoldingIndentHighlight;
    { Code folding hint }
    Self.FCodeFoldingHintBackground := FCodeFoldingHintBackground;
    Self.FCodeFoldingHintBorder := FCodeFoldingHintBorder;
    Self.FCodeFoldingHintText := FCodeFoldingHintText;
    { Code folding hint indicator }
    Self.FCodeFoldingHintIndicatorBackground := FCodeFoldingHintIndicatorBackground;
    Self.FCodeFoldingHintIndicatorBorder := FCodeFoldingHintIndicatorBorder;
    Self.FCodeFoldingHintIndicatorMark := FCodeFoldingHintIndicatorMark;
    { Completion proposal }
    Self.FCompletionProposalBackground := FCompletionProposalBackground;
    Self.FCompletionProposalBorder := FCompletionProposalBorder;
    Self.FCompletionProposalForeground := FCompletionProposalForeground;
    Self.FCompletionProposalSelectedBackground := FCompletionProposalSelectedBackground;
    Self.FCompletionProposalSelectedText := FCompletionProposalSelectedText;
    { Editor }
    Self.FEditorAssemblerCommentBackground := FEditorAssemblerCommentBackground;
    Self.FEditorAssemblerCommentForeground := FEditorAssemblerCommentForeground;
    Self.FEditorAssemblerReservedWordBackground := FEditorAssemblerReservedWordBackground;
    Self.FEditorAssemblerReservedWordForeground := FEditorAssemblerReservedWordForeground;
    Self.FEditorAttributeBackground := FEditorAttributeBackground;
    Self.FEditorAttributeForeground := FEditorAttributeForeground;
    Self.FEditorBackground := FEditorBackground;
    Self.FEditorCharacterBackground := FEditorCharacterBackground;
    Self.FEditorCharacterForeground := FEditorCharacterForeground;
    Self.FEditorCommentBackground := FEditorCommentBackground;
    Self.FEditorCommentForeground := FEditorCommentForeground;
    Self.FEditorCommentTagQuestionBackground := FEditorCommentTagQuestionBackground;
    Self.FEditorCommentTagQuestionForeground := FEditorCommentTagQuestionForeground;
    Self.FEditorCommentTagBangBackground := FEditorCommentTagBangBackground;
    Self.FEditorCommentTagBangForeground := FEditorCommentTagBangForeground;
    Self.FEditorCommentTagStarBackground := FEditorCommentTagStarBackground;
    Self.FEditorCommentTagStarForeground := FEditorCommentTagStarForeground;
    Self.FEditorCommentTagTodoBackground := FEditorCommentTagTodoBackground;
    Self.FEditorCommentTagTodoForeground := FEditorCommentTagTodoForeground;
    Self.FEditorDirectiveBackground := FEditorDirectiveBackground;
    Self.FEditorDirectiveForeground := FEditorDirectiveForeground;
    Self.FEditorForeground := FEditorForeground;
    Self.FEditorHexNumberBackground := FEditorHexNumberBackground;
    Self.FEditorHexNumberForeground := FEditorHexNumberForeground;
    Self.FEditorHighlightedBlockBackground := FEditorHighlightedBlockBackground;
    Self.FEditorHighlightedBlockForeground := FEditorHighlightedBlockForeground;
    Self.FEditorHighlightedBlockSymbolBackground := FEditorHighlightedBlockSymbolBackground;
    Self.FEditorHighlightedBlockSymbolForeground := FEditorHighlightedBlockSymbolForeground;
    Self.FEditorLogicalOperatorBackground := FEditorLogicalOperatorBackground;
    Self.FEditorLogicalOperatorForeground := FEditorLogicalOperatorForeground;
    Self.FEditorMethodBackground := FEditorMethodBackground;
    Self.FEditorMethodForeground := FEditorMethodForeground;
    Self.FEditorMethodItalicBackground := FEditorMethodItalicBackground;
    Self.FEditorMethodItalicForeground := FEditorMethodItalicForeground;
    Self.FEditorMethodNameBackground := FEditorMethodNameBackground;
    Self.FEditorMethodNameForeground := FEditorMethodNameForeground;
    Self.FEditorNumberBackground := FEditorNumberBackground;
    Self.FEditorNumberForeground := FEditorNumberForeground;
    Self.FEditorReservedWordBackground := FEditorReservedWordBackground;
    Self.FEditorReservedWordForeground := FEditorReservedWordForeground;
    Self.FEditorStringBackground := FEditorStringBackground;
    Self.FEditorStringForeground := FEditorStringForeground;
    Self.FEditorSymbolBackground := FEditorSymbolBackground;
    Self.FEditorSymbolForeground := FEditorSymbolForeground;
    Self.FEditorValueBackground := FEditorValueBackground;
    Self.FEditorValueForeground := FEditorValueForeground;
    Self.FEditorWebLinkBackground := FEditorWebLinkBackground;
    Self.FEditorWebLinkForeground := FEditorWebLinkForeground;
    { Left margin }
    Self.FLeftMarginActiveLineBackground := FLeftMarginActiveLineBackground;
    Self.FLeftMarginActiveLineBackgroundUnfocused := FLeftMarginActiveLineBackgroundUnfocused;
    Self.FLeftMarginActiveLineNumber := FLeftMarginActiveLineNumber;
    Self.FLeftMarginBackground := FLeftMarginBackground;
    Self.FLeftMarginBookmarkPanelBackground := FLeftMarginBookmarkPanelBackground;
    Self.FLeftMarginBorder := FLeftMarginBorder;
    Self.FLeftMarginLineNumberLine := FLeftMarginLineNumberLine;
    Self.FLeftMarginLineNumbers := FLeftMarginLineNumbers;
    Self.FLeftMarginLineStateModified := FLeftMarginLineStateModified;
    Self.FLeftMarginLineStateNormal := FLeftMarginLineStateNormal;
    { Matching pair }
    Self.FMatchingPairMatched := FMatchingPairMatched;
    Self.FMatchingPairUnderline := FMatchingPairUnderline;
    Self.FMatchingPairUnmatched := FMatchingPairUnmatched;
    { Minimap }
    Self.FMinimapBackground := FMinimapBackground;
    Self.FMinimapBookmark := FMinimapBookmark;
    Self.FMinimapSearchResult := FMinimapSearchResult;
    Self.FMinimapSelection := FMinimapSelection;
    Self.FMinimapVisibleRows := FMinimapVisibleRows;
    { Right margin }
    Self.FRightMargin := FRightMargin;
    Self.FRightMovingEdge := FRightMovingEdge;
    { Ruler }
    Self.FRulerBackground := FRulerBackground;
    Self.FRulerBorder := FRulerBorder;
    Self.FRulerLines := FRulerLines;
    Self.FRulerMovingEdge := FRulerMovingEdge;
    Self.FRulerNumbers := FRulerNumbers;
    Self.FRulerSelection := FRulerSelection;
    { Scroll bar }
    Self.FScrollBarThumb := FScrollBarThumb;
    Self.FScrollBarThumbDrag := FScrollBarThumbDrag;
    Self.FScrollBarThumbHot := FScrollBarThumbHot;
    Self.FScrollBarTrack := FScrollBarTrack;
    { Search highlighter }
    Self.FSearchHighlighterBackground := FSearchHighlighterBackground;
    Self.FSearchHighlighterActive := FSearchHighlighterActive;
    Self.FSearchHighlighterBorder := FSearchHighlighterBorder;
    Self.FSearchHighlighterForeground := FSearchHighlighterForeground;
    { Search in selection }
    Self.FSearchInSelectionBackground := FSearchInSelectionBackground;
    { Search map }
    Self.FSearchMapActiveLine := FSearchMapActiveLine;
    Self.FSearchMapBackground := FSearchMapBackground;
    Self.FSearchMapForeground := FSearchMapForeground;
    { Selection }
    Self.FSelectionBackground := FSelectionBackground;
    Self.FSelectionBackgroundUnfocused := FSelectionBackgroundUnfocused;
    Self.FSelectionForeground := FSelectionForeground;
    Self.FSelectionForegroundUnfocused := FSelectionForegroundUnfocused;
    Self.FSelectionAlpha := FSelectionAlpha;
    { Sync edit }
    Self.FSyncEditBackground := FSyncEditBackground;
    Self.FSyncEditEditBorder := FSyncEditEditBorder;
    Self.FSyncEditWordBorder := FSyncEditWordBorder;
    { Word wrap }
    Self.FWordWrapIndicatorArrow := FWordWrapIndicatorArrow;
    Self.FWordWrapIndicatorLines := FWordWrapIndicatorLines;

    Self.DoChange;
  end
  else
    inherited Assign(ASource);
end;

procedure TTextEditorColors.DoChange;
begin
  if InDesign and Assigned(FOnChange) then
    FOnChange(Self);
end;

function TTextEditorColors.SetColorDef(const AColor: TColor; const ADefault: TColor): TColor;
begin
  if AColor = TColors.SysDefault then
  begin
    Result := ADefault;
  end
  else
  begin
    Result := AColor;
  end;
end;

procedure TTextEditorColors.SetActiveLineBackground(const AValue: TColor);
begin
  FActiveLineBackground := SetColorDef(AValue, TDefaultColors.ActiveLineBackground);
end;

procedure TTextEditorColors.SetActiveLineBackgroundUnfocused(const AValue: TColor);
begin
  FActiveLineBackgroundUnfocused := SetColorDef(AValue, TDefaultColors.ActiveLineBackgroundUnfocused);

  DoChange;
end;

procedure TTextEditorColors.SetActiveLineForeground(const AValue: TColor);
begin
  FActiveLineForeground := SetColorDef(AValue, TDefaultColors.ActiveLineForeground);
end;

procedure TTextEditorColors.SetActiveLineForegroundUnfocused(const AValue: TColor);
begin
  FActiveLineForegroundUnfocused := SetColorDef(AValue, TDefaultColors.ActiveLineForegroundUnfocused);

  DoChange;
end;

procedure TTextEditorColors.SetBookmarkLineBackground(const AValue: TColor);
begin
  FBookmarkLineBackground := SetColorDef(AValue, TColors.SysNone);
end;

procedure TTextEditorColors.SetCaretMultiEditBackground(const AValue: TColor);
begin
  FCaretMultiEditBackground := SetColorDef(AValue, TColors.Black);
end;

procedure TTextEditorColors.SetCaretMultiEditForeground(const AValue: TColor);
begin
  FCaretMultiEditForeground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetCaretNonBlinkingBackground(const AValue: TColor);
begin
  FCaretNonBlinkingBackground := SetColorDef(AValue, TColors.Black);
end;

procedure TTextEditorColors.SetCaretNonBlinkingForeground(const AValue: TColor);
begin
  FCaretNonBlinkingForeground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetCodeFoldingActiveLineBackground(const AValue: TColor);
begin
  FCodeFoldingActiveLineBackground := SetColorDef(AValue, TDefaultColors.ActiveLineBackground);
end;

procedure TTextEditorColors.SetCodeFoldingActiveLineBackgroundUnfocused(const AValue: TColor);
begin
  FCodeFoldingActiveLineBackgroundUnfocused := SetColorDef(AValue, TDefaultColors.ActiveLineBackgroundUnfocused);
end;

procedure TTextEditorColors.SetCodeFoldingBackground(const AValue: TColor);
begin
  FCodeFoldingBackground := SetColorDef(AValue, TDefaultColors.LeftMarginBackground);
end;

procedure TTextEditorColors.SetCodeFoldingCollapsedLine(const AValue: TColor);
begin
  FCodeFoldingCollapsedLine := SetColorDef(AValue, TDefaultColors.LineNumbers);
end;

procedure TTextEditorColors.SetCodeFoldingFoldingLine(const AValue: TColor);
begin
  FCodeFoldingFoldingLine := SetColorDef(AValue, TDefaultColors.LineNumbers);
end;

procedure TTextEditorColors.SetCodeFoldingFoldingLineHighlight(const AValue: TColor);
begin
  FCodeFoldingFoldingLineHighlight := SetColorDef(AValue, TDefaultColors.LineNumbers);
end;

procedure TTextEditorColors.SetCodeFoldingHintBackground(const AValue: TColor);
begin
  FCodeFoldingHintBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetCodeFoldingHintBorder(const AValue: TColor);
begin
  FCodeFoldingHintBorder := SetColorDef(AValue, TDefaultColors.LineNumbers);
end;

procedure TTextEditorColors.SetCodeFoldingHintIndicatorBackground(const AValue: TColor);
begin
  FCodeFoldingHintIndicatorBackground := SetColorDef(AValue, TDefaultColors.LeftMarginBackground);
end;

procedure TTextEditorColors.SetCodeFoldingHintIndicatorBorder(const AValue: TColor);
begin
  FCodeFoldingHintIndicatorBorder := SetColorDef(AValue, TDefaultColors.LineNumbers);
end;

procedure TTextEditorColors.SetCodeFoldingHintIndicatorMark(const AValue: TColor);
begin
  FCodeFoldingHintIndicatorMark := SetColorDef(AValue, TDefaultColors.LineNumbers);
end;

procedure TTextEditorColors.SetCodeFoldingHintText(const AValue: TColor);
begin
  FCodeFoldingHintText := SetColorDef(AValue, TColors.Black);
end;

procedure TTextEditorColors.SetCodeFoldingIndent(const AValue: TColor);
begin
  FCodeFoldingIndent := SetColorDef(AValue, TDefaultColors.LineNumbers);
end;

procedure TTextEditorColors.SetCodeFoldingIndentHighlight(const AValue: TColor);
begin
  FCodeFoldingIndentHighlight := SetColorDef(AValue, TDefaultColors.LineNumbers);
end;

procedure TTextEditorColors.SetCompletionProposalBackground(const AValue: TColor);
begin
  FCompletionProposalBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetCompletionProposalBorder(const AValue: TColor);
begin
  FCompletionProposalBorder := SetColorDef(AValue, TDefaultColors.LineNumbers);
end;

procedure TTextEditorColors.SetCompletionProposalForeground(const AValue: TColor);
begin
  FCompletionProposalForeground := SetColorDef(AValue, TColors.Black);
end;

procedure TTextEditorColors.SetCompletionProposalSelectedBackground(const AValue: TColor);
begin
  FCompletionProposalSelectedBackground := SetColorDef(AValue, TColors.SysHighlight);
end;

procedure TTextEditorColors.SetCompletionProposalSelectedText(const AValue: TColor);
begin
  FCompletionProposalSelectedText := SetColorDef(AValue, TColors.SysHighlightText);
end;

procedure TTextEditorColors.SetEditorAssemblerCommentBackground(const AValue: TColor);
begin
  FEditorAssemblerCommentBackground := SetColorDef(AValue, TDefaultColors.BlockBackground);
end;

procedure TTextEditorColors.SetEditorAssemblerCommentForeground(const AValue: TColor);
begin
  FEditorAssemblerCommentForeground := SetColorDef(AValue, TColors.Green);
end;

procedure TTextEditorColors.SetEditorAssemblerReservedWordBackground(const AValue: TColor);
begin
  FEditorAssemblerReservedWordBackground := SetColorDef(AValue, TDefaultColors.BlockBackground);
end;

procedure TTextEditorColors.SetEditorAssemblerReservedWordForeground(const AValue: TColor);
begin
  FEditorAssemblerReservedWordForeground := SetColorDef(AValue, TColors.Navy);
end;

procedure TTextEditorColors.SetEditorAttributeBackground(const AValue: TColor);
begin
  FEditorAttributeBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorAttributeForeground(const AValue: TColor);
begin
  FEditorAttributeForeground := SetColorDef(AValue, TColors.Maroon);
end;

procedure TTextEditorColors.SetEditorBackground(const AValue: TColor);
begin
  FEditorBackground := AValue;

  DoChange;
end;

procedure TTextEditorColors.SetEditorCharacterBackground(const AValue: TColor);
begin
  FEditorCharacterBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorCharacterForeground(const AValue: TColor);
begin
  FEditorCharacterForeground := SetColorDef(AValue, TColors.Purple);
end;

procedure TTextEditorColors.SetEditorCommentBackground(const AValue: TColor);
begin
  FEditorCommentBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorCommentForeground(const AValue: TColor);
begin
  FEditorCommentForeground := SetColorDef(AValue, TColors.Green);
end;

procedure TTextEditorColors.SetEditorCommentTagQuestionBackground(const AValue: TColor);
begin
  FEditorCommentTagQuestionBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorCommentTagQuestionForeground(const AValue: TColor);
begin
  FEditorCommentTagQuestionForeground := SetColorDef(AValue, TColors.Deepskyblue);
end;

procedure TTextEditorColors.SetEditorCommentTagBangBackground(const AValue: TColor);
begin
  FEditorCommentTagBangBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorCommentTagBangForeground(const AValue: TColor);
begin
  FEditorCommentTagBangForeground := SetColorDef(AValue, TColors.Crimson);
end;

procedure TTextEditorColors.SetEditorCommentTagStarBackground(const AValue: TColor);
begin
  FEditorCommentTagStarBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorCommentTagStarForeground(const AValue: TColor);
begin
  FEditorCommentTagStarForeground := SetColorDef(AValue, TColors.Mediumorchid);
end;

procedure TTextEditorColors.SetEditorCommentTagTodoBackground(const AValue: TColor);
begin
  FEditorCommentTagTodoBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorCommentTagTodoForeground(const AValue: TColor);
begin
  FEditorCommentTagTodoForeground := SetColorDef(AValue, TColors.Orange);
end;

procedure TTextEditorColors.SetEditorDirectiveBackground(const AValue: TColor);
begin
  FEditorDirectiveBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorDirectiveForeground(const AValue: TColor);
begin
  FEditorDirectiveForeground := SetColorDef(AValue, TColors.Teal);
end;

procedure TTextEditorColors.SetEditorForeground(const AValue: TColor);
begin
  FEditorForeground := AValue;

  DoChange;
end;

procedure TTextEditorColors.SetEditorHexNumberBackground(const AValue: TColor);
begin
  FEditorHexNumberBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorHexNumberForeground(const AValue: TColor);
begin
  FEditorHexNumberForeground := SetColorDef(AValue, TColors.Blue);
end;

procedure TTextEditorColors.SetEditorHighlightedBlockBackground(const AValue: TColor);
begin
  FEditorHighlightedBlockBackground := SetColorDef(AValue, TDefaultColors.BlockBackground);
end;

procedure TTextEditorColors.SetEditorHighlightedBlockForeground(const AValue: TColor);
begin
  FEditorHighlightedBlockForeground := SetColorDef(AValue, TColors.Black);
end;

procedure TTextEditorColors.SetEditorHighlightedBlockSymbolBackground(const AValue: TColor);
begin
  FEditorHighlightedBlockSymbolBackground := SetColorDef(AValue, TDefaultColors.BlockBackground);
end;

procedure TTextEditorColors.SetEditorHighlightedBlockSymbolForeground(const AValue: TColor);
begin
  FEditorHighlightedBlockSymbolForeground := SetColorDef(AValue, TColors.Navy);
end;

procedure TTextEditorColors.SetEditorLogicalOperatorBackground(const AValue: TColor);
begin
  FEditorLogicalOperatorBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorLogicalOperatorForeground(const AValue: TColor);
begin
  FEditorLogicalOperatorForeground := SetColorDef(AValue, TColors.Navy);
end;

procedure TTextEditorColors.SetEditorMethodBackground(const AValue: TColor);
begin
  FEditorMethodBackground := SetColorDef(AValue, TColors.SysNone);
end;

procedure TTextEditorColors.SetEditorMethodForeground(const AValue: TColor);
begin
  FEditorMethodForeground := SetColorDef(AValue, TColors.Navy);
end;

procedure TTextEditorColors.SetEditorMethodItalicBackground(const AValue: TColor);
begin
  FEditorMethodItalicBackground := SetColorDef(AValue, TColors.SysNone);
end;

procedure TTextEditorColors.SetEditorMethodItalicForeground(const AValue: TColor);
begin
  FEditorMethodItalicForeground := SetColorDef(AValue, TColors.Navy);
end;

procedure TTextEditorColors.SetEditorMethodNameBackground(const AValue: TColor);
begin
  FEditorMethodNameBackground := SetColorDef(AValue, TColors.SysNone);
end;

procedure TTextEditorColors.SetEditorMethodNameForeground(const AValue: TColor);
begin
  FEditorMethodNameForeground := SetColorDef(AValue, TColors.Black);
end;

procedure TTextEditorColors.SetEditorNumberBackground(const AValue: TColor);
begin
  FEditorNumberBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorNumberForeground(const AValue: TColor);
begin
  FEditorNumberForeground := SetColorDef(AValue, TColors.Blue);
end;

procedure TTextEditorColors.SetEditorReservedWordBackground(const AValue: TColor);
begin
  FEditorReservedWordBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorReservedWordForeground(const AValue: TColor);
begin
  FEditorReservedWordForeground := SetColorDef(AValue, TColors.Navy);
end;

procedure TTextEditorColors.SetEditorStringBackground(const AValue: TColor);
begin
  FEditorStringBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorStringForeground(const AValue: TColor);
begin
  FEditorStringForeground := SetColorDef(AValue, TColors.Blue);
end;

procedure TTextEditorColors.SetEditorSymbolBackground(const AValue: TColor);
begin
  FEditorSymbolBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorSymbolForeground(const AValue: TColor);
begin
  FEditorSymbolForeground := SetColorDef(AValue, TColors.Navy);
end;

procedure TTextEditorColors.SetEditorValueBackground(const AValue: TColor);
begin
  FEditorValueBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorValueForeground(const AValue: TColor);
begin
  FEditorValueForeground := SetColorDef(AValue, TColors.Navy);
end;

procedure TTextEditorColors.SetEditorWebLinkBackground(const AValue: TColor);
begin
  FEditorWebLinkBackground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetEditorWebLinkForeground(const AValue: TColor);
begin
  FEditorWebLinkForeground := SetColorDef(AValue, TColors.Blue);
end;

procedure TTextEditorColors.SetLeftMarginActiveLineBackground(const AValue: TColor);
begin
  FLeftMarginActiveLineBackground := SetColorDef(AValue, TDefaultColors.ActiveLineBackground);
end;

procedure TTextEditorColors.SetLeftMarginActiveLineBackgroundUnfocused(const AValue: TColor);
begin
  FLeftMarginActiveLineBackgroundUnfocused := SetColorDef(AValue, TDefaultColors.ActiveLineBackgroundUnfocused);

  DoChange;
end;

procedure TTextEditorColors.SetLeftMarginActiveLineNumber(const AValue: TColor);
begin
  FLeftMarginActiveLineNumber := SetColorDef(AValue, TColors.SysNone);

  DoChange;
end;

procedure TTextEditorColors.SetLeftMarginBackground(const AValue: TColor);
begin
  FLeftMarginBackground := SetColorDef(AValue, TDefaultColors.LeftMarginBackground);

  DoChange;
end;

procedure TTextEditorColors.SetLeftMarginBookmarkPanelBackground(const AValue: TColor);
begin
  FLeftMarginBookmarkPanelBackground := SetColorDef(AValue, TColors.SysNone);

  DoChange;
end;

procedure TTextEditorColors.SetLeftMarginBorder(const AValue: TColor);
begin
  FLeftMarginBorder := SetColorDef(AValue, TDefaultColors.LeftMarginBackground);

  DoChange;
end;

procedure TTextEditorColors.SetLeftMarginLineNumberLine(const AValue: TColor);
begin
  FLeftMarginLineNumberLine := SetColorDef(AValue, TDefaultColors.LineNumbers);

  DoChange;
end;

procedure TTextEditorColors.SetLeftMarginLineNumbers(const AValue: TColor);
begin
  FLeftMarginLineNumbers := SetColorDef(AValue, TColors.SysWindowText);

  DoChange;
end;

procedure TTextEditorColors.SetLeftMarginLineStateModified(const AValue: TColor);
begin
  FLeftMarginLineStateModified := SetColorDef(AValue, TColors.Yellow);
end;

procedure TTextEditorColors.SetLeftMarginLineStateNormal(const AValue: TColor);
begin
  FLeftMarginLineStateNormal := SetColorDef(AValue, TColors.Lime);
end;

procedure TTextEditorColors.SetMatchingPairMatched(const AValue: TColor);
begin
  FMatchingPairMatched := SetColorDef(AValue, TColors.Aqua);
end;

procedure TTextEditorColors.SetMatchingPairUnderline(const AValue: TColor);
begin
  FMatchingPairUnderline := SetColorDef(AValue, TDefaultColors.MatchingPairUnderline);
end;

procedure TTextEditorColors.SetMatchingPairUnmatched(const AValue: TColor);
begin
  FMatchingPairUnmatched := SetColorDef(AValue, TColors.Yellow);
end;

procedure TTextEditorColors.SetMinimapBackground(const AValue: TColor);
begin
  FMinimapBackground := SetColorDef(AValue, TColors.SysNone);
end;

procedure TTextEditorColors.SetMinimapBookmark(const AValue: TColor);
begin
  FMinimapBookmark := SetColorDef(AValue, TDefaultColors.MinimapBookmark);
end;

procedure TTextEditorColors.SetMinimapSearchResult(const AValue: TColor);
begin
  FMinimapSearchResult := SetColorDef(AValue, TDefaultColors.MinimapSearchResult);
end;

procedure TTextEditorColors.SetMinimapSelection(const AValue: TColor);
begin
  FMinimapSelection := SetColorDef(AValue, TDefaultColors.MinimapSelection);
end;

procedure TTextEditorColors.SetMinimapVisibleRows(const AValue: TColor);
begin
  FMinimapVisibleRows := SetColorDef(AValue, TDefaultColors.MinimapVisibleRows);
end;

procedure TTextEditorColors.SetRightMargin(const AValue: TColor);
begin
  FRightMargin := SetColorDef(AValue, TColors.Silver);
end;

procedure TTextEditorColors.SetRightMovingEdge(const AValue: TColor);
begin
  FRightMovingEdge := SetColorDef(AValue, TColors.Silver);
end;

procedure TTextEditorColors.SetRulerBackground(const AValue: TColor);
begin
  FRulerBackground := SetColorDef(AValue, TDefaultColors.LeftMarginBackground);
end;

procedure TTextEditorColors.SetRulerBorder(const AValue: TColor);
begin
  FRulerBorder := SetColorDef(AValue, TDefaultColors.LineNumbers);
end;

procedure TTextEditorColors.SetRulerLines(const AValue: TColor);
begin
  FRulerLines := SetColorDef(AValue, TDefaultColors.LineNumbers);
end;

procedure TTextEditorColors.SetRulerMovingEdge(const AValue: TColor);
begin
  FRulerMovingEdge := SetColorDef(AValue, TColors.Silver);
end;

procedure TTextEditorColors.SetRulerNumbers(const AValue: TColor);
begin
  FRulerNumbers := SetColorDef(AValue, TDefaultColors.LineNumbers);
end;

procedure TTextEditorColors.SetRulerSelection(const AValue: TColor);
begin
  FRulerSelection := SetColorDef(AValue, TDefaultColors.ActiveLineBackground);
end;

procedure TTextEditorColors.SetScrollBarThumb(const AValue: TColor);
begin
  FScrollBarThumb := SetColorDef(AValue, TDefaultColors.ScrollBarThumb);
end;

procedure TTextEditorColors.SetScrollBarThumbDrag(const AValue: TColor);
begin
  FScrollBarThumbDrag := SetColorDef(AValue, TDefaultColors.ScrollBarThumbDrag);
end;

procedure TTextEditorColors.SetScrollBarThumbHot(const AValue: TColor);
begin
  FScrollBarThumbHot := SetColorDef(AValue, TDefaultColors.ScrollBarThumbHot);
end;

procedure TTextEditorColors.SetScrollBarTrack(const AValue: TColor);
begin
  FScrollBarTrack := SetColorDef(AValue, TDefaultColors.ScrollBarTrack);
end;

procedure TTextEditorColors.SetSearchHighlighterBackground(const AValue: TColor);
begin
  FSearchHighlighterBackground := SetColorDef(AValue, TDefaultColors.SearchHighlighter);
end;

procedure TTextEditorColors.SetSearchHighlighterActive(const AValue: TColor);
begin
  { 주의: 기본을 <c>SysNone</c> 으로 둔다 — 「정하지 않음」이면 그리는 쪽이 <b>보통 강조색</b>을
    그대로 쓴다. 그래야 이 색을 모르는 기존 앱의 화면이 달라지지 않는다. }
  FSearchHighlighterActive := SetColorDef(AValue, TColors.SysNone);
end;

procedure TTextEditorColors.SetSearchHighlighterBorder(const AValue: TColor);
begin
  FSearchHighlighterBorder := SetColorDef(AValue, TColors.SysNone);
end;

procedure TTextEditorColors.SetSearchHighlighterForeground(const AValue: TColor);
begin
  FSearchHighlighterForeground := SetColorDef(AValue, TColors.Black);
end;

procedure TTextEditorColors.SetSearchInSelectionBackground(const AValue: TColor);
begin
  FSearchInSelectionBackground := SetColorDef(AValue, TDefaultColors.SearchInSelectionBackground);
end;

procedure TTextEditorColors.SetSearchMapActiveLine(const AValue: TColor);
begin
  FSearchMapActiveLine := SetColorDef(AValue, TDefaultColors.ActiveLineBackgroundUnfocused);
end;

procedure TTextEditorColors.SetSearchMapBackground(const AValue: TColor);
begin
  FSearchMapBackground := SetColorDef(AValue, TColors.SysNone);
end;

procedure TTextEditorColors.SetSearchMapForeground(const AValue: TColor);
begin
  FSearchMapForeground := SetColorDef(AValue, TDefaultColors.SearchHighlighter);
end;

procedure TTextEditorColors.SetSelectionBackground(const AValue: TColor);
begin
  FSelectionBackground := SetColorDef(AValue, TDefaultColors.Selection);
end;

procedure TTextEditorColors.SetSelectionBackgroundUnfocused(const AValue: TColor);
begin
  FSelectionBackgroundUnfocused := SetColorDef(AValue, TDefaultColors.SelectionUnfocused);
end;

procedure TTextEditorColors.SetSelectionForeground(const AValue: TColor);
begin
  FSelectionForeground := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetSelectionForegroundUnfocused(const AValue: TColor);
begin
  FSelectionForegroundUnfocused := SetColorDef(AValue, TColors.White);
end;

procedure TTextEditorColors.SetSyncEditBackground(const AValue: TColor);
begin
  FSyncEditBackground := SetColorDef(AValue, TDefaultColors.SearchInSelectionBackground);
end;

procedure TTextEditorColors.SetSyncEditEditBorder(const AValue: TColor);
begin
  FSyncEditEditBorder := SetColorDef(AValue, TColors.Black);
end;

procedure TTextEditorColors.SetSyncEditWordBorder(const AValue: TColor);
begin
  FSyncEditWordBorder := SetColorDef(AValue, TDefaultColors.Selection);
end;

procedure TTextEditorColors.SetWordWrapIndicatorArrow(const AValue: TColor);
begin
  FWordWrapIndicatorArrow := SetColorDef(AValue, TDefaultColors.WordWrapIndicatorArrow);
end;

procedure TTextEditorColors.SetWordWrapIndicatorLines(const AValue: TColor);
begin
  FWordWrapIndicatorLines := SetColorDef(AValue, TDefaultColors.WordWrapIndicatorLines);
end;

end.
