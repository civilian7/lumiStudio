/// <summary>Members a Delphi unit that derives from a standard control uses, and what they have to do here.</summary>
unit ControlNamesTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.Imaging.jpeg,
  Vcl.Svg,
  Vcl.WinForms,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls,
  Vcl.ExtCtrls,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.Buttons,
  Vcl.ButtonTypes,
  Vcl.Panel,
  Vcl.WinXCtrls,
  Vcl.KeyCaptureEdit,
  Vcl.Menus,
  Vcl.Bar,
  Vcl.TabControl,
  Vcl.PageControl,
  Vcl.Themes;
{$ENDREGION}

type
  TChildPainter = class(TCustomControl)
  private
    FState: TControlState;
  protected
    procedure Paint; override;
  public
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
  end;

  TPagesAccess = class(TPageControl);

  TControlNamesTests = class(TTestCase)
  private
    FForm: TForm;
    FTold: string;
    FIsRefusing: Boolean;
    procedure Changing(Sender: TObject; var AllowChange: Boolean);
    procedure Changed(Sender: TObject);
    procedure TabChanged(Sender: TObject; NewIndex: Integer);
    procedure Clicked(Sender: TObject);
    function NewPages: TPageControl;
    function Shot(AControl: TCustomWinControl): TBitmap;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    { TPageControl showed its ancestor's OnChange and never called it (2026-12-27) }
    procedure PageChange_IsTheUsers;
    procedure PageChanging_Refuses;
    procedure PageTabs_HaveDelphisSizes;
    procedure ControlState_FollowsTheButton;
    procedure ControlState_WhileItIsCopied;
  end;

implementation

procedure TChildPainter.Paint;
begin
  FState := ControlState;
end;

procedure TChildPainter.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited;
  FState := ControlState;
end;

{ TControlNamesTests }

procedure TControlNamesTests.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 500, 400);
  FTold := '';
  FIsRefusing := False;
end;

procedure TControlNamesTests.TearDown;
begin
  FForm.Free;
end;

procedure TControlNamesTests.Changing(Sender: TObject; var AllowChange: Boolean);
begin
  FTold := FTold + 'ask ';
  AllowChange := not FIsRefusing;
end;

procedure TControlNamesTests.Changed(Sender: TObject);
begin
  FTold := FTold + 'change ';
end;

procedure TControlNamesTests.TabChanged(Sender: TObject; NewIndex: Integer);
begin
  FTold := FTold + 'tab ';
end;

procedure TControlNamesTests.Clicked(Sender: TObject);
begin
  FTold := FTold + 'click ';
end;

function TControlNamesTests.NewPages: TPageControl;
begin
  Result := TPageControl.Create(FForm);
  Result.Parent := FForm;
  Result.SetBounds(0, 0, 400, 300);
  Result.AddTab('one');
  Result.AddTab('two');
  Result.ActiveTabIndex := 0;
  FForm.HandleNeeded;
end;

function TControlNamesTests.Shot(AControl: TCustomWinControl): TBitmap;
begin
  FForm.HandleNeeded;
  Result := TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(AControl.Width, AControl.Height);
  AControl.PaintTo(Result.Canvas, 0, 0);
end;

procedure Press(AControl: TPagesAccess; ATab: Integer);
begin
  var Spot := AControl.TabRect(ATab).CenterPoint;
  AControl.MouseDown(mbLeft, [ssLeft], Spot.X, Spot.Y);
  AControl.MouseUp(mbLeft, [], Spot.X, Spot.Y);
end;

procedure TControlNamesTests.PageChange_IsTheUsers;
begin
  var Pages := NewPages;
  Pages.OnChanging := Changing;
  Pages.OnChange := Changed;
  Pages.OnTabChange := TabChanged;

  Press(TPagesAccess(Pages), 1);
  Chk.AreEqual(1, Pages.ActiveTabIndex, 'a click');
  Chk.AreEqual('ask tab change ', FTold, 'each once');

  FTold := '';
  Press(TPagesAccess(Pages), 1);
  Chk.AreEqual('', FTold, 'the same tab again');

  Pages.ActiveTabIndex := 0;
  Chk.AreEqual('tab ', FTold, 'from code, as Delphi: no OnChange');
end;

procedure TControlNamesTests.PageChanging_Refuses;
begin
  var Pages := NewPages;
  Pages.OnChanging := Changing;
  Pages.OnChange := Changed;
  FIsRefusing := True;
  Press(TPagesAccess(Pages), 1);
  Chk.AreEqual(0, Pages.ActiveTabIndex, 'it stays');
  Chk.AreEqual('ask ', FTold, 'asked only');
end;

procedure TControlNamesTests.PageTabs_HaveDelphisSizes;
begin
  var Pages := NewPages;
  var Usual := Pages.TabHeight;
  var Fitting := Pages.TabRect(0).Width;
  Pages.TabHeight := Usual + 12;
  Chk.AreEqual(Usual + 12, Pages.TabBarHeight, 'TabHeight');
  Pages.TabHeight := 0;
  Chk.AreEqual(Usual, Pages.TabHeight, '0 is the usual');

  Pages.TabWidth := 150;
  Chk.AreEqual(150, Pages.TabRect(0).Width, 'TabWidth');
  Chk.AreEqual(150, Pages.TabRect(1).Width, 'of each');
  Pages.TabWidth := 0;
  Chk.AreEqual(Fitting, Pages.TabRect(0).Width, '0 fits the text');
end;

procedure TControlNamesTests.ControlState_FollowsTheButton;
begin
  var Host := TChildPainter.Create(FForm);
  Host.Parent := FForm;
  Host.SetBounds(0, 0, 100, 100);
  Host.OnClick := Clicked;
  FForm.Show;
  SendMessage(FForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(20, 20));
  Chk.IsTrue([csLButtonDown, csClicked] <= Host.FState, 'down');
  var Plain: TControl := Host;
  Chk.IsTrue(csLButtonDown in Plain.ControlState, 'of a TControl');
  SendMessage(FForm.Handle, WM_LBUTTONUP, 0, MakeLParam(20, 20));
  Chk.IsTrue(Host.ControlState * [csLButtonDown, csClicked] = [], 'up');
  Chk.AreEqual('click ', FTold, 'a click');

  FTold := '';
  SendMessage(FForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(20, 20));
  Host.ControlState := Host.ControlState - [csClicked];
  SendMessage(FForm.Handle, WM_LBUTTONUP, 0, MakeLParam(20, 20));
  Chk.AreEqual('', FTold, 'csClicked taken out: none');
end;

procedure TControlNamesTests.ControlState_WhileItIsCopied;
begin
  var Host := TChildPainter.Create(FForm);
  Host.Parent := FForm;
  Host.SetBounds(0, 0, 100, 100);
  Host.ControlStyle := Host.ControlStyle + [csReplicatable];
  Shot(Host).Free;
  Chk.IsTrue(csPaintCopy in Host.FState, 'while it is drawn');
  Chk.IsFalse(csPaintCopy in Host.ControlState, 'not after');
  Host.ControlStyle := Host.ControlStyle - [csReplicatable];
  Shot(Host).Free;
  Chk.IsFalse(csPaintCopy in Host.FState, 'only one that says so');
end;

initialization
  RegisterTest(TControlNamesTests);

end.
