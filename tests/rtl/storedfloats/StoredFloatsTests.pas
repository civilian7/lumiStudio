{ A Double that is saved and read again is the same to the last bit: settings, INI, YAML, the registry, form files,
  data sets and what goes to a mapper. The values are random bit patterns and the ends of the range. }
unit StoredFloatsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.IniFiles,
  System.Settings,
  System.Yaml,
  System.CompactStore,
  Winapi.Windows,
  System.Win.Registry,
  System.Win.RegistryExt,
  Data.DB,
  Data.MemoryDataSet,
  Data.Sql.Provider,
  Data.Sql.MyBatis,
  Vcl.SettingsModel,
  Vcl.FormFile.Design,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TKept = class(TPersistent)
  private
    FFull: Double;
    FShort: Single;
    FAmount: Currency;
  published
    property Full: Double read FFull write FFull;
    property Short: Single read FShort write FShort;
    property Amount: Currency read FAmount write FAmount;
  end;

  TKeptItem = class(TCollectionItem)
  private
    FFull: Double;
    FShort: Single;
    FAmount: Currency;
  published
    property Full: Double read FFull write FFull;
    property Short: Single read FShort write FShort;
    property Amount: Currency read FAmount write FAmount;
  end;

  TKeptForm = class(TComponent)
  private
    FFull: Double;
    FShort: Single;
    FAmount: Currency;
  published
    property Full: Double read FFull write FFull;
    property Short: Single read FShort write FShort;
    property Amount: Currency read FAmount write FAmount;
  end;

  TStoredFloatsTests = class(TTestCase)
  private
    FFolder: string;
    FSeed: UInt64;
    FValues: TArray<Double>;
    FPoint: Char;
    function  Next: UInt64;
    function  PathOf(const AName: string): string;
    { bit for bit }
    procedure Same(const AExpected, AActual: Double; const AWhere: string);
    { the first ACount of the values: the ends and the known ones come first }
    function  Some(ACount: Integer): TArray<Double>;
    procedure IniKeeps;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Text_ReadsBack;
    procedure Text_IsShort;
    procedure Shown_StaysAsInDelphi;
    procedure Config_Keeps;
    procedure Config_NanAndInfinity;
    procedure Config_OldFile;
    procedure Settings_Object;
    procedure Ini_Keeps;
    procedure Ini_WithACommaForThePoint;
    procedure Ini_OldFile;
    procedure Yaml_Keeps;
    procedure Registry_Keeps;
    procedure Collection_Keeps;
    procedure FormFile_Keeps;
    procedure FormFile_NanIsNotWritten;
    procedure SettingsForm_Keeps;
    procedure DataSet_XmlAndCsv;
    procedure Mapper_HasEveryDigit;
  end;

implementation

const
  RegistryPath = 'Software\LumiTests\StoredFloats';

function BitsOf(const AValue: Double): UInt64;
begin
  Result := PUInt64(@AValue)^;
end;

function OfBits(ABits: UInt64): Double;
begin
  Result := PDouble(@ABits)^;
end;

function TStoredFloatsTests.Next: UInt64;
begin
  FSeed := FSeed xor (FSeed shl 13);
  FSeed := FSeed xor (FSeed shr 7);
  FSeed := FSeed xor (FSeed shl 17);
  Result := FSeed;
end;

procedure TStoredFloatsTests.SetUp;
begin
  FPoint := FormatSettings.DecimalSeparator;
  FFolder := TPath.Combine(ExtractFilePath(ParamStr(0)), 'floats-' + IntToStr(GetCurrentProcessId));
  ForceDirectories(FFolder);
  FSeed := 88172645463325252;
  FValues := [0.0, OfBits(UInt64(1) shl 63), 0.1 + 0.2, 1 / 3, -2 / 3, 1.5, 0.1, 100.1, -7, 1E15, 1E16, 1E22, 1E23,
    123456789012345678.0, 9007199254740991.0, 9007199254740992.0, 9007199254740994.0, 1E-4, 1E-5, 1.0000000000000002,
    0.99999999999999989, OfBits(1), OfBits($000FFFFFFFFFFFFF), OfBits($0010000000000000), OfBits($7FEFFFFFFFFFFFFF),
    -OfBits($7FEFFFFFFFFFFFFF), 46000.123456789012, 299792458.12345678];
  while Length(FValues) < 20000 do
  begin
    var Bits := Next;
    { no Nan and no infinity: they are looked at on their own }
    if (Bits and $7FF0000000000000) <> $7FF0000000000000 then
      FValues := FValues + [OfBits(Bits)];
    { and numbers of the size people have }
    FValues := FValues + [Int64(Next mod 2000000000) / 997 - 1000000];
  end;
