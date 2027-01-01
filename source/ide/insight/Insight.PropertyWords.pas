unit Insight.PropertyWords;

{ The completion inside a property's declaration: the words it can go on with (read, write, stored, default, nodefault;
  readonly, writeonly and override after its semicolon), and what stored and default can be given. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  { pwNone: not such a place, the ordinary completion is for it. pwValues: a value of the property's type, which the
    caller adds the names of when it is an enumeration }
  TPropertyWordsPlace = (pwNone, pwWords, pwStored, pwValues);

{ what fits at the column AColumn (the characters before the caret) of the line ALine (from 0) of ASource, each
  'word|its type'; ATypeName is the property's type, '' when it is not known there. What fits best comes first }
function PropertyWords(const ASource: string; ALine, AColumn: Integer; out APlace: TPropertyWordsPlace;
  out ATypeName: string): TArray<string>;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Insight.Lexer,
  Insight.Outline;
{$ENDREGION}

const
  { far enough for a declaration on several lines, without the whole file }
  LINES_BEFORE = 40;

{ the innermost class or record the line ALine (from 1) is in; nil outside one }
function StructureAt(AOutline: TOutline; ALine: Integer): TOutlineNode;
begin
  Result := nil;
  for var Node in AOutline.Types do
    if (Node.Kind in [okClass, okRecord, okInterface]) and (Node.Line <= ALine) and (Node.EndLine >= ALine) and
      ((Result = nil) or (Node.Line >= Result.Line)) then
      Result := Node;
end;

{ the index of the word AWord in ATokens at the level of the declaration, AFrom and after; -1 without it }
function WordAt(const ATokens: TArray<TToken>; AFrom: Integer; const AWord: string): Integer;
begin
  for var I := AFrom to High(ATokens) do
    if ATokens[I].IsWord(AWord) then
      Exit(I);
  Result := -1;
end;

function IsBoolean(const AType: string): Boolean;
begin
  Result := SameText(AType, 'Boolean') or SameText(AType, 'System.Boolean');
end;

{ True, False, and the class's Boolean fields and functions without parameters; Is<Name>Stored before the others }
function StoredWords(AClass: TOutlineNode; const AName: string): TArray<string>;
begin
  Result := nil;
  if AClass <> nil then
    for var I := 0 to AClass.Count - 1 do
    begin
      var Member := AClass[I];
      var Fits := (Member.Kind = okField) and IsBoolean(Member.Detail) or
        (Member.Kind = okMethod) and Member.Detail.StartsWith(':') and
        IsBoolean(Member.Detail.Substring(1).Split([';'])[0].Trim);
      if not Fits or Member.IsClassMember then
        Continue;
      if SameText(Member.Name, 'Is' + AName + 'Stored') then
        Result := [Member.Name + '|Boolean'] + Result
      else
        Result := Result + [Member.Name + '|Boolean'];
    end;
  Result := Result + ['False|Boolean', 'True|Boolean'];
end;

function PropertyWords(const ASource: string; ALine, AColumn: Integer; out APlace: TPropertyWordsPlace;
  out ATypeName: string): TArray<string>;
begin
  Result := nil;
  APlace := pwNone;
  ATypeName := '';
  var Lines := ASource.Replace(#13#10, #10).Split([#10]);
  if (ALine < 0) or (ALine > High(Lines)) then
    Exit;

  { the text before the word being typed }
  var Before := Copy(Lines[ALine], 1, AColumn);
  var WordStart := Length(Before);
  while (WordStart > 0) and CharInSet(Before[WordStart], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
    Dec(WordStart);
  Before := Copy(Before, 1, WordStart);
  { a word right after another sign is no new one: "F.", "'a" }
  if (Before = '') and (ALine = 0) or (Before <> '') and not CharInSet(Before[Length(Before)], [' ', #9, ']', ';']) then
    Exit;
  var Text := string.Join(#10, Copy(Lines, Max(0, ALine - LINES_BEFORE), Min(ALine, LINES_BEFORE))) + #10 + Before;
  var Tokens := Tokenize(Text);
  var Count := Length(Tokens);
  while (Count > 0) and (Tokens[Count - 1].Kind = tkEnd) do
    Dec(Count);
  SetLength(Tokens, Count);
  if Count < 2 then
    Exit;

  { the declaration: from its property to the caret, or to the semicolon just before it on the same line }
  var Ended := Tokens[Count - 1].IsWord(';');
  var First := Count - 1;
  if Ended then
    Dec(First);
  var Depth := 0;
  while (First >= 0) and not Tokens[First].IsWord('property') do
  begin
    if Tokens[First].IsWord(']') then
      Inc(Depth)
    else if Tokens[First].IsWord('[') then
      Dec(Depth)
    else if Tokens[First].IsWord(';') and (Depth = 0) then
      Exit;
    { inside the brackets: the parameters, a set }
    if Depth < 0 then
      Exit;
    Dec(First);
  end;
  if (First < 0) or (First + 1 > High(Tokens)) or (Tokens[First + 1].Kind <> tkIdentifier) then
    Exit;
  var Name := Tokens[First + 1].Text;
  var Last := Tokens[High(Tokens)];
  var AfterName := First + 2;
  var HasParameters := (AfterName <= High(Tokens)) and Tokens[AfterName].IsWord('[');
  if HasParameters then
    while (AfterName < High(Tokens)) and not Tokens[AfterName].IsWord(']') do
      Inc(AfterName);

  var Read := WordAt(Tokens, AfterName, 'read');
  var Write := WordAt(Tokens, AfterName, 'write');
  var Stored := WordAt(Tokens, AfterName, 'stored');
  var Default := Max(WordAt(Tokens, AfterName, 'default'), WordAt(Tokens, AfterName, 'nodefault'));

  if Ended then
  begin
    if Last.Line <> Min(ALine, LINES_BEFORE) + 1 then
      Exit;
    APlace := pwWords;
    if HasParameters then
      Exit(['default|']);
    if (Read < 0) and (Write < 0) then
      Result := ['readonly|', 'writeonly|'];
    { a property without its type can be the inherited one }
    if WordAt(Tokens, AfterName, ':') < 0 then
      Result := Result + ['override|'];
    if Result = nil then
      APlace := pwNone;
    Exit;
  end;

  var Outline := ParseOutline(ASource);
  try
    var Owner := StructureAt(Outline, ALine + 1);
    { the type written, or the one of the field of its name }
    var Colon := WordAt(Tokens, AfterName, ':');
    if (Colon > 0) and (Colon < High(Tokens)) then
    begin
      var At := Colon + 1;
      while (At <= High(Tokens)) and not (Tokens[At].IsWord('read') or Tokens[At].IsWord('write') or Tokens[At].IsWord('index') or
        Tokens[At].IsWord('stored') or Tokens[At].IsWord('default') or Tokens[At].IsWord('nodefault') or
        Tokens[At].IsWord('=') or Tokens[At].IsWord(':=')) do
      begin
        ATypeName := ATypeName + Tokens[At].Text;
        Inc(At);
      end;
    end
    else if (Colon < 0) and (Owner <> nil) then
      for var I := 0 to Owner.Count - 1 do
        if (Owner[I].Kind = okField) and SameText(Owner[I].Name, 'F' + Name) then
          ATypeName := Owner[I].Detail;

    if Last.IsWord('stored') then
    begin
      APlace := pwStored;
      Exit(StoredWords(Owner, Name));
    end;
    if Last.IsWord('default') then
    begin
      APlace := pwValues;
      if IsBoolean(ATypeName) then
        Result := ['True|Boolean', 'False|Boolean'];
      Exit;
    end;
    { a name or a type is still to come }
    if Last.IsWord('read') or Last.IsWord('write') or Last.IsWord('index') or Last.IsWord('implements') or
      not ((Last.Kind in [tkIdentifier, tkNumber, tkString]) or Last.IsWord(']') or Last.IsWord('>') or Last.IsWord(')')) then
      Exit;

    { in the order the compiler takes them: what comes before a word already there is left out }
    APlace := pwWords;
    if (Read < 0) and (Write < 0) and (Stored < 0) and (Default < 0) then
      Result := Result + ['read|'];
    if (Write < 0) and (Stored < 0) and (Default < 0) then
      Result := Result + ['write|'];
    if (Stored < 0) and (Default < 0) and ((Owner = nil) or (Owner.Kind = okClass)) then
      Result := Result + ['stored|'];
    if (Default < 0) and not HasParameters and ((Owner = nil) or (Owner.Kind = okClass)) then
      Result := Result + ['default|', 'nodefault|'];
    if Result = nil then
      APlace := pwNone;
  finally
    Outline.Free;
  end;
end;

end.
