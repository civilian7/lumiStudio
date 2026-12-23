/// <summary>
///   <c>TChartFigure</c> 를 <b>사람이 읽고 줄 단위로 diff 할 수 있는</b> 정규 텍스트로 찍는다.
/// </summary>
/// <remarks>
///   주의: <b>RTTI 로 훑는 까닭은 「빠뜨릴 수 없게」 하려는 것이다.</b> 손으로 필드를 적으면
///   반드시 몇 개를 빠뜨리는데, <b>빠뜨린 필드는 기준선에 안 나타나므로 회귀가 나도
///   diff 가 조용하다</b> — 불완전한 안전망은 없는 것보다 나쁘다(있다고 믿기 때문에).
///   RTTI 는 지금 있는 프로퍼티를 전부 찍고, 나중에 프로퍼티가 늘어도 따라간다.
///
///   주의: <b>숫자 배열은 값을 다 찍지 않는다</b> — 12MB 짜리 표본 묶음이라 기준선이
///   수백 MB가 된다. 길이 + 합 + 첫/끝 값으로 요약하되, <b>요약이 우연히 같아질
///   확률이 낮도록</b> 자리마다 다른 가중치를 준 합을 쓴다(단순 합은 순서를 못 본다).
///
///   주의: <b>부동소수는 자릿수를 고정</b>해 찍는다. 그러지 않으면 마지막 자리 하나로
///   diff 가 온통 붉어져 진짜 변화를 못 본다.
/// </remarks>
unit Charting.GoldenDump;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  System.TypInfo,
  Charting.Figure;
{$ENDREGION}

type
  /// <summary>figure 하나를 정규 텍스트로 찍는다.</summary>
  TChartGoldenDump = class
  strict private
    class var FCtx: TRttiContext;
    class constructor Create;
    class destructor Destroy;
  private
    FOut: TStringBuilder;
    FSeen: TArray<TObject>;
    procedure Emit(const AIndent: Integer; const AText: string);
    function  IsSeen(AObj: TObject): Boolean;
    function  IsNoise(const AName: string): Boolean;
    function  FloatStr(const AValue: Double): string;
    function  ArrayDigest(const AValue: TValue): string;
    function  RecordStr(const AValue: TValue): string;
    function  ValueStr(const AValue: TValue): string;
    procedure DumpListItems(AObj: TObject; AIndent: Integer);
    procedure DumpObject(AObj: TObject; const AName: string; AIndent: Integer);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>figure 를 정규 텍스트로 돌려준다. 호출자가 문자열을 소유한다.</summary>
    class function Render(AFigure: TChartFigure): string;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Generics.Defaults,
  System.Generics.Collections;
{$ENDREGION}

const
  /// <summary>더 내려가지 않는 깊이. 순환이 남아 있어도 여기서 멈춘다.</summary>
  MAX_DEPTH = 8;

  /// <summary>배열 요약에 그대로 찍을 앞뒤 원소 수.</summary>
  EDGE_COUNT = 3;

  /// <summary>담는 그릇의 <b>속사정</b> — 찍으면 기준선이 구현 변화에 흔들린다.</summary>
  /// <remarks>
  ///   주의: <c>Capacity</c> 는 자라는 규칙이 바뀌면 값이 달라지고, <c>List</c> 는 <c>Count</c>
  ///   너머를 <c>nil</c> 로 채워 둔 <b>내부 버퍼</b>다. 둘 다 파싱 결과가 아니다 —
  ///   대신 <c>Count</c> 와 <b>원소 자체</b>를 찍는다(아래 DumpListItems).
  /// </remarks>
  NOISE_PROPS: array[0..4] of string = ('Capacity', 'List', 'IsEmpty', 'OwnsObjects', 'PtrList');

{$REGION 'TChartGoldenDump'}

class constructor TChartGoldenDump.Create;
begin
  FCtx := TRttiContext.Create;
end;

class destructor TChartGoldenDump.Destroy;
begin
  FCtx.Free;
end;

constructor TChartGoldenDump.Create;
begin
  inherited Create;
  FOut := TStringBuilder.Create;
end;

destructor TChartGoldenDump.Destroy;
begin
  FOut.Free;
  inherited;
end;

