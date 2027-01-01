{ The close button of a TTabSet's tabs: a click, the middle button, Delete, a refusal, and what stays selected. }
unit TabSetCloseTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  Vcl.Controls,
  Vcl.UIAProvider,
  Vcl.TabStyleRenderer,
  Vcl.Tabs,
  Vcl.Forms;
{$ENDREGION}

type
  TTabSetCloseTests = class(TTestCase)
  private
    FHost: TForm;
    FTabs: TTabSet;
    FLog: string;
    FRefuse: Boolean;
    procedure Asked(Sender: TObject; ATabIndex: Integer; var AAllow: Boolean);
    procedure Closed(Sender: TObject; ATabIndex: Integer);
    procedure Changed(Sender: TObject; ANewIndex: Integer; var AAllow: Boolean);
    procedure Say(AGood: Boolean; const AText: string);
    { the captions, the selected one in brackets }
    function Shown: string;
    { the close button's place on the screen's side: the element UI Automation gives; empty when there is none }
    function CloseOf(AIndex: Integer): TRect;
    procedure Mouse(AMessage: Cardinal; const AAt: TPoint);
    procedure Press(AKey: Word);
    procedure Click(const AAt: TPoint);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Off_NothingCloses;
    procedure Click_ClosesThatTab;
    procedure Click_LetGoElsewhereKeeps;
    procedure Refused_Stays;
    procedure Selected_TheOneBefore;
    procedure Last_TellsNone;
    procedure Middle_And_Delete;
    procedure Disabled_HasNoButton;
    procedure Hover_ShowsIt;
    procedure Width_HasRoomForIt;
  end;

implementation

type
  TTabSetAccess = class(TTabSet);

procedure TTabSetCloseTests.SetUp;
begin
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(0, 0, 700, 200);
  FTabs := TTabSet.Create(FHost);
  FTabs.Parent := FHost;
  FTabs.SetBounds(0, 0, 600, 24);
  for var Name in ['one', 'two', 'three', 'four'] do
    FTabs.Items.Add(Name);
  FTabs.TabIndex := 1;
  FTabs.TabCloseStyle := tcsAll;
  FTabs.OnBeforeTabClose := Asked;
  FTabs.OnTabClose := Closed;
  FTabs.OnChange := Changed;
  FHost.Show;
  FLog := '';
end;

procedure TTabSetCloseTests.TearDown;
begin
  ReleaseCapture;
  FreeAndNil(FHost);
end;

procedure TTabSetCloseTests.Asked(Sender: TObject; ATabIndex: Integer; var AAllow: Boolean);
begin
  FLog := FLog + 'ask ' + FTabs.Items[ATabIndex].Caption + ' ';
  AAllow := not FRefuse;
end;

procedure TTabSetCloseTests.Closed(Sender: TObject; ATabIndex: Integer);
begin
  FLog := FLog + 'close ' + FTabs.Items[ATabIndex].Caption + ' ';
end;

procedure TTabSetCloseTests.Changed(Sender: TObject; ANewIndex: Integer; var AAllow: Boolean);
begin
  FLog := FLog + 'to ' + IntToStr(ANewIndex) + ' ';
end;

procedure TTabSetCloseTests.Say(AGood: Boolean; const AText: string);
begin
  AssertTrue(AText, AGood);
end;

function TTabSetCloseTests.Shown: string;
begin
  Result := '';
  for var I := 0 to FTabs.Items.Count - 1 do
    Result := Result + (if I = FTabs.TabIndex then '[' + FTabs.Items[I].Caption + '] ' else FTabs.Items[I].Caption + ' ');
  Result := Trim(Result);
end;

function TTabSetCloseTests.CloseOf(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  for var Element in TTabSetAccess(FTabs).UIAElements do
    if (Element.Role = urButton) and (Element.ParentId = AIndex) then
      Result := TRect.Create(FTabs.ScreenToClient(Element.Bounds.TopLeft), FTabs.ScreenToClient(Element.Bounds.BottomRight));
end;

procedure TTabSetCloseTests.Mouse(AMessage: Cardinal; const AAt: TPoint);
begin
  { the form's window takes the messages of its controls }
  var At := FTabs.ClientToScreen(AAt);
  Winapi.Windows.ScreenToClient(FHost.Handle, At);
  SendMessage(FHost.Handle, AMessage, 0, MakeLParam(Word(At.X), Word(At.Y)));
end;

procedure TTabSetCloseTests.Press(AKey: Word);
begin
  TTabSetAccess(FTabs).KeyDown(AKey, []);
end;

procedure TTabSetCloseTests.Click(const AAt: TPoint);
begin
  Mouse(WM_LBUTTONDOWN, AAt);
  Mouse(WM_LBUTTONUP, AAt);
end;

procedure TTabSetCloseTests.Off_NothingCloses;
begin
  var Place := CloseOf(2).CenterPoint;
  FTabs.TabCloseStyle := tcsNone;
  Say(CloseOf(2).IsEmpty, 'no button');
  Mouse(WM_MBUTTONDOWN, Place);
  Mouse(WM_MBUTTONUP, Place);
  Press(VK_DELETE);
  Say(Shown = 'one [two] three four', Shown);
end;

procedure TTabSetCloseTests.Click_ClosesThatTab;
begin
  Click(CloseOf(2).CenterPoint);
  Say(Shown = 'one [two] four', 'after the selected one: ' + Shown);
  Click(CloseOf(0).CenterPoint);
  Say(Shown = '[two] four', 'before it: ' + Shown);
  Say(FLog = 'ask three close three ask one close one ', 'the selection did not change: ' + FLog);
end;

procedure TTabSetCloseTests.Click_LetGoElsewhereKeeps;
begin
  Mouse(WM_LBUTTONDOWN, CloseOf(2).CenterPoint);
  Mouse(WM_LBUTTONUP, CloseOf(3).CenterPoint);
  Say((Shown = 'one [two] three four') and (FLog = ''), Shown + ' ' + FLog);
end;

procedure TTabSetCloseTests.Refused_Stays;
begin
  FRefuse := True;
  Click(CloseOf(1).CenterPoint);
  Say((Shown = 'one [two] three four') and (FLog = 'ask two '), Shown + ' ' + FLog);
end;

procedure TTabSetCloseTests.Selected_TheOneBefore;
begin
  Click(CloseOf(1).CenterPoint);
  Say((Shown = '[one] three four') and (FLog = 'ask two close two to 0 '), Shown + ' ' + FLog);
  FLog := '';
  Click(CloseOf(0).CenterPoint);
  Say((Shown = '[three] four') and (FLog = 'ask one close one to 0 '), Shown + ' ' + FLog);
end;

procedure TTabSetCloseTests.Last_TellsNone;
begin
  for var I := 1 to 4 do
    FTabs.CloseTab(0);
  Say((FTabs.Items.Count = 0) and (FTabs.TabIndex = -1), 'none left');
  Say(FLog.EndsWith('close four to -1 '), FLog);
  FTabs.CloseTab(0);
end;

procedure TTabSetCloseTests.Middle_And_Delete;
begin
  Mouse(WM_MBUTTONDOWN, CloseOf(3).CenterPoint);
  Say(Shown = 'one [two] three', 'middle: ' + Shown);
  Press(VK_DELETE);
  Say(Shown = '[one] three', 'Delete: ' + Shown);
end;

procedure TTabSetCloseTests.Disabled_HasNoButton;
begin
  var Place := CloseOf(2).CenterPoint;
  FTabs.Items[2].Enabled := False;
  Say(CloseOf(2).IsEmpty, 'a button on a disabled tab');
  Click(Place);
  Mouse(WM_MBUTTONDOWN, Place);
  Say(Shown = 'one [two] three four', Shown);
end;

procedure TTabSetCloseTests.Hover_ShowsIt;
begin
  var Place := CloseOf(2).CenterPoint;
  FTabs.TabCloseStyle := tcsActiveOrHover;
  Say(not CloseOf(1).IsEmpty and CloseOf(2).IsEmpty, 'only on the selected one');
  Mouse(WM_MOUSEMOVE, Place);
  Say(CloseOf(2).CenterPoint = Place, 'under the mouse, where it was');
  Click(Place);
  Say(Shown = 'one [two] four', Shown);
end;

procedure TTabSetCloseTests.Width_HasRoomForIt;
begin
  var Wide := FTabs.TotalWidth;
  FTabs.TabCloseStyle := tcsHover;
  Say(FTabs.TotalWidth = Wide, 'the width does not follow the mouse');
  FTabs.TabCloseStyle := tcsNone;
  Say(FTabs.TotalWidth <= Wide - 4 * 16, 'room for each button');
end;

initialization
  RegisterTest(TTabSetCloseTests);

end.
