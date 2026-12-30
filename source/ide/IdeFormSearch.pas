unit IdeFormSearch;

{ Search > Find in Forms and Replace in Forms (d7studio's): the components of form files found by their class (with
  its descendants), name and properties, and changed - a property set or removed, the class replaced, the components
  renamed by a pattern - as line edits for the Refactorings view's preview. The form files are read as text
  (an object line "Name: TClass" opening a block, "Property = value" lines, the closing line); nothing here knows
  the screen. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.RegularExpressions, IdeTypes;
{$ENDREGION}

type
  TFormValueMode = (fvContains, fvWhole, fvRegex);

  TFormProperty = record
    Name, Value: string;
    { its line, from 0; a value over several lines (a list, a text between triple quotes): the first and the last }
    Line0, EndLine0: Integer;
  end;

  TFormObject = record
    Name, ClassName: string;
    Line0, EndLine0: Integer;
    { the object line's indentation (its properties are two spaces in) }
    Indent: string;
    { its own properties, a group's as "Font.Size" }
    Properties: TArray<TFormProperty>;
    { its groups (Font opening a block): their first and last lines }
    Groups: TArray<TFormProperty>;
  end;

  TFormQuery = record
    { '' any; Descendants: the class or one derived from it (IsClass decides) }
    ClassName: string;
    Descendants: Boolean;
    { a name pattern ('*' and '?'), '' any }
    NamePattern: string;
    { a property ('' none asked) and what its value has: Value '' - the property is there }
    PropertyName, Value: string;
    Mode: TFormValueMode;
    CaseSensitive: Boolean;
  end;

  TFormHit = record
    FileName: string;
    Line0: Integer;
    Component, ClassName, PropertyName, Value: string;
  end;

  { does AClass derive from (or is) AWanted; nil: the names compared }
  TFormClassTest = reference to function(const AClass, AWanted: string): Boolean;
  { the unit of a class ('' not known) and whether it has a published property }
  TFormClassUnit = reference to function(const AClass: string): string;
  TFormClassHas = reference to function(const AClass, AProperty: string): Boolean;

  TFormReplaceKind = (frSetProperty, frRemoveProperty, frReplaceClass, frRename);

  TFormReplace = record
    Kind: TFormReplaceKind;
    { frSetProperty: the property and its value as the form file writes it ("Caption = ..." - "\"OK\"", 10, True) }
    PropertyName, Value: string;
    { frReplaceClass }
    NewClass: string;
    { frRename: 'Edit*' to 'ed*' }
    FromPattern, ToPattern: string;
  end;

{ the objects of a form file's lines }
function ParseFormObjects(const ALines: TArray<string>): TArray<TFormObject>;
{ '*' any run, '?' one character; case ignored }
function WildcardMatch(const APattern, AText: string): Boolean;
{ AName renamed by the patterns ('Edit*' to 'ed*': Edit1 to ed1); '' when it does not match }
function RenamedByPattern(const AFrom, ATo, AName: string): string;
{ a form value without its quotes ("OK" to OK) }
function UnquotedValue(const AValue: string): string;
{ the hits of one form file's lines }
function FindInFormLines(const AFileName: string; const ALines: TArray<string>; const AQuery: TFormQuery;
  const AIsClass: TFormClassTest): TArray<TFormHit>;

type
  { the files' lines being changed: an edit is a line's new text (several lines joined by a line break: lines put
    in after it; #0: the line taken out) }
  TFormEditBuffer = class
  private
    FFiles: TStringList;
    FOriginal, FChanged: TArray<TArray<string>>;
    function IndexOf(const AFileName: string): Integer;
  public
    { the text of a file (the open editor's, else the disk's) }
    ReadText: TFunc<string, string>;
    constructor Create;
    destructor Destroy; override;
    function Lines(const AFileName: string): TArray<string>;
    function Line(const AFileName: string; ALine0: Integer): string;
    procedure SetLine(const AFileName: string; ALine0: Integer; const AText: string);
    { a property's lines, all of them, as AText (DeletedLine: taken out) }
    procedure SetProperty(const AFileName: string; const AProperty: TFormProperty; const AText: string);
    { the changed lines, a file after another, for the preview }
    function Edits: TArray<TPendingEdit>;
  end;

{ the replace on the hits: the form files' lines, the forms' units (a field's class, the uses clause, a renamed
  component's name in the code), the names other forms give a renamed component; ANames: the components the
  replace renamed (old=new) }
procedure ReplaceInForms(ABuffer: TFormEditBuffer; const AHits: TArray<TFormHit>; const AReplace: TFormReplace;
  const AOtherForms: TArray<string>; const AClassUnit: TFormClassUnit; const AClassHas: TFormClassHas;
  ANames: TStrings);

const
  { an edit's NewText that takes the line out }
  DeletedLine = #0;

implementation

function WildcardMatch(const APattern, AText: string): Boolean;
begin
  if APattern = '' then
    Exit(True);
  var Expression := '^' + TRegEx.Escape(APattern).Replace('\*', '.*').Replace('\?', '.') + '$';
  Result := TRegEx.IsMatch(AText, Expression, [roIgnoreCase]);
end;

function RenamedByPattern(const AFrom, ATo, AName: string): string;
begin
  Result := '';
  var Star := Pos('*', AFrom);
  if Star = 0 then
    Exit(if SameText(AFrom, AName) then ATo else '');
  var Head := Copy(AFrom, 1, Star - 1);
  var Tail := Copy(AFrom, Star + 1, MaxInt);
  if (Length(AName) < Length(Head) + Length(Tail)) or not SameText(Copy(AName, 1, Length(Head)), Head) or
    not SameText(Copy(AName, Length(AName) - Length(Tail) + 1, MaxInt), Tail) then
    Exit;
  var Middle := Copy(AName, Length(Head) + 1, Length(AName) - Length(Head) - Length(Tail));
  Result := ATo.Replace('*', Middle);
end;

function UnquotedValue(const AValue: string): string;
begin
  Result := Trim(AValue);
  if (Length(Result) >= 2) and (Result[1] = '"') and (Result[Length(Result)] = '"') then
    Result := Copy(Result, 2, Length(Result) - 2).Replace('\"', '"');
end;

{ the line a value ends on, that begins after the '=' of line ALine0: a list, a block or a text between triple quotes
  may go over several }
function ValueEnd(const ALines: TArray<string>; ALine0: Integer): Integer;
begin
  Result := ALine0;
  var Depth := 0;
  var InBlockText := False;
  var From := Pos('=', ALines[ALine0]) + 1;
  while True do
  begin
    var Text := ALines[Result];
    var InText := False;
    var At := From;
    while At <= Length(Text) do
    begin
      if not InText and (Copy(Text, At, 3) = '"""') then
      begin
        InBlockText := not InBlockText;
        Inc(At, 3);
        Continue;
      end;
      if not InBlockText then
        if InText then
        begin
          if Text[At] = '\' then
            Inc(At)
          else if Text[At] = '"' then
            InText := False;
        end
        else if Copy(Text, At, 2) = '//' then
          Break
        else if Text[At] = '"' then
          InText := True
        else if CharInSet(Text[At], ['(', '[', '{']) then
          Inc(Depth)
        else if CharInSet(Text[At], [')', ']', '}']) then
          Dec(Depth);
      Inc(At);
    end;
    if (not InBlockText and (Depth <= 0)) or (Result >= High(ALines)) then
      Exit;
    Inc(Result);
    From := 1;
  end;
end;

function ParseFormObjects(const ALines: TArray<string>): TArray<TFormObject>;
const
  ObjectLine = '^(\s*)(?:(?:form|inline|inherited)\s+)?([A-Za-z_]\w*)\s*:\s*([A-Za-z_][\w.]*)\s*\{\s*$';
  PropertyLine = '^\s*([A-Za-z_][\w.]*)\s*=\s*(.*)$';
begin
  Result := nil;
  { the open blocks: an object's index, or -1 - a property group (Font opening a block) of the object below it, its name in
    Groups }
  var Blocks: TArray<Integer> := nil;
  var Groups: TArray<string> := nil;
  var Line0 := 0;
  while Line0 <= High(ALines) do
  begin
    var Text := ALines[Line0].TrimRight([#13]);
    var Trimmed := Trim(Text);
    var Found := TRegEx.Match(Text, ObjectLine);
    if Found.Success then
    begin
      var Item := Default(TFormObject);
      Item.Indent := Found.Groups[1].Value;
      Item.Name := Found.Groups[2].Value;
      Item.ClassName := Found.Groups[3].Value;
      Item.Line0 := Line0;
      Item.EndLine0 := Line0;
      Result := Result + [Item];
      Blocks := Blocks + [High(Result)];
      Groups := Groups + [''];
    end
    else if Trimmed = '}' then
    begin
      if Length(Blocks) > 0 then
      begin
        if Blocks[High(Blocks)] >= 0 then
          Result[Blocks[High(Blocks)]].EndLine0 := Line0;
        SetLength(Blocks, Length(Blocks) - 1);
        SetLength(Groups, Length(Groups) - 1);
      end;
    end
    else
    begin
      Found := TRegEx.Match(Text, PropertyLine);
      if Found.Success and (Length(Blocks) > 0) then
      begin
        { the object the property is of: the innermost open one }
        var Owner := -1;
        var Prefix := '';
        for var Level := High(Blocks) downto 0 do
          if Blocks[Level] >= 0 then
          begin
            Owner := Blocks[Level];
            Break;
          end
          else
            Prefix := Groups[Level] + '.' + Prefix;
        var Name := Prefix + Found.Groups[1].Value;
        var Value := Trim(Found.Groups[2].Value);
        if Value = '{' then
        begin
          Blocks := Blocks + [-1];
          Groups := Groups + [Found.Groups[1].Value];
          if Owner >= 0 then
          begin
            var Group := Default(TFormProperty);
            Group.Name := Name;
            Group.Line0 := Line0;
            Group.EndLine0 := ValueEnd(ALines, Line0);
            Result[Owner].Groups := Result[Owner].Groups + [Group];
          end;
        end
        else if Owner >= 0 then
        begin
          var Prop := Default(TFormProperty);
          Prop.Name := Name;
          Prop.Value := Value;
          Prop.Line0 := Line0;
          Prop.EndLine0 := ValueEnd(ALines, Line0);
          while Line0 < Prop.EndLine0 do
          begin
            Inc(Line0);
            Value := Value + ' ' + Trim(ALines[Line0]);
          end;
          { a text over several lines reads as one }
          if (Length(Value) >= 6) and Value.StartsWith('"""') and Value.EndsWith('"""') then
            Value := '"' + Trim(Copy(Value, 4, Length(Value) - 6)) + '"';
          Prop.Value := Value;
          Result[Owner].Properties := Result[Owner].Properties + [Prop];
        end;
      end;
    end;
    Inc(Line0);
  end;
end;

function ValueMatches(const AValue: string; const AQuery: TFormQuery): Boolean;
begin
  if AQuery.Value = '' then
    Exit(True);
  var Value := UnquotedValue(AValue);
  case AQuery.Mode of
    fvWhole:
      Result := if AQuery.CaseSensitive then Value = AQuery.Value else SameText(Value, AQuery.Value);
    fvRegex:
      begin
        { not an if expression of two sets: the compiler stops on it (docs\compiler-backlog.md) }
        var Options: TRegExOptions := [];
        if not AQuery.CaseSensitive then
          Options := [roIgnoreCase];
        Result := TRegEx.IsMatch(Value, AQuery.Value, Options);
      end;
  else
    Result := if AQuery.CaseSensitive then Pos(AQuery.Value, Value) > 0 else
      Pos(LowerCase(AQuery.Value), LowerCase(Value)) > 0;
  end;
end;

function FindInFormLines(const AFileName: string; const ALines: TArray<string>; const AQuery: TFormQuery;
  const AIsClass: TFormClassTest): TArray<TFormHit>;
begin
  Result := nil;
  for var Item in ParseFormObjects(ALines) do
  begin
    if AQuery.ClassName <> '' then
    begin
      var Wanted := SameText(Item.ClassName, AQuery.ClassName) or
        (AQuery.Descendants and Assigned(AIsClass) and AIsClass(Item.ClassName, AQuery.ClassName));
      if not Wanted then
        Continue;
    end;
    if not WildcardMatch(AQuery.NamePattern, Item.Name) then
      Continue;
    var Hit := Default(TFormHit);
    Hit.FileName := AFileName;
    Hit.Line0 := Item.Line0;
    Hit.Component := Item.Name;
    Hit.ClassName := Item.ClassName;
    if AQuery.PropertyName = '' then
    begin
      Result := Result + [Hit];
      Continue;
    end;
    for var Prop in Item.Properties do
      if WildcardMatch(AQuery.PropertyName, Prop.Name) and ValueMatches(Prop.Value, AQuery) then
      begin
        Hit.Line0 := Prop.Line0;
        Hit.PropertyName := Prop.Name;
        Hit.Value := Prop.Value;
        Result := Result + [Hit];
      end;
  end;
end;

{ TFormEditBuffer }

constructor TFormEditBuffer.Create;
begin
  inherited Create;
  FFiles := TStringList.Create;
end;

destructor TFormEditBuffer.Destroy;
begin
  FFiles.Free;
  inherited;
end;

function TFormEditBuffer.IndexOf(const AFileName: string): Integer;
begin
  for var Index := 0 to FFiles.Count - 1 do
    if SameText(FFiles[Index], AFileName) then
      Exit(Index);
  var Content := '';
  if Assigned(ReadText) then
    Content := ReadText(AFileName)
  else if FileExists(AFileName) then
  begin
    var Loaded := TStringList.Create;
    try
      Loaded.LoadFromFile(AFileName, TEncoding.UTF8);
      Content := Loaded.Text;
    finally
      Loaded.Free;
    end;
  end;
  var Lines := Content.Replace(#13, '').Split([#10]);
  { the text's last line break makes no line }
  if (Length(Lines) > 0) and (Lines[High(Lines)] = '') then
    SetLength(Lines, Length(Lines) - 1);
  FFiles.Add(AFileName);
  Result := FFiles.Count - 1;
  SetLength(FOriginal, FFiles.Count);
  SetLength(FChanged, FFiles.Count);
  FOriginal[Result] := Lines;
  FChanged[Result] := Copy(Lines);
end;

function TFormEditBuffer.Lines(const AFileName: string): TArray<string>;
begin
  { the index first: IndexOf may grow FChanged (an array read before the call would be the old one) }
  var Index := IndexOf(AFileName);
  Result := FChanged[Index];
end;

function TFormEditBuffer.Line(const AFileName: string; ALine0: Integer): string;
begin
  var Index := IndexOf(AFileName);
  Result := if (ALine0 >= 0) and (ALine0 <= High(FChanged[Index])) then FChanged[Index][ALine0] else '';
end;

procedure TFormEditBuffer.SetLine(const AFileName: string; ALine0: Integer; const AText: string);
begin
  var Index := IndexOf(AFileName);
  if (ALine0 >= 0) and (ALine0 <= High(FChanged[Index])) then
    FChanged[Index][ALine0] := AText;
end;

procedure TFormEditBuffer.SetProperty(const AFileName: string; const AProperty: TFormProperty; const AText: string);
begin
  SetLine(AFileName, AProperty.Line0, AText);
  for var I := AProperty.Line0 + 1 to AProperty.EndLine0 do
    SetLine(AFileName, I, DeletedLine);
end;

function TFormEditBuffer.Edits: TArray<TPendingEdit>;
begin
  Result := nil;
  for var Index := 0 to FFiles.Count - 1 do
    for var Line0 := 0 to High(FOriginal[Index]) do
      if FChanged[Index][Line0] <> FOriginal[Index][Line0] then
      begin
        var Edit := Default(TPendingEdit);
        Edit.FileName := FFiles[Index];
        Edit.Line0 := Line0;
        Edit.OldText := FOriginal[Index][Line0];
        Edit.NewText := FChanged[Index][Line0];
        Result := Result + [Edit];
      end;
end;

{ the whole word AName in AText replaced by ANew (not inside a string or after a dot of another name) }
function WordReplaced(const AText, AName, ANew: string): string;
begin
  Result := TRegEx.Replace(AText, '(?<![\w.])' + TRegEx.Escape(AName) + '(?!\w)', ANew, [roIgnoreCase]);
end;

{ the unit beside a form file (Form1.form: Form1.pas) }
function UnitOfForm(const AFormFile: string): string;
begin
  Result := ChangeFileExt(AFormFile, '.pas');
  if not FileExists(Result) then
    Result := '';
end;

{ AUnit added to the interface's uses clause of the unit's lines (nothing when it is there) }
procedure AddUses(ABuffer: TFormEditBuffer; const AUnitFile, AUnit: string);
begin
  if (AUnitFile = '') or (AUnit = '') then
    Exit;
  var Lines := ABuffer.Lines(AUnitFile);
  var InUses := False;
  for var Line0 := 0 to High(Lines) do
  begin
    var Text := Lines[Line0];
    if SameText(Trim(Text), 'implementation') then
      Exit;
    if not InUses and TRegEx.IsMatch(Text, '^\s*uses\b', [roIgnoreCase]) then
      InUses := True;
    if not InUses then
      Continue;
    if TRegEx.IsMatch(Text, '(?<![\w.])' + TRegEx.Escape(AUnit) + '(?![\w.])', [roIgnoreCase]) then
      Exit;
    var Semicolon := Text.LastIndexOf(';');
    if Semicolon >= 0 then
    begin
      ABuffer.SetLine(AUnitFile, Line0, Text.Substring(0, Semicolon) + ', ' + AUnit + Text.Substring(Semicolon));
      Exit;
    end;
  end;
end;

procedure ReplaceInForms(ABuffer: TFormEditBuffer; const AHits: TArray<TFormHit>; const AReplace: TFormReplace;
  const AOtherForms: TArray<string>; const AClassUnit: TFormClassUnit; const AClassHas: TFormClassHas;
  ANames: TStrings);
begin
  { each component once (a find with a property gives one hit a property) }
  var Done := TStringList.Create;
  try
    for var Hit in AHits do
    begin
      var Key := LowerCase(Hit.FileName + '|' + Hit.Component);
      if Done.IndexOf(Key) >= 0 then
        Continue;
      Done.Add(Key);
      var Objects := ParseFormObjects(ABuffer.Lines(Hit.FileName));
      var Found := -1;
      for var Index := 0 to High(Objects) do
        if SameText(Objects[Index].Name, Hit.Component) then
          Found := Index;
      if Found < 0 then
        Continue;
      var Item := Objects[Found];
      var PropertyIndent := Item.Indent + '  ';
      case AReplace.Kind of
        frSetProperty:
          begin
            { a property the class has not got is left alone }
            if Assigned(AClassHas) and not AClassHas(Item.ClassName, AReplace.PropertyName.Split(['.'])[0]) then
              Continue;
            var Existing := -1;
            for var Index := 0 to High(Item.Properties) do
              if SameText(Item.Properties[Index].Name, AReplace.PropertyName) then
                Existing := Index;
            if Existing >= 0 then
            begin
              var Text := ABuffer.Line(Hit.FileName, Item.Properties[Existing].Line0);
              ABuffer.SetProperty(Hit.FileName, Item.Properties[Existing], Copy(Text, 1, Pos('=', Text)) + ' ' +
                AReplace.Value);
            end
            else if Pos('.', AReplace.PropertyName) = 0 then
              { a new one under the object line (a group's own is not made) }
              ABuffer.SetLine(Hit.FileName, Item.Line0, ABuffer.Line(Hit.FileName, Item.Line0) + sLineBreak +
                PropertyIndent + AReplace.PropertyName + ' = ' + AReplace.Value);
          end;
        frRemoveProperty:
          for var Prop in Item.Properties do
            if SameText(Prop.Name, AReplace.PropertyName) then
              ABuffer.SetProperty(Hit.FileName, Prop, DeletedLine);
        frReplaceClass:
          begin
            var Text := ABuffer.Line(Hit.FileName, Item.Line0);
            ABuffer.SetLine(Hit.FileName, Item.Line0, TRegEx.Replace(Text, ':\s*' + TRegEx.Escape(Item.ClassName) + '\b',
              ': ' + AReplace.NewClass));
            { what the new class has not got is left out of the form }
            if Assigned(AClassHas) then
              for var Prop in Item.Properties + Item.Groups do
                if not AClassHas(AReplace.NewClass, Prop.Name.Split(['.'])[0]) then
                  ABuffer.SetProperty(Hit.FileName, Prop, DeletedLine);
            { the unit's field and uses clause follow }
            var UnitFile := UnitOfForm(Hit.FileName);
            if UnitFile <> '' then
            begin
              var Lines := ABuffer.Lines(UnitFile);
              for var Line0 := 0 to High(Lines) do
              begin
                var Field := TRegEx.Replace(Lines[Line0], '^(\s*' + TRegEx.Escape(Item.Name) + '\s*:\s*)' +
                  TRegEx.Escape(Item.ClassName) + '\s*;', '$1' + AReplace.NewClass + ';', [roIgnoreCase]);
                if Field <> Lines[Line0] then
                begin
                  ABuffer.SetLine(UnitFile, Line0, Field);
                  Break;
                end;
              end;
              if Assigned(AClassUnit) then
                AddUses(ABuffer, UnitFile, AClassUnit(AReplace.NewClass));
            end;
          end;
        frRename:
          begin
            var NewName := RenamedByPattern(AReplace.FromPattern, AReplace.ToPattern, Item.Name);
            if (NewName = '') or SameText(NewName, Item.Name) or not IsValidIdent(NewName) then
              Continue;
            ANames.Add(Item.Name + '=' + NewName);
            var Text := ABuffer.Line(Hit.FileName, Item.Line0);
            ABuffer.SetLine(Hit.FileName, Item.Line0, TRegEx.Replace(Text, '\b' + TRegEx.Escape(Item.Name) + '(\s*:)',
              NewName + '$1'));
            { the code of the form's unit: its field and every use of the name }
            var UnitFile := UnitOfForm(Hit.FileName);
            if UnitFile <> '' then
            begin
              var Lines := ABuffer.Lines(UnitFile);
              for var Line0 := 0 to High(Lines) do
              begin
                var Changed := WordReplaced(Lines[Line0], Item.Name, NewName);
                if Changed <> Lines[Line0] then
                  ABuffer.SetLine(UnitFile, Line0, Changed);
              end;
            end;
            { the form's and the other forms' values that name it (FocusControl = Edit1, DataSource = Customers) }
            for var FormFile in [Hit.FileName] + AOtherForms do
            begin
              var Lines := ABuffer.Lines(FormFile);
              for var Other in ParseFormObjects(Lines) do
                for var Prop in Other.Properties do
                begin
                  var Value := Trim(Prop.Value);
                  var Qualified := ChangeFileExt(ExtractFileName(Hit.FileName), '') + '.' + Item.Name;
                  if not SameText(Value, Item.Name) and not SameText(Value, Qualified) then
                    Continue;
                  var Line := ABuffer.Line(FormFile, Prop.Line0);
                  var Equals := Pos('=', Line);
                  var Named := if SameText(Value, Qualified) then ChangeFileExt(ExtractFileName(Hit.FileName), '') + '.' +
                    NewName else NewName;
                  ABuffer.SetLine(FormFile, Prop.Line0, Copy(Line, 1, Equals) + ' ' + Named);
                end;
            end;
          end;
      end;
    end;
  finally
    Done.Free;
  end;
end;

end.
