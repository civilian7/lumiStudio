/// <summary>Delphi's names that kept whole library units from compiling, and that each does what Delphi's does.</summary>
unit DelphiUnitsTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Imm,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.GraphUtil,
  Vcl.Direct2D,
  Vcl.Imaging.jpeg,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Panel,
  Vcl.ActnList,
  Vcl.Edit,
  Vcl.Buttons,
  Vcl.StatusBar,
  Vcl.UIAProvider,
  Vcl.Themes,
  Vcl.Wic,
  Vcl.Mask,
  Vcl.Printers,
  DelphiDialogs,
  DelphiGrid,
  DelphiLabeledEdit;
{$ENDREGION}

type
  TDelphiUnitsTests = class(TTestCase)
  private
    procedure Ran(Sender: TObject);
    procedure RanByList(Action: TBasicAction; var Handled: Boolean);
  published
    procedure DisableIfNoHandler_DisablesWhatNothingExecutes;
    procedure DisableIfNoHandler_NotWhatTheListExecutes;
    procedure DisableIfNoHandler_OffInADescendant;
    procedure Grid_VisibleColumnsAndRows;
    procedure SetIme_CalledWithTheFocus;
    procedure ImeMode_DisabledOnlyWhileFocused;
    procedure ImeMode_OfAnEditOnceAndBack;
    procedure Win32NLSEnableIME_LeavesTheOtherControls;
    procedure StatusBar_SimplePanel;
    procedure Jpeg_QualityCounts;
    procedure Jpeg_UnchangedIsWrittenBack;
    procedure Jpeg_QualityOfTheBitmapWriterCounts;
    procedure Jpeg_IsWhatAPictureLoads;
    procedure GradientFillCanvas_BothWays;
    procedure StyleServices_AreOff;
    procedure EDBEditError_IsRaisedByAnOverride;
    procedure DrawTextBiDiModeFlags_Follow;
    procedure PaintTo_DrawsTheControlAndItsChildren;
    procedure PaintTo_KeepsWhatShowsThrough;
    procedure PaintTo_NeedsAWindow;
    procedure LabeledEdit_LabelFollows;
    procedure LabeledEdit_IsKeptInAForm;
    procedure PageSetupDialog_Defaults;
    procedure PageSetupDialog_IsKeptInAForm;
  end;

implementation

type
  { as a library has it: the constructor turns it off }
  TLibraryAction = class(TAction)
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TFocusBox = class(TCustomControl)
  protected
    procedure SetIme(AWindow: HWND); overload; override;
    procedure ResetIme(AWindow: HWND); overload; override;
  public
    SetCount, ResetCount: Integer;
    property ImeMode;
  end;

  TBarProbe = class(TStatusBar)
  end;

{ as a library has it: an error in the place of the warning }
type
  TStrictMask = class(TMaskEdit)
  public
    procedure ValidateError; override;
  end;

  TColorBlock = class(TCustomControl)
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    Tone: TColor;
  end;

procedure TStrictMask.ValidateError;
begin
  raise EDBEditError.Create('not complete');
end;

{ its left half: the other shows what is behind }
procedure TColorBlock.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  ACanvas.FillRect(Rect(0, 0, Width div 2, Height), Tone);
end;

constructor TLibraryAction.Create(AOwner: TComponent);
begin
  inherited;
  DisableIfNoHandler := False;
end;

procedure TFocusBox.SetIme(AWindow: HWND);
begin
  Inc(SetCount);
  inherited SetIme(AWindow);
end;

procedure TFocusBox.ResetIme(AWindow: HWND);
begin
  Inc(ResetCount);
  inherited ResetIme(AWindow);
end;

procedure TDelphiUnitsTests.Ran(Sender: TObject);
begin
end;

procedure TDelphiUnitsTests.RanByList(Action: TBasicAction; var Handled: Boolean);
begin
  Handled := True;
end;

