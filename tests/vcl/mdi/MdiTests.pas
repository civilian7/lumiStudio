/// <summary>MDI: child forms inside the main form's client area, as Delphi's (2026-12-25).</summary>
unit MdiTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  Vcl.Base.Controls,
  Vcl.Base.Forms,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Mdi,
  Vcl.Bar,
  Vcl.Panel,
  Vcl.Edit;
{$ENDREGION}

type
  { a child that is one from its constructor on: shown as soon as it is made (Delphi's) }
  TAutoChild = class(TForm)
  protected
    procedure InitializeNewForm; override;
  end;

  TMdiTests = class(TTestCase)
  private
    FMain: TForm;
    FTopEdit: TEdit;
    FActivated: string;
    FCloseAction: TCloseAction;
    FCanClose: Boolean;
    FCloseAsked: Integer;
    function  Client: TMdiClient;
    function  NewChild(const ACaption: string; AWidth: Integer = 300; AHeight: Integer = 200): TForm;
    function  AddEdit(AForm: TForm; ATop: Integer): TEdit;
    function  Shown(AItem: TMenuItem): Integer;
    function  Focused: Vcl.Base.Controls.TControl;
    function  ClientOrigin: TPoint;
    procedure Mouse(AMessage: Cardinal; AX, AY: Integer);
    procedure KeyWithCtrl(AKey: Word; AShift: Boolean = False);
    procedure Pump;
    procedure ChildActivate(ASender: TObject);
    procedure ChildDeactivate(ASender: TObject);
    procedure ChildClose(ASender: TObject; var Action: TCloseAction);
    procedure ChildCloseQuery(ASender: TObject; var CanClose: Boolean);
    procedure CheckFrame(AForm: TForm; ALeft, ATop, AWidth, AHeight: Integer; const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { the ground MDI stands on: a form given a parent is drawn and fed by that parent's window, with none of its own }
    procedure ParentedForm_HasNoWindowOfItsOwn;
    procedure Child_LivesInsideTheMainForm;
    procedure Child_IsShownWhenCreated;
    procedure Child_WithoutMdiMain_IsAWindowOfItsOwn;
    procedure NewChildren_StepDownAndRight;
    procedure Children_AreInActivationOrder;
    procedure NextAndPrevious_GoRound;
    procedure Activation_TellsTheForms;
    procedure Cascade_PlacesAsWindowsDoes;
    procedure Tile_Horizontal_StacksAndVertical_SitsSideBySide;
    procedure Tile_FiveChildren_LastColumnTakesTheRest;
    procedure Maximize_FillsTheAreaAndRestoreComesBack;
    procedure Maximized_FollowsTheActiveChild;
    procedure Minimize_GoesToTheBottomRow;
    procedure FormBounds_MoveTheFrame;
    procedure Close_MinimizesByDefault;
    procedure Close_FreesWithCaFree;
    procedure Close_RefusedByCloseQuery;
    procedure Close_HidesWithCaHideAndShowBringsBack;
    procedure MainCloseQuery_AsksTheChildren;
    procedure Focus_IsRememberedPerChild;
    procedure Tab_StaysInsideTheActiveChild;
    procedure WindowMenu_ListsTheChildren;
    procedure WindowMenuName_FindsTheItem;
    procedure Keys_CtrlF6AndCtrlF4;
    procedure Scroll_CoversChildrenOutsideTheArea;
    procedure Mouse_PressActivatesAndCaptionDragMoves;
    procedure Mouse_BorderDragResizes;
    procedure Destroy_ActivatesTheNextChild;
    { ---- what Delphi's VCL adds over Windows' MDI (by its documents) ---- }
    procedure FormStyle_SetAtRunTime_ShowsAtOnceAndBackMakesAWindow;
    procedure CtrlF4_WhileMaximized_ClosesOneAndTheNextIsMaximized;
    procedure BorderIcons_DecideTheButtonsAndTheCommands;
    procedure Maximized_AChildThatCannotBeMaximizedEndsIt;
    procedure ChildMenu_MergesIntoTheMainMenuByGroupIndex;
    procedure ChildMenu_LeavesWhenTheChildIsFreed;
    { ---- where Delphi is weak: better without changing what unchanged code gets ---- }
    procedure Better_DesignedSizeAndPlaceFromTheStart;
    procedure Better_StartPositionOfTheFormFile;
    procedure Better_PositionIsWithinTheArea;
    procedure Better_AutoShowOff_WaitsForShow;
    procedure Better_HideAndShow;
    procedure Better_ConstraintsHold;
    procedure Better_KeepMaximized_NewChildOpensMaximized;
    procedure Better_IconsFollowTheAreaAndOffIsWindows;
  end;

implementation

const
  { the main form's top panel: the MDI area is what is left under it }
  TopPanelHeight = 40;
  Step = MDI_CAPTION_HEIGHT + MDI_BORDER - 1;
  ChromeWidth = 2 * MDI_BORDER;
  ChromeHeight = 2 * MDI_BORDER + MDI_CAPTION_HEIGHT;

function CountChildWindow(AWindow: HWND; AParam: LPARAM): BOOL; stdcall;
begin
  Inc(PInteger(AParam)^);
  Result := True;
end;

{ TAutoChild }

procedure TAutoChild.InitializeNewForm;
begin
  inherited;
  FormStyle := fsMDIChild;
end;

{ TMdiTests }

procedure TMdiTests.SetUp;
begin
  Vcl.Base.Forms.Application.Unattended := True;
  FActivated := '';
  FCloseAction := caFree;
  FCanClose := True;
  FCloseAsked := 0;

  FMain := TForm.CreateNew(nil);
  FMain.Caption := 'MDI test';
  FMain.FormStyle := fsMDIForm;
  FMain.SetBounds(0, 0, 800, 600 + TopPanelHeight);

  var TopPanel := TPanel.Create(FMain);
  TopPanel.Parent := FMain;
  TopPanel.Align := alTop;
  TopPanel.Height := TopPanelHeight;
  FTopEdit := TEdit.Create(FMain);
  FTopEdit.Parent := TopPanel;
  FTopEdit.SetBounds(8, 8, 120, 24);

  Vcl.Base.Forms.Application.SetMainForm(FMain);
  FMain.Show;
  Pump;
end;

procedure TMdiTests.TearDown;
begin
  Vcl.Base.Forms.Application.SetMainForm(nil);
  FreeAndNil(FMain);
  Pump;
end;

procedure TMdiTests.Pump;
begin
  Vcl.Base.Forms.Application.ProcessMessages;
  CheckSynchronize;
  Vcl.Base.Forms.Application.ProcessMessages;
end;

function TMdiTests.Client: TMdiClient;
begin
  Result := FMain.MdiClient;
end;

function TMdiTests.NewChild(const ACaption: string; AWidth, AHeight: Integer): TForm;
begin
  Result := TForm.CreateNew(FMain);
  Result.Caption := ACaption;
  Result.Width := AWidth;
  Result.Height := AHeight;
  Result.OnActivate := ChildActivate;
  Result.OnDeactivate := ChildDeactivate;
  { shown at once, as Delphi's: where Windows puts a new child, at the size it was given }
  Result.FormStyle := fsMDIChild;
end;

function TMdiTests.Shown(AItem: TMenuItem): Integer;
begin
  { the list under the window menu is made once and shown as needed }
  Result := 0;
  for var Item in AItem.Items do
    if Item.Visible then
      Inc(Result);
end;

function TMdiTests.AddEdit(AForm: TForm; ATop: Integer): TEdit;
begin
  Result := TEdit.Create(AForm);
  Result.Parent := AForm;
  Result.SetBounds(10, ATop, 120, 24);
end;

function TMdiTests.Focused: Vcl.Base.Controls.TControl;
begin
  Result := FMain.FocusedControl;
end;

function TMdiTests.ClientOrigin: TPoint;
begin
  { the MDI area's place in the main window }
  Result := Point(0, 0);
  var Around: Vcl.Base.Controls.TControl := Client;
  while Assigned(Around) and (Around <> Vcl.Base.Controls.TControl(FMain)) do
  begin
    Inc(Result.X, Round(Around.Left));
    Inc(Result.Y, Round(Around.Top));
    Around := Around.Parent;
  end;
end;

procedure TMdiTests.Mouse(AMessage: Cardinal; AX, AY: Integer);
begin
  { a message to the window, not real input: the point is in the MDI area's coordinates, in DIPs }
  var Window := Vcl.Base.Controls.TWinControl(FMain).Handle;
  var Scale := GetDpiForWindow(Window) / 96;
  var Origin := ClientOrigin;
  var Buttons: WPARAM := 0;
  if AMessage <> WM_LBUTTONUP then
    Buttons := MK_LBUTTON;
  if AMessage = WM_MOUSEMOVE then
    Buttons := MK_LBUTTON;
  SendMessageW(Window, AMessage, Buttons,
    MakeLParam(Word(Round((Origin.X + AX) * Scale)), Word(Round((Origin.Y + AY) * Scale))));
end;

procedure TMdiTests.KeyWithCtrl(AKey: Word; AShift: Boolean);
var
  Before, Pressed: TKeyboardState;
begin
  { this thread's key table only (what GetKeyState reads): no real input }
  GetKeyboardState(Before);
  Pressed := Before;
  Pressed[VK_CONTROL] := $80;
  Pressed[VK_MENU] := 0;
  Pressed[VK_SHIFT] := if AShift then $80 else 0;
  SetKeyboardState(Pressed);
  try
    SendMessageW(Vcl.Base.Controls.TWinControl(FMain).Handle, WM_KEYDOWN, AKey, 0);
  finally
    SetKeyboardState(Before);
  end;
end;

procedure TMdiTests.ChildActivate(ASender: TObject);
begin
  FActivated := FActivated + '+' + TForm(ASender).Caption;
end;

procedure TMdiTests.ChildDeactivate(ASender: TObject);
begin
  FActivated := FActivated + '-' + TForm(ASender).Caption;
end;

procedure TMdiTests.ChildClose(ASender: TObject; var Action: TCloseAction);
begin
  Action := FCloseAction;
end;

procedure TMdiTests.ChildCloseQuery(ASender: TObject; var CanClose: Boolean);
begin
  Inc(FCloseAsked);
  CanClose := FCanClose;
end;

procedure TMdiTests.CheckFrame(AForm: TForm; ALeft, ATop, AWidth, AHeight: Integer; const AWhat: string);
begin
  var Frame := AForm.MdiFrame;
  AssertNotNull(AWhat + ': in a frame', Frame);
  AssertEquals(AWhat + ': left', ALeft, Frame.Left);
  AssertEquals(AWhat + ': top', ATop, Frame.Top);
  AssertEquals(AWhat + ': width', AWidth, Frame.Width);
  AssertEquals(AWhat + ': height', AHeight, Frame.Height);
end;

procedure TMdiTests.ParentedForm_HasNoWindowOfItsOwn;
begin
  var Host := TForm.CreateNew(nil);
  var Inner := TForm.CreateNew(nil);
  try
    Host.SetBounds(0, 0, 600, 400);
    Host.Show;
    var Panel := TPanel.Create(Host);
    Panel.Parent := Host;
    Panel.SetBounds(20, 20, 400, 300);
    var Edit := TEdit.Create(Inner);
    Edit.Parent := Inner;
    Edit.SetBounds(10, 10, 120, 24);
    Inner.Parent := Panel;
    Inner.SetBounds(30, 30, 200, 120);
    Inner.Visible := True;
    Pump;
    AssertFalse('the inner form owns no window', Vcl.Base.Controls.TWinControl(Inner).OwnsWindow);
    AssertTrue('it is drawn by the host', Inner.WindowControl = Vcl.Base.Controls.TWinControl(Host));
    var Windows := 0;
    EnumChildWindows(Vcl.Base.Controls.TWinControl(Host).Handle, @CountChildWindow, LPARAM(@Windows));
    AssertEquals('no child windows under the host', 0, Windows);
    Edit.SetFocus;
    AssertTrue('the focus is kept by the host window', Host.FocusedControl = Vcl.Base.Controls.TControl(Edit));
  finally
    Inner.Free;
    Host.Free;
  end;
end;

procedure TMdiTests.Child_LivesInsideTheMainForm;
begin
  AssertNotNull('the main form has its MDI area once shown', Client);
  AssertEquals('the area is what the top panel leaves: width', 800, Client.Width);
  AssertEquals('the area is what the top panel leaves: height', 600, Client.Height);
  AssertEquals('no children yet', 0, FMain.MDIChildCount);
  AssertNull('no active child yet', FMain.ActiveMDIChild);

  var Child := NewChild('A');
  Pump;
  AssertEquals('one child', 1, FMain.MDIChildCount);
  AssertTrue('it is the active one', FMain.ActiveMDIChild = Child);
  AssertTrue('MDIChildren[0]', FMain.MDIChildren[0] = Child);
  AssertTrue('Active', Child.Active);
  AssertNotNull('in a frame', Child.MdiFrame);
  AssertTrue('the frame holds the form', Child.Parent = Vcl.Base.Controls.TControl(Child.MdiFrame));
  AssertFalse('no window of its own', Vcl.Base.Controls.TWinControl(Child).OwnsWindow);
  AssertEquals('the form keeps its size inside the frame: width', 300, Child.Width);
  AssertEquals('the form keeps its size inside the frame: height', 200, Child.Height);
  AssertEquals('the frame adds the border', 300 + ChromeWidth, Child.MdiFrame.Width);
  AssertEquals('the frame adds the border and the caption', 200 + ChromeHeight, Child.MdiFrame.Height);

  var Windows := 0;
  EnumChildWindows(Vcl.Base.Controls.TWinControl(FMain).Handle, @CountChildWindow, LPARAM(@Windows));
  AssertEquals('no child windows under the main form', 0, Windows);
end;

procedure TMdiTests.Child_IsShownWhenCreated;
begin
  var Child := TAutoChild.CreateNew(FMain);
  AssertEquals('shown without Show', 1, FMain.MDIChildCount);
  AssertTrue('and active', FMain.ActiveMDIChild = Child);
end;

procedure TMdiTests.Child_WithoutMdiMain_IsAWindowOfItsOwn;
begin
  Vcl.Base.Forms.Application.SetMainForm(nil);
  var Lone := TForm.CreateNew(nil);
  try
    Lone.FormStyle := fsMDIChild;
    Lone.Show;
    AssertNull('no frame', Lone.MdiFrame);
    AssertTrue('a window of its own', Vcl.Base.Controls.TWinControl(Lone).Handle <> 0);
  finally
    Lone.Free;
  end;
end;

procedure TMdiTests.NewChildren_StepDownAndRight;
begin
  var First := NewChild('A');
  var Second := NewChild('B');
  var Third := NewChild('C');
  CheckFrame(First, 0, 0, 300 + ChromeWidth, 200 + ChromeHeight, 'first');
  CheckFrame(Second, Step, Step, 300 + ChromeWidth, 200 + ChromeHeight, 'second');
  CheckFrame(Third, 2 * Step, 2 * Step, 300 + ChromeWidth, 200 + ChromeHeight, 'third');
  AssertEquals('the form''s Left is the frame''s', Step, Second.Left);
  AssertEquals('the form''s Top is the frame''s', Step, Second.Top);

  { a designed place is kept }
  var Placed := TForm.CreateNew(FMain);
  Placed.Position := poDesigned;
  Placed.Left := 111;
  Placed.Top := 77;
  Placed.FormStyle := fsMDIChild;
  AssertEquals('poDesigned: left', 111, Placed.MdiFrame.Left);
  AssertEquals('poDesigned: top', 77, Placed.MdiFrame.Top);
end;

procedure TMdiTests.Children_AreInActivationOrder;
begin
  var First := NewChild('A');
  var Second := NewChild('B');
  var Third := NewChild('C');
  AssertEquals(3, FMain.MDIChildCount);
  AssertTrue('the newest is active', FMain.ActiveMDIChild = Third);
  AssertTrue('[0]', FMain.MDIChildren[0] = Third);
  AssertTrue('[1]', FMain.MDIChildren[1] = Second);
  AssertTrue('[2]', FMain.MDIChildren[2] = First);

  First.Show;
  AssertTrue('Show brings a child to the front', FMain.ActiveMDIChild = First);
  AssertTrue('[0] after Show', FMain.MDIChildren[0] = First);
  AssertTrue('[1] after Show', FMain.MDIChildren[1] = Third);
  { the frame of the active child is drawn last: on top }
  AssertTrue('on top', Client.Children[0].Form = First);
end;

procedure TMdiTests.NextAndPrevious_GoRound;
begin
  var First := NewChild('A');
  var Second := NewChild('B');
  var Third := NewChild('C');

  { the order they overlap in: C B A. Next brings up the one under the active one and sends the active one under
    all (the same steps against Windows' own are in MdiParityTests) }
  FMain.Next;
  AssertTrue('Next: the one behind', FMain.ActiveMDIChild = Second);
  AssertTrue('Next: the old one goes under all', Client.Stacked[2].Form = Third);
  FMain.Next;
  AssertTrue('Next again', FMain.ActiveMDIChild = First);
  FMain.Next;
  AssertTrue('Next comes round', FMain.ActiveMDIChild = Third);

  FMain.Previous;
  AssertTrue('Previous: the one at the back', FMain.ActiveMDIChild = First);
  FMain.Previous;
  AssertTrue('Previous again', FMain.ActiveMDIChild = Second);
  FMain.Previous;
  AssertTrue('Previous comes round', FMain.ActiveMDIChild = Third);
end;

procedure TMdiTests.Activation_TellsTheForms;
begin
  var First := NewChild('A');
  NewChild('B');
  AssertEquals('+A-A+B', FActivated);
  FActivated := '';
  First.Show;
  AssertEquals('-B+A', FActivated);
  FActivated := '';
  First.Show;
  AssertEquals('the active one again: nothing', '', FActivated);
end;

procedure TMdiTests.Cascade_PlacesAsWindowsDoes;
begin
  var First := NewChild('A');
  var Second := NewChild('B');
  var Third := NewChild('C');
  FMain.Cascade;

  { steps = height / (3 x step); every window is the area less the steps }
  var Steps := 600 div (3 * Step);
  var Width := 800 - Steps * Step;
  var Height := 600 - Steps * Step;
  CheckFrame(First, 0, 0, Width, Height, 'the one at the back');
  CheckFrame(Second, Step, Step, Width, Height, 'the middle one');
  CheckFrame(Third, 2 * Step, 2 * Step, Width, Height, 'the active one');
  AssertTrue('the active child stays active', FMain.ActiveMDIChild = Third);
  AssertEquals('the form inside: width', Width - ChromeWidth, Third.Width);
  AssertEquals('the form inside: height', Height - ChromeHeight, Third.Height);
end;

procedure TMdiTests.Tile_Horizontal_StacksAndVertical_SitsSideBySide;
begin
  var First := NewChild('A');
  var Second := NewChild('B');

  AssertTrue('Delphi''s default', FMain.TileMode = tbHorizontal);
  FMain.Tile;
  CheckFrame(Second, 0, 0, 800, 300, 'horizontal: the active one on top');
  CheckFrame(First, 0, 300, 800, 300, 'horizontal: the other under it');

  FMain.TileMode := tbVertical;
  FMain.Tile;
  CheckFrame(Second, 0, 0, 400, 600, 'vertical: the active one at the left');
  CheckFrame(First, 400, 0, 400, 600, 'vertical: the other beside it');

  var Third := NewChild('C');
  var Fourth := NewChild('D');
  FMain.Tile;
  CheckFrame(Fourth, 0, 0, 400, 300, 'four: 1');
  CheckFrame(Third, 0, 300, 400, 300, 'four: 2');
  CheckFrame(Second, 400, 0, 400, 300, 'four: 3');
  CheckFrame(First, 400, 300, 400, 300, 'four: 4');
end;

procedure TMdiTests.Tile_FiveChildren_LastColumnTakesTheRest;
begin
  var Forms: array[0..4] of TForm;
  for var I := 0 to 4 do
    Forms[I] := NewChild(Chr(Ord('A') + I));
  FMain.TileMode := tbVertical;
  FMain.Tile;
  { rows = 2, columns = 2; the last column holds the three that are left }
  CheckFrame(Forms[4], 0, 0, 400, 300, 'five: 1');
  CheckFrame(Forms[3], 0, 300, 400, 300, 'five: 2');
  CheckFrame(Forms[2], 400, 0, 400, 200, 'five: 3');
  CheckFrame(Forms[1], 400, 200, 400, 200, 'five: 4');
  CheckFrame(Forms[0], 400, 400, 400, 200, 'five: 5');
end;

procedure TMdiTests.Maximize_FillsTheAreaAndRestoreComesBack;
begin
  var Child := NewChild('A');
  Child.Left := 50;
  Child.Top := 40;
  Child.WindowState := wsMaximized;
  AssertTrue('state', Child.WindowState = wsMaximized);
  CheckFrame(Child, 0, 0, 800, 600, 'maximized');
  AssertEquals('the form fills what is under the caption: width', 800, Child.Width);
  AssertEquals('the form fills what is under the caption: height', 600 - MDI_CAPTION_HEIGHT, Child.Height);

  Child.WindowState := wsNormal;
  AssertTrue('state back', Child.WindowState = wsNormal);
  CheckFrame(Child, 50, 40, 300 + ChromeWidth, 200 + ChromeHeight, 'restored');
  AssertEquals('the form''s size is back', 300, Child.Width);
end;

procedure TMdiTests.Maximized_FollowsTheActiveChild;
begin
  var First := NewChild('A');
  var Second := NewChild('B');
  Second.WindowState := wsMaximized;

  { Windows: a new child ends the maximized state }
  var Third := NewChild('C');
  AssertTrue('the new child has its own size', Third.WindowState = wsNormal);
  AssertTrue('the one before is restored', Second.WindowState = wsNormal);

  Third.WindowState := wsMaximized;
  First.Show;
  AssertTrue('the activated child is maximized', First.WindowState = wsMaximized);
  AssertTrue('the one left is restored', Third.WindowState = wsNormal);

  First.WindowState := wsNormal;
  Second.Show;
  AssertTrue('nothing maximized: nothing follows', Second.WindowState = wsNormal);
end;

procedure TMdiTests.Minimize_GoesToTheBottomRow;
begin
  var First := NewChild('A');
  var Second := NewChild('B');
  var IconHeight := MDI_CAPTION_HEIGHT;

  Second.WindowState := wsMinimized;
  AssertTrue('state', Second.WindowState = wsMinimized);
  CheckFrame(Second, 0, 600 - IconHeight, MDI_ICON_WIDTH, IconHeight, 'the first icon');
  AssertTrue('the next child that is not minimized becomes active', FMain.ActiveMDIChild = First);
  AssertEquals('still a child', 2, FMain.MDIChildCount);

  First.WindowState := wsMinimized;
  CheckFrame(First, MDI_ICON_WIDTH, 600 - IconHeight, MDI_ICON_WIDTH, IconHeight, 'the second icon beside it');

  { icons moved about are put back in a row }
  First.MdiFrame.SetBounds(300, 100, MDI_ICON_WIDTH, IconHeight);
  FMain.ArrangeIcons;
  CheckFrame(First, 0, 600 - IconHeight, MDI_ICON_WIDTH, IconHeight, 'arranged: the first made');
  CheckFrame(Second, MDI_ICON_WIDTH, 600 - IconHeight, MDI_ICON_WIDTH, IconHeight, 'arranged: the second made');

  Second.WindowState := wsNormal;
  AssertTrue('restored and active', FMain.ActiveMDIChild = Second);
  CheckFrame(Second, Step, Step, 300 + ChromeWidth, 200 + ChromeHeight, 'back where it was');

  { tiling leaves the row of icons free }
  FMain.Tile;
  CheckFrame(Second, 0, 0, 800, 600 - IconHeight, 'tiled above the icons');
end;

procedure TMdiTests.FormBounds_MoveTheFrame;
begin
  var Child := NewChild('A');
  Child.Left := 120;
  Child.Top := 90;
  CheckFrame(Child, 120, 90, 300 + ChromeWidth, 200 + ChromeHeight, 'Left and Top');
  Child.Width := 420;
  Child.Height := 260;
  CheckFrame(Child, 120, 90, 420 + ChromeWidth, 260 + ChromeHeight, 'Width and Height');
  AssertEquals('the form''s own width', 420, Child.Width);
  Child.SetBounds(10, 20, 200, 100);
  CheckFrame(Child, 10, 20, 200 + ChromeWidth, 100 + ChromeHeight, 'SetBounds');
end;

procedure TMdiTests.Close_MinimizesByDefault;
begin
  var Child := NewChild('A');
  Child.Close;
  AssertTrue('Delphi: an MDI child is minimized by Close unless OnClose says otherwise', Child.WindowState = wsMinimized);
  AssertEquals(1, FMain.MDIChildCount);

  var Plain := NewChild('B');
  Plain.BorderIcons := [biSystemMenu];
  Plain.Close;
  AssertTrue('without a minimize button: nothing', Plain.WindowState = wsNormal);
  AssertEquals(2, FMain.MDIChildCount);
end;

procedure TMdiTests.Close_FreesWithCaFree;
begin
  var First := NewChild('A');
  var Second := NewChild('B');
  Second.OnClose := ChildClose;
  FCloseAction := caFree;
  Second.Close;
  Pump;
  AssertEquals('gone', 1, FMain.MDIChildCount);
  AssertTrue('the one left is active', FMain.ActiveMDIChild = First);
  AssertEquals('its frame went with it', 1, Client.ChildCount);
end;

procedure TMdiTests.Close_RefusedByCloseQuery;
begin
  var Child := NewChild('A');
  Child.OnClose := ChildClose;
  Child.OnCloseQuery := ChildCloseQuery;
  FCanClose := False;
  Child.Close;
  Pump;
  AssertEquals('asked', 1, FCloseAsked);
  AssertEquals('still there', 1, FMain.MDIChildCount);
  AssertTrue('as it was', Child.WindowState = wsNormal);

  FCanClose := True;
  Child.Close;
  Pump;
  AssertEquals('closed once allowed', 0, FMain.MDIChildCount);
end;

procedure TMdiTests.Close_HidesWithCaHideAndShowBringsBack;
begin
  var First := NewChild('A');
  var Second := NewChild('B');
  Second.OnClose := ChildClose;
  FCloseAction := caHide;
  Second.Close;
  AssertEquals('hidden: not counted', 1, FMain.MDIChildCount);
  AssertTrue('the other is active', FMain.ActiveMDIChild = First);
  AssertFalse('its frame is hidden', Second.MdiFrame.Visible);

  Second.Show;
  AssertEquals('back', 2, FMain.MDIChildCount);
  AssertTrue('and active', FMain.ActiveMDIChild = Second);

  FCloseAction := caNone;
  Second.Close;
  AssertEquals('caNone: nothing', 2, FMain.MDIChildCount);
  AssertTrue('caNone: as it was', Second.WindowState = wsNormal);
end;

procedure TMdiTests.MainCloseQuery_AsksTheChildren;
begin
  var Child := NewChild('A');
  Child.OnCloseQuery := ChildCloseQuery;
  FCanClose := False;
  AssertFalse('a child that refuses keeps the main form open', FMain.CloseQuery);
  AssertEquals(1, FCloseAsked);
  FCanClose := True;
  AssertTrue('all agree', FMain.CloseQuery);
end;

procedure TMdiTests.Focus_IsRememberedPerChild;
begin
  var First := NewChild('A');
  AddEdit(First, 10);
  var FirstSecondEdit := AddEdit(First, 40);
  var Second := NewChild('B');
  var SecondEdit := AddEdit(Second, 10);

  First.Show;
  FirstSecondEdit.SetFocus;
  AssertTrue('focused', Focused = Vcl.Base.Controls.TControl(FirstSecondEdit));

  Second.Show;
  AssertTrue('the other child''s first control', Focused = Vcl.Base.Controls.TControl(SecondEdit));

  First.Show;
  AssertTrue('back to where the focus was in the first', Focused = Vcl.Base.Controls.TControl(FirstSecondEdit));

  { a control that takes the focus makes its child the active one }
  SecondEdit.SetFocus;
  AssertTrue('the focus activates', FMain.ActiveMDIChild = Second);

  { Next and Previous take the focus along }
  FMain.Next;
  AssertTrue('Next', FMain.ActiveMDIChild = First);
  AssertTrue('Next: the focus too', Focused = Vcl.Base.Controls.TControl(FirstSecondEdit));
end;

procedure TMdiTests.Tab_StaysInsideTheActiveChild;
begin
  var First := NewChild('A');
  var FirstEdit := AddEdit(First, 10);
  var FirstSecondEdit := AddEdit(First, 40);
  var Second := NewChild('B');
  AddEdit(Second, 10);
  var Window := Vcl.Base.Controls.TWinControl(FMain).Handle;

  First.Show;
  FirstEdit.SetFocus;
  SendMessageW(Window, WM_KEYDOWN, VK_TAB, 0);
  AssertTrue('Tab: the next one in the child', Focused = Vcl.Base.Controls.TControl(FirstSecondEdit));
  SendMessageW(Window, WM_KEYDOWN, VK_TAB, 0);
  AssertTrue('Tab: round to the first, not into another child', Focused = Vcl.Base.Controls.TControl(FirstEdit));

  { from the main form's own controls the Tab does not go into the children }
  FTopEdit.SetFocus;
  SendMessageW(Window, WM_KEYDOWN, VK_TAB, 0);
  AssertTrue('the main form''s round', Focused = Vcl.Base.Controls.TControl(FTopEdit));
  AssertTrue('the active child stays', FMain.ActiveMDIChild = First);
end;

procedure TMdiTests.WindowMenu_ListsTheChildren;
begin
  var Menu := TMenuBar.Create(FMain);
  Menu.Parent := FMain;
  var WindowItem := Menu.Items.Add;
  WindowItem.Caption := 'Window';
  var Own := WindowItem.AddItem('Cascade');
  FMain.WindowMenu := WindowItem;
  AssertTrue(FMain.WindowMenu = WindowItem);
  AssertEquals('no children: only its own item', 1, Shown(WindowItem));

  var First := NewChild('A');
  var Second := NewChild('B');
  AssertEquals('its own item, a separator, the two children', 4, Shown(WindowItem));
  AssertTrue('its own item stays first', WindowItem.Items[0] = Own);
  AssertTrue('a separator', WindowItem.Items[1].IsSeparator);
  AssertEquals('&1 A', WindowItem.Items[2].Caption);
  AssertEquals('&2 B', WindowItem.Items[3].Caption);
  AssertFalse('the check is on the active one: not A', WindowItem.Items[2].Checked);
  AssertTrue('the check is on the active one: B', WindowItem.Items[3].Checked);

  WindowItem.Items[2].DoClick(WindowItem.Items[2]);
  AssertTrue('choosing an item activates its child', FMain.ActiveMDIChild = First);
  AssertTrue('the check follows', WindowItem.Items[2].Checked);
  AssertFalse('the check left', WindowItem.Items[3].Checked);

  Second.Caption := 'Renamed';
  AssertEquals('a new caption shows', '&2 Renamed', WindowItem.Items[3].Caption);

  Second.Free;
  AssertEquals('one child left', 3, Shown(WindowItem));
  First.Free;
  AssertEquals('none left: the separator goes too', 1, Shown(WindowItem));
end;

procedure TMdiTests.WindowMenuName_FindsTheItem;
begin
  var Menu := TMenuBar.Create(FMain);
  Menu.Parent := FMain;
  var WindowItem := Menu.Items.Add;
  WindowItem.Caption := 'Window';
  WindowItem.Name := 'Window1';
  FMain.WindowMenuName := 'Window1';
  AssertTrue('found by name', FMain.WindowMenu = WindowItem);
  NewChild('A');
  AssertEquals('a separator and the child', 2, Shown(WindowItem));
end;

procedure TMdiTests.Keys_CtrlF6AndCtrlF4;
begin
  var First := NewChild('A');
  var Second := NewChild('B');
  var Third := NewChild('C');
  Third.OnClose := ChildClose;
  FCloseAction := caFree;

  KeyWithCtrl(VK_F6);
  AssertTrue('Ctrl+F6: next', FMain.ActiveMDIChild = Second);
  KeyWithCtrl(VK_F6, True);
  AssertTrue('Ctrl+Shift+F6: previous', FMain.ActiveMDIChild = Third);
  KeyWithCtrl(VK_TAB);
  AssertTrue('Ctrl+Tab: next', FMain.ActiveMDIChild = Second);
  KeyWithCtrl(VK_TAB, True);
  AssertTrue('Ctrl+Shift+Tab: previous', FMain.ActiveMDIChild = Third);

  KeyWithCtrl(VK_F4);
  Pump;
  AssertEquals('Ctrl+F4 closes the active child', 2, FMain.MDIChildCount);
  AssertTrue('the next one is active', (FMain.ActiveMDIChild = First) or (FMain.ActiveMDIChild = Second));
end;

procedure TMdiTests.Scroll_CoversChildrenOutsideTheArea;
begin
  var Child := NewChild('A');
  AssertEquals('all inside: nothing to scroll', 800, Client.ContentWidth);
  AssertEquals(0, Client.ScrollLeft);

  Child.Left := 700;
  AssertEquals('past the right edge', 700 + 300 + ChromeWidth, Client.ContentWidth);
  AssertEquals('seen from the left', 0, Client.ScrollLeft);

  Client.ScrollLeft := 100;
  AssertEquals('scrolling moves the child', 600, Child.Left);

  Child.Left := -50;
  Child.Top := -30;
  AssertEquals('past the left edge: the area grows that way', 850, Client.ContentWidth);
  AssertEquals('and the view is that far in', 50, Client.ScrollLeft);
  AssertEquals(630, Client.ContentHeight);
  AssertEquals(30, Client.ScrollTop);

  Client.ScrollLeft := 0;
  Client.ScrollTop := 0;
  AssertEquals('scrolled to the start: the child is at the edge', 0, Child.Left);
  AssertEquals(0, Child.Top);

  { a maximized child: nothing to scroll }
  Child.Left := 700;
  Child.WindowState := wsMaximized;
  AssertEquals(800, Client.ContentWidth);
end;

procedure TMdiTests.Mouse_PressActivatesAndCaptionDragMoves;
begin
  var First := NewChild('A');
  var FirstEdit := AddEdit(First, 10);
  var Second := NewChild('B');
  AddEdit(Second, 10);
  Second.Left := 400;
  Second.Top := 300;
  Pump;
  AssertTrue(FMain.ActiveMDIChild = Second);

  { a press on the caption of the one behind }
  Mouse(WM_LBUTTONDOWN, 60, MDI_BORDER + 10);
  AssertTrue('a press activates', FMain.ActiveMDIChild = First);
  AssertTrue('and the focus goes into it', Focused = Vcl.Base.Controls.TControl(FirstEdit));
  Mouse(WM_MOUSEMOVE, 160, MDI_BORDER + 60);
  Mouse(WM_LBUTTONUP, 160, MDI_BORDER + 60);
  CheckFrame(First, 100, 50, 300 + ChromeWidth, 200 + ChromeHeight, 'dragged by its caption');

  { a press on a control of the other one }
  Mouse(WM_LBUTTONDOWN, 400 + MDI_BORDER + 20, 300 + ChromeHeight - MDI_BORDER + 20);
  Mouse(WM_LBUTTONUP, 400 + MDI_BORDER + 20, 300 + ChromeHeight - MDI_BORDER + 20);
  AssertTrue('a press inside activates too', FMain.ActiveMDIChild = Second);
end;

procedure TMdiTests.Mouse_BorderDragResizes;
begin
  var Child := NewChild('A');
  Child.Left := 100;
  Child.Top := 100;
  var Right := 100 + 300 + ChromeWidth;
  var Bottom := 100 + 200 + ChromeHeight;

  { the bottom right corner, 40 right and 30 down }
  Mouse(WM_LBUTTONDOWN, Right - 2, Bottom - 2);
  Mouse(WM_MOUSEMOVE, Right - 2 + 40, Bottom - 2 + 30);
  Mouse(WM_LBUTTONUP, Right - 2 + 40, Bottom - 2 + 30);
  CheckFrame(Child, 100, 100, 300 + ChromeWidth + 40, 200 + ChromeHeight + 30, 'the corner');
  AssertEquals('the form follows', 340, Child.Width);

  { the left edge, 20 to the left }
  Mouse(WM_LBUTTONDOWN, 101, 200);
  Mouse(WM_MOUSEMOVE, 81, 200);
  Mouse(WM_LBUTTONUP, 81, 200);
  CheckFrame(Child, 80, 100, 300 + ChromeWidth + 60, 200 + ChromeHeight + 30, 'the left edge');

  { a child that cannot be sized }
  Child.BorderStyle := bsSingle;
  Mouse(WM_LBUTTONDOWN, 81, 200);
  Mouse(WM_MOUSEMOVE, 61, 200);
  Mouse(WM_LBUTTONUP, 61, 200);
  CheckFrame(Child, 80, 100, 300 + ChromeWidth + 60, 200 + ChromeHeight + 30, 'bsSingle: not sized');
end;

procedure TMdiTests.Destroy_ActivatesTheNextChild;
begin
  var First := NewChild('A');
  var FirstEdit := AddEdit(First, 10);
  var Second := NewChild('B');
  AddEdit(Second, 10);
  Second.WindowState := wsMaximized;
  Second.Free;
  AssertEquals(1, FMain.MDIChildCount);
  AssertTrue('the one behind is active', FMain.ActiveMDIChild = First);
  AssertTrue('and takes the maximized state over', First.WindowState = wsMaximized);
  AssertTrue('and the focus', Focused = Vcl.Base.Controls.TControl(FirstEdit));
  First.Free;
  AssertEquals(0, FMain.MDIChildCount);
  AssertNull(FMain.ActiveMDIChild);
end;

{ ---- what Delphi's VCL adds over Windows' MDI ---- }

procedure TMdiTests.FormStyle_SetAtRunTime_ShowsAtOnceAndBackMakesAWindow;
begin
  var Child := TForm.CreateNew(FMain);
  Child.Caption := 'A';
  AssertEquals('a plain form: not a child', 0, FMain.MDIChildCount);
  Child.FormStyle := fsMDIChild;
  AssertEquals('Delphi: shown as soon as it is an MDI child', 1, FMain.MDIChildCount);
  AssertTrue(FMain.ActiveMDIChild = Child);

  { back: it leaves the area and is a window of its own }
  Child.FormStyle := fsNormal;
  AssertEquals('left the area', 0, FMain.MDIChildCount);
  AssertNull('no frame', Child.MdiFrame);
  AssertTrue('a window of its own', Vcl.Base.Controls.TWinControl(Child).Handle <> Vcl.Base.Controls.TWinControl(FMain).Handle);
  Child.Free;
end;

procedure TMdiTests.CtrlF4_WhileMaximized_ClosesOneAndTheNextIsMaximized;
begin
  var First := NewChild('A');
  var Second := NewChild('B');
  var Third := NewChild('C');
  First.OnClose := ChildClose;
  Second.OnClose := ChildClose;
  Third.OnClose := ChildClose;
  FCloseAction := caFree;
  Third.WindowState := wsMaximized;

  KeyWithCtrl(VK_F4);
  Pump;
  AssertEquals('one closed, not more', 2, FMain.MDIChildCount);
  AssertTrue('the one behind is active', FMain.ActiveMDIChild = Second);
  AssertTrue('and maximized', Second.WindowState = wsMaximized);
  AssertTrue('the other as it was', First.WindowState = wsNormal);
end;

procedure TMdiTests.BorderIcons_DecideTheButtonsAndTheCommands;
begin
  var Child := NewChild('A');
  var Frame := Child.MdiFrame;
  AssertTrue('all there', Frame.CommandEnabled(mcMinimize) and Frame.CommandEnabled(mcMaximize) and
    Frame.CommandEnabled(mcSize) and Frame.CommandEnabled(mcClose));

  Child.BorderIcons := [biSystemMenu, biMinimize];
  AssertFalse('no maximize box: no Maximize', Frame.CommandEnabled(mcMaximize));
  AssertTrue('Minimize stays', Frame.CommandEnabled(mcMinimize));

  Child.BorderIcons := [biSystemMenu];
  AssertFalse('no minimize box: no Minimize', Frame.CommandEnabled(mcMinimize));

  Child.BorderIcons := [biSystemMenu, biMinimize, biMaximize];
  Child.BorderStyle := bsSingle;
  AssertFalse('bsSingle: no Size', Frame.CommandEnabled(mcSize));
  AssertTrue('bsSingle: Move', Frame.CommandEnabled(mcMove));

  Child.BorderStyle := bsDialog;
  AssertFalse('bsDialog: no Maximize', Frame.CommandEnabled(mcMaximize));
  AssertFalse('bsDialog: no Minimize', Frame.CommandEnabled(mcMinimize));
  AssertTrue('bsDialog: Close', Frame.CommandEnabled(mcClose));
end;

procedure TMdiTests.Maximized_AChildThatCannotBeMaximizedEndsIt;
begin
  var Fixed := NewChild('A');
  Fixed.BorderIcons := [biSystemMenu, biMinimize];
  var Second := NewChild('B');
  Second.WindowState := wsMaximized;

  Fixed.Show;
  AssertTrue('active', FMain.ActiveMDIChild = Fixed);
  AssertTrue('a child without a maximize box is not maximized', Fixed.WindowState = wsNormal);
  AssertTrue('the one before is restored', Second.WindowState = wsNormal);
  AssertEquals('the title is the application''s again', 'MDI test', FMain.DisplayTitle);
end;

procedure TMdiTests.ChildMenu_MergesIntoTheMainMenuByGroupIndex;

  function Captions(ABar: TMenuBar): string;
  begin
    Result := '';
    for var I := 0 to ABar.Items.Count - 1 do
      if ABar.Items[I].Visible then
        Result := Result + ABar.Items[I].Caption + ' ';
    Result := Trim(Result);
  end;

  function ChildWithMenu(const ACaption: string; const AMenus: array of string; const AGroups: array of Integer): TForm;
  begin
    Result := TForm.CreateNew(FMain);
    Result.Caption := ACaption;
    var Bar := TMenuBar.Create(Result);
    Bar.Parent := Result;
    Bar.Align := alTop;
    for var I := 0 to High(AMenus) do
      Bar.AddMenu(AMenus[I]).GroupIndex := AGroups[I];
    Result.FormStyle := fsMDIChild;
  end;

begin
  { the main menu: File(0) Window(9) Help(10) }
  var Bar := TMenuBar.Create(FMain);
  Bar.Parent := FMain;
  Bar.Align := alTop;
  Bar.AddMenu('File');
  Bar.AddMenu('Window').GroupIndex := 9;
  Bar.AddMenu('Help').GroupIndex := 10;
  AssertEquals('File Window Help', Captions(Bar));

  { a child without a menu: the main menu as it is }
  var Plain := NewChild('P');
  AssertEquals('no menu of its own', 'File Window Help', Captions(Bar));

  { File(0) takes the place of the main File, Edit(1) and View(5) go between, Help(10) takes Help's place }
  var Editor := ChildWithMenu('E', ['ChildFile', 'Edit', 'View', 'ChildHelp'], [0, 1, 5, 10]);
  AssertEquals('merged', 'ChildFile Edit View Window ChildHelp', Captions(Bar));
  var OwnBar: TMenuBar := nil;
  for var I := 0 to Editor.ComponentCount - 1 do
    if Editor.Components[I] is TMenuBar then
      OwnBar := TMenuBar(Editor.Components[I]);
  AssertFalse('the child''s menu is not seen in the child', OwnBar.Visible);

  { another child: its menu instead }
  var Viewer := ChildWithMenu('V', ['Zoom'], [5]);
  AssertEquals('the other child''s menu', 'File Zoom Window Help', Captions(Bar));
  AssertEquals('the first child''s items are its own again', 4, OwnBar.Items.Count);
  AssertEquals('in their order', 'ChildFile', OwnBar.Items[0].Caption);
  AssertEquals('in their order', 'ChildHelp', OwnBar.Items[3].Caption);

  Editor.Show;
  AssertEquals('back', 'ChildFile Edit View Window ChildHelp', Captions(Bar));
  Plain.Show;
  AssertEquals('a child without a menu: the main menu', 'File Window Help', Captions(Bar));

  { maximized: the system menu first, the buttons last, the merged menus between }
  Editor.WindowState := wsMaximized;
  var Shown := Captions(Bar).Split([' ']);
  AssertEquals('system menu, five menus, three buttons', 9, Length(Shown));
  AssertEquals('ChildFile', Shown[1]);
  AssertEquals('ChildHelp', Shown[5]);
  Editor.WindowState := wsNormal;

  Viewer.Hide;
  Editor.Hide;
  Plain.Hide;
  AssertEquals('no child shown: the main menu', 'File Window Help', Captions(Bar));
end;

procedure TMdiTests.ChildMenu_LeavesWhenTheChildIsFreed;
begin
  var Bar := TMenuBar.Create(FMain);
  Bar.Parent := FMain;
  Bar.Align := alTop;
  Bar.AddMenu('File');

  var Child := TForm.CreateNew(FMain);
  var ChildBar := TMenuBar.Create(Child);
  ChildBar.Parent := Child;
  ChildBar.AddMenu('Edit').GroupIndex := 1;
  Child.FormStyle := fsMDIChild;
  AssertEquals('merged', 2, Bar.Items.Count);

  Child.Free;
  Pump;
  AssertEquals('gone with the child', 1, Bar.Items.Count);
  AssertTrue('the main item is seen', Bar.Items[0].Visible);
end;

{ ---- where Delphi is weak ---- }

procedure TMdiTests.Better_DesignedSizeAndPlaceFromTheStart;
begin
  { Delphi shows an MDI child at Windows' default size first and turns poDesigned into poDefault. Here the size the
    form was given is the size it has the moment it exists - before anything is drawn }
  var Child := TForm.CreateNew(FMain);
  Child.Width := 400;
  Child.Height := 300;
  Child.FormStyle := fsMDIChild;
  AssertEquals('the form''s width at once', 400, Child.Width);
  AssertEquals('the form''s height at once', 300, Child.Height);
  CheckFrame(Child, 0, 0, 400 + ChromeWidth, 300 + ChromeHeight, 'the frame around it, where Windows puts the first child');

  var Placed := TForm.CreateNew(FMain);
  Placed.Position := poDesigned;
  Placed.SetBounds(120, 80, 400, 300);
  Placed.FormStyle := fsMDIChild;
  CheckFrame(Placed, 120, 80, 400 + ChromeWidth, 300 + ChromeHeight, 'poDesigned: the designed place too');

  Pump;
  CheckFrame(Placed, 120, 80, 400 + ChromeWidth, 300 + ChromeHeight, 'and after it was drawn');
end;

procedure TMdiTests.Better_StartPositionOfTheFormFile;
begin
  var Designed := TForm.CreateNew(FMain);
  Designed.Width := 400;
  Designed.Height := 300;
  Designed.StartPosition := spDesigned;
  Designed.DesignedLeft := 150;
  Designed.DesignedTop := 90;
  Designed.FormStyle := fsMDIChild;
  CheckFrame(Designed, 150, 90, 400 + ChromeWidth, 300 + ChromeHeight, 'spDesigned');

  var Centered := TForm.CreateNew(FMain);
  Centered.Width := 400;
  Centered.Height := 300;
  Centered.StartPosition := spScreenCenter;
  Centered.FormStyle := fsMDIChild;
  CheckFrame(Centered, (800 - 400 - ChromeWidth) div 2, (600 - 300 - ChromeHeight) div 2, 400 + ChromeWidth,
    300 + ChromeHeight, 'spScreenCenter: the middle of the area');
end;

procedure TMdiTests.Better_PositionIsWithinTheArea;
begin
  var Centered := TForm.CreateNew(FMain);
  Centered.Width := 200;
  Centered.Height := 100;
  Centered.FormStyle := fsMDIChild;
  Centered.Free;

  Centered := TForm.CreateNew(FMain);
  Centered.Width := 200;
  Centered.Height := 100;
  Centered.MDIAutoShow := False;
  Centered.FormStyle := fsMDIChild;
  Centered.Position := poMainFormCenter;
  Centered.Show;
  CheckFrame(Centered, (800 - 200 - ChromeWidth) div 2, (600 - 100 - ChromeHeight) div 2, 200 + ChromeWidth,
    100 + ChromeHeight, 'poMainFormCenter: the middle of the area');

  { Windows' own size as well as its place }
  var Default := TForm.CreateNew(FMain);
  Default.Position := poDefault;
  Default.FormStyle := fsMDIChild;
  var Steps := 600 div (3 * Step);
  AssertEquals('poDefault: Windows'' width', 800 - Steps * Step, Default.MdiFrame.Width);
  AssertEquals('poDefault: Windows'' height', 600 - Steps * Step, Default.MdiFrame.Height);
end;

procedure TMdiTests.Better_AutoShowOff_WaitsForShow;
begin
  { Delphi: an MDI child cannot be made without being seen. MDIAutoShow off: made, filled, then shown }
  var Child := TForm.CreateNew(FMain);
  Child.MDIAutoShow := False;
  Child.FormStyle := fsMDIChild;
  AssertEquals('not shown yet', 0, FMain.MDIChildCount);
  AssertNull(FMain.ActiveMDIChild);
  Child.Width := 420;
  Child.Height := 260;
  Child.Show;
  AssertEquals('shown', 1, FMain.MDIChildCount);
  AssertEquals('at the size it was given meanwhile', 420 + ChromeWidth, Child.MdiFrame.Width);
end;

procedure TMdiTests.Better_HideAndShow;
begin
  { Delphi raises "Cannot hide an MDI Child Form". Here it is hidden and can be shown again }
  var First := NewChild('A');
  var Second := NewChild('B');
  Second.Left := 200;
  Second.Hide;
  AssertEquals('hidden: not counted', 1, FMain.MDIChildCount);
  AssertTrue('the other is active', FMain.ActiveMDIChild = First);
  Second.Show;
  AssertEquals('back', 2, FMain.MDIChildCount);
  AssertTrue('active', FMain.ActiveMDIChild = Second);
  AssertEquals('where it was', 200, Second.Left);
end;

procedure TMdiTests.Better_ConstraintsHold;
begin
  var Child := NewChild('A');
  Child.Constraints.MinWidth := 250;
  Child.Constraints.MaxHeight := 240;
  Child.Width := 100;
  AssertEquals('not under MinWidth', 250, Child.Width);
  Child.Height := 500;
  AssertEquals('not over MaxHeight', 240, Child.Height);

  { by the mouse too: the right edge, far to the left }
  Child.Left := 100;
  Child.Top := 100;
  var Right := 100 + 250 + ChromeWidth;
  Mouse(WM_LBUTTONDOWN, Right - 1, 200);
  Mouse(WM_MOUSEMOVE, Right - 201, 200);
  Mouse(WM_LBUTTONUP, Right - 201, 200);
  AssertEquals('dragged: not under MinWidth', 250, Child.Width);
end;

procedure TMdiTests.Better_KeepMaximized_NewChildOpensMaximized;
begin
  { Windows restores the maximized child when a new one opens (the default here too). With mdoKeepMaximized the
    new one opens maximized - decided before it is seen }
  FMain.MDIOptions := FMain.MDIOptions + [mdoKeepMaximized];
  var First := NewChild('A');
  First.WindowState := wsMaximized;
  var Second := NewChild('B');
  AssertTrue('the new one is maximized', Second.WindowState = wsMaximized);
  AssertTrue('the one before is restored', First.WindowState = wsNormal);
  CheckFrame(Second, 0, 0, 800, 600, 'fills the area at once');
  AssertEquals('MDI test - [B]', FMain.DisplayTitle);
end;

procedure TMdiTests.Better_IconsFollowTheAreaAndOffIsWindows;
begin
  var Child := NewChild('A');
  NewChild('B');
  Child.WindowState := wsMinimized;
  CheckFrame(Child, 0, 600 - MDI_CAPTION_HEIGHT, MDI_ICON_WIDTH, MDI_CAPTION_HEIGHT, 'the icon');

  { the default: the icons stay at the bottom edge when the area changes size - Windows leaves them where they
    were, out of sight when the area shrinks }
  AssertTrue('on by default', mdoIconsFollowResize in FMain.MDIOptions);
  FMain.SetBounds(0, 0, 800, 400 + TopPanelHeight);
  Pump;
  CheckFrame(Child, 0, Client.Height - MDI_CAPTION_HEIGHT, MDI_ICON_WIDTH, MDI_CAPTION_HEIGHT, 'follows the bottom edge');

  FMain.MDIOptions := FMain.MDIOptions - [mdoIconsFollowResize];
  var Before := Child.MdiFrame.Top;
  FMain.SetBounds(0, 0, 800, 500 + TopPanelHeight);
  Pump;
  AssertEquals('off: as Windows, where it was', Before, Child.MdiFrame.Top);
end;

initialization
  RegisterTest(TMdiTests);
end.
