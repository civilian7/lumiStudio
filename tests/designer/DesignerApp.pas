program DesignerApp;

{ DesignerApp <report.txt>: a form open in the designer, driven by window
  messages - select, drag on the grid, resize, keys, add, delete, the
  inherited component kept; the saved form file changes by one line when
  one control moves. One line per check, "ok" or "FAIL". }

{$APPTYPE GUI}

uses
  SysUtils, Classes, TypInfo, Win32.Foundation, Win32.UI.WindowsAndMessaging, Win32.UI.Input.KeyboardAndMouse, Win32.System.SystemServices, Win32.Macros,
  Vcl.Styles, Vcl.Base.Controls, Vcl.Base.Forms, Vcl.Base.StdCtrls, Vcl.Labels, Vcl.Buttons, Vcl.Edit, Vcl.CheckControls, Vcl.Panel, Vcl.Base.ExtCtrls, Vcl.FormFile, Vcl.FormFile.Design, Vcl.Designer, Vcl.Timers, Data.DB, Vcl.MemTable, Vcl.DBGrids, Vcl.DbNavigator, Vcl.ScrollBox, Vcl.Db.Design, Vcl.MemTable.Design, Vcl.DbGrid.Design, Data.Sql.Components, Data.SqlReg, DesignForms;

var
  Report: TStringList;
  Failed, Changes: Integer;
  Form: TDesignForm;
  Designer: TFormDesigner;

type
  TChangeCounter = class
    procedure Changed(Sender: TObject);
  end;

procedure TChangeCounter.Changed(Sender: TObject);
begin
  Inc(Changes);
end;

procedure Check(AOk: Boolean; const AName, ADetail: string);
begin
  Report.Add((if AOk then 'ok   ' else 'FAIL ') + AName + ': ' + ADetail);
  if not AOk then
    Inc(Failed);
end;

{ a mouse message at form coordinates X, Y }
procedure Mouse(AMsg: Cardinal; X, Y: Single);
begin
  SendMessageW(Form.Handle, AMsg, if AMsg = WM_LBUTTONUP then 0 else MK_LBUTTON,
    MAKELPARAM(Round(X * Form.Scale), Round(Y * Form.Scale)));
end;

procedure Drag(AFromX, AFromY, AToX, AToY: Single);
begin
  Mouse(WM_LBUTTONDOWN, AFromX, AFromY);
  Mouse(WM_MOUSEMOVE, (AFromX + AToX) / 2, (AFromY + AToY) / 2);
  Mouse(WM_MOUSEMOVE, AToX, AToY);
  Mouse(WM_LBUTTONUP, AToX, AToY);
end;

