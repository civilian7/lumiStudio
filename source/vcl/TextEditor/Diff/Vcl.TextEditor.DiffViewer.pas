unit Vcl.TextEditor.DiffViewer;

{$I Vcl.TextEditor.Defines.inc}

// TextEditor.SCDiffViewer: side-by-side compare view (the VS Code compare editor model).
//
// The two editors are loaded with the source text as is. Lines are aligned not by inserting blank lines but by
// attaching hatched view zones for the missing number of lines (screen rows if word wrap is on) at the end of
// the shorter side's hunk. So the ContentHeight of both sides is equal, and scrolling is moved 1:1 in pixels.
// The point of this structure is that line numbers, search and copy match the source.

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Types,
  System.UITypes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.ExtCtrls,
  Vcl.WinForms,
  Vcl.Graphics,
  Vcl.Bar,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Labels,
  Vcl.PaintBox,
  Vcl.Panel,
  Vcl.Splitter,
  Vcl.UIAProvider,
  Vcl.TextEditor,
  Vcl.TextEditor.Diff,
  Vcl.TextEditor.Types;
{$ENDREGION}

const
  /// <summary>Internal message of the compare view (sent only to its own window) to match the left and right scrolling
///   again after zooming ends.</summary>
  WM_SCDIFF_RESYNC = WM_APP + $5D1;
  /// <summary>Internal message of the compare view (sent only to its own window) to open the expand menu after a folded
  ///   line is clicked (or Enter).</summary>
  /// <remarks>WParam bit 0 = side (0 left, 1 right), bit 1 = opened by keyboard. LParam = 0-based line of that
  ///   side.</remarks>
  WM_SCDIFF_UNCHANGED_MENU = WM_APP + $5D2;
  /// <summary>Number of lines by which a folded unchanged section is expanded further up or down at a time (a line
///   count, so independent of DPI).</summary>
  DIFF_EXPAND_STEP = 20;

type
  /// <summary>Which side of the compare view: left is the original (old), right the modified (new).</summary>
  TDiffSide = (
    dsLeft,
    dsRight
  );
  /// <summary>Set of sides of the compare view.</summary>
  TDiffSides = set of TDiffSide;

  /// <summary>How to expand a folded unchanged section: part of the top, all, or part of the bottom.</summary>
  TDiffExpandMode = (
    demAbove,
    demAll,
    demBelow
  );
  /// <summary>Set of expand modes.</summary>
  TDiffExpandModes = set of TDiffExpandMode;

  /// <summary>Kind of left/right line alignment area.</summary>
  TDiffPadKind = (
    /// <summary>Hatched area at the end of a change section: as many rows as the shorter side lacks (it looks like part
///   of the change).</summary>
    dpkHatch,
    /// <summary>Blank area filling the difference that arises when unchanged identical lines wrap into different row
///   counts on the two sides (word wrap): not a change.</summary>
    dpkBlank
  );

  /// <summary>One area (view zone) attached to one side's editor to align the left and right screen rows.</summary>
  TDiffPad = record
    /// <summary>The side to attach the area to.</summary>
    Side: TDiffSide;
    /// <summary>0-based line the area is attached to: the area is placed above this line. If equal to the line
///   count of that side, it is below the last line.</summary>
    Line: Integer;
    /// <summary>Area height (screen rows, 1 or more).</summary>
    Rows: Integer;
    /// <summary>Area kind.</summary>
    Kind: TDiffPadKind;
  end;
  /// <summary>List of line alignment areas, in line order (for the same line, in the order attached).</summary>
  TDiffPads = TArray<TDiffPad>;

  /// <summary>A chance for the host to decorate the editor the compare view made (font, highlight definition, gutter and
  ///   so on).</summary>
  /// <param name="ASender">The compare view</param>
  /// <param name="AEditor">The editor to decorate</param>
  /// <param name="ASide">The side the editor is on</param>
  TDiffSetupEditorEvent = procedure(ASender: TObject; AEditor: TTextEditor; ASide: TDiffSide) of object;

  /// <summary>Right before a change section (or all) is applied to one side: a chance for the host to take over the
  ///   apply.</summary>
  /// <param name="ASender">The compare view.</param>
  /// <param name="ATarget">The side that receives the content. The sending side is the opposite one.</param>
  /// <param name="AStart">First line to replace on the receiving side (0-based, line numbers of the compare view
  ///   editor). For a pure addition, the place to insert: insert before that line; if equal to the receiving
  ///   side's line count, append after the end.</param>
  /// <param name="ACount">Number of lines to delete on the receiving side. 0 means a pure addition (nothing to
  ///   delete).</param>
  /// <param name="ALines">The sending side's source lines to put there (before normalization even when ignoring
  ///   whitespace). They contain no line break characters: the host joins them with its document's line
  ///   breaks. Empty means a pure deletion.</param>
  /// <param name="AHandled">Set to True if the host applied it. The compare view then mirrors the same change in its
  ///   on-screen copy (even if the receiving editor is read-only) and compares again. Left False, the compare view
  ///   modifies the receiving editor as usual (does nothing if it is read-only).</param>
  /// <remarks>
  ///   The final line break (a single line break at the end of the text) is not passed: if the host takes over, the
  ///   receiving side's final line break stays as it is.
  ///   <para>It is also called only once when applying just the selected lines (when lines are selected in
  ///   <c>CopyCurrentToRight</c>/<c>CopyCurrentToLeft</c>): the range is the receiving side's lines from the first to
  ///   the last selected row, and unselected changed lines between them and identical lines between changes are in
  ///   <c>ALines</c> as the receiving side's original lines. So in the host document too one undo brings it
  ///   back.</para>
  ///   Warning: if <c>SetTexts</c> loads new text inside the handler (e.g. reloading because the host's text changed
  ///   after the comparison), the compare view does nothing after that, because the line numbers passed refer to the
  ///   old text.
  /// </remarks>
  TDiffApplyHunkEvent = procedure(ASender: TObject; ATarget: TDiffSide; AStart, ACount: Integer;
    const ALines: TArray<string>; var AHandled: Boolean) of object;

  /// <summary>Right before the right-click menu of a change section is shown: a chance for the host to add its items or
  ///   change the default ones.</summary>
  /// <param name="ASender">The compare view.</param>
  /// <param name="AIndex">The change section the menu was opened on (0-based, less than <c>ChangeCount</c>).</param>
  /// <param name="AMenu">Menu already holding the default items (apply, copy content, go to the moved pair,
  ///   previous/next change). Items are found by <c>Name</c> (<c>miDiffHunkApplyRight</c>,
  ///   <c>miDiffHunkApplyLeft</c>, <c>miDiffHunkCopyLeft</c>, <c>miDiffHunkCopyRight</c>, <c>miDiffHunkGotoMoved</c>,
  ///   <c>miDiffHunkPrev</c>, <c>miDiffHunkNext</c>: apply for a side that cannot receive, and pair navigation for a
  ///   section without a move, are not there at all).</param>
  /// <remarks>
  ///   The menu is emptied and rebuilt on every opening: added items live only that once. Warning: do not clear or
  ///   free this menu inside an item's click handler (the menu is still holding the item while closing).
  /// </remarks>
  TDiffHunkMenuEvent = procedure(ASender: TObject; AIndex: Integer; AMenu: TPopupMenu) of object;

  /// <summary>The connector area between the two editors. Joins the same change section on the left and right with a
  ///   band.</summary>
  /// <remarks>Calls <c>OnPaint</c> after painting the background. The compare view draws the bands.</remarks>
  TDiffConnector = class(TPaintBox)
  private
    FOnLeave: TNotifyEvent;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    /// <summary>Called when the mouse leaves the area (kept separate because <c>OnMouseLeave</c> is not
///   republished).</summary>
    property OnLeave: TNotifyEvent read FOnLeave write FOnLeave;
  end;

  /// <summary>A compare view that places two texts side by side and shows what changed.</summary>
  /// <remarks>
  ///   The two editors load the source text as is, and hatched view zones on the shorter side make the two heights
  ///   equal. Scrolling is synchronized 1:1 in pixels. Changed lines are painted by mixing the theme tokens diff.*
  ///   into the background, and changed words within modified lines are painted darker once more.
  ///   <para>Word wrap is applied to both editors together through the single <c>WordWrap</c> (off by default: the
  ///   compare view decides the editor's WordWrap.Active). When on, one line grows into several rows on screen, and
  ///   even the same text gets different row counts because the widths differ (split line, gutter digits). So lines
  ///   are aligned by screen row count, not line count: change sections get a hatched area at the end of the
  ///   shorter side for the difference of the row sums, and unchanged identical lines with different row counts get
  ///   a blank area right after that line on the shorter side (no hatching, since it is not a change)
  ///   (<c>DiffAlignPads</c>). Only then do the tops of paired lines stand at the same Y on both sides and
  ///   ContentHeight is equal, so 1:1 pixel scrolling works. When row counts change through width, zoom, editing or
  ///   folding, the editor's OnWrapChanged is received and the areas are recomputed (if the areas are the same they
  ///   are not re-applied, which stops the feedback).</para>
  ///   <para>Folding that the highlighter applies by itself (comments, blocks and so on) is not used in the compare
  ///   view: the left and right structures differ, so folding only one side would break the heights; such folds are
  ///   unfolded as soon as they arise. Folding unchanged sections is a separate folding the compare view applies
  ///   itself (HideUnchanged).</para>
  ///   <para>Load text only with SetTexts: changing an editor's Lines.Text directly leaves the comparison result
  ///   (hunks, hatched areas) behind.</para>
  ///   <para>Zooming on one side (Ctrl+wheel, Ctrl+ +/−/0) matches the other to the same scale: with different line
  ///   heights the hatched areas and ContentHeight disagree and 1:1 scrolling breaks.</para>
  ///   <para>Scroll bars reserve space (so text is not laid under them). If either side overflows horizontally, both
  ///   reserve the horizontal bar: reserving only the overflowing side would lower only its text area, the maximum
  ///   vertical positions would differ, and the lines would drift apart at the bottom. Matched again on re-compare,
  ///   folding, zoom, resize and split line movement.</para>
  ///   <para>It reports to UIA as a group (urGroup): the text is exposed by each child editor through its own window,
  ///   so reporting it again here would read the same content twice. Instead the change sections of the
  ///   connector area are given as elements: one item per section (name "변경 3/7 · 왼쪽 12–15줄 · 오른쪽 12–16줄",
  ///   value modified/added/deleted, Invoke = go to that change) with "오른쪽에 적용" and "왼쪽에 적용" buttons under it
  ///   (Invoke = <c>CopyHunkToRight</c>/<c>CopyHunkToLeft</c>). The button of a side that cannot receive is not given
  ///   (same as the connector buttons on screen). With more than 300 sections only the sections visible in the
  ///   connector area and the current change (<c>CurrentChange</c>) are given: the element list is rebuilt on every
  ///   navigation step, so giving all of them would slow assistive technology on large comparisons.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TDiffViewer = class(TCustomControl, IAccessibleControl)
  private type
    // Comparison state of one side's text: one per side so that both are re-compared and copied by the same rules.
    TSideText = record
      // Text last reported: if the same, no change notification is raised.
      LastText: string;
      // Line break of the document: lines created by input and copy follow it too.
      LineBreak: string;
      // Editor line count at the last comparison: if different, there is an edit not yet re-compared.
      LineCount: Integer;
      // Lines used in the comparison (editor lines as is, before normalization).
      Lines: TArray<string>;
      // The final line break is not visible as an editor line, so undo does not bring it back: the text before and after a
      //   copy that touched the end of the text and the final line break at that time are noted, and if the buffer is
      //   the same as that text on re-compare, the final line break is restored.
      SnapAfterBreak: string;
      SnapAfterText: string;
      SnapBeforeBreak: string;
      SnapBeforeText: string;
      Snapshot: Boolean;
      TrailingBreak: string;
    end;
  private
    // The moved block containing the caret (index into FMoves, -1 if none): the connector area links only this pair with
// an outline.
    FActiveMove: Integer;
    FAddedLines: Integer;
    FAlignedWidth: Integer;
    // Hunks to attach hatched areas to: includes hunks removed from FHunks by ignoring blank lines (left/right line
// alignment is kept regardless of ignoring).
    FAlignHunks: TDiffHunks;
    FAppSeparator: TToolSeparator;
    FApplyAll: TBarDropdownItem;
    FApplyAllLeft: TToolSubItem;
    FApplyAllRight: TToolSubItem;
    FApplySeparator: TToolSeparator;
    FApplyTargets: TDiffSides;
    // Per side, the lines with a blank area (dpkBlank) and their row counts (X = line, Y = rows, in line order): filled
// only with word wrap. Used by TextTopY.
    FBlankRows: array[TDiffSide] of TArray<TPoint>;
    FBtnApplyLeft: TToolItem;
    FBtnApplyRight: TToolItem;
    FBtnHideUnchanged: TToolToggleButton;
    FBtnNext: TToolItem;
    FBtnPrev: TToolItem;
    FCaretEditor: TTextEditor;
    FConnector: TDiffConnector;
    FContextLines: Integer;
    FCurrent: Integer;
    FDetectMoves: Boolean;
    FHeader: TPanel;
    FHideUnchanged: Boolean;
    FHotHunk: Integer;
    FHunkMenu: TPopupMenu;
    FHotMove: Integer;
    FHunks: TDiffHunks;
    FIgnore: TBarDropdownItem;
    FIgnoreBlankLines: Boolean;
    FIgnoreBlankLinesItem: TToolSubItem;
    FIgnoreCase: Boolean;
    FIgnoreCaseItem: TToolSubItem;
    FIgnoreTrailingWhitespace: Boolean;
    FIgnoreTrailingWhitespaceItem: TToolSubItem;
    FIgnoreWhitespace: Boolean;
    FIgnoreWhitespaceItem: TToolSubItem;
    FLeft: TTextEditor;
    FLeftKind: TArray<TDiffRowKind>;
    // Per line, the moved block containing it (index into FMoves, -1 if none).
    FLeftMove: TArray<Integer>;
    FLeftRanges: TArray<TDiffCharRanges>;
    FModifiedReadOnly: Boolean;
    FMoves: TDiffMoves;
    FNavEditor: TTextEditor;
    FNavigating: Boolean;
    FNavIndex: Integer;
    FNavLeftPos: TTextEditorTextPosition;
    FNavRightPos: TTextEditorTextPosition;
    FOriginalReadOnly: Boolean;
    FOverview: TPaintBox;
    FOverviewGrab: Integer;
    FPendingSides: TDiffSides;
    FPrevLeftCaretChanged: TTextEditorCaretChangedEvent;
    FPrevLeftChange: TNotifyEvent;
    FPrevLeftChangeScale: TTexteditorChangeScaleEvent;
    FPrevLeftContextPopup: TContextPopupEvent;
    FPrevLeftFoldChanged: TNotifyEvent;
    FPrevLeftKeyDown: TKeyEvent;
    FPrevLeftMouseUp: TMouseEvent;
    FPrevLeftWrapChanged: TNotifyEvent;
    FPrevRightCaretChanged: TTextEditorCaretChangedEvent;
    FPrevRightChange: TNotifyEvent;
    FPrevRightChangeScale: TTexteditorChangeScaleEvent;
    FPrevRightContextPopup: TContextPopupEvent;
    FPrevRightFoldChanged: TNotifyEvent;
    FPrevRightKeyDown: TKeyEvent;
    FPrevRightMouseUp: TMouseEvent;
    FPrevRightWrapChanged: TNotifyEvent;
    FRediffTimer: TTimer;
    FRemovedLines: Integer;
    // Lines the user expanded with "N more lines up/down" (per side, 0-based [X, Y]): these lines are not folded when
    //   folding is applied again. Left and right point to the same lines (on re-compare they are moved from the
    //   unedited side to the edited side).
    FRevealed: array[TDiffSide] of TArray<TPoint>;
    FRight: TTextEditor;
    FRightKind: TArray<TDiffRowKind>;
    FRightMove: TArray<Integer>;
    FRightRanges: TArray<TDiffCharRanges>;
    FRows: TDiffRows;
    FShowApplyAll: Boolean;
    FShowHeader: Boolean;
    FSplitMoved: Boolean;
    FSplitter: TSplitter;
    FSummary: TToolText;
    FSyncing: Boolean;
    FTexts: array[TDiffSide] of TSideText;
    // Increments on each SetTexts: the mark for telling whether the host's apply handler loaded new text.
    FTextsGen: Integer;
    FTitleLeft: TLabel;
    FTitleRight: TLabel;
    FToolBar: TToolBar;
    FUnchangedMenu: TPopupMenu;
    FWordWrap: Boolean;
    // Line alignment areas last attached to the editors: on row count change notifications, the same areas are not