procedure TDelphiUnitsTests.DisableIfNoHandler_DisablesWhatNothingExecutes;
begin
  var List := TActionList.Create(nil);
  try
    var Idle := TAction.Create(List);
    Idle.ActionList := List;
    Chk.IsTrue(Idle.DisableIfNoHandler, 'on for a TAction');
    Idle.Update;
    Chk.IsFalse(Idle.Enabled, 'nothing would run');

    var Used := TAction.Create(List);
    Used.ActionList := List;
    Used.OnExecute := Ran;
    Used.Update;
    Chk.IsTrue(Used.Enabled, 'its OnExecute runs');
    Used.Enabled := False;
    Used.Update;
    Chk.IsFalse(Used.Enabled, 'what the program disabled stays so');

    var Plain := TCustomAction.Create(List);
    Plain.ActionList := List;
    Plain.Update;
    Chk.IsTrue(Plain.Enabled, 'off for a TCustomAction');
  finally
    List.Free;
  end;
end;

procedure TDelphiUnitsTests.DisableIfNoHandler_NotWhatTheListExecutes;
begin
  var List := TActionList.Create(nil);
  try
    List.OnExecute := RanByList;
    var Action := TAction.Create(List);
    Action.ActionList := List;
    Action.Update;
    Chk.IsTrue(Action.Enabled, 'the list runs it');
  finally
    List.Free;
  end;
end;

procedure TDelphiUnitsTests.DisableIfNoHandler_OffInADescendant;
begin
  var Action := TLibraryAction.Create(nil);
  try
    Action.Update;
    Chk.IsTrue(Action.Enabled, 'it executes itself');
  finally
    Action.Free;
  end;
end;

procedure TDelphiUnitsTests.Grid_VisibleColumnsAndRows;
begin
  var Form := TForm.CreateNew(nil);
  try
    Form.SetBounds(-4000, 100, 700, 500);
    var Grid := TStringGrid.Create(Form);
    Grid.Parent := Form;
    Grid.SetBounds(0, 0, 330, 200);
    Grid.DefaultColWidth := 50;
    Grid.ColCount := 20;
    Grid.RowCount := 100;
    Grid.FixedCols := 1;
    Grid.FixedRows := 1;
    Form.Show;
    Application.ProcessMessages;

    var Columns := Grid.VisibleColCount;
    Chk.IsTrue((Columns >= 4) and (Columns <= 6), 'the columns seen: ' + IntToStr(Columns));
    var Last := Grid.CellRect(Grid.LeftCol + Columns - 1, 1);
    Chk.IsTrue(Last.Right <= Grid.ClientWidth, 'the last of them is wholly seen');
    var Past := Grid.CellRect(Grid.LeftCol + Columns, 1);
    Chk.IsTrue(Past.Right > Grid.ClientWidth - 24, 'the next one is not');

    var Rows := Grid.VisibleRowCount;
    Chk.IsTrue(Rows > 2, 'the rows seen: ' + IntToStr(Rows));
    Chk.IsTrue(Grid.CellRect(1, Grid.TopRow + Rows - 1).Bottom <= Grid.ClientHeight, 'the last of them is wholly seen');

    { fewer than there is room for }
    Grid.ColCount := 3;
    Chk.AreEqual(2, Grid.VisibleColCount, 'without the fixed one');
    Grid.RowCount := 4;
    Application.ProcessMessages;
    Chk.AreEqual(3, Grid.VisibleRowCount, 'without the fixed row');
  finally
    Form.Free;
  end;
end;

function HasIme(AWindow: HWND): Boolean;
begin
  var Context := ImmGetContext(AWindow);
  Result := Context <> 0;
  if Result then
    ImmReleaseContext(AWindow, Context);
end;

{ a form off the screen with the keyboard focus }
function FocusedForm: TForm;
begin
  Result := TForm.CreateNew(nil);
  Result.SetBounds(-4000, 100, 400, 300);
  Result.Show;
  SetActiveWindow(Result.Handle);
  Winapi.Windows.SetFocus(Result.Handle);
  Application.ProcessMessages;
end;

procedure TDelphiUnitsTests.SetIme_CalledWithTheFocus;
begin
  var Form := FocusedForm;
  try
    var First := TFocusBox.Create(Form);
    First.Parent := Form;
    var Second := TFocusBox.Create(Form);
    Second.Parent := Form;
    First.SetFocus;
    Chk.AreEqual(1, First.SetCount, 'on coming in');
    Chk.AreEqual(0, First.ResetCount, 'not yet');
    Second.SetFocus;
    Chk.AreEqual(1, First.ResetCount, 'on leaving');
    Chk.AreEqual(1, Second.SetCount, 'the other');
  finally
    Form.Free;
  end;