function TChartGoldenDump.ArrayDigest(const AValue: TValue): string;
begin
  var LLen := AValue.GetArrayLength;
  if LLen = 0 then
  begin
    Exit('[]');
  end;

  { 주의: 자리마다 다른 가중치를 준다 — 단순 합은 원소가 <b>뒤바뀌어도</b> 같은 값이라
    순서가 뒤집힌 회귀를 놓친다. }
  var LSum: Double := 0;
  var LNumeric := True;
  var LEdges := '';

  for var I := 0 to LLen - 1 do
  begin
    var LItem := AValue.GetArrayElement(I);

    if LItem.Kind in [tkFloat, tkInteger, tkInt64] then
    begin
      var LD := LItem.AsExtended;
      if IsNan(LD) then
      begin
        LSum := LSum + (I + 1) * 0.5;   { NaN 은 값이 아니라 <b>있다는 사실</b>만 센다 }
      end
      else
      begin
        LSum := LSum + LD * (I + 1);
      end;
    end
    else
    begin
      LNumeric := False;
    end;

    if (I < EDGE_COUNT) or (I >= LLen - EDGE_COUNT) then
    begin
      if LEdges <> '' then
      begin
        LEdges := LEdges + ',';
      end;

      LEdges := LEdges + ValueStr(LItem);
    end
    else
    if I = EDGE_COUNT then
    begin
      LEdges := LEdges + ',…';
    end;
  end;

  Result := Format('[%d: %s', [LLen, LEdges]);
  if LNumeric then
  begin
    Result := Result + ' | w=' + FloatStr(LSum);
  end;

  Result := Result + ']';
end;

procedure TChartGoldenDump.DumpObject(AObj: TObject; const AName: string; AIndent: Integer);
begin
  if (AObj = nil) or (AIndent > MAX_DEPTH) or IsSeen(AObj) then
  begin
    Exit;
  end;

  FSeen := FSeen + [AObj];
  Emit(AIndent, AName + ': ' + AObj.ClassName);
  DumpListItems(AObj, AIndent + 1);

  var LType := FCtx.GetType(AObj.ClassType);
  var LProps := LType.GetProperties;

  { 주의: 이름순으로 고정한다 — RTTI 가 주는 차례는 선언 순서라, 프로퍼티를 한 줄 옮기는
    것만으로 기준선 전체가 뒤바뀌어 diff 가 쓸모없어진다. }
  TArray.Sort<TRttiProperty>(LProps, TComparer<TRttiProperty>.Construct(
    function(const L, R: TRttiProperty): Integer
    begin
      Result := CompareText(L.Name, R.Name);
    end));

  for var LProp in LProps do
  begin
    if not LProp.IsReadable or IsNoise(LProp.Name) then
    begin
      Continue;
    end;

    { 인터페이스·메서드 포인터는 찍을 것이 없고 부작용만 있다. }
    if LProp.PropertyType.TypeKind in [tkInterface, tkMethod, tkPointer, tkProcedure,
      tkClassRef, tkUnknown] then
    begin
      Continue;
    end;

    var LValue: TValue;
    try
      LValue := LProp.GetValue(AObj);
    except
      { 주의: 게터가 터지는 프로퍼티가 있다 — 그 사실 자체를 찍는다. 조용히 건너뛰면
        기준선이 「그 필드는 원래 없다」고 거짓말한다. }
      on E: Exception do
      begin
        Emit(AIndent + 1, Format('%s = <게터 예외: %s>', [LProp.Name, E.ClassName]));
        Continue;
      end;
    end;

    if LValue.Kind = tkClass then
    begin
      DumpObject(LValue.AsObject, LProp.Name, AIndent + 1);
    end
    else
    begin
      Emit(AIndent + 1, LProp.Name + ' = ' + ValueStr(LValue));
    end;
  end;
end;

procedure TChartGoldenDump.DumpListItems(AObj: TObject; AIndent: Integer);
begin
  { 주의: <b>여기가 이 덤프의 값어치다.</b> TList&lt;T&gt;·TObjectList&lt;T&gt; 는 RTTI 로 보면
    Count 와 내부 버퍼뿐이라, 그냥 훑으면 <b>트레이스가 한 줄도 안 찍힌다</b> —
    「기준선이 있다」고 믿으면서 정작 파싱 결과를 아무것도 안 보는 꼴이 된다.
    Count 만큼 잘라 원소를 직접 내려간다. }
  var LType := FCtx.GetType(AObj.ClassType);

  var LCountProp := LType.GetProperty('Count');
  var LListProp := LType.GetProperty('List');
  if (LCountProp = nil) or (LListProp = nil) then
  begin
    Exit;
  end;

  var LCount := 0;
  var LList: TValue;
  try
    LCount := LCountProp.GetValue(AObj).AsInteger;
    LList := LListProp.GetValue(AObj);
  except
    Exit;
  end;

  if LList.Kind <> tkDynArray then
  begin
    Exit;
  end;

  Emit(AIndent, Format('Count = %d', [LCount]));

  for var I := 0 to Min(LCount, LList.GetArrayLength) - 1 do
  begin
    var LItem := LList.GetArrayElement(I);
    if LItem.Kind = tkClass then
    begin
      DumpObject(LItem.AsObject, Format('[%d]', [I]), AIndent + 1);
    end
    else
    begin
      Emit(AIndent + 1, Format('[%d] = %s', [I, ValueStr(LItem)]));
    end;
  end;
