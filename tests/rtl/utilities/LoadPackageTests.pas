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
    { a package beside the program that needs ANeeds instead of rtl.fpl }
    procedure MakePackage(const AName, ANeeds: AnsiString);
    function MessageOf(const AName: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure NamesThePackageItNeeds;
    procedure NamesTheOneNeededFurtherDown;
    procedure NamesItselfWhenItIsNotThere;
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

procedure TLoadPackageTests.MakePackage(const AName, ANeeds: AnsiString);
const
  Original: AnsiString = 'rtl.fpl'#0;
begin
  var Source := FileSearch('compress.fpl', GetEnvironmentVariable('PATH'));
  Chk.IsTrue(Source <> '', 'compress.fpl is on the PATH');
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
  Chk.IsTrue(Places > 0, 'compress.fpl imports rtl.fpl');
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
  MakePackage('sal.fpl', 'bas.fpl');
  var Message_ := MessageOf('stk.fpl');
  Chk.IsTrue(Message_.EndsWith('bas.fpl, which sal.fpl needs, was not found'), Message_);
end;

procedure TLoadPackageTests.NamesItselfWhenItIsNotThere;
begin
  var Message_ := MessageOf('nowhere.fpl');
  Chk.IsTrue(Message_.Contains('nowhere.fpl: ') and not Message_.Contains('needs'), Message_);
end;

initialization
  RegisterTest(TLoadPackageTests);

end.
