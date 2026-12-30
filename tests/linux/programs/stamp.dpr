program stamp;
{ Writes the stamps of packages (LumiAbi), which lumi build does on Windows, and reads them and the units of a package
  back.  stamp FOLDER UNITS-FOLDERS < lines "package;unit,unit;required,required", those required first.
  stamp check FOLDER: every lib*.so of it }
uses
  cwstring, System.SysUtils, System.Classes, System.IOUtils, LumiAbi, LumiPe;
var
  Failures: Integer;
procedure Fail(const AText: string);
begin
  Inc(Failures); WriteLn('FAIL ', AText);
end;
procedure WriteStamps(const AFolder: string; const AUnitFolders: TArray<string>);
var
  Line: string;
begin
  var Owners := autofree TStringList.Create;
  while not Eof do
  begin
    ReadLn(Line);
    if Line.Trim = '' then Continue;
    var Parts := Line.Trim.Split([';']); var FileName := AFolder + '/' + PackageFileName(Parts[0]);
    var Abi := Default(TPackageAbi);
    Abi.Own := UnitsAbi(Parts[1].Split([',']), AUnitFolders);
    if Abi.Own = '' then begin Fail(Parts[0] + ': a compiled unit is missing'); Continue; end;
    for var Name in Parts[2].Split([','], TStringSplitOptions.ExcludeEmpty) do
    begin
      var Required: TPackageAbi;
      if not ReadPackageAbi(AFolder + '/' + PackageFileName(Name), Required) then Fail(Parts[0] + ': ' + Name + ' has no stamp');
      Abi.Names := Abi.Names + [Name]; Abi.Abis := Abi.Abis + [Required.Own];
    end;
    if not WritePackageAbi(FileName, Abi) then Fail(FileName);
    { again takes the place of the first }
    var Size := TFile.GetSize(FileName);
    if not WritePackageAbi(FileName, Abi) or (TFile.GetSize(FileName) <> Size) then Fail(FileName + ' stamped twice');
    { its units are read from the names it exports: no other package's, and all but those of generics alone }
    var Names := autofree PackageUnitNames(FileName);
    var Units: TArray<string> := Parts[1].ToUpper.Split([',']);
    var Found := 0;
    for var UnitName in Units do if Names.IndexOf(UnitName) >= 0 then Inc(Found);
    if (Found = 0) or (Found < Length(Units) - 4) then Fail(Format('%s: %d of %d units found', [Parts[0], Found, Length(Units)]));
    for var Name in Names do
    begin
      if Owners.Values[Name] <> '' then Fail(Format('%s is in %s and in %s', [Name, Owners.Values[Name], Parts[0]]));
      Owners.Values[Name] := Parts[0];
    end;
  end;
end;
procedure Check(const AFolder: string);
begin
  var Count := 0;
  for var FileName in TDirectory.GetFiles(AFolder, 'lib*.so') do
  begin
    var Abi: TPackageAbi;
    if not ReadPackageAbi(FileName, Abi) then Continue;
    Inc(Count);
    var Wrong := MismatchedPackages(FileName, [AFolder]);
    if Wrong <> '' then Fail(FileName + ': ' + Wrong);
  end;
  if Count = 0 then Fail('no stamps');
  WriteLn('ok ', Count, ' stamps match');
end;
begin
  if ParamStr(1) = 'check' then Check(ParamStr(2))
  else
  begin
    var Folders: TArray<string> := nil;
    for var I := 2 to ParamCount do Folders := Folders + [ParamStr(I)];
    WriteStamps(ParamStr(1), Folders);
  end;
  ExitCode := Ord(Failures > 0);
end.
