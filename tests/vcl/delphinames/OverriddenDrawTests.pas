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
  System.Link,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Labels,
  Vcl.Panel,
  Vcl.PageControl,
  Vcl.TabControl,
  Vcl.GridPanel,
  Vcl.Workbench,
  Vcl.Forms;
{$ENDREGION}

type
  TOverriddenDrawTests = class(TTestCase)
  private
    FForm: TForm;
    FTabs: string;
    procedure DrawPageTab(Control: TCustomTabControl; TabIndex: Integer; const Rect: TRect; Active: Boolean);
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
    { DrawText(Bitmap.Canvas.Handle) drew in the font before the last change (2026-12-27) }
    procedure CanvasHandle_HasTheFont;
    procedure CanvasHandle_DrawsAsTextOut;
    procedure CanvasHandle_KeepsTheCallersObjects;
    procedure CanvasHandle_OfAControlMeasures;
    procedure CanvasHandle_TakesFewObjects;
    procedure CanvasHandle_ChangesDoNotLeak;
    procedure PenMode_IsUsed;
    { WM_PAINT did not come to a control that paints with GDI, and PaintHandler was not there (2026-12-27) }
    procedure PaintHandler_Paints;
    procedure PaintHandler_WithTheControlsOwnBuffer;
    procedure Tabs_AreDrawnByTheApplication;
    procedure Tabs_ByTheMessage;
    procedure MoveWindowOrg_Moves;
    procedure ControlList_IsTold;
    { CM_CONTROLCHANGE was sent by nobody: these two never heard of a child put in while designing (2026-12-27) }
    procedure GridPanel_FollowsItsChildren;
    { TPageControl had another OnDrawTab and another ancestor (2026-12-27) }
    procedure PageTabs_AreDrawnByTheApplication;
    procedure PageControl_KeepsItsTabs;
    procedure Workbench_FollowsItsPanels;
    procedure DesignedForm_LeavesTheLinks;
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
    procedure CMControlChange(var Message: TCMControlChange); message CM_CONTROLCHANGE;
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

  TPagesAccess = class(TPageControl);

  TDesigned = class(TForm)
  public
    procedure Design;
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

procedure TListPanel.CMControlChange(var Message: TCMControlChange);
begin
  inherited;
  FTold := FTold + (if Message.Inserting then 'in ' else 'out ');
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

procedure TDesigned.Design;
begin
  SetDesigning(True);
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

procedure TOverriddenDrawTests.CanvasHandle_DrawsAsTextOut;

  function Inked(ABitmap: TBitmap): Integer;
  begin
    Result := 0;
    for var Y := 0 to ABitmap.Height - 1 do
      for var X := 0 to ABitmap.Width - 1 do
        if ABitmap.Canvas.Pixels[X, Y] <> clWhite then
          Inc(Result);
  end;

begin
  var ByCanvas := TBitmap.Create;
  var ByHandle := TBitmap.Create;
  try
    for var Drawn in TArray<TBitmap>.Create(ByCanvas, ByHandle) do
    begin
      Drawn.SetSize(200, 60);
      Drawn.Canvas.FillRect(Rect(0, 0, 200, 60));
      { used once before the change }
      var Nothing := Rect(0, 0, 0, 0);
      DrawText(Drawn.Canvas.Handle, 'x', 1, Nothing, DT_LEFT);
      Drawn.Canvas.Font.Name := 'Arial';
      Drawn.Canvas.Font.Size := 24;
      Drawn.Canvas.Font.Style := [fsBold];
      Drawn.Canvas.Brush.Style := bsClear;
    end;
    ByCanvas.Canvas.TextOut(0, 0, 'Text');
    var Area := Rect(0, 0, 200, 60);
    DrawText(ByHandle.Canvas.Handle, 'Text', 4, Area, DT_LEFT or DT_NOPREFIX);
    Chk.IsTrue(Inked(ByCanvas) > 300, 'large letters');
    Chk.AreEqual(Inked(ByCanvas), Inked(ByHandle), 'the same letters');
  finally
    ByHandle.Free;
    ByCanvas.Free;
  end;
