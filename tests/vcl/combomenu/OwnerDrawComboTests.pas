/// <summary>
///   A combo box drawn by the application as Delphi's is: Style csOwnerDrawFixed or csOwnerDrawVariable, DrawItem and
///   MeasureItem on Canvas. The states are what Windows sends a real CBS_OWNERDRAWFIXED box (WM_DRAWITEM, looked at on
///   Windows 11): the closed cell ODS_COMBOBOXEDIT, with the focus ODS_SELECTED and ODS_FOCUS too, while the list is open
///   neither; the list's current line ODS_SELECTED and ODS_FOCUS; a disabled box ODS_DISABLED.
/// </summary>
unit OwnerDrawComboTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.TypInfo,
  System.UITypes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls,
  Vcl.Edit,
  Vcl.ComboBox,
  Vcl.ListBox,
  Vcl.Direct2D,
  Vcl.PopupControl;
{$ENDREGION}

type
  { a control library's combo box: written on TCustomComboBox with Delphi's names }
  TPortedCombo = class(TCustomComboBox)
  private
    FLog: TStringList;
  protected
    procedure SetStyle(Value: TComboBoxStyle); override;
    procedure DropDown; override;
    procedure AdjustDropDown; override;
    procedure DrawItem(Index: Integer; Rect: TRect; State: TOwnerDrawState); override;
    procedure MeasureItem(Index: Integer; var Height: Integer); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property ItemHeight;
    property OnDrawItem;
    property OnMeasureItem;
  end;

  TOwnerDrawComboTests = class(TTestCase)
  private
    FForm: TForm;
    FCombo: TComboBox;
    FDrawn: TStringList;
    FScaleX: Single;
    FOther: TEdit;
    procedure DrawItem(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
    procedure DrawHalves(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
    procedure MeasureItem(Control: TWinControl; Index: Integer; var Height: Integer);
    procedure PaintItem(ASender: TObject; AD2D: TD2DCanvas; AIndex: Integer; const ARect: TRect;
      ASelected, AHover: Boolean; var AHandled: Boolean);
    procedure DroppedDown(ASender: TObject);
    procedure ClosedUp(ASender: TObject);
    procedure Filled(ASender: TObject; AItems: TStrings);
    procedure Picked(ASender: TObject);
    procedure Changed(ASender: TObject);
    { AControl painted into a bitmap, a pixel for each of its units }
    function Paint(AControl: TControl): Vcl.Graphics.TBitmap;
    { what was drawn while AControl is painted }
    function DrawnBy(AControl: TControl): string;
    { AWork with the open list, which closes after it }
    procedure WithList(const AWork: TProc<TListBox>);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure ClosedCell_States;
    procedure ClosedCell_WithoutAnItem_IsNotDrawnByTheHandler;
    procedure ClosedCell_WhatIsDrawnIsThere;
    procedure Magnified_DrawsInItsOwnUnits_AndIsAsMuchLarger;
    procedure List_CurrentLineIsSelected_AndFollowsThePointer;
    procedure List_VariableHeights;
    procedure List_FixedDoesNotMeasure;
    procedure Default_DrawsTheText;
    procedure Canvas_HasTheColorsAndTheFont;
    procedure PaintEvent_ComesFirst;
    procedure OtherStyles_DoNotAsk;
    procedure Style_IsForPickingOnly;
    procedure Ported_VirtualsAreCalled;
    procedure Opening_RaisesOnDropDownOnce;
    procedure Select_IsAnItemPickedByTheUser;
    procedure Events_HaveDelphisTypes;
  end;

implementation

type
  TListAccess = class(TListBox);
  TComboAccess = class(TCustomComboBox);

function StateText(AState: TOwnerDrawState): string;
begin
  Result := '';
  if odComboBoxEdit in AState then
    Result := Result + 'edit ';
  if odSelected in AState then
    Result := Result + 'selected ';
  if odFocused in AState then
    Result := Result + 'focused ';
  if odDisabled in AState then
    Result := Result + 'disabled ';
  Result := Result.Trim;
end;

{ TPortedCombo }

constructor TPortedCombo.Create(AOwner: TComponent);
begin
  FLog := TStringList.Create;
  inherited Create(AOwner);
end;

destructor TPortedCombo.Destroy;
begin
  inherited Destroy;
  FLog.Free;
end;

procedure TPortedCombo.SetStyle(Value: TComboBoxStyle);
begin
  inherited SetStyle(Value);
  FLog.Add('SetStyle');
end;

procedure TPortedCombo.DropDown;
begin
  Items.Add('added in DropDown');
  inherited DropDown;
  FLog.Add('DropDown');
end;

procedure TPortedCombo.AdjustDropDown;
begin
  inherited AdjustDropDown;
  FLog.Add('AdjustDropDown');
end;

procedure TPortedCombo.DrawItem(Index: Integer; Rect: TRect; State: TOwnerDrawState);
begin
  Canvas.FillRect(Rect);
  FLog.Add('DrawItem ' + IntToStr(Index));
end;

procedure TPortedCombo.MeasureItem(Index: Integer; var Height: Integer);
begin
  Height := 40;
  FLog.Add('MeasureItem ' + IntToStr(Index));
end;

{ TOwnerDrawComboTests }

procedure TOwnerDrawComboTests.SetUp;
begin
  Application.Unattended := True;
  FDrawn := TStringList.Create;
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
  FOther := TEdit.Create(FForm);
  FOther.Parent := FForm;
  FOther.SetBounds(10, 200, 100, 24);
  FCombo := TComboBox.Create(FForm);
  FCombo.Parent := FForm;
  FCombo.SetBounds(10, 10, 200, 26);
  FCombo.Items.Add('first');
  FCombo.Items.Add('second');
  FCombo.Items.Add('third');
  FCombo.Style := csOwnerDrawFixed;
  FCombo.OnOwnerDrawItem := DrawItem;
  FCombo.ItemIndex := 1;
  FForm.Show;
  FOther.SetFocus;
  Application.ProcessMessages;
  FDrawn.Clear;
end;

procedure TOwnerDrawComboTests.TearDown;
begin
  PopupDriver := nil;
  FreeAndNil(FForm);
  FreeAndNil(FDrawn);
  Application.ProcessMessages;
end;

procedure TOwnerDrawComboTests.DrawItem(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
begin
  AssertTrue('Control', Control = FCombo);
  FDrawn.Add(Format('%d %s', [Index, StateText(State)]).Trim);
end;

procedure TOwnerDrawComboTests.DrawHalves(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
begin
  var Canvas := (Control as TCustomComboBox).Canvas;
  var World: TXForm;
  GetWorldTransform(Canvas.Handle, World);
  FScaleX := World.eM11;
  Canvas.Brush.Color := clRed;
  Canvas.FillRect(Rect);
  Canvas.Brush.Color := clBlue;
  Canvas.FillRect(System.Types.Rect(Rect.Left, Rect.Top, Rect.Left + 20, Rect.Bottom));
end;

procedure TOwnerDrawComboTests.MeasureItem(Control: TWinControl; Index: Integer; var Height: Integer);
begin
  FDrawn.Add(Format('measure %d %d', [Index, Height]));
  Height := 20 + 10 * Index;
end;

procedure TOwnerDrawComboTests.PaintItem(ASender: TObject; AD2D: TD2DCanvas; AIndex: Integer; const ARect: TRect;
  ASelected, AHover: Boolean; var AHandled: Boolean);
begin
  FDrawn.Add('paint');
  AHandled := AIndex = 1;
end;

procedure TOwnerDrawComboTests.Filled(ASender: TObject; AItems: TStrings);
begin
  FDrawn.Add('OnFillItems ' + IntToStr(AItems.Count));
end;

procedure TOwnerDrawComboTests.DroppedDown(ASender: TObject);
begin
  FDrawn.Add('OnDropDown');
  FCombo.Items.Add('fourth');
end;

procedure TOwnerDrawComboTests.ClosedUp(ASender: TObject);
begin
  FDrawn.Add('OnCloseUp');
end;

procedure TOwnerDrawComboTests.Picked(ASender: TObject);
begin
  FDrawn.Add('OnSelect ' + FCombo.Text);
end;

procedure TOwnerDrawComboTests.Changed(ASender: TObject);
begin
  FDrawn.Add('OnChange');
end;

function TOwnerDrawComboTests.Paint(AControl: TControl): Vcl.Graphics.TBitmap;
begin
  Result := Vcl.Graphics.TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(AControl.Width, AControl.Height);
  if AControl is TCustomComboBox then
    TCustomComboBox(AControl).PaintTo(Result.Canvas, 0, 0)
  else if AControl is TCustomListBox then
    TCustomListBox(AControl).PaintTo(Result.Canvas, 0, 0)
  else
    (AControl as TForm).PaintTo(Result.Canvas, 0, 0);
end;

function TOwnerDrawComboTests.DrawnBy(AControl: TControl): string;
begin
  FDrawn.Clear;
  Paint(AControl).Free;
  Result := string.Join('|', FDrawn.ToStringArray);
end;

procedure TOwnerDrawComboTests.WithList(const AWork: TProc<TListBox>);
begin
  var Found := False;
  PopupDriver := procedure(APopup: TPopupControl)
    begin
      for var I := 0 to APopup.ControlCount - 1 do
        if APopup.Controls[I] is TListBox then
        begin
          Found := True;
          AWork(TListBox(APopup.Controls[I]));
        end;
    end;
  try
    FCombo.ShowDropdown;
  finally
    PopupDriver := nil;
  end;
  AssertTrue('the list opened', Found);
end;

procedure TOwnerDrawComboTests.ClosedCell_States;
begin
  AssertEquals('no focus', '1 edit', DrawnBy(FCombo));
  FCombo.SetFocus;
  AssertEquals('focus', '1 edit selected focused', DrawnBy(FCombo));
  FCombo.ItemIndex := 2;
  AssertEquals('another item', '2 edit selected focused', DrawnBy(FCombo));
  FOther.SetFocus;
  FCombo.Enabled := False;
  AssertEquals('disabled', '2 edit disabled', DrawnBy(FCombo));
end;

procedure TOwnerDrawComboTests.ClosedCell_WithoutAnItem_IsNotDrawnByTheHandler;
begin
  FCombo.ItemIndex := -1;
  AssertEquals('', DrawnBy(FCombo));
end;

procedure TOwnerDrawComboTests.ClosedCell_WhatIsDrawnIsThere;
begin
  FCombo.OnOwnerDrawItem := DrawHalves;
  var Picture := Paint(FCombo);
  try
    AssertEquals('left', IntToHex(clBlue), IntToHex(Picture.Canvas.Pixels[4, 13]));
    AssertEquals('the last of the left part', IntToHex(clBlue), IntToHex(Picture.Canvas.Pixels[22, 13]));
    AssertEquals('the first of the rest', IntToHex(clRed), IntToHex(Picture.Canvas.Pixels[23, 13]));
    AssertEquals('its top', IntToHex(clRed), IntToHex(Picture.Canvas.Pixels[60, 3]));
    AssertEquals('its bottom', IntToHex(clRed), IntToHex(Picture.Canvas.Pixels[60, 22]));
    AssertTrue('the border stays', Picture.Canvas.Pixels[60, 0] <> clRed);
    AssertTrue('the button stays', Picture.Canvas.Pixels[196, 13] <> clRed);
  finally
    Picture.Free;
  end;
end;

procedure TOwnerDrawComboTests.Magnified_DrawsInItsOwnUnits_AndIsAsMuchLarger;
begin
  { as on a display at 150%: a form inside the form, magnified, painted a pixel a unit of the outer one }
  var Inner := TForm.CreateNew(FForm);
  Inner.Parent := FForm;
  Inner.SetBounds(0, 40, 250, 100);
  FCombo.Parent := Inner;
  FCombo.SetBounds(10, 10, 200, 26);
  Inner.Zoom := 1.5;
  Inner.Show;
  Application.ProcessMessages;
  FCombo.OnOwnerDrawItem := DrawHalves;
  FForm.SetBounds(0, 0, 500, 300);

  var Picture := Paint(FForm);
  try
    AssertEquals('the canvas has the scale', 1.5, FScaleX, 0.001);
    { the cell: 10 + 3 .. 10 + 23 blue, times 1.5 }
    var Row := Round(Inner.Top) + Round((10 + 13) * 1.5);
    AssertEquals('left', IntToHex(clBlue), IntToHex(Picture.Canvas.Pixels[21, Row]));
    AssertEquals('the last of the left part', IntToHex(clBlue), IntToHex(Picture.Canvas.Pixels[48, Row]));
    AssertEquals('the first of the rest', IntToHex(clRed), IntToHex(Picture.Canvas.Pixels[50, Row]));
    AssertEquals('far right', IntToHex(clRed), IntToHex(Picture.Canvas.Pixels[230, Row]));
  finally
    Picture.Free;
  end;
end;

procedure TOwnerDrawComboTests.List_CurrentLineIsSelected_AndFollowsThePointer;
begin
  FCombo.SetFocus;
  var Lines := '';
  var Pointed := '';
  var Cell := '';
  WithList(procedure(AList: TListBox)
    begin
      Lines := DrawnBy(AList);
      TListAccess(AList).MouseMove([], 20, AList.ItemHeight * 2 + AList.ItemHeight div 2);
      Pointed := DrawnBy(AList);
      Cell := DrawnBy(FCombo);
    end);
  AssertEquals('0|1 selected focused|2', Lines);
  AssertEquals('0|1|2 selected focused', Pointed);
  AssertEquals('the cell while the list is open', '1 edit', Cell);
  AssertEquals('pointing is not picking', 1, FCombo.ItemIndex);
end;

procedure TOwnerDrawComboTests.List_VariableHeights;
begin
  FCombo.Style := csOwnerDrawVariable;
  FCombo.OnMeasureItem := MeasureItem;
  FCombo.DropDownItemHeight := 18;
  FDrawn.Clear;
  var Heights := '';
  var ListHeight := 0;
  var Measured := '';
  WithList(procedure(AList: TListBox)
    begin
      Measured := string.Join('|', FDrawn.ToStringArray);
      for var I := 0 to AList.Items.Count - 1 do
        Heights := Heights + IntToStr(AList.Items[I].Height) + ' ';
      ListHeight := AList.Height;
    end);
  AssertTrue('each asked with ItemHeight: ' + Measured, Measured.StartsWith('measure 0 18|measure 1 18|measure 2 18'));
  AssertEquals('20 30 40 ', Heights);
  AssertTrue('all three are seen: ' + IntToStr(ListHeight), (ListHeight >= 90) and (ListHeight <= 100));
end;

procedure TOwnerDrawComboTests.List_FixedDoesNotMeasure;
begin
  FCombo.OnMeasureItem := MeasureItem;
  FDrawn.Clear;
  WithList(procedure(AList: TListBox)
    begin
    end);
  AssertFalse(FDrawn.Text.Contains('measure'));
end;

procedure TOwnerDrawComboTests.Default_DrawsTheText;
begin
  FCombo.OnOwnerDrawItem := nil;
  FCombo.ParentFont := False;
  FCombo.Font.Color := clRed;
  var Picture := Paint(FCombo);
  try
    var Reddish := 0;
    for var Row := 3 to 22 do
      for var Column := 3 to 60 do
      begin
        var Color := ColorToRGB(Picture.Canvas.Pixels[Column, Row]);
        if (GetRValue(Color) > 180) and (GetGValue(Color) < 120) then
          Inc(Reddish);
      end;
    AssertTrue(Format('the text is written: %d', [Reddish]), Reddish > 20);
  finally
    Picture.Free;
  end;
end;

procedure TOwnerDrawComboTests.Canvas_HasTheColorsAndTheFont;
begin
  FCombo.Font.Size := 14;
  FCombo.SetFocus;
  FCombo.OnOwnerDrawItem := DrawHalves;
  Paint(FCombo).Free;
  AssertEquals('the font', 14, FCombo.Canvas.Font.Size);
  AssertEquals('the text on a selected item', IntToHex(clHighlightText), IntToHex(FCombo.Canvas.Font.Color));
  FOther.SetFocus;
  Paint(FCombo).Free;
  AssertTrue('and on another', FCombo.Canvas.Font.Color <> clHighlightText);
end;

procedure TOwnerDrawComboTests.PaintEvent_ComesFirst;
begin
  FCombo.OnDrawItem := PaintItem;
  AssertEquals('it drew the item', 'paint', DrawnBy(FCombo));
  FCombo.ItemIndex := 2;
  AssertEquals('it did not', 'paint|2 edit', DrawnBy(FCombo));
end;

procedure TOwnerDrawComboTests.OtherStyles_DoNotAsk;
begin
  for var Style in [csDropDown, csDropDownList] do
  begin
    FCombo.Style := Style;
    AssertEquals('', DrawnBy(FCombo));
  end;
end;

procedure TOwnerDrawComboTests.Style_IsForPickingOnly;
begin
  for var Style in [csOwnerDrawFixed, csOwnerDrawVariable] do
  begin
    FCombo.Style := Style;
    FCombo.ItemIndex := 0;
    FCombo.SetFocus;
    var Letter: Char := 't';
    TComboAccess(TCustomComboBox(FCombo)).KeyPress(Letter);
    AssertEquals('a letter goes to the item', 'third', FCombo.Text);
    var Key: Word := VK_UP;
    TComboAccess(TCustomComboBox(FCombo)).KeyDown(Key, []);
    AssertEquals('an arrow steps', 1, FCombo.ItemIndex);
  end;
end;

procedure TOwnerDrawComboTests.Ported_VirtualsAreCalled;
begin
  var Ported := TPortedCombo.Create(FForm);
  Ported.Parent := FForm;
  Ported.SetBounds(10, 60, 200, 26);
  Ported.Items.Add('one');
  TComboAccess(TCustomComboBox(Ported)).Style := csOwnerDrawVariable;
  var ListHeight := 0;
  PopupDriver := procedure(APopup: TPopupControl)
    begin
      for var I := 0 to APopup.ControlCount - 1 do
        if APopup.Controls[I] is TListBox then
          ListHeight := TListBox(APopup.Controls[I]).Height;
    end;
  Ported.ShowDropdown;
  AssertEquals('SetStyle|DropDown|MeasureItem 0|MeasureItem 1|AdjustDropDown',
    string.Join('|', Copy(Ported.FLog.ToStringArray, 0, 5)));
  AssertTrue('both lines at the height MeasureItem gave: ' + IntToStr(ListHeight), (ListHeight >= 80) and (ListHeight <= 90));

  Ported.ItemIndex := 0;
  Ported.FLog.Clear;
  Paint(Ported).Free;
  AssertEquals('DrawItem 0', Ported.FLog.Text.Trim);
end;

procedure TOwnerDrawComboTests.Opening_RaisesOnDropDownOnce;
begin
  FCombo.Style := csDropDownList;
  FCombo.OnDropDown := DroppedDown;
  FCombo.OnFillItems := Filled;
  FCombo.OnCloseUp := ClosedUp;
  FDrawn.Clear;
  var Lines := 0;
  WithList(procedure(AList: TListBox)
    begin
      Lines := AList.Count;
    end);
  AssertEquals('OnDropDown|OnFillItems 4|OnCloseUp', string.Join('|', FDrawn.ToStringArray));
  AssertEquals('what the event added is in the list', 4, Lines);
end;

procedure TOwnerDrawComboTests.Select_IsAnItemPickedByTheUser;
begin
  FCombo.Style := csDropDown;
  FCombo.OnSelect := Picked;
  FCombo.OnChange := Changed;
  FCombo.SetFocus;
  FDrawn.Clear;
  FCombo.SelectAll;
  FCombo.SelStart := 1;
  AssertEquals('the text marked', '', string.Join('|', FDrawn.ToStringArray));
  FCombo.ItemIndex := 0;
  AssertEquals('by code', '', string.Join('|', FDrawn.ToStringArray));
  var Key: Word := VK_DOWN;
  TComboAccess(TCustomComboBox(FCombo)).KeyDown(Key, []);
  AssertEquals('by a key', 'OnChange|OnSelect second', string.Join('|', FDrawn.ToStringArray));
  FDrawn.Clear;
  WithList(procedure(AList: TListBox)
    begin
      TListAccess(AList).MouseDown(mbLeft, [], 20, AList.ItemHeight * 2 + 5);
    end);
  AssertEquals('in the list', 'OnChange|OnSelect third', string.Join('|', FDrawn.ToStringArray));
end;

procedure TOwnerDrawComboTests.Events_HaveDelphisTypes;
begin
  for var EventName in ['OnChange', 'OnClick', 'OnCloseUp', 'OnDropDown', 'OnEnter', 'OnExit', 'OnSelect'] do
    AssertEquals(EventName, 'TNotifyEvent', string(GetPropInfo(FCombo, EventName)^.PropType^.Name));
end;

initialization
  RegisterTest(TOwnerDrawComboTests);

end.
