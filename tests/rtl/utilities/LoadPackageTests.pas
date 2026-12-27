unit LoadPackageTests;

{ LoadPackage's message when Windows cannot find a module: which one. The packages are copies of compress.fpl whose
  import of rtl.fpl is given another name of the same length. }

interface

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  fpcunit,
  testregistry,
  TestChk;

type
  TLoadPackageTests = class(TTestCase)
  private
    FFiles: TStringList;
    { a package beside the program, a copy of ASource that needs ANeeds instead of AOriginal }
    procedure MakePackage(const AName, ANeeds: AnsiString; const ASource: string = 'compress.fpl';
      const AOriginal: AnsiString = 'rtl.fpl');
    function MessageOf(const AName: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure NamesThePackageItNeeds;
    procedure NamesTheOneNeededFurtherDown;
    { a file and the names in another are missing: Windows says the one or the other, from one time to the next }
    procedure NamesTheFileWhenNamesAreMissingToo;
    procedure NamesTheMissingProcedure;
    procedure NamesItselfWhenItIsNotThere;
    { this program has the run-time library in itself }
    procedure SaysThatTheProgramHasItsOwnLibrary;
  end;

implementation

procedure TLoadPackageTests.SetUp;
begin
  FFiles := TStringList.Create;
end;

procedure TLoadPackageTests.TearDown;
begin
  for var FileName in FFiles do
    DeleteFile(FileName);
  FreeAndNil(FFiles);
end;

procedure TLoadPackageTests.MakePackage(const AName, ANeeds: AnsiString; const ASource: string; const AOriginal: AnsiString);
begin
  var Original: AnsiString := AOriginal + #0;
  var Source := FileSearch(ASource, GetEnvironmentVariable('PATH'));
  Chk.IsTrue(Source <> '', ASource + ' is on the PATH');
  var Content := TFile.ReadAllBytes(Source);
  var Wanted: AnsiString := ANeeds + #0;
  Chk.AreEqual(Length(Original), Length(Wanted), 'a name of the same length');
  var Places := 0;
  for var I := 0 to Length(Content) - Length(Original) do
    if CompareMem(@Content[I], PAnsiChar(Original), Length(Original)) then
    begin
      Move(PAnsiChar(Wanted)^, Content[I], Length(Wanted));
      Inc(Places);
    end;
  Chk.IsTrue(Places > 0, ASource + ' imports ' + string(AOriginal));
  var Target := ExtractFilePath(ParamStr(0)) + string(AName);
  FFiles.Add(Target);
  TFile.WriteAllBytes(Target, Content);
end;

function TLoadPackageTests.MessageOf(const AName: string): string;
begin
  Result := '';
  try
    UnloadPackage(LoadPackage(ExtractFilePath(ParamStr(0)) + AName));
  except
    on E: EPackageError do
      Result := E.Message;
  end;
end;

procedure TLoadPackageTests.NamesThePackageItNeeds;
begin
  MakePackage('stk.fpl', 'sal.fpl');
  var Message_ := MessageOf('stk.fpl');
  Chk.IsTrue(Message_.EndsWith('sal.fpl, which stk.fpl needs, was not found'), Message_);
end;

procedure TLoadPackageTests.NamesTheOneNeededFurtherDown;
begin
  MakePackage('stk.fpl', 'sal.fpl');
  { rtl.fpl under another name: it has all that stk.fpl needs }
  MakePackage('sal.fpl', 'baswin.fpl', 'rtl.fpl', 'rtlwin.fpl');
  var Message_ := MessageOf('stk.fpl');
  Chk.IsTrue(Message_.EndsWith('baswin.fpl, which sal.fpl needs, was not found'), Message_);
end;

procedure TLoadPackageTests.NamesTheFileWhenNamesAreMissingToo;
begin
  MakePackage('stk.fpl', 'sal.fpl');
  MakePackage('sal.fpl', 'bas.fpl');
  for var Round := 1 to 100 do
  begin
    var Message_ := MessageOf('stk.fpl');
    Chk.IsTrue(Message_.EndsWith('bas.fpl, which sal.fpl needs, was not found'), Message_);
  end;
end;

procedure TLoadPackageTests.NamesTheMissingProcedure;
begin
  MakePackage('stk.fpl', 'sal.fpl');
  { compress.fpl as it is: nothing of rtl.fpl in it }
  MakePackage('sal.fpl', 'rtl.fpl');
  var Message_ := MessageOf('stk.fpl');
  Chk.IsTrue(Message_.Contains(ExtractFilePath(ParamStr(0)) + 'sal.fpl has no ') and
    Message_.EndsWith(', which stk.fpl needs') and Message_.Contains('SYSTEM'), Message_);
end;

procedure TLoadPackageTests.NamesItselfWhenItIsNotThere;
begin
  var Message_ := MessageOf('nowhere.fpl');
  Chk.IsTrue(Message_.Contains('nowhere.fpl: ') and not Message_.Contains('needs'), Message_);
end;

procedure TLoadPackageTests.SaysThatTheProgramHasItsOwnLibrary;
begin
  var Message_ := '';
  try
    LoadPackage('compress.fpl');
  except
    on E: EPackageError do
      Message_ := E.Message;
  end;
  Chk.IsTrue(Message_.Contains('compress.fpl') and Message_.Contains('"runtimePackages": true'), Message_);
end;

initialization
  RegisterTest(TLoadPackageTests);

end.