end;

procedure TOverriddenDrawTests.CanvasHandle_KeepsTheCallersObjects;
begin
  var Drawn := TBitmap.Create;
  var Own := CreateFont(-40, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS,
    DEFAULT_QUALITY, DEFAULT_PITCH, 'Arial');
  try
    Drawn.SetSize(100, 100);
    var Before := SelectObject(Drawn.Canvas.Handle, Own);
    Drawn.Canvas.Brush.Color := clRed;
    Drawn.Canvas.FillRect(Rect(0, 0, 10, 10));
    Chk.IsTrue(GetCurrentObject(Drawn.Canvas.Handle, OBJ_FONT) = Own, 'drawing and another brush leave the font');
    Chk.IsTrue(Drawn.Canvas.TextHeight('x') >= 40, 'and it measures');
    SelectObject(Drawn.Canvas.Handle, Before);
    Drawn.Canvas.Font.Size := 20;
    Chk.IsTrue(GetCurrentObject(Drawn.Canvas.Handle, OBJ_FONT) <> Own, 'the canvas'' own');
  finally
    Drawn.Free;
    Chk.IsTrue(DeleteObject(Own), 'not in use');
  end;
end;

procedure TOverriddenDrawTests.CanvasHandle_OfAControlMeasures;
begin
  var Panel := TListPanel.Create(FForm);
  Panel.Parent := FForm;
  Panel.Canvas.Font.Size := 30;
  var Area := Rect(0, 0, 0, 0);
  DrawText(Panel.Canvas.Handle, 'Wide', 4, Area, DT_CALCRECT or DT_LEFT);
  Chk.AreEqual(Panel.Canvas.TextWidth('Wide'), Area.Width, 'as the canvas measures');
  Chk.IsTrue(Area.Height >= 40, IntToStr(Area.Height));
end;

procedure TOverriddenDrawTests.CanvasHandle_TakesFewObjects;
const
  Count = 200;
var
  Bitmaps: array[1..Count] of TBitmap;
begin
  for var I := 1 to Count do
  begin
    Bitmaps[I] := TBitmap.Create;
    Bitmaps[I].SetSize(8, 8);
    Bitmaps[I].Canvas.Brush.Color := clWhite;
  end;
  var Before: Integer := GetGuiResources(GetCurrentProcess, GR_GDIOBJECTS);
  for var I := 1 to Count do
    Chk.IsTrue(Bitmaps[I].Canvas.Handle <> 0, 'a DC');
  var After: Integer := GetGuiResources(GetCurrentProcess, GR_GDIOBJECTS);
  for var I := 1 to Count do
    Bitmaps[I].Free;
  Chk.IsTrue(After - Before < 5, Format('%d GDI objects, %d after reading %d handles', [Before, After, Count]));
end;

procedure TOverriddenDrawTests.CanvasHandle_ChangesDoNotLeak;
begin
  var Drawn := TBitmap.Create;
  try
    Drawn.SetSize(20, 20);
    var Before := 0;
    for var I := 1 to 1000 do
    begin
      Drawn.Canvas.Font.Size := 10 + I mod 7;
      Drawn.Canvas.Brush.Color := TColor(I);
      Drawn.Canvas.Pen.Color := TColor(I);
      Drawn.Canvas.Pen.Width := 1 + I mod 3;
      Chk.IsTrue(GetCurrentObject(Drawn.Canvas.Handle, OBJ_BRUSH) = Drawn.Canvas.Brush.Handle, 'the brush');
      Chk.IsTrue(GetCurrentObject(Drawn.Canvas.Handle, OBJ_PEN) = Drawn.Canvas.Pen.Handle, 'the pen');
      if I = 10 then
        Before := GetGuiResources(GetCurrentProcess, GR_GDIOBJECTS);
    end;
    var After: Integer := GetGuiResources(GetCurrentProcess, GR_GDIOBJECTS);
    Chk.IsTrue(After - Before < 5, Format('%d GDI objects, then %d', [Before, After]));
  finally
    Drawn.Free;
  end;