end;

procedure TChartGoldenDump.Emit(const AIndent: Integer; const AText: string);
begin
  FOut.Append(StringOfChar(' ', AIndent * 2)).Append(AText).Append(sLineBreak);
end;

function TChartGoldenDump.FloatStr(const AValue: Double): string;
begin
  if IsNan(AValue) then
  begin
    Exit('NaN');
  end;

  if IsInfinite(AValue) then
  begin
    if AValue > 0 then
    begin
      Exit('+Inf');
    end;

    Exit('-Inf');
  end;

  { 주의: 자릿수를 고정하고 로케일을 못박는다 — 안 그러면 기계마다 소수점이 달라져
    기준선이 통째로 어긋난다. }
  Result := FormatFloat('0.######', AValue, TFormatSettings.Invariant);
end;

function TChartGoldenDump.IsNoise(const AName: string): Boolean;
begin
  for var LItem in NOISE_PROPS do
  begin
    if SameText(LItem, AName) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TChartGoldenDump.IsSeen(AObj: TObject): Boolean;
begin
  for var LItem in FSeen do
  begin
    if LItem = AObj then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TChartGoldenDump.RecordStr(const AValue: TValue): string;
begin
  { 주의: <c>TValue.ToString</c> 은 레코드에 「(record)」만 준다 — <b>색이 통째로 안 보인다</b>.
    TChartColor 가 그렇고, 색은 파싱 회귀가 가장 잘 나는 자리다. 필드를 직접 편다. }
  var LType := FCtx.GetType(AValue.TypeInfo);
  if LType = nil then
  begin
    Exit('(record)');
  end;

  Result := '';
  for var LField in LType.GetFields do
  begin
    if LField.FieldType = nil then
    begin
      Continue;
    end;

    if Result <> '' then
    begin
      Result := Result + ' ';
    end;

    try
      Result := Result + LField.Name + '=' + ValueStr(LField.GetValue(AValue.GetReferenceToRawData));
    except
      Result := Result + LField.Name + '=<?>';
    end;
  end;

  Result := '(' + Result + ')';
end;

class function TChartGoldenDump.Render(AFigure: TChartFigure): string;
begin
  var LDump := TChartGoldenDump.Create;
  try
    if AFigure = nil then
    begin
      Exit('<figure = nil>' + sLineBreak);
    end;

    LDump.DumpObject(AFigure, 'Figure', 0);
    Result := LDump.FOut.ToString;
  finally
    LDump.Free;
  end;
end;

function TChartGoldenDump.ValueStr(const AValue: TValue): string;
begin
  case AValue.Kind of
    tkInteger, tkInt64:
      Result := AValue.ToString;

    tkFloat:
      Result := FloatStr(AValue.AsExtended);

    tkEnumeration:
      begin
        if AValue.TypeInfo = TypeInfo(Boolean) then
        begin
          Result := BoolToStr(AValue.AsBoolean, True)
        end
        else
        begin
          Result := GetEnumName(AValue.TypeInfo, AValue.AsOrdinal);
        end;
      end;

    tkSet:
      Result := AValue.ToString;

    tkString, tkLString, tkWString, tkUString, tkChar, tkWChar:
      { 주의: 따옴표로 감싼다 — 빈 문자열과 「값이 없음」을 diff 에서 갈라 봐야 한다. }
      Result := '''' + AValue.AsString + '''';

    tkDynArray:
      Result := ArrayDigest(AValue);

    tkRecord:
      Result := RecordStr(AValue);

    tkClass:
      begin
        if AValue.AsObject = nil then
        begin
          Result := 'nil'
        end
        else
        begin
          Result := '<' + AValue.AsObject.ClassName + '>';
        end;
      end;
  else
    Result := '<' + GetEnumName(TypeInfo(TTypeKind), Ord(AValue.Kind)) + '>';
  end;
end;

{$ENDREGION}

end.
