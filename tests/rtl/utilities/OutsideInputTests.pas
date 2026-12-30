/// <summary>
///   The utility units that read what comes from outside - a command line, CSV, XML, base64, GeoJSON, JSON, an e-mail
///   address, a server's file list - with input that is broken, hostile or merely large.
/// </summary>
unit OutsideInputTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Diagnostics,
  System.Math,
  fpcunit,
  testregistry,
  TestChk,
{$IFDEF MSWINDOWS}
  Winapi.Windows,
{$ELSE}
  PosixNames,
{$ENDIF}
  System.Base64,
  System.CommandLine,
  System.CrashReport,
  System.Csv,
  System.EmailAddress,
  System.GeoJson,
  System.Json,
  System.JsonHelpers,
  System.JsonMapper,
  System.Manifest,
  System.Process,
  System.Utils,
  System.Xml.Dom;
{$ENDREGION}

type
  TMapNode = class
  public
    Name: string;
    Child: TMapNode;
    destructor Destroy; override;
  end;

  TNumberOptions = class(TPersistent)
  private
    FRatio: Double;
    FAmount: Currency;
  published
    [Option('r', 'ratio', 'A ratio')]
    property Ratio: Double read FRatio write FRatio;
    [Option('a', 'amount', 'An amount')]
    property Amount: Currency read FAmount write FAmount;
  end;

  TOutsideInputTests = class(TTestCase)
  private
    FFolder: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure FindInPath_NotInTheCurrentFolder;
    procedure FindInPath_WindowsAndPath;
    procedure CrashReport_CommandLineWithoutValues;
    procedure CommandLine_NumbersAreTheSameOnEveryPc;
    procedure Csv_OpenQuoteBeforeManyLines;
    procedure Csv_QuotedLinesReadAsBefore;
    procedure Xml_DeepNodeRemoved;
    procedure Xml_PathIndexBeyondInteger;
    procedure Xml_LongNumber;
    procedure Base64_PaddingInTheMiddle;
    procedure GeoJson_PartsOfAnotherKind;
    procedure Mapper_NullObject;
    procedure Mapper_TooDeep;
    procedure Json_FloatBeyondInteger;
    procedure Email_SpecialCharacters;
    procedure Manifest_OutsideTheRoot;
    procedure FormatEx_ArgumentWithAPlaceholder;
    procedure SqlToHtml_Escapes;
    procedure FileType_TextThatBeginsLikeAPicture;
    procedure FileType_Kinds;
  end;

implementation

{$IFNDEF MSWINDOWS}
uses
  BaseUnix;
{$ENDIF}

destructor TMapNode.Destroy;
begin
  Child.Free;
  inherited;
end;

procedure TOutsideInputTests.SetUp;
begin
  { beside the test program, in the build output }
  FFolder := TPath.Combine(ExtractFilePath(ParamStr(0)), 'outside-input');
  if TDirectory.Exists(FFolder) then
    TDirectory.Delete(FFolder, True);
  TDirectory.CreateDirectory(FFolder);
end;

procedure TOutsideInputTests.TearDown;
begin
  if TDirectory.Exists(FFolder) then
    TDirectory.Delete(FFolder, True);
end;