end;

procedure TStoredFloatsTests.TearDown;
begin
  FormatSettings.DecimalSeparator := FPoint;
  TDirectory.Delete(FFolder, True);
end;

function TStoredFloatsTests.PathOf(const AName: string): string;
begin
  Result := TPath.Combine(FFolder, AName);
end;

function TStoredFloatsTests.Some(ACount: Integer): TArray<Double>;
begin
  Result := Copy(FValues, 0, ACount);
end;

procedure TStoredFloatsTests.Same(const AExpected, AActual: Double; const AWhere: string);
begin
  if BitsOf(AExpected) = BitsOf(AActual) then
    Chk.IsTrue(True)
  else
    Fail(Format('%s: %s became %s (%s, %s)', [AWhere, FloatToStoredStr(AExpected), FloatToStoredStr(AActual),
      IntToHex(BitsOf(AExpected), 16), IntToHex(BitsOf(AActual), 16)]));
end;

procedure TStoredFloatsTests.Text_ReadsBack;
begin
  for var Value in FValues do
  begin
    Same(Value, StrToFloat(FloatToStoredStr(Value, TFormatSettings.Invariant), TFormatSettings.Invariant), 'text');
    Same(Value, StrToFloat(FloatToStoredStr(Value)), 'text of the locale');
  end;
  Chk.IsTrue(StrToFloat(FloatToStoredStr(Double.NaN)).IsNan);
  Same(Double.PositiveInfinity, StrToFloat(FloatToStoredStr(Double.PositiveInfinity)), 'infinity');
  Same(Double.NegativeInfinity, StrToFloat(FloatToStoredStr(Double.NegativeInfinity)), 'infinity');
end;

procedure TStoredFloatsTests.Text_IsShort;
begin
  Chk.AreEqual('0.1', FloatToStoredStr(0.1, TFormatSettings.Invariant));
  Chk.AreEqual('1.5', FloatToStoredStr(1.5, TFormatSettings.Invariant));
  Chk.AreEqual('0', FloatToStoredStr(0, TFormatSettings.Invariant));
  Chk.AreEqual('-0', FloatToStoredStr(OfBits(UInt64(1) shl 63), TFormatSettings.Invariant));
  Chk.AreEqual('0.30000000000000004', FloatToStoredStr(Double(0.1) + Double(0.2), TFormatSettings.Invariant));
end;

{ what a person sees is not what is kept }
procedure TStoredFloatsTests.Shown_StaysAsInDelphi;
begin
  Chk.AreEqual('0.3', FloatToStr(Double(0.1) + Double(0.2), TFormatSettings.Invariant));
  Chk.AreEqual('0.333333333333333', FloatToStr(1 / 3, TFormatSettings.Invariant));
end;

procedure TStoredFloatsTests.Config_Keeps;
begin
  var Values := Some(400);
  var Config := TAppConfig.Create(PathOf('config.json'));
  try
    for var I := 0 to High(Values) do
      Config.WriteFloat('V' + IntToStr(I), Values[I]);
    for var I := 0 to High(Values) do
      Same(Values[I], Config.ReadFloat('V' + IntToStr(I), 7), 'config, before it is saved');
    Config.Save;
  finally
    Config.Free;
  end;

  Config := TAppConfig.Create(PathOf('config.json'));
  try
    Chk.AreEqual('', Config.LoadError);
    for var I := 0 to High(Values) do
      Same(Values[I], Config.ReadFloat('V' + IntToStr(I), 7), 'config');
    { read and written once more }
    Config.WriteInteger('Other', 1);
    Config.Save;
    Config.Reload;
    for var I := 0 to High(Values) do
      Same(Values[I], Config.ReadFloat('V' + IntToStr(I), 7), 'config, saved again');
  finally
    Config.Free;
  end;
end;

