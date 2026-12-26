/// <summary>PostgreSQL 의 쓰는 문장에서 파라미터의 값이 어느 열에 저장되는지 읽습니다. 하위 질의, <c>with</c>, 파생 테이블,
///   <c>set (a, b) = ...</c> 를 거쳐 가는 것도 따라갑니다.</summary>
/// <remarks>서버는 소수가 있는 값을 정수 열에 대입하면서 오류 없이 반올림합니다. 드라이버는 여기서 읽은 열의 타입을 서버에 물어
///   그런 문장을 보내지 않습니다. 확실히 읽지 못한 모양은 <see cref="vwStored"/> 이면서 열 이름이 빈 것으로 알립니다.</remarks>
unit Data.Sql.PostgreSQL.Stores;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>값이 가는 곳.</summary>
  TValueWay = (
    /// <summary>저장되지 않는다: 조건, 정렬, 결과로 돌려주는 열.</summary>
    vwNowhere,
    /// <summary>한 열에 저장된다.</summary>
    vwStored,
    /// <summary>파생 테이블이나 <c>with</c> 의 열이 된다. 거기서 어느 열로 가는지는 이름만으로 알 수 없다.</summary>
    vwSource);

  /// <summary>열 하나에 넣는 식.</summary>
  TStoredValue = record
    /// <summary>문장에 적힌 그대로의 표 이름.</summary>
    Table: string;
    /// <summary>문장에 적힌 그대로의 열 이름. 빈 글자면 <see cref="Ordinal"/> 로만 압니다.</summary>
    Column: string;
    /// <summary>열을 적지 않은 <c>insert</c> 에서 몇째 값인지(0부터). 모르면 -1.</summary>
    Ordinal: Integer;
    /// <summary><c>insert</c> 의 값인지, 아니면 <c>set</c> 의 값.</summary>
    Inserted: Boolean;
    /// <summary><c>overriding system value</c> 가 있는 <c>insert</c> 인지.</summary>
    Overriding: Boolean;
    /// <summary>이름이나 파라미터가 없는 식: <c>9</c>, <c>null</c>, <c>'x'</c>.</summary>
    Constant: Boolean;
    /// <summary>식의 첫 글자와 끝 다음 글자.</summary>
    Start, Finish: Integer;
    function Known: Boolean;
  end;

  /// <summary>한 문장에서 읽은 것.</summary>
  TStatementStores = class
  strict private
    type
      TTokenKind = (tkWord, tkQuoted, tkParameter, tkNumber, tkText, tkOpen, tkClose, tkComma, tkDot, tkOperator, tkEnd);

      TToken = record
        Kind: TTokenKind;
        Start, Finish: Integer;
        { a word in capitals, an operator }
        Text: string;
      end;

      { where the values of a query, or of a list in parentheses, go }
      TFlowKind = (fkOutput, fkColumns, fkItem, fkSource);

      TFlow = record
        Kind: TFlowKind;
        { fkItem: the expression the query stands in }
        Item: Integer;
        { fkColumns; no Columns = those of the table in its order }
        Table: string;
        Columns: TArray<string>;
        Inserted, Overriding: Boolean;
      end;

      { one expression of a select list, a row or a SET }
      TItem = record
        Flow: TFlow;
        Value: TStoredValue;
        { the name it has, with AS or without; its first word if a parenthesis follows }
        NameStart: Integer;
        FunctionName: string;
      end;

      TState = (
        { nothing yet, or after UNION: a query may begin }
        tsStart,
        { an expression that is the current item, or a part of one }
        tsItem,
        { conditions, ORDER BY and the like: no value of it is stored }
        tsNowhere,
        { the name of the table after INTO or UPDATE }
        tsTable,
        { after the columns of INSERT }
        tsInsertHead,
        { the names in insert into t (...) or set (...) }
        tsColumns,
        { before the = of SET }
        tsTarget,
        { after the = of set (...) = }
        tsSeveral,
        { after VALUES: each parenthesis is a row }
        tsValues,
        { FROM, USING, WITH: a query in here is a table of the statement }
        tsSource);

      TFrame = record
        { SELECT, INSERT and so on began in it: its keywords divide it }
        Statement: Boolean;
        { it changes a table }
        Changes: Boolean;
        WithClause: Boolean;
        { in its FROM or USING: a comma after a condition of a join brings another table }
        InSource: Boolean;
        { a row: commas divide it }
        Row: Boolean;
        State: TState;
        { of the queries in it, and of its RETURNING }
        Flow: TFlow;
        { of the SELECT or VALUES of its INSERT }
        Target: TFlow;
        HasTarget: Boolean;
        Item: Integer;
        Ordinal: Integer;
        { select * or t.*: how many values stand before the next is unknown }
        Star: Boolean;
        { DISTINCT ON: a parenthesis follows that is no value }
        DistinctOn: Boolean;
        CaseDepth: Integer;
        Table: string;
        TableEnds: Boolean;
        Names: TArray<string>;
        NameStart: Integer;
        Tokens: Integer;
        LastStart: Integer;
        LastIsName, PreviousIsValue, LastIsValue: Boolean;
      end;
  strict private
    FSql: string;
    FPosition: Integer;
    FFrames: TArray<TFrame>;
    FItems: TArray<TItem>;
    FParameters: TDictionary<Integer, Integer>;
    FCombines: Boolean;
    FToken: TToken;
    { the word before the current token; '' when something else stood there }
    FWord: string;
    { the end of the token before the current one }
    FLastEnd: Integer;
    function NextToken: TToken;
    function PeekToken: TToken;
    function TextOf(AStart, AFinish: Integer): string;
    procedure NewItem(var AFrame: TFrame; const AFlow: TFlow; AOrdinal: Integer);
    procedure CloseItem(var AFrame: TFrame);
    procedure TakeOpen;
    procedure TakeClose;
    procedure TakeKeyword(var AFrame: TFrame);
    procedure TakeToken;
    function StartsQuery(const AToken: TToken): Boolean;
    function GetStored: TArray<TStoredValue>;
  public
    constructor Create(const ASql: string);
    destructor Destroy; override;
    /// <summary>그 자리의 파라미터가 가는 곳.</summary>
    /// <param name="APosition">문장에서 <c>$1</c> 의 첫 글자.</param>
    /// <param name="AValue">vwStored: 저장되는 열과 식. vwSource: 파생 테이블의 열이 되는 식(Start, Finish 만).</param>
    /// <param name="ANested">하위 질의를 거쳐 가는지.</param>
    function WayOf(APosition: Integer; out AValue: TStoredValue; out ANested: Boolean): TValueWay;
    /// <summary>파생 테이블의 열이 되는 식을 다른 식으로 바꿔 쓸 글. 열의 이름은 그대로 둡니다.</summary>
    /// <param name="AStart"><see cref="WayOf"/> 이 알린 식의 첫 글자.</param>
    function Renamed(AStart: Integer; const AExpression: string): string;
    /// <summary>문장이 저장하는 모든 값.</summary>
    property Stored: TArray<TStoredValue> read GetStored;
    /// <summary><c>union</c> 등이 있는지. 한쪽의 파라미터가 다른 쪽의 타입을 받습니다.</summary>
    property Combines: Boolean read FCombines;
  end;

