program lumilsp;

{ Language server (LSP 3.17, JSON-RPC over stdin/stdout) for platform
  projects.

  Diagnostics come from the build tool itself: on open and on save the server
  runs `lumi check --json` (or `lumi build --json`) for the project that holds the
  document (the nearest directory with a .lumiproj) and publishes what it
  reports - compiler errors, form-file errors, mode violations. Editors, AI
  agents and the command line therefore see one and the same set of
  diagnostics. }

{$APPTYPE CONSOLE}
{$R lumilsp.res}

uses
  Windows, SysUtils, Classes, System.Json, LumiUses, LumiRun, LumiProjectFile, LumiFormBases;

var
  StdIn, StdOut: THandleStream;
  Published: TStringList;   // file URIs that currently carry diagnostics
  LumiExe: string;

function JStr(O: TJsonObject; const AName: string): string;
begin
  Result := '';
  if (O <> nil) and (O.Types[AName] = jdtString) then
    Result := O.S[AName];
end;

function JInt(O: TJsonObject; const AName: string; ADefault: Integer): Integer;
begin
  Result := ADefault;
  if (O <> nil) and (O.Types[AName] in [jdtInt, jdtLong, jdtULong, jdtFloat]) then
    Result := O.I[AName];
end;

{ a member that is an object (an array): nil when it is missing or something else - never made by the asking }
function JObject(O: TJsonObject; const AName: string): TJsonObject;
begin
  Result := nil;
  if (O <> nil) and (O.Types[AName] = jdtObject) then
    Result := O.O[AName];
end;

function JArray(O: TJsonObject; const AName: string): TJsonArray;
begin
  Result := nil;
  if (O <> nil) and (O.Types[AName] = jdtArray) then
    Result := O.A[AName];
end;

{ ---- framing ---- }

function ReadMessage(out AJson: TJsonObject): Boolean;
var
  Line: RawByteString;
  C: AnsiChar;
  Len: Integer;
  Body: RawByteString;