{ JSON has none of them: a bare Nan made the whole file unreadable }
procedure TStoredFloatsTests.Config_NanAndInfinity;
begin
  var Config := TAppConfig.Create(PathOf('nan.json'));
  try
    Config.WriteString('Name', 'kept');
    Config.WriteFloat('Nan', Double.NaN);
    Config.WriteFloat('Up', Double.PositiveInfinity);
    Config.WriteFloat('Down', Double.NegativeInfinity);
    Config.Save;
    Config.Reload;
    Chk.AreEqual('', Config.LoadError);
    Chk.AreEqual('kept', Config.ReadString('Name', ''));
    Chk.IsTrue(Config.ReadFloat('Nan', 7).IsNan);
    Same(Double.PositiveInfinity, Config.ReadFloat('Up', 7), 'up');
    Same(Double.NegativeInfinity, Config.ReadFloat('Down', 7), 'down');
  finally
    Config.Free;
  end;
end;

procedure TStoredFloatsTests.Config_OldFile;
begin
  TFile.WriteAllText(PathOf('old.json'), '{ "Third": 0.333333333333333, "Whole": 5, "Small": 1E-7, "Text": "1.5" }');
  var Config := TAppConfig.Create(PathOf('old.json'));
  try
    Same(0.333333333333333, Config.ReadFloat('Third', 7), 'third');
    Same(5, Config.ReadFloat('Whole', 7), 'whole');
    Same(1E-7, Config.ReadFloat('Small', 7), 'small');
    Same(7, Config.ReadFloat('Text', 7), 'a text is no number');
    Same(7, Config.ReadFloat('None', 7), 'none');
  finally
    Config.Free;
  end;
end;

procedure TStoredFloatsTests.Settings_Object;
begin
  var Mine := TKept.Create;
  var Theirs := TKept.Create;
  try
    for var Value in Some(1000) do
    begin
      Mine.Full := Value;
      Mine.Short := PSingle(@Value)^;
      if Mine.Short.IsNan or Mine.Short.IsInfinity then
        Mine.Short := 0.1;
      Mine.Amount := 922337203685477.5807;
      Chk.IsTrue(JsonToObject(ObjectToJson(Mine), Theirs));
      Same(Mine.Full, Theirs.Full, 'object');
      Same(Mine.Short, Theirs.Short, 'object, Single');
      Chk.IsTrue(Mine.Amount = Theirs.Amount, 'object, Currency');
    end;
  finally
    Theirs.Free;
    Mine.Free;
  end;
end;

procedure TStoredFloatsTests.IniKeeps;
begin
  var Values := Some(400);
  var Ini := TIniFile.Create(PathOf('kept.ini'));
  try
    for var I := 0 to High(Values) do
      Ini.WriteFloat('S', 'V' + IntToStr(I), Values[I]);
    Ini.WriteFloat('S', 'Nan', Double.NaN);
    Ini.WriteFloat('S', 'Down', Double.NegativeInfinity);
    Ini.UpdateFile;
  finally
    Ini.Free;
  end;

  Ini := TIniFile.Create(PathOf('kept.ini'));
  try
    for var I := 0 to High(Values) do
      Same(Values[I], Ini.ReadFloat('S', 'V' + IntToStr(I), 7), 'ini');
    Chk.IsTrue(Ini.ReadFloat('S', 'Nan', 7).IsNan);
    Same(Double.NegativeInfinity, Ini.ReadFloat('S', 'Down', 7), 'ini');
  finally
    Ini.Free;
  end;
end;

procedure TStoredFloatsTests.Ini_Keeps;
begin
  IniKeeps;
end;

{ as Delphi, an INI file is written with the decimal point of the locale }
procedure TStoredFloatsTests.Ini_WithACommaForThePoint;
begin
  FormatSettings.DecimalSeparator := ',';
  IniKeeps;
  Chk.IsTrue(Pos('0,1', TFile.ReadAllText(PathOf('kept.ini'))) > 0);
end;