end;

procedure TOverriddenDrawTests.PenMode_IsUsed;
begin
  var Drawn := TBitmap.Create;
  try
    Drawn.SetSize(20, 20);
    Drawn.Canvas.FillRect(Rect(0, 0, 20, 20));
    Drawn.Canvas.Pen.Mode := pmNotXor;
    Drawn.Canvas.MoveTo(0, 5);
    Drawn.Canvas.LineTo(20, 5);
    Chk.AreEqual(Integer(clBlack), Integer(Drawn.Canvas.Pixels[10, 5]), 'a line');
    Drawn.Canvas.MoveTo(0, 5);
    Drawn.Canvas.LineTo(20, 5);
    Chk.AreEqual(Integer(clWhite), Integer(Drawn.Canvas.Pixels[10, 5]), 'drawn again it is gone');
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

procedure TOverriddenDrawTests.GridPanel_FollowsItsChildren;
begin
  var Form := TDesigned.CreateNew(nil);
  try
    Form.HandleNeeded;
    var Grid := TGridPanel.Create(Form);
    Grid.Parent := Form;
    Form.Design;
    var Child := TPanel.Create(Form);
    Child.Name := 'Child';
    Child.Parent := Grid;
    Chk.AreEqual(1, Grid.ControlCollection.Count, 'an item for the child');
    Chk.IsTrue(Grid.ControlCollection[0].Control = Child, 'its own');
    Chk.AreEqual(-1, Grid.ControlCollection[0].Col, 'placed by the flow, as without an item');
    Child.Parent := Form;
    Chk.AreEqual(0, Grid.ControlCollection.Count, 'gone with the child');
    Child.Parent := Grid;
    Grid.ControlCollection[0].Col := 0;
    Grid.ControlCollection[0].Row := 0;
    Grid.ControlCollection[0].Caption := 'a cell';
    Child.Free;
    Chk.AreEqual(1, Grid.ControlCollection.Count, 'a cell with a text stays');
    Chk.IsTrue(Grid.ControlCollection[0].Control = nil, 'without the control');
  finally
    Form.Free;
  end;
end;

{ the form designer makes a form and says then that it is designed: the form was put on the links' list as it was
  made and stayed there after it was freed }
procedure TOverriddenDrawTests.DesignedForm_LeavesTheLinks;
begin
  var Before := TLinkManager.Count;
  var Form := TDesigned.CreateNew(nil);
  try
    Chk.AreEqual(Before + 1, TLinkManager.Count, 'on the list');
    Form.Design;
  finally
    Form.Free;
  end;
  Chk.AreEqual(Before, TLinkManager.Count, 'off it');
end;

procedure TOverriddenDrawTests.Workbench_FollowsItsPanels;
begin
  var Form := TDesigned.CreateNew(nil);
  try
    Form.HandleNeeded;
    var Bench := TWorkbench.Create(Form);
    Bench.Parent := Form;
    Bench.SetBounds(0, 0, 400, 300);
    Form.Design;
    var Panel := TWorkbenchPanel.Create(Form);
    Panel.Parent := Bench;
    Chk.IsTrue(Panel.Workbench = Bench, 'taken');
    Panel.Parent := Form;
    Chk.IsTrue(Panel.Workbench = nil, 'let go');
    Panel.Parent := Bench;
    Panel.Free;
    Bench.Invalidate;
  finally
    Form.Free;
  end;
end;

procedure TOverriddenDrawTests.DrawTab(Control: TCustomTabControl; TabIndex: Integer; const Rect: TRect; Active: Boolean);
begin
  FTabs := FTabs + IntToStr(TabIndex) + (if Active then '*' else ' ');
  Control.Canvas.Brush.Color := if Active then clRed else clBlue;
  Control.Canvas.FillRect(Rect);
end;

