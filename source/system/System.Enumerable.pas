/// <summary>
///   LINQ-style collection queries (eager: each operation creates a new array, not lazy).
///     Same-type transforms (Where/Take/Skip/Reverse/Distinct/Sort/Concat) are fluent methods of TEnumerableExt&lt;T&gt;;
///     type conversion (Map) is a standalone generic class method of TEnum (stable to compile).
/// </summary>
unit System.Enumerable;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  System.Generics.Defaults;
{$ENDREGION}

resourcestring
  SEnumerableFirstNoMatchingElement = 'TEnumerableExt.First: 조건을 만족하는 원소 없음';

type
  /// <summary>Exception raised by First when no element satisfies the condition.</summary>
  EEnumError = class(Exception);

  /// <summary>
  ///   Fluent query over an array (eager). Starts with From; a chain of transforms ends with a terminal operation.
  /// </summary>
  TEnumerableExt<T> = record
  strict private
    FItems: TArray<T>;
  public
    /// <summary>The final value from passing the accumulator, starting at ASeed, and each element to AFunc in order.</summary>
    function  Aggregate(const ASeed: T; const AFunc: TFunc<T, T, T>): T;
    /// <summary>Whether all elements satisfy the condition (True for an empty array).</summary>
    function  All(const APredicate: TFunc<T, Boolean>): Boolean;
    /// <summary>Whether at least one element satisfies the condition.</summary>
    function  Any(const APredicate: TFunc<T, Boolean>): Boolean;
    /// <summary>A new array with the elements of AOther appended in order after the current elements.</summary>
    function  Concat(const AOther: TEnumerableExt<T>): TEnumerableExt<T>;
    /// <summary>Whether there is an element equal to AValue by the default equality comparer.</summary>
    function  Contains(const AValue: T): Boolean;
    /// <summary>Total number of elements in the current array.</summary>
    function  Count: Integer;
    /// <summary>A new array keeping only the first of each value, with duplicates judged by the default comparer.</summary>
    function  Distinct: TEnumerableExt<T>;
    /// <summary>The first element satisfying the condition. Raises EEnumError if there is none.</summary>
    function  First(const APredicate: TFunc<T, Boolean>): T;           // EEnumError if none
    /// <summary>The first element satisfying the condition. Default(T) if there is none.</summary>
    /// <remarks>Warning: a matching element may itself be Default(T), so the return value alone does not tell
    /// whether there was a match.</remarks>
    function  FirstOrDefault(const APredicate: TFunc<T, Boolean>): T;  // Default(T) if none
    /// <summary>Calls AAction once for each element in array order.</summary>
    procedure ForEach(const AAction: TProc<T>);
    /// <summary>Starting point of a query that references the input array without copying.</summary>
    /// <remarks>Warning: the same array is shared, so modifying elements of the input array is reflected in the query.</remarks>
    class function From(const AItems: TArray<T>): TEnumerableExt<T>; static;
    /// <summary>Whether the current array has no elements.</summary>
    function  IsEmpty: Boolean;
    /// <summary>A new array with the current elements in reverse order.</summary>
    function  Reverse: TEnumerableExt<T>;
    /// <summary>A new array with the elements left after skipping ACount from the front.</summary>
    /// <param name="ACount">Elements to skip. Negative is treated as 0, over the array length as the length.</param>
    function  Skip(ACount: Integer): TEnumerableExt<T>;
    /// <summary>A new array with the current elements sorted ascending by the default comparer.</summary>
    function  Sort: TEnumerableExt<T>;                                  // default comparer
    /// <summary>A new array with the current elements sorted in the order AComparison defines.</summary>
    function  SortBy(const AComparison: TComparison<T>): TEnumerableExt<T>;
    /// <summary>A new array with ACount elements from the front.</summary>
    /// <param name="ACount">Elements to take. Negative is treated as 0, over the array length as the length.</param>
    function  Take(ACount: Integer): TEnumerableExt<T>;
    /// <summary>A new array copying the current array's elements in the same order.</summary>
    function  ToArray: TArray<T>;
    /// <summary>A new array with only the elements satisfying the condition, in their original order.</summary>
    function  Where(const APredicate: TFunc<T, Boolean>): TEnumerableExt<T>;
  end;

  /// <summary>
  ///   Type conversion and creation helpers (standalone generic class methods).
  /// </summary>
  TEnum = class
    /// <summary>
    ///   A new array with each element converted.
    /// </summary>
    class function Map<TSource, TResult>(const ASource: TArray<TSource>; const ASelector: TFunc<TSource, TResult>): TArray<TResult>; static;
    /// <summary>
    ///   Integer array [AStart, AStart+ACount).
    /// </summary>
    class function Range(AStart, ACount: Integer): TArray<Integer>; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