implementation

{$REGION 'uses'}
uses
  System.StrUtils;
{$ENDREGION}

function TStoredValue.Known: Boolean;
begin
  Result := (Table <> '') and ((Column <> '') or (Ordinal >= 0));
end;

constructor TStatementStores.Create(const ASql: string);
begin
  inherited Create;
  FParameters := TDictionary<Integer, Integer>.Create;
  FSql := ASql;
  FPosition := 1;
  var Bottom := Default(TFrame);
  Bottom.Statement := True;
  Bottom.Item := -1;
  FFrames := [Bottom];
  FToken := NextToken;
  while FToken.Kind <> tkEnd do
  begin
    TakeToken;
    FLastEnd := FToken.Finish;
    FToken := NextToken;
  end;
  { what an unbalanced text left open }
  for var I := High(FFrames) downto 0 do
    CloseItem(FFrames[I]);
end;

destructor TStatementStores.Destroy;
begin
  FParameters.Free;
  inherited;
end;

{$REGION 'the text'}
function TStatementStores.TextOf(AStart, AFinish: Integer): string;
begin
  Result := Trim(Copy(FSql, AStart, AFinish - AStart));
end;

function TStatementStores.NextToken: TToken;

  function At(APosition: Integer): Char;
  begin
    Result := if APosition <= Length(FSql) then FSql[APosition] else #0;
  end;

  procedure SkipQuoted(AQuote: Char; ABackslash: Boolean);
  begin
    Inc(FPosition);
    while FPosition <= Length(FSql) do
    begin
      if ABackslash and (FSql[FPosition] = '\') then
        Inc(FPosition)
      else
      if FSql[FPosition] = AQuote then
      begin
        if At(FPosition + 1) <> AQuote then
          Break;
        Inc(FPosition);
      end;
      Inc(FPosition);
    end;
    Inc(FPosition);
  end;

const
  Letters = ['A'..'Z', 'a'..'z', '_'];
  Digits = ['0'..'9'];
  Signs = ['+', '-', '*', '/', '<', '>', '=', '~', '!', '@', '#', '%', '^', '&', '|', '`', '?', ':'];
begin
  Result := Default(TToken);
  { spaces and comments }
  while FPosition <= Length(FSql) do
  begin
    if FSql[FPosition] <= ' ' then
      Inc(FPosition)
    else
    if (FSql[FPosition] = '-') and (At(FPosition + 1) = '-') then
      while (FPosition <= Length(FSql)) and not CharInSet(FSql[FPosition], [#10, #13]) do
        Inc(FPosition)
    else
    if (FSql[FPosition] = '/') and (At(FPosition + 1) = '*') then
    begin
      { they nest }
      var Depth := 0;
      repeat
        if (At(FPosition) = '/') and (At(FPosition + 1) = '*') then
        begin
          Inc(Depth);
          Inc(FPosition, 2);
        end
        else
        if (At(FPosition) = '*') and (At(FPosition + 1) = '/') then
        begin
          Dec(Depth);
          Inc(FPosition, 2);
        end
        else
          Inc(FPosition);
      until (Depth = 0) or (FPosition > Length(FSql));
    end
    else
      Break;
  end;

  Result.Start := FPosition;
  if FPosition > Length(FSql) then
  begin
    Result.Kind := tkEnd;
    Result.Finish := FPosition;
    Exit;
  end;

  var Letter := FSql[FPosition];
  if CharInSet(Letter, ['E', 'e']) and (At(FPosition + 1) = '''') then
  begin
    Inc(FPosition);
    SkipQuoted('''', True);
    Result.Kind := tkText;
  end
  else
  if CharInSet(Letter, Letters) or (Letter > #127) then
  begin
    while CharInSet(At(FPosition), Letters + Digits + ['$']) or (At(FPosition) > #127) do
      Inc(FPosition);
    Result.Kind := tkWord;
    Result.Text := UpperCase(Copy(FSql, Result.Start, FPosition - Result.Start));
  end
  else
  if CharInSet(Letter, Digits) or ((Letter = '.') and CharInSet(At(FPosition + 1), Digits)) then
  begin
    while CharInSet(At(FPosition), Letters + Digits + ['.']) do
      Inc(FPosition);
    Result.Kind := tkNumber;
  end
  else
  if Letter = '$' then
  begin
    Inc(FPosition);
    if CharInSet(At(FPosition), Digits) then
    begin
      while CharInSet(At(FPosition), Digits) do
        Inc(FPosition);
      Result.Kind := tkParameter;
    end
    else
    begin
      { $tag$ ... $tag$ }
      while CharInSet(At(FPosition), Letters + Digits) or (At(FPosition) > #127) do
        Inc(FPosition);
      Inc(FPosition);
      var Tag := Copy(FSql, Result.Start, FPosition - Result.Start);
      var Finish := Pos(Tag, FSql, FPosition);
      FPosition := if Finish > 0 then Finish + Length(Tag) else Length(FSql) + 1;
      Result.Kind := tkText;
    end;
  end
  else
  if Letter = '''' then
  begin
    SkipQuoted('''', False);
    Result.Kind := tkText;
  end
  else
  if Letter = '"' then
  begin
    SkipQuoted('"', False);
    Result.Kind := tkQuoted;
  end
  else
  if CharInSet(Letter, Signs) then
  begin
    { "= -$1", "=-$1": a sign ends an operator that has none of the special letters, but "=" stays apart only here }
    Inc(FPosition);
    if Letter = '=' then
    begin
      if At(FPosition) = '>' then
        Inc(FPosition);
    end
    else
      while CharInSet(At(FPosition), Signs - ['+', '-']) and not ((At(FPosition) = '/') and (At(FPosition + 1) = '*')) do
        Inc(FPosition);
    Result.Kind := tkOperator;
    Result.Text := Copy(FSql, Result.Start, FPosition - Result.Start);
  end
  else
  begin
    Inc(FPosition);
    case Letter of
      '(', '[': Result.Kind := tkOpen;
      ')', ']': Result.Kind := tkClose;
      ',': Result.Kind := tkComma;
      '.': Result.Kind := tkDot;
    else
      Result.Kind := tkOperator;
    end;
    Result.Text := Letter;
  end;
  if FPosition > Length(FSql) + 1 then
    FPosition := Length(FSql) + 1;
  Result.Finish := FPosition;
end;

function TStatementStores.PeekToken: TToken;
begin
  var Kept := FPosition;
  Result := NextToken;
  FPosition := Kept;
end;
{$ENDREGION}

{$REGION 'the parts of the statement'}
function TStatementStores.StartsQuery(const AToken: TToken): Boolean;
begin
  Result := (AToken.Kind = tkWord) and MatchStr(AToken.Text, ['SELECT', 'WITH', 'VALUES', 'TABLE']) or (AToken.Kind = tkOpen);
end;

procedure TStatementStores.NewItem(var AFrame: TFrame; const AFlow: TFlow; AOrdinal: Integer);
begin
  var Item := Default(TItem);
  Item.Flow := AFlow;
  Item.Value.Ordinal := -1;
  Item.Value.Constant := True;
  if AFlow.Kind = fkColumns then
  begin
    Item.Value.Table := AFlow.Table;
    Item.Value.Inserted := AFlow.Inserted;
    Item.Value.Overriding := AFlow.Overriding;
    if not AFrame.Star then
      if AFlow.Columns = nil then
        Item.Value.Ordinal := AOrdinal
      else
      if AOrdinal <= High(AFlow.Columns) then
        Item.Value.Column := AFlow.Columns[AOrdinal];
  end;
  FItems := FItems + [Item];
  AFrame.Item := High(FItems);
  AFrame.Ordinal := AOrdinal;
  AFrame.State := tsItem;
  AFrame.Tokens := 0;
  AFrame.LastIsName := False;
  AFrame.LastIsValue := False;
end;

procedure TStatementStores.CloseItem(var AFrame: TFrame);
begin
  if (AFrame.Item < 0) or not (AFrame.Statement or AFrame.Row) then
    Exit;
  FItems[AFrame.Item].Value.Finish := FLastEnd;
  { a name without AS: abs(x) y }
  if (FItems[AFrame.Item].NameStart = 0) and (AFrame.Tokens > 1) and AFrame.LastIsName and AFrame.PreviousIsValue then
    FItems[AFrame.Item].NameStart := AFrame.LastStart;
  AFrame.Item := -1;
end;

procedure TStatementStores.TakeOpen;
begin
  var Outer := FFrames[High(FFrames)];
  var Frame := Default(TFrame);
  Frame.Item := -1;
  var Next := PeekToken;
  if (Outer.Item >= 0) and (FItems[Outer.Item].Value.Start = 0) and not Outer.DistinctOn then
    FItems[Outer.Item].Value.Start := FToken.Start;

  if Outer.DistinctOn then
    Frame.State := tsNowhere
  else
    case Outer.State of
      tsStart:
        begin
          { (select ...) union (select ...) }
          Frame.Flow := if Outer.HasTarget then Outer.Target else Outer.Flow;
          Frame.State := tsStart;
        end;
      tsTable, tsInsertHead:
        if StartsQuery(Next) then
        begin
          Frame.Flow := Outer.Target;
          Frame.State := tsStart;
        end
        else
          Frame.State := tsColumns;
      tsTarget:
        { set (a, b) = ...; set a[1] = ... }
        Frame.State := if FToken.Text = '(' then tsColumns else tsNowhere;
      tsSeveral:
        { f(...) gives a row nobody knows here }
        if (FWord <> '') and (FWord <> 'ROW') then
          Frame.State := tsSeveral
        else
        begin
          Frame.Flow.Kind := fkColumns;
          Frame.Flow.Table := Outer.Table;
          Frame.Flow.Columns := Outer.Names;
          { ((select ...)) is no form PostgreSQL has: a parenthesis begins a value }
          if (Next.Kind <> tkOpen) and StartsQuery(Next) then
            Frame.State := tsStart
          else
          begin
            Frame.Row := True;
            NewItem(Frame, Frame.Flow, 0);
          end;
          { nothing more belongs to it }
          FFrames[High(FFrames)].Item := -1;
        end;
      tsValues:
        begin
          Frame.Row := True;
          Frame.Flow := if Outer.HasTarget then Outer.Target else Outer.Flow;
          NewItem(Frame, Frame.Flow, 0);
        end;
      tsSource:
        begin
          Frame.State := tsSource;
          Frame.Flow := Outer.Flow;
          if Outer.Statement and ((Outer.Flow.Kind = fkColumns) or Outer.Changes or
            (Outer.WithClause and (High(FFrames) = 0))) then
            Frame.Flow.Kind := fkSource;
        end;
      tsItem:
        begin
          Frame.State := tsItem;
          Frame.Item := Outer.Item;
          Frame.Flow.Kind := fkItem;
          Frame.Flow.Item := Outer.Item;
        end;
    else
      Frame.State := tsNowhere;
    end;

  FFrames[High(FFrames)].DistinctOn := False;
  FFrames := FFrames + [Frame];
end;

procedure TStatementStores.TakeClose;
begin
  if High(FFrames) = 0 then
    Exit;
  var Inner := FFrames[High(FFrames)];
  if Inner.State = tsColumns then
  begin
    if Inner.NameStart > 0 then
      Inner.Names := Inner.Names + [TextOf(Inner.NameStart, FLastEnd)];
  end
  else
    CloseItem(FFrames[High(FFrames)]);
  SetLength(FFrames, High(FFrames));

  var Last := High(FFrames);
  if Inner.State = tsColumns then
  begin
    FFrames[Last].Names := Inner.Names;
    if FFrames[Last].State = tsTarget then
      FFrames[Last].NameStart := -1
    else
    begin
      FFrames[Last].Target.Columns := Inner.Names;
      FFrames[Last].State := tsInsertHead;
    end;
  end;
end;

{ a word at the level of a statement that divides it }
procedure TStatementStores.TakeKeyword(var AFrame: TFrame);

  procedure Enter(AState: TState);
  begin
    CloseItem(AFrame);
    AFrame.State := AState;
    if FToken.Text <> 'ON' then
      AFrame.InSource := AState = tsSource;
  end;

begin
  var Word := FToken.Text;
  if Word = 'CASE' then
    Inc(AFrame.CaseDepth)
  else
  if (Word = 'END') and (AFrame.CaseDepth > 0) then
    Dec(AFrame.CaseDepth);
  if AFrame.CaseDepth > 0 then
    Exit;

  if Word = 'WITH' then
  begin
    { ... with ordinality, with time zone }
    if AFrame.State in [tsStart, tsTable, tsInsertHead] then
    begin
      Enter(tsSource);
      AFrame.WithClause := True;
    end;
  end
  else
  if Word = 'SELECT' then
  begin
    CloseItem(AFrame);
    AFrame.WithClause := False;
    AFrame.Star := False;
    NewItem(AFrame, if AFrame.HasTarget then AFrame.Target else AFrame.Flow, 0);
  end
  else
  if (Word = 'VALUES') and (AFrame.WithClause or (AFrame.State in [tsStart, tsTable, tsInsertHead])) then
  begin
    AFrame.WithClause := False;
    Enter(tsValues);
  end
  else
  if MatchStr(Word, ['INSERT', 'MERGE', 'DELETE', 'UPDATE']) and (AFrame.WithClause or (AFrame.State = tsStart) or
    ((Word = 'INSERT') and (FWord = 'THEN'))) then
  begin
    AFrame.WithClause := False;
    AFrame.Changes := True;
    if FWord = 'THEN' then
    begin
      { merge ... when not matched then insert (a) values (1) }
      AFrame.Target := Default(TFlow);
      AFrame.Target.Kind := fkColumns;
      AFrame.Target.Table := AFrame.Table;
      AFrame.Target.Inserted := True;
      AFrame.HasTarget := True;
      Enter(tsInsertHead);
    end
    else
    begin
      Enter(if Word = 'DELETE' then tsNowhere else tsTable);
      AFrame.Table := '';
      AFrame.TableEnds := False;
      AFrame.HasTarget := Word = 'INSERT';
      AFrame.Target := Default(TFlow);
      AFrame.Target.Kind := fkColumns;
      AFrame.Target.Inserted := True;
    end;
  end
  else
  if Word = 'OVERRIDING' then
    AFrame.Target.Overriding := True
  else
  if Word = 'SET' then
  begin
    if (AFrame.State = tsTable) or (AFrame.Changes and (FWord = 'UPDATE')) then
    begin
      Enter(tsTarget);
      AFrame.NameStart := 0;
    end;
  end
  else
  if (Word = 'FROM') and (FWord <> 'DISTINCT') or (Word = 'USING') then
    Enter(tsSource)
  else
  if Word = 'JOIN' then
  begin
    if AFrame.InSource then
      Enter(tsSource);
  end
  else
  if Word = 'ON' then
  begin
    if FWord = 'DISTINCT' then
      AFrame.DistinctOn := True
    else
      Enter(tsNowhere);
  end
  else
  if MatchStr(Word, ['UNION', 'EXCEPT', 'INTERSECT']) then
  begin
    FCombines := True;
    Enter(tsStart);
  end
  else
  if Word = 'RETURNING' then
  begin
    { what a changed row gives back goes where the statement itself stands }
    CloseItem(AFrame);
    AFrame.Star := False;
    NewItem(AFrame, AFrame.Flow, 0);
  end
  else
  if MatchStr(Word, ['WHERE', 'HAVING', 'ORDER', 'LIMIT', 'OFFSET', 'FETCH', 'FOR', 'WINDOW', 'WHEN', 'INTO']) or
    ((Word = 'GROUP') and (FWord <> 'WITHIN')) then
  begin
    if (Word = 'INTO') and (AFrame.State = tsTable) then
      Exit;
    Enter(tsNowhere);
  end;
end;

procedure TStatementStores.TakeToken;
const
  Constants: array[0..4] of string = ('NULL', 'DEFAULT', 'TRUE', 'FALSE', 'AS');
  { words that end an expression and are no name of it }
  Endings: array[0..5] of string = ('END', 'NULL', 'TRUE', 'FALSE', 'DEFAULT', 'UNKNOWN');
  { words an operand follows }
  Operators: array[0..10] of string = ('AND', 'OR', 'NOT', 'IS', 'IN', 'LIKE', 'ILIKE', 'BETWEEN', 'DISTINCT', 'FROM', 'AS');
begin
  var Last := High(FFrames);

  { a query begins inside parentheses }
  if (FToken.Kind = tkWord) and not FFrames[Last].Statement and (FFrames[Last].Tokens = 0) and not FFrames[Last].Row and
    (FFrames[Last].State <> tsColumns) and
    MatchStr(FToken.Text, ['SELECT', 'WITH', 'VALUES', 'INSERT', 'UPDATE', 'DELETE', 'MERGE']) then
  begin
    { where it stands holds more than a constant }
    if FFrames[Last].Item >= 0 then
      FItems[FFrames[Last].Item].Value.Constant := False;
    FFrames[Last].Statement := True;
    FFrames[Last].Item := -1;
    FFrames[Last].State := tsStart;
  end;

  var Name := (FToken.Kind = tkQuoted) or ((FToken.Kind = tkWord) and ((FWord = 'AS') or (FWord = '.')));
  if FFrames[Last].Statement and (FToken.Kind = tkWord) and not Name then
  begin
    var ItemBefore := FFrames[Last].Item;
    var StateBefore := FFrames[Last].State;
    TakeKeyword(FFrames[Last]);
    { the word belongs to no item }
    if (FFrames[Last].Item <> ItemBefore) or (FFrames[Last].State <> StateBefore) or FFrames[Last].DistinctOn or
      ((FFrames[Last].State = tsItem) and (FFrames[Last].Tokens = 0) and MatchStr(FToken.Text, ['ALL', 'DISTINCT'])) then
    begin
      FWord := FToken.Text;
      Exit;
    end;
  end;

  var Item := FFrames[Last].Item;
  if (Item >= 0) and (FItems[Item].Value.Start = 0) and not (FToken.Kind in [tkComma, tkClose, tkOpen]) then
    FItems[Item].Value.Start := FToken.Start;

  case FToken.Kind of
    tkParameter:
      begin
        { a value the reading below knows no place for: stored, and where is unknown }
        if (Item < 0) and (FFrames[Last].State in [tsSeveral, tsTable, tsInsertHead, tsValues, tsStart]) then
        begin
          FItems := FItems + [Default(TItem)];
          Item := High(FItems);
          FItems[Item].Flow.Kind := fkColumns;
          FItems[Item].Value.Ordinal := -1;
          FItems[Item].Value.Start := FToken.Start;
          FItems[Item].Value.Finish := FToken.Finish;
        end;
        FParameters.AddOrSetValue(FToken.Start, Item);
        if Item >= 0 then
          FItems[Item].Value.Constant := False;
      end;
    tkWord, tkQuoted:
      begin
        if (Item >= 0) and not MatchStr(FToken.Text, Constants) then
          FItems[Item].Value.Constant := False;
        case FFrames[Last].State of
          tsTable:
            if not FFrames[Last].TableEnds and (Name or not MatchStr(FToken.Text, ['ONLY', 'INTO'])) then
            begin
              if (FFrames[Last].Table <> '') and (FWord <> '.') then
                { an alias }
                FFrames[Last].TableEnds := True
              else
              begin
                FFrames[Last].Table := FFrames[Last].Table + TextOf(FToken.Start, FToken.Finish);
                FFrames[Last].Target.Table := FFrames[Last].Table;
              end;
            end;
          tsColumns, tsTarget:
            if FFrames[Last].NameStart = 0 then
              FFrames[Last].NameStart := FToken.Start;
        end;
        if (FFrames[Last].Statement or FFrames[Last].Row) and (Item >= 0) then
        begin
          if FWord = 'AS' then
            FItems[Item].NameStart := FToken.Start
          else
          if (FItems[Item].Value.Start = FToken.Start) and (FToken.Kind = tkWord) and (PeekToken.Text = '(') then
            FItems[Item].FunctionName := LowerCase(FToken.Text);
        end;
      end;
    tkOpen:
      TakeOpen;
    tkClose:
      TakeClose;
    tkComma:
      if FFrames[Last].State = tsColumns then
      begin
        if FFrames[Last].NameStart > 0 then
          FFrames[Last].Names := FFrames[Last].Names + [TextOf(FFrames[Last].NameStart, FLastEnd)];
        FFrames[Last].NameStart := 0;
      end
      else
      if (FFrames[Last].Statement or FFrames[Last].Row) and (Item >= 0) then
      begin
        var Flow := FItems[Item].Flow;
        var Ordinal := FFrames[Last].Ordinal;
        CloseItem(FFrames[Last]);
        if FFrames[Last].Changes and (Flow.Kind = fkColumns) and not Flow.Inserted then
        begin
          FFrames[Last].State := tsTarget;
          FFrames[Last].NameStart := 0;
        end
        else
          NewItem(FFrames[Last], Flow, Ordinal + 1);
      end
      else
      if FFrames[Last].InSource then
        FFrames[Last].State := tsSource
      else
      if FFrames[Last].Statement and (FFrames[Last].State = tsSeveral) then
      begin
        FFrames[Last].State := tsTarget;
        FFrames[Last].NameStart := 0;
      end;
    tkDot:
      if (FFrames[Last].State = tsTable) and not FFrames[Last].TableEnds then
      begin
        FFrames[Last].Table := FFrames[Last].Table + '.';
        FFrames[Last].Target.Table := FFrames[Last].Table;
      end;
    tkOperator:
      if (FFrames[Last].State = tsTarget) and (FToken.Text = '=') then
      begin
        if FFrames[Last].NameStart = -1 then
          FFrames[Last].State := tsSeveral
        else
        begin
          var Flow := Default(TFlow);
          Flow.Kind := fkColumns;
          Flow.Table := FFrames[Last].Table;
          var Column := TextOf(FFrames[Last].NameStart, FLastEnd);
          { set a[$1] = ...: the column alone cannot be asked about }
          Flow.Columns := [if Column.Contains('$') then '' else Column];
          NewItem(FFrames[Last], Flow, 0);
        end;
      end
      else
      if (FToken.Text = '*') and FFrames[Last].Statement and (Item >= 0) and
        ((FItems[Item].Value.Start = FToken.Start) or (FWord = '.')) then
      begin
        FFrames[Last].Star := True;
        FItems[Item].Value.Constant := False;
        FItems[Item].Value.Ordinal := -1;
        FItems[Item].Value.Column := '';
      end;
  end;

  case FToken.Kind of
    tkWord: FWord := if Name then '"' else FToken.Text;
    tkQuoted: FWord := '"';
    tkDot: FWord := '.';
  else
    FWord := '';
  end;

  { what stands at the end of an item tells whether it is its name }
  Last := High(FFrames);
  if (FToken.Kind = tkOpen) or ((FToken.Kind = tkComma) and (FFrames[Last].Tokens = 0)) or
    ((FToken.Kind = tkOperator) and (FToken.Text = '=') and (FFrames[Last].Tokens = 0)) then
    Exit;
  Inc(FFrames[Last].Tokens);
  FFrames[Last].PreviousIsValue := FFrames[Last].LastIsValue;
  FFrames[Last].LastStart := FToken.Start;
  FFrames[Last].LastIsName := (FToken.Kind = tkQuoted) or ((FToken.Kind = tkWord) and not MatchStr(FToken.Text, Endings));
  FFrames[Last].LastIsValue := (FToken.Kind in [tkWord, tkQuoted, tkParameter, tkNumber, tkText, tkClose]) and
    ((FToken.Kind <> tkWord) or not MatchStr(FToken.Text, Operators));
end;
{$ENDREGION}

function TStatementStores.GetStored: TArray<TStoredValue>;
begin
  Result := nil;
  for var Item in FItems do
    if Item.Flow.Kind = fkColumns then
      Result := Result + [Item.Value];
end;

function TStatementStores.WayOf(APosition: Integer; out AValue: TStoredValue; out ANested: Boolean): TValueWay;
begin
  AValue := Default(TStoredValue);
  AValue.Ordinal := -1;
  ANested := False;
  var Item: Integer;
  if not FParameters.TryGetValue(APosition, Item) then
    Exit(vwStored);
  while Item >= 0 do
  begin
    AValue := FItems[Item].Value;
    case FItems[Item].Flow.Kind of
      fkColumns:
        Exit(vwStored);
      fkSource:
        begin
          ANested := True;
          Exit(vwSource);
        end;
      fkOutput:
        Break;
    end;
    ANested := True;
    Item := FItems[Item].Flow.Item;
  end;
  Result := vwNowhere;
end;

function TStatementStores.Renamed(AStart: Integer; const AExpression: string): string;
begin
  Result := AExpression;
  for var Item in FItems do
    if (Item.Value.Start = AStart) and (Item.Flow.Kind = fkSource) then
    begin
      if Item.NameStart > 0 then
        Result := Result + ' as ' + TextOf(Item.NameStart, Item.Value.Finish)
      else
      if Item.FunctionName <> '' then
        Result := Result + ' as ' + Item.FunctionName;
      Exit;
    end;
end;

end.