{ SearchPathW looks in the current folder too: an opened folder's git.exe was run instead of the installed one }
{$IFDEF MSWINDOWS}
procedure TOutsideInputTests.FindInPath_NotInTheCurrentFolder;
begin
  TFile.WriteAllText(TPath.Combine(FFolder, 'lumi-planted.exe'), 'x');
  var Before := GetCurrentDir;
  SetCurrentDir(FFolder);
  try
    Chk.AreEqual('', FindInPath('lumi-planted'));
    Chk.AreEqual('', FindInPath('lumi-planted.exe'));
    Chk.AreEqual(TPath.Combine(FFolder, 'lumi-planted.exe'), FindInPath('.\lumi-planted.exe'), 'a path is taken as it is');
  finally
    SetCurrentDir(Before);
  end;
end;

procedure TOutsideInputTests.FindInPath_WindowsAndPath;
begin
  Chk.AreEqual('cmd.exe', ExtractFileName(FindInPath('cmd')).ToLower);
  Chk.AreEqual('', FindInPath('no-such-program-of-lumi'));

  TFile.WriteAllText(TPath.Combine(FFolder, 'lumi-on-path.exe'), 'x');
  var Before := GetEnvironmentVariable('PATH');
  SetEnvironmentVariable('PATH', PChar(Before + ';"' + FFolder + '"'));
  try
    Chk.AreEqual(TPath.Combine(FFolder, 'lumi-on-path.exe'), FindInPath('lumi-on-path'));
  finally
    SetEnvironmentVariable('PATH', PChar(Before));
  end;
end;
{$ELSE}
{ a file is a program by its mode here, and its name is the whole of it }
procedure TOutsideInputTests.FindInPath_NotInTheCurrentFolder;
begin
  var Planted := TPath.Combine(FFolder, 'lumi-planted');
  TFile.WriteAllText(Planted, 'x');
  var Before := GetCurrentDir;
  SetCurrentDir(FFolder);
  try
    Chk.AreEqual('', FindInPath('./lumi-planted'), 'not a program');
    fpChmod(PAnsiChar(UTF8Encode(Planted)), &755);
    Chk.AreEqual('', FindInPath('lumi-planted'));
    Chk.AreEqual(Planted, FindInPath('./lumi-planted'), 'a path is taken as it is');
  finally
    SetCurrentDir(Before);
  end;
end;

procedure TOutsideInputTests.FindInPath_WindowsAndPath;
begin
  Chk.AreEqual('sh', ExtractFileName(FindInPath('sh')));
  Chk.AreEqual('', FindInPath('no-such-program-of-lumi'));

  var OnPath := TPath.Combine(FFolder, 'lumi-on-path');
  TFile.WriteAllText(OnPath, 'x');
  fpChmod(PAnsiChar(UTF8Encode(OnPath)), &755);
  var Before := GetEnvironmentVariable('PATH');
  SetEnvironmentVariable('PATH', PChar(Before + ':' + FFolder));
  try
    Chk.AreEqual(OnPath, FindInPath('lumi-on-path'));
  finally
    SetEnvironmentVariable('PATH', PChar(Before));
  end;
end;
{$ENDIF}

{ a crash report is sent: the values of the command line (passwords, paths) are not in it }
procedure TOutsideInputTests.CrashReport_CommandLineWithoutValues;
begin
  Chk.AreEqual('"C:\My App\app.exe" --password=*** --verbose <arg>',
    CrashRedactCommandLine('"C:\My App\app.exe" --password="a b" --verbose  "C:\secret file.txt"'));
  Chk.AreEqual('', CrashRedactCommandLine(''));
end;

{ "1,234" was read as 1.234 }
procedure TOutsideInputTests.CommandLine_NumbersAreTheSameOnEveryPc;
begin
  var Saved := FormatSettings;
  try
    for var IsPoint in [True, False] do
    begin
      FormatSettings.DecimalSeparator := if IsPoint then '.' else ',';
      FormatSettings.ThousandSeparator := if IsPoint then ',' else '.';
      var Options := autofree TNumberOptions.Create;
      var Errors := autofree TStringList.Create;
      Chk.IsTrue(ParseOptions(Options, ['--ratio=1.5', '--amount', '-1234.25'], Errors) = poOk, Errors.Text);
      Chk.IsTrue((Options.Ratio = 1.5) and (Options.Amount = -1234.25), 'the two values');
      for var Text in ['1,234', '1,5', '1.234,5', '1,234.5', '12-5', ''] do
      begin
        Errors.Clear;
        Options.Ratio := 0;
        Chk.IsTrue(ParseOptions(Options, ['--ratio=' + Text], Errors) = poErrors, Text);
        Chk.IsTrue(Options.Ratio = 0, Text + ' leaves the value');
        Chk.IsTrue(Errors.Text.Contains('a number'), Errors.Text);
      end;
    end;
  finally
    FormatSettings := Saved;
  end;
end;

{ the whole record was parsed again for every line after an open quote }
procedure TOutsideInputTests.Csv_OpenQuoteBeforeManyLines;
const
  Lines = 30000;
begin
  var Text := TStringBuilder.Create;
  try
    Text.Append('a,"never closed');
    for var I := 1 to Lines do
      Text.Append(#10'some words');

    var Watch := TStopwatch.StartNew;
    var Reader := TCsvReader.FromString(Text.ToString, TCsvOptions.Default);
    try
      Chk.IsTrue(Reader.Next);
      Chk.AreEqual(2, Integer(Length(Reader.Current)));
      Chk.AreEqual(12 + Lines * 11, Length(Reader.Current[1]));
      Chk.IsFalse(Reader.Next);
    finally
      Reader.Free;
    end;

    Chk.IsTrue(Watch.ElapsedMilliseconds < 1500, Format('took %d ms', [Watch.ElapsedMilliseconds]));
  finally
    Text.Free;
  end;
end;

procedure TOutsideInputTests.Csv_QuotedLinesReadAsBefore;
begin
  var Reader := TCsvReader.FromString('a,"x""y'#13#10'",b'#13#10#13#10'c"d,"",'#13#10'"e" f,"g', TCsvOptions.Default);
  try
    var All := '';
    while Reader.Next do
      All := All + '[' + string.Join('|', Reader.Current).Replace(#10, '/') + ']';
    Chk.AreEqual('[a|x"y/|b][][c"d||][e f|g]', All);
  finally
    Reader.Free;
  end;
end;

{ removing a node went down its children by recursion }
procedure TOutsideInputTests.Xml_DeepNodeRemoved;
const
  Levels = 300000;
begin
  var Doc := TXmlDomDocument.Create;
  try
    Chk.IsTrue(Doc.Parse('<a><keep/></a>'));
    var Top := Doc.DocumentElement.InsertChild(dkElement, nil);
    var Node := Top;
    for var I := 1 to Levels do
    begin
      Node.InsertChild(dkElement, nil);
      Node := Node.InsertChild(dkElement, nil);
    end;

    Chk.IsTrue(Doc.DocumentElement.RemoveChild(Top));
    Chk.AreEqual(1, Doc.DocumentElement.ChildCount);
    Chk.IsTrue(Doc.DocumentElement.InsertChild(dkElement, nil).SetName('b'), 'the released nodes are used again');
    Chk.AreEqual(2, Doc.DocumentElement.ChildCount);
  finally
    Doc.Free;
  end;
end;

procedure TOutsideInputTests.Xml_PathIndexBeyondInteger;
begin
  var Doc := TXmlDomDocument.Create;
  try
    Chk.IsTrue(Doc.Parse('<a><b/><b/></a>'));
    Chk.IsTrue(XmlXPathSelect(Doc.Root, '/a/b[2]').Valid);
    Chk.IsFalse(XmlXPathSelect(Doc.Root, '/a/b[99999999999]').Valid);
  finally
    Doc.Free;
  end;
end;

{ every digit went into the big integer: a value of some hundred thousand digits took seconds }
procedure TOutsideInputTests.Xml_LongNumber;
begin
  var Watch := TStopwatch.StartNew;
  Chk.AreEqual(1.0 / 3.0, XmlParseDouble('0.' + StringOfChar('3', 200000)), 0);
  { half way between 1 and the next Double: one digit far behind decides }
  var Half := '1.00000000000000011102230246251565404236316680908203125';
  Chk.IsTrue(XmlParseDouble(Half) = 1.0, 'a tie goes to the even one');
  Chk.IsTrue(XmlParseDouble(Half + StringOfChar('0', 5000) + '1') > 1.0, 'and a little more goes up');
  Chk.IsTrue(Watch.ElapsedMilliseconds < 1000, Format('took %d ms', [Watch.ElapsedMilliseconds]));
end;

{ the '=' at the end of a worker's part was read as that part's end: a hole of zero bytes, no error }
procedure TOutsideInputTests.Base64_PaddingInTheMiddle;
begin
  var Data: TBytes;
  SetLength(Data, 6 * 1024 * 1024);
  for var I := 0 to High(Data) do
    Data[I] := Byte(I * 7);
  var Text := TBase64.EncodeToBytes(Data);
  var Back := TBase64.DecodeMT(Text, 4);
  Chk.IsTrue((Length(Back) = Length(Data)) and CompareMem(@Back[0], @Data[0], Length(Data)));

  { a '=' at the end of every worker's part }
  for var I := 1 to 3 do
    Text[I * (Length(Text) div 4) - 1] := Ord('=');
  Chk.WillRaise(
    procedure
    begin
      TBase64.DecodeMT(Text, 4);
    end, EBase64Error);

  Text := TBase64.EncodeToBytes(Data);
  Text[Length(Text) div 2 + 5] := Ord('!');
  Chk.WillRaise(
    procedure
    begin
      TBase64.DecodeMT(Text, 4);
    end, EBase64Error, 'the error of a worker is the same class');
end;

procedure TOutsideInputTests.GeoJson_PartsOfAnotherKind;
begin
  var Geo := TGeoJson.Create('{"type":"FeatureCollection","features":[7,' +
    '{"type":"Feature","properties":{"name":"A","tags":["x"],"more":{"y":1}},"geometry":{"type":"Polygon",' +
    '"coordinates":[[[0,0],"no",[1,"no"],[1,0],[1,1],[0,0]],"no"]}}]}');
  try
    Chk.AreEqual(1, Geo.Count);
    Chk.AreEqual('A', Geo.Features[0].Prop('name'));
    Chk.AreEqual('', Geo.Features[0].Prop('tags'));
    Chk.AreEqual(1, Integer(Length(Geo.Features[0].Rings)));
    Chk.AreEqual(1.0, Geo.MaxLon, 0);
  finally
    Geo.Free;
  end;
end;

procedure TOutsideInputTests.Mapper_NullObject;
begin
  var Node := TJsonMapper.FromJson<TMapNode>('{"Name":"top","Child":null}');
  try
    Chk.AreEqual('top', Node.Name);
    Chk.IsNull(Node.Child);
  finally
    Node.Free;
  end;
end;

procedure TOutsideInputTests.Mapper_TooDeep;
begin
  var Text := '{"Name":"x"}';
  for var I := 1 to 200 do
    Text := '{"Child":' + Text + '}';
  Chk.WillRaise(
    procedure
    begin
      TJsonMapper.FromJson<TMapNode>(Text).Free;
    end, EJsonMap);

  { and the depth is counted anew }
  var Node := TJsonMapper.FromJson<TMapNode>('{"Child":{"Child":{"Name":"in"}}}');
  try
    Chk.AreEqual('in', Node.Child.Child.Name);
  finally
    Node.Free;
  end;
end;

procedure TOutsideInputTests.Json_FloatBeyondInteger;
begin
  var Obj := TJsonHelper.TryParseObj('{"big":1e300,"text":"1e300","ok":3.7}');
  try
    Chk.AreEqual(-1, TJsonHelper.SafeInt(Obj, 'big', -1));
    Chk.AreEqual(Int64(-1), TJsonHelper.SafeInt64(Obj, 'text', -1));
    Chk.AreEqual(3, TJsonHelper.SafeInt(Obj, 'ok', -1));
  finally
    Obj.Free;
  end;
end;

procedure TOutsideInputTests.Email_SpecialCharacters;
begin
  Chk.IsTrue(IsValidEmail('kim.s+tag@example.co.kr'));
  Chk.IsFalse(IsValidEmail('a,b@example.com'), 'two addresses in a To header');
  Chk.IsFalse(IsValidEmail('a<b>@example.com'));
  Chk.IsFalse(IsValidEmail('a'#7'b@example.com'));
end;

{ the list comes from a server: a path outside the root would be read, and overwritten by who takes the result }
procedure TOutsideInputTests.Manifest_OutsideTheRoot;
begin
  var Root := TPath.Combine(FFolder, 'root');
  TDirectory.CreateDirectory(Root);
  TFile.WriteAllText(TPath.Combine(Root, 'in.txt'), 'x');
  var Rows := '';
  for var Path in TArray<string>.Create('../out.txt', 'sub/../../out.txt', 'C:/out.txt', 'C:out.txt', '//server/share/out.txt',
    '/out.txt', 'in.txt', 'sub/../new.txt', '..name.txt') do
    Rows := Rows + Format(',{"name":"n","path":"%s","md5":"AB","size":5}', [Path]);

  var Names := '';
  for var Change in TManifest.CompareJson('[' + Rows.Substring(1) + ']', Root) do
    Names := Names + ' ' + Change.RelPath.Replace('/', '\');
  Chk.AreEqual(' in.txt sub\..\new.txt ..name.txt', Names);
end;

procedure TOutsideInputTests.FormatEx_ArgumentWithAPlaceholder;
begin
  Chk.AreEqual('{{0}} and secret', FormatEx('{{1}} and {{0}}', ['secret', '{{0}}']));
  Chk.AreEqual('x {{5}} {{a}} {', FormatEx('{{0}} {{5}} {{a}} {', ['x']));
end;

procedure TOutsideInputTests.SqlToHtml_Escapes;
begin
  var Html := SqlToHtml('select ''<script>'' from t where a < 1 and b & 2');
  Chk.IsTrue(Html.IndexOf('<script>') < 0, Html);
  Chk.Contains(Html, '&lt;');
  Chk.Contains(Html, '&amp;');
end;

procedure TOutsideInputTests.FileType_TextThatBeginsLikeAPicture;
begin
  Chk.AreEqual('', DetectFileType(TEncoding.ASCII.GetBytes('BMW 320d, 2019, 72,000 km, one owner')), 'BM');
  Chk.AreEqual('', DetectFileType(TEncoding.ASCII.GetBytes('GIFT for a friend')), 'GIF');
end;

{ the names stay: IsImageType and whoever compares them }
procedure TOutsideInputTests.FileType_Kinds;
const
  Bitmap: array[0..17] of Byte = ($42, $4D, 58, 0, 0, 0, 0, 0, 0, 0, 54, 0, 0, 0, 40, 0, 0, 0);
begin
  Chk.AreEqual('PNG', DetectFileType([$89, $50, $4E, $47, 13, 10, 26, 10]));
  Chk.AreEqual('JPEG', DetectFileType([$FF, $D8, $FF, $E0]));
  Chk.AreEqual('GIF', DetectFileType(TEncoding.ASCII.GetBytes('GIF89a')));
  var Data: TBytes;
  SetLength(Data, Length(Bitmap));
  Move(Bitmap[0], Data[0], Length(Data));
  Chk.AreEqual('BMP', DetectFileType(Data));
  Chk.AreEqual('', DetectFileType([$49, $49, 42, 0, 8, 0, 0, 0]), 'a picture it has no name for');
  Chk.AreEqual('PDF', DetectFileType(TEncoding.ASCII.GetBytes('%PDF-1.7')));
  Chk.AreEqual('ZIP', DetectFileType([$50, $4B, 3, 4]));
  Chk.AreEqual('SQLite', DetectFileType(TEncoding.ASCII.GetBytes('SQLite format 3')));
  Chk.AreEqual('', DetectFileType(TEncoding.ASCII.GetBytes('%PD')), 'too short');
  Chk.AreEqual('', DetectFileType(nil), 'nothing');
end;

initialization
  RegisterTest(TOutsideInputTests);

end.