end;

procedure TDelphiUnitsTests.ImeMode_DisabledOnlyWhileFocused;
begin
  var Form := FocusedForm;
  try
    Chk.IsTrue(HasIme(Form.Handle), 'an input method context to begin with');
    var Off := TFocusBox.Create(Form);
    Off.Parent := Form;
    Off.ImeMode := imDisable;
    var Other := TFocusBox.Create(Form);
    Other.Parent := Form;
    Chk.IsTrue(HasIme(Form.Handle), 'not before it has the focus');
    Off.SetFocus;
    Chk.IsFalse(HasIme(Form.Handle), 'off');
    Other.SetFocus;
    Chk.IsTrue(HasIme(Form.Handle), 'back');
    Other.ImeMode := imDisable;
    Chk.IsFalse(HasIme(Form.Handle), 'at once when it has the focus');
    Other.Free;
    Chk.IsTrue(HasIme(Form.Handle), 'back when it is freed with it');
  finally
    Form.Free;
  end;
end;

procedure TDelphiUnitsTests.ImeMode_OfAnEditOnceAndBack;
begin
  var Form := FocusedForm;
  try
    var Number := TEdit.Create(Form);
    Number.Parent := Form;
    Number.ImeMode := imDisable;
    var Text := TEdit.Create(Form);
    Text.Parent := Form;
    Number.SetFocus;
    Chk.IsFalse(HasIme(Form.Handle), 'off');
    Text.SetFocus;
    Chk.IsTrue(HasIme(Form.Handle), 'back');
  finally
    Form.Free;
  end;
end;

procedure TDelphiUnitsTests.Win32NLSEnableIME_LeavesTheOtherControls;
begin
  var Form := FocusedForm;
  try
    var Number := TEdit.Create(Form);
    Number.Parent := Form;
    var Text := TEdit.Create(Form);
    Text.Parent := Form;
    Chk.IsTrue(Win32NLSEnableIME(Number.Handle, False), 'it was on');
    Chk.IsTrue(HasIme(Form.Handle), 'the window keeps it');
    Text.SetFocus;
    Chk.IsTrue(HasIme(Form.Handle), 'the other edit has it');
    Number.SetFocus;
    Chk.IsFalse(HasIme(Form.Handle), 'this one has not');
    Chk.IsFalse(Win32NLSEnableIME(Number.Handle, True), 'it was off');
    Chk.IsTrue(HasIme(Form.Handle), 'on again at once');

    { a real window }
    Chk.IsTrue(Win32NLSEnableIME(Form.Handle, False), 'the window''s was on');
    Chk.IsFalse(HasIme(Form.Handle), 'the window''s');
    Chk.IsFalse(Win32NLSEnableIME(Form.Handle, True), 'the window''s was off');
    Chk.IsTrue(HasIme(Form.Handle), 'the window''s again');
  finally
    Form.Free;
  end;
end;

procedure TDelphiUnitsTests.StatusBar_SimplePanel;
begin
  var Form := TForm.CreateNew(nil);
  try
    Form.SetBounds(-4000, 100, 400, 300);
    var Bar := TBarProbe.Create(Form);
    Bar.Parent := Form;
    Bar.Panels.Add('first').Text := 'one';
    var Inside := TPanel.Create(Form);
    Inside.Parent := Bar;
    Bar.Panels.Add('second').Control := Inside;
    Form.Show;
    Application.ProcessMessages;
    Chk.IsFalse(Bar.SimplePanel, 'the panels by default');
    Chk.IsTrue(Inside.Visible, 'a panel''s control');

    Bar.SimpleText := 'just this';
    Bar.SimplePanel := True;
    Chk.IsFalse(Inside.Visible, 'the control goes with its panel');
    var Seen := Bar.UIAElements;
    Chk.AreEqual(1, Length(Seen), 'one text');
    Chk.AreEqual('just this', Seen[0].Name, 'SimpleText');
    Chk.AreEqual(2, Bar.Panels.Count, 'the panels are kept');

    Bar.SimplePanel := False;
    Chk.IsTrue(Inside.Visible, 'back');
    Chk.AreEqual('one', Bar.UIAElements[0].Name, 'the first panel again');
  finally
    Form.Free;
  end;