procedure TOverriddenDrawTests.DrawPageTab(Control: TCustomTabControl; TabIndex: Integer; const Rect: TRect; Active: Boolean);
begin
  FTabs := FTabs + (Control as TPageControl).Pages[TabIndex].Caption + (if Active then '*' else ' ');
  Control.Canvas.Brush.Color := if Active then clRed else clBlue;
  Control.Canvas.FillRect(Rect);
end;

procedure TOverriddenDrawTests.PageTabs_AreDrawnByTheApplication;
begin
  var Pages := TPageControl.Create(FForm);
  Pages.Parent := FForm;
  Pages.SetBounds(0, 0, 400, 300);
  Pages.AddTab('one');
  Pages.AddTab('two');
  Pages.AddTab('three');
  Pages.ActiveTabIndex := 1;
  Pages.OnDrawTab := DrawPageTab;
  Chk.AreEqual(0, Points(Pages, clRed), 'not asked without OwnerDraw');
  Chk.AreEqual('', FTabs, 'none');

  Pages.OwnerDraw := True;
  for var Position in [tpTop, tpBottom, tpLeft, tpRight] do
  begin
    Pages.TabPosition := Position;
    FTabs := '';
    var Area := Pages.TabRect(1);
    Chk.IsTrue(Pages.TabAtPos(Area.CenterPoint.X, Area.CenterPoint.Y) = 1, 'where it is hit');
    Chk.AreEqual(Area.Width * Area.Height, Points(Pages, clRed), 'the active tab');
    Chk.AreEqual('one two*three ', FTabs, 'each once');
  end;

  { those scrolled away are cut off at the area of the tabs }
  Pages.TabPosition := tpTop;
  for var I := 4 to 30 do
    Pages.AddTab('more tabs ' + IntToStr(I));
  Pages.ActiveTabIndex := 0;
  Chk.IsTrue(Points(Pages, clBlue) <= Pages.TabsAreaWidth * Pages.TabBarTotalHeight, 'only among the tabs');
end;

procedure TOverriddenDrawTests.PageControl_KeepsItsTabs;
begin
  Chk.IsTrue(TPageControl.InheritsFrom(TCustomTabControl) and TTabControl.InheritsFrom(TCustomTabControl), 'one ancestor');
  var Pages := TPageControl.Create(FForm);
  Chk.AreEqual(400, Pages.Width, 'its own size');
  Pages.Parent := FForm;
  Pages.SetBounds(0, 0, 400, 300);
  Pages.AddTab('one');
  Pages.AddTab('two');
  Pages.ActiveTabIndex := 0;
  Chk.AreEqual(Pages.TabBarTotalHeight, Pages.Pages[0].Top, 'the page begins right below the tabs');
  Chk.AreEqual(400, Pages.Pages[0].Width, 'and is as wide');
  var Second := Pages.TabRect(1).CenterPoint;
  TPagesAccess(Pages).MouseDown(mbLeft, [ssLeft], Second.X, Second.Y);
  TPagesAccess(Pages).MouseUp(mbLeft, [], Second.X, Second.Y);
  Chk.AreEqual(1, Pages.ActiveTabIndex, 'a click');
  Pages.Perform(CM_MOUSELEAVE, 0, 0);
  var Key: Word := VK_LEFT;
  TPagesAccess(Pages).KeyDown(Key, []);
  Chk.AreEqual(0, Pages.ActiveTabIndex, 'a key moves one tab');

  { the border every bordered control has: the tab control has it now too }
  var Tabs := TTabControl.Create(FForm);
  Tabs.Parent := FForm;
  Tabs.SetBounds(0, 0, 100, 60);
  Tabs.Border.Color := clRed;
  Chk.AreEqual(0, Points(Tabs, clRed), 'none until asked for');
  Tabs.Border.Visible := True;
  Chk.IsTrue(Points(Tabs, clRed) > 200, 'drawn');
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
  Chk.AreEqual('+Child1in ', Panel.FTold, 'put in');
  Child.Parent := FForm;
  Chk.AreEqual('+Child1in out -', Panel.FTold, 'taken out');
end;

initialization
  RegisterTest(TOverriddenDrawTests);

end.
