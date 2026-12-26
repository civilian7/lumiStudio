unit Data.Sql.ModifySql;

{ The INSERT, UPDATE and DELETE of a query made from its SELECT: the one table it reads, the columns it returns,
  the key that names a row. What a TQuery's SQLInsert, SQLUpdate and SQLDelete hold (:Column the new value,
  :OLD_Column the value read). Plain text: the designer shows it and lets it be changed. }

interface

type
  TModifySql = record
    Table: string;
    Insert: string;
    Update: string;
    Delete: string;
  end;

{ The table a SELECT reads: '' when it reads none or several (a join, a list of tables, a sub-query) }
function SelectTable(const ASelect: string): string;

{ The statements for ASelect with the columns AColumns it returns (what a run of it says) and the key AKeys. A key
  that is not known, or not whole among the columns, is not guessed: UPDATE and DELETE are left empty then, AReason
  says so. False, why in AReason: no single table, no columns }
function GenerateModifySql(const ASelect: string; const AColumns, AKeys: TArray<string>; out AResult: TModifySql;
  out AReason: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Character, System.Lang;
{$ENDREGION}

resourcestring
  SModifyNoTable = 'SELECT 가 테이블 하나만 읽어야 만들 수 있습니다';
  SModifyNoColumns = '열 이름을 알 수 없습니다 - 먼저 실행해 보세요';
  SModifyNoKey = '행 하나를 가리키는 열(기본 키나 NOT NULL 고유 색인)을 SELECT 에서 찾지 못해 UPDATE 와 DELETE 는 만들지 않았습니다. KeyFields 에 적어 주세요';

{ a name is written bare when it is plain, else in double quotes }
function NameInSql(const AName: string): string;
begin
  Result := AName;
  var LPlain := AName <> '';
  for var LChar in AName do
    if not (LChar.IsLetterOrDigit or (LChar = '_')) then
      LPlain := False;
  if not LPlain then
    Result := '"' + AName + '"';
end;

function ParamName(const AName: string): string;
begin
  { a name that cannot follow ':' bare is not made here: the user writes it }
  Result := ':' + AName;
end;

function SelectTable(const ASelect: string): string;
begin
  Result := '';
  var LText := ASelect;
  var LDepth := 0;
  var LInText := False;
  var I := 1;
  var LFrom := 0;
  while I <= Length(LText) do
  begin
    var LChar := LText[I];
    if LChar = '''' then
      LInText := not LInText
    else if not LInText then
    begin
      if LChar = '(' then
        Inc(LDepth)
      else if LChar = ')' then
        Dec(LDepth)
      else if (LDepth = 0) and LChar.IsLetter and ((I = 1) or not (LText[I - 1].IsLetterOrDigit or (LText[I - 1] = '_'))) then
      begin
        var LEnd := I;
        while (LEnd <= Length(LText)) and (LText[LEnd].IsLetterOrDigit or (LText[LEnd] = '_')) do
          Inc(LEnd);
        if SameText(Copy(LText, I, LEnd - I), 'FROM') then
        begin
          LFrom := LEnd;
          Break;
        end;
        I := LEnd - 1;
      end;
    end;
    Inc(I);
  end;
  if LFrom = 0 then
    Exit;

  { the name after FROM: a, a.b, "a", [a], `a` }
  I := LFrom;
  while (I <= Length(LText)) and LText[I].IsWhiteSpace do
    Inc(I);
  var LName := '';
  while I <= Length(LText) do
  begin
    var LChar := LText[I];
    if (LChar = '"') or (LChar = '`') or (LChar = '[') then
    begin
      var LClose := if LChar = '[' then ']' else LChar;
      var LEnd := I + 1;
      while (LEnd <= Length(LText)) and (LText[LEnd] <> LClose) do
        Inc(LEnd);
      LName := LName + Copy(LText, I, LEnd - I + 1);
      I := LEnd + 1;
    end
    else if LChar.IsLetterOrDigit or (LChar = '_') or (LChar = '.') then
    begin
      LName := LName + LChar;
      Inc(I);
    end
    else
      Break;
  end;
  if LName = '' then
    Exit;

  { what follows: an alias may; a comma or a JOIN means more tables }
  while (I <= Length(LText)) and LText[I].IsWhiteSpace do
    Inc(I);
  if (I <= Length(LText)) and (LText[I] = ',') then
    Exit;
  var LRest := UpperCase(Copy(LText, I, MaxInt));
  for var LWord in ['JOIN ', 'INNER ', 'LEFT ', 'RIGHT ', 'FULL ', 'CROSS ', 'NATURAL ', 'UNION'] do
    if LRest.StartsWith(LWord) then
      Exit;
  { an alias then a join: AS x JOIN, x JOIN }
  var LJoin := LRest.IndexOf(' JOIN ');
  if LJoin >= 0 then
    Exit;
  if LRest.Contains(' UNION ') then
    Exit;
  Result := LName;
end;

function GenerateModifySql(const ASelect: string; const AColumns, AKeys: TArray<string>; out AResult: TModifySql;
  out AReason: string): Boolean;
begin
  AResult := Default(TModifySql);
  AReason := '';
  Result := False;
  AResult.Table := SelectTable(ASelect);
  if AResult.Table = '' then
  begin
    AReason := SRes(@SModifyNoTable);
    Exit;
  end;
  if Length(AColumns) = 0 then
  begin
    AReason := SRes(@SModifyNoColumns);
    Exit;
  end;

  var LKeyFound := Length(AKeys) > 0;
  for var LKey in AKeys do
  begin
    var LFound := False;
    for var LColumn in AColumns do
      LFound := LFound or SameText(LColumn, LKey);
    LKeyFound := LKeyFound and LFound;
  end;

  var LNames := '';
  var LValues := '';
  var LSets := '';
  for var LColumn in AColumns do
  begin
    var LIsKey := False;
    for var LKey in AKeys do
      if SameText(LKey, LColumn) then
        LIsKey := True;
    if LNames <> '' then
    begin
      LNames := LNames + ', ';
      LValues := LValues + ', ';
    end;
    LNames := LNames + NameInSql(LColumn);
    LValues := LValues + ParamName(LColumn);
    if not LIsKey then
    begin
      if LSets <> '' then
        LSets := LSets + ',' + sLineBreak + '       ';
      LSets := LSets + NameInSql(LColumn) + ' = ' + ParamName(LColumn);
    end;
  end;

  AResult.Insert := 'INSERT INTO ' + AResult.Table + sLineBreak + '  (' + LNames + ')' + sLineBreak + 'VALUES' + sLineBreak +
    '  (' + LValues + ')';
  Result := True;
  if not LKeyFound then
  begin
    AReason := SRes(@SModifyNoKey);
    Exit;
  end;

  var LWhere := '';
  for var LKey in AKeys do
  begin
    if LWhere <> '' then
      LWhere := LWhere + ' AND ';
    LWhere := LWhere + NameInSql(LKey) + ' = ' + ParamName('OLD_' + LKey);
  end;

  { every column is a key: nothing to set - the statement is left out }
  if LSets <> '' then
    AResult.Update := 'UPDATE ' + AResult.Table + sLineBreak + '   SET ' + LSets + sLineBreak + ' WHERE ' + LWhere;
  AResult.Delete := 'DELETE FROM ' + AResult.Table + sLineBreak + ' WHERE ' + LWhere;
end;

var
  ModifySqlTexts: array[0..2] of TResStringItem;

initialization
  ModifySqlTexts[0].Res := @SModifyNoTable; ModifySqlTexts[0].Name := 'SModifyNoTable';
  ModifySqlTexts[1].Res := @SModifyNoColumns; ModifySqlTexts[1].Name := 'SModifyNoColumns';
  ModifySqlTexts[2].Res := @SModifyNoKey; ModifySqlTexts[2].Name := 'SModifyNoKey';
  RegisterLangStrings('Data.Sql.ModifySql', ModifySqlTexts);

finalization
  UnregisterLangStrings(ModifySqlTexts);

end.