{$REGION 'TEnumerableExt<T>'}
class function TEnumerableExt<T>.From(const AItems: TArray<T>): TEnumerableExt<T>;
begin
  Result.FItems := AItems;
end;

function TEnumerableExt<T>.Where(const APredicate: TFunc<T, Boolean>): TEnumerableExt<T>;
begin
  var LList := TList<T>.Create;
  try
    for var LItem in FItems do
      if APredicate(LItem) then
        LList.Add(LItem);

    Result := TEnumerableExt<T>.From(LList.ToArray);
  finally
    LList.Free;
  end;
end;

function TEnumerableExt<T>.Take(ACount: Integer): TEnumerableExt<T>;
begin
  if ACount < 0 then
    ACount := 0;

  var LN := System.Length(FItems);
  if ACount > LN then
    ACount := LN;

  var LRes: TArray<T>;
  SetLength(LRes, ACount);

  for var I := 0 to ACount - 1 do
    LRes[I] := FItems[I];

  Result := TEnumerableExt<T>.From(LRes);
end;

function TEnumerableExt<T>.Skip(ACount: Integer): TEnumerableExt<T>;
begin
  if ACount < 0 then
    ACount := 0;

  var LN := System.Length(FItems);
  if ACount > LN then
    ACount := LN;

  var LRes: TArray<T>;
  SetLength(LRes, LN - ACount);
  for var I := 0 to (LN - ACount) - 1 do
    LRes[I] := FItems[ACount + I];

  Result := TEnumerableExt<T>.From(LRes);
end;

function TEnumerableExt<T>.Reverse: TEnumerableExt<T>;
begin
  var LN := System.Length(FItems);
  var LRes: TArray<T>;
  SetLength(LRes, LN);

  for var I := 0 to LN - 1 do
    LRes[I] := FItems[LN - 1 - I];

  Result := TEnumerableExt<T>.From(LRes);
end;

function TEnumerableExt<T>.Distinct: TEnumerableExt<T>;
begin
  var LSeen := TDictionary<T, Byte>.Create;
  var LList := TList<T>.Create;
  try
    for var LItem in FItems do
      if not LSeen.ContainsKey(LItem) then
      begin
        LSeen.Add(LItem, 0);
        LList.Add(LItem);
      end;

    Result := TEnumerableExt<T>.From(LList.ToArray);
  finally
    LList.Free;
    LSeen.Free;
  end;
end;

function TEnumerableExt<T>.Sort: TEnumerableExt<T>;
begin
  var LRes := Copy(FItems);
  TArray.Sort<T>(LRes);
  Result := TEnumerableExt<T>.From(LRes);
end;

function TEnumerableExt<T>.SortBy(const AComparison: TComparison<T>): TEnumerableExt<T>;
begin
  { 주의: 안정 정렬이다 — 같다고 본 것끼리는 원래 순서를 지킨다. TArray.Sort(퀵 정렬)는 안정하지 않아, SortBy 를 키마다
    이어 부르는 여러 키 정렬(LINQ 의 ThenBy 처럼)이 앞 키의 순서를 흩뜨렸다. 원래 자리를 둘째 키로 삼는다. }
  var LIndex: TArray<Integer>;
  SetLength(LIndex, Length(FItems));
  for var I := 0 to High(LIndex) do
  begin
    LIndex[I] := I;
  end;

  var LItems := FItems;
  TArray.Sort<Integer>(LIndex, TComparer<Integer>.Construct(
    function(const A, B: Integer): Integer
    begin
      Result := AComparison(LItems[A], LItems[B]);
      if Result = 0 then
      begin
        Result := A - B;
      end;
    end));

  var LRes: TArray<T>;
  SetLength(LRes, Length(LIndex));
  for var I := 0 to High(LIndex) do
  begin
    LRes[I] := LItems[LIndex[I]];
  end;

  Result := TEnumerableExt<T>.From(LRes);
