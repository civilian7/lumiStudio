{ What a masked field gives as its Text, apart from what it shows: typed, deleted, read from a form file, saved to a
  field. }
unit MaskEditTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  Data.DB,
  Data.MemoryDataSet,
  fpcunit,
  testregistry,
  TestChk,
  OwnDesktop,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Mask,
  Vcl.DataControls;
{$ENDREGION}

type
  TMaskEditTests = class(TTestCase)
  private
    FHost: TForm;
    FEdit: TMaskEdit;
    procedure Show(AEdit: TMaskEdit; const AMask: string);
    procedure Say(const AText: string);
    procedure Press(AKey: Word);
  protected
    procedure SetUp; override;
    procedure RunBare; override;
    procedure TearDown; override;
  published
    procedure Text_IsTheValue;
    procedure Text_IntoTheMask;
    procedure Form_KeepsTheText;
    procedure Mask_ChangedKeepsTheValue;
    procedure Required_EmptyIsNotFilled;
    procedure Typed_AndDeleted;
    procedure Undo_BringsTheSelectedTextBack;
    procedure Deleted_FromTheMenu;
    procedure Cleared_TypesAgain;
    procedure Field_SavesNoUnderlines;
  end;

implementation

procedure TMaskEditTests.RunBare;
const
  INPUT_TESTS = 'Typed_AndDeleted,Undo_BringsTheSelectedTextBack,Deleted_FromTheMenu,Cleared_TypesAgain,Field_SavesNoUnderlines';
begin
  if not RanOnOwnDesktop(Self, INPUT_TESTS) then
    inherited RunBare;
end;

procedure TMaskEditTests.SetUp;
begin
  Application.Unattended := True;
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(0, 0, 400, 200);
  Show(TMaskEdit.Create(FHost), '000-0000;1;_');
end;

procedure TMaskEditTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TMaskEditTests.Show(AEdit: TMaskEdit; const AMask: string);
begin
  FEdit := AEdit;
  FEdit.Parent := FHost;
  FEdit.SetBounds(0, 0, 220, 30);
  FEdit.EditMask := AMask;
  FHost.Show;
  FEdit.SetFocus;
  Application.ProcessMessages;
end;

procedure TMaskEditTests.Say(const AText: string);
begin
  for var Letter in AText do
    SendMessage(FEdit.Handle, WM_CHAR, Ord(Letter), 1);
end;

procedure TMaskEditTests.Press(AKey: Word);
begin
  SendMessage(FEdit.Handle, WM_KEYDOWN, AKey, 1);
end;

procedure TMaskEditTests.Text_IsTheValue;
begin
  Chk.AreEqual('', FEdit.Text, 'nothing typed');
  FEdit.InsertText('12');
  Chk.AreEqual('12 -    ', FEdit.Text);
  Chk.AreEqual('12', FEdit.EditText);
  FEdit.EditMask := '000-0000;0;_';
  Chk.AreEqual('12', FEdit.Text, 'the literals not kept');
end;

procedure TMaskEditTests.Text_IntoTheMask;
begin
  for var Value in TArray<string>(['1234567', '123-4567']) do
  begin
    FEdit.Text := '';
    FEdit.Text := Value;
    Chk.AreEqual('123-4567', FEdit.Text, Value);
    Chk.AreEqual('1234567', FEdit.EditText, Value);
  end;
  FEdit.Text := '___-____';
  Chk.AreEqual('', FEdit.Text);
end;

procedure TMaskEditTests.Form_KeepsTheText;
begin
  FEdit.Text := '123-4567';
  var Stream := autofree TMemoryStream.Create;
  Stream.WriteComponent(FEdit);
  Stream.Position := 0;
  var Read := autofree TMaskEdit.Create(nil);
  Stream.ReadComponent(Read);
  Chk.AreEqual('123-4567', Read.Text);
end;

procedure TMaskEditTests.Mask_ChangedKeepsTheValue;
begin
  FEdit.EditMask := '';
  FEdit.Text := '1234567';
  FEdit.EditMask := '000-0000;1;_';
  Chk.AreEqual('123-4567', FEdit.Text, 'the text first, the mask after');
  FEdit.EditMask := '';
  Chk.AreEqual('123-4567', FEdit.Text);
end;

procedure TMaskEditTests.Required_EmptyIsNotFilled;
begin
  FEdit.Required := True;
  var Why := '';
  Chk.IsFalse(FEdit.ValidateInput(Why), 'empty');
  FEdit.Text := '1234567';
  Chk.IsTrue(FEdit.ValidateInput(Why), Why);
end;

procedure TMaskEditTests.Typed_AndDeleted;
begin
  Say('1234567');
  Chk.AreEqual('123-4567', FEdit.Text);
  Say(#8#8);
  Chk.AreEqual('123-45  ', FEdit.Text);
  Press(VK_HOME);
  Press(VK_DELETE);
  Chk.AreEqual(' 23-45  ', FEdit.Text);
  Say('9');
  Chk.AreEqual('923-45  ', FEdit.Text);
  FEdit.Undo;
  Chk.AreEqual(' 23-45  ', FEdit.Text);
end;

{ the step was joined with the letter typed before it }
procedure TMaskEditTests.Undo_BringsTheSelectedTextBack;
begin
  for var Replaced in TArray<string>([#8, '9']) do
  begin
    FEdit.Text := '';
    Say('1234567');
    FEdit.SelectAll;
    Say(Replaced);
    Chk.AreEqual(if Replaced = '9' then '9  -    ' else '', FEdit.Text);
    FEdit.Undo;
    Chk.AreEqual('123-4567', FEdit.Text, 'undone');
  end;
end;

procedure TMaskEditTests.Deleted_FromTheMenu;
begin
  Say('1234567');
  FEdit.SelStart := 1;
  FEdit.SelLength := 4;
  FEdit.ClearSelection;
  Chk.AreEqual('1  - 567', FEdit.Text, 'the rest stays where it was');
  Say('8');
  Chk.AreEqual('18 - 567', FEdit.Text);
end;

procedure TMaskEditTests.Cleared_TypesAgain;
begin
  Say('1234567');
  FEdit.Clear;
  Chk.AreEqual('', FEdit.Text);
  Say('98');
  Chk.AreEqual('98 -    ', FEdit.Text);
  FEdit.Text := '';
  Say('7');
  Chk.AreEqual('7  -    ', FEdit.Text, 'emptied by the program while in it');
end;

procedure TMaskEditTests.Field_SavesNoUnderlines;
begin
  var Table := TMemoryDataSet.Create(FHost);
  Table.AddField('Phone', ftString, 20);
  Table.Open;
  Table.AppendRecord(['123-4567']);
  var Source := TDataSource.Create(FHost);
  Source.DataSet := Table;
  var Bound := TDBMaskEdit.Create(FHost);
  Show(Bound, '999-9999;1;_');
  Bound.DataSource := Source;
  Bound.DataField := 'Phone';
  Application.ProcessMessages;
  Chk.IsTrue(Table.State = dsBrowse, 'showing it changes nothing');

  Bound.SelStart := 8;
  Say(#8);
  Table.Post;
  Chk.AreEqual('123-456 ', Table.FieldByName('Phone').AsString);
  Bound.SelectAll;
  Say(#8);
  Table.Post;
  Chk.AreEqual('', Table.FieldByName('Phone').AsString, 'emptied');
end;

initialization
  RegisterTest(TMaskEditTests);

end.
