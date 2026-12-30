{ TSpinEdit: the same number for Min and Max is no limit, as in Delphi, and both are 0 at first. }
unit SpinLimitTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Data.DB,
  Data.MemoryDataSet,
  fpcunit,
  testregistry,
  TestChk,
  KeyTestCase,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Edit,
  Vcl.DataControls,
  Vcl.FormFile,
  Vcl.FormFile.Design,
  Vcl.Samples.Spin,
  Vcl.Forms;
{$ENDREGION}

type
  TSpinHost = class(TForm)
  published
    Spin: TSpinEdit;
  end;

  TDataSpinHost = class(TForm)
  published
    Spin: TDBSpinEdit;
  end;

  TSpinLimitTests = class(TKeyTestCase)
  private
    FData: TMemoryDataSet;
    FSource: TDataSource;
    FSpin: TSpinEdit;
    FOther: TEdit;
    procedure Open(AMin, AMax: Double);
    procedure Click(AX, AY: Integer);
    procedure Leave;
    { the box of a form file with these lines, in a new form }
    function  Loaded(const ALines: string): TSpinEdit;
    procedure UseData(const AValue: Variant);
  protected
    procedure TearDown; override;
  published
    procedure Default_NoLimit;
    procedure OneSide_TheOtherIsNought;
    procedure NoLimit_InCode;
    procedure NoLimit_Typed;
    procedure NoLimit_Pasted;
    procedure NoLimit_Steps;
    procedure NoLimit_Clear;
    procedure NoLimit_ThenALimit;
    { a number outside the range is not made into another one }
    procedure Limit_TypedOutsideIsKeptAndSaid;
    procedure Limit_OneSideIsSaid;
    procedure Limit_RaisedAfterIt;
    procedure Limit_WhileItIsTyped;
    procedure Limit_SetInCodeAfterIt;
    procedure Limit_UntouchedIsLeft;
    procedure Data_OutsideIsNotSaved;
    procedure FormFile_AnyOrder;
    procedure FormFile_LimitsInAnyOrder;
    procedure FormFile_WrittenAndRead;
    procedure FormFile_NoChangeIsTold;
    procedure Data_BothSides;
    procedure Data_OneSide;
    procedure Data_FormFile;
  end;

implementation

procedure TSpinLimitTests.TearDown;
begin
  inherited;
  FreeAndNil(FSource);
  FreeAndNil(FData);
end;

procedure TSpinLimitTests.Open(AMin, AMax: Double);
begin
  FreeAndNil(FSpin);
  FSpin := TSpinEdit.Create(Form);
  Place(FSpin, 0);
  FSpin.Min := AMin;
  FSpin.Max := AMax;
  if FOther = nil then
  begin
    FOther := TEdit.Create(Form);
    Place(FOther, 7);
  end;
  Form.Show;
  FSpin.SetFocus;
  Pump;
end;

procedure TSpinLimitTests.Click(AX, AY: Integer);
begin
  var At := FSpin.ClientToScreen(Point(AX, AY));
  Winapi.Windows.ScreenToClient(Form.Handle, At);
  PostMessage(Form.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(At.X, At.Y));
  PostMessage(Form.Handle, WM_LBUTTONUP, 0, MakeLParam(At.X, At.Y));
  Pump;
end;

procedure TSpinLimitTests.Leave;
begin
  FOther.SetFocus;
  Pump;
end;