begin
  Result := False;
  Len := -1;
  repeat
    Line := '';
    repeat
      if StdIn.Read(C, 1) <> 1 then
        Exit;
      if C <> #10 then
        Line := Line + C;
    until C = #10;
    if (Line <> '') and (Line[Length(Line)] = #13) then
      SetLength(Line, Length(Line) - 1);
    if Pos('Content-Length:', Line) = 1 then
      Len := StrToIntDef(Trim(string(Copy(Line, 16, MaxInt))), -1);
  until Line = '';
  if Len < 0 then
    Exit;
  SetLength(Body, Len);
  if (Len > 0) and (StdIn.Read(Body[1], Len) <> Len) then
    Exit;
  AJson := ParseJsonObject(UTF8Decode(Body));
  if AJson = nil then
    AJson := TJsonObject.Create;
  Result := True;
end;

procedure Send(AJson: TJsonObject);
var
  Body, Head: RawByteString;
begin
  Body := AJson.ToUtf8JSON;
  Head := 'Content-Length: ' + RawByteString(IntToStr(Length(Body))) + #13#10#13#10;
  StdOut.WriteBuffer(Head[1], Length(Head));
  StdOut.WriteBuffer(Body[1], Length(Body));
  AJson.Free;
end;

{ the answer to a request (its id, a number or a string, as it came): an object, nil for null }
procedure Reply(ARequest: TJsonObject; AResult: TJsonObject); overload;
begin
  var Answer := JsonObjectOf(['jsonrpc', '2.0']);
  Answer['id'] := ARequest['id'];
  Answer.O['result'] := AResult;
  Send(Answer);
end;

procedure Reply(ARequest: TJsonObject; AResult: TJsonArray); overload;
begin
  var Answer := JsonObjectOf(['jsonrpc', '2.0']);
  Answer['id'] := ARequest['id'];
  Answer.A['result'] := AResult;
  Send(Answer);
end;

procedure Notify(const AMethod: string; AParams: TJsonObject);
begin
  Send(JsonObjectOf(['jsonrpc', '2.0', 'method', AMethod, 'params', AParams]));
end;

{ ---- URIs ---- }

function UriToPath(const AUri: string): string;
var
  S: RawByteString;
  I: Integer;
begin
  S := UTF8Encode(AUri);
  if Pos('file:///', S) = 1 then
    Delete(S, 1, 8);
  I := 1;
  Result := '';
  while I <= Length(S) do
  begin
    if (S[I] = '%') and (I + 2 <= Length(S)) then
    begin
      Result := Result + '';
      S[I] := AnsiChar(StrToInt('$' + string(Copy(S, I + 1, 2))));
      Delete(S, I + 1, 2);
    end;
    Inc(I);
  end;
  Result := StringReplace(UTF8Decode(S), '/', '\', [rfReplaceAll]);
end;

function PathToUri(const APath: string): string;
var
  S: RawByteString;
  I: Integer;
  C: AnsiChar;
begin
  S := UTF8Encode(StringReplace(ExpandFileName(APath), '\', '/', [rfReplaceAll]));
  Result := 'file:///';
  for I := 1 to Length(S) do
  begin
    C := S[I];
    if C in ['A'..'Z', 'a'..'z', '0'..'9', '/', '-', '_', '.', '~'] then
      Result := Result + string(C)
    else if (C = ':') and (I = 2) then
      Result := Result + '%3A'
    else
      Result := Result + '%' + IntToHex(Ord(C), 2);
  end;
end;

function ProjectDirOf(const APath: string): string;
var
  D: string;
begin
  D := ExtractFileDir(APath);
  while D <> '' do
  begin
    if FileExists(ProjectFileFor(D)) then
      Exit(D);
    if ExtractFileDir(D) = D then Break;
    D := ExtractFileDir(D);
  end;
  Result := '';
end;

{ ---- diagnostics ---- }

function RunLumi(const ADir: string): TJsonObject;
begin
  var Raw: RawByteString;
  RunCapture(LumiExe, ['build', ADir, '--json'], '', False, nil, Raw);
  Result := ParseJsonObject(UTF8Decode(Raw));
  if Result = nil then
    Result := TJsonObject.Create;
end;

procedure PublishFor(const ADocPath: string);
var
  Dir, Uri: string;
  R: TJsonObject;
  Diags: TJsonArray;
  ByFile: TStringList;
  I, K, L, C: Integer;
  D, LspDiag: TJsonObject;
  Item: TJsonArray;
begin
  Dir := ProjectDirOf(ADocPath);
  if Dir = '' then
    Exit;
  R := RunLumi(Dir);
  ByFile := TStringList.Create;
  ByFile.OwnsObjects := True;
  try
    Diags := JArray(R, 'diagnostics');
    if Assigned(Diags) then
      for I := 0 to Diags.Count - 1 do
      begin
        D := Diags.O[I];
        Uri := PathToUri(JStr(D, 'file'));
        K := ByFile.IndexOf(Uri);
        if K < 0 then
          K := ByFile.AddObject(Uri, TJsonArray.Create);
        L := JInt(D, 'line', 1) - 1;
        if L < 0 then L := 0;
        C := JInt(D, 'column', 1) - 1;
        if C < 0 then C := 0;
        LspDiag := JsonObjectOf(['range', JsonObjectOf(['start', JsonObjectOf(['line', L, 'character', C]),
          'end', JsonObjectOf(['line', L, 'character', C + 1])]),
          'severity', if JStr(D, 'severity') = 'warning' then 2 else 1,
          'code', JStr(D, 'code'), 'source', 'lumi', 'message', JStr(D, 'message')]);
        { lumi's fix rides along, for the code action }
        if JObject(D, 'fix') <> nil then
          LspDiag.O['data'] := JObject(D, 'fix').Clone;
        TJsonArray(ByFile.Objects[K]).Add(LspDiag);
      end;
    { clear files that no longer have diagnostics }
    for I := 0 to Published.Count - 1 do
      if ByFile.IndexOf(Published[I]) < 0 then
        Notify('textDocument/publishDiagnostics', JsonObjectOf(['uri', Published[I], 'diagnostics', TJsonArray.Create]));
    Published.Clear;
    for I := 0 to ByFile.Count - 1 do
    begin
      Item := TJsonArray(ByFile.Objects[I]);
      ByFile.Objects[I] := nil;
      Notify('textDocument/publishDiagnostics', JsonObjectOf(['uri', ByFile[I], 'diagnostics', Item]));
      Published.Add(ByFile[I]);
    end;
  finally
    ByFile.Free;
    R.Free;
  end;
end;

{ ---- quick fixes: add a missing unit to uses, remove an unused one ---- }

function PosJson(const AText: string; AOffset: Integer): TJsonObject;
var
  L, C: Integer;
begin
  OffsetToPos(AText, AOffset, L, C);
  Result := JsonObjectOf(['line', L, 'character', C]);
end;

function CodeActions(AParams: TJsonObject): TJsonArray;
var
  Uri, Path, Text, AddU, RemoveU, Title: string;
  Diags: TJsonArray;
  D, Fix, Edit, Changes: TJsonObject;
  I: Integer;
  E: TTextEdit;
  Ok, Bom: Boolean;
begin
  Result := TJsonArray.Create;
  Uri := JStr(JObject(AParams, 'textDocument'), 'uri');
  Path := UriToPath(Uri);
  if not FileExists(Path) then
    Exit;
  Text := ReadSource(Path, Bom);
  Diags := JArray(JObject(AParams, 'context'), 'diagnostics');
  if not Assigned(Diags) then
    Exit;
  for I := 0 to Diags.Count - 1 do
  begin
    D := Diags.O[I];
    Fix := JObject(D, 'data');
    if Fix = nil then
      Continue;
    AddU := JStr(Fix, 'addUses');
    RemoveU := JStr(Fix, 'removeUses');
    if AddU <> '' then
    begin
      Ok := AddUsesEdit(Text, AddU, E);
      Title := 'Add ' + AddU + ' to uses';
    end
    else if RemoveU <> '' then
    begin
      Ok := RemoveUsesEdit(Text, RemoveU, E);
      Title := 'Remove ' + RemoveU + ' from uses';
    end
    else
      Ok := False;
    if not Ok then
      Continue;
    Edit := JsonObjectOf(['range', JsonObjectOf(['start', PosJson(Text, E.Start),
      'end', PosJson(Text, E.Start + E.Length)]), 'newText', E.Text]);
    Changes := TJsonObject.Create;
    Changes.A[Uri] := JsonArrayOf([Edit]);
    Result.Add(JsonObjectOf(['title', Title, 'kind', 'quickfix', 'isPreferred', True,
      'diagnostics', JsonArrayOf([D.Clone]), 'edit', JsonObjectOf(['changes', Changes])]));
  end;
end;

{ ---- completion in form files ----
  What a form file can say comes from the program itself: the build's form
  check writes formschema.json into the configuration's folder in out\ (Vcl.FormFile.FormSchemaJson) - the forms,
  their component fields, and every class with its published properties.
  The block the cursor is in is found by reading the text before it. }

type
  TDocText = class
    Text: string;
  end;

var
  Docs: TStringList;   // uri -> TDocText, the editor's current text

function DocText(const AUri: string): string;
begin
  var Index := Docs.IndexOf(AUri);
  if Index >= 0 then
    Exit(TDocText(Docs.Objects[Index]).Text);
  Result := '';
  var Path := UriToPath(AUri);
  if FileExists(Path) then
  begin
    var Lines := TStringList.Create;
    try
      Lines.LoadFromFile(Path, TEncoding.UTF8);
      Result := Lines.Text;
    finally
      Lines.Free;
    end;
  end;
end;

procedure SetDocText(const AUri, AText: string);
begin
  var Index := Docs.IndexOf(AUri);
  if Index < 0 then
    Index := Docs.AddObject(AUri, TDocText.Create);
  TDocText(Docs.Objects[Index]).Text := AText;
end;

function LoadSchema(const ADocPath: string): TJsonObject;
begin
  Result := nil;
  var Dir := ProjectDirOf(ADocPath);
  if Dir = '' then
    Exit;
  { where lumi builds: out\ in the project's folder; for a project of the platform's own tests the platform's
    out\tests\<its folder> (lumi.pas, BuildDir) }
  var BuildDir := IncludeTrailingPathDelimiter(Dir) + 'out\';
  var TestsDir := ExpandFileName(ExtractFilePath(ParamStr(0)) + '..\tests\');
  var ProjectDir := IncludeTrailingPathDelimiter(ExpandFileName(Dir));
  if (Length(ProjectDir) > Length(TestsDir)) and SameText(Copy(ProjectDir, 1, Length(TestsDir)), TestsDir) then
    BuildDir := ExpandFileName(ExtractFilePath(ParamStr(0)) + '..\out\tests\') + Copy(ProjectDir, Length(TestsDir) + 1, MaxInt);
  var SchemaFile := LatestBuildFile(BuildDir, 'formschema.json');
  if not FileExists(SchemaFile) then
    Exit;
  var Lines := TStringList.Create;
  try
    Lines.LoadFromFile(SchemaFile, TEncoding.UTF8);
    Result := ParseJsonObject(Lines.Text);
  finally
    Lines.Free;
  end;
end;

function SchemaClass(ASchema: TJsonObject; const AName: string): TJsonObject;
begin
  Result := nil;
  if AName <> '' then
    Result := JObject(JObject(ASchema, 'classes'), AName);
end;

function SchemaProp(ASchema: TJsonObject; const AClassName, AProp: string): TJsonObject;
begin
  Result := nil;
  var Props := JArray(SchemaClass(ASchema, AClassName), 'props');
  if Props <> nil then
    for var Index := 0 to Props.Count - 1 do
      if SameText(JStr(Props.O[Index], 'name'), AProp) then
        Exit(Props.O[Index]);
end;

{ is AClass one of the forms? }
function IsFormClass(ASchema: TJsonObject; const AClass: string): Boolean;
begin
  Result := False;
  var Forms := JArray(ASchema, 'forms');
  if Forms <> nil then
    for var Index := 0 to Forms.Count - 1 do
      if SameText(JStr(Forms.O[Index], 'class'), AClass) then
        Exit(True);
end;

{ the class of a component field of the form class (an inherited block) }
function FieldClass(ASchema: TJsonObject; const AFormClass, AField: string): string;
begin
  Result := '';
  var Forms := JArray(ASchema, 'forms');
  if Forms = nil then
    Exit;
  for var Index := 0 to Forms.Count - 1 do
  begin
    var Form := Forms.O[Index];
    if SameText(JStr(Form, 'class'), AFormClass) and (JObject(Form, 'fields') <> nil) then
      Exit(JStr(JObject(Form, 'fields'), AField));
  end;
end;

function IsIdentChar(C: Char): Boolean;
begin
  Result := C in ['A'..'Z', 'a'..'z', '0'..'9', '_'];
end;

{ The classes of the blocks open before the text's end (innermost last; ''
  where not known, '[' for a [ ] list); ARoot gets the form's class.
  Strings and comments are skipped. }
function OpenBlocks(const AText: string; ASchema: TJsonObject; out ARoot: string): TStringList;
begin
  Result := TStringList.Create;
  ARoot := '';
  var Recent := TStringList.Create;   // the tokens since the last brace
  try
    var Index := 1;
    while Index <= Length(AText) do
    begin
      var Ch := AText[Index];
      if (Ch = '/') and (Index < Length(AText)) and (AText[Index + 1] = '/') then
      begin
        while (Index <= Length(AText)) and (AText[Index] <> #10) do
          Inc(Index);
        Continue;
      end;
      if (Ch = '/') and (Index < Length(AText)) and (AText[Index + 1] = '*') then
      begin
        var Close := Pos('*/', AText, Index + 2);
        Index := if Close = 0 then Length(AText) + 1 else Close + 2;
        Continue;
      end;
      if Ch = '"' then
      begin
        if Copy(AText, Index, 3) = '"""' then
        begin
          var Close := Pos('"""', AText, Index + 3);
          Index := if Close = 0 then Length(AText) + 1 else Close + 3;
        end
        else
        begin
          Inc(Index);
          while (Index <= Length(AText)) and not (AText[Index] in ['"', #10]) do
            Inc(Index, if AText[Index] = '\' then 2 else 1);
          Inc(Index);
        end;
        Recent.Add('"');
        Continue;
      end;
      if IsIdentChar(Ch) then
      begin
        var Start := Index;
        while (Index <= Length(AText)) and IsIdentChar(AText[Index]) do
          Inc(Index);
        Recent.Add(Copy(AText, Start, Index - Start));
        Continue;
      end;
      case Ch of
        '{':
          begin
            var Count := Recent.Count;
            var Opened := '';
            if (Count >= 3) and (Recent[Count - 2] = 'extends') then
              Opened := Recent[Count - 3]
            else if (Count >= 3) and (Recent[Count - 2] = ':') then
              Opened := Recent[Count - 1]
            else if (Count >= 2) and (Recent[Count - 2] = 'inherited') then
              Opened := FieldClass(ASchema, ARoot, Recent[Count - 1])
            else if (Count >= 2) and (Recent[Count - 1] = '=') and (Result.Count > 0) then
            begin
              var Prop := SchemaProp(ASchema, Result[Result.Count - 1], Recent[Count - 2]);
              if Assigned(Prop) then
                Opened := JStr(Prop, 'class');
            end;
            if (Result.Count = 0) and (ARoot = '') then
              ARoot := Opened;
            Result.Add(Opened);
            Recent.Clear;
          end;
        '}':
          begin
            if (Result.Count > 0) and (Result[Result.Count - 1] <> '[') then
              Result.Delete(Result.Count - 1);
            Recent.Clear;
          end;
        '[':
          begin
            Result.Add('[');
            Recent.Clear;
          end;
        ']':
          begin
            if (Result.Count > 0) and (Result[Result.Count - 1] = '[') then
              Result.Delete(Result.Count - 1);
            Recent.Clear;
          end;
        ':', '=':
          Recent.Add(Ch);
        #10:
          { a property's value ends with its line: what follows is not "Name =" any more }
          if (Recent.Count > 0) and (Recent[Recent.Count - 1] <> ':') and (Recent[Recent.Count - 1] <> '=') then
            Recent.Clear;
      end;
      Inc(Index);
    end;
  finally
    Recent.Free;
  end;
end;

function Item(const ALabel: string; AKind: Integer; const ADetail: string): TJsonObject;
begin
  Result := JsonObjectOf(['label', ALabel, 'kind', AKind, 'detail', ADetail]);
end;

const
  KindValue = 12;
  KindClass = 7;
  KindProperty = 10;
  KindEnumMember = 20;
  KindReference = 18;
  KindSnippet = 15;

function Completion(AParams: TJsonObject): TJsonObject;
begin
  var Items := TJsonArray.Create;
  Result := JsonObjectOf(['isIncomplete', False, 'items', Items]);
  var Uri := JStr(JObject(AParams, 'textDocument'), 'uri');
  if not SameText(ExtractFileExt(UriToPath(Uri)), '.form') then
    Exit;
  var Schema := LoadSchema(UriToPath(Uri));
  if Schema = nil then
    Exit;
  try
    var Text := DocText(Uri).Replace(#13, '');
    var LineIndex := JInt(JObject(AParams, 'position'), 'line', 0);
    var Column := JInt(JObject(AParams, 'position'), 'character', 0);
    var Lines := Text.Split([#10]);
    if LineIndex > High(Lines) then
      Exit;
    var Before := '';
    for var Index := 0 to LineIndex - 1 do
      Before := Before + Lines[Index] + #10;
    var LinePrefix := Copy(Lines[LineIndex], 1, Column);
    var Root: string;
    var Blocks := OpenBlocks(Before + LinePrefix, Schema, Root);
    try
      var Current := if Blocks.Count > 0 then Blocks[Blocks.Count - 1] else '';
      var Trimmed := Trim(LinePrefix);
      var Equals := Pos('=', Trimmed);
      var Colon := Pos(':', Trimmed);
      if Equals > 0 then
      begin
        { a value: Name = | ; inside a set: Name = [a, | }
        var PropName := Trim(Copy(Trimmed, 1, Equals - 1));
        var Owner := Current;
        if Current = '[' then
          Owner := if Blocks.Count > 1 then Blocks[Blocks.Count - 2] else '';
        var Prop := SchemaProp(Schema, Owner, PropName);
        if Prop = nil then
          Exit;
        var Kind := JStr(Prop, 'kind');
        if (Kind = 'enum') or (Kind = 'set') then
        begin
          var Values := JArray(Prop, 'values');
          if Values <> nil then
            for var Index := 0 to Values.Count - 1 do
              Items.Add(Item(Values.S[Index], KindEnumMember, PropName));
        end
        else if Kind = 'boolean' then
        begin
          Items.Add(Item('true', KindValue, PropName));
          Items.Add(Item('false', KindValue, PropName));
        end
        else if Kind = 'reference' then
        begin
          { the components of this form file: "Name: Type {" }
          for var Line in Lines do
          begin
            var Declaration := Trim(Line);
            var DeclColon := Pos(':', Declaration);
            if (DeclColon > 1) and Declaration.EndsWith('{') and not Declaration.StartsWith('form ') then
              Items.Add(Item(Trim(Copy(Declaration, 1, DeclColon - 1)), KindReference,
                Trim(Copy(Declaration, DeclColon + 1, Length(Declaration) - DeclColon - 1))));
          end;
        end
        else if (Kind = 'picture') or (Kind = 'lines') or (Kind = 'text') then
          Items.Add(Item('file("")', KindSnippet, 'a ' + Kind + ' from a file beside the form'));
      end
      else if Colon > 0 then
      begin
        { a new component: Name: | }
        var Classes := JObject(Schema, 'classes');
        if Classes <> nil then
          for var Index := 0 to Classes.Count - 1 do
          begin
            var ClassInfo := JObject(Classes, Classes.Names[Index]);
            { a form is not placed on another form }
            if (ClassInfo <> nil) and ClassInfo.B['component'] and not IsFormClass(Schema, Classes.Names[Index]) then
              Items.Add(Item(Classes.Names[Index], KindClass, JStr(ClassInfo, 'parent')));
          end;
      end
      else if (Current <> '') and (Current <> '[') then
      begin
        { a property of the block's class }
        var ClassInfo := SchemaClass(Schema, Current);
        if ClassInfo = nil then
          Exit;
        var Props := JArray(ClassInfo, 'props');
        var HasBounds := 0;
        if Props <> nil then
          for var Index := 0 to Props.Count - 1 do
          begin
            var Prop := Props.O[Index];
            var PropName := JStr(Prop, 'name');
            if SameText(PropName, 'Name') then
              Continue;
            if SameText(PropName, 'Left') or SameText(PropName, 'Top') or SameText(PropName, 'Width') or
              SameText(PropName, 'Height') then
              Inc(HasBounds);
            Items.Add(Item(PropName, KindProperty, JStr(Prop, 'kind') +
              (if JStr(Prop, 'class') <> '' then ' ' + JStr(Prop, 'class') else '')));
          end;
        if HasBounds = 4 then
          Items.Add(Item('Bounds', KindProperty, '(left, top, width, height)'));
      end;
    finally
      Blocks.Free;
    end;
  finally
    Schema.Free;
  end;
end;

{ ---- go to definition in form files: an event's handler in the unit, a
  referenced component's declaration in the form file ---- }

function LocationJson(const APath: string; ALine, AColumn: Integer): TJsonObject;
begin
  var Position := JsonObjectOf(['line', ALine, 'character', AColumn]);
  Result := JsonObjectOf(['uri', PathToUri(APath), 'range', JsonObjectOf(['start', Position, 'end', Position.Clone])]);
end;

{ "procedure TClass.AMethod" in the units a form's class and its base forms' may be in (LumiFormBases), for AClass and
  its ancestors }
function FindHandler(ASchema: TJsonObject; const AFormFile, AClass, AMethod: string): TJsonObject;
begin
  Result := nil;
  var Candidates := TStringList.Create;
  var Lines := TStringList.Create;
  try
    var Current := AClass;
    while (Current <> '') and (Candidates.IndexOf(Current) < 0) do
    begin
      Candidates.Add(Current);
      var ClassInfo := SchemaClass(ASchema, Current);
      Current := if Assigned(ClassInfo) then JStr(ClassInfo, 'parent') else '';
    end;
    for var Folder in FormFoldersOf(AFormFile) do
    begin
      var Search: TSearchRec;
      if FindFirst(Folder + '*.pas', faAnyFile, Search) <> 0 then
        Continue;
      try
        repeat
          var UnitPath := Folder + Search.Name;
          Lines.LoadFromFile(UnitPath, TEncoding.UTF8);
          for var LineIndex := 0 to Lines.Count - 1 do
          begin
            var Line := Trim(Lines[LineIndex]);
            if not (Line.StartsWith('procedure ', True) or Line.StartsWith('function ', True)) then
              Continue;
            for var Candidate in Candidates do
            begin
              var Wanted := Candidate + '.' + AMethod;
              var At := Pos(LowerCase(Wanted), LowerCase(Line));
              if (At > 0) and ((At + Length(Wanted) > Length(Line)) or not IsIdentChar(Line[At + Length(Wanted)])) then
                Exit(LocationJson(UnitPath, LineIndex, Pos(LowerCase(Wanted), LowerCase(Lines[LineIndex])) - 1));
            end;
          end;
        until FindNext(Search) <> 0;
      finally
        FindClose(Search);
      end;
    end;
  finally
    Lines.Free;
    Candidates.Free;
  end;
end;

{ the place (nil: none, null) }
function Definition(AParams: TJsonObject): TJsonObject;
begin
  Result := nil;
  var Uri := JStr(JObject(AParams, 'textDocument'), 'uri');
  var Path := UriToPath(Uri);
  if not SameText(ExtractFileExt(Path), '.form') then
    Exit;
  var Schema := LoadSchema(Path);
  if Schema = nil then
    Exit;
  try
    var Lines := DocText(Uri).Replace(#13, '').Split([#10]);
    var LineIndex := JInt(JObject(AParams, 'position'), 'line', 0);
    if LineIndex > High(Lines) then
      Exit;
    { Name = Value: the word after = is what the cursor names }
    var Line := Lines[LineIndex];
    var Equals := Pos('=', Line);
    if Equals = 0 then
      Exit;
    var PropName := Trim(Copy(Line, 1, Equals - 1));
    var Value := Trim(Copy(Line, Equals + 1, MaxInt));
    if (Value = '') or not IsIdentChar(Value[1]) then
      Exit;
    var Before := '';
    for var Index := 0 to LineIndex - 1 do
      Before := Before + Lines[Index] + #10;
    var Root: string;
    var Blocks := OpenBlocks(Before, Schema, Root);
    try
      var Owner := if Blocks.Count > 0 then Blocks[Blocks.Count - 1] else '';
      var Prop := SchemaProp(Schema, Owner, PropName);
      if Prop = nil then
        Exit;
      if JStr(Prop, 'kind') = 'event' then
      begin
        Result := FindHandler(Schema, Path, Root, Value);
      end
      else if JStr(Prop, 'kind') = 'reference' then
        for var Index := 0 to High(Lines) do
        begin
          var Declaration := TrimLeft(Lines[Index]);
          if Declaration.StartsWith(Value) and (Length(Declaration) > Length(Value)) and
            (Trim(Copy(Declaration, Length(Value) + 1, MaxInt)).StartsWith(':')) then
            Exit(LocationJson(Path, Index, Length(Lines[Index]) - Length(Declaration)));
        end;
    finally
      Blocks.Free;
    end;
  finally
    Schema.Free;
  end;
end;

{ ---- dispatch ---- }

var
  Msg: TJsonObject;
  Method: string;
  Caps: TJsonObject;
  ShutdownRequested: Boolean;
  Doc: TJsonObject;
begin
  StdIn := THandleStream.Create(GetStdHandle(STD_INPUT_HANDLE));
  StdOut := THandleStream.Create(GetStdHandle(STD_OUTPUT_HANDLE));
  Published := TStringList.Create;
  Docs := TStringList.Create;
  Docs.OwnsObjects := True;
  LumiExe := ExtractFilePath(ParamStr(0)) + 'lumi.exe';
  try
    while ReadMessage(Msg) do
    try
      Method := JStr(Msg, 'method');
      if Method = 'initialize' then
      begin
        { full text on change: completion reads the editor's text }
        Caps := JsonObjectOf([
          'textDocumentSync', JsonObjectOf(['openClose', True, 'change', 1, 'save', JsonObjectOf(['includeText', False])]),
          'definitionProvider', True,
          'completionProvider', JsonObjectOf(['triggerCharacters', JsonArrayOf([' ', '=', ':', '[', ','])]),
          'codeActionProvider', JsonObjectOf(['codeActionKinds', JsonArrayOf(['quickfix'])])]);
        Reply(Msg, JsonObjectOf(['capabilities', Caps, 'serverInfo', JsonObjectOf(['name', 'lumilsp', 'version', '0.1'])]));
      end
      else if Method = 'shutdown' then
      begin
        ShutdownRequested := True;
        Reply(Msg, TJsonObject(nil));
      end
      else if Method = 'exit' then
        Break
      else if (Method = 'textDocument/didOpen') or (Method = 'textDocument/didSave') then
      begin
        Doc := JObject(JObject(Msg, 'params'), 'textDocument');
        if Assigned(Doc) and (Doc.Types['text'] = jdtString) then
          SetDocText(JStr(Doc, 'uri'), JStr(Doc, 'text'));
        if Assigned(Doc) then
          PublishFor(UriToPath(JStr(Doc, 'uri')));
      end
      else if Method = 'textDocument/didChange' then
      begin
        Doc := JObject(JObject(Msg, 'params'), 'textDocument');
        var Changes := JArray(JObject(Msg, 'params'), 'contentChanges');
        if Assigned(Doc) and Assigned(Changes) and (Changes.Count > 0) then
          SetDocText(JStr(Doc, 'uri'), JStr(Changes.O[Changes.Count - 1], 'text'));
      end
      else if Method = 'textDocument/didClose' then
      begin
        Doc := JObject(JObject(Msg, 'params'), 'textDocument');
        if Assigned(Doc) and (Docs.IndexOf(JStr(Doc, 'uri')) >= 0) then
          Docs.Delete(Docs.IndexOf(JStr(Doc, 'uri')));
      end
      else if Method = 'textDocument/definition' then
        Reply(Msg, Definition(JObject(Msg, 'params')))
      else if Method = 'textDocument/completion' then
        Reply(Msg, Completion(JObject(Msg, 'params')))
      else if Method = 'textDocument/codeAction' then
        Reply(Msg, CodeActions(JObject(Msg, 'params')))
      else if Msg.Contains('id') then
        Reply(Msg, TJsonObject(nil));
    finally
      Msg.Free;
    end;
  finally
    Published.Free;
    StdOut.Free;
    StdIn.Free;
  end;
  if ShutdownRequested then Halt(0) else Halt(1);
end.