// re-applied (blocks feedback).
    FZonePads: TDiffPads;
    FZoomSource: TTextEditor;

    FOnApplyHunk: TDiffApplyHunkEvent;
    FOnCurrentChange: TNotifyEvent;
    FOnHunkMenu: TDiffHunkMenuEvent;
    FOnModifiedChange: TNotifyEvent;
    FOnOriginalChange: TNotifyEvent;
    FOnSetupEditor: TDiffSetupEditorEvent;
    procedure ApplyFolds(const AAnchor: TTextEditor = nil);
    procedure ApplyFoldTexts;
    procedure ApplyHeaderTexts;
    procedure ApplyLines(const ATarget: TDiffSide; const AStart, ACount: Integer; const ALines: TArray<string>;
      const AReachesEnd: Boolean);
    procedure ApplyWidths;
    procedure ApplyZones(const AAnchor: TTextEditor = nil; const AOnlyIfChanged: Boolean = False);
    procedure BuildHeader;
    function  CanApplyTo(const ATarget: TDiffSide): Boolean;
    function  CaretHunk: Integer;
    function  CaretMove: Integer;
    procedure ClearRevealed;
    function  CompareKey(const ALine: string): string;
    function  ComputeCurrent: Integer;
    function  ComputePads: TDiffPads;
    procedure CopyAll(const ATarget: TDiffSide);
    function  CopyButtonRect(const AIndex: Integer; const ATarget: TDiffSide): TRect;
    procedure CopyCurrent(const ATarget: TDiffSide);
    procedure CopyHunk(const AIndex: Integer; const ATarget: TDiffSide);
    procedure CopyRows(const ATarget, ASelSide: TDiffSide; const AFirst, ALast, AFirstRow, ALastRow: Integer);
    function  CreateEditor(const AName: string): TTextEditor;
    procedure DoConnectorContextPopup(ASender: TObject; AMousePos: TPoint; var AHandled: Boolean);
    procedure DoConnectorLeave(ASender: TObject);
    procedure DoConnectorMouseDown(ASender: TObject; AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
    procedure DoConnectorMouseMove(ASender: TObject; AShift: TShiftState; AX, AY: Integer);
    procedure DoConnectorPaint(ASender: TObject; AD2D: TD2DCanvas);
    procedure DoEditorCaretChanged(const ASender: TObject; const AX, AY: Integer; const AOffset: Integer);
    procedure DoEditorChange(ASender: TObject);
    procedure DoEditorChangeScale(const ASender: TObject; const AMultiplier, ADivider: Integer;
      const AIsDpiChange: Boolean);
    procedure DoEditorContextPopup(ASender: TObject; AMousePos: TPoint; var AHandled: Boolean);
    procedure DoEditorFoldChanged(ASender: TObject);
    procedure DoEditorKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure DoEditorMouseUp(ASender: TObject; AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
    procedure DoEditorScroll(const ASender: TObject; const AScrollBar: TScrollBarKind);
    procedure DoEditorWrapChanged(ASender: TObject);
    procedure DoHideUnchangedToggled(AChecked: Boolean);
    procedure DoLineColors(const ASender: TObject; const ALine: Integer; var AUseColors: Boolean;
      var AForeground: TColor; var ABackground: TColor);
    procedure DoOverviewMouseDown(ASender: TObject; AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
    procedure DoOverviewMouseMove(ASender: TObject; AShift: TShiftState; AX, AY: Integer);
    procedure DoOverviewPaint(ASender: TObject; AD2D: TD2DCanvas);
    procedure DoRediffTimer(ASender: TObject);
    procedure DoSplitterMoved(ASender: TObject);
    procedure DoTokenAttribute(const ASender: TObject; const AText: string; const ALine: Integer; const AChar: Integer;
      var AForegroundColor: TColor; var ABackgroundColor: TColor; var AStyles: TFontStyles;
      var AUnderline: TTextEditorUnderline; var AUnderlineColor: TColor);
    function  EditorOf(const ASide: TDiffSide): TTextEditor;
    procedure EnforceEditorOptions(const AEditor: TTextEditor);
    procedure ExpandFoldAround(const AHunk: TDiffHunk);
    procedure ExpandFoldsWithin(const ARanges: TArray<TPoint>; const AKeySide: TDiffSide);
    procedure ExpandForeignFolds(const AEditor: TTextEditor);
    procedure FinishApply(const ATarget: TDiffSide);
    procedure FlushPendingRediff;
    function  GetChangeCount: Integer;
    function  GetLeftTitle: string;
    function  GetModifiedText: string;
    function  GetOriginalText: string;
    function  GetRightTitle: string;
    function  GetSummaryText: string;
    procedure GotoHunk(const AIndex: Integer);
    function  GotoPartnerOf(const ASide: TDiffSide; const ALine: Integer): Boolean;
    function  HalfLeftWidth(const AClientWidth: Integer): Integer;
    procedure HookEditorEvents;
    function  HunkAtConnector(const AY: Integer): Integer;
    function  HunkAtLine(const ALeftSide: Boolean; const ALine: Integer): Integer;
    procedure HunkBand(const AHunk: TDiffHunk; out ALeftTop, ALeftBottom, ARightTop, ARightBottom: Integer);
    procedure InitSideText(const ASide: TDiffSide; const AText: string);
    procedure InvalidateAll;
    function  IsOwnCaretChanged(const AEvent: TTextEditorCaretChangedEvent): Boolean;
    function  IsCaretVisible(const AEditor: TTextEditor): Boolean;
    function  IsEditPending(const ASide: TDiffSide): Boolean;
    function  IsOwnChange(const AEvent: TNotifyEvent): Boolean;
    function  IsOwnChangeScale(const AEvent: TTexteditorChangeScaleEvent): Boolean;
    function  IsOwnContextPopup(const AEvent: TContextPopupEvent): Boolean;
    function  IsOwnFoldChanged(const AEvent: TNotifyEvent): Boolean;
    function  IsOwnKeyDown(const AEvent: TKeyEvent): Boolean;
    function  IsOwnMouseUp(const AEvent: TMouseEvent): Boolean;
    function  IsOwnWrapChanged(const AEvent: TNotifyEvent): Boolean;
    procedure LayoutTitles;
    function  LineColor(const ALeftSide: Boolean): TColor;
    function  LinesHeight(const AEditor: TTextEditor; const AStart, ACount: Integer): Integer;
    procedure LockPaint;
    function  MoveAtConnector(const AX, AY: Integer): Integer;
    procedure MoveBand(const AMove: TDiffMove; out ALeftTop, ALeftBottom, ARightTop, ARightBottom: Integer);
    procedure MirrorApplied(const ATarget: TDiffSide; const AStart, ACount: Integer; const ALines: TArray<string>);
    procedure MirrorFolds(const ASource: TTextEditor);
    function  MoveInHunk(const AIndex: Integer; out ASide: TDiffSide; out ALine: Integer): Boolean;
    function  NavigatedHunk: Integer;
    procedure NotifySetupEditors;
    function  OverviewViewport: TRect;
    procedure PaintBand(ACanvas: TD2DCanvas; const AHunk: TDiffHunk; const ACurrent, AHot: Boolean);
    procedure PaintHatch(ACanvas: TD2DCanvas; const ARect: TRect);
    procedure PaintMoves(ACanvas: TD2DCanvas);
    procedure Rediff;
    procedure Refold(const AAnchor: TTextEditor);
    function  ReferenceLine(out AEditor: TTextEditor; out ALine: Integer): Boolean;
    procedure RefreshCurrent;
    procedure RefreshSideText(const ASide: TDiffSide);
    procedure ReplaceLines(const ASide: TDiffSide; const AStart, ACount: Integer; const ALines: TArray<string>);
    procedure RequestUnchangedMenu(const ASide: TDiffSide; const ALine: Integer; const AKeyboard: Boolean);
    procedure ResyncScroll(const ASource: TTextEditor = nil);
    procedure ScrollOverviewTo(const AY: Integer);
    function  SelectedRowSpan(const ASide: TDiffSide; const AFirst, ALast: Integer; out AFirstRow,
      ALastRow: Integer): Boolean;
    function  SelectionLines(out ASide: TDiffSide; out AFirst, ALast: Integer): Boolean;
    procedure SetApplyTargets(const AValue: TDiffSides);
    procedure SetContextLines(const AValue: Integer);
    procedure SetDetectMoves(const AValue: Boolean);
    procedure SetHideUnchanged(const AValue: Boolean);
    procedure SetIgnoreBlankLines(const AValue: Boolean);
    procedure SetIgnoreCase(const AValue: Boolean);
    procedure SetIgnoreOption(var AField: Boolean; const AValue: Boolean);
    procedure SetIgnoreTrailingWhitespace(const AValue: Boolean);
    procedure SetIgnoreWhitespace(const AValue: Boolean);
    procedure SetLeftTitle(const AValue: string);
    procedure SetModifiedReadOnly(const AValue: Boolean);
    procedure SetOnApplyHunk(const AValue: TDiffApplyHunkEvent);
    procedure SetOnSetupEditor(const AValue: TDiffSetupEditorEvent);
    procedure SetOriginalReadOnly(const AValue: Boolean);
    procedure SetRightTitle(const AValue: string);
    procedure SetShowApplyAll(const AValue: Boolean);
    procedure SetShowHeader(const AValue: Boolean);
    procedure SetWordWrap(const AValue: Boolean);
    function  SideOf(const ASender: TObject): TDiffSide;
    function  SideReadOnly(const ASide: TDiffSide): Boolean;
    function  SideText(const ASide: TDiffSide): string;
    procedure SyncScrollBarReserve;
    function  TextTopY(const AEditor: TTextEditor; const ALine: Integer): Integer;
    function  TopTextLine: Integer;
    function  UnchangedFoldIndex(const ASide: TDiffSide; const ALine: Integer): Integer;
    procedure UnhookEditorEvents;
    procedure UpdateActiveMove;
    procedure UnlockPaint;
    procedure UpdateApplyButtons;
    procedure UpdateHeaderHeight;
    procedure UpdateIgnoreItems;
    procedure UpdateSummary;
    procedure WMSCDiffResync(var AMessage: TMessage); message WM_SCDIFF_RESYNC;
    procedure WMSCDiffUnchangedMenu(var AMessage: TMessage); message WM_SCDIFF_UNCHANGED_MENU;
    procedure WMSetFocus(var AMessage: TWMSetFocus); message WM_SETFOCUS;

    // IAccessibleControl: group (urGroup). The grounds are in the class remarks.
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    procedure UIAElementInvoke(const AId: Integer);
    function  UIAElements: TUIAElements;
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementToggle(const AId: Integer);
    function  UIAEnabled: Boolean;
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
    procedure UIAInvoke;
    function  UIAName: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAReadOnly: Boolean;
    function  UIARole: TUIARole;
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIASetValue(const AValue: string);
    procedure UIAToggle;
    function  UIAToggleState: TUIAToggle;
    function  UIAValue: string;
  protected
    procedure AlignControls(AControl: TControl; var ARect: TRect); override;
    /// <summary>When the language changes, rewrites the header button captions, tooltips, accessibility names and summary
///   text in the new language.</summary>
    procedure ApplyLanguage; override;
    procedure ChangeScale(AM, AD: Integer; AIsDpiChange: Boolean); override;
    /// <summary>Reports that the current change section changed: calls <c>OnCurrentChange</c>.</summary>
    procedure DoCurrentChange; virtual;
    /// <summary>Called after all default items are put into the change section menu: calls <c>OnHunkMenu</c>.</summary>
    /// <param name="AIndex">The change section the menu was opened on (0-based).</param>
    /// <param name="AMenu">Menu holding the default items.</param>
    procedure DoHunkMenu(const AIndex: Integer; const AMenu: TPopupMenu); virtual;
    /// <summary>Reports that the modified text was compared again: calls <c>OnModifiedChange</c>.</summary>
    procedure DoModifiedChange; virtual;
    /// <summary>Reports that the original was compared again: calls <c>OnOriginalChange</c>.</summary>
    procedure DoOriginalChange; virtual;
    /// <summary>The editor that has focus now (nil if none). Used to pick the caret for counting the reference
///   line.</summary>
    /// <remarks>Virtual so that tests can reproduce focus paths without a window.</remarks>
    function  FocusedEditor: TTextEditor; virtual;
    procedure Loaded; override;
    /// <summary>Shows the right-click menu of a change section: empties the menu, builds it with <c>BuildHunkMenu</c> and
///   opens it at that place.</summary>
    /// <param name="AIndex">The change section the menu was opened on (0-based, in range).</param>
    /// <param name="AScreenPoint">Screen coordinates for the menu.</param>
    /// <remarks>The menu runs modally: virtual so that tests can check the path without a window.</remarks>
    procedure PopupHunkMenu(const AIndex: Integer; const AScreenPoint: TPoint); virtual;
    /// <summary>Shows the expand menu of folded unchanged lines (N more lines up, expand all, N more lines down).</summary>
    /// <param name="ASide">The side with the folded line.</param>
    /// <param name="ALine">0-based line of that side (header line of the folded section).</param>
    /// <param name="AScreenPoint">Screen coordinates for the menu.</param>
    /// <param name="AModes">Modes to put in the menu: never empty or only <c>demAll</c> (then it expands at
    ///   once).</param>
    /// <remarks>The menu runs modally: virtual so that tests can check the path without a window.</remarks>
    procedure PopupUnchangedMenu(const ASide: TDiffSide; const ALine: Integer; const AScreenPoint: TPoint;
      const AModes: TDiffExpandModes); virtual;
    procedure Resize; override;
    procedure ThemeChanged; override;
  public
    /// <summary>Creates the header row, overview bar, two editors, splitter and connector area. The text is empty.</summary>
    /// <param name="AOwner">Owner. The compare view owns the child controls.</param>
    /// <remarks>The left editor's width is set to half at the first <c>Resize</c> after the window is
    ///   created.</remarks>
    constructor Create(AOwner: TComponent); override;
    /// <summary>Stops and frees the pending re-compare timer.</summary>
    destructor Destroy; override;

    /// <summary>Appends the right-click menu items of one change section to the end of a menu: the menus opened from the
///   connector area and editors are built with this.</summary>
    /// <param name="AMenu">Menu to add the items to. It is not cleared; they are appended.</param>
    /// <param name="AIndex">0-based change section index. Out of range adds nothing (<c>OnHunkMenu</c> is not called
    ///   either).</param>
    /// <remarks>
    ///   Order: apply to right (Alt+→), apply to left (Alt+←): not added if that side cannot be applied to (the
    ///   criterion of <c>CopyAllToLeft</c>), and with neither, the following separator is absent too / copy left
    ///   content, copy right content: disabled if that side has no lines (pure addition or deletion) / go to the moved
    ///   pair (Alt+F7): only when the section contains a moved line block / separator / previous change (Shift+F7),
    ///   next change (F7).
    ///   <para>Each item acts on that section: apply is <c>CopyHunkToRight</c>/<c>CopyHunkToLeft</c> (the whole
    ///   section regardless of selected lines), copy is <c>CopyHunkToClipboard</c>, pair navigation goes from the
    ///   first line of the block in the section to the pair, previous/next change go to the sections before and after
    ///   this one (wrapping to the first or last at the ends). The shortcut text only shows the key that does the same
    ///   thing relative to the caret.</para>
    ///   Calls <c>OnHunkMenu</c> at the end.
    /// </remarks>
    procedure BuildHunkMenu(const AMenu: TPopupMenu; const AIndex: Integer);
    /// <summary>Replaces the whole left (original) with the right (modified) text: applies all changes to the left at
///   once.</summary>
    /// <remarks>
    ///   If the left cannot be applied to (<c>ApplyTargets</c> has no <c>dsLeft</c>, or the original is read-only and
    ///   there is no <c>OnApplyHunk</c>), nothing happens. Inserts the source lines before normalization, keeps the
    ///   line break kind (CRLF/LF) of the left document, and follows the right for the final line break. In the left
    ///   editor one undo brings it back. If the lines are already equal (including when only the final line
    ///   break differs), nothing happens.
    ///   <para>If <c>OnApplyHunk</c> is assigned, it is called first: the range is the whole left (<c>AStart</c> = 0,
    ///   <c>ACount</c> = left line count) and the lines to insert are the whole right. It re-compares at once, and if
    ///   the original text changed, <c>OnOriginalChange</c> is called.</para>
    /// </remarks>
    procedure CopyAllToLeft;
    /// <summary>Replaces the whole right (modified) with the left (original) text: applies all changes to the right at
///   once.</summary>
    /// <remarks>Only the direction is opposite to <c>CopyAllToLeft</c>: if the modified text changed,
    ///   <c>OnModifiedChange</c> is called.</remarks>
    procedure CopyAllToRight;
    /// <summary>Applies the right content of the change section containing the caret to the left (original)
///   (Alt+←).</summary>
    /// <remarks>
    ///   Does nothing if the left cannot be applied to (same criterion as <c>CopyAllToLeft</c>). The rule for choosing
    ///   the change section is the same as <c>RevertCurrentHunk</c> (nothing happens if the caret is outside a change
    ///   or off screen).
    ///   Otherwise it behaves like <c>CopyHunkToLeft</c>.
    ///   <para>Pressing Alt+← in either editor calls this (the key is intercepted only when the left can be applied
    ///   to: otherwise it is the editor's Alt+← as is).</para>
    ///   <para>If lines are selected, only the selected lines are applied. The lines the selection of the
    ///   reference editor (the focused side, or else the side where the caret last moved) covers are read as that
    ///   side's line numbers, and only changed rows among the paired rows of the comparison are picked (when selecting
    ///   whole lines, if the end lands at the start of the next line that line is left out; hatched areas have no rows
    ///   and are skipped). For each picked row: for a modification pair the receiving line is replaced with the
    ///   sending line, if only on the sending side it is inserted at the corresponding place on the receiving side,
    ///   and if only on the receiving side it is deleted.
    ///   If the selection spans several changes, the picked rows of all of them are applied, and unpicked rows and
    ///   identical lines are left as is.
    ///   From the first to the last picked row it is merged into one change, so one undo brings it back and
    ///   <c>OnApplyHunk</c> is called once. If the selected lines touch no change, nothing happens. With no selected
    ///   text (caret only), it is the whole change section of the caret by the rule above. Line break kind and final
    ///   line break rules are the same as <c>CopyHunkToLeft</c>: if the last picked row is the last row of the
    ///   comparison, the presence of the final line break follows the sending side.</para>
    /// </remarks>
    procedure CopyCurrentToLeft;
    /// <summary>Applies the left content of the change section containing the caret to the right (modified) (Alt+→): same
///   as <c>RevertCurrentHunk</c>.</summary>
    /// <remarks>Key rules and the rule of applying only selected lines are those of <c>CopyCurrentToLeft</c> with the
    ///   direction reversed.</remarks>
    procedure CopyCurrentToRight;
    /// <summary>Puts one side's lines of one change section on the clipboard as text: exactly the text of
///   <c>HunkText</c>.</summary>
    /// <param name="AIndex">0-based change section index.</param>
    /// <param name="ASide">Side to read the lines from.</param>
    /// <remarks>If the index is out of range or that side has no lines (pure addition or deletion), the clipboard is
    ///   not touched.</remarks>
    procedure CopyHunkToClipboard(const AIndex: Integer; const ASide: TDiffSide);
    /// <summary>Swaps the right (modified) lines of one change section into the same section of the left (original)
///   editor.</summary>
    /// <param name="AIndex">0-based change section index. Out of range does nothing.</param>
    /// <remarks>
    ///   If the left cannot be applied to (same criterion as <c>CopyAllToLeft</c>: by default the original is
    ///   read-only, so it cannot), nothing happens.
    ///   Inserts the source lines before normalization (even when ignoring whitespace), and one undo in the left
    ///   editor brings it back. A pure addition section inserts lines, a pure deletion section deletes lines. For a
    ///   section touching the end of the text, the final line break follows the right too. Re-compares at once, and if
    ///   the original text changed, <c>OnOriginalChange</c> is called.
    ///   <para>If <c>OnApplyHunk</c> is assigned it is called first, and if the host takes over (<c>AHandled</c>), only
    ///   the on-screen copy is matched.</para>
    /// </remarks>
    procedure CopyHunkToLeft(const AIndex: Integer);
    /// <summary>Swaps the left (original) lines of one change section into the same section of the right (modified)
///   editor: reverts that section to the original.</summary>
    /// <param name="AIndex">0-based change section index. Out of range does nothing.</param>
    /// <remarks>
    ///   If the right cannot be applied to (by default <c>ModifiedReadOnly</c> makes it impossible), nothing happens.
    ///   The rest is <c>CopyHunkToLeft</c> with the direction reversed: if the modified text changed,
    ///   <c>OnModifiedChange</c> is called.
    /// </remarks>
    procedure CopyHunkToRight(const AIndex: Integer);
    /// <summary>Expands a folded unchanged section on both sides together, by part of the top, all, or part of the bottom
///   (VS Code's "show N more lines").</summary>
    /// <param name="ASide">Side whose line numbers are read.</param>
    /// <param name="ALine">0-based line of that side: a line in the folded section (usually the header line with the
    ///   fold text).</param>
    /// <param name="AMode"><c>demAbove</c> reveals <c>DIFF_EXPAND_STEP</c> lines at the top of the section,
    ///   <c>demBelow</c> as many at the bottom, and the rest stays folded. <c>demAll</c> expands the whole
    ///   section.</param>
    /// <returns>True if expanded. False if <c>HideUnchanged</c> is off, the line is not a folded section, or the
    ///   direction cannot be chosen.</returns>
    /// <remarks>
    ///   A section starting at the very beginning of the document cannot be expanded upward, and one ending at the end
    ///   cannot be expanded downward (<c>UnchangedExpandModes</c>).
    ///   If the remaining lines are <c>DIFF_EXPAND_STEP</c> + 1 or fewer (a fold leaving just one line folded only
    ///   takes space), that direction is the same as expanding all.
    ///   Both sides expand the same number of lines, so ContentHeight stays equal. Partially expanded lines are
    ///   remembered and stay expanded after re-comparison following an edit. Changing <c>SetTexts</c>,
    ///   <c>HideUnchanged</c>, <c>ContextLines</c> or an ignore option applies folding from scratch and discards this
    ///   memory. Expanding all is the same as expanding with the editor gutter (it can be folded again with the fold
    ///   mark).
    /// </remarks>
    function  ExpandUnchanged(const ASide: TDiffSide; const ALine: Integer; const AMode: TDiffExpandMode): Boolean;
    /// <summary>Moves the caret to the pair (the same block on the other side) of the moved line block containing the
///   caret (Alt+F7).</summary>
    /// <returns>True if moved. If the caret (the reference line rule is that of <c>NextChange</c>: a caret off screen
    ///   does not count) is not inside a moved block or <c>DetectMoves</c> is off, nothing happens and False.</returns>
    /// <remarks>
    ///   Keeps the ordinal of the caret's line within the block, places the caret at the start of the same ordinal
    ///   line on the paired side and scrolls that line to the upper third of the screen (both sides scroll together).
    ///   The reference editor changes to the paired side, and if the compare view had focus, focus moves to that
    ///   editor too. The paired line never lies in a folded section (moved lines are changed lines, so they are not
    ///   folded).
    ///   Clicking the edge mark of a moved block in the connector area does the same (from that block's side to the
    ///   pair).
    /// </remarks>
    function  GotoMovedPartner: Boolean;
    /// <summary>Returns one side's lines of one change section as text.</summary>
    /// <param name="AIndex">0-based change section index.</param>
    /// <param name="ASide">Side to read the lines from.</param>
    /// <returns>That side's source lines (before normalization even when ignoring whitespace) joined with the platform
    ///   default line break (<c>sLineBreak</c>): no line break after the last line. An empty string if the index is out
    ///   of range or that side has no lines.</returns>
    /// <remarks>If there is an edit awaiting re-comparison, it re-compares first: the index refers to the section list
    ///   after that.</remarks>
    function  HunkText(const AIndex: Integer; const ASide: TDiffSide): string;
    /// <summary>The background color the line will be painted: <c>clNone</c> if unchanged or not painted.</summary>
    /// <param name="ASide">Side whose line numbers are read.</param>
    /// <param name="ALine">0-based line of that side.</param>
    /// <returns>Moved lines get <c>diff.moved</c>; deleted and modified lines get <c>diff.removed.line</c> on the left
    ///   and <c>diff.added.line</c> on the right, mixed faintly into the background. The editors' line background
    ///   callback uses this value as is: it is the channel through which tests and automation read the same decision as
    ///   the screen.</returns>
    function  LineBackground(const ASide: TDiffSide; const ALine: Integer): TColor;
    /// <summary>The moved line block containing the line.</summary>
    /// <param name="ASide">Side whose line numbers are read.</param>
    /// <param name="ALine">0-based line of that side.</param>
    /// <returns>0-based index into <c>Moves</c>. -1 if it is not a moved line.</returns>
    function  MoveAt(const ASide: TDiffSide; const ALine: Integer): Integer;

    /// <summary>Goes to the first change section after the reference line and places its first line at the upper third of
///   the screen (F7).</summary>
    /// <remarks>
    ///   The reference line is the caret line if the caret is on screen (line number on the editor side where the
    ///   caret last moved), or the top line of the screen if scrolling sent the caret off screen. If the caret is
    ///   inside a change section (including one just navigated to: navigation moves the carets of both editors), it
    ///   goes to the next one. With the top of the screen as reference, it counts from the current number of the
    ///   summary: if that change is already visible at the navigation position (upper third), it goes to the next,
    ///   and if it is still below, to that change.
    ///   If there is no change after the reference line, it wraps to the first. With no changes nothing happens.
    ///   <c>CurrentChange</c> changes and <c>OnCurrentChange</c> is called.
    /// </remarks>
    procedure NextChange;
    /// <summary>Goes to the last change section before the reference line (Shift+F7).</summary>
    /// <remarks>The reference line is as for <c>NextChange</c>. If the caret is inside a change section it goes to the
    ///   one before it. With the top of the screen as reference, it goes to the change before the current number of
    ///   the summary.
    ///   If there is no change before, it wraps to the last. With no changes nothing happens.</remarks>
    procedure PrevChange;
    /// <summary>Finds the change section that a vertical coordinate of the connector area points to: for tests and
///   automation.</summary>
    /// <param name="AY">Client Y of the connector area (px).</param>
    /// <returns>0-based change section index. -1 outside the bands.</returns>
    function  ProbeHunkAtConnector(const AY: Integer): Integer;
    /// <summary>Returns the position of the apply buttons drawn in the connector area (→ apply to right, ← apply to
///   left): for tests and automation.</summary>
    /// <param name="AIndex">0-based change section index.</param>
    /// <param name="ATarget">The receiving side: <c>dsRight</c> is the → button (left edge of the band),
    ///   <c>dsLeft</c> the ← button (right edge).</param>
    /// <returns>Button rectangle in connector area client coordinates. An empty rectangle if the receiving side cannot
    ///   be applied to (the criterion of <c>CopyAllToLeft</c>) or the index does not exist.</returns>
    /// <remarks>The buttons are drawn only on the hovered band, but clicks are tested with this rectangle.</remarks>
    function  ProbeCopyButtonRect(const AIndex: Integer; const ATarget: TDiffSide): TRect;
    /// <summary>Position of the apply to right (→) button: same as <c>ProbeCopyButtonRect(AIndex, dsRight)</c>.</summary>
    /// <param name="AIndex">0-based change section index.</param>
    /// <returns>Button rectangle in connector area client coordinates. An empty rectangle if the modified side is
    ///   read-only or the index does not exist.</returns>
    function  ProbeRevertButtonRect(const AIndex: Integer): TRect;
    /// <summary>Compares the current text of the two editors again without waiting for the timer.</summary>
    /// <remarks>
    ///   The editor buffers are not reloaded, so caret, selection and undo history stay. The hatched areas and (if on)
    ///   the folding of unchanged sections are re-applied with the new result, and scrolling is matched based on the
    ///   edited side's editor (the right if the edited side is unknown). <c>CurrentChange</c> is reduced not to exceed
    ///   the new change count, and finally <c>OnOriginalChange</c>/<c>OnModifiedChange</c> is called for the side
    ///   whose text changed.
    ///   <para>Editing text in an editable side's editor calls this by itself once typing pauses for 300ms.</para>
    /// </remarks>
    procedure RediffNow;
    /// <summary>Reverts the change section containing the caret to the original: same as
///   <c>CopyCurrentToRight</c>.</summary>
    /// <remarks>
    ///   Does nothing if <c>ModifiedReadOnly</c> is on (default). Does nothing if the caret (of the editor where the
    ///   caret last moved) is outside a change section or off screen, so that an unseen change is not reverted.
    ///   Navigation (F7, clicking the connector area) puts the caret inside that change, so after navigating, that
    ///   change is reverted.
    ///   The lines of the right editor are swapped with the original's source lines (text before normalization even
    ///   when ignoring whitespace), and one undo brings them back. It re-compares right after reverting. If lines are
    ///   selected, only the selected lines are reverted (see <c>CopyCurrentToLeft</c>).
    /// </remarks>
    procedure RevertCurrentHunk;
    /// <summary>Compares two texts and shows them.</summary>
    /// <param name="AOldText">Original: loaded into the left editor as is.</param>
    /// <param name="ANewText">Modified: loaded into the right editor as is.</param>
    /// <remarks>Lines are aligned with hatched view zones, so the editors' line counts equal the source line
    ///   counts.</remarks>
    procedure SetTexts(const AOldText, ANewText: string);
    /// <summary>Returns the ways in which the folded unchanged section of a line can be expanded.</summary>
    /// <param name="ASide">Side whose line numbers are read.</param>
    /// <param name="ALine">0-based line of that side.</param>
    /// <returns>An empty set if it is not a folded section (or <c>HideUnchanged</c> is off). For a folded section,
    ///   <c>demAll</c> plus <c>demAbove</c> if the section does not start at the very beginning of the document and
    ///   <c>demBelow</c> if it does not end at the end.</returns>
    /// <remarks>Even when so few lines remain that expanding up or down equals expanding all, that direction is
    ///   returned too: the menu then leaves that item out.</remarks>
    function  UnchangedExpandModes(const ASide: TDiffSide; const ALine: Integer): TDiffExpandModes;

    /// <summary>Number of lines only in the modified text (including modified lines).</summary>
    property AddedLines: Integer read FAddedLines;
    /// <summary>List of line alignment areas (hatched, blank) now attached to the two editors: the channel through which
///   tests and automation read the same alignment as the screen.</summary>
    /// <remarks>For the rules see <c>DiffAlignPads</c>. With word wrap off it holds only the hatched areas at the end
    ///   of change sections. Recounted on re-compare, folding and row count changes of word wrap.</remarks>
    property AlignPads: TDiffPads read FZonePads;
    /// <summary>Number of change sections (hunks).</summary>
    property ChangeCount: Integer read GetChangeCount;
    /// <summary>1-based number of the current change section. 0 if there are no changes or none at or below the top of
///   the screen.</summary>
    /// <remarks>The change section on screen that has the caret, otherwise the change crossing the top of the screen
    ///   (or else the first below it).
    ///   Recounted on navigation, caret movement, vertical scrolling and re-compare.</remarks>
    property CurrentChange: Integer read FCurrent;
    /// <summary>Toolbar of the header row: where the app appends its own buttons.</summary>
    /// <remarks>Add app buttons with <c>AddButton</c> after the default buttons (there is already one
    ///   separator).
    ///   Right-end alignment is not used.</remarks>
    property HeaderToolBar: TToolBar read FToolBar;
    /// <summary>The left editor that loads the original. Editability is set by <c>OriginalReadOnly</c> (read-only by
///   default).</summary>
    /// <remarks>Warning: overwriting <c>OnKeyDown</c>, <c>OnCaretChanged</c>, <c>OnMouseUp</c>,
    ///   <c>OnFoldChanged</c>, <c>OnChangeScale</c>, <c>OnChange</c>, <c>OnContextPopup</c> or <c>OnWrapChanged</c>
    ///   outside <c>OnSetupEditor</c> loses F7 navigation, current change tracking, unfolding of folded lines and
    ///   two-side folding, zoom sync, re-compare after editing, the right-click menu of changed lines and word wrap
    ///   row alignment. To chain your own handler, do it inside <c>OnSetupEditor</c>: there you see the original value
    ///   with the compare view's handlers removed, and afterwards they are hooked again so that the compare view calls
    ///   the host handler first.</remarks>
    property LeftEditor: TTextEditor read FLeft;
    /// <summary>Current text of the modified side: the right editor's text with the original final line break of the
///   modified text appended.</summary>
    /// <remarks>The editor does not show the final line break as a line, so it is remembered separately. Reverting a
    ///   change touching the end of the text follows the original's final line break. The app reads this value in
    ///   <c>OnModifiedChange</c> and saves it.</remarks>
    property ModifiedText: string read GetModifiedText;
    /// <summary>List of moved line block pairs (in left line order): empty if <c>DetectMoves</c> is off.</summary>
    /// <remarks>Recounted on every re-compare. Pairs are counted apart from change sections (<c>ChangeCount</c>):
    ///   moved lines are still in their own change sections, so navigation (F7) and apply (→, ←) are the same
    ///   regardless of moves.</remarks>
    property Moves: TDiffMoves read FMoves;
    /// <summary>Current text of the original: the left editor's text with the original final line break of the original
///   appended (the pair of <c>ModifiedText</c>).</summary>
    /// <remarks>Changes when <c>OriginalReadOnly</c> is off and the original is edited, or when something is applied
    ///   to the left (←). The app reads this value in <c>OnOriginalChange</c> and saves it. The final line break rules
    ///   are the same as <c>ModifiedText</c>.</remarks>
    property OriginalText: string read GetOriginalText;
    /// <summary>Number of lines only in the original (including modified lines).</summary>
    property RemovedLines: Integer read FRemovedLines;
    /// <summary>The right editor that loads the modified text.</summary>
    /// <remarks>Warning: the event chaining rules are the same as for <c>LeftEditor</c>: chain <c>OnKeyDown</c>,
    ///   <c>OnCaretChanged</c>, <c>OnMouseUp</c>, <c>OnFoldChanged</c>, <c>OnChangeScale</c>, <c>OnChange</c>,
    ///   <c>OnContextPopup</c> and <c>OnWrapChanged</c> only inside <c>OnSetupEditor</c> (overwriting <c>OnChange</c>
    ///   stops re-compare after editing). Editability is set by <c>ModifiedReadOnly</c>.
    ///   Warning: to replace the whole text use <c>SetTexts</c>, not <c>Lines.Text</c>: <c>Lines.Text</c> raises no
    ///   <c>OnChange</c>, so the comparison does not follow (if you did it anyway, call <c>RediffNow</c>).</remarks>
    property RightEditor: TTextEditor read FRight;
    /// <summary>Summary text shown in the header row: <c>'1/2 · +3 −1'</c> (current/total, added lines, deleted lines),
///   <c>'차이 없음'</c> if there are no changes.</summary>
    /// <remarks>When <c>CurrentChange</c> is 0 (no change at or below the top of the screen), <c>'–'</c> stands in the
    ///   current place.
    ///   If there are moved line blocks, <c>' · 이동 n'</c> (number of pairs) is appended at the end: the preceding
    ///   change and line counts are the same regardless of moves.
    ///   It is the channel through which tests and automation read the same text as the screen.</remarks>
    property SummaryText: string read GetSummaryText;
  published
    /// <summary>Sides that can receive apply (→, ←): the connector buttons, header buttons, Alt+→/← shortcuts and Copy*
///   methods all follow it.</summary>
    /// <remarks>
    ///   Even a side in here actually receives only if its editor can be modified (<c>ModifiedReadOnly</c>/
    ///   <c>OriginalReadOnly</c> off) or <c>OnApplyHunk</c> is assigned. The default is both sides: with the read-only
    ///   defaults there is therefore no button at all.
    ///   Reduce it to one side when the host takes over the apply, or empty it when nothing can be received now (the
    ///   target document is read-only and so on).
    /// </remarks>
    property ApplyTargets: TDiffSides read FApplyTargets write SetApplyTargets default [dsLeft, dsRight];
    /// <summary>Number of identical lines to leave before and after changes when folding unchanged sections (0 or
///   more).</summary>
    /// <remarks>If <c>HideUnchanged</c> is on, changing it re-folds at once (sections the user expanded and lines
    ///   partially expanded up or down are folded again too: when the context changes, the section boundaries differ
    ///   and which section's top or bottom an expanded line was no longer holds).</remarks>
    property ContextLines: Integer read FContextLines write SetContextLines default 3;
    /// <summary>Whether to find line blocks moved elsewhere (3 lines or more, comparison lines exactly equal) and show
///   them separately.</summary>
    /// <remarks>
    ///   When on, moved lines are painted with <c>diff.moved</c> instead of the delete and add colors, get no word
    ///   highlighting, and the block's mark is drawn at the edge of the connector area. With the caret inside a block
    ///   or the mouse over the mark, the two places are linked with an outline.
    ///   Change sections, the added and deleted line counts of the summary, navigation (F7) and apply do not change,
    ///   and "· 이동 n" is appended to the summary.
    ///   With ignore options on, lines normalized by those rules are compared. A deletion and addition within the same
    ///   change section are not regarded as a move.
    ///   <para>On by default (VS Code has it off): it only adds colors and marks while the comparison result and apply
    ///   stay the same, and it prevents the misreading as "deleted and newly written" in text comparisons where
    ///   moving paragraphs is common.</para>
    /// </remarks>
    property DetectMoves: Boolean read FDetectMoves write SetDetectMoves default True;
    /// <summary>Whether to fold long identical sections between changes leaving only <c>ContextLines</c> lines: same as
///   the header row "변경 없는 구간 접기".</summary>
    /// <remarks>
    ///   The same number of lines is folded on both sides so heights match. A folded place shows as one line
    ///   "⋯ 변경 없는 줄 N개", and clicking the fold mark in the gutter to expand it expands the same section on the
    ///   other side too. The editors' fold column (<c>CodeFolding.Visible</c>) is turned on only while this is on.
    ///   Clicking a folded line or pressing Enter on it shows the menu "위로 20줄 더 펼치기 · 모두 펼치기 · 아래로 20줄 더 펼치기"
    ///   (<c>ExpandUnchanged</c>: if expanding all is the only choice it expands at once without a menu).
    ///   Change navigation (F7) expands first if the change line is inside a folded section.
    ///   <para>Folding given by the highlighter is not used in the compare view (left and right structures differ, so
    ///   heights cannot be matched): if one side gets folded it is unfolded at once.</para>
    /// </remarks>
    property HideUnchanged: Boolean read FHideUnchanged write SetHideUnchanged default False;
    /// <summary>Whether to not count differences that only add or delete blank lines (or lines of only spaces and tabs)
///   as changes: header row "무시 ▾ › 빈 줄 무시".</summary>
    /// <remarks>
    ///   The rows of the comparison result stay as is, and rows where both lines are blank (or the only line is blank)
    ///   count as "ignored rows".
    ///   Change sections made only of ignored rows drop out of the change count, navigation (F7), overview bar,
    ///   connector bands and current change, and ignored rows are not painted with a line background even inside other
    ///   changes and are not counted in added and deleted lines. Left/right line alignment (hatched areas) stays:
    ///   a blank line on only one side leaves a hatched area on the other. In folding unchanged sections, ignored rows
    ///   do not count as identical lines (context remains before and after them). Used only for comparison; text,
    ///   apply and <c>ModifiedText</c> stay as the source.
    /// </remarks>
    property IgnoreBlankLines: Boolean read FIgnoreBlankLines write SetIgnoreBlankLines default False;
    /// <summary>Whether to regard lines differing only in case as the same: header row "무시 ▾ › 대소문자 무시".</summary>
    /// <remarks>The comparison key is lowercased (culture independent). Word highlighting of lines that remain
    ///   modified because of other differences also does not paint words differing only in case. Used only for
    ///   comparison; text and apply stay as the source.</remarks>
    property IgnoreCase: Boolean read FIgnoreCase write SetIgnoreCase default False;
    /// <summary>Whether to ignore only trailing space and tab differences: header row "무시 ▾ › 줄 끝 공백 무시".</summary>
    /// <remarks>Unlike <c>IgnoreWhitespace</c>, leading and inner whitespace differences are still changes. If
    ///   <c>IgnoreWhitespace</c> is on it covers line ends too, so this value does not change the result. Used only for
    ///   comparison; text and apply stay as the source.</remarks>
    property IgnoreTrailingWhitespace: Boolean read FIgnoreTrailingWhitespace write SetIgnoreTrailingWhitespace
      default False;
    /// <summary>Whether to compare ignoring whitespace differences (trimming the ends; runs of inner spaces and tabs into
///   one space): header row "무시 ▾ › 공백 무시".</summary>
    /// <remarks>Not all whitespace is removed: <c>'a b'</c> and <c>'ab'</c> differ. Changing an ignore option keeps the
    ///   text and only compares again, and unchanged-section folding is applied from scratch (expanded sections are
    ///   folded too).</remarks>
    property IgnoreWhitespace: Boolean read FIgnoreWhitespace write SetIgnoreWhitespace default False;
    /// <summary>Title shown above the left (original): usually a file path or version name.</summary>
    /// <remarks>If it overflows, the middle is shortened and the end (file name) kept. The title is placed aligned
    ///   with where the editor text starts.</remarks>
    property LeftTitle: string read GetLeftTitle write SetLeftTitle;
    /// <summary>Whether to keep the modified side (right editor) read-only.</summary>
    /// <remarks>When off, the right text can be edited, and it re-compares when typing pauses. Hovering a band in the
    ///   connector area shows the apply to right (→) button at the left edge of the band, and <c>RevertCurrentHunk</c>
    ///   and <c>CopyHunkToRight</c> work too.
    ///   When on, the button is not drawn: except when <c>OnApplyHunk</c> is assigned, since the host then takes over
    ///   the apply.</remarks>
    property ModifiedReadOnly: Boolean read FModifiedReadOnly write SetModifiedReadOnly default True;
    /// <summary>Whether to keep the original (left editor) read-only: the pair of <c>ModifiedReadOnly</c>.</summary>
    /// <remarks>When off, the left text can be edited too, and it re-compares when typing pauses, by the same rule as
    ///   the right. Hovering a band in the connector area shows the apply to left (←) button at the right edge of the
    ///   band, and <c>CopyHunkToLeft</c> and <c>CopyCurrentToLeft</c> work too. When on (default), the button is not
    ///   drawn (it is drawn if <c>OnApplyHunk</c> is assigned).</remarks>
    property OriginalReadOnly: Boolean read FOriginalReadOnly write SetOriginalReadOnly default True;
    /// <summary>Title shown above the right (modified).</summary>
    property RightTitle: string read GetRightTitle write SetRightTitle;
    /// <summary>Whether to show the "모두 적용" dropdown (apply all to right, apply all to left) in the header row.</summary>
    /// <remarks>Not shown even when on if no side can be applied to. Turn it off if the app already has a command that
    ///   does the same (e.g. "revert to this version"): there would be two buttons doing the same thing. The methods
    ///   (<c>CopyAllToRight</c> and so on) work regardless of this value.</remarks>
    property ShowApplyAll: Boolean read FShowApplyAll write SetShowApplyAll default True;
    /// <summary>Whether to show the header row (titles, navigation buttons, summary, app buttons).</summary>
    property ShowHeader: Boolean read FShowHeader write SetShowHeader default True;
    /// <summary>Whether to show long lines in both editors split into several rows to fit the window width (word
///   wrap).</summary>
    /// <remarks>
    ///   When on, <c>WordWrap.Active</c> of both editors is turned on together (other wrap options stay at the editor
    ///   defaults), and horizontal scrolling is no longer needed. Left/right alignment changes to screen rows: change
    ///   sections get hatched areas for the difference of the row sums, and an unchanged identical line split into
    ///   different row counts gets a blank area after that line on the shorter side (<c>AlignPads</c>). The areas are
    ///   recounted when row counts change through window size, split line, zoom, editing or folding. When off, it is
    ///   aligned by line count as before.
    ///   <para>Do not change the editors' <c>WordWrap.Active</c> directly: the compare view reverts it to this value,
    ///   and the alignment is off in between.</para>
    /// </remarks>
    property WordWrap: Boolean read FWordWrap write SetWordWrap default False;

    /// <summary>Called right before a change section (or all) is applied to one side: the place for the host to take over
///   the apply.</summary>
    /// <remarks>
    ///   When assigned, that side's apply buttons (connector →, ←, header row) and Alt+→/← come alive even if the
    ///   receiving editor is read-only (only for sides in <c>ApplyTargets</c>). Use it when the text shown in the
    ///   compare view is a copy of the host document: when you want to apply to the source document as one undo step
    ///   and only reflect the result in the compare view. For the argument contract see
    ///   <c>TDiffApplyHunkEvent</c>.
    /// </remarks>
    property OnApplyHunk: TDiffApplyHunkEvent read FOnApplyHunk write SetOnApplyHunk;
    /// <summary>Called when the current change section (<c>CurrentChange</c>) changes.</summary>
    property OnCurrentChange: TNotifyEvent read FOnCurrentChange write FOnCurrentChange;
    /// <summary>Called right before the right-click menu of a change section is shown: where the host adds its
    ///   items.</summary>
    /// <remarks>
    ///   The menu appears on right-clicking a band of the connector area, or on right-clicking or pressing the menu
    ///   key (Shift+F10) on a changed line of an editor.
    ///   If the host hooked a <c>PopupMenu</c> on the editor or the host's <c>OnContextPopup</c> handled it (chained
    ///   in <c>OnSetupEditor</c>), this menu is not shown on the editor side: the host menu is not covered. For the
    ///   argument contract see <c>TDiffHunkMenuEvent</c>, for the default items <c>BuildHunkMenu</c>.
    /// </remarks>
    property OnHunkMenu: TDiffHunkMenuEvent read FOnHunkMenu write FOnHunkMenu;
    /// <summary>Called after the modified text is edited (typing, revert, undo) and compared again: <c>ModifiedText</c>
    ///   is the new text.</summary>
    /// <remarks>Called only when <c>ModifiedText</c> actually differs from the value last reported (editing and
    ///   returning to the same text reports once more). Not called when text is loaded anew with
    ///   <c>SetTexts</c>.</remarks>
    property OnModifiedChange: TNotifyEvent read FOnModifiedChange write FOnModifiedChange;
    /// <summary>Called after the original is edited (typing, apply to left, undo) and compared again: <c>OriginalText</c>
    ///   is the new text.</summary>
    /// <remarks>Reporting rules are those of <c>OnModifiedChange</c> (only when actually different, not for
    ///   <c>SetTexts</c>).</remarks>
    property OnOriginalChange: TNotifyEvent read FOnOriginalChange write FOnOriginalChange;
    /// <summary>A chance to decorate the two editors. Called once each for left and right at the moment of assignment (at
    ///   the end of loading if loading).</summary>
    /// <remarks>
    ///   Hooks the highlighter and font on both editors alike. OnCustomLineColors, OnCustomTokenAttribute and
    ///   OnScroll are used by the compare view (changed line backgrounds, painting changed words, left/right scroll
    ///   sync): these three have no chain storage, so overwriting them here leaves no way back. Do not overwrite them.
    ///   <para>OnChange, OnKeyDown, OnCaretChanged, OnFoldChanged, OnMouseUp, OnChangeScale, OnContextPopup and
    ///   OnWrapChanged are hooked first by the compare view and chained: to hook your own handler, do it inside
    ///   this event (you see the original value with the compare view's removed). Assigning directly outside this
    ///   event loses re-compare, F7 navigation, current change tracking and fold sync.</para>
    /// </remarks>
    property OnSetupEditor: TDiffSetupEditorEvent read FOnSetupEditor write SetOnSetupEditor;
  end;

/// <summary>Computes the list of areas (view zones) that align the left and right screen rows: the pure function that
///   decides the areas the compare view attaches to the editors.</summary>
/// <param name="AHunks">Change sections whose line alignment is kept (in left and right line order). Lines outside
///   sections pair 1:1 in turn on both sides.</param>
/// <param name="ALeftCount">Left comparison line count.</param>
/// <param name="ARightCount">Right comparison line count.</param>
/// <param name="ALeftRows">Screen row count per left line (<c>TTextEditor.LineRowCounts</c>: folded hidden lines are
///   0). If empty, every line counts as one row.</param>
/// <param name="ARightRows">Screen row count per right line. Same rules as <c>ALeftRows</c>.</param>
/// <returns>List of areas to attach. For each change section, if the left and right row sums differ, a hatched area
///   (<c>dpkHatch</c>) of the difference at the end of the shorter side's section; if paired lines outside sections
///   wrapped into different row counts, a blank area (<c>dpkBlank</c>) of the difference right after that line on the
///   shorter side.</returns>
/// <remarks>
///   If both row arrays are empty (word wrap off) only the line count difference per section is considered, so it
///   loops only as many times as there are sections. With arrays it walks each line once (O(line count)). Lines
///   outside an array (stale array before re-compare) count as one row.
///   <para>If the line an area would attach to is a folded hidden line (0 rows), it moves to the next visible line:
///   hidden lines have no height, so the screen position is the same, and an area attached to a hidden line would
///   disappear with the fold. Consecutive areas of the same side, line and kind are merged into one.</para>
/// </remarks>
function DiffAlignPads(const AHunks: TDiffHunks; const ALeftCount, ARightCount: Integer;
  const ALeftRows, ARightRows: TArray<Integer>): TDiffPads;

resourcestring
  STextEditorDiffApplyAll = '모두 적용';
  STextEditorDiffApplyAllHint = '모든 변경을 한쪽에 한 번에 적용합니다. 실행 취소 한 번으로 되돌릴 수 있습니다.';
  STextEditorDiffApplyToLeftHint = '캐럿이 있는 변경 구간의 오른쪽 내용으로 왼쪽을 바꿉니다. 줄을 선택했으면 선택한 줄만 바꿉니다. 실행 취소로 되돌릴 수 있습니다.';
  STextEditorDiffApplyToRightHint = '캐럿이 있는 변경 구간의 왼쪽 내용으로 오른쪽을 바꿉니다. 줄을 선택했으면 선택한 줄만 바꿉니다. 실행 취소로 되돌릴 수 있습니다.';
  STextEditorDiffCopyAllToLeft = '모두 왼쪽에 적용';
  STextEditorDiffCopyAllToRight = '모두 오른쪽에 적용';
  STextEditorDiffCopyLeftText = '왼쪽 내용 복사';
  STextEditorDiffCopyRightText = '오른쪽 내용 복사';
  STextEditorDiffCopyToLeft = '왼쪽에 적용';
  STextEditorDiffCopyToLeftHint = '이 변경 구간의 오른쪽 내용으로 왼쪽을 바꿉니다. 일부 줄만 바꾸려면 줄을 선택한 뒤 Alt+← 를 누릅니다. 실행 취소로 되돌릴 수 있습니다.';
  STextEditorDiffCopyToRight = '오른쪽에 적용';
  STextEditorDiffCopyToRightHint = '이 변경 구간의 왼쪽 내용으로 오른쪽을 바꿉니다. 일부 줄만 바꾸려면 줄을 선택한 뒤 Alt+→ 를 누릅니다. 실행 취소로 되돌릴 수 있습니다.';
  STextEditorDiffExpandAbove = '위로 %d줄 더 펼치기';
  STextEditorDiffExpandAll = '모두 펼치기';
  STextEditorDiffExpandBelow = '아래로 %d줄 더 펼치기';
  STextEditorDiffGotoMoved = '이동한 줄의 다른 위치로 이동';
  STextEditorDiffGotoMovedHint = '이 줄 덩어리가 옮겨 간 자리(또는 옮겨 온 자리)로 캐럿을 옮깁니다.';
  STextEditorDiffHideUnchanged = '변경 없는 구간 접기';
  STextEditorDiffHideUnchangedHint = '변경 사이의 긴 같은 구간을 접고 앞뒤 몇 줄만 남깁니다.';
  STextEditorDiffIgnore = '무시';
  STextEditorDiffIgnoreActive = '무시(%d)';
  STextEditorDiffIgnoreBlankLines = '빈 줄 무시';
  STextEditorDiffIgnoreBlankLinesHint = '빈 줄이나 공백뿐인 줄만 더하거나 지운 차이는 변경으로 세지 않습니다. 좌우 줄 맞춤은 그대로입니다.';
  STextEditorDiffIgnoreCase = '대소문자 무시';
  STextEditorDiffIgnoreCaseHint = '대소문자만 다른 줄은 같은 줄로 봅니다.';
  STextEditorDiffIgnoreHint = '비교할 때 무시할 차이를 고릅니다. 글은 바뀌지 않습니다.';
  STextEditorDiffIgnoreTrailingWhitespace = '줄 끝 공백 무시';
  STextEditorDiffIgnoreTrailingWhitespaceHint = '줄 끝에 붙은 공백·탭 차이는 변경으로 보지 않습니다.';
  STextEditorDiffIgnoreWhitespace = '공백 무시';
  STextEditorDiffIgnoreWhitespaceHint = '줄 앞뒤 공백과 공백 개수 차이는 변경으로 보지 않습니다.';
  STextEditorDiffNextChange = '다음 변경';
  STextEditorDiffNextChangeHint = '아래쪽 변경 위치로 이동합니다. 마지막 변경에서는 처음으로 돌아갑니다.';
  STextEditorDiffNoDifference = '차이 없음';
  STextEditorDiffPrevChange = '이전 변경';
  STextEditorDiffPrevChangeHint = '위쪽 변경 위치로 이동합니다. 첫 변경에서는 마지막으로 돌아갑니다.';
  STextEditorDiffSummary = '%s/%d · +%d −%d';
  STextEditorDiffSummaryMoved = '%s · 이동 %d';
  STextEditorDiffUIAAdded = '추가';
  STextEditorDiffUIACurrent = ', 현재 %d번째';
  STextEditorDiffUIAHunk = '변경 %d/%d · 왼쪽 %s · 오른쪽 %s';
  STextEditorDiffUIALine = '%d줄';
  STextEditorDiffUIALineRange = '%d–%d줄';
  STextEditorDiffUIAModified = '수정';
  STextEditorDiffUIANoLines = '줄 없음';
  STextEditorDiffUIARemoved = '삭제';
  STextEditorDiffUIASummary = '변경 %d개, 추가 %d줄, 삭제 %d줄';
  STextEditorDiffUnchangedLines = '⋯ 변경 없는 줄 %d개';

implementation

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  Winapi.Windows,
  Vcl.Clipbrd,
  Vcl.Canvas,
  Vcl.Color,
  Vcl.HintWindow,
  System.Lang,
  Vcl.Svg,
  Vcl.Themes,
  Vcl.TextEditor.CodeFolding.Ranges,
  Vcl.TextEditor.PaintHelper,
  Vcl.TextEditor.Utils;
{$ENDREGION}

const
  CONNECTOR_WIDTH = 40;   // 96DPI 논리값
  DEFAULT_CONTEXT_LINES = 3;
  // 사용자 정의 fold 의 수준 — CollapseD2DFoldsByLevel 은 수준 1 이상만 접는다(0 이면 걸리지 않는다).
  UNCHANGED_FOLD_LEVEL = 1;
  HATCH_STEP = 8;         // 96DPI 논리값
  HOT_TINT = 0.28;
  LINE_TINT = 0.18;
  // 연결 칸 가장자리의 옮겨진 덩어리 표시 — 적용 단추(가장자리 2 안쪽)를 가리지 않게 가늘게 둔다.
  MOVE_BAR_WIDTH = 3;     // 96DPI 논리값
  // 표시를 누르는 자리는 그보다 넓게 — 3px 은 겨누기 어렵다.
  MOVE_HIT_WIDTH = 8;     // 96DPI 논리값
  OVERVIEW_WIDTH = 14;    // 96DPI 논리값
  // 타자가 멈춘 뒤 다시 비교할 때까지(ms) — 글자마다 비교하면 큰 글에서 입력이 끊긴다.
  REDIFF_DELAY = 300;
  // 적용 단추 둘(→·←)이 연결 칸(40) 양 끝에 나란히 선다 — 폭 17 + 가장자리 2 면 가운데에 2 가 빈다.
  COPY_BUTTON_HEIGHT = 18;     // 96DPI 논리값
  COPY_BUTTON_MARGIN = 2;      // 96DPI 논리값
  COPY_BUTTON_RADIUS = 4;      // 96DPI 논리값
  COPY_BUTTON_WIDTH = 17;      // 96DPI 논리값
  COPY_ICON_SIZE = 14;         // 96DPI 논리값
  SPLITTER_WIDTH = 4;     // 96DPI 논리값
  TEXT_TINT = 0.40;
  TITLE_HEIGHT = 22;      // 96DPI 논리값
  // UIA 요소 Id — 구간 항목은 0 기반 인덱스 그대로, 적용 단추는 이 기준에 인덱스를 더한다.
  UIA_APPLY_LEFT_ID_BASE = $2000000;
  UIA_APPLY_RIGHT_ID_BASE = $1000000;
  // 이보다 구간이 많으면 연결 칸에 보이는 구간만 요소로 낸다(클래스 remarks).
  UIA_HUNK_LIMIT = 300;
  VIEWPORT_ALPHA = 0.12;

type
  // 글자 영역의 위 여백(PaintTopOffset)은 protected 다 — 연결 띠를 편집기 글줄과 같은 높이에 그리려면 필요하다.
  TDiffEditorAccess = class(TTextEditor);

function EditorTextTop(const AEditor: TTextEditor): Integer;
begin
  Result := TDiffEditorAccess(AEditor).PaintTopOffset;
end;

// 글자가 시작하는 X(편집기 기준) — 거터·접기 칸·거터 간격. 왼쪽 미니맵·검색 지도는 비교 화면에서 쓰지 않는다.
function EditorTextLeft(const AEditor: TTextEditor): Integer;
begin
  Result := AEditor.LeftMargin.GetWidth + AEditor.CodeFolding.GetWidth + AEditor.GutterGap;
end;

// UIA 구간 이름의 한쪽 줄 범위 — 0 기반 시작·개수를 사람이 읽는 1 기반 「12–15줄」로. 줄이 없으면(순수 추가·삭제의 빈 쪽) 「줄 없음」.
function UIALinesText(const AStart, ACount: Integer): string;
begin
  if ACount <= 0 then
  begin
    Exit(SRes(@STextEditorDiffUIANoLines));
  end;

  if ACount = 1 then
  begin
    Exit(SRes(@STextEditorDiffUIALine, [AStart + 1]));
  end;

  Result := SRes(@STextEditorDiffUIALineRange, [AStart + 1, AStart + ACount]);
end;

// 편집기(TTextEditorLines.SetText)는 끝 줄바꿈 뒤를 줄로 세지 않는다 — SplitLines 는 빈 줄 하나를 더
// 내므로 그대로 쓰면 끝에서 줄 번호가 하나 어긋나 빗금 칸이 한 줄 밀린다.
function EndsWithBreak(const AText: string): Boolean;
begin
  Result := (AText <> '') and CharInSet(AText[AText.Length], [#10, #13]);
end;

// 글 끝의 줄바꿈 시퀀스 그대로(#13#10·#10·#13), 없으면 ''.
function TrailingBreakOf(const AText: string): string;
begin
  Result := '';
  if AText.EndsWith(#13#10) then
  begin
    Result := #13#10;
  end
  else
  if EndsWithBreak(AText) then
  begin
    Result := AText[AText.Length];
  end;
end;

// 문서의 줄바꿈 — 처음 나오는 줄바꿈의 종류. 줄바꿈이 없으면 시스템 기본.
function LineBreakOf(const AText: string): string;
begin
  Result := sLineBreak;
  for var I := 1 to AText.Length do
  begin
    if AText[I] = #10 then
    begin
      Exit(#10);
    end;

    if AText[I] = #13 then
    begin
      if (I < AText.Length) and (AText[I + 1] = #10) then
      begin
        Exit(#13#10);
      end;

      Exit(#13);
    end;

  end;
end;

function LineBreakKindOf(const ABreak: string): TTextEditorLineBreak;
begin
  Result := lbCRLF;
  if ABreak = #10 then
  begin
    Result := lbLF;
  end
  else
  if ABreak = #13 then
  begin
    Result := lbCR;
  end;
end;

function TextToLines(const AText: string): TArray<string>;
begin
  Result := SplitLines(AText);
  if EndsWithBreak(AText) and (Length(Result) > 0) then
  begin
    SetLength(Result, Length(Result) - 1);
  end;
end;

// 편집기 줄 그대로 — 주의: Lines.Text 를 거치면 끝 줄바꿈이 없어, 마지막 줄이 빈 줄일 때(끝에서 Enter) TextToLines 가
//   그 줄을 떼어 비교 줄 수가 편집기보다 하나 적어진다. 빈 줄 하나뿐인 편집기는 빈 글(0 줄)이다 — TextToLines('') 와 맞춘다.
function EditorLines(const AEditor: TTextEditor): TArray<string>;
begin
  var LCount := AEditor.Lines.Count;
  if (LCount = 0) or ((LCount = 1) and (AEditor.Lines[0] = '')) then
  begin
    Exit(nil);
  end;

  SetLength(Result, LCount);
  for var I := 0 to LCount - 1 do
  begin
    Result[I] := AEditor.Lines[I];
  end;
end;

// 줄 끝의 공백·탭을 뗀다 — NormalizeWhitespace 와 같은 두 글자만 공백으로 본다.
function TrimTrailingBlanks(const ALine: string): string;
begin
  var LEnd := ALine.Length;
  while (LEnd > 0) and CharInSet(ALine[LEnd], [#9, ' ']) do
  begin
    Dec(LEnd);
  end;

  Result := Copy(ALine, 1, LEnd);
end;

// 빈 줄이거나 공백·탭뿐인 줄.
function IsBlankLine(const ALine: string): Boolean;
begin
  Result := TrimTrailingBlanks(ALine) = '';
end;

// 빈 줄 무시에서 세지 않는 행 — 변경 행이고, 있는 쪽 줄이 모두 비었다.
function IsBlankRow(const ARow: TDiffRow; const AOld, ANew: TArray<string>): Boolean;
begin
  Result := (ARow.Kind <> drkEqual)
    and ((ARow.LeftLine < 0) or IsBlankLine(AOld[ARow.LeftLine]))
    and ((ARow.RightLine < 0) or IsBlankLine(ANew[ARow.RightLine]));
end;

// 줄 끝 공백 무시일 때 줄 끝 공백 안에서만 바뀐 구간은 칠하지 않는다.
function WithoutTrailingRanges(const ALine: string; const ARanges: TDiffCharRanges): TDiffCharRanges;
begin
  var LTextEnd := TrimTrailingBlanks(ALine).Length;
  Result := nil;
  for var LRange in ARanges do
  begin
    if LRange.StartCol < LTextEnd then
    begin
      Result := Result + [LRange];
    end;

  end;
end;

// 공백 무시일 때 공백만으로 된 구간은 「바뀐 낱말」이 아니다 — 칠하면 무시한다는 설정과 어긋난다.
function WithoutBlankRanges(const ALine: string; const ARanges: TDiffCharRanges): TDiffCharRanges;
begin
  Result := nil;
  for var LRange in ARanges do
  begin
    if Copy(ALine, LRange.StartCol + 1, LRange.Len).Trim <> '' then
    begin
      Result := Result + [LRange];
    end;

  end;
end;

// 주의: 가로 위치 세터는 한도를 넘는 값을 자르지 않고 <b>버린다</b>(TCustomTextEditor.SetHorizontalScrollPosition).
//   긴 줄이 한쪽에만 있을 때 따라가는 쪽을 제 끝에 세우려면 먼저 한도로 잘라서 넣는다.
function SetHorizontalClamped(const AEditor: TTextEditor; const AValue: Integer): Integer;
begin
  AEditor.HorizontalScrollPosition := EnsureRange(AValue, 0, Max(AEditor.HorizontalScrollMax - 1, 0));
  Result := AEditor.HorizontalScrollPosition;
end;

// 비교 화면이 건 「변경 없는 구간」 fold 인가 — 호스트가 건 사용자 정의 fold(다른 수준)와 가른다.
function IsUnchangedFold(const AFold: TTextEditorCodeFoldingRange): Boolean;
begin
  Result := Assigned(AFold) and AFold.IsCustom and (AFold.FoldRangeLevel = UNCHANGED_FOLD_LEVEL);
end;

// 비교 화면이 건 fold 를 시작 줄 순으로 — 좌우는 같은 순번끼리 짝이다.
//   하이라이터·호스트 fold 는 좌우 구조가 달라 짝지을 수 없으므로 뺀다.
function CustomFolds(const AEditor: TTextEditor): TArray<TTextEditorCodeFoldingRange>;
begin
  var LList := TList<TTextEditorCodeFoldingRange>.Create;
  try
    for var I := 0 to AEditor.AllCodeFoldingRanges.AllCount - 1 do
    begin
      var LRange := AEditor.AllCodeFoldingRanges[I];
      if IsUnchangedFold(LRange) then
      begin
        LList.Add(LRange);
      end;

    end;

    LList.Sort(TComparer<TTextEditorCodeFoldingRange>.Construct(
      function(const ALeft, ARight: TTextEditorCodeFoldingRange): Integer
      begin
        Result := ALeft.FromLine - ARight.FromLine;
      end));
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

// fold 의 줄(1 기반 FromLine..ToLine)이 0 기반 [AStart, AStart + ACount) 와 겹치는가. 빈 구간은 겹치지 않는다.
function FoldCovers(const AFold: TTextEditorCodeFoldingRange; const AStart, ACount: Integer): Boolean;
begin
  Result := (ACount > 0) and (AStart <= AFold.ToLine - 1) and (AStart + ACount - 1 >= AFold.FromLine - 1);
end;

function OtherSide(const ASide: TDiffSide): TDiffSide;
begin
  Result := dsLeft;
  if ASide = dsLeft then
  begin
    Result := dsRight;
  end;
end;

// 헌크의 한쪽 줄 구간 — 좌우를 같은 코드로 다루려고 쪽으로 고른다.
function HunkStart(const AHunk: TDiffHunk; const ASide: TDiffSide): Integer;
begin
  Result := AHunk.RightStart;
  if ASide = dsLeft then
  begin
    Result := AHunk.LeftStart;
  end;
end;

function HunkCount(const AHunk: TDiffHunk; const ASide: TDiffSide): Integer;
begin
  Result := AHunk.RightCount;
  if ASide = dsLeft then
  begin
    Result := AHunk.LeftCount;
  end;
end;

// 행의 한쪽 줄 번호 — 그쪽이 빗금 칸 자리(그 행에 줄이 없음)면 -1.
function RowLine(const ARow: TDiffRow; const ASide: TDiffSide): Integer;
begin
  Result := ARow.RightLine;
  if ASide = dsLeft then
  begin
    Result := ARow.LeftLine;
  end;
end;

// 변경 행이 ASide 의 고른 줄 [AFirst, ALast] 에 걸치는가. 같은 줄은 고른 것으로 치지 않는다.
function RowSelected(const ARow: TDiffRow; const ASide: TDiffSide; const AFirst, ALast: Integer): Boolean;
begin
  var LLine := RowLine(ARow, ASide);
  Result := (ARow.Kind <> drkEqual) and (LLine >= AFirst) and (LLine <= ALast) and (LLine >= 0);
end;

// 줄이 범위 목록(0 기반 [X, Y]) 안에 드는가.
function InLineRanges(const ARanges: TArray<TPoint>; const ALine: Integer): Boolean;
begin
  Result := False;
  for var LRange in ARanges do
  begin
    if (ALine >= LRange.X) and (ALine <= LRange.Y) then
    begin
      Exit(True);
    end;

  end;
end;

// 범위 하나를 더한다 — 시작 순으로 두고 겹치거나 맞닿은 범위는 합친다(펼치기를 거듭해도 목록이 늘지 않게).
function AddLineRange(const ARanges: TArray<TPoint>; const AFrom, ATo: Integer): TArray<TPoint>;
begin
  var LAll := ARanges + [Point(AFrom, ATo)];
  TArray.Sort<TPoint>(LAll, TComparer<TPoint>.Construct(
    function(const ALeft, ARight: TPoint): Integer
    begin
      Result := ALeft.X - ARight.X;
    end));
  Result := nil;
  for var LRange in LAll do
  begin
    var LLast := High(Result);
    if (LLast >= 0) and (LRange.X <= Result[LLast].Y + 1) then
    begin
      Result[LLast].Y := Max(Result[LLast].Y, LRange.Y);
    end
    else
    begin
      Result := Result + [LRange];
    end;

  end;
end;

// 접을 구간에서 펼친 줄(왼쪽 줄 번호)을 뺀 나머지 조각. 좌우는 같은 행이라 같은 차이만큼 함께 줄인다.
function HiddenParts(const AFold: TDiffFold; const ARevealed: TArray<TPoint>): TDiffFolds;
begin
  if Length(ARevealed) = 0 then
  begin
    Exit(TDiffFolds.Create(AFold));
  end;

  Result := nil;
  var LCount := AFold.LeftTo - AFold.LeftFrom + 1;
  var LRunStart := -1;
  for var I := 0 to LCount do
  begin
    if (I < LCount) and not InLineRanges(ARevealed, AFold.LeftFrom + I) then
    begin
      if LRunStart < 0 then
      begin
        LRunStart := I;
      end;

    end
    else
    begin
      // 한 줄만 접는 조각은 오히려 자리를 먹는다(UnchangedFolds 와 같은 기준).
      if (LRunStart >= 0) and (I - LRunStart >= 2) then
      begin
        var LPart: TDiffFold;
        LPart.LeftFrom := AFold.LeftFrom + LRunStart;
        LPart.LeftTo := AFold.LeftFrom + I - 1;
        LPart.RightFrom := AFold.RightFrom + LRunStart;
        LPart.RightTo := AFold.RightFrom + I - 1;
        Result := Result + [LPart];
      end;

      LRunStart := -1;
    end;

  end;
end;

// 고치지 않은 쪽(AKey)의 펼친 줄을 새 비교 행으로 다른 쪽 줄 번호로 옮긴다 — 접히는 것은 같은 행뿐이라 그 행만 본다.
function MapRevealed(const ARows: TDiffRows; const AKeyRanges: TArray<TPoint>; const AKey: TDiffSide): TArray<TPoint>;
begin
  Result := nil;
  if Length(AKeyRanges) = 0 then
  begin
    Exit;
  end;

  var LOther := OtherSide(AKey);
  for var LRow in ARows do
  begin
    if (LRow.Kind <> drkEqual) or not InLineRanges(AKeyRanges, RowLine(LRow, AKey)) then
    begin
      Continue;
    end;

    var LLine := RowLine(LRow, LOther);
    var LLast := High(Result);
    if (LLast >= 0) and (Result[LLast].Y = LLine - 1) then
    begin
      Result[LLast].Y := LLine;
    end
    else
    begin
      Result := Result + [Point(LLine, LLine)];
    end;

  end;
end;

function UnchangedFoldText(const ALineCount: Integer): string;
begin
  Result := SRes(@STextEditorDiffUnchangedLines, [ALineCount]);
end;

// 주의: 접기·펴기 메서드(CodeFoldingCollapse/Expand)는 편집기 밖에서 부를 수 없다 — 시작 줄 하나로 범위를 좁힌
//   CollapseAll/ExpandAll 로 그 fold 하나만 바꾼다. 둘 다 끝에서 OnFoldChanged 를 부르므로 호출자가 가드한다.
procedure SetFoldCollapsed(const AEditor: TTextEditor; const AFold: TTextEditorCodeFoldingRange;
  const ACollapsed: Boolean);
begin
  var LLine := AFold.FromLine;
  if ACollapsed then
  begin
    AEditor.CollapseAll(LLine, LLine);
  end
  else
  begin
    AEditor.ExpandAll(LLine, LLine);
  end;
end;

type
  // 칸 목록을 키우며 모은다 — 큰 문서에서 칸마다 배열을 다시 잡지 않게 두 배씩 늘린다.
  TDiffPadBuilder = record
  private
    FCount: Integer;
    FItems: TDiffPads;
  public
    procedure Add(const ASide: TDiffSide; const ALine, ARows: Integer; const AKind: TDiffPadKind);
    function  Done: TDiffPads;
  end;

procedure TDiffPadBuilder.Add(const ASide: TDiffSide; const ALine, ARows: Integer; const AKind: TDiffPadKind);
begin
  if ARows <= 0 then
  begin
    Exit;
  end;

  // 같은 자리·같은 종류가 잇따르면(숨은 줄을 건너 같은 줄로 옮겨진 칸) 하나로 — 뷰 존 수를 줄인다.
  if FCount > 0 then
  begin
    var LLast := FCount - 1;
    if (FItems[LLast].Side = ASide) and (FItems[LLast].Line = ALine) and (FItems[LLast].Kind = AKind) then
    begin
      Inc(FItems[LLast].Rows, ARows);
      Exit;
    end;

  end;

  if FCount = Length(FItems) then
  begin
    SetLength(FItems, Max(16, FCount * 2));
  end;

  FItems[FCount].Side := ASide;
  FItems[FCount].Line := ALine;
  FItems[FCount].Rows := ARows;
  FItems[FCount].Kind := AKind;
  Inc(FCount);
end;

function TDiffPadBuilder.Done: TDiffPads;
begin
  SetLength(FItems, FCount);
  Result := FItems;
end;

// 줄의 화면 행 수 — 배열이 비었거나(줄 바꿈 꺼짐) 줄이 배열 밖이면(재비교 전의 낡은 배열) 한 행으로 본다.
function PadRowsOf(const ARows: TArray<Integer>; const ALine: Integer): Integer;
begin
  Result := 1;
  if (ALine >= 0) and (ALine < Length(ARows)) then
  begin
    Result := ARows[ALine];
  end;
end;

// 칸을 붙일 줄 — 접혀 숨은 줄(행 0)이면 그 뒤 처음 보이는 줄로. 숨은 줄은 높이가 없어 화면 자리는 같다.
function PadLineOf(const ARows: TArray<Integer>; const ALine, ACount: Integer): Integer;
begin
  Result := ALine;
  while (Result < ACount) and (Result < Length(ARows)) and (ARows[Result] = 0) do
  begin
    Inc(Result);
  end;
end;

// 줄 [AStart, AStart + ACount) 의 화면 행 합.
function PadRowsSum(const ARows: TArray<Integer>; const AStart, ACount: Integer): Integer;
begin
  if Length(ARows) = 0 then
  begin
    Exit(Max(ACount, 0));
  end;

  Result := 0;
  for var I := AStart to AStart + ACount - 1 do
  begin
    Inc(Result, PadRowsOf(ARows, I));
  end;
end;

function DiffAlignPads(const AHunks: TDiffHunks; const ALeftCount, ARightCount: Integer;
  const ALeftRows, ARightRows: TArray<Integer>): TDiffPads;
begin
  var LBuilder := Default(TDiffPadBuilder);
  // 행 배열이 없으면 같은 줄은 좌우 모두 한 행이라 짝 줄을 훑을 까닭이 없다(줄 바꿈 꺼짐 — 지금까지의 맞춤 그대로).
  var LWrapped := (Length(ALeftRows) > 0) and (Length(ARightRows) > 0);
  var LLeft := 0;
  var LRight := 0;
  for var LHunkIndex := 0 to Length(AHunks) do
  begin
    // 마지막 바퀴는 끝 헌크 뒤의 같은 줄만 본다.
    var LPairEnd := Min(ALeftCount - LLeft, ARightCount - LRight);
    if LHunkIndex < Length(AHunks) then
    begin
      LPairEnd := Min(AHunks[LHunkIndex].LeftStart - LLeft, AHunks[LHunkIndex].RightStart - LRight);
    end;

    if LWrapped then
    begin
      for var I := 0 to LPairEnd - 1 do
      begin
        var LGap := PadRowsOf(ALeftRows, LLeft + I) - PadRowsOf(ARightRows, LRight + I);
        if LGap > 0 then
        begin
          LBuilder.Add(dsRight, PadLineOf(ARightRows, LRight + I + 1, ARightCount), LGap, dpkBlank);
        end
        else
        if LGap < 0 then
        begin
          LBuilder.Add(dsLeft, PadLineOf(ALeftRows, LLeft + I + 1, ALeftCount), -LGap, dpkBlank);
        end;

      end;

    end;

    if LHunkIndex = Length(AHunks) then
    begin
      Break;
    end;

    var LHunk := AHunks[LHunkIndex];
    // 짧은 쪽의 헌크 끝(다음 줄 위, 끝이면 마지막 줄 아래)에 모자란 행 수만큼 빗금 칸.
    var LHunkGap := PadRowsSum(ARightRows, LHunk.RightStart, LHunk.RightCount)
      - PadRowsSum(ALeftRows, LHunk.LeftStart, LHunk.LeftCount);
    if LHunkGap > 0 then
    begin
      LBuilder.Add(dsLeft, PadLineOf(ALeftRows, LHunk.LeftStart + LHunk.LeftCount, ALeftCount), LHunkGap, dpkHatch);
    end
    else
    if LHunkGap < 0 then
    begin
      LBuilder.Add(dsRight, PadLineOf(ARightRows, LHunk.RightStart + LHunk.RightCount, ARightCount), -LHunkGap,
        dpkHatch);
    end;

    LLeft := LHunk.LeftStart + LHunk.LeftCount;
    LRight := LHunk.RightStart + LHunk.RightCount;
  end;

  Result := LBuilder.Done;
end;

// 두 칸 목록이 같은가 — 행 수 변화 알림이 같은 칸을 다시 걸지 않게(되먹임 차단).
function SamePads(const AFirst, ASecond: TDiffPads): Boolean;
begin
  if Length(AFirst) <> Length(ASecond) then
  begin
    Exit(False);
  end;

  for var I := 0 to High(AFirst) do
  begin
    if (AFirst[I].Side <> ASecond[I].Side) or (AFirst[I].Line <> ASecond[I].Line)
      or (AFirst[I].Rows <> ASecond[I].Rows) or (AFirst[I].Kind <> ASecond[I].Kind) then
    begin
      Exit(False);
    end;

  end;

  Result := True;
end;

{$REGION 'TDiffConnector'}
procedure TDiffConnector.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  if Assigned(FOnLeave) then
  begin
    FOnLeave(Self);
  end;
end;

procedure TDiffConnector.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  // 주의: inherited 를 부르지 않는다 — TPaintBox 는 테마 bg 로 Clear 한 뒤 OnPaint 를 부르므로, 뒤에 칠하면 OnPaint
  //   그림을 덮고 앞에 칠하면 Clear 가 지운다. 배경을 먼저 칠하고 OnPaint 를 직접 부른다.
  ACanvas.FillRect(ClientRect, Theme('bg.secondary'));

  if Assigned(OnPaint) then
  begin
    OnPaint(Self, ACanvas);
  end;
end;
{$ENDREGION}

{$REGION 'TDiffViewer'}
constructor TDiffViewer.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := Sc(800);
  Height := Sc(400);
  FShowHeader := True;
  FHotHunk := -1;
  FHotMove := -1;
  FActiveMove := -1;
  FDetectMoves := True;
  FContextLines := DEFAULT_CONTEXT_LINES;
  FModifiedReadOnly := True;
  FOriginalReadOnly := True;
  FApplyTargets := [dsLeft, dsRight];
  FShowApplyAll := True;
  FTexts[dsLeft].LineBreak := sLineBreak;
  FTexts[dsRight].LineBreak := sLineBreak;
  FNavIndex := -1;
  FAlignedWidth := -1;

  FRediffTimer := TTimer.Create(Self);
  FRediffTimer.Enabled := False;
  FRediffTimer.Interval := REDIFF_DELAY;
  FRediffTimer.OnTimer := DoRediffTimer;

  // 머리 줄을 먼저 만든다 — alTop 이 위를 차지한 뒤 나머지가 남은 자리에 놓인다.
  BuildHeader;

  // alLeft 끼리는 Left 좌표 순으로 놓이므로 만든 뒤 Left 를 차례로 준다.
  FOverview := AddControl<TPaintBox>('pbOverview', '', alRight);
  FOverview.OnPaint := DoOverviewPaint;
  FOverview.OnMouseDown := DoOverviewMouseDown;
  FOverview.OnMouseMove := DoOverviewMouseMove;

  FLeft := CreateEditor('edtLeft');
  FLeft.Align := alLeft;
  FLeft.Left := 0;

  FSplitter := AddControl<TSplitter>('splDiff', '', alLeft);
  FSplitter.LinkedControl := FLeft;
  FSplitter.OnMoved := DoSplitterMoved;
  FSplitter.Left := FLeft.Left + FLeft.Width + 1;

  FConnector := AddControl<TDiffConnector>('pbConnector', '', alLeft);
  FConnector.Left := FSplitter.Left + FSplitter.Width + 1;
  FConnector.OnPaint := DoConnectorPaint;
  FConnector.OnMouseDown := DoConnectorMouseDown;
  FConnector.OnMouseMove := DoConnectorMouseMove;
  FConnector.OnLeave := DoConnectorLeave;
  FConnector.OnContextPopup := DoConnectorContextPopup;

  FRight := CreateEditor('edtRight');
  FRight.Align := alClient;
  FCaretEditor := FRight;

  HookEditorEvents;
  ApplyWidths;
  UpdateSummary;
end;

destructor TDiffViewer.Destroy;
begin
  // 타이머는 Self 가 소유해 inherited 가 해제한다 — 그 전에 멈춰, 해체 중인 편집기를 읽는 재비교가 끼지 않게.
  if Assigned(FRediffTimer) then
  begin
    FRediffTimer.Enabled := False;
  end;

  inherited Destroy;
end;

procedure TDiffViewer.AlignControls(AControl: TControl; var ARect: TRect);
begin
  // 주의: 자식을 놓기 <b>전에</b> 왼쪽 폭부터 정한다. Resize 에서 정하면 옛 폭으로 한 번 놓인 뒤 다시 놓여,
  //   창 크기를 바꾸는 내내 가운데 경계(분할선·연결 띠)와 오른쪽 편집기가 한 프레임씩 튄다(깜빡임).
  //   주의: 폭이 바뀐 배치에서만 — 분할선을 놓을 때도 Realign 이 불리는데(OnMoved 보다 먼저) 거기서
  //   절반으로 되돌리면 끌어 놓은 폭이 사라진다.
  // 창이 없으면 편집기 폭을 건드리지 않는다(ApplyWidths 와 같은 까닭).
  if Assigned(FLeft) and Assigned(FConnector) and HandleAllocated and (ClientWidth <> FAlignedWidth) then
  begin
    FAlignedWidth := ClientWidth;
    if not FSplitMoved then
    begin
      // AlignControl 이 정렬을 막아 둔 안이라 이 대입은 재배치를 부르지 않는다 — 아래 inherited 가 한 번에 놓는다.
      FLeft.Width := HalfLeftWidth(ClientWidth);
    end;

  end;

  inherited AlignControls(AControl, ARect);
end;

procedure TDiffViewer.ApplyFolds(const AAnchor: TTextEditor);
begin
  FSyncing := True;
  try
    if FHideUnchanged then
    begin
      // 주의: 접기 칸을 fold 를 걸기 <b>전에</b> 켠다 — 켜는 순간 편집기가 fold 를 새로 훑으며(InitCodeFolding)
      //   사용자 정의 fold 를 지우고, 꺼져 있으면 AddD2DFoldRange 가 아무것도 걸지 않는다.
      FLeft.CodeFolding.Visible := True;
      FRight.CodeFolding.Visible := True;
    end;

    LockPaint;
    try
      FLeft.ClearD2DFoldRanges;
      FRight.ClearD2DFoldRanges;
      if FHideUnchanged then
      begin
        // 접힌 fold 는 머리 줄 한 행이 접힘 글자로 바뀌어 남는다 — 숨길 줄 전체를 fold 로 걸면 그 N 줄이 정확히
        //   「⋯ 변경 없는 줄 N개」 한 행이 된다. 좌우 fold 길이가 같으므로(같은 줄 구간) 높이도 같게 준다.
        //   위·아래로 일부 펼친 줄은 빼고 남은 조각만 접는다 — 좌우 펼친 줄은 같은 행이므로 왼쪽 것으로 가른다.
        for var LFold in UnchangedFolds(FRows, FContextLines) do
        begin
          for var LPart in HiddenParts(LFold, FRevealed[dsLeft]) do
          begin
            var LText := UnchangedFoldText(LPart.LeftTo - LPart.LeftFrom + 1);
            FLeft.AddD2DFoldRange(LPart.LeftFrom, LPart.LeftTo, LText, UNCHANGED_FOLD_LEVEL);
            FRight.AddD2DFoldRange(LPart.RightFrom, LPart.RightTo, LText, UNCHANGED_FOLD_LEVEL);
          end;

        end;

      end;

      FLeft.RebuildD2DFoldCache;
      FRight.RebuildD2DFoldCache;
      FLeft.CollapseD2DFoldsByLevel(UNCHANGED_FOLD_LEVEL);
      FRight.CollapseD2DFoldsByLevel(UNCHANGED_FOLD_LEVEL);
      // 편집기가 기억해 두었다 다시 접은 하이라이터·호스트 fold 가 있으면 편다(HideUnchanged remarks).
      ExpandForeignFolds(FLeft);
      ExpandForeignFolds(FRight);
    finally
      UnlockPaint;
    end;

    if not FHideUnchanged then
    begin
      FLeft.CodeFolding.Visible := False;
      FRight.CodeFolding.Visible := False;
    end;

  finally
    FSyncing := False;
  end;

  // 줄 바꿈이면 접힌 줄은 행 0 이 되고 편 줄은 다시 나뉜다 — 칸은 접기 앞의 행 수로 셌으므로 곧바로 다시 센다
  //   (OnWrapChanged 를 기다리면 그 사이 한 번 어긋나 그려진다).
  if FWordWrap then
  begin
    ApplyZones(AAnchor, True);
  end;

  // 접기는 배치를 다시 짓고 ScrollY 를 각자 앵커로 옮긴다 — ApplyZones 와 같은 이유로 끝에서 다시 맞춘다.
  ResyncScroll(AAnchor);
  // 접기 칸이 생기거나 사라지면 글자 시작 자리가 옮겨 간다.
  LayoutTitles;
  InvalidateAll;
end;

procedure TDiffViewer.ApplyFoldTexts;
begin
  // 다시 접지 않고 글자만 바꾼다 — 사용자가 펴 둔 구간을 언어 전환이 다시 접지 않게.
  for var LEditor in TArray<TTextEditor>.Create(FLeft, FRight) do
  begin
    for var LFold in CustomFolds(LEditor) do
    begin
      LFold.CustomCollapsedText := UnchangedFoldText(LFold.ToLine - LFold.FromLine + 1);
    end;

    LEditor.Invalidate;
  end;
end;

procedure TDiffViewer.ApplyHeaderTexts;
begin
  // 주의: 항목 Name 이 UIA AutomationId 로 나가는지 확증되지 않았다 — 스크린리더가 읽도록 AccessibleName 도 채운다.
  var LPrev := SRes(@STextEditorDiffPrevChange);
  FBtnPrev.AccessibleName := LPrev;
  FBtnPrev.Hint := HintText(LPrev, SRes(@STextEditorDiffPrevChangeHint), 'Shift+F7');
  var LNext := SRes(@STextEditorDiffNextChange);
  FBtnNext.AccessibleName := LNext;
  FBtnNext.Hint := HintText(LNext, SRes(@STextEditorDiffNextChangeHint), 'F7');

  var LToRight := SRes(@STextEditorDiffCopyToRight);
  FBtnApplyRight.AccessibleName := LToRight;
  FBtnApplyRight.Hint := HintText(LToRight, SRes(@STextEditorDiffApplyToRightHint), 'Alt+→');
  var LToLeft := SRes(@STextEditorDiffCopyToLeft);
  FBtnApplyLeft.AccessibleName := LToLeft;
  FBtnApplyLeft.Hint := HintText(LToLeft, SRes(@STextEditorDiffApplyToLeftHint), 'Alt+←');
  var LApplyAll := SRes(@STextEditorDiffApplyAll);
  FApplyAll.Caption := LApplyAll;
  FApplyAll.AccessibleName := LApplyAll;
  FApplyAll.Hint := HintText(LApplyAll, SRes(@STextEditorDiffApplyAllHint));
  FApplyAllRight.Caption := SRes(@STextEditorDiffCopyAllToRight);
  FApplyAllLeft.Caption := SRes(@STextEditorDiffCopyAllToLeft);

  FIgnoreWhitespaceItem.Caption := SRes(@STextEditorDiffIgnoreWhitespace);
  FIgnoreWhitespaceItem.Hint := SRes(@STextEditorDiffIgnoreWhitespaceHint);
  FIgnoreTrailingWhitespaceItem.Caption := SRes(@STextEditorDiffIgnoreTrailingWhitespace);
  FIgnoreTrailingWhitespaceItem.Hint := SRes(@STextEditorDiffIgnoreTrailingWhitespaceHint);
  FIgnoreCaseItem.Caption := SRes(@STextEditorDiffIgnoreCase);
  FIgnoreCaseItem.Hint := SRes(@STextEditorDiffIgnoreCaseHint);
  FIgnoreBlankLinesItem.Caption := SRes(@STextEditorDiffIgnoreBlankLines);
  FIgnoreBlankLinesItem.Hint := SRes(@STextEditorDiffIgnoreBlankLinesHint);
  // 단추 글자(켠 개수)와 툴팁은 상태에 따라 바뀐다.
  UpdateIgnoreItems;
  var LHideUnchanged := SRes(@STextEditorDiffHideUnchanged);
  FBtnHideUnchanged.Caption := LHideUnchanged;
  FBtnHideUnchanged.AccessibleName := LHideUnchanged;
  FBtnHideUnchanged.Hint := HintText(LHideUnchanged, SRes(@STextEditorDiffHideUnchangedHint));
end;

procedure TDiffViewer.ApplyLanguage;
begin
  inherited ApplyLanguage;
  ApplyHeaderTexts;
  ApplyFoldTexts;
  UpdateSummary;
end;

// 받는 쪽 [AStart, AStart + ACount) 를 ALines 로 갈아 끼운다. 호스트가 맡으면 화면 사본만 맞추고, 아니면 받는 편집기를 고친다.
//   AReachesEnd — 두 쪽 모두 글 끝에 닿은 범위인가(끝 줄바꿈을 보낸 쪽에 맞출지).
procedure TDiffViewer.ApplyLines(const ATarget: TDiffSide; const AStart, ACount: Integer;
  const ALines: TArray<string>; const AReachesEnd: Boolean);
begin
  var LEditor := EditorOf(ATarget);
  if Assigned(FOnApplyHunk) then
  begin
    var LHandled := False;
    var LGen := FTextsGen;
    FOnApplyHunk(Self, ATarget, AStart, ACount, ALines, LHandled);
    // 핸들러가 글을 새로 실었으면 넘긴 줄 번호는 옛 글 기준이다 — 비추거나 고치면 엉뚱한 줄이 바뀐다.
    if (LGen <> FTextsGen) or (csDestroying in ComponentState) then
    begin
      Exit;
    end;

    if LHandled then
    begin
      MirrorApplied(ATarget, AStart, ACount, ALines);
      FinishApply(ATarget);
      Exit;
    end;

  end;

  if LEditor.ReadOnly then
  begin
    Exit;
  end;

  var LSource := OtherSide(ATarget);
  var LBeforeText := '';
  if AReachesEnd then
  begin
    LBeforeText := LEditor.Lines.Text;
  end;

  // 지우기와 넣기를 한 묶음으로 — 안 묶으면 실행 취소 한 번이 넣기만 되돌려 빈 줄이 남는다.
  LEditor.BeginUndoBlock;
  try
    ReplaceLines(ATarget, AStart, ACount, ALines);
  finally
    LEditor.EndUndoBlock;
  end;

  // 끝 줄바꿈은 편집기 줄로 보이지 않는다 — 글 끝까지 닿은 범위를 옮기면 끝 줄바꿈의 <b>유무</b>는 보낸 쪽을 따른다.
  //   종류는 받는 쪽 문서의 것이다 — 보낸 쪽 것을 그대로 붙이면 LF 문서 끝에 CRLF 하나가 섞인다.
  if AReachesEnd then
  begin
    var LSourceBreak := '';
    if FTexts[LSource].TrailingBreak <> '' then
    begin
      LSourceBreak := FTexts[ATarget].LineBreak;
    end;

    if LSourceBreak <> FTexts[ATarget].TrailingBreak then
    begin
      // 실행 취소·다시 실행이 줄만 되돌리므로, 앞뒤 글과 그때의 끝 줄바꿈을 적어 두고 RefreshSideText 가 맞춘다.
      FTexts[ATarget].Snapshot := True;
      FTexts[ATarget].SnapBeforeText := LBeforeText;
      FTexts[ATarget].SnapBeforeBreak := FTexts[ATarget].TrailingBreak;
      FTexts[ATarget].SnapAfterText := LEditor.Lines.Text;
      FTexts[ATarget].SnapAfterBreak := LSourceBreak;
      FTexts[ATarget].TrailingBreak := LSourceBreak;
    end;

  end;

  FinishApply(ATarget);
end;

procedure TDiffViewer.ApplyWidths;
begin
  FOverview.Width := Sc(OVERVIEW_WIDTH);
  FSplitter.Width := Sc(SPLITTER_WIDTH);
  FConnector.Width := Sc(CONNECTOR_WIDTH);

  // 주의: 창이 생기기 전에는 편집기 폭을 건드리지 않는다 — 편집기의 Resize 가 부모 창을 요구해 생성자에서
  //   "has no parent window" 로 죽는다. 창이 생기면 WM_SIZE → Resize 가 여기로 다시 온다.
  if not FSplitMoved and HandleAllocated then
  begin
    FLeft.Width := HalfLeftWidth(ClientWidth);
  end;
end;

procedure TDiffViewer.ApplyZones(const AAnchor: TTextEditor; const AOnlyIfChanged: Boolean);
begin
  var LPads := ComputePads;
  if AOnlyIfChanged and SamePads(LPads, FZonePads) then
  begin
    // 칸은 그대로여도 다시 나누기가 두 편집기의 ScrollY 를 각자 앵커로 옮겼을 수 있다 — 위치만 맞춘다.
    ResyncScroll(AAnchor);
    FConnector.Invalidate;
    Exit;
  end;

  FZonePads := LPads;
  // 쪽별 빈 칸 표 — 칸 목록은 쪽마다 줄 순이라 차례로 채우면 정렬돼 있다. 세어 두고 한 번에 잡는다(큰 문서).
  var LBlankCount: array[TDiffSide] of Integer;
  LBlankCount[dsLeft] := 0;
  LBlankCount[dsRight] := 0;
  for var LPad in LPads do
  begin
    if LPad.Kind = dpkBlank then
    begin
      Inc(LBlankCount[LPad.Side]);
    end;

  end;

  for var LSide := Low(TDiffSide) to High(TDiffSide) do
  begin
    FBlankRows[LSide] := nil;
    SetLength(FBlankRows[LSide], LBlankCount[LSide]);
    LBlankCount[LSide] := 0;
  end;

  for var LPad in LPads do
  begin
    if LPad.Kind = dpkBlank then
    begin
      FBlankRows[LPad.Side][LBlankCount[LPad.Side]] := Point(LPad.Line, LPad.Rows);
      Inc(LBlankCount[LPad.Side]);
    end;

  end;

  FSyncing := True;
  try
    FLeft.BeginViewZoneUpdate;
    FRight.BeginViewZoneUpdate;
    try
      FLeft.ClearD2DViewZones;
      FRight.ClearD2DViewZones;
      for var LPad in LPads do
      begin
        // 빈 칸은 그리지 않는다(nil) — 변경이 아니라 줄 바꿈 행 차이를 메울 뿐이라 빗금을 치면 변경으로 읽힌다.
        var LPaint: TTextEditorViewZonePaintProc := nil;
        if LPad.Kind = dpkHatch then
        begin
          LPaint := PaintHatch;
        end;

        EditorOf(LPad.Side).AddD2DViewZonePainter(LPad.Line, LPad.Rows, LPaint);
      end;

    finally
      FRight.EndViewZoneUpdate;
      FLeft.EndViewZoneUpdate;
    end;

  finally
    FSyncing := False;
  end;

  // 주의: 배치 재구축은 두 편집기의 ScrollY 를 각자 보던 줄(앵커)로 옮긴다 — 앵커 위의 뷰 존이 좌우에서
  //   다르므로 옮긴 양도 다르다. 끝에서 한쪽(기본 왼쪽) 기준으로 다시 맞추지 않으면 재계산 뒤 좌우가 어긋난다.
  ResyncScroll(AAnchor);
  FConnector.Invalidate;
end;

procedure TDiffViewer.BuildHeader;
begin
  FHeader := AddControl<TPanel>('pnlDiffHeader', '', alTop);
  // 머리 줄과 본문 사이는 아래쪽 선 하나 — 편집기가 테두리를 두르지 않으므로(CreateEditor) 제목이 글에 붙어 보이지 않게.
  FHeader.Border.Visible := False;
  FHeader.BorderEdges := [beBottom];

  FTitleLeft := FHeader.AddControl<TLabel>('lblDiffLeftTitle', '', 0, 0, 100, TITLE_HEIGHT);
  FTitleRight := FHeader.AddControl<TLabel>('lblDiffRightTitle', '', 0, 0, 100, TITLE_HEIGHT);
  // 파일 경로는 끝(파일 이름)이 중요하다 — 폭은 편집기에 묶이므로 글자에 맞춰 늘지 않게 한다.
  FTitleLeft.AutoSize := False;
  FTitleRight.AutoSize := False;
  FTitleLeft.Ellipsis := lePath;
  FTitleRight.Ellipsis := lePath;

  // 명령이 위, 각 편집기의 제목이 그 아래 — 제목이 바로 밑의 편집기에 붙어 있어야 어느 쪽 제목인지 읽힌다.
  FToolBar := FHeader.AddControl<TToolBar>('tbDiff', '', alTop);

  FBtnPrev := FToolBar.AddButton('arrow-up', PrevChange);
  FBtnPrev.Name := 'btnDiffPrev';
  FBtnNext := FToolBar.AddButton('arrow-down', NextChange);
  FBtnNext.Name := 'btnDiffNext';
  FToolBar.AddSeparator;

  // 적용 단추는 받을 수 있는 쪽만 보인다(UpdateApplyButtons) — 읽기 전용 기본값에서는 이 묶음이 통째로 숨는다.
  //   화살촉 방향은 연결 칸 단추와 같게 — 받는 쪽을 가리킨다.
  FBtnApplyRight := FToolBar.AddButton('chevron-right', CopyCurrentToRight);
  FBtnApplyRight.Name := 'btnDiffApplyRight';
  FBtnApplyLeft := FToolBar.AddButton('chevron-left', CopyCurrentToLeft);
  FBtnApplyLeft.Name := 'btnDiffApplyLeft';
  FApplyAll := FToolBar.AddDropdown('');
  FApplyAll.Name := 'ddDiffApplyAll';
  FApplyAllRight := FApplyAll.SubItems.Add('', CopyAllToRight, 'chevron-right');
  FApplyAllLeft := FApplyAll.SubItems.Add('', CopyAllToLeft, 'chevron-left');
  FApplySeparator := FToolBar.AddSeparator;
  FApplySeparator.Name := 'sepDiffApply';

  // 무시 옵션은 여럿이라 토글을 늘어놓지 않고 한 드롭다운에 체크 항목으로 묶는다. 주의: 체크 항목에는 아이콘을 넣지 않는다.
  FIgnore := FToolBar.AddDropdown('');
  FIgnore.Name := 'ddDiffIgnore';
  FIgnore.ShowSubItemMarks := True;
  FIgnoreWhitespaceItem := FIgnore.SubItems.Add('',
    procedure
    begin
      IgnoreWhitespace := not IgnoreWhitespace;
    end);
  FIgnoreTrailingWhitespaceItem := FIgnore.SubItems.Add('',
    procedure
    begin
      IgnoreTrailingWhitespace := not IgnoreTrailingWhitespace;
    end);
  FIgnoreCaseItem := FIgnore.SubItems.Add('',
    procedure
    begin
      IgnoreCase := not IgnoreCase;
    end);
  FIgnoreBlankLinesItem := FIgnore.SubItems.Add('',
    procedure
    begin
      IgnoreBlankLines := not IgnoreBlankLines;
    end);
  FBtnHideUnchanged := FToolBar.AddToggle('', DoHideUnchangedToggled);
  FBtnHideUnchanged.Name := 'btnDiffHideUnchanged';
  FToolBar.AddSeparator;

  FSummary := FToolBar.AddText('');
  FSummary.Name := 'txtDiffSummary';
  FAppSeparator := FToolBar.AddSeparator;
  FAppSeparator.Name := 'sepDiffApp';

  ApplyHeaderTexts;
  UpdateHeaderHeight;
end;

procedure TDiffViewer.BuildHunkMenu(const AMenu: TPopupMenu; const AIndex: Integer);
var
  // 짝 이동 항목의 클릭이 잡는다 — 클로저가 잡는 변수는 인라인으로 둘 수 없다.
  LMoveLine: Integer;
  LMoveSide: TDiffSide;
begin
  if not Assigned(AMenu) or (AIndex < 0) or (AIndex > High(FHunks)) then
  begin
    Exit;
  end;

  // 받을 수 없는 쪽은 넣지 않는다 — 머리 줄 단추·연결 칸 단추가 그쪽을 아예 없애는 것과 같게.
  var LHasApply := False;
  if CanApplyTo(dsRight) then
  begin
    AMenu.AddItem(SRes(@STextEditorDiffCopyToRight),
      procedure(ASender: TObject)
      begin
        CopyHunkToRight(AIndex);
      end, 'Alt+→', 'chevron-right').Name := 'miDiffHunkApplyRight';
    LHasApply := True;
  end;

  if CanApplyTo(dsLeft) then
  begin
    AMenu.AddItem(SRes(@STextEditorDiffCopyToLeft),
      procedure(ASender: TObject)
      begin
        CopyHunkToLeft(AIndex);
      end, 'Alt+←', 'chevron-left').Name := 'miDiffHunkApplyLeft';
    LHasApply := True;
  end;

  if LHasApply then
  begin
    AMenu.AddSeparator;
  end;

  var LHunk := FHunks[AIndex];
  var LCopyLeft := AMenu.AddItem(SRes(@STextEditorDiffCopyLeftText),
    procedure(ASender: TObject)
    begin
      CopyHunkToClipboard(AIndex, dsLeft);
    end, '', 'copy');
  LCopyLeft.Name := 'miDiffHunkCopyLeft';
  LCopyLeft.Enabled := LHunk.LeftCount > 0;

  var LCopyRight := AMenu.AddItem(SRes(@STextEditorDiffCopyRightText),
    procedure(ASender: TObject)
    begin
      CopyHunkToClipboard(AIndex, dsRight);
    end, '', 'copy');
  LCopyRight.Name := 'miDiffHunkCopyRight';
  LCopyRight.Enabled := LHunk.RightCount > 0;

  if MoveInHunk(AIndex, LMoveSide, LMoveLine) then
  begin
    AMenu.AddItem(SRes(@STextEditorDiffGotoMoved),
      procedure(ASender: TObject)
      begin
        GotoPartnerOf(LMoveSide, LMoveLine);
      end, 'Alt+F7').Name := 'miDiffHunkGotoMoved';
  end;

  AMenu.AddSeparator;
  // 주의: 캐럿이 아니라 이 구간에서 센다 — 오른쪽 클릭은 캐럿을 옮기지 않아, 캐럿 기준(PrevChange)이면 누른 구간과 상관없는 곳으로 간다.
  AMenu.AddItem(SRes(@STextEditorDiffPrevChange),
    procedure(ASender: TObject)
    begin
      var LCount := Length(FHunks);
      if LCount > 0 then
      begin
        GotoHunk((AIndex - 1 + LCount) mod LCount);
      end;

    end, 'Shift+F7', 'arrow-up').Name := 'miDiffHunkPrev';
  AMenu.AddItem(SRes(@STextEditorDiffNextChange),
    procedure(ASender: TObject)
    begin
      var LCount := Length(FHunks);
      if LCount > 0 then
      begin
        GotoHunk((AIndex + 1) mod LCount);
      end;

    end, 'F7', 'arrow-down').Name := 'miDiffHunkNext';

  DoHunkMenu(AIndex, AMenu);
end;

function TDiffViewer.CanApplyTo(const ATarget: TDiffSide): Boolean;
begin
  Result := (ATarget in FApplyTargets) and Assigned(FLeft) and Assigned(FRight)
    and (not EditorOf(ATarget).ReadOnly or Assigned(FOnApplyHunk));
end;

// 기준 줄이 캐럿이고 그 줄이 변경 구간 안이면 그 구간의 0 기반 인덱스, 아니면 -1.
function TDiffViewer.CaretHunk: Integer;
begin
  Result := NavigatedHunk;
  if Result >= 0 then
  begin
    Exit;
  end;

  var LEditor: TTextEditor;
  var LLine: Integer;
  if not ReferenceLine(LEditor, LLine) then
  begin
    Exit(-1);
  end;

  Result := HunkAtLine(LEditor = FLeft, LLine);
end;

// 기준 줄이 캐럿이고 그 줄이 옮겨진 덩어리 안이면 그 짝 인덱스, 아니면 -1.
function TDiffViewer.CaretMove: Integer;
begin
  var LEditor: TTextEditor;
  var LLine: Integer;
  if (Length(FMoves) = 0) or not ReferenceLine(LEditor, LLine) then
  begin
    Exit(-1);
  end;

  Result := MoveAt(SideOf(LEditor), LLine);
end;

procedure TDiffViewer.ChangeScale(AM, AD: Integer; AIsDpiChange: Boolean);
begin
  inherited ChangeScale(AM, AD, AIsDpiChange);
  // 자식 폭은 inherited 가 M/D 로 이미 늘였다 — 반올림이 쌓이지 않게 논리값에서 다시 잡는다.
  ApplyWidths;
  UpdateHeaderHeight;
  LayoutTitles;
  // 두 편집기가 각자 DPI 에 맞춰 배치를 다시 지으며 ScrollY 를 따로 옮긴다 — 둘 다 끝난 뒤 맞춘다.
  if HandleAllocated then
  begin
    PostMessage(Handle, WM_SCDIFF_RESYNC, 0, 0);
  end;
end;

procedure TDiffViewer.ClearRevealed;
begin
  FRevealed[dsLeft] := nil;
  FRevealed[dsRight] := nil;
end;

// 비교에 쓰는 열쇠 — 무시 옵션대로 줄을 다듬는다. 화면·적용은 원문을 쓴다.
function TDiffViewer.CompareKey(const ALine: string): string;
begin
  Result := ALine;
  if FIgnoreWhitespace then
  begin
    Result := NormalizeWhitespace(Result);
  end
  else
  if FIgnoreTrailingWhitespace then
  begin
    Result := TrimTrailingBlanks(Result);
  end;

  if FIgnoreCase then
  begin
    Result := Result.ToLowerInvariant;
  end;
end;

// 스펙 §7 — 캐럿이 화면 안의 변경에 있으면 그 번호, 아니면 화면 맨 위에 걸친(없으면 그 아래 첫) 변경의 번호.
function TDiffViewer.ComputeCurrent: Integer;
begin
  var LIndex := CaretHunk;
  if LIndex >= 0 then
  begin
    Exit(LIndex + 1);
  end;

  Result := 0;
  var LTop := TopTextLine;
  for var I := 0 to High(FHunks) do
  begin
    var LHunk := FHunks[I];
    // 순수 삭제(오른쪽 0 줄)는 그 줄 위 빗금 칸으로 보인다 — 맨 위 줄 윗변에 붙은 칸도 걸친 것으로 친다.
    if ((LHunk.RightCount > 0) and (LHunk.RightStart + LHunk.RightCount > LTop))
      or ((LHunk.RightCount = 0) and (LHunk.RightStart >= LTop)) then
    begin
      Exit(I + 1);
    end;

  end;
end;

// 지금 글·접기·줄 바꿈 상태로 붙일 칸. 줄 바꿈이 꺼져 있으면 행 배열을 묻지 않는다 — 지금까지의 줄 수 맞춤 그대로.
function TDiffViewer.ComputePads: TDiffPads;
begin
  var LLeftRows: TArray<Integer> := nil;
  var LRightRows: TArray<Integer> := nil;
  if FWordWrap then
  begin
    LLeftRows := FLeft.LineRowCounts;
    LRightRows := FRight.LineRowCounts;
  end;

  Result := DiffAlignPads(FAlignHunks, Length(FTexts[dsLeft].Lines), Length(FTexts[dsRight].Lines), LLeftRows,
    LRightRows);
end;

procedure TDiffViewer.CopyAll(const ATarget: TDiffSide);
begin
  if not CanApplyTo(ATarget) then
  begin
    Exit;
  end;

  FlushPendingRediff;
  var LSourceLines := FTexts[OtherSide(ATarget)].Lines;
  var LTargetLines := FTexts[ATarget].Lines;
  // 줄이 이미 같으면 바꿀 것이 없다 — 빈 실행 취소 단계를 남기지 않는다. 끝 줄바꿈만 다른 경우도 여기서 끝난다:
  //   버퍼가 그대로라 실행 취소 스냅숏(RefreshSideText)이 앞 글과 뒤 글을 가르지 못한다.
  var LSame := Length(LSourceLines) = Length(LTargetLines);
  if LSame then
  begin
    for var I := 0 to High(LSourceLines) do
    begin
      if LSourceLines[I] <> LTargetLines[I] then
      begin
        LSame := False;
        Break;
      end;

    end;

  end;

  if LSame then
  begin
    Exit;
  end;

  ApplyLines(ATarget, 0, Length(LTargetLines), LSourceLines, True);
end;

procedure TDiffViewer.CopyAllToLeft;
begin
  CopyAll(dsLeft);
end;

procedure TDiffViewer.CopyAllToRight;
begin
  CopyAll(dsRight);
end;

// 띠 위의 적용 단추 — →(오른쪽에 적용)는 띠 왼쪽 가장자리, ←(왼쪽에 적용)는 오른쪽 가장자리에 둬서 내용이 흐르는
//   쪽이 단추 자리로 읽히게 한다. 세로는 띠 가운데 — 띠가 단추보다 낮아도(한 줄 헌크) 가운데를 맞춰 조금 넘친다.
function TDiffViewer.CopyButtonRect(const AIndex: Integer; const ATarget: TDiffSide): TRect;
begin
  if not CanApplyTo(ATarget) or (AIndex < 0) or (AIndex > High(FHunks)) then
  begin
    Exit(TRect.Empty);
  end;

  var LLeftTop: Integer;
  var LLeftBottom: Integer;
  var LRightTop: Integer;
  var LRightBottom: Integer;
  HunkBand(FHunks[AIndex], LLeftTop, LLeftBottom, LRightTop, LRightBottom);
  var LWidth := Sc(COPY_BUTTON_WIDTH);
  var LHeight := Sc(COPY_BUTTON_HEIGHT);
  var LLeft := Sc(COPY_BUTTON_MARGIN);
  if ATarget = dsLeft then
  begin
    LLeft := FConnector.ClientWidth - Sc(COPY_BUTTON_MARGIN) - LWidth;
  end;

  var LTop := (Min(LLeftTop, LRightTop) + Max(LLeftBottom, LRightBottom) - LHeight) div 2;
  Result := TRect.Create(LLeft, LTop, LLeft + LWidth, LTop + LHeight);
end;

procedure TDiffViewer.CopyCurrent(const ATarget: TDiffSide);
begin
  FlushPendingRediff;
  // 줄을 골랐으면 고른 줄만. 주의: 고른 줄이 변경에 걸치지 않아도 캐럿 헌크로 넘어가지 않는다 — 줄을 통째로 고르면 캐럿이
  //   다음 줄 머리에 놓이는데, 그 줄이 변경이면 고르지 않은 변경이 통째로 바뀐다.
  var LSide: TDiffSide;
  var LFirst: Integer;
  var LLast: Integer;
  if SelectionLines(LSide, LFirst, LLast) then
  begin
    var LFirstRow: Integer;
    var LLastRow: Integer;
    if CanApplyTo(ATarget) and SelectedRowSpan(LSide, LFirst, LLast, LFirstRow, LLastRow) then
    begin
      CopyRows(ATarget, LSide, LFirst, LLast, LFirstRow, LLastRow);
    end;

    Exit;
  end;

  // 주의: 요약 번호(FCurrent)가 아니라 캐럿으로 고른다 — 캐럿이 헌크 밖이면 번호는 화면 맨 위 헌크를 가리키는데,
  //   그것을 적용하면 사용자가 겨누지 않은 변경이 사라진다.
  var LIndex := CaretHunk;
  if LIndex >= 0 then
  begin
    CopyHunk(LIndex, ATarget);
  end;
end;

procedure TDiffViewer.CopyCurrentToLeft;
begin
  CopyCurrent(dsLeft);
end;

procedure TDiffViewer.CopyCurrentToRight;
begin
  CopyCurrent(dsRight);
end;

procedure TDiffViewer.CopyHunk(const AIndex: Integer; const ATarget: TDiffSide);
begin
  if not CanApplyTo(ATarget) then
  begin
    Exit;
  end;

  FlushPendingRediff;
  if (AIndex < 0) or (AIndex > High(FHunks)) then
  begin
    Exit;
  end;

  var LHunk := FHunks[AIndex];
  var LSource := OtherSide(ATarget);
  // 주의: 정규화 전 원문 — 공백 무시여도 원래 줄을 넣는다(비교용 정규화 글을 넣으면 들여쓰기가 사라진다).
  var LSourceLines := FTexts[LSource].Lines;
  var LLines := Copy(LSourceLines, HunkStart(LHunk, LSource), HunkCount(LHunk, LSource));
  var LReachesEnd := (HunkStart(LHunk, LSource) + HunkCount(LHunk, LSource) = Length(LSourceLines))
    and (HunkStart(LHunk, ATarget) + HunkCount(LHunk, ATarget) = Length(FTexts[ATarget].Lines));
  ApplyLines(ATarget, HunkStart(LHunk, ATarget), HunkCount(LHunk, ATarget), LLines, LReachesEnd);
end;

procedure TDiffViewer.CopyHunkToClipboard(const AIndex: Integer; const ASide: TDiffSide);
begin
  FlushPendingRediff;
  // 줄이 없는 쪽(순수 추가·삭제)은 넣을 글이 없다 — 빈 글로 사용자의 클립보드를 지우지 않는다.
  if (AIndex < 0) or (AIndex > High(FHunks)) or (HunkCount(FHunks[AIndex], ASide) = 0) then
  begin
    Exit;
  end;

  Clipboard.AsText := HunkText(AIndex, ASide);
end;

procedure TDiffViewer.CopyHunkToLeft(const AIndex: Integer);
begin
  CopyHunk(AIndex, dsLeft);
end;

procedure TDiffViewer.CopyHunkToRight(const AIndex: Integer);
begin
  CopyHunk(AIndex, dsRight);
end;

// 고른 행만 받는 쪽에 적용한다. 첫 고른 행부터 마지막 고른 행까지를 바꿈 하나로 합친다 — 변경마다 따로 바꾸면 실행 취소가
//   여러 걸음이 되고, 호스트(OnApplyHunk)도 여러 번 불려 제 문서에 여러 걸음을 남긴다. 그 사이의 고르지 않은 행과 같은 줄은
//   받는 쪽 줄을 그대로 다시 넣는다.
procedure TDiffViewer.CopyRows(const ATarget, ASelSide: TDiffSide; const AFirst, ALast, AFirstRow,
  ALastRow: Integer);
begin
  var LSource := OtherSide(ATarget);
  // 주의: 정규화 전 원문 — 공백 무시여도 원래 줄을 넣는다(CopyHunk 와 같은 까닭).
  var LSourceLines := FTexts[LSource].Lines;
  var LTargetLines := FTexts[ATarget].Lines;

  // 받는 쪽 시작 줄 — 첫 고른 행 앞에 놓인 마지막 받는 쪽 줄의 다음. 첫 고른 행에 받는 쪽 줄이 없어도(끼워 넣기) 맞는다.
  var LStart := 0;
  for var I := AFirstRow - 1 downto 0 do
  begin
    var LLine := RowLine(FRows[I], ATarget);
    if LLine >= 0 then
    begin
      LStart := LLine + 1;
      Break;
    end;

  end;

  var LCount := 0;
  var LLines: TArray<string>;
  SetLength(LLines, ALastRow - AFirstRow + 1);
  var LLength := 0;
  for var I := AFirstRow to ALastRow do
  begin
    var LRow := FRows[I];
    var LTargetLine := RowLine(LRow, ATarget);
    if LTargetLine >= 0 then
    begin
      Inc(LCount);
    end;

    if RowSelected(LRow, ASelSide, AFirst, ALast) then
    begin
      // 수정 짝은 보내는 쪽 줄로 바뀌고, 보내는 쪽에만 있으면 끼워 넣어지며, 받는 쪽에만 있으면 아무것도 넣지 않아 지워진다.
      var LSourceLine := RowLine(LRow, LSource);
      if LSourceLine >= 0 then
      begin
        LLines[LLength] := LSourceLines[LSourceLine];
        Inc(LLength);
      end;

    end
    else
    if LTargetLine >= 0 then
    begin
      LLines[LLength] := LTargetLines[LTargetLine];
      Inc(LLength);
    end;

  end;

  SetLength(LLines, LLength);
  // 마지막 고른 행이 비교의 마지막 행이면 두 쪽 모두 글 끝에 닿았다 — 끝 줄바꿈은 CopyHunk 와 같이 보낸 쪽을 따른다.
  ApplyLines(ATarget, LStart, LCount, LLines, ALastRow = High(FRows));
end;

function TDiffViewer.CreateEditor(const AName: string): TTextEditor;
begin
  Result := TTextEditor.Create(Self);
  // 주의: AddControl 로 만들지 않는다 — TextEditor 는 csSetCaption 이라 Name 을 주면 본문이 이름으로 바뀐다.
  Result.ControlStyle := Result.ControlStyle - [csSetCaption];
  Result.Name := AName;
  // 주의: 읽기 전용·줄 바꿈·스크롤 옵션은 Parent 앞에서 건다 — 변경 알림이 부모가 있으면 막대를 다시 재는데,
  //   비교 화면 자신이 아직 부모 창이 없어 "has no parent window" 로 죽는다.
  Result.ReadOnly := True;
  // 주의: 편집기 자신의 테두리는 끈다 — 기본(bsSingle + Ctl3D)은 윈도우의 3D 들어간 테두리(WS_EX_CLIENTEDGE)라, 좌우가
  //   제각각 사각형을 둘러 연결 칸·개요 막대 옆에서 선이 겹치거나 끊겨 보였다. 영역은 배경색(bg ↔ bg.secondary)으로
  //   가르고, 머리 줄 아래 선 하나만 비교 화면이 둔다(BuildHeader). 창을 만들기 전에 정해야 다시 만들지 않는다.
  Result.Border.Style := bsNone;
  EnforceEditorOptions(Result);
  Result.Parent := Self;
  Result.OnCustomLineColors := DoLineColors;
  Result.OnCustomTokenAttribute := DoTokenAttribute;
  Result.OnScroll := DoEditorScroll;
end;

procedure TDiffViewer.DoConnectorContextPopup(ASender: TObject; AMousePos: TPoint; var AHandled: Boolean);
begin
  // 연결 칸은 초점을 받지 않아 메뉴 키로 오는 일(-1,-1)이 없다 — 마우스 자리만 본다.
  if (AMousePos.X < 0) and (AMousePos.Y < 0) then
  begin
    Exit;
  end;

  // 왼쪽 누름과 같은 까닭 — 편집 뒤 아직 다시 비교하지 않았으면 사용자가 본 띠는 낡은 그림이다.
  if FRediffTimer.Enabled then
  begin
    RediffNow;
    AHandled := True;
    Exit;
  end;

  var LIndex := HunkAtConnector(AMousePos.Y);
  if LIndex < 0 then
  begin
    Exit;
  end;

  AHandled := True;
  PopupHunkMenu(LIndex, FConnector.ClientToScreen(AMousePos));
end;

procedure TDiffViewer.DoConnectorLeave(ASender: TObject);
begin
  if (FHotHunk >= 0) or (FHotMove >= 0) then
  begin
    FHotHunk := -1;
    FHotMove := -1;
    FConnector.Invalidate;
  end;
end;

procedure TDiffViewer.DoConnectorMouseDown(ASender: TObject; AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  if AButton <> mbLeft then
  begin
    Exit;
  end;

  // 편집 뒤 아직 다시 비교하지 않았으면 사용자가 본 띠는 낡은 그림이다 — 재비교만 하고 이 누름은 끝낸다.
  //   새 배치에서 같은 좌표를 다시 재면 사용자가 겨눈 것과 다른 헌크를 되돌릴 수 있다.
  if FRediffTimer.Enabled then
  begin
    RediffNow;
    Exit;
  end;

  var LIndex := HunkAtConnector(AY);
  // 단추는 마우스가 올라간 띠에만 보이지만, 누르기 전에는 늘 그 띠 위로 지나오므로 자리로만 판정한다.
  var LPoint := Point(AX, AY);
  if (LIndex >= 0) and CopyButtonRect(LIndex, dsRight).Contains(LPoint) then
  begin
    CopyHunk(LIndex, dsRight);
    Exit;
  end;

  if (LIndex >= 0) and CopyButtonRect(LIndex, dsLeft).Contains(LPoint) then
  begin
    CopyHunk(LIndex, dsLeft);
    Exit;
  end;

  // 옮겨진 덩어리 표시는 적용 단추 다음 — 단추가 가장자리에 함께 놓여 겹칠 수 있다.
  var LMove := MoveAtConnector(AX, AY);
  if LMove >= 0 then
  begin
    // 누른 쪽 덩어리의 첫 줄에서 짝으로 간다.
    if AX >= FConnector.ClientWidth div 2 then
    begin
      GotoPartnerOf(dsRight, FMoves[LMove].RightStart);
    end
    else
    begin
      GotoPartnerOf(dsLeft, FMoves[LMove].LeftStart);
    end;

    Exit;
  end;

  if LIndex >= 0 then
  begin
    GotoHunk(LIndex);
  end;
end;

procedure TDiffViewer.DoConnectorMouseMove(ASender: TObject; AShift: TShiftState; AX, AY: Integer);
begin
  var LIndex := HunkAtConnector(AY);
  var LMove := MoveAtConnector(AX, AY);
  if (LIndex >= 0) or (LMove >= 0) then
  begin
    FConnector.Cursor := crHandPoint;
  end
  else
  begin
    FConnector.Cursor := crDefault;
  end;

  var LHint := '';
  var LPoint := Point(AX, AY);
  if (LIndex >= 0) and CopyButtonRect(LIndex, dsRight).Contains(LPoint) then
  begin
    LHint := HintText(SRes(@STextEditorDiffCopyToRight), SRes(@STextEditorDiffCopyToRightHint), 'Alt+→');
    LMove := -1;
  end
  else
  if (LIndex >= 0) and CopyButtonRect(LIndex, dsLeft).Contains(LPoint) then
  begin
    LHint := HintText(SRes(@STextEditorDiffCopyToLeft), SRes(@STextEditorDiffCopyToLeftHint), 'Alt+←');
    LMove := -1;
  end
  else
  if LMove >= 0 then
  begin
    LHint := HintText(SRes(@STextEditorDiffGotoMoved), SRes(@STextEditorDiffGotoMovedHint), 'Alt+F7');
  end;

  if LMove <> FHotMove then
  begin
    FHotMove := LMove;
    FConnector.Invalidate;
  end;

  if LHint <> FConnector.Hint then
  begin
    FConnector.Hint := LHint;
    FConnector.ShowHint := LHint <> '';
    // 떠 있는 툴팁은 칸 안에서 글이 바뀌어도 그대로다 — 단추를 벗어나면 닫고, 들어오면 새로 띄우게 한다.
    Application.CancelHint;
  end;

  if LIndex <> FHotHunk then
  begin
    FHotHunk := LIndex;
    FConnector.Invalidate;
  end;
end;

procedure TDiffViewer.DoConnectorPaint(ASender: TObject; AD2D: TD2DCanvas);
begin
  for var I := 0 to High(FHunks) do
  begin
    PaintBand(AD2D, FHunks[I], I + 1 = FCurrent, I = FHotHunk);
  end;

  PaintMoves(AD2D);

  // 적용 단추는 띠 위에 얹는다 — 띠를 다 그린 뒤에 그려야 이웃 띠가 덮지 않는다.
  var LRadius := Sc(COPY_BUTTON_RADIUS);
  var LIcon := Sc(COPY_ICON_SIZE);
  for var LTarget := Low(TDiffSide) to High(TDiffSide) do
  begin
    var LButton := CopyButtonRect(FHotHunk, LTarget);
    if LButton.IsEmpty then
    begin
      Continue;
    end;

    // 화살촉이 받는 쪽을 가리킨다.
    var LGlyph := 'chevron-right';
    if LTarget = dsLeft then
    begin
      LGlyph := 'chevron-left';
    end;

    AD2D.FillRoundRect(LButton, LRadius, Theme('bg'));
    AD2D.DrawRoundRectOutline(LButton, LRadius, Theme('border'), 1.0, Sc(1));
    SvgIcons.Draw(LGlyph, AD2D, LButton.Left + (LButton.Width - LIcon) div 2,
      LButton.Top + (LButton.Height - LIcon) div 2, LIcon, Theme('text'));
  end;
end;

procedure TDiffViewer.DoCurrentChange;
begin
  if Assigned(FOnCurrentChange) then
  begin
    FOnCurrentChange(Self);
  end;
end;

procedure TDiffViewer.DoEditorCaretChanged(const ASender: TObject; const AX, AY: Integer; const AOffset: Integer);
begin
  var LPrevious := FPrevRightCaretChanged;
  if ASender = FLeft then
  begin
    LPrevious := FPrevLeftCaretChanged;
  end;

  if Assigned(LPrevious) then
  begin
    LPrevious(ASender, AX, AY, AOffset);
  end;

  // 이동(GotoHunk) 중의 캐럿 알림은 이동이 끝에서 번호를 확정한다.
  if FNavigating or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  // 주의: AY 는 줄 번호 시작값(StartFrom)이 더해진 값이라 쓰지 않는다 — 캐럿 자리는 기준 줄을 셀 때 편집기에서 직접 읽는다.
  FCaretEditor := TTextEditor(ASender);
  RefreshCurrent;
  UpdateActiveMove;
end;

procedure TDiffViewer.DoEditorChange(ASender: TObject);
begin
  var LPrevious := FPrevRightChange;
  if ASender = FLeft then
  begin
    LPrevious := FPrevLeftChange;
  end;

  if Assigned(LPrevious) then
  begin
    LPrevious(ASender);
  end;

  // SetTexts 가 글을 싣는 중(FSyncing)이면 곧바로 비교가 뒤따른다 — 미룰 재비교가 없다.
  if FSyncing or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  // 고친 쪽을 적어 둔다 — 다시 비교가 그쪽 자리를 기준으로 좌우를 맞추고, 그 전의 접힘 알림을 그쪽만 미룬다.
  Include(FPendingSides, SideOf(ASender));
  // 입력이 멈출 때까지 미룬다 — 다시 걸어 타이머를 처음부터 센다.
  FRediffTimer.Enabled := False;
  FRediffTimer.Enabled := True;
end;

procedure TDiffViewer.DoEditorChangeScale(const ASender: TObject; const AMultiplier, ADivider: Integer;
  const AIsDpiChange: Boolean);
begin
  var LPrevious := FPrevRightChangeScale;
  if ASender = FLeft then
  begin
    LPrevious := FPrevLeftChangeScale;
  end;

  if Assigned(LPrevious) then
  begin
    LPrevious(ASender, AMultiplier, ADivider, AIsDpiChange);
  end;

  if FSyncing or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  var LFrom := TTextEditor(ASender);
  var LTo := FLeft;
  if LFrom = FLeft then
  begin
    LTo := FRight;
  end;

  // 주의: 줌과 DPI 변경이 같은 알림으로 온다 — Zoom 은 배율(ZoomPercentage)을 알림 <b>전에</b> 바꾸므로 좌우 배율이
  //   다를 때만 줌이다. DPI 변경은 VCL 이 두 편집기에 각자 내려 주므로 여기서 옮기면 두 번 스케일된다.
  if LFrom.ZoomPercentage = LTo.ZoomPercentage then
  begin
    Exit;
  end;

  FSyncing := True;
  try
    LTo.Zoom(LFrom.ZoomPercentage);
  finally
    FSyncing := False;
  end;

  // 보낸 쪽은 이 알림 뒤에야 글꼴·줄 높이를 다시 잰다 — 그 전에 맞추면 옛 줄 높이로 맞춘다. 줌이 끝난 뒤로 미룬다.
  FZoomSource := LFrom;
  if HandleAllocated then
  begin
    PostMessage(Handle, WM_SCDIFF_RESYNC, 0, 0);
  end;
end;

procedure TDiffViewer.DoEditorContextPopup(ASender: TObject; AMousePos: TPoint; var AHandled: Boolean);
begin
  var LPrevious := FPrevRightContextPopup;
  if ASender = FLeft then
  begin
    LPrevious := FPrevLeftContextPopup;
  end;

  if Assigned(LPrevious) then
  begin
    LPrevious(ASender, AMousePos, AHandled);
  end;

  if AHandled or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  // 주의: 호스트가 편집기에 PopupMenu 를 걸었으면 그 메뉴가 이긴다 — 처리하지 않고 두면 VCL 이 그것을 띄운다.
  //   변경 줄에서만 우리 메뉴로 바꾸면 같은 편집기에서 자리마다 다른 메뉴가 떠 호스트 명령이 사라진 것처럼 보인다.
  var LEditor := TTextEditor(ASender);
  if Assigned(LEditor.PopupMenu) then
  begin
    Exit;
  end;

  FlushPendingRediff;
  // (-1,-1) 은 메뉴 키·Shift+F10 — 캐럿 줄에서 연다.
  var LKeyboard := (AMousePos.X = -1) and (AMousePos.Y = -1);
  var LLine := LEditor.TextPosition.Line;
  if not LKeyboard then
  begin
    LLine := LEditor.PixelsToTextPosition(AMousePos.X, AMousePos.Y).Line;
  end;

  var LIndex := HunkAtLine(LEditor = FLeft, LLine);
  if LIndex < 0 then
  begin
    Exit;
  end;

  var LPoint := AMousePos;
  if LKeyboard then
  begin
    // 키보드로 열었으면 캐럿 줄 바로 아래 — 마우스 자리는 엉뚱한 곳일 수 있다.
    LPoint := Point(EditorTextLeft(LEditor),
      EditorTextTop(LEditor) + TextTopY(LEditor, LLine) - LEditor.ScrollY + LEditor.LineHeight);
  end;

  AHandled := True;
  PopupHunkMenu(LIndex, LEditor.ClientToScreen(LPoint));
end;

procedure TDiffViewer.DoEditorFoldChanged(ASender: TObject);
begin
  var LPrevious := FPrevRightFoldChanged;
  if ASender = FLeft then
  begin
    LPrevious := FPrevLeftFoldChanged;
  end;

  if Assigned(LPrevious) then
  begin
    LPrevious(ASender);
  end;

  // 비교 화면 자신이 접고 펴는 중(FSyncing)이면 이미 좌우를 함께 다루고 있다.
  if FSyncing or not FHideUnchanged or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  // 주의: 편집 중의 접힘 알림은 사용자가 누른 것이 아니다 — 편집기가 글을 고친 뒤(EndUpdate) 접힘을 옛 줄 번호로
  //   되살리며 낸다. 줄이 밀린 쪽을 기준으로 다른 쪽을 맞추면 엉뚱한 구간이 접히고 펴진다. 재비교가 좌우
  //   접기를 새로 걸므로 그때까지 둔다.
  var LSide := SideOf(ASender);
  if IsEditPending(LSide) then
  begin
    // 알림을 삼킨 만큼 재비교는 반드시 뒤따라야 한다 — 호스트가 Lines.Text 를 직접 바꿔 OnChange 가 안 났으면
    //   타이머가 서 있지 않아, 그대로 두면 좌우 접기 동기가 영영 꺼진다.
    Include(FPendingSides, LSide);
    if not FRediffTimer.Enabled then
    begin
      FRediffTimer.Enabled := True;
    end;

    Exit;
  end;

  var LEditor := TTextEditor(ASender);
  // 하이라이터·호스트 fold 는 짝이 없어 한쪽만 접히면 높이가 어긋난다 — 접힌 것은 곧바로 되편다.
  FSyncing := True;
  try
    ExpandForeignFolds(LEditor);
  finally
    FSyncing := False;
  end;

  MirrorFolds(LEditor);
end;

procedure TDiffViewer.DoEditorMouseUp(ASender: TObject; AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  var LPrevious := FPrevRightMouseUp;
  if ASender = FLeft then
  begin
    LPrevious := FPrevLeftMouseUp;
  end;

  if Assigned(LPrevious) then
  begin
    LPrevious(ASender, AButton, AShift, AX, AY);
  end;

  if not FHideUnchanged or (AButton <> mbLeft) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  // 주의: 글자 영역에서 뗀 것만 본다 — 거터 접기 칸을 눌러 방금 접은 구간은 캐럿이 그 머리 줄에 있으면 여기서 도로 펴진다.
  var LEditor := TTextEditor(ASender);
  if (AX < EditorTextLeft(LEditor)) or LEditor.SelectionAvailable then
  begin
    Exit;
  end;

  // 접힌 머리 줄(「⋯ 변경 없는 줄 N개」)을 누르면 캐럿이 그 줄에 온다 — 편집기의 접힘 글자 클릭 판정은
  //   D2D 그리기에서 채워지지 않아(CollapseMarkRect) 여기서 받는다.
  //   주의: 메뉴는 미뤄 띄운다 — 마우스 떼기 처리 한가운데서 모달 메뉴를 돌리면 편집기의 마우스 처리가 그 뒤에 이어진다.
  var LLine := LEditor.TextPosition.Line;
  if UnchangedExpandModes(SideOf(LEditor), LLine) <> [] then
  begin
    RequestUnchangedMenu(SideOf(LEditor), LLine, False);
  end;
end;

procedure TDiffViewer.DoEditorKeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  var LPrevious := FPrevRightKeyDown;
  if ASender = FLeft then
  begin
    LPrevious := FPrevLeftKeyDown;
  end;

  if Assigned(LPrevious) then
  begin
    LPrevious(ASender, AKey, AShift);
  end;

  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  // 초점은 늘 자식 편집기에 있어 비교 화면의 KeyDown 으로는 오지 않는다 — 편집기 쪽에서 잡는다.
  if (AKey = VK_F7) and (AShift * [ssShift, ssCtrl, ssAlt] = [ssAlt]) then
  begin
    // Alt+F7 = 옮겨진 덩어리의 짝으로(F7 이동 묶음 곁). 편집기 키맵·LumiMD 단축키 어디에도 묶이지 않았다.
    //   덩어리 밖이면 키를 그대로 흘려보낸다.
    if GotoMovedPartner then
    begin
      AKey := 0;
    end;

  end
  else
  if AKey = VK_F7 then
  begin
    if ssShift in AShift then
    begin
      PrevChange;
    end
    else
    begin
      NextChange;
    end;

    AKey := 0;
  end
  else
  if ((AKey = VK_RIGHT) or (AKey = VK_LEFT)) and (AShift * [ssShift, ssCtrl, ssAlt] = [ssAlt]) then
  begin
    // Alt+→/← = 오른쪽/왼쪽에 적용(WinMerge 관례). 주의: 편집기 기본 키맵에도 Alt+←/→(SelectionLeft/Right — Shift+←/→ 와
    //   같은 선택 확장)가 있어, 그쪽에 적용할 수 있을 때만 가로챈다 — 기본(양쪽 읽기 전용)에서는 편집기 동작이 그대로다.
    //   주의: Ctrl+Alt(=AltGr)는 접기 키(FoldingCollapseLine)라 거르지 않게 수정 키를 정확히 Alt 하나로 본다.
    var LTarget := dsRight;
    if AKey = VK_LEFT then
    begin
      LTarget := dsLeft;
    end;

    if CanApplyTo(LTarget) then
    begin
      CopyCurrent(LTarget);
      AKey := 0;
    end;

  end
  else
  if (AKey = VK_RETURN) and (AShift * [ssShift, ssCtrl, ssAlt] = []) and FHideUnchanged then
  begin
    // 접힌 줄에서 Enter = 펼치기 메뉴(마우스로 누른 것과 같다). 접힌 줄은 글이 아니라 접힘 글자라 줄을 나눌 자리가 없다.
    var LSide := SideOf(ASender);
    var LLine := TTextEditor(ASender).TextPosition.Line;
    if UnchangedExpandModes(LSide, LLine) <> [] then
    begin
      RequestUnchangedMenu(LSide, LLine, True);
      AKey := 0;
    end;

  end;
end;

procedure TDiffViewer.DoEditorScroll(const ASender: TObject; const AScrollBar: TScrollBarKind);
begin
  if FSyncing or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  var LFrom := TTextEditor(ASender);
  var LTo := FLeft;
  if LFrom = FLeft then
  begin
    LTo := FRight;
  end;

  FSyncing := True;
  try
    // 주의: 움직인 축만 옮긴다 — 세로 스크롤에서 가로까지 복사하면, 긴 줄이 한쪽에만 있을 때 짧은 쪽의 작은
    //   가로 값이 넘어가 긴 쪽의 가로 위치가 튄다.
    if AScrollBar = sbVertical then
    begin
      // 좌우 ContentHeight 가 같으므로 픽셀 그대로 옮기면 맞다.
      LTo.ScrollY := LFrom.ScrollY;
    end
    else
    begin
      SetHorizontalClamped(LTo, LFrom.HorizontalScrollPosition);
    end;

  finally
    FSyncing := False;
  end;

  FOverview.Invalidate;
  FConnector.Invalidate;
  // 캐럿이 화면 밖으로 밀려나면 기준 줄이 화면 맨 위로 바뀐다.
  if (AScrollBar = sbVertical) and not FNavigating then
  begin
    RefreshCurrent;
    UpdateActiveMove;
  end;
end;

// 편집기가 줄을 다시 나눠 줄별 행 수가 바뀌었다(폭·줌·편집·접기) — 칸을 다시 센다. 편집기가 메시지 루프로 미뤄
//   부르므로 여기서 편집기를 고쳐도 재진입하지 않는다.
procedure TDiffViewer.DoEditorWrapChanged(ASender: TObject);
begin
  var LPrevious := FPrevRightWrapChanged;
  if ASender = FLeft then
  begin
    LPrevious := FPrevLeftWrapChanged;
  end;

  if Assigned(LPrevious) then
  begin
    LPrevious(ASender);
  end;

  // 끌 때 한 번 오는 알림은 SetWordWrap 이 이미 줄 수로 맞춰 두었다.
  if FSyncing or not FWordWrap or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  // 다시 비교를 기다리는 편집이 있으면 헌크가 옛 줄 번호다 — 재비교(RediffNow)가 새 행 수로 칸을 다시 건다.
  if IsEditPending(dsLeft) or IsEditPending(dsRight) then
  begin
    Exit;
  end;

  // 주의: 같은 칸이면 다시 걸지 않는다(AOnlyIfChanged). 칸을 걸면 ContentHeight 가 바뀌어 세로 막대가 생기거나
  //   사라지고, 그러면 폭이 바뀌어 다시 나누고 이 알림이 또 온다 — 칸이 같아지는 순간 고리가 끊긴다.
  ApplyZones(FCaretEditor, True);
  FOverview.Invalidate;
  RefreshCurrent;
end;

procedure TDiffViewer.DoHideUnchangedToggled(AChecked: Boolean);
begin
  HideUnchanged := AChecked;
end;

procedure TDiffViewer.DoHunkMenu(const AIndex: Integer; const AMenu: TPopupMenu);
begin
  if Assigned(FOnHunkMenu) then
  begin
    FOnHunkMenu(Self, AIndex, AMenu);
  end;
end;

procedure TDiffViewer.DoLineColors(const ASender: TObject; const ALine: Integer; var AUseColors: Boolean;
  var AForeground: TColor; var ABackground: TColor);
begin
  if (ASender <> FLeft) and (ASender <> FRight) then
  begin
    Exit;
  end;

  var LColor := LineBackground(SideOf(ASender), ALine);
  if LColor <> clNone then
  begin
    AUseColors := True;
    ABackground := LColor;
  end;
end;

procedure TDiffViewer.DoModifiedChange;
begin
  if Assigned(FOnModifiedChange) then
  begin
    FOnModifiedChange(Self);
  end;
end;

procedure TDiffViewer.DoOriginalChange;
begin
  if Assigned(FOnOriginalChange) then
  begin
    FOnOriginalChange(Self);
  end;
end;

procedure TDiffViewer.DoOverviewMouseDown(ASender: TObject; AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  if AButton = mbLeft then
  begin
    // 스크롤 막대처럼 — 사각형 안을 잡으면 잡은 자리를 지키고, 밖을 누르면 그 자리가 사각형 가운데로 온다.
    var LViewport := OverviewViewport;
    if (AY >= LViewport.Top) and (AY < LViewport.Bottom) then
    begin
      FOverviewGrab := AY - LViewport.Top;
    end
    else
    begin
      FOverviewGrab := LViewport.Height div 2;
    end;

    ScrollOverviewTo(AY);
  end;
end;

procedure TDiffViewer.DoOverviewMouseMove(ASender: TObject; AShift: TShiftState; AX, AY: Integer);
begin
  if ssLeft in AShift then
  begin
    ScrollOverviewTo(AY);
  end;
end;

procedure TDiffViewer.DoOverviewPaint(ASender: TObject; AD2D: TD2DCanvas);
begin
  AD2D.FillRect(FOverview.ClientRect, Theme('bg.secondary'));

  // 콘텐츠 px 비율 — 보이는 영역 사각형(OverviewViewport)과 같은 셈이라 빗금 칸·접힌 구간이 있어도 서로 맞는다.
  //   윗변은 글줄이 있는 쪽에서 잰다 — 빈 쪽은 그 자리에 빗금 칸이 붙어 있어 줄 윗변이 칸 아래로 밀린다.
  var LTotal := FRight.ContentHeight;
  var LHeight := FOverview.ClientHeight;
  var LWidth := FOverview.ClientWidth;
  for var LHunk in FHunks do
  begin
    if LTotal <= 0 then
    begin
      Break;
    end;

    var LTopY := TextTopY(FRight, LHunk.RightStart);
    if LHunk.LeftCount > 0 then
    begin
      LTopY := TextTopY(FLeft, LHunk.LeftStart);
    end;

    var LTop := MulDiv(LTopY, LHeight, LTotal);
    // 줄 바꿈이면 좌우 행 수가 달라 줄 수로 잴 수 없다 — 쪽마다 글줄 높이를 재어 긴 쪽을 쓴다.
    var LSpan := Max(LHunk.LeftCount, LHunk.RightCount) * FRight.LineHeight;
    if FWordWrap then
    begin
      LSpan := Max(LinesHeight(FLeft, LHunk.LeftStart, LHunk.LeftCount),
        LinesHeight(FRight, LHunk.RightStart, LHunk.RightCount));
    end;

    var LBottom := MulDiv(LTopY + LSpan, LHeight, LTotal);
    if LBottom - LTop < Sc(2) then
    begin
      LBottom := LTop + Sc(2);
    end;

    var LColor := Theme('diff.changed');
    if LHunk.LeftCount = 0 then
    begin
      LColor := Theme('diff.added.line');
    end
    else
    if LHunk.RightCount = 0 then
    begin
      LColor := Theme('diff.removed.line');
    end;

    AD2D.FillRect(TRect.Create(Sc(2), LTop, LWidth - Sc(2), LBottom), LColor);
  end;

  var LViewport := OverviewViewport;
  if not LViewport.IsEmpty then
  begin
    AD2D.FillRect(LViewport, Theme('text'), VIEWPORT_ALPHA);
  end;
end;

procedure TDiffViewer.DoRediffTimer(ASender: TObject);
begin
  RediffNow;
end;

procedure TDiffViewer.DoSplitterMoved(ASender: TObject);
begin
  FSplitMoved := True;
  LayoutTitles;
  // 좌우 폭이 바뀌어 넘치는 쪽이 달라질 수 있다(Resize 와 같다).
  ResyncScroll;
  FConnector.Invalidate;
end;

procedure TDiffViewer.DoTokenAttribute(const ASender: TObject; const AText: string; const ALine: Integer;
  const AChar: Integer; var AForegroundColor: TColor; var ABackgroundColor: TColor; var AStyles: TFontStyles;
  var AUnderline: TTextEditorUnderline; var AUnderlineColor: TColor);
begin
  var LLeftSide := ASender = FLeft;
  var LRanges: TDiffCharRanges := nil;
  if LLeftSide then
  begin
    if (ALine >= 0) and (ALine < Length(FLeftRanges)) then
    begin
      LRanges := FLeftRanges[ALine];
    end;

  end
  else
  begin
    if (ALine >= 0) and (ALine < Length(FRightRanges)) then
    begin
      LRanges := FRightRanges[ALine];
    end;

  end;

  // AChar 는 하이라이터의 0기반 TokenPosition — 구간의 StartCol 도 0기반이다.
  var LEnd := AChar + Length(AText);
  for var LRange in LRanges do
  begin
    if (AChar < LRange.StartCol + LRange.Len) and (LEnd > LRange.StartCol) then
    begin
      if LLeftSide then
      begin
        ABackgroundColor := Vcl.Color.BlendColor(Theme('bg'), Theme('diff.removed.text'), TEXT_TINT);
      end
      else
      begin
        ABackgroundColor := Vcl.Color.BlendColor(Theme('bg'), Theme('diff.added.text'), TEXT_TINT);
      end;

      Break;
    end;

  end;
end;

function TDiffViewer.EditorOf(const ASide: TDiffSide): TTextEditor;
begin
  Result := FRight;
  if ASide = dsLeft then
  begin
    Result := FLeft;
  end;
end;

procedure TDiffViewer.EnforceEditorOptions(const AEditor: TTextEditor);
begin
  // 주의: 줄 바꿈은 비교 화면의 WordWrap 하나로 좌우 같게 — 한쪽만 켜지면 행 맞춤의 전제(같은 규칙으로 센 행)가 깨진다.
  //   두 편집기의 최대 스크롤이 같아야 픽셀 1:1 동기가 바닥까지 맞으므로 문서 끝 여백을 끈다. 막대는 오버레이(soAutoHide)가 아니라 자리를 예약한다 — 덮으면 끝 줄·긴 줄 끝 글자가
  //   막대 밑에 깔린다. 주의: 예약하면 긴 줄이 있는 쪽만 가로 막대만큼 글 영역이 낮아져 끝에서 한쪽이 끌려 올라가므로,
  //   가로 막대 예약은 SyncScrollBarReserve 가 좌우 같게 맞춘다(한쪽이라도 넘치면 양쪽 다).
  //   값이 같으면 옵션 세터가 알림을 내지 않으므로 여러 번 불러도 비용이 없다.
  AEditor.WordWrap.Active := FWordWrap;
  AEditor.Scroll.Options := AEditor.Scroll.Options - [soPastEndOfFileMarker, soAutoHide];
  // 접기 칸은 변경 없는 구간 접기가 켜 있을 때만 — 하이라이터 fold 를 한쪽에서만 접으면 좌우 높이가 어긋난다.
  AEditor.CodeFolding.Visible := FHideUnchanged;
end;

procedure TDiffViewer.ExpandFoldAround(const AHunk: TDiffHunk);
begin
  if not FHideUnchanged then
  begin
    Exit;
  end;

  // 접는 구간은 같은 줄뿐이라 보통은 헌크를 덮지 않는다 — 덮는 fold 가 있으면(재비교 직후 등) 좌우를 함께 편다.
  var LLeft := CustomFolds(FLeft);
  var LRight := CustomFolds(FRight);
  var LExpanded := False;
  FSyncing := True;
  LockPaint;
  try
    for var I := 0 to Min(High(LLeft), High(LRight)) do
    begin
      if not FoldCovers(LLeft[I], AHunk.LeftStart, AHunk.LeftCount)
        and not FoldCovers(LRight[I], AHunk.RightStart, AHunk.RightCount) then
      begin
        Continue;
      end;

      if LLeft[I].Collapsed then
      begin
        SetFoldCollapsed(FLeft, LLeft[I], False);
        LExpanded := True;
      end;

      if LRight[I].Collapsed then
      begin
        SetFoldCollapsed(FRight, LRight[I], False);
        LExpanded := True;
      end;

    end;

  finally
    UnlockPaint;
    FSyncing := False;
  end;

  if LExpanded then
  begin
    ResyncScroll;
  end;
end;

// ARanges(AKeySide 쪽 1 기반 [From, To] = X, Y)와 겹치는 새 fold 를 좌우 함께 편다. 좌우 fold 는 같은 순번끼리 짝이다.
procedure TDiffViewer.ExpandFoldsWithin(const ARanges: TArray<TPoint>; const AKeySide: TDiffSide);
begin
  if Length(ARanges) = 0 then
  begin
    Exit;
  end;

  var LKeyEditor := EditorOf(AKeySide);
  var LOtherEditor := EditorOf(OtherSide(AKeySide));
  var LKey := CustomFolds(LKeyEditor);
  var LOther := CustomFolds(LOtherEditor);
  var LExpanded := False;
  FSyncing := True;
  LockPaint;
  try
    for var I := 0 to Min(High(LKey), High(LOther)) do
    begin
      if not LKey[I].Collapsed then
      begin
        Continue;
      end;

      for var LRange in ARanges do
      begin
        if (LKey[I].FromLine <= LRange.Y) and (LKey[I].ToLine >= LRange.X) then
        begin
          SetFoldCollapsed(LKeyEditor, LKey[I], False);
          if LOther[I].Collapsed then
          begin
            SetFoldCollapsed(LOtherEditor, LOther[I], False);
          end;

          LExpanded := True;
          Break;
        end;

      end;

    end;

  finally
    UnlockPaint;
    FSyncing := False;
  end;

  if LExpanded then
  begin
    // 열쇠는 고치지 않은 쪽이다 — 고친 쪽이 보던 자리를 기준으로 맞춘다.
    ResyncScroll(LOtherEditor);
  end;
end;

// 호출자가 FSyncing 을 세운다 — 여기서 부르는 ExpandAll 도 OnFoldChanged 를 낸다.
procedure TDiffViewer.ExpandForeignFolds(const AEditor: TTextEditor);
begin
  var LForeign := TList<TTextEditorCodeFoldingRange>.Create;
  try
    for var I := 0 to AEditor.AllCodeFoldingRanges.AllCount - 1 do
    begin
      var LRange := AEditor.AllCodeFoldingRanges[I];
      if Assigned(LRange) and LRange.Collapsed and not IsUnchangedFold(LRange) then
      begin
        LForeign.Add(LRange);
      end;

    end;

    for var LRange in LForeign do
    begin
      SetFoldCollapsed(AEditor, LRange, False);
    end;

  finally
    LForeign.Free;
  end;
end;

function TDiffViewer.ExpandUnchanged(const ASide: TDiffSide; const ALine: Integer;
  const AMode: TDiffExpandMode): Boolean;
begin
  // 편집 뒤 아직 비교하지 않았으면 접기가 낡았다 — 다시 건 접기에서 줄을 찾는다.
  FlushPendingRediff;
  if not (AMode in UnchangedExpandModes(ASide, ALine)) then
  begin
    Exit(False);
  end;

  var LIndex := UnchangedFoldIndex(ASide, ALine);
  var LEditor := EditorOf(ASide);
  var LFolds := CustomFolds(LEditor);
  var LOtherFolds := CustomFolds(EditorOf(OtherSide(ASide)));
  if LIndex > High(LOtherFolds) then
  begin
    Exit(False);
  end;

  var LFold := LFolds[LIndex];
  if (AMode = demAll) or (LFold.ToLine - LFold.FromLine + 1 - DIFF_EXPAND_STEP < 2) then
  begin
    FSyncing := True;
    try
      SetFoldCollapsed(LEditor, LFold, False);
    finally
      FSyncing := False;
    end;

    MirrorFolds(LEditor);
    Exit(True);
  end;

  // 좌우 fold 는 같은 순번끼리 같은 줄 구간이다 — 같은 줄 수를 양쪽에 적어 다시 접을 때 대칭으로 뺀다.
  for var LSide := Low(TDiffSide) to High(TDiffSide) do
  begin
    var LSideFold := LOtherFolds[LIndex];
    if LSide = ASide then
    begin
      LSideFold := LFold;
    end;

    var LFrom := LSideFold.FromLine - 1;
    var LTo := LSideFold.ToLine - 1;
    if AMode = demAbove then
    begin
      FRevealed[LSide] := AddLineRange(FRevealed[LSide], LFrom, LFrom + DIFF_EXPAND_STEP - 1);
    end
    else
    begin
      FRevealed[LSide] := AddLineRange(FRevealed[LSide], LTo - DIFF_EXPAND_STEP + 1, LTo);
    end;

  end;

  Refold(LEditor);
  Result := True;
end;

procedure TDiffViewer.FinishApply(const ATarget: TDiffSide);
begin
  // 묶음 안의 편집은 강조 상태를 다시 훑지 않는다(편집기 EndUpdate 가 묶음 안에서는 건너뛴다).
  var LEditor := EditorOf(ATarget);
  if LEditor.Highlighter.Loaded then
  begin
    LEditor.RescanHighlighterRanges;
  end;

  // 받은 쪽이 고친 쪽이다 — 다시 비교가 그쪽 자리를 기준으로 맞춘다.
  FPendingSides := [ATarget];
  RediffNow;
end;

// 헌크를 읽는 동작(이동·되돌리기·연결 칸 클릭·설정 바꾸기) 앞에서 — 편집 뒤 아직 비교하지 않은 헌크는 줄 자리가 낡았다.
procedure TDiffViewer.FlushPendingRediff;
begin
  if FRediffTimer.Enabled then
  begin
    RediffNow;
  end;
end;

function TDiffViewer.FocusedEditor: TTextEditor;
begin
  Result := nil;
  if FLeft.Focused then
  begin
    Result := FLeft;
  end
  else
  if FRight.Focused then
  begin
    Result := FRight;
  end;
end;

function TDiffViewer.GetChangeCount: Integer;
begin
  Result := Length(FHunks);
end;

function TDiffViewer.GetLeftTitle: string;
begin
  Result := FTitleLeft.Caption;
end;

function TDiffViewer.GetModifiedText: string;
begin
  Result := SideText(dsRight);
end;

function TDiffViewer.GetOriginalText: string;
begin
  Result := SideText(dsLeft);
end;

function TDiffViewer.GetRightTitle: string;
begin
  Result := FTitleRight.Caption;
end;

function TDiffViewer.GetSummaryText: string;
begin
  if Length(FHunks) = 0 then
  begin
    Exit(SRes(@STextEditorDiffNoDifference));
  end;

  var LPos: string := '–';
  if FCurrent > 0 then
  begin
    LPos := FCurrent.ToString;
  end;

  Result := SRes(@STextEditorDiffSummary, [LPos, Length(FHunks), FAddedLines, FRemovedLines]);
  // 헌크는 그대로 세고 옮김은 덧붙이기만 한다 — 번호·F7·적용의 뜻이 옮김 감지와 상관없이 같게.
  if Length(FMoves) > 0 then
  begin
    Result := SRes(@STextEditorDiffSummaryMoved, [Result, Length(FMoves)]);
  end;
end;

procedure TDiffViewer.GotoHunk(const AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > High(FHunks)) then
  begin
    Exit;
  end;

  var LHunk := FHunks[AIndex];
  ExpandFoldAround(LHunk);
  var LEditor := FRight;
  var LLine := LHunk.RightStart;
  if LHunk.RightCount = 0 then
  begin
    // 순수 삭제는 오른쪽에 글줄이 없다 — 왼쪽 줄로 자리를 잡는다.
    LEditor := FLeft;
    LLine := LHunk.LeftStart;
  end;

  // 주의: 두 캐럿을 다 옮긴다 — 한쪽만 옮기면 초점이 다른 쪽에 있을 때 기준 줄이 옛 캐럿에 남아 F7 이 같은 헌크에
  //   머문다. 빈 쪽(순수 추가·삭제)은 빗금 칸 바로 아래 줄에 둔다. 이 동안의 캐럿·스크롤 알림이 옛 기준으로
  //   현재 번호를 덮지 않게 FNavigating 으로 막고, 끝에서 한 번 확정한다.
  FNavigating := True;
  try
    FCaretEditor := LEditor;
    FLeft.TextPosition := GetPosition(1, EnsureRange(LHunk.LeftStart, 0, Max(FLeft.Lines.Count - 1, 0)));
    FRight.TextPosition := GetPosition(1, EnsureRange(LHunk.RightStart, 0, Max(FRight.Lines.Count - 1, 0)));
    // 옛 선택을 거둔다 — 캐럿 이동은 선택을 지우지 않아, 남겨 두면 Alt+→ 가 이동한 변경이 아니라 옛 선택의 줄만 적용한다.
    FLeft.SelectionStartPosition := FLeft.TextPosition;
    FRight.SelectionStartPosition := FRight.TextPosition;
    // 캐럿 이동이 스크롤을 먼저 옮겼어도, 헌크 첫 줄을 화면 위 1/3 자리에 다시 세운다.
    LEditor.ScrollY := Max(TextTopY(LEditor, LLine) - LEditor.ClientHeight div 3, 0);
  finally
    FNavigating := False;
  end;

  // 캐럿이 이 자리에 있는 동안은 이 헌크가 기준이다(NavigatedHunk) — 빈 쪽 캐럿은 헌크 「안」이 아니라서
  //   줄 번호만으로는 이 헌크를 되찾을 수 없다.
  FNavIndex := AIndex;
  FNavEditor := LEditor;
  FNavLeftPos := FLeft.TextPosition;
  FNavRightPos := FRight.TextPosition;
  FCurrent := AIndex + 1;
  UpdateSummary;
  FOverview.Invalidate;
  FConnector.Invalidate;
  DoCurrentChange;
end;

function TDiffViewer.GotoMovedPartner: Boolean;
begin
  FlushPendingRediff;
  var LEditor: TTextEditor;
  var LLine: Integer;
  if (Length(FMoves) = 0) or not ReferenceLine(LEditor, LLine) then
  begin
    Exit(False);
  end;

  Result := GotoPartnerOf(SideOf(LEditor), LLine);
end;

// ASide 의 ALine 이 든 옮겨진 덩어리의 짝 쪽 같은 순번 줄로 캐럿을 옮긴다.
function TDiffViewer.GotoPartnerOf(const ASide: TDiffSide; const ALine: Integer): Boolean;
begin
  var LIndex := MoveAt(ASide, ALine);
  if LIndex < 0 then
  begin
    Exit(False);
  end;

  var LMove := FMoves[LIndex];
  var LTargetSide := OtherSide(ASide);
  var LTargetLine := LMove.LeftStart + (ALine - LMove.RightStart);
  if ASide = dsLeft then
  begin
    LTargetLine := LMove.RightStart + (ALine - LMove.LeftStart);
  end;

  var LTarget := EditorOf(LTargetSide);
  var LFocused := FocusedEditor;
  var LHadFocus: Boolean := Assigned(LFocused);
  // 캐럿 알림이 옛 기준으로 현재 번호를 덮지 않게 막고 끝에서 한 번 센다(GotoHunk 와 같다).
  FNavigating := True;
  try
    FCaretEditor := LTarget;
    LTarget.TextPosition := GetPosition(1, LTargetLine);
    // 옛 선택을 거둔다 — 남겨 두면 Alt+→ 가 짝이 아니라 옛 선택을 적용한다.
    LTarget.SelectionStartPosition := LTarget.TextPosition;
    LTarget.ScrollY := Max(TextTopY(LTarget, LTargetLine) - LTarget.ClientHeight div 3, 0);
  finally
    FNavigating := False;
  end;

  // 초점이 그대로 옛 쪽에 남으면 기준 줄이 옛 캐럿으로 돌아가 같은 키를 다시 눌러도 제자리다.
  if LHadFocus and LTarget.CanFocus then
  begin
    LTarget.SetFocus;
  end;

  FNavIndex := -1;
  RefreshCurrent;
  UpdateActiveMove;
  FOverview.Invalidate;
  FConnector.Invalidate;
  Result := True;
end;

function TDiffViewer.HalfLeftWidth(const AClientWidth: Integer): Integer;
begin
  Result := Max((AClientWidth - FOverview.Width - FConnector.Width - FSplitter.Width) div 2, 0);
end;

procedure TDiffViewer.HookEditorEvents;
begin
  // 주의: 호스트가 OnSetupEditor 에서 제 핸들러를 걸었으면 덮지 않고 보관해 먼저 부른다(체인).
  //   이미 우리 것이 걸려 있으면 그대로 둔다 — 다시 보관하면 자기 자신을 부르는 고리가 된다.
  var LLeftKey := FLeft.OnKeyDown;
  if not IsOwnKeyDown(LLeftKey) then
  begin
    FPrevLeftKeyDown := LLeftKey;
    FLeft.OnKeyDown := DoEditorKeyDown;
  end;

  var LRightKey := FRight.OnKeyDown;
  if not IsOwnKeyDown(LRightKey) then
  begin
    FPrevRightKeyDown := LRightKey;
    FRight.OnKeyDown := DoEditorKeyDown;
  end;

  var LLeftCaret := FLeft.OnCaretChanged;
  if not IsOwnCaretChanged(LLeftCaret) then
  begin
    FPrevLeftCaretChanged := LLeftCaret;
    FLeft.OnCaretChanged := DoEditorCaretChanged;
  end;

  var LRightCaret := FRight.OnCaretChanged;
  if not IsOwnCaretChanged(LRightCaret) then
  begin
    FPrevRightCaretChanged := LRightCaret;
    FRight.OnCaretChanged := DoEditorCaretChanged;
  end;

  var LLeftFold := FLeft.OnFoldChanged;
  if not IsOwnFoldChanged(LLeftFold) then
  begin
    FPrevLeftFoldChanged := LLeftFold;
    FLeft.OnFoldChanged := DoEditorFoldChanged;
  end;

  var LRightFold := FRight.OnFoldChanged;
  if not IsOwnFoldChanged(LRightFold) then
  begin
    FPrevRightFoldChanged := LRightFold;
    FRight.OnFoldChanged := DoEditorFoldChanged;
  end;

  // 왼쪽도 건다 — 원본을 고칠 수 있게 하면(OriginalReadOnly) 같은 규칙으로 다시 비교한다. 읽기 전용이면
  //   글을 싣는 SetTexts(FSyncing) 말고는 OnChange 가 나지 않아 아무 일도 하지 않는다.
  var LLeftChange := FLeft.OnChange;
  if not IsOwnChange(LLeftChange) then
  begin
    FPrevLeftChange := LLeftChange;
    FLeft.OnChange := DoEditorChange;
  end;

  var LRightChange := FRight.OnChange;
  if not IsOwnChange(LRightChange) then
  begin
    FPrevRightChange := LRightChange;
    FRight.OnChange := DoEditorChange;
  end;

  var LLeftMouseUp := FLeft.OnMouseUp;
  if not IsOwnMouseUp(LLeftMouseUp) then
  begin
    FPrevLeftMouseUp := LLeftMouseUp;
    FLeft.OnMouseUp := DoEditorMouseUp;
  end;

  var LRightMouseUp := FRight.OnMouseUp;
  if not IsOwnMouseUp(LRightMouseUp) then
  begin
    FPrevRightMouseUp := LRightMouseUp;
    FRight.OnMouseUp := DoEditorMouseUp;
  end;

  var LLeftScale := FLeft.OnChangeScale;
  if not IsOwnChangeScale(LLeftScale) then
  begin
    FPrevLeftChangeScale := LLeftScale;
    FLeft.OnChangeScale := DoEditorChangeScale;
  end;

  var LRightScale := FRight.OnChangeScale;
  if not IsOwnChangeScale(LRightScale) then
  begin
    FPrevRightChangeScale := LRightScale;
    FRight.OnChangeScale := DoEditorChangeScale;
  end;

  // 변경 줄 위 오른쪽 클릭·메뉴 키 = 변경 구간 메뉴. 호스트가 PopupMenu 를 걸었거나 제 핸들러가 처리했으면 물러난다.
  var LLeftPopup := FLeft.OnContextPopup;
  if not IsOwnContextPopup(LLeftPopup) then
  begin
    FPrevLeftContextPopup := LLeftPopup;
    FLeft.OnContextPopup := DoEditorContextPopup;
  end;

  var LRightPopup := FRight.OnContextPopup;
  if not IsOwnContextPopup(LRightPopup) then
  begin
    FPrevRightContextPopup := LRightPopup;
    FRight.OnContextPopup := DoEditorContextPopup;
  end;

  // 줄 바꿈 행 수가 바뀌면 칸을 다시 센다(WordWrap).
  var LLeftWrap := FLeft.OnWrapChanged;
  if not IsOwnWrapChanged(LLeftWrap) then
  begin
    FPrevLeftWrapChanged := LLeftWrap;
    FLeft.OnWrapChanged := DoEditorWrapChanged;
  end;

  var LRightWrap := FRight.OnWrapChanged;
  if not IsOwnWrapChanged(LRightWrap) then
  begin
    FPrevRightWrapChanged := LRightWrap;
    FRight.OnWrapChanged := DoEditorWrapChanged;
  end;
end;

function TDiffViewer.HunkAtConnector(const AY: Integer): Integer;
begin
  Result := -1;
  for var I := 0 to High(FHunks) do
  begin
    var LLeftTop: Integer;
    var LLeftBottom: Integer;
    var LRightTop: Integer;
    var LRightBottom: Integer;
    HunkBand(FHunks[I], LLeftTop, LLeftBottom, LRightTop, LRightBottom);
    // 띠끼리는 겹치지 않으므로 세로 범위만 봐도 된다.
    if (AY >= Min(LLeftTop, LRightTop)) and (AY < Max(LLeftBottom, LRightBottom)) then
    begin
      Exit(I);
    end;

  end;
end;

function TDiffViewer.HunkAtLine(const ALeftSide: Boolean; const ALine: Integer): Integer;
begin
  Result := -1;
  for var I := 0 to High(FHunks) do
  begin
    var LStart := FHunks[I].RightStart;
    var LCount := FHunks[I].RightCount;
    if ALeftSide then
    begin
      LStart := FHunks[I].LeftStart;
      LCount := FHunks[I].LeftCount;
    end;

    if (ALine >= LStart) and (ALine < LStart + LCount) then
    begin
      Exit(I);
    end;

  end;
end;

// 헌크 하나의 좌우 글줄 범위를 연결 칸의 화면 Y 로. 헌크 안에는 뷰 존이 없으므로(빗금은 헌크 끝 아래) 글줄 높이만 잰다.
procedure TDiffViewer.HunkBand(const AHunk: TDiffHunk; out ALeftTop, ALeftBottom, ARightTop,
  ARightBottom: Integer);
begin
  ALeftTop := EditorTextTop(FLeft) + TextTopY(FLeft, AHunk.LeftStart) - FLeft.ScrollY;
  ALeftBottom := ALeftTop + LinesHeight(FLeft, AHunk.LeftStart, AHunk.LeftCount);
  ARightTop := EditorTextTop(FRight) + TextTopY(FRight, AHunk.RightStart) - FRight.ScrollY;
  ARightBottom := ARightTop + LinesHeight(FRight, AHunk.RightStart, AHunk.RightCount);
end;

function TDiffViewer.HunkText(const AIndex: Integer; const ASide: TDiffSide): string;
begin
  FlushPendingRediff;
  if (AIndex < 0) or (AIndex > High(FHunks)) then
  begin
    Exit('');
  end;

  var LHunk := FHunks[AIndex];
  // 주의: 정규화 전 원문 — 공백 무시여도 원래 줄(CopyHunk 와 같은 까닭).
  var LLines := Copy(FTexts[ASide].Lines, HunkStart(LHunk, ASide), HunkCount(LHunk, ASide));
  Result := string.Join(sLineBreak, LLines);
end;

procedure TDiffViewer.InitSideText(const ASide: TDiffSide; const AText: string);
begin
  FTexts[ASide].Lines := TextToLines(AText);
  FTexts[ASide].TrailingBreak := TrailingBreakOf(AText);
  FTexts[ASide].LineBreak := LineBreakOf(AText);
  FTexts[ASide].Snapshot := False;
  FTexts[ASide].SnapBeforeText := '';
  FTexts[ASide].SnapAfterText := '';
end;

procedure TDiffViewer.InvalidateAll;
begin
  FLeft.Invalidate;
  FRight.Invalidate;
  FOverview.Invalidate;
  FConnector.Invalidate;
end;

function TDiffViewer.IsCaretVisible(const AEditor: TTextEditor): Boolean;
begin
  var LHeight := AEditor.ClientHeight;
  // 아직 배치되지 않은 편집기는 잴 화면이 없다 — 캐럿을 기준으로 둔다.
  if LHeight <= 0 then
  begin
    Exit(True);
  end;

  var LLine := AEditor.TextPosition.Line;
  var LY := TextTopY(AEditor, LLine) - AEditor.ScrollY;
  // 줄 바꿈이면 캐럿 줄이 여러 행이다 — 첫 행이 화면 위로 지나가도 아래 행이 보이면 보이는 것으로 친다.
  Result := (LY + LinesHeight(AEditor, LLine, 1) > 0) and (LY < LHeight);
end;

// 자기 핸들러 판별은 Data(=Self)만으로는 모자라다 — 파생 클래스가 같은 인스턴스의 다른 메서드를 걸 수 있다.
function TDiffViewer.IsOwnCaretChanged(const AEvent: TTextEditorCaretChangedEvent): Boolean;
begin
  var LOwn: TTextEditorCaretChangedEvent := DoEditorCaretChanged;
  var LEvent := AEvent;
  Result := (TMethod(LEvent).Data = TMethod(LOwn).Data) and (TMethod(LEvent).Code = TMethod(LOwn).Code);
end;

function TDiffViewer.IsOwnChange(const AEvent: TNotifyEvent): Boolean;
begin
  var LOwn: TNotifyEvent := DoEditorChange;
  var LEvent := AEvent;
  Result := (TMethod(LEvent).Data = TMethod(LOwn).Data) and (TMethod(LEvent).Code = TMethod(LOwn).Code);
end;

function TDiffViewer.IsOwnChangeScale(const AEvent: TTexteditorChangeScaleEvent): Boolean;
begin
  var LOwn: TTexteditorChangeScaleEvent := DoEditorChangeScale;
  var LEvent := AEvent;
  Result := (TMethod(LEvent).Data = TMethod(LOwn).Data) and (TMethod(LEvent).Code = TMethod(LOwn).Code);
end;

function TDiffViewer.IsOwnContextPopup(const AEvent: TContextPopupEvent): Boolean;
begin
  var LOwn: TContextPopupEvent := DoEditorContextPopup;
  var LEvent := AEvent;
  Result := (TMethod(LEvent).Data = TMethod(LOwn).Data) and (TMethod(LEvent).Code = TMethod(LOwn).Code);
end;

function TDiffViewer.IsOwnFoldChanged(const AEvent: TNotifyEvent): Boolean;
begin
  var LOwn: TNotifyEvent := DoEditorFoldChanged;
  var LEvent := AEvent;
  Result := (TMethod(LEvent).Data = TMethod(LOwn).Data) and (TMethod(LEvent).Code = TMethod(LOwn).Code);
end;

function TDiffViewer.IsOwnKeyDown(const AEvent: TKeyEvent): Boolean;
begin
  var LOwn: TKeyEvent := DoEditorKeyDown;
  var LEvent := AEvent;
  Result := (TMethod(LEvent).Data = TMethod(LOwn).Data) and (TMethod(LEvent).Code = TMethod(LOwn).Code);
end;

function TDiffViewer.IsOwnMouseUp(const AEvent: TMouseEvent): Boolean;
begin
  var LOwn: TMouseEvent := DoEditorMouseUp;
  var LEvent := AEvent;
  Result := (TMethod(LEvent).Data = TMethod(LOwn).Data) and (TMethod(LEvent).Code = TMethod(LOwn).Code);
end;

function TDiffViewer.IsOwnWrapChanged(const AEvent: TNotifyEvent): Boolean;
begin
  var LOwn: TNotifyEvent := DoEditorWrapChanged;
  var LEvent := AEvent;
  Result := (TMethod(LEvent).Data = TMethod(LOwn).Data) and (TMethod(LEvent).Code = TMethod(LOwn).Code);
end;

// 그쪽을 고쳤는데 아직 다시 비교하지 않았는가. 주의: OnChange 는 편집기 EndUpdate 의 맨 끝이라, 그보다 먼저
//   나는 접힘 알림에서는 아직 적히지 않았다 — 줄 수로도 본다(줄 수가 같은 편집은 접힘 줄이 밀리지 않는다).
//   주의: 타이머가 섰는지가 아니라 「그쪽」이 고쳐졌는지를 본다 — 다른 쪽 편집이 기다리는 동안 이쪽에서 누른 접기를 삼키지 않게.
function TDiffViewer.IsEditPending(const ASide: TDiffSide): Boolean;
begin
  Result := (ASide in FPendingSides) or (EditorOf(ASide).Lines.Count <> FTexts[ASide].LineCount);
end;

procedure TDiffViewer.LayoutTitles;
begin
  if not Assigned(FTitleLeft) or not Assigned(FLeft) or not Assigned(FRight) then
  begin
    Exit;
  end;

  // 제목은 각 편집기의 글자 시작 자리에 맞춘다 — 거터 위에 걸치면 어느 쪽 제목인지 흐려진다.
  var LHeight := Sc(TITLE_HEIGHT);
  var LTop := FToolBar.Top + FToolBar.Height;
  var LLeftX := FLeft.Left + EditorTextLeft(FLeft) - FHeader.Left;
  FTitleLeft.SetBounds(LLeftX, LTop, Max(FLeft.Left + FLeft.Width - FHeader.Left - LLeftX, 0), LHeight);
  var LRightX := FRight.Left + EditorTextLeft(FRight) - FHeader.Left;
  FTitleRight.SetBounds(LRightX, LTop, Max(FRight.Left + FRight.Width - FHeader.Left - LRightX, 0), LHeight);
end;

function TDiffViewer.LineBackground(const ASide: TDiffSide; const ALine: Integer): TColor;
begin
  Result := clNone;
  if MoveAt(ASide, ALine) >= 0 then
  begin
    Exit(Vcl.Color.BlendColor(Theme('bg'), Theme('diff.moved'), LINE_TINT));
  end;

  if ASide = dsLeft then
  begin
    if (ALine >= 0) and (ALine < Length(FLeftKind)) and (FLeftKind[ALine] in [drkDeleted, drkModified]) then
    begin
      Result := LineColor(True);
    end;

  end
  else
  begin
    if (ALine >= 0) and (ALine < Length(FRightKind)) and (FRightKind[ALine] in [drkAdded, drkModified]) then
    begin
      Result := LineColor(False);
    end;

  end;
end;

function TDiffViewer.LineColor(const ALeftSide: Boolean): TColor;
begin
  // 토큰의 기본값은 진한 상태색이다 — 배경에 옅게 섞어야 글자가 읽힌다.
  if ALeftSide then
  begin
    Result := Vcl.Color.BlendColor(Theme('bg'), Theme('diff.removed.line'), LINE_TINT);
  end
  else
  begin
    Result := Vcl.Color.BlendColor(Theme('bg'), Theme('diff.added.line'), LINE_TINT);
  end;
end;

// 줄 [AStart, AStart + ACount) 의 글줄 높이(px, 콘텐츠 기준). 그 사이에 뷰 존이 없는 구간(헌크·옮긴 덩어리)에만 쓴다.
//   줄 바꿈이 꺼져 있으면 줄 수 × 줄 높이 그대로. 켜져 있으면 줄마다 행 수가 달라 끝 줄 윗변 + 그 줄 행 수로 잰다.
function TDiffViewer.LinesHeight(const AEditor: TTextEditor; const AStart, ACount: Integer): Integer;
begin
  if not FWordWrap or (ACount <= 0) then
  begin
    Exit(ACount * AEditor.LineHeight);
  end;

  var LLast := AStart + ACount - 1;
  Result := TextTopY(AEditor, LLast) - TextTopY(AEditor, AStart) + AEditor.LineRowCount(LLast + 1) * AEditor.LineHeight;
end;

procedure TDiffViewer.Loaded;
begin
  inherited Loaded;
  NotifySetupEditors;
end;

// 주의: fold 하나를 접고 펼 때마다 편집기가 막대를 다시 재고(배치 재구축) 동기로 다시 그린다 — 큰 글에서 fold 가
//   수백 개면 그것만으로 초 단위가 된다. 대량 접기는 그리기 잠금으로 감싸 풀 때 한 번만 치른다.
//   BeginUpdate 는 쓰지 않는다 — 편집 묶음용이라 접힘 상태를 백업·삭제한다.
procedure TDiffViewer.LockPaint;
begin
  FLeft.IncPaintLock;
  FRight.IncPaintLock;
end;

// 호스트가 적용을 맡은 뒤 — 받는 쪽 화면 사본에 같은 바꿈을 비춘다. 글을 다시 싣지 않으므로(SetTexts 가 아니라)
//   스크롤·캐럿·현재 변경 번호가 튀지 않는다. 끝 줄바꿈은 건드리지 않는다(호스트에 넘기지 않은 값이다).
procedure TDiffViewer.MirrorApplied(const ATarget: TDiffSide; const AStart, ACount: Integer;
  const ALines: TArray<string>);
begin
  var LEditor := EditorOf(ATarget);
  var LReadOnly := LEditor.ReadOnly;
  LEditor.ReadOnly := False;
  try
    LEditor.BeginUndoBlock;
    try
      ReplaceLines(ATarget, AStart, ACount, ALines);
    finally
      LEditor.EndUndoBlock;
    end;

    // 주의: 읽기 전용 사본의 실행 취소 기록은 지운다 — 되돌리기는 호스트 문서의 몫이다. 남겨 두면 나중에 편집을 켰을 때
    //   사본만 되돌아가 호스트 문서와 갈라진다.
    if LReadOnly then
    begin
      LEditor.ClearUndo;
    end;

  finally
    LEditor.ReadOnly := LReadOnly;
  end;
end;

procedure TDiffViewer.MirrorFolds(const ASource: TTextEditor);
begin
  var LTarget := FLeft;
  if ASource = FLeft then
  begin
    LTarget := FRight;
  end;

  // 좌우 fold 는 같은 순서로 걸렸다 — 같은 순번끼리 접힘 상태를 맞춘다.
  var LFrom := CustomFolds(ASource);
  var LTo := CustomFolds(LTarget);
  FSyncing := True;
  LockPaint;
  try
    for var I := 0 to Min(High(LFrom), High(LTo)) do
    begin
      if LFrom[I].Collapsed <> LTo[I].Collapsed then
      begin
        SetFoldCollapsed(LTarget, LTo[I], LFrom[I].Collapsed);
      end;

    end;

  finally
    UnlockPaint;
    FSyncing := False;
  end;

  // 사용자가 누른 쪽이 기준이다 — 보던 자리를 그쪽에 두고 다른 쪽을 맞춘다.
  ResyncScroll(ASource);
  // CollapseAll 은 스스로 다시 그리지 않는다.
  LTarget.Invalidate;
  FOverview.Invalidate;
  FConnector.Invalidate;
  RefreshCurrent;
end;

function TDiffViewer.MoveAt(const ASide: TDiffSide; const ALine: Integer): Integer;
begin
  Result := -1;
  if ASide = dsLeft then
  begin
    if (ALine >= 0) and (ALine < Length(FLeftMove)) then
    begin
      Result := FLeftMove[ALine];
    end;

  end
  else
  begin
    if (ALine >= 0) and (ALine < Length(FRightMove)) then
    begin
      Result := FRightMove[ALine];
    end;

  end;
end;

// 연결 칸 좌표가 가리키는 옮겨진 덩어리 표시 — 왼쪽 가장자리면 왼쪽 덩어리, 오른쪽 가장자리면 오른쪽 덩어리.
function TDiffViewer.MoveAtConnector(const AX, AY: Integer): Integer;
begin
  Result := -1;
  var LHit := Sc(MOVE_HIT_WIDTH);
  var LLeftEdge := AX < LHit;
  var LRightEdge := AX >= FConnector.ClientWidth - LHit;
  if not LLeftEdge and not LRightEdge then
  begin
    Exit;
  end;

  for var I := 0 to High(FMoves) do
  begin
    var LLeftTop: Integer;
    var LLeftBottom: Integer;
    var LRightTop: Integer;
    var LRightBottom: Integer;
    MoveBand(FMoves[I], LLeftTop, LLeftBottom, LRightTop, LRightBottom);
    if LLeftEdge and (AY >= LLeftTop) and (AY < LLeftBottom) then
    begin
      Exit(I);
    end;

    if LRightEdge and (AY >= LRightTop) and (AY < LRightBottom) then
    begin
      Exit(I);
    end;

  end;
end;

// 옮겨진 덩어리의 좌우 줄 범위를 연결 칸의 화면 Y 로(HunkBand 와 같은 셈 — 덩어리는 헌크 안이라 뷰 존이 끼지 않는다).
procedure TDiffViewer.MoveBand(const AMove: TDiffMove; out ALeftTop, ALeftBottom, ARightTop,
  ARightBottom: Integer);
begin
  ALeftTop := EditorTextTop(FLeft) + TextTopY(FLeft, AMove.LeftStart) - FLeft.ScrollY;
  ALeftBottom := ALeftTop + LinesHeight(FLeft, AMove.LeftStart, AMove.Count);
  ARightTop := EditorTextTop(FRight) + TextTopY(FRight, AMove.RightStart) - FRight.ScrollY;
  ARightBottom := ARightTop + LinesHeight(FRight, AMove.RightStart, AMove.Count);
end;

// 방금 이동(GotoHunk)한 헌크 — 두 캐럿이 그 자리 그대로이고 그 헌크가 화면 안이면. 아니면 -1.
// 그 구간 안에 든 옮겨진 덩어리(첫 것)의 쪽과 첫 줄 — 왼쪽(지운 자리)을 먼저 본다.
function TDiffViewer.MoveInHunk(const AIndex: Integer; out ASide: TDiffSide; out ALine: Integer): Boolean;
begin
  ASide := dsLeft;
  ALine := -1;
  if (AIndex < 0) or (AIndex > High(FHunks)) then
  begin
    Exit(False);
  end;

  // 주의: Moves 의 LeftHunk/RightHunk 는 줄 맞춤 헌크 기준이라 빈 줄 무시로 FHunks 와 번호가 갈릴 수 있다 — 줄 범위로 본다.
  var LHunk := FHunks[AIndex];
  for var I := 0 to High(FMoves) do
  begin
    var LMove := FMoves[I];
    if (LMove.LeftStart >= LHunk.LeftStart) and (LMove.LeftStart < LHunk.LeftStart + LHunk.LeftCount) then
    begin
      ASide := dsLeft;
      ALine := LMove.LeftStart;
      Exit(True);
    end;

    if (LMove.RightStart >= LHunk.RightStart) and (LMove.RightStart < LHunk.RightStart + LHunk.RightCount) then
    begin
      ASide := dsRight;
      ALine := LMove.RightStart;
      Exit(True);
    end;

  end;

  Result := False;
end;

function TDiffViewer.NavigatedHunk: Integer;
begin
  Result := -1;
  if (FNavIndex < 0) or (FNavIndex > High(FHunks)) or not Assigned(FNavEditor) then
  begin
    Exit;
  end;

  var LLeft := FLeft.TextPosition;
  var LRight := FRight.TextPosition;
  if (LLeft.Line <> FNavLeftPos.Line) or (LLeft.Char <> FNavLeftPos.Char) or (LRight.Line <> FNavRightPos.Line)
    or (LRight.Char <> FNavRightPos.Char) then
  begin
    Exit;
  end;

  // 사용자가 스크롤로 그 헌크를 화면 밖에 보냈으면 기준은 화면 맨 위로 넘어간다.
  if IsCaretVisible(FNavEditor) then
  begin
    Result := FNavIndex;
  end;
end;

procedure TDiffViewer.NextChange;
begin
  FlushPendingRediff;
  if Length(FHunks) = 0 then
  begin
    Exit;
  end;

  var LNavigated := NavigatedHunk;
  if LNavigated >= 0 then
  begin
    GotoHunk((LNavigated + 1) mod Length(FHunks));
    Exit;
  end;

  var LEditor: TTextEditor;
  var LLine: Integer;
  if not ReferenceLine(LEditor, LLine) then
  begin
    // 화면 맨 위가 기준이면 요약의 현재 번호(맨 위에 걸친 다음 헌크)에서 센다.
    var LCurrent := ComputeCurrent;
    if LCurrent = 0 then
    begin
      GotoHunk(0);
      Exit;
    end;

    // 주의: 그 헌크가 이미 이동 자리(화면 위 1/3) 안에 보이면 거기로 「가는」 F7 은 화면도 번호도 그대로라
    //   전진하지 않은 것처럼 보인다 — 그 다음으로 간다. 아직 그 아래면 그 헌크가 다음 변경이다.
    var LHunk := FHunks[LCurrent - 1];
    var LTop := Min(TextTopY(FLeft, LHunk.LeftStart), TextTopY(FRight, LHunk.RightStart));
    if LTop <= FRight.ScrollY + FRight.ClientHeight div 3 then
    begin
      GotoHunk(LCurrent mod Length(FHunks));
    end
    else
    begin
      GotoHunk(LCurrent - 1);
    end;

    Exit;
  end;

  var LLeftSide := LEditor = FLeft;
  // 캐럿이 헌크 안이면 그 헌크의 시작도 기준 줄 이하라 아래 조건이 저절로 건너뛴다 — 다음 헌크가 나온다.
  var LIndex := 0;
  for var I := 0 to High(FHunks) do
  begin
    var LStart := FHunks[I].RightStart;
    if LLeftSide then
    begin
      LStart := FHunks[I].LeftStart;
    end;

    if LStart <= LLine then
    begin
      Continue;
    end;

    LIndex := I;
    Break;
  end;

  GotoHunk(LIndex);
end;

procedure TDiffViewer.NotifySetupEditors;
begin
  if Assigned(FOnSetupEditor) then
  begin
    // 주의: 호스트에게는 우리 핸들러를 걷어 낸 원래 값을 보인다. 우리 것이 걸린 채 호스트가 그것을 보관·체인하면,
    //   뒤이은 HookEditorEvents 가 호스트 것을 다시 보관해 「우리 → 호스트 → 우리 …」 무한 재귀가 된다.
    UnhookEditorEvents;
    FOnSetupEditor(Self, FLeft, dsLeft);
    FOnSetupEditor(Self, FRight, dsRight);
    // 호스트가 되돌렸어도 비교 화면이 기대는 설정은 다시 건다.
    EnforceEditorOptions(FLeft);
    EnforceEditorOptions(FRight);
    HookEditorEvents;
    // 호스트가 접기 칸을 껐다 켜면 편집기가 fold 를 새로 훑으며 우리 fold 를 지운다 — 다시 건다.
    if FHideUnchanged then
    begin
      ApplyFolds;
    end;

    LayoutTitles;
    // 호스트가 글꼴을 바꾸면 넘치는 쪽이 달라질 수 있다 — 막대 예약과 세로 위치를 다시 맞춘다.
    if HandleAllocated then
    begin
      ResyncScroll;
    end;

  end;
end;

// 개요 막대 위의 「지금 보이는 영역」 — 좌우 높이가 같으므로 오른쪽 기준 px 비율이면 된다.
function TDiffViewer.OverviewViewport: TRect;
begin
  var LContent := FRight.ContentHeight;
  if LContent <= 0 then
  begin
    Exit(TRect.Empty);
  end;

  var LHeight := FOverview.ClientHeight;
  var LTop := MulDiv(FRight.ScrollY, LHeight, LContent);
  var LBottom := Min(MulDiv(FRight.ScrollY + FRight.ClientHeight, LHeight, LContent), LHeight);
  Result := TRect.Create(0, LTop, FOverview.ClientWidth, LBottom);
end;

procedure TDiffViewer.PaintBand(ACanvas: TD2DCanvas; const AHunk: TDiffHunk; const ACurrent, AHot: Boolean);
begin
  var LLeftTop: Integer;
  var LLeftBottom: Integer;
  var LRightTop: Integer;
  var LRightBottom: Integer;
  HunkBand(AHunk, LLeftTop, LLeftBottom, LRightTop, LRightBottom);
  if (Max(LLeftBottom, LRightBottom) < 0) or (Min(LLeftTop, LRightTop) > FConnector.ClientHeight) then
  begin
    Exit;
  end;

  var LKey := 'diff.changed';
  if AHunk.LeftCount = 0 then
  begin
    LKey := 'diff.added.line';
  end
  else
  if AHunk.RightCount = 0 then
  begin
    LKey := 'diff.removed.line';
  end;

  var LTint := LINE_TINT;
  if AHot then
  begin
    LTint := HOT_TINT;
  end;

  // 순수 추가·삭제는 한쪽 위아래가 같은 점이라 띠가 삼각형이 된다.
  var LWidth: Single := FConnector.ClientWidth;
  var LMid := LWidth / 2;
  ACanvas.BeginPath;
  ACanvas.MoveTo(0, LLeftTop);
  ACanvas.BezierTo(LMid, LLeftTop, LMid, LRightTop, LWidth, LRightTop);
  ACanvas.LineTo(LWidth, LRightBottom);
  ACanvas.BezierTo(LMid, LRightBottom, LMid, LLeftBottom, 0, LLeftBottom);
  ACanvas.ClosePath;
  ACanvas.FillPath(TColorArgb.FromColor(Vcl.Color.BlendColor(Theme('bg'), Theme(LKey), LTint)));

  var LStroke := Sc(1);
  if ACurrent then
  begin
    LStroke := Sc(2);
  end;

  // 패스 버퍼는 BeginPath 까지 남는다 — 같은 패스에 테두리를 긋는다.
  ACanvas.StrokePath(TColorArgb.FromColor(Vcl.Color.BlendColor(Theme('bg'), Theme(LKey), TEXT_TINT)), LStroke);
end;

procedure TDiffViewer.PaintHatch(ACanvas: TD2DCanvas; const ARect: TRect);
begin
  ACanvas.FillRect(ARect, Theme('bg.secondary'));
  var LStep := Max(Sc(HATCH_STEP), 2);
  var LColor := Theme('diff.hatch');
  // 주의: ARect.Left 는 가로 스크롤을 반영한 글 원점이다(편집기 PaintD2DViewZones). 빗금 위상을 거기서
  //   재야 글과 함께 움직이고, 가로 스크롤 때 무늬가 제자리에서 흐르지 않는다.
  var LX := ARect.Left - ARect.Height;
  // 멀리 가로 스크롤했을 때 화면 왼쪽 밖의 빗금은 건너뛴다(위상은 그대로 둔 채 걸음 단위로).
  if LX + ARect.Height < 0 then
  begin
    LX := LX + ((-(LX + ARect.Height)) div LStep) * LStep;
  end;

  while LX < ARect.Right do
  begin
    ACanvas.DrawLine(LX, ARect.Bottom, LX + ARect.Height, ARect.Top, LColor, 0.5, Sc(1.0));
    Inc(LX, LStep);
  end;
end;

// 옮겨진 덩어리 — 평소에는 연결 칸 양 가장자리의 가는 막대만, 캐럿이 든(또는 마우스가 올라간) 짝만 두 자리를
//   점선 테두리로 잇는다. 모든 짝을 이으면 먼 자리끼리의 선이 헌크 띠를 가로질러 화면이 어지럽다.
procedure TDiffViewer.PaintMoves(ACanvas: TD2DCanvas);
begin
  if Length(FMoves) = 0 then
  begin
    Exit;
  end;

  var LWidth := FConnector.ClientWidth;
  var LBar := Max(Sc(MOVE_BAR_WIDTH), 1);
  var LBarColor := Vcl.Color.BlendColor(Theme('bg'), Theme('diff.moved'), 0.7);
  var LHeight := FConnector.ClientHeight;
  for var I := 0 to High(FMoves) do
  begin
    var LLeftTop: Integer;
    var LLeftBottom: Integer;
    var LRightTop: Integer;
    var LRightBottom: Integer;
    MoveBand(FMoves[I], LLeftTop, LLeftBottom, LRightTop, LRightBottom);
    var LLinked := (I = FActiveMove) or (I = FHotMove);
    if (LLeftBottom >= 0) and (LLeftTop <= LHeight) then
    begin
      ACanvas.FillRect(TRect.Create(0, LLeftTop, LBar, LLeftBottom), LBarColor);
    end;

    if (LRightBottom >= 0) and (LRightTop <= LHeight) then
    begin
      ACanvas.FillRect(TRect.Create(LWidth - LBar, LRightTop, LWidth, LRightBottom), LBarColor);
    end;

    if not LLinked then
    begin
      Continue;
    end;

    // 한쪽이 화면 밖이어도 그린다 — 선이 짝이 있는 방향을 가리킨다.
    var LMid: Single := LWidth / 2;
    ACanvas.BeginPath;
    ACanvas.MoveTo(0, LLeftTop);
    ACanvas.BezierTo(LMid, LLeftTop, LMid, LRightTop, LWidth, LRightTop);
    ACanvas.LineTo(LWidth, LRightBottom);
    ACanvas.BezierTo(LMid, LRightBottom, LMid, LLeftBottom, 0, LLeftBottom);
    ACanvas.ClosePath;
    ACanvas.StrokePathDashed(TColorArgb.FromColor(LBarColor), Sc(1.5), False);
  end;
end;

procedure TDiffViewer.PrevChange;
begin
  FlushPendingRediff;
  if Length(FHunks) = 0 then
  begin
    Exit;
  end;

  var LNavigated := NavigatedHunk;
  if LNavigated >= 0 then
  begin
    if LNavigated = 0 then
    begin
      GotoHunk(High(FHunks));
    end
    else
    begin
      GotoHunk(LNavigated - 1);
    end;

    Exit;
  end;

  var LEditor: TTextEditor;
  var LLine: Integer;
  if not ReferenceLine(LEditor, LLine) then
  begin
    // 화면 맨 위가 기준이면 요약의 현재 번호(맨 위에 걸친 다음 헌크)의 앞 헌크로 — NextChange 와 대칭.
    //   번호가 0(맨 위 아래로 헌크 없음)이면 모든 헌크가 위에 있으니 마지막으로.
    var LCurrent := ComputeCurrent;
    if LCurrent <= 1 then
    begin
      GotoHunk(High(FHunks));
    end
    else
    begin
      GotoHunk(LCurrent - 2);
    end;

    Exit;
  end;

  var LLeftSide := LEditor = FLeft;
  var LInside := HunkAtLine(LLeftSide, LLine);

  // 캐럿이 든 헌크는 「앞」이 아니다 — 그 앞 헌크로 간다. 한쪽이 0 줄인 헌크는 그 줄 위 빗금 칸이라 기준 줄과
  //   같은 줄에서 시작해도 앞이다.
  var LIndex := High(FHunks);
  for var I := High(FHunks) downto 0 do
  begin
    var LStart := FHunks[I].RightStart;
    var LCount := FHunks[I].RightCount;
    if LLeftSide then
    begin
      LStart := FHunks[I].LeftStart;
      LCount := FHunks[I].LeftCount;
    end;

    if (I <> LInside) and ((LStart < LLine) or ((LCount = 0) and (LStart <= LLine))) then
    begin
      LIndex := I;
      Break;
    end;

  end;

  GotoHunk(LIndex);
end;

procedure TDiffViewer.PopupHunkMenu(const AIndex: Integer; const AScreenPoint: TPoint);
begin
  if not Assigned(FHunkMenu) then
  begin
    FHunkMenu := TPopupMenu.Create(Self);
  end;

  // 앞 메뉴는 Popup 이 모달로 돈 뒤 이미 닫혔다 — 이 구간의 항목으로 다시 짓는다.
  FHunkMenu.Clear;
  BuildHunkMenu(FHunkMenu, AIndex);
  FHunkMenu.Popup(AScreenPoint.X, AScreenPoint.Y);
end;

procedure TDiffViewer.PopupUnchangedMenu(const ASide: TDiffSide; const ALine: Integer; const AScreenPoint: TPoint;
  const AModes: TDiffExpandModes);
begin
  if not Assigned(FUnchangedMenu) then
  begin
    FUnchangedMenu := TPopupMenu.Create(Self);
  end;

  // 앞 메뉴는 Popup 이 모달로 돈 뒤 이미 닫혔다 — 이 줄의 항목으로 다시 짓는다.
  FUnchangedMenu.Clear;
  if demAbove in AModes then
  begin
    FUnchangedMenu.AddItem(SRes(@STextEditorDiffExpandAbove, [DIFF_EXPAND_STEP]),
      procedure(ASender: TObject)
      begin
        ExpandUnchanged(ASide, ALine, demAbove);
      end, '', 'arrow-up').Name := 'miDiffExpandAbove';
  end;

  if demAll in AModes then
  begin
    FUnchangedMenu.AddItem(SRes(@STextEditorDiffExpandAll),
      procedure(ASender: TObject)
      begin
        ExpandUnchanged(ASide, ALine, demAll);
      end, '', 'expand-all').Name := 'miDiffExpandAll';
  end;

  if demBelow in AModes then
  begin
    FUnchangedMenu.AddItem(SRes(@STextEditorDiffExpandBelow, [DIFF_EXPAND_STEP]),
      procedure(ASender: TObject)
      begin
        ExpandUnchanged(ASide, ALine, demBelow);
      end, '', 'arrow-down').Name := 'miDiffExpandBelow';
  end;

  FUnchangedMenu.Popup(AScreenPoint.X, AScreenPoint.Y);
end;

function TDiffViewer.ProbeHunkAtConnector(const AY: Integer): Integer;
begin
  Result := HunkAtConnector(AY);
end;

function TDiffViewer.ProbeCopyButtonRect(const AIndex: Integer; const ATarget: TDiffSide): TRect;
begin
  Result := CopyButtonRect(AIndex, ATarget);
end;

function TDiffViewer.ProbeRevertButtonRect(const AIndex: Integer): TRect;
begin
  Result := CopyButtonRect(AIndex, dsRight);
end;

// 버퍼는 건드리지 않고 비교 결과만 다시 계산한다 — 편집 중 재비교가 캐럿·실행 취소 기록을 잃지 않게.
procedure TDiffViewer.Rediff;
begin
  var LOld := FTexts[dsLeft].Lines;
  var LNew := FTexts[dsRight].Lines;
  var LOldCmp := LOld;
  var LNewCmp := LNew;
  if FIgnoreWhitespace or FIgnoreTrailingWhitespace or FIgnoreCase then
  begin
    // 주의: nil 부터 — 원문 배열과 같은 버퍼를 가리키는 채로 칸을 쓰면 원문이 바뀐다.
    LOldCmp := nil;
    LNewCmp := nil;
    SetLength(LOldCmp, Length(LOld));
    for var I := 0 to High(LOld) do
    begin
      LOldCmp[I] := CompareKey(LOld[I]);
    end;

    SetLength(LNewCmp, Length(LNew));
    for var I := 0 to High(LNew) do
    begin
      LNewCmp[I] := CompareKey(LNew[I]);
    end;

  end;

  FRows := BuildRowsPaired(MyersDiff(LOldCmp, LNewCmp), LOldCmp, LNewCmp);
  FAlignHunks := BuildHunks(FRows);
  FHunks := FAlignHunks;
  if FIgnoreBlankLines then
  begin
    // 빈 줄만 더하고 지운 헌크는 변경으로 세지 않는다 — 빗금 칸은 FAlignHunks 로 그대로 붙인다.
    FHunks := nil;
    for var LHunk in FAlignHunks do
    begin
      for var I := LHunk.FirstRow to LHunk.LastRow do
      begin
        if not IsBlankRow(FRows[I], LOld, LNew) then
        begin
          FHunks := FHunks + [LHunk];
          Break;
        end;

      end;

    end;

  end;

  FLeftKind := nil;
  FRightKind := nil;
  FLeftRanges := nil;
  FRightRanges := nil;
  SetLength(FLeftKind, Length(LOld));
  SetLength(FRightKind, Length(LNew));
  SetLength(FLeftRanges, Length(LOld));
  SetLength(FRightRanges, Length(LNew));
  FAddedLines := 0;
  FRemovedLines := 0;
  for var LRow in FRows do
  begin
    // 빈 줄 무시에서 세지 않는 행은 같은 줄처럼 둔다 — 배경을 칠하지 않고 줄 수에도 넣지 않는다(다른 변경 안이어도).
    if FIgnoreBlankLines and IsBlankRow(LRow, LOld, LNew) then
    begin
      Continue;
    end;

    if LRow.LeftLine >= 0 then
    begin
      FLeftKind[LRow.LeftLine] := LRow.Kind;
    end;

    if LRow.RightLine >= 0 then
    begin
      FRightKind[LRow.RightLine] := LRow.Kind;
    end;

    case LRow.Kind of
      drkModified:
        begin
          Inc(FAddedLines);
          Inc(FRemovedLines);
          // 낱말 구간은 원문으로 계산한다(무시 옵션이 켜 있어도 칠하는 자리는 원문 열)
          var LOldLine := LOld[LRow.LeftLine];
          var LNewLine := LNew[LRow.RightLine];
          if LOldCmp[LRow.LeftLine] = LNewCmp[LRow.RightLine] then
          begin
            Continue;
          end;

          // 대소문자 무시면 낱말도 소문자끼리 견준다 — 열 위치가 원문과 같아야 하므로 길이가 그대로일 때만.
          var LOldWords := LOldLine;
          var LNewWords := LNewLine;
          if FIgnoreCase then
          begin
            var LOldLower := LOldLine.ToLowerInvariant;
            var LNewLower := LNewLine.ToLowerInvariant;
            if (LOldLower.Length = LOldLine.Length) and (LNewLower.Length = LNewLine.Length) then
            begin
              LOldWords := LOldLower;
              LNewWords := LNewLower;
            end;

          end;

          DiffWordRanges(LOldWords, LNewWords, FLeftRanges[LRow.LeftLine], FRightRanges[LRow.RightLine]);
          if FIgnoreWhitespace then
          begin
            FLeftRanges[LRow.LeftLine] := WithoutBlankRanges(LOldLine, FLeftRanges[LRow.LeftLine]);
            FRightRanges[LRow.RightLine] := WithoutBlankRanges(LNewLine, FRightRanges[LRow.RightLine]);
          end
          else
          if FIgnoreTrailingWhitespace then
          begin
            FLeftRanges[LRow.LeftLine] := WithoutTrailingRanges(LOldLine, FLeftRanges[LRow.LeftLine]);
            FRightRanges[LRow.RightLine] := WithoutTrailingRanges(LNewLine, FRightRanges[LRow.RightLine]);
          end;

        end;
      drkAdded:
        begin
          Inc(FAddedLines);
        end;
      drkDeleted:
        begin
          Inc(FRemovedLines);
        end;
    end;
  end;

  FMoves := nil;
  FLeftMove := nil;
  FRightMove := nil;
  SetLength(FLeftMove, Length(LOld));
  SetLength(FRightMove, Length(LNew));
  for var I := 0 to High(FLeftMove) do
  begin
    FLeftMove[I] := -1;
  end;

  for var I := 0 to High(FRightMove) do
  begin
    FRightMove[I] := -1;
  end;

  if FDetectMoves then
  begin
    // 비교용 줄(무시 옵션 정규화)과 세는 헌크(빈 줄 무시로 뺀 것 제외)로 찾는다 — 화면에 보이는 변경과 같은 기준.
    FMoves := DetectMovedBlocks(FRows, FHunks, LOldCmp, LNewCmp);
    for var M := 0 to High(FMoves) do
    begin
      for var K := 0 to FMoves[M].Count - 1 do
      begin
        FLeftMove[FMoves[M].LeftStart + K] := M;
        FRightMove[FMoves[M].RightStart + K] := M;
      end;

    end;

    // 옮겨진 줄은 낱말 강조를 하지 않는다 — 수정 짝으로 묶인 상대 줄의 강조도 지운다(옮겨 간 줄과 견준 강조라 뜻이 없다).
    if Length(FMoves) > 0 then
    begin
      for var LRow in FRows do
      begin
        if (LRow.Kind <> drkModified) or ((FLeftMove[LRow.LeftLine] < 0) and (FRightMove[LRow.RightLine] < 0)) then
        begin
          Continue;
        end;

        FLeftRanges[LRow.LeftLine] := nil;
        FRightRanges[LRow.RightLine] := nil;
      end;

    end;

  end;

  FHotMove := -1;
  FActiveMove := CaretMove;

  // 헌크 수가 줄었으면(공백 무시 켜기 등) 가리키던 번호가 없을 수 있다.
  if FCurrent > Length(FHunks) then
  begin
    FCurrent := 0;
  end;

  FHotHunk := -1;
  // 헌크 번호가 새로 매겨졌다 — 이동해 온 헌크는 더 이상 같은 헌크가 아니다.
  FNavIndex := -1;
end;

procedure TDiffViewer.RediffNow;
begin
  FRediffTimer.Enabled := False;
  // 고친 쪽이 기준이다 — 사용자가 보던 그쪽 자리를 두고 다른 쪽을 맞춘다. 모르거나 둘 다 고쳤으면 오른쪽.
  var LEdited := dsRight;
  if FPendingSides = [dsLeft] then
  begin
    LEdited := dsLeft;
  end;

  FPendingSides := [];
  var LCurrent := FCurrent;
  RefreshSideText(dsLeft);
  RefreshSideText(dsRight);

  // 주의: 사용자가 편 구간은 다시 접지 않는다 — 고치지 않은 쪽은 줄이 밀리지 않으므로 그쪽 줄 번호가 재비교를 건너는
  //   열쇠다. 둘 다 고쳤으면 열쇠도 밀려 펴 둔 구간 일부가 다시 접힐 수 있다(드문 경우라 받아들인다).
  var LKey := OtherSide(LEdited);
  var LExpanded: TArray<TPoint> := nil;
  if FHideUnchanged then
  begin
    for var LFold in CustomFolds(EditorOf(LKey)) do
    begin
      if not LFold.Collapsed then
      begin
        LExpanded := LExpanded + [Point(LFold.FromLine, LFold.ToLine)];
      end;

    end;

  end;

  Rediff;
  ApplyZones(EditorOf(LEdited));
  if FHideUnchanged then
  begin
    // 일부 펼친 줄도 같은 열쇠로 건넌다 — 고친 쪽의 기억은 줄이 밀려 낡았으므로 새 행으로 다시 옮긴다.
    FRevealed[LEdited] := MapRevealed(FRows, FRevealed[LKey], LKey);
    ApplyFolds(EditorOf(LEdited));
    ExpandFoldsWithin(LExpanded, LKey);
  end;

  // 헌크 번호가 바뀌었을 수 있다 — 기준 줄(캐럿·화면 맨 위)로 다시 센다.
  FCurrent := ComputeCurrent;
  UpdateSummary;
  // 줄 수 자릿수가 바뀌면 거터 폭이 달라져 제목 자리도 옮겨야 한다.
  LayoutTitles;
  InvalidateAll;
  if FCurrent <> LCurrent then
  begin
    DoCurrentChange;
  end;

  // 글이 그대로인 재비교(거듭 부름·되돌린 뒤 제자리)는 알리지 않는다 — 앱이 저장 표시를 헛되이 켜지 않게.
  for var LSide := Low(TDiffSide) to High(TDiffSide) do
  begin
    var LText := SideText(LSide);
    if LText = FTexts[LSide].LastText then
    begin
      Continue;
    end;

    FTexts[LSide].LastText := LText;
    if LSide = dsLeft then
    begin
      DoOriginalChange;
    end
    else
    begin
      DoModifiedChange;
    end;

  end;
end;
// 기준 줄 — 캐럿이 화면 안이면 캐럿 줄(그 편집기 쪽 번호, True), 아니면 오른쪽 화면 맨 위 줄(False).
function TDiffViewer.ReferenceLine(out AEditor: TTextEditor; out ALine: Integer): Boolean;
begin
  AEditor := FCaretEditor;
  // 사용자가 누른 쪽이 캐럿 알림보다 확실하다 — 초점이 있는 편집기를 먼저 본다. 이동 뒤에는 두 캐럿이 다
  //   그 헌크로 옮겨 가 있어 어느 쪽을 봐도 같다(GotoHunk).
  var LFocused := FocusedEditor;
  if Assigned(LFocused) then
  begin
    AEditor := LFocused;
  end;

  Result := IsCaretVisible(AEditor);
  if Result then
  begin
    ALine := AEditor.TextPosition.Line;
  end
  else
  begin
    AEditor := FRight;
    ALine := TopTextLine;
  end;
end;

// 펼친 줄을 반영해 접기를 다시 건다 — 이미 통째로 펴 둔 구간은 편 채로 둔다. 좌우 줄이 맞는 상태에서만 부른다.
procedure TDiffViewer.Refold(const AAnchor: TTextEditor);
begin
  var LExpanded: TArray<TPoint> := nil;
  for var LFold in CustomFolds(FLeft) do
  begin
    if not LFold.Collapsed then
    begin
      LExpanded := LExpanded + [Point(LFold.FromLine, LFold.ToLine)];
    end;

  end;

  ApplyFolds(AAnchor);
  ExpandFoldsWithin(LExpanded, dsLeft);
  RefreshCurrent;
end;

procedure TDiffViewer.RefreshCurrent;
begin
  // 번호가 그대로여도 캐럿이 변경 안팎을 오갔을 수 있다 — 적용 단추의 켜짐은 캐럿 헌크로 정한다.
  UpdateApplyButtons;
  var LCurrent := ComputeCurrent;
  if LCurrent = FCurrent then
  begin
    Exit;
  end;

  FCurrent := LCurrent;
  UpdateSummary;
  FConnector.Invalidate;
  DoCurrentChange;
end;

// 편집기 버퍼는 그대로 두고 비교할 줄만 다시 읽는다 — 편집 중 재비교가 캐럿·실행 취소 기록을 잃지 않게.
procedure TDiffViewer.RefreshSideText(const ASide: TDiffSide);
begin
  var LEditor := EditorOf(ASide);
  FTexts[ASide].Lines := EditorLines(LEditor);
  FTexts[ASide].LineCount := LEditor.Lines.Count;

  // 끝 줄바꿈은 편집기 줄에 없어 실행 취소로 돌아오지 않는다 — 복사 앞뒤 글과 같아지면 그때의 끝 줄바꿈을 되찾는다.
  if FTexts[ASide].Snapshot then
  begin
    var LBuffer := LEditor.Lines.Text;
    if LBuffer = FTexts[ASide].SnapBeforeText then
    begin
      FTexts[ASide].TrailingBreak := FTexts[ASide].SnapBeforeBreak;
    end
    else
    if LBuffer = FTexts[ASide].SnapAfterText then
    begin
      FTexts[ASide].TrailingBreak := FTexts[ASide].SnapAfterBreak;
    end;

  end;
end;

// ASide 편집기의 0 기반 줄 [AStart, AStart + ACount) 를 ALines 로 갈아 끼운다. 줄 번호는 비교 결과 기준이다.
// 주의: Lines[] 에 직접 쓰지 않고 선택 + SelectedText 로 한다 — 그래야 실행 취소 기록에 남는다. 묶음은 부르는 쪽이 건다.
procedure TDiffViewer.ReplaceLines(const ASide: TDiffSide; const AStart, ACount: Integer;
  const ALines: TArray<string>);
begin
  var LEditor := EditorOf(ASide);
  var LLineBreak := FTexts[ASide].LineBreak;
  var LCompareCount := Length(FTexts[ASide].Lines);
  var LEditorLast := Max(LEditor.Lines.Count - 1, 0);
  var LText := string.Join(LLineBreak, ALines);
  var LStart := GetPosition(1, AStart);
  var LEnd := LStart;
  if ACount > 0 then
  begin
    var LLast := AStart + ACount - 1;
    if Length(ALines) > 0 then
    begin
      LEnd := GetPosition(LEditor.Lines[LLast].Length + 1, LLast);
    end
    else
    if LLast < LEditorLast then
    begin
      // 줄을 통째로 지운다 — 다음 줄 머리까지 골라야 줄바꿈도 함께 사라진다.
      LEnd := GetPosition(1, LLast + 1);
    end
    else
    if AStart > 0 then
    begin
      // 끝 줄들은 뒤에 줄바꿈이 없다 — 앞 줄 끝의 줄바꿈부터 지운다.
      LStart := GetPosition(LEditor.Lines[AStart - 1].Length + 1, AStart - 1);
      LEnd := GetPosition(LEditor.Lines[LEditorLast].Length + 1, LEditorLast);
    end
    else
    begin
      LEnd := GetPosition(LEditor.Lines[LEditorLast].Length + 1, LEditorLast);
    end;

  end
  else
  if AStart < LCompareCount then
  begin
    // 순수 삭제의 복원(받는 쪽에 없던 줄) — 그 줄 앞에 줄째 넣는다.
    LText := LText + LLineBreak;
  end
  else
  if LCompareCount = 0 then
  begin
    // 빈 글 — 편집기에는 빈 줄 하나가 있다. 그 자리를 채운다.
    LStart := GetPosition(1, 0);
    LEnd := LStart;
  end
  else
  begin
    // 끝 뒤에 붙인다 — 마지막 줄 끝에서 줄을 바꾼 뒤 넣는다.
    LStart := GetPosition(LEditor.Lines[LEditorLast].Length + 1, LEditorLast);
    LEnd := LStart;
    LText := LLineBreak + LText;
  end;

  // 선택이 비면 SelectedText 는 캐럿 자리에 넣는다 — 캐럿부터 옮긴다.
  LEditor.TextPosition := LStart;
  LEditor.SelectionStartPosition := LStart;
  LEditor.SelectionEndPosition := LEnd;
  LEditor.SelectedText := LText;
  LEditor.SelectionStartPosition := LEditor.TextPosition;
end;
procedure TDiffViewer.RequestUnchangedMenu(const ASide: TDiffSide; const ALine: Integer; const AKeyboard: Boolean);
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LFlags: WPARAM := Ord(ASide);
  if AKeyboard then
  begin
    LFlags := LFlags or 2;
  end;

  PostMessage(Handle, WM_SCDIFF_UNCHANGED_MENU, LFlags, ALine);
end;

procedure TDiffViewer.Resize;
begin
  inherited Resize;
  // 좌우 폭은 AlignControls 가 이미 정했다 — 여기서 다시 정하면 자식이 한 번 더 놓인다.
  LayoutTitles;
  // 폭이 바뀌면 어느 쪽이 가로로 넘치는지가 바뀐다 — 막대 예약을 다시 맞추고 세로 위치를 맞춘다.
  if Assigned(FLeft) and Assigned(FRight) then
  begin
    ResyncScroll;
  end;
end;

procedure TDiffViewer.ResyncScroll(const ASource: TTextEditor);
begin
  var LSource := FLeft;
  if Assigned(ASource) then
  begin
    LSource := ASource;
  end;

  var LTarget := FRight;
  if LSource = FRight then
  begin
    LTarget := FLeft;
  end;

  FSyncing := True;
  try
    // 예약이 바뀌면 최대 세로 위치가 바뀌어 편집기가 위치를 자른다 — 맞추기 전에 먼저 정한다.
    SyncScrollBarReserve;
    LTarget.ScrollY := LSource.ScrollY;
    // 따라가는 쪽만 제 한도로 자른다 — 기준 쪽까지 자르면 긴 줄이 한쪽에만 있을 때 그쪽 가로 위치가 튄다
    //   (DoEditorScroll 과 같은 규칙).
    SetHorizontalClamped(LTarget, LSource.HorizontalScrollPosition);
  finally
    FSyncing := False;
  end;
end;

procedure TDiffViewer.RevertCurrentHunk;
begin
  CopyCurrent(dsRight);
end;
procedure TDiffViewer.ScrollOverviewTo(const AY: Integer);
begin
  // OverviewViewport 의 역함수 — 사각형 윗변 = AY − 잡은 오프셋. 세터가 0..최대로 자른다.
  //   오른쪽만 옮기면 OnScroll 이 왼쪽을 따라오게 한다.
  var LHeight := Max(FOverview.ClientHeight, 1);
  FRight.ScrollY := Max(MulDiv(AY - FOverviewGrab, FRight.ContentHeight, LHeight), 0);
end;

// ASide 의 고른 줄 [AFirst, ALast] 에 걸친 변경 행 가운데 첫·마지막 행 인덱스. 하나도 없으면 False.
function TDiffViewer.SelectedRowSpan(const ASide: TDiffSide; const AFirst, ALast: Integer; out AFirstRow,
  ALastRow: Integer): Boolean;
begin
  AFirstRow := -1;
  ALastRow := -1;
  // 변경 행은 모두 헌크 안에 있다 — 캐럿이 움직일 때마다 불리므로 같은 줄 행을 훑지 않게 헌크만 본다.
  for var LHunk in FHunks do
  begin
    var LStart := HunkStart(LHunk, ASide);
    var LCount := HunkCount(LHunk, ASide);
    if (LCount = 0) or (LStart > ALast) or (LStart + LCount - 1 < AFirst) then
    begin
      Continue;
    end;

    for var I := LHunk.FirstRow to LHunk.LastRow do
    begin
      if RowSelected(FRows[I], ASide, AFirst, ALast) then
      begin
        if AFirstRow < 0 then
        begin
          AFirstRow := I;
        end;

        ALastRow := I;
      end;

    end;

  end;

  Result := AFirstRow >= 0;
end;

// 기준 편집기(초점이 있는 쪽, 없으면 마지막으로 캐럿이 움직인 쪽)에서 고른 줄 [AFirst, ALast](0 기반). 고른 글이 없으면 False.
function TDiffViewer.SelectionLines(out ASide: TDiffSide; out AFirst, ALast: Integer): Boolean;
begin
  ASide := dsRight;
  AFirst := -1;
  ALast := -1;
  var LEditor := FocusedEditor;
  if not Assigned(LEditor) then
  begin
    LEditor := FCaretEditor;
  end;

  if not Assigned(LEditor) or not LEditor.SelectionAvailable then
  begin
    Exit(False);
  end;

  ASide := SideOf(LEditor);
  var LEnd := LEditor.SelectionEndPosition;
  AFirst := LEditor.SelectionStartPosition.Line;
  ALast := LEnd.Line;
  // 줄을 통째로 고르면(Shift+↓·줄 번호 끌기) 끝이 다음 줄 머리에 놓인다 — 그 줄은 고른 것이 아니다.
  if (ALast > AFirst) and (LEnd.Char <= 1) then
  begin
    Dec(ALast);
  end;

  Result := True;
end;

procedure TDiffViewer.SetApplyTargets(const AValue: TDiffSides);
begin
  FApplyTargets := AValue;
  FConnector.Invalidate;
  UpdateApplyButtons;
end;

procedure TDiffViewer.SetContextLines(const AValue: Integer);
begin
  var LValue := Max(AValue, 0);
  if FContextLines = LValue then
  begin
    Exit;
  end;

  FlushPendingRediff;
  FContextLines := LValue;
  ClearRevealed;
  if FHideUnchanged then
  begin
    ApplyFolds;
    RefreshCurrent;
  end;
end;

procedure TDiffViewer.SetDetectMoves(const AValue: Boolean);
begin
  if FDetectMoves = AValue then
  begin
    Exit;
  end;

  FlushPendingRediff;
  FDetectMoves := AValue;
  // 헌크는 그대로다 — 칠하기·낱말 강조·요약만 바뀌므로 빗금 칸과 접기는 다시 걸지 않는다.
  Rediff;
  UpdateSummary;
  RefreshCurrent;
  InvalidateAll;
end;

procedure TDiffViewer.SetHideUnchanged(const AValue: Boolean);
begin
  if FHideUnchanged = AValue then
  begin
    Exit;
  end;

  FlushPendingRediff;
  FHideUnchanged := AValue;
  ClearRevealed;
  // 코드로 바꿔도 단추가 같은 상태를 보이게 — 값이 같으면 위에서 돌아오므로 되먹임은 없다.
  FBtnHideUnchanged.Checked := AValue;
  ApplyFolds;
  RefreshCurrent;
end;

procedure TDiffViewer.SetIgnoreBlankLines(const AValue: Boolean);
begin
  SetIgnoreOption(FIgnoreBlankLines, AValue);
end;

procedure TDiffViewer.SetIgnoreCase(const AValue: Boolean);
begin
  SetIgnoreOption(FIgnoreCase, AValue);
end;

// 무시 옵션 넷이 같은 길을 탄다 — 글은 그대로 두고 비교만 다시 한다.
procedure TDiffViewer.SetIgnoreOption(var AField: Boolean; const AValue: Boolean);
begin
  if AField = AValue then
  begin
    Exit;
  end;

  FlushPendingRediff;
  AField := AValue;
  // 코드로 바꿔도 드롭다운이 같은 상태를 보이게.
  UpdateIgnoreItems;
  // 헌크가 달라지면 같은 줄 구간도 달라진다 — 펼쳐 둔 줄이 어느 구간의 위·아래였는지가 성립하지 않는다.
  ClearRevealed;
  Rediff;
  ApplyZones;
  // 헌크가 달라졌으니 같은 줄 구간도 달라졌다.
  if FHideUnchanged then
  begin
    ApplyFolds;
  end;

  UpdateSummary;
  RefreshCurrent;
  InvalidateAll;
end;

procedure TDiffViewer.SetIgnoreTrailingWhitespace(const AValue: Boolean);
begin
  SetIgnoreOption(FIgnoreTrailingWhitespace, AValue);
end;

procedure TDiffViewer.SetIgnoreWhitespace(const AValue: Boolean);
begin
  SetIgnoreOption(FIgnoreWhitespace, AValue);
end;

procedure TDiffViewer.SetLeftTitle(const AValue: string);
begin
  FTitleLeft.Caption := AValue;
end;

procedure TDiffViewer.SetModifiedReadOnly(const AValue: Boolean);
begin
  FModifiedReadOnly := AValue;
  FRight.ReadOnly := AValue;
  // 오른쪽에 적용(→) 단추가 생기거나 사라진다.
  FConnector.Invalidate;
  UpdateApplyButtons;
end;

procedure TDiffViewer.SetOnApplyHunk(const AValue: TDiffApplyHunkEvent);
begin
  FOnApplyHunk := AValue;
  // 읽기 전용 쪽의 적용 단추가 생기거나 사라진다.
  FConnector.Invalidate;
  UpdateApplyButtons;
end;

procedure TDiffViewer.SetOnSetupEditor(const AValue: TDiffSetupEditorEvent);
begin
  FOnSetupEditor := AValue;

  // 적재 중이면 대상 폼의 필드가 아직 덜 찼을 수 있다 — Loaded 에서 부른다.
  if not (csLoading in ComponentState) then
  begin
    NotifySetupEditors;
  end;
end;

procedure TDiffViewer.SetOriginalReadOnly(const AValue: Boolean);
begin
  FOriginalReadOnly := AValue;
  FLeft.ReadOnly := AValue;
  // 왼쪽에 적용(←) 단추가 생기거나 사라진다.
  FConnector.Invalidate;
  UpdateApplyButtons;
end;

procedure TDiffViewer.SetRightTitle(const AValue: string);
begin
  FTitleRight.Caption := AValue;
end;

procedure TDiffViewer.SetShowApplyAll(const AValue: Boolean);
begin
  FShowApplyAll := AValue;
  UpdateApplyButtons;
end;

procedure TDiffViewer.SetShowHeader(const AValue: Boolean);
begin
  FShowHeader := AValue;
  FHeader.Visible := AValue;
end;

procedure TDiffViewer.SetTexts(const AOldText, ANewText: string);
begin
  Inc(FTextsGen);
  // 새 글을 싣는다 — 앞 글에 대해 미뤄 둔 재비교는 버린다.
  FRediffTimer.Enabled := False;
  FPendingSides := [];
  ClearRevealed;
  InitSideText(dsLeft, AOldText);
  InitSideText(dsRight, ANewText);
  var LPrevCurrent := FCurrent;
  FCurrent := 0;
  FCaretEditor := FRight;
  Rediff;

  // 주의: FSyncing 동안 싣는다 — 싣기가 OnChange 를 내도 재비교 타이머를 걸지 않게(곧바로 비교가 뒤따른다).
  FSyncing := True;
  try
    for var LSide := Low(TDiffSide) to High(TDiffSide) do
    begin
      var LEditor := EditorOf(LSide);
      LEditor.ReadOnly := False;
      if LSide = dsLeft then
      begin
        LEditor.Lines.Text := AOldText;
      end
      else
      begin
        LEditor.Lines.Text := ANewText;
      end;

      // 주의: Lines.Text 는 줄마다 줄바꿈 종류를 적지만 「새 줄」의 기본값(LineBreak)은 바꾸지 않는다(CRLF 그대로) —
      //   LF 문서에서 입력·복사로 생긴 줄이 CRLF 가 되어 섞이지 않게 문서의 것으로 맞춘다.
      LEditor.Lines.LineBreak := LineBreakKindOf(FTexts[LSide].LineBreak);
      LEditor.ReadOnly := SideReadOnly(LSide);
      // 앞 글의 편집 기록으로 새 글을 실행 취소하지 않게.
      LEditor.ClearUndo;
    end;

  finally
    FSyncing := False;
  end;

  for var LSide := Low(TDiffSide) to High(TDiffSide) do
  begin
    FTexts[LSide].LineCount := EditorOf(LSide).Lines.Count;
    FTexts[LSide].LastText := SideText(LSide);
  end;

  ApplyZones;
  if FHideUnchanged then
  begin
    ApplyFolds;
  end;

  FCurrent := ComputeCurrent;
  UpdateSummary;
  // 줄 수 자릿수가 바뀌면 거터 폭이 달라져 제목 자리도 옮겨야 한다.
  LayoutTitles;
  InvalidateAll;
  if FCurrent <> LPrevCurrent then
  begin
    DoCurrentChange;
  end;
end;

procedure TDiffViewer.SetWordWrap(const AValue: Boolean);
begin
  if FWordWrap = AValue then
  begin
    Exit;
  end;

  FWordWrap := AValue;
  // 적재 중이면 글도 크기도 없다 — 편집기 옵션만 맞춰 두고, 칸은 글을 실을 때(SetTexts) 센다.
  if csLoading in ComponentState then
  begin
    EnforceEditorOptions(FLeft);
    EnforceEditorOptions(FRight);
    Exit;
  end;

  // 칸은 비교 결과 위에 선다 — 기다리는 편집이 있으면 먼저 다시 비교해 헌크를 지금 글에 맞춘다.
  FlushPendingRediff;
  // 옵션 세터가 다시 나누며 내는 스크롤 알림이 한쪽만 옮기지 않게 — 끝에서 ApplyZones 가 좌우를 맞춘다.
  FSyncing := True;
  try
    EnforceEditorOptions(FLeft);
    EnforceEditorOptions(FRight);
  finally
    FSyncing := False;
  end;

  ApplyZones(FCaretEditor);
  RefreshCurrent;
  // 가로 막대 예약이 사라지거나 생기고, 거터가 다시 재질 수 있다.
  LayoutTitles;
  InvalidateAll;
end;

function TDiffViewer.SideOf(const ASender: TObject): TDiffSide;
begin
  Result := dsRight;
  if ASender = FLeft then
  begin
    Result := dsLeft;
  end;
end;

function TDiffViewer.SideReadOnly(const ASide: TDiffSide): Boolean;
begin
  Result := FModifiedReadOnly;
  if ASide = dsLeft then
  begin
    Result := FOriginalReadOnly;
  end;
end;

// 한쪽의 지금 글. 줄 사이 줄바꿈은 편집기가 줄마다 종류를 기억한다 — 끝 하나만 따로 붙인다.
function TDiffViewer.SideText(const ASide: TDiffSide): string;
begin
  Result := EditorOf(ASide).Lines.Text + FTexts[ASide].TrailingBreak;
end;
// 가로 막대 자리를 좌우 같게 — 한쪽이라도 넘치면 양쪽 다 예약한다. 예약은 글 영역을 낮출 뿐 넘침을 줄이지
//   않고(세로 막대가 생겨 폭이 줄면 오히려 는다), 풀면 넘침이 늘지 않으므로 한 번 맞추면 그 자리에 선다.
//   두 번째 바퀴는 그 가정을 지키는 안전판이다. 호출자가 FSyncing 을 세운다 — 예약이 바뀌면 편집기가 위치를
//   잘라 OnScroll 을 낸다.
procedure TDiffViewer.SyncScrollBarReserve;
begin
  for var I := 1 to 2 do
  begin
    var LReserve := FLeft.HasHorizontalOverflow or FRight.HasHorizontalOverflow;
    if (FLeft.ReserveHorizontalScrollBar = LReserve) and (FRight.ReserveHorizontalScrollBar = LReserve) then
    begin
      Break;
    end;

    FLeft.ReserveHorizontalScrollBar := LReserve;
    FRight.ReserveHorizontalScrollBar := LReserve;
  end;
end;

// 그 줄 글자의 첫 행 윗변(콘텐츠 px). 주의: LineTopY 는 그 줄 위에 붙은 뷰 존의 윗변을 준다 — 줄 바꿈 맞춤의 빈 칸은
//   앞 줄의 행 차이를 메우는 것이라 다음 줄 위에 붙는데, 그것까지 그 줄로 치면 연결 띠·이동 자리가 칸 높이만큼 위로
//   뜬다. 같은 줄에 빈 칸과 빗금 칸이 함께 붙으면 빈 칸이 먼저라(DiffAlignPads 차례) 빈 칸만 건너면 빗금 윗변이다.
function TDiffViewer.TextTopY(const AEditor: TTextEditor; const ALine: Integer): Integer;
begin
  Result := AEditor.LineTopY(ALine);
  var LBlanks := FBlankRows[SideOf(AEditor)];
  if Length(LBlanks) = 0 then
  begin
    Exit;
  end;

  var LLow := 0;
  var LHigh := High(LBlanks);
  while LLow <= LHigh do
  begin
    var LMid := (LLow + LHigh) div 2;
    if LBlanks[LMid].X < ALine then
    begin
      LLow := LMid + 1;
    end
    else
    if LBlanks[LMid].X > ALine then
    begin
      LHigh := LMid - 1;
    end
    else
    begin
      Inc(Result, LBlanks[LMid].Y * AEditor.LineHeight);
      Break;
    end;

  end;
end;

procedure TDiffViewer.ThemeChanged;
begin
  inherited ThemeChanged;
  InvalidateAll;
end;

// 오른쪽 화면 맨 위(ScrollY)에 걸친 글줄(0 기반). 접힌 줄·빗금 칸이 있어 줄 번호 × 줄 높이로는 셀 수 없다 —
//   LineTopY 가 줄 번호에 대해 줄지 않으므로 이분 탐색한다.
function TDiffViewer.TopTextLine: Integer;
begin
  var LScrollY := FRight.ScrollY;
  var LLow := 0;
  var LHigh := FRight.Lines.Count - 1;
  Result := 0;
  while LLow <= LHigh do
  begin
    var LMid := (LLow + LHigh) div 2;
    if FRight.LineTopY(LMid) <= LScrollY then
    begin
      Result := LMid;
      LLow := LMid + 1;
    end
    else
    begin
      LHigh := LMid - 1;
    end;

  end;
end;

procedure TDiffViewer.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

procedure TDiffViewer.UIAElementInvoke(const AId: Integer);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  // 연결 칸 누름과 같은 까닭 — 다시 비교를 기다리는 편집이 있으면 자동화가 받은 Id 는 낡은 구간 번호다.
  //   새 목록에서 같은 번호를 쓰면 겨누지 않은 구간을 적용할 수 있다. 다시 비교만 하고 이 요청은 끝낸다.
  if FRediffTimer.Enabled then
  begin
    RediffNow;
    Exit;
  end;

  // CopyHunk·GotoHunk 가 범위와 받을 수 있는지를 다시 본다 — 목록을 받은 뒤 상태가 바뀌었어도 안전하다.
  if AId >= UIA_APPLY_LEFT_ID_BASE then
  begin
    CopyHunkToLeft(AId - UIA_APPLY_LEFT_ID_BASE);
  end
  else
  if AId >= UIA_APPLY_RIGHT_ID_BASE then
  begin
    CopyHunkToRight(AId - UIA_APPLY_RIGHT_ID_BASE);
  end
  else
  begin
    GotoHunk(AId);
  end;
end;

function TDiffViewer.UIAElements: TUIAElements;
begin
  Result := nil;
  if not Assigned(FLeft) or not Assigned(FRight) or (Length(FHunks) = 0) then
  begin
    Exit;
  end;

  // 연결 칸의 클라이언트 좌표를 화면 좌표로 — 창이 없으면(숨긴 채 만든 직후) 옮길 수 없어 그대로 둔다.
  var LOrigin := Point(0, 0);
  if FConnector.HandleAllocated then
  begin
    LOrigin := FConnector.ClientToScreen(LOrigin);
  end;

  var LTotal := Length(FHunks);
  var LCanRight := CanApplyTo(dsRight);
  var LCanLeft := CanApplyTo(dsLeft);
  var LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to High(FHunks) do
    begin
      var LHunk := FHunks[I];
      var LLeftTop: Integer;
      var LLeftBottom: Integer;
      var LRightTop: Integer;
      var LRightBottom: Integer;
      HunkBand(LHunk, LLeftTop, LLeftBottom, LRightTop, LRightBottom);
      var LTop := Min(LLeftTop, LRightTop);
      var LBottom := Max(LLeftBottom, LRightBottom);
      // 순수 추가·삭제의 빈 쪽은 높이 0 이다 — 띠가 한 줄도 안 되면 경계선 하나라도 잡히게 1px 을 준다.
      if LBottom <= LTop then
      begin
        LBottom := LTop + 1;
      end;

      // 현재 변경은 화면 밖이어도 낸다 — 보이는 구간이 없을 때(긴 같은 구간 한가운데) 목록이 비면 보조기술이 다음 변경으로
      //   갈 손잡이가 없다. 현재 변경은 화면 아래 첫 변경이라 그것을 Invoke 하면 그 자리로 간다.
      if (LTotal > UIA_HUNK_LIMIT) and (I <> FCurrent - 1)
        and ((LBottom <= 0) or (LTop >= FConnector.ClientHeight)) then
      begin
        Continue;
      end;

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urListItem;
      LElement.Name := SRes(@STextEditorDiffUIAHunk, [I + 1, LTotal,
        UIALinesText(LHunk.LeftStart, LHunk.LeftCount), UIALinesText(LHunk.RightStart, LHunk.RightCount)]);
      if LHunk.LeftCount = 0 then
      begin
        LElement.Value := SRes(@STextEditorDiffUIAAdded);
      end
      else
      if LHunk.RightCount = 0 then
      begin
        LElement.Value := SRes(@STextEditorDiffUIARemoved);
      end
      else
      begin
        LElement.Value := SRes(@STextEditorDiffUIAModified);
      end;

      // 주의: AutomationId 는 화면 글자가 아니라 번호로 — 번역되어도 자동화 스크립트가 같은 이름으로 찾는다.
      LElement.AutomationId := 'diffHunk' + IntToStr(I + 1);
      LElement.Bounds := TRect.Create(LOrigin.X, LOrigin.Y + LTop, LOrigin.X + FConnector.ClientWidth,
        LOrigin.Y + LBottom);
      LElement.Patterns := [upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := FCurrent = I + 1;
      LElement.Enabled := True;
      LElement.Level := -1;
      LElement.ParentId := -1;
      LList.Add(LElement);

      for var LTarget := Low(TDiffSide) to High(TDiffSide) do
      begin
        if ((LTarget = dsRight) and not LCanRight) or ((LTarget = dsLeft) and not LCanLeft) then
        begin
          Continue;
        end;

        var LRect := CopyButtonRect(I, LTarget);
        LRect.Offset(LOrigin);
        var LButton := Default(TUIAElement);
        LButton.Role := urButton;
        LButton.Bounds := LRect;
        LButton.Patterns := [upInvoke];
        LButton.Row := -1;
        LButton.Col := -1;
        LButton.Enabled := True;
        LButton.Level := -1;
        LButton.ParentId := I;
        if LTarget = dsRight then
        begin
          LButton.Id := UIA_APPLY_RIGHT_ID_BASE + I;
          LButton.Name := SRes(@STextEditorDiffCopyToRight);
          LButton.HelpText := SRes(@STextEditorDiffCopyToRightHint);
          LButton.AutomationId := LElement.AutomationId + 'ApplyRight';
        end
        else
        begin
          LButton.Id := UIA_APPLY_LEFT_ID_BASE + I;
          LButton.Name := SRes(@STextEditorDiffCopyToLeft);
          LButton.HelpText := SRes(@STextEditorDiffCopyToLeftHint);
          LButton.AutomationId := LElement.AutomationId + 'ApplyLeft';
        end;

        LList.Add(LButton);
      end;

    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TDiffViewer.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TDiffViewer.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 요소 없음(no-op).
end;

function TDiffViewer.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

function TDiffViewer.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TDiffViewer.UIAExpandSelf(const AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

procedure TDiffViewer.UIAInvoke;
begin
  // 묶음은 Invoke 패턴 미지원 — 무동작.
end;

function TDiffViewer.UIAName: string;
begin
  // 제목을 둘 다 안 주면(비 갤러리 데모 등) 기존처럼 Hint·Name 으로 물러난다.
  if (LeftTitle <> '') or (RightTitle <> '') then
  begin
    Exit(LeftTitle + ' ↔ ' + RightTitle);
  end;

  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TDiffViewer.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
end;

function TDiffViewer.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TDiffViewer.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 미지원(no-op).
end;

function TDiffViewer.UIAReadOnly: Boolean;
begin
  Result := True;
end;

function TDiffViewer.UIARole: TUIARole;
begin
  Result := urGroup;
end;

function TDiffViewer.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TDiffViewer.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TDiffViewer.UIASetValue(const AValue: string);
begin
  // 읽기 전용 — 무동작(비교 내용은 SetTexts 가 정식 경로).
end;

procedure TDiffViewer.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TDiffViewer.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

function TDiffViewer.UIAValue: string;
begin
  // 자동화가 「지금 무엇을 보고 있는지」 확인하는 경로다.
  if Length(FHunks) = 0 then
  begin
    Exit(SRes(@STextEditorDiffNoDifference));
  end;

  Result := SRes(@STextEditorDiffUIASummary, [Length(FHunks), FAddedLines, FRemovedLines]);
  if FCurrent > 0 then
  begin
    Result := Result + SRes(@STextEditorDiffUIACurrent, [FCurrent]);
  end;
end;

function TDiffViewer.UnchangedExpandModes(const ASide: TDiffSide; const ALine: Integer): TDiffExpandModes;
begin
  Result := [];
  var LIndex := UnchangedFoldIndex(ASide, ALine);
  if LIndex < 0 then
  begin
    Exit;
  end;

  var LEditor := EditorOf(ASide);
  var LFold := CustomFolds(LEditor)[LIndex];
  Result := [demAll];
  if LFold.FromLine > 1 then
  begin
    Include(Result, demAbove);
  end;

  if LFold.ToLine < LEditor.Lines.Count then
  begin
    Include(Result, demBelow);
  end;
end;

// ALine(0 기반)을 품은 접힌 「변경 없는 구간」 fold 의 순번(CustomFolds 기준), 없으면 -1.
function TDiffViewer.UnchangedFoldIndex(const ASide: TDiffSide; const ALine: Integer): Integer;
begin
  Result := -1;
  if not FHideUnchanged then
  begin
    Exit;
  end;

  var LFolds := CustomFolds(EditorOf(ASide));
  for var I := 0 to High(LFolds) do
  begin
    if LFolds[I].Collapsed and (ALine >= LFolds[I].FromLine - 1) and (ALine <= LFolds[I].ToLine - 1) then
    begin
      Exit(I);
    end;

  end;
end;

procedure TDiffViewer.UnhookEditorEvents;
begin
  // 우리 것이 걸려 있을 때만 보관해 둔 원래 값으로 되돌린다 — 밖에서 덮인 것을 건드리지 않는다.
  var LLeftKey := FLeft.OnKeyDown;
  if IsOwnKeyDown(LLeftKey) then
  begin
    FLeft.OnKeyDown := FPrevLeftKeyDown;
  end;

  var LRightKey := FRight.OnKeyDown;
  if IsOwnKeyDown(LRightKey) then
  begin
    FRight.OnKeyDown := FPrevRightKeyDown;
  end;

  var LLeftCaret := FLeft.OnCaretChanged;
  if IsOwnCaretChanged(LLeftCaret) then
  begin
    FLeft.OnCaretChanged := FPrevLeftCaretChanged;
  end;

  var LRightCaret := FRight.OnCaretChanged;
  if IsOwnCaretChanged(LRightCaret) then
  begin
    FRight.OnCaretChanged := FPrevRightCaretChanged;
  end;

  var LLeftFold := FLeft.OnFoldChanged;
  if IsOwnFoldChanged(LLeftFold) then
  begin
    FLeft.OnFoldChanged := FPrevLeftFoldChanged;
  end;

  var LRightFold := FRight.OnFoldChanged;
  if IsOwnFoldChanged(LRightFold) then
  begin
    FRight.OnFoldChanged := FPrevRightFoldChanged;
  end;

  var LLeftChange := FLeft.OnChange;
  if IsOwnChange(LLeftChange) then
  begin
    FLeft.OnChange := FPrevLeftChange;
  end;

  var LRightChange := FRight.OnChange;
  if IsOwnChange(LRightChange) then
  begin
    FRight.OnChange := FPrevRightChange;
  end;

  var LLeftMouseUp := FLeft.OnMouseUp;
  if IsOwnMouseUp(LLeftMouseUp) then
  begin
    FLeft.OnMouseUp := FPrevLeftMouseUp;
  end;

  var LRightMouseUp := FRight.OnMouseUp;
  if IsOwnMouseUp(LRightMouseUp) then
  begin
    FRight.OnMouseUp := FPrevRightMouseUp;
  end;

  var LLeftScale := FLeft.OnChangeScale;
  if IsOwnChangeScale(LLeftScale) then
  begin
    FLeft.OnChangeScale := FPrevLeftChangeScale;
  end;

  var LRightScale := FRight.OnChangeScale;
  if IsOwnChangeScale(LRightScale) then
  begin
    FRight.OnChangeScale := FPrevRightChangeScale;
  end;

  var LLeftPopup := FLeft.OnContextPopup;
  if IsOwnContextPopup(LLeftPopup) then
  begin
    FLeft.OnContextPopup := FPrevLeftContextPopup;
  end;

  var LRightPopup := FRight.OnContextPopup;
  if IsOwnContextPopup(LRightPopup) then
  begin
    FRight.OnContextPopup := FPrevRightContextPopup;
  end;

  var LLeftWrap := FLeft.OnWrapChanged;
  if IsOwnWrapChanged(LLeftWrap) then
  begin
    FLeft.OnWrapChanged := FPrevLeftWrapChanged;
  end;

  var LRightWrap := FRight.OnWrapChanged;
  if IsOwnWrapChanged(LRightWrap) then
  begin
    FRight.OnWrapChanged := FPrevRightWrapChanged;
  end;
end;

procedure TDiffViewer.UnlockPaint;
begin
  // 풀리는 순간 편집기가 막대를 한 번 다시 재고 다시 그린다(DecPaintLock).
  FRight.DecPaintLock;
  FLeft.DecPaintLock;
end;

procedure TDiffViewer.UpdateActiveMove;
begin
  var LActive := CaretMove;
  if LActive <> FActiveMove then
  begin
    FActiveMove := LActive;
    FConnector.Invalidate;
  end;
end;

procedure TDiffViewer.UpdateApplyButtons;
begin
  if not Assigned(FLeft) or not Assigned(FRight) or not Assigned(FBtnApplyRight) then
  begin
    Exit;
  end;

  // 받을 수 없는 쪽은 숨긴다(이 비교 화면에서는 아예 없는 명령). 받을 수 있어도 캐럿이 변경 밖이면 끈다 —
  //   눌러도 아무 일도 하지 않는 단추를 켜 두지 않는다(CopyCurrent 는 캐럿 헌크만 적용한다).
  var LRight := CanApplyTo(dsRight);
  var LLeft := CanApplyTo(dsLeft);
  FBtnApplyRight.Visible := LRight;
  FBtnApplyLeft.Visible := LLeft;
  FApplyAll.Visible := FShowApplyAll and (LRight or LLeft);
  FApplySeparator.Visible := LRight or LLeft;

  // 주의: 창이 생기기 전(생성자)에는 캐럿 자리를 잴 수 없다 — 줄 위치 계산이 부모 창을 요구한다.
  //   줄을 골랐으면 CopyCurrent 와 같이 고른 줄이 변경에 걸치는지로 정한다.
  var LHasCurrent := False;
  if HandleAllocated then
  begin
    var LSide: TDiffSide;
    var LFirst: Integer;
    var LLast: Integer;
    if SelectionLines(LSide, LFirst, LLast) then
    begin
      var LFirstRow: Integer;
      var LLastRow: Integer;
      LHasCurrent := SelectedRowSpan(LSide, LFirst, LLast, LFirstRow, LLastRow);
    end
    else
    begin
      LHasCurrent := CaretHunk >= 0;
    end;

  end;

  FBtnApplyRight.Enabled := LHasCurrent;
  FBtnApplyLeft.Enabled := LHasCurrent;
  var LHasChanges := Length(FHunks) > 0;
  FApplyAllRight.Enabled := LRight and LHasChanges;
  FApplyAllLeft.Enabled := LLeft and LHasChanges;
end;

procedure TDiffViewer.UpdateHeaderHeight;
begin
  // 툴바 높이는 밀도·DPI 로 바뀐다 — 상수로 잡으면 아래가 잘리거나 빈 띠가 남는다.
  FHeader.Height := Sc(TITLE_HEIGHT) + FToolBar.Height;
  // 제목 줄은 툴바 바로 아래다 — 툴바 높이가 바뀌면 함께 내려가야 한다.
  LayoutTitles;
end;

procedure TDiffViewer.UpdateIgnoreItems;
begin
  FIgnoreWhitespaceItem.Checked := FIgnoreWhitespace;
  FIgnoreTrailingWhitespaceItem.Checked := FIgnoreTrailingWhitespace;
  FIgnoreCaseItem.Checked := FIgnoreCase;
  FIgnoreBlankLinesItem.Checked := FIgnoreBlankLines;

  // 드롭다운을 열지 않아도 무엇이 켜졌는지 보이게 — 「차이 없음」의 까닭이 무시 옵션일 수 있다.
  var LCount := Ord(FIgnoreWhitespace) + Ord(FIgnoreTrailingWhitespace) + Ord(FIgnoreCase) + Ord(FIgnoreBlankLines);
  var LIgnore := SRes(@STextEditorDiffIgnore);
  var LCaption := LIgnore;
  if LCount > 0 then
  begin
    LCaption := SRes(@STextEditorDiffIgnoreActive, [LCount]);
  end;

  FIgnore.Caption := LCaption;
  FIgnore.AccessibleName := LCaption;
  FIgnore.Hint := HintText(LIgnore, SRes(@STextEditorDiffIgnoreHint));
end;

procedure TDiffViewer.UpdateSummary;
begin
  FSummary.Caption := GetSummaryText;
  FSummary.AccessibleName := FSummary.Caption;
  var LHasChanges := Length(FHunks) > 0;
  FBtnPrev.Enabled := LHasChanges;
  FBtnNext.Enabled := LHasChanges;
  UpdateApplyButtons;
end;

procedure TDiffViewer.WMSCDiffResync(var AMessage: TMessage);
begin
  if (csDestroying in ComponentState) or not Assigned(FLeft) or not Assigned(FRight) then
  begin
    Exit;
  end;

  var LSource := FZoomSource;
  FZoomSource := nil;
  ResyncScroll(LSource);
  // 줌·DPI 로 거터 폭이 바뀌면 글자 시작 자리가 옮겨 간다.
  LayoutTitles;
  InvalidateAll;
  RefreshCurrent;
end;

procedure TDiffViewer.WMSCDiffUnchangedMenu(var AMessage: TMessage);
begin
  if (csDestroying in ComponentState) or not Assigned(FLeft) or not Assigned(FRight) then
  begin
    Exit;
  end;

  var LSide := dsLeft;
  if (AMessage.WParam and 1) <> 0 then
  begin
    LSide := dsRight;
  end;

  var LLine := Integer(AMessage.LParam);
  FlushPendingRediff;
  var LModes := UnchangedExpandModes(LSide, LLine);
  if LModes = [] then
  begin
    Exit;
  end;

  // 남은 줄이 적으면 위·아래는 전체 펼치기와 같다 — 같은 일을 하는 항목을 늘어놓지 않는다.
  var LEditor := EditorOf(LSide);
  var LFold := CustomFolds(LEditor)[UnchangedFoldIndex(LSide, LLine)];
  if LFold.ToLine - LFold.FromLine + 1 - DIFF_EXPAND_STEP < 2 then
  begin
    LModes := LModes * [demAll];
  end;

  if LModes = [demAll] then
  begin
    ExpandUnchanged(LSide, LLine, demAll);
    Exit;
  end;

  // 키보드로 열었으면 접힌 줄 바로 아래 — 마우스 자리는 엉뚱한 곳일 수 있다.
  var LPoint := Point(EditorTextLeft(LEditor),
    EditorTextTop(LEditor) + TextTopY(LEditor, LLine) - LEditor.ScrollY + LEditor.LineHeight);
  LPoint := LEditor.ClientToScreen(LPoint);
  if (AMessage.WParam and 2) = 0 then
  begin
    GetCursorPos(LPoint);
  end;

  PopupUnchangedMenu(LSide, LLine, LPoint, LModes);
end;

procedure TDiffViewer.WMSetFocus(var AMessage: TWMSetFocus);
begin
  inherited;

  // 비교 화면 자신은 키를 쓰지 않는다 — 초점을 오른쪽 편집기로 넘겨야 F7·Shift+F7 이 곧바로 먹는다.
  //   WM_SETFOCUS 는 이 창이 초점을 받을 때만 온다(자식 편집기를 누를 때는 오지 않는다 — CM_ENTER 와 다르다).
  if Assigned(FRight) and FRight.CanFocus then
  begin
    FRight.SetFocus;
  end;
end;
{$ENDREGION}

var
  DiffViewerResStrings: array[0..46] of TResStringItem;

initialization
  DiffViewerResStrings[0].Res := @STextEditorDiffApplyAll; DiffViewerResStrings[0].Name := 'STextEditorDiffApplyAll';
  DiffViewerResStrings[1].Res := @STextEditorDiffApplyAllHint; DiffViewerResStrings[1].Name := 'STextEditorDiffApplyAllHint';
  DiffViewerResStrings[2].Res := @STextEditorDiffApplyToLeftHint; DiffViewerResStrings[2].Name := 'STextEditorDiffApplyToLeftHint';
  DiffViewerResStrings[3].Res := @STextEditorDiffApplyToRightHint; DiffViewerResStrings[3].Name := 'STextEditorDiffApplyToRightHint';
  DiffViewerResStrings[4].Res := @STextEditorDiffCopyAllToLeft; DiffViewerResStrings[4].Name := 'STextEditorDiffCopyAllToLeft';
  DiffViewerResStrings[5].Res := @STextEditorDiffCopyAllToRight; DiffViewerResStrings[5].Name := 'STextEditorDiffCopyAllToRight';
  DiffViewerResStrings[6].Res := @STextEditorDiffCopyLeftText; DiffViewerResStrings[6].Name := 'STextEditorDiffCopyLeftText';
  DiffViewerResStrings[7].Res := @STextEditorDiffCopyRightText; DiffViewerResStrings[7].Name := 'STextEditorDiffCopyRightText';
  DiffViewerResStrings[8].Res := @STextEditorDiffCopyToLeft; DiffViewerResStrings[8].Name := 'STextEditorDiffCopyToLeft';
  DiffViewerResStrings[9].Res := @STextEditorDiffCopyToLeftHint; DiffViewerResStrings[9].Name := 'STextEditorDiffCopyToLeftHint';
  DiffViewerResStrings[10].Res := @STextEditorDiffCopyToRight; DiffViewerResStrings[10].Name := 'STextEditorDiffCopyToRight';
  DiffViewerResStrings[11].Res := @STextEditorDiffCopyToRightHint; DiffViewerResStrings[11].Name := 'STextEditorDiffCopyToRightHint';
  DiffViewerResStrings[12].Res := @STextEditorDiffExpandAbove; DiffViewerResStrings[12].Name := 'STextEditorDiffExpandAbove';
  DiffViewerResStrings[13].Res := @STextEditorDiffExpandAll; DiffViewerResStrings[13].Name := 'STextEditorDiffExpandAll';
  DiffViewerResStrings[14].Res := @STextEditorDiffExpandBelow; DiffViewerResStrings[14].Name := 'STextEditorDiffExpandBelow';
  DiffViewerResStrings[15].Res := @STextEditorDiffGotoMoved; DiffViewerResStrings[15].Name := 'STextEditorDiffGotoMoved';
  DiffViewerResStrings[16].Res := @STextEditorDiffGotoMovedHint; DiffViewerResStrings[16].Name := 'STextEditorDiffGotoMovedHint';
  DiffViewerResStrings[17].Res := @STextEditorDiffHideUnchanged; DiffViewerResStrings[17].Name := 'STextEditorDiffHideUnchanged';
  DiffViewerResStrings[18].Res := @STextEditorDiffHideUnchangedHint; DiffViewerResStrings[18].Name := 'STextEditorDiffHideUnchangedHint';
  DiffViewerResStrings[19].Res := @STextEditorDiffIgnore; DiffViewerResStrings[19].Name := 'STextEditorDiffIgnore';
  DiffViewerResStrings[20].Res := @STextEditorDiffIgnoreActive; DiffViewerResStrings[20].Name := 'STextEditorDiffIgnoreActive';
  DiffViewerResStrings[21].Res := @STextEditorDiffIgnoreBlankLines; DiffViewerResStrings[21].Name := 'STextEditorDiffIgnoreBlankLines';
  DiffViewerResStrings[22].Res := @STextEditorDiffIgnoreBlankLinesHint; DiffViewerResStrings[22].Name := 'STextEditorDiffIgnoreBlankLinesHint';
  DiffViewerResStrings[23].Res := @STextEditorDiffIgnoreCase; DiffViewerResStrings[23].Name := 'STextEditorDiffIgnoreCase';
  DiffViewerResStrings[24].Res := @STextEditorDiffIgnoreCaseHint; DiffViewerResStrings[24].Name := 'STextEditorDiffIgnoreCaseHint';
  DiffViewerResStrings[25].Res := @STextEditorDiffIgnoreHint; DiffViewerResStrings[25].Name := 'STextEditorDiffIgnoreHint';
  DiffViewerResStrings[26].Res := @STextEditorDiffIgnoreTrailingWhitespace; DiffViewerResStrings[26].Name := 'STextEditorDiffIgnoreTrailingWhitespace';
  DiffViewerResStrings[27].Res := @STextEditorDiffIgnoreTrailingWhitespaceHint; DiffViewerResStrings[27].Name := 'STextEditorDiffIgnoreTrailingWhitespaceHint';
  DiffViewerResStrings[28].Res := @STextEditorDiffIgnoreWhitespace; DiffViewerResStrings[28].Name := 'STextEditorDiffIgnoreWhitespace';
  DiffViewerResStrings[29].Res := @STextEditorDiffIgnoreWhitespaceHint; DiffViewerResStrings[29].Name := 'STextEditorDiffIgnoreWhitespaceHint';
  DiffViewerResStrings[30].Res := @STextEditorDiffNextChange; DiffViewerResStrings[30].Name := 'STextEditorDiffNextChange';
  DiffViewerResStrings[31].Res := @STextEditorDiffNextChangeHint; DiffViewerResStrings[31].Name := 'STextEditorDiffNextChangeHint';
  DiffViewerResStrings[32].Res := @STextEditorDiffNoDifference; DiffViewerResStrings[32].Name := 'STextEditorDiffNoDifference';
  DiffViewerResStrings[33].Res := @STextEditorDiffPrevChange; DiffViewerResStrings[33].Name := 'STextEditorDiffPrevChange';
  DiffViewerResStrings[34].Res := @STextEditorDiffPrevChangeHint; DiffViewerResStrings[34].Name := 'STextEditorDiffPrevChangeHint';
  DiffViewerResStrings[35].Res := @STextEditorDiffSummary; DiffViewerResStrings[35].Name := 'STextEditorDiffSummary';
  DiffViewerResStrings[36].Res := @STextEditorDiffSummaryMoved; DiffViewerResStrings[36].Name := 'STextEditorDiffSummaryMoved';
  DiffViewerResStrings[37].Res := @STextEditorDiffUIAAdded; DiffViewerResStrings[37].Name := 'STextEditorDiffUIAAdded';
  DiffViewerResStrings[38].Res := @STextEditorDiffUIACurrent; DiffViewerResStrings[38].Name := 'STextEditorDiffUIACurrent';
  DiffViewerResStrings[39].Res := @STextEditorDiffUIAHunk; DiffViewerResStrings[39].Name := 'STextEditorDiffUIAHunk';
  DiffViewerResStrings[40].Res := @STextEditorDiffUIALine; DiffViewerResStrings[40].Name := 'STextEditorDiffUIALine';
  DiffViewerResStrings[41].Res := @STextEditorDiffUIALineRange; DiffViewerResStrings[41].Name := 'STextEditorDiffUIALineRange';
  DiffViewerResStrings[42].Res := @STextEditorDiffUIAModified; DiffViewerResStrings[42].Name := 'STextEditorDiffUIAModified';
  DiffViewerResStrings[43].Res := @STextEditorDiffUIANoLines; DiffViewerResStrings[43].Name := 'STextEditorDiffUIANoLines';
  DiffViewerResStrings[44].Res := @STextEditorDiffUIARemoved; DiffViewerResStrings[44].Name := 'STextEditorDiffUIARemoved';
  DiffViewerResStrings[45].Res := @STextEditorDiffUIASummary; DiffViewerResStrings[45].Name := 'STextEditorDiffUIASummary';
  DiffViewerResStrings[46].Res := @STextEditorDiffUnchangedLines; DiffViewerResStrings[46].Name := 'STextEditorDiffUnchangedLines';
  RegisterLangStrings('Vcl.TextEditor.DiffViewer', DiffViewerResStrings);

finalization
  UnregisterLangStrings(DiffViewerResStrings);

end.
