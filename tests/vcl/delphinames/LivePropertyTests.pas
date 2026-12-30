/// <summary>Small properties of forms and controls that used to be kept without a word: they do now what their names say.</summary>
unit LivePropertyTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Base.Controls,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Panel,
  Vcl.CheckControls,
  Vcl.RadioGroup,
  Vcl.FormFile,
  Vcl.FormFile.Design,
  Vcl.FormFile.Surface;
{$ENDREGION}

type
  TLivePropertyTests = class(TTestCase)
  private
    FForm: TForm;
    FAsked: Integer;
    FAnswer: Boolean;
    FGive: Integer;
    FMostWidth: Integer;
    procedure Ask(Sender: TObject; var NewWidth, NewHeight: Integer; var Resize: Boolean);
    procedure Limit(Sender: TObject; var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer);
    function NewPanel(AParent: TWinControl; AAlign: TAlign): TPanel;
    function WindowStyle: NativeInt;
      { how many points of the control's title are red (clRed), or dark (clBlack) }
    function TitlePoints(AControl: TCustomControl; AColor: TColor): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Control_CanResize_Refuses;
    procedure Control_CanResize_Changes;
    procedure Control_CanResize_SeesTheLimits;
    procedure Control_CanResize_IsNotAskedAboutAMove;
    procedure Form_CanResize_Refuses;
    procedure Form_CanResize_Changes;
    procedure Form_CanResize_WhileAnEdgeIsDragged;
    procedure Form_ConstrainedResize;
    procedure MdiChild_CanResize;
    procedure Padding_KeepsAlignedChildrenAway;
    procedure Padding_ThroughAnyClass;
    procedure Padding_IsCopied;
    procedure Padding_LeavesTheCaptionBarAtTheEdge;
    procedure Padding_FromAFormFile;
    procedure BorderIcons_AfterTheWindowIsMade;
    procedure BorderIcons_KeepAMaximizedWindowSo;
    { lumiKVM, 2026-12-30: the drawn caption bar showed all three buttons whatever was set }
    procedure BorderIcons_InTheDrawnCaptionBar;
    procedure BorderIcons_InAFormFile;
    procedure HelpKeyword_OfAForm;
    procedure GroupBox_TitleHasItsFont;
    procedure GroupBox_HeaderFontIsStillTheTitles;
  end;

implementation

type
  TLookAccess = class(TCustomControl);

procedure TLivePropertyTests.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  FAsked := 0;
  FAnswer := True;
  FGive := 0;
  FMostWidth := 0;
end;

procedure TLivePropertyTests.TearDown;
begin
  FForm.Free;
end;

procedure TLivePropertyTests.Ask(Sender: TObject; var NewWidth, NewHeight: Integer; var Resize: Boolean);
begin
  Inc(FAsked);
  Resize := FAnswer;
  if FGive > 0 then
    NewWidth := FGive
  else if FGive < 0 then
    FGive := -NewWidth;
end;

procedure TLivePropertyTests.Limit(Sender: TObject; var MinWidth, MinHeight, MaxWidth, MaxHeight: Integer);
begin
  if FMostWidth > 0 then
    MaxWidth := FMostWidth;
end;

function TLivePropertyTests.NewPanel(AParent: TWinControl; AAlign: TAlign): TPanel;
begin
  Result := TPanel.Create(FForm);
  Result.SetBounds(0, 0, 100, 40);
  Result.Parent := AParent;
  Result.Align := AAlign;
end;

function TLivePropertyTests.WindowStyle: NativeInt;
begin
  Result := GetWindowLongPtrW(FForm.Handle, GWL_STYLE);
end;

procedure TLivePropertyTests.Control_CanResize_Refuses;
begin
  var Panel := NewPanel(FForm, alNone);
  Panel.OnCanResize := Ask;
  FAnswer := False;
  Panel.Width := 200;
  Chk.AreEqual(1, FAsked);
  Chk.AreEqual(100, Integer(Panel.Width));
  Panel.SetBounds(10, 20, 300, 80);
  Chk.AreEqual(100, Integer(Panel.Width));
  Chk.AreEqual(40, Integer(Panel.Height));
  Chk.AreEqual(10, Integer(Panel.Left), 'it still moves');
end;

procedure TLivePropertyTests.Control_CanResize_Changes;
begin
  var Panel := NewPanel(FForm, alNone);
  Panel.OnCanResize := Ask;
  FGive := 120;
  Panel.Width := 200;
  Chk.AreEqual(120, Integer(Panel.Width));
  Chk.AreEqual(40, Integer(Panel.Height));
end;

procedure TLivePropertyTests.Control_CanResize_SeesTheLimits;
begin
  var Panel := NewPanel(FForm, alNone);
  Panel.Constraints.MaxWidth := 150;
  Panel.OnCanResize := Ask;
  FGive := -1;
  Panel.Width := 500;
  Chk.AreEqual(150, -FGive);
  Chk.AreEqual(150, Integer(Panel.Width));
end;

procedure TLivePropertyTests.Control_CanResize_IsNotAskedAboutAMove;
begin
  var Panel := NewPanel(FForm, alNone);
  Panel.OnCanResize := Ask;
  Panel.Left := 50;
  Panel.Width := 100;
  Chk.AreEqual(0, FAsked);
end;

procedure TLivePropertyTests.Form_CanResize_Refuses;
begin
  FForm.OnCanResize := Ask;
  FAnswer := False;
  FForm.Width := 500;
  Chk.AreEqual(400, Integer(FForm.Width), 'without a window');
  FForm.HandleNeeded;
  Chk.AreEqual(400, Integer(FForm.Width), 'made');
  FAsked := 0;
  FForm.Width := 500;
  Chk.AreEqual(1, FAsked, 'once');
  Chk.AreEqual(400, Integer(FForm.Width), 'with one');
  FAnswer := True;
  FAsked := 0;
  FForm.Width := 500;
  Chk.AreEqual(1, FAsked, 'once');
  Chk.AreEqual(500, Integer(FForm.Width), 'allowed');
end;

procedure TLivePropertyTests.Form_CanResize_Changes;
begin
  FForm.HandleNeeded;
  FForm.OnCanResize := Ask;
  FGive := 450;
  FForm.Width := 500;
  Chk.AreEqual(450, Integer(FForm.Width));
  var Client: TRect;
  GetClientRect(FForm.Handle, Client);
  Chk.AreEqual(Round(450 * FForm.Scale), Integer(Client.Right), 'its window too');
end;

{ what a drag of the frame does: Windows places the window itself }
procedure TLivePropertyTests.Form_CanResize_WhileAnEdgeIsDragged;
begin
  FForm.HandleNeeded;
  FForm.OnCanResize := Ask;
  var Before: TRect;
  GetWindowRect(FForm.Handle, Before);
  FAnswer := False;
  SetWindowPos(FForm.Handle, 0, Before.Left - 60, Before.Top, Before.Width + 60, Before.Height,
    SWP_NOZORDER or SWP_NOACTIVATE);
  var After: TRect;
  GetWindowRect(FForm.Handle, After);
  Chk.IsTrue(FAsked > 0, 'asked');
  Chk.AreEqual(Before.Width, After.Width);
  Chk.AreEqual(Before.Left, After.Left, 'the left edge refused: the window does not slide');

  FAnswer := True;
  SetWindowPos(FForm.Handle, 0, Before.Left - 60, Before.Top, Before.Width + 60, Before.Height,
    SWP_NOZORDER or SWP_NOACTIVATE);
  GetWindowRect(FForm.Handle, After);
  Chk.AreEqual(Before.Width + 60, After.Width, 'allowed');
end;

procedure TLivePropertyTests.Form_ConstrainedResize;
begin
  FForm.OnConstrainedResize := Limit;
  FMostWidth := 420;
  FForm.Width := 600;
  Chk.AreEqual(420, Integer(FForm.Width), 'without a window');
  FForm.HandleNeeded;
  FForm.Width := 700;
  Chk.AreEqual(420, Integer(FForm.Width), 'with one');
  SetWindowPos(FForm.Handle, 0, 0, 0, 3000, 400, SWP_NOMOVE or SWP_NOZORDER or SWP_NOACTIVATE);
  Chk.AreEqual(420, Integer(Round(FForm.Width)), 'the window is dragged');
  FMostWidth := 0;
  FForm.Width := 600;
  Chk.AreEqual(600, Integer(FForm.Width), 'no limit now');
end;

procedure TLivePropertyTests.MdiChild_CanResize;
begin
  FForm.SetBounds(0, 0, 800, 600);
  FForm.FormStyle := fsMDIForm;
  FForm.Show;
  var Child := TForm.CreateNew(FForm);
  Child.SetBounds(0, 0, 300, 200);
  Child.FormStyle := fsMDIChild;
  Child.Show;
  Chk.AreEqual(300, Integer(Child.Width));
  Child.OnCanResize := Ask;
  FAnswer := False;
  Child.Width := 350;
  Chk.AreEqual(300, Integer(Child.Width), 'refused');
  FAnswer := True;
  Child.Width := 350;
  Chk.AreEqual(350, Integer(Child.Width), 'allowed');
  FGive := 320;
  Child.Width := 400;
  Chk.AreEqual(320, Integer(Child.Width), 'changed');
  FGive := 0;
  Child.OnConstrainedResize := Limit;
  FMostWidth := 330;
  Child.Width := 500;
  Chk.AreEqual(330, Integer(Child.Width), 'limited');
end;

procedure TLivePropertyTests.Padding_KeepsAlignedChildrenAway;
begin
  var Panel := NewPanel(FForm, alClient);
  var Loose := NewPanel(FForm, alNone);
  Loose.SetBounds(5, 5, 50, 20);
  FForm.HandleNeeded;
  var Before := Panel.BoundsRect;
  FForm.Padding.SetBounds(10, 20, 30, 40);
  Chk.AreEqual(Before.Left + 10, Integer(Panel.Left));
  Chk.AreEqual(Before.Top + 20, Integer(Panel.Top));
  Chk.AreEqual(Before.Width - 40, Integer(Panel.Width));
  Chk.AreEqual(Before.Height - 60, Integer(Panel.Height));
  Chk.AreEqual(5, Integer(Loose.Left), 'not aligned: where it is');
end;

procedure TLivePropertyTests.Padding_ThroughAnyClass;
begin
  var Panel := NewPanel(FForm, alClient);
  TWinControl(FForm).Padding.Left := 15;
  Chk.AreEqual(15, Integer(Panel.Left));
  Chk.AreEqual(15, FForm.Padding.Left);
end;

procedure TLivePropertyTests.Padding_IsCopied;
begin
  var Mine := TPadding.Create;
  try
    Mine.Left := 12;
    FForm.Padding := Mine;
  finally
    Mine.Free;
  end;
  Chk.AreEqual(12, FForm.Padding.Left);
end;

procedure TLivePropertyTests.Padding_LeavesTheCaptionBarAtTheEdge;
begin
  var Frameless := TFramelessForm.CreateNew(nil);
  try
    Frameless.SetBounds(0, 0, 400, 300);
    Frameless.HandleNeeded;
    var Content := Frameless.ContentPanel;
    var Before := Content.BoundsRect;
    var Bar := Frameless.Controls[0];
    var BarBefore := Bar.BoundsRect;
    Frameless.Padding.SetBounds(10, 10, 10, 10);
    Chk.AreEqual(BarBefore.Left, Bar.BoundsRect.Left, 'left');
    Chk.AreEqual(BarBefore.Top, Bar.BoundsRect.Top, 'top');
    Chk.AreEqual(BarBefore.Right, Bar.BoundsRect.Right, 'right');
    Chk.AreEqual(Before.Left + 10, Content.BoundsRect.Left);
    Chk.AreEqual(Before.Top + 10, Content.BoundsRect.Top);
    Chk.AreEqual(Before.Bottom - 10, Content.BoundsRect.Bottom);
  finally
    Frameless.Free;
  end;
end;

procedure TLivePropertyTests.Padding_FromAFormFile;
begin
  LoadFormText(FForm, 'format 1' + #10 + 'form Host: TForm {' + #10 + 'Padding = {' + #10 + 'Left = 7' + #10 + '}' + #10 +
    'HelpKeyword = "orders"' + #10 + '}', 'padding.form');
  Chk.AreEqual(7, FForm.Padding.Left);
  Chk.AreEqual('orders', FForm.HelpKeyword);
end;

procedure TLivePropertyTests.BorderIcons_AfterTheWindowIsMade;
begin
  FForm.HandleNeeded;
  Chk.IsTrue(WindowStyle and WS_MAXIMIZEBOX <> 0, 'at first');
  FForm.BorderIcons := [biSystemMenu];
  Chk.IsTrue(WindowStyle and (WS_MAXIMIZEBOX or WS_MINIMIZEBOX) = 0, 'neither box');
  Chk.IsTrue(WindowStyle and WS_SYSMENU <> 0, 'the close button stays');
  FForm.BorderIcons := [biSystemMenu, biMinimize, biMaximize];
  Chk.IsTrue(WindowStyle and (WS_SYSMENU or WS_MAXIMIZEBOX or WS_MINIMIZEBOX) =
    WS_SYSMENU or WS_MAXIMIZEBOX or WS_MINIMIZEBOX, 'all again');
  Chk.AreEqual(400, Integer(FForm.Width), 'its size');
end;

procedure TLivePropertyTests.BorderIcons_KeepAMaximizedWindowSo;
begin
  FForm.Show;
  FForm.WindowState := wsMaximized;
  FForm.BorderIcons := [biSystemMenu, biMaximize];
  Chk.IsTrue(FForm.WindowState = wsMaximized);
  Chk.IsTrue(IsWindowVisible(FForm.Handle));
end;

function ButtonsOf(AForm: TFramelessForm): string;
begin
  Result := '';
  var Right := AForm.CaptionBar.ClientWidth;
  var Buttons := [AForm.CaptionBar.BtnClose, AForm.CaptionBar.BtnMaximize, AForm.CaptionBar.BtnMinimize];
  for var I := 0 to 2 do
    if Buttons[I].Visible then
    begin
      Result := Result + 'xOm'[I + 1];
      { no gap is left where another one was }
      Right := Right - Buttons[I].Width;
      Chk.AreEqual(Right, Buttons[I].Left, 'place of ' + 'xOm'[I + 1]);
    end;
end;

procedure TLivePropertyTests.BorderIcons_InTheDrawnCaptionBar;
begin
  var Main := TFramelessForm.CreateNew(nil);
  try
    Main.SetBounds(0, 0, 600, 300);
    Main.HandleNeeded;
    Chk.AreEqual('xOm', ButtonsOf(Main), 'at first');
    Main.BorderIcons := [biSystemMenu, biMinimize];
    Chk.AreEqual('xm', ButtonsOf(Main), 'no maximize');
    Main.BorderIcons := [biMinimize, biMaximize];
    Chk.AreEqual('', ButtonsOf(Main), 'no system menu, no button');
    Main.BorderIcons := [biSystemMenu, biMinimize, biMaximize];
    Chk.AreEqual('xOm', ButtonsOf(Main), 'all again');
    Main.BorderStyle := bsDialog;
    Chk.AreEqual('x', ButtonsOf(Main), 'a dialog''s');
    Main.BorderStyle := bsSingle;
    Chk.AreEqual('xOm', ButtonsOf(Main), 'single');

    { what the app hides itself stays hidden }
    Main.CaptionBar.BtnMaximize.Visible := False;
    Main.BorderIcons := [biSystemMenu, biMinimize, biMaximize];
    Main.Width := 700;
    Chk.AreEqual('xm', ButtonsOf(Main), 'the app''s own');
  finally
    Main.Free;
  end;
end;

procedure TLivePropertyTests.BorderIcons_InAFormFile;
begin
  var Main := TFramelessForm.CreateNew(nil);
  try
    LoadFormText(Main, 'format 1' + #10 + 'form Host: TFramelessForm {' + #10 + 'BorderStyle = bsSingle' + #10 +
      'BorderIcons = [biSystemMenu, biMinimize]' + #10 + '}', 'icons.form');
    Main.HandleNeeded;
    Chk.AreEqual('xm', ButtonsOf(Main));
  finally
    Main.Free;
  end;
end;

procedure TLivePropertyTests.HelpKeyword_OfAForm;
begin
  FForm.HelpKeyword := 'orders';
  Chk.AreEqual('orders', FForm.HelpKeyword);
  Chk.AreEqual('orders', TWinControl(FForm).HelpKeyword, 'as the help asks it');
  TWinControl(FForm).HelpKeyword := 'items';
  Chk.AreEqual('items', FForm.HelpKeyword);
end;

function TLivePropertyTests.TitlePoints(AControl: TCustomControl; AColor: TColor): Integer;
begin
  Result := 0;
  var Picture := TBitmap.Create;
  try
    Picture.PixelFormat := pf32bit;
    Picture.SetSize(FForm.Width, FForm.Height);
    FForm.HandleNeeded;
    FForm.PaintTo(Picture.Canvas, 0, 0);
    for var Y := AControl.Top to AControl.Top + 40 do
      for var X := AControl.Left + 4 to AControl.Left + AControl.Width - 4 do
      begin
        var Point := ColorToRGB(Picture.Canvas.Pixels[X, Y]);
        var Red := Point and $FF;
        var Green := (Point shr 8) and $FF;
        var Blue := (Point shr 16) and $FF;
        { not the colored edges of ClearType }
        var IsRed := (Red - Green > 60) and (Red - Blue > 60) and (Abs(Green - Blue) < 40);
        if (if AColor = clRed then IsRed else Red < 100) then
          Inc(Result);
      end;
  finally
    Picture.Free;
  end;
end;

procedure TLivePropertyTests.GroupBox_TitleHasItsFont;
begin
  for var Kind in [TCustomControl(TGroupBox.Create(FForm)), TRadioGroup.Create(FForm)] do
  begin
    Kind.Parent := FForm;
    Kind.SetBounds(10, 10, 300, 100);
    TLookAccess(Kind).Caption := 'WWWWWW';
    Chk.IsTrue(TitlePoints(Kind, clBlack) > 10, string(Kind.ClassName) + ' not set: the theme''s dark text');
    TLookAccess(Kind).Font.Color := clRed;
    Chk.AreEqual(0, TitlePoints(Kind, clBlack), string(Kind.ClassName) + ' red: no dark point left');
    var Small := TitlePoints(Kind, clRed);
    Chk.IsTrue(Small > 0, string(Kind.ClassName) + ' red');
    TLookAccess(Kind).Font.Size := 20;
    Chk.IsTrue(TitlePoints(Kind, clRed) > 2 * Small, string(Kind.ClassName) + ' size');
    Kind.Visible := False;
  end;
end;

procedure TLivePropertyTests.GroupBox_HeaderFontIsStillTheTitles;
begin
  var Box := TGroupBox.Create(FForm);
  Box.Parent := FForm;
  Box.SetBounds(10, 10, 300, 100);
  Box.Caption := 'WWWWWW';
  Box.Font.Color := clRed;
  Box.HeaderFont.Size := 20;
  var Before := TitlePoints(Box, clRed);
  Box.Font.Size := 7;
  Chk.IsTrue(TitlePoints(Box, clRed) > Before div 2, 'the title keeps HeaderFont''s size');
end;

initialization
  RegisterTest(TLivePropertyTests);

end.
