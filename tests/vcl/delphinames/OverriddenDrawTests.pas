/// <summary>What old code draws itself: a label's text (DoDrawText), a tab (OnDrawTab, CN_DRAWITEM); and small names.</summary>
unit OverriddenDrawTests;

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
  Vcl.Controls,
  Vcl.Labels,
  Vcl.Panel,
  Vcl.TabControl,
  Vcl.Forms;
{$ENDREGION}

type
  TOverriddenDrawTests = class(TTestCase)
  private
    FForm: TForm;
    FTabs: string;
    procedure DrawTab(Control: TCustomTabControl; TabIndex: Integer; const Rect: TRect; Active: Boolean);
    { the points of AControl, painted on yellow, that are AColor }
    function Points(AControl: TCustomWinControl; AColor: TColor): Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure LabelText_IsAsked;
    procedure DoDrawText_DrawsTheLabel;
    procedure DoDrawText_LetsTheGroundThrough;
    procedure DoDrawText_InheritedDrawsTheText;
    procedure DoDrawText_Measures;
    procedure CanvasHandle_HasTheFont;
    { WM_PAINT did not come to a control that paints with GDI, and PaintHandler was not there (2026-12-27) }
    procedure PaintHandler_Paints;
    procedure PaintHandler_WithTheControlsOwnBuffer;
    procedure Tabs_AreDrawnByTheApplication;
    procedure Tabs_ByTheMessage;
    procedure MoveWindowOrg_Moves;
    procedure ControlList_IsTold;
  end;

implementation

const
  Ground = TColor($0000FFFF);

type
  TNamedLabel = class(TCustomLabel)
  protected
    function GetLabelText: string; override;
  end;

  { the block and the text old code draws }
  TBlockLabel = class(TCustomLabel)
  protected
    procedure DoDrawText(var Rect: TRect; Flags: Longint); override;
  end;

  { the usual one: changes something and lets the label do the rest }
  TPassingLabel = class(TCustomLabel)
  protected
    procedure DoDrawText(var Rect: TRect; Flags: Longint); override;
  end;

  TMessageTabs = class(TTabControl)
  private
    FSeen: Integer;
    procedure CNDrawItem(var Message: TWMDrawItem); message CN_DRAWITEM;
  end;

  TListPanel = class(TPanel)
  private
    FTold: string;
    procedure CMControlListChange(var Message: TCMControlListChange); message CM_CONTROLLISTCHANGE;
  end;

  { old code that handles WM_PAINT: the control paints, then something is drawn over it }
  TPaintingKind = (pkPasses, pkOwnBuffer, pkOwnWindow);

  TPaintingControl = class(TCustomControl)
  private
    FKind: TPaintingKind;
    FPainted: Integer;
    procedure WMPaint(var Message: TWMPaint); message WM_PAINT;
  protected
    procedure Paint; override;
    function PaintsWithGdi: Boolean; override;
  end;

function TNamedLabel.GetLabelText: string;
begin
  Result := 'Name: ' + Caption;
end;

procedure TBlockLabel.DoDrawText(var Rect: TRect; Flags: Longint);
begin
  if Flags and DT_CALCRECT <> 0 then
  begin
    Rect.Right := Rect.Left + 40;
    Rect.Bottom := Rect.Top + 20;
    Exit;
  end;
  var Block := System.Types.Rect(Rect.Left, Rect.Top, Rect.Left + 10, Rect.Top + 10);
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := clRed;
  Canvas.FillRect(Block);
end;

procedure TPassingLabel.DoDrawText(var Rect: TRect; Flags: Longint);
begin
  Rect.Offset(2, 0);
  inherited DoDrawText(Rect, Flags);
end;

procedure TMessageTabs.CNDrawItem(var Message: TWMDrawItem);
begin
  Inc(FSeen);
  var Brush := CreateSolidBrush($00FF0000);
  FillRect(Message.DrawItemStruct^.hDC, Message.DrawItemStruct^.rcItem, Brush);
  DeleteObject(Brush);
  Message.Result := 1;
end;

procedure TListPanel.CMControlListChange(var Message: TCMControlListChange);
begin
  inherited;
  if Message.Inserting then
    FTold := FTold + '+' + Message.Control.Name
  else
    FTold := FTold + '-';
end;

function TPaintingControl.PaintsWithGdi: Boolean;
begin
  Result := True;
end;

procedure TPaintingControl.Paint;
begin
  Inc(FPainted);
  Canvas.Brush.Color := clBlue;
  Canvas.FillRect(ClientRect);
end;

procedure TPaintingControl.WMPaint(var Message: TWMPaint);
var
  Info: TPaintStruct;
