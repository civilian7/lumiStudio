unit LumiReportLines;

{ The lines of an exception report from a program whose debug information is in a file of its own ("debugFile"): the
  report has addresses only, this finds their routines and lines in the .dbg the developer kept. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

{ AReport with the routine and the line after each address that AFiles (the .dbg files, or programs with their debug
  information inside) know. AFound: how many. AProblems: a file without lines, or one of another build than the
  report's - its lines are not used, they would be wrong ones }
function ReportWithLines(const AReport: string; const AFiles: TArray<string>; out AFound: Integer;
  out AProblems: TArray<string>): string;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.RegularExpressions,
  DwarfInfo,
  DwarfLines;
{$ENDREGION}

type
  TDebugFile = class
    { the module's name without its extension }
    Name: string;
    Lines: TLineTable;
    Info: TDebugInfo;
    destructor Destroy; override;
    { AOffset: from the module's base }
    function PlaceAt(AOffset: UInt64): string;
  end;

  { a line of the report's "Modules:" }
  TReportModule = record
    Name: string;
    Base, Size: UInt64;
  end;

function NoMemory(AAddress: UInt64; ABuffer: Pointer; ASize: Integer): Boolean;
begin
  Result := False;
end;

destructor TDebugFile.Destroy;
begin
  Info.Free;
  Lines.Free;
  inherited;
end;

function TDebugFile.PlaceAt(AOffset: UInt64): string;
begin
  { as the program itself looks it up (lnfodwrf): an address of a stack is where its call returns to }
  var Address := Lines.ImageBase + AOffset - 1;
  var FileName: string;
  var Line: Integer;
  if not Lines.LineOf(Address, FileName, Line) then
    Exit('');
  var Routine := Info.QualifiedName(Info.RoutineAt(Address));
  Result := (if Routine <> '' then Routine + ', ' else '') + Format('line %d of %s', [Line, ExtractFileName(FileName)]);
end;

{ the CRC-32 a program's .gnu_debuglink has of its debug file }
function FileCrc(const AFile: string): Cardinal;
begin
  var Data := TFile.ReadAllBytes(AFile);
  Result := $FFFFFFFF;
  var Table: array[0..255] of Cardinal;
  for var I := 0 to 255 do
  begin
    var Value := Cardinal(I);
    for var J := 0 to 7 do
      Value := if Value and 1 <> 0 then (Value shr 1) xor $EDB88320 else Value shr 1;
    Table[I] := Value;
  end;
  for var I := 0 to High(Data) do
    Result := (Result shr 8) xor Table[(Result xor Data[I]) and $FF];
  Result := not Result;
end;

function HexValue(const AText: string): UInt64;
begin
  Result := UInt64(StrToInt64Def('$' + AText, 0));
end;

function ReportWithLines(const AReport: string; const AFiles: TArray<string>; out AFound: Integer;
  out AProblems: TArray<string>): string;
begin
  AFound := 0;
  AProblems := nil;
  var Files := autofree TObjectList<TDebugFile>.Create;
  for var FileName in AFiles do
  begin
    { "Debug file: Name.dbg 1A2B3C4D" of a program that has one }
    var Linked := TRegEx.Match(AReport, '(?im)^\s*Debug file: ' + TRegEx.Escape(ExtractFileName(FileName)) + ' ([0-9A-F]{8})\s*$');
    if Linked.Success and (Cardinal(HexValue(Linked.Groups[1].Value)) <> FileCrc(FileName)) then
    begin
      AProblems := AProblems + [FileName + ' is of another build than the report: keep each released version''s .dbg'];
      Continue;
    end;
    var Debug := TDebugFile.Create;
    Files.Add(Debug);
    Debug.Name := ChangeFileExt(ExtractFileName(FileName), '');
    Debug.Lines := TLineTable.Create;
    if Debug.Lines.LoadFromFile(FileName) then
      Debug.Info := TDebugInfo.Create(Debug.Lines, @NoMemory)
    else
    begin
      AProblems := AProblems + [FileName + ' has no line information'];
      Files.Remove(Debug);
    end;
  end;

  { "  $0000000100000000   2158592  C:\App\App.exe" }
  var Modules: TArray<TReportModule> := nil;
  for var Match in TRegEx.Matches(AReport, '(?m)^\s*\$([0-9A-F]{8,16})\s+(\d+)\s+(\S.*?)\s*$') do
  begin
    var Module: TReportModule;
    Module.Base := HexValue(Match.Groups[1].Value);
    Module.Size := UInt64(StrToInt64Def(Match.Groups[2].Value, 0));
    Module.Name := ChangeFileExt(ExtractFileName(Match.Groups[3].Value), '');
    Modules := Modules + [Module];
  end;

  var PlaceIn := function(const AModule: string; AOffset: UInt64): string
    begin
      Result := '';
      for var I := 0 to Files.Count - 1 do
        if SameText(Files[I].Name, AModule) then
          Exit(Files[I].PlaceAt(AOffset));
    end;

  var Lines := autofree TStringList.Create;
  Lines.Text := AReport;
  for var I := 0 to Lines.Count - 1 do
  begin
    var Text := Lines[I];
    { it has its line already, or is one of the modules }
    if TRegEx.IsMatch(Text, '\bline \d+ of ') or TRegEx.IsMatch(Text, '^\s*\$[0-9A-F]{8,16}\s+\d+\s+\S') then
      Continue;
    var Place := '';
    { "$00000001000018B5  App.exe+$18B5", else the address alone }
    var Match := TRegEx.Match(Text, '\$[0-9A-F]{8,16}\s+(\S[^$]*)\+\$([0-9A-F]+)', [roIgnoreCase]);
    if Match.Success then
      Place := PlaceIn(ChangeFileExt(Match.Groups[1].Value, ''), HexValue(Match.Groups[2].Value))
    else
    begin
      Match := TRegEx.Match(Text, '\$([0-9A-F]{8,16})\b', [roIgnoreCase]);
      if not Match.Success then
        Continue;
      var Address := HexValue(Match.Groups[1].Value);
      var IsInModule := False;
      for var Module in Modules do
        if (Address >= Module.Base) and (Address - Module.Base < Module.Size) then
        begin
          IsInModule := True;
          Place := PlaceIn(Module.Name, Address - Module.Base);
        end;
      { no list of modules: a program is loaded where it was linked for }
      if not IsInModule and (Modules = nil) then
        for var J := 0 to Files.Count - 1 do
          if (Place = '') and (Address > Files[J].Lines.ImageBase) then
            Place := Files[J].PlaceAt(Address - Files[J].Lines.ImageBase);
    end;
    if Place = '' then
      Continue;
    Lines[I] := Text + '  ' + Place;
    Inc(AFound);
  end;
  Result := Lines.Text;
end;

end.
