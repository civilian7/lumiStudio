unit FormFileParentTests;

{ A form file's children of a container that keeps them in a part of its own (TContentPanel's Content, TGridBox's grid):
  read into that part, written in the container's block, and the designer puts them there. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Base.Controls,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.Buttons,
  Vcl.Panel,
  Vcl.ScrollBox,
  Vcl.ContentPanel,
  Vcl.GridBox,
  Vcl.FormFile,
  Vcl.FormFile.Design,
  Vcl.Designer;
{$ENDREGION}

type
  TParentTestForm = class(TForm)
  published
    Box: TContentPanel;
    Table: TGridBox;
    Name1: TLabel;
    Edit1: TEdit;
    Inner: TPanel;
    Button1: TButton;
    Cell1: TEdit;
  end;

  TLabelTestForm = class(TForm)
  published
    Fixed: TLabel;
    Fitted: TLabel;
    AtRight: TLabel;
  end;

  TFormFileParentTests = class(TTestCase)
  private
    FForm: TParentTestForm;
    FDesigner: TFormDesigner;
    procedure Load(AForm: TForm);
    function  Part(const AName: string): TControl;
    procedure Mouse(AMessage: UINT; X, Y: Single);
    procedure Design;
    procedure DragTo(AControl: TControl; X, Y: Single);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Read_IntoTheContent;
    procedure Read_LabelSizeWhateverTheOrder;
    procedure HeaderContent_IsWrittenOnce;
    procedure Read_AnchoredToTheRight;
    procedure Read_IntoTheGridOfABox;
    procedure Saved_AsItWasRead;
    procedure Designer_AddsIntoTheContent;
    procedure Designer_DropsIntoTheContent;
    procedure Designer_FindsAContainerInTheContent;
    procedure Designer_PastesIntoTheContent;
  end;

implementation

const
  FORM_TEXT =
    'format 1'#10 +
    'form Form1: TParentTestForm {'#10 +
    '  Width = 640'#10 +
    '  Height = 480'#10 +
    '  Box: TContentPanel {'#10 +
    '    Bounds = (20, 20, 400, 300)'#10 +
    '    HeaderHeight = 40'#10 +
    '    Title.Text = "Title"'#10 +
    '    Name1: TLabel {'#10 +
    '      Bounds = (10, 6, 80, 20)'#10 +
    '      Caption = "Name"'#10 +
    '    }'#10 +
    '    Edit1: TEdit {'#10 +
    '      Bounds = (100, 6, 280, 26)'#10 +
    '      Anchors = [akLeft, akTop, akRight]'#10 +
    '    }'#10 +
    '    Inner: TPanel {'#10 +
    '      Bounds = (200, 60, 160, 120)'#10 +
    '    }'#10 +
    '  }'#10 +
    '  Table: TGridBox {'#10 +
    '    Bounds = (440, 20, 180, 200)'#10 +
    '    Cell1: TEdit {'#10 +
    '      Bounds = (0, 0, 80, 26)'#10 +
    '    }'#10 +
    '  }'#10 +
    '  Button1: TButton {'#10 +
    '    Bounds = (480, 400, 80, 30)'#10 +
    '  }'#10 +
    '}'#10;

procedure TFormFileParentTests.SetUp;
begin
  RegisterClasses([TParentTestForm, TContentPanel, TGridBox, TLabel, TEdit, TButton, TPanel, TScrollBox]);
  FForm := TParentTestForm.CreateNew(nil);
  Load(FForm);
end;

procedure TFormFileParentTests.TearDown;
begin
  if Assigned(FDesigner) then
  begin
    Vcl.Base.Controls.TWinControl(FForm).Designer := nil;
    FreeAndNil(FDesigner);
  end;
  FreeAndNil(FForm);
end;

procedure TFormFileParentTests.Load(AForm: TForm);
begin
  AForm.Name := 'Form1';
  LoadFormText(AForm, FORM_TEXT, 'Form1.form');
end;

function TFormFileParentTests.Part(const AName: string): TControl;
begin
  Result := FForm.FindComponent(AName) as TControl;
  Chk.IsTrue(Assigned(Result), AName);
end;

procedure TFormFileParentTests.Mouse(AMessage: UINT; X, Y: Single);
begin
  SendMessage(FForm.Handle, AMessage, if AMessage = WM_LBUTTONUP then 0 else MK_LBUTTON,
    MakeLParam(Word(Round(X * FForm.Scale)), Word(Round(Y * FForm.Scale))));
end;

procedure TFormFileParentTests.Design;
begin
  FForm.HandleNeeded;
  FDesigner := TFormDesigner.Create(FForm);
  Vcl.Base.Controls.TWinControl(FForm).Designer := FDesigner;
end;

procedure TFormFileParentTests.DragTo(AControl: TControl; X, Y: Single);
begin
  var Left, Top: Single;
  AControl.FormOrigin(Left, Top);
  Mouse(WM_LBUTTONDOWN, Left + 4, Top + 4);
  Mouse(WM_MOUSEMOVE, (Left + X) / 2 + 4, (Top + Y) / 2 + 4);
  Mouse(WM_MOUSEMOVE, X + 4, Y + 4);
  Mouse(WM_LBUTTONUP, X + 4, Y + 4);
end;

{ AutoSize = false behind the caption: the label keeps the size of the file }
procedure TFormFileParentTests.Read_LabelSizeWhateverTheOrder;
begin
  var Form := autofree TLabelTestForm.CreateNew(nil);
  Form.Name := 'Form2';
  LoadFormText(Form, 'format 1'#10'form Form2: TLabelTestForm {'#10 +
    'Fixed: TLabel {'#10'Bounds = (10, 10, 300, 24)'#10'Alignment = taRightJustify'#10'Caption = "Total"'#10'AutoSize = false'#10'}'#10 +
    'Fitted: TLabel {'#10'Bounds = (10, 50, 300, 24)'#10'Caption = "Total"'#10'}'#10 +
    'AtRight: TLabel {'#10'Bounds = (10, 90, 300, 24)'#10'Alignment = taRightJustify'#10'Caption = "Total"'#10'}'#10'}'#10, 'Form2.form');
  var Fixed := Form.Fixed;
  var Fitted := Form.Fitted;
  var AtRight := Form.AtRight;
  Chk.AreEqual(300, Fixed.Width, 'the width of the file');
  Chk.AreEqual(24, Fixed.Height, 'its height');
  Chk.IsTrue(Fitted.Width < 100, 'AutoSize still fits the text');
  Chk.AreEqual(10, Fitted.Left, 'from the left');
  Chk.AreEqual(Fitted.Width, AtRight.Width, 'fitted too');
  Chk.AreEqual(310, AtRight.Left + AtRight.Width, 'at the right edge of the file');
  AtRight.Caption := 'A longer total';
  Chk.IsTrue(AtRight.Width > Fitted.Width, 'grown');
  Chk.AreEqual(310, AtRight.Left + AtRight.Width, 'the right edge stays');
  AtRight.BiDiMode := bdRightToLeft;
  var Start := AtRight.Left;
  AtRight.Caption := 'Total';
  Chk.AreEqual(Start, AtRight.Left, 'right to left: the left edge stays');
end;

procedure TFormFileParentTests.Read_IntoTheContent;
begin
  FForm.HandleNeeded;
  var Box := Part('Box') as TContentPanel;
  Chk.IsTrue(Part('Name1').Parent = Box.Content, 'in the content');
  var Left, Top, BoxLeft, BoxTop: Single;
  Part('Name1').FormOrigin(Left, Top);
  Box.FormOrigin(BoxLeft, BoxTop);
  Chk.IsTrue(Top - BoxTop >= 40, Format('under the title: %g', [Top - BoxTop]));
end;

procedure TFormFileParentTests.HeaderContent_IsWrittenOnce;
begin
  (Part('Box') as TContentPanel).HeaderContent := Part('Edit1') as TWinControl;
  Chk.IsTrue(Part('Edit1').Parent = Part('Box'), 'the panel itself');
  Chk.AreEqual(2, Length(SaveFormFile(FForm).Split(['Edit1: TEdit {'])), 'once');
end;

procedure TFormFileParentTests.Read_AnchoredToTheRight;
begin
  FForm.HandleNeeded;
  FForm.Realign;
  Chk.AreEqual(280, Round(Part('Edit1').Width), 'as the file has it');
  Part('Box').Width := 500;
  FForm.Realign;
  Chk.AreEqual(380, Round(Part('Edit1').Width), 'follows the panel');
end;

procedure TFormFileParentTests.Read_IntoTheGridOfABox;
begin
  Chk.IsTrue(Part('Cell1').Parent = (Part('Table') as TGridBox).Grid, 'in the grid');
  Chk.IsTrue(SaveFormFile(FForm).Contains('    Cell1: TEdit {'), 'written');
end;

procedure TFormFileParentTests.Saved_AsItWasRead;
begin
  var Text := SaveFormFile(FForm);
  Chk.IsTrue(Text.Contains('    Name1: TLabel {'), Text);
  Chk.IsTrue(Text.Contains('Bounds = (10, 6, '), Text);
  Chk.IsTrue(Text.Contains('Bounds = (100, 6, 280, '), Text);
  var Second := TParentTestForm.CreateNew(nil);
  try
    Second.Name := 'Form1';
    LoadFormText(Second, Text, 'Form1.form');
    Chk.AreEqual(Text, SaveFormFile(Second), 'again the same');
  finally
    Second.Free;
  end;
end;

procedure TFormFileParentTests.Designer_AddsIntoTheContent;
begin
  Design;
  var Box := Part('Box') as TContentPanel;
  var Left, Top: Single;
  Box.Content.FormOrigin(Left, Top);
  var Added := FDesigner.AddControlAt(TButton, Box, Left + 40, Top + 80);
  Chk.IsTrue(Added.Parent = Box.Content, 'in the content');
  Chk.AreEqual('40, 80', Format('%d, %d', [Round(Added.Left), Round(Added.Top)]));
  Added := FDesigner.AddControlAt(TButton, Box, Left + 40, Top - 20);
  Chk.AreEqual(0, Round(Added.Top), 'clicked on the title');
end;

procedure TFormFileParentTests.Designer_DropsIntoTheContent;
begin
  Design;
  FDesigner.SnapLines := False;
  var Box := Part('Box') as TContentPanel;
  var Left, Top: Single;
  Box.Content.FormOrigin(Left, Top);
  DragTo(Part('Button1'), Left + 80, Top + 120);
  Chk.IsTrue(Part('Button1').Parent = Box.Content, 'dropped in the content');
  var At := Part('Button1').Top;
  { moved inside it: the same parent }
  DragTo(Part('Button1'), Left + 80, Top + 160);
  Chk.IsTrue(Part('Button1').Parent = Box.Content, 'still in it');
  Chk.IsTrue(Part('Button1').Top > At, 'moved');
end;

procedure TFormFileParentTests.Designer_FindsAContainerInTheContent;
begin
  Design;
  var Left, Top: Single;
  Part('Inner').FormOrigin(Left, Top);
  DragTo(Part('Button1'), Left + 32, Top + 32);
  Chk.IsTrue(Part('Button1').Parent = Part('Inner'), 'in the panel in the content');
end;

procedure TFormFileParentTests.Designer_PastesIntoTheContent;
begin
  Design;
  FDesigner.Select(Part('Box'));
  Chk.IsTrue(FDesigner.PasteText('format 1'#10'form Clipboard: TForm {'#10'  Button2: TButton {'#10'    Bounds = (40, 80, 80, 30)'#10 +
    '  }'#10'}'#10), 'pasted');
  Chk.IsTrue(Part('Button2').Parent = (Part('Box') as TContentPanel).Content, 'in the content');
end;

initialization
  RegisterTest(TFormFileParentTests);

end.