begin
  if FKind = pkOwnWindow then
  begin
    BeginPaint(Handle, Info);
    EndPaint(Handle, Info);
    Exit;
  end;

  if FDoubleBuffered and (FKind = pkOwnBuffer) then
  begin
    { a picture of its own, put onto the DC it was given }
    var Buffer := TBitmap.Create;
    try
      Buffer.SetSize(Width, Height);
      var Target := Message.DC;
      Message.DC := Buffer.Canvas.Handle;
      PaintHandler(Message);
      Message.DC := Target;
      BitBlt(Target, 0, 0, Width, Height, Buffer.Canvas.Handle, 0, 0, SRCCOPY);
    finally
      Buffer.Free;
    end;
  end
  else
    PaintHandler(Message);

  var Brush := CreateSolidBrush(ColorToRGB(clRed));
  Winapi.Windows.FillRect(Message.DC, Rect(0, 0, 10, 10), Brush);
  DeleteObject(Brush);
end;

procedure TOverriddenDrawTests.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  FForm.HandleNeeded;
  FTabs := '';
end;

procedure TOverriddenDrawTests.TearDown;
begin
  FForm.Free;
end;

function TOverriddenDrawTests.Points(AControl: TCustomWinControl; AColor: TColor): Integer;
begin
  Result := 0;
  var Drawn := TBitmap.Create;
  try
    Drawn.PixelFormat := pf32bit;
    Drawn.SetSize(AControl.Width, AControl.Height);
    Drawn.Canvas.Brush.Color := Ground;
    Drawn.Canvas.FillRect(Rect(0, 0, Drawn.Width, Drawn.Height));
    AControl.PaintTo(Drawn.Canvas, 0, 0);
    for var Y := 0 to Drawn.Height - 1 do
      for var X := 0 to Drawn.Width - 1 do
        if Drawn.Canvas.Pixels[X, Y] = AColor then
          Inc(Result);
  finally
    Drawn.Free;
  end;
end;

procedure TOverriddenDrawTests.LabelText_IsAsked;
begin
  var Plain := TLabel.Create(FForm);
  Plain.Parent := FForm;
  Plain.Caption := 'Kim';
  var Named := TNamedLabel.Create(FForm);
  Named.Parent := FForm;
  Named.Caption := 'Kim';
  Chk.IsTrue(Named.Width > Plain.Width + 20, Format('as wide as its text: %d, %d', [Named.Width, Plain.Width]));
  Chk.AreEqual('Name: Kim', Named.UIAName, 'read by a screen reader');
end;

procedure TOverriddenDrawTests.DoDrawText_DrawsTheLabel;
begin
  var Block := TBlockLabel.Create(FForm);
  Block.Parent := FForm;
  Block.AutoSize := False;
  Block.SetBounds(0, 0, 60, 20);
  Block.Caption := 'x';
  Chk.AreEqual(100, Points(Block, clRed), 'the block of 10 by 10');
end;

procedure TOverriddenDrawTests.DoDrawText_LetsTheGroundThrough;
begin
  var Block := TBlockLabel.Create(FForm);
  Block.Parent := FForm;
  Block.AutoSize := False;
  Block.SetBounds(0, 0, 60, 20);
  Block.Caption := 'x';
  Block.Transparent := True;
  Chk.AreEqual(100, Points(Block, clRed), 'the block');
  Chk.AreEqual(60 * 20 - 100, Points(Block, Ground), 'and the ground around it');
end;

procedure TOverriddenDrawTests.DoDrawText_InheritedDrawsTheText;
begin
  var Passing := TPassingLabel.Create(FForm);
  Passing.Parent := FForm;
  Passing.AutoSize := False;
  Passing.SetBounds(0, 0, 120, 30);
  Passing.Transparent := True;
  Passing.Caption := '';
  Chk.AreEqual(120 * 30, Points(Passing, Ground), 'no text, nothing drawn');
  Passing.Caption := 'Drawn text';
  var Bare := Points(Passing, Ground);
  Chk.IsTrue((Bare < 120 * 30 - 100) and (Bare > 120 * 30 div 2), Format('letters on the ground: %d', [Bare]));
end;

procedure TOverriddenDrawTests.DoDrawText_Measures;
begin
  var Block := TBlockLabel.Create(FForm);
  Block.Parent := FForm;
  Block.Caption := 'a long caption that is wider than the block';
  Chk.AreEqual(40, Block.Width, 'width');
  Chk.AreEqual(20, Block.Height, 'height');
end;

procedure TOverriddenDrawTests.CanvasHandle_HasTheFont;
begin
  var Drawn := TBitmap.Create;
  try
    Drawn.SetSize(10, 10);
    Drawn.Canvas.Selecting := True;
    Drawn.Canvas.Font.Color := clRed;
    Chk.AreEqual(Integer(clRed), Integer(GetTextColor(Drawn.Canvas.Handle)), 'the color set');
    Drawn.Canvas.Font.Color := clBlue;
    Chk.AreEqual(Integer(clBlue), Integer(GetTextColor(Drawn.Canvas.Handle)), 'changed');
    SetTextColor(Drawn.Canvas.Handle, $123456);
    Chk.AreEqual($123456, Integer(GetTextColor(Drawn.Canvas.Handle)), 'what the caller sets stays');
  finally
    Drawn.Free;
  end;