end;

function TEnumerableExt<T>.Concat(const AOther: TEnumerableExt<T>): TEnumerableExt<T>;
begin
  var LN1 := System.Length(FItems);
  var LN2 := System.Length(AOther.FItems);
  var LRes: TArray<T>;

  SetLength(LRes, LN1 + LN2);
  for var I := 0 to LN1 - 1 do
    LRes[I] := FItems[I];

  for var I := 0 to LN2 - 1 do
    LRes[LN1 + I] := AOther.FItems[I];

  Result := TEnumerableExt<T>.From(LRes);
end;

function TEnumerableExt<T>.ToArray: TArray<T>;
begin
  Result := Copy(FItems);
end;

function TEnumerableExt<T>.Count: Integer;
begin
  Result := System.Length(FItems);
end;

function TEnumerableExt<T>.IsEmpty: Boolean;
begin
  Result := System.Length(FItems) = 0;
end;

function TEnumerableExt<T>.Any(const APredicate: TFunc<T, Boolean>): Boolean;
begin
  for var LItem in FItems do
    if APredicate(LItem) then
      Exit(True);

  Result := False;
end;

function TEnumerableExt<T>.All(const APredicate: TFunc<T, Boolean>): Boolean;
begin
  for var LItem in FItems do
    if not APredicate(LItem) then
      Exit(False);

  Result := True;
end;

function TEnumerableExt<T>.Contains(const AValue: T): Boolean;
begin
  var LCmp := TEqualityComparer<T>.Default;
  for var LItem in FItems do
    if LCmp.Equals(LItem, AValue) then
      Exit(True);

  Result := False;
end;

function TEnumerableExt<T>.First(const APredicate: TFunc<T, Boolean>): T;
begin
  for var LItem in FItems do
    if APredicate(LItem) then
      Exit(LItem);

  raise EEnumError.Create(SRes(@SEnumerableFirstNoMatchingElement));
end;

function TEnumerableExt<T>.FirstOrDefault(const APredicate: TFunc<T, Boolean>): T;
begin
  for var LItem in FItems do
    if APredicate(LItem) then
      Exit(LItem);

  Result := Default(T);
end;

function TEnumerableExt<T>.Aggregate(const ASeed: T; const AFunc: TFunc<T, T, T>): T;
begin
  Result := ASeed;
  for var LItem in FItems do
    Result := AFunc(Result, LItem);
end;

procedure TEnumerableExt<T>.ForEach(const AAction: TProc<T>);
begin
  for var LItem in FItems do
    AAction(LItem);
end;

{$ENDREGION}

{$REGION 'TEnum'}

class function TEnum.Map<TSource, TResult>(const ASource: TArray<TSource>; const ASelector: TFunc<TSource, TResult>): TArray<TResult>;
begin
  SetLength(Result, System.Length(ASource));
  for var I := 0 to System.Length(ASource) - 1 do
    Result[I] := ASelector(ASource[I]);
end;

class function TEnum.Range(AStart, ACount: Integer): TArray<Integer>;
begin
  if ACount < 0 then
    ACount := 0;

  SetLength(Result, ACount);
  for var I := 0 to ACount - 1 do
    Result[I] := AStart + I;
end;

{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  EnumerableResStrings: array[0..0] of TResStringItem;

initialization
  EnumerableResStrings[0].Res := @SEnumerableFirstNoMatchingElement; EnumerableResStrings[0].Name := 'SEnumerableFirstNoMatchingElement';
  RegisterLangStrings('System.Enumerable', EnumerableResStrings);

finalization
  UnregisterLangStrings(EnumerableResStrings);

end.