function TSpinLimitTests.Loaded(const ALines: string): TSpinEdit;
begin
  FreeAndNil(Form);
  FSpin := nil;
  FOther := nil;
  Form := TSpinHost.CreateNew(nil);
  Form.Name := 'Host';
  LoadFormText(Form, 'format 1'#10'form Host: TSpinHost {'#10'  Spin: TSpinEdit {'#10 + ALines + #10'  }'#10'}'#10, 'spin.form');
  Result := TSpinHost(Form).Spin;
end;

procedure TSpinLimitTests.UseData(const AValue: Variant);
begin
  FData := TMemoryDataSet.Create(nil);
  FData.AddField('Item', ftInteger, 0);
  FData.Open;
  FData.AppendRecord([AValue]);
  FSource := TDataSource.Create(nil);
  FSource.DataSet := FData;
end;

procedure TSpinLimitTests.Default_NoLimit;
begin
  var Spin := TSpinEdit.Create(Form);
  Place(Spin, 0);
  Chk.AreEqual(0.0, Spin.Min, 0);
  Chk.AreEqual(0.0, Spin.Max, 0);
  Spin.Value := 777;
  Chk.AreEqual('777', Spin.Text);
  Spin.Value := -5;
  Chk.AreEqual('-5', Spin.Text);
end;

{ as Delphi 13, but for the last: there 50 becomes 0 }
procedure TSpinLimitTests.OneSide_TheOtherIsNought;
begin
  var Spin := TSpinEdit.Create(Form);
  Place(Spin, 0);
  Spin.Max := 200;
  Spin.Value := 500;
  Chk.AreEqual('200', Spin.Text);
  Spin.Value := -5;
  Chk.AreEqual('0', Spin.Text);

  Spin := TSpinEdit.Create(Form);
  Place(Spin, 1);
  Spin.Min := 10;
  Spin.Value := 5;
  Chk.AreEqual('10', Spin.Text);
  Spin.Value := 50;
  Chk.AreEqual('50', Spin.Text, 'no value is in 10..0');

  { a range below nought, and one written the wrong way round }
  Spin.Min := 0;
  Spin.Max := -10;
  Spin.Value := 5;
  Chk.AreEqual('-10', Spin.Text);
  Spin.Value := -50;
  Chk.AreEqual('-50', Spin.Text);
  Spin.Min := 20;
  Spin.Max := 10;
  Spin.Value := 50;
  Chk.AreEqual('50', Spin.Text);
  Spin.Max := 30;
  Chk.AreEqual('30', Spin.Text, 'a range again');

  { the value between the two }
  Spin := TSpinEdit.Create(Form);
  Place(Spin, 3);
  Spin.Min := 1;
  Spin.Value := 50;
  Spin.Max := 100;
  Chk.AreEqual('50', Spin.Text);

  { the usual two lines cut nothing on the way }
  Spin := TSpinEdit.Create(Form);
  Place(Spin, 2);
  Spin.Value := 50;
  Spin.Min := 10;
  Spin.Max := 100;
  Chk.AreEqual('50', Spin.Text);
end;

procedure TSpinLimitTests.NoLimit_InCode;
begin
  for var Bound in [0, 5, 100] do
    for var MaxFirst in [False, True] do
    begin
      var Spin := TSpinEdit.Create(Form);
      Place(Spin, 0);
      if MaxFirst then
        Spin.Max := Bound;
      Spin.Min := Bound;
      if not MaxFirst then
        Spin.Max := Bound;
      for var Number in [500, -500, 0] do
      begin
        Spin.Value := Number;
        Chk.AreEqual(Number.ToString, Spin.Text, Bound.ToString);
        Chk.AreEqual(Double(Number), Spin.Value, 0);
      end;
      Spin.Free;
    end;
end;

procedure TSpinLimitTests.NoLimit_Typed;
begin
  Open(0, 0);
  for var Text in ['256', '-7', '100000'] do
  begin
    FSpin.SetFocus;
    FSpin.SelectAll;
    Say(Text);
    Chk.AreEqual(Text, FSpin.Text);
    Chk.AreEqual(StrToFloat(Text), FSpin.Value, 0, 'while it is typed');
    Leave;
    Chk.AreEqual(Text, FSpin.Text);
    Chk.AreEqual(StrToFloat(Text), FSpin.Value, 0);
  end;
end;

procedure TSpinLimitTests.NoLimit_Pasted;
begin
  Open(0, 0);
  for var Text in ['4096', '-4096'] do
  begin
    FSpin.SetFocus;
    FSpin.SelectAll;
    FSpin.InsertText(Text);
    Leave;
    Chk.AreEqual(Text, FSpin.Text);
    Chk.AreEqual(StrToFloat(Text), FSpin.Value, 0);
  end;
end;

procedure TSpinLimitTests.NoLimit_Steps;
begin
  Open(0, 0);
  Press(VK_DOWN);
  Chk.AreEqual('-1', FSpin.Text, 'down');
  Press(VK_NEXT);
  Chk.AreEqual('-11', FSpin.Text, 'a page down');
  Click(FSpin.Width - 5, FSpin.Height - 5);
  Chk.AreEqual('-12', FSpin.Text, 'the lower button');
  FSpin.Value := 100;
  Press(VK_UP);
  Chk.AreEqual('101', FSpin.Text, 'up');
  Press(VK_PRIOR);
  Chk.AreEqual('111', FSpin.Text, 'a page up');
  Click(FSpin.Width - 5, 5);
  Chk.AreEqual('112', FSpin.Text, 'the upper button');
end;

procedure TSpinLimitTests.NoLimit_Clear;
begin
  Open(5, 5);
  FSpin.Value := 70;
  FSpin.Clear;
  Chk.AreEqual('0', FSpin.Text);
end;

procedure TSpinLimitTests.NoLimit_ThenALimit;
begin
  Open(0, 0);
  FSpin.Value := 500;
  FSpin.Max := 100;
  Chk.AreEqual('100', FSpin.Text);

  Open(0, 0);
  FSpin.Value := -500;
  FSpin.Max := 100;
  Chk.AreEqual('0', FSpin.Text, 'the other end holds again too');

  Open(0, 0);
  FSpin.Value := 500;
  FSpin.Min := -10;
  Chk.AreEqual('0', FSpin.Text, 'from -10 to 0');
end;

procedure TSpinLimitTests.Limit_TypedOutsideIsKeptAndSaid;
begin
  Open(0, 100);
  FSpin.Value := 50;
  FSpin.SelectAll;
  Say('1000');
  Leave;
  Chk.AreEqual('1000', FSpin.Text, 'what was typed is still there');
  Chk.IsTrue(FSpin.Value <= 100);
  var Reason := '';
  Chk.IsTrue(FSpin.InputUnread(Reason), 'an OK button is held back');
  Chk.IsTrue(Reason.Contains('0') and Reason.Contains('100'), Reason);

  { the arrow does not turn it into 100 either }
  FSpin.SetFocus;
  Press(VK_UP);
  Chk.AreEqual('1000', FSpin.Text, 'up');
  Leave;
  Chk.IsTrue(FSpin.InputUnread(Reason), 'only passed');
  FSpin.SetFocus;

  FSpin.SelectAll;
  Say('70');
  Leave;
  Chk.AreEqual(70.0, FSpin.Value, 0);
  Chk.IsFalse(FSpin.InputUnread(Reason), 'put right');
end;

procedure TSpinLimitTests.Limit_OneSideIsSaid;
begin
  Open(0, 0);
  FSpin.Min := 10;
  FSpin.Value := 20;
  FSpin.SelectAll;
  Say('5');
  Leave;
  var Reason := '';
  Chk.IsTrue(FSpin.InputUnread(Reason));
  Chk.IsTrue(Reason.Contains('10') and not Reason.Contains('E+'), Reason);
  Chk.AreEqual('5', FSpin.Text);
end;

procedure TSpinLimitTests.Limit_RaisedAfterIt;
begin
  Open(0, 100);
  FSpin.Value := 50;
  FSpin.SelectAll;
  Say('1000');
  Leave;
  FSpin.Max := 2000;
  Chk.AreEqual(1000.0, FSpin.Value, 0);
  Chk.AreEqual('1000', FSpin.Text);
  Chk.AreEqual('', FSpin.ErrorText);
end;

{ 5 on the way to 50 is no error yet }
procedure TSpinLimitTests.Limit_WhileItIsTyped;
begin
  Open(10, 100);
  FSpin.Value := 20;
  FSpin.SelectAll;
  Say('5');
  Chk.AreEqual('', FSpin.ErrorText);
  Chk.AreEqual(20.0, FSpin.Value, 0, 'the value before');
  Say('0');
  Chk.AreEqual(50.0, FSpin.Value, 0);
  Leave;
  Chk.AreEqual('50', FSpin.Text);
  Chk.AreEqual('', FSpin.ErrorText);
end;

procedure TSpinLimitTests.Limit_SetInCodeAfterIt;
begin
  Open(0, 100);
  FSpin.Value := 50;
  FSpin.SelectAll;
  Say('1000');
  Leave;
  FSpin.Value := FSpin.Value;
  Chk.IsTrue(FSpin.Text <> '1000', 'the box shows its value');
  FSpin.Value := 5000;
  Chk.AreEqual('100', FSpin.Text, 'code is still held to the range');
  var Reason := '';
  Chk.IsFalse(FSpin.InputUnread(Reason));
end;

procedure TSpinLimitTests.Limit_UntouchedIsLeft;
begin
  UseData(500);
  var Spin := TDBSpinEdit.Create(Form);
  Place(Spin, 0);
  Spin.Max := 100;
  Spin.DataSource := FSource;
  Spin.DataField := 'Item';
  FOther := TEdit.Create(Form);
  Place(FOther, 7);
  Form.Show;
  Spin.SetFocus;
  Pump;
  Leave;
  var Reason := '';
  Chk.IsFalse(Spin.InputUnread(Reason), Reason);
  Chk.AreEqual(500, FData.FieldByName('Item').AsInteger);
end;

procedure TSpinLimitTests.Data_OutsideIsNotSaved;
begin
  UseData(50);
  var Spin := TDBSpinEdit.Create(Form);
  Place(Spin, 0);
  Spin.Min := 0;
  Spin.Max := 100;
  Spin.DataSource := FSource;
  Spin.DataField := 'Item';
  Form.Show;
  Spin.SetFocus;
  Spin.SelectAll;
  Say('1000');
  var Refused := False;
  try
    FData.Post;
  except
    on E: EDatabaseError do
      Refused := True;
  end;
  Chk.IsTrue(Refused, 'said');
  FData.Cancel;
  Chk.AreEqual(50, FData.FieldByName('Item').AsInteger);
end;

procedure TSpinLimitTests.FormFile_AnyOrder;
const
  Orders: array[0..5] of string = ('Min = 0|Max = 0|Value = %s', 'Max = 0|Min = 0|Value = %s', 'Value = %s|Min = 0|Max = 0',
    'Value = %s|Max = 0|Min = 0', 'Min = 0|Value = %s|Max = 0', 'Max = 0|Value = %s|Min = 0');
begin
  for var Order in Orders do
    for var Number in ['500', '-500'] do
    begin
      var Spin := Loaded(Format(Order, [Number]).Replace('|', #10));
      Chk.AreEqual(Number, Spin.Text, Order);
      Chk.AreEqual(StrToFloat(Number), Spin.Value, 0, Order);
      Spin.Value := 9999;
      Chk.AreEqual('9999', Spin.Text, Order);
    end;
end;

procedure TSpinLimitTests.FormFile_LimitsInAnyOrder;
const
  Orders: array[0..5] of string = ('Min = 200|Max = 300|Value = %s', 'Max = 300|Min = 200|Value = %s',
    'Value = %s|Min = 200|Max = 300', 'Value = %s|Max = 300|Min = 200', 'Min = 200|Value = %s|Max = 300',
    'Max = 300|Value = %s|Min = 200');
begin
  for var Order in Orders do
  begin
    Chk.AreEqual('250', Loaded(Format(Order, ['250']).Replace('|', #10)).Text, Order);
    Chk.AreEqual('300', Loaded(Format(Order, ['999']).Replace('|', #10)).Text, Order);
    Chk.AreEqual('200', Loaded(Format(Order, ['1']).Replace('|', #10)).Text, Order);
  end;
  Chk.AreEqual('500', Loaded('Value = 500').Text, 'no limits given');
  Chk.AreEqual('-500', Loaded('Value = -500').Text, 'no limits given');
  Chk.AreEqual('50', Loaded('Max = 50'#10'Value = 500').Text);
  Chk.AreEqual('0', Loaded('Value = -5'#10'Max = 50').Text, 'the side that is not given is 0');
  Chk.AreEqual('0', Loaded('Min = -50'#10'Value = 500').Text);
  Chk.AreEqual('50', Loaded('Min = 10'#10'Value = 50').Text, 'saved when Max was 100 unless written');
end;

procedure TSpinLimitTests.FormFile_WrittenAndRead;
begin
  for var Bound in [0, 5, 100] do
    for var Number in [500, -500] do
    begin
      var Spin := Loaded(Format('Min = %d'#10'Max = %d'#10'Value = %d', [Bound, Bound, Number]));
      for var Time := 1 to 2 do
      begin
        var Written := SaveFormFile(Form);
        FreeAndNil(Form);
        Form := TSpinHost.CreateNew(nil);
        Form.Name := 'Host';
        LoadFormText(Form, Written, 'spin.form');
        Spin := TSpinHost(Form).Spin;
        Chk.AreEqual(Number.ToString, Spin.Text, Written);
        Chk.AreEqual(Double(Bound), Spin.Min, 0, Written);
        Chk.AreEqual(Double(Bound), Spin.Max, 0, Written);
      end;
      Spin.Value := 9999;
      Chk.AreEqual('9999', Spin.Text);
    end;
end;

procedure TSpinLimitTests.FormFile_NoChangeIsTold;
begin
  var Spin := Loaded('Value = 50');
  Chk.IsFalse(Spin.Modified);
  Chk.AreEqual('50', Spin.Text);
end;

procedure TSpinLimitTests.Data_BothSides;
begin
  UseData(500);
  var Spin := TDBSpinEdit.Create(Form);
  Place(Spin, 0);
  Spin.Min := 0;
  Spin.Max := 0;
  Spin.DataSource := FSource;
  Spin.DataField := 'Item';
  FOther := TEdit.Create(Form);
  Place(FOther, 7);
  Form.Show;
  Spin.SetFocus;
  Pump;
  Press(VK_UP);
  Leave;
  Chk.AreEqual(501, FData.FieldByName('Item').AsInteger);
  Spin.SetFocus;
  Spin.SelectAll;
  Say('-7');
  Leave;
  Chk.AreEqual(-7, FData.FieldByName('Item').AsInteger);
end;

{ a side that was set holds by itself, whatever the other one reads }
procedure TSpinLimitTests.Data_OneSide;
begin
  var Spin := TDBSpinEdit.Create(Form);
  Place(Spin, 0);
  Spin.Max := 0;
  Spin.Value := 500;
  Chk.AreEqual(0.0, Spin.Value, 0);
  Spin.Value := -500;
  Chk.AreEqual(-500.0, Spin.Value, 0);

  Spin := TDBSpinEdit.Create(Form);
  Place(Spin, 1);
  Spin.Min := 100;
  Spin.Value := 500;
  Chk.AreEqual(500.0, Spin.Value, 0);
  Spin.Value := 5;
  Chk.AreEqual(100.0, Spin.Value, 0);
end;

procedure TSpinLimitTests.Data_FormFile;

  function Read(const AText: string): TDBSpinEdit;
  begin
    FreeAndNil(Form);
    Form := TDataSpinHost.CreateNew(nil);
    Form.Name := 'Host';
    LoadFormText(Form, AText, 'spin.form');
    Result := TDataSpinHost(Form).Spin;
  end;

const
  Head = 'format 1'#10'form Host: TDataSpinHost {'#10'  Spin: TDBSpinEdit {'#10;
  Tail = #10'  }'#10'}'#10;
begin
  for var Lines in ['Min = 0'#10'Max = 0', 'Max = 0'#10'Min = 0', 'Max = 0'] do
  begin
    Read(Head + Lines + Tail);
    { the same after it was written }
    var Spin := Read(SaveFormFile(Form));
    Spin.Value := -500;
    Chk.AreEqual(-500.0, Spin.Value, 0, Lines);
    Spin.Value := 500;
    Chk.AreEqual(if Lines.Contains('Min') then 500.0 else 0.0, Spin.Value, 0, Lines);
  end;
end;

initialization
  RegisterClasses([TSpinHost, TDataSpinHost]);
  RegisterTest(TSpinLimitTests);
end.