procedure TStoredFloatsTests.Ini_OldFile;
begin
  FormatSettings.DecimalSeparator := '.';
  TFile.WriteAllText(PathOf('old.ini'), '[S]'#13#10'Third=0.333333333333333'#13#10'Small=1E-7'#13#10);
  var Ini := TIniFile.Create(PathOf('old.ini'));
  try
    Same(0.333333333333333, Ini.ReadFloat('S', 'Third', 7), 'third');
    Same(1E-7, Ini.ReadFloat('S', 'Small', 7), 'small');
  finally
    Ini.Free;
  end;
end;

procedure TStoredFloatsTests.Yaml_Keeps;
begin
  { a yaml file has a point whatever the locale }
  FormatSettings.DecimalSeparator := ',';
  var Values := Some(400);
  var Sections := TYaml.Create;
  var Doc := TYamlDoc.Create;
  try
    for var I := 0 to High(Values) do
    begin
      Sections.SetFloat('S', 'V' + IntToStr(I), Values[I]);
      Doc.Root.SetFloat('V' + IntToStr(I), Values[I]);
    end;
    Sections.SetFloat('S', 'Nan', Double.NaN);
    Sections.SetFloat('S', 'Up', Double.PositiveInfinity);
    Sections.SaveToFile(PathOf('sections.yaml'));
    Doc.SaveToFile(PathOf('doc.yaml'));
  finally
    Doc.Free;
    Sections.Free;
  end;

  Chk.IsTrue(Pos('0.1', TFile.ReadAllText(PathOf('doc.yaml'))) > 0);
  Sections := TYaml.Create;
  Doc := TYamlDoc.Create;
  try
    Sections.LoadFromFile(PathOf('sections.yaml'));
    Doc.LoadFromFile(PathOf('doc.yaml'));
    for var I := 0 to High(Values) do
    begin
      Same(Values[I], Sections.GetFloat('S', 'V' + IntToStr(I), 7), 'yaml');
      Same(Values[I], Doc.Root.GetFloat('V' + IntToStr(I), 7), 'yaml tree');
    end;
    Chk.IsTrue(Sections.GetFloat('S', 'Nan', 7).IsNan);
    Same(Double.PositiveInfinity, Sections.GetFloat('S', 'Up', 7), 'yaml');
    { an old file }
    Doc.LoadFromString('Third: 0.333333333333333');
    Same(0.333333333333333, Doc.Root.GetFloat('Third', 7), 'old yaml');
  finally
    Doc.Free;
    Sections.Free;
  end;
end;

procedure TStoredFloatsTests.Registry_Keeps;

  procedure RemoveKeys;
  begin
    var Rest := TRegistry.Create;
    try
      for var Name in ['\Ext', '\Ini', ''] do
        if Rest.KeyExists(RegistryPath + Name) then
          Rest.DeleteKey(RegistryPath + Name);
      Chk.IsFalse(Rest.KeyExists(RegistryPath));
    finally
      Rest.Free;
    end;
  end;

begin
  var Values := Some(200);
  var Ext := TRegistryExt.Create(KEY_ALL_ACCESS);
  var Ini := TRegIniFile.Create(RegistryPath);
  try
    try
      Chk.IsTrue(Ext.OpenWrite(RegistryPath + '\Ext'));
      { a text in the registry, as an INI file }
      Ini.PreferStringValues := True;
      for var I := 0 to High(Values) do
      begin
        var Name := 'V' + IntToStr(I);
        Ext.WriteFloat(Name, Values[I]);
        Same(Values[I], Ext.ReadFloat(Name, 7), 'registry');
        Ini.WriteFloat('Ini', Name, Values[I]);
        Same(Values[I], Ini.ReadFloat('Ini', Name, 7), 'registry as an ini');
      end;
      Ext.WriteFloat('Nan', Double.NaN);
      Chk.IsTrue(Ext.ReadFloat('Nan', 7).IsNan);
      Ext.WriteString('Old', '0.333333333333333');
      Same(0.333333333333333, Ext.ReadFloat('Old', 7), 'old value');
    finally
      Ext.Close;
      Ini.CloseKey;
    end;
  finally
    Ini.Free;
    Ext.Free;
    RemoveKeys;
  end;
end;

procedure TStoredFloatsTests.Collection_Keeps;
begin
  var Mine := TCollection.Create(TKeptItem);
  var Theirs := TCollection.Create(TKeptItem);
  try
    for var Value in Some(2000) do
    begin
      var Item := TKeptItem(Mine.Add);
      Item.Full := Value;
      Item.Short := PSingle(@Value)^;
      if Item.Short.IsNan or Item.Short.IsInfinity then
        Item.Short := 0.1;
      Item.Amount := 922337203685477.5807;
    end;
    var Lines := TCompactStore.CollectionToLines(Mine);
    TCompactStore.LinesToCollection(Lines, Theirs);
    Chk.AreEqual(Mine.Count, Theirs.Count);
    for var I := 0 to Mine.Count - 1 do
    begin
      Same(TKeptItem(Mine.Items[I]).Full, TKeptItem(Theirs.Items[I]).Full, 'collection');
      Same(TKeptItem(Mine.Items[I]).Short, TKeptItem(Theirs.Items[I]).Short, 'collection, Single');
      Chk.IsTrue(TKeptItem(Mine.Items[I]).Amount = TKeptItem(Theirs.Items[I]).Amount, 'collection, Currency');
    end;
    Mine.Clear;
    TKeptItem(Mine.Add).Short := 0.1;
    Chk.IsTrue(Pos('"0.1"', TCompactStore.CollectionToLines(Mine)[0]) > 0, 'a Single is written as it is');
  finally
    Theirs.Free;
    Mine.Free;
  end;
end;

procedure TStoredFloatsTests.FormFile_Keeps;
begin
  var Mine := TKeptForm.Create(nil);
  var Theirs := TKeptForm.Create(nil);
  try
    Mine.Name := 'Kept';
    for var Value in Some(1000) do
    begin
      { what equals a new form's value is not written }
      if Value = 0 then
        Continue;
      Mine.Full := Value;
      Mine.Short := PSingle(@Value)^;
      if Mine.Short.IsNan or Mine.Short.IsInfinity or (Mine.Short = 0) then
        Mine.Short := 0.1;
      Mine.Amount := 922337203685477.5807;
      LoadFormText(Theirs, SaveFormFile(Mine), 'kept.form');
      Same(Mine.Full, Theirs.Full, 'form file');
      Same(Mine.Short, Theirs.Short, 'form file, Single');
      Chk.IsTrue(Mine.Amount = Theirs.Amount, 'form file, Currency');
    end;
    Mine.Short := 100.1;
    Chk.IsTrue(Pos('Short = 100.1'#10, SaveFormFile(Mine).Replace(#13, '')) > 0, SaveFormFile(Mine));
  finally
    Theirs.Free;
    Mine.Free;
  end;
end;

procedure TStoredFloatsTests.FormFile_NanIsNotWritten;
begin
  var Mine := TKeptForm.Create(nil);
  try
    Mine.Name := 'Kept';
    Mine.Full := Double.NaN;
    Mine.Short := 2.5;
    var Text := SaveFormFile(Mine);
    Chk.AreEqual(0, Pos('Full', Text), Text);
    { and the file can be read }
    LoadFormText(Mine, Text, 'kept.form');
    Same(2.5, Mine.Short, 'the rest');
  finally
    Mine.Free;
  end;
end;

procedure TStoredFloatsTests.SettingsForm_Keeps;
begin
  FormatSettings.DecimalSeparator := ',';
  for var Value in FValues do
    Same(Value, StrToFloat(SettingFloatStr(Value), TFormatSettings.Invariant), 'settings form');
end;

procedure TStoredFloatsTests.DataSet_XmlAndCsv;

  function NewTable: TMemoryDataSet;
  begin
    Result := TMemoryDataSet.Create(nil);
    Result.AddField('Number', ftFloat);
    Result.Open;
  end;

begin
  FormatSettings.DecimalSeparator := ',';
  var Values := Some(1000);
  var Mine := NewTable;
  try
    for var Value in Values do
      Mine.AppendRecord([Value]);
    Mine.SaveToXML(PathOf('rows.xml'));
    Mine.SaveToCSV(PathOf('rows.csv'));
  finally
    Mine.Free;
  end;

  for var Kind in ['xml', 'csv'] do
  begin
    var Theirs := NewTable;
    try
      if Kind = 'xml' then
        Theirs.LoadFromXML(PathOf('rows.xml'))
      else
        Theirs.LoadFromCSV(PathOf('rows.csv'));
      Theirs.Open;
      Chk.AreEqual(Length(Values), Theirs.RecordCount, Kind);
      Theirs.First;
      for var Value in Values do
      begin
        Same(Value, Theirs.Fields[0].AsFloat, Kind);
        Theirs.Next;
      end;
    finally
      Theirs.Free;
    end;
  end;
end;

procedure TStoredFloatsTests.Mapper_HasEveryDigit;
begin
  { the point does not follow the locale: the text goes into a statement }
  FormatSettings.DecimalSeparator := ',';
  for var Value in FValues do
  begin
    var Param := TParamValue.FromFloat('P', Value);
    Same(Value, Param.FloatValue, 'bound');
    Same(Value, StrToFloat(Param.NumberText, TFormatSettings.Invariant), 'text');
    Same(Value, StrToFloat(Param.Value, TFormatSettings.Invariant), 'value');
  end;

  var Params := TMyBatisParams.Create;
  try
    Params.SetFloat('P', Double(0.1) + Double(0.2));
    Chk.AreEqual('0.30000000000000004', Params.AsString('P', ''));
  finally
    Params.Free;
  end;
end;

initialization
  RegisterTest(TStoredFloatsTests);
end.