end;

{ a picture that compresses: every point another color }
function Colorful: TBitmap;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf24bit;
  Result.SetSize(64, 64);
  for var I := 0 to 63 do
    for var J := 0 to 63 do
      Result.Canvas.Pixels[I, J] := RGB((I * 37) and 255, (J * 53) and 255, (I * J) and 255);
end;

function Written(AImage: TJPEGImage): TBytes;
begin
  var Target := TBytesStream.Create;
  try
    AImage.SaveToStream(Target);
    Result := Copy(Target.Bytes, 0, Target.Size);
  finally
    Target.Free;
  end;
end;

procedure TDelphiUnitsTests.Jpeg_QualityCounts;
begin
  var Source := Colorful;
  var Image := TJPEGImage.Create;
  try
    Chk.AreEqual(90, Image.CompressionQuality, 'Delphi''s default');
    Image.Assign(Source);
    var Good := Written(Image);
    Chk.IsTrue((Good[0] = $FF) and (Good[1] = $D8), 'a JPEG');
    Image.CompressionQuality := 10;
    var Small := Written(Image);
    Chk.IsTrue(Length(Small) < Length(Good) div 2, 'a lower quality is smaller: ' + IntToStr(Length(Small)) + ' of ' +
      IntToStr(Length(Good)));
    Image.Compress;
    Chk.AreEqual(Length(Small), Length(Written(Image)), 'Compress gives the same');

    { a file too, whatever it is called }
    var FileName := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + 'quality.dat';
    Image.SaveToFile(FileName);
    try
      Image.LoadFromFile(FileName);
      Chk.AreEqual(64, Image.Width, 'read again');
      Chk.AreEqual(Length(Small), Length(Written(Image)), 'the same bytes');
    finally
      System.SysUtils.DeleteFile(FileName);
    end;
  finally
    Image.Free;
    Source.Free;
  end;
end;

procedure TDelphiUnitsTests.Jpeg_UnchangedIsWrittenBack;
begin
  var Source := Colorful;
  var First := TJPEGImage.Create;
  var Second := TJPEGImage.Create;
  try
    First.CompressionQuality := 30;
    First.Assign(Source);
    var Data := Written(First);
    var Stream := TBytesStream.Create(Data);
    try
      Second.LoadFromStream(Stream);
    finally
      Stream.Free;
    end;
    var Again := Written(Second);
    Chk.IsTrue((Length(Again) = Length(Data)) and CompareMem(@Again[0], @Data[0], Length(Data)), 'byte for byte');

    { another picture, or none }
    Source.Canvas.Brush.Color := clRed;
    Source.Canvas.FillRect(Rect(0, 0, 64, 64));
    Second.Assign(Source);
    Chk.IsTrue(Length(Written(Second)) < Length(Data), 'the new picture');
    Second.Assign(nil);
    Chk.AreEqual(0, Length(Written(Second)), 'nothing');
  finally
    Second.Free;
    First.Free;
    Source.Free;
  end;
end;

procedure TDelphiUnitsTests.Jpeg_QualityOfTheBitmapWriterCounts;
begin
  var Source := Colorful;
  var Good := TMemoryStream.Create;
  var Small := TMemoryStream.Create;
  try
    Chk.IsTrue(TWic.SaveToStream(Source, Good, wfJpeg, 95), 'written');
    Chk.IsTrue(TWic.SaveToStream(Source, Small, wfJpeg, 10), 'written smaller');
    Chk.IsTrue(Small.Size < Good.Size div 2, 'smaller');
  finally
    Small.Free;
    Good.Free;
    Source.Free;
  end;
end;

