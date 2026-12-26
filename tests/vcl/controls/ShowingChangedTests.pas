{ CM_SHOWINGCHANGED: once each time a control really shows or hides - its own Visible, its parents', its window's -, the
  controls inside it first (Delphi 13's order), after the change. }
unit ShowingChangedTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Diagnostics,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.PageControl,
  Vcl.Panel,
  Vcl.Forms;
{$ENDREGION}

type
  TShowingChangedTests = class(TTestCase)
  private
    FForm: TForm;
    FOuter, FInner, FDeep, FSide: TPanel;
    function NewPanel(AParent: TWinControl; const AName: string): TPanel;
    function Heard: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Built_BeforeTheFormShows_IsSilent;
    procedure FormShow_ChildrenFirst_BeforeOnShow;
    procedure FormHide_And_Close;
    procedure ParentHides_And_Shows;
    procedure HiddenInside_IsPassedBy;
    procedure Parent_AttachedAndDetached;
    procedure Parent_BothShown_IsSilent;
    procedure Attached_ToAHiddenParent;
    procedure Tabs_TellTheirPages;
    procedure Minimized_IsSilent;
    procedure Freed_IsSilent;
    procedure Handler_AddsAndFrees;
    procedure Handler_HidesItsParent;
    procedure Handler_FreesItself;
    procedure ManyControls_AreQuick;
  end;

implementation

type
  TStep = procedure of object;
  TListeningPanel = class(TPanel)
  public
    NextStep: TStep;
    procedure AddBrother;
    procedure FreeBrother;
    procedure HideParent;
    procedure FreeSelf;
  private
    procedure CMShowingChanged(var AMessage: TMessage); message CM_SHOWINGCHANGED;
  end;

  TListeningForm = class(TForm)
  private
    procedure Shown(ASender: TObject);
    procedure CMShowingChanged(var AMessage: TMessage); message CM_SHOWINGCHANGED;
  end;

var
  Log: string;
  Count: Integer;
  Brother: TPanel;

procedure Note(const AText: string);
begin
  Log := Log + (if Log = '' then '' else ' ') + AText;
end;

{ ---- TListeningPanel ---- }

procedure TListeningPanel.CMShowingChanged(var AMessage: TMessage);
begin
  inherited;
  Inc(Count);
  if Name <> '' then
    Note((if Showing then '+' else '-') + Name);
  var Action := NextStep;
  NextStep := nil;
  if Assigned(Action) then
    Action();
end;

procedure TListeningPanel.AddBrother;
begin
  Brother := TListeningPanel.Create(Owner);
  Brother.Name := 'New';
  Brother.Parent := Parent;
end;

procedure TListeningPanel.FreeBrother;
begin
  FreeAndNil(Brother);
end;

procedure TListeningPanel.HideParent;
begin
  Parent.Visible := False;
end;

procedure TListeningPanel.FreeSelf;
begin
  Free;
end;

{ ---- TListeningForm ---- }

procedure TListeningForm.Shown(ASender: TObject);
begin
  Note('OnShow');
end;

procedure TListeningForm.CMShowingChanged(var AMessage: TMessage);
begin
  inherited;
  Note((if Showing then '+' else '-') + 'Form');
end;

{ ---- TShowingChangedTests ---- }

function TShowingChangedTests.NewPanel(AParent: TWinControl; const AName: string): TPanel;
begin
  Result := TListeningPanel.Create(FForm);
  Result.Name := AName;
  Result.Parent := AParent;
end;

function TShowingChangedTests.Heard: string;
begin
  Result := Log;
  Log := '';
end;

procedure TShowingChangedTests.SetUp;
begin
  Log := '';
  FForm := TListeningForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 300, 200);
  FForm.OnShow := TListeningForm(FForm).Shown;
  FOuter := NewPanel(FForm, 'A');
  FInner := NewPanel(FOuter, 'B');
  FDeep := NewPanel(FInner, 'C');
  FSide := NewPanel(FOuter, 'D');
end;

procedure TShowingChangedTests.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TShowingChangedTests.Built_BeforeTheFormShows_IsSilent;
begin
  FOuter.Visible := False;
  FOuter.Visible := True;
  Chk.AreEqual('', Heard);
end;

procedure TShowingChangedTests.FormShow_ChildrenFirst_BeforeOnShow;
begin
  FForm.Show;
  Chk.AreEqual('+C +B +D +A +Form OnShow', Heard);
end;

procedure TShowingChangedTests.FormHide_And_Close;
begin
  FForm.Show;
  Heard;
  FForm.Hide;
  Chk.AreEqual('-C -B -D -A -Form', Heard);
  FForm.Show;
  Heard;
  FForm.Close;
  Application.ProcessMessages;
  Chk.AreEqual('-C -B -D -A -Form', Heard);
end;

procedure TShowingChangedTests.ParentHides_And_Shows;
begin
  FForm.Show;
  Heard;
  FOuter.Visible := False;
  Chk.AreEqual('-C -B -D -A', Heard);
  FOuter.Visible := True;
  Chk.AreEqual('+C +B +D +A', Heard);
  FOuter.Visible := True;
  Chk.AreEqual('', Heard);
end;

{ hidden itself, or in a hidden one: nothing changes for it }
procedure TShowingChangedTests.HiddenInside_IsPassedBy;
begin
  FForm.Show;
  FInner.Visible := False;
  Heard;
  FOuter.Visible := False;
  Chk.AreEqual('-D -A', Heard);
  FInner.Visible := True;
  Chk.AreEqual('', Heard);
  FOuter.Visible := True;
  Chk.AreEqual('+C +B +D +A', Heard);
end;

procedure TShowingChangedTests.Parent_AttachedAndDetached;
begin
  FForm.Show;
  Heard;
  FInner.Parent := nil;
  Chk.AreEqual('-C -B', Heard);
  FInner.Parent := FOuter;
  Chk.AreEqual('+C +B', Heard);
end;

procedure TShowingChangedTests.Parent_BothShown_IsSilent;
begin
  FForm.Show;
  Heard;
  FInner.Parent := FSide;
  Chk.AreEqual('', Heard);
end;

procedure TShowingChangedTests.Attached_ToAHiddenParent;
begin
  FForm.Show;
  FSide.Visible := False;
  Heard;
  FInner.Parent := FSide;
  Chk.AreEqual('-C -B', Heard);
  FSide.Visible := True;
  Chk.AreEqual('+C +B +D', Heard);
end;

procedure TShowingChangedTests.Tabs_TellTheirPages;
begin
  FForm.Show;
  var Pages := TPageControl.Create(FForm);
  Pages.Parent := FForm;
  var First := Pages.AddTab('one');
  var Second := Pages.AddTab('two');
  Pages.ActivePage := First;
  Heard;
  NewPanel(First, 'P1');
  Chk.AreEqual('+P1', Heard, 'on the page in front');
  NewPanel(Second, 'P2');
  Chk.AreEqual('', Heard, 'on the one behind');
  Pages.ActivePage := Second;
  var Switched := Heard;
  Chk.IsTrue((Switched = '-P1 +P2') or (Switched = '+P2 -P1'), Switched);
  Pages.ActivePage := First;
  Switched := Heard;
  Chk.IsTrue((Switched = '-P2 +P1') or (Switched = '+P1 -P2'), Switched);
end;

procedure TShowingChangedTests.Minimized_IsSilent;
begin
  FForm.Show;
  Heard;
  FForm.WindowState := wsMinimized;
  FForm.WindowState := wsNormal;
  Chk.AreEqual('', Heard);
end;

procedure TShowingChangedTests.Freed_IsSilent;
begin
  FForm.Show;
  Heard;
  FreeAndNil(FInner);
  FreeAndNil(FForm);
  Chk.AreEqual('', Heard);
end;

procedure TShowingChangedTests.Handler_AddsAndFrees;
begin
  FForm.Show;
  FOuter.Visible := False;
  Heard;
  TListeningPanel(FInner).NextStep := TListeningPanel(FInner).AddBrother;
  FOuter.Visible := True;
  Chk.AreEqual('+C +B +New +D +A', Heard, 'one added');
  TListeningPanel(FInner).NextStep := TListeningPanel(FInner).FreeBrother;
  FOuter.Visible := False;
  Chk.AreEqual('-C -B -D -A', Heard, 'one freed');
end;

procedure TShowingChangedTests.Handler_HidesItsParent;
begin
  FForm.Show;
  FOuter.Visible := False;
  Heard;
  TListeningPanel(FDeep).NextStep := TListeningPanel(FDeep).HideParent;
  FOuter.Visible := True;
  Chk.AreEqual('+C -C +D +A', Heard);
end;

procedure TShowingChangedTests.Handler_FreesItself;
begin
  FForm.Show;
  Heard;
  TListeningPanel(FInner).NextStep := TListeningPanel(FInner).FreeSelf;
  FOuter.Visible := False;
  Chk.AreEqual('-C -B -D -A', Heard);
end;

procedure TShowingChangedTests.ManyControls_AreQuick;
begin
  FForm.Show;
  var Page := NewPanel(FForm, '');
  for var I := 1 to 50 do
  begin
    var Row := NewPanel(Page, '');
    for var J := 1 to 100 do
      NewPanel(Row, '');
  end;
  Count := 0;
  var Watch := TStopwatch.StartNew;
  for var I := 1 to 20 do
    Page.Visible := not Page.Visible;
  Watch.Stop;
  Chk.AreEqual(20 * 5051, Count, 'each one told once a change');
  Writeln('  5051 controls: ', Watch.Elapsed.TotalMilliseconds / 20:0:3, ' ms a change');
  Chk.IsTrue(Watch.ElapsedMilliseconds < 2000, IntToStr(Watch.ElapsedMilliseconds) + ' ms');
end;

initialization
  RegisterTest(TShowingChangedTests);

end.
