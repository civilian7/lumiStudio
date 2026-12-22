unit LumiFormat;

(* The formatter (Insight.Format) on files: its options as JSON - a project's .formatter.json, a profile of the IDE's -
  and a source formatted on disk, its encoding mark and its kind of line break kept. For lumi format and the IDE. *)

interface

{$REGION 'uses'}
uses
  Insight.Format;
{$ENDREGION}

const
  { in a source's folder or one above it, up to the project's }
  FormatterFileName = '.formatter.json';

type
  { foUnsafe: left alone, the formatter would have changed its code; foNotText: not UTF-8 }
  TFormatOutcome = (foSame, foFormatted, foUnsafe, foNotText);

function FormatOptionsToJson(const AOptions: TFormatOptions): string;
{ AJson's options over AOptions (the ones it has); False: not a JSON object }
function FormatOptionsFromJson(const AJson: string; var AOptions: TFormatOptions): Boolean;
function FormatOptionsFromFile(const AFileName: string; var AOptions: TFormatOptions): Boolean;

{ the .formatter.json for AFileName ('' none): its folder's, or the nearest above it up to ATopFolder ('' or a folder
  the file is not in: its own folder only) }
function FormatterFileFor(const AFileName, ATopFolder: string): string;

{ AFileName formatted; written only with AWrite. ALine: the first line that differs (from 1; 0: none) }
function FormatSourceFile(const AFileName: string; const AOptions: TFormatOptions; AWrite: Boolean;
  out ALine: Integer): TFormatOutcome;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Math, System.IOUtils, System.Json;
{$ENDREGION}

const
  KeywordCaseNames: array[TKeywordCase] of string = ('', 'lower', 'upper');

function FormatOptionsToJson(const AOptions: TFormatOptions): string;
begin
  var Doc := JsonObjectOf(['indentSize', AOptions.IndentSize, 'maxBlankLines', AOptions.MaxBlankLines,
    'spaceAfterComma', AOptions.SpaceAfterComma, 'spaceAroundAssign', AOptions.SpaceAroundAssign,
    'keywordCase', KeywordCaseNames[AOptions.KeywordCase]]);
  try
    Result := Doc.ToJSON(False);
  finally
    Doc.Free;
  end;
end;

function FormatOptionsFromJson(const AJson: string; var AOptions: TFormatOptions): Boolean;
begin
  var Doc := ParseJsonObject(AJson);
  Result := Doc <> nil;
  if not Result then
    Exit;
  try
    if Doc.Contains('indentSize') then
      AOptions.IndentSize := EnsureRange(Doc.I['indentSize'], 1, 8);
    if Doc.Contains('maxBlankLines') then
      AOptions.MaxBlankLines := EnsureRange(Doc.I['maxBlankLines'], 0, 9);
    if Doc.Contains('spaceAfterComma') then
      AOptions.SpaceAfterComma := Doc.B['spaceAfterComma'];
    if Doc.Contains('spaceAroundAssign') then
      AOptions.SpaceAroundAssign := Doc.B['spaceAroundAssign'];
    if Doc.Contains('keywordCase') then
      AOptions.KeywordCase := if SameText(Doc.S['keywordCase'], 'lower') then kcLower
        else if SameText(Doc.S['keywordCase'], 'upper') then kcUpper else kcAsIs;
  finally
    Doc.Free;
  end;
end;

function FormatOptionsFromFile(const AFileName: string; var AOptions: TFormatOptions): Boolean;
begin
  Result := FormatOptionsFromJson(TFile.ReadAllText(AFileName, TEncoding.UTF8), AOptions);
end;

function FormatterFileFor(const AFileName, ATopFolder: string): string;
begin
  var Folder := ExtractFilePath(ExpandFileName(AFileName));
  var Top := if ATopFolder <> '' then IncludeTrailingPathDelimiter(ExpandFileName(ATopFolder)) else Folder;
  if not SameText(Copy(Folder, 1, Length(Top)), Top) then
    Top := Folder;
  while (Folder <> '') and SameText(Copy(Folder, 1, Length(Top)), Top) do
  begin
    Result := Folder + FormatterFileName;
    if FileExists(Result) then
      Exit;
    var Parent := ExtractFilePath(ExcludeTrailingPathDelimiter(Folder));
    if SameText(Parent, Folder) then
      Break;
    Folder := Parent;
  end;
  Result := '';
end;

{ the first line where the two texts (their breaks as LF) differ, from 1 }
function FirstDifference(const ABefore, AAfter: string): Integer;
begin
  Result := 1;
  for var I := 1 to Min(Length(ABefore), Length(AAfter)) do
  begin
    if ABefore[I] <> AAfter[I] then
      Exit;
    if ABefore[I] = #10 then
      Inc(Result);
  end;
end;

function FormatSourceFile(const AFileName: string; const AOptions: TFormatOptions; AWrite: Boolean;
  out ALine: Integer): TFormatOutcome;
begin
  ALine := 0;
  var Bytes := TFile.ReadAllBytes(AFileName);
  var HasMark := (Length(Bytes) >= 3) and (Bytes[0] = $EF) and (Bytes[1] = $BB) and (Bytes[2] = $BF);
  var Start := if HasMark then 3 else 0;
  var Before := TEncoding.UTF8.GetString(Bytes, Start, Length(Bytes) - Start);

  { back to the same bytes, or it was something else (a code page's, UTF-16): writing it would lose text }
  var Again := TEncoding.UTF8.GetBytes(Before);
  if (Length(Again) <> Length(Bytes) - Start) or
    (Length(Again) > 0) and not CompareMem(@Again[0], @Bytes[Start], Length(Again)) then
    Exit(foNotText);

  var After: string;
  if not FormatPascalChecked(Before, AOptions, After) then
    Exit(foUnsafe);
  var Plain := Before.Replace(#13#10, #10);
  After := After.Replace(#13#10, #10);
  if Plain.TrimRight = After.TrimRight then
    Exit(foSame);

  Result := foFormatted;
  ALine := FirstDifference(Plain, After);
  if not AWrite then
    Exit;
  if Before.Contains(#13#10) or not Before.Contains(#10) then
    After := After.Replace(#10, #13#10);
  var Written := TEncoding.UTF8.GetBytes(After);
  if HasMark then
    Written := TBytes.Create($EF, $BB, $BF) + Written;
  TFile.WriteAllBytes(AFileName, Written);
end;

end.
