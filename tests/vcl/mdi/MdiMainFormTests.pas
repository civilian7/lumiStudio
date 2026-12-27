/// <summary>
///   MDI through Application.MainForm, as Delphi code writes it (Application.MainForm.MDIChildCount), in a unit that uses
///   Vcl.Forms - whatever else it uses and in whatever order.
/// </summary>
unit MdiMainFormTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.Types,
  fpcunit,
  testregistry,
  Winapi.Windows,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Panel,
  Vcl.Forms;
{$ENDREGION}

type
  TMdiMainFormTests = class(TTestCase)
  private
    FMain: TForm;
    FPaints: Integer;
    { where the children are, at each paint of the area }
    FLayouts: TStringList;
    function Layout: string;
    procedure CountPaint(ASender: TObject; ACanvas: TD2DCanvas; var ADefaultDraw: Boolean);
    function  NewChild(const ACaption: string): TForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Children_AreTheMainForms;
    procedure Loop_OverTheChildren_AsDelphiCodeWritesIt;
    procedure Methods_ReachTheMainForm;
    procedure NoMdi_AnswersNoChildren;
    procedure NotAVclForm_AnswersNoChildren;
    procedure MainForm_KeepsItsType;
    procedure OwnMembers_OfTheForm_Win;
    procedure UsesOrder_DoesNotMatter;
    { ---- the area the children sit in (Delphi code asked ClientHandle for it) ---- }
    procedure Area_IsWhatTheDockedControlsLeave;
    procedure Area_OnTheScreen_IsInPixels;
    procedure Area_IsWhereAChildSits;
    procedure Area_WithoutMdi_IsEmpty;
    procedure Opening_SeveralChildren_ShowsOnlyTheLastLayout;
  end;

implementation

{$REGION 'uses'}
uses
  MdiMainFormUsesTests;
{$ENDREGION}

type
  { a main form that is no TCustomForm }
  TBareForm = class(TCustomWinForm);

  { a form with a member of the same name }
  TOwnCountForm = class(TForm)
  public
    function MDIChildCount: Integer;
  end;

function TOwnCountForm.MDIChildCount: Integer;
begin
  Result := 77;
end;

procedure TMdiMainFormTests.SetUp;
begin
  Application.Unattended := True;
  FMain := TForm.CreateNew(nil);
  FMain.FormStyle := fsMDIForm;
  FMain.SetBounds(0, 0, 800, 600);
  Application.SetMainForm(FMain);
  FMain.Show;
  Application.ProcessMessages;
end;

procedure TMdiMainFormTests.TearDown;
begin
  Application.SetMainForm(nil);
  FreeAndNil(FMain);
  FreeAndNil(FLayouts);
  Application.ProcessMessages;
end;

function TMdiMainFormTests.NewChild(const ACaption: string): TForm;
begin
  Result := TForm.CreateNew(FMain);
  Result.Caption := ACaption;
  Result.FormStyle := fsMDIChild;
end;

procedure TMdiMainFormTests.Children_AreTheMainForms;
begin
  AssertEquals('none yet', 0, Application.MainForm.MDIChildCount);
  AssertTrue('no active one yet', Application.MainForm.ActiveMDIChild = nil);

  var First := NewChild('first');
  var Second := NewChild('second');
  AssertEquals('count', 2, Application.MainForm.MDIChildCount);
  AssertTrue('[0] is the active one', Application.MainForm.MDIChildren[0] = Second);
  AssertTrue('[1]', Application.MainForm.MDIChildren[1] = First);
  AssertTrue('ActiveMDIChild', Application.MainForm.ActiveMDIChild = Second);
  AssertEquals('its members', 'second', Application.MainForm.ActiveMDIChild.Caption);
  AssertTrue('MdiClient', Application.MainForm.MdiClient = FMain.MdiClient);
end;

procedure TMdiMainFormTests.Loop_OverTheChildren_AsDelphiCodeWritesIt;
begin
  NewChild('a');
  NewChild('b');
  NewChild('c');
  { from the last: closing takes a child off the list }
  for var I := Application.MainForm.MDIChildCount - 1 downto 0 do
    if Application.MainForm.MDIChildren[I] is TForm then
      Application.MainForm.MDIChildren[I].Free;
  AssertEquals(0, Application.MainForm.MDIChildCount);

  with Application.MainForm do
    AssertEquals('in a with', 0, MDIChildCount);
end;

procedure TMdiMainFormTests.Methods_ReachTheMainForm;
begin
  var First := NewChild('first');
  var Second := NewChild('second');

  Application.MainForm.TileMode := tbVertical;
  AssertTrue('TileMode', FMain.TileMode = tbVertical);
  AssertTrue('TileMode read', Application.MainForm.TileMode = tbVertical);
  Application.MainForm.Tile;
  AssertEquals('Tile: side by side', First.Top, Second.Top);
  Application.MainForm.Cascade;
  AssertTrue('Cascade: stepped', First.Top <> Second.Top);

  Application.MainForm.Next;
  AssertTrue('Next', FMain.ActiveMDIChild = First);
  Application.MainForm.Previous;
  AssertTrue('Previous', FMain.ActiveMDIChild = Second);

  First.WindowState := wsMinimized;
  Application.MainForm.ArrangeIcons;
  AssertTrue('ArrangeIcons', First.WindowState = wsMinimized);
end;

procedure TMdiMainFormTests.NoMdi_AnswersNoChildren;
begin
  var Plain := TForm.CreateNew(nil);
  try
    Application.SetMainForm(Plain);
    AssertEquals(0, Application.MainForm.MDIChildCount);
    AssertTrue(Application.MainForm.ActiveMDIChild = nil);
    AssertTrue(Application.MainForm.MdiClient = nil);
    Application.MainForm.Cascade;
    Application.MainForm.Next;
  finally
    Application.SetMainForm(FMain);
    Plain.Free;
  end;
end;

procedure TMdiMainFormTests.NotAVclForm_AnswersNoChildren;
begin
  var Bare := TBareForm.CreateNew(nil);
  try
    Application.SetMainForm(Bare);
    AssertEquals(0, Application.MainForm.MDIChildCount);
    AssertTrue(Application.MainForm.ActiveMDIChild = nil);
    Application.MainForm.Tile;
    Application.MainForm.TileMode := tbVertical;
    AssertTrue(Application.MainForm.TileMode = tbHorizontal);

    var Said := '';
    try
      Application.MainForm.MDIChildren[0].Free;
    except
      on E: EListError do
        Said := E.Message;
    end;
    AssertTrue('MDIChildren[0] of none', Said <> '');
  finally
    Application.SetMainForm(FMain);
    Bare.Free;
  end;
end;