procedure TDelphiUnitsTests.Jpeg_IsWhatAPictureLoads;
begin
  var Source := Colorful;
  var Image := TJPEGImage.Create;
  var Picture := TPicture.Create;
  var Stream := TMemoryStream.Create;
  try
    Image.Assign(Source);
    Image.SaveToStream(Stream);
    Stream.Position := 0;
    Picture.LoadFromStream(Stream);
    Chk.IsTrue(Picture.Graphic is TJPEGImage, 'a TJPEGImage');
    Chk.AreEqual(1, Length(GraphicFilter(TJPEGImage).Split(['*.jpg)'])) - 1, 'once in the filter');
  finally
    Stream.Free;
    Picture.Free;
    Image.Free;
    Source.Free;
  end;
end;

procedure TDelphiUnitsTests.GradientFillCanvas_BothWays;
begin
  var Bitmap := TBitmap.Create;
  try
    Bitmap.PixelFormat := pf32bit;
    Bitmap.SetSize(100, 100);
    GradientFillCanvas(Bitmap.Canvas, clBlack, clWhite, Rect(0, 0, 100, 100), gdHorizontal);
    Chk.IsTrue(GetRValue(Bitmap.Canvas.Pixels[1, 50]) < 20, 'dark on the left');
    Chk.IsTrue(GetRValue(Bitmap.Canvas.Pixels[98, 50]) > 235, 'light on the right');
    Chk.IsTrue(Abs(GetRValue(Bitmap.Canvas.Pixels[50, 5]) - 128) < 10, 'between in the middle');
    Chk.AreEqual(Integer(Bitmap.Canvas.Pixels[50, 5]), Integer(Bitmap.Canvas.Pixels[50, 95]), 'the same all the way down');
    GradientFillCanvas(Bitmap.Canvas, clRed, clBlue, Rect(0, 0, 100, 100), gdVertical);
    Chk.IsTrue(GetRValue(Bitmap.Canvas.Pixels[50, 1]) > 235, 'red at the top');
    Chk.IsTrue(GetBValue(Bitmap.Canvas.Pixels[50, 98]) > 235, 'blue at the bottom');
  finally
    Bitmap.Free;
  end;
end;

procedure TDelphiUnitsTests.StyleServices_AreOff;
begin
  { as Delphi code asks }
  var Drawn := if StyleServices.Enabled then 'style' else 'plain';
  Chk.AreEqual('plain', Drawn, 'the way without styles');
  Chk.IsFalse(StyleServices.Available, 'none to be had');
  Chk.IsTrue(StyleServices.IsSystemStyle, 'no style of the program''s');
  Chk.IsTrue(StyleServices.GetSystemColor(clBtnFace) = clBtnFace, 'a color stays');
end;

procedure TDelphiUnitsTests.EDBEditError_IsRaisedByAnOverride;
begin
  var Box := TStrictMask.Create(nil);
  var Raised := False;
  try
    try
      Box.ValidateError;
    except
      on EDBEditError do
        Raised := True;
    end;
    Chk.IsTrue(Raised, 'raised and caught by its name');
  finally
    Box.Free;
  end;
end;

procedure TDelphiUnitsTests.DrawTextBiDiModeFlags_Follow;
begin
  var Box := TFocusBox.Create(nil);
  try
    Chk.AreEqual(DT_VCENTER, Box.DrawTextBiDiModeFlags(DT_VCENTER), 'left to right: as given');
    Box.BiDiMode := bdRightToLeft;
    Chk.AreEqual(DT_VCENTER or DT_RIGHT or DT_RTLREADING, Box.DrawTextBiDiModeFlags(DT_VCENTER), 'left becomes right');
    Chk.AreEqual(DT_RTLREADING, Box.DrawTextBiDiModeFlags(DT_RIGHT), 'right becomes left');
    Chk.AreEqual(DT_CENTER or DT_RTLREADING, Box.DrawTextBiDiModeFlags(DT_CENTER), 'the middle stays');
    Box.BiDiMode := bdRightToLeftReadingOnly;
    Chk.AreEqual(DT_RIGHT or DT_RTLREADING, Box.DrawTextBiDiModeFlags(DT_RIGHT), 'reading only');
    Chk.AreEqual(DT_RTLREADING, TControl(Box).DrawTextBiDiModeFlags(0), 'through a TControl');
  finally
    Box.Free;
  end;
end;

function Block(AOwner: TWinControl; ALeft, ATop, AWidth, AHeight: Integer; ATone: TColor): TColorBlock;
begin
  Result := TColorBlock.Create(AOwner);
  Result.Tone := ATone;
  Result.Parent := AOwner;
  Result.SetBounds(ALeft, ATop, AWidth, AHeight);
end;

procedure TDelphiUnitsTests.PaintTo_DrawsTheControlAndItsChildren;
begin
  var Form := TForm.CreateNew(nil);
  var Bitmap := TBitmap.Create;
  try
    Form.SetBounds(0, 0, 300, 200);
    var Outer := Block(Form, 30, 40, 100, 60, clRed);
    Block(Outer, 60, 10, 40, 20, clBlue);
    { its half: 50 wide }
    Form.HandleNeeded;
    Bitmap.PixelFormat := pf32bit;
    Bitmap.SetSize(200, 100);
    Bitmap.Canvas.Brush.Color := clLime;
    Bitmap.Canvas.FillRect(Rect(0, 0, 200, 100));
    Outer.PaintTo(Bitmap.Canvas, 5, 7);
    Chk.IsTrue(Bitmap.Canvas.Pixels[5, 7] = clRed, 'its corner at X, Y');
    Chk.IsTrue(Bitmap.Canvas.Pixels[4, 7] = clLime, 'nothing before it');
    Chk.IsTrue(Bitmap.Canvas.Pixels[5 + 48, 7 + 58] = clRed, 'a pixel for a unit');
    Chk.IsTrue(Bitmap.Canvas.Pixels[5 + 65, 7 + 15] = clBlue, 'the child');
    Outer.PaintTo(Bitmap.Canvas.Handle, 100, 0);
    Chk.IsTrue(Bitmap.Canvas.Pixels[102, 2] = clRed, 'onto a device context');
  finally
    Bitmap.Free;
    Form.Free;
  end;
end;

procedure TDelphiUnitsTests.PaintTo_KeepsWhatShowsThrough;
begin
  var Form := TForm.CreateNew(nil);
  var Bitmap := TBitmap.Create;
  try
    var Half := Block(Form, 0, 0, 80, 40, clRed);
    Form.HandleNeeded;
    Bitmap.PixelFormat := pf32bit;
    Bitmap.SetSize(80, 40);
    Bitmap.Canvas.Brush.Color := clLime;
    Bitmap.Canvas.FillRect(Rect(0, 0, 80, 40));
    Half.PaintTo(Bitmap.Canvas, 0, 0);
    Chk.IsTrue(Bitmap.Canvas.Pixels[10, 10] = clRed, 'what it paints');
    Chk.IsTrue(Bitmap.Canvas.Pixels[70, 10] = clLime, 'what was there where it paints nothing');
  finally
    Bitmap.Free;
    Form.Free;
  end;
end;

procedure TDelphiUnitsTests.PaintTo_NeedsAWindow;
begin
  var Box := TFocusBox.Create(nil);
  var Bitmap := TBitmap.Create;
  var Raised := False;
  try
    Bitmap.SetSize(10, 10);
    try
      Box.PaintTo(Bitmap.Canvas, 0, 0);
    except
      on EInvalidOperation do
        Raised := True;
    end;
    Chk.IsTrue(Raised, 'said, not left blank');
  finally
    Bitmap.Free;
    Box.Free;
  end;
end;

procedure TDelphiUnitsTests.LabeledEdit_LabelFollows;
begin
  var Form := TForm.CreateNew(nil);
  try
    var Box := TLabeledEdit.Create(Form);
    Box.Parent := Form;
    Box.SetBounds(100, 80, 120, 24);
    Box.EditLabel.Caption := 'Amount';
    Chk.IsTrue(Box.EditLabel.Parent = Form, 'beside it, not in it');
    Chk.IsTrue(Box.EditLabel.FocusControl = Box, 'a click goes to the edit');
    Chk.AreEqual(100, Box.EditLabel.Left, 'above: at its left');
    Chk.AreEqual(80 - 3 - Box.EditLabel.Height, Box.EditLabel.Top, 'above: 3 over it');
    Box.LabelPosition := lpLeft;
    Chk.AreEqual(100 - 3 - Box.EditLabel.Width, Box.EditLabel.Left, 'on the left');
    Box.EditLabel.Caption := 'A much longer caption';
    Chk.AreEqual(100 - 3 - Box.EditLabel.Width, Box.EditLabel.Left, 'a longer caption');
    Box.LabelPosition := lpBelow;
    Box.LabelSpacing := 6;
    Box.Top := 50;
    Chk.AreEqual(50 + Box.Height + 6, Box.EditLabel.Top, 'below, moved along');
    Box.LabelPosition := lpRight;
    Box.Left := 40;
    Chk.AreEqual(40 + 120 + 6, Box.EditLabel.Left, 'on the right');
    Box.Enabled := False;
    Chk.IsFalse(Box.EditLabel.Enabled, 'disabled with it');
    Box.Visible := False;
    Chk.IsFalse(Box.EditLabel.Visible, 'hidden with it');
    Box.EditLabel.Free;
    Chk.IsTrue(Box.EditLabel = nil, 'the label may go first');
    Box.Left := 10;
  finally
    Form.Free;
  end;
end;

procedure TDelphiUnitsTests.LabeledEdit_IsKeptInAForm;
begin
  var Form := TForm.CreateNew(nil);
  var Stream := TMemoryStream.Create;
  try
    var Box := TLabeledEdit.Create(nil);
    Box.SetBounds(100, 80, 120, 24);
    Box.EditLabel.Caption := 'Amount';
    Box.LabelPosition := lpLeft;
    Box.LabelSpacing := 9;
    Stream.WriteComponent(Box);
    Box.Free;
    Stream.Position := 0;
    var Copy := TLabeledEdit.Create(Form);
    Copy.Parent := Form;
    Stream.ReadComponent(Copy);
    Chk.AreEqual('Amount', Copy.EditLabel.Caption, 'the caption of the label');
    Chk.IsTrue(Copy.LabelPosition = lpLeft, 'where it is');
    Chk.AreEqual(100 - 9 - Copy.EditLabel.Width, Copy.EditLabel.Left, 'placed');
  finally
    Stream.Free;
    Form.Free;
  end;
end;

procedure TDelphiUnitsTests.PageSetupDialog_Defaults;
begin
  var Dialog := TPageSetupDialog.Create(nil);
  try
    Chk.IsTrue(Dialog.Options = [psoDefaultMinMargins], 'the options');
    Chk.IsTrue(Dialog.Units = pmDefault, 'the units');
    if Printer.Printers.Count = 0 then
    begin
      Chk.IsFalse(Dialog.GetDefaults, 'no printer');
      Exit;
    end;
    Dialog.Units := pmMillimeters;
    Chk.IsTrue(Dialog.GetDefaults, 'asked');
    var Metric := Dialog.PageWidth;
    Chk.IsTrue((Metric > 1000) and (Dialog.PageHeight > 1000), 'hundredths of a millimeter');
    Dialog.Units := pmInches;
    Chk.IsTrue(Dialog.GetDefaults, 'asked in inches');
    Chk.IsTrue(Abs(Dialog.PageWidth * 2.54 - Metric) < 20, 'the same paper');
  finally
    Dialog.Free;
  end;
end;

procedure TDelphiUnitsTests.PageSetupDialog_IsKeptInAForm;
begin
  var Stream := TMemoryStream.Create;
  var Dialog := TPageSetupDialog.Create(nil);
  var Copy := TPageSetupDialog.Create(nil);
  try
    Dialog.Options := [psoMargins, psoDisablePrinter];
    Dialog.Units := pmMillimeters;
    Dialog.MarginLeft := 1500;
    Dialog.PageWidth := 14800;
    Stream.WriteComponent(Dialog);
    Stream.Position := 0;
    Stream.ReadComponent(Copy);
    Chk.IsTrue(Copy.Options = [psoMargins, psoDisablePrinter], 'the options');
    Chk.IsTrue(Copy.Units = pmMillimeters, 'the units');
    Chk.AreEqual(1500, Copy.MarginLeft, 'a margin');
    Chk.AreEqual(14800, Copy.PageWidth, 'the paper');
  finally
    Copy.Free;
    Dialog.Free;
    Stream.Free;
  end;
end;

initialization
  RegisterTest(TDelphiUnitsTests);

end.
