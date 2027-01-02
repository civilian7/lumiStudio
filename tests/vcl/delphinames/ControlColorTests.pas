/// <summary>Color of the controls that paint a background of their own: what is set is painted, and nothing else changes.</summary>
unit ControlColorTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.TypInfo,
  System.UITypes,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Base.Controls,
  Vcl.Base.Forms,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Edit,
  Vcl.Memo,
  Vcl.Buttons,
  Vcl.Panel,
  Vcl.ListBox,
  Vcl.ListView,
  Vcl.PaintBox,
  Vcl.Labels,
  Vcl.ComboBox,
  Vcl.TreeView,
  Vcl.ScrollBox,
  Vcl.CheckControls,
  Vcl.RadioGroup,
  Vcl.RangeControls,
  Vcl.PageControl,
  Vcl.GridPanel,
  Vcl.FlowPanel,
  Vcl.ContentPanel,
  Vcl.FormFile.Design,
  Vcl.StatusBar,
  Vcl.DateTimePicker,
  Vcl.DataControls,
  Vcl.DBGrids,
  Vcl.Frame,
  Vcl.Styles,
  Vcl.Style,
  Vcl.Themes;
{$ENDREGION}

type
  TCustomControlClass = class of TCustomControl;

  TControlColorTests = class(TTestCase)
  private
    FForm: TForm;
    FBefore: TColorScheme;
    FControl: TCustomControl;
    procedure NewControl(AClass: TCustomControlClass);
    function Shown: TColor;
    function ShownAt(ALeft, ATop: Integer): TColor;
    { FControl in the content of a panel in a scroll box }
    procedure InSection(AClass: TCustomControlClass; out ASection: TContentPanel);
    { letters of this color are seen in the control }
    function HasInk(AColor: TColor): Boolean;
    function InkIn(AControl: Vcl.Base.Controls.TControl; AColor: TColor): Boolean;
    procedure Scheme(AScheme: TColorScheme);
    procedure SameColor(AWanted, AShown: TColor; const AWhat: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Set_IsPainted;
    procedure Set_StaysWhenTheSchemeChanges;
    procedure Set_IsPaintedWhenDisabled;
    procedure Disabled_IsDimmed;
    procedure Default_GivesItBack;
    procedure ButtonFace_IsTheThemes;
    procedure Window_IsWhatAFieldHas;
    procedure OwnStyle_TheLaterOneHolds;
    procedure OwnStyle_ComesBack;
    procedure OwnStyle_GoesOverTheParentsFont;
    procedure OwnStyle_StaysWhereColorIsNotPainted;
    procedure OwnStyle_InAFormFile;
    procedure StateRule_StaysOverALaterColor;
    procedure Unset_ReadsAsInDelphi;
    procedure Unset_IsNotSaved;
    procedure StyleSheet_IsUnderIt;
    procedure StateRule_StaysOverIt;
    procedure Panel_HasTheSameOrder;
    procedure Panel_UnsetReadsAsItIsSeen;
    procedure Form_HasTheSameOrder;
    procedure FontColor_HasTheSameOrder;
    procedure Children_WithParentColor;
    procedure ParentColor_SetToTrueIsPainted;
    procedure HeaderFont_ColorIsTheCaptions;
    procedure StatusBar_FontColorIsDrawn;
    procedure Sheet_CheckBoxHasItsBackground;
    procedure Sheet_StatusBarHasItsBackground;
    procedure Sheet_ColorIsTheItems;
    procedure Sheet_TakesThePageControls;
    procedure Sheet_WithTheThemesColorFollows;
    { made while the theme is dark already: nothing changes later that would color it (lumiKVM, 2026-12-30) }
    procedure Sheet_MadeInTheDark;
    procedure Containers_MadeInTheDark;
    { a section tells its children the color it paints (lumiKVM, 2026-12-30) }
    procedure Section_ChildrenHaveItsColor;
    procedure Section_LabelIsReadInTheDark;
    procedure Section_TakesThePanelsColor;
  end;

implementation

type
  TControlAccess = class(TCustomControl);

const
  Classes: array[0..12] of TCustomControlClass = (TEdit, TMemo, TListBox, TListView, TScrollBox, TCheckBox, TRadioButton,
    TGroupBox, TRadioGroup, TProgressBar, TStatusBar, TDateTimePicker, TDBGrid);

procedure TControlColorTests.SetUp;
begin
  FBefore := Vcl.Base.Forms.Application.ColorScheme;
  Scheme(csLight);
  FForm := TForm.CreateNew(nil);
  FForm.SetBounds(0, 0, 400, 300);
end;

procedure TControlColorTests.TearDown;
begin
  FForm.Free;
  SetAppStyleText('', 'app.css');
  Scheme(FBefore);
end;

procedure TControlColorTests.Scheme(AScheme: TColorScheme);
begin
  Vcl.Base.Forms.Application.ColorScheme := AScheme;
end;

procedure TControlColorTests.NewControl(AClass: TCustomControlClass);
begin
  FControl.Free;
  FControl := AClass.Create(FForm);
  FControl.Parent := FForm;
  FControl.Align := alNone;
  FControl.SetBounds(20, 20, 200, 60);
end;

{ inside the control, away from its border, its caption and its items }
function TControlColorTests.Shown: TColor;
begin
  var Picture := TBitmap.Create;
  try
    Picture.PixelFormat := pf32bit;
    Picture.SetSize(FForm.Width, FForm.Height);
    FForm.HandleNeeded;
    FForm.PaintTo(Picture.Canvas, 0, 0);
    Result := Picture.Canvas.Pixels[FControl.Left + FControl.Width - 40, FControl.Top + FControl.Height div 2 + 2];
  finally
    Picture.Free;
  end;
end;

function TControlColorTests.HasInk(AColor: TColor): Boolean;
begin
  Result := InkIn(FControl, AColor);
end;

function TControlColorTests.InkIn(AControl: Vcl.Base.Controls.TControl; AColor: TColor): Boolean;
begin
  Result := False;
  var Wanted := ColorToRGB(AColor);
  var Picture := TBitmap.Create;
  try
    Picture.PixelFormat := pf32bit;
    Picture.SetSize(FForm.Width, FForm.Height);
    FForm.HandleNeeded;
    FForm.PaintTo(Picture.Canvas, 0, 0);
    var Left, Top: Single;
    AControl.FormOrigin(Left, Top);
    for var Y := Round(Top) to Round(Top) + Round(AControl.Height) - 1 do
      for var X := Round(Left) to Round(Left) + Round(AControl.Width) - 1 do
      begin
        var Pixel := ColorToRGB(Picture.Canvas.Pixels[X, Y]);
        if (Abs(GetRValue(Pixel) - GetRValue(Wanted)) < 40) and (Abs(GetGValue(Pixel) - GetGValue(Wanted)) < 40) and
          (Abs(GetBValue(Pixel) - GetBValue(Wanted)) < 40) then
          Exit(True);
      end;
  finally
    Picture.Free;
  end;
end;

procedure TControlColorTests.SameColor(AWanted, AShown: TColor; const AWhat: string);
begin
  Chk.AreEqual(IntToHex(ColorToRGB(AWanted) and $FFFFFF, 6), IntToHex(ColorToRGB(AShown) and $FFFFFF, 6),
    string(FControl.ClassName) + ' ' + AWhat);
end;

procedure TControlColorTests.Set_IsPainted;
begin
  for var ControlClass in Classes do
  begin
    NewControl(ControlClass);
    TControlAccess(FControl).Color := clYellow;
    SameColor(clYellow, Shown, 'before it is shown');
    TControlAccess(FControl).Color := clAqua;
    SameColor(clAqua, Shown, 'changed');
  end;
end;

procedure TControlColorTests.Set_StaysWhenTheSchemeChanges;
begin
  for var ControlClass in Classes do
  begin
    Scheme(csLight);
    NewControl(ControlClass);
    TControlAccess(FControl).Color := clYellow;
    Scheme(csDark);
    SameColor(clYellow, Shown, 'dark');
  end;
end;

procedure TControlColorTests.Set_IsPaintedWhenDisabled;
begin
  for var ControlClass in Classes do
  begin
    NewControl(ControlClass);
    TControlAccess(FControl).Color := clYellow;
    FControl.Enabled := False;
    SameColor(clYellow, Shown, 'disabled');
  end;
end;

procedure TControlColorTests.Disabled_IsDimmed;
begin
  for var ControlClass in TArray<TCustomControlClass>.Create(TEdit, TMemo) do
  begin
    NewControl(ControlClass);
    FControl.Height := 60;
    if FControl is TEdit then
      TEdit(FControl).Text := 'MMMMMMMMMMMM'
    else
      TMemo(FControl).Text := 'MMMMMMMMMMMM';
    Chk.IsFalse(HasInk(Theme('text.disabled')), ControlClass.ClassName + ' enabled');
    FControl.Enabled := False;
    SameColor(Theme('bg.disabled'), Shown, ControlClass.ClassName);
    Chk.IsTrue(HasInk(Theme('text.disabled')), ControlClass.ClassName + ' letters');
    FreeAndNil(FControl);
  end;
end;

procedure TControlColorTests.Default_GivesItBack;
begin
  for var ControlClass in Classes do
  begin
    NewControl(ControlClass);
    var Before := Shown;
    TControlAccess(FControl).Color := clYellow;
    TControlAccess(FControl).Color := clDefault;
    SameColor(Before, Shown, 'clDefault');
    TControlAccess(FControl).Color := clYellow;
    TControlAccess(FControl).Color := clNone;
    SameColor(Before, Shown, 'clNone');
  end;
end;

procedure TControlColorTests.ButtonFace_IsTheThemes;
begin
  for var ControlClass in Classes do
  begin
    Scheme(csLight);
    NewControl(ControlClass);
    TControlAccess(FControl).Color := clBtnFace;
    SameColor(Theme('panel.bg'), Shown, 'light');
    Scheme(csDark);
    SameColor(Theme('panel.bg'), Shown, 'dark');
  end;
end;

{ clWindow is what a Delphi form file says for a field nobody gave a color: the same as nothing }
procedure TControlColorTests.Window_IsWhatAFieldHas;
begin
  for var ControlClass in [TCustomControlClass(TEdit), TMemo, TListBox, TListView] do
    for var Enabled in [True, False] do
    begin
      Scheme(csLight);
      NewControl(ControlClass);
      FControl.Enabled := Enabled;
      var Light := Shown;
      Scheme(csDark);
      var Dark := Shown;
      TControlAccess(FControl).Color := clWindow;
      SameColor(Dark, Shown, 'dark');
      Scheme(csLight);
      SameColor(Light, Shown, 'light');
    end;
end;

procedure TControlColorTests.StyleSheet_IsUnderIt;
begin
  SetAppStyleText('Edit, Memo, ListBox, ListView, ScrollBox, CheckBox, RadioButton, GroupBox, RadioGroup, ProgressBar, ' +
    'StatusBar, StatusBar::bar { background-color: #00ff00 }', 'app.css');
  for var ControlClass in Classes do
  begin
    NewControl(ControlClass);
    var Styled := Shown;
    TControlAccess(FControl).Color := clYellow;
    SameColor(clYellow, Shown, 'the color that was set');
    TControlAccess(FControl).Color := clDefault;
    SameColor(Styled, Shown, 'taken away again');
  end;
end;

procedure TControlColorTests.StateRule_StaysOverIt;
begin
  SetAppStyleText('Edit:disabled, Memo:disabled { background-color: #00ff00 } Edit, Memo { background-color: #0000ff }',
    'app.css');
  for var ControlClass in [TCustomControlClass(TEdit), TMemo] do
  begin
    NewControl(ControlClass);
    TControlAccess(FControl).Color := clYellow;
    SameColor(clYellow, Shown, 'enabled');
    FControl.Enabled := False;
    SameColor(clLime, Shown, 'the rule for the state');
  end;
end;

procedure TControlColorTests.Panel_HasTheSameOrder;
begin
  SetAppStyleText('Panel { background-color: #00ff00 }', 'app.css');
  NewControl(TPanel);
  SameColor(clLime, Shown, 'the style sheet');
  TPanel(FControl).Color := clYellow;
  SameColor(clYellow, Shown, 'the color');
  FControl.Style := 'background-color: #0000ff';
  SameColor(clBlue, Shown, 'its own style');
end;

{ a panel is painted with the theme's page background, whatever the form's Color is, and that is what it reads as. Delphi's
  is clBtnFace: an application that wants it says so }
procedure TControlColorTests.Panel_UnsetReadsAsItIsSeen;
begin
  FForm.Color := clAqua;
  NewControl(TPanel);
  SameColor(TPanel(FControl).Color, Shown, 'on a form with a color');
  SameColor(Theme('bg'), Shown, 'the theme''s');
  TPanel(FControl).Color := clBtnFace;
  Chk.AreEqual(Integer(clBtnFace), Integer(TPanel(FControl).Color));
  SameColor(clBtnFace, Shown, 'clBtnFace');
end;

procedure TControlColorTests.Form_HasTheSameOrder;
begin
  { the form itself, where there is no control }
  NewControl(TPanel);
  FControl.Visible := False;
  SetAppStyleText('Form { background-color: #00ff00 }', 'app.css');
  FForm.Color := clYellow;
  SameColor(clYellow, Shown, 'the color');
  FForm.Style := 'background-color: #0000ff';
  SameColor(clBlue, Shown, 'its own style');
  FForm.Style := '';
  SameColor(clYellow, Shown, 'without the style');
end;

{ the text is asked for, not looked for: letters have few points of the full color }
procedure TControlColorTests.FontColor_HasTheSameOrder;
begin
  SetAppStyleText('Edit, Memo, Button, CheckBox, GroupBox { color: #00ff00 } Edit:focus { color: #ff00ff }', 'app.css');
  for var ControlClass in [TCustomControlClass(TEdit), TMemo, TButton, TCheckBox, TGroupBox] do
  begin
    NewControl(ControlClass);
    var Text: TColor;
    Chk.IsFalse(TControlAccess(FControl).ChosenTextColor(ssNormal, Text), string(ControlClass.ClassName) + ' nothing set');
    TControlAccess(FControl).Font.Color := clRed;
    Chk.IsTrue(TControlAccess(FControl).ChosenTextColor(ssNormal, Text), string(ControlClass.ClassName));
    SameColor(clRed, Text, 'over the style sheet');
    if ControlClass = TEdit then
      Chk.IsFalse(TControlAccess(FControl).ChosenTextColor(ssFocus, Text), 'the rule for the state');
    FControl.Style := 'color: #0000ff';
    Chk.IsFalse(TControlAccess(FControl).ChosenTextColor(ssNormal, Text), string(ControlClass.ClassName) + ' its own style');
  end;

  { the items of a list }
  NewControl(TListBox);
  var Item: TColor;
  TControlAccess(FControl).Font.Color := clRed;
  Chk.IsTrue(TControlAccess(FControl).ChosenTextColor(ssNormal, Item, 'item'), 'the items');
  SameColor(clRed, Item, 'the items');
  FControl.Style := 'color: #0000ff';
  Chk.IsTrue(TControlAccess(FControl).ChosenTextColor(ssNormal, Item, 'item'), 'the items with a style');
  SameColor(clBlue, Item, 'the items with a style');
end;

procedure TControlColorTests.OwnStyle_TheLaterOneHolds;
begin
  for var ControlClass in Classes do
  begin
    NewControl(ControlClass);
    FControl.Style := 'background-color: #00ff00; color: #0000ff';
    var Styled := Shown;
    TControlAccess(FControl).Color := clYellow;
    SameColor(clYellow, Shown, 'the color after the style');
    TControlAccess(FControl).Font.Color := clRed;
    var Text: TColor;
    Chk.IsTrue(TControlAccess(FControl).ChosenTextColor(ssNormal, Text) and (Text = clRed),
      string(ControlClass.ClassName) + ' the font''s color after the style');
    FControl.Style := 'background-color: #00ff00; color: #0000ff';
    SameColor(Styled, Shown, 'the style after the color');
    Chk.IsFalse(TControlAccess(FControl).ChosenTextColor(ssNormal, Text), string(ControlClass.ClassName) + ' its color too');
    TControlAccess(FControl).Color := clYellow;
    SameColor(clYellow, Shown, 'the same color again');
    TControlAccess(FControl).Font.Color := clRed;
    Chk.IsTrue(TControlAccess(FControl).ChosenTextColor(ssNormal, Text) and (Text = clRed),
      string(ControlClass.ClassName) + ' the font''s same color again');
  end;
end;

{ a required field turned yellow and back }
procedure TControlColorTests.OwnStyle_ComesBack;
begin
  for var ControlClass in Classes do
  begin
    NewControl(ControlClass);
    FControl.Style := 'background-color: #00ff00; color: #0000ff';
    var Styled := Shown;
    var Before := TControlAccess(FControl).Color;
    TControlAccess(FControl).Color := clYellow;
    TControlAccess(FControl).Color := Before;
    SameColor(Styled, Shown, 'the color it had, set again');
    TControlAccess(FControl).Color := clYellow;
    TControlAccess(FControl).Color := clDefault;
    SameColor(Styled, Shown, 'clDefault');
    TControlAccess(FControl).Color := clYellow;
    TControlAccess(FControl).ParentColor := True;
    SameColor(Styled, Shown, 'ParentColor');
    if (ControlClass = TEdit) or (ControlClass = TMemo) or (ControlClass = TListBox) or (ControlClass = TListView) then
    begin
      TControlAccess(FControl).Color := clYellow;
      TControlAccess(FControl).Color := clWindow;
      SameColor(Styled, Shown, 'clWindow');
    end;
    var Text: TColor;
    TControlAccess(FControl).Font.Color := clRed;
    TControlAccess(FControl).Font.Color := clWindowText;
    Chk.IsFalse(TControlAccess(FControl).ChosenTextColor(ssNormal, Text), string(ControlClass.ClassName) + ' clWindowText');
  end;
end;

type
  TBothForm = class(TForm)
  published
    First, Second: TEdit;
  end;

procedure TControlColorTests.OwnStyle_InAFormFile;
begin
  FForm.Free;
  var Form := TBothForm.CreateNew(nil);
  FForm := Form;
  LoadFormText(Form, 'format 1'#10 + 'form Both: TBothForm {'#10 + 'Width = 400'#10 + 'Height = 300'#10 +
    'First: TEdit {'#10 + 'Left = 20'#10 + 'Top = 20'#10 + 'Width = 200'#10 + 'Height = 60'#10 + 'Color = 65535'#10 +
    'Style = "background-color: #00ff00"'#10 + '}'#10 +
    'Second: TEdit {'#10 + 'Left = 20'#10 + 'Top = 100'#10 + 'Width = 200'#10 + 'Height = 60'#10 +
    'Style = "background-color: #00ff00"'#10 + 'Color = 65535'#10 + '}'#10 + '}', 'both.form');
  for var Edit in [Form.First, Form.Second] do
  begin
    FControl := Edit;
    SameColor(clLime, Shown, Edit.Name + ' as read');
    Edit.Color := clYellow;
    SameColor(clYellow, Shown, Edit.Name + ' set in code');
  end;
  FControl := nil;
end;

{ a button is not painted with its Color: its style's background is not lost by one }
procedure TControlColorTests.OwnStyle_StaysWhereColorIsNotPainted;
begin
  NewControl(TButton);
  FControl.Style := 'background-color: #00ff00';
  TControlAccess(FControl).Color := clYellow;
  SameColor(clLime, Shown, 'its style');
end;

{ the color a control has from its parent's font was not set for it }
procedure TControlColorTests.OwnStyle_GoesOverTheParentsFont;
begin
  NewControl(TEdit);
  TControlAccess(FControl).ParentFont := True;
  FControl.Style := 'color: #0000ff';
  FForm.Font.Color := clRed;
  SameColor(clBlue, TControlAccess(FControl).ResolvedStyle(ssNormal).Fg, 'its style');
end;

procedure TControlColorTests.StateRule_StaysOverALaterColor;
begin
  SetAppStyleText('Edit:disabled { background-color: #00ffff }', 'app.css');
  NewControl(TEdit);
  FControl.Style := 'background-color: #00ff00';
  TControlAccess(FControl).Color := clYellow;
  FControl.Enabled := False;
  SameColor(clAqua, Shown, 'the rule for the state');
end;

procedure TControlColorTests.Unset_ReadsAsInDelphi;
begin
  FForm.Color := clAqua;
  for var ControlClass in [TCustomControlClass(TCustomControl), TScrollBox, TGroupBox, TCheckBox, TRadioButton] do
  begin
    NewControl(ControlClass);
    SameColor(clAqua, TControlAccess(FControl).Color, 'its parent''s');
  end;
  for var ControlClass in [TCustomControlClass(TEdit), TMemo, TListBox, TComboBox, TListView, TTreeView] do
  begin
    NewControl(ControlClass);
    Chk.AreEqual(Integer(clWindow), Integer(TControlAccess(FControl).Color), string(ControlClass.ClassName));
  end;
  var Text := TLabel.Create(FForm);
  Text.Parent := FForm;
  Chk.AreEqual(Integer(clAqua), Integer(Text.Color), 'a label');

  { what was set reads as that }
  Text.Color := clRed;
  Chk.AreEqual(Integer(clRed), Integer(Text.Color), 'a label with one');
  for var ControlClass in [TCustomControlClass(TCustomControl), TPageControl, TPanel] do
  begin
    NewControl(ControlClass);
    TControlAccess(FControl).Color := Theme('bg');
    Chk.AreEqual(Integer(Theme('bg')), Integer(TControlAccess(FControl).Color), string(ControlClass.ClassName));
  end;
  NewControl(TPanel);
  TPanel(FControl).Color := clNone;
  Chk.AreEqual(Integer(clNone), Integer(TPanel(FControl).Color), 'clNone');

  { through what does not paint a background of its own }
  NewControl(TPanel);
  TPanel(FControl).Color := clWhite;
  var Middle := TCustomControl.Create(FForm);
  Middle.Parent := FControl;
  var Inner := TCustomControl.Create(FForm);
  Inner.Parent := Middle;
  Chk.AreEqual(Integer(clWhite), Integer(TControlAccess(Inner).Color), 'the panel''s');
  TPanel(FControl).Color := clRed;
  Chk.AreEqual(Integer(clRed), Integer(TControlAccess(Inner).Color), 'as it is now');
end;

procedure TControlColorTests.Unset_IsNotSaved;
begin
  FForm.Color := clAqua;
  var Text := TLabel.Create(FForm);
  Text.Parent := FForm;
  Text.Name := 'Text';
  for var ControlClass in [TControlClass(TEdit), TMemo, TListBox, TComboBox, TListView, TTreeView, TPanel, TPageControl, TGroupBox, TScrollBox,
    TPaintBox, TRadioGroup, TCheckBox, TRadioButton, TStatusBar, TDateTimePicker, TFrame, TDBMemo, TDBListBox, TDBCheckBox,
    TDBRadioGroup, TDBGrid] do
  begin
    if not Assigned(GetPropInfo(ControlClass, 'Color')) then
      Continue;
    var Control := ControlClass.Create(FForm);
    Control.Parent := FForm;
    Control.Name := string(ControlClass.ClassName).Substring(1) + '1';
    Chk.IsFalse(IsStoredProp(Control, 'Color'), string(ControlClass.ClassName));
    SetOrdProp(Control, 'Color', Integer(clYellow));
    Chk.IsTrue(IsStoredProp(Control, 'Color'), string(ControlClass.ClassName) + ' set');
  end;
  for var ControlClass in [TControlClass(TEdit), TMemo, TListBox, TTreeView, TGroupBox, TRadioGroup, TCheckBox, TRadioButton, TScrollBox,
    TListView, TStatusBar, TDateTimePicker, TFrame, TDBMemo, TDBListBox, TDBCheckBox, TDBRadioGroup, TDBGrid] do
    Chk.IsTrue(Assigned(GetPropInfo(ControlClass, 'Color')), string(ControlClass.ClassName) + ' has it published');
  Chk.IsFalse(IsStoredProp(Text, 'Color'), 'TLabel');
  Text.Color := clYellow;
  Chk.IsTrue(IsStoredProp(Text, 'Color'), 'TLabel set');
end;

procedure TControlColorTests.Children_WithParentColor;
begin
  for var ControlClass in [TCustomControlClass(TGroupBox), TScrollBox] do
  begin
    NewControl(ControlClass);
    var Child := TGroupBox.Create(FForm);
    Child.Parent := FControl;
    TControlAccess(TCustomControl(Child)).ParentColor := True;
    TControlAccess(FControl).Color := clYellow;
    Chk.AreEqual(Integer(clYellow), Integer(TControlAccess(TCustomControl(Child)).Color), string(FControl.ClassName));
    TControlAccess(FControl).Color := clBtnFace;
    SameColor(Theme('panel.bg'), TControlAccess(TCustomControl(Child)).Color, 'the color that is painted');
  end;
end;

procedure TControlColorTests.ParentColor_SetToTrueIsPainted;
begin
  for var ControlClass in [TCustomControlClass(TEdit), TMemo, TListBox, TListView, TTreeView] do
  begin
    FForm.Color := clAqua;
    NewControl(ControlClass);
    var Born := Shown;
    TControlAccess(FControl).ParentColor := True;
    SameColor(clAqua, Shown, 'the form''s');
    FForm.Color := clYellow;
    SameColor(clYellow, Shown, 'as it is now');
    SameColor(clYellow, TControlAccess(FControl).Color, 'and that is read');
    if Assigned(GetPropInfo(FControl, 'Color')) then
      Chk.IsFalse(IsStoredProp(FControl, 'Color'), 'nothing to save');
    TControlAccess(FControl).Color := clLime;
    SameColor(clLime, Shown, 'its own');
    TControlAccess(FControl).ParentColor := True;
    SameColor(clYellow, Shown, 'the form''s again');
    TControlAccess(FControl).Color := clWindow;
    SameColor(Born, Shown, 'clWindow');
  end;
  { under the control's own style, over the style sheet }
  SetAppStyleText('Edit { background-color: #00ff00 }', 'app.css');
  NewControl(TEdit);
  SameColor(clLime, Shown, 'the style sheet''s');
  TControlAccess(FControl).ParentColor := True;
  SameColor(clYellow, Shown, 'over the style sheet');
  FControl.Style := 'background-color: #0000ff';
  SameColor(clBlue, Shown, 'its own style');
end;

procedure TControlColorTests.HeaderFont_ColorIsTheCaptions;
begin
  NewControl(TGroupBox);
  var Box := TGroupBox(FControl);
  Box.Caption := 'HHH';
  Box.HeaderFont.Size := 20;
  Box.HeaderFont.Style := [fsBold];
  Chk.IsFalse(HasInk(clRed), 'not yet');
  Box.HeaderFont.Color := clRed;
  Chk.IsTrue(HasInk(clRed), 'its color');
  Box.Font.Color := clBlue;
  Chk.IsTrue(HasInk(clRed) and not HasInk(clBlue), 'over the box''s Font');
  Box.Style := 'color: #0000ff';
  Chk.IsTrue(HasInk(clBlue) and not HasInk(clRed), 'under its own style');
  Box.Style := '';
  Box.HeaderFont.Color := clWindowText;
  Chk.IsTrue(HasInk(clBlue) and not HasInk(clRed), 'the box''s Font');
end;

procedure TControlColorTests.StatusBar_FontColorIsDrawn;
begin
  NewControl(TStatusBar);
  var Bar := TStatusBar(FControl);
  Bar.Font.Size := 20;
  Bar.Font.Style := [fsBold];
  Bar.SimplePanel := True;
  Bar.SimpleText := 'HHH';
  Chk.IsFalse(HasInk(clRed), 'not yet');
  var Theirs := Bar.Font.Color;
  Bar.Font.Color := clRed;
  Chk.IsTrue(HasInk(clRed), 'its color');
  Scheme(csDark);
  Chk.IsTrue(HasInk(clRed), 'in the dark too');
  Scheme(csLight);
  Bar.Font.Color := clWindowText;
  Chk.IsFalse(HasInk(clRed), 'taken away');
  Chk.AreEqual(Integer(Theirs), Integer(Bar.Font.Color), 'the theme''s is read again');
  { the theme's follows the theme }
  Scheme(csDark);
  Chk.AreEqual(Integer(Theme('statusbar.fg')), Integer(Bar.Font.Color), 'dark');
  Scheme(csLight);
  Chk.AreEqual(Integer(Theme('statusbar.fg')), Integer(Bar.Font.Color), 'light');
  Bar.Style := 'color: #0000ff';
  Chk.IsTrue(HasInk(clBlue), 'its own style');
end;

procedure TControlColorTests.Sheet_CheckBoxHasItsBackground;
begin
  SetAppStyleText('CheckBox, RadioButton { background-color: #00ff00 } CheckBox:disabled { background-color: #00ffff }',
    'app.css');
  for var ControlClass in [TCustomControlClass(TCheckBox), TRadioButton] do
  begin
    NewControl(ControlClass);
    SameColor(clLime, Shown, 'the style sheet''s');
    TControlAccess(FControl).Color := clYellow;
    SameColor(clYellow, Shown, 'under Color');
  end;
  NewControl(TCheckBox);
  FControl.Enabled := False;
  SameColor(clAqua, Shown, 'the rule for the state');
end;

procedure TControlColorTests.Sheet_StatusBarHasItsBackground;
begin
  SetAppStyleText('StatusBar { background-color: #00ff00 }', 'app.css');
  NewControl(TStatusBar);
  SameColor(clLime, Shown, 'the style sheet''s');
  TControlAccess(FControl).Color := clYellow;
  SameColor(clYellow, Shown, 'under Color');
  SetAppStyleText('StatusBar { background-color: #00ff00 } StatusBar::bar { background-color: #00ffff }', 'app.css');
  NewControl(TStatusBar);
  SameColor(clAqua, Shown, 'the part''s');
end;

procedure TControlColorTests.Sheet_ColorIsTheItems;
begin
  for var ControlClass in [TCustomControlClass(TListBox), TListView, TTreeView] do
  begin
    SetAppStyleText('', 'app.css');
    NewControl(ControlClass);
    var Item: TColor;
    Chk.IsFalse(TControlAccess(FControl).ChosenTextColor(ssNormal, Item, 'item'), string(ControlClass.ClassName) + ' nothing set');
    SetAppStyleText('ListBox, ListView, TreeView { color: #00ff00 }', 'app.css');
    Chk.IsTrue(TControlAccess(FControl).ChosenTextColor(ssNormal, Item, 'item'), string(ControlClass.ClassName) + ' the sheet');
    SameColor(clLime, Item, 'the style sheet''s');
    TControlAccess(FControl).Font.Color := clRed;
    Chk.IsTrue(TControlAccess(FControl).ChosenTextColor(ssNormal, Item, 'item'), string(ControlClass.ClassName) + ' the font');
    SameColor(clRed, Item, 'under Font.Color');
    TControlAccess(FControl).Font.Color := clWindowText;
    SetAppStyleText('ListBox, ListView, TreeView { color: #00ff00 } ListBox::item, ListView::item, TreeView::item { color: #0000ff }',
      'app.css');
    Chk.IsFalse(TControlAccess(FControl).ChosenTextColor(ssNormal, Item, 'item'), string(ControlClass.ClassName) + ' the part''s');
  end;
end;

procedure TControlColorTests.Sheet_TakesThePageControls;
begin
  NewControl(TPageControl);
  FControl.Height := 200;
  var Pages := TPageControl(FControl);
  var Sheet := TPageControl(FControl).AddTab('One');
  Pages.ActivePage := Sheet;
  var Before := Shown;
  TControlAccess(FControl).Color := clYellow;
  SameColor(clYellow, Shown, 'the page control''s');
  TControlAccess(TCustomControl(Sheet)).Color := clAqua;
  SameColor(clAqua, Shown, 'the sheet''s own');
  Scheme(csDark);
  SameColor(clAqua, Shown, 'dark');
  Scheme(csLight);
  TControlAccess(TCustomControl(Sheet)).Color := clDefault;
  SameColor(clYellow, Shown, 'the page control''s again');
  TControlAccess(FControl).Color := clDefault;
  SameColor(Before, Shown, 'nobody''s');
end;

procedure TControlColorTests.Sheet_WithTheThemesColorFollows;
begin
  NewControl(TPageControl);
  FControl.Height := 200;
  var Sheet := TPageControl(FControl).AddTab('One');
  TPageControl(FControl).ActivePage := Sheet;
  Scheme(csDark);
  var Dark := Shown;
  Scheme(csLight);
  TControlAccess(TCustomControl(Sheet)).Color := Theme('bg');
  Scheme(csDark);
  SameColor(Dark, Shown, 'dark');
end;

procedure TControlColorTests.Sheet_MadeInTheDark;
begin
  Scheme(csDark);
  NewControl(TPageControl);
  FControl.Height := 200;
  { as a form file does }
  var Sheet := TPageTabSheet.Create(FForm);
  Sheet.PageControl := TPageControl(FControl);
  Sheet.TabVisible := False;
  TPageControl(FControl).ActivePage := Sheet;
  SameColor(Theme('bg'), Shown, 'the theme''s');
  TControlAccess(TCustomControl(Sheet)).Color := clRed;
  SameColor(clRed, Shown, 'the one set');
end;

procedure TControlColorTests.Containers_MadeInTheDark;
begin
  Scheme(csDark);
  for var I := 0 to 1 do
  begin
    NewControl(if I = 0 then TCustomControlClass(TGridPanel) else TCustomControlClass(TFlowPanel));
    SameColor(Theme('panel.bg'), Shown, FControl.ClassName);
    TControlAccess(FControl).Color := clRed;
    SameColor(clRed, Shown, FControl.ClassName + ' set');
  end;
end;

procedure TControlColorTests.InSection(AClass: TCustomControlClass; out ASection: TContentPanel);
begin
  FreeAndNil(FControl);
  var Box := TScrollBox.Create(FForm);
  Box.Parent := FForm;
  Box.SetBounds(0, 0, 400, 260);
  ASection := TContentPanel.Create(FForm);
  ASection.Parent := Box;
  ASection.SetBounds(0, 0, 380, 200);
  ASection.HeaderHeight := 40;
  ASection.Title.Transparent := True;
  FControl := AClass.Create(FForm);
  FControl.Parent := ASection.Content;
  FControl.SetBounds(20, 20, 200, 60);
end;

{ the pixel of the form at a place in the control }
function TControlColorTests.ShownAt(ALeft, ATop: Integer): TColor;
begin
  FForm.HandleNeeded;
  FForm.Realign;
  var Left, Top: Single;
  FControl.FormOrigin(Left, Top);
  var Picture := TBitmap.Create;
  try
    Picture.PixelFormat := pf32bit;
    Picture.SetSize(FForm.Width, FForm.Height);
    FForm.PaintTo(Picture.Canvas, 0, 0);
    Result := Picture.Canvas.Pixels[Round(Left) + ALeft, Round(Top) + ATop];
  finally
    Picture.Free;
  end;
end;

procedure TControlColorTests.Section_ChildrenHaveItsColor;
begin
  for var Dark in [False, True] do
    for var Kind in [TCustomControlClass(TCheckBox), TCustomControlClass(TRadioButton)] do
    begin
      Scheme(if Dark then csDark else csLight);
      var Section: TContentPanel;
      InSection(Kind, Section);
      SameColor(ShownAt(-5, -5), ShownAt(190, 5), Kind.ClassName);
      Section.Content.BgColor := Theme('bg');
      SameColor(Theme('bg'), ShownAt(-5, -5), 'the content');
      SameColor(Theme('bg'), ShownAt(190, 5), Kind.ClassName + ' on BgColor');
      Section.Content.BgColor := clRed;
      SameColor(clRed, ShownAt(190, 5), Kind.ClassName + ' on red');
      SameColor(clRed, Section.Content.ColorForChildren, 'said');
      Section.Parent.Free;
      FControl := nil;
    end;
end;

procedure TControlColorTests.Section_LabelIsReadInTheDark;
begin
  Scheme(csDark);
  var Section: TContentPanel;
  InSection(TCheckBox, Section);
  var Caption := TLabel.Create(FForm);
  Caption.Parent := Section.Content;
  Caption.SetBounds(20, 100, 200, 30);
  Section.Content.BgColor := Theme('bg');
  Caption.Caption := 'WWWWWWWW';
  { its letters: far lighter than what they are on }
  SameColor(Theme('bg'), ShownAt(-5, -5), 'the content');
  Chk.IsTrue(InkIn(Caption, clWhite), 'read');
end;

procedure TControlColorTests.Section_TakesThePanelsColor;
begin
  var Section: TContentPanel;
  InSection(TCheckBox, Section);
  Section.Color := clYellow;
  SameColor(clYellow, ShownAt(-5, -5), 'the content');
  SameColor(clYellow, ShownAt(190, 5), 'the check box');
  TControlAccess(TCustomControl(Section.Content)).Color := clLime;
  SameColor(clLime, ShownAt(-5, -5), 'its own');
  SameColor(clLime, ShownAt(190, 5), 'the check box');
end;

initialization
  RegisterTest(TControlColorTests);

end.
