/// <summary>항목을 글자로 찾기 — 목록·콤보·리스트 뷰가 같은 규칙을 쓴다(Win32 의 LB_FINDSTRING·CB_FINDSTRING).</summary>
unit Vcl.ItemSearch;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

/// <summary>
///   <c>AStart</c> 다음 항목부터 한 바퀴 돌아 찾는다(-1 이면 처음부터). 대소문자를 가리지 않는다. 없으면 -1.
/// </summary>
/// <param name="AExact">True 면 전체가 같아야 하고, False 면 그 글자로 시작하면 된다.</param>
function FindItemText(ACount, AStart: Integer; const AText: string; AExact: Boolean;
  const AGetText: TFunc<Integer, string>): Integer;

type
  /// <summary>항목의 저장값을 준다. 값으로 고를 수 없는 줄(구분선·머리글)이면 False.</summary>
  TItemValueFunc = reference to function(AIndex: Integer; out AValue: string): Boolean;

/// <summary>
///   필드의 값에 맞는 항목. 목록·콤보·라디오 그룹이 모두 이 규칙으로 찾는다. 없으면 -1.
/// </summary>
/// <remarks>
///   똑같은 항목이 먼저이고, 없으면 끝의 빈칸만 다른 항목, 그것도 없으면 대소문자만 다른 항목이다 — 코드 <c>a</c> 와
///   <c>A</c> 가 함께 있으면 서로 다른 항목이다. 같은 정도로 맞는 것이 여럿이면 앞의 것이다.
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