{ the lines of B that are not in A, and of A not in B }
function ChangedLines(const A, B: string): string;
begin
  Result := '';
  var Before := A.Split([#10]);
  var After := B.Split([#10]);
  if Length(Before) <> Length(After) then
    Exit('line count ' + IntToStr(Length(Before)) + ' -> ' + IntToStr(Length(After)));
  for var Index := 0 to High(Before) do
    if Before[Index] <> After[Index] then
      Result := Result + '[' + Trim(Before[Index]) + ' -> ' + Trim(After[Index]) + ']';
end;

function PixelAt(X, Y: Single; const AFile: string): Cardinal;
begin
  Form.SaveScreenshot(AFile);
  var Stream := TFileStream.Create(AFile, fmOpenRead);
  try
    var BitmapWidth, BitmapHeight: Integer;
    Stream.Position := 18;
    Stream.ReadBuffer(BitmapWidth, 4);
    Stream.ReadBuffer(BitmapHeight, 4);
    var PixelX := Round(X * Form.Scale);
    var PixelY := Round(Y * Form.Scale);
    Stream.Position := 14 + 40 + ((BitmapHeight - 1 - PixelY) * BitmapWidth + PixelX) * 4;
    var Color: Cardinal;
    Stream.ReadBuffer(Color, 4);
    Result := Color and $FFFFFF;
  finally
    Stream.Free;
  end;
end;

{ the values a new component starts with (its editor's InitNewComponent), however it is put on - and none for one read
  from a form file, pasted, or made in code }
procedure CheckNewDatabase;
const
  LossLine = 'RaiseOnDecimalLoss = true';
begin
  Data.SqlReg.Register;
  RegisterClass(TDatabase);
  { a command, a design tool, a double click in the palette }
  var Added := Designer.AddComponent(TDatabase, 300, 200) as TDatabase;
  var AddedText := Designer.SelectionText;
  { a class picked in the palette, a click on the form }
  Designer.PlaceClass := TDatabase;
  Mouse(WM_LBUTTONDOWN, 340, 200);
  Mouse(WM_LBUTTONUP, 340, 200);
  var Clicked := Form.FindComponent('Database2') as TDatabase;
  Check(Added.RaiseOnDecimalLoss and (Pos(LossLine, AddedText) > 0) and Assigned(Clicked) and Clicked.RaiseOnDecimalLoss,
    'new component: a database put on starts with RaiseOnDecimalLoss, in the form file', AddedText.Replace(#10, ' / '));
  Check(Added.EnableBCD and (Pos('EnableBCD = true', AddedText) > 0) and Assigned(Clicked) and Clicked.EnableBCD,
    'new component: and with EnableBCD', AddedText.Replace(#10, ' / '));

  { an older form's database pasted, and its form opened: as they were }
  Added.RaiseOnDecimalLoss := False;
  Added.EnableBCD := False;
  if Assigned(Clicked) then
    Clicked.RaiseOnDecimalLoss := False;
  Designer.Select(Designer.TileOf(Added));
  var OldText := Designer.SelectionText;
  var OldForm := Designer.Save;
  var Pasted := Designer.PasteText(OldText);
  var Copy := Form.FindComponent('Database3') as TDatabase;
  var Opened := TForm.Create(nil);
  var OpenedForm := TDesignedForm.Create(Opened, OldForm, 'DesignForm.form', [BaseDesignDefTextForTest]);
  var OpenedDesigner := TFormDesigner.CreateDesigned(OpenedForm);
  var Read := Opened.FindComponent('Database1') as TDatabase;
  var InCode := TDatabase.Create(nil);
  Check(Pasted and Assigned(Copy) and not Copy.RaiseOnDecimalLoss and Assigned(Read) and not Read.RaiseOnDecimalLoss and
    not Copy.EnableBCD and not Read.EnableBCD and not InCode.EnableBCD and
    (OpenedDesigner.Save = OldForm) and (Pos(LossLine, OldForm) = 0) and InCode.RaiseOnDecimalLoss,
    'new component: one pasted, opened or made in code is left alone', Format('pasted=%s opened=%s', [BoolToStr(Assigned(Copy), True),
    BoolToStr(Assigned(Read), True)]));
  InCode.Free;
  OpenedDesigner.Free;
  OpenedForm.Free;
  Opened.Free;

  Designer.Select(Designer.TileOf(Added));
  for var Other in TArray<TDatabase>.Create(Clicked, Copy) do
    if Assigned(Other) then
      Designer.ToggleSelection(Designer.TileOf(Other));
  Designer.DeleteSelected;
end;

begin
  Application.Initialize;
  Application.Unattended := True;
  Report := TStringList.Create;
  Application.CreateForm(TDesignForm, DesignFormInstance);
  Form := DesignFormInstance;
  Form.Show;
  { where the system put the window is not the form's design: a form file keeps the place the designer holds }
  Form.SetBounds(0, 0, Form.Width, Form.Height);
  Application.ProcessMessages;
  Designer := TFormDesigner.Create(Form, DesignFormDefTextForTest);
  var Counter := TChangeCounter.Create;
  Designer.OnChange := Counter.Changed;
  Form.Designer := Designer;

  var Saved := Designer.Save;
  var SavedDiags := CheckFormText(TDesignForm, Saved, 'DesignForm.form');
  Check((Length(SavedDiags) = 0) and (Pos('extends TBaseDesignForm', Saved) > 0) and
    (Pos('// the edit the test moves', Saved) > 0) and (Pos('OkButton', Saved) = 0),
    'save: clean, extends, comments kept, the unchanged base component not written',
    if Length(SavedDiags) > 0 then SavedDiags[0].ToText else Saved.Replace(#10, ' / '));

  { drag the edit by (23, 9): on the grid of 4 it lands at (40, 56) }
  Drag(116, 62, 139, 71);
  Check((Designer.Selected = Form.NameEdit) and (Form.NameEdit.Left = 40) and (Form.NameEdit.Top = 56) and (Changes = 1),
    'drag: selected, moved on the grid, one change', Format('left=%d top=%d changes=%d', [Form.NameEdit.Left,
      Form.NameEdit.Top, Changes]));
  var Moved := Designer.Save;
  { the edit's height is its density's (24, set when the form is read, as SC's Loaded does), not the file's 28 }
  Check(ChangedLines(Saved, Moved) = '[Bounds = (16, 48, 200, 24) -> Bounds = (40, 56, 200, 24)]',
    'save: moving one control changes one line', ChangedLines(Saved, Moved));

  { the bottom-right square resizes }
  Drag(40 + 200, 56 + 24, 40 + 219, 56 + 24);
  Check((Form.NameEdit.Width = 220) and (Form.NameEdit.Height = 24) and (Form.NameEdit.Left = 40),
    'resize: the corner square, on the grid', Format('%d x %d', [Form.NameEdit.Width, Form.NameEdit.Height]));

  { the Edit menu's others: center in window, size to a value, lock }
  Designer.Select(Form.NameEdit);
  var Before := Form.NameEdit.Left;
  var BeforeWidth := Form.NameEdit.Width;
  Designer.AlignSelection(daCenterInWindowAcross);
  var Centered := Abs(Form.NameEdit.Left - (Form.Width - Form.NameEdit.Width) / 2) < 0.5;
  Designer.SizeSelectionTo(100, 0);
  var Sized := (Form.NameEdit.Width = 100);
  Form.NameEdit.SetBounds(Before, Form.NameEdit.Top, BeforeWidth, Form.NameEdit.Height);
  Designer.Locked := True;
  Designer.KeyDown(VK_RIGHT, False, True, False);
  var StayedLocked := Form.NameEdit.Left = Before;
  Designer.Locked := False;
  Check(Centered and Sized and StayedLocked, 'center in window, size to, lock controls',
    Format('%s %s %s', [BoolToStr(Centered, True), BoolToStr(Sized, True), BoolToStr(StayedLocked, True)]));
  { snap lines: the edit dragged until its left is 3 from the label's (the grid alone gives 20): 16, the label's }
  var LabelLeftNow := Form.NameLabel.Left;
  var EditLeftNow := Form.NameEdit.Left;
  var EditTopNow := Form.NameEdit.Top;
  Drag(EditLeftNow + 40, EditTopNow + 12, LabelLeftNow + 3 + 40, EditTopNow + 12);
  var Snapped := Form.NameEdit.Left;
  Designer.Select(Form.NameEdit);
  Form.NameEdit.SetBounds(EditLeftNow, EditTopNow, Form.NameEdit.Width, Form.NameEdit.Height);
  Check(Snapped = LabelLeftNow, 'snap lines: an edge meets a sibling''s', Format('%d (label %d)', [Snapped, LabelLeftNow]));
  { spacing: dropped 3 past the label's bottom + 8, the edit's top snaps to 8 under the label }
  var Wanted := Form.NameLabel.Top + Form.NameLabel.Height + 8;
  Drag(EditLeftNow + 40, EditTopNow + 12, EditLeftNow + 40, Wanted + 3 + 12);
  var SpacedTop := Form.NameEdit.Top;
  Designer.Select(Form.NameEdit);
  Form.NameEdit.SetBounds(EditLeftNow, EditTopNow, Form.NameEdit.Width, Form.NameEdit.Height);
  Check(SpacedTop = Wanted, 'snap lines: spacing under a sibling', Format('%d (wanted %d)', [SpacedTop, Wanted]));
  { baselines: beside the label, the edit's text line 2 above the label's (its top edge further off) - it moves onto it (Delphi's text snap line) }
  var LabelBaseline := Form.NameLabel.Top + Form.NameLabel.TextBaseline;
  var EditOwn := Form.NameEdit.TextBaseline;
  var BesideLeft := Form.NameLabel.Left + Form.NameLabel.Width + 40;
  var BesideTop := LabelBaseline - EditOwn - 2;
  Drag(EditLeftNow + 40, EditTopNow + 12, BesideLeft + 40, BesideTop + 12);
  var BaselineGap := Form.NameEdit.Top + EditOwn - LabelBaseline;
  var DroppedTop := Form.NameEdit.Top;
  Designer.Select(Form.NameEdit);
  Form.NameEdit.SetBounds(EditLeftNow, EditTopNow, Form.NameEdit.Width, Form.NameEdit.Height);
  Check((EditOwn > 0) and (Abs(BaselineGap) < 0.5), 'snap lines: text baselines meet',
    Format('gap %g (label baseline %g, edit %g; label %d+%d, edit top %d h %d, dropped at %g)', [BaselineGap, LabelBaseline, EditOwn,
    Form.NameLabel.Top, Form.NameLabel.Height, DroppedTop, Form.NameEdit.Height, BesideTop]));
  { Delphi's keys: Ctrl+arrow moves one pixel, an arrow selects the neighbour, Esc the parent }
  Designer.KeyDown(VK_RIGHT, False, True, False);
  var MovedByKey := Form.NameEdit.Left = 41;
  Designer.KeyDown(VK_UP, False, False, False);
  var Neighbour := Designer.Selected;
  Designer.KeyDown(VK_ESCAPE, False, False, False);
  Check(MovedByKey and (Neighbour = Form.NameLabel) and (Designer.Selected = Form),
    'keys: Ctrl+arrow moves, an arrow selects the neighbour, Esc the form',
    FloatToStr(Form.NameEdit.Left) + ' ' + (if Assigned(Neighbour) then Neighbour.Name else '-'));
  Designer.Select(Form.NameEdit);
  { Esc while dragging: everything back where it started }
  var BeforeLeft := Form.NameEdit.Left;
  Mouse(WM_LBUTTONDOWN, Form.NameEdit.Left + 4, Form.NameEdit.Top + 4);
  Mouse(WM_MOUSEMOVE, Form.NameEdit.Left + 44, Form.NameEdit.Top + 4);
  var DraggedTo := Form.NameEdit.Left;
  Designer.KeyDown(VK_ESCAPE, False, False, False);
  Mouse(WM_LBUTTONUP, Form.NameEdit.Left + 44, Form.NameEdit.Top + 4);
  Check((DraggedTo <> BeforeLeft) and (Form.NameEdit.Left = BeforeLeft) and (Designer.Selected = Form.NameEdit),
    'Esc while dragging: back', Format('%d -> %d -> %d', [BeforeLeft, DraggedTo, Form.NameEdit.Left]));

  { the base form's button: selected, not deleted, its handler not run }
  Mouse(WM_LBUTTONDOWN, 340, 190);
  Mouse(WM_LBUTTONUP, 340, 190);
  SendMessageW(Form.Handle, WM_KEYDOWN, VK_DELETE, 0);
  Check((Designer.Selected = Form.OkButton) and Designer.IsInherited(Form.OkButton) and
    (Form.FindComponent('OkButton') <> nil) and (Form.Clicks = 0),
    'inherited: selected, kept on Delete, no handler', Format('clicks=%d', [Form.Clicks]));

  var Added := Designer.AddControl(TButton, nil, 17, 101);
  var Missing := ComponentsWithoutField(Form);
  Check((Added.Name = 'Button1') and (Added.Left = 16) and (Added.Top = 100) and (Length(Missing) = 1) and
    (Missing[0] = 'Button1') and (Pos('Button1: TButton {', Designer.Save) > 0),
    'add: named after its class, on the grid, saved, needs a field', Added.Name);
  Check(Designer.DeleteSelected and (Form.FindComponent('Button1') = nil) and (Pos('Button1', Designer.Save) = 0),
    'delete: gone from the form and the file', '');

  { the palette: a class picked, a drag on the form places one in the dragged rectangle; a click,
    at its own size; a new label shows its name }
  Designer.PlaceClass := TLabel;
  Drag(200, 120, 300, 160);
  var Dragged := Form.FindComponent('Label1') as TLabel;
  Check(Assigned(Dragged) and (Dragged.Left = 200) and (Dragged.Top = 120) and (Dragged.Width = 100) and
    (Dragged.Height = 40) and (Dragged.Caption = 'Label1') and (Designer.PlaceClass = nil) and (Designer.Selected = Dragged),
    'place: a drag gives the rectangle, the caption is the name',
    if Assigned(Dragged) then Format('%d,%d %dx%d', [Dragged.Left, Dragged.Top, Dragged.Width, Dragged.Height]) else 'none');
  Designer.DeleteSelected;

  { a container: a check box placed on a panel goes inside it, at the panel's own coordinates;
    the panel deleted takes it along }
  Designer.PlaceClass := TPanel;
  Drag(200, 200, 320, 260);
  var Panel := Form.FindComponent('Panel1') as TPanel;
  Designer.PlaceClass := TCheckBox;
  Mouse(WM_LBUTTONDOWN, 212, 216);
  Mouse(WM_LBUTTONUP, 212, 216);
  var Box := Form.FindComponent('CheckBox1') as TCheckBox;
  Check(Assigned(Panel) and Assigned(Box) and (Box.Parent = Panel) and (Box.Left = 12) and (Box.Top = 16) and
    (Box.Caption = 'CheckBox1') and (Pos('CheckBox1: TCheckBox', Designer.Save) > 0),
    'container: placed inside the panel',
    if Assigned(Box) then Format('%s %d,%d', [Box.Parent.Name, Box.Left, Box.Top]) else 'none');
  { dragged out of the panel onto the form: the form's again, where it was dropped; back in: the panel's }
  Designer.SnapLines := False;
  Designer.Select(Box);
  Drag(212 + 40, 216 + 12, 212 + 40, 300 + 12);
  var OutParent := Box.Parent;
  var OutTop := Box.Top;
  Drag(212 + 40, 300 + 12, 212 + 40, 216 + 12);
  Check((OutParent = Form) and (OutTop = 300) and (Box.Parent = Panel) and (Box.Top = 16),
    'drag: out of a container and into it', Format('%s %d / %s %d', [OutParent.Name, OutTop, Box.Parent.Name, Box.Top]));
  Designer.SnapLines := True;
  { zoom: Ctrl+wheel up - the form drawn larger, its units the same; a click at the zoomed spot still hits the edit }
  var WidthBefore := Form.Width;
  SendMessageW(Form.Handle, WM_MOUSEWHEEL, WPARAM((120 shl 16) or $0008), 0);
  var Zoomed := Form.Zoom;
  var Client: TRect;
  GetClientRect(Form.Handle, Client);
  var ZoomedPixels := Client.Right;
  Form.Zoom := 1;
  Check((Abs(Zoomed - 1.1) < 0.001) and (Form.Width = WidthBefore) and (Abs(ZoomedPixels - Round(WidthBefore * Form.Scale * 1.1)) <= 2),
    'zoom: Ctrl+wheel', Format('zoom %g, width %g, pixels %d', [Zoomed, Form.Width, ZoomedPixels]));
  { a non-visual component: a tile; copied and pasted - Timer2, its tile a grid step lower right; both gone again }
  var Timer := Designer.AddComponent(Vcl.Timers.TTimer, 300, 200);
  var TimerCopy := Designer.SelectionText;
  var TimerPasted := Designer.PasteText(TimerCopy);
  var Timer2 := Form.FindComponent('Timer2');
  var Tile2 := if Assigned(Timer2) then Designer.TileOf(Timer2) else nil;
  Check(TimerPasted and Assigned(Tile2) and (Designer.ComponentOf(Designer.Selected) = Timer2) and (Tile2.Left = 308) and
    (Pos('DesignPosition = (300, 200)', TimerCopy) > 0), 'non-visual: a tile copied and pasted',
    Format('pasted=%s tile=%s left=%g copy=%d chars', [BoolToStr(TimerPasted, True), BoolToStr(Assigned(Tile2), True),
    if Assigned(Tile2) then Tile2.Left else -1, Length(TimerCopy)]));
  Designer.Select(Designer.TileOf(Timer));
  Designer.ToggleSelection(Tile2);
  Designer.DeleteSelected;
  CheckNewDatabase;
  { the clipboard as form text: the panel with its check box copied, pasted - new names, inside each other,
    a grid step lower right }
  Designer.Select(Panel);
  var Copied := Designer.SelectionText;
  Designer.Select(Form);
  var PastedOk := Designer.PasteText(Copied);
  var Panel2 := Form.FindComponent('Panel2') as TPanel;
  var Box2 := Form.FindComponent('CheckBox2') as TCheckBox;
  Check(PastedOk and (Pos('CheckBox1: TCheckBox', Copied) > 0) and Assigned(Panel2) and Assigned(Box2) and
    (Box2.Parent = Panel2) and (Panel2.Parent = Form) and (Panel2.Left = Panel.Left + 8) and (Designer.Selected = Panel2),
    'clipboard: copy and paste as form text', Format('ok=%s panel2=%s box2=%s parent=%s left=%d sel=%s', [BoolToStr(PastedOk, True), BoolToStr(Assigned(Panel2), True), BoolToStr(Assigned(Box2), True), if Assigned(Box2) and Assigned(Box2.Parent) then Box2.Parent.Name else '-', if Assigned(Panel2) then Panel2.Left else -1, if Assigned(Designer.Selected) then Designer.Selected.Name else '-']));
  Designer.Select(Panel2);
  Designer.DeleteSelected;
  Designer.Select(Panel);
  Designer.DeleteSelected;

  { several at once: Shift+click adds, a drag moves them together, a band on the empty form selects
    what it touches; arrows move them all }
  var LabelLeft := Form.NameLabel.Left;
  var EditLeft := Form.NameEdit.Left;
  Designer.Select(Form.NameLabel);
  SendMessageW(Form.Handle, WM_LBUTTONDOWN, MK_LBUTTON or 4 { MK_SHIFT },
    MAKELPARAM(Round((Form.NameEdit.Left + 4) * Form.Scale), Round((Form.NameEdit.Top + 4) * Form.Scale)));
  Mouse(WM_LBUTTONUP, Form.NameEdit.Left + 4, Form.NameEdit.Top + 4);
  var BothSelected := (Designer.SelectionCount = 2) and Designer.IsSelected(Form.NameEdit);
  Drag(Form.NameLabel.Left + 4, Form.NameLabel.Top + 4, Form.NameLabel.Left + 12, Form.NameLabel.Top + 4);
  var BothMoved := (Form.NameLabel.Left = LabelLeft + 8) and (Form.NameEdit.Left = EditLeft + 8);
  Designer.MoveSelected(-8, 0);
  Designer.Select(Form);
  Drag(2, 2, Form.NameEdit.Left + 10, Form.NameEdit.Top + 10);
  Check(BothSelected and BothMoved and (Form.NameLabel.Left = LabelLeft) and (Form.NameEdit.Left = EditLeft) and
    (Designer.SelectionCount = 2), 'several: Shift+click, moved together, a band',
    Format('both=%s moved=%s count=%d', [BoolToStr(BothSelected, True), BoolToStr(BothMoved, True), Designer.SelectionCount]));
  { Edit | Align, Size: to the first one; then back as it was }
  var EditTop := Form.NameEdit.Top;
  var EditWidth := Form.NameEdit.Width;
  Designer.Select(Form.NameLabel);
  Designer.ToggleSelection(Form.NameEdit);
  Designer.AlignSelection(daRights);
  var RightsAligned := Form.NameEdit.Left + Form.NameEdit.Width = Form.NameLabel.Left + Form.NameLabel.Width;
  Designer.SizeSelection(dsWidthSmallest);
  Check(RightsAligned and (Form.NameEdit.Width = Form.NameLabel.Width) and (Form.NameEdit.Top = EditTop),
    'align and size: to the first one', Format('%d %d', [Form.NameEdit.Left, Form.NameEdit.Width]));
  Form.NameEdit.SetBounds(EditLeft, EditTop, EditWidth, Form.NameEdit.Height);
  Designer.Select(Form);

  { the selection is drawn: Delphi's black size handles, the top-left one at the edit's corner }
  Designer.Select(Form.NameEdit);
  var Shot := ChangeFileExt(ParamStr(1), '.bmp');
  var FrameColor := PixelAt(Form.NameEdit.Left - 1, Form.NameEdit.Top - 1, Shot);
  Check(FrameColor = $000000, 'overlay: the size handles', '#' + IntToHex(FrameColor, 6));
  { the grid: a dot on (8, 8), the form's own color between dots }
  var GridDot := PixelAt(8, 8, Shot);
  var BetweenDots := PixelAt(12, 12, Shot);
  Check((GridDot <> BetweenDots) and (BetweenDots = $F5F5F5), 'grid: Delphi''s dots',
    '#' + IntToHex(GridDot, 6) + ' / #' + IntToHex(BetweenDots, 6));

  { an IDE opens the form without its class: a plain TForm, the base form's text first }
  var Plain := TForm.Create(nil);
  var Designed := TDesignedForm.Create(Plain, DesignFormDefTextForTest, 'DesignForm.form', [BaseDesignDefTextForTest]);
  Check((Length(Designed.Diagnostics) = 0) and (Designed.FormClassName = 'TDesignForm') and
    (Designed.BaseClassName = 'TBaseDesignForm') and (Designed.Events.Values['OkButton.OnClick'] = 'OkClick') and
    (Plain.FindComponent('NameEdit') is TEdit) and (Length(Designed.InheritedNames) = 1) and (Plain.Caption = '고객 입력'),
    'design load: into a TForm, class and handlers kept', if Length(Designed.Diagnostics) > 0 then
      Designed.Diagnostics[0].ToText else Designed.Events.CommaText);
  Check(Designed.Save = Saved, 'design load: saves the text its own class saves', Designed.Save.Replace(#10, ' / '));
  var PlainDesigner := TFormDesigner.CreateDesigned(Designed);
  PlainDesigner.Select(TControl(Plain.FindComponent('NameLabel')));
  PlainDesigner.MoveSelected(4, 0);
  var PlainChange := ChangedLines(Saved, PlainDesigner.Save);
  var LabelDeleted := PlainDesigner.DeleteSelected;
  { the label sizes itself to its caption (AutoSize, as Delphi's): 34 x 15, not the file's 120 x 24 }
  { the data source's screen wizard: a master-detail screen from a memory table's fields }
  var Table := TMemTable.Create(Designer.Form);
  Table.Name := 'Customers';
  Table.FieldDefs.Add('CustomerId', ftInteger);
  Table.FieldDefs.Add('FullName', ftString, 40);
  Table.FieldDefs.Add('Active', ftBoolean);
  Table.FieldDefs[1].Description := 'Full legal name';
  var Source := TDataSource.Create(Designer.Form);
  Source.Name := 'dsCustomers';
  Source.DataSet := Table;
  Table.CreateTable;
  Table.Open;
  Table.FieldByName('FullName').DisplayLabel := 'Customer name';
  Check((Table.FieldDefs.Find('FullName') <> nil) and (Table.FieldDefs.Find('FullName').Description = 'Full legal name') and
    (Table.FieldByName('FullName').Description = 'Full legal name') and (Table.FieldByName('Active').Description = ''),
    'field def: the description is kept', Table.FieldByName('FullName').Description);
  var Shown: TFieldSpecs := nil;
  for var Spec in FieldSpecsOf(Table) do
    if (Spec.Name = 'FullName') or (Spec.Name = 'Active') then
      Shown := Shown + [Spec];
  Vcl.Db.Design.MakeScreen(Designer, Source, stListAbove, 'Customers', Shown, True, 1);
  var WizardGrid := Designer.Form.FindComponent('grdCustomers') as TDBGrid;
  var WizardNavigator := Designer.Form.FindComponent('navCustomers') as TDBNavigator;
  var NameInput := Designer.Form.FindComponent('fldFullName') as TControl;
  var ActiveInput := Designer.Form.FindComponent('fldActive') as TControl;
  var NameLabel := Designer.Form.FindComponent('lblFullName') as TLabel;
  Check(Assigned(WizardGrid) and (WizardGrid.DataSource = Source) and Assigned(WizardNavigator) and
    (WizardNavigator.DataSource = Source) and Assigned(NameInput) and Assigned(ActiveInput) and
    (Designer.Form.FindComponent('fldCustomerId') = nil) and Assigned(NameLabel) and (NameLabel.Caption = 'Customer name') and
    (NameLabel.FocusControl = NameInput) and (GetStrProp(NameInput, 'DataField') = 'FullName') and
    (GetObjectProp(NameInput, 'DataSource') = Source) and (Designer.Form.FindComponent('lblActive') = nil),
    'data source: the screen wizard', Format('grid %s nav %s name %s active %s id-none %s label %s focus %s', [
      BoolToStr(Assigned(WizardGrid) and (WizardGrid.DataSource = Source), True), BoolToStr(Assigned(WizardNavigator), True),
      BoolToStr(Assigned(NameInput), True), BoolToStr(Assigned(ActiveInput), True),
      BoolToStr(Designer.Form.FindComponent('fldCustomerId') = nil, True), BoolToStr(Assigned(NameLabel) and (NameLabel.Caption = 'Customer name'), True),
      BoolToStr(Assigned(NameLabel) and (NameLabel.FocusControl = NameInput), True)]));
  { Active alone makes the table from the definitions (no CreateTable), again after the definitions change }
  var Lazy := TMemTable.Create(Designer.Form);
  Lazy.FieldDefs.Add('A', ftInteger);
  Lazy.Active := True;
  var FirstCount := Lazy.FieldCount;
  Lazy.Append;
  Lazy.Fields[0].AsInteger := 7;
  Lazy.Post;
  Lazy.Active := False;
  Lazy.FieldDefs.Add('B', ftString, 10);
  Lazy.Active := True;
  Check((FirstCount = 1) and (Lazy.FieldCount = 2) and (Lazy.FieldByName('B') <> nil),
    'data set: Active makes the table from the field definitions', Format('%d then %d', [FirstCount, Lazy.FieldCount]));
  Lazy.Free;
  { Active with nothing sensible to open: no error }
  var Odd := TMemTable.Create(Designer.Form);
  var OddResult := '';
  try
    Odd.Active := True;
    OddResult := 'empty ' + BoolToStr(Odd.Active, True);
    Odd.Active := False;
    Odd.FieldDefs.Add('X', ftUnknown);
    Odd.FieldDefs.Add('S', ftString, 0);
    Odd.FieldDefs.Add('Y', ftInteger);
    Odd.Active := True;
    OddResult := OddResult + '; odd ' + IntToStr(Odd.FieldCount);
  except
    on E: Exception do
      OddResult := OddResult + '; ' + string(E.ClassName) + ': ' + E.Message;
  end;
  Check(Pos(':', OddResult) = 0, 'data set: Active with odd definitions does not fail', OddResult);
  Odd.Free;
  { an open data set is not an "Active = True" in the form file }
  var FormText := Designer.Save;
  Check(Table.Active and (Pos('Customers: TMemoryTable', FormText) > 0) and (Pos('Active = ', FormText) = 0),
    'data set: Active is not kept in the form file', BoolToStr(Table.Active, True));
  var TableEditor := TMemTableEditor.Create(Table, Designer);
  Check((TableEditor.GetVerbCount = 3) and (TableEditor.GetVerbIcon(0) = 'field-text') and
    (TableEditor.GetVerb(1) = DataSetVerbName(0)) and (TableEditor.GetVerbIcon(2) = 'field-text') and
    (TableEditor.GetVerbIcon(1) = DataSetVerbIcon(0)), 'data set: the editor adds the wizard and the field list',
    IntToStr(TableEditor.GetVerbCount));
  TableEditor.Free;
  { a grid on the data source: its columns from the fields (once), cleared again }
  WizardGrid.Columns.Clear;
  var GridEditor := TDBGridEditor.Create(WizardGrid, Designer);
  GridEditor.ExecuteVerb(2);
  var MadeColumns := WizardGrid.Columns.Count;
  GridEditor.ExecuteVerb(2);
  var MadeAgain := WizardGrid.Columns.Count;
  var FirstField := if MadeColumns > 0 then WizardGrid.Columns[0].DataField else '';
  var FirstTitle := if MadeColumns > 1 then WizardGrid.Columns[1].Title else '';
  GridEditor.ExecuteVerb(1);
  Check((GridEditor.GetVerbCount = 5) and (MadeColumns = Table.FieldCount) and (MadeAgain = MadeColumns) and
    (FirstField = Table.Fields[0].FieldName) and (WizardGrid.Columns.Count = 0), 'data grid: columns from the fields',
    Format('verbs %d columns %d/%d fields %d first %s second title %s', [GridEditor.GetVerbCount, MadeColumns, MadeAgain,
    Table.FieldCount, FirstField, FirstTitle]));
  GridEditor.Free;
  { the form's designer goes only now: the data source checks above work on its form (it was freed before them, and
    the data set then took a freed object for its owner - it held as long as the memory was not given out again) }
  Form.Designer := nil;
  Designer.Free;
  Check((PlainChange = '[Bounds = (16, 16, 34, 15) -> Bounds = (20, 16, 34, 15)]') and
    PlainDesigner.IsInherited(Plain.FindComponent('OkButton')) and LabelDeleted,
    'design load: the designer edits it, one line', PlainChange);
  PlainDesigner.Free;
  Designed.Free;
  Plain.Free;
  Counter.Free;
  Report.SaveToFile(ParamStr(1), TEncoding.UTF8);
  Report.Free;
  ExitCode := if Failed > 0 then 1 else 0;
end.