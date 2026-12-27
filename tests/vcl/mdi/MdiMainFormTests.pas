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
  Vcl.Forms;
{$ENDREGION}

type
  TMdiMainFormTests = class(TTestCase)
  private
    FMain: TForm;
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

initialization
  RegisterTest(TMdiMainFormTests);

end.
