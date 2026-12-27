/// <summary>
///   MDI against Windows' own: the same steps are done to a real MDICLIENT (MdiReference, messages only, a frame
///   off every screen) and to ours, and what comes out - who is active, the order the windows overlap in, each
///   one's state, the rectangles, the title, the window menu, the system menu - has to be the same.
/// </summary>
/// <remarks>
///   The list of what Windows MDI (as Delphi uses it) does, as the names of the tests. Sizes that come from the
///   frame's own measures (Windows' caption and border, ours) are compared in steps: Windows steps a cascade by its
///   caption + border - 1, ours by ours.
/// </remarks>
unit MdiParityTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.Types,
  System.Generics.Collections,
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
  MdiReference;
{$ENDREGION}

type
  TMdiParityTests = class(TTestCase)
  private
    FMain: TForm;
    FBar: TMenuBar;
    FWindowItem: TMenuItem;
    FForms: TList<TForm>;
    { the steps since Start }
    FDone: TStringList;
    FWin: TWinMdi;
    function  Client: TMdiClient;
    procedure Pump;
    { both sides get an MDI area of this size }
    procedure Start(AWidth, AHeight: Integer);
    procedure SetArea(AWidth, AHeight: Integer);
    { a child on both sides, where each side puts a new one }
    procedure NewPair;
    { a child on both sides, its frame at this rectangle of the area }
    procedure NewPairAt(ALeft, ATop, AWidth, AHeight: Integer);
    function  OurSignature: string;
    function  OurPlace(AIndex: Integer): TRect;
    function  WinStep: Integer;
    function  OurStep: Integer;
    { the place as steps from the area's edges: left, top, what is left at the right, what is left at the bottom }
    function  InSteps(const APlace: TRect; AStep, AAreaWidth, AAreaHeight: Integer): string;
    procedure Run(const ASteps: array of string);
    procedure Step(const AStep: string);
    { the step done by Windows alone }
    procedure WindowsStep(AWindows: TWinMdi; const AStep: string);
    { everything since Start once more, in a new frame of Windows }
    function  Replayed: TWinMdi;
    procedure SamePlaces(const AWhat: string);
    procedure SamePlacesInSteps(const AWhat: string; AWinHeight, AOurHeight: Integer);
    procedure ChildClose(ASender: TObject; var Action: TCloseAction);
    function  OurWindowMenu: string;
    function  OurSystemMenu(AIndex: Integer): string;
    function  MenuShape(const ALines: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { ---- lists and the active window ---- }
    procedure NewChild_IsOnTopAndActive;
    procedure Next_SendsTheActiveToTheBackAndPrevious_BringsTheBackOne;
    procedure Activate_BringsToTheTop;
    procedure Destroy_TheOneBehindBecomesActive;
    { ---- minimized ---- }
    procedure Minimize_GoesToTheBackAndTheTopOneBecomesActive;
    procedure Minimized_NextAndPreviousGoThroughThem;
    procedure Minimized_RestoreComesToTheTop;
    procedure SameStateAgain_ChangesNothing;
    procedure Minimized_RestoredWhileAnotherIsMaximized;
    { ---- maximized ---- }
    procedure Maximized_FollowsTheActiveWindow;
    procedure Maximized_ANewWindowEndsIt;
    procedure Maximized_DestroyPassesItOn;
    procedure Maximized_MinimizeEndsIt;
    procedure Maximized_AMinimizedOneTakesItAndGoesBackToItsIcon;
    procedure Maximized_SystemRestoreGoesToNormal;
    procedure Maximized_FillsTheAreaAndFollowsItsSize;
    procedure Maximized_TitleIsAppDashChildInBrackets;
    procedure Maximized_CascadeAndTileEndIt;
    { ---- placing ---- }
    procedure NewChildren_DefaultPlaceAndSize;
    procedure NewChildren_DefaultPlaceWrapsRound;
    procedure Cascade_StepsAndSizes;
    procedure Cascade_GoesByTheOverlapOrder;
    procedure Cascade_LeavesRoomForTheIcons;
    procedure Tile_OneToTen_Horizontal;
    procedure Tile_OneToTen_Vertical;
    procedure Tile_OddAreaAndAfterActivation;
    procedure Tile_LeavesRoomForTheIcons;
    procedure Icons_AlongTheBottomLeftToRightThenUp;
    procedure Icons_ArrangeAfterTheAreaShrinks;
    procedure SmallestSize_IsWindowsMinimumTrackWidth;
    { ---- menus ---- }
    procedure WindowMenu_NumberedInCreationOrderWithACheck;
    procedure WindowMenu_PastNine_NinthIsTheActiveAndMoreWindows;
    procedure WindowMenu_AfterClosing_Renumbers;
    procedure SystemMenu_ItemsAndWhatIsGrayed;
    { ---- the area ---- }
    procedure ScrollBars_WhenAChildIsOutside;
    { ---- long runs ---- }
    procedure Run_MixedSteps_StaySame;
    { ---- the yardstick itself ---- }
    procedure Reference_TakesTheActiveWindowBack;
    procedure Reference_DisturbedOnce_IsAskedAgain;
  end;

implementation

{ the ShowWindow command Delphi's WindowState uses }
function StateCommand(AState: TWindowState): Integer;
begin
  case AState of
    wsMinimized: Result := SW_MINIMIZE;
    wsMaximized: Result := SW_SHOWMAXIMIZED;
  else
    Result := SW_SHOWNORMAL;
  end;
end;

function StateLetter(AState: TWindowState): Char;
begin
  case AState of
    wsMinimized: Result := 'I';
    wsMaximized: Result := 'X';
  else
    Result := 'N';
  end;
end;

{ TMdiParityTests }

procedure TMdiParityTests.SetUp;
begin
  Vcl.Base.Forms.Application.Unattended := True;
  FForms := TList<TForm>.Create;
  FDone := TStringList.Create;

  FMain := TForm.CreateNew(nil);
  FMain.Caption := 'App';
  FMain.FormStyle := fsMDIForm;
  FMain.SetBounds(0, 0, 800, 640);

  { a menu bar as Delphi's main menu: File, Window - the reference frame has the same }
  FBar := TMenuBar.Create(FMain);
  FBar.Parent := FMain;
  FBar.Align := alTop;
  FBar.AddMenu('File').AddItem('New');
  FWindowItem := FBar.AddMenu('Window');
  FWindowItem.AddItem('Cascade');
  FMain.WindowMenu := FWindowItem;

  Vcl.Base.Forms.Application.SetMainForm(FMain);
  FMain.Show;
  Pump;
end;

procedure TMdiParityTests.TearDown;
begin
  FreeAndNil(FWin);
  Vcl.Base.Forms.Application.SetMainForm(nil);
  FreeAndNil(FMain);
  FreeAndNil(FForms);
  FreeAndNil(FDone);
  Pump;
end;

procedure TMdiParityTests.Pump;
begin
  Vcl.Base.Forms.Application.ProcessMessages;
  CheckSynchronize;
  Vcl.Base.Forms.Application.ProcessMessages;
end;

function TMdiParityTests.Client: TMdiClient;
begin
  Result := FMain.MdiClient;
end;

procedure TMdiParityTests.SetArea(AWidth, AHeight: Integer);
begin
  FMain.SetBounds(0, 0, AWidth + (FMain.Width - Client.Width), AHeight + (FMain.Height - Client.Height));
  Pump;
  AssertEquals('our area: width', AWidth, Client.Width);
  AssertEquals('our area: height', AHeight, Client.Height);
  if Assigned(FWin) then
    FWin.Resize(AWidth, AHeight);
end;

procedure TMdiParityTests.Start(AWidth, AHeight: Integer);
begin
  SetArea(AWidth, AHeight);
  FreeAndNil(FWin);
  FWin := TWinMdi.Create(AWidth, AHeight, 'App');
  FDone.Clear;
end;

procedure TMdiParityTests.ChildClose(ASender: TObject; var Action: TCloseAction);
begin
  Action := caFree;
end;

procedure TMdiParityTests.NewPair;
begin
  var Title := 'C' + IntToStr(FForms.Count);
  FWin.Add(Title);
  FDone.Add('new');

  var Child := TForm.CreateNew(FMain);
  Child.Caption := Title;
  Child.OnClose := ChildClose;
  { Windows' place and size (CW_USEDEFAULT) }
  Child.Position := poDefault;
  { shown at once, as Delphi's }
  Child.FormStyle := fsMDIChild;
  FForms.Add(Child);
end;

procedure TMdiParityTests.NewPairAt(ALeft, ATop, AWidth, AHeight: Integer);
begin
  var Title := 'C' + IntToStr(FForms.Count);
  FWin.Add(Title, ALeft, ATop, AWidth, AHeight);
  FDone.Add(Format('newat %d %d %d %d', [ALeft, ATop, AWidth, AHeight]));

  var Child := TForm.CreateNew(FMain);
  Child.Caption := Title;
  Child.OnClose := ChildClose;
  Child.Position := poDesigned;
  { the form is the inside of the frame }
  Child.SetBounds(ALeft, ATop, AWidth - 2 * MDI_BORDER, AHeight - 2 * MDI_BORDER - MDI_CAPTION_HEIGHT);
  Child.FormStyle := fsMDIChild;
  FForms.Add(Child);
end;

function TMdiParityTests.OurSignature: string;
begin
  var Order := '';
  for var I := 0 to Client.ChildCount - 1 do
  begin
    if Order <> '' then
      Order := Order + ' ';
    Order := Order + IntToStr(FForms.IndexOf(TForm(Client.Stacked[I].Form)));
  end;

  var States := '';
  for var Child in FForms do
    States := States + StateLetter(Child.WindowState);

  Result := Format('a=%d z=[%s] s=%s', [FForms.IndexOf(TForm(FMain.ActiveMDIChild)), Order, States]);
end;

function TMdiParityTests.OurPlace(AIndex: Integer): TRect;
begin
  Result := FForms[AIndex].MdiFrame.BoundsRect;
end;

function TMdiParityTests.WinStep: Integer;
begin
  { measured, not worked out: where Windows puts the second of two cascaded windows }
  var Probe := TWinMdi.Create(800, 600);
  try
    Probe.Add('A');
    Probe.Add('B');
    Probe.Cascade;
    Result := Probe.Place(Probe[1]).Left;
  finally
    Probe.Free;
  end;
end;

function TMdiParityTests.OurStep: Integer;
begin
  Result := MDI_CAPTION_HEIGHT + MDI_BORDER - 1;
end;

function TMdiParityTests.InSteps(const APlace: TRect; AStep, AAreaWidth, AAreaHeight: Integer): string;
begin
  Result := Format('%.3f,%.3f %.3f,%.3f', [APlace.Left / AStep, APlace.Top / AStep, (AAreaWidth - APlace.Right) / AStep,
    (AAreaHeight - APlace.Bottom) / AStep]);
end;

procedure TMdiParityTests.WindowsStep(AWindows: TWinMdi; const AStep: string);
begin
  var Words := AStep.Split([' ']);
  var Verb := Words[0];
  var Target := -1;
  if Length(Words) > 1 then
    Target := StrToInt(Words[1]);

  if Verb = 'new' then
    AWindows.Add('C' + IntToStr(AWindows.Count))
  else if Verb = 'newat' then
    AWindows.Add('C' + IntToStr(AWindows.Count), Target, StrToInt(Words[2]), StrToInt(Words[3]), StrToInt(Words[4]))
  else if Verb = 'next' then
    AWindows.Next
  else if Verb = 'prev' then
    AWindows.Previous
  else if Verb = 'act' then
    AWindows.Activate(AWindows[Target])
  else if Verb = 'min' then
    AWindows.Show(AWindows[Target], StateCommand(wsMinimized))
  else if Verb = 'max' then
    AWindows.Show(AWindows[Target], StateCommand(wsMaximized))
  else if Verb = 'nor' then
    AWindows.Show(AWindows[Target], StateCommand(wsNormal))
  else if Verb = 'sysmin' then
    AWindows.SysCommand(AWindows[Target], SC_MINIMIZE)
  else if Verb = 'sysmax' then
    AWindows.SysCommand(AWindows[Target], SC_MAXIMIZE)
  else if Verb = 'sysres' then
    AWindows.SysCommand(AWindows[Target], SC_RESTORE)
  else if Verb = 'sysnext' then
    AWindows.SysCommand(AWindows[Target], SC_NEXTWINDOW)
  else if Verb = 'del' then
    AWindows.Remove(AWindows[Target])
  else if Verb = 'cascade' then
    AWindows.Cascade
  else if Verb = 'tileh' then
    AWindows.TileHorizontal
  else if Verb = 'tilev' then
    AWindows.TileVertical
  else if Verb = 'icons' then
    AWindows.ArrangeIcons
  else
    Fail('no such step: ' + AStep);
end;

function TMdiParityTests.Replayed: TWinMdi;
begin
  Result := TWinMdi.Create(Client.Width, Client.Height, 'App');
  for var Line in FDone do
  begin
    Result.TakeActive;
    WindowsStep(Result, Line);
    Result.Pump;
  end;
end;

procedure TMdiParityTests.Step(const AStep: string);
begin
  { what this thread did in between - a window of ours shown, another program's - may have taken it }
  FWin.TakeActive;
  ChildMessages := '';

  var Words := AStep.Split([' ']);
  var Verb := Words[0];
  var Target := -1;
  if Length(Words) > 1 then
    Target := StrToInt(Words[1]);

  if Verb <> 'new' then
  begin
    WindowsStep(FWin, AStep);
    FDone.Add(AStep);
  end;

  if Verb = 'new' then
    NewPair
  else if Verb = 'next' then
    FMain.Next
  else if Verb = 'prev' then
    FMain.Previous
  else if Verb = 'act' then
  begin
    { what Delphi's Show and BringToFront do with a child that is already shown }
    FForms[Target].Show;
  end
  else if Verb = 'min' then
    FForms[Target].WindowState := wsMinimized
  else if Verb = 'max' then
    FForms[Target].WindowState := wsMaximized
  else if Verb = 'nor' then
    FForms[Target].WindowState := wsNormal
  else if Verb = 'sysmin' then
    FForms[Target].MdiFrame.Command(mcMinimize)
  else if Verb = 'sysmax' then
    FForms[Target].MdiFrame.Command(mcMaximize)
  else if Verb = 'sysres' then
    FForms[Target].MdiFrame.Command(mcRestore)
  else if Verb = 'sysnext' then
    FForms[Target].MdiFrame.Command(mcNext)
  else if Verb = 'del' then
  begin
    FForms[Target].Free;
    FForms.Delete(Target);
  end
  else if Verb = 'cascade' then
    FMain.Cascade
  else if Verb = 'tileh' then
  begin
    FMain.TileMode := tbHorizontal;
    FMain.Tile;
  end
  else if Verb = 'tilev' then
  begin
    FMain.TileMode := tbVertical;
    FMain.Tile;
  end
  else if Verb = 'icons' then
    FMain.ArrangeIcons
  else
    Fail('no such step: ' + AStep);

  Pump;
  var Theirs := FWin.Signature;
  var Ours := OurSignature;
  if Theirs <> Ours then
  begin
    { rarely something on the machine activates a child of the reference in the middle of a step. Windows is asked
      again from the start: an answer it repeats is Windows', one it does not repeat was not the step's }
    var Seen := ChildMessages;
    var Again := Replayed;
    if Again.Signature = Ours then
    begin
      Writeln(ErrOutput, Format('MDI reference disturbed at "%s": %s, the second time %s. It had received %s', [AStep, Theirs, Ours, Seen]));
      FWin.Free;
      FWin := Again;
      Theirs := Ours;
    end
    else
      Again.Free;
  end;
  AssertEquals('after "' + AStep + '"', Theirs, Ours);
end;

procedure TMdiParityTests.Run(const ASteps: array of string);
begin
  var Done := '';
  for var Line in ASteps do
  begin
    try
      Step(Line);
    except
      on Failure: EAssertionFailedError do
        raise EAssertionFailedError.Create(Failure.Message + ' (steps: ' + Done + ')');
    end;
    Done := Done + Line + '; ';
  end;
end;

procedure TMdiParityTests.SamePlaces(const AWhat: string);
begin
  for var I := 0 to FForms.Count - 1 do
  begin
    var Theirs := FWin.Place(FWin[I]);
    var Ours := OurPlace(I);
    AssertEquals(Format('%s: window %d', [AWhat, I]),
      Format('%d,%d %dx%d', [Theirs.Left, Theirs.Top, Theirs.Width, Theirs.Height]),
      Format('%d,%d %dx%d', [Ours.Left, Ours.Top, Ours.Width, Ours.Height]));
  end;
end;

procedure TMdiParityTests.SamePlacesInSteps(const AWhat: string; AWinHeight, AOurHeight: Integer);
begin
  var Theirs := WinStep;
  var Ours := OurStep;
  for var I := 0 to FForms.Count - 1 do
    AssertEquals(Format('%s: window %d, in steps', [AWhat, I]),
      InSteps(FWin.Place(FWin[I]), Theirs, FWin.Inside.cx, AWinHeight),
      InSteps(OurPlace(I), Ours, Client.Width, AOurHeight));
end;

function TMdiParityTests.OurWindowMenu: string;
begin
  Result := '';
  for var Item in FWindowItem.Items do
  begin
    if not Item.Visible then
      Continue;
    var Line := if Item.IsSeparator then '-' else Item.Caption;
    if Item.Checked then
      Line := '*' + Line;
    if Result <> '' then
      Result := Result + #10;
    Result := Result + Line;
  end;
end;

function TMdiParityTests.OurSystemMenu(AIndex: Integer): string;
begin
  var Menu := TPopupMenu.Create(nil);
  try
    Client.FillSystemMenu(Menu.Items, FForms[AIndex].MdiFrame);
    Result := '';
    for var Item in Menu.Items do
    begin
      var Line := if Item.IsSeparator then '-' else Item.Caption;
      if not Item.IsSeparator and (Item.Shortcut <> '') then
        Line := Line + '|' + Item.Shortcut;
      if not Item.IsSeparator and not Item.Enabled then
        Line := '~' + Line;
      if Result <> '' then
        Result := Result + #10;
      Result := Result + Line;
    end;
  finally
    Menu.Free;
  end;
end;

function TMdiParityTests.MenuShape(const ALines: string): string;
begin
  { the words are in Windows' language there and the application's here: what is compared is which line is a
    separator and the key at its right. What is grayed is not compared: Windows sets that when the menu is opened
    by the mouse or the keyboard, which a test without real input cannot do }
  Result := '';
  for var Line in ALines.Split([#10]) do
  begin
    var Shape: string;
    if Line = '-' then
      Shape := '-'
    else
    begin
      Shape := 'item';
      var Bar := Line.IndexOf('|');
      if Bar >= 0 then
        Shape := Shape + Line.Substring(Bar);
    end;
    Result := Result + Shape + ' / ';
  end;
end;

{ ---- lists and the active window ---- }

procedure TMdiParityTests.NewChild_IsOnTopAndActive;
begin
  { a new child is the active one and on top; the ones before it lie under it in the order they came }
  Start(800, 600);
  Run(['new', 'new', 'new', 'new']);
  AssertEquals('a=3 z=[3 2 1 0] s=NNNN', OurSignature);
  AssertTrue('MDIChildren[0] is the active one', FMain.MDIChildren[0] = FForms[3]);
end;

procedure TMdiParityTests.Next_SendsTheActiveToTheBackAndPrevious_BringsTheBackOne;
begin
  { WM_MDINEXT (Delphi's Next): the window right under the active one comes up, the active one goes under all;
    Previous: the bottom one comes up }
  Start(800, 600);
  Run(['new', 'new', 'new', 'new', 'next', 'next', 'prev', 'prev', 'prev', 'next', 'next', 'next', 'next', 'next']);
end;

procedure TMdiParityTests.Activate_BringsToTheTop;
begin
  Start(800, 600);
  Run(['new', 'new', 'new', 'new', 'act 1', 'act 0', 'act 0', 'act 3', 'next', 'act 2', 'prev']);
end;

procedure TMdiParityTests.Destroy_TheOneBehindBecomesActive;
begin
  { closing the active child: the one right under it becomes the active one; closing another changes nothing }
  Start(800, 600);
  Run(['new', 'new', 'new', 'new', 'act 1', 'del 1', 'del 2', 'del 1', 'del 0']);
  AssertNull('none left', FMain.ActiveMDIChild);
end;

{ ---- minimized ---- }

procedure TMdiParityTests.Minimize_GoesToTheBackAndTheTopOneBecomesActive;
begin
  { a minimized child goes under all the others. If it was the active one, the one now on top becomes the active
    one - an icon too, when all are minimized }
  Start(800, 600);
  Run(['new', 'new', 'new', 'min 2', 'min 0', 'new', 'sysmin 3']);
end;

procedure TMdiParityTests.Minimized_NextAndPreviousGoThroughThem;
begin
  Start(800, 600);
  Run(['new', 'new', 'new', 'new', 'sysmin 3', 'sysnext 3', 'next', 'next', 'next', 'prev', 'min 0', 'min 1', 'next',
    'next', 'prev']);
end;

procedure TMdiParityTests.Minimized_RestoreComesToTheTop;
begin
  Start(800, 600);
  Run(['new', 'new', 'new', 'min 0', 'min 1', 'min 2', 'nor 0', 'sysres 2', 'act 1', 'sysres 1']);
end;

procedure TMdiParityTests.SameStateAgain_ChangesNothing;
begin
  { asking for the state a child already has: neither the active window nor the order changes }
  Start(800, 600);
  Run(['new', 'new', 'new', 'nor 1', 'min 0', 'min 0', 'act 0', 'min 0', 'max 2', 'max 2', 'nor 1']);
end;

procedure TMdiParityTests.Minimized_RestoredWhileAnotherIsMaximized;
begin
  Start(800, 600);
  Run(['new', 'new', 'new', 'min 0', 'max 2', 'nor 0', 'min 1', 'sysres 1', 'sysmin 1', 'sysres 1']);
end;

{ ---- maximized ---- }

procedure TMdiParityTests.Maximized_FollowsTheActiveWindow;
begin
  { while a child is maximized, the one that becomes active is the maximized one and the one before is restored }
  Start(800, 600);
  Run(['new', 'new', 'new', 'max 1', 'next', 'next', 'prev', 'act 0', 'act 2']);
end;

procedure TMdiParityTests.Maximized_ANewWindowEndsIt;
begin
  { Windows restores the maximized child when a new one is made, and the new one has its own size }
  Start(800, 600);
  Run(['new', 'new', 'max 1', 'new']);
  AssertEquals('a=2 z=[2 1 0] s=NNN', OurSignature);
end;

procedure TMdiParityTests.Maximized_DestroyPassesItOn;
begin
  { closing the maximized child: the next one becomes the maximized one }
  Start(800, 600);
  Run(['new', 'new', 'new', 'max 2', 'del 2', 'del 1']);
  AssertEquals('a=0 z=[0] s=X', OurSignature);
end;

procedure TMdiParityTests.Maximized_MinimizeEndsIt;
begin
  Start(800, 600);
  Run(['new', 'new', 'new', 'max 2', 'min 2', 'next']);
end;

procedure TMdiParityTests.Maximized_AMinimizedOneTakesItAndGoesBackToItsIcon;
begin
  { a minimized child that becomes active while another is maximized is the maximized one for as long as it is
    active, and an icon again after }
  Start(800, 600);
  Run(['new', 'new', 'new', 'min 0', 'max 2', 'act 0', 'act 1']);
end;

procedure TMdiParityTests.Maximized_SystemRestoreGoesToNormal;
begin
  Start(800, 600);
  Run(['new', 'new', 'sysmax 1', 'sysres 1', 'sysmax 0', 'nor 0']);
end;

procedure TMdiParityTests.Maximized_FillsTheAreaAndFollowsItsSize;
begin
  { the inside of a maximized child is the whole area - its caption and border are out of sight - and stays so
    when the area changes size }
  Start(800, 600);
  NewPairAt(10, 10, 300, 200);
  NewPairAt(30, 30, 300, 200);
  Step('max 1');

  var Theirs := FWin.InsideOf(FWin[1]);
  AssertEquals('Windows: the inside is the area', '0,0 800x600',
    Format('%d,%d %dx%d', [Theirs.Left, Theirs.Top, Theirs.Width, Theirs.Height]));
  var Frame := FForms[1].MdiFrame;
  AssertEquals('ours: the form is the area', '0,0 800x600',
    Format('%d,%d %dx%d', [Frame.Left + FForms[1].BoundsRect.Left, Frame.Top + FForms[1].BoundsRect.Top,
      Round(FForms[1].Width), Round(FForms[1].Height)]));

  SetArea(640, 480);
  Theirs := FWin.InsideOf(FWin[1]);
  AssertEquals('Windows: follows the area', '640x480', Format('%dx%d', [Theirs.Width, Theirs.Height]));
  AssertEquals('ours: follows the area', '640x480', Format('%dx%d', [Round(FForms[1].Width), Round(FForms[1].Height)]));

  Step('nor 1');
  SamePlaces('restored: where it was');
end;

procedure TMdiParityTests.Maximized_TitleIsAppDashChildInBrackets;
var
  Shown: array[0..255] of WideChar;
begin
  Start(800, 600);
  Run(['new', 'new', 'new']);
  AssertEquals('App', FWin.FrameTitle);
  AssertEquals('App', FMain.DisplayTitle);

  Step('max 1');
  AssertEquals('App - [C1]', FWin.FrameTitle);
  AssertEquals(FWin.FrameTitle, FMain.DisplayTitle);
  GetWindowTextW(Vcl.Base.Controls.TWinControl(FMain).Handle, @Shown[0], 256);
  AssertEquals('the window''s own text', FWin.FrameTitle, string(PWideChar(@Shown[0])));
  AssertEquals('Caption itself is not changed', 'App', FMain.Caption);

  Step('next');
  AssertEquals(FWin.FrameTitle, FMain.DisplayTitle);

  { the child's caption changes: the title follows }
  SetWindowTextW(FWin.Active, 'Renamed');
  FMain.ActiveMDIChild.Caption := 'Renamed';
  AssertEquals('App - [Renamed]', FWin.FrameTitle);
  AssertEquals(FWin.FrameTitle, FMain.DisplayTitle);

  Step('nor ' + IntToStr(FForms.IndexOf(TForm(FMain.ActiveMDIChild))));
  AssertEquals('App', FWin.FrameTitle);
  AssertEquals(FWin.FrameTitle, FMain.DisplayTitle);
  GetWindowTextW(Vcl.Base.Controls.TWinControl(FMain).Handle, @Shown[0], 256);
  AssertEquals('the window''s own text, back', 'App', string(PWideChar(@Shown[0])));
end;

procedure TMdiParityTests.Maximized_CascadeAndTileEndIt;
begin
  Start(800, 600);
  Run(['new', 'new', 'new', 'max 2', 'cascade', 'max 1', 'tileh', 'max 0', 'tilev']);
end;

{ ---- placing ---- }

procedure TMdiParityTests.NewChildren_DefaultPlaceAndSize;
begin
  { the place Windows gives (CW_USEDEFAULT): each new one a step down and right; the size: the area less as many
    steps as fit in a third of its height. The areas are 26 by 20 steps of each side's own step }
  var Theirs := WinStep;
  var Ours := OurStep;
  SetArea(26 * Ours, 20 * Ours);
  FreeAndNil(FWin);
  FWin := TWinMdi.Create(26 * Theirs, 20 * Theirs);

  for var I := 0 to 4 do
    NewPair;
  SamePlacesInSteps('default place', 20 * Theirs, 20 * Ours);
end;

procedure TMdiParityTests.NewChildren_DefaultPlaceWrapsRound;
begin
  { after as many steps as fit, the next one starts at the top left again. The count goes on when children are
    closed - even when all of them are }
  var Theirs := WinStep;
  var Ours := OurStep;
  SetArea(26 * Ours, 10 * Ours);
  FreeAndNil(FWin);
  FWin := TWinMdi.Create(26 * Theirs, 10 * Theirs);

  for var I := 0 to 8 do
    NewPair;
  SamePlacesInSteps('wraps', 10 * Theirs, 10 * Ours);

  while FForms.Count > 0 do
    Step('del 0');
  for var I := 0 to 2 do
    NewPair;
  SamePlacesInSteps('after all were closed', 10 * Theirs, 10 * Ours);

  { one closed, not all: the count goes on }
  Step('del 1');
  NewPair;
  NewPair;
  SamePlacesInSteps('after one was closed', 10 * Theirs, 10 * Ours);
end;

procedure TMdiParityTests.Cascade_StepsAndSizes;
begin
  var Theirs := WinStep;
  var Ours := OurStep;

  for var Count := 1 to 10 do
  begin
    SetArea(26 * Ours, 20 * Ours);
    FreeAndNil(FWin);
    FWin := TWinMdi.Create(26 * Theirs, 20 * Theirs);
    while FForms.Count > 0 do
    begin
      FForms[0].Free;
      FForms.Delete(0);
    end;

    for var I := 1 to Count do
      NewPairAt(10 * I, 10 * I, 300, 200);
    Step('cascade');
    SamePlacesInSteps(Format('cascade of %d', [Count]), 20 * Theirs, 20 * Ours);
  end;
end;

procedure TMdiParityTests.Cascade_GoesByTheOverlapOrder;
begin
  { the bottom window gets the top left place, the top one the last step }
  var Theirs := WinStep;
  var Ours := OurStep;
  SetArea(26 * Ours, 20 * Ours);
  FreeAndNil(FWin);
  FWin := TWinMdi.Create(26 * Theirs, 20 * Theirs);

  for var I := 0 to 4 do
    NewPairAt(10 * I, 10 * I, 300, 200);
  Run(['act 2', 'next', 'cascade']);
  SamePlacesInSteps('cascade after the order changed', 20 * Theirs, 20 * Ours);
end;

procedure TMdiParityTests.Cascade_LeavesRoomForTheIcons;
begin
  { minimized windows are left out, and the row they sit in is left free }
  var Theirs := WinStep;
  var Ours := OurStep;
  SetArea(26 * Ours, 20 * Ours);
  FreeAndNil(FWin);
  FWin := TWinMdi.Create(26 * Theirs, 20 * Theirs);

  for var I := 0 to 3 do
    NewPairAt(10 * I, 10 * I, 300, 200);
  Run(['min 1', 'cascade']);

  var TheirIcon := FWin.Place(FWin[1]);
  var OurIcon := OurPlace(1);
  for var I in [0, 2, 3] do
    AssertEquals(Format('cascade with an icon: window %d, in steps', [I]),
      InSteps(FWin.Place(FWin[I]), Theirs, FWin.Inside.cx, 20 * Theirs - TheirIcon.Height),
      InSteps(OurPlace(I), Ours, Client.Width, 20 * Ours - OurIcon.Height));
end;

procedure TMdiParityTests.Tile_OneToTen_Horizontal;
begin
  { the grid Windows makes: its count of rows and columns, the last column taking what is left, the top window
    first. The same numbers on both sides: tiling does not depend on the frame's measures }
  for var Count := 1 to 10 do
  begin
    Start(800, 600);
    while FForms.Count > 0 do
    begin
      FForms[0].Free;
      FForms.Delete(0);
    end;
    for var I := 1 to Count do
      NewPairAt(10 * I, 10 * I, 300, 200);
    Step('tileh');
    SamePlaces(Format('tbHorizontal, %d windows', [Count]));
  end;
end;

procedure TMdiParityTests.Tile_OneToTen_Vertical;
begin
  for var Count := 1 to 10 do
  begin
    Start(800, 600);
    while FForms.Count > 0 do
    begin
      FForms[0].Free;
      FForms.Delete(0);
    end;
    for var I := 1 to Count do
      NewPairAt(10 * I, 10 * I, 300, 200);
    Step('tilev');
    SamePlaces(Format('tbVertical, %d windows', [Count]));
  end;
end;

procedure TMdiParityTests.Tile_OddAreaAndAfterActivation;
begin
  Start(803, 601);
  for var I := 0 to 4 do
    NewPairAt(10 * I, 10 * I, 300, 200);
  Step('tileh');
  SamePlaces('803x601, tbHorizontal');
  Step('tilev');
  SamePlaces('803x601, tbVertical');
  Run(['act 2', 'tilev']);
  SamePlaces('the active one first');
  Run(['next', 'next', 'tileh']);
  SamePlaces('after Next');
end;

procedure TMdiParityTests.Tile_LeavesRoomForTheIcons;
begin
  Start(800, 600);
  for var I := 0 to 3 do
    NewPairAt(10 * I, 10 * I, 300, 200);
  Step('min 1');
  if FWin.Place(FWin[1]).Height <> MDI_CAPTION_HEIGHT then
    Ignore('the height of an icon here is not the 96 DPI one: the rectangles cannot be the same numbers');
  Step('tileh');
  SamePlaces('tbHorizontal with an icon');
  Step('tilev');
  SamePlaces('tbVertical with an icon');
end;

procedure TMdiParityTests.Icons_AlongTheBottomLeftToRightThenUp;
begin
  Start(800, 600);
  for var I := 0 to 6 do
    NewPairAt(10 * I, 10 * I, 300, 200);
  Step('min 0');
  var Theirs := FWin.Place(FWin[0]);
  if (Theirs.Height <> MDI_CAPTION_HEIGHT) or (Theirs.Width <> MDI_ICON_WIDTH) then
    Ignore('the size of an icon here is not the 96 DPI one: the rectangles cannot be the same numbers');

  for var I := 1 to 6 do
    Step('min ' + IntToStr(I));
  SamePlaces('seven icons');
  Step('icons');
  SamePlaces('seven icons, arranged');

  { one restored and minimized again: it takes the first free place }
  Run(['nor 2', 'min 2']);
  SamePlaces('back into the gap');
end;

procedure TMdiParityTests.Icons_ArrangeAfterTheAreaShrinks;
begin
  { Windows leaves the icons where they were when the area changes size; ArrangeIcons brings them to the new
    bottom edge. Ours follows Windows with mdoIconsFollowResize off (it is on by default: see the help) }
  FMain.MDIOptions := [];
  Start(800, 600);
  for var I := 0 to 2 do
    NewPairAt(10 * I, 10 * I, 300, 200);
  Step('min 0');
  if FWin.Place(FWin[0]).Height <> MDI_CAPTION_HEIGHT then
    Ignore('the height of an icon here is not the 96 DPI one: the rectangles cannot be the same numbers');

  SetArea(500, 400);
  SamePlaces('the area shrank: the icon stays');
  Step('icons');
  SamePlaces('arranged: at the new bottom edge');
end;

procedure TMdiParityTests.SmallestSize_IsWindowsMinimumTrackWidth;
begin
  Start(800, 600);
  NewPairAt(30, 30, 300, 200);
  FWin.Move(FWin[0], 30, 30, 50, 20);
  var Theirs := FWin.Place(FWin[0]);
  if GetSystemMetrics(SM_CYMINIMIZED) <> MDI_CAPTION_HEIGHT then
    Ignore('not 96 DPI: the numbers cannot be the same');
  AssertEquals('the smallest width (the height is the frame''s own caption and border)', Theirs.Width, MDI_MIN_WIDTH);

  { ours: by the border, as the user drags; and from code }
  FForms[0].Width := 10;
  AssertEquals('from code', MDI_MIN_WIDTH, FForms[0].MdiFrame.Width);
end;

{ ---- menus ---- }

procedure TMdiParityTests.WindowMenu_NumberedInCreationOrderWithACheck;
begin
  { under the window menu's own items: a separator, then "&1 title" ... in the order the windows were made (not
    the order they overlap in), a check at the active one }
  Start(800, 600);
  AssertEquals('no children', FWin.WindowMenuItems, OurWindowMenu);
  Run(['new', 'new', 'new', 'new']);
  AssertEquals(FWin.WindowMenuItems, OurWindowMenu);
  Step('act 1');
  AssertEquals('the check moves, the order does not', FWin.WindowMenuItems, OurWindowMenu);
  Step('min 1');
  AssertEquals('a minimized one is still listed', FWin.WindowMenuItems, OurWindowMenu);
end;

procedure TMdiParityTests.WindowMenu_PastNine_NinthIsTheActiveAndMoreWindows;

  function WithoutWords(const ALines: string): string;
  begin
    { the last line is "More Windows..." in Windows' language there, the application's here }
    var Lines := ALines.Split([#10]);
    Lines[High(Lines)] := '<more>';
    Result := string.Join(#10, Lines);
  end;

begin
  Start(800, 600);
  for var I := 0 to 10 do
    NewPair;
  AssertEquals('eleven, the last active: it has the ninth place', WithoutWords(FWin.WindowMenuItems),
    WithoutWords(OurWindowMenu));
  AssertEquals('twelve lines', 12, Length(OurWindowMenu.Split([#10])));
  Step('act 0');
  AssertEquals('the first active: the first nine', WithoutWords(FWin.WindowMenuItems), WithoutWords(OurWindowMenu));
  Step('act 9');
  AssertEquals('the tenth active', WithoutWords(FWin.WindowMenuItems), WithoutWords(OurWindowMenu));

  { nine: no "More Windows" }
  Run(['del 10', 'del 9']);
  AssertEquals('nine', FWin.WindowMenuItems, OurWindowMenu);
end;

procedure TMdiParityTests.WindowMenu_AfterClosing_Renumbers;
begin
  Start(800, 600);
  Run(['new', 'new', 'new', 'new', 'del 1']);
  AssertEquals(FWin.WindowMenuItems, OurWindowMenu);
  Run(['del 0', 'del 0', 'del 0']);
  AssertEquals('none left: the separator goes too', FWin.WindowMenuItems, OurWindowMenu);
end;

procedure TMdiParityTests.SystemMenu_ItemsAndWhatIsGrayed;
begin
  { Restore, Move, Size, Minimize, Maximize | Close Ctrl+F4 | Next Ctrl+F6 }
  Start(800, 600);
  Run(['new', 'new']);
  AssertEquals('normal', MenuShape(FWin.SystemMenuItems(FWin[1])), MenuShape(OurSystemMenu(1)));
  Step('max 1');
  AssertEquals('maximized', MenuShape(FWin.SystemMenuItems(FWin[1])), MenuShape(OurSystemMenu(1)));
  Step('min 1');
  AssertEquals('minimized', MenuShape(FWin.SystemMenuItems(FWin[1])), MenuShape(OurSystemMenu(1)));

  { what is grayed, as Windows does when it opens the menu (documented, not measured): Restore unless minimized or
    maximized; Move and Maximize when maximized; Size unless normal; Minimize when minimized }
  Step('nor 1');
  var Frame := FForms[1].MdiFrame;
  AssertFalse('normal: Restore', Frame.CommandEnabled(mcRestore));
  AssertTrue('normal: Move', Frame.CommandEnabled(mcMove));
  AssertTrue('normal: Size', Frame.CommandEnabled(mcSize));
  AssertTrue('normal: Minimize', Frame.CommandEnabled(mcMinimize));
  AssertTrue('normal: Maximize', Frame.CommandEnabled(mcMaximize));
  Step('max 1');
  AssertTrue('maximized: Restore', Frame.CommandEnabled(mcRestore));
  AssertFalse('maximized: Move', Frame.CommandEnabled(mcMove));
  AssertFalse('maximized: Size', Frame.CommandEnabled(mcSize));
  AssertFalse('maximized: Maximize', Frame.CommandEnabled(mcMaximize));
  Step('min 1');
  AssertTrue('minimized: Restore', Frame.CommandEnabled(mcRestore));
  AssertFalse('minimized: Size', Frame.CommandEnabled(mcSize));
  AssertFalse('minimized: Minimize', Frame.CommandEnabled(mcMinimize));
  AssertTrue('minimized: Close', Frame.CommandEnabled(mcClose));
end;

{ ---- the area ---- }

procedure TMdiParityTests.ScrollBars_WhenAChildIsOutside;

  procedure SameBars(const AWhat: string);
  begin
    var Theirs := FWin.ScrollRanges;
    AssertEquals(AWhat + ': a horizontal bar', not Theirs.StartsWith('h:- '), Client.ContentWidth > Client.Width);
    AssertEquals(AWhat + ': a vertical bar', not Theirs.EndsWith('v:-'), Client.ContentHeight > Client.Height);
  end;

begin
  Start(800, 600);
  NewPairAt(10, 10, 300, 200);
  SameBars('all inside');
  NewPairAt(700, 500, 300, 200);
  SameBars('past the right and the bottom');
  FWin.Move(FWin[1], -100, -50, 300, 200);
  FForms[1].MdiFrame.SetBounds(-100, -50, 300, 200);
  SameBars('past the left and the top');
  FWin.Move(FWin[1], 100, 700, 300, 200);
  FForms[1].MdiFrame.SetBounds(100, 700, 300, 200);
  SameBars('past the bottom only');
  Step('max 1');
  SameBars('maximized: none');
end;

{ ---- long runs ---- }

procedure TMdiParityTests.Run_MixedSteps_StaySame;
begin
  Start(800, 600);
  Run(['new', 'new', 'new', 'new', 'new', 'act 2', 'max 2', 'next', 'prev', 'min 4', 'next', 'cascade', 'act 4',
    'sysres 4', 'tilev', 'del 4', 'max 0', 'new', 'next', 'min 1', 'min 2', 'next', 'next', 'icons', 'nor 1', 'del 0',
    'prev', 'sysmax 1', 'del 1', 'next']);
end;

procedure TMdiParityTests.Reference_TakesTheActiveWindowBack;
begin
  Start(800, 600);
  Run(['new', 'new', 'new']);
  { without its frame active, Windows minimizes the active child and leaves it active }
  var Asked := GetActiveWindow;
  SetActiveWindow(FMain.Handle);
  var First := FWin.Frame;
  AssertTrue('the frame has lost it', (Asked = FWin.Frame) and (GetActiveWindow <> FWin.Frame));
  Run(['min 2', 'next']);
  AssertTrue('Windows was not asked again', FWin.Frame = First);
end;

procedure TMdiParityTests.Reference_DisturbedOnce_IsAskedAgain;
begin
  Start(800, 600);
  Run(['new', 'new', 'new', 'min 0']);
  var First := FWin.Frame;
  { a child activated by nobody's step }
  SendMessageW(FWin[0], WM_CHILDACTIVATE, 0, 0);
  AssertTrue('disturbed', FWin.Signature <> OurSignature);
  Run(['icons', 'next']);
  AssertTrue('a new frame of Windows', FWin.Frame <> First);
end;

initialization
  RegisterTest(TMdiParityTests);
end.