end;

procedure TOverriddenDrawTests.PaintHandler_Paints;
begin
  var Painting := TPaintingControl.Create(FForm);
  Painting.Parent := FForm;
  Painting.SetBounds(0, 0, 40, 30);
  Chk.AreEqual(100, Points(Painting, clRed), 'what the handler adds');
  Chk.AreEqual(1, Painting.FPainted, 'painted once');
  Chk.AreEqual(40 * 30 - 100, Points(Painting, clBlue), 'over what Paint draws');
  { it only paints on its own window: Paint is shown as before }
  Painting.FKind := pkOwnWindow;
  Chk.AreEqual(40 * 30, Points(Painting, clBlue), 'BeginPaint has nothing');
end;

procedure TOverriddenDrawTests.PaintHandler_WithTheControlsOwnBuffer;
begin
  var Painting := TPaintingControl.Create(FForm);
  Painting.Parent := FForm;
  Painting.SetBounds(0, 0, 40, 30);
  Painting.FKind := pkOwnBuffer;
  Painting.DoubleBuffered := True;
  Chk.AreEqual(40 * 30 - 100, Points(Painting, clBlue), 'the picture');
  Chk.AreEqual(1, Painting.FPainted, 'painted once');
  Chk.AreEqual(100, Points(Painting, clRed), 'and what the handler adds after it');
end;

procedure TOverriddenDrawTests.DrawTab(Control: TCustomTabControl; TabIndex: Integer; const Rect: TRect; Active: Boolean);
begin
  FTabs := FTabs + IntToStr(TabIndex) + (if Active then '*' else ' ');
  Control.Canvas.Brush.Color := if Active then clRed else clBlue;
  Control.Canvas.FillRect(Rect);
end;

procedure TOverriddenDrawTests.Tabs_AreDrawnByTheApplication;
begin
  var Tabs := TTabControl.Create(FForm);
  Tabs.Parent := FForm;
  Tabs.SetBounds(0, 0, 300, 100);

  Tabs.Tabs.Add('one');
  Tabs.Tabs.Add('two');
  Tabs.Tabs.Add('three');
  Tabs.TabIndex := 1;
  Tabs.OnDrawTab := DrawTab;
  Chk.AreEqual(0, Points(Tabs, clRed), 'not asked without OwnerDraw');
  Chk.AreEqual('', FTabs, 'none');
  Tabs.OwnerDraw := True;
  var One := Tabs.TabRect(1);
  Chk.AreEqual(One.Width * One.Height, Points(Tabs, clRed), 'the chosen tab');
  Chk.AreEqual('0 1*2 ', FTabs, 'each once');
  var Others := Tabs.TabRect(0).Width * Tabs.TabRect(0).Height + Tabs.TabRect(2).Width * Tabs.TabRect(2).Height;
  Chk.AreEqual(Others, Points(Tabs, clBlue), 'the others');
end;

procedure TOverriddenDrawTests.Tabs_ByTheMessage;
begin
  var Tabs := TMessageTabs.Create(FForm);
  Tabs.Parent := FForm;
  Tabs.SetBounds(0, 0, 300, 100);

  Tabs.Tabs.Add('one');
  Tabs.Tabs.Add('two');
  Tabs.OwnerDraw := True;
  var One := Tabs.TabRect(1);
  Chk.AreEqual(One.Width * One.Height + Tabs.TabRect(0).Width * Tabs.TabRect(0).Height, Points(Tabs, clBlue), 'both');
  Chk.AreEqual(2, Tabs.FSeen, 'a message for each');
end;

procedure TOverriddenDrawTests.MoveWindowOrg_Moves;
begin
  var Drawn := TBitmap.Create;
  try
    Drawn.SetSize(20, 20);
    Drawn.Canvas.Brush.Color := clRed;
    var DC := Drawn.Canvas.Handle;
    MoveWindowOrg(DC, 5, 3);
    MoveWindowOrg(DC, 2, 1);
    SetPixel(DC, 0, 0, $0000FF);
    MoveWindowOrg(DC, -7, -4);
    Chk.AreEqual($0000FF, Integer(GetPixel(DC, 7, 4)), 'moved by 7, 4');
  finally
    Drawn.Free;
  end;
end;

procedure TOverriddenDrawTests.ControlList_IsTold;
begin
  var Panel := TListPanel.Create(FForm);
  Panel.Parent := FForm;
  var Child := TLabel.Create(FForm);
  Child.Name := 'Child1';
  Child.Parent := Panel;
  Chk.AreEqual('+Child1', Panel.FTold, 'put in');
  Child.Parent := FForm;
  Chk.AreEqual('+Child1-', Panel.FTold, 'taken out');
end;

initialization
  RegisterTest(TOverriddenDrawTests);

end.