procedure TMdiMainFormTests.MainForm_KeepsItsType;
begin
  { what compiled before: assigned to and compared with these types }
  var Main: TWinForm := Application.MainForm;
  var Custom: TCustomWinForm := Application.MainForm;
  AssertTrue(Main = FMain);
  AssertTrue(Custom = Application.MainForm);
  AssertTrue(Application.MainForm = FMain);
  AssertTrue(Application.MainForm is TForm);
  AssertTrue(TForm(Application.MainForm) = FMain);
  { and what the form's other helpers give is still there }
  AssertFalse('AlphaBlend', Application.MainForm.AlphaBlend);
  AssertTrue('ClientToScreen', Application.MainForm.ClientToScreen(Point(0, 0)) = FMain.ClientToScreen(Point(0, 0)));
end;

procedure TMdiMainFormTests.OwnMembers_OfTheForm_Win;
begin
  var Own := TOwnCountForm.CreateNew(nil);
  try
    AssertEquals(77, Own.MDIChildCount);
  finally
    Own.Free;
  end;
end;

procedure TMdiMainFormTests.UsesOrder_DoesNotMatter;
begin
  NewChild('one');
  AssertEquals(1, MainFormChildCount);
end;

procedure TMdiMainFormTests.Area_IsWhatTheDockedControlsLeave;
begin
  var Panel := TPanel.Create(FMain);
  Panel.Parent := FMain;
  Panel.Align := alTop;
  Panel.Height := 40;
  var Side := TPanel.Create(FMain);
  Side.Parent := FMain;
  Side.Align := alLeft;
  Side.Width := 70;
  Application.ProcessMessages;

  var Area := FMain.MDIAreaRect;
  AssertTrue(Format('%d, %d - %d, %d', [Area.Left, Area.Top, Area.Right, Area.Bottom]),
    Area = Rect(70, 40, FMain.ClientWidth, FMain.ClientHeight));
  AssertTrue('through the application', Application.MainForm.MDIAreaRect = Area);

  { the whole of it, whatever is scrolled }
  NewChild('far').SetBounds(2000, 100, 300, 200);
  Application.ProcessMessages;
  AssertTrue('with scroll bars', FMain.MDIAreaRect = Area);
end;

procedure TMdiMainFormTests.Area_OnTheScreen_IsInPixels;
begin
  FMain.Zoom := 1.5;
  Application.ProcessMessages;
  var Area := FMain.MDIAreaRect;
  var Screen := FMain.MDIAreaScreenRect;
  AssertTrue('its corner', Screen.TopLeft = FMain.ClientToScreen(Area.TopLeft));
  AssertEquals('its width', Area.Width * FMain.Scale, Screen.Width, 1);
  AssertEquals('its height', Area.Height * FMain.Scale, Screen.Height, 1);
  AssertTrue('through the application', Application.MainForm.MDIAreaScreenRect = Screen);

  { the window's own numbers }
  var Window: TRect;
  Winapi.Windows.GetWindowRect(FMain.WindowHandle, Window);
  AssertTrue('inside the window', (Screen.Left >= Window.Left) and (Screen.Top >= Window.Top) and
    (Screen.Right <= Window.Right) and (Screen.Bottom <= Window.Bottom));
end;

procedure TMdiMainFormTests.Area_IsWhereAChildSits;
begin
  var Child := NewChild('child');
  Child.SetBounds(0, 0, 300, 200);
  AssertTrue('its frame at 0, 0 is at the corner of the area',
    Child.MdiFrame.ClientToScreen(Point(0, 0)) = FMain.MDIAreaScreenRect.TopLeft);
end;

procedure TMdiMainFormTests.Area_WithoutMdi_IsEmpty;
begin
  var Plain := TForm.CreateNew(nil);
  try
    AssertTrue(Plain.MDIAreaRect.IsEmpty);
    AssertTrue(Plain.MDIAreaScreenRect.IsEmpty);
  finally
    Plain.Free;
  end;
end;

function TMdiMainFormTests.Layout: string;
begin
  Result := '';
  for var I := 0 to FMain.MDIChildCount - 1 do
    Result := Result + Format('%d,%d ', [FMain.MDIChildren[I].Left, FMain.MDIChildren[I].Top]);
end;

procedure TMdiMainFormTests.CountPaint(ASender: TObject; ACanvas: TD2DCanvas; var ADefaultDraw: Boolean);
begin
  Inc(FPaints);
  if Assigned(FLayouts) then
    FLayouts.Add(Layout);
end;

procedure TMdiMainFormTests.Opening_SeveralChildren_ShowsOnlyTheLastLayout;
begin
  { what LockWindowUpdate(ClientHandle) around such code is for: here nothing is drawn before the handler
    returns, and every frame after it shows the children where they ended up }
  FMain.MdiClient.OnAfterPaint := CountPaint;
  Application.ProcessMessages;
  FPaints := 0;
  FLayouts := TStringList.Create;
  for var I := 1 to 5 do
    NewChild('child').SetBounds(I * 20, I * 20, 300, 200);
  FMain.Cascade;
  AssertEquals('while they are made', 0, FPaints);
  FMain.MdiClient.Invalidate;
  AssertEquals('Invalidate does not draw either', 0, FPaints);
  Application.ProcessMessages;
  FMain.MdiClient.OnAfterPaint := nil;
  AssertTrue('painted after it', FPaints > 0);
  for var Shown in FLayouts do
    AssertEquals('a frame shows', Layout, Shown);
end;

initialization
  RegisterTest(TMdiMainFormTests);

end.
