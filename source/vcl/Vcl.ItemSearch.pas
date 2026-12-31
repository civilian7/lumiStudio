/// <summary>Find items by text: lists, combos and list views use the same rule (Win32's LB_FINDSTRING and CB_FINDSTRING).</summary>
unit Vcl.ItemSearch;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

/// <summary>
///   Searches one full round starting after item <c>AStart</c> (-1 starts from the beginning). Case-insensitive. -1 if none.
/// </summary>
/// <param name="AExact">If True the whole text must be equal; if False it only needs to start with the text.</param>
function FindItemText(ACount, AStart: Integer; const AText: string; AExact: Boolean;
  const AGetText: TFunc<Integer, string>): Integer;

type
  /// <summary>Gives the item's stored value. False for a line that cannot be chosen by value (separator, header).</summary>
  TItemValueFunc = reference to function(AIndex: Integer; out AValue: string): Boolean;

/// <summary>
///   The item matching a field value. Lists, combos and radio groups all search by this rule. -1 if none.
/// </summary>
/// <remarks>
///   An identical item comes first; failing that one differing only in trailing blanks; failing that one differing
///   only in case — if codes <c>a</c> and <c>A</c> exist together, they are different items. Among several matching to
///   the same degree, the earlier one wins.
/// </remarks>
function FindItemValue(ACount: Integer; const AValue: string; const AGetValue: TItemValueFunc): Integer;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  Win32.Globalization;
{$ENDREGION}

function FindItemText(ACount, AStart: Integer; const AText: string; AExact: Boolean;
  const AGetText: TFunc<Integer, string>): Integer;
begin
  if (AStart < -1) or (AStart >= ACount) then
    AStart := -1;
  var LSought := Length(AText);
  for var I := 1 to ACount do
  begin
    Result := (AStart + I) mod ACount;
    var LText := AGetText(Result);
    if (Length(LText) < LSought) or (AExact and (Length(LText) <> LSought)) then
      Continue;
    { SameText·StartsWith 는 A..Z 의 대소문자만 같게 본다 — Win32 의 목록은 É 와 é 도 같다.
      주의: 대소문자 인자는 1 이어야 한다 — True(-1)는 이 함수가 거절한다(0, ERROR_INVALID_PARAMETER). }
    if CompareStringOrdinal(PWideChar(LText), LSought, PWideChar(AText), LSought, BOOL(1)) = CSTR_EQUAL then
      Exit;
  end;
  Result := -1;
end;

type
  { how well an item's value answers the one sought, the better the later }
  TValueMatch = (
    vmNone,
    { the letters' case (and the spaces at the end) }
    vmLetterCase,
    { the spaces at the end: a CHAR column's value comes filled with them }
    vmTrailingSpaces,
    vmExact);

function MatchValue(const AItemValue, AValue: string): TValueMatch;
begin
  if AItemValue = AValue then
    Exit(vmExact);

  var LItem := AItemValue.TrimRight([' ']);
  var LSought := AValue.TrimRight([' ']);
  if LItem = LSought then
    Exit(vmTrailingSpaces);

  Result := if (Length(LItem) = Length(LSought)) and
    (CompareStringOrdinal(PWideChar(LItem), Length(LItem), PWideChar(LSought), Length(LSought), BOOL(1)) = CSTR_EQUAL)
    then vmLetterCase else vmNone;
end;

function FindItemValue(ACount: Integer; const AValue: string; const AGetValue: TItemValueFunc): Integer;
begin
  Result := -1;
  var LBest := vmNone;
  for var I := 0 to ACount - 1 do
  begin
    var LItemValue := '';
    if not AGetValue(I, LItemValue) then
      Continue;

    var LMatch := MatchValue(LItemValue, AValue);
    if LMatch > LBest then
    begin
      Result := I;
      LBest := LMatch;
      if LBest = vmExact then
        Exit;
    end;
  end;
end;

end.
