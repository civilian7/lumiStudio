{ The name of a form made more than once: SheetForm, SheetForm_1, SheetForm_2 as Delphi's loader gives them. }
unit FormNameTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.FormFile,
  Vcl.Forms;
{$ENDREGION}

type
  TSheetForm = class(TForm)
  published
    CustomerEdit: TEdit;
  end;

  TMoreSheetForm = class(TSheetForm)
  end;

  TFormNameTests = class(TTestCase)
  private
    FOwner: TComponent;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure SameOwner_GetsANumber;
    procedure FreedName_IsUsedAgain;
    procedure Children_KeepTheirNames;
    procedure MdiChildren_OfOneClass;
    procedure Derived_IsNamedByItsOwnFile;
    procedure NoOwner_KeepsTheName;
  end;

implementation

const
  SheetText = 'format 1' + sLineBreak + 'form SheetForm: TSheetForm {' + sLineBreak +
    '  CustomerEdit: TEdit {' + sLineBreak + '    Text = "x"' + sLineBreak + '  }' + sLineBreak + '}';
  MoreSheetText = 'format 1' + sLineBreak + 'form MoreSheetForm: TMoreSheetForm extends TSheetForm {' + sLineBreak +
    '  Caption = "more"' + sLineBreak + '}';

procedure TFormNameTests.SetUp;
begin
  FOwner := TComponent.Create(nil);
end;

procedure TFormNameTests.TearDown;
begin
  FreeAndNil(FOwner);
end;

procedure TFormNameTests.SameOwner_GetsANumber;
begin
  Chk.AreEqual('SheetForm', TSheetForm.Create(FOwner).Name, 'the first');
  Chk.AreEqual('SheetForm_1', TSheetForm.Create(FOwner).Name, 'the second');
  Chk.AreEqual('SheetForm_2', TSheetForm.Create(FOwner).Name, 'the third');
end;

procedure TFormNameTests.FreedName_IsUsedAgain;
begin
  var First := TSheetForm.Create(FOwner);
  TSheetForm.Create(FOwner);
  First.Free;
  Chk.AreEqual('SheetForm', TSheetForm.Create(FOwner).Name, 'the closed one''s name');
end;

procedure TFormNameTests.Children_KeepTheirNames;
begin
  TSheetForm.Create(FOwner);
  var Second := TSheetForm.Create(FOwner);
  Chk.AreEqual('CustomerEdit', Second.CustomerEdit.Name, 'a control of the second');
  Chk.IsTrue(Second.CustomerEdit.Owner = Second, 'its own, not the first one''s');
  Chk.AreEqual('x', Second.CustomerEdit.Text, 'the file was read');
end;

procedure TFormNameTests.MdiChildren_OfOneClass;
begin
  var Main := TForm.CreateNew(nil);
  try
    Main.FormStyle := fsMDIForm;
    var First := TSheetForm.Create(Main);
    var Second := TSheetForm.Create(Main);
    Chk.AreEqual('SheetForm', First.Name, 'the first');
    Chk.AreEqual('SheetForm_1', Second.Name, 'the second');
  finally
    Main.Free;
  end;
end;

procedure TFormNameTests.Derived_IsNamedByItsOwnFile;
begin
  TSheetForm.Create(FOwner);
  Chk.AreEqual('MoreSheetForm', TMoreSheetForm.Create(FOwner).Name, 'not the base form''s name');
  Chk.AreEqual('MoreSheetForm_1', TMoreSheetForm.Create(FOwner).Name, 'the second');
end;

procedure TFormNameTests.NoOwner_KeepsTheName;
begin
  var First := TSheetForm.Create(nil);
  var Second := TSheetForm.Create(nil);
  try
    Chk.AreEqual('SheetForm', First.Name, 'the first');
    Chk.AreEqual('SheetForm', Second.Name, 'nobody owns them: no name is taken');
  finally
    Second.Free;
    First.Free;
  end;
end;

initialization
  RegisterFormText(TSheetForm, SheetText, 'sheet.form');
  RegisterFormText(TMoreSheetForm, MoreSheetText, 'moresheet.form');
  RegisterTest(TFormNameTests);

end.
