unit IdeFiles;

{ reading and writing the user's files from code (not through an editor): a source keeps its encoding and line breaks, a
  JSON file that can not be read is not replaced, and none is left half written (TAtomicFile) }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Json;
{$ENDREGION}

type
  { the message names the file and says it was left as it is }
  EIdeFile = class(Exception);

{ a source's text: by its byte order mark; without one UTF-8 when it is that, else the system's code page (CP949) }
function ReadSourceText(const AFile: string): string;
{ AText as the source AFile, in the encoding, with the byte order mark and the line breaks the file has now; a new file
  (or a text the code page has not got the letters for) is UTF-8 with the mark }
procedure WriteSourceText(const AFile, AText: string);
{ a JSON file's object: a new one when there is no file or it is empty; raises EIdeFile when it is damaged (a merge's
  conflict marks) - what is written back would be nearly nothing }
function ReadJsonFile(const AFile: string): TJsonObject;
{ the object into the file, its byte order mark as it was }
procedure WriteJsonFile(const AFile: string; ADoc: TJsonObject);

implementation

{$REGION 'uses'}
uses
  System.Classes, System.IOUtils, System.AtomicFile, System.Lang, Winapi.Windows, IdeStrings;
{$ENDREGION}

type
  TSourceEncoding = (seUtf8Mark, seUtf8, seUtf16, seUtf16Big, seAnsi);

function EncodingOf(const ABytes: TBytes): TSourceEncoding;
begin
  var Count := Length(ABytes);
  if (Count >= 3) and (ABytes[0] = $EF) and (ABytes[1] = $BB) and (ABytes[2] = $BF) then
    Exit(seUtf8Mark);
  if (Count >= 2) and (ABytes[0] = $FF) and (ABytes[1] = $FE) then
    Exit(seUtf16);
  if (Count >= 2) and (ABytes[0] = $FE) and (ABytes[1] = $FF) then
    Exit(seUtf16Big);
  if (Count = 0) or (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, PAnsiChar(@ABytes[0]), Count, nil, 0) > 0) then
    Result := seUtf8
  else
    Result := seAnsi;
end;

function AnsiText(const ABytes: TBytes): string;
begin
  if Length(ABytes) = 0 then
    Exit('');
  var Size := MultiByteToWideChar(CP_ACP, 0, PAnsiChar(@ABytes[0]), Length(ABytes), nil, 0);
  SetLength(Result, Size);
  MultiByteToWideChar(CP_ACP, 0, PAnsiChar(@ABytes[0]), Length(ABytes), PWideChar(Result), Size);
end;

{ AText in the system's code page; False: it has not got all of its letters }
function AnsiBytes(const AText: string; out ABytes: TBytes): Boolean;
begin
  ABytes := nil;
  if AText = '' then
    Exit(True);
  var Size := WideCharToMultiByte(CP_ACP, 0, PWideChar(AText), Length(AText), nil, 0, nil, nil);
  SetLength(ABytes, Size);
  WideCharToMultiByte(CP_ACP, 0, PWideChar(AText), Length(AText), PAnsiChar(@ABytes[0]), Size, nil, nil);
  Result := AnsiText(ABytes) = AText;
end;

function TextOf(const ABytes: TBytes; AEncoding: TSourceEncoding): string;
begin
  case AEncoding of
    seUtf8Mark: Result := TEncoding.UTF8.GetString(ABytes, 3, Length(ABytes) - 3);
    seUtf16: Result := TEncoding.Unicode.GetString(ABytes, 2, Length(ABytes) - 2);
    seUtf16Big: Result := TEncoding.BigEndianUnicode.GetString(ABytes, 2, Length(ABytes) - 2);
    seAnsi: Result := AnsiText(ABytes);
  else
    Result := TEncoding.UTF8.GetString(ABytes);
  end;
end;

function ReadSourceText(const AFile: string): string;
begin
  var Bytes := TFile.ReadAllBytes(AFile);
  Result := TextOf(Bytes, EncodingOf(Bytes));
end;

{ AText with the line breaks AOld has: a file with both kinds takes it as it comes }
function WithBreaksOf(const AOld, AText: string): string;
begin
  Result := AText;
  var Unix := AOld.Replace(#13#10, #10);
  if Pos(#10, Unix) = 0 then
    Exit;
  if Unix = AOld then
    Result := AText.Replace(#13#10, #10)
  else if Unix.Replace(#10, #13#10) = AOld then
    Result := AText.Replace(#13#10, #10).Replace(#10, #13#10);
end;

procedure WriteSourceText(const AFile, AText: string);
begin
  var Encoding := seUtf8Mark;
  var Text := AText;
  if FileExists(AFile) then
  begin
    var Old := TFile.ReadAllBytes(AFile);
    { an empty file says nothing of its encoding }
    if Length(Old) > 0 then
    begin
      Encoding := EncodingOf(Old);
      Text := WithBreaksOf(TextOf(Old, Encoding), AText);
    end;
  end;

  var Bytes: TBytes;
  if (Encoding = seAnsi) and not AnsiBytes(Text, Bytes) then
    Encoding := seUtf8Mark;
  case Encoding of
    seUtf8Mark: Bytes := TBytes.Create($EF, $BB, $BF) + TEncoding.UTF8.GetBytes(Text);
    seUtf16: Bytes := TBytes.Create($FF, $FE) + TEncoding.Unicode.GetBytes(Text);
    seUtf16Big: Bytes := TBytes.Create($FE, $FF) + TEncoding.BigEndianUnicode.GetBytes(Text);
    seUtf8: Bytes := TEncoding.UTF8.GetBytes(Text);
  end;
  TAtomicFile.WriteAllBytes(AFile, Bytes);
end;

function ReadJsonFile(const AFile: string): TJsonObject;
begin
  if not FileExists(AFile) then
    Exit(TJsonObject.Create);
  var Text := ReadSourceText(AFile);
  if Trim(Text) = '' then
    Exit(TJsonObject.Create);
  Result := ParseJsonObject(Text);
  if Result = nil then
    raise EIdeFile.Create(SRes(@SFileNotJson, [AFile]));
end;

procedure WriteJsonFile(const AFile: string; ADoc: TJsonObject);
begin
  var Mark := True;
  if FileExists(AFile) then
  begin
    var Old := TFile.ReadAllBytes(AFile);
    Mark := (Length(Old) = 0) or (EncodingOf(Old) <> seUtf8);
  end;
  TAtomicFile.WriteAllText(AFile, ADoc.ToJSON(False), Mark);
end;

end.
