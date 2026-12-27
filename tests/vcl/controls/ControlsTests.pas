/// <summary>Regressions of the standard controls, one test per defect an application met (2026-12-22).</summary>
unit ControlsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.TypInfo,
  System.Math,
  System.Log,
  System.DialogOwner,
  System.IOUtils,
  System.Lang,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.Imm,
  fpcunit,
  testregistry,
  TestChk,
  TestPictures,
  OwnDesktop,
  Vcl.Menus,
  Vcl.Themes,
  Vcl.Styles,
  Vcl.Ribbon.Theme,
  Vcl.TextEditor,
  Vcl.Graphics,
  Vcl.Direct2D,
  Vcl.Style,
  Vcl.Base.Controls,
  Vcl.Base.Forms,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.DialogFooter,
  Vcl.Frame,
  Vcl.SettingsForm,
  Vcl.FormFile,
  Vcl.FormFile.Design,
  Vcl.Canvas,
  Vcl.Printers,
  Vcl.ActionList,
  Vcl.Panel,
  Vcl.Divider,
  Vcl.Grid,
  Vcl.LogViewer,
  Vcl.Splitter,
  Vcl.Dock.Host,
  Vcl.Dock.Manager,
  Vcl.Dock.Panel,
  Vcl.CheckGroup,
  Vcl.GridStyleRules,
  Vcl.Labels,
  Vcl.Chip,
  Vcl.Knob,
  Vcl.InfoBar,
  Vcl.Edit,
  Vcl.GridPanel,
  Vcl.OtpInput,
  Vcl.Breadcrumb,
  Vcl.CalendarOptions,
  Vcl.MonthCalendar,
  Vcl.DateTimePicker,
  Vcl.Samples.Spin,
  Vcl.DateRangePicker,
  System.Holiday,
  Vcl.PinDialog,
  Vcl.AnimEngine,
  Vcl.UIAProvider,
  Vcl.Memo,
  Vcl.ListBox,
  Vcl.ListView,
  Vcl.TreeView,
  Vcl.Buttons,
  Vcl.ToolButton,
  Vcl.Timers,
  Vcl.Bar,
  Vcl.Bar.Popup,
  Vcl.PopupControl,
  Vcl.PaintBox,
  { before Vcl.ComboBox: its cbs* names are the ones the tests mean }
  Vcl.TitleBarCtrls,
  Vcl.CaptionButton,
  Vcl.ComboBox,
  Vcl.TaskDialog,
  Vcl.Dialogs,
  Vcl.ScrollBox,
  Vcl.ScrollController,
  Vcl.CheckControls,
  Vcl.RadioGroup,
  Vcl.NavView,
  Vcl.UpDown,
  Vcl.RangeControls,
  Vcl.TabControl,
  Vcl.PageControl,
  Vcl.StatusBar,
  Vcl.PrintPreview,
  Vcl.PrintExport,
  Vcl.PrintPdf,
  Vcl.Report,
  Vcl.GridFilterBuilderDlg,
  Vcl.PivotValueDlg,
  Vcl.Shell.ShellCtrls,
  Vcl.Touch.Keyboard,
  Vcl.ImgList,
  Vcl.ButtonTypes,
  System.Variants,
  Vcl.Mask,
  System.Json,
  System.ObjectJson,
  Vcl.Chart,
  Vcl.Svg,
  Vcl.ButtonEdit,
  Vcl.Commands,
  Vcl.CommandManager,
  Vcl.SearchSuggest,
  Vcl.WinXCtrls,
  Vcl.CommandView;
{$ENDREGION}

type
  { an interposer: TEdit extended under its own name, as form units do }
  TEdit = class(Vcl.Edit.TEdit)
  public
    function Extended: Boolean;
  end;

  TInterposedForm = class(TForm)
  published
    Input: TEdit;
  end;

  TControlsTests = class(TTestCase)
  private
    FCloseAsked: Integer;
    procedure CloseAskedAndRefused(Sender: TObject; var CanClose: Boolean);
  protected
    procedure RunBare; override;
  private
    procedure FilterChangedCounted(ASender: TObject);
    procedure VirtualEntryAsked(ASender: TObject; AIndex: Integer; var AEntry: TLogEntry);
    procedure VirtualRangeTold(ASender: TObject; AFirst, ALast: Integer);
    procedure VirtualValuesAsked(ASender: TObject; AColumn: TLogColumn; var AValues: TArray<string>);
    procedure ColumnResizedCounted(ASender: TObject; AColumn: TLogColumn);
  private
    FRuns: Integer;
    FDialog: TForm;
    FKey: Word;
    FTicks: Integer;
    FNavClicks: string;
    procedure NavChosen(ASender: TObject; AItem: TNavItem);
    procedure Counted(ASender: TObject);
    procedure KeepMenuClosed(ASender: TObject; AMousePos: TPoint; var AHandled: Boolean);
    procedure Refuse(ASender: TObject; var AAllowChange: Boolean);
    procedure RefuseEdit(ASender: TObject; AItem: TListItem; var AAllowEdit: Boolean);
    procedure Edited(ASender: TObject; AItem: TListItem; var AText: string);
    procedure NavClicked(ASender: TObject; AItem: TNavItem);
    procedure ActionRuns(Sender: TObject);
    procedure PressKey(Sender: TObject);
    procedure PaintAsksForTheNext(ASender: TObject; ACanvas: TD2DCanvas);
    procedure PaintSlowly(ASender: TObject; ACanvas: TD2DCanvas);
    { in the colour of its Tag }
    procedure PaintPlain(ASender: TObject; ACanvas: TD2DCanvas);
    { a dialog with a list focused, an OK and a Cancel button: what the key closes it with (mrAbort: it did not) }
    function ClosedBy(AFocused: TControlClass; AKey: Word): Integer;
    { events, not tests }
    procedure PathClicked(ASender: TObject; AIndex: Integer; AItem: TBreadcrumbItem);
    procedure RefuseCell(ASender: TObject; AItem: TGridPlacementItem; var AText: string; var AAccept: Boolean);
    { the paths where two JSON objects differ, added to ADifferences }
    procedure JsonDifferences(AFirst, ASecond: TJsonObject; const APath: string; ADifferences: TStrings);
    { a control as JSON, into a new one of its class, and as JSON again: what did not come back the same }
    procedure JsonThereAndBack(AClass: TControlClass; AOptions: TObjectJsonOptions; AChange: Boolean; AReport: TStrings);
  private
    FWheelLog: string;
    FWheelHandles: Boolean;
    FWheelShift: TShiftState;
    FWheelDownShift: TShiftState;
    procedure WheelKeysAsked(Sender: TObject; Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
    procedure WheelKeysWentDown(Sender: TObject; Shift: TShiftState; MousePos: TPoint; var Handled: Boolean);
    procedure WheelAsked(Sender: TObject; Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
    procedure WheelWentDown(Sender: TObject; Shift: TShiftState; MousePos: TPoint; var Handled: Boolean);
    procedure WheelWentUp(Sender: TObject; Shift: TShiftState; MousePos: TPoint; var Handled: Boolean);
    procedure DroppedDown(ASender: TObject);
    procedure ClosedUp(ASender: TObject);
  published
    procedure DataText_KeepsAmpersand;
    procedure Label_AutoSizeFollowsStyle;
    { the label and its parent set the height in turn until the stack was full (2026-12-27) }
    procedure Label_WrappedLeavesTheHeightToItsAlign;
    procedure Panel_ColorIsPainted;
    procedure EditingKeys_AreTheEdits;
    procedure Shortcut_WaitsForTheFocusedEdit;
    procedure Form_MakesTheExtendedClass;
    { each raised on creation: a Delphi .dfm read as a form file (2026-12-22) }
    procedure PrintPreview_HasItsForm;
    procedure FilterBuilder_HasItsForm;
    procedure PivotValueDialog_HasItsForm;
    { a landscape document came out upright (2026-12-22) }
    procedure Print_TurnsThePageAsTheDocumentWants;
    procedure Calendars_ShowTheHolidaysAdded;
    procedure DatePickers_DropTheirWeekOptions;
    procedure DatePicker_DisabledLooksIt;
    { an empty box showed the selected row's color through, and its pale border was lost in it (2026-12-23) }
    procedure Grid_EmptyBoxShowsOnTheSelectedRow;
    procedure Grid_CellHintInsideTheFormIsTakenAway;
    procedure LogViewer_FindGoesDownTheScreen;
    procedure LogViewer_MessageStartsAfterAnEmptyTag;
    procedure LogViewer_HeaderFiltersByLevelAndTag;
    procedure Splitter_CursorFollowsItsSide;
    procedure Dock_HostsOfOneGroupKeepTheirPanels;
    procedure LogViewer_ColumnsAreSizedAtTheHeader;
    { where an entry came from (a program, a file): its own column between the level and the tag, with its filter }
    procedure LogViewer_SourceColumn;
    { the viewer holds no entries: it is told how many there are and asks for the lines it shows }
    procedure LogViewer_VirtualMode;
    procedure PageControl_TabTakesThePagesColor;
    procedure Control_HearsWhenItsParentHides;
    procedure Grid_FooterShowsTheApplicationsText;
    procedure SegmentItems_AreForTheFormFile;
    procedure Bitmap_ReadsAScreenShotsMasks;
    procedure HolidayColor_RedUnlessSet;
    procedure NavView_CompactIgnoresFoldedGroups;
    procedure NavView_FooterItemIsClicked;
    procedure NavView_FocusChoosesNothing;
    procedure UpDown_WritesItsEdit;
    procedure ListBox_FindsAndScrolls;
    procedure ListView_FindsAndScrolls;
    procedure ListView_GroupedItemRect;
    procedure TreeView_FindsSortsAndScrolls;
    procedure Combo_FindsAndDrops;
    procedure Picker_Drops;
    procedure Progress_Steps;
    procedure ScrollBar_SetParams;
    procedure TabControl_HitTest;
    procedure Combo_Sorted;
    procedure ListBox_Sorted;
    procedure ListView_EditsInPlace;
    procedure Pages_AskBeforeChanging;
    procedure Label_Layout;
    procedure NavView_ItemInset;
    procedure NavView_KeyRowFollowsItsItem;
    procedure CheckBox_AlignmentIsStreamed;
    procedure GridPanel_CellsLikeATable;
    procedure GridPanel_ControlStaysInItsCell;
    { a cell with an EditClass makes its editor when it is edited; a control placed before stays (2026-12-24) }
    procedure GridPanel_EditorMadeForTheCell;
    { a press comes while nothing is painted: the items were measured only while the form paints, so none was hit (2026-12-24) }
    procedure Breadcrumb_ClickHitsTheItem;
    procedure Breadcrumb_ShortensToFit;
    { a combo cell: the value picked in its list was taken for the one it began with and dropped; the key that began
      the editing was lost (2026-12-24) }
    procedure Grid_ComboCellTakesTheChoice;
    { the same with the list's own loop running, the keys posted one by one }
    procedure Grid_ComboCellTypedInItsLoop;
    { Korean: a syllable done and the next one begun come in one message - the list opened by the first left the next
      unseen until it closed (2026-12-24) }
    procedure Combo_NextSyllableFilters;
    { Esc in a dialog with the grid focused }
    procedure Grid_EscClosesTheDialog;
    { a modal form ended by a button or Esc without asking OnCloseQuery: what was written was lost (2026-12-24) }
    procedure Modal_AsksBeforeItEnds;
    { a sizable modal form belonged to no window, a dialog over one to the main form: once closed, the main form was in
      front of the dialog that had opened it (2026-12-26) }
    procedure Modal_BelongsToTheWindowItOpensFrom;
    procedure Modal_OverAFormThatStaysOnTop;
    procedure Modal_WhileAnotherProgramIsInFront;
    procedure Modal_StaysWhenItsOwnerGoes;
    { ShowActivated False: the active window stays the active one; the first focus comes with the activation (2026-12-24) }
    procedure Form_ShownWithoutActivating;
    { a '&' that is shown was left out of an AutoSize label's width (2026-12-24) }
    procedure Label_AmpersandWidth;
    procedure MessageDlg_DefaultButton;
    { rows added after it was shown: the automatic width stayed narrower by a scroll bar there is not (2026-12-24) }
    procedure Grid_AutoWidthWithoutAScrollBar;
    procedure NavView_CompactKeysOpenTheSubItems;
    procedure Dialog_HasOneTitleBar;
    procedure Dialog_KeysReachItsButtons;
    procedure Tab_LeavesListsAndMemos;
    procedure ToolBar_LeavesAFormsControlToIt;
    procedure ScrollBox_AtRestPaintsNoMore;
    procedure StatusBar_HiddenProgressPaintsNoMore;
    procedure GroupBox_IsItsParentsColor;
    { a column without a group is one cell of the whole height; a group has a line under its title }
    procedure Grid_HeaderGroups_Lines;
    { rows selected: a cell merged over rows is their label, neither painted nor framed with one of them }
    procedure Grid_RowSelection_LeavesOutRowMerges;
    { a bold cell stays bold when it is selected or merged (2026-12-22) }
    procedure Grid_SelectedCell_KeepsItsFontStyle;
    { the focused row's frame inside the grid's border, whichever edges it has (2026-12-23: the left one was covered) }
    procedure Grid_FocusFrame_InsideTheBorder;
    { Abort says nothing, another exception is told (2026-12-23: the error window for both) }
    procedure Application_AbortIsSilent;
    { a masked PIN is not given to UI Automation (2026-12-23) }
    procedure OtpInput_MaskedValueStaysHidden;
    procedure OtpInput_CharKinds;
    { a Create that calls inherited CreateNew, Delphi's way to a form without a file, came back to itself for ever }
    procedure Form_CreateMayCallCreateNew;
    { an application's own menu spacing and combo line height (2026-12-23: constants) }
    procedure Menu_MetricsSizeTheMenu;
    procedure ToolDropdown_FollowsTheMenuMetrics;
    { the chosen item's handler runs when the dropdown is gone (2026-12-23: a modal window opened in front of it) }
    procedure ToolDropdown_ClosesBeforeTheHandler;
    procedure PinDialog_ChecksAndShakes;
    procedure PinDialog_OptionEnterAndCancel;
    procedure PinDialog_BlocksForAWhile;
    procedure Combo_DropDownItemHeight;
    { neither the program nor SetWindowPos makes the window smaller or larger (2026-12-22: only data) }
    procedure Form_KeepsItsConstraints;
    { a white band on a dialog (2026-12-22) }
    procedure Divider_IsItsParentsColor;
    procedure ControlsText_NeedsNoFiles;
    procedure Downloads_IsTheDownloadsFolder;
    procedure ShellList_ZipIsAFile;
    procedure Dialog_DropsAFreedHostForm;
    procedure Form_DropsAFreedPopupParent;
    procedure PageControl_ToolbarItemDropsAFreedMenu;
    procedure Paint_AskedForWhilePaintingLetsTheRestRun;
    { a frame that takes longer than a timer's interval was always due again: ProcessMessages did not return }
    procedure Paint_SlowFramesLetProcessMessagesReturn;
    { with the display off, or the window minimized or on a locked screen: painted all the same, for PrintWindow, but
      an animation only some times a second; what changed meanwhile is there afterwards (2026-12-28) }
    procedure Paint_UnseenWindowIsPrintedAndSaved;
    procedure Paint_FirstUnseenFrameIsNotLost;
    procedure Paint_UnseenAnimationIsSlow;
    { the on-screen keyboard composes Korean by itself: its keys pressed one by one }
    procedure VirtualKeyboard_TypesKoreanAndEnglish;
    procedure VirtualKeyboard_MaxLengthAndPassword;
    procedure Button_ConfirmNeedsASecondPress;
    procedure Ported_DelphiVirtualsAreCalled;
    { what the Delphi converter asked for (2026-12-25) }
    procedure Button_WordWrapBreaksTheCaption;
    procedure SpeedButton_IconPositionPlacesThePicture;
    procedure Menu_ItemsHavePictures;
    procedure Picker_TellsDropDownAndCloseUp;
    procedure Wheel_DownAndUpComeAfterAnUnhandledWheel;
    procedure Form_AlphaBlendMakesTheWindowLayered;
    procedure Form_BorderlessHasNoCaption;
    procedure Ported_DelphiNamesOfTheAncestors;
    procedure Tree_ExpandMenuJoinsTheApplicationsMenu;
    procedure Settings_CategoriesAreFrames;
    { a control's published properties as JSON (System.ObjectJson) and into another: the same control again }
    procedure Json_ControlsThereAndBack;
    procedure Json_ColorsAreWrittenAsColors;
    procedure Json_ApplyUpdatesAControlOnce;
    { what an application had written for itself (2026-12-25) }
    procedure Grid_ComboPickCommitsAtOnce;
    procedure Grid_ChecksRememberedByKey;
    { CM_TEXTCHANGED answered without inherited, as old components do: the caption is still theirs }
    procedure Caption_KnownWithoutTheMessage;
    { the same for what is measured with the font or taken from the color }
    procedure Metrics_KnownWithoutTheMessage;
    procedure Print_SavesAPdfWithoutADialog;
    procedure Dialog_ValidatesBeforeItAccepts;
    { a part's own Hint is its tooltip (2026-12-25) }
    procedure StatusBar_PanelHintIsItsTooltip;
    procedure Parts_HintIsTheirTooltip;
    procedure Icons_HeartIsRegistered;
    { a full SVG drew currentColor black whatever colour it was asked in, and a disabled colour icon stayed sharp
      (2026-12-26) }
    procedure Icons_CurrentColorFollowsTheDrawColor;
    procedure Icons_FixedColorsKeepOneBuffer;
    procedure Icons_DisabledColorIconIsFaint;
    procedure Caption_DisabledColorIconIsFaint;
    { a required date or memo looked like any other field; the picker's error was a square over its round border
      (2026-12-25) }
    procedure Picker_RequiredIsAskedWhenEmpty;
    procedure Inputs_RequiredAndErrorBordersAreTheEdits;
    { the room around a memo's text was 8 and 4 for ever: a cell's editor had to be cut to fit by a panel (2026-12-26) }
    procedure Memo_ContentPaddingPlacesTheText;
    procedure Memo_ContentPaddingIsWrittenWhenChanged;
    { the command palette: Korean initials found nothing, the category was a piece of the command's name and a
      description was not drawn (2026-12-26) }
    procedure CommandView_FindsByKoreanInitials;
    procedure CommandView_RanksTypedBeforeInitials;
    procedure CommandView_CategoryIsTheCommands;
    procedure CommandView_DetailBesideTheCaption;
    procedure TreeView_FilterFindsByKoreanInitials;
    { the palette's list was a window of its own that never got a place: up, and nothing on the screen }
    procedure CommandView_ListIsDrawnInTheWindow;
    { the window buttons' glyphs grew with a taller caption bar; the application icon's button had no name, and the
      names were of the language the bar was made in (2026-12-26) }
    procedure CaptionBar_GlyphsKeepTheirSizeInATallerBar;
    procedure CaptionBar_ButtonsHaveNames;
    { the button of the application's icon did nothing: the window's menu on a click, closing on a double click, as
      the icon of a Windows title bar (2026-12-26) }
    procedure CaptionBar_IconOpensTheSystemMenu;
    procedure CaptionBar_TitleStartsAfterTheMenuBar;
    procedure CaptionBar_IconClosesOnADoubleClick;
    { Ctrl+wheel came as a plain wheel: the keys of the window's message were dropped on the way to the control
      (2026-12-26) }
    procedure Wheel_KeysOfTheMessageReachTheControl;
    procedure Wheel_CtrlZoomsTheEditor;
    { a tool bar item's hover was the bar's own color in the light scheme (2026-12-26) }
    procedure Theme_StateColorsDifferFromTheirSurface;
    procedure Theme_StateTokensExist;
    { Ctrl++ drew as [Ctrl][ ][ ]: a + that is the key's name (2026-12-26) }
    procedure Shortcut_PlusIsAKeyToo;
    { Images and ImageIndex were in the form file and on no button: a tool button, an image button, a split button and
      an item of the tool bar drew IconName only (2026-12-26) }
    procedure ToolButton_DrawsTheImageOfItsList;
    procedure ToolButton_TakesTheImagesOfItsBar;
    procedure ImageIndex_IsDrawnByTheOtherButtons;
    procedure ButtonCaption_TakesThePaddingBeforeAnEllipsis;
    { an action's ImageIndex reached TButton only, and there every change of the action put it over the button's own
      (2026-12-26) }
    procedure Action_GivesTheButtonsItsImage;
    procedure Action_GivesTheMenuItemItsImage;
    { the glyph had a place in the width and was not drawn (2026-12-26) }
    procedure ToolButton_DrawsItsGlyph;
    procedure StatusPanel_DrawsTheImageOfItsBar;
    procedure ToolItem_FoldedKeepsItsImage;
    procedure SvgPixels_TransparentCellsAreNotWritten;
    procedure SvgPixels_FewCellsStayRectangles;
    procedure SvgPixels_ManyCellsBecomeOnePicture;
    procedure SvgPixels_SmoothIsAPicture;
    procedure SvgImage_DataIsWrittenOnce;
    procedure SvgImage_SharpWhenEnlarged;
    procedure SvgImage_SharpUnderAScale;
    procedure GlowText_LightAroundTheLetters;
    procedure GlowText_OnALightGround;
    procedure GlowText_BadValuesLeaveTheText;
    procedure GlowText_BlursOnceForAllColours;
    procedure GlowText_CacheHasALimit;
    procedure GlowText_FollowsTheScale;
    procedure GlowText_LinesClipAndOpacity;
    procedure GlowText_LostDevice;
    procedure GlowText_OnPaperAndInSvg;
    procedure Shadow_SharesTheBlur;
    procedure Svg_FitTextLength;
    procedure Suggest_AtAPoint;
  end;

implementation

type
  TListViewAccess = class(TListView);
  TListBoxAccess = class(TListBox);
  TTreeViewAccess = class(TTreeView);
  TMemoAccess = class(TMemo);
  TPanelAccess = class(TPanel);
  TGroupBoxAccess = class(TGroupBox);
  TCaptionBarButtonAccess = class(TCaptionBarButton);
  TCaptionBarAccess = class(TCaptionBar);

function TEdit.Extended: Boolean;
begin
  Result := True;
end;

{ keys, menus and focus: whoever sits at the keyboard would have a hand in them }
procedure TControlsTests.RunBare;
const
  INPUT_TESTS =
    'Tab_LeavesListsAndMemos,' +
    'Shortcut_WaitsForTheFocusedEdit,' +
    'NavView_CompactIgnoresFoldedGroups,' +
    'NavView_CompactKeysOpenTheSubItems,' +
    'NavView_FocusChoosesNothing,' +
    'NavView_KeyRowFollowsItsItem,' +
    'Grid_ComboCellTakesTheChoice,' +
    'Grid_ComboCellTypedInItsLoop,' +
    'Grid_ComboPickCommitsAtOnce,' +
    'Grid_EscClosesTheDialog,' +
    'MessageDlg_DefaultButton,' +
    'GridPanel_EditorMadeForTheCell';
begin
  if not RanOnOwnDesktop(Self, INPUT_TESTS) then
    inherited RunBare;
end;

procedure TControlsTests.ActionRuns(Sender: TObject);
begin
  Inc(FRuns);
end;

procedure TControlsTests.PressKey(Sender: TObject);
begin
  Inc(FTicks);
  if FTicks = 1 then
    PostMessage(FDialog.Handle, WM_KEYDOWN, FKey, 1)
  else if FTicks > 5 then
    FDialog.ModalResult := mrAbort;
end;

function TControlsTests.ClosedBy(AFocused: TControlClass; AKey: Word): Integer;
begin
  FDialog := TForm.CreateNew(nil);
  try
    FDialog.SetBounds(0, 0, 300, 240);
    var Focused := AFocused.Create(FDialog) as TWinControl;
    Focused.Parent := FDialog;
    Focused.SetBounds(8, 8, 200, 100);
    var Accept := TButton.Create(FDialog);
    Accept.Parent := FDialog;
    Accept.SetBounds(8, 150, 80, 28);
    Accept.Default := True;
    Accept.ModalResult := mrOk;
    var Cancel := TButton.Create(FDialog);
    Cancel.Parent := FDialog;
    Cancel.SetBounds(100, 150, 80, 28);
    Cancel.Cancel := True;
    Cancel.ModalResult := mrCancel;
    FDialog.ActiveControl := Focused;
    FKey := AKey;
    FTicks := 0;
    var Timer := TTimer.Create(FDialog);
    Timer.Interval := 50;
    Timer.OnTimer := PressKey;
    Timer.Enabled := True;
    Result := FDialog.ShowModal;
  finally
    FDialog.Free;
  end;
end;

procedure TControlsTests.Dialog_KeysReachItsButtons;
begin
  Chk.AreEqual(mrCancel, ClosedBy(TEdit, VK_ESCAPE), 'Esc in an edit');
  Chk.AreEqual(mrCancel, ClosedBy(TListBox, VK_ESCAPE), 'Esc in a list box');
  Chk.AreEqual(mrCancel, ClosedBy(TListView, VK_ESCAPE), 'Esc in a list view');
  Chk.AreEqual(mrCancel, ClosedBy(TTreeView, VK_ESCAPE), 'Esc in a tree');
  Chk.AreEqual(mrOk, ClosedBy(TListBox, VK_RETURN), 'Enter in a list box');
end;

{ The keys the user holds are kept out: with Shift down (someone typing beside the test) Tab goes the other way. Nor
  unattended (as an earlier test may have left it): then a key message taken for a device's is dropped. }
procedure TControlsTests.Tab_LeavesListsAndMemos;
var
  NoKeys: TKeyboardState;
begin
  var WasUnattended := Application.Unattended;
  Application.Unattended := False;
  var Host := TForm.CreateNew(nil);
  try
    var List := TListBox.Create(Host);
    List.Parent := Host;
    var Notes := TMemo.Create(Host);
    Notes.Parent := Host;
    var Input := TEdit.Create(Host);
    Input.Parent := Host;
    Host.Show;
    List.SetFocus;
    { this thread's view of the keys only; showing the window took over what is held }
    FillChar(NoKeys, SizeOf(NoKeys), 0);
    SetKeyboardState(NoKeys);
    SendMessage(Host.Handle, WM_KEYDOWN, VK_TAB, 1);
    Chk.IsTrue(Notes.Focused, 'from the list to the memo');
    SendMessage(Host.Handle, WM_KEYDOWN, VK_TAB, 1);
    Chk.IsTrue(Input.Focused, 'from the memo to the edit');
    Notes.WantTabs := True;
    Notes.SetFocus;
    SendMessage(Host.Handle, WM_KEYDOWN, VK_TAB, 1);
    Chk.IsTrue(Notes.Focused, 'a memo that wants tabs keeps them');
  finally
    Host.Free;
    Application.Unattended := WasUnattended;
  end;
end;

procedure TControlsTests.Dialog_HasOneTitleBar;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.BorderStyle := bsDialog;
    Host.SetBounds(0, 0, 320, 200);
    var ContentHeight := Host.ClientHeight;
    Host.Show;
    var Frame: TRect;
    GetWindowRect(Host.Handle, Frame);
    var Origin := Host.ClientToScreen(Point(0, 0));
    Chk.IsTrue(Host.ClientOrigin = Origin, 'ClientOrigin');
    var System_ := Origin.Y - Frame.Top > GetSystemMetrics(SM_CYCAPTION) div 2;
    var Own := Assigned(Host.TitleBar);
    Chk.IsTrue(System_ <> Own, Format('one title bar (Windows'' %s, its own %s)', [BoolToStr(System_, True), BoolToStr(Own, True)]));
    var OwnHeight := 0;
    if Own then
      OwnHeight := Round(Host.TitleBar.Height);
    Chk.IsTrue(Abs(Host.ClientHeight - OwnHeight - ContentHeight) <= 1, Format('the content keeps its room (%d - %d, was %d)',
      [Host.ClientHeight, OwnHeight, ContentHeight]));
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.DataText_KeepsAmpersand;
begin
  var Canvas := TD2DCanvas.Create;
  try
    Canvas.SetFont('Segoe UI', 9);
    var Marked := Canvas.TextWidth('a & b.txt');
    Canvas.LiteralText := True;
    Chk.IsTrue(Canvas.TextWidth('a & b.txt') > Marked + 3, 'literal text keeps the & a caption drops');
  finally
    Canvas.Free;
  end;

  var Host := TForm.CreateNew(nil);
  try
    var List := TListViewAccess.Create(Host);
    var Box := TListBoxAccess.Create(Host);
    var Tree := TTreeViewAccess.Create(Host);
    var Notes := TMemoAccess.Create(Host);
    var Panel := TPanelAccess.Create(Host);
    Chk.IsTrue(List.DrawsLiteralText and Box.DrawsLiteralText and Tree.DrawsLiteralText, 'lists and trees draw data');
    Chk.IsTrue(Notes.DrawsLiteralText, 'a memo draws what is typed');
    Chk.IsFalse(Panel.DrawsLiteralText, 'a panel draws a caption');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Label_AutoSizeFollowsStyle;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Plain := TLabel.Create(Host);
    Plain.Parent := Host;
    Plain.Caption := '최근 파일';
    var Styled := TLabel.Create(Host);
    Styled.Parent := Host;
    Styled.Caption := '최근 파일';
    Styled.Style := 'font-size: 24px';
    Chk.IsTrue(Styled.Width > Plain.Width * 3 div 2, Format('wide enough (%d, plain %d)', [Styled.Width, Plain.Width]));
    Chk.IsTrue(Styled.Height > Plain.Height * 3 div 2, Format('tall enough (%d, plain %d)', [Styled.Height, Plain.Height]));
    Styled.Style := '';
    Chk.AreEqual(Plain.Width, Styled.Width, 'back to the font''s size');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Label_WrappedLeavesTheHeightToItsAlign;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 400, 300);
    var Box := TPanel.Create(Host);
    Box.Parent := Host;
    Box.SetBounds(0, 0, 300, 44);
    Box.Padding.Top := 8;
    Box.Padding.Bottom := 8;
    for var Placed in [alClient, alLeft, alRight] do
    begin
      var Text := TLabel.Create(Host);
      try
        Text.Parent := Box;
        Text.Width := 120;
        Text.WordWrap := True;
        Text.Caption := 'one line';
        Text.Align := Placed;
        var Filled := Text.Height;
        Text.Caption := 'enough words to be broken into several lines, more than the panel has room for';
        Chk.AreEqual(Filled, Text.Height, 'the panel sets the height');
        Box.Height := 60;
        Chk.AreEqual(Filled + 16, Text.Height, 'and changes it');
        Box.Height := 44;
      finally
        Text.Free;
      end;
    end;

    { the height is the label's own at the top }
    var Top := TLabel.Create(Host);
    Top.Parent := Host;
    Top.Align := alTop;
    Top.WordWrap := True;
    Top.Caption := 'one line';
    var OneLine := Top.Height;
    Top.Caption := 'one' + #10 + 'two' + #10 + 'three';
    Chk.IsTrue(Top.Height > OneLine * 2, Format('grows with its lines (%d, one line %d)', [Top.Height, OneLine]));
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Panel_ColorIsPainted;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Panel := TPanelAccess.Create(Host);
    Panel.Parent := Host;
    Chk.IsTrue(Panel.UseThemeColor, 'the theme''s color until one is set');
    Panel.Color := clRed;
    Chk.IsFalse(Panel.UseThemeColor, 'a color set is kept');
    var Painted: TColor;
    Chk.IsTrue(ResolveStyleColor(Panel.ResolvedStyle(ssNormal).Bg, Panel.Color, Painted), 'a background is painted');
    Chk.AreEqual(Integer(clRed), Integer(Painted), 'the color set is the one painted');
    Panel.ThemeChanged;
    Chk.AreEqual(Integer(clRed), Integer(Panel.Color), 'a theme change keeps it');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.EditingKeys_AreTheEdits;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Input := TEdit.Create(Host);
    var Notes := TMemo.Create(Host);
    Chk.IsTrue(Input.EditsWithKey(VK_DELETE, []), 'Del');
    Chk.IsTrue(Input.EditsWithKey(Ord('C'), [ssCtrl]), 'Ctrl+C');
    Chk.IsTrue(Input.EditsWithKey(Ord('A'), []), 'a character');
    Chk.IsFalse(Input.EditsWithKey(VK_F5, []), 'F5 is the form''s');
    Chk.IsFalse(Input.EditsWithKey(Ord('S'), [ssCtrl]), 'Ctrl+S is the form''s');
    Chk.IsFalse(Input.EditsWithKey(VK_RETURN, []), 'Enter is not a one-line edit''s');
    Chk.IsFalse(Input.EditsWithKey(Ord('C'), [ssCtrl, ssAlt]), 'Ctrl+Alt+C is the form''s');
    Chk.IsTrue(Notes.EditsWithKey(VK_RETURN, []), 'Enter is a memo''s');
    Input.ReadOnly := True;
    Chk.IsFalse(Input.EditsWithKey(VK_DELETE, []), 'Del does nothing in a read-only edit');
    Chk.IsTrue(Input.EditsWithKey(Ord('C'), [ssCtrl]), 'copying still does');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Shortcut_WaitsForTheFocusedEdit;

  procedure Press(AForm: TForm; AKey: Word);
  begin
    PostMessage(AForm.Handle, WM_KEYDOWN, AKey, 1);
    Application.ProcessMessages;
  end;

begin
  Application.Unattended := True;
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 300, 200);
    var Actions := TActionList.Create(Host);
    for var Key in [VK_DELETE, VK_F5] do
    begin
      var Action := TAction.Create(Host);
      Action.ActionList := Actions;
      Action.ShortCut := Key;
      Action.OnExecute := ActionRuns;
    end;
    var Input := TEdit.Create(Host);
    Input.Parent := Host;
    Input.Text := 'abc';
    var List := TListBox.Create(Host);
    List.Parent := Host;
    List.Top := 60;
    Host.Show;
    SetActiveWindow(Host.Handle);
    Host.ActiveControl := Input;
    Input.SelStart := 0;
    FRuns := 0;
    Press(Host, VK_DELETE);
    Chk.AreEqual(0, FRuns, 'Del in the edit runs no action');
    Chk.AreEqual('bc', Input.Text, 'it deletes a character');
    Press(Host, VK_F5);
    Chk.AreEqual(1, FRuns, 'F5 runs its action');
    Host.ActiveControl := List;
    Press(Host, VK_DELETE);
    Chk.AreEqual(2, FRuns, 'Del in the list runs its action');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Form_MakesTheExtendedClass;
begin
  RegisterClasses([Vcl.Edit.TEdit]);
  RegisterFormText(TInterposedForm, 'format 1' + LineEnding + 'form InterposedForm: TInterposedForm {' + LineEnding +
    '  Input: TEdit {' + LineEnding + '    Text = "x"' + LineEnding + '  }' + LineEnding + '}' + LineEnding,
    'Interposed.form');
  var Made := TInterposedForm.Create(nil);
  try
    { the constructor loads the registered form }
    Chk.IsNotNull(Made.Input, 'the field is set');
    Chk.IsTrue(Made.Input.ClassType = TEdit, 'the unit''s own TEdit, not the one it extends');
  finally
    Made.Free;
  end;
end;

{ bsNone, before the window exists and on a window that has a caption: the client area is the whole window }
procedure TControlsTests.Form_BorderlessHasNoCaption;

  function HasCaption(AForm: TForm): Boolean;
  begin
    Result := GetWindowLongPtrW(AForm.Handle, GWL_STYLE) and WS_CAPTION = WS_CAPTION;
  end;

  procedure ClientIsTheWindow(AForm: TForm; const AWhen: string);
  begin
    var Outer := Default(TRect);
    var Inner := Default(TRect);
    GetWindowRect(AForm.Handle, Outer);
    GetClientRect(AForm.Handle, Inner);
    Chk.AreEqual(Outer.Right - Outer.Left, Inner.Right, AWhen + ': width');
    Chk.AreEqual(Outer.Bottom - Outer.Top, Inner.Bottom, AWhen + ': height');
  end;

begin
  var Form := TForm.CreateNew(nil);
  try
    Form.BorderStyle := bsNone;
    Form.HandleNeeded;
    Chk.IsFalse(HasCaption(Form), 'made borderless');
    ClientIsTheWindow(Form, 'made borderless');
  finally
    Form.Free;
  end;

  Form := TForm.CreateNew(nil);
  try
    Form.HandleNeeded;
    Chk.IsTrue(HasCaption(Form), 'an ordinary form has its caption');
    Form.BorderStyle := bsNone;
    Chk.IsFalse(HasCaption(Form), 'changed to borderless');
    ClientIsTheWindow(Form, 'changed to borderless');
    Form.BorderStyle := bsSizeable;
    Chk.IsTrue(HasCaption(Form), 'and back');
  finally
    Form.Free;
  end;
end;

{ a control the form owns, put on a tool bar: the form frees it before the bar, the bar not once more }
procedure TControlsTests.ToolBar_LeavesAFormsControlToIt;
begin
  var Form := TForm.CreateNew(nil);
  var Bar := TToolBar.Create(Form);
  Bar.Parent := Form;
  var Input := TEdit.Create(Form);
  Bar.AddControlHost(Input, 100);
  Form.Free;

  { the other order: the bar first, its control with it }
  Form := TForm.CreateNew(nil);
  Input := TEdit.Create(Form);
  Bar := TToolBar.Create(Form);
  Bar.Parent := Form;
  Bar.AddControlHost(Input, 100);
  Form.Free;
end;

{ a box with both bars, left alone: its painting asked for itself again and again (2026-12-22), and the posted
  paints kept the mouse's input waiting }
{ how often the window is painted meanwhile }
function PaintsIn(AMilliseconds: Cardinal): Integer;
begin
  Result := 0;
  var Until_ := GetTickCount64 + AMilliseconds;
  var Message := Default(TMsg);
  while GetTickCount64 < Until_ do
    if PeekMessage(Message, 0, 0, 0, PM_REMOVE) then
    begin
      { WM_UI_PAINT }
      if Message.message = WM_APP + 1 then
        Inc(Result);
      TranslateMessage(Message);
      DispatchMessage(Message);
    end
    else
      Sleep(1);
end;

{ Everything posted or queued so far has been done, and what that posted in its turn. In place of a wait for so many
  milliseconds: one paint of a busy machine took longer (46 to 63 ms, measured 2026-12-26) and the message behind it
  was not taken yet - what should happen had not, and what should not happen had not been given the chance. }
procedure HandlePosted;
begin
  for var Round_ := 1 to 2 do
  begin
    { queued last, so what was queued before it has run }
    var Passed := False;
    TThread.ForceQueue(nil,
      procedure
      begin
        Passed := True;
      end);
    Chk.IsTrue(Application.PumpUntil(
      function: Boolean
      begin
        Result := Passed;
      end, 10000), 'the queue is served');
  end;
end;

{ a panel hidden with the control it holds: given a width below zero at every paint, it asked for the next one }
procedure TControlsTests.StatusBar_HiddenProgressPaintsNoMore;
begin
  Application.Unattended := True;
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 400, 200);
    var Bar := TStatusBar.Create(Host);
    Bar.Parent := Host;
    Bar.Align := alBottom;
    var Cell := Bar.Panels.Add('progress');
    Cell.Kind := spkProgress;
    Cell.Visible := False;
    Host.Show;
    PaintsIn(1000);
    var Paints := PaintsIn(1000);
    Chk.IsTrue(Paints <= 5, Format('%d paints in a second at rest', [Paints]));
    Chk.IsFalse(Cell.Progress.Visible, 'hidden with its panel');

    Cell.Visible := True;
    PaintsIn(300);
    Chk.IsTrue(Cell.Progress.Visible and (Cell.Progress.Width > 0), 'shown with its panel');
    Paints := PaintsIn(1000);
    Chk.IsTrue(Paints <= 5, Format('%d paints in a second at rest, shown', [Paints]));
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.ScrollBox_AtRestPaintsNoMore;
begin
  Application.Unattended := True;
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 300, 200);
    var Box := TScrollBox.Create(Host);
    Box.ScrollBarVisible := sbvBoth;
    Box.Parent := Host;
    Box.SetBounds(10, 10, 200, 120);
    var Content := TPanel.Create(Host);
    Content.Parent := Box;
    Content.SetBounds(0, 0, 600, 900);
    Host.Show;
    PaintsIn(1500);
    Chk.AreEqual(3, Box.ControlCount, 'the content and both bars');
    var Paints := PaintsIn(1000);
    Chk.IsTrue(Paints <= 5, Format('%d paints in a second at rest', [Paints]));

    { the bars stay over the content, and follow the box }
    Chk.IsTrue(Box.Controls[Box.ControlCount - 1] <> Content, 'a bar is over the content');
    Content.BringToFront;
    Box.SetBounds(10, 10, 240, 150);
    PaintsIn(500);
    Chk.IsTrue(Box.Controls[0] = Content, 'the content under the bars again');
    var Rightmost := 0;
    for var I := 1 to Box.ControlCount - 1 do
      Rightmost := Max(Rightmost, Round(Box.Controls[I].Left + Box.Controls[I].Width));
    Chk.IsTrue(Abs(Rightmost - Box.ClientWidth) <= 2, Format('the bar at the right edge: %d of %d', [Rightmost, Round(Box.ClientWidth)]));
  finally
    Host.Free;
  end;
end;

{ a group box and a radio group with no color of their own: the parent's, not the theme's }
procedure TControlsTests.Grid_HeaderGroups_Lines;
const
  Titles: array[0..3] of string = ('A', 'B', 'C', 'D');
  Groups: array[0..3] of string = ('', 'G', 'G', '');
begin
  var Picture := PictureFile('gridgroups.bmp');
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  try
    Host.SetBounds(0, 0, 500, 200);
    var Grid := TGrid.Create(Host);
    Grid.Parent := Host;
    Grid.Align := alClient;
    Grid.Options := [goGridLines];
    Grid.HeaderHeight := 48;
    for var I := 0 to 3 do
    begin
      var Column := Grid.Columns.Add;
      Column.Title := Titles[I];
      Column.Width := 100;
      Column.HeaderGroup := Groups[I];
    end;
    Host.Show;
    Application.ProcessMessages;
    Host.SaveScreenshot(Picture);
    Shot.LoadFromFile(Picture);

    var Factor := Shot.Width / Host.ClientWidth;
    { the grid's frame, at most a pixel or two: a line is looked for around its place }
    var LineAt := function(X, Y: Integer; AAcross: Boolean): Boolean
      begin
        Result := False;
        var Plain := Shot.Canvas.Pixels[Round(10 * Factor), Round(6 * Factor)];
        for var I := -3 to 3 do
        begin
          var PixelX := Round(X * Factor) + (if AAcross then 0 else I);
          var PixelY := Round(Y * Factor) + (if AAcross then I else 0);
          if Shot.Canvas.Pixels[PixelX, PixelY] <> Plain then
            Result := True;
        end;
      end;
    Chk.IsTrue(LineAt(100, 8, False), 'the first column''s right side goes to the top');
    Chk.IsTrue(LineAt(400, 8, False), 'the last column''s too');
    { above the title, which is centered there }
    Chk.IsFalse(LineAt(200, 3, False), 'no line through a group''s cell');
    Chk.IsTrue(LineAt(200, 36, False), 'its columns divided under it');
    Chk.IsTrue(LineAt(130, 24, True), 'a line under the group''s title');
    Chk.IsTrue(LineAt(270, 24, True), 'over its whole width');
    Chk.IsFalse(LineAt(30, 24, True), 'none through a column without a group');
    Chk.IsFalse(LineAt(330, 24, True), 'nor through the last one');
  finally
    Shot.Free;
    Host.Free;
    if TFile.Exists(Picture) then
      TFile.Delete(Picture);
  end;
end;

procedure TControlsTests.Grid_RowSelection_LeavesOutRowMerges;
begin
  var Picture := PictureFile('gridmerge.bmp');
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  try
    Host.SetBounds(0, 0, 400, 260);
    var Grid := TGrid.Create(Host);
    Grid.Parent := Host;
    Grid.Align := alClient;
    Grid.Options := [];
    Grid.SelectionMode := smRow;
    for var I := 0 to 2 do
      Grid.Columns.Add.Width := 100;
    Grid.RowCount := 5;
    { rows 1 to 3 of the first column }
    Grid.MergeCells(0, 1, 1, 3);
    Host.Show;

    for var Chosen := 1 to 3 do
    begin
      Grid.Row := Chosen;
      Application.ProcessMessages;
      Host.SaveScreenshot(Picture);
      Shot.LoadFromFile(Picture);
      var Factor := Shot.Width / Host.ClientWidth;
      var Pixel := function(AX, AY: Integer): TColor
        begin
          Result := Shot.Canvas.Pixels[Round(AX * Factor), Round(AY * Factor)];
        end;
      var Plain := Pixel(250, Grid.CellRect(1, 4).Top + 8);
      Chk.IsTrue(Pixel(150, Grid.CellRect(1, Chosen).Top + 8) <> Plain, Format('row %d: selected', [Chosen]));
      { the label: every pixel down the merged cell, its text is empty }
      for var Y := Grid.CellRect(1, 1).Top + 2 to Grid.CellRect(1, 3).Bottom - 3 do
        Chk.AreEqual(Integer(Plain), Integer(Pixel(50, Y)), Format('row %d: the merged cell at %d', [Chosen, Y]));
    end;
  finally
    Shot.Free;
    Host.Free;
    if TFile.Exists(Picture) then
      TFile.Delete(Picture);
  end;
end;

type
  TExceptionCounter = class
    Told: string;
    procedure Tell(ASender: TObject; AException: Exception);
  end;

procedure TExceptionCounter.Tell(ASender: TObject; AException: Exception);
begin
  Told := Told + AException.ClassName + ' ';
end;

type
  { reads an open menu's place and closes it: a menu's loop runs until then }
  TMenuMeasure = class
    Place: TRect;
    procedure Tick(ASender: TObject);
  end;

procedure TMenuMeasure.Tick(ASender: TObject);
begin
  if not HasActivePopup then
    Exit;
  Place := ActivePopupScreenRect;
  CloseAllBarPopups;
end;

procedure TControlsTests.Menu_MetricsSizeTheMenu;
begin
  var Host := TForm.CreateNew(nil);
  var Measure := autofree TMenuMeasure.Create;
  var Kept := MenuMetrics;
  try
    var Menu := TPopupMenu.Create(Host);
    for var I := 1 to 3 do
      Menu.Items.Add.Caption := 'Item ' + IntToStr(I);
    Menu.Items[2].SubCaption := 'its second line';
    var Clock := TTimer.Create(Host);
    Clock.Interval := 50;
    Clock.OnTimer := Measure.Tick;

    Menu.Popup(100, 100);
    var Before := Measure.Place;
    MenuMetrics.ItemHeight := 32;
    MenuMetrics.PaddingH := 12;
    Menu.Popup(100, 100);
    var Wider := Measure.Place;
    MenuMetrics.MinWidth := 400;
    Menu.Popup(100, 100);
    var Widest := Measure.Place;

    var Scale := Screen.PixelsPerInch / 96;
    Chk.IsTrue(Before.Height > 0, 'the menu opened');
    Chk.IsTrue(Abs(Wider.Height - Before.Height - 18 * Scale) <= 3, Format('three lines 6 higher: %d, %d', [Before.Height, Wider.Height]));
    Chk.IsTrue(Abs(Wider.Width - Before.Width - 12 * Scale) <= 2, Format('6 more on both sides: %d, %d', [Before.Width, Wider.Width]));
    Chk.IsTrue(Abs(Widest.Width - 400 * Scale) <= 2, Format('the least width: %d', [Widest.Width]));
  finally
    MenuMetrics := Kept;
    Host.Free;
  end;
end;

procedure TControlsTests.ToolDropdown_FollowsTheMenuMetrics;
begin
  var Host := TForm.CreateNew(nil);
  var Kept := MenuMetrics;
  try
    var Bar := TToolBar.Create(Host);
    Bar.Parent := Host;
    var Item := Bar.Items.Add as TToolItem;
    Item.ItemType := tisDropdown;
    Item.SubItems.Add.Caption := 'One';
    Item.SubItems.Add.Caption := 'Two';

    var Height := 0;
    var Width := 0;
    var Padding := 0;
    var Ppi := 96;
    PopupDriver := procedure(APopup: TPopupControl)
      begin
        for var I := 0 to APopup.ControlCount - 1 do
          if APopup.Controls[I] is TListBox then
          begin
            var List := TListBox(APopup.Controls[I]);
            Height := List.ItemHeight;
            Width := List.Width;
            Padding := List.TextPadding;
            Ppi := List.CurrentPPI;
          end;
      end;

    Item.ShowDropdown;
    Chk.AreEqual(MulDiv(24, Ppi, 96), Height, 'the usual line');
    Chk.AreEqual(8, Padding, 'the usual padding');

    MenuMetrics.ItemHeight := 32;
    MenuMetrics.PaddingH := 12;
    MenuMetrics.MinWidth := 200;
    Item.ShowDropdown;
    Chk.AreEqual(MulDiv(32, Ppi, 96), Height, 'the line');
    Chk.AreEqual(12, Padding, 'the padding');
    Chk.IsTrue(Width >= MulDiv(200, Ppi, 96) - 2, Format('the least width: %d', [Width]));
  finally
    PopupDriver := nil;
    MenuMetrics := Kept;
    Host.Free;
  end;
end;

type
  TDropdownPick = class
    Picked: Boolean;
    PickedInside: Boolean;
    Inside: Boolean;
    procedure Click(ASender: TObject);
  end;

procedure TDropdownPick.Click(ASender: TObject);
begin
  Picked := True;
  PickedInside := Inside;
end;

procedure TControlsTests.ToolDropdown_ClosesBeforeTheHandler;
begin
  var Host := TForm.CreateNew(nil);
  var Pick := autofree TDropdownPick.Create;
  try
    var Bar := TToolBar.Create(Host);
    Bar.Parent := Host;
    var Item := Bar.Items.Add as TToolItem;
    Item.ItemType := tisDropdown;
    Item.SubItems.Add.Caption := 'One';
    var Second := Item.SubItems.Add;
    Second.Caption := 'Two';
    Second.OnClick := Pick.Click;

    PopupDriver := procedure(APopup: TPopupControl)
      begin
        Pick.Inside := True;
        for var I := 0 to APopup.ControlCount - 1 do
          if APopup.Controls[I] is TListBox then
          begin
            var List := TListBox(APopup.Controls[I]);
            List.OnSelect(List, 1);
          end;
        Pick.Inside := False;
      end;
    Item.ShowDropdown;
    Chk.IsTrue(Pick.Picked, 'the handler ran');
    Chk.IsTrue(not Pick.PickedInside, 'after the dropdown');
  finally
    PopupDriver := nil;
    Host.Free;
  end;
end;

type
  { drives an open TPinDialog from its own modal loop: a step every 30 ms, given up after about ten seconds }
  TPinDriver = class
    Step: TProc<TPinDialog, TOtpInput>;
    Count: Integer;
    GaveUp: Boolean;
    Clock: TTimer;
    constructor Create(const AStep: TProc<TPinDialog, TOtpInput>);
    destructor Destroy; override;
    procedure Tick(ASender: TObject);
  end;

constructor TPinDriver.Create(const AStep: TProc<TPinDialog, TOtpInput>);
begin
  Step := AStep;
  Clock := TTimer.Create(nil);
  Clock.Interval := 30;
  Clock.OnTimer := Tick;
end;

destructor TPinDriver.Destroy;
begin
  Clock.Free;
  inherited;
end;

procedure TPinDriver.Tick(ASender: TObject);
begin
  { CustomForms: a dialog is no TForm, and Screen.Forms holds TForms alone (Delphi's) }
  for var I := 0 to Screen.CustomFormCount - 1 do
    if (Screen.CustomForms[I] is TPinDialog) and Screen.CustomForms[I].Visible then
    begin
      var Dialog := TPinDialog(Screen.CustomForms[I]);
      Inc(Count);
      if Count > 330 then
      begin
        GaveUp := True;
        Dialog.ModalResult := mrCancel;
        Exit;
      end;
      for var J := 0 to Dialog.ComponentCount - 1 do
        if Dialog.Components[J] is TOtpInput then
        begin
          Step(Dialog, TOtpInput(Dialog.Components[J]));
          Exit;
        end;
    end;
end;

procedure TControlsTests.PinDialog_ChecksAndShakes;
begin
  var Asked := '';
  var Home := 0;
  var Farthest := 0;
  var WrongText := '';
  var Emptied := False;
  var ClearedOnTyping := False;
  var BackAt := MaxInt;
  var StepNo := 0;
  var Driver := autofree TPinDriver.Create(
    procedure(ADialog: TPinDialog; AInput: TOtpInput)
    begin
      Inc(StepNo);
      if StepNo = 5 then
      begin
        Home := ADialog.Left;
        AInput.Text := '1111';
        WrongText := ADialog.ErrorText;
        Emptied := (AInput.Text = '') and AInput.ShowError;
      end
      else if (StepNo > 5) and (StepNo < 40) then
      begin
        Farthest := Max(Farthest, Abs(ADialog.Left - Home));
        if StepNo = 8 then
        begin
          AInput.Text := '12';
          ClearedOnTyping := (ADialog.ErrorText = '') and not AInput.ShowError;
        end;
      end
      else if StepNo = 40 then
      begin
        BackAt := ADialog.Left;
        AInput.Text := AInput.Text + '34';
      end;
    end);

  { a test run has no animations: this one is about one }
  var KeptMotion := Vcl.Base.Controls.ReduceMotion;
  Vcl.Base.Controls.ReduceMotion := False;
  var Request := Default(TPinRequest);
  Request.Caption := 'Open';
  Request.Digits := 4;
  Request.OnCheck := function(const APin: string): string
    begin
      Asked := Asked + APin + ' ';
      Result := if APin = '1234' then '' else 'wrong';
    end;
  var Pin: string;
  var Answer := TPinDialog.Execute(Request, Pin);
  var Shakes := not TAnimEngine.ReducedMotion;
  Vcl.Base.Controls.ReduceMotion := KeptMotion;
  Chk.AreEqual(Integer(mrOk), Integer(Answer), 'passed');
  Chk.IsTrue(not Driver.GaveUp, 'in time');
  Chk.AreEqual('1234', Pin);
  Chk.AreEqual('1111 1234 ', Asked, 'asked at the last digit');
  Chk.AreEqual('wrong', WrongText);
  Chk.IsTrue(Emptied, 'the boxes emptied and marked');
  Chk.IsTrue(ClearedOnTyping, 'typing takes the error away');
  Chk.AreEqual(Home, BackAt, 'back where it was');
  if Shakes then
    Chk.IsTrue(Farthest > 0, 'the window shook');
end;

procedure PressButton(AParent: TWinControl; const ACaption: string);
begin
  for var I := 0 to AParent.ControlCount - 1 do
    if (AParent.Controls[I] is TButton) and (TButton(AParent.Controls[I]).Caption = ACaption) then
    begin
      TButton(AParent.Controls[I]).Click;
      Exit;
    end
    else if AParent.Controls[I] is TWinControl then
      PressButton(TWinControl(AParent.Controls[I]), ACaption);
end;

procedure TControlsTests.PinDialog_OptionEnterAndCancel;
begin
  var EnterIgnored := False;
  var StepNo := 0;
  var WithOption := True;
  var Driver := autofree TPinDriver.Create(
    procedure(ADialog: TPinDialog; AInput: TOtpInput)
    begin
      Inc(StepNo);
      if StepNo <> 5 then
        Exit;
      if WithOption then
      begin
        AInput.Text := '12';
        EnterIgnored := (ADialog.Perform(CM_DIALOGKEY, VK_RETURN, 0) = 1) and (ADialog.ModalResult = mrNone);
        PressButton(ADialog, 'Remove');
      end
      else
        ADialog.Perform(CM_DIALOGKEY, VK_ESCAPE, 0);
    end);

  var Request := Default(TPinRequest);
  Request.OptionCaption := 'Remove';
  Request.ErrorText := 'the two differ';
  var Pin := 'x';
  Chk.AreEqual(Integer(mrNo), Integer(TPinDialog.Execute(Request, Pin)), 'the option button');
  Chk.IsTrue(EnterIgnored, 'Enter with too few digits');
  Chk.AreEqual('', Pin, 'no PIN');

  StepNo := 0;
  WithOption := False;
  Chk.AreEqual(Integer(mrCancel), Integer(TPinDialog.Execute('Title', 'PIN', Pin)), 'Esc');
  Chk.IsTrue(not Driver.GaveUp, 'in time');
end;

procedure TControlsTests.PinDialog_BlocksForAWhile;
begin
  var BlockFor := 0;
  var WasBlocked := False;
  var BlockedText := '';
  var EnterIgnored := False;
  var HeightKept := False;
  var Driver := autofree TPinDriver.Create(
    procedure(ADialog: TPinDialog; AInput: TOtpInput)
    begin
      if not WasBlocked then
      begin
        BlockFor := 1;
        var HeightBefore := ADialog.Height;
        AInput.Text := '000000';
        WasBlocked := ADialog.Blocked and not AInput.Enabled;
        HeightKept := ADialog.Height = HeightBefore;
        EnterIgnored := (ADialog.Perform(CM_DIALOGKEY, VK_RETURN, 0) = 1) and (ADialog.ModalResult = mrNone);
        BlockedText := ADialog.ErrorText;
        BlockFor := 0;
      end
      else if not ADialog.Blocked and AInput.Enabled then
        AInput.Text := '123456';
    end);

  var Request := Default(TPinRequest);
  Request.OnCheck := function(const APin: string): string
    begin
      Result := if APin = '123456' then '' else 'wrong';
    end;
  Request.OnBlockSeconds := function: Integer
    begin
      Result := BlockFor;
    end;
  var Pin: string;
  Chk.AreEqual(Integer(mrOk), Integer(TPinDialog.Execute(Request, Pin)), 'passed after the block');
  Chk.IsTrue(WasBlocked, 'blocked');
  Chk.IsTrue(HeightKept, 'the window keeps its height');
  Chk.IsTrue(EnterIgnored, 'Enter presses no button meanwhile');
  Chk.IsTrue(BlockedText.Contains('1') and (BlockedText <> 'wrong'), BlockedText);
  Chk.IsTrue(not Driver.GaveUp, 'in time');
end;

procedure TControlsTests.Combo_DropDownItemHeight;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Combo := TComboBox.Create(Host);
    Combo.Parent := Host;
    var List := Combo.DropdownControl as TListBox;
    var Usual := List.ItemHeight;
    Combo.DropDownItemHeight := 36;
    Chk.IsTrue(Abs(List.ItemHeight - Usual * 1.5) <= 1, Format('%d, %d', [Usual, List.ItemHeight]));
    Combo.DropDownItemHeight := 0;
    Chk.AreEqual(Usual, List.ItemHeight, 'the usual one again');
  finally
    Host.Free;
  end;
end;

type
  TCodeOnlyForm = class(TForm)
  public
    Made: Integer;
    constructor Create(AOwner: TComponent); override;
  end;

constructor TCodeOnlyForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  Inc(Made);
end;

procedure TControlsTests.Form_CreateMayCallCreateNew;
begin
  var Form := autofree TCodeOnlyForm.Create(nil);
  Chk.AreEqual(1, Form.Made);
  Chk.IsTrue(Assigned(Form.Commands), 'the form is whole');
end;

procedure TControlsTests.OtpInput_CharKinds;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Pin := TOtpInput.Create(Host);
    Pin.Parent := Host;
    Pin.Text := 'a1-b2 c3';
    Chk.AreEqual('123', Pin.Text, 'digits only by default');

    Pin.CharKind := pcAlphaNumeric;
    { U+FF21, U+FF11: full width; U+3141: a Korean letter }
    Pin.Text := 'a1-B2 ' + Char($FF21) + Char($FF11) + Char($3141) + 'z';
    Chk.AreEqual('A1B2Z', Pin.Text, 'letters in upper case');
    Pin.Perform(WM_CHAR, Ord('q'), 0);
    Chk.AreEqual('A1B2ZQ', Pin.Text, 'typed');

    Pin.CaseSensitive := True;
    Pin.Text := 'aB1';
    Chk.AreEqual('aB1', Pin.Text, 'as typed');
    Pin.CaseSensitive := False;
    Chk.AreEqual('AB1', Pin.Text, 'the text follows the option');

    Pin.ExcludeLookalikes := True;
    Pin.Text := 'o0i1lLab2';
    Chk.AreEqual('AB2', Pin.Text, 'no look-alikes');
    Pin.CharKind := pcLetters;
    Chk.AreEqual('AB', Pin.Text, 'letters only');
    Pin.CharKind := pcDigits;
    Pin.Text := '0123';
    Chk.AreEqual('0123', Pin.Text, 'digits alone have no look-alikes');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.OtpInput_MaskedValueStaysHidden;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Pin := TOtpInput.Create(Host);
    Pin.Parent := Host;
    Pin.Digits := 4;
    Pin.Text := '1234';
    Chk.AreEqual('1234', (Pin as IAccessibleControl).UIAValue, 'shown');
    Pin.PasswordChar := '*';
    Chk.AreEqual('****', (Pin as IAccessibleControl).UIAValue, 'masked');
    Chk.AreEqual('1234', Pin.Text, 'the program''s own');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Application_AbortIsSilent;
begin
  var Counter := autofree TExceptionCounter.Create;
  var Kept := Application.OnException;
  Application.OnException := Counter.Tell;
  try
    try
      Abort;
    except
      on E: Exception do
        Application.HandleException(E);
    end;
    try
      raise EConvertError.Create('told');
    except
      on E: Exception do
        Application.HandleException(E);
    end;
  finally
    Application.OnException := Kept;
  end;
  Chk.AreEqual('EConvertError ', Counter.Told);
end;

procedure TControlsTests.Grid_FocusFrame_InsideTheBorder;
const
  AllEdges = [beTop, beBottom, beLeft, beRight];
  Cases: array[0..4] of TBorderEdges = ([], AllEdges, [beLeft], [beTop, beRight], AllEdges);
begin
  var Picture := PictureFile('gridframe.bmp');
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  try
    Host.SetBounds(0, 0, 400, 260);
    var Grid := TGrid.Create(Host);
    Grid.Parent := Host;
    Grid.Align := alClient;
    Grid.ShowHeader := False;
    Grid.HideSelection := False;
    Grid.SelectionMode := smRow;
    { wider than the grid: the row reaches both sides }
    for var I := 0 to 2 do
      Grid.Columns.Add.Width := 200;
    Grid.RowCount := 3;
    Host.Show;
    Grid.Row := 0;

    for var CaseIndex := 0 to High(Cases) do
    begin
      { the last one: the same border drawn by goBorder }
      var ByOption := CaseIndex = High(Cases);
      if ByOption then
      begin
        Grid.Options := [goBorder];
        Grid.BorderEdges := [];
      end
      else
      begin
        Grid.Options := [];
        Grid.BorderEdges := Cases[CaseIndex];
      end;
      Application.ProcessMessages;
      Host.SaveScreenshot(Picture);
      Shot.LoadFromFile(Picture);
      var Line := Max(1, Round(Shot.Width / Host.ClientWidth));
      var Middle := Grid.CellRect(0, 0).CenterPoint.Y * Shot.Width div Host.ClientWidth;
      var InsetOf := function(AEdge: TBorderEdge): Integer
        begin
          Result := if AEdge in Cases[CaseIndex] then Line else 0;
        end;
      var Row := Shot.Canvas.Pixels[Line * 8, Middle];
      Chk.IsTrue(Shot.Canvas.Pixels[InsetOf(beLeft), Middle] <> Row, Format('case %d: the left line', [CaseIndex]));
      Chk.IsTrue(Shot.Canvas.Pixels[Line * 8, InsetOf(beTop)] <> Row, Format('case %d: the top line', [CaseIndex]));
      Chk.IsTrue(Shot.Canvas.Pixels[Shot.Width - 1 - InsetOf(beRight), Middle] <> Row, Format('case %d: the right line', [CaseIndex]));
    end;
  finally
    Shot.Free;
    Host.Free;
    if TFile.Exists(Picture) then
      TFile.Delete(Picture);
  end;
end;

procedure TControlsTests.Grid_SelectedCell_KeepsItsFontStyle;
begin
  var Picture := PictureFile('gridbold.bmp');
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  try
    Host.SetBounds(0, 0, 400, 260);
    var Grid := TGrid.Create(Host);
    Grid.Parent := Host;
    Grid.Align := alClient;
    Grid.Options := [];
    Grid.SelectionMode := smRow;
    for var I := 0 to 2 do
      Grid.Columns.Add.Width := 100;
    Grid.RowCount := 6;
    { the same text plain, bold, and bold in a merged cell }
    for var I := 0 to 2 do
      Grid.Cells[I, 1] := 'Total amount';
    Grid.MergeCells(2, 1, 1, 2);
    var Bold := Default(TGridCellStyle);
    Bold.Flags := [csfFontStyle];
    Bold.FontStyle := [fsBold];
    Grid.SetCellStyle(1, 1, Bold);
    Grid.SetCellStyle(2, 1, Bold);
    Host.Show;

    for var Chosen in [4, 1] do
    begin
      Grid.Row := Chosen;
      Application.ProcessMessages;
      Host.SaveScreenshot(Picture);
      Shot.LoadFromFile(Picture);
      var Factor := Shot.Width / Host.ClientWidth;
      { how much of a cell its text covers }
      var Ink := function(ACol, ABottomRow: Integer): Integer
        begin
          Result := 0;
          var Plain := Shot.Canvas.Pixels[Round((ACol * 100 + 95) * Factor), Round((Grid.CellRect(0, 1).Top + 6) * Factor)];
          for var Y := Round((Grid.CellRect(0, 1).Top + 3) * Factor) to Round((Grid.CellRect(0, ABottomRow).Bottom - 3) * Factor) do
            for var X := Round((ACol * 100 + 3) * Factor) to Round((ACol * 100 + 96) * Factor) do
              if Shot.Canvas.Pixels[X, Y] <> Plain then
                Inc(Result);
        end;
      var PlainInk := Ink(0, 1);
      Chk.IsTrue(PlainInk > 0, Format('row %d chosen: there is a text', [Chosen]));
      Chk.IsTrue(Ink(1, 1) > PlainInk * 1.1, Format('row %d chosen: bold', [Chosen]));
      Chk.IsTrue(Ink(2, 2) > PlainInk * 1.1, Format('row %d chosen: bold in a merged cell', [Chosen]));
    end;
  finally
    Shot.Free;
    Host.Free;
    if TFile.Exists(Picture) then
      TFile.Delete(Picture);
  end;
end;

procedure TControlsTests.Form_KeepsItsConstraints;
begin
  { the designer and lumi form check read a form file into the platform's form }
  Chk.IsTrue(IsPublishedProp(Vcl.Base.Forms.TForm, 'Constraints'), 'in a form file');
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 500, 400);
    Host.Constraints.MinWidth := 600;
    Host.Constraints.MinHeight := 300;
    Chk.AreEqual(600, Host.Width, 'before the window exists');
    Host.Show;
    Application.ProcessMessages;
    Chk.AreEqual(600, Host.Width, 'shown');

    SetWindowPos(Host.Handle, 0, 0, 0, 200, 100, SWP_NOMOVE or SWP_NOZORDER or SWP_NOACTIVATE);
    Application.ProcessMessages;
    Chk.AreEqual(600, Host.Width, 'SetWindowPos: width');
    Chk.AreEqual(300, Host.Height, 'SetWindowPos: height');

    Host.Width := 100;
    Chk.AreEqual(600, Host.Width, 'Width');

    Host.Constraints.MaxWidth := 700;
    Host.Width := 900;
    Chk.AreEqual(700, Host.Width, 'the largest');

    Host.Constraints.MinWidth := 650;
    Host.Constraints.MaxWidth := 0;
    Host.Width := 620;
    Chk.AreEqual(650, Host.Width, 'a new limit');
    Host.Width := 900;
    Chk.AreEqual(900, Host.Width, 'no largest any more');
    Host.Constraints.MinWidth := 950;
    Chk.AreEqual(950, Host.Width, 'a limit past the size it has');
    Chk.AreEqual(950, Vcl.Base.Forms.TForm(Host).Constraints.MinWidth, 'the same limits as the platform''s form');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Divider_IsItsParentsColor;
begin
  var Picture := PictureFile('divider.bmp');
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  try
    Host.SetBounds(0, 0, 300, 200);
    var Panel := TPanel.Create(Host);
    Panel.Parent := Host;
    Panel.Align := alClient;
    Panel.Color := clRed;
    var Divider := TDivider.Create(Host);
    Divider.Parent := Panel;
    Divider.Align := alClient;
    Divider.Caption := 'A';
    Divider.CaptionAlign := dcaLeft;
    Host.Show;
    Application.ProcessMessages;
    Host.SaveScreenshot(Picture);
    Shot.LoadFromFile(Picture);
    { below the caption and the line }
    Chk.AreEqual(Integer(clRed), Integer(Shot.Canvas.Pixels[Shot.Width div 2, Shot.Height * 7 div 8]), 'the panel''s color');
  finally
    Shot.Free;
    Host.Free;
    if TFile.Exists(Picture) then
      TFile.Delete(Picture);
  end;
end;

procedure TControlsTests.GroupBox_IsItsParentsColor;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 300, 200);
    var Panel := TPanel.Create(Host);
    Panel.Parent := Host;
    Panel.SetBounds(0, 0, 300, 200);
    Panel.Color := clRed;
    var Group := TGroupBoxAccess.Create(Host);
    Group.Parent := Panel;
    Chk.AreEqual(Integer(clRed), Integer(Group.PaintedBgColor), 'the panel''s color');
  finally
    Host.Free;
  end;
end;

{ this program has no language files: the controls' own text is in the library, in both languages }
procedure TControlsTests.ControlsText_NeedsNoFiles;
begin
  var Shown := CurrentLangCode;
  try
    ChangeLanguage('en');
    Chk.AreEqual('Date modified', SLang('shelllistview.col.modified'), 'English');
    ChangeLanguage('ko');
    Chk.AreEqual('수정한 날짜', SLang('shelllistview.col.modified'), 'Korean');

    { what the application loads goes over it }
    var Own := TPath.Combine(TPath.GetTempPath, 'lumi-controls-test-' + IntToStr(GetCurrentProcessId) + '.lang');
    TFile.WriteAllText(Own, 'shelllistview.col.modified=Mine' + LineEnding, TEncoding.UTF8);
    LoadLangFile(Own);
    TFile.Delete(Own);
    Chk.AreEqual('Mine', SLang('shelllistview.col.modified'), 'the application''s');
    Chk.AreEqual('크기', SLang('shelllistview.col.size'), 'the others stay');
  finally
    ChangeLanguage(Shown);
  end;
end;

procedure TControlsTests.Downloads_IsTheDownloadsFolder;
begin
  Chk.IsFalse(SameText(ExcludeTrailingPathDelimiter(TPath.GetDownloadsPath), ExcludeTrailingPathDelimiter(TPath.GetCachePath)),
    'not the local application data');
  Chk.IsTrue(TPath.GetDownloadsPath <> '', TPath.GetDownloadsPath);
end;

{ the shell calls a .zip a folder: in the list it is a file, with its size and date }
procedure TControlsTests.PaintAsksForTheNext(ASender: TObject; ACanvas: TD2DCanvas);
begin
  Inc(FTicks);
  TControl(ASender).Invalidate;
end;

{ A control that asks for its next frame as it draws this one (an animation): the paint was posted at once, ahead
  of every timer and of input, so the queue was never empty - ProcessMessages did not come back and no timer ran. }
procedure TControlsTests.Paint_AskedForWhilePaintingLetsTheRestRun;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 300, 200);
    var Box := TPaintBox.Create(Host);
    Box.Parent := Host;
    Box.Align := alClient;
    Box.OnPaint := PaintAsksForTheNext;
    var Timer := TTimer.Create(Host);
    Timer.Interval := 20;
    Timer.OnTimer := Counted;
    FRuns := 0;
    FTicks := 0;
    Host.Show;
    var Started := GetTickCount64;
    var Rounds := 0;
    while GetTickCount64 - Started < 1000 do
    begin
      Application.ProcessMessages;
      Inc(Rounds);
      Sleep(1);
    end;
    Box.OnPaint := nil;
    Chk.IsTrue(Rounds > 10, Format('ProcessMessages comes back (%d rounds)', [Rounds]));
    { some four a second when the tests run with the display off }
    Chk.IsTrue(FTicks > (if Host.IsUnseen then 1 else 10), Format('the frames go on (%d)', [FTicks]));
    Chk.IsTrue(FRuns > 5, Format('and the timer runs (%d ticks)', [FRuns]));
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.PaintSlowly(ASender: TObject; ACanvas: TD2DCanvas);
begin
  PaintAsksForTheNext(ASender, ACanvas);
  Sleep(40);
end;

procedure TControlsTests.PaintPlain(ASender: TObject; ACanvas: TD2DCanvas);
begin
  var Box := TPaintBox(ASender);
  ACanvas.FillRect(Rect(0, 0, Box.Width, Box.Height), TColor(Box.Tag));
end;

procedure TControlsTests.Paint_SlowFramesLetProcessMessagesReturn;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 300, 200);
    var Box := TPaintBox.Create(Host);
    Box.Parent := Host;
    Box.Align := alClient;
    Box.OnPaint := PaintSlowly;
    Host.Show;
    FTicks := 0;
    var Longest: UInt64 := 0;
    for var I := 1 to 5 do
    begin
      var Started := GetTickCount64;
      Application.ProcessMessages;
      Longest := Max(Longest, GetTickCount64 - Started);
    end;
    Box.OnPaint := nil;
    Chk.IsTrue(Longest < 1000, Format('ProcessMessages comes back (%d ms)', [Longest]));
  finally
    Host.Free;
  end;
end;

{ a window on a desktop that is not shown: Windows throws the frame away and says so after it only. That frame came again
  250 ms later, and a picture taken before had the bare window (a test of the borders failed now and then) }
procedure TControlsTests.Paint_FirstUnseenFrameIsNotLost;
begin
  var Host := autofree TForm.CreateNew(nil);
  Host.SetBounds(0, 0, 300, 200);
  var Box := TPaintBox.Create(Host);
  Box.Parent := Host;
  Box.SetBounds(20, 20, 280, 180);
  Box.OnPaint := PaintPlain;
  Box.Tag := clRed;
  Host.Show;
  for var I := 1 to 60 do
  begin
    Application.ProcessMessages;
    Sleep(10);
  end;

  var Shot := autofree TBitmap.Create;
  Shot.SetSize(300, 200);
  for var I := 1 to 5 do
  begin
    { the window counts as seen again: the next frame goes to the screen first }
    DisplayChanged(False);
    DisplayChanged(True);
    PrintWindow(Host.Handle, Shot.Canvas.Handle, PW_CLIENTONLY or PW_RENDERFULLCONTENT);
    Chk.AreEqual(ColorToString(clRed), ColorToString(Shot.Canvas.Pixels[150, 100]), Format('picture %d', [I]));
  end;
end;

procedure TControlsTests.Paint_UnseenWindowIsPrintedAndSaved;

  { Windows prints a window it has just begun to show black now and then }
  function Printed(AForm: TForm): TColor;
  begin
    var Shot := autofree TBitmap.Create;
    Shot.SetSize(300, 200);
    for var Attempt := 1 to 5 do
    begin
      PrintWindow(AForm.Handle, Shot.Canvas.Handle, PW_CLIENTONLY or PW_RENDERFULLCONTENT);
      Result := Shot.Canvas.Pixels[250, 150];
      if Result <> clBlack then
        Break;
      Sleep(50);
    end;
  end;

begin
  { beside the screens too }
  for var Left in [0, -20000] do
  begin
    var Host := TForm.CreateNew(nil);
    try
      Host.SetBounds(Left, 0, 300, 200);
      Host.Position := poDesigned;
      var Box := TPaintBox.Create(Host);
      Box.Parent := Host;
      { not all one colour: SaveScreenshot would wait for more }
      Box.SetBounds(20, 20, 280, 180);
      Box.OnPaint := PaintPlain;
      Box.Tag := clRed;
      DisplayChanged(False);
      Host.Show;
      Application.ProcessMessages;
      Chk.IsTrue(Host.IsUnseen, 'unseen');
      Chk.AreEqual(Integer(clRed), Integer(Printed(Host)), Format('printed at %d', [Left]));
      Box.Tag := clLime;
      Box.Invalidate;
      Application.ProcessMessages;
      Chk.AreEqual(Integer(clLime), Integer(Printed(Host)), Format('printed again at %d', [Left]));
      var Picture := TPath.Combine(TPath.GetTempPath, 'lumi-unseen.bmp');
      Host.SaveScreenshot(Picture);
      var Saved := autofree TBitmap.Create;
      Saved.LoadFromFile(Picture);
      TFile.Delete(Picture);
      Chk.AreEqual(Integer(clLime), Integer(Saved.Canvas.Pixels[250, 150]), 'saved');
      DisplayChanged(True);
      Application.ProcessMessages;
      Chk.AreEqual(Integer(clLime), Integer(Printed(Host)), Format('and seen again at %d', [Left]));
    finally
      DisplayChanged(True);
      Host.Free;
    end;
  end;
end;

procedure TControlsTests.Paint_UnseenAnimationIsSlow;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 300, 200);
    var Box := TPaintBox.Create(Host);
    Box.Parent := Host;
    Box.Align := alClient;
    Box.OnPaint := PaintAsksForTheNext;
    DisplayChanged(False);
    Host.Show;
    Application.PumpUntil(function: Boolean begin Result := False; end, 200);
    FTicks := 0;
    Application.PumpUntil(function: Boolean begin Result := False; end, 1000);
    Chk.IsTrue((FTicks >= 1) and (FTicks <= 6), Format('some four frames a second (%d)', [FTicks]));
    Box.OnPaint := nil;
  finally
    DisplayChanged(True);
    Host.Free;
  end;
end;

{ HostForm is borrowed: a dialog kept for the next time held the form after it was freed, and showed over it }
{ a form whose PopupParent is freed kept its address: the next window made for it took its owner from an object
  that was gone }
procedure TControlsTests.Form_DropsAFreedPopupParent;
begin
  var Popup := TWinForm.CreateNew(nil);
  try
    var Parent := TWinForm.CreateNew(nil);
    Popup.PopupParent := Parent;
    Chk.IsTrue(Popup.PopupParent = Parent, 'set');
    Parent.Free;
    Chk.IsTrue(Popup.PopupParent = nil, 'dropped with the form');

    { one taken off by hand is not told of this form's end, nor this form of its }
    var Other := TWinForm.CreateNew(nil);
    try
      Popup.PopupParent := Other;
      Popup.PopupParent := nil;
    finally
      Other.Free;
    end;
    Chk.IsTrue(Popup.PopupParent = nil, 'still none');
  finally
    Popup.Free;
  end;
end;

{ a toolbar item's menu that is freed: the item kept it and a click opened a menu that was gone }
procedure TControlsTests.PageControl_ToolbarItemDropsAFreedMenu;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Pages := TPageControl.Create(Host);
    Pages.Parent := Host;
    var First := Pages.AddToolbarItem('A');
    var Second := Pages.AddToolbarItem('B');
    var Menu := TPopupMenu.Create(nil);
    var Kept := TPopupMenu.Create(Host);
    First.DropdownMenu := Menu;
    Second.DropdownMenu := Kept;
    Menu.Free;
    Chk.IsTrue(First.DropdownMenu = nil, 'dropped with the menu');
    Chk.IsTrue(Second.DropdownMenu = Kept, 'the other item keeps its own');
  finally
    { the page control goes before the menu it still names, and after one that is gone: neither is touched }
    Host.Free;
  end;
end;

procedure TControlsTests.Dialog_DropsAFreedHostForm;
begin
  var Dialog := TDialog.CreateNew(nil);
  try
    var Host := TForm.CreateNew(nil);
    Dialog.HostForm := Host;
    Chk.IsTrue(Dialog.HostForm = Host, 'set');
    Host.Free;
    Chk.IsTrue(Dialog.HostForm = nil, 'dropped with the form');

    var Other := TForm.CreateNew(nil);
    try
      Dialog.HostForm := Other;
      Dialog.HostForm := nil;
    finally
      Other.Free;
    end;
    Chk.IsTrue(Dialog.HostForm = nil, 'a form no longer its host is nothing to it');
  finally
    Dialog.Free;
  end;
end;

procedure TControlsTests.ShellList_ZipIsAFile;
const
  { an empty archive }
  EmptyZip: array[0..21] of Byte = ($50, $4B, 5, 6, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
begin
  var Folder := TPath.Combine(TPath.GetTempPath, 'lumi-shell-list-' + IntToStr(GetCurrentProcessId));
  TDirectory.CreateDirectory(TPath.Combine(Folder, 'inner'));
  var Bytes: TBytes;
  SetLength(Bytes, Length(EmptyZip));
  Move(EmptyZip, Bytes[0], Length(EmptyZip));
  TFile.WriteAllBytes(TPath.Combine(Folder, 'archive.zip'), Bytes);
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 400, 300);
    var List := TShellListView.Create(Host);
    List.AsyncLoad := False;
    List.Parent := Host;
    List.RootFolder := Folder;
    Chk.AreEqual(2, List.Count, 'the folder and the archive');
    Chk.IsTrue(TShellNode(List.Items[0].Data).IsFolder, 'the folder first');
    Chk.IsFalse(TShellNode(List.Items[1].Data).IsFolder, 'the archive is a file');
    Chk.IsTrue(List.Items[1].SubItems[0] <> '', 'its size');
    Chk.IsTrue(List.Items[1].SubItems[2] <> '', 'its date');
  finally
    Host.Free;
    TDirectory.Delete(Folder, True);
  end;
end;

procedure TControlsTests.PrintPreview_HasItsForm;
begin
  var Preview := TPrintPreviewForm.Create(nil);
  try
    Chk.IsTrue(Preview.ControlCount > 2, 'the preview has its controls');
  finally
    Preview.Free;
  end;
end;

procedure TControlsTests.FilterBuilder_HasItsForm;
begin
  var Filter := TFilterBuilderForm.Create(nil);
  try
    Chk.IsTrue(Assigned(Filter.tree) and Assigned(Filter.cmbOp) and Assigned(Filter.edtValue2), 'the filter builder has its controls');
    Chk.AreEqual(MulDiv(520, Filter.CurrentPPI, 96), Filter.ClientWidth, 'the filter builder''s client width');
  finally
    Filter.Free;
  end;
end;

procedure TControlsTests.PivotValueDialog_HasItsForm;
begin
  var Value := TPivotValueDlgForm.Create(nil);
  try
    Chk.IsTrue(Assigned(Value.FPnlContent) and Assigned(Value.FEdtFormat), 'the pivot value dialog has its controls');
    Chk.AreEqual(5, Value.FCboAggregate.Items.Count, 'its aggregates');
  finally
    Value.Free;
  end;
end;

type
  { a document that knows its paper }
  TPaperDocument = class(TInterfacedObject, IPrintable, IPrintPaper)
    FWidthMM, FHeightMM: Single;
    constructor Create(AWidthMM, AHeightMM: Single);
    function PreparePrint(const APage: TPrintPageInfo): Integer;
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
    function GetPaperSizeMM(out AWidthMM, AHeightMM: Single): Boolean;
  end;

constructor TPaperDocument.Create(AWidthMM, AHeightMM: Single);
begin
  inherited Create;
  FWidthMM := AWidthMM;
  FHeightMM := AHeightMM;
end;

function TPaperDocument.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  Result := 1;
end;

procedure TPaperDocument.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
begin
end;

function TPaperDocument.GetPaperSizeMM(out AWidthMM, AHeightMM: Single): Boolean;
begin
  AWidthMM := FWidthMM;
  AHeightMM := FHeightMM;
  Result := True;
end;

procedure TControlsTests.Print_TurnsThePageAsTheDocumentWants;
begin
  var HasPrinter := Printer.Printers.Count > 0;
  var Before := if HasPrinter then Printer.Orientation else poPortrait;
  var Lying: IPrintable := TPaperDocument.Create(297, 210);
  var Upright: IPrintable := TPaperDocument.Create(210, 297);
  var Options := Default(TPrintOptions);

  var Page := TPrintJob.PageInfoForPrint(Lying, Options).PageRect;
  Chk.IsTrue(Page.Width > Page.Height, Format('a landscape document: %.0f x %.0f', [Page.Width, Page.Height]));
  Page := TPrintJob.PageInfoForPrint(Upright, Options).PageRect;
  Chk.IsTrue(Page.Width < Page.Height, Format('an upright document: %.0f x %.0f', [Page.Width, Page.Height]));
  if HasPrinter then
    Chk.IsTrue(Printer.Orientation = Before, 'the printer''s own setting stays');
end;

{ a day an application adds shows in each calendar that has the holidays on, at once, and nowhere else }
procedure TControlsTests.Calendars_ShowTheHolidaysAdded;
begin
  var Calendar := TMonthCalendar.Create(nil);
  var Picker := TDateTimePicker.Create(nil);
  var Range := TDateRangePicker.Create(nil);
  var Plain := TMonthCalendar.Create(nil);
  try
    var Day := EncodeDate(2026, 6, 3);
    var Name := '';
    var Shown: TArray<TCalendarWeekOptions> := [Calendar.WeekOptions, Picker.WeekOptions, Range.WeekOptions];
    for var Options in Shown do
    begin
      Options.UseKoreanHolidays := True;
      Chk.IsFalse(Options.IsHoliday(Day, Name), 'not yet');
    end;
    TKoreanHolidays.Add(Day, '지방선거일');
    for var Options in Shown do
    begin
      Chk.IsTrue(Options.IsHoliday(Day, Name), 'added');
      Chk.AreEqual('지방선거일', Name);
    end;
    Chk.IsFalse(Plain.WeekOptions.IsHoliday(Day, Name), 'the holidays are off here');
    TKoreanHolidays.Remove(Day);
    Chk.IsFalse(Calendar.WeekOptions.IsHoliday(Day, Name), 'removed');
  finally
    TKoreanHolidays.ClearAdded;
    Plain.Free;
    Range.Free;
    Picker.Free;
    Calendar.Free;
  end;
end;

{ grey as an edit beside it: it looked the same enabled or not }
procedure TControlsTests.DatePicker_DisabledLooksIt;

  function BackgroundOf(AForm: TForm; AControl: TControl): TColor;
  begin
    var Shot := autofree TBitmap.Create;
    Shot.SetSize(AForm.ClientWidth, AForm.ClientHeight);
    PrintWindow(AForm.Handle, Shot.Canvas.Handle, PW_CLIENTONLY or PW_RENDERFULLCONTENT);
    Result := Shot.Canvas.Pixels[AControl.Left + 4, AControl.Top + 5];
  end;

begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 400, 200);
    var Edit := TEdit.Create(Host);
    Edit.Parent := Host;
    Edit.SetBounds(10, 10, 160, 30);
    var Picker := TDateTimePicker.Create(Host);
    Picker.Parent := Host;
    Picker.SetBounds(10, 50, 160, 30);
    Host.Show;
    for var IsOn in [True, False] do
    begin
      Edit.Enabled := IsOn;
      Picker.Enabled := IsOn;
      for var I := 1 to 20 do
      begin
        Application.ProcessMessages;
        Sleep(10);
      end;
      Chk.AreEqual(ColorToString(BackgroundOf(Host, Edit)), ColorToString(BackgroundOf(Host, Picker)),
        if IsOn then 'enabled' else 'disabled');
    end;
  finally
    Host.Free;
  end;
end;

{ Find next goes down the screen and marks the line it found, also with the newest line on top: the found line
  was kept by its place in the list and drawn by its place on the screen, so another line was marked and "next"
  went up. The tag and the detail are searched when asked. }
procedure TControlsTests.LogViewer_FindGoesDownTheScreen;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 480, 260);
    var Viewer := TLogViewer.Create(Host);
    Viewer.Parent := Host;
    Viewer.Align := alClient;
    Viewer.NewestFirst := True;
    Viewer.Log('needle one');
    Viewer.Log('nothing');
    Viewer.Log('nothing', llInfo, 'needle');
    Viewer.Log('NEEDLE two');
    Host.Show;
    Application.ProcessMessages;

    { on the screen: NEEDLE two, nothing [needle], nothing, needle one }
    AssertTrue('found', Viewer.FindNext('needle'));
    AssertEquals('the first on the screen', 0, Viewer.SearchIndex);
    AssertEquals('NEEDLE two', Viewer.GetEntry(Viewer.SearchIndex).Text);
    AssertTrue(Viewer.FindNext('needle'));
    AssertEquals('then the next one down', 3, Viewer.SearchIndex);
    AssertTrue(Viewer.FindNext('needle'));
    AssertEquals('and around', 0, Viewer.SearchIndex);
    AssertTrue(Viewer.FindPrevious('needle'));
    AssertEquals('previous goes up, around', 3, Viewer.SearchIndex);

    Viewer.SearchFields := [lsfText, lsfTag];
    AssertTrue(Viewer.FindPrevious('needle'));
    AssertEquals('the tag too when asked', 1, Viewer.SearchIndex);

    Viewer.SearchText := '';
    AssertEquals('no found line without a text', -1, Viewer.SearchIndex);

    { the application decides: from the selected line on, and the terms to mark are its own }
    Viewer.SearchTerms := ['one', '', 'two'];
    AssertEquals('empty terms are left out', 2, Length(Viewer.SearchTerms));
    AssertEquals('one', Viewer.SearchText);
    Viewer.SelectEntry(1);
    AssertEquals('a line selected by its number', 1, Viewer.SelectedStart);
    AssertTrue(Viewer.FindEntry(function(AEntry: TLogEntry): Boolean
      begin
        Result := AEntry.Text = 'nothing';
      end));
    AssertEquals('the next one that the application accepts', 2, Viewer.SelectedStart);
    Viewer.SelectEntry(99);
    AssertEquals('out of range: nothing selected', -1, Viewer.SelectedStart);
    Viewer.SearchTerms := nil;
    AssertFalse('nothing to find', Viewer.FindNext('absent'));
  finally
    Host.Free;
  end;
end;

type
  TLogViewerMouse = class(TLogViewer);

var
  ColumnResizes: Integer;

var
  FilterChanges: Integer;
  VirtualAsked: Integer;
  VirtualFirst, VirtualLast: Integer;
  VirtualBase: Integer;

procedure TControlsTests.VirtualEntryAsked(ASender: TObject; AIndex: Integer; var AEntry: TLogEntry);
begin
  Inc(VirtualAsked);
  AEntry.Timestamp := EncodeDate(2026, 12, 25) + AIndex / 86400;
  AEntry.Level := if (AIndex + VirtualBase) mod 10 = 0 then llError else llInfo;
  AEntry.Tag := 'tag' + IntToStr((AIndex + VirtualBase) mod 3);
  AEntry.Text := 'line ' + IntToStr(AIndex + VirtualBase);
end;

procedure TControlsTests.VirtualRangeTold(ASender: TObject; AFirst, ALast: Integer);
begin
  VirtualFirst := AFirst;
  VirtualLast := ALast;
end;

procedure TControlsTests.VirtualValuesAsked(ASender: TObject; AColumn: TLogColumn; var AValues: TArray<string>);
begin
  AValues := ['tag0', 'tag1', 'tag2'];
end;

procedure TControlsTests.LogViewer_VirtualMode;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 720, 300);
    var Viewer := TLogViewerMouse.Create(Host);
    Viewer.Parent := Host;
    Viewer.Align := alClient;
    Viewer.Visibility.ShowLevel := True;
    Viewer.Visibility.ShowTag := True;
    Viewer.NewestFirst := False;
    Viewer.AutoScroll := False;
    Viewer.VirtualMode := True;
    Viewer.OnGetEntry := VirtualEntryAsked;
    Viewer.OnPrepareRange := VirtualRangeTold;
    Viewer.OnGetColumnValues := VirtualValuesAsked;
    VirtualBase := 0;
    VirtualAsked := 0;
    VirtualFirst := -1;
    Viewer.VirtualCount := 200000;
    Host.Show;
    Application.ProcessMessages;
    Viewer.Repaint;

    AssertEquals(200000, Viewer.FilteredCount);
    AssertEquals(200000, Viewer.EntryCount);
    AssertTrue('only the lines shown are asked for: ' + IntToStr(VirtualAsked), (VirtualAsked > 0) and (VirtualAsked < 400));
    AssertEquals('the range is told before', 0, VirtualFirst);
    AssertTrue('to the last line shown', (VirtualLast > 3) and (VirtualLast < 60));
    AssertEquals('line 0', Viewer.GetEntry(0).Text);
    AssertFalse('the tag column has a width without entries', Viewer.HeaderColumnRect(lcTag).IsEmpty);
    AssertEquals('the application gives the header filter''s values', 3, Length(Viewer.ColumnValues(lcTag)));

    Viewer.Log('ignored');
    AssertEquals('Log is not taken', 200000, Viewer.FilteredCount);

    AssertTrue('found by asking', Viewer.FindNext('line 150'));
    AssertEquals(150, Viewer.SelectedStart);
    Viewer.ToggleBookmark(1);

    Viewer.TopIndex := 100000;
    Viewer.Invalidate;
    Application.ProcessMessages;
    AssertEquals(100000, VirtualFirst);

    { 100 of the oldest lines go: the same lines stay selected, shown and marked }
    VirtualBase := 100;
    Viewer.VirtualRemoved(100);
    AssertEquals(199900, Viewer.VirtualCount);
    AssertEquals(50, Viewer.SelectedStart);
    AssertEquals('line 150', Viewer.GetEntry(Viewer.SelectedStart).Text);
    AssertEquals(99900, Viewer.TopIndex);
    AssertTrue('the bookmark follows its line', Viewer.GotoBookmark(1));
    AssertEquals(50, Viewer.SelectedStart);

    { newest first: the control turns the order, the application does not know }
    Viewer.NewestFirst := True;
    Viewer.TopIndex := 0;
    AssertEquals('line 199999', Viewer.GetEntry(0).Text);
    Viewer.SelectEntry(5);
    Viewer.VirtualCount := Viewer.VirtualCount + 10;
    AssertEquals('ten more at the newest end: the same line stays selected', 15, Viewer.SelectedStart);
    AssertEquals('line 199994', Viewer.GetEntry(Viewer.SelectedStart).Text);

    { the filter is the application's: the control keeps the choice and tells }
    FilterChanges := 0;
    Viewer.OnFilterChanged := FilterChangedCounted;
    Viewer.Filter.ExcludedTags.Add('tag1');
    AssertEquals(1, FilterChanges);
    AssertEquals('nothing is filtered by the control', 199910, Viewer.FilteredCount);
    Viewer.VirtualReset(42);
    AssertEquals(42, Viewer.FilteredCount);
    AssertEquals(-1, Viewer.SelectedStart);

    Viewer.SelectEntry(0);
    Viewer.CopySelected;
    Host.SaveScreenshot(PictureFile('logvirtual.bmp'));
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.LogViewer_SourceColumn;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 720, 260);
    var Viewer := TLogViewerMouse.Create(Host);
    Viewer.Parent := Host;
    Viewer.Align := alClient;
    Viewer.Visibility.ShowLevel := True;
    Viewer.Visibility.ShowTag := True;
    var Entry := Default(TLogEntry);
    Entry.Timestamp := Now;
    Entry.Level := llInfo;
    Entry.Tag := 'db';
    Entry.Text := 'from the shop';
    Entry.Source := 'shop (4120)';
    Viewer.Log(Entry);
    Entry.Text := 'from the server';
    Entry.Source := 'server (88)';
    Viewer.Log(Entry);
    Viewer.Log('no source', llInfo, 'db');
    Host.Show;
    Application.ProcessMessages;

    AssertTrue('no source column until asked', Viewer.HeaderColumnRect(lcSource).IsEmpty);
    Viewer.Visibility.ShowSource := True;
    var Source := Viewer.HeaderColumnRect(lcSource);
    AssertFalse('the column is there', Source.IsEmpty);
    AssertEquals('after the level', Viewer.HeaderColumnRect(lcLevel).Right, Source.Left);
    AssertEquals('before the tag', Source.Right, Viewer.HeaderColumnRect(lcTag).Left);

    AssertEquals(3, Viewer.FilteredCount);
    Viewer.Filter.ExcludedSources.Add('server (88)');
    AssertEquals('one source hidden, the tag filter untouched', 2, Viewer.FilteredCount);
    Viewer.Filter.ExcludedSources.Add('');
    AssertEquals('the entries without a source too', 1, Viewer.FilteredCount);
    Viewer.ClearHeaderFilters;
    AssertEquals(3, Viewer.FilteredCount);

    var Measured := Viewer.HeaderColumnRect(lcSource).Width;
    Viewer.ColumnWidth[lcSource] := 200;
    AssertEquals(200, Viewer.ColumnWidth[lcSource]);
    AssertTrue('the width is the application''s', Viewer.HeaderColumnRect(lcSource).Width > Measured);
    Host.SaveScreenshot(PictureFile('logsource.bmp'));
  finally
    Host.Free;
  end;
end;

{ the date in a column of its own, and a column's width by dragging the edge of its header }
procedure TControlsTests.LogViewer_ColumnsAreSizedAtTheHeader;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 720, 260);
    var Viewer := TLogViewerMouse.Create(Host);
    Viewer.Parent := Host;
    Viewer.Align := alClient;
    Viewer.Visibility.ShowTag := True;
    Viewer.Log('one', llInfo, 'beta');
    Host.Show;
    Application.ProcessMessages;

    AssertTrue('no date column until asked', Viewer.HeaderColumnRect(lcDate).IsEmpty);
    var TimeLeft := Viewer.HeaderColumnRect(lcTimestamp).Left;
    Viewer.Visibility.ShowDate := True;
    AssertEquals('the date takes the time''s place', TimeLeft, Viewer.HeaderColumnRect(lcDate).Left);
    AssertEquals('and the time follows it', Viewer.HeaderColumnRect(lcDate).Right, Viewer.HeaderColumnRect(lcTimestamp).Left);

    var Tag := Viewer.HeaderColumnRect(lcTag);
    AssertEquals('the pointer over the edge', Integer(crSizeWE), Integer(Viewer.CursorAt(Tag.Right, 2)));
    AssertTrue('and not inside the column', Viewer.CursorAt(Tag.Left + Tag.Width div 2, 2) <> crSizeWE);

    ColumnResizes := 0;
    Viewer.OnColumnResized := ColumnResizedCounted;
    Viewer.MouseDown(mbLeft, [ssLeft], Tag.Right, 2);
    Viewer.MouseMove([ssLeft], Tag.Right + 40, 2);
    Viewer.MouseUp(mbLeft, [], Tag.Right + 40, 2);
    AssertEquals('dragged 40 wider', Tag.Width + 40, Viewer.HeaderColumnRect(lcTag).Width);
    AssertEquals('the application is told once', 1, ColumnResizes);
    AssertTrue('the width is kept', Viewer.ColumnWidth[lcTag] > 0);

    Viewer.Log('two', llInfo, 'a-much-longer-tag-than-before');
    Application.ProcessMessages;
    AssertEquals('a longer tag does not change the user''s width', Tag.Width + 40, Viewer.HeaderColumnRect(lcTag).Width);

    Viewer.MouseDown(mbLeft, [ssLeft, ssDouble], Viewer.HeaderColumnRect(lcTag).Right, 2);
    AssertEquals('twice on the edge: by the content again', 0, Viewer.ColumnWidth[lcTag]);
    AssertEquals(2, ColumnResizes);

    Viewer.ColumnWidth[lcTimestamp] := 150;
    AssertEquals('set by the application', 150, Viewer.ColumnWidth[lcTimestamp]);
    Host.SaveScreenshot(PictureFile('logcolumns.bmp'));
  finally
    Host.Free;
  end;
end;

{ hosts given one DockGroup have one key: read back, every panel went to the first host }
procedure TControlsTests.Dock_HostsOfOneGroupKeepTheirPanels;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 600, 400);
    var Managers: TArray<TDockManager> := nil;
    for var Name in ['left', 'right', 'bottom'] do
    begin
      var Dock := TDockHost.Create(Host);
      Dock.Parent := Host;
      Dock.SetBounds(Length(Managers) * 200, 0, 200, 300);
      Dock.DockGroup := 'x';
      var Panel := TDockPanel.Create(Dock);
      Panel.PanelId := Name;
      Panel.Title := Name;
      Dock.Docking.RegisterPanel(Panel);
      Dock.Docking.AddFirstPanel(Name);
      Managers := Managers + [Dock.Docking];
    end;

    var Saved := TDockManager.SaveLayouts(Managers);
    TDockManager.LoadLayouts(Managers, Saved);
    AssertTrue('the first host keeps its own', Assigned(Managers[0].FindPanel('left')));
    AssertTrue('the second its own', Assigned(Managers[1].FindPanel('right')));
    AssertTrue('the third its own', Assigned(Managers[2].FindPanel('bottom')));
    AssertFalse('and none went to the first', Assigned(Managers[0].FindPanel('bottom')));
  finally
    Host.Free;
  end;
end;

type
  TSplitterCursor = class(TSplitter);

  TColoredFace = class(TPanel)
  public
    Told: Integer;
    function SurfaceColor: TColor; override;
  protected
    procedure ShowingChanged; override;
  end;

function TColoredFace.SurfaceColor: TColor;
begin
  Result := $0000C0FF;
end;

procedure TColoredFace.ShowingChanged;
begin
  inherited;
  Inc(Told);
end;

{ the chosen tab was white under a page filled by a chart of another color }
procedure TControlsTests.PageControl_TabTakesThePagesColor;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 400, 300);
    var Pages := TPageControl.Create(Host);
    Pages.Parent := Host;
    Pages.Align := alClient;
    var First := Pages.AddTab('one');
    var Second := Pages.AddTab('two');
    var Face := TColoredFace.Create(Host);
    Face.Parent := First;
    Face.Align := alClient;
    AssertEquals('the page filled by one control tells its color', $0000C0FF, Integer(First.FilledColor));
    AssertEquals('an empty page tells none', Integer(clNone), Integer(Second.FilledColor));
    Second.TabColor := clRed;
    AssertEquals('a color set on the tab', Integer(clRed), Integer(Second.TabColor));
  finally
    Host.Free;
  end;
end;

{ a web view stayed over the other tabs: nothing told it that its page was hidden }
procedure TControlsTests.Control_HearsWhenItsParentHides;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Outer := TPanel.Create(Host);
    Outer.Parent := Host;
    var Face := TColoredFace.Create(Host);
    Face.Parent := Outer;
    var Before := Face.Told;
    Outer.Visible := False;
    AssertEquals('told when the panel it is in hides', Before + 1, Face.Told);
    Face.Visible := False;
    AssertEquals('and when it hides itself', Before + 2, Face.Told);
  finally
    Host.Free;
  end;
end;

{ a splitter at the top or bottom showed the left-right pointer: the pointer of a control without a window
  comes from CursorAt }
procedure TControlsTests.Splitter_CursorFollowsItsSide;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Bar := TSplitterCursor.Create(Host);
    Bar.Parent := Host;
    Bar.Align := alLeft;
    AssertEquals('at the left', Integer(crSizeWE), Integer(Bar.CursorAt(1, 1)));
    Bar.Align := alBottom;
    AssertEquals('at the bottom', Integer(crSizeNS), Integer(Bar.CursorAt(1, 1)));
    Bar.Cursor := crHandPoint;
    AssertEquals('one set by hand stays', Integer(crHandPoint), Integer(Bar.CursorAt(1, 1)));
  finally
    Host.Free;
  end;
end;


procedure TControlsTests.ColumnResizedCounted(ASender: TObject; AColumn: TLogColumn);
begin
  Inc(ColumnResizes);
end;

procedure TControlsTests.FilterChangedCounted(ASender: TObject);
begin
  Inc(FilterChanges);
end;

{ the header's filters: the values of a column, tags left out by name (a new tag shows), what tells the application }
procedure TControlsTests.LogViewer_HeaderFiltersByLevelAndTag;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 640, 260);
    var Viewer := TLogViewer.Create(Host);
    Viewer.Parent := Host;
    Viewer.Align := alClient;
    Viewer.Visibility.ShowLevel := True;
    Viewer.Visibility.ShowTag := True;
    Viewer.Log('one', llInfo, 'beta');
    Viewer.Log('two', llError, 'alpha');
    Viewer.Log('three', llInfo);
    Viewer.Log('four', llWarning, 'beta');
    Host.Show;
    Application.ProcessMessages;

    AssertEquals('the tags there are, the empty one too', ',alpha,beta', string.Join(',', Viewer.ColumnValues(lcTag)));
    AssertEquals('every level', 6, Length(Viewer.ColumnValues(lcLevel)));
    AssertFalse(Viewer.ColumnFiltered(lcTag));

    var Plain := Viewer.HeaderColumnRect(lcLevel).Width;
    Viewer.Visibility.ShowHeaderFilters := True;
    AssertTrue('room for the button', Viewer.HeaderColumnRect(lcLevel).Width >= Plain);
    AssertTrue('the tag''s header follows the level''s',
      Viewer.HeaderColumnRect(lcTag).Left = Viewer.HeaderColumnRect(lcLevel).Right);

    FilterChanges := 0;
    Viewer.OnFilterChanged := FilterChangedCounted;
    Viewer.Filter.ExcludedTags.Add('beta');
    AssertEquals('the application is told', 1, FilterChanges);
    AssertEquals('beta is left out', 2, Viewer.FilteredCount);
    AssertTrue(Viewer.ColumnFiltered(lcTag));
    Viewer.Log('five', llInfo, 'gamma');
    Application.ProcessMessages;
    AssertEquals('a new tag shows', 3, Viewer.FilteredCount);
    Viewer.Filter.ExcludedTags.Add('');
    AssertEquals('the lines without a tag too', 2, Viewer.FilteredCount);

    Viewer.Filter.Levels := [llError, llInfo];
    Viewer.SearchTerms := ['thr', 'ONE'];
    Application.ProcessMessages;
    Host.SaveScreenshot(PictureFile('logheader.bmp'));
    Viewer.SearchTerms := nil;
    Viewer.Filter.Levels := [llError];
    AssertTrue(Viewer.ColumnFiltered(lcLevel));
    AssertEquals(1, Viewer.FilteredCount);
    Viewer.ClearHeaderFilters;
    AssertEquals('all again', 5, Viewer.FilteredCount);

    { the list under the header: every value checked, "all" first; a check applies at once, the list stays }
    var Seen := '';
    PopupDriver := procedure(APopup: TPopupControl)
      begin
        var List := APopup.Controls[0] as TCheckGroup;
        Seen := Format('%d items, %d checked', [List.Items.Count, List.CheckedCount]);
        List.Checked[2] := False;
        List.OnItemCheck(List, 2);
        Seen := Seen + Format(', then %d shown, all %s', [Viewer.FilteredCount, BoolToStr(List.Checked[0], True)]);
        List.Checked[0] := True;
        List.OnItemCheck(List, 0);
      end;
    try
      Viewer.ShowHeaderFilter(lcTag);
    finally
      PopupDriver := nil;
    end;
    AssertEquals('the tags'' list', '5 items, 5 checked, then 4 shown, all False', Seen);
    AssertEquals('"all" checks every one again', 5, Viewer.FilteredCount);
    AssertFalse(Viewer.ColumnFiltered(lcLevel) or Viewer.ColumnFiltered(lcTag));
    Viewer.OnFilterChanged := nil;
  finally
    Host.Free;
  end;
end;

{ a line without a tag left the tag's column out: its message began where the tag would be }
procedure TControlsTests.LogViewer_MessageStartsAfterAnEmptyTag;
begin
  var Picture := PictureFile('logtag.bmp');
  var Shot := autofree TBitmap.Create;
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 640, 200);
    var Viewer := TLogViewer.Create(Host);
    Viewer.Parent := Host;
    Viewer.Align := alClient;
    Viewer.NewestFirst := False;
    Viewer.Visibility.ShowHeader := False;
    Viewer.Visibility.ShowTimestamp := False;
    Viewer.Visibility.ShowBookmarks := False;
    Viewer.Visibility.ShowTag := True;
    Viewer.Log(StringOfChar('M', 30), llInfo, 'TT');
    Viewer.Log(StringOfChar('M', 30));
    Host.Show;
    Application.ProcessMessages;
    Host.SaveScreenshot(Picture);
    Shot.LoadFromFile(Picture);

    { where the ink of each row of pixels ends: the same for the rows of both messages (the rows with only the
      tag's ink end far to the left and are left out) }
    var Canvas := Shot.Canvas;
    var Edge := Shot.Width * 4 div 5;
    var Ends: TArray<Integer>;
    var Furthest := -1;
    for var Y := 0 to Shot.Height - 1 do
    begin
      var Ground := Canvas.Pixels[Edge, Y];
      for var X := Edge - 1 downto 0 do
        if Canvas.Pixels[X, Y] <> Ground then
        begin
          Ends := Ends + [X];
          Furthest := Max(Furthest, X);
          Break;
        end;
    end;

    var Rows := 0;
    var Nearest := Furthest;
    for var Reached in Ends do
      if Reached > Furthest div 2 then
      begin
        Inc(Rows);
        Nearest := Min(Nearest, Reached);
      end;
    AssertTrue(Format('both messages are drawn (%d rows of ink, to %d)', [Rows, Furthest]), (Rows >= 8) and (Furthest > 100));
    AssertTrue(Format('and end at the same place (%d and %d)', [Nearest, Furthest]), Furthest - Nearest <= 4);
  finally
    Host.Free;
  end;
end;

{ a column's own footer text comes before its function, also for what exports and screen readers read }
procedure TControlsTests.Grid_FooterShowsTheApplicationsText;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 480, 260);
    var Grid := TGrid.Create(Host);
    Grid.Parent := Host;
    Grid.Align := alClient;
    for var I := 0 to 2 do
      Grid.Columns.Add.Width := 100;
    Grid.RowCount := 2;
    Grid.Cells[1, 0] := '10';
    Grid.Cells[1, 1] := '20';
    Grid.ShowFooter := True;
    Grid.Columns[1].FooterFunction := ffSum;
    Host.Show;
    Application.ProcessMessages;

    var Summed := Grid.FooterValue(1);
    AssertTrue('the function''s value: ' + Summed, Pos('30', Summed) > 0);
    Grid.Columns[0].FooterText := 'total';
    Grid.Columns[1].FooterText := '-1,000';
    Grid.Columns[1].FooterBold := True;
    Application.ProcessMessages;
    AssertEquals('total', Grid.FooterValue(0));
    AssertEquals('-1,000', Grid.FooterValue(1));
    { a band with a box around each value, none where there is no value: looked at in the capture }
    Host.SaveScreenshot(PictureFile('gridfooter.bmp'));
    Grid.Columns[1].FooterText := '';
    AssertEquals('the function again without a text', Summed, Grid.FooterValue(1));
  finally
    Host.Free;
  end;
end;

type
  TGridHints = class(TGrid);

{ a cell's hint that fits in the form is drawn on the form's overlay, not in a window of its own: hiding only the
  window left it there - after the cell's text changed, on another page }
procedure TControlsTests.Grid_CellHintInsideTheFormIsTakenAway;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 480, 260);
    var Grid := TGridHints.Create(Host);
    Grid.Parent := Host;
    Grid.Align := alClient;
    for var I := 0 to 2 do
      Grid.Columns.Add.Width := 100;
    Grid.RowCount := 5;
    Host.Show;
    Application.ProcessMessages;

    var Before := Host.OverlayCount;
    Grid.ShowCellHintAt(0, 1, 'a longer text');
    AssertEquals('the hint is on the form''s overlay', Before + 1, Host.OverlayCount);
    Grid.ShowCellHintAt(-1, -1, '');
    AssertEquals('and is taken away from it', Before, Host.OverlayCount);
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Grid_EmptyBoxShowsOnTheSelectedRow;
begin
  var Picture := PictureFile('gridbox.bmp');
  var Shot := autofree TBitmap.Create;
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 360, 220);
    var Grid := TGrid.Create(Host);
    Grid.Parent := Host;
    Grid.Align := alClient;
    Grid.HideSelection := False;
    Grid.SelectionMode := smRow;
    for var I := 0 to 2 do
      Grid.Columns.Add.Width := 100;
    { a check box and a radio button }
    for var I := 0 to 1 do
    begin
      Grid.Columns[I].EditorKind := ekCheckBox;
      Grid.Columns[I].CheckMode := cmAlways;
      Grid.Columns[I].CheckExclusive := I = 1;
    end;
    Grid.RowCount := 5;
    Grid.Col := 2;
    Grid.Row := 2;
    Host.Show;
    Application.ProcessMessages;
    Host.SaveScreenshot(Picture);
    Shot.LoadFromFile(Picture);

    var Canvas := Shot.Canvas;
    var Factor := Shot.Width / Host.ClientWidth;
    var Pixel := function(ACol, ARow, AFromCenter: Integer): Integer
      begin
        var Cell := Grid.CellRect(ACol, ARow);
        Result := Canvas.Pixels[Round((Cell.CenterPoint.X + AFromCenter) * Factor), Round(Cell.CenterPoint.Y * Factor)];
      end;
    { This has failed a few times in a run among other tests and never alone: when it does, the picture is kept
      in the pictures of this process, which stay after a failure (TestPictures), and the message says what was read
      and where the pointer was. }
    var Pointer: TPoint;
    GetCursorPos(Pointer);
    if Pixel(0, 2, 20) = Pixel(0, 4, 20) then
      TFile.Copy(Picture, TPath.ChangeExtension(Picture, '.failed.bmp'), True);
    Chk.IsTrue(Pixel(0, 2, 20) <> Pixel(0, 4, 20), Format('the row is selected: $%x in row 2 and row 4, the picture %d x %d ' +
      'for a client area of %d x %d, the grid''s row %d, the pointer at %d, %d, the foreground window $%x (this form $%x)',
      [Pixel(0, 2, 20), Shot.Width, Shot.Height, Host.ClientWidth, Host.ClientHeight, Grid.Row, Pointer.X, Pointer.Y,
      NativeUInt(GetForegroundWindow), NativeUInt(Host.Handle)]));
    for var I := 0 to 1 do
      Chk.AreEqual(Pixel(I, 4, 0), Pixel(I, 2, 0), if I = 0 then 'check box' else 'radio button');
  finally
    Host.Free;
    if TFile.Exists(Picture) then
      TFile.Delete(Picture);
  end;
end;

{ a form file sets only what is published }
procedure TControlsTests.SegmentItems_AreForTheFormFile;
begin
  for var PropertyName in ['Caption', 'Enabled', 'IconName', 'ImageIndex', 'Tag', 'Width'] do
    Chk.IsTrue(IsPublishedProp(TSegmentItem, PropertyName), PropertyName);
end;

{ a 32 bit picture whose header names the colours' places (BI_BITFIELDS), as Windows makes of a screen shot }
procedure TControlsTests.Bitmap_ReadsAScreenShotsMasks;
begin
  var Stream := autofree TMemoryStream.Create;
  var FileHeader := Default(TBitmapFileHeader);
  var Info := Default(TBitmapInfoHeader);
  Info.biSize := SizeOf(Info);
  Info.biWidth := 2;
  Info.biHeight := 1;
  Info.biPlanes := 1;
  Info.biBitCount := 32;
  Info.biCompression := BI_BITFIELDS;
  FileHeader.bfType := $4D42;
  FileHeader.bfOffBits := SizeOf(FileHeader) + SizeOf(Info) + 12;
  FileHeader.bfSize := FileHeader.bfOffBits + 8;
  Stream.WriteBuffer(FileHeader, SizeOf(FileHeader));
  Stream.WriteBuffer(Info, SizeOf(Info));
  for var Value: Cardinal in [Cardinal($FF0000), Cardinal($FF00), Cardinal($FF), Cardinal($112233), Cardinal($445566)] do
    Stream.WriteBuffer(Value, SizeOf(Value));
  Stream.Position := 0;
  var Bitmap := autofree TBitmap.Create;
  Bitmap.LoadFromStream(Stream);
  Chk.AreEqual($332211, Integer(Bitmap.Canvas.Pixels[0, 0]), 'the first pixel');
  Chk.AreEqual($665544, Integer(Bitmap.Canvas.Pixels[1, 0]), 'the second');
end;

{ the calendar a date picker drops has the picker's own settings }
procedure TControlsTests.DatePickers_DropTheirWeekOptions;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Picker := TDateTimePicker.Create(Host);
    Picker.Parent := Host;
    Picker.WeekOptions.UseKoreanHolidays := True;
    var Range := TDateRangePicker.Create(Host);
    Range.Parent := Host;
    Range.WeekOptions.UseKoreanHolidays := True;

    var Name := '';
    var Dropped := 0;
    PopupDriver := procedure(APopup: TPopupControl)
      begin
        for var I := 0 to APopup.ControlCount - 1 do
          if (APopup.Controls[I] is TMonthCalendar) and
            TMonthCalendar(APopup.Controls[I]).WeekOptions.IsHoliday(EncodeDate(2026, 5, 1), Name) then
            Inc(Dropped);
      end;
    Picker.Perform(Vcl.DateTimePicker.CM_SCUIA_EXPAND, 1, 0);
    Chk.AreEqual(1, Dropped, 'the date picker''s');
    Chk.AreEqual('노동절', Name);
    Range.Buttons[0].OnClick(Range);
    Chk.AreEqual(2, Dropped, 'the range picker''s');
  finally
    PopupDriver := nil;
    Host.Free;
  end;
end;

procedure TControlsTests.HolidayColor_RedUnlessSet;
begin
  var Calendar := TMonthCalendar.Create(nil);
  var Other := TMonthCalendar.Create(nil);
  try
    var Options := Calendar.WeekOptions;
    var LaborDay := EncodeDate(2026, 5, 1);
    Chk.AreEqual(Integer(clBlack), Integer(Options.TextColorFor(LaborDay, clBlack)), 'the holidays are off');
    Options.UseKoreanHolidays := True;
    Chk.AreEqual(Integer(clRed), Integer(Options.TextColorFor(LaborDay, clBlack)), 'red');
    Chk.AreEqual(Integer(clBlack), Integer(Options.TextColorFor(EncodeDate(2026, 5, 4), clBlack)), 'a weekday');
    Options.HolidayColor := clBlue;
    Other.WeekOptions := Options;
    Chk.AreEqual(Integer(clBlue), Integer(Other.WeekOptions.TextColorFor(LaborDay, clBlack)), 'the colour set');
    Options.HolidayColor := clNone;
    Chk.AreEqual(Integer(clBlack), Integer(Options.TextColorFor(LaborDay, clBlack)), 'no colour');
  finally
    Other.Free;
    Calendar.Free;
  end;
end;

{ a left click at a point of the screen: the form's window takes it and hands it to the control there }
procedure ClickOn(AForm: TForm; APoint: TPoint);
begin
  Winapi.Windows.ScreenToClient(AForm.Handle, APoint);
  SendMessage(AForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLong(APoint.X, APoint.Y));
  SendMessage(AForm.Handle, WM_LBUTTONUP, 0, MakeLong(APoint.X, APoint.Y));
end;

{ in the narrow rail a group is a line: its icons stay, and the line takes no click, key or UI Automation }
procedure TControlsTests.NavView_CompactIgnoresFoldedGroups;

  function Shown(ANav: TNavView): string;
  begin
    Result := '';
    for var Element in (ANav as IAccessibleControl).UIAElements do
      Result := Result + Element.Name + ' ';
  end;

begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 400, 500);
    var Nav := TNavView.Create(Host);
    Nav.Parent := Host;
    Nav.SetBounds(0, 0, 240, 400);
    Nav.Header.ShowHamburger := False;
    var Group := Nav.Items.Add;
    Group.Kind := nikGroupHeader;
    Group.Caption := 'Group';
    for var ItemName in ['One', 'Two'] do
    begin
      var Item := Nav.Items.Add;
      Item.Key := ItemName;
      Item.Caption := ItemName;
    end;
    Nav.SelectedKey := 'Two';
    Vcl.Base.Forms.Application.Unattended := True;
    Host.Show;
    Chk.AreEqual('Group One Two ', Shown(Nav), 'wide');
    Nav.AnimateCollapse := False;
    ClickOn(Host, (Nav as IAccessibleControl).UIAElements[0].Bounds.CenterPoint);
    Chk.IsTrue(Group.Collapsed, 'wide: a click on the group folds it');
    Group.Collapsed := False;

    Nav.DisplayMode := nvmCompact;
    Chk.AreEqual('One Two ', Shown(Nav), 'narrow: the line is no element');
    { down the rail to the first icon: over the line }
    var Elements := (Nav as IAccessibleControl).UIAElements;
    var FirstTop := Nav.ScreenToClient(Elements[0].Bounds.TopLeft).Y;
    for var Y := 0 to FirstTop - 1 do
      ClickOn(Host, Nav.ClientToScreen(Point(10, Y)));
    Chk.IsFalse(Group.Collapsed, 'a click on the line folds nothing');
    Nav.Perform(WM_KEYDOWN, VK_HOME, 0);
    Chk.AreEqual('One', Nav.SelectedKey, 'Home goes to the first icon');
    Nav.Perform(WM_KEYDOWN, VK_UP, 0);
    Nav.Perform(WM_KEYDOWN, VK_RETURN, 0);
    Chk.IsFalse(Group.Collapsed, 'the keyboard does not reach the line');

    Group.Collapsed := True;
    Chk.AreEqual('One Two ', Shown(Nav), 'narrow: a folded group keeps its icons');
    Nav.DisplayMode := nvmExpanded;
    Chk.IsTrue(Group.Collapsed, 'still folded');
    Chk.AreEqual('Group ', Shown(Nav), 'wide: folded again');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.NavClicked(ASender: TObject; AItem: TNavItem);
begin
  FNavClicks := FNavClicks + AItem.Caption + ' ';
end;

{ OnItemClick comes for the items at the bottom too, with the item clicked when the body has one of the same key }
procedure TControlsTests.NavView_FooterItemIsClicked;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Nav := TNavView.Create(Host);
    Nav.Parent := Host;
    Nav.SetBounds(0, 0, 240, 400);
    Nav.OnItemClick := NavClicked;
    for var ItemName in ['Home', 'Both'] do
    begin
      var Item := Nav.Items.Add;
      Item.Key := ItemName;
      Item.Caption := ItemName;
    end;
    for var ItemName in ['Settings', 'Both'] do
    begin
      var Item := Nav.FooterItems.Add;
      Item.Key := ItemName;
      Item.Caption := 'Footer' + ItemName;
    end;
    Vcl.Base.Forms.Application.Unattended := True;
    Host.Show;
    { shown, it takes the focus and chooses the first item }
    FNavClicks := '';
    for var Element in (Nav as IAccessibleControl).UIAElements do
    begin
      ClickOn(Host, Element.Bounds.CenterPoint);
    end;
    Chk.AreEqual('Home Both FooterSettings FooterBoth ', FNavClicks);
  finally
    Host.Free;
  end;
end;

{ the rail shows no sub items: Enter and Right drop them, as a click does, and fold nothing }
procedure TControlsTests.NavView_CompactKeysOpenTheSubItems;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Nav := TNavView.Create(Host);
    Nav.Parent := Host;
    Nav.SetBounds(0, 0, 240, 400);
    var Item := Nav.Items.Add;
    Item.Key := 'parent';
    Item.Caption := 'Parent';
    var Child := Item.SubItems.Add;
    Child.Key := 'child';
    Child.Caption := 'Child';
    Nav.DisplayMode := nvmCompact;
    var Before := Item.Collapsed;
    var Dropped := 0;
    PopupDriver := procedure(APopup: TPopupControl)
      begin
        Inc(Dropped);
      end;
    Nav.Perform(WM_KEYDOWN, VK_HOME, 0);
    Nav.Perform(WM_KEYDOWN, VK_RETURN, 0);
    Chk.AreEqual(1, Dropped, 'Enter');
    Nav.Perform(WM_KEYDOWN, VK_RIGHT, 0);
    Chk.AreEqual(2, Dropped, 'Right');
    Nav.Perform(WM_KEYDOWN, VK_LEFT, 0);
    Chk.AreEqual(2, Dropped, 'Left drops nothing');
    Chk.IsTrue(Item.Collapsed = Before, 'nothing is folded');
  finally
    PopupDriver := nil;
    Host.Free;
  end;
end;

type
  TFocusedNav = class(TNavView)
  end;

procedure TControlsTests.NavChosen(ASender: TObject; AItem: TNavItem);
begin
  Inc(FRuns);
end;

{ taking the focus - the window's first control when it opens - is not choosing: an application opened a page for it }
procedure TControlsTests.NavView_FocusChoosesNothing;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Nav := TFocusedNav.Create(Host);
    Nav.Parent := Host;
    Nav.SetBounds(0, 0, 200, 300);
    FRuns := 0;
    Nav.OnItemSelected := NavChosen;
    Nav.AddItem('one', 'One');
    Nav.AddItem('two', 'Two');
    Nav.DoEnter;
    Chk.AreEqual(0, FRuns, 'the focus chooses nothing');
    Chk.AreEqual('', Nav.SelectedKey, 'nothing is selected');
    Nav.Perform(WM_KEYDOWN, VK_DOWN, 0);
    Chk.AreEqual(1, FRuns, 'an arrow key does');
  finally
    Host.Free;
  end;
end;

{ it writes with WM_SETTEXT }
procedure TControlsTests.UpDown_WritesItsEdit;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Number := TEdit.Create(Host);
    Number.Parent := Host;
    var Arrows := TUpDown.Create(Host);
    Arrows.Parent := Host;
    Arrows.Associate := Number;
    Arrows.Position := 42;
    Chk.AreEqual('42', Number.Text);
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Counted(ASender: TObject);
begin
  Inc(FRuns);
end;

{ what an application did with LB_, CB_, LVM_, TVM_ messages, by methods }
procedure TControlsTests.ListBox_FindsAndScrolls;
begin
  var Host := TForm.CreateNew(nil);
  try
    var List := TListBox.Create(Host);
    List.Parent := Host;
    List.SetBounds(0, 0, 200, 120);
    for var I := 0 to 39 do
      List.Add('Item ' + IntToStr(I));
    Chk.AreEqual(1, List.FindItem('item 1'), 'the first that begins so');
    Chk.AreEqual(10, List.FindItem('item 1', 1), 'the next');
    Chk.AreEqual(1, List.FindItem('item 1', 19), 'and round again');
    Chk.AreEqual(-1, List.FindItem('none'));
    Chk.AreEqual(-1, List.FindExact('Item'));
    Chk.AreEqual(12, List.FindExact('ITEM 12'));
    Chk.IsTrue(List.SelectString('Item 30'));
    Chk.AreEqual(30, List.SelectedIndex);
    Chk.IsFalse(List.SelectString('none'));
    Chk.AreEqual(30, List.SelectedIndex, 'the choice stays');

    List.TopIndex := 5;
    Chk.AreEqual(5, List.TopIndex);
    Chk.AreEqual(5, List.ItemAtY(List.ItemRect(5).Top + 1));
    Chk.IsTrue(List.ItemRect(4).Top < List.ItemRect(5).Top);
    Chk.IsTrue(List.ItemRect(40).IsEmpty, 'past the last');

    List.MultiSelect := True;
    List.ClearSelection;
    List.SelectRange(4, 2);
    Chk.AreEqual(3, Integer(Length(List.SelectedIndices)));
    Chk.AreEqual(2, List.SelectedIndices[0]);
    List.SelectRange(3, 3, False);
    Chk.AreEqual(2, Integer(Length(List.SelectedIndices)));
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.ListView_FindsAndScrolls;
begin
  var Host := TForm.CreateNew(nil);
  try
    var List := TListView.Create(Host);
    List.Parent := Host;
    List.SetBounds(0, 0, 240, 160);
    List.ViewStyle := lvsReport;
    List.Columns.Add.Width := 100;
    for var I := 0 to 59 do
      List.AddItem('Row ' + IntToStr(I));
    Chk.AreEqual(2, List.FindItem('row 2'));
    Chk.AreEqual(20, List.FindItem('row 2', 2));
    Chk.AreEqual(25, List.FindExact('row 25'));
    Chk.IsTrue(List.SelectString('row 7'));
    Chk.AreEqual(7, List.SelectedIndex);
    List.TopIndex := 12;
    Chk.AreEqual(12, List.TopIndex);
    var Place := List.ItemRect(13);
    Chk.AreEqual(13, List.ItemAtPos(Place.Left + 5, Place.Top + 1));
    Chk.IsTrue((List.VisibleRowCount > 1) and (List.VisibleRowCount < 60), 'rows in view: ' + IntToStr(List.VisibleRowCount));
  finally
    Host.Free;
  end;
end;

{ the group headers are rows too: the item's place was that of a row above it }
procedure TControlsTests.ListView_GroupedItemRect;
begin
  var Host := TForm.CreateNew(nil);
  try
    var List := TListView.Create(Host);
    List.Parent := Host;
    List.SetBounds(0, 0, 240, 260);
    List.ViewStyle := lvsReport;
    List.Columns.Add.Width := 100;
    for var Name in TArray<string>.Create('A', 'B', 'C') do
      List.AddItem(Name);
    List.GroupColumn := 0;
    Chk.IsTrue(List.RowCount > 3, 'the groups have headers');
    for var I := 0 to 2 do
      Chk.AreEqual(I, List.ItemAtPos(5, List.ItemRect(I).Top + 1));
    Chk.AreEqual(List.RowItemIndex(1), List.TopIndex, 'the first item under the first header');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.TreeView_FindsSortsAndScrolls;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Tree := TTreeView.Create(Host);
    Tree.Parent := Host;
    Tree.SetBounds(0, 0, 200, 120);
    var Pear := Tree.AddNode('Pear');
    var Seed := Pear.AddChild('Seed');
    Pear.AddChild('Core');
    var Apple := Tree.AddNode('Apple');
    Apple.AddChild('Seed');
    for var I := 0 to 29 do
      Tree.AddNode('Z' + IntToStr(I + 10));
    Chk.IsTrue(Tree.FindNode('seed') = Seed, 'in a closed branch too');
    Chk.IsTrue(Tree.FindNode('seed', Seed) = Apple.Children[0], 'the next one');
    Chk.IsTrue(Tree.FindNode('see') = nil);
    Chk.IsTrue(Tree.FindNode('see', nil, False) = Seed);
    Chk.IsTrue(Tree.NodeRect(Seed).IsEmpty, 'no row for it');
    Chk.AreEqual(32, Tree.RowCount);

    Tree.SelectNode(Pear);
    Tree.SortNodes;
    Chk.AreEqual('Apple', Tree.RootNodes[0].Text);
    Chk.AreEqual('Core', Pear.Children[0].Text, 'the children too');
    Chk.IsTrue(Tree.SelectedNode = Pear, 'the chosen node stays chosen');

    Tree.TopNode := Tree.RootNodes[8];
    Chk.IsTrue(Tree.TopNode = Tree.RootNodes[8]);
    Tree.SortNodes(function(ALeft, ARight: TTreeNode): Integer
      begin
        Result := CompareText(ARight.Text, ALeft.Text);
      end);
    Chk.AreEqual('Z39', Tree.RootNodes[0].Text);
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Combo_FindsAndDrops;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var Combo := TComboBox.Create(Host);
    Combo.Parent := Host;
    Combo.SetBounds(10, 10, 150, 26);
    for var Name in TArray<string>.Create('Apple', 'Apricot', 'Pear') do
      Combo.Items.Add(Name);
    Chk.AreEqual(1, Combo.FindItem('ap', 0));
    Chk.AreEqual(-1, Combo.FindExact('ap'));
    Chk.IsTrue(Combo.SelectString('pe'));
    Chk.AreEqual(2, Combo.ItemIndex);
    Combo.DeleteSelected;
    Chk.AreEqual(2, Combo.Items.Count);
    Chk.AreEqual(-1, Combo.ItemIndex);

    Host.Show;
    FRuns := 0;
    Combo.OnCloseUp := Counted;
    Combo.DroppedDown := True;
    Chk.IsFalse(Combo.DroppedDown, 'it returns at once');
    var Opened := False;
    Vcl.Base.Forms.Queue(procedure
      begin
        Opened := Combo.DroppedDown;
        Combo.DroppedDown := False;
      end);
    for var I := 1 to 50 do
    begin
      Application.ProcessMessages;
      if FRuns > 0 then
        Break;
      Sleep(5);
    end;
    Chk.IsTrue(Opened, 'the list was open');
    Chk.AreEqual(1, FRuns, 'OnCloseUp');
    Chk.IsFalse(Combo.DroppedDown);
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Picker_Drops;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var Picker := TDateTimePicker.Create(Host);
    Picker.Parent := Host;
    Picker.SetBounds(10, 10, 150, 26);
    Host.Show;
    Picker.DroppedDown := True;
    var Opened := False;
    Vcl.Base.Forms.Queue(procedure
      begin
        Opened := Picker.DroppedDown;
        Picker.DroppedDown := False;
      end);
    for var I := 1 to 20 do
    begin
      Application.ProcessMessages;
      Sleep(5);
    end;
    Chk.IsTrue(Opened, 'the calendar was open');
    Chk.IsFalse(Picker.DroppedDown);
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Progress_Steps;
begin
  var Bar := TProgressBar.Create(nil);
  try
    Bar.Position := 85;
    Bar.StepIt;
    Chk.AreEqual(95, Bar.Position);
    Bar.StepIt;
    Chk.AreEqual(5, Bar.Position, 'round again');
    Bar.StepBy(500);
    Chk.AreEqual(100, Bar.Position, 'no further than the end');
    Bar.Step := 3;
    Bar.Position := 0;
    Bar.StepIt;
    Chk.AreEqual(3, Bar.Position);
  finally
    Bar.Free;
  end;
end;

procedure TControlsTests.ScrollBar_SetParams;
begin
  var Bar := TScrollBar.Create(nil);
  try
    Bar.SetParams(150, 100, 200);
    Chk.AreEqual(150, Bar.Position);
    Bar.SetParams(500, 0, 50);
    Chk.AreEqual(50, Bar.Position);
    Chk.AreEqual(50, Bar.Max);
  finally
    Bar.Free;
  end;
end;

procedure TControlsTests.TabControl_HitTest;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Tabs := TTabControl.Create(Host);
    Tabs.Parent := Host;
    Tabs.SetBounds(0, 0, 300, 100);
    Tabs.Tabs.Add('One');
    Tabs.Tabs.Add('Two');
    var Place := Tabs.TabRect(1).CenterPoint;
    Chk.AreEqual(1, Tabs.TabAtPos(Place.X, Place.Y));
    Chk.AreEqual(-1, Tabs.TabAtPos(290, Place.Y), 'beside the tabs');
    Chk.AreEqual(-1, Tabs.TabAtPos(Place.X, 90), 'below them');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Refuse(ASender: TObject; var AAllowChange: Boolean);
begin
  Inc(FRuns);
  AAllowChange := False;
end;

procedure TControlsTests.RefuseEdit(ASender: TObject; AItem: TListItem; var AAllowEdit: Boolean);
begin
  AAllowEdit := False;
end;

procedure TControlsTests.Edited(ASender: TObject; AItem: TListItem; var AText: string);
begin
  AText := AText + '!';
end;

procedure TControlsTests.Combo_Sorted;
begin
  var Combo := TComboBox.Create(nil);
  try
    for var Name in TArray<string>.Create('pear', 'Apple', 'fig') do
      Combo.Items.Add(Name);
    Combo.ItemIndex := 0;
    Combo.Sorted := True;
    Chk.AreEqual('Apple,fig,pear', Combo.Items.CommaText);
    Chk.AreEqual(2, Combo.ItemIndex, 'pear stays chosen');
    Chk.AreEqual(1, Combo.Items.AddObject('Banana', Combo));
    Chk.IsTrue(Combo.Items.Objects[1] = Combo);
    Chk.AreEqual(3, Combo.ItemIndex);
    Combo.Items.Add('fig');
    Chk.AreEqual('Apple,Banana,fig,fig,pear', Combo.Items.CommaText, 'two of the same');
    Combo.Items[0] := 'zoo';
    Combo.Items.Insert(0, 'yak');
    Chk.AreEqual('yak', Combo.Items[0], 'where it was put');
    Chk.AreEqual(1, Combo.Items.IndexOf('zoo'));
  finally
    Combo.Free;
  end;
end;

procedure TControlsTests.ListBox_Sorted;
begin
  var Host := TForm.CreateNew(nil);
  try
    var List := TListBox.Create(Host);
    List.Parent := Host;
    for var Name in TArray<string>.Create('pear', 'Apple', 'fig') do
      List.Add(Name);
    List.SelectedIndex := 0;
    List.Sorted := True;
    Chk.AreEqual('Apple,fig,pear', List.Strings.CommaText);
    Chk.AreEqual(2, List.SelectedIndex, 'pear stays chosen');
    Chk.AreEqual(1, List.Add('Banana').Index);
    Chk.AreEqual(3, List.SelectedIndex);
    Chk.AreEqual(2, List.Strings.AddObject('cat', Host));
    Chk.IsTrue(List.Items[2].Data = Host, 'its own object');
    List.AddGroupHeader('More');
    List.Add('zoo');
    List.Add('ant');
    Chk.AreEqual('Apple,Banana,cat,fig,pear,More,ant,zoo', List.Strings.CommaText, 'each group by itself');
    List.Strings.Insert(0, 'yak');
    Chk.AreEqual('yak', List.Items[0].Caption, 'where it was put');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.ListView_EditsInPlace;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var List := TListView.Create(Host);
    List.Parent := Host;
    List.SetBounds(0, 0, 240, 160);
    List.Columns.Add.Width := 100;
    for var Name in TArray<string>.Create('A', 'B', 'C') do
      List.AddItem(Name);
    Host.Show;
    for var Style := Low(TListViewStyle) to High(TListViewStyle) do
    begin
      List.ViewStyle := Style;
      List.AllowItemEdit := False;
      List.BeginItemEdit(1);
      Chk.IsFalse(List.IsEditing, 'not allowed');
      List.AllowItemEdit := True;
      List.Items[1].Caption := 'B';
      List.OnEdited := Edited;
      List.BeginItemEdit(1);
      Chk.IsTrue(List.IsEditing);
      var Editor: TEdit := nil;
      for var I := 0 to List.ComponentCount - 1 do
        if List.Components[I] is Vcl.Edit.TEdit then
          Editor := TEdit(List.Components[I]);
      Chk.AreEqual('B', Editor.Text);
      Chk.IsTrue(List.ItemRect(1).IntersectsWith(Editor.BoundsRect), 'over its item');
      Editor.Text := 'New';
      List.EndItemEdit(True);
      Chk.AreEqual('New!', List.Items[1].Caption);
      Chk.IsFalse(Editor.Visible);
      List.BeginItemEdit(1);
      Editor.Text := 'Other';
      List.EndItemEdit(False);
      Chk.AreEqual('New!', List.Items[1].Caption, 'dropped');
    end;
    List.BeginItemEdit(1);
    List.Items.Delete(1);
    Chk.IsFalse(List.IsEditing, 'its item is gone');
    List.OnEditing := RefuseEdit;
    List.BeginItemEdit(0);
    Chk.IsFalse(List.IsEditing, 'refused');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Pages_AskBeforeChanging;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var Pages := TPageControl.Create(Host);
    Pages.Parent := Host;
    Pages.SetBounds(0, 0, 300, 100);
    Pages.AddTab('One');
    Pages.AddTab('Two');
    Pages.ActiveTabIndex := 0;
    FRuns := 0;
    Pages.OnChanging := Refuse;
    Pages.SelectNextPage(True);
    Chk.AreEqual(0, Pages.ActiveTabIndex);
    Chk.AreEqual(1, FRuns);
    (Pages as IAccessibleControl).UIAElementSelect(1);
    Chk.AreEqual(0, Pages.ActiveTabIndex);
    Pages.ActiveTabIndex := 1;
    Chk.AreEqual(1, Pages.ActiveTabIndex, 'the code is not asked');
    Chk.AreEqual(2, FRuns);

    var Tabs := TTabControl.Create(Host);
    Tabs.Parent := Host;
    Tabs.SetBounds(0, 100, 300, 100);
    Tabs.Tabs.Add('One');
    Tabs.Tabs.Add('Two');
    Tabs.TabIndex := 0;
    Tabs.OnChanging := Refuse;
    Host.Show;
    var Place := Tabs.TabRect(1).CenterPoint;
    ClickOn(Host, Tabs.ClientToScreen(Place));
    Chk.AreEqual(3, FRuns);
    Chk.AreEqual(0, Tabs.TabIndex);
    Tabs.OnChanging := nil;
    ClickOn(Host, Tabs.ClientToScreen(Place));
    Chk.AreEqual(1, Tabs.TabIndex);
  finally
    Host.Free;
  end;
end;

{ Layout was kept and never used: the text stood in the middle whatever it said }
procedure TControlsTests.Label_Layout;
begin
  var Caption := TLabel.Create(nil);
  try
    Caption.AutoSize := False;
    Caption.WordWrap := True;
    Caption.Caption := 'One line';
    Caption.SetBounds(0, 0, 200, 60);
    var Middle := Caption.TextBaseline;
    Caption.Layout := svaTop;
    var Top := Caption.TextBaseline;
    Caption.Layout := svaBottom;
    var Bottom := Caption.TextBaseline;
    Chk.IsTrue((Top < 25) and (Bottom > 40), Format('%.1f %.1f', [Top, Bottom]));
    Chk.IsTrue(Abs(Top + Bottom - 2 * Middle) < 1.5, 'the middle is between them');
  finally
    Caption.Free;
  end;
end;

{ the mark of the keyboard's row stayed at its number: hiding the item gave it to the next one }
procedure TControlsTests.NavView_KeyRowFollowsItsItem;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var Nav := TNavView.Create(Host);
    Nav.Parent := Host;
    Nav.SetBounds(0, 0, 200, 300);
    for var Name in TArray<string>.Create('A', 'B', 'C', 'D') do
      Nav.AddItem(Name, Name);
    Nav.SelectedKey := 'B';
    Host.Show;
    Nav.SetFocus;
    Nav.Items[1].Visible := False;
    SendMessage(Host.Handle, WM_KEYDOWN, VK_DOWN, 0);
    SendMessage(Host.Handle, WM_KEYDOWN, VK_RETURN, 0);
    Chk.AreEqual('A', Nav.SelectedKey, 'no row was the keyboard''s: it starts at the first');
    SendMessage(Host.Handle, WM_KEYDOWN, VK_DOWN, 0);
    Nav.Items[0].Visible := False;
    SendMessage(Host.Handle, WM_KEYDOWN, VK_RETURN, 0);
    Chk.AreEqual('C', Nav.SelectedKey, 'the row above went, the mark stays with its item');
  finally
    Host.Free;
  end;
end;

{ room around the rows: the first one starts lower, and a row is taken where it is drawn }
procedure TControlsTests.NavView_ItemInset;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Nav := TNavView.Create(Host);
    Nav.Parent := Host;
    Nav.SetBounds(0, 0, 200, 300);
    Nav.Items.Add.Caption := 'One';
    Nav.FooterItems.Add.Caption := 'Below';
    Host.HandleNeeded;
    var Plain := (Nav as IAccessibleControl).UIAElements;
    Nav.ItemInset := 6;
    Nav.ItemRadius := 6;
    var Card := (Nav as IAccessibleControl).UIAElements;
    var Room := MulDiv(6, Nav.CurrentPPI, 96);
    Chk.AreEqual(Integer(Length(Plain)), Integer(Length(Card)));
    Chk.AreEqual(Plain[0].Bounds.Top + Room, Card[0].Bounds.Top, 'the first row');
    Chk.AreEqual(Plain[High(Plain)].Bounds.Top - Room, Card[High(Card)].Bounds.Top, 'the one at the bottom');
    Nav.ItemInset := 0;
    Chk.AreEqual(Plain[0].Bounds.Top, (Nav as IAccessibleControl).UIAElements[0].Bounds.Top);
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.CheckBox_AlignmentIsStreamed;
begin
  var Stream := TMemoryStream.Create;
  var Box := TCheckBox.Create(nil);
  var Radio := TRadioButton.Create(nil);
  var Again := TCheckBox.Create(nil);
  try
    Chk.IsTrue(Box.Alignment = taRightJustify);
    Chk.IsTrue(Radio.Alignment = taRightJustify);
    Box.Alignment := taLeftJustify;
    Box.WordWrap := True;
    Stream.WriteComponent(Box);
    Stream.Position := 0;
    Stream.ReadComponent(Again);
    Chk.IsTrue(Again.Alignment = taLeftJustify);
    Chk.IsTrue(Again.WordWrap);
  finally
    Again.Free;
    Radio.Free;
    Box.Free;
    Stream.Free;
  end;
end;

procedure TControlsTests.GridPanel_CellsLikeATable;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Grid := TGridPanel.Create(Host);
    Grid.Parent := Host;
    Grid.SetBounds(0, 0, 400, 200);
    Grid.SetGridSize(4, 3);
    Chk.AreEqual(4, Grid.ColumnCollection.Count);
    Chk.AreEqual(3, Grid.RowCollection.Count);

    Grid.SetLabel(0, 0, 'title').BackColor := clRed;
    Grid.SetLabel(2, 0, 'more');
    Grid.SetLabel(3, 2, 'last');
    var Title := Grid.MergeCells(0, 0, 3, 1);
    Chk.AreEqual('title more', Title.Caption);
    Chk.AreEqual(3, Title.ColSpan);
    Chk.IsTrue(Grid.CellItemAt(2, 0) = Title);
    Chk.AreEqual(2, Grid.ControlCollection.Count);

    { a table is copied whole: its columns' sizes too }
    Grid.ColumnCollection[1].SizeStyle := gssAbsolute;
    Grid.ColumnCollection[1].Value := 96;
    var Copied := TGridPanel.Create(Host);
    Copied.ColumnCollection := Grid.ColumnCollection;
    Chk.AreEqual(4, Copied.ColumnCollection.Count);
    Chk.IsTrue(Copied.ColumnCollection[1].SizeStyle = gssAbsolute);
    Chk.IsTrue(Copied.ColumnCollection[1].Value = 96);

    { a range that cuts the title takes the whole of it }
    var Col := 2;
    var Row := 0;
    var ColSpan := 2;
    var RowSpan := 2;
    Grid.ExpandRange(Col, Row, ColSpan, RowSpan);
    Chk.AreEqual(0, Col);
    Chk.AreEqual(4, ColSpan);
    Chk.AreEqual(2, RowSpan);

    { inside the title: it grows; what is right of it moves }
    Grid.InsertColumn(1);
    Chk.AreEqual(4, Title.ColSpan);
    Chk.AreEqual('last', Grid.CellItemAt(4, 2).Caption);
    Grid.DeleteColumn(0);
    Chk.AreEqual(3, Title.ColSpan);
    Chk.AreEqual(0, Title.Col);
    Grid.InsertRow(0);
    Chk.AreEqual(1, Title.Row);
    Grid.DeleteRow(0);

    Grid.UnmergeCells(1, 0);
    Chk.AreEqual(1, Title.ColSpan);
    Chk.IsTrue(Grid.CellItemAt(1, 0) = nil);

    { two controls are not one cell; one keeps the text beside it }
    var First := TEdit.Create(Host);
    First.Parent := Grid;
    Grid.SetCell(First, 0, 1);
    var Second := TEdit.Create(Host);
    Second.Parent := Grid;
    Grid.SetCell(Second, 1, 1);
    Chk.IsTrue(Grid.MergeCells(0, 1, 2, 1) = nil);
    Chk.IsTrue(Grid.MergeCells(0, 0, 1, 2).Control = First);

    { a column goes: its text too, its control flows to a free cell }
    Grid.DeleteColumn(1);
    Chk.IsTrue(Grid.ControlCollection.FindByControl(Second).Col = -1);
    Grid.SetGridSize(1, 1);
    Chk.AreEqual(1, Grid.ColumnCollection.Count);
    Chk.AreEqual(1, Grid.RowCollection.Count);
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.RefuseCell(ASender: TObject; AItem: TGridPlacementItem; var AText: string;
  var AAccept: Boolean);
begin
  AAccept := AText <> 'no';
  AText := AText.ToUpper;
end;

procedure TControlsTests.PathClicked(ASender: TObject; AIndex: Integer; AItem: TBreadcrumbItem);
begin
  FNavClicks := FNavClicks + IntToStr(AIndex) + ';';
end;

procedure TControlsTests.Grid_ComboCellTakesTheChoice;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.Position := poDesigned;
    Host.SetBounds(-20000, 0, 400, 300);
    var Grid := TGrid.Create(Host);
    Grid.Parent := Host;
    Grid.Align := alClient;
    for var I := 0 to 1 do
    begin
      Grid.Columns.Add.Width := 120;
      Grid.Columns[I].EditorKind := if I = 0 then ekCombo else ekDropDown;
      for var Item in ['Shirt', 'Shoes', 'Hat', 'Coat'] do
        Grid.Columns[I].PickList.Add(Item);
    end;
    Grid.RowCount := 3;
    Host.Show;
    Grid.SetFocus;

    var Shown := 0;
    var Opened := 0;
    var Pick := -1;
    PopupDriver := procedure(APopup: TPopupControl)
      begin
        for var I := 0 to APopup.ControlCount - 1 do
          if APopup.Controls[I] is TListBox then
          begin
            var List := TListBox(APopup.Controls[I]);
            Inc(Opened);
            Shown := List.Items.Count;
            if Pick >= 0 then
              List.OnSelect(List, Pick);
          end;
      end;

    { picked in the list that opens with the editor }
    for var Column := 0 to 1 do
    begin
      Grid.Col := Column;
      Grid.Row := 0;
      Pick := 2;
      SendMessage(Host.Handle, WM_KEYDOWN, VK_F2, 0);
      Application.ProcessMessages;
      Chk.AreEqual(4, Shown, 'the whole list');
      SendMessage(Host.Handle, WM_KEYDOWN, VK_RETURN, 0);
      Chk.AreEqual('Hat', Grid.Cells[Column, 0], 'the choice is in the cell');
    end;

    { typed: the first key takes the old value's place and the list has what fits }
    Grid.Col := 0;
    Grid.Row := 0;
    Pick := -1;
    Opened := 0;
    SendMessage(Host.Handle, WM_CHAR, Ord('S'), 0);
    Application.ProcessMessages;
    Chk.AreEqual(1, Opened, 'one list');
    Chk.AreEqual(2, Shown, 'Shirt and Shoes');
    SendMessage(Host.Handle, WM_CHAR, Ord('h'), 0);
    SendMessage(Host.Handle, WM_CHAR, Ord('o'), 0);
    Application.ProcessMessages;
    Chk.AreEqual(1, Shown, 'Shoes');
    SendMessage(Host.Handle, WM_KEYDOWN, VK_RETURN, 0);
    Chk.AreEqual('Sho', Grid.Cells[0, 0], 'nothing of it lost');

    { a list to choose from only: the key chooses }
    Grid.Col := 1;
    Grid.Row := 1;
    SendMessage(Host.Handle, WM_CHAR, Ord('C'), 0);
    Application.ProcessMessages;
    SendMessage(Host.Handle, WM_KEYDOWN, VK_RETURN, 0);
    Chk.AreEqual('Coat', Grid.Cells[1, 1], 'chosen by its first letter');

    { opened and left as it was: nothing written }
    Grid.Col := 0;
    Grid.Row := 2;
    SendMessage(Host.Handle, WM_KEYDOWN, VK_F2, 0);
    Application.ProcessMessages;
    SendMessage(Host.Handle, WM_KEYDOWN, VK_RETURN, 0);
    Chk.AreEqual('', Grid.Cells[0, 2], 'not touched');
  finally
    PopupDriver := nil;
    Host.Free;
  end;
end;

type
  { a step every 40 ms, inside whatever loop runs; the last one again and again (at most 100 in all) }
  TStepper = class
    Steps: TArray<TProc>;
    Next: Integer;
    Ticks: Integer;
    Clock: TTimer;
    constructor Create(const ASteps: TArray<TProc>);
    destructor Destroy; override;
    procedure Tick(ASender: TObject);
  end;

  TCloseAsk = class
    Asked: Integer;
    Seen: Integer;
    Refuse: Integer;
    procedure Query(ASender: TObject; var ACanClose: Boolean);
  end;

constructor TStepper.Create(const ASteps: TArray<TProc>);
begin
  Steps := ASteps;
  Clock := TTimer.Create(nil);
  Clock.Interval := 40;
  Clock.OnTimer := Tick;
end;

destructor TStepper.Destroy;
begin
  Clock.Free;
  inherited;
end;

procedure TStepper.Tick(ASender: TObject);
begin
  Inc(Ticks);
  if (Ticks > 100) or (Next > High(Steps)) then
    Exit;
  var Step := Steps[Next];
  if Next < High(Steps) then
    Inc(Next);
  Step();
end;

procedure TCloseAsk.Query(ASender: TObject; var ACanClose: Boolean);
begin
  Inc(Asked);
  Seen := (ASender as TForm).ModalResult;
  ACanClose := Asked > Refuse;
end;

procedure TControlsTests.Grid_ComboCellTypedInItsLoop;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 400, 300);
    var Grid := TGrid.Create(Host);
    Grid.Parent := Host;
    Grid.Align := alClient;
    Grid.Columns.Add.Width := 160;
    Grid.Columns[0].EditorKind := ekCombo;
    for var Item in ['Shirt', 'Shoes', 'Hat', 'Coat'] do
      Grid.Columns[0].PickList.Add(Item);
    Grid.RowCount := 3;
    Host.Show;
    Grid.SetFocus;
    var Finished := False;
    var Post := function(AMsg, AKey: Cardinal): TProc
      begin
        Result := procedure
          begin
            PostMessage(Host.Handle, AMsg, AKey, 1);
          end;
      end;
    var Steps := autofree TStepper.Create([Post(WM_CHAR, Ord('S')), Post(WM_CHAR, Ord('h')), Post(WM_CHAR, Ord('o')),
      Post(WM_KEYDOWN, VK_RETURN), Post(WM_KEYDOWN, VK_RETURN),
      procedure
      begin
        Finished := True;
      end]);
    while not Finished and (Steps.Ticks < 100) do
      Application.HandleMessage;
    Chk.IsTrue(Finished, 'the keys were taken');
    Chk.AreEqual('Sho', Copy(Grid.Cells[0, 0], 1, 3), 'typed: ' + Grid.Cells[0, 0]);
  finally
    Host.Free;
  end;
end;

type
  { the input method's strings, as given }
  TImeCombo = class(TComboBox)
  private
    FDone: string;
    FBegun: string;
  protected
    function GetImeStr(AType: DWORD): string; override;
  end;

function TImeCombo.GetImeStr(AType: DWORD): string;
begin
  Result := if AType = GCS_RESULTSTR then FDone else FBegun;
end;

procedure TControlsTests.Combo_NextSyllableFilters;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 400, 300);
    var Combo := TImeCombo.Create(Host);
    Combo.Style := cbsDropDown;
    Combo.Parent := Host;
    Combo.SetBounds(8, 8, 200, 28);
    for var Item in ['셔츠', '셔틀콕', '모자'] do
      Combo.Items.Add(Item);
    Host.Show;
    Combo.SetFocus;
    var Shown := -1;
    PopupDriver := procedure(APopup: TPopupControl)
      begin
        for var I := 0 to APopup.ControlCount - 1 do
          if APopup.Controls[I] is TListBox then
            Shown := TListBox(APopup.Controls[I]).Items.Count;
      end;
    Combo.FDone := '셔';
    Combo.FBegun := '츠';
    Combo.Perform(WM_IME_COMPOSITION, 0, GCS_RESULTSTR or GCS_COMPSTR);
    Chk.AreEqual(1, Shown, 'the list has what fits both');
    Chk.AreEqual('셔', Combo.Text, 'the first is in');
    Chk.IsTrue(Combo.ImeComposing, 'the second still composing');
    Combo.FDone := '츠';
    Combo.FBegun := '';
    Combo.Perform(WM_IME_COMPOSITION, 0, GCS_RESULTSTR);
    Chk.AreEqual('셔츠', Combo.Text, 'both in');
    Chk.IsTrue(not Combo.ImeComposing, 'nothing composing');
  finally
    PopupDriver := nil;
    Host.Free;
  end;
end;

procedure TControlsTests.Grid_EscClosesTheDialog;
begin
  for var WithButton := False to True do
  begin
    var Host := TForm.CreateNew(nil);
    try
      Host.SetBounds(0, 0, 400, 300);
      var Grid := TGrid.Create(Host);
      Grid.Parent := Host;
      Grid.SetBounds(0, 0, 300, 200);
      Grid.Columns.Add.Width := 160;
      Grid.Columns.Add.Width := 60;
      Grid.Columns[0].EditorKind := ekCombo;
      Grid.Options := [goColResize, goGridLines, goIndicator];
      Grid.Indicator.Mode := imRowNumber;
      Grid.UndoEnabled := False;
      Grid.RowCount := 3;
      if WithButton then
      begin
        var Cancel := TButton.Create(Host);
        Cancel.Parent := Host;
        Cancel.SetBounds(0, 210, 80, 28);
        Cancel.Cancel := True;
        Cancel.ModalResult := mrNo;
      end;
      var Tries := 0;
      var Steps := autofree TStepper.Create([
        { another dialog comes and goes, then the grid is given the focus }
        procedure
        begin
          var Other := TForm.CreateNew(nil);
          try
            var Ending := autofree TStepper.Create([
              procedure
              begin
                Other.ModalResult := mrOk;
              end]);
            Other.ShowModal;
          finally
            Other.Free;
          end;
          Grid.SetFocus;
          Grid.Row := 1;
          Grid.Col := 1;
        end,
        procedure
        begin
          Inc(Tries);
          if Tries = 1 then
            PostMessage(Host.Handle, WM_KEYDOWN, VK_ESCAPE, 1)
          else if Tries > 10 then
            Host.ModalResult := mrAbort;
        end]);
      Chk.AreEqual(Integer(if WithButton then mrNo else mrCancel), Host.ShowModal,
        if WithButton then 'the cancel button' else 'no button');
    finally
      Host.Free;
    end;
  end;
end;

procedure TControlsTests.Form_ShownWithoutActivating;
begin
  var WasUnattended := Application.Unattended;
  Application.Unattended := False;
  var Back := TForm.CreateNew(nil);
  try
    Back.SetBounds(0, 0, 400, 300);
    Back.Show;
    SetActiveWindow(Back.Handle);
    for var Modal := False to True do
      for var Quiet := False to True do
      begin
        var What := Format('modal %s, quiet %s: ', [BoolToStr(Modal, True), BoolToStr(Quiet, True)]);
        SetActiveWindow(Back.Handle);
        var Progress := TForm.CreateNew(nil);
        try
          Chk.IsTrue(Progress.ShowActivated, 'activated unless told otherwise');
          Progress.ShowActivated := not Quiet;
          Progress.SetBounds(0, 0, 300, 200);
          var Edit := TEdit.Create(Progress);
          Edit.Parent := Progress;
          var ActiveThen: HWND := 0;
          var Shown := False;
          var FocusThen: Vcl.Base.Controls.TControl := nil;
          var Look: TProc := procedure
            begin
              ActiveThen := GetActiveWindow;
              Shown := IsWindowVisible(Progress.Handle);
              FocusThen := Progress.FocusedControl;
              SetActiveWindow(Progress.Handle);
            end;
          var FocusAfter: Vcl.Base.Controls.TControl := nil;
          if Modal then
          begin
            var Steps := autofree TStepper.Create([Look,
              procedure
              begin
                FocusAfter := Progress.FocusedControl;
                Progress.ModalResult := mrOk;
              end]);
            Progress.ShowModal;
          end
          else
          begin
            Progress.Show;
            Look();
            FocusAfter := Progress.FocusedControl;
          end;
          Chk.IsTrue(Shown, What + 'it is seen');
          Chk.AreEqual(not Quiet, ActiveThen <> Back.Handle, What + 'the active window');
          Chk.AreEqual(not Quiet, Assigned(FocusThen), What + 'the first focus');
          Chk.IsTrue(FocusAfter = Vcl.Base.Controls.TControl(Edit), What + 'activated, the first control has the focus');
        finally
          Progress.Free;
        end;
      end;
  finally
    Back.Free;
    Application.Unattended := WasUnattended;
  end;
end;

procedure TControlsTests.Label_AmpersandWidth;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Text := TLabel.Create(Host);
    Text.Parent := Host;
    Text.AutoSize := True;
    Text.ShowAccelChar := False;
    Text.Caption := 'ab.zip';
    var Without: Double := Text.Width;
    Text.Caption := 'a&b.zip';
    var Shown: Double := Text.Width;
    Chk.IsTrue(Shown > Without + 3, Format('the & has its room: %g, %g without', [Shown, Without]));
    Text.ShowAccelChar := True;
    Text.Caption := 'a&&b.zip';
    Chk.IsTrue(Abs(Text.Width - Shown) < 0.5, 'written as &&, as wide');
    Text.Caption := 'a&b.zip';
    Chk.IsTrue(Abs(Text.Width - Without) < 0.5, 'an accelerator takes no room');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Modal_AsksBeforeItEnds;
begin
  { 0: a button, 1: Esc, 2: the x; in a window of its own and inside another }
  for var Inside := False to True do
    for var Way := 0 to 2 do
    begin
      var What := Format('inside %s, way %d: ', [BoolToStr(Inside, True), Way]);
      var Back := TForm.CreateNew(nil);
      var Host := TForm.CreateNew(nil);
      var Ask := autofree TCloseAsk.Create;
      try
        Back.SetBounds(0, 0, 800, 600);
        Back.Show;
        SetActiveWindow(Back.Handle);
        Host.SetBounds(0, 0, 300, 200);
        if Inside then
          Host.ModalInside := miInside;
        Ask.Refuse := 1;
        { by its name, as a .form file gives it }
        var Handler: TCloseQueryEvent := Ask.Query;
        SetMethodProp(Host, 'OnCloseQuery', TMethod(Handler));
        Chk.IsTrue(Assigned(Host.OnCloseQuery), What + 'the one event');
        var Cancel := TButton.Create(Host);
        Cancel.Parent := Host;
        Cancel.SetBounds(0, 0, 80, 28);
        Cancel.ModalResult := mrNo;
        var Kept := False;
        var Leave: TProc := procedure
          begin
            case Way of
              0: Cancel.Click;
              1: Host.DialogKey(VK_ESCAPE);
              else Host.Close;
            end;
          end;
        var Steps := autofree TStepper.Create([Leave,
          procedure
          begin
            Kept := (Host.ModalResult = 0) and (Ask.Asked = 1);
          end, Leave,
          procedure
          begin
            Ask.Refuse := 0;
            Host.ModalResult := mrAbort;
          end]);
        var Wanted := Integer(if Way = 0 then mrNo else mrCancel);
        Chk.AreEqual(Wanted, Host.ShowModal, What + 'the result');
        Chk.IsTrue(Kept, What + 'refused, it stays');
        Chk.AreEqual(Wanted, Ask.Seen, What + 'the answer is there to see');
        Chk.AreEqual(2, Ask.Asked, What + 'asked once each time');
      finally
        Host.Free;
        Back.Free;
      end;
    end;
end;

{ AUpper is above ALower among the desktop's windows }
function IsAbove(AUpper, ALower: HWND): Boolean;
begin
  var Window := ALower;
  while (Window <> 0) and (Window <> AUpper) do
    Window := GetWindow(Window, GW_HWNDPREV);
  Result := Window <> 0;
end;

{ which windows are active and in front now: what a failed check of them needs to say }
function WindowsInFront: string;

  function Named(AWindow: HWND): string;
  begin
    if AWindow = 0 then
      Exit('none');
    var Name: array[0..127] of WideChar;
    GetClassNameW(AWindow, Name, Length(Name));
    Result := Format('%x %s', [AWindow, string(PWideChar(@Name[0]))]);
    var Process: DWORD := 0;
    GetWindowThreadProcessId(AWindow, Process);
    if Process <> GetCurrentProcessId then
      Result := Result + Format(' of process %d', [Process]);
  end;

begin
  Result := Format(' (active %s, foreground %s)', [Named(GetActiveWindow), Named(GetForegroundWindow)]);
end;

{ no window of the program is active, as while another program is in front; ALast is the one the user was last in }
procedure LeaveProgram(ALast: TForm);
begin
  var Gone := TForm.CreateNew(nil);
  Gone.Show;
  SetActiveWindow(Gone.Handle);
  var Others := DisableTaskWindows(Gone.Handle);
  Gone.Free;
  { while it is disabled: it does not take the focus then }
  SendMessage(ALast.Handle, WM_ACTIVATE, WA_ACTIVE, 0);
  EnableTaskWindows(Others);
end;

procedure TControlsTests.Modal_OverAFormThatStaysOnTop;
begin
  { a form gets its owner when it is shown: Windows leaves it under one that stays on top, seen by nobody }
  var Under := autofree TForm.CreateNew(nil);
  Under.SetBounds(0, 0, 100, 100);
  Under.Show;
  for var Kind := 0 to 3 do
  begin
    var What := Format('case %d: ', [Kind]);
    var Back := TForm.CreateNew(nil);
    var Shown: TCustomForm;
    if Odd(Kind) then
      Shown := TDialog.CreateNew(nil)
    else
      Shown := TForm.CreateNew(nil);
    try
      if Kind > 1 then
        Shown.HandleNeeded;
      Back.SetBounds(0, 0, 500, 400);
      Shown.SetBounds(20, 20, 300, 200);
      Back.FormStyle := fsStayOnTop;
      Back.Show;
      SetActiveWindow(Back.Handle);
      var Over := False;
      var Steps := autofree TStepper.Create([
        procedure
        begin
          Over := IsAbove(Shown.Handle, Back.Handle);
          Shown.ModalResult := mrOk;
        end]);
      Chk.AreEqual(Integer(mrOk), Shown.ShowModal, What + 'it ends');
      Chk.IsTrue(Over, What + 'over the one it belongs to');
      Chk.IsTrue(GetWindowLongPtr(Back.Handle, GWL_EXSTYLE) and WS_EX_TOPMOST <> 0, What + 'that one stays on top');
      if GetWindow(Shown.Handle, GW_OWNER) = 0 then
        Chk.IsTrue(GetWindowLongPtr(Shown.Handle, GWL_EXSTYLE) and WS_EX_TOPMOST = 0, What + 'it does not, afterwards');
    finally
      Shown.Free;
      Back.Free;
    end;
  end;
end;

function FindMessageBox(AWindow: HWND; AParam: LPARAM): BOOL; stdcall;
begin
  var Name: array[0..31] of WideChar;
  GetClassNameW(AWindow, Name, Length(Name));
  Result := string(PWideChar(@Name[0])) <> '#32770';
  if not Result then
    PHandle(AParam)^ := AWindow;
end;

procedure TControlsTests.Modal_WhileAnotherProgramIsInFront;
begin
  { no window of ours is active then: a dialog still belongs to one, or it goes behind it }
  var Back := TForm.CreateNew(nil);
  var Side := TForm.CreateNew(nil);
  try
    Back.SetBounds(0, 0, 500, 400);
    Side.SetBounds(100, 100, 500, 400);
    Side.Show;
    Back.Show;
    for var Kind := 0 to 3 do
    begin
      var What := Format('case %d: ', [Kind]);
      var Shown: TCustomForm;
      if Odd(Kind) then
        Shown := TDialog.CreateNew(nil)
      else
        Shown := TForm.CreateNew(nil);
      try
        if Kind > 1 then
          Shown.HandleNeeded;
        LeaveProgram(Side);
        Chk.IsTrue(GetActiveWindow = 0, What + 'none is active' + WindowsInFront);
        Chk.IsTrue(LastActiveWindow = Side.Handle, What + 'the last one');
        { the second time right after the first, as two errors in a row }
        for var Turn := 1 to 2 do
        begin
          var Owner: HWND := 0;
          var Over := False;
          var Steps := autofree TStepper.Create([
            procedure
            begin
              Owner := GetWindow(Shown.Handle, GW_OWNER);
              Over := IsAbove(Shown.Handle, Side.Handle);
              Shown.ModalResult := mrOk;
            end]);
          Shown.ShowModal;
          Chk.IsTrue(Owner = Side.Handle, What + Format('belongs to the last one, %d', [Turn]));
          Chk.IsTrue(Over, What + Format('over it, %d', [Turn]));
        end;
      finally
        Shown.Free;
      end;
    end;

    LeaveProgram(Side);
    var BoxOwner: HWND := 0;
    var StillUsable := True;
    var Steps := autofree TStepper.Create([
      procedure
      begin
        var Box: HWND := 0;
        EnumThreadWindows(GetCurrentThreadId, @FindMessageBox, LPARAM(@Box));
        BoxOwner := GetWindow(Box, GW_OWNER);
        StillUsable := IsWindowEnabled(Side.Handle);
        EndDialog(Box, IDOK);
      end]);
    Application.MessageBox('text', 'title', MB_OK);
    Chk.IsTrue(BoxOwner = Side.Handle, 'the message box too');
    Chk.IsFalse(StillUsable, 'which is not to be used meanwhile');

    { the units under the VCL (Windows Hello, credentials, a script's alert) ask System.DialogOwner }
    LeaveProgram(Side);
    Chk.IsTrue(GetActiveWindow = 0, 'none is active again');
    Chk.IsTrue(OwnerForDialog = Side.Handle, 'what the units under the VCL show too');
    Chk.IsTrue(OwnerForDialog(Back.Handle) = Back.Handle, 'the window the caller gave');
    var OfThread: HWND := 1;
    var Worker := TThread.CreateAnonymousThread(
      procedure
      begin
        OfThread := OwnerForDialog;
      end);
    Worker.FreeOnTerminate := False;
    Worker.Start;
    Worker.WaitFor;
    Worker.Free;
    Chk.IsTrue(OfThread = 0, 'not the main thread''s window for another thread''s dialog');
    var Hook := DialogOwnerHook;
    DialogOwnerHook := nil;
    try
      Chk.IsTrue(OwnerForDialog = 0, 'the active window without the VCL');
    finally
      DialogOwnerHook := Hook;
    end;

    { minimized, it would take the dialog off the screen with it }
    LeaveProgram(Side);
    ShowWindow(Side.Handle, SW_SHOWMINNOACTIVE);
    Chk.IsTrue(DialogOwnerWindow = Back.Handle, 'not a minimized one');
  finally
    Side.Free;
    Back.Free;
  end;
end;

procedure TControlsTests.Modal_BelongsToTheWindowItOpensFrom;
begin
  { unattended, no window is activated: the modal form it opens over is known all the same }
  var WasUnattended := Application.Unattended;
  for var Quiet := False to True do
  begin
    Application.Unattended := Quiet;
    var What := if Quiet then 'unattended: ' else 'attended: ';
    { none has an owner component, as most dialogs are made }
    var Back := TForm.CreateNew(nil);
    var Outer := TForm.CreateNew(nil);
    var Inner := TForm.CreateNew(nil);
    var Ask := TDialog.CreateNew(nil);
    var Beside := TForm.CreateNew(nil);
    try
      Back.SetBounds(0, 0, 500, 400);
      Outer.SetBounds(20, 20, 400, 300);
      Inner.SetBounds(40, 40, 300, 200);
      Beside.SetBounds(60, 60, 200, 100);
      Back.Show;
      if not Quiet then
        SetActiveWindow(Back.Handle);
      { made before it is shown, as by a form whose controls need the window }
      Inner.HandleNeeded;
      var OuterOwner, InnerOwner, AskOwner, BesideOwner: HWND;
      var InnerActive: HWND := 0;
      var OuterActive: HWND := 0;
      var InnerSeen := '';
      var OuterSeen := '';
      var Placed := '';
      BesideOwner := 1;
      var Steps := autofree TStepper.Create([
        procedure
        begin
          OuterOwner := GetWindow(Outer.Handle, GW_OWNER);
          Inner.ShowModal;
          OuterActive := GetActiveWindow;
          OuterSeen := WindowsInFront;
          if IsAbove(Outer.Handle, Back.Handle) then
            Placed := Placed + 'outer over back;';
        end,
        procedure
        begin
          InnerOwner := GetWindow(Inner.Handle, GW_OWNER);
          Ask.ShowModal;
          InnerActive := GetActiveWindow;
          InnerSeen := WindowsInFront;
          if IsAbove(Inner.Handle, Outer.Handle) then
            Placed := Placed + 'inner over outer;';
        end,
        procedure
        begin
          AskOwner := GetWindow(Ask.Handle, GW_OWNER);
          Ask.ModalResult := mrOk;
        end,
        procedure
        begin
          Inner.ModalResult := mrOk;
        end,
        procedure
        begin
          { shown without waiting for it: as before, a window of its own }
          Beside.Show;
          BesideOwner := GetWindow(Beside.Handle, GW_OWNER);
          Outer.ModalResult := mrOk;
        end,
        procedure
        begin
          Outer.ModalResult := mrAbort;
        end]);
      Chk.AreEqual(Integer(mrOk), Outer.ShowModal, What + 'the outer one ends');
      if not Quiet then
        Chk.IsTrue(OuterOwner = Back.Handle, What + 'the outer belongs to the active window');
      Chk.IsTrue(InnerOwner = Outer.Handle, What + 'the inner to the outer');
      Chk.IsTrue(AskOwner = Inner.Handle, What + 'a dialog over it to the inner');
      Chk.AreEqual('inner over outer;outer over back;', Placed, What + 'the one it was opened from is in front again');
      if not Quiet then
      begin
        { none is while another program has the foreground (the user works beside the test) }
        Chk.IsTrue((InnerActive = Inner.Handle) or (InnerActive = 0), What +
          Format('the inner %x is active after the dialog', [Inner.Handle]) + InnerSeen);
        Chk.IsTrue((OuterActive = Outer.Handle) or (OuterActive = 0), What +
          Format('the outer %x is active after the inner', [Outer.Handle]) + OuterSeen);
      end;
      Chk.IsTrue(BesideOwner = 0, What + 'a form shown without ShowModal belongs to none');
      Chk.IsTrue(GetWindow(Inner.Handle, GW_OWNER) = 0, What + 'nor does a modal one any more: it may be shown again');
    finally
      Beside.Free;
      Ask.Free;
      Inner.Free;
      Outer.Free;
      Back.Free;
      Application.Unattended := WasUnattended;
    end;
  end;
end;

{ Windows destroys the windows an owner has with it: a splash form freed under a modal sign-in would end it }
procedure TControlsTests.Modal_StaysWhenItsOwnerGoes;
begin
  var WasUnattended := Application.Unattended;
  Application.Unattended := False;
  var Splash := TForm.CreateNew(nil);
  var Host := TForm.CreateNew(nil);
  try
    Splash.SetBounds(0, 0, 300, 200);
    Host.SetBounds(20, 20, 300, 200);
    Splash.Show;
    SetActiveWindow(Splash.Handle);
    var Owned := False;
    var Kept := False;
    var Steps := autofree TStepper.Create([
      procedure
      begin
        Owned := GetWindow(Host.Handle, GW_OWNER) = Splash.Handle;
        FreeAndNil(Splash);
        Kept := IsWindow(Host.Handle) and IsWindowVisible(Host.Handle);
      end,
      procedure
      begin
        Host.ModalResult := mrOk;
      end]);
    Chk.AreEqual(Integer(mrOk), Host.ShowModal, 'it ends by its own answer');
    Chk.IsTrue(Owned, 'it belonged to the splash form');
    Chk.IsTrue(Kept, 'and is still there without it');
  finally
    Host.Free;
    Splash.Free;
    Application.Unattended := WasUnattended;
  end;
end;

type
  { a settings category: a frame that loads and saves its own values }
  TCountedPage = class(Vcl.Frame.TFrame, ISettingsPage, ISettingsPageValidation)
  public
    class var Made, Loads, Saves, Asked: Integer;
    class var Valid: Boolean;
    constructor Create(AOwner: TComponent); override;
    procedure LoadSettings;
    procedure SaveSettings;
    function ValidateSettings: Boolean;
  end;

  TUnseenPage = class(TCountedPage);

constructor TCountedPage.Create(AOwner: TComponent);
begin
  inherited;
  Inc(Made);
  Height := 900;
  var Note := TLabel.Create(Self);
  Note.Parent := Self;
  Note.SetBounds(16, 16, 300, 20);
  Note.Caption := ClassName;
end;

procedure TCountedPage.LoadSettings;
begin
  Inc(Loads);
end;

procedure TCountedPage.SaveSettings;
begin
  Inc(Saves);
end;

function TCountedPage.ValidateSettings: Boolean;
begin
  Inc(Asked);
  Result := Valid;
  Valid := True;
end;

procedure TControlsTests.Settings_CategoriesAreFrames;
begin
  var Picture := PictureFile('settingsframes.bmp');
  var Shown := '';
  var Dialog: TSettingsForm := nil;
  var RightGap := -1;
  var LeftGap := -1;
  var FirstFocus := '';
  var Enter: TProc := procedure
    begin
      if (Dialog = nil) or not Dialog.Visible then
        Exit;
      Shown := Dialog.Caption;
      if (FirstFocus = '') and (Dialog.ActiveControl <> nil) then
        FirstFocus := Dialog.ActiveControl.ClassName;
      Dialog.SaveScreenshot(Picture);
      for var J := 0 to Dialog.ComponentCount - 1 do
        if Dialog.Components[J] is TDialogFooter then
        begin
          var Footer := TDialogFooter(Dialog.Components[J]);
          RightGap := Footer.ClientWidth - Footer.BtnCancel.BoundsRect.Right;
          for var K := 0 to Footer.ControlCount - 1 do
            if (Footer.Controls[K] <> Footer.BtnOK) and (Footer.Controls[K] <> Footer.BtnCancel) then
              LeftGap := Footer.Controls[K].Left;
          Footer.BtnOK.Click;
          Break;
        end;
    end;

  TCountedPage.Made := 0;
  TCountedPage.Loads := 0;
  TCountedPage.Saves := 0;
  TCountedPage.Asked := 0;
  TCountedPage.Valid := False;
  RegisterClass(TUnseenPage);

  { the first Enter is refused by the page, the second goes through }
  var Steps := autofree TStepper.Create([Enter, Enter]);
  var Applied := TSettingsForm.Execute(
    procedure(AForm: TSettingsForm)
    begin
      Dialog := AForm;
      AForm.SetTitle('Options');
      AForm.DefaultsButton := True;
      AForm.Width := 720;
      AForm.AddCategory('General', TCountedPage);
      AForm.AddCategory('Never opened', 'TUnseenPage');
    end);

  Chk.IsTrue(Applied, 'applied');
  Chk.AreEqual('Options', Shown, 'the title the application gave');
  Chk.IsTrue((RightGap >= 0) and (RightGap <= 24), Format('OK and Cancel stand at the right end: %d', [RightGap]));
  Chk.AreEqual('TNavView', FirstFocus, 'the category list has the focus first, not a button');
  Chk.IsTrue((LeftGap >= 0) and (LeftGap <= 24), Format('Defaults stands at the left end: %d', [LeftGap]));
  Chk.AreEqual(1, TCountedPage.Made, 'a page is made when it is first shown');
  Chk.AreEqual(1, TCountedPage.Loads, 'and loaded once');
  Chk.AreEqual(2, TCountedPage.Asked, 'asked at each OK');
  Chk.AreEqual(1, TCountedPage.Saves, 'saved when it passed');
  Chk.IsTrue(TFile.Exists(Picture));
end;

procedure TControlsTests.MessageDlg_DefaultButton;
begin
  var Enter: TProc := procedure
    begin
      for var I := Screen.CustomFormCount - 1 downto 0 do
        if (Screen.CustomForms[I] is TCustomTaskDialog) and Screen.CustomForms[I].Visible then
        begin
          PostMessage(Screen.CustomForms[I].Handle, WM_KEYDOWN, VK_RETURN, 1);
          Break;
        end;
    end;
  var Three: TMsgDlgButtons := [mbYes, mbNo, mbCancel];
  begin
    var Steps := autofree TStepper.Create([Enter]);
    Chk.AreEqual(Integer(mrYes), MessageDlg('?', mtConfirmation, Three, 0), 'the first');
  end;
  for var Button in [mbYes, mbNo, mbCancel] do
  begin
    var Steps := autofree TStepper.Create([Enter]);
    var Wanted := Integer(case Button of mbYes: mrYes; mbNo: mrNo; else mrCancel);
    Chk.AreEqual(Wanted, MessageDlg('?', mtConfirmation, Three, 0, Button), 'the one asked for');
  end;
end;

procedure TControlsTests.Grid_AutoWidthWithoutAScrollBar;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.Position := poDesigned;
    Host.SetBounds(-20000, 0, 720, 300);
    var Grid := TGrid.Create(Host);
    Grid.Parent := Host;
    Grid.SetBounds(0, 0, 684, 244);
    for var I := 0 to 4 do
      Grid.Columns.Add.Width := 80;
    Grid.Columns[0].AutoWidth := True;
    Grid.Columns[3].Visible := False;
    Grid.Columns[4].Visible := False;
    Grid.RowCount := 1;
    Host.Show;
    Application.ProcessMessages;
    var Before := Integer(Grid.Columns[0].Width);
    for var I := 1 to 3 do
      Grid.AddRow;
    Application.ProcessMessages;
    Chk.AreEqual(Before, Integer(Grid.Columns[0].Width), 'four rows need no scroll bar');
    Grid.RowCount := 200;
    Application.ProcessMessages;
    Chk.IsTrue(Grid.Columns[0].Width < Before, 'two hundred do');
    Grid.RowCount := 2;
    Application.ProcessMessages;
    Chk.AreEqual(Before, Integer(Grid.Columns[0].Width), 'and back');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Breadcrumb_ClickHitsTheItem;
begin
  FNavClicks := '';
  var Host := TForm.CreateNew(nil);
  try
    Host.Position := poDesigned;
    Host.SetBounds(-20000, 0, 500, 300);
    var Path := TBreadcrumb.Create(Host);
    Path.Parent := Host;
    Path.SetBounds(0, 0, 400, 30);
    { an icon without a text, as a file window's first one }
    Path.Items.Add('', 'home');
    Path.Items.Add('Documents');
    Path.Items.Add('Reports');
    Path.OnItemClick := PathClicked;
    Host.Show;

    { across the strip: each item in turn, nothing between them or after the last }
    for var X := 0 to 399 do
      if X mod 4 = 0 then
      begin
        SendMessage(Host.Handle, WM_LBUTTONDOWN, MK_LBUTTON, (15 shl 16) or X);
        SendMessage(Host.Handle, WM_LBUTTONUP, 0, (15 shl 16) or X);
      end;
    var Runs := '';
    for var Part in FNavClicks.Split([';']) do
      if (Part <> '') and not Runs.EndsWith(Part) then
        Runs := Runs + Part;
    Chk.AreEqual('012', Runs, FNavClicks);
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Breadcrumb_ShortensToFit;

  function HintAt(APath: TBreadcrumb; X: Integer): string;
  begin
    var Info := Default(THintInfo);
    Info.HintControl := APath;
    Info.CursorPos := Point(X, 15);
    APath.Perform(CM_HINTSHOW, 0, LPARAM(@Info));
    Result := Info.HintStr;
  end;

const
  { "한" as a Mac writes it: three jamo }
  DECOMPOSED = #$1112#$1161#$11AB;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.Position := poDesigned;
    Host.SetBounds(-20000, 0, 900, 300);
    var Path := TBreadcrumb.Create(Host);
    Path.Parent := Host;
    Path.SetBounds(0, 0, 640, 30);
    { an & is a letter of a name: it takes its room, painted before or not }
    Path.Items.Add(StringOfChar('&', 40));
    Path.SetBounds(0, 0, 240, 30);
    Chk.IsTrue(Path.ShownText(0).Contains('…'), 'measured as letters: ' + Path.ShownText(0));
    Path.Items.Clear;
    Path.SetBounds(0, 0, 640, 30);
    var LongName := StringOfChar('가', 80) + ' 최종.zip';
    Path.Items.Add(LongName);
    Path.Items.Add('a');
    Path.Items.Add('가 & 나');
    Path.OnItemClick := PathClicked;
    Host.Show;

    { the long one gives way, by its middle; the others are whole }
    var Shown := Path.ShownText(0);
    Chk.IsTrue(Shown.StartsWith('가가') and Shown.Contains('…') and Shown.EndsWith('최종.zip'), Shown);
    Chk.IsTrue(Shown.Length > 20, 'as much as there is room for: ' + Shown);
    Chk.AreEqual('a', Path.ShownText(1), 'the second');
    Chk.AreEqual('가 & 나', Path.ShownText(2), 'where one is');
    Chk.AreEqual(LongName, HintAt(Path, 60), 'its hint is the whole name');

    { each one is hit, inside the control }
    FNavClicks := '';
    for var X := 0 to 639 do
      if X mod 4 = 0 then
      begin
        SendMessage(Host.Handle, WM_LBUTTONDOWN, MK_LBUTTON, (15 shl 16) or X);
        SendMessage(Host.Handle, WM_LBUTTONUP, 0, (15 shl 16) or X);
      end;
    var Runs := '';
    for var Part in FNavClicks.Split([';']) do
      if (Part <> '') and not Runs.EndsWith(Part) then
        Runs := Runs + Part;
    Chk.AreEqual('012', Runs, 'clicks');

    { too narrow for all: the ones in between are folded, the first and the last stay }
    Path.Items.Clear;
    for var I := 1 to 9 do
      Path.Items.Add('Folder number ' + I.ToString);
    Path.SetBounds(0, 0, 320, 30);
    Chk.IsTrue(Path.ShownText(0) <> '', 'the first stays');
    Chk.AreEqual('', Path.ShownText(1), 'the second is folded');
    Chk.AreEqual('Folder number 9', Path.ShownText(8), 'the last is whole');
    var Folded := '';
    for var X := 0 to 319 do
    begin
      var Found := HintAt(Path, X);
      if Found.Contains(sLineBreak) then
        Folded := Found;
    end;
    Chk.IsTrue(Folded.StartsWith('Folder number 2' + sLineBreak), 'the hint of the fold: ' + Folded);

    { room enough: nothing changes }
    Path.SetBounds(0, 0, 5000, 30);
    for var I := 0 to 8 do
      Chk.AreEqual('Folder number ' + (I + 1).ToString, Path.ShownText(I), 'whole');

    { one alone is shortened too, and no letter is cut in two }
    for var Letter in TArray<string>.Create(DECOMPOSED, #$D83D#$DE00, 'e'#$0301) do
    begin
      Path.Items.Clear;
      var Name := '';
      for var I := 1 to 60 do
        Name := Name + Letter;
      Path.Items.Add(Name);
      for var Room := 30 to 60 do
      begin
        Path.SetBounds(0, 0, Room * 4, 30);
        var Sides := Path.ShownText(0).Split(['…']);
        Chk.AreEqual(2, Length(Sides), 'shortened once');
        for var Side in Sides do
          Chk.AreEqual('', Side.Replace(Letter, ''), 'whole letters only');
      end;
    end;

    { no room at all, no items: no error }
    Path.SetBounds(0, 0, 3, 30);
    Chk.AreEqual('…', Path.ShownText(0), 'nothing fits');
    Path.Items.Clear;
    Chk.AreEqual('', Path.ShownText(0), 'no items');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.GridPanel_EditorMadeForTheCell;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.Position := poDesigned;
    Host.SetBounds(-20000, 0, 500, 300);
    var Grid := TGridPanel.Create(Host);
    Grid.Parent := Host;
    Grid.SetBounds(0, 0, 400, 200);
    Grid.SetGridSize(3, 3);
    var Before := TEdit.Create(Host);
    Before.Parent := Host;
    Before.SetBounds(0, 210, 80, 24);
    Before.TabOrder := 0;
    Grid.TabOrder := 1;

    var NameCell := Grid.SetLabel(0, 0, 'kim');
    NameCell.EditClass := 'TEdit';
    NameCell.Margins.SetBounds(3, 3, 3, 3);
    Grid.SetLabel(1, 0, 'fixed');
    var Save := TButton.Create(Host);
    Save.Parent := Grid;
    Grid.SetCell(Save, 2, 0);
    var PartCell := Grid.SetLabel(0, 1, 'B');
    PartCell.EditClass := 'TComboBox';
    PartCell.PickList.Add('A');
    PartCell.PickList.Add('B');
    var DayCell := Grid.SetLabel(1, 1, '2026-08-14');
    DayCell.EditClass := 'TDateTimePicker';
    var CountCell := Grid.SetLabel(2, 1, '1,250.5');
    CountCell.EditClass := 'TSpinEdit';
    Host.Show;

    { until it is edited: text and nothing else }
    Chk.AreEqual(1, Integer(Grid.ControlCount), 'the button alone');
    Chk.IsTrue(Grid.TabStop, 'Tab gets in');
    Chk.IsFalse(Grid.EditCell(1, 0), 'a cell without a class');

    { a click }
    var Area := Grid.CellRect(0, 0);
    SendMessage(Host.Handle, WM_LBUTTONDOWN, MK_LBUTTON, (Area.CenterPoint.Y shl 16) or Area.CenterPoint.X);
    SendMessage(Host.Handle, WM_LBUTTONUP, 0, (Area.CenterPoint.Y shl 16) or Area.CenterPoint.X);
    Chk.IsTrue(Grid.Editor is Vcl.Edit.TEdit, 'made by the click');
    Chk.IsTrue(Grid.Editor.Focused, 'and focused');
    Chk.AreEqual('kim', TEdit(Grid.Editor).Text, 'the text in it');
    Chk.AreEqual(Integer(Area.Left + 3), Integer(Grid.Editor.Left), 'the margin');
    Chk.IsTrue(Grid.Editor.Left + Grid.Editor.Width <= Area.Right - 3, 'inside the cell');

    { Tab: the button placed before, then the next cell to edit; the text goes into the cell }
    TEdit(Grid.Editor).Text := 'lee';
    SendMessage(Host.Handle, WM_KEYDOWN, VK_TAB, 0);
    Chk.AreEqual('lee', NameCell.Caption, 'taken');
    Chk.IsTrue(Save.Focused, 'the button');
    Chk.IsTrue(Grid.Editor = nil, 'the editor is gone');
    SendMessage(Host.Handle, WM_KEYDOWN, VK_TAB, 0);
    Chk.IsTrue(Grid.Editor is TComboBox, 'the combo');
    Chk.AreEqual(1, TComboBox(Grid.Editor).ItemIndex, 'its item');
    TComboBox(Grid.Editor).ItemIndex := 0;
    SendMessage(Host.Handle, WM_KEYDOWN, VK_RETURN, 0);
    Chk.AreEqual('A', PartCell.Caption, 'Enter takes it');
    Chk.IsTrue(Grid.Editor is TDateTimePicker, 'and goes on');

    { not touched: the text stays as it was written }
    Grid.EditCell(2, 1);
    Chk.AreEqual('2026-08-14', DayCell.Caption, 'the date');
    Chk.AreEqual(1250.5, Double(TSpinEdit(Grid.Editor).Value), 0.001, 'the number');
    SendMessage(Host.Handle, WM_KEYDOWN, VK_TAB, 0);
    Chk.AreEqual('1,250.5', CountCell.Caption, 'the number stays');
    Chk.IsTrue(Before.Focused, 'Tab leaves after the last cell');

    { Tab comes in at the first cell; Esc drops what was typed }
    SendMessage(Host.Handle, WM_KEYDOWN, VK_TAB, 0);
    Chk.IsTrue(Grid.Editor is Vcl.Edit.TEdit, 'in at the first cell');
    TEdit(Grid.Editor).Text := 'park';
    SendMessage(Host.Handle, WM_KEYDOWN, VK_ESCAPE, 0);
    Chk.IsTrue(Grid.Editor = nil, 'Esc ends it');
    Chk.AreEqual('lee', NameCell.Caption, 'Esc drops it');
    SendMessage(Host.Handle, WM_KEYDOWN, VK_F2, 0);
    Chk.IsTrue(Grid.Editor is Vcl.Edit.TEdit, 'F2 edits the same cell');

    { a refused value keeps the editor }
    Grid.OnCellEdited := RefuseCell;
    TEdit(Grid.Editor).Text := 'no';
    Chk.IsFalse(Grid.EndEdit, 'refused');
    Chk.IsTrue(Grid.Editor <> nil, 'still there');
    SendMessage(Host.Handle, WM_KEYDOWN, VK_TAB, 0);
    Chk.IsTrue(Assigned(Grid.Editor) and Grid.Editor.Focused, 'Tab does not leave it');
    TEdit(Grid.Editor).Text := 'choi';
    Chk.IsTrue(Grid.EndEdit, 'accepted');
    Chk.AreEqual('CHOI', NameCell.Caption, 'as the event made it');

    { every editor that needs no registration }
    Grid.OnCellEdited := nil;
    for var EditorName in GridCellEditClasses do
    begin
      var Any := Grid.SetLabel(2, 2, '');
      Any.EditClass := EditorName;
      Chk.IsTrue(Grid.EditCell(2, 2), EditorName);
      Chk.AreEqual(EditorName, string(Grid.Editor.ClassName));
      Chk.IsTrue(Grid.Editor.Focused, EditorName + ' focused');
      if Grid.Editor is TCheckBox then
        TCheckBox(Grid.Editor).Checked := True;
      Chk.IsTrue(Grid.EndEdit, EditorName + ' ended');
      Chk.AreEqual(if EditorName = 'TCheckBox' then 'True' else '', Any.Caption, EditorName);
    end;

    { the cell deleted while it is edited, and the panel freed while a cell is edited }
    Grid.EditCell(0, 0);
    NameCell.Free;
    Chk.IsTrue(Grid.Editor = nil, 'the cell is gone');
    PartCell.EditClass := 'TNoSuchEditor';
    var Raised := False;
    try
      Grid.EditCell(0, 1);
    except
      on EClassNotFound do
        Raised := True;
    end;
    Chk.IsTrue(Raised, 'an unknown class is told');
    Grid.EditCell(1, 1);
    Grid.Free;
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.GridPanel_ControlStaysInItsCell;

  procedure Inside(AGrid: TGridPanel; AControl: TControl; ACol, ARow: Integer; const AWhat: string);
  begin
    var Cell := AGrid.CellRect(ACol, ARow);
    Chk.IsTrue((AControl.Left >= Cell.Left) and (AControl.Top >= Cell.Top) and
      (AControl.Left + AControl.Width <= Cell.Right) and (AControl.Top + AControl.Height <= Cell.Bottom),
      Format('%s: %d,%d %dx%d', [AWhat, Integer(AControl.Left), Integer(AControl.Top), Integer(AControl.Width),
      Integer(AControl.Height)]));
  end;

begin
  var Host := TForm.CreateNew(nil);
  try
    var Grid := TGridPanel.Create(Host);
    Grid.Parent := Host;
    Grid.SetBounds(0, 0, 400, 200);
    { nothing is laid out before its window }
    Host.HandleNeeded;
    Grid.HandleNeeded;
    Grid.SetGridSize(4, 4);

    var Box := TEdit.Create(Host);
    Box.Parent := Grid;
    Grid.SetCell(Box, 1, 1);
    var Whole := Grid.CellRect(1, 1);
    var Taken := Box.BoundsRect;
    Chk.IsTrue(Taken = Whole, Format('the whole cell: %d,%d,%d,%d for %d,%d,%d,%d', [Taken.Left, Taken.Top, Taken.Right,
      Taken.Bottom, Whole.Left, Whole.Top, Whole.Right, Whole.Bottom]));

    var Item := Grid.ControlCollection.FindByControl(Box);
    Item.Margins.SetBounds(4, 5, 6, 7);
    var Cell := Grid.CellRect(1, 1);
    Chk.IsTrue(Box.BoundsRect = Rect(Cell.Left + MulDiv(4, Grid.CurrentPPI, 96), Cell.Top + MulDiv(5, Grid.CurrentPPI, 96),
      Cell.Right - MulDiv(6, Grid.CurrentPPI, 96), Cell.Bottom - MulDiv(7, Grid.CurrentPPI, 96)), 'the margins');
    Item.Margins.SetBounds(1000, 0, 1000, 500);
    Inside(Grid, Box, 1, 1, 'margins larger than the cell');
    Item.Margins.SetBounds(-50, -50, -50, -50);
    Inside(Grid, Box, 1, 1, 'negative margins');
    Item.Margins.SetBounds(0, 0, 0, 0);

    { moved and sized by code: it stays }
    Box.SetBounds(-30, 150, 900, 900);
    Inside(Grid, Box, 1, 1, 'SetBounds');
    Item.ControlAlign := gcaCenter;
    Box.SetBounds(300, 0, 900, 20);
    Inside(Grid, Box, 1, 1, 'centered');

    { its own size comes back when the cell is wide enough again }
    Box.Width := 60;
    Chk.AreEqual(60, Integer(Box.Width));
    Grid.Width := 100;
    Chk.IsTrue(Box.Width <= 25);
    Grid.Width := 400;
    Chk.AreEqual(60, Integer(Box.Width));

    { a label that grows with its text, an aligned panel }
    var Text := TLabel.Create(Host);
    Text.Parent := Grid;
    Grid.SetCell(Text, 2, 2);
    Text.Caption := StringOfChar('W', 200);
    Inside(Grid, Text, 2, 2, 'label');
    var Panel := TPanel.Create(Host);
    Panel.Parent := Grid;
    Panel.Align := alClient;
    Grid.SetCell(Panel, 3, 3);
    Inside(Grid, Panel, 3, 3, 'an aligned child');

    { the lines stay seen around it }
    Grid.GridLines := True;
    Chk.IsTrue(Panel.Left > Grid.CellRect(3, 3).Left, 'the line on the left');
    Chk.IsTrue(Panel.Left + Panel.Width < Grid.CellRect(3, 3).Right,
      Format('the line on the right: %d+%d, %d', [Integer(Panel.Left), Integer(Panel.Width),
      Integer(Grid.CellRect(3, 3).Right)]));

    { the designer puts a control into the cell it was dropped on; a cell in use changes places; a cell with a color
      stays when its control goes }
    var Cells: IDesignCells;
    Chk.IsTrue(Supports(Grid, IDesignCells, Cells), 'the designer finds cells');
    Grid.SetLabel(0, 0, '').BackColor := clRed;
    var At := Grid.CellRect(0, 0).CenterPoint;
    Cells.DesignPlaceChild(Box, At.X, At.Y);
    Inside(Grid, Box, 0, 0, 'dropped');
    Chk.IsTrue(Grid.CellItemAt(0, 0).BackColor = clRed, 'the color stays under it');
    At := Grid.CellRect(3, 3).CenterPoint;
    Cells.DesignPlaceChild(Box, At.X, At.Y);
    Inside(Grid, Box, 3, 3, 'swapped');
    Inside(Grid, Panel, 0, 0, 'swapped with');
    Panel.Free;
    Chk.IsTrue(Grid.CellItemAt(0, 0).BackColor = clRed, 'and after it went');
    Chk.IsTrue(Grid.CellItemAt(0, 0).Control = nil, 'no control left');
  finally
    Host.Free;
  end;
end;

{ the keyboard's key with this legend pressed, as UI Automation presses it }
procedure PressKeys(AKeyboard: TVirtualKeyboard; const ALegends: array of string);
begin
  var Keys := AKeyboard as IAccessibleControl;
  for var Legend in ALegends do
  begin
    var Found := False;
    for var Key in Keys.UIAElements do
      if Key.Name = Legend then
      begin
        Keys.UIAElementInvoke(Key.Id);
        Found := True;
        Break;
      end;
    if not Found then
      raise Exception.Create('the keyboard has no key ' + Legend);
  end;
end;

procedure TControlsTests.VirtualKeyboard_TypesKoreanAndEnglish;
begin
  var Picture := PictureFile('keyboard.bmp');
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 900, 420);
    var Keyboard := TVirtualKeyboard.Create(Host);
    Keyboard.Parent := Host;
    Keyboard.Align := alClient;
    Keyboard.Visibility.ShowInputBox := True;
    Keyboard.OnEnter := Counted;
    Host.Show;
    Application.ProcessMessages;

    AssertTrue('Korean at first', Keyboard.Language = klKorean);
    PressKeys(Keyboard, ['D', 'K', 'S', 'S', 'U', 'D']);
    AssertEquals('안녕', Keyboard.Text);

    { the final moves to the next syllable; Shift is for one key }
    Keyboard.Text := '';
    PressKeys(Keyboard, ['R', 'K', 'Q', 'T', 'K']);
    AssertEquals('갑사', Keyboard.Text);
    PressKeys(Keyboard, ['Shift', 'Q', 'K', 'Q']);
    AssertEquals('갑사빱', Keyboard.Text);

    { Back takes one jamo of the syllable being composed, then whole characters }
    Keyboard.Text := '';
    PressKeys(Keyboard, ['E', 'K', 'F', 'R']);
    AssertEquals('닭', Keyboard.Text);
    PressKeys(Keyboard, ['Back']);
    AssertEquals('달', Keyboard.Text);
    PressKeys(Keyboard, ['Back', 'Back']);
    AssertEquals('ㄷ', Keyboard.Text);
    PressKeys(Keyboard, ['Back']);
    AssertEquals('', Keyboard.Text);
    Keyboard.Text := '한글';
    PressKeys(Keyboard, ['Back']);
    AssertEquals('what was there goes by the character', '한', Keyboard.Text);

    { the space ends the syllable; digits are the same in both }
    PressKeys(Keyboard, ['', 'R', 'K', '1']);
    AssertEquals('한 가1', Keyboard.Text);

    Keyboard.Text := '';
    PressKeys(Keyboard, ['R', 'K', '한/영']);
    AssertTrue(Keyboard.Language = klEnglish);
    PressKeys(Keyboard, ['H', 'I', 'Shift', 'A', 'B', 'Shift', '1', 'Caps', 'C', 'Shift', 'D', 'Caps', 'E']);
    AssertEquals('가hiAb!Cde', Keyboard.Text);

    { the caret: Home, a key there, End }
    Keyboard.Text := 'bc';
    PressKeys(Keyboard, ['Home', 'A', 'End', 'D', '←', 'Del']);
    AssertEquals('abc', Keyboard.Text);

    FRuns := 0;
    Keyboard.Language := klKorean;
    PressKeys(Keyboard, ['R', 'K', 'S', 'Enter']);
    AssertEquals('Enter tells the application', 1, FRuns);
    AssertEquals('with the syllable that was being composed', 'abc간', Keyboard.Text);

    Keyboard.Text := '';
    PressKeys(Keyboard, ['D', 'K', 'S', 'S', 'U', 'D', '', 'Shift', 'R', 'K']);
    Keyboard.Repaint;
    Application.ProcessMessages;
    Host.SaveScreenshot(Picture);
    AssertTrue(TFile.Exists(Picture));
  finally
    Host.Free;
  end;
end;

{ a button that asks to be pressed again: the first press only starts the wait }
type
  { what a control ported from Delphi overrides }
  TPortedEdit = class(Vcl.Edit.TEdit)
  public
    Changes: Integer;
    Enables: Integer;
  protected
    procedure Change; override;
    procedure SetEnabled(AValue: Boolean); override;
    function GetClientRect: TRect; override;
    function GetControlsAlignment: TAlignment; override;
  published
    property BevelEdges;
    property BevelInner;
    property BevelOuter;
  end;

procedure TPortedEdit.Change;
begin
  Inc(Changes);
  inherited;
end;

procedure TPortedEdit.SetEnabled(AValue: Boolean);
begin
  Inc(Enables);
  inherited;
end;

function TPortedEdit.GetClientRect: TRect;
begin
  Result := inherited;
  Result.Inflate(-2, -2);
end;

function TPortedEdit.GetControlsAlignment: TAlignment;
begin
  Result := taCenter;
end;

type
  TTreeMenuAccess = class(TTreeView);

procedure TControlsTests.KeepMenuClosed(ASender: TObject; AMousePos: TPoint; var AHandled: Boolean);
begin
  AHandled := True;
end;

procedure TControlsTests.Tree_ExpandMenuJoinsTheApplicationsMenu;
begin
  var Host := TForm.CreateNew(nil);
  var Menu := TPopupMenu.Create(nil);
  try
    Host.SetBounds(0, 0, 300, 200);
    var Tree := TTreeView.Create(Host);
    Tree.Parent := Host;
    Tree.SetBounds(0, 0, 200, 120);
    var Pear := Tree.AddNode('Pear');
    Pear.AddChild('Seed');
    Tree.AddNode('Leaf');
    { the menu is filled, the event keeps it from showing }
    Tree.OnContextPopup := KeepMenuClosed;
    Menu.AddItem('Mine');
    Tree.PopupMenu := Menu;
    AssertTrue('on by default', Tree.ExpandMenu);

    var Handled := False;
    TTreeMenuAccess(Tree).DoContextPopup(Point(-1, -1), Handled);
    AssertEquals('the application''s item, a line, expand all, collapse all', 4, Menu.Items.Count);
    AssertEquals('the application''s item stays first', 'Mine', Menu.Items[0].Caption);

    Handled := False;
    TTreeMenuAccess(Tree).DoContextPopup(Point(-1, -1), Handled);
    AssertEquals('not added twice', 4, Menu.Items.Count);

    Menu.Items[2].DoClick(Menu.Items[2]);
    AssertTrue('expand all expands', Pear.Expanded);
    Menu.Items[3].DoClick(Menu.Items[3]);
    AssertFalse('collapse all collapses', Pear.Expanded);

    Tree.ExpandMenu := False;
    Handled := False;
    TTreeMenuAccess(Tree).DoContextPopup(Point(-1, -1), Handled);
    AssertEquals('off: only the application''s item', 1, Menu.Items.Count);
  finally
    Host.Free;
    Menu.Free;
  end;
end;

procedure TControlsTests.Ported_DelphiVirtualsAreCalled;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Edit := TPortedEdit.Create(Host);
    Edit.Parent := Host;
    Edit.SetBounds(10, 10, 100, 24);
    Edit.OnChange := Counted;
    FRuns := 0;

    Edit.Text := 'a';
    AssertEquals('Change runs', 1, Edit.Changes);
    AssertEquals('and fires OnChange', 1, FRuns);

    Edit.Enabled := False;
    AssertEquals('SetEnabled runs', 1, Edit.Enables);
    AssertFalse('and disables', Edit.Enabled);

    AssertEquals('ClientRect reads the override', 96, Edit.ClientRect.Width);

    Edit.BevelOuter := bvNone;
    Edit.BevelEdges := [beLeft, beTop];
    AssertTrue('bevel values are kept', (Edit.BevelOuter = bvNone) and (Edit.BevelEdges = [beLeft, beTop]));
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Button_ConfirmNeedsASecondPress;
begin
  var Picture := PictureFile('buttonconfirm.bmp');
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 420, 160);
    var Delete := TButton.Create(Host);
    Delete.Parent := Host;
    Delete.SetBounds(20, 20, 80, 28);
    Delete.Caption := 'Delete';
    Delete.OnClick := Counted;
    Delete.Confirm := True;
    AssertEquals(10, Delete.ConfirmSeconds);
    Host.Show;
    Application.ProcessMessages;

    FRuns := 0;
    Delete.Click;
    AssertEquals('the first press does nothing', 0, FRuns);
    AssertTrue(Delete.Confirming);
    AssertTrue('wide enough for the notice', Delete.Width > 80);
    Delete.Repaint;
    Application.ProcessMessages;
    Host.SaveScreenshot(Picture);
    AssertTrue(TFile.Exists(Picture));

    Delete.Click;
    AssertEquals('the second press does it', 1, FRuns);
    AssertFalse(Delete.Confirming);
    AssertEquals('and the button is as it was', 80, Delete.Width);

    { given up: the next press is a first press again }
    Delete.Click;
    Delete.CancelConfirm;
    AssertEquals(80, Delete.Width);
    Delete.Click;
    AssertEquals(1, FRuns);
    AssertTrue(Delete.Confirming);

    { without the option a press is a press }
    Delete.Confirm := False;
    AssertFalse(Delete.Confirming);
    Delete.Click;
    AssertEquals(2, FRuns);
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.VirtualKeyboard_MaxLengthAndPassword;
begin
  var Picture := PictureFile('keyboardcompact.bmp');
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 820, 420);
    var Keyboard := TVirtualKeyboard.Create(Host);
    Keyboard.Parent := Host;
    Keyboard.Align := alClient;
    Keyboard.Layout := klCompact;
    Keyboard.Visibility.ShowInputBox := True;
    Keyboard.Language := klEnglish;
    Keyboard.MaxLength := 3;
    Host.Show;
    Application.ProcessMessages;

    PressKeys(Keyboard, ['A', 'B', 'C', 'D']);
    AssertEquals('abc', Keyboard.Text);
    Keyboard.Text := 'vwxyz';
    AssertEquals('a text given is cut too', 'vwx', Keyboard.Text);

    { the syllable being composed counts; the one a moving final would begin is left out }
    Keyboard.Text := '';
    Keyboard.MaxLength := 2;
    Keyboard.Language := klKorean;
    PressKeys(Keyboard, ['R', 'K', 'S', 'K', 'E']);
    AssertEquals('가낟', Keyboard.Text);
    PressKeys(Keyboard, ['K']);
    AssertEquals('가나', Keyboard.Text);
    PressKeys(Keyboard, ['R']);
    AssertEquals('가나', Keyboard.Text);

    { the mask is for the eye: the text is what was typed }
    Keyboard.Text := '';
    Keyboard.MaxLength := 0;
    Keyboard.PasswordChar := '*';
    Keyboard.Language := klEnglish;
    PressKeys(Keyboard, ['P', 'W', '1', 'Shift', '2']);
    AssertEquals('pw1@', Keyboard.Text);
    Keyboard.Repaint;
    Application.ProcessMessages;
    Host.SaveScreenshot(Picture);
    AssertTrue(TFile.Exists(Picture));
  finally
    Host.Free;
  end;
end;

type
  { what the events told }
  TPartsEvents = class
    Checks: Integer;
    CheckColumn: Integer;
    Changes: Integer;
    Asked: Integer;
    Needed: TEdit;
    procedure CheckChanged(ASender: TObject; ACol: Integer);
    procedure Changed(ASender: TObject);
    procedure Validate(ASender: TObject; var AError: string; var AFocus: TWinControl);
  end;

procedure TPartsEvents.CheckChanged(ASender: TObject; ACol: Integer);
begin
  Inc(Checks);
  CheckColumn := ACol;
end;

procedure TPartsEvents.Changed(ASender: TObject);
begin
  Inc(Changes);
end;

procedure TPartsEvents.Validate(ASender: TObject; var AError: string; var AFocus: TWinControl);
begin
  Inc(Asked);
  if Needed.Text = '' then
  begin
    AError := 'A name is needed';
    AFocus := Needed;
  end;
end;

{ a column with CommitOnPick: the line picked ends the edit, and so does one Enter on a name typed }
procedure TControlsTests.Grid_ComboPickCommitsAtOnce;

  function NewGrid(AHost: TForm): TGrid;
  begin
    Result := TGrid.Create(AHost);
    Result.Parent := AHost;
    Result.Align := alClient;
    for var I := 0 to 1 do
    begin
      Result.Columns.Add.Width := 120;
      Result.Columns[I].EditorKind := ekCombo;
      for var Item in ['Shirt', 'Shoes', 'Hat', 'Coat'] do
        Result.Columns[I].PickList.Add(Item);
    end;
    Result.Columns[0].CommitOnPick := True;
    Result.RowCount := 3;
  end;

begin
  var Host := TForm.CreateNew(nil);
  try
    Host.Position := poDesigned;
    Host.SetBounds(-20000, 0, 400, 300);
    var Grid := NewGrid(Host);
    Chk.IsFalse(Grid.Columns[1].CommitOnPick, 'off unless asked for');
    Host.Show;
    Grid.SetFocus;

    PopupDriver := procedure(APopup: TPopupControl)
      begin
        for var I := 0 to APopup.ControlCount - 1 do
          if APopup.Controls[I] is TListBox then
            TListBox(APopup.Controls[I]).OnSelect(APopup.Controls[I], 2);
      end;

    { as it was: the choice waits in the editor for Enter }
    Grid.Col := 1;
    Grid.Row := 0;
    SendMessage(Host.Handle, WM_KEYDOWN, VK_F2, 0);
    for var I := 1 to 10 do
      Application.ProcessMessages;
    Chk.IsTrue(Grid.EditorMode, 'still in the editor');
    Chk.AreEqual('', Grid.Cells[1, 0], 'nothing written yet');
    SendMessage(Host.Handle, WM_KEYDOWN, VK_RETURN, 0);
    Chk.AreEqual('Hat', Grid.Cells[1, 0], 'Enter writes it');

    { picked: written, and the cell stays the current one }
    Grid.Col := 0;
    Grid.Row := 0;
    SendMessage(Host.Handle, WM_KEYDOWN, VK_F2, 0);
    for var I := 1 to 50 do
    begin
      Application.ProcessMessages;
      if not Grid.EditorMode then
        Break;
      Sleep(10);
    end;
    Chk.IsFalse(Grid.EditorMode, 'the pick ended the edit');
    Chk.AreEqual('Hat', Grid.Cells[0, 0], 'the pick is in the cell');
    Chk.AreEqual(0, Grid.Row, 'on the same row');
    Chk.AreEqual(0, Grid.Col, 'on the same column');
  finally
    PopupDriver := nil;
    Host.Free;
  end;

  { the list's own loop: a name typed and one Enter }
  Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 400, 300);
    var Grid := NewGrid(Host);
    Host.Show;
    Grid.SetFocus;
    var Finished := False;
    var Editing := True;
    var Post := function(AMsg, AKey: Cardinal): TProc
      begin
        Result := procedure
          begin
            PostMessage(Host.Handle, AMsg, AKey, 1);
          end;
      end;
    var Wait: TProc := procedure
      begin
      end;
    var Steps := autofree TStepper.Create([Post(WM_CHAR, Ord('S')), Post(WM_CHAR, Ord('h')), Post(WM_CHAR, Ord('o')),
      Post(WM_KEYDOWN, VK_RETURN), Wait, Wait,
      procedure
      begin
        Editing := Grid.EditorMode;
        Finished := True;
      end]);
    while not Finished and (Steps.Ticks < 100) do
      Application.HandleMessage;
    Chk.IsTrue(Finished, 'the keys were taken');
    Chk.IsFalse(Editing, 'one Enter ended the edit');
    Chk.AreEqual('Sho', Copy(Grid.Cells[0, 0], 1, 3), 'typed: ' + Grid.Cells[0, 0]);
  finally
    Host.Free;
  end;
end;

{ checks kept by the row's key: they are there again after the rows are loaded anew }
procedure TControlsTests.Grid_ChecksRememberedByKey;

  procedure Load(AGrid: TGrid; const AKeys: TArray<string>);
  begin
    AGrid.RowCount := 0;
    AGrid.RowCount := Length(AKeys);
    for var I := 0 to High(AKeys) do
    begin
      AGrid.Cells[1, I] := AKeys[I];
      AGrid.Cells[2, I] := if AKeys[I] = '' then 'Total' else 'Row ' + AKeys[I];
    end;
  end;

  function Keys(AGrid: TGrid): string;
  begin
    Result := string.Join(' ', AGrid.Columns[0].CheckedKeys);
  end;

begin
  var Host := TForm.CreateNew(nil);
  var Events := autofree TPartsEvents.Create;
  try
    Host.Position := poDesigned;
    Host.SetBounds(-20000, 0, 400, 300);
    var Grid := TGrid.Create(Host);
    Grid.Parent := Host;
    Grid.Align := alClient;
    for var I := 0 to 2 do
      Grid.Columns.Add.Width := 80;
    Grid.Options := Grid.Options + [goReadOnly];
    var Check := Grid.Columns[0];
    Check.EditorKind := ekCheckBox;
    Check.CheckMode := cmAlways;
    Check.ShowHeaderCheckBox := True;
    Chk.AreEqual(-1, Check.CheckKeyColumn, 'off unless asked for');
    Chk.IsFalse(Check.CheckOnSpace, 'off unless asked for');
    Check.CheckKeyColumn := 1;
    Check.CheckOnSpace := True;
    Grid.OnCheckChange := Events.CheckChanged;
    { the last row is a sum: it has no key }
    Load(Grid, ['10', '20', '30', '']);
    Host.Show;
    Grid.SetFocus;
    Application.ProcessMessages;

    { Space on any column of the row }
    Grid.Col := 2;
    Grid.Row := 1;
    SendMessage(Host.Handle, WM_CHAR, Ord(' '), 0);
    Chk.AreEqual('1', Grid.Cells[0, 1], 'checked by Space');
    Chk.AreEqual('20', Keys(Grid));
    Chk.AreEqual(1, Events.Checks, 'told once');
    Chk.AreEqual(0, Events.CheckColumn, 'the check column');
    Chk.AreEqual(2, Grid.Col, 'the cell stays');

    { the sum row cannot be checked }
    Sleep(320);
    Grid.Row := 3;
    SendMessage(Host.Handle, WM_CHAR, Ord(' '), 0);
    Chk.AreEqual('0', Grid.Cells[0, 3], 'no key, no check');
    Chk.AreEqual(1, Events.Checks, 'nothing told');

    { loaded anew, in another order: the check is on the row with its key }
    Load(Grid, ['30', '10', '20', '']);
    Chk.AreEqual('0', Grid.Cells[0, 1], 'the row there now was not checked');
    Chk.AreEqual('1', Grid.Cells[0, 2], 'the checked row, where it is now');
    Chk.AreEqual('20', Keys(Grid));

    { a list without the row: not among the checked, and back with the row }
    Load(Grid, ['30', '10', '']);
    Chk.AreEqual('', Keys(Grid), 'not in the list, not reported');
    Load(Grid, ['30', '10', '20', '']);
    Chk.AreEqual('20', Keys(Grid), 'remembered');

    { the header: every row that can be checked, told once }
    Sleep(320);
    var Header := MakeLParam(Grid.Left + Grid.CellRect(0, 0).CenterPoint.X, Grid.Top + 10);
    SendMessage(Host.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Header);
    SendMessage(Host.Handle, WM_LBUTTONUP, 0, Header);
    Chk.AreEqual('30 10 20', Keys(Grid), 'all of them, in the rows'' order');
    Chk.AreEqual('0', Grid.Cells[0, 3], 'but the sum');
    Chk.AreEqual(2, Events.Checks, 'once for all of them');

    { by code: nothing told }
    Check.ClearCheckedKeys;
    Chk.AreEqual('', Keys(Grid), 'cleared');
    Chk.AreEqual('0', Grid.Cells[0, 0]);
    Check.SetCheckedKeys(['10', '99']);
    Chk.AreEqual('10', Keys(Grid), 'the one that is here');
    Chk.AreEqual('1', Grid.Cells[0, 1]);
    Chk.IsTrue(Check.KeyChecked['99'], 'the other is remembered');
    Check.ForgetAbsentCheckedKeys;
    Chk.IsFalse(Check.KeyChecked['99'], 'until it is forgotten');
    Chk.IsTrue(Check.KeyChecked['10'], 'the one here stays');
    Grid.Cells[0, 0] := '1';
    Chk.AreEqual('30 10', Keys(Grid), 'a cell written is a key kept');
    Chk.AreEqual(2, Events.Checks, 'code tells nothing');
  finally
    Host.Free;
  end;
end;

{ a grid's print as a PDF file: no dialog, no printer }
procedure TControlsTests.Print_SavesAPdfWithoutADialog;

  { how many pages the file says it has (0: not a PDF) }
  function PagesIn(const AFileName: string): Integer;
  begin
    var Text := TEncoding.ANSI.GetString(TFile.ReadAllBytes(AFileName));
    if Copy(Text, 1, 4) <> '%PDF' then
      Exit(0);
    var Place := Pos('/Count ', Text);
    Result := StrToIntDef(Copy(Text, Place + 7, Pos('/Kids', Text) - Place - 7), -1);
  end;

begin
  var Host := TForm.CreateNew(nil);
  try
    Host.Position := poDesigned;
    Host.SetBounds(-20000, 0, 600, 400);
    var Grid := TGrid.Create(Host);
    Grid.Parent := Host;
    Grid.Align := alClient;
    for var I := 0 to 2 do
    begin
      Grid.Columns.Add.Width := 120;
      Grid.Columns[I].Title := 'Column ' + IntToStr(I);
    end;
    Grid.RowCount := 120;
    for var I := 0 to Grid.RowCount - 1 do
      for var J := 0 to 2 do
        Grid.Cells[J, I] := Format('%d-%d', [I, J]);
    Host.Show;
    Application.ProcessMessages;

    var Folder := ExtractFilePath(ParamStr(0));
    var Upright := TPath.Combine(Folder, 'grid-upright.pdf');
    var Lying := TPath.Combine(Folder, 'grid-lying.pdf');
    var Options := TPrintOptions.Default;
    Options.Title := 'A grid';
    var Printed: IPrintable := Grid;

    { A4 upright, then lying: fewer rows a page, so more pages }
    Chk.IsTrue(SavePrintableToPdf(Printed, Upright, Options, False, 0, 0, 72), 'written');
    var UprightPages := PagesIn(Upright);
    Chk.IsTrue(UprightPages >= 2, Format('a PDF of several pages: %d', [UprightPages]));
    Chk.IsTrue(SavePrintableToPdf(Printed, Lying, Options, True, 0, 0, 72), 'written lying');
    var LyingPages := PagesIn(Lying);
    Chk.IsTrue(LyingPages > UprightPages, Format('the paper lies: %d pages against %d', [LyingPages, UprightPages]));

    { some of the pages; a paper of the caller's own; the format by the file's extension }
    Options.FromPage := 2;
    Options.ToPage := 2;
    Chk.AreEqual(1, TPrintExport.SaveToFile(Printed, Upright, Options, 148, 210, 72), 'one file');
    Chk.AreEqual(1, PagesIn(Upright), 'the page asked for');
    Chk.AreEqual(0, TPrintExport.SaveToFile(Printed, TPath.Combine(Folder, 'grid.unknown'), Options),
      'no filter of that name, nothing written');
  finally
    Host.Free;
  end;
end;

{ OK goes by the form's OnValidate: said why, the field focused, the dialog still open }
procedure TControlsTests.Dialog_ValidatesBeforeItAccepts;
begin
  var Back := TForm.CreateNew(nil);
  var Events := autofree TPartsEvents.Create;
  try
    Back.SetBounds(0, 0, 800, 600);
    Back.Show;
    SetActiveWindow(Back.Handle);
    for var Round := 0 to 1 do
    begin
      var Host := TForm.CreateNew(nil);
      try
        Host.SetBounds(0, 0, 360, 220);
        var First := TEdit.Create(Host);
        First.Parent := Host;
        First.SetBounds(20, 20, 200, 28);
        var Name := TEdit.Create(Host);
        Name.Parent := Host;
        Name.SetBounds(20, 60, 200, 28);
        var Footer := TDialogFooter.Create(Host, [dbOK, dbCancel]);
        Events.Needed := Name;
        Events.Asked := 0;
        Host.OnValidate := Events.Validate;
        Host.ActiveControl := First;

        if Round = 0 then
        begin
          var Kept := False;
          var Marked := '';
          var Steps := autofree TStepper.Create([
            procedure
            begin
              Footer.BtnOK.Click;
            end,
            procedure
            begin
              Kept := (Host.ModalResult = 0) and (Events.Asked = 1) and (Host.ActiveControl = Name);
              Marked := Name.ErrorText;
              Name.Text := 'a name';
            end,
            procedure
            begin
              Footer.BtnOK.Click;
            end,
            procedure
            begin
              Host.ModalResult := mrAbort;
            end]);
          Chk.AreEqual(Integer(mrOk), Host.ShowModal, 'accepted once the rule is kept');
          Chk.IsTrue(Kept, 'refused: open, asked once, the field focused');
          Chk.AreEqual('A name is needed', Marked, 'the field says why');
          Chk.AreEqual(2, Events.Asked, 'asked each time');
        end
        else
        begin
          { Cancel is not asked }
          var Steps := autofree TStepper.Create([
            procedure
            begin
              Footer.BtnCancel.Click;
            end,
            procedure
            begin
              Host.ModalResult := mrAbort;
            end]);
          Chk.AreEqual(Integer(mrCancel), Host.ShowModal, 'Cancel leaves');
          Chk.AreEqual(0, Events.Asked, 'without the rules');
          { and by code, with nothing to close }
          Chk.IsFalse(Host.ValidateAccept, 'the same rules by a call');
          Chk.AreEqual(1, Events.Asked);
        end;
      finally
        Host.Free;
      end;
    end;
  finally
    Back.Free;
  end;
end;

{ Required: off at first, kept in a form file, and an empty picker fails with the words an empty edit fails with }
procedure TControlsTests.Picker_RequiredIsAskedWhenEmpty;
begin
  var Stream := TMemoryStream.Create;
  var Picker := TDateTimePicker.Create(nil);
  var Again := TDateTimePicker.Create(nil);
  var Edit := TEdit.Create(nil);
  try
    Chk.IsFalse(Picker.Required, 'off unless asked for');
    var Rules: IValidatable;
    Chk.IsTrue(Supports(Picker, IValidatable, Rules));
    var Why := '';
    Picker.Clear;
    Chk.IsTrue(Rules.ValidateInput(Why), 'empty and not required');

    Picker.Required := True;
    Chk.IsFalse(Rules.ValidateInput(Why), 'empty and required');
    Chk.AreEqual(SLangDef('input.required', '필수 입력 항목입니다.'), Why);
    Edit.Required := True;
    var EditWhy := '';
    Chk.IsFalse((Edit as IValidatable).ValidateInput(EditWhy));
    Chk.AreEqual(EditWhy, Why, 'the words of an edit');

    Picker.Name := 'Due';
    Chk.IsFalse(Rules.ValidateInput(Why));
    Chk.AreEqual('Due: ' + SLangDef('input.required', '필수 입력 항목입니다.'), Why, 'named as an edit is');

    Picker.DateTime := EncodeDate(2026, 12, 25);
    Chk.IsTrue(Rules.ValidateInput(Why), 'a date is there');
    Chk.AreEqual('', Why);

    Stream.WriteComponent(Picker);
    Stream.Position := 0;
    Stream.ReadComponent(Again);
    Chk.IsTrue(Again.Required, 'read back');
  finally
    Edit.Free;
    Again.Free;
    Picker.Free;
    Stream.Free;
  end;
end;

{ an edit, a date picker and a memo side by side: required and error color the border alike - the error over the
  required, the required kept while focused, neither on a disabled one - and the picker's error follows its round
  corners as the edit's does }
procedure TControlsTests.Inputs_RequiredAndErrorBordersAreTheEdits;
var
  Host: TForm;
  Shot: TBitmap;

  { drawn into the bitmap: what Windows has composed of the window by then does not matter }
  procedure Shoot;
  begin
    Application.ProcessMessages;
    Shot.Free;
    Shot := nil;
    Shot := Host.GetFormImage;
  end;

  { the middle of the left edge }
  function BorderOf(AControl: TControl): string;
  begin
    Result := ColorToString(Shot.Canvas.Pixels[AControl.Left, AControl.Top + AControl.Height div 2]);
  end;

  function CornerOf(AControl: TControl): string;
  begin
    Result := ColorToString(Shot.Canvas.Pixels[AControl.Left, AControl.Top]);
  end;

begin
  Shot := nil;
  Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 420, 260);
    var Rest := TButton.Create(Host);
    Rest.Parent := Host;
    Rest.SetBounds(10, 200, 80, 28);
    var Edit := TEdit.Create(Host);
    Edit.Parent := Host;
    Edit.SetBounds(10, 10, 160, 30);
    var Picker := TDateTimePicker.Create(Host);
    Picker.Parent := Host;
    Picker.SetBounds(10, 50, 160, 30);
    var Memo := TMemo.Create(Host);
    Memo.Parent := Host;
    Memo.SetBounds(10, 90, 160, 60);
    Host.Show;
    SetActiveWindow(Host.Handle);
    Rest.SetFocus;

    Shoot;
    var PlainEdit := BorderOf(Edit);
    var PlainPicker := BorderOf(Picker);
    var PlainMemo := BorderOf(Memo);
    var PlainCorner := CornerOf(Picker);

    Edit.Required := True;
    Picker.Required := True;
    Memo.Required := True;
    Shoot;
    var Needed := BorderOf(Edit);
    Chk.IsTrue(PlainEdit <> Needed, 'the edit is the measure');
    Chk.AreEqual(Needed, BorderOf(Picker), 'a required picker');
    Chk.AreEqual(Needed, BorderOf(Memo), 'a required memo');
    Chk.IsTrue(PlainPicker <> BorderOf(Picker), 'not the picker''s usual border');
    Chk.IsTrue(PlainMemo <> BorderOf(Memo), 'not the memo''s usual border');

    { with a date in it or without: the edit shows it either way }
    Picker.Clear;
    Shoot;
    Chk.AreEqual(Needed, BorderOf(Picker), 'an empty required picker');
    Picker.DateTime := EncodeDate(2026, 12, 25);

    Picker.SetFocus;
    Shoot;
    Chk.AreEqual(Needed, BorderOf(Picker), 'kept while the picker is focused');
    Memo.SetFocus;
    Shoot;
    Chk.AreEqual(Needed, BorderOf(Memo), 'kept while the memo is focused');
    Rest.SetFocus;

    { the error wins (the two colors may be one in a theme) }
    Edit.ErrorText := 'wrong';
    Picker.ErrorText := 'wrong';
    Memo.ErrorText := 'wrong';
    Shoot;
    var Wrong := BorderOf(Edit);
    Chk.IsTrue(PlainEdit <> Wrong);
    Chk.AreEqual(Wrong, BorderOf(Picker), 'a picker in error');
    Chk.AreEqual(Wrong, BorderOf(Memo), 'a memo in error');
    Chk.AreEqual(CornerOf(Edit), CornerOf(Picker), 'the error goes round the corner as the edit''s');
    Chk.AreEqual(PlainCorner, CornerOf(Picker), 'nothing drawn over the corner');

    Edit.Required := False;
    Picker.Required := False;
    Memo.Required := False;
    Shoot;
    Chk.AreEqual(Wrong, BorderOf(Picker), 'in error, not required');
    Chk.AreEqual(Wrong, BorderOf(Memo));

    { disabled: neither mark }
    Picker.Enabled := False;
    Memo.Enabled := False;
    Shoot;
    var OffPicker := BorderOf(Picker);
    var OffMemo := BorderOf(Memo);
    Chk.IsTrue(Wrong <> OffPicker, 'no error on a disabled picker');
    Chk.IsTrue(Wrong <> OffMemo, 'no error on a disabled memo');
    Picker.ErrorText := '';
    Memo.ErrorText := '';
    Picker.Required := True;
    Memo.Required := True;
    Shoot;
    Chk.AreEqual(OffPicker, BorderOf(Picker), 'a disabled picker is not marked required');
    Chk.AreEqual(OffMemo, BorderOf(Memo), 'a disabled memo is not marked required');
  finally
    Shot.Free;
    Host.Free;
  end;
end;

{ ---- what the Delphi converter asked for ---- }

{ the rows of a button's face that are not all its background: more of them when the caption is on several lines }
function InkRows(AShot: TBitmap; const AArea: TRect): Integer;
begin
  Result := 0;
  for var Y := AArea.Top to AArea.Bottom - 1 do
  begin
    var Background := AShot.Canvas.Pixels[AArea.Left, Y];
    for var X := AArea.Left + 1 to AArea.Right - 1 do
      if AShot.Canvas.Pixels[X, Y] <> Background then
      begin
        Inc(Result);
        Break;
      end;
  end;
end;

procedure TControlsTests.Button_WordWrapBreaksTheCaption;
begin
  var Picture := PictureFile('wordwrap.bmp');
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var Button := TButton.Create(Host);
    Button.Parent := Host;
    Button.SetBounds(20, 20, 90, 120);
    Chk.IsTrue(IsPublishedProp(Button, 'WordWrap'), 'the form file reads it');
    Chk.IsFalse(Button.WordWrap, 'off by default');
    { before the caption: a caption on one line widens the button to hold it }
    Button.WordWrap := True;
    Button.Caption := 'one two three four five six seven';
    Host.Show;

    var Rows: array[Boolean] of Integer;
    for var Wraps := True downto False do
    begin
      if Wraps then
        Chk.AreEqual(90, Button.Width, 'the width stays: the caption goes down');
      Button.WordWrap := Wraps;
      Button.Repaint;
      Application.ProcessMessages;
      Host.SaveScreenshot(Picture);
      Shot.LoadFromFile(Picture);
      var Scale := Shot.Width / Host.ClientWidth;
      { inside the button's frame }
      Rows[Wraps] := InkRows(Shot, Rect(Round(28 * Scale), Round(28 * Scale), Round(102 * Scale), Round(132 * Scale)));
    end;
    Chk.IsTrue(Rows[False] > 0, 'a caption is drawn');
    Chk.IsTrue(Rows[True] > Rows[False] * 2, Format('several lines: %d rows against %d', [Rows[True], Rows[False]]));
  finally
    Shot.Free;
    Host.Free;
    if TFile.Exists(Picture) then
      TFile.Delete(Picture);
  end;
end;

procedure TControlsTests.SpeedButton_IconPositionPlacesThePicture;
begin
  var Picture := PictureFile('iconposition.bmp');
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var Button := TSpeedButton.Create(Host);
    Button.Parent := Host;
    Button.SetBounds(20, 20, 120, 80);
    Button.Caption := 'Save';
    Button.Glyph.SetSize(16, 16);
    Button.Glyph.Canvas.Brush.Color := clRed;
    Button.Glyph.Canvas.FillRect(Rect(0, 0, 16, 16));
    Chk.IsTrue(IsPublishedProp(Button, 'IconPosition'), 'the form file reads it');
    Chk.IsTrue(Button.IconPosition = ipLeft, 'left by default');
    Host.Show;

    { where the red of the picture is: its middle, in the form's units }
    var PictureAt := function(APosition: TIconPosition): TPoint
      begin
        Button.IconPosition := APosition;
        Button.Repaint;
        Application.ProcessMessages;
        Host.SaveScreenshot(Picture);
        Shot.LoadFromFile(Picture);
        var Scale := Shot.Width / Host.ClientWidth;
        var Found := 0;
        var SumX: Int64 := 0;
        var SumY: Int64 := 0;
        for var Y := Round(20 * Scale) to Round(100 * Scale) - 1 do
          for var X := Round(20 * Scale) to Round(140 * Scale) - 1 do
          begin
            var Pixel := Shot.Canvas.Pixels[X, Y];
            if (GetRValue(Pixel) > 200) and (GetGValue(Pixel) < 60) and (GetBValue(Pixel) < 60) then
            begin
              Inc(Found);
              Inc(SumX, X);
              Inc(SumY, Y);
            end;
          end;
        Chk.IsTrue(Found > 0, 'the picture is drawn');
        if Found = 0 then
          Exit(Point(0, 0));
        Result := Point(Round(SumX / Found / Scale), Round(SumY / Found / Scale));
      end;

    var AtLeft := PictureAt(ipLeft);
    var AtRight := PictureAt(ipRight);
    var AtTop := PictureAt(ipTop);
    Chk.IsTrue(AtRight.X > AtLeft.X + 16, Format('right of the caption: %d against %d', [AtRight.X, AtLeft.X]));
    Chk.IsTrue(AtTop.Y < AtLeft.Y - 4, Format('above the caption: %d against %d', [AtTop.Y, AtLeft.Y]));
    Chk.IsTrue(Abs(AtTop.X - 80) <= 3, Format('and in the middle: %d', [AtTop.X]));
  finally
    Shot.Free;
    Host.Free;
    if TFile.Exists(Picture) then
      TFile.Delete(Picture);
  end;
end;

procedure TControlsTests.Menu_ItemsHavePictures;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Images := TImageList.Create(Host);
    Images.Items.Add.PathData := 'M2 2h20v20h-20z';
    var Menu := TPopupMenu.Create(Host);
    var Item := Menu.Items.Add as Vcl.Bar.TMenuItem;
    Item.Caption := 'Open';
    Chk.IsTrue(IsPublishedProp(Item, 'ImageIndex') and IsPublishedProp(Item, 'Bitmap') and IsPublishedProp(Menu, 'Images'), 'the form file reads them');
    Chk.AreEqual(-1, Item.ImageIndex);
    Chk.IsFalse(Item.HasPicture, 'none at first');

    Item.ImageIndex := 0;
    Chk.IsFalse(Item.HasPicture, 'an index without a list is no picture');
    Menu.Images := Images;
    Chk.IsTrue(Item.MenuImages = Images, 'the menu''s list is the item''s');
    Chk.IsTrue(Item.HasPicture, 'the picture of the list');
    Item.ImageIndex := 7;
    Chk.IsFalse(Item.HasPicture, 'not past the list''s end');

    { Delphi's Bitmap, when there is no index }
    Item.Bitmap.SetSize(16, 16);
    Chk.IsTrue(Item.HasPicture, 'the bitmap');
    Item.Bitmap := nil;
    Chk.IsFalse(Item.HasPicture, 'and without it');

    { a sub item asks the same menu }
    var Sub := Item.Items.Add as Vcl.Bar.TMenuItem;
    Sub.ImageIndex := 0;
    Chk.IsTrue(Sub.HasPicture, 'a sub item');

    { the bar's items as well }
    var Bar := TMenuBar.Create(Host);
    Bar.Parent := Host;
    Bar.Images := Images;
    var Top := Bar.Items.Add as Vcl.Bar.TMenuItem;
    var Entry := Top.Items.Add as Vcl.Bar.TMenuItem;
    Entry.ImageIndex := 0;
    Chk.IsTrue(Entry.HasPicture, 'an item of the menu bar');

    Images.Free;
    Chk.IsTrue((Menu.Images = nil) and (Bar.Images = nil), 'the freed list is let go');
    Chk.IsFalse(Sub.HasPicture);
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.DroppedDown(ASender: TObject);
begin
  FWheelLog := FWheelLog + 'drop ';
end;

procedure TControlsTests.ClosedUp(ASender: TObject);
begin
  FWheelLog := FWheelLog + 'close ';
end;

procedure TControlsTests.Picker_TellsDropDownAndCloseUp;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var Picker := TDateTimePicker.Create(Host);
    Picker.Parent := Host;
    Picker.SetBounds(10, 10, 150, 26);
    Chk.IsTrue(IsPublishedProp(Picker, 'OnCloseUp') and IsPublishedProp(Picker, 'OnDropDown'), 'the form file reads them');
    Picker.OnDropDown := DroppedDown;
    Picker.OnCloseUp := ClosedUp;
    FWheelLog := '';
    Host.Show;
    Picker.DroppedDown := True;
    var WhileOpen := '?';
    Vcl.Base.Forms.Queue(procedure
      begin
        WhileOpen := FWheelLog;
        Picker.DroppedDown := False;
      end);
    for var I := 1 to 20 do
    begin
      Application.ProcessMessages;
      Sleep(5);
    end;
    Chk.AreEqual('drop ', WhileOpen, 'OnDropDown when it opens, OnCloseUp not yet');
    Chk.AreEqual('drop close ', FWheelLog, 'OnCloseUp once, after the calendar is gone');
    Chk.IsFalse(Picker.DroppedDown);
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.WheelAsked(Sender: TObject; Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
begin
  FWheelLog := FWheelLog + 'wheel ';
end;

procedure TControlsTests.WheelWentDown(Sender: TObject; Shift: TShiftState; MousePos: TPoint; var Handled: Boolean);
begin
  FWheelLog := FWheelLog + 'down ';
  Handled := FWheelHandles;
end;

procedure TControlsTests.WheelWentUp(Sender: TObject; Shift: TShiftState; MousePos: TPoint; var Handled: Boolean);
begin
  FWheelLog := FWheelLog + 'up ';
  Handled := FWheelHandles;
end;

procedure TControlsTests.Wheel_DownAndUpComeAfterAnUnhandledWheel;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var Box := TScrollBox.Create(Host);
    Box.Parent := Host;
    Box.SetBounds(0, 0, 200, 100);
    var Tall := TPanel.Create(Host);
    Tall.Parent := Box;
    Tall.SetBounds(0, 0, 100, 1000);
    Chk.IsTrue(IsPublishedProp(Box, 'OnMouseWheelDown') and IsPublishedProp(Box, 'OnMouseWheelUp'), 'the form file reads them');
    Box.OnMouseWheel := WheelAsked;
    Box.OnMouseWheelDown := WheelWentDown;
    Box.OnMouseWheelUp := WheelWentUp;
    Host.Show;
    Application.ProcessMessages;
    Chk.IsTrue(Box.VertScrollBar.Range >= 1000, 'the box has somewhere to go');

    var Turn := procedure(AControl: TWinControl; ADelta: Integer)
      begin
        var Where := AControl.ClientToScreen(Point(10, 10));
        AControl.Perform(WM_MOUSEWHEEL, WPARAM(MakeLong(0, Word(SmallInt(ADelta)))), LPARAM(MakeLong(Word(Where.X), Word(Where.Y))));
      end;

    { handled: the box stays }
    FWheelHandles := True;
    FWheelLog := '';
    Turn(Box, -WHEEL_DELTA);
    Chk.AreEqual('wheel down ', FWheelLog, 'OnMouseWheel first, then the one of its direction, once');
    Chk.AreEqual(0, Box.VertScrollBar.Position, 'a handled wheel does not scroll');

    { not handled: it scrolls as before }
    FWheelHandles := False;
    FWheelLog := '';
    Turn(Box, -WHEEL_DELTA);
    Chk.AreEqual('wheel down ', FWheelLog);
    Chk.IsTrue(Box.ScrollTop > 0, 'an unhandled wheel scrolls');
    Chk.AreEqual(Box.ScrollTop, Box.VertScrollBar.Position, 'Delphi''s name of the position');
    Box.VertScrollBar.Range := 3000;
    Chk.IsTrue(Box.ContentHeight >= 3000, 'a range set is the least the content is');

    FWheelLog := '';
    Turn(Box, WHEEL_DELTA);
    Chk.AreEqual('wheel up ', FWheelLog);

    { two notches in one message are two calls }
    FWheelLog := '';
    Turn(Box, -2 * WHEEL_DELTA);
    Chk.AreEqual('wheel down down ', FWheelLog);

    { the grid }
    var Grid := TGrid.Create(Host);
    Grid.Parent := Host;
    Grid.SetBounds(0, 110, 300, 120);
    Grid.Columns.Add.Width := 100;
    Grid.RowCount := 200;
    Chk.IsTrue(IsPublishedProp(Grid, 'OnMouseWheelDown') and IsPublishedProp(Grid, 'OnMouseWheelUp'), 'the grid''s too');
    Grid.OnMouseWheelDown := WheelWentDown;
    Grid.OnMouseWheelUp := WheelWentUp;
    Application.ProcessMessages;
    var TopBefore := Grid.TopRow;
    FWheelHandles := True;
    FWheelLog := '';
    Turn(Grid, -WHEEL_DELTA);
    Chk.AreEqual('down ', FWheelLog);
    Chk.AreEqual(TopBefore, Grid.TopRow, 'a handled wheel does not scroll the grid');
    FWheelHandles := False;
    Turn(Grid, -WHEEL_DELTA);
    Chk.IsTrue(Grid.TopRow > TopBefore, 'an unhandled one does');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Form_AlphaBlendMakesTheWindowLayered;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-20000, 0, 400, 300);
    Chk.IsTrue(IsPublishedProp(Host, 'AlphaBlend') and IsPublishedProp(Host, 'AlphaBlendValue'), 'the form file reads them');
    Chk.IsFalse(Host.AlphaBlend, 'off by default');
    Chk.AreEqual(255, Integer(Host.AlphaBlendValue));

    { set before the window is: as a form file does }
    Host.AlphaBlendValue := 128;
    Host.AlphaBlend := True;
    Host.Show;
    Application.ProcessMessages;
    Chk.IsTrue(GetWindowLongPtrW(Host.Handle, GWL_EXSTYLE) and WS_EX_LAYERED <> 0, 'a layered window');
    var Key: COLORREF := 0;
    var Alpha: Byte := 0;
    var Flags: DWORD := 0;
    Chk.IsTrue(GetLayeredWindowAttributes(Host.Handle, @Key, @Alpha, @Flags), 'its attributes are set');
    Chk.AreEqual(128, Integer(Alpha), 'of the value');

    Host.AlphaBlendValue := 200;
    GetLayeredWindowAttributes(Host.Handle, @Key, @Alpha, @Flags);
    Chk.AreEqual(200, Integer(Alpha), 'a value changed while shown');

    Host.AlphaBlend := False;
    Chk.IsTrue(GetWindowLongPtrW(Host.Handle, GWL_EXSTYLE) and WS_EX_LAYERED = 0, 'and opaque again');
  finally
    Host.Free;
  end;
end;

type
  { the classes a converted library makes of the ancestors: Delphi's names, published again and overridden }
  TPortedPanel = class(TCustomPanel)
  published
    property Alignment;
    property BorderStyle;
    property DockManager;
    property FullRepaint;
    property Locked;
    property ShowCaption;
    property VerticalAlignment;
    property OnAlignInsertBefore;
    property OnAlignPosition;
  end;

  TPortedPlainEdit = class(TCustomEdit)
  published
    property OEMConvert;
  end;

  TPortedCombo = class(TCustomComboBox)
  published
    property ItemHeight;
    property OnMeasureItem;
  end;

  TPortedList = class(TCustomListBox)
  public
    Clicks: Integer;
    procedure ClickCheck; override;
  published
    property BorderStyle;
    property ExtendedSelect;
    property IntegralHeight;
    property OnMeasureItem;
  end;

  TPortedLabel = class(TCustomLabel)
  published
    property EllipsisPosition;
    property GlowSize;
  end;

  TPortedTabs = class(TCustomTabControl)
  published
    property HotTrack;
    property MultiLine;
    property OnGetImageIndex;
    property RaggedRight;
    property ScrollOpposite;
    property TabWidth;
  end;

  TPortedListView = class(TCustomListView)
  published
    property BorderStyle;
    property Checkboxes;
    property FlatScrollBars;
    property HideSelection;
    property HotTrack;
    property HotTrackStyles;
    property HoverTime;
    property IconOptions;
  end;

  TPortedMask = class(TCustomMaskEdit)
  public
    Errors: Integer;
    procedure ValidateError; override;
  end;

  TPortedPicker = class(TDateTimePicker)
  public
    Refuses: Boolean;
    Asked: Integer;
    function MsgSetDateTime(Value: TSystemTime): Boolean; override;
  end;

  TPortedLinkOwner = class
  public
    Link: TChangeLink;
    Changes: Integer;
    State: TButtonState;
    Direction: TGradientDirection;
    Orientation: TProgressBarOrientation;
    Drawn: TOwnerDrawState;
    Atom: TAtom;
    procedure ImagesChanged(Sender: TObject);
    procedure CMGotFocus(var AMessage: TCMGotFocus); message CN_CTLCOLOREDIT;
  end;

procedure TPortedList.ClickCheck;
begin
  inherited;
  Inc(Clicks);
end;

procedure TPortedMask.ValidateError;
begin
  Inc(Errors);
end;

function TPortedPicker.MsgSetDateTime(Value: TSystemTime): Boolean;
begin
  Inc(Asked);
  Result := not Refuses and inherited MsgSetDateTime(Value);
end;

procedure TPortedLinkOwner.ImagesChanged(Sender: TObject);
begin
  Inc(Changes);
end;

procedure TPortedLinkOwner.CMGotFocus(var AMessage: TCMGotFocus);
begin
end;

procedure TControlsTests.Ported_DelphiNamesOfTheAncestors;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Panel := TPortedPanel.Create(Host);
    Panel.Parent := Host;
    Panel.Alignment := taRightJustify;
    Chk.IsTrue(Panel.CaptionAlignment = taRightJustify, 'Alignment is the caption''s');
    Panel.VerticalAlignment := taAlignBottom;
    Chk.IsTrue(Panel.VerticalAlignment = taAlignBottom, 'VerticalAlignment is kept');
    Panel.ShowCaption := False;
    Panel.BorderStyle := bsSingle;
    Chk.IsTrue(Panel.Border.Visible, 'BorderStyle is the border');
    Panel.BorderStyle := bsNone;
    Chk.IsFalse(Panel.Border.Visible);
    Panel.FullRepaint := False;
    Panel.Locked := True;
    Chk.IsTrue(Panel.Locked and not Panel.FullRepaint and (Panel.DockManager = nil), 'the rest keep their values');

    var Edit := TPortedPlainEdit.Create(Host);
    Edit.OEMConvert := True;
    Chk.IsTrue(Edit.OEMConvert);

    var Combo := TPortedCombo.Create(Host);
    Combo.ItemHeight := 30;
    Chk.AreEqual(30, Combo.DropDownItemHeight, 'ItemHeight is the list''s row');

    var List := TPortedList.Create(Host);
    Chk.IsTrue(List.ExtendedSelect and not List.IntegralHeight);
    List.BorderStyle := bsNone;
    Chk.IsFalse(List.Border.Visible);

    var Caption := TPortedLabel.Create(Host);
    Caption.EllipsisPosition := epPathEllipsis;
    Chk.IsTrue(Caption.Ellipsis = lePath, 'EllipsisPosition is Ellipsis');
    Caption.EllipsisPosition := epNone;
    Chk.IsTrue((Caption.Ellipsis = TLabelEllipsis.leNone) and (Caption.EllipsisPosition = epNone));
    Caption.GlowSize := 3;

    var Tabs := TPortedTabs.Create(Host);
    Tabs.Parent := Host;
    Tabs.TabWidth := 120;
    Tabs.MultiLine := True;
    Chk.IsTrue((Tabs.TabWidth = 120) and Tabs.MultiLine);

    var View := TPortedListView.Create(Host);
    View.Checkboxes := True;
    Chk.IsTrue(View.ShowCheckBoxes, 'Checkboxes is ShowCheckBoxes');
    View.HotTrackStyles := [htHandPoint];
    View.IconOptions.Arrangement := iaLeft;
    Chk.IsTrue(View.HideSelection and (View.HoverTime = -1) and (View.IconOptions.Arrangement = iaLeft));

    { the virtual methods }
    var Mask := TPortedMask.Create(Host);
    Mask.Parent := Host;
    Mask.EditMask := '000-000;1;_';
    Mask.Text := '12';
    Mask.ValidateEdit;
    Chk.AreEqual(1, Mask.Errors, 'ValidateError is asked instead of the warning');

    var Picker := TPortedPicker.Create(Host);
    Picker.Parent := Host;
    Picker.DateTime := EncodeDate(2026, 1, 2);
    Chk.IsTrue(Picker.Asked > 0, 'MsgSetDateTime is asked');
    Picker.Refuses := True;
    Picker.DateTime := EncodeDate(2030, 5, 6);
    Chk.IsTrue(Trunc(Picker.DateTime) = Trunc(EncodeDate(2026, 1, 2)), 'and may refuse');

    { names }
    var Owner := TPortedLinkOwner.Create;
    var Images := TImageList.Create(nil);
    try
      Owner.Link := TChangeLink.Create;
      Owner.Link.OnChange := Owner.ImagesChanged;
      Images.RegisterChanges(Owner.Link);
      Images.Items.Add.PathData := 'M2 2h20v20h-20z';
      Chk.IsTrue(Owner.Changes > 0, 'a change link hears of the list''s changes');
      Owner.Link.Free;
      var Heard := Owner.Changes;
      Images.Items.Add.PathData := 'M2 2h20v20h-20z';
      Chk.AreEqual(Heard, Owner.Changes, 'and not after it is freed');
      Owner.State := bsExclusive;
      Owner.Direction := gdVertical;
      Owner.Orientation := pbVertical;
      Owner.Drawn := [odSelected, odFocused];
    finally
      Images.Free;
      Owner.Free;
    end;

    Chk.IsTrue((Screen.DesktopWidth > 0) and (Screen.DesktopHeight > 0), 'the desktop''s size');
    Chk.AreEqual(Screen.DesktopRect.Width, Screen.DesktopWidth);
    var Value: Variant;
    VarCopy(Value, 5);
    Chk.IsTrue(Value = 5);
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.JsonDifferences(AFirst, ASecond: TJsonObject; const APath: string; ADifferences: TStrings);
begin
  for var I := 0 to AFirst.Count - 1 do
  begin
    var Key := AFirst.Names[I];
    var KeyPath := if APath = '' then Key else APath + '.' + Key;
    if not ASecond.Contains(Key) then
      ADifferences.Add(KeyPath + ': missing after')
    else if (AFirst.Types[Key] = jdtObject) and (ASecond.Types[Key] = jdtObject) and not AFirst.IsNull(Key) and
      not ASecond.IsNull(Key) then
      JsonDifferences(AFirst.O[Key], ASecond.O[Key], KeyPath, ADifferences)
    else
    begin
      var Before := autofree TJsonObject.Create;
      var After := autofree TJsonObject.Create;
      Before[Key] := AFirst[Key];
      After[Key] := ASecond[Key];
      if Before.ToJSON(True) <> After.ToJSON(True) then
        ADifferences.Add(Format('%s: %s -> %s', [KeyPath, Copy(Before.ToJSON(True), Length(Key) + 5, 80),
          Copy(After.ToJSON(True), Length(Key) + 5, 80)]));
    end;
  end;
  for var I := 0 to ASecond.Count - 1 do
    if not AFirst.Contains(ASecond.Names[I]) then
      ADifferences.Add((if APath = '' then '' else APath + '.') + ASecond.Names[I] + ': only after');
end;

procedure TControlsTests.JsonThereAndBack(AClass: TControlClass; AOptions: TObjectJsonOptions; AChange: Boolean;
  AReport: TStrings);
begin
  var Host := TForm.CreateNew(nil);
  try
    var Source := AClass.Create(Host);
    Source.Parent := Host;
    if AChange then
    begin
      { what most controls have, set away from what a new one has }
      Source.SetBounds(31, 17, Source.Width + 23, Source.Height + 11);
      Source.Hint := 'a hint';
      Source.Tag := 7;
      Source.Enabled := False;
      for var Wanted in ['Caption', 'Text', 'Color', 'TabOrder', 'ShowHint', 'ReadOnly', 'Font'] do
      begin
        var Info := GetPropInfo(Source, Wanted);
        if (Info = nil) or (Info^.SetProc = nil) then
          Continue;
        if Info^.PropType^.Kind in [tkUString, tkAString, tkLString, tkWString] then
          SetStrProp(Source, Info, 'text "set" \ here')
        else if Info^.PropType = TypeInfo(TColor) then
          SetOrdProp(Source, Info, $00C08040)
        else if Info^.PropType^.Kind = tkBool then
          SetOrdProp(Source, Info, 1 - GetOrdProp(Source, Info))
        else if Info^.PropType^.Kind = tkInteger then
          SetOrdProp(Source, Info, 3)
        else if (Info^.PropType^.Kind = tkClass) and (GetObjectProp(Source, Info) is TFont) then
        begin
          var Font := TFont(GetObjectProp(Source, Info));
          Font.Size := 14;
          Font.Style := [fsBold, fsItalic];
          Font.Color := clMaroon;
        end;
      end;
    end;
    var First := autofree TObjectJson.Save(Source, AOptions);
    { on a form of its own: two controls aligned to one form's edge would push each other }
    var OtherHost := TForm.CreateNew(Host);
    var Target := AClass.Create(OtherHost);
    Target.Parent := OtherHost;
    var Text := autofree ParseJsonObject(First.ToJSON(False));
    var Problems := TObjectJson.Apply(Target, Text);
    var Title := Format('%s%s%s', [AClass.ClassName, if AChange then ' changed' else '',
      if ojSkipDefaults in AOptions then ' (without defaults)' else '']);
    for var I := 0 to High(Problems) do
      AReport.Add(Format('%s: problem %s %s: %s', [Title, Problems[I].Code, Problems[I].Path, Problems[I].Text]));
    var Second := autofree TObjectJson.Save(Target, AOptions);
    var Differences := autofree TStringList.Create;
    JsonDifferences(First, Second, '', Differences);
    for var I := 0 to Differences.Count - 1 do
      AReport.Add(Title + ': ' + Differences[I]);
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Json_ControlsThereAndBack;
const
  Sampled: array[0..25] of TControlClass = (TButton, Vcl.Edit.TEdit, TPanel, TGrid, TLabel, TCheckBox, TRadioButton,
    TGroupBox, TComboBox, TPageControl, TTabControl, TTreeView, TListBox, TListView, TMemo, TStatusBar, TRadioGroup,
    TDateTimePicker, TMonthCalendar, TSplitter, TScrollBox, TProgressBar, TUpDown, TNavView, TSpinEdit, TChart);
begin
  var Report := autofree TStringList.Create;
  for var I := Low(Sampled) to High(Sampled) do
  begin
    { every property as it is in a new control; then some changed, every property; then only what differs }
    JsonThereAndBack(Sampled[I], [], False, Report);
    JsonThereAndBack(Sampled[I], [], True, Report);
    JsonThereAndBack(Sampled[I], [ojSkipDefaults], True, Report);
  end;
  Report.SaveToFile(ExtractFilePath(ParamStr(0)) + 'json-roundtrip.txt');
  Chk.AreEqual('', Copy(Report.Text, 1, 1500), Format('%d differences in %d controls', [Report.Count, Length(Sampled)]));
end;

{ JSON text set into an object: the problems }
function JsonApplied(AObject: TObject; const AJsonText: string): TJsonProblems;
begin
  var Json := autofree ParseJsonObject(AJsonText);
  Result := TObjectJson.Apply(AObject, Json);
end;

procedure TControlsTests.Json_ColorsAreWrittenAsColors;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Panel := TPanel.Create(Host);
    Panel.Parent := Host;
    Panel.Color := TColor($00C08040);
    Panel.Font.Color := clBtnText;
    var Json := autofree TObjectJson.Save(Panel, []);
    Chk.AreEqual('#4080C0', Json.S['Color'], 'red first, as on the web');
    Chk.AreEqual('clBtnText', Json.O['Font'].S['Color'], 'a system color by its name');
    var Problems := JsonApplied(Panel, '{"Color":"#f00","Font":{"Color":"rebeccapurple"}}');
    Chk.AreEqual(0, Length(Problems), 'short hex and a CSS name');
    Chk.AreEqual(Integer(clRed), Integer(Panel.Color));
    Chk.AreEqual($00993366, Integer(Panel.Font.Color), 'rebeccapurple is #663399');
    Problems := JsonApplied(Panel, '{"Color":"clNone","Font":{"Color":255}}');
    Chk.AreEqual(0, Length(Problems), 'an identifier and a number');
    Chk.AreEqual(Integer(clNone), Integer(Panel.Color));
    Chk.AreEqual(255, Integer(Panel.Font.Color));
    Problems := JsonApplied(Panel, '{"Color":"#80102030"}');
    Chk.AreEqual(0, Length(Problems));
    Chk.AreEqual(Integer($80302010), Integer(Panel.Color), 'eight digits: the high byte first');
    var Again := autofree TObjectJson.Save(Panel, []);
    Chk.AreEqual('#80102030', Again.S['Color']);
    Problems := JsonApplied(Panel, '{"Color":"no such color"}');
    Chk.AreEqual(1, Length(Problems));
    Chk.AreEqual(jpBadValue, Problems[0].Code);
    Chk.Contains(Problems[0].Expected, '#RRGGBB');
    var Schema := autofree TObjectJson.Schema(TPanel);
    Chk.AreEqual('color', Schema.O['properties'].O['Color'].S['kind']);
  finally
    Host.Free;
  end;
end;

type
  { counts the repaints it is asked for: those held back by BeginUpdate apart }
  TCountingPanel = class(TPanel)
  public
    AtOnce, HeldBack: Integer;
    procedure Invalidate; override;
  end;

procedure TCountingPanel.Invalidate;
begin
  if UpdateLocked then
    HeldBack += 1
  else
    AtOnce += 1;
  inherited Invalidate;
end;

procedure TControlsTests.Json_ApplyUpdatesAControlOnce;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Panel := TCountingPanel.Create(Host);
    Panel.Parent := Host;
    Panel.Caption := 'before';
    { changed one by one: a repaint asked for at each }
    Panel.AtOnce := 0;
    Panel.Caption := 'one';
    Panel.Color := clRed;
    Chk.IsTrue(Panel.AtOnce >= 2, Format('set one by one the panel asked to be painted %d times', [Panel.AtOnce]));
    Panel.AtOnce := 0;
    Panel.HeldBack := 0;
    var Problems := JsonApplied(Panel, '{"Caption":"two","Color":"#00ff00","Nope":1}');
    Chk.AreEqual(1, Length(Problems), 'a problem does not leave the control locked');
    Chk.AreEqual('two', Panel.Caption);
    Chk.AreEqual(Integer(clLime), Integer(Panel.Color));
    Chk.AreEqual(0, Panel.AtOnce, 'through Apply no repaint is asked for while the keys are set');
    Chk.IsTrue(Panel.HeldBack >= 2, 'they are held back to the end');
    Chk.IsFalse(Panel.UpdateLocked, 'and the update is ended');
  finally
    Host.Free;
  end;
end;

{ what a control answers when the hint at a point of it is asked (the answer of the pointer resting there) }
function PartHintAt(AControl: TControl; AX, AY: Integer; out AArea: TRect): string;
begin
  var Info := Default(THintInfo);
  Info.HintControl := AControl;
  Info.CursorPos := Point(AX, AY);
  AControl.Perform(CM_HINTSHOW, 0, LPARAM(@Info));
  AArea := Info.CursorRect;
  Result := Info.HintStr;
end;

{ a status panel's Hint was read by the screen reader only: resting on the panel showed nothing }
procedure TControlsTests.StatusBar_PanelHintIsItsTooltip;
begin
  Application.Unattended := True;
  var Host := TForm.CreateNew(nil);
  try
    Host.Position := poDesigned;
    Host.SetBounds(-20000, 0, 600, 200);
    var Bar := TStatusBar.Create(Host);
    Bar.Parent := Host;
    Bar.Align := alBottom;
    var Plain := Bar.Panels.Add('plain');
    Plain.Text := 'Ready';
    Plain.Width := 120;
    var Count := Bar.Panels.Add('count');
    Count.Text := '12 files';
    Count.Width := 100;
    Count.Hint := 'Files in the archive|The number of files the archive holds';
    var Sponsor := Bar.Panels.Add('sponsor');
    Sponsor.Text := 'Sponsor';
    Sponsor.Width := 100;
    Sponsor.PanelAlign := spaRight;
    Sponsor.Hint := 'Opens the sponsors page';
    Host.Show;
    PaintsIn(300);
    Chk.IsTrue(Count.Bounds.Width > 0, 'the panels are laid out');

    var Area: TRect;
    var Place := Count.Bounds.CenterPoint;
    Chk.AreEqual('Files in the archive', PartHintAt(Bar, Place.X, Place.Y, Area), 'the short part of the panel''s hint');
    Chk.IsTrue(Area = Count.Bounds, 'over the panel only: another panel asks again');

    Place := Sponsor.Bounds.CenterPoint;
    Chk.AreEqual('Opens the sponsors page', PartHintAt(Bar, Place.X, Place.Y, Area), 'another panel, its own');
    Chk.IsTrue(Area = Sponsor.Bounds, 'over that panel');

    { a panel without a hint: not answered, so the bar's own Hint is what shows (when it has ShowHint) }
    Bar.Hint := 'The bar';
    Place := Plain.Bounds.CenterPoint;
    var Info := Default(THintInfo);
    Info.HintControl := Bar;
    Info.CursorPos := Place;
    Chk.AreEqual(0, Integer(Bar.Perform(CM_HINTSHOW, 0, LPARAM(@Info))), 'left to the control''s own hint');
    Chk.AreEqual('', Info.HintStr, 'a panel without a hint has none');
    Chk.AreEqual('', PartHintAt(Bar, Sponsor.Bounds.Left - 20, Place.Y, Area), 'nor has the room between the panels');
    Bar.Hint := '';

    Sponsor.Hint := '';
    Place := Sponsor.Bounds.CenterPoint;
    Chk.AreEqual('', PartHintAt(Bar, Place.X, Place.Y, Area), 'taken away with the hint');
  finally
    Host.Free;
  end;
end;

{ the same gap elsewhere: a tab's, an edit button's and a caption button's Hint were kept and never shown }
procedure TControlsTests.Parts_HintIsTheirTooltip;

  { the hints met across a control at a height, each once, and the width of the last one's area }
  function HintsAcross(AControl: TControl; AY: Integer; out AWidth: Integer): string;
  begin
    Result := '';
    AWidth := 0;
    var Last := '';
    for var X := 0 to AControl.Width - 1 do
    begin
      var Area: TRect;
      var Found := PartHintAt(AControl, X, AY, Area);
      if (Found <> '') and (Found <> Last) then
      begin
        Result := Result + Found + ';';
        AWidth := Area.Width;
        Chk.IsTrue(Area.Contains(Point(X, AY)), 'the area holds the point: ' + Found);
      end;
      Last := Found;
    end;
  end;

begin
  Application.Unattended := True;
  var Host := TForm.CreateNew(nil);
  try
    Host.Position := poDesigned;
    Host.SetBounds(-20000, 0, 600, 300);

    var Tabs := TTabControl.Create(Host);
    Tabs.Parent := Host;
    Tabs.SetBounds(0, 40, 300, 100);
    TTabItem(Tabs.Tabs.Add('One')).Hint := 'The first|told at length';
    Tabs.Tabs.Add('Two');
    TTabItem(Tabs.Tabs.Add('Three')).Hint := 'The third';

    var Input := TButtonEdit.Create(Host);
    Input.Parent := Host;
    Input.SetBounds(0, 160, 200, 28);
    Input.Buttons.Add('search').Hint := 'Find';
    Input.Buttons.Add('close');

    var Caption := TCaptionBar.Create(Host);
    Caption.Parent := Host;
    Caption.SetBounds(0, 0, 600, 32);
    var Buttons := TCaptionButtonItems.Create(Host);
    try
      Buttons.Add('Help', 'help').Hint := 'Opens the help';
      Buttons.Add('Plain', 'info');
      Caption.HostButtons := Buttons;
      Host.Show;
      PaintsIn(300);

      var Area: TRect;
      var Place := Tabs.TabRect(0).CenterPoint;
      Chk.AreEqual('The first', PartHintAt(Tabs, Place.X, Place.Y, Area), 'a tab''s hint, its short part');
      Chk.IsTrue(Area = Tabs.TabRect(0), 'over that tab');
      Place := Tabs.TabRect(1).CenterPoint;
      Chk.AreEqual('', PartHintAt(Tabs, Place.X, Place.Y, Area), 'a tab without one');
      Place := Tabs.TabRect(2).CenterPoint;
      Chk.AreEqual('The third', PartHintAt(Tabs, Place.X, Place.Y, Area), 'another tab, its own');
      Chk.AreEqual('', PartHintAt(Tabs, Place.X, 90, Area), 'below the tabs');

      var Width: Integer;
      Chk.AreEqual('Find;', HintsAcross(Input, Input.Height div 2, Width), 'the edit''s button with a hint');
      Chk.IsTrue((Width > 0) and (Width < Input.Width div 2), Format('over the button, %d wide', [Width]));

      Chk.AreEqual('Opens the help;', HintsAcross(Caption, Caption.Height div 2, Width), 'the caption button with a hint');
      Chk.IsTrue((Width > 0) and (Width < Caption.Width div 2), Format('over the button, %d wide', [Width]));
    finally
      Caption.HostButtons := nil;
      Buttons.Free;
    end;
  finally
    Host.Free;
  end;
end;

{ ContentPadding is the room around a memo's text: the text's place, the width lines are folded at and the place a
  point falls on all follow it; left alone it is the 8 and 4 it always was, or what the style sheet says }
procedure TControlsTests.Memo_ContentPaddingPlacesTheText;

  function At(ALine, ACol: Integer): TMemoPos;
  begin
    Result.Line := ALine;
    Result.Col := ACol;
  end;

begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 420, 260);
    var Memo := TMemoAccess.Create(Host);
    Memo.Parent := Host;
    Memo.SetBounds(10, 10, 200, 100);
    Memo.Lines.Text := 'abcdef';
    Host.Show;
    Application.ProcessMessages;

    var Ppi := Memo.CurrentPPI;
    var Whole := Memo.ClientRect;

    { untouched: as before the property was there }
    Chk.AreEqual(8, Memo.ContentPadding.Left);
    Chk.AreEqual(4, Memo.ContentPadding.Top);
    Chk.AreEqual(8, Memo.ContentPadding.Right);
    Chk.AreEqual(4, Memo.ContentPadding.Bottom);
    var View := Memo.ScrollViewportRect;
    Chk.AreEqual(MulDiv(8, Ppi, 96), View.Left, 'the usual left');
    Chk.AreEqual(MulDiv(4, Ppi, 96), View.Top, 'the usual top');
    Chk.AreEqual(Whole.Right - MulDiv(8, Ppi, 96), View.Right, 'the usual right');
    Chk.AreEqual(Whole.Bottom - MulDiv(4, Ppi, 96), View.Bottom, 'the usual bottom');
    var Start := Memo.CaretToPixel(At(0, 0));
    Chk.AreEqual(View.Left, Start.X, 'the text begins at the left');
    Chk.AreEqual(View.Top, Start.Y, 'and at the top');
    var Third := Memo.CaretToPixel(At(0, 3));
    Chk.IsTrue(Third.X > Start.X, 'three letters on');
    Chk.AreEqual(3, Memo.PixelToCaret(Third.X, Third.Y + 2).Col, 'the point back to its letter');

    { each side its own }
    Memo.ContentPadding.SetBounds(20, 10, 30, 12);
    View := Memo.ScrollViewportRect;
    Chk.AreEqual(MulDiv(20, Ppi, 96), View.Left, 'left');
    Chk.AreEqual(MulDiv(10, Ppi, 96), View.Top, 'top');
    Chk.AreEqual(Whole.Right - MulDiv(30, Ppi, 96), View.Right, 'right');
    Chk.AreEqual(Whole.Bottom - MulDiv(12, Ppi, 96), View.Bottom, 'bottom');
    var Moved := Memo.CaretToPixel(At(0, 3));
    Chk.AreEqual(Third.X + MulDiv(20, Ppi, 96) - MulDiv(8, Ppi, 96), Moved.X, 'the caret moved with the text');
    Chk.AreEqual(Third.Y + MulDiv(10, Ppi, 96) - MulDiv(4, Ppi, 96), Moved.Y);
    Chk.AreEqual(3, Memo.PixelToCaret(Moved.X, Moved.Y + 2).Col, 'the same letter under the moved point');
    Chk.AreEqual(0, Memo.PixelToCaret(1, Moved.Y + 2).Col, 'inside the padding: the first letter');

    { one side set by itself }
    Memo.ContentPadding.Left := 40;
    Chk.AreEqual(MulDiv(40, Ppi, 96), Memo.CaretToPixel(At(0, 0)).X, 'one side');
    Chk.AreEqual(MulDiv(10, Ppi, 96), Memo.CaretToPixel(At(0, 0)).Y, 'the others kept');

    { none: the text at the very edge, the margins still added to it }
    Memo.ContentPadding.SetBounds(0, 0, 0, 0);
    Chk.IsTrue(Memo.ScrollViewportRect = Whole, 'no padding: the whole control');
    Start := Memo.CaretToPixel(At(0, 0));
    Chk.AreEqual(0, Start.X, 'at the edge');
    Chk.AreEqual(0, Start.Y);
    Chk.AreEqual(0, Memo.PixelToCaret(0, 0).Col);
    Chk.AreEqual(3, Memo.PixelToCaret(Third.X - MulDiv(8, Ppi, 96), 2).Col, 'the letters where they are drawn');
    Memo.LeftMargin := 5;
    Chk.AreEqual(MulDiv(5, Ppi, 96), Memo.CaretToPixel(At(0, 0)).X, 'LeftMargin over no padding');
    Memo.LeftMargin := 0;

    { lines fold at the width that is left }
    var Words := '';
    for var I := 1 to 60 do
      Words := Words + 'word ';
    Memo.Lines.Text := Words.Trim;
    var Wide := Memo.RowCount;
    Chk.IsTrue(Wide > 1, 'folded');
    Memo.ContentPadding.SetBounds(60, 0, 60, 0);
    var Narrow := Memo.RowCount;
    Chk.IsTrue(Narrow > Wide, Format('more rows in less room: %d, then %d', [Wide, Narrow]));
    Chk.AreEqual(Memo.ScrollViewportRect.Width, Memo.ContentWidth, 'the scroll range is the room that is left');
    Memo.ContentPadding.SetBounds(0, 0, 0, 0);
    Chk.AreEqual(Wide, Memo.RowCount, 'and back');

    { the defaults again: what the style sheet says of a side, the rest as it was }
    Memo.ContentPadding.SetBounds(8, 4, 8, 4);
    var Usual := Memo.RowCount;
    Memo.Style := 'padding: 2px';
    View := Memo.ScrollViewportRect;
    Chk.AreEqual(MulDiv(2, Ppi, 96), View.Left, 'the style''s padding');
    Chk.AreEqual(MulDiv(2, Ppi, 96), View.Top);
    Chk.AreEqual(Whole.Right - MulDiv(2, Ppi, 96), View.Right);
    Chk.AreEqual(Whole.Bottom - MulDiv(2, Ppi, 96), View.Bottom);
    Memo.Style := 'padding: 60px';
    Memo.Repaint;
    for var I := 1 to 10 do
      Application.ProcessMessages;
    Chk.IsTrue(Memo.RowCount > Usual, 'the style''s padding folds the lines when it is painted');
    { the property over the style }
    Memo.ContentPadding.Left := 0;
    View := Memo.ScrollViewportRect;
    Chk.AreEqual(0, View.Left, 'the property wins');
    Chk.AreEqual(MulDiv(4, Ppi, 96), View.Top, 'on every side');
    Memo.Style := '';
    Memo.ContentPadding.Left := 8;
    Chk.AreEqual(MulDiv(8, Ppi, 96), Memo.ScrollViewportRect.Left, 'and the usual again');
    Chk.AreEqual(Usual, Memo.RowCount);
  finally
    Host.Free;
  end;
end;

{ the default padding is not written, neither to a form file nor to a stream; a changed side is, and is read back }
procedure TControlsTests.Memo_ContentPaddingIsWrittenWhenChanged;
begin
  var Host := TForm.CreateNew(nil);
  var Stream := TMemoryStream.Create;
  var Words := TStringStream.Create('');
  var Again := TMemo.Create(nil);
  try
    Host.Name := 'PaddingHost';
    var Memo := TMemo.Create(Host);
    Memo.Name := 'Notes';
    Memo.Parent := Host;
    Memo.SetBounds(10, 10, 200, 100);

    var Saved := SaveFormFile(Host);
    Chk.IsTrue(Saved.Contains('Notes'), 'the memo is in the file');
    Chk.IsFalse(Saved.Contains('ContentPadding'), 'the default is not written: ' + Saved);
    Stream.WriteComponent(Memo);
    Stream.Position := 0;
    ObjectBinaryToText(Stream, Words);
    Chk.IsFalse(Words.DataString.Contains('ContentPadding'), 'nor to a stream');

    Memo.ContentPadding.SetBounds(0, 4, 3, 4);
    Saved := SaveFormFile(Host);
    Chk.IsTrue(Saved.Contains('ContentPadding'), 'a changed one is written: ' + Saved);
    Chk.IsTrue(Saved.Contains('Left = 0'), 'the side that changed');
    Chk.IsTrue(Saved.Contains('Right = 3'));
    Chk.IsFalse(Saved.Contains('Bottom = 4'), 'not the sides left alone');

    Stream.Clear;
    Stream.WriteComponent(Memo);
    Stream.Position := 0;
    Stream.ReadComponent(Again);
    Chk.AreEqual(0, Again.ContentPadding.Left, 'read back');
    Chk.AreEqual(4, Again.ContentPadding.Top);
    Chk.AreEqual(3, Again.ContentPadding.Right);
    Chk.AreEqual(4, Again.ContentPadding.Bottom);

    { a whole padding given: its values, the memo's own object kept }
    var Given := TPadding.Create;
    try
      Given.SetBounds(1, 2, 3, 4);
      var Own := Memo.ContentPadding;
      Memo.ContentPadding := Given;
      Chk.IsTrue(Memo.ContentPadding = Own, 'assigned, not replaced');
      Chk.AreEqual(2, Memo.ContentPadding.Top);
    finally
      Given.Free;
    end;
  finally
    Again.Free;
    Words.Free;
    Stream.Free;
    Host.Free;
  end;
end;

procedure TControlsTests.Icons_HeartIsRegistered;
begin
  Chk.IsTrue(SvgIcons.Contains('heart'), 'among the platform''s icons');
  var Heart := SvgIcons.Get('heart');
  Chk.IsTrue(Assigned(Heart), 'and found by its name');
  Chk.IsTrue(SvgIcons.Contains('star'), 'beside the star, of the same set');
end;

const
  SVG_OPEN = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"';
  { the left half in currentColor, the right in an orange of its own }
  SVG_HALVES = SVG_OPEN + '><rect width="12" height="24" fill="currentColor"/>' +
    '<rect x="12" width="12" height="24" fill="#ff8000"/></svg>';
  { the same without currentColor: the left half a blue of its own }
  SVG_FIXED = SVG_OPEN + '><rect width="12" height="24" fill="#0000ff"/>' +
    '<rect x="12" width="12" height="24" fill="#ff8000"/></svg>';

{ a colour as text, for a message that can be read: RRGGBB }
function ColorText(AColor: TColor): string;
begin
  Result := Format('%.2x%.2x%.2x', [GetRValue(AColor), GetGValue(AColor), GetBValue(AColor)]);
end;

{ the colour at a point of an off-screen surface that ADraw drew on, over AGround }
function DrawnColor(AWidth, AHeight: Integer; AGround: TColor; AX, AY: Integer; const ADraw: TProc<TD2DBitmapCanvas>): TColor;
begin
  Result := clNone;
  var Surface := TD2DBitmapCanvas.Create(AWidth, AHeight);
  try
    if not Surface.BeginDraw then
      Exit;
    try
      Surface.Clear(AGround);
      ADraw(Surface);
    finally
      Surface.EndDraw;
    end;

    var Pixels: TArray<Cardinal>;
    SetLength(Pixels, AWidth * AHeight);
    if Surface.CopyPixelsTo(PByte(Pixels), AWidth * 4) then
    begin
      var Pixel := Pixels[AY * AWidth + AX];
      Result := RGB((Pixel shr 16) and $FF, (Pixel shr 8) and $FF, Pixel and $FF);
    end;
  finally
    Surface.Free;
  end;
end;

{ an icon drawn 32 wide in a colour: the colour in the middle of its left (currentColor) or right half }
function IconColor(AIcon: TSvgIcon; AColor, AGround: TColor; ALeftHalf: Boolean; AEnabled: Boolean = True): string;
begin
  Result := ColorText(DrawnColor(32, 32, AGround, if ALeftHalf then 8 else 24, 16,
    procedure(ASurface: TD2DBitmapCanvas)
    begin
      AIcon.DrawState(ASurface, 0, 0, 32, AColor, AEnabled);
    end));
end;

{ the buffer an icon keeps for a size and a colour: the same one when it is the same picture }
function IconBuffer(AIcon: TSvgIcon; AColor: TColor): Pointer;
begin
  var Pixels: TArray<Cardinal>;
  if AIcon.RenderBuffer(32, AColor, Pixels) then
    Result := Pointer(Pixels)
  else
    Result := nil;
end;

{ fill, stroke and stop-color that say currentColor take the colour the icon is drawn in - as attributes or inside
  style - and every other colour stays; an ancestor's color wins, as SVG has it }
procedure TControlsTests.Icons_CurrentColorFollowsTheDrawColor;

  function LeftOf(const ASvg: string; AColor: TColor): string;
  begin
    var Icon := TSvgIcon.CreateFromSvg(ASvg);
    try
      Result := IconColor(Icon, AColor, clWhite, True);
    finally
      Icon.Free;
    end;
  end;

begin
  var Icon := TSvgIcon.CreateFromSvg(SVG_HALVES);
  try
    Chk.IsTrue(Icon.IsColored, 'a full SVG draws its own colours');
    Chk.IsTrue(Icon.FollowsColor, 'and this one the colour it is drawn in too');
    Chk.AreEqual('FF0000', IconColor(Icon, clRed, clWhite, True), 'currentColor is the colour asked for');
    Chk.AreEqual('FF8000', IconColor(Icon, clRed, clWhite, False), 'the orange is its own');
    Chk.AreEqual('0000FF', IconColor(Icon, clBlue, clWhite, True), 'another colour: not the buffer of the first');
    Chk.AreEqual('FF8000', IconColor(Icon, clBlue, clWhite, False), 'the orange still its own');
    Chk.AreEqual('FF0000', IconColor(Icon, clRed, clWhite, True), 'and the first again');
    Chk.AreEqual('FFFFFF', IconColor(Icon, clWhite, clBlack, True), 'white on a dark ground, where black was lost');

    Chk.IsTrue(IconBuffer(Icon, clRed) <> nil, 'drawn into a buffer');
    Chk.IsTrue(IconBuffer(Icon, clRed) = IconBuffer(Icon, clRed), 'one buffer a colour');
    Chk.IsTrue(IconBuffer(Icon, clRed) <> IconBuffer(Icon, clBlue), 'and each colour its own');
  finally
    Icon.Free;
  end;

  Chk.AreEqual('00FF00', LeftOf(SVG_OPEN + '><rect width="12" height="24" style="fill:currentColor"/></svg>', clLime),
    'inside style');
  Chk.AreEqual('00FF00', LeftOf(SVG_OPEN + '><path d="M6 0V24" fill="none" stroke="currentColor" stroke-width="12"/></svg>',
    clLime), 'a stroke');
  Chk.AreEqual('00FF00', LeftOf(SVG_OPEN + '><defs><linearGradient id="g"><stop offset="0" stop-color="currentColor"/>' +
    '<stop offset="1" stop-color="currentColor"/></linearGradient></defs><rect width="24" height="24" fill="url(#g)"/></svg>',
    clLime), 'a gradient stop');
  Chk.AreEqual('00FF00', LeftOf('<?xml version="1.0"?><!-- <svg color="#ff0000"> in a comment --><!DOCTYPE svg>' + #10 +
    SVG_OPEN + '><rect width="24" height="24" fill="currentColor"/></svg>', clLime), 'a root after a declaration and a comment');
  Chk.AreEqual('0000FF', LeftOf(SVG_OPEN + '><g color="#0000ff"><rect width="24" height="24" fill="currentColor"/></g></svg>',
    clLime), 'an ancestor''s color wins');
  Chk.AreEqual('00FF00', LeftOf(SVG_OPEN + ' stop-color="#ff0000"><rect width="24" height="24" fill="currentColor"/></svg>',
    clLime), 'stop-color on the root is not its color');

  { the root's own color: the colour asked for has no place in it, so the picture is one }
  var Rooted := TSvgIcon.CreateFromSvg(SVG_OPEN + ' color="#0000ff"><rect width="24" height="24" fill="currentColor"/></svg>');
  var Styled := TSvgIcon.CreateFromSvg(SVG_OPEN + ' style="color: #0000ff"><rect width="24" height="24" fill="currentColor"/></svg>');
  try
    Chk.IsFalse(Rooted.FollowsColor, 'a root with its color does not follow');
    Chk.AreEqual('0000FF', IconColor(Rooted, clLime, clWhite, True), 'the root''s color');
    Chk.IsTrue(IconBuffer(Rooted, clLime) = IconBuffer(Rooted, clRed), 'one buffer whatever the colour');
    Chk.IsFalse(Styled.FollowsColor, 'nor one with color in its style');
    Chk.AreEqual('0000FF', IconColor(Styled, clLime, clWhite, True), 'the style''s color');
  finally
    Styled.Free;
    Rooted.Free;
  end;
end;

{ an SVG without currentColor is the same picture in every colour: one buffer a size, as before }
procedure TControlsTests.Icons_FixedColorsKeepOneBuffer;
begin
  var Icon := TSvgIcon.CreateFromSvg(SVG_FIXED);
  var Path := TSvgIcon.Create('M0 0H24V24H0Z');
  try
    Chk.IsTrue(Icon.IsColored, 'a full SVG');
    Chk.IsFalse(Icon.FollowsColor, 'with no currentColor: the colour asked for is not used');
    Chk.AreEqual('0000FF', IconColor(Icon, clRed, clWhite, True), 'its own blue, asked in red');
    Chk.AreEqual('0000FF', IconColor(Icon, clLime, clWhite, True), 'and asked in green');
    Chk.AreEqual('FF8000', IconColor(Icon, clLime, clWhite, False), 'its own orange');
    Chk.IsTrue(IconBuffer(Icon, clRed) <> nil, 'drawn into a buffer');
    Chk.IsTrue(IconBuffer(Icon, clRed) = IconBuffer(Icon, clLime), 'one buffer whatever the colour');

    Chk.IsFalse(Path.IsColored, 'a path icon has no colour of its own');
    Chk.IsTrue(Path.FollowsColor, 'it is all the colour asked for');
    Chk.AreEqual('FF0000', IconColor(Path, clRed, clWhite, True), 'red');
    Chk.AreEqual('00FF00', IconColor(Path, clLime, clWhite, True), 'green');
  finally
    Path.Free;
    Icon.Free;
  end;
end;

{ the own colours of a disabled icon are drawn at SVG_DISABLED_ALPHA: they cannot be changed for a disabled one. A path
  icon and currentColor are not - the colour it is given is the disabled one already }
procedure TControlsTests.Icons_DisabledColorIconIsFaint;

  { each channel within two of the colour looked for }
  function CloseTo(const AColor: string; ARed, AGreen, ABlue: Integer): Boolean;
  begin
    Result := (Abs(StrToInt('$' + Copy(AColor, 1, 2)) - ARed) <= 2) and (Abs(StrToInt('$' + Copy(AColor, 3, 2)) - AGreen) <= 2) and
      (Abs(StrToInt('$' + Copy(AColor, 5, 2)) - ABlue) <= 2);
  end;

begin
  var Icon := TSvgIcon.CreateFromSvg(SVG_HALVES);
  var Path := TSvgIcon.Create('M0 0H24V24H0Z');
  try
    Chk.IsTrue(SameValue(SVG_DISABLED_ALPHA, Icon.StateAlpha(False), 0.001), 'a disabled colour icon');
    Chk.IsTrue(SameValue(1.0, Icon.StateAlpha(True), 0.001), 'an enabled one');
    Chk.IsTrue(SameValue(0.5 * SVG_DISABLED_ALPHA, Icon.StateAlpha(False, 0.5), 0.001), 'over the alpha it had');
    Chk.IsTrue(SameValue(1.0, Path.StateAlpha(False), 0.001), 'a path icon, whose colour says it');

    Chk.AreEqual('FF8000', IconColor(Icon, clBlack, clWhite, False), 'enabled, the orange is full');
    { 40 % of FF8000 over white, and over black }
    var Faint := IconColor(Icon, clBlack, clWhite, False, False);
    Chk.IsTrue(CloseTo(Faint, 255, 204, 153), 'disabled on white, faint: ' + Faint);
    Faint := IconColor(Icon, clBlack, clBlack, False, False);
    Chk.IsTrue(CloseTo(Faint, 102, 51, 0), 'disabled on black, faint: ' + Faint);
    { not faint a second time: the colour it is given is the disabled one }
    Faint := IconColor(Icon, clGray, clWhite, True, False);
    Chk.IsTrue(CloseTo(Faint, 128, 128, 128), 'its currentColor half as given: ' + Faint);
    Faint := IconColor(Icon, clGray, clBlack, True, False);
    Chk.IsTrue(CloseTo(Faint, 128, 128, 128), 'on black too: ' + Faint);
    Chk.AreEqual('808080', IconColor(Icon, clGray, clWhite, True), 'enabled again: not the disabled buffer');

    Chk.AreEqual('808080', IconColor(Path, clGray, clWhite, True, False), 'a path icon stays the disabled colour it is given');
  finally
    Path.Free;
    Icon.Free;
  end;
end;

{ a caption button's icon: the colour icon of a disabled button is faint, its currentColor the disabled colour }
procedure TControlsTests.Caption_DisabledColorIconIsFaint;
const
  ICON_NAME = 'controls-test-halves';
begin
  SvgIcons.AddSvg(ICON_NAME, SVG_HALVES);
  { no owner: a form's would be told of each button, and need not be }
  var Buttons := TCaptionButtonItems.Create(nil);
  try
    var Coloured := Buttons.Add('', ICON_NAME);
    Coloured.FRect := Rect(0, 0, 36, 32);

    { the 16 wide icon is at 10..26 of its button, 8..24 down: its orange half from 18 on }
    var Painted: TFunc<Integer, string> :=
      function(AX: Integer): string
      begin
        Result := ColorText(DrawnColor(36, 32, clWhite, AX, 16,
          procedure(ASurface: TD2DBitmapCanvas)
          begin
            TCaptionButtonRenderer.DrawHostButtons(ASurface, Buttons, nil, clBlack, clGray);
          end));
      end;

    Chk.AreEqual('FF8000', Painted(22), 'enabled: its own orange');
    Chk.AreEqual('000000', Painted(14), 'and currentColor the enabled colour');

    Coloured.Enabled := False;
    var Faint := Painted(22);
    Chk.AreEqual('FF', Copy(Faint, 1, 2), 'disabled: the orange, red as it was');
    Chk.IsTrue(Abs(StrToInt('$' + Copy(Faint, 3, 2)) - 204) <= 2, 'faint: ' + Faint);
    Chk.IsTrue(Abs(StrToInt('$' + Copy(Faint, 5, 2)) - 153) <= 2, 'faint: ' + Faint);
    { not faint a second time }
    Faint := Painted(14);
    Chk.IsTrue(Abs(StrToInt('$' + Copy(Faint, 1, 2)) - 128) <= 2, 'its currentColor half the disabled colour: ' + Faint);
  finally
    Buttons.Free;
  end;
end;

type
  { a command view on a search box, over commands of its own }
  TPaletteProbe = record
    Host: TForm;
    Commands: TCommandManager;
    Box: TSearchBox;
    View: TCommandView;
    procedure Open;
    procedure Close;
    function Add(const AName, ACaption: string; const ACategory: string = ''; const ADescription: string = '';
      const AShortcut: string = ''): TCommand;
    { the captions found, in the list's order: 'one|two' }
    function Found(const AText: string): string;
    function ItemOf(const ACaption: string): Integer;
  end;

type
  { the tree's filter, set as its search box does }
  TFilteredTree = class(TTreeView)
  public
    property FilterText;
    property FilteredNodes;
  end;

var
  PaletteRuns: Integer;

procedure NoAction;
begin
  Inc(PaletteRuns);
end;

procedure TPaletteProbe.Open;
begin
  Host := TForm.CreateNew(nil);
  Host.SetBounds(0, 0, 600, 200);
  Commands := TCommandManager.Create(nil);
  Box := TSearchBox.Create(Host);
  Box.Parent := Host;
  Box.SetBounds(0, 0, 300, 28);
  View := TCommandView.Create(Host);
  View.Attach(Box, Commands);
end;

procedure TPaletteProbe.Close;
begin
  { the view before its box and its commands }
  FreeAndNil(View);
  FreeAndNil(Host);
  FreeAndNil(Commands);
end;

function TPaletteProbe.Add(const AName, ACaption, ACategory, ADescription, AShortcut: string): TCommand;
begin
  Result := Commands.Add(AName, AShortcut, '', NoAction, False);
  Result.Caption := ACaption;
  Result.Category := ACategory;
  Result.Description := ADescription;
end;

function TPaletteProbe.Found(const AText: string): string;
begin
  View.FilterCommands(AText);
  Result := '';
  for var I := 0 to View.ItemCount - 1 do
  begin
    if I > 0 then
      Result := Result + '|';
    Result := Result + View.Items[I].Command.Caption;
  end;
end;

function TPaletteProbe.ItemOf(const ACaption: string): Integer;
begin
  for var I := 0 to View.ItemCount - 1 do
    if View.Items[I].Command.Caption = ACaption then
      Exit(I);
  Result := -1;
end;

function PlacesText(const APlaces: TArray<Integer>): string;
begin
  Result := '';
  for var Place in APlaces do
  begin
    if Result <> '' then
      Result := Result + ',';
    Result := Result + IntToStr(Place);
  end;
end;

procedure TControlsTests.CommandView_FindsByKoreanInitials;
begin
  var Probe: TPaletteProbe;
  Probe.Open;
  try
    Probe.Add('file.open', '파일 열기');
    Probe.Add('app.settings', '설정');
    Probe.Add('edit.copy', '복사');
    Probe.Add('file.print', 'Print File');

    Chk.AreEqual('파일 열기', Probe.Found('ㅍㅇ'), 'by initials');
    Chk.AreEqual('1,2', PlacesText(Probe.View.Items[0].MatchPositions), 'the syllables of those initials are marked');
    Chk.AreEqual('설정', Probe.Found('ㅅㅈ'));
    Chk.AreEqual('파일 열기', Probe.Found('ㅍㅇ열'), 'initials then a syllable');
    Chk.AreEqual('1,2,4', PlacesText(Probe.View.Items[0].MatchPositions));
    Chk.AreEqual('파일 열기', Probe.Found('파ㅇ'), 'a syllable then an initial');
    Chk.AreEqual('파일 열기', Probe.Found('팡'), 'while 파일 is being composed');
    Chk.AreEqual('파일 열기', Probe.Found(#$1111#$110B), 'conjoining jamo');
    Chk.AreEqual('', Probe.Found('ㅋㅋ'), 'none of those initials');
    Chk.AreEqual('Print File', Probe.Found('pf'), 'latin as before');
    Chk.AreEqual('1,7', PlacesText(Probe.View.Items[0].MatchPositions));
    Probe.Found('');
    Chk.AreEqual(4, Probe.View.ItemCount, 'all without a text');
  finally
    Probe.Close;
  end;
end;

procedure TControlsTests.CommandView_RanksTypedBeforeInitials;
begin
  var Probe: TPaletteProbe;
  Probe.Open;
  try
    Probe.Add('a.1', '설정');
    Probe.Add('a.2', '서버 연결');
    Probe.Add('a.3', '문서 저장');
    Probe.Add('a.4', '파일');
    Probe.Add('a.5', '팡파르');
    Probe.Add('a.6', '새 파일');

    { 서 as typed, then 설 it may become, then 서 inside a word }
    Chk.AreEqual('서버 연결|설정|문서 저장', Probe.Found('서'), 'the syllable typed first');
    Chk.AreEqual('팡파르|파일|새 파일', Probe.Found('팡'), 'the syllable as typed before its parts');
    { the same score: the one found nearer the caption''s start, each time the same }
    { initials alone: by name (가나다), whatever the scores - 판매 입력 is not before 파일 for its word starts }
    Probe.Add('a.7', '판매 입력');
    Probe.Add('a.8', '표 인쇄');
    Chk.AreEqual('새 파일|파일|판매 입력|표 인쇄', Probe.Found('ㅍㅇ'), 'initials alone: by name');
    Chk.AreEqual('새 파일|파일|판매 입력|표 인쇄', Probe.Found('ㅍㅇ'), 'and so again');
    Chk.AreEqual('파일|새 파일', Probe.Found('파일'));
  finally
    Probe.Close;
  end;
end;

procedure TControlsTests.CommandView_CategoryIsTheCommands;
begin
  var Probe: TPaletteProbe;
  Probe.Open;
  try
    Probe.Add('window.close', '창 닫기', '창');
    Probe.Add('workspace.split.right', '오른쪽으로 나누기', '작업 영역');
    Probe.Add('cmd.ai.explain', '설명하기');
    Probe.Add('plain', '그냥');

    Probe.Found('');
    Chk.AreEqual('창', Probe.View.Items[Probe.ItemOf('창 닫기')].Category, 'the command''s category as given');
    Chk.AreEqual('작업 영역', Probe.View.Items[Probe.ItemOf('오른쪽으로 나누기')].Category, 'not a piece of its name');
    Chk.AreEqual('ai', Probe.View.Items[Probe.ItemOf('설명하기')].Category, 'from the name when it has none');
    Chk.AreEqual('', Probe.View.Items[Probe.ItemOf('그냥')].Category);
    Chk.IsTrue(Probe.View.CategoryFromName, 'by default');

    Probe.Found('ㅊ');
    Chk.AreEqual('창', Probe.View.Items[Probe.ItemOf('창 닫기')].Category, 'with a text too');

    Probe.View.CategoryFromName := False;
    Probe.Found('');
    Chk.AreEqual('', Probe.View.Items[Probe.ItemOf('설명하기')].Category, 'nothing from the name when told so');
    Chk.AreEqual('창', Probe.View.Items[Probe.ItemOf('창 닫기')].Category);

    { the category is drawn at the right, its own width }
    var Parts := Probe.View.ItemParts(Probe.ItemOf('창 닫기'));
    Chk.IsTrue(Parts.Category.Width > 0, 'the category has a place');
    Chk.IsTrue(Parts.Category.Right <= Probe.View.ClientWidth, 'inside the list');
    Chk.IsTrue(Parts.Category.Left > Parts.Caption.Right, 'right of the caption');
    Chk.IsTrue(Probe.View.ItemParts(Probe.ItemOf('그냥')).Category.IsEmpty, 'none without one');
    Chk.AreEqual('ai', CommandCategoryFromName('cmd.ai.explain'));
    Chk.AreEqual('workspace.split', CommandCategoryFromName('workspace.split.right'));
    Chk.AreEqual('', CommandCategoryFromName('plain'));
  finally
    Probe.Close;
  end;
end;

procedure TControlsTests.CommandView_DetailBesideTheCaption;
begin
  var Probe: TPaletteProbe;
  Probe.Open;
  try
    Probe.Add('c.1', '거래처 조회', '화면', '기준정보 > 거래처');
    Probe.Add('c.2', '품목 조회', '화면', StringOfChar('가', 200), 'Ctrl+Shift+P');
    Probe.Add('c.3', '설정', '도구');

    Chk.IsFalse(Probe.View.ShowDetail, 'off by default: a description is a tooltip''s long text');
    Probe.Found('');
    Chk.AreEqual('', Probe.View.Items[Probe.ItemOf('거래처 조회')].Detail);
    Chk.IsTrue(Probe.View.ItemParts(Probe.ItemOf('거래처 조회')).Detail.IsEmpty);

    Probe.View.ShowDetail := True;
    Probe.Found('');
    var Short := Probe.ItemOf('거래처 조회');
    Chk.AreEqual('기준정보 > 거래처', Probe.View.Items[Short].Detail, 'the command''s description');
    var Parts := Probe.View.ItemParts(Short);
    Chk.IsTrue(Parts.Detail.Width > 0, 'it has a place');
    Chk.IsTrue(Parts.Detail.Left > Parts.Caption.Right, 'after the caption');
    Chk.IsTrue(Parts.Detail.Right < Parts.Category.Left, 'before the category');
    Chk.IsFalse(Parts.DetailTrimmed, 'whole when it fits');

    var Long := Probe.ItemOf('품목 조회');
    Parts := Probe.View.ItemParts(Long);
    Chk.IsTrue(Parts.DetailTrimmed, 'cut with an ellipsis when too long');
    Chk.IsTrue(Parts.Detail.Width > 0);
    Chk.IsTrue(Parts.Detail.Right < Parts.Category.Left, 'and still before the category');
    Chk.IsTrue(Parts.Category.Right < Parts.Shortcut.Left, 'the category before the shortcut');
    Chk.IsTrue(Parts.Shortcut.Right <= Probe.View.ClientWidth);

    Chk.IsTrue(Probe.View.ItemParts(Probe.ItemOf('설정')).Detail.IsEmpty, 'none without a description');

    { the description is shown, not searched }
    Chk.AreEqual('', Probe.Found('기준정보'), 'only captions are searched');
    Chk.AreEqual('거래처 조회', Probe.Found('ㄱㄹㅊ'));
    Chk.AreEqual('기준정보 > 거래처', Probe.View.Items[0].Detail, 'with a text too');
  finally
    Probe.Close;
  end;
end;

procedure TControlsTests.TreeView_FilterFindsByKoreanInitials;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Tree := TFilteredTree.Create(Host);
    Tree.Parent := Host;
    Tree.SetBounds(0, 0, 200, 120);
    Tree.AddNode('파일 열기');
    Tree.AddNode('설정');
    Tree.AddNode('Open File');

    Tree.FilterText := 'ㅍㅇ';
    Chk.AreEqual(1, Tree.FilteredNodes.Count, 'by initials');
    Chk.AreEqual('파일 열기', Tree.FilteredNodes[0].Text);
    Tree.FilterText := '설저';
    Chk.AreEqual(1, Tree.FilteredNodes.Count, 'while the last syllable is composed');
    Tree.FilterText := '파일';
    Chk.AreEqual(1, Tree.FilteredNodes.Count, 'as typed');
    Tree.FilterText := 'ㅋ';
    Chk.AreEqual(0, Tree.FilteredNodes.Count);
    Tree.FilterText := 'n f';
    Chk.AreEqual(1, Tree.FilteredNodes.Count, 'latin as before: a part of the text');
    Tree.FilterText := 'nf';
    Chk.AreEqual(0, Tree.FilteredNodes.Count, 'blanks count there');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.CommandView_ListIsDrawnInTheWindow;
begin
  var Probe: TPaletteProbe;
  Probe.Open;
  try
    Probe.Box.SetBounds(250, 4, 300, 28);
    Probe.Add('file.open', '파일 열기');
    Probe.Add('app.settings', '설정');
    var Window := Vcl.Base.Controls.TWinControl(Probe.Host);
    Chk.AreEqual(0, Window.OverlayCount, 'nothing up yet');

    { typing: the box tells the view }
    Probe.Box.OnTextChanged(Probe.Box, 'ㅍㅇ');
    Chk.AreEqual(1, Window.OverlayCount, 'the list is on the window''s overlay layer');
    Chk.IsTrue(Window.OverlayItem(0) = Vcl.Base.Controls.TControl(Probe.View), 'the view itself');
    Chk.IsTrue(Probe.View.Visible);
    Chk.AreEqual(Probe.Box.Top + Probe.Box.Height + 2, Probe.View.Top, 'just under the box');
    Chk.IsTrue(Probe.View.Left + Probe.View.Width <= Probe.Host.Width, Format('inside the window: %d + %d in %d',
      [Probe.View.Left, Probe.View.Width, Probe.Host.Width]));
    Chk.IsTrue(Probe.View.Left <= Probe.Box.Left, 'moved left to fit, not right');
    Chk.IsTrue(Probe.View.Height >= 28, 'a row high at least');

    { Enter runs the first one and closes the list; with no list up it runs nothing }
    PaletteRuns := 0;
    var Key: Word := VK_RETURN;
    Probe.Box.OnSearchKeyDown(Probe.Box, Key, []);
    Chk.AreEqual(1, PaletteRuns, 'Enter runs the selected command');
    Chk.AreEqual(0, Window.OverlayCount, 'and the list is gone');
    Chk.IsFalse(Probe.View.Visible);
    Key := VK_RETURN;
    Probe.Box.OnSearchKeyDown(Probe.Box, Key, []);
    Chk.AreEqual(1, PaletteRuns, 'nothing while no list is up');

    { a text that finds nothing, an empty one: no list }
    Probe.Box.OnTextChanged(Probe.Box, '설');
    Chk.AreEqual(1, Window.OverlayCount);
    Probe.Box.OnTextChanged(Probe.Box, 'ㅋㅋ');
    Chk.AreEqual(0, Window.OverlayCount, 'nothing found');
    Probe.Box.OnTextChanged(Probe.Box, '설');
    Probe.Box.OnTextChanged(Probe.Box, '');
    Chk.AreEqual(0, Window.OverlayCount, 'no text');

    { the window goes while the list is up }
    Probe.Box.OnTextChanged(Probe.Box, '설');
    Chk.AreEqual(1, Window.OverlayCount);
    Probe.Host.Free;
    Probe.Host := nil;
    { the window owned the view }
    Probe.View := nil;
  finally
    Probe.Close;
  end;
end;

{ half the bar's height: at 48 (Word's) the glyphs were 24 instead of the 17 of the default bar }
procedure TControlsTests.CaptionBar_GlyphsKeepTheirSizeInATallerBar;

  procedure CheckAt(ABar: TCaptionBar; ADefaultHeight, ATallHeight, ALowHeight: Integer; const AWhere: string);
  begin
    var Buttons: TArray<TCaptionBarButton> := [ABar.BtnMenu, ABar.BtnMinimize, ABar.BtnMaximize, ABar.BtnClose];
    var Sizes: TArray<Integer>;
    SetLength(Sizes, Length(Buttons));

    ABar.Height := ADefaultHeight;
    for var I := 0 to High(Buttons) do
    begin
      Chk.AreEqual(ADefaultHeight, Buttons[I].Height, Format('%s, button %d: as high as the bar', [AWhere, I]));
      Sizes[I] := Buttons[I].GlyphRect.Width;
      Chk.AreEqual(ADefaultHeight div 2, Sizes[I], Format('%s, button %d: half the default bar', [AWhere, I]));
    end;

    ABar.Height := ATallHeight;
    for var I := 0 to High(Buttons) do
    begin
      var Button := Buttons[I];
      var Glyph := Button.GlyphRect;
      var Told := Format('%s, button %d in the taller bar', [AWhere, I]);
      Chk.AreEqual(ATallHeight, Button.Height, Told + ': the button follows the bar');
      Chk.AreEqual(Sizes[I], Glyph.Width, Told + ': the glyph does not');
      Chk.AreEqual(Sizes[I], Glyph.Height, Told + ': square');
      Chk.AreEqual((Button.Width - Glyph.Width) div 2, Glyph.Left, Told + ': in the middle, across');
      Chk.AreEqual((Button.Height - Glyph.Height) div 2, Glyph.Top, Told + ': in the middle, down');
      Chk.IsTrue(Abs(Glyph.Top - (Button.Height - Glyph.Bottom)) <= 1, Told + ': as much above as below');
    end;

    { a bar lower than the default (an MDI child's): the glyph still fits, as before }
    ABar.Height := ALowHeight;
    Chk.AreEqual(ALowHeight div 2, ABar.BtnClose.GlyphRect.Width, AWhere + ': half a lower bar');
    ABar.Height := ADefaultHeight;
  end;

begin
  Application.Unattended := True;
  var Host := TForm.CreateNew(nil);
  try
    Host.Position := poDesigned;
    Host.SetBounds(-20000, 0, 600, 300);
    var Bar := TCaptionBar.Create(Host);
    Bar.Parent := Host;
    Bar.SetBounds(0, 0, 600, 34);
    Host.Show;
    PaintsIn(200);

    { controls are laid out in units of 96 dpi whatever the screen (CurrentPPI is 96; the window scales the drawing) }
    Chk.AreEqual(96, Bar.CurrentPPI, 'laid out at 96 dpi');
    CheckAt(Bar, 34, 48, 28, 'as made');

    { scaled by 150 % (the application's zoom, the one scale a control knows): the default bar's glyph there, 51 div 2 }
    for var Button in [Bar.BtnMenu, Bar.BtnMinimize, Bar.BtnMaximize, Bar.BtnClose] do
      TCaptionBarButtonAccess(Button).ChangeScale(3, 2, False);
    CheckAt(Bar, 51, 72, 42, 'scaled by 150 %');
  finally
    Host.Free;
  end;
end;

{ the button of the application's icon has no hint, and the name was taken from the hint: a screen reader said "button" }
procedure TControlsTests.CaptionBar_ButtonsHaveNames;

  function NameOf(AButton: TCaptionBarButton): string;
  begin
    Result := (AButton as IAccessibleControl).UIAName;
  end;

begin
  Application.Unattended := True;
  var Shown := CurrentLangCode;
  var Host := TForm.CreateNew(nil);
  var Title := Vcl.Base.Forms.TTitleBar.Create(nil);
  try
    ChangeLanguage('ko');
    Host.Position := poDesigned;
    Host.SetBounds(-20000, 0, 600, 300);
    var Bar := TCaptionBar.Create(Host);
    Bar.Parent := Host;
    Bar.SetBounds(0, 0, 600, 34);
    var ThemeButton := Bar.AddButton(cbkTheme);
    var MenuButton := Bar.AddButton(cbkMenu);
    var Captioned := Bar.AddButton(cbkCustom);
    Captioned.Caption := '&Go';
    var Hinted := Bar.AddButton(cbkCustom);
    Hinted.SvgIcon := 'search';
    Hinted.Hint := 'Find';
    var IconOnly := Bar.AddButton(cbkCustom);
    IconOnly.SvgIcon := 'search';
    Host.Show;
    PaintsIn(200);

    Chk.AreEqual('시스템 메뉴', NameOf(Bar.BtnMenu), 'the application icon');
    Chk.AreEqual('최소화', NameOf(Bar.BtnMinimize));
    Chk.AreEqual('최대화', NameOf(Bar.BtnMaximize));
    Chk.AreEqual('닫기', NameOf(Bar.BtnClose));
    Chk.AreEqual('테마 변경', NameOf(ThemeButton));
    Chk.AreEqual('메뉴', NameOf(MenuButton));
    Chk.AreEqual('', Bar.BtnMenu.Hint, 'the icon keeps no tooltip');
    Chk.AreEqual('닫기', Bar.BtnClose.Hint, 'the tooltip');

    { the application's own: caption, hint, and the icon's name when there is nothing else }
    Chk.AreEqual('Go', NameOf(Captioned), 'a caption, without its accelerator');
    Chk.AreEqual('Find', NameOf(Hinted), 'a hint');
    Chk.AreEqual('search', NameOf(IconOnly), 'only an icon');

    { the language changed while the bar is up: names at once, tooltips when next drawn }
    ChangeLanguage('en');
    Chk.AreEqual('System menu', NameOf(Bar.BtnMenu), 'the application icon, English');
    Chk.AreEqual('Minimize', NameOf(Bar.BtnMinimize));
    Chk.AreEqual('Maximize', NameOf(Bar.BtnMaximize));
    Chk.AreEqual('Close', NameOf(Bar.BtnClose));
    Chk.AreEqual('Change Theme', NameOf(ThemeButton));
    Chk.AreEqual('Menu', NameOf(MenuButton));
    Bar.BtnClose.Invalidate;
    Bar.BtnMinimize.Invalidate;
    PaintsIn(200);
    Chk.AreEqual('Close', Bar.BtnClose.Hint, 'the tooltip follows');
    Chk.AreEqual('Minimize', Bar.BtnMinimize.Hint);

    { a tooltip the application wrote is left alone, and is not the name }
    Bar.BtnClose.Hint := 'Quit';
    Bar.BtnClose.Invalidate;
    PaintsIn(200);
    Chk.AreEqual('Quit', Bar.BtnClose.Hint, 'the application''s tooltip stays');
    Chk.AreEqual('Close', NameOf(Bar.BtnClose), 'the name is the kind''s');

    { the maximize button of a maximized window restores it }
    ShowWindow(Host.Handle, SW_MAXIMIZE);
    Chk.IsTrue(IsZoomed(Host.Handle), 'maximized');
    Chk.AreEqual('Restore Down', NameOf(Bar.BtnMaximize));
    ChangeLanguage('ko');
    Chk.AreEqual('이전 크기로 복원', NameOf(Bar.BtnMaximize));
    Bar.BtnMaximize.Invalidate;
    PaintsIn(200);
    Chk.AreEqual('이전 크기로 복원', Bar.BtnMaximize.Hint, 'its tooltip too');
    ShowWindow(Host.Handle, SW_RESTORE);
    Chk.AreEqual('최대화', NameOf(Bar.BtnMaximize), 'restored');

    { the other title bar (TTitleBar, Vcl.Base.Forms): Korean whatever the language }
    Chk.AreEqual('최소화', Title.Button(Vcl.Base.Forms.cbMinimize).AutomationName);
    Chk.AreEqual('최대화', Title.Button(Vcl.Base.Forms.cbMaximize).AutomationName);
    Chk.AreEqual('닫기', Title.Button(Vcl.Base.Forms.cbClose).AutomationName);
    ChangeLanguage('en');
    Chk.AreEqual('Minimize', Title.Button(Vcl.Base.Forms.cbMinimize).AutomationName);
    Chk.AreEqual('Maximize', Title.Button(Vcl.Base.Forms.cbMaximize).AutomationName);
    Chk.AreEqual('Close', Title.Button(Vcl.Base.Forms.cbClose).AutomationName);
  finally
    Title.Free;
    Host.Free;
    ChangeLanguage(Shown);
  end;
end;

procedure TControlsTests.CloseAskedAndRefused(Sender: TObject; var CanClose: Boolean);
begin
  Inc(FCloseAsked);
  CanClose := False;
end;

{ a click, UI Automation's Invoke and a right click on the bar: the window's system menu, its items as the window is,
  the command chosen sent to the window }
procedure TControlsTests.CaptionBar_IconOpensTheSystemMenu;
var
  Shown: Integer;
  Window: HWND;
  Place: TPoint;
  Greyed: string;
  Choice: Cardinal;

  function NewHost(AIcons: TBorderIcons; out ABar: TCaptionBar): TForm;
  begin
    Result := TForm.CreateNew(nil);
    Result.Position := poDesigned;
    Result.BorderIcons := AIcons;
    Result.SetBounds(-20000, 0, 600, 300);
    ABar := TCaptionBar.Create(Result);
    ABar.Parent := Result;
    ABar.SetBounds(0, 0, 600, 34);
    Result.Show;
    PaintsIn(200);
  end;

begin
  Application.Unattended := True;
  { in place of the menu's own loop: what was shown, where, which items were greyed; answers the command to choose }
  SystemMenuPopupHook :=
    function(AWindow: HWND; AMenu: HMENU; const AScreenPos: TPoint): Cardinal
    const
      Commands: array[0..5] of Cardinal = (SC_RESTORE, SC_MOVE, SC_SIZE, SC_MINIMIZE, SC_MAXIMIZE, SC_CLOSE);
      Names: array[0..5] of string = ('restore', 'move', 'size', 'minimize', 'maximize', 'close');
    begin
      Inc(Shown);
      Window := AWindow;
      Place := AScreenPos;
      Greyed := '';
      for var I := 0 to High(Commands) do
        if GetMenuState(AMenu, Commands[I], MF_BYCOMMAND) and (MF_GRAYED or MF_DISABLED) <> 0 then
          Greyed := Greyed + Names[I] + ';';
      Result := Choice;
      Choice := 0;
    end;
  var Bar: TCaptionBar;
  var Host := NewHost([biSystemMenu, biMinimize, biMaximize], Bar);
  try
    var Icon := TCaptionBarButtonAccess(Bar.BtnMenu);
    Shown := 0;
    Choice := 0;

    { a click: under the button, at its left }
    Icon.Click;
    Chk.AreEqual(0, Shown, 'not inside the click: after it');
    HandlePosted;
    Chk.AreEqual(1, Shown, 'a click shows the menu');
    Chk.IsTrue(Window = Host.Handle, 'the window''s own');
    var Below := Icon.ClientToScreen(Point(0, Icon.Height));
    Chk.AreEqual(Below.X, Place.X, 'at the button''s left');
    Chk.AreEqual(Below.Y, Place.Y, 'under the button');
    Chk.AreEqual('restore;', Greyed, 'a window neither maximized nor minimized');

    { UI Automation's Invoke is the click; the command chosen goes to the window }
    Choice := SC_MAXIMIZE;
    (Bar.BtnMenu as IAccessibleControl).UIAInvoke;
    HandlePosted;
    Chk.AreEqual(2, Shown, 'Invoke shows it');
    Chk.IsTrue(IsZoomed(Host.Handle), 'the command chosen is done: maximized');

    { maximized: restore, not maximize; such a window is not moved or sized }
    Icon.Click;
    HandlePosted;
    Chk.AreEqual(3, Shown);
    Chk.AreEqual('move;size;maximize;', Greyed, 'a maximized window');
    Choice := SC_RESTORE;
    Icon.Click;
    HandlePosted;
    Chk.IsFalse(IsZoomed(Host.Handle), 'restored from the menu');

    { a right click on the bar: the same menu, where the mouse is }
    Shown := 0;
    TCaptionBarAccess(Bar).MouseUp(mbRight, [], 200, 10);
    HandlePosted;
    Chk.AreEqual(1, Shown, 'a right click on the caption');
    var Clicked := Bar.ClientToScreen(Point(200, 10));
    Chk.AreEqual(Clicked.X, Place.X, 'at the mouse');
    Chk.AreEqual(Clicked.Y, Place.Y);

    { the application's own action instead: no system menu }
    var Own := 0;
    Bar.BtnMenu.OnAction :=
      procedure
      begin
        Inc(Own);
      end;
    Shown := 0;
    Icon.Click;
    HandlePosted;
    Chk.AreEqual(1, Own, 'the application''s action');
    Chk.AreEqual(0, Shown, 'and not the menu');
    Bar.BtnMenu.OnAction := nil;
  finally
    Host.Free;
  end;

  { BorderIcons: without minimize and maximize those are greyed; without the system menu there is none }
  Host := NewHost([biSystemMenu], Bar);
  try
    Shown := 0;
    TCaptionBarButtonAccess(Bar.BtnMenu).Click;
    HandlePosted;
    Chk.AreEqual(1, Shown);
    Chk.AreEqual('restore;minimize;maximize;', Greyed, 'a window that is not minimized or maximized');
  finally
    Host.Free;
  end;
  Host := NewHost([], Bar);
  try
    Shown := 0;
    TCaptionBarButtonAccess(Bar.BtnMenu).Click;
    HandlePosted;
    Chk.AreEqual(0, Shown, 'a window without a system menu');
  finally
    Host.Free;
    SystemMenuPopupHook := nil;
  end;
end;

{ the menu bar stands on the caption: the title began under it, and its first letters were gone without an ellipsis }
procedure TControlsTests.CaptionBar_TitleStartsAfterTheMenuBar;
begin
  Application.Unattended := True;
  var Host := TForm.CreateNew(nil);
  try
    Host.Position := poDesigned;
    Host.SetBounds(-20000, 0, 900, 300);
    var Bar := TCaptionBar.Create(Host);
    Bar.Parent := Host;
    Bar.SetBounds(0, 0, 900, 34);
    Bar.Title := 'A long title of a window, longer than the place it has';
    Host.Show;

    var Alone := Bar.TitleRect;
    Chk.IsTrue(Alone.Right <= Bar.ContentRight, 'before what stands at the right');

    var Menu := TPanel.Create(Host);
    Menu.Parent := Bar;
    Menu.SetBounds(34, 2, 400, 28);
    Chk.IsTrue(Bar.TitleRect.Left >= 434, 'after the menu bar: ' + IntToStr(Bar.TitleRect.Left));
    Chk.AreEqual(Alone.Right, Bar.TitleRect.Right, 'the right end as it was');

    Menu.Width := 300;
    Chk.IsTrue((Bar.TitleRect.Left >= 334) and (Bar.TitleRect.Left < 434), 'follows its width');
    Menu.Visible := False;
    Chk.AreEqual(Alone.Left, Bar.TitleRect.Left, 'a hidden one takes no place');

    Menu.Visible := True;
    Menu.Width := 860;
    Chk.IsTrue(Bar.TitleRect.Width >= 0, 'no place left: none, not a negative one');
  finally
    Host.Free;
  end;
end;

{ Windows closes on the double click although the first click opened the menu: the second press closes the menu,
  comes to the button, and is the close command (the form is asked).
  The presses are the window's messages, in the order the mouse sends them (down, up, and the click from the up):
  called as methods in another order, the second click showed the menu again on a window that was closing, and a
  press still held down never closed (the window holds the mouse then, and Windows drops WM_SYSCOMMAND) }
procedure TControlsTests.CaptionBar_IconClosesOnADoubleClick;
var
  Shown: Integer;
  Linger: Cardinal;
  Host: TForm;

  procedure Down(AX: Integer = 5);
  begin
    SendMessage(Host.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(AX, 5));
  end;

  procedure Up(AX: Integer = 5; AY: Integer = 5);
  begin
    SendMessage(Host.Handle, WM_LBUTTONUP, 0, MakeLParam(AX, AY));
  end;

begin
  Application.Unattended := True;
  { in place of the menu's own loop; Linger: how long the menu stays up before it is closed without a choice }
  SystemMenuPopupHook :=
    function(AWindow: HWND; AMenu: HMENU; const AScreenPos: TPoint): Cardinal
    begin
      Inc(Shown);
      if Linger > 0 then
        Sleep(Linger);
      Linger := 0;
      Result := 0;
    end;
  Host := TForm.CreateNew(nil);
  try
    Host.Position := poDesigned;
    Host.SetBounds(-20000, 0, 600, 300);
    Host.OnCloseQuery := CloseAskedAndRefused;
    var Bar := TCaptionBar.Create(Host);
    Bar.Parent := Host;
    Bar.SetBounds(0, 0, 600, 34);
    Host.Show;
    PaintsIn(200);
    Shown := 0;
    Linger := 0;
    FCloseAsked := 0;
    var LaterThanADoubleClick := GetDoubleClickTime + 100;

    { the first click: the menu, closed again (here at once) }
    Down;
    Up;
    HandlePosted;
    Chk.AreEqual(1, Shown, 'the first click shows the menu');
    Chk.AreEqual(0, FCloseAsked, 'and closes nothing');

    { the second, at the same place within the double click time }
    Down(6);
    Chk.IsTrue(GetCapture <> Host.Handle, 'the window does not hold the mouse: it would not hear the close command');
    Up(6);
    HandlePosted;
    Chk.AreEqual(1, FCloseAsked, 'the double click asks the form to close, once');
    Chk.AreEqual(1, Shown, 'and does not show the menu again');
    Chk.IsTrue(Host.Visible, 'the form refused: still there');

    { a third press is a first one again }
    Down(6);
    Up(6);
    HandlePosted;
    Chk.AreEqual(2, Shown, 'a click after the double click');
    Chk.AreEqual(1, FCloseAsked);

    { it closes on the second press, not on its release }
    Sleep(LaterThanADoubleClick);
    Down;
    Up;
    HandlePosted;
    Chk.AreEqual(3, Shown);
    Down;
    HandlePosted;
    Chk.AreEqual(2, FCloseAsked, 'asked while the button is still down');
    Up;
    HandlePosted;
    Chk.AreEqual(3, Shown, 'the release shows no menu');
    Chk.AreEqual(2, FCloseAsked);

    { both presses before the menu of the first came up: the close only }
    Sleep(LaterThanADoubleClick);
    Down;
    Up;
    Down;
    Up;
    HandlePosted;
    Chk.AreEqual(3, FCloseAsked, 'two presses in a row close');
    Chk.AreEqual(3, Shown, 'and the menu of the first does not come up after it');

    { the second press as Windows' own double click message }
    Sleep(LaterThanADoubleClick);
    Down;
    Up;
    HandlePosted;
    Chk.AreEqual(4, Shown);
    SendMessage(Host.Handle, WM_LBUTTONDBLCLK, MK_LBUTTON, MakeLParam(5, 5));
    Up;
    HandlePosted;
    Chk.AreEqual(4, FCloseAsked, 'WM_LBUTTONDBLCLK closes');
    Chk.AreEqual(4, Shown);

    { the press that closed the menu, later than a double click: the menu stays closed }
    Sleep(LaterThanADoubleClick);
    Linger := LaterThanADoubleClick;
    Down;
    Up;
    { no longer than that: the next press counts as the one that closed the menu only shortly after }
    Application.PumpUntil(
      function: Boolean
      begin
        Result := Shown = 5;
      end, 10000);
    Chk.AreEqual(5, Shown, 'the menu, up for longer than a double click');
    Down;
    Up;
    HandlePosted;
    Chk.AreEqual(5, Shown, 'pressing the icon closes its menu');
    Chk.AreEqual(4, FCloseAsked);

    { later it is a click as any other }
    Sleep(LaterThanADoubleClick);
    Down;
    Up;
    HandlePosted;
    Chk.AreEqual(6, Shown, 'a click later');

    { a second press let go elsewhere leaves nothing behind: UI Automation's Invoke shows the menu }
    Down;
    Up(300, 200);
    HandlePosted;
    Chk.AreEqual(5, FCloseAsked, 'asked although let go elsewhere');
    Chk.AreEqual(6, Shown, 'and no menu');
    (Bar.BtnMenu as IAccessibleControl).UIAInvoke;
    HandlePosted;
    Chk.AreEqual(7, Shown, 'Invoke after a press let go elsewhere');

    { a form hidden before the menu came up (closing) gets none }
    Sleep(LaterThanADoubleClick);
    Down;
    Up;
    Host.Hide;
    HandlePosted;
    Chk.AreEqual(7, Shown, 'no menu on a hidden form');
    Chk.AreEqual(5, FCloseAsked, 'nor a close');
  finally
    Host.Free;
    SystemMenuPopupHook := nil;
  end;
end;

procedure TControlsTests.WheelKeysAsked(Sender: TObject; Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
begin
  FWheelShift := Shift;
  FWheelLog := FWheelLog + 'wheel ';
end;

procedure TControlsTests.WheelKeysWentDown(Sender: TObject; Shift: TShiftState; MousePos: TPoint; var Handled: Boolean);
begin
  FWheelDownShift := Shift;
  FWheelLog := FWheelLog + 'down ';
  Handled := True;
end;

procedure TControlsTests.Wheel_KeysOfTheMessageReachTheControl;
const
  { Alt is the keyboard's now (KeysToShiftState), not the message's: not compared }
  Compared = [ssShift, ssCtrl, ssLeft, ssRight, ssMiddle];
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var Box := TScrollBox.Create(Host);
    Box.Parent := Host;
    Box.SetBounds(0, 0, 200, 100);
    Box.OnMouseWheel := WheelKeysAsked;
    Box.OnMouseWheelDown := WheelKeysWentDown;
    Host.Show;
    Application.ProcessMessages;

    { as Windows sends it: the pointer over the box, then the wheel to the window with its keys in the low word }
    var Turn := procedure(AKeys: Word)
      begin
        FWheelLog := '';
        FWheelShift := [ssTouch];
        FWheelDownShift := [ssTouch];
        var Where := Box.ClientToScreen(Point(10, 10));
        SendMessage(Host.Handle, WM_MOUSEMOVE, 0, MakeLParam(10, 10));
        SendMessage(Host.Handle, WM_MOUSEWHEEL, WPARAM(MakeLong(AKeys, Word(SmallInt(-WHEEL_DELTA)))),
          LPARAM(MakeLong(Word(Where.X), Word(Where.Y))));
      end;

    Turn(MK_CONTROL);
    Chk.AreEqual('wheel down ', FWheelLog, 'the wheel came to the box under the pointer');
    Chk.IsTrue(FWheelShift * Compared = [ssCtrl], 'Ctrl+wheel: OnMouseWheel is told of Ctrl');
    Chk.IsTrue(FWheelDownShift * Compared = [ssCtrl], 'and so is OnMouseWheelDown');

    Turn(MK_SHIFT);
    Chk.IsTrue(FWheelShift * Compared = [ssShift], 'Shift+wheel');
    Chk.IsTrue(FWheelDownShift * Compared = [ssShift], 'Shift+wheel, the notch');

    Turn(MK_CONTROL or MK_SHIFT or MK_MBUTTON);
    Chk.IsTrue(FWheelShift * Compared = [ssCtrl, ssShift, ssMiddle], 'both keys and a button');

    Turn(0);
    Chk.IsTrue(FWheelShift * Compared = [], 'a plain wheel is a plain wheel');
    Chk.IsTrue(FWheelDownShift * Compared = [], 'a plain notch');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Wheel_CtrlZoomsTheEditor;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(-20000, 0, 600, 400);
    var Editor := Vcl.TextEditor.TTextEditor.Create(Host);
    Editor.Parent := Host;
    Editor.SetBounds(0, 0, 500, 300);
    Editor.Text := 'one' + sLineBreak + 'two' + sLineBreak + 'three';
    Host.Show;
    Application.ProcessMessages;

    var Turn := procedure(AKeys: Word; ADelta: Integer)
      begin
        var Where := Editor.ClientToScreen(Point(200, 100));
        SendMessage(Host.Handle, WM_MOUSEMOVE, 0, MakeLParam(200, 100));
        SendMessage(Host.Handle, WM_MOUSEWHEEL, WPARAM(MakeLong(AKeys, Word(SmallInt(ADelta)))),
          LPARAM(MakeLong(Word(Where.X), Word(Where.Y))));
      end;

    var Before := Editor.ZoomPercentage;
    if Before <= 0 then
      Before := 100;
    Turn(0, WHEEL_DELTA);
    Chk.IsTrue(Editor.ZoomPercentage in [0, 100], Format('a plain wheel scrolls, the zoom stays: %d', [Editor.ZoomPercentage]));
    Turn(MK_CONTROL, WHEEL_DELTA);
    Chk.AreEqual(Before + 10, Editor.ZoomPercentage, 'Ctrl+wheel away from the user: a tenth larger');
    Turn(MK_CONTROL, -WHEEL_DELTA);
    Turn(MK_CONTROL, -WHEEL_DELTA);
    Chk.AreEqual(Before - 10, Editor.ZoomPercentage, 'and towards: smaller');
  finally
    Host.Free;
  end;
end;

type
  { a color a state is drawn in, and what it is usually drawn on }
  TStateOnSurface = record
    State, Surface: string;
  end;

const
  { the theme's tokens (Vcl.Themes), as the controls pair them }
  StatesOnSurfaces: array[0..30] of TStateOnSurface = (
    { buttons: filled, and the flat ones of a tool bar, a button edit, a caption - drawn straight on the face or the
      window }
    (State: 'button.hover'; Surface: 'button.bg'),
    (State: 'button.hover'; Surface: 'panel.bg'),
    (State: 'button.hover'; Surface: 'bg'),
    (State: 'button.hover'; Surface: 'tab.bar'),
    (State: 'button.pressed'; Surface: 'button.bg'),
    (State: 'button.pressed'; Surface: 'panel.bg'),
    (State: 'button.pressed'; Surface: 'bg'),
    (State: 'button.pressed'; Surface: 'button.hover'),
    { tabs, a status bar's panel, a command list's row }
    (State: 'tab.hover'; Surface: 'tab.bar'),
    (State: 'tab.hover'; Surface: 'statusbar.bg'),
    (State: 'tab.hover'; Surface: 'bg'),
    (State: 'tab.active'; Surface: 'tab.bar'),
    { rows: grid, navigation view, tree and list }
    (State: 'grid.row.hover.bg'; Surface: 'grid.bg'),
    (State: 'grid.row.selected.bg'; Surface: 'grid.bg'),
    (State: 'nav.item.hover.bg'; Surface: 'nav.bg'),
    (State: 'nav.item.selected.bg'; Surface: 'nav.bg'),
    (State: 'selection'; Surface: 'bg'),
    (State: 'selection'; Surface: 'panel.bg'),
    { the third background is the hover of what sits on the first two }
    (State: 'bg.tertiary'; Surface: 'bg'),
    (State: 'bg.tertiary'; Surface: 'bg.secondary'),
    (State: 'toggle.hover.bg'; Surface: 'bg'),
    (State: 'toggle.hover.bg'; Surface: 'panel.bg'),
    { menus }
    (State: 'menu.item.hover.bg'; Surface: 'menu.bg'),
    (State: 'accent.subtle'; Surface: 'bg'),
    (State: 'accent.subtle'; Surface: 'bg.secondary'),
    { scroll bars and splitters }
    (State: 'scrollbar.thumb'; Surface: 'scrollbar.track'),
    (State: 'scrollbar.thumb.hover'; Surface: 'scrollbar.thumb'),
    (State: 'scrollbar.thumb.pressed'; Surface: 'scrollbar.thumb.hover'),
    (State: 'splitter.hover'; Surface: 'splitter.line'),
    { the inspector, the editor }
    (State: 'inspector.selected'; Surface: 'inspector.bg'),
    (State: 'editor.line.active'; Surface: 'editor.bg'));

  { the default sheet's variables (Vcl.Styles): Button:hover on Button, and either on the face }
  VariablesOnSurfaces: array[0..5] of TStateOnSurface = (
    (State: '--control-hover'; Surface: '--control'),
    (State: '--control-hover'; Surface: '--face'),
    (State: '--control-hover'; Surface: '--window'),
    (State: '--control-active'; Surface: '--control'),
    (State: '--control-active'; Surface: '--face'),
    (State: '--control-active'; Surface: '--control-hover'));

  { the least difference a state must have from its surface, as CIE L*a*b* distance: Office's own steps (#ffffff to
    #f5f5f5, #f5f5f5 to #ebebeb) are 3.4 and over; two grays a step of 4 apart in the dark (#292929, #2d2d2d) are 1.8 }
  LeastStateDifference = 3.0;

{ the distance of two colors ($RRGGBB) in CIE L*a*b* (D65) }
function ColorDistance(AFirst, ASecond: Cardinal): Double;

  procedure ToLab(ARgb: Cardinal; out ALightness, AGreenRed, ABlueYellow: Double);

    function Linear(AChannel: Byte): Double;
    begin
      var Value := AChannel / 255;
      Result := if Value <= 0.04045 then Value / 12.92 else Power((Value + 0.055) / 1.055, 2.4);
    end;

    function Curve(AValue: Double): Double;
    begin
      Result := if AValue > 0.008856 then Power(AValue, 1 / 3) else 7.787 * AValue + 16 / 116;
    end;

  begin
    var Red := Linear((ARgb shr 16) and $FF);
    var Green := Linear((ARgb shr 8) and $FF);
    var Blue := Linear(ARgb and $FF);
    var X := Curve((0.4124564 * Red + 0.3575761 * Green + 0.1804375 * Blue) / 0.95047);
    var Y := Curve(0.2126729 * Red + 0.7151522 * Green + 0.0721750 * Blue);
    var Z := Curve((0.0193339 * Red + 0.1191920 * Green + 0.9503041 * Blue) / 1.08883);
    ALightness := 116 * Y - 16;
    AGreenRed := 500 * (X - Y);
    ABlueYellow := 200 * (Y - Z);
  end;

begin
  var L1, A1, B1, L2, A2, B2: Double;
  ToLab(AFirst, L1, A1, B1);
  ToLab(ASecond, L2, A2, B2);
  Result := Sqrt(Sqr(L1 - L2) + Sqr(A1 - A2) + Sqr(B1 - B2));
end;

procedure TControlsTests.Theme_StateColorsDifferFromTheirSurface;

  { a TColor ($00BBGGRR) as $RRGGBB }
  function TColorRgb(AColor: TColor): Cardinal;
  begin
    var Color := Cardinal(ColorToRGB(AColor));
    Result := ((Color and $FF) shl 16) or (Color and $FF00) or ((Color shr 16) and $FF);
  end;

  function TokenRgb(const AToken: string): Cardinal;
  begin
    Result := TColorRgb(Vcl.Themes.Theme(AToken));
  end;

begin
  var SchemeBefore := Vcl.Styles.ColorScheme;
  var Offenders := '';
  var Listing := '';
  try
    for var Dark := False to True do
    begin
      Vcl.Styles.SetColorScheme(if Dark then csDark else csLight);
      Vcl.Themes.ApplyPlatformTheme;
      var SchemeName := if Dark then 'dark' else 'light';
      Chk.AreEqual(Dark, Vcl.Themes.IsDarkTheme, 'the theme follows the scheme: ' + SchemeName);

      var Tell := procedure(const AState, ASurface: string; AStateRgb, ASurfaceRgb: Cardinal)
        begin
          var Distance := ColorDistance(AStateRgb, ASurfaceRgb);
          var Line := Format('%s: %s #%.6x on %s #%.6x = %.1f', [SchemeName, AState, AStateRgb, ASurface, ASurfaceRgb,
            Distance]);
          Listing := Listing + Line + sLineBreak;
          if Distance < LeastStateDifference then
            Offenders := Offenders + Line + '; ';
        end;

      for var Pair in StatesOnSurfaces do
        Tell(Pair.State, Pair.Surface, TokenRgb(Pair.State), TokenRgb(Pair.Surface));

      { the ribbon's colors are its own (Vcl.Ribbon.Theme): a tab on the ribbon, an item on a group's card }
      Tell(RibbonColorKey(rcTabHover), RibbonColorKey(rcBackground), TColorRgb(RibbonColor(rcTabHover)),
        TColorRgb(RibbonColor(rcBackground)));
      Tell(RibbonColorKey(rcItemHover), RibbonColorKey(rcCard), TColorRgb(RibbonColor(rcItemHover)),
        TColorRgb(RibbonColor(rcCard)));

      for var Pair in VariablesOnSurfaces do
      begin
        var State, Surface: TStyleColor;
        Chk.IsTrue(Vcl.Styles.TryStyleVariableColor(Pair.State, State), Pair.State + ' is a color');
        Chk.IsTrue(Vcl.Styles.TryStyleVariableColor(Pair.Surface, Surface), Pair.Surface + ' is a color');
        Tell(Pair.State, Pair.Surface, State.Rgb, Surface.Rgb);
      end;
    end;
  finally
    Vcl.Styles.SetColorScheme(SchemeBefore);
    Vcl.Themes.ApplyPlatformTheme;
  end;

  { the whole table, for whoever chooses colors: LUMI_STATE_COLORS names the file }
  var ListingFile := GetEnvironmentVariable('LUMI_STATE_COLORS');
  if ListingFile <> '' then
    TFile.WriteAllText(ListingFile, Listing, TEncoding.UTF8);

  Chk.AreEqual('', Offenders, 'a hovered, pressed or selected part looks like what it lies on');
end;

procedure TControlsTests.Theme_StateTokensExist;
begin
  { a token no theme and no catalog entry has resolves to the window's color, and a hover drawn with it is not seen on
    a window-colored surface: a grid's filter box, a tab's close button, a list's and a signature pad's header button
    asked for 'bg.hover' and 'control.hover', which no theme has. These are the ones to ask for. }
  for var Token in ['button.hover', 'button.pressed', 'tab.hover', 'grid.row.hover.bg', 'nav.item.hover.bg',
    'menu.item.hover.bg', 'toggle.hover.bg', 'scrollbar.thumb.hover', 'splitter.hover'] do
  begin
    var Found := False;
    for var Known in Vcl.Themes.ThemeColorTokenNames do
      if Known = Token then
        Found := True;
    Chk.IsTrue(Found, Token + ' is a token of the theme');
  end;
end;

procedure TControlsTests.Shortcut_PlusIsAKeyToo;

  function Caps(const AShortcut: string): string;
  begin
    Result := '';
    for var Key in KbdCapKeys(AShortcut) do
      Result := Result + '[' + Key + ']';
  end;

begin
  Chk.AreEqual('Ctrl++', Vcl.Menus.ShortCutToText(scCtrl or VK_OEM_PLUS), 'the text of Ctrl and the + key');
  Chk.AreEqual('[Ctrl][+]', Caps('Ctrl++'), 'Ctrl++');
  Chk.AreEqual('[Shift][Ctrl][+]', Caps(Vcl.Menus.ShortCutToText(scCtrl or scShift or VK_OEM_PLUS)), 'Ctrl+Shift++');
  Chk.AreEqual('[Ctrl][Shift][+]', Caps('Ctrl+Shift++'), 'Ctrl+Shift++ as written');
  Chk.AreEqual('[Num +]', Caps(Vcl.Menus.ShortCutToText(VK_ADD)), 'Num +');
  Chk.AreEqual('[Ctrl][Num +]', Caps(Vcl.Menus.ShortCutToText(scCtrl or VK_ADD)), 'Ctrl+Num +');
  Chk.AreEqual('[+]', Caps('+'), 'a plain +');
  Chk.AreEqual('[Ctrl][-]', Caps('Ctrl+-'), 'Ctrl+-');
  Chk.AreEqual('[Ctrl][0]', Caps('Ctrl+0'), 'Ctrl+0');
  Chk.AreEqual('[Ctrl][Shift][S]', Caps('Ctrl+Shift+S'), 'the usual');
  Chk.AreEqual('[F5]', Caps('F5'), 'one key');
  Chk.AreEqual('[1]', Caps('1'), 'a bookmark''s number');

  { drawn: as many caps as keys, none empty - the key cap font is of one width, so Ctrl++ is as wide as Ctrl+- }
  var Canvas := autofree TD2DCanvas.Create;
  Chk.AreEqual(Canvas.MeasureKbdCap('Ctrl+-'), Canvas.MeasureKbdCap('Ctrl++'), 'Ctrl++ is two caps wide');
  Chk.AreEqual(Canvas.MeasureKbdCap('-'), Canvas.MeasureKbdCap('+'), 'a plain + is one cap');
end;

{ the square pictures of the image list tests: 0 is red, 1 blue }
function ColoredImages(AOwner: TComponent): TImageList;
begin
  Result := TImageList.Create(AOwner);
  for var Fill in ['#ff0000', '#0000ff'] do
    Result.Items.Add.SvgText := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16"><rect width="16" height="16" fill="' +
      Fill + '"/></svg>';
end;

{ the form as it is painted now }
procedure Photograph(AHost: TForm; AShot: TBitmap);
begin
  var Picture := PictureFile('toolpicture.bmp');
  AHost.Repaint;
  for var I := 1 to 3 do
    Application.ProcessMessages;
  AHost.SaveScreenshot(Picture);
  AShot.LoadFromFile(Picture);
  TFile.Delete(Picture);
end;

{ where AColor is in AArea of the form, relative to that area and in the form's units; empty: it is not there }
function ColorIn(AShot: TBitmap; AHost: TForm; const AArea: TRect; AColor: TColor): TRect;
begin
  var Scale := AShot.Width / AHost.ClientWidth;
  var Left := MaxInt;
  var Top := MaxInt;
  var Right := -1;
  var Bottom := -1;
  for var Y := Round(AArea.Top * Scale) to Round(AArea.Bottom * Scale) - 1 do
    for var X := Round(AArea.Left * Scale) to Round(AArea.Right * Scale) - 1 do
    begin
      var Pixel := AShot.Canvas.Pixels[X, Y];
      if (Abs(GetRValue(Pixel) - GetRValue(AColor)) < 24) and (Abs(GetGValue(Pixel) - GetGValue(AColor)) < 24) and
        (Abs(GetBValue(Pixel) - GetBValue(AColor)) < 24) then
      begin
        Left := Min(Left, X);
        Top := Min(Top, Y);
        Right := Max(Right, X + 1);
        Bottom := Max(Bottom, Y + 1);
      end;
    end;
  if Right < 0 then
    Exit(Rect(0, 0, 0, 0));
  Result := Rect(Round(Left / Scale) - AArea.Left, Round(Top / Scale) - AArea.Top, Round(Right / Scale) - AArea.Left,
    Round(Bottom / Scale) - AArea.Top);
end;

{ the area of a control two levels down at most (in a bar), in the form }
function AreaOf(AControl: TControl; AHost: TForm): TRect;
begin
  Result := Rect(Round(AControl.Left), Round(AControl.Top), Round(AControl.Left + AControl.Width),
    Round(AControl.Top + AControl.Height));
  if AControl.Parent <> AHost then
    Result.Offset(Round(AControl.Parent.Left), Round(AControl.Parent.Top));
end;

{ how wide what is drawn in AArea is, in the picture's pixels: the ground is the color of its left top corner }
function InkWidth(AShot: TBitmap; AHost: TForm; const AArea: TRect): Integer;
begin
  var Scale := AShot.Width / AHost.ClientWidth;
  var Ground := AShot.Canvas.Pixels[Round(AArea.Left * Scale), Round(AArea.Top * Scale)];
  var First := MaxInt;
  var Last := -1;
  for var X := Round(AArea.Left * Scale) to Round(AArea.Right * Scale) - 1 do
    for var Y := Round(AArea.Top * Scale) to Round(AArea.Bottom * Scale) - 1 do
      if AShot.Canvas.Pixels[X, Y] <> Ground then
      begin
        First := Min(First, X);
        Last := Max(Last, X);
      end;
  Result := if Last < 0 then 0 else Last - First + 1;
end;

function RectText(const ARect: TRect): string;
begin
  Result := Format('%d,%d,%d,%d', [ARect.Left, ARect.Top, ARect.Right, ARect.Bottom]);
end;

procedure TControlsTests.ToolButton_DrawsTheImageOfItsList;
begin
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var Bar := TToolBar.Create(Host);
    Bar.Parent := Host;
    Bar.SetBounds(0, 0, 380, 40);
    var Button := TToolButton.Create(Host);
    Button.Parent := Bar;
    Button.AutoFit := False;
    Button.SetBounds(10, 5, 23, 22);
    Button.Images := ColoredImages(Host);
    Button.ImageIndex := 0;
    Host.Show;

    var Found := function(AColor: TColor): string
      begin
        Photograph(Host, Shot);
        Result := RectText(ColorIn(Shot, Host, AreaOf(Button, Host), AColor));
      end;

    Chk.AreEqual('3,3,19,19', Found(clRed), 'in the middle of a button without a caption');
    Chk.AreEqual(23, Button.Width, 'AutoFit is off');
    Button.ImageIndex := 1;
    Chk.AreEqual('3,3,19,19', Found(clBlue), 'another index');
    Button.ImageIndex := 2;
    Chk.AreEqual('0,0,0,0', Found(clBlue), 'past the end of the list');
    Button.ImageIndex := 0;

    { faded by the rule of the icons: what the list itself draws }
    Button.Enabled := False;
    Photograph(Host, Shot);
    var Area := AreaOf(Button, Host);
    var Scale := Shot.Width / Host.ClientWidth;
    var Ground := Shot.Canvas.Pixels[Round((Area.Left + 1) * Scale), Round((Area.Top + 11) * Scale)];
    var Faded := Shot.Canvas.Pixels[Round((Area.Left + 11) * Scale), Round((Area.Top + 11) * Scale)];
    Chk.IsTrue(Abs(GetGValue(Faded) - Round(GetGValue(Ground) * (1 - SVG_DISABLED_ALPHA))) <= 3,
      Format('faded while disabled: %s on %s', [ColorToString(Faded), ColorToString(Ground)]));
    Button.Enabled := True;

    { the named icon stays the one that is drawn }
    Button.IconName := 'chevron-down';
    Chk.AreEqual('0,0,0,0', Found(clRed), 'IconName is drawn when it is set');
    Button.IconName := '';

    { the picture has its place in the width }
    Button.AutoFit := True;
    Chk.AreEqual(Button.Height, Button.Width, 'a picture alone: a square');
    Button.Images := nil;
    Button.Caption := 'Save';
    var CaptionWidth := Button.Width;
    Photograph(Host, Shot);
    var CaptionInk := InkWidth(Shot, Host, AreaOf(Button, Host));
    Chk.IsTrue(CaptionInk > 0, 'the caption is drawn');
    Button.Images := ColoredImages(Host);
    Chk.AreEqual(CaptionWidth + 26, Button.Width, 'the caption and the picture');
    Button.ImageIndex := -1;
    Chk.AreEqual(CaptionWidth, Button.Width, 'the caption alone');
    Button.ImageIndex := 0;
    Photograph(Host, Shot);
    var Red := ColorIn(Shot, Host, AreaOf(Button, Host), clRed);
    Chk.IsTrue((Red.Width = 16) and (Red.Left >= 2) and (Red.Left <= 8), 'left of the caption: ' + RectText(Red));
    Area := AreaOf(Button, Host);
    Area.Left := Area.Left + Red.Right + 2;
    Chk.IsTrue(Abs(InkWidth(Shot, Host, Area) - CaptionInk) <= 2, Format('the whole caption, no ellipsis: %d against %d',
      [InkWidth(Shot, Host, Area), CaptionInk]));
    { as with a named icon }
    Button.ImageIndex := -1;
    Button.IconName := 'chevron-down';
    Chk.AreEqual(CaptionWidth + 26, Button.Width, 'the caption and a named icon');
    Button.IconName := '';
    Button.ImageIndex := 0;

    { the arrow of a drop-down has its own place }
    Button.Kind := tbkDropDown;
    Chk.AreEqual(CaptionWidth + 40, Button.Width, 'the caption, the picture and the arrow');
    Chk.AreEqual(RectText(Red), Found(clRed), 'the arrow does not move the picture');
    Button.Caption := '';
    Chk.AreEqual(Button.Height + 14, Button.Width, 'the picture and the arrow');
    Chk.AreEqual('3,3,19,19', Found(clRed), 'in the middle of what the arrow leaves');

    Button.Kind := tbkSeparator;
    Chk.AreEqual('0,0,0,0', Found(clRed), 'a gap has no picture');
    Button.Kind := tbkDivider;
    Chk.AreEqual('0,0,0,0', Found(clRed), 'nor has a line');
  finally
    Shot.Free;
    Host.Free;
  end;
end;

procedure TControlsTests.ToolButton_TakesTheImagesOfItsBar;
begin
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var Bar := TToolBar.Create(Host);
    Bar.Parent := Host;
    Bar.SetBounds(0, 0, 380, 40);
    Bar.ArrangeChildren := True;
    var Images := ColoredImages(Host);
    var Buttons: array[0..1] of TToolButton;
    for var I := 0 to 1 do
    begin
      Buttons[I] := TToolButton.Create(Host);
      Buttons[I].Caption := 'Save';
      Buttons[I].Left := I * 100;
      Buttons[I].Parent := Bar;
      Buttons[I].ImageIndex := I;
    end;
    var CaptionWidth := Buttons[0].Width;
    Host.Show;

    { also when the list comes last, as a form file may give it }
    Bar.Images := Images;
    Chk.AreEqual(CaptionWidth + 26, Buttons[0].Width, 'the bar''s list has its place in the width');
    Photograph(Host, Shot);
    Chk.AreEqual(16, ColorIn(Shot, Host, AreaOf(Buttons[0], Host), clRed).Width, 'the first');
    Chk.AreEqual(16, ColorIn(Shot, Host, AreaOf(Buttons[1], Host), clBlue).Width, 'the second');
    Chk.IsTrue(Buttons[1].Left >= Buttons[0].Left + Buttons[0].Width, 'side by side');
    Chk.IsTrue(Buttons[0].Images = nil, 'the button''s own list stays empty: the form file does not get the bar''s');

    { what is in the list changes }
    Images.Items[0].SvgText := Images.Items[1].SvgText;
    for var I := 1 to 3 do
      Application.ProcessMessages;
    Photograph(Host, Shot);
    Chk.AreEqual(16, ColorIn(Shot, Host, AreaOf(Buttons[0], Host), clBlue).Width, 'the changed picture');

    { its own list goes before the bar's }
    Buttons[0].Images := ColoredImages(Host);
    Photograph(Host, Shot);
    Chk.AreEqual(16, ColorIn(Shot, Host, AreaOf(Buttons[0], Host), clRed).Width, 'the button''s own list');
    Buttons[0].Images := nil;

    { a list that goes is let go by the bar }
    Images.Free;
    Chk.IsTrue(Bar.Images = nil, 'the freed list');
    Chk.AreEqual(CaptionWidth, Buttons[0].Width, 'and no place for it');
    Photograph(Host, Shot);
    Chk.AreEqual(0, ColorIn(Shot, Host, AreaOf(Buttons[1], Host), clBlue).Width);
  finally
    Shot.Free;
    Host.Free;
  end;
end;

procedure TControlsTests.ImageIndex_IsDrawnByTheOtherButtons;
begin
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var Images := ColoredImages(Host);
    var Top := 60;
    var Buttons: TArray<TSpeedButton> := [TSpeedButton.Create(Host), TImageButton.Create(Host), TMenuButton.Create(Host),
      TSplitButton.Create(Host)];
    for var Button in Buttons do
    begin
      Button.Parent := Host;
      Button.SetBounds(10, Top, 120, 30);
      Button.Caption := 'Save';
      Button.IconSize := 16;
      Button.Images := Images;
      Button.ImageIndex := 0;
      Inc(Top, 40);
    end;

    { an item of the bar: the bar's list }
    var Bar := TToolBar.Create(Host);
    Bar.Parent := Host;
    Bar.SetBounds(0, 0, 380, 40);
    var Item := Bar.Items.Add as TToolItem;
    Item.ImageIndex := 0;
    var Second := Bar.Items.Add as TToolItem;
    Second.Caption := 'Open';
    Second.DisplayStyle := dsIconAndText;
    Second.ImageIndex := 1;
    Host.Show;
    Photograph(Host, Shot);
    var WidthBefore := Second.Bounds.Width;
    Bar.Images := Images;
    Photograph(Host, Shot);

    for var Button in Buttons do
    begin
      var Red := ColorIn(Shot, Host, AreaOf(Button, Host), clRed);
      Chk.AreEqual('6,7,22,23', RectText(Red), Button.ClassName);
    end;
    var AtItem := ColorIn(Shot, Host, Item.Bounds, clRed);
    Chk.IsTrue((AtItem.Width = 16) and (Abs(AtItem.Left - (Item.Bounds.Width - 16) div 2) <= 1),
      'an item of the bar: ' + RectText(AtItem) + ' in ' + RectText(Item.Bounds));
    Chk.AreEqual(16, ColorIn(Shot, Host, Second.Bounds, clBlue).Width, 'an item with a caption');
    Chk.AreEqual(WidthBefore + 22, Second.Bounds.Width, 'its width');
  finally
    Shot.Free;
    Host.Free;
  end;
end;

{ from the first to the last dark column in the middle of AArea: how wide the caption is, the picture (red) left out }
function CaptionSpan(AShot: TBitmap; AHost: TForm; const AArea: TRect): Integer;
begin
  var Scale := AShot.Width / AHost.ClientWidth;
  var First := -1;
  var Last := -1;
  for var X := Round((AArea.Left + 1) * Scale) to Round((AArea.Right - 1) * Scale) - 1 do
    for var Y := Round((AArea.Top + 5) * Scale) to Round((AArea.Bottom - 5) * Scale) - 1 do
    begin
      var Pixel := AShot.Canvas.Pixels[X, Y];
      if (GetRValue(Pixel) < 130) and (GetGValue(Pixel) < 130) and (GetBValue(Pixel) < 130) then
      begin
        if First < 0 then
          First := X;
        Last := X;
      end;
    end;
  Result := Last - First;
end;

{ as Delphi's buttons, which show the whole of a caption as long as it has room at all }
procedure TControlsTests.ButtonCaption_TakesThePaddingBeforeAnEllipsis;
const
  { left beside the caption and the picture }
  Room: array[0..3] of Integer = (200, 16, 8, 1);
begin
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  try
    Host.SetBounds(-20000, 0, 400, 300);
    Host.Font.Name := '굴림';
    Host.Font.Height := -12;
    var Images := ColoredImages(Host);
    Host.Show;
    var Text := '간호활동';
    var TextWidth := D2DMeasureTextWidth(Host.Font, Text, Host.CurrentPPI);
    for var ButtonClass in TArray<TControlClass>([TSpeedButton, TImageButton, TMenuButton, TSplitButton, TToolButton, TButton]) do
      for var Pictured in [False, True] do
        for var Side in [ipLeft, ipRight, ipTop] do
        begin
          if (Side <> ipLeft) and (ButtonClass <> TSpeedButton) and (ButtonClass <> TButton) then
            Continue;
          var Button := autofree TCustomWinControl(ButtonClass.Create(Host));
          Button.Parent := Host;
          SetStrProp(Button, 'Caption', Text);
          if IsPublishedProp(Button, 'AutoFit') then
            SetOrdProp(Button, 'AutoFit', 0);
          SetEnumProp(Button, 'IconPosition', GetEnumName(TypeInfo(TIconPosition), Ord(Side)));
          if IsPublishedProp(Button, 'IconSize') then
            SetOrdProp(Button, 'IconSize', 16);
          if Pictured then
          begin
            SetObjectProp(Button, 'Images', Images);
            SetOrdProp(Button, 'ImageIndex', 0);
          end;
          { an arrow at the right }
          var Taken := if Pictured and (Side <> ipTop) then 16 else 0;
          var Arrow := if ButtonClass = TMenuButton then 20 else if ButtonClass = TSplitButton then 30 else 0;
          Inc(Taken, Arrow);
          var Whole := 0;
          for var Free in Room do
          begin
            Button.SetBounds(10, 10, TextWidth + Taken + Free, 40);
            Photograph(Host, Shot);
            var Area := AreaOf(Button, Host);
            Dec(Area.Right, Arrow);
            var Span := CaptionSpan(Shot, Host, Area);
            if Free = Room[0] then
              Whole := Span
            else
              Chk.IsTrue((Whole > 30) and (Abs(Span - Whole) <= 1), Format('%s, picture %s, side %d, %d beside the caption: %d of %d',
                [ButtonClass.ClassName, BoolToStr(Pictured, True), Ord(Side), Free, Span, Whole]));
            if Pictured then
              Chk.AreEqual(16, ColorIn(Shot, Host, AreaOf(Button, Host), clRed).Width, ButtonClass.ClassName + ': the picture');
          end;
        end;
  finally
    Shot.Free;
    Host.Free;
  end;
end;

procedure TControlsTests.Action_GivesTheButtonsItsImage;
begin
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var Images := ColoredImages(Host);
    var Bar := TToolBar.Create(Host);
    Bar.Parent := Host;
    Bar.SetBounds(0, 0, 380, 40);
    Bar.Images := Images;
    var Actions := TActionList.Create(Host);
    var Action := TAction.Create(Host);
    Action.ActionList := Actions;
    Action.Caption := 'Save';
    Action.ImageIndex := 0;

    var Tool := TToolButton.Create(Host);
    Tool.Parent := Bar;
    Tool.Left := 10;
    Tool.Action := Action;
    var Speed := TSpeedButton.Create(Host);
    Speed.Parent := Host;
    Speed.SetBounds(10, 60, 120, 30);
    Speed.Images := Images;
    Speed.Action := Action;
    var Push := TButton.Create(Host);
    Push.Parent := Host;
    Push.SetBounds(10, 100, 120, 30);
    Push.Images := Images;
    Push.Action := Action;
    { without a list of its own: a speed button takes the action list's, as Delphi's }
    var Plain := TSpeedButton.Create(Host);
    Plain.Parent := Host;
    Plain.SetBounds(10, 140, 120, 30);
    Plain.Action := Action;
    Host.Show;

    var WidthOf := function(AControl: TControl; AColor: TColor): Integer
      begin
        Photograph(Host, Shot);
        Result := ColorIn(Shot, Host, AreaOf(AControl, Host), AColor).Width;
      end;

    Chk.AreEqual(0, Tool.ImageIndex, 'the tool button has the action''s index');
    Chk.AreEqual(0, Speed.ImageIndex, 'the speed button too');
    Chk.AreEqual(16, WidthOf(Tool, clRed), 'the tool button draws it');
    Chk.AreEqual(16, WidthOf(Speed, clRed), 'the speed button too');
    Chk.AreEqual(0, WidthOf(Plain, clRed), 'nothing without a list');
    Actions.Images := Images;
    Chk.AreEqual(16, WidthOf(Plain, clRed), 'the action list''s picture');
    Bar.Images := nil;
    Chk.AreEqual(0, WidthOf(Tool, clRed), 'a tool button has its bar''s list only');
    Bar.Images := Images;

    Action.ImageIndex := 1;
    Chk.AreEqual(1, Tool.ImageIndex, 'the tool button follows');
    Chk.AreEqual(1, Speed.ImageIndex, 'the speed button follows');
    Chk.AreEqual(1, Push.ImageIndex, 'the button follows');
    Chk.AreEqual(16, WidthOf(Tool, clBlue), 'and is drawn anew');
    Chk.AreEqual(16, WidthOf(Plain, clBlue), 'the action list''s other picture');

    { an index of its own: no longer the action's }
    Tool.ImageIndex := 0;
    Speed.ImageIndex := 0;
    Push.ImageIndex := 0;
    Action.Enabled := False;
    Action.Enabled := True;
    Chk.AreEqual('0,0,0', Format('%d,%d,%d', [Tool.ImageIndex, Speed.ImageIndex, Push.ImageIndex]),
      'another change of the action leaves it');
    Action.ImageIndex := 5;
    Chk.AreEqual('0,0,0', Format('%d,%d,%d', [Tool.ImageIndex, Speed.ImageIndex, Push.ImageIndex]),
      'and so does another index of the action');

    { a new action is taken whole }
    var Other := TAction.Create(Host);
    Other.ActionList := Actions;
    Other.ImageIndex := 1;
    Tool.Action := Other;
    Speed.Action := Other;
    Push.Action := Other;
    Plain.Action := Other;
    Chk.AreEqual('1,1,1', Format('%d,%d,%d', [Tool.ImageIndex, Speed.ImageIndex, Push.ImageIndex]), 'another action');
    Chk.AreEqual(16, WidthOf(Plain, clBlue), 'its picture');

    { a glyph of its own goes before the action list's picture }
    var Own := TBitmap.Create;
    try
      Own.PixelFormat := pf24bit;
      Own.SetSize(10, 10);
      Own.Canvas.Brush.Color := clRed;
      Own.Canvas.FillRect(Rect(0, 0, 10, 10));
      Plain.Glyph := Own;
    finally
      Own.Free;
    end;
    Chk.AreEqual(0, WidthOf(Plain, clBlue), 'the glyph instead');
    Chk.AreEqual(10, WidthOf(Plain, clRed), 'is drawn');
    Plain.Glyph := nil;
    Chk.AreEqual(16, WidthOf(Plain, clBlue), 'and the picture is back');

    { what is in the list changes; then the list goes, then the action }
    Images.Items[1].SvgText := Images.Items[0].SvgText;
    Chk.AreEqual(16, WidthOf(Plain, clRed), 'the changed picture');
    Images.Free;
    Chk.AreEqual(0, WidthOf(Plain, clRed), 'the freed list');
    Actions.Images := ColoredImages(Host);
    Chk.AreEqual(16, WidthOf(Plain, clBlue), 'a new list');
    Other.Free;
    Chk.AreEqual(0, WidthOf(Plain, clBlue), 'the freed action');
  finally
    Shot.Free;
    Host.Free;
  end;
end;

procedure TControlsTests.Action_GivesTheMenuItemItsImage;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Images := ColoredImages(Host);
    var Actions := TActionList.Create(Host);
    var Action := TAction.Create(Host);
    Action.ActionList := Actions;
    Action.Caption := 'Save';
    Action.ImageIndex := 0;
    var Menu := TPopupMenu.Create(Host);
    var Item := Menu.Items.Add as Vcl.Bar.TMenuItem;
    Item.Action := Action;
    Actions.Images := Images;
    Chk.IsFalse(Item.HasPicture, 'the action list''s images are not the menu''s');
    Menu.Images := Images;
    Chk.IsTrue(Item.HasPicture, 'the action''s index in the menu''s list');

    { what is drawn }
    var Canvas := TD2DCanvas.Create;
    var Shot := TBitmap.Create;
    try
      Shot.PixelFormat := pf32bit;
      Shot.SetSize(16, 16);
      var Drawn := function: TColor
        begin
          Shot.Canvas.Brush.Color := clWhite;
          Shot.Canvas.FillRect(Rect(0, 0, 16, 16));
          Canvas.BeginDraw(Shot.Canvas.Handle, Rect(0, 0, 16, 16));
          try
            Item.DrawPicture(Canvas, 0, 0, 16, clBlack);
          finally
            Canvas.EndDraw;
          end;
          Result := Shot.Canvas.Pixels[8, 8];
        end;
      Chk.AreEqual(Integer(clRed), Integer(Drawn()), 'the action''s');
      Action.ImageIndex := 1;
      Chk.AreEqual(Integer(clBlue), Integer(Drawn()), 'it follows the action');
      Item.ImageIndex := 0;
      Chk.AreEqual(Integer(clRed), Integer(Drawn()), 'its own index');
    finally
      Shot.Free;
      Canvas.Free;
    end;
    Item.ImageIndex := -1;
    Action.ImageIndex := 9;
    Chk.IsFalse(Item.HasPicture, 'past the end of the list');
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.ToolButton_DrawsItsGlyph;
begin
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  var Glyph := TBitmap.Create;
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var Bar := TToolBar.Create(Host);
    Bar.Parent := Host;
    Bar.SetBounds(0, 0, 380, 40);
    var Button := TToolButton.Create(Host);
    Button.Parent := Bar;
    Button.SetBounds(10, 5, 24, 24);
    Host.Show;

    { two pictures side by side: red, and blue for the disabled button }
    Glyph.PixelFormat := pf24bit;
    Glyph.SetSize(24, 12);
    Glyph.Canvas.Brush.Color := clRed;
    Glyph.Canvas.FillRect(Rect(0, 0, 12, 12));
    Glyph.Canvas.Brush.Color := clBlue;
    Glyph.Canvas.FillRect(Rect(12, 0, 24, 12));
    Button.NumGlyphs := 2;
    Button.Glyph := Glyph;

    var Found := function(AColor: TColor): string
      begin
        Photograph(Host, Shot);
        Result := RectText(ColorIn(Shot, Host, AreaOf(Button, Host), AColor));
      end;
    Chk.AreEqual('6,6,18,18', Found(clRed), 'in the middle');
    Chk.AreEqual('0,0,0,0', Found(clBlue), 'one of the two');
    Button.Enabled := False;
    Chk.AreEqual('6,6,18,18', Found(clBlue), 'the picture of the disabled button');
    Button.Enabled := True;

    { with a caption: left of it, the whole caption beside it }
    Button.Glyph := nil;
    Button.Caption := 'Save';
    var CaptionWidth := Button.Width;
    Photograph(Host, Shot);
    var CaptionInk := InkWidth(Shot, Host, AreaOf(Button, Host));
    Button.Glyph := Glyph;
    Chk.AreEqual(CaptionWidth + 22, Button.Width, 'the caption and the glyph');
    Photograph(Host, Shot);
    var Red := ColorIn(Shot, Host, AreaOf(Button, Host), clRed);
    Chk.IsTrue((Red.Width = 12) and (Red.Left >= 2) and (Red.Left <= 8), 'left of the caption: ' + RectText(Red));
    var Area := AreaOf(Button, Host);
    Area.Left := Area.Left + Red.Right + 2;
    Chk.IsTrue(Abs(InkWidth(Shot, Host, Area) - CaptionInk) <= 2, Format('the whole caption: %d against %d',
      [InkWidth(Shot, Host, Area), CaptionInk]));

    { the other pictures go before it }
    Button.Images := ColoredImages(Host);
    Button.ImageIndex := 1;
    Chk.AreEqual('0,0,0,0', Found(clRed), 'the image of a list goes first');
    Chk.AreEqual(CaptionWidth + 26, Button.Width, 'with its width');
  finally
    Glyph.Free;
    Shot.Free;
    Host.Free;
  end;
end;

procedure TControlsTests.StatusPanel_DrawsTheImageOfItsBar;
begin
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  try
    Host.SetBounds(-20000, 0, 600, 300);
    var Bar := TStatusBar.Create(Host);
    Bar.Parent := Host;
    var Panels: array[0..3] of TStatusPanel;
    for var I := 0 to 3 do
    begin
      Panels[I] := Bar.Panels.Add('panel' + IntToStr(I));
      Panels[I].Width := 100;
      Panels[I].Text := 'Ready';
      Panels[I].ImageIndex := 0;
    end;
    Panels[1].Alignment := taCenter;
    Panels[2].Alignment := taRightJustify;
    Panels[3].Width := 0;
    Panels[3].AutoSizeToText := True;
    Host.Show;
    Photograph(Host, Shot);
    var WidthBefore := Panels[3].Bounds.Width;

    var RedOf := function(APanel: TStatusPanel; AColor: TColor): TRect
      begin
        var Area := APanel.Bounds;
        Area.Offset(Round(Bar.Left), Round(Bar.Top));
        Result := ColorIn(Shot, Host, Area, AColor);
      end;

    Bar.Images := ColoredImages(Host);
    Photograph(Host, Shot);
    var Size := RedOf(Panels[0], clRed).Width;
    Chk.IsTrue(Size >= 12, Format('drawn: %d', [Size]));
    for var I := 1 to 3 do
      Chk.AreEqual(Size, RedOf(Panels[I], clRed).Width, 'panel ' + IntToStr(I));
    Chk.IsTrue(RedOf(Panels[0], clRed).Left < RedOf(Panels[1], clRed).Left, 'the centered one is further right');
    Chk.IsTrue(RedOf(Panels[1], clRed).Left < RedOf(Panels[2], clRed).Left, 'the right aligned one more so');
    Chk.IsTrue(Panels[3].Bounds.Width >= WidthBefore + Size, Format('it has its place in the width: %d after %d',
      [Panels[3].Bounds.Width, WidthBefore]));

    Panels[0].ImageIndex := 1;
    Photograph(Host, Shot);
    Chk.AreEqual(Size, RedOf(Panels[0], clBlue).Width, 'another index');
    Panels[0].ImageIndex := -1;
    Photograph(Host, Shot);
    Chk.AreEqual(0, RedOf(Panels[0], clBlue).Width, 'none');
  finally
    Shot.Free;
    Host.Free;
  end;
end;

procedure TControlsTests.ToolItem_FoldedKeepsItsImage;
begin
  var Host := TForm.CreateNew(nil);
  var Shot := TBitmap.Create;
  try
    Host.SetBounds(-20000, 0, 400, 300);
    var Images := ColoredImages(Host);
    var Action := TAction.Create(Host);
    Action.Caption := 'By action';
    Action.ImageIndex := 1;
    var Bar := TToolBar.Create(Host);
    Bar.Parent := Host;
    Bar.Align := alNone;
    Bar.SetBounds(0, 0, 60, 40);
    Bar.Images := Images;
    for var I := 0 to 3 do
    begin
      var Item := Bar.Items.Add as TToolItem;
      Item.Caption := 'Item ' + IntToStr(I);
      Item.DisplayStyle := dsIconAndText;
      if I = 3 then
        Item.Action := Action
      else
        Item.ImageIndex := I mod 2;
    end;
    Host.Show;
    Photograph(Host, Shot);

    var More := Bar.Items[Bar.Items.Count - 1] as TToolItem;
    Chk.AreEqual(4, More.SubItems.Count, 'all are folded');
    var Seen := '';
    PopupDriver := procedure(APopup: TPopupControl)
      begin
        for var I := 0 to APopup.ControlCount - 1 do
          if APopup.Controls[I] is TListBox then
          begin
            var List := TListBox(APopup.Controls[I]);
            for var J := 0 to List.Items.Count - 1 do
              if ItemIcon(List.Images, List.Items[J].ImageIndex, '') = Images.GetIcon(0) then
                Seen := Seen + 'red '
              else
              if ItemIcon(List.Images, List.Items[J].ImageIndex, '') = Images.GetIcon(1) then
                Seen := Seen + 'blue '
              else
                Seen := Seen + 'none ';
          end;
      end;
    More.ShowDropdown;
    Chk.AreEqual('red blue red blue ', Seen, 'the pictures of the folded items');
  finally
    PopupDriver := nil;
    Shot.Free;
    Host.Free;
  end;
end;

{ ---- TSvgCanvas.DrawPixels: a point cloud over 1200x700 cells made a document of 80 million characters, and the
  premultiplied colours of the cells were written as if they were not (2026-12-26) ---- }

{ a grid whose colours are premultiplied, as DrawPixels takes them; every fifth cell is transparent }
function PixelGrid(AWidth, AHeight: Integer): TArray<TColorArgb>;
begin
  Result := nil;
  SetLength(Result, AWidth * AHeight);
  for var I := 0 to High(Result) do
  begin
    var Alpha := (I mod 5) * 255 div 4;
    Result[I] := TColorArgb.FromARGB(Alpha, (I * 37 mod 256) * Alpha div 255, (I * 91 mod 256) * Alpha div 255,
      (I * 11 mod 256) * Alpha div 255);
  end;
end;

function CountOf(const AText, APart: string): Integer;
begin
  Result := 0;
  var Position := Pos(APart, AText);
  while Position > 0 do
  begin
    Inc(Result);
    Position := Pos(APart, AText, Position + Length(APart));
  end;
end;

{ the document of what ADraw draws, after checking that it looks as the same calls do on a bitmap }
function SvgAsOnBitmap(const ADraw: TProc<TCanvasBase>; const AWhat: string): string;
const
  Side = 120;
begin
  var Svg := TSvgCanvas.Create(Side, Side);
  var Bitmap := TD2DBitmapCanvas.Create(Side, Side);
  try
    Svg.BeginDraw;
    ADraw(Svg);
    Svg.EndDraw;
    Result := Svg.AsSvg;

    Bitmap.BeginDraw;
    ADraw(Bitmap);
    Bitmap.EndDraw;
    var Expected: TArray<Cardinal>;
    SetLength(Expected, Side * Side);
    Chk.IsTrue(Bitmap.CopyPixelsTo(PByte(Expected), Side * 4), AWhat + ': the bitmap');

    var Drawn: TArray<Cardinal>;
    Chk.IsTrue(RenderSvgToBuffer(UTF8Encode(Result), Side, Side, Drawn), AWhat + ': the document is read');

    var Worst := 0;
    for var I := 0 to High(Expected) do
      for var J := 0 to 3 do
        Worst := Max(Worst, Abs(Integer((Expected[I] shr (J * 8)) and 255) - Integer((Drawn[I] shr (J * 8)) and 255)));
    Chk.IsTrue(Worst <= 3, AWhat + ': a colour is off by ' + IntToStr(Worst));
  finally
    Bitmap.Free;
    Svg.Free;
  end;
end;

procedure TControlsTests.SvgPixels_TransparentCellsAreNotWritten;
begin
  var Colors: TArray<TColorArgb> := nil;
  SetLength(Colors, 120 * 120);
  Colors[5 * 120 + 7] := argbRed;
  Colors[60 * 120 + 80] := argbBlue;
  var Document := SvgAsOnBitmap(procedure(ACanvas: TCanvasBase)
    begin
      ACanvas.DrawPixels(TRectF.Create(0, 0, 120, 120), Colors, 120, 120, False);
    end, 'two points');
  Chk.AreEqual(2, CountOf(Document, '<rect'), 'a rectangle for each point');

  Colors[5 * 120 + 7] := argbNone;
  Colors[60 * 120 + 80] := argbNone;
  for var Smooth := False to True do
  begin
    Document := SvgAsOnBitmap(procedure(ACanvas: TCanvasBase)
      begin
        ACanvas.DrawPixels(TRectF.Create(0, 0, 120, 120), Colors, 120, 120, Smooth);
      end, 'nothing');
    Chk.AreEqual(0, CountOf(Document, '<rect') + CountOf(Document, '<image'), 'nothing to see, nothing written');
  end;
end;

procedure TControlsTests.SvgPixels_FewCellsStayRectangles;
begin
  var Document := SvgAsOnBitmap(procedure(ACanvas: TCanvasBase)
    begin
      ACanvas.DrawPixels(TRectF.Create(10, 20, 110, 100), PixelGrid(10, 8), 10, 8, False);
    end, 'a heat map');
  Chk.AreEqual(64, CountOf(Document, '<rect'), 'the cells that can be seen');
  Chk.AreEqual(0, CountOf(Document, '<image'), 'no picture');
end;

procedure TControlsTests.SvgPixels_ManyCellsBecomeOnePicture;
begin
  var Document := SvgAsOnBitmap(procedure(ACanvas: TCanvasBase)
    begin
      ACanvas.DrawPixels(TRectF.Create(0, 0, 120, 120), PixelGrid(120, 120), 120, 120, False);
    end, 'a cell for each pixel');
  Chk.AreEqual(1, CountOf(Document, '<image'), 'one picture');
  Chk.AreEqual(0, CountOf(Document, '<rect'), 'no rectangles');
  Chk.IsTrue(Length(Document) < 120 * 120 * 6, 'the document has ' + IntToStr(Length(Document)) + ' characters');

  { enlarged, moved and clipped: the edges of the cells stay sharp }
  Document := SvgAsOnBitmap(procedure(ACanvas: TCanvasBase)
    begin
      ACanvas.PushClip(TRectF.Create(20, 10, 100, 90));
      ACanvas.PushTransform(TMatrix.Translation(-30, -60));
      ACanvas.DrawPixels(TRectF.Create(0, 0, 240, 240), PixelGrid(80, 80), 80, 80, False);
      ACanvas.PopTransform;
      ACanvas.PopClip;
    end, 'enlarged and clipped');
  Chk.AreEqual(1, CountOf(Document, '<image'), 'one picture, enlarged');
end;

procedure TControlsTests.SvgPixels_SmoothIsAPicture;
begin
  var Colors := PixelGrid(6, 6);
  var Document := SvgAsOnBitmap(procedure(ACanvas: TCanvasBase)
    begin
      ACanvas.DrawPixels(TRectF.Create(0, 0, 120, 120), Colors, 6, 6, True);
    end, 'smooth');
  Chk.AreEqual(1, CountOf(Document, '<image'), 'rectangles cannot blend into each other');
end;

{ ---- TSvgCanvas.DrawImage: the data stood twice in the document, and what was to stay sharp was blended by readers
  that do not know image-rendering (Direct2D's) (2026-12-26) ---- }

{ registers a picture of PixelGrid's colours on ACanvas }
function GridImage(ACanvas: TCanvasBase; ASide: Integer): TCanvasImage;
begin
  var Colors := PixelGrid(ASide, ASide);
  Result := ACanvas.CreateImage(ASide, ASide, PByte(Colors), ASide * SizeOf(TColorArgb), scpfPBgra32);
end;

procedure TControlsTests.SvgImage_DataIsWrittenOnce;
begin
  for var Smooth := False to True do
  begin
    var Document := SvgAsOnBitmap(procedure(ACanvas: TCanvasBase)
      begin
        var Image := GridImage(ACanvas, 30);
        for var I := 0 to 3 do
          ACanvas.DrawImage(Image, TRectF.Create(I * 30, I * 30, I * 30 + 30, I * 30 + 30), 1.0, Smooth);
        ACanvas.ReleaseImage(Image);
      end, 'four times');
    Chk.AreEqual(4, CountOf(Document, '<use'), 'drawn four times');
    Chk.AreEqual(1, CountOf(Document, 'data:image/png'), 'one copy of the data');
  end;
end;

procedure TControlsTests.SvgImage_SharpWhenEnlarged;
begin
  var Document := SvgAsOnBitmap(procedure(ACanvas: TCanvasBase)
    begin
      var Image := GridImage(ACanvas, 6);
      ACanvas.DrawImage(Image, TRectF.Create(0, 0, 60, 60), 1.0, False);
      ACanvas.DrawImage(Image, TRectF.Create(60, 0, 120, 60), 0.5, False);
      ACanvas.DrawImage(Image, TRectF.Create(0, 60, 30, 120), 1.0, False);
      ACanvas.DrawImage(Image, TRectF.Create(60, 60, 120, 120), 1.0, True);
    end, 'enlarged');
  { 10 x 10, 5 x 10 and the smooth one as it is }
  Chk.AreEqual(3, CountOf(Document, 'data:image/png'), 'a copy for each enlargement');
end;

procedure TControlsTests.SvgImage_SharpUnderAScale;
begin
  SvgAsOnBitmap(procedure(ACanvas: TCanvasBase)
    begin
      var Image := GridImage(ACanvas, 6);
      ACanvas.ScaleBy(5, 5);
      ACanvas.PushClip(TRectF.Create(2, 2, 20, 20));
      ACanvas.ScaleBy(2, 2);
      ACanvas.DrawImage(Image, TRectF.Create(0, 0, 6, 6), 1.0, False);
      ACanvas.PopTransform;
      ACanvas.PopClip;
      ACanvas.PopTransform;
    end, 'an image');
  SvgAsOnBitmap(procedure(ACanvas: TCanvasBase)
    begin
      ACanvas.ScaleBy(5, 5);
      ACanvas.DrawPixels(TRectF.Create(-60, -60, 24, 24), PixelGrid(84, 84), 84, 84, False);
      ACanvas.PopTransform;
    end, 'cells');
end;

{ ---- TCanvasBase.DrawGlowText: the light of a neon sign, in the shape of the letters (2026-12-26) ---- }

const
  GlowSide = 200;
  { the letters' place: everything the light does outside it is seen there }
  GlowPlace: TRect = (Left: 60; Top: 82; Right: 140; Bottom: 118);

type
  { reaches what a lost device does to a canvas }
  TLosingCanvas = class(TD2DBitmapCanvas)
  public
    procedure LoseDevice;
  end;

  TGlowDocument = class(TInterfacedObject, IPrintable)
    function PreparePrint(const APage: TPrintPageInfo): Integer;
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
  end;

procedure TLosingCanvas.LoseDevice;
begin
  RecreateRenderTarget;
end;

function TGlowDocument.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  Result := 1;
end;

procedure TGlowDocument.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
begin
  ACanvas.SetFont('맑은 고딕', 24, True);
  ACanvas.DrawGlowText(Rect(100, 100, 300, 160), '네온', taCenter, clBlack, clRed, 6, 2);
end;

{ the pixels of one frame of ADraw on ASurface }
function FrameOf(ASurface: TD2DBitmapCanvas; AGround: TColor; const ADraw: TProc<TD2DCanvas>): TArray<Cardinal>;
begin
  Chk.IsTrue(ASurface.BeginDraw, 'a frame');
  ASurface.Clear(AGround);
  ASurface.SetFont('맑은 고딕', 24, True);
  ADraw(ASurface);
  ASurface.EndDraw;
  Result := nil;
  SetLength(Result, ASurface.BitmapWidth * ASurface.BitmapHeight);
  Chk.IsTrue(ASurface.CopyPixelsTo(PByte(Result), ASurface.BitmapWidth * 4), 'the pixels');
end;

function GlowFrame(AGround: TColor; const ADraw: TProc<TD2DCanvas>): TArray<Cardinal>;
begin
  var Surface := TD2DBitmapCanvas.Create(GlowSide, GlowSide);
  try
    Result := FrameOf(Surface, AGround, ADraw);
  finally
    Surface.Free;
  end;
end;

function Channel(APixel: Cardinal; AShift: Integer): Integer;
begin
  Result := (APixel shr AShift) and 255;
end;

{ how many pixels of two frames differ by more than ABy in a channel; outside APlace only, when it is given }
function PixelsApart(const AOne, AOther: TArray<Cardinal>; ABy: Integer; const APlace: TRect): Integer;
begin
  Result := 0;
  for var I := 0 to High(AOne) do
  begin
    if APlace.Contains(Point(I mod GlowSide, I div GlowSide)) then
      Continue;
    for var J := 0 to 2 do
      if Abs(Channel(AOne[I], J * 8) - Channel(AOther[I], J * 8)) > ABy then
      begin
        Inc(Result);
        Break;
      end;
  end;
end;

function PlainText(AColor: TColor): TProc<TD2DCanvas>;
begin
  Result := procedure(ACanvas: TD2DCanvas)
    begin
      ACanvas.DrawTextRect(GlowPlace, '네온', taCenter, AColor);
    end;
end;

function GlowText(AColor, AGlowColor: TColor; ABlur, AIntensity: Single): TProc<TD2DCanvas>;
begin
  Result := procedure(ACanvas: TD2DCanvas)
    begin
      ACanvas.DrawGlowText(GlowPlace, '네온', taCenter, AColor, AGlowColor, ABlur, AIntensity);
    end;
end;

procedure TControlsTests.GlowText_LightAroundTheLetters;
begin
  var Plain := GlowFrame(clBlack, PlainText(clWhite));
  var Dark := GlowFrame(clBlack, GlowText(clWhite, clAqua, 10, 0));
  var Lit := GlowFrame(clBlack, GlowText(clWhite, clAqua, 10, 2));

  Chk.AreEqual(0, PixelsApart(Plain, Dark, 0, TRect.Create(0, 0, 0, 0)), 'no intensity: DrawTextRect to the pixel');
  Chk.IsTrue(PixelsApart(Plain, Lit, 8, TRect.Create(0, 0, 0, 0)) > 3000, 'light around the letters');
  Chk.IsTrue(PixelsApart(Plain, Lit, 8, GlowPlace) > 200, 'light beyond the rectangle, not cut at it');

  var Letters := 0;
  var Lights := 0;
  for var I := 0 to High(Lit) do
  begin
    if Plain[I] and $FFFFFF = $FFFFFF then
    begin
      Inc(Letters);
      Chk.AreEqual(Integer($FFFFFF), Integer(Lit[I] and $FFFFFF), 'the letters keep their colour');
    end
    else
    if Plain[I] and $FFFFFF = 0 then
    begin
      { aqua light: no red in it, green and blue alike }
      Chk.AreEqual(0, Channel(Lit[I], 16), 'the colour of the light: red');
      Chk.AreEqual(Channel(Lit[I], 0), Channel(Lit[I], 8), 'the colour of the light: green as blue');
      Inc(Lights, Channel(Lit[I], 0));
    end;
  end;
  Chk.IsTrue(Letters > 100, 'letters were drawn: ' + IntToStr(Letters));

  { it dies away: next to the letters brighter than far from them, and three deviations away there is none }
  Chk.IsTrue(Channel(Lit[100 * GlowSide + 62], 0) > Channel(Lit[100 * GlowSide + 45], 0), 'it fades');
  Chk.AreEqual(0, Channel(Lit[10 * GlowSide + 10], 0), 'and ends');

  var More := 0;
  var Brighter := GlowFrame(clBlack, GlowText(clWhite, clAqua, 10, 3.5));
  for var I := 0 to High(Brighter) do
    if Plain[I] and $FFFFFF = 0 then
      Inc(More, Channel(Brighter[I], 0));
  Chk.IsTrue(More > Lights * 5 div 4, 'a greater intensity is brighter');

  { the short form lights too }
  var Short := GlowFrame(clBlack, procedure(ACanvas: TD2DCanvas)
    begin
      ACanvas.DrawGlowText(GlowPlace, '네온', taCenter, clWhite, clAqua);
    end);
  Chk.IsTrue(PixelsApart(Plain, Short, 8, TRect.Create(0, 0, 0, 0)) > 1000, 'the short form');
end;

procedure TControlsTests.GlowText_OnALightGround;
begin
  var Plain := GlowFrame(clWhite, PlainText(clBlack));
  var Lit := GlowFrame(clWhite, GlowText(clBlack, clRed, 8, 2));
  Chk.IsTrue(PixelsApart(Plain, Lit, 8, GlowPlace) > 100, 'light on white, beyond the rectangle');
  for var I := 0 to High(Lit) do
    if Plain[I] and $FFFFFF = 0 then
      Chk.AreEqual(0, Integer(Lit[I] and $FFFFFF), 'the letters keep their colour')
    else
    if Plain[I] and $FFFFFF = $FFFFFF then
      Chk.AreEqual(255, Channel(Lit[I], 16), 'red light leaves the red of white');
end;

procedure TControlsTests.GlowText_BadValuesLeaveTheText;
begin
  var Plain := GlowFrame(clBlack, PlainText(clWhite));
  for var Blur in [Single(0), Single(-5), Single(NaN), Single(Infinity), Single(NegInfinity)] do
    Chk.AreEqual(0, PixelsApart(Plain, GlowFrame(clBlack, GlowText(clWhite, clAqua, Blur, 2)), 0, TRect.Create(0, 0, 0, 0)),
      'the text alone, blur ' + FloatToStr(Blur));
  for var Intensity in [Single(-1), Single(NaN), Single(Infinity)] do
    Chk.AreEqual(0, PixelsApart(Plain, GlowFrame(clBlack, GlowText(clWhite, clAqua, 8, Intensity)), 0, TRect.Create(0, 0, 0, 0)),
      'the text alone, intensity ' + FloatToStr(Intensity));
  Chk.AreEqual(0, PixelsApart(Plain, GlowFrame(clBlack, GlowText(clWhite, clNone, 8, 2)), 0, TRect.Create(0, 0, 0, 0)), 'no colour, no light');

  { too much is the most there is }
  var Most := GlowFrame(clBlack, GlowText(clWhite, clAqua, 8, GLOW_INTENSITY_MAX));
  Chk.AreEqual(0, PixelsApart(Most, GlowFrame(clBlack, GlowText(clWhite, clAqua, 8, 1E9)), 0, TRect.Create(0, 0, 0, 0)), 'intensity');
  Most := GlowFrame(clBlack, GlowText(clWhite, clAqua, GLOW_BLUR_MAX, 2));
  Chk.AreEqual(0, PixelsApart(Most, GlowFrame(clBlack, GlowText(clWhite, clAqua, 1E30, 2)), 0, TRect.Create(0, 0, 0, 0)), 'blur');

  { nothing to draw, and a frame that still goes out }
  var Empty := GlowFrame(clBlack, procedure(ACanvas: TD2DCanvas)
    begin
      ACanvas.DrawGlowText(GlowPlace, '', taCenter, clWhite, clAqua, 8);
      ACanvas.DrawGlowText(GlowPlace, '   ', taCenter, clWhite, clAqua, 8);
      ACanvas.DrawGlowText(TRect.Create(0, 0, 0, 0), '네온', taCenter, clWhite, clAqua, 8);
      ACanvas.DrawGlowText(Rect(100, 100, 50, 50), '네온', taCenter, clWhite, clAqua, 8);
      ACanvas.PushTransform(TMatrix.Scaling(0, 0));
      ACanvas.DrawGlowText(GlowPlace, '네온', taCenter, clWhite, clAqua, 8);
      ACanvas.PopTransform;
      ACanvas.FillRect(Rect(0, 0, 1, 1), clRed);
    end);
  Chk.AreEqual(255, Channel(Empty[0], 16), 'the frame was drawn');
  Chk.AreEqual(1, PixelsApart(Empty, GlowFrame(clBlack, procedure(ACanvas: TD2DCanvas) begin end), 0, TRect.Create(0, 0, 0, 0)), 'and nothing else in it');
end;

procedure TControlsTests.GlowText_BlursOnceForAllColours;
begin
  var Surface := TD2DBitmapCanvas.Create(GlowSide, GlowSide);
  try
    var Aqua := FrameOf(Surface, clBlack, GlowText(clWhite, clAqua, 8, 2));
    Chk.AreEqual(1, Integer(Surface.BlurBakes), 'blurred');
    var Again := FrameOf(Surface, clBlack, GlowText(clWhite, clAqua, 8, 2));
    Chk.AreEqual(1, Integer(Surface.BlurBakes), 'the next frame: remembered');
    Chk.AreEqual(0, PixelsApart(Aqua, Again, 0, TRect.Create(0, 0, 0, 0)), 'and the same');

    var Red := FrameOf(Surface, clBlack, GlowText(clYellow, clRed, 8, 1.3));
    FrameOf(Surface, clBlack, procedure(ACanvas: TD2DCanvas)
      begin
        var Place := GlowPlace;
        Place.Offset(7, -9);
        ACanvas.DrawGlowText(Place, '네온', taCenter, clWhite, clAqua, 8, 2, 0.5);
      end);
    Chk.AreEqual(1, Integer(Surface.BlurBakes), 'another colour, intensity, opacity and place: still the one');
    Chk.AreEqual(0, PixelsApart(Red, GlowFrame(clBlack, GlowText(clYellow, clRed, 8, 1.3)), 0, TRect.Create(0, 0, 0, 0)), 'in its own colour');

    FrameOf(Surface, clBlack, GlowText(clWhite, clAqua, 9, 2));
    Chk.AreEqual(2, Integer(Surface.BlurBakes), 'another blur');
    FrameOf(Surface, clBlack, procedure(ACanvas: TD2DCanvas)
      begin
        ACanvas.DrawGlowText(GlowPlace, '형광', taCenter, clWhite, clAqua, 8, 2);
        ACanvas.SetFont('맑은 고딕', 20, True);
        ACanvas.DrawGlowText(GlowPlace, '네온', taCenter, clWhite, clAqua, 8, 2);
      end);
    Chk.AreEqual(4, Integer(Surface.BlurBakes), 'another text and another size');
    Chk.AreEqual(4, Surface.BlurCacheCount, 'all remembered');
  finally
    Surface.Free;
  end;
end;

procedure TControlsTests.GlowText_CacheHasALimit;
begin
  var Surface := TD2DBitmapCanvas.Create(GlowSide, GlowSide);
  try
    FrameOf(Surface, clBlack, procedure(ACanvas: TD2DCanvas)
      begin
        for var I := 1 to TBlurCache.MAX_COUNT + 40 do
        begin
          ACanvas.DrawGlowText(GlowPlace, IntToStr(I), taCenter, clWhite, clAqua, 12);
          { used all the time: the last to go }
          ACanvas.DrawGlowText(GlowPlace, 'kept', taCenter, clWhite, clAqua, 12);
        end;
      end);
    Chk.AreEqual(TBlurCache.MAX_COUNT, Surface.BlurCacheCount, 'no more than the limit');
    Chk.AreEqual(TBlurCache.MAX_COUNT + 41, Integer(Surface.BlurBakes), 'what is in use is not blurred again');

    FrameOf(Surface, clBlack, procedure(ACanvas: TD2DCanvas)
      begin
        ACanvas.SetFont('맑은 고딕', 600, True);
        for var I := 1 to 9 do
          ACanvas.DrawGlowText(Rect(0, 0, 4000, 1600), '큰글 ' + IntToStr(I), taCenter, clWhite, clAqua, 2);
      end);
    Chk.IsTrue(Surface.BlurCacheBytes <= TBlurCache.MAX_BYTES, 'no more memory than the limit: ' + IntToStr(Surface.BlurCacheBytes));
    Chk.IsTrue(Surface.BlurCacheBytes > TBlurCache.MAX_BYTES div 2, 'large ones were there: ' + IntToStr(Surface.BlurCacheBytes));
  finally
    Surface.Free;
  end;
end;

procedure TControlsTests.GlowText_FollowsTheScale;
begin
  var Small := GlowFrame(clBlack, GlowText(clBlack, clAqua, 6, 2));
  var Doubled := TD2DBitmapCanvas.Create(GlowSide * 2, GlowSide * 2, 192);
  var Scaled := TD2DBitmapCanvas.Create(GlowSide * 2, GlowSide * 2);
  try
    var ByDpi := FrameOf(Doubled, clBlack, GlowText(clBlack, clAqua, 6, 2));
    var ByMatrix := FrameOf(Scaled, clBlack, procedure(ACanvas: TD2DCanvas)
      begin
        ACanvas.ScaleBy(2, 2);
        ACanvas.DrawGlowText(GlowPlace, '네온', taCenter, clBlack, clAqua, 6, 2);
        ACanvas.PopTransform;
      end);

    { away from the letters, where only light is: the same picture, twice as large }
    var Lit := 0;
    for var I := 0 to High(Small) do
    begin
      var X := I mod GlowSide;
      var Y := I div GlowSide;
      if GlowPlace.Contains(Point(X, Y)) then
        Continue;
      var Light := Channel(Small[I], 0);
      if Light > 8 then
        Inc(Lit);
      var Large := (Y * 2 * GlowSide * 2) + X * 2;
      Chk.IsTrue(Abs(Light - Channel(ByDpi[Large], 0)) <= 12, Format('192 dpi at %d,%d: %d, %d', [X, Y, Light, Channel(ByDpi[Large], 0)]));
      Chk.IsTrue(Abs(Light - Channel(ByMatrix[Large], 0)) <= 12, Format('ScaleBy at %d,%d: %d, %d', [X, Y, Light, Channel(ByMatrix[Large], 0)]));
    end;
    Chk.IsTrue(Lit > 100, 'light was compared: ' + IntToStr(Lit));

    { a zoom that runs does not blur at every step }
    var Before := Scaled.BlurBakes;
    FrameOf(Scaled, clBlack, procedure(ACanvas: TD2DCanvas)
      begin
        for var I := 100 to 200 do
        begin
          ACanvas.ScaleBy(I / 100, I / 100);
          ACanvas.DrawGlowText(GlowPlace, '네온', taCenter, clBlack, clAqua, 6, 2);
          ACanvas.PopTransform;
        end;
      end);
    Chk.IsTrue(Scaled.BlurBakes - Before <= 1, 'zoomed: blurred ' + IntToStr(Scaled.BlurBakes - Before));
  finally
    Scaled.Free;
    Doubled.Free;
  end;
end;

procedure TControlsTests.GlowText_LinesClipAndOpacity;
begin
  { what DrawTextRect leaves out has no light: the end of a trimmed line }
  var Trimmed := GlowFrame(clBlack, procedure(ACanvas: TD2DCanvas)
    begin
      ACanvas.DrawGlowText(Rect(20, 10, 90, 50), '아주 긴 글자는 줄인다', taLeftJustify, clWhite, clAqua, 3, 2);
    end);
  Chk.AreEqual(0, Integer(Trimmed[30 * GlowSide + 110] and $FFFFFF), 'nothing where the text was cut off');
  Chk.IsTrue(Channel(Trimmed[30 * GlowSide + 22], 0) > 0, 'light at its beginning');

  { every line of a wrapped text, and a colour emoji by its shape }
  var Wrapped := GlowFrame(clBlack, procedure(ACanvas: TD2DCanvas)
    begin
      ACanvas.DrawGlowText(Rect(20, 0, 100, 200), '하나 둘 셋', taLeftJustify, clBlack, clAqua, 3, 2, 1, 0, False);
      ACanvas.DrawGlowText(Rect(130, 60, 200, 140), '😀', taCenter, clBlack, clRed, 5, 2);
    end);
  var Upper := 0;
  var Lower := 0;
  var Emoji := 0;
  for var I := 0 to High(Wrapped) do
    if I mod GlowSide < 110 then
    begin
      if I div GlowSide < 80 then
        Inc(Upper, Channel(Wrapped[I], 0))
      else
      if I div GlowSide > 120 then
        Inc(Lower, Channel(Wrapped[I], 0));
    end
    else
    if (Channel(Wrapped[I], 16) > 40) and (Channel(Wrapped[I], 0) = 0) then
      Inc(Emoji);
  Chk.IsTrue((Upper > 1000) and (Lower > 1000), Format('light on both ends of three lines: %d, %d', [Upper, Lower]));
  Chk.IsTrue(Emoji > 50, 'red light around the emoji');

  { a clip of the caller holds the light }
  var Clipped := GlowFrame(clBlack, procedure(ACanvas: TD2DCanvas)
    begin
      ACanvas.PushClip(GlowPlace);
      ACanvas.DrawGlowText(GlowPlace, '네온', taCenter, clWhite, clAqua, 10, 2);
      ACanvas.PopClip;
      { lines are smooth again after the light, as they were before it }
      ACanvas.DrawLine(10.0, 150.0, 190.0, 190.0, argbWhite, 1);
    end);
  var Lined := GlowFrame(clBlack, procedure(ACanvas: TD2DCanvas)
    begin
      ACanvas.DrawLine(10.0, 150.0, 190.0, 190.0, argbWhite, 1);
    end);
  Chk.AreEqual(0, PixelsApart(Clipped, Lined, 0, GlowPlace), 'inside the clip only, and the line as without it');

  { opacity takes the light with the letters }
  var Faint := GlowFrame(clBlack, procedure(ACanvas: TD2DCanvas)
    begin
      ACanvas.DrawGlowText(GlowPlace, '네온', taCenter, clWhite, clAqua, 10, 1, 0.25);
    end);
  var Full := GlowFrame(clBlack, GlowText(clWhite, clAqua, 10, 1));
  var At := 100 * GlowSide + 62;
  Chk.IsTrue(Abs(Channel(Full[At], 0) - Channel(Faint[At], 0) * 4) <= 6,
    Format('a quarter of the light: %d of %d', [Channel(Faint[At], 0), Channel(Full[At], 0)]));
end;

procedure TControlsTests.GlowText_LostDevice;
begin
  var Surface := TLosingCanvas.Create(GlowSide, GlowSide);
  try
    var Before := FrameOf(Surface, clBlack, GlowText(clWhite, clAqua, 8, 2));
    Surface.LoseDevice;
    Chk.AreEqual(0, Surface.BlurCacheCount, 'what the old device held is dropped');
    Chk.AreEqual(0, Integer(Surface.BlurCacheBytes), 'and not counted');
    var After := FrameOf(Surface, clBlack, GlowText(clWhite, clAqua, 8, 2));
    Chk.AreEqual(2, Integer(Surface.BlurBakes), 'blurred again');
    Chk.AreEqual(0, PixelsApart(Before, After, 0, TRect.Create(0, 0, 0, 0)), 'and the same');
  finally
    Surface.Free;
  end;
end;

procedure TControlsTests.GlowText_OnPaperAndInSvg;
begin
  var Svg := TSvgCanvas.Create(GlowSide, GlowSide);
  try
    Svg.BeginDraw;
    Svg.SetFont('맑은 고딕', 24, True);
    Svg.DrawGlowText(GlowPlace, '네온', taCenter, clWhite, clAqua, 8, 2.5);
    Svg.DrawGlowText(GlowPlace, '형광', taCenter, clWhite, clAqua, 0);
    Svg.EndDraw;
    var Document := Svg.AsSvg;
    Chk.AreEqual(1, CountOf(Document, '<feGaussianBlur stdDeviation="8"'), 'a filter for the one with light');
    Chk.AreEqual(2, CountOf(Document, '<feMergeNode in="light"/>'), 'two layers of it, and a half');
    Chk.AreEqual(2, CountOf(Document, '네온'), 'the light and the letters');
    Chk.AreEqual(1, CountOf(Document, '형광'), 'the letters alone');
    Chk.AreEqual(CountOf(Document, '<g'), CountOf(Document, '</g>'), 'groups are closed');
  finally
    Svg.Free;
  end;

  if not TPrintPdf.IsAvailable then
    Exit;
  var Glowing: IPrintable := TGlowDocument.Create;
  var Stream := TMemoryStream.Create;
  try
    var Made := TPrintPdf.SaveToStream(Glowing, Stream, TPrintOptions.Default, TPrintPdfSettings.Default);
    Chk.AreEqual(1, Made.Pages, 'a page');
    Chk.AreEqual(0, Made.PicturePages, 'its letters are letters');
    Chk.AreEqual(1, Integer(Length(Made.Notes)), 'the light is a picture');
  finally
    Stream.Free;
  end;
end;

{ DrawShadow blurs by the same code and remembers in the same place }
procedure TControlsTests.Shadow_SharesTheBlur;
begin
  var Surface := TD2DBitmapCanvas.Create(GlowSide, GlowSide);
  try
    var Shadow: TProc<TD2DCanvas> := procedure(ACanvas: TD2DCanvas)
      begin
        ACanvas.DrawShadow(Rect(50, 50, 150, 150), 0, 8, 0, 0, clBlack, 0.5);
      end;
    FrameOf(Surface, clWhite, Shadow);
    var Pixels := FrameOf(Surface, clWhite, Shadow);
    Chk.AreEqual(1, Integer(Surface.BlurBakes), 'blurred once');
    Chk.IsTrue(Abs(Channel(Pixels[100 * GlowSide + 100], 0) - 128) <= 2, 'its alpha in the middle');
    Chk.IsTrue(Abs(Channel(Pixels[100 * GlowSide + 50], 0) - 191) <= 5, 'half of it at the edge');
    Chk.AreEqual(255, Channel(Pixels[100 * GlowSide + 20], 0), 'none past three deviations');

    FrameOf(Surface, clWhite, GlowText(clBlack, clRed, 8, 1));
    FrameOf(Surface, clWhite, Shadow);
    Chk.AreEqual(2, Integer(Surface.BlurBakes), 'a light beside it does not take its place');
  finally
    Surface.Free;
  end;
end;

procedure TControlsTests.Svg_FitTextLength;
begin
  var Svg := TSvgCanvas.Create(400, 100);
  try
    Svg.BeginDraw;
    Svg.SetFont('맑은 고딕', 12);
    Svg.DrawText('as it is', 0, 0, ToArgb(clBlack), taLeftJustify, 0);
    Svg.FitTextLength := True;
    Svg.DrawText('환자 이름', 0, 30, ToArgb(clBlack), taLeftJustify, 0);
    Svg.DrawText('', 0, 60, ToArgb(clBlack), taLeftJustify, 0);
    var Wide := Svg.MeasureText('환자 이름').Width;
    Svg.EndDraw;
    var Document := Svg.AsSvg;
    Chk.AreEqual(1, CountOf(Document, ' textLength="'), 'only the text that asked for it');
    var At := Pos(' textLength="', Document) + Length(' textLength="');
    var Written := StrToFloat(Copy(Document, At, Pos('"', Document, At) - At), TFormatSettings.Invariant);
    Chk.IsTrue((Wide > 0) and (Abs(Written - Wide) < 0.05), Format('%g is the measured %g', [Written, Wide]));
  finally
    Svg.Free;
  end;
end;

procedure TControlsTests.Suggest_AtAPoint;
begin
  var Host := TForm.CreateNew(nil);
  try
    Host.SetBounds(100, 100, 300, 200);
    Host.HandleNeeded;
    var List := TSuggestView.Create(Host);
    Chk.AreEqual(-1, List.PickedIndex, 'nothing picked yet');
    List.SetItems(['one', 'same', 'same']);
    Chk.AreEqual('', List.SelectedText, 'nothing selected, as before');
    List.SelectFirst := True;
    List.SetItems(['one', 'same', 'same']);
    Chk.AreEqual('one', List.SelectedText, 'the first one');

    List.ShowAt(Host, Point(220, 240), 260);
    Chk.IsTrue(List.Visible and (List.Left = 220) and (List.Top >= 240) and (List.Width = 260), 'where it was told');
    var Key: Word := VK_DOWN;
    List.HandleKey(Key);
    Key := VK_DOWN;
    List.HandleKey(Key);
    Key := VK_RETURN;
    Chk.IsTrue(List.HandleKey(Key), 'taken');
    Chk.AreEqual(2, List.PickedIndex, 'which of the two');
    Chk.IsFalse(List.Visible, 'and gone');

    List.SetItems([]);
    List.ShowAt(Host, Point(220, 240), 260);
    Chk.IsFalse(List.Visible, 'nothing to show');
  finally
    Host.Free;
  end;
end;

type
  TQuietLabel = class(TLabel)
  private
    procedure CMTextChanged(var Message: TMessage); message CM_TEXTCHANGED;
  public
    Seen: string;
  end;

  TQuietLinkLabel = class(TLinkLabel)
  private
    procedure CMTextChanged(var Message: TMessage); message CM_TEXTCHANGED;
  public
    Seen: string;
  end;

  { takes a CM_ message for itself: the control does not hear of it }
  TTextSwallower = class
  public
    Swallowed: Cardinal;
    Taken: Integer;
    Rest: TWndMethod;
    procedure Take(var Message: TMessage);
  end;

procedure TQuietLabel.CMTextChanged(var Message: TMessage);
begin
  Seen := GetLabelText;
end;

procedure TQuietLinkLabel.CMTextChanged(var Message: TMessage);
begin
  Seen := UIAName;
end;

procedure TTextSwallower.Take(var Message: TMessage);
begin
  if Message.Msg = Swallowed then
    Inc(Taken)
  else
    Rest(Message);
end;

procedure TControlsTests.Caption_KnownWithoutTheMessage;
const
  Classes: array[0..10] of TControlClass = (TButton, TSpeedButton, TIconButton, TCheckBox, TRadioButton, TGroupBox,
    TDivider, TChip, TKnob, TInfoBar, TLabel);
begin
  var Host := TForm.CreateNew(nil);
  try
    var Loud := TLabel.Create(Host);
    Loud.Parent := Host;
    var Quiet := TQuietLabel.Create(Host);
    Quiet.Parent := Host;
    for var Text in ['One', 'Two and a good deal longer'] do
    begin
      Loud.Caption := Text;
      Quiet.Caption := Text;
      Chk.AreEqual(Text, Quiet.Seen, 'in the message');
      Chk.AreEqual(Text, Quiet.GetLabelText, 'after it');
    end;
    { the next time it is measured }
    Loud.Font.Size := 20;
    Quiet.Font.Size := 20;
    Chk.AreEqual(Loud.Width, Quiet.Width, 'measured with its text');

    var Link := TQuietLinkLabel.Create(Host);
    Link.Parent := Host;
    Link.Caption := 'One';
    Link.Caption := 'Two';
    Chk.AreEqual('Two', Link.Seen, 'a label with a window');

    for var ControlClass in Classes do
    begin
      var Control := ControlClass.Create(Host);
      Control.Parent := Host;
      var Swallower := autofree TTextSwallower.Create;
      Swallower.Swallowed := CM_TEXTCHANGED;
      Swallower.Rest := Control.WindowProc;
      Control.WindowProc := Swallower.Take;
      try
        SetStrProp(Control, if IsPublishedProp(Control, 'Caption') then 'Caption' else 'Text', 'Shown text');
      finally
        Control.WindowProc := Swallower.Rest;
      end;
      Chk.AreEqual(1, Swallower.Taken, Control.ClassName + ' was not told');
      var Accessible: IAccessibleControl;
      Chk.IsTrue(Supports(Control, IAccessibleControl, Accessible), Control.ClassName);
      Chk.IsTrue((Accessible.UIAName = 'Shown text') or (Accessible.UIAValue = 'Shown text'),
        Control.ClassName + ': ' + Accessible.UIAName);
    end;
  finally
    Host.Free;
  end;
end;

procedure TControlsTests.Metrics_KnownWithoutTheMessage;
begin
  var Host := TForm.CreateNew(nil);
  try
    var Heights: array[Boolean] of Integer;
    var Widths: array[Boolean] of Integer;
    for var Quiet := False to True do
    begin
      var Swallower := autofree TTextSwallower.Create;

      var Box := TGroupBox.Create(Host);
      Box.Parent := Host;
      Swallower.Rest := Box.WindowProc;
      Swallower.Swallowed := CM_FONTCHANGED;
      if Quiet then
        Box.WindowProc := Swallower.Take;
      Box.Font.Size := 30;
      Heights[Quiet] := Box.CaptionHeight;
      Box.WindowProc := Swallower.Rest;
      Chk.IsTrue(Quiet = (Swallower.Taken > 0), 'the message of the font');

      var Pages := TPageControl.Create(Host);
      Pages.Parent := Host;
      var Sheet := Pages.AddTab('A');
      Pages.GetTabWidth(0);
      Swallower.Rest := Sheet.WindowProc;
      Swallower.Swallowed := CM_TEXTCHANGED;
      if Quiet then
        Sheet.WindowProc := Swallower.Take;
      Sheet.Caption := 'A much longer caption than the least width of a tab';
      Widths[Quiet] := Pages.GetTabWidth(0);
      Sheet.WindowProc := Swallower.Rest;
    end;
    Chk.AreEqual(Heights[False], Heights[True], 'the band of a group box');
    Chk.AreEqual(Widths[False], Widths[True], 'the width of a tab');

    { the color set in code is the label's text color }
    var Shown := TLabel.Create(Host);
    Shown.Parent := Host;
    Shown.TextColor := clGreen;
    var Taker := autofree TTextSwallower.Create;
    Taker.Rest := Shown.WindowProc;
    Taker.Swallowed := CM_FONTCHANGED;
    Shown.WindowProc := Taker.Take;
    Shown.Font.Color := clRed;
    Shown.WindowProc := Taker.Rest;
    Chk.IsTrue(Shown.TextColor = clNone, 'the later color holds');
  finally
    Host.Free;
  end;
end;

initialization
  RegisterTest(TControlsTests);
end.
