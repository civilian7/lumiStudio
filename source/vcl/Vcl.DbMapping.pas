/// <summary>
///   데이터셋 필드와 그리드 계열 컨트롤 사이의 <b>공용 변환 규칙</b>.
/// </summary>
/// <remarks>
///   주의: 가로 그리드와 세로 그리드가 <b>같은 규칙</b>을 쓰게 하려고 뺐다. 한쪽에만 있으면 같은
///   필드를 다른 편집기로 열거나 같은 입력을 다르게 저장하게 되고, 그 차이는 사용자가 두
///   화면을 번갈아 볼 때에야 드러난다.
/// </remarks>
unit Vcl.DbMapping;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.DB,
  System.DataBinding,
  System.Decimals,
  Vcl.Grid;
{$ENDREGION}

/// <summary>
///   필드 타입에 맞는 컬럼 타입과 편집기 종류를 정합니다.
/// </summary>
/// <param name="AField">대상 필드.</param>
/// <param name="AColumnType">표시·정렬에 쓸 논리 타입.</param>
/// <param name="AEditorKind">인플레이스 편집기 종류.</param>
procedure MapFieldToEditor(const AField: TField; out AColumnType: TColumnType;
  out AEditorKind: TEditorKind);

/// <summary>필드 <b>형</b>만으로 같은 매핑 — 필드 개체가 없는 데이터셋(FieldDefs 만 있는)을 위해.</summary>
procedure MapFieldTypeToEditor(AFieldType: TFieldType; out AColumnType: TColumnType;
  out AEditorKind: TEditorKind);

/// <summary>컬럼(행)이 정하지 않은 쪽의 범위를 필드의 것으로 채웁니다. 필드가 nil 이면 그대로 둡니다.</summary>
procedure AddFieldLimits(AField: TField; var AContext: TInplaceEditContext);

/// <summary>
///   화면에서 받은 문자열을 컬럼 타입에 맞는 <b>타입별 접근자</b>로 바인딩에 씁니다.
/// </summary>
/// <remarks>
///   전부 문자열로 넘기면 소스가 다시 파싱해야 하고, 로케일에 따라 숫자·날짜가 왕복에서
///   깨진다. 빈 문자열은 값 지움(<c>Clear</c>)으로 다루되, <c>ctBoolean</c> 만은 예외로
///   <b>False</b> 로 저장한다 — 체크박스의 "미체크"는 값 없음이 아니라 거짓이다.
/// </remarks>
/// <param name="ABinding">쓸 대상 바인딩. 편집 상태는 호출측이 미리 열어 둔다.</param>
/// <param name="AColumnType">컬럼(행)의 논리 타입.</param>
/// <param name="AText">화면에서 받은 문자열.</param>
/// <param name="AFormat">숫자·날짜 파싱에 쓸 서식 설정.</param>
/// <exception cref="EConvertError">숫자·날짜로 바꿀 수 없는 문자열이면 발생합니다.</exception>
procedure AssignBindingFromText(const ABinding: IFieldBinding; AColumnType: TColumnType;
  const AText: string; const AFormat: TFormatSettings);

/// <summary>
///   <see cref="AssignBindingFromText"/> 로 이 필드에 쓰기 전에, 쓰지 않고 알 수 있는 잘못: 글자 수, 형식, 범위, 비울 수 없는 필드.
/// </summary>
/// <remarks>필드의 <c>OnValidate</c> 와 데이터베이스의 제약은 여기서 알 수 없다. 저장할 때 드러난다.</remarks>
/// <returns>받을 수 없는 까닭. 잘못이 없으면 빈 글.</returns>
function FieldTextError(AField: TField; AColumnType: TColumnType; const AText: string; const AFormat: TFormatSettings): string;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.DataSetBinding,
  Vcl.Edit,
  Vcl.DbNumberEdit;
{$ENDREGION}

procedure AddFieldLimits(AField: TField; var AContext: TInplaceEditContext);
begin
  var LMin, LMax: TDecimal;
  if (AField = nil) or not FieldRange(AField, LMin, LMax) then
  begin
    Exit;
  end;

  var LValue: Double;
  if not AContext.HasMinValue and LMin.TryToDouble(LValue) then
  begin
    AContext.HasMinValue := True;
    AContext.MinValue := LValue;
  end;

  if not AContext.HasMaxValue and LMax.TryToDouble(LValue) then
  begin
    AContext.HasMaxValue := True;
    AContext.MaxValue := LValue;
  end;
end;

procedure MapFieldToEditor(const AField: TField; out AColumnType: TColumnType;
  out AEditorKind: TEditorKind);
begin
  MapFieldTypeToEditor(AField.DataType, AColumnType, AEditorKind);
end;

procedure MapFieldTypeToEditor(AFieldType: TFieldType; out AColumnType: TColumnType;
  out AEditorKind: TEditorKind);
begin
  case AFieldType of
    ftShortint, ftByte, ftSmallint, ftWord, ftInteger, ftLongWord, ftLargeint:
      begin
        AColumnType := ctNumber;
        AEditorKind := ekSpin;
      end;

    ftSingle, ftFloat, ftCurrency, ftBCD, ftFMTBcd, ftExtended:
      begin
        AColumnType := ctNumber;
        AEditorKind := ekText;
      end;

    ftBoolean:
      begin
        AColumnType := ctBoolean;
        AEditorKind := ekCheckBox;
      end;

    ftDate, ftDateTime, ftTimeStamp:
      begin
        AColumnType := ctDate;
        AEditorKind := ekDate;
      end;

    { 주의: 시각만 든 필드는 글로 편집한다 — 날짜 편집기는 「14:30:00」 을 읽지 못해 오늘 날짜로 열고, 확정하면 시각이
      00:00:00 으로 지워졌다. }
    ftTime:
      begin
        AColumnType := ctText;
        AEditorKind := ekText;
      end;

    ftBlob, ftGraphic:
      begin
        AColumnType := ctBlob;
        AEditorKind := ekImage;
      end;
  else
    begin
      AColumnType := ctText;
      AEditorKind := ekText;
    end;
  end;
end;

// 그리드의 날짜 편집기가 빈 칸에 쓰는 ISO 꼴(yyyy-mm-dd, 뒤에 시각이 붙을 수 있다)을 로캘과 무관하게 읽는다.
function TryIsoDateTime(const AText: string; out AValue: TDateTime): Boolean;
begin
  var LText := Trim(AText);
  if (Length(LText) < 10) or (LText[5] <> '-') or (LText[8] <> '-') then
  begin
    Exit(False);
  end;

  var LIso := TFormatSettings.Invariant;
  LIso.DateSeparator := '-';
  LIso.ShortDateFormat := 'yyyy-mm-dd';
  LIso.TimeSeparator := ':';
  Result := TryStrToDateTime(LText.Replace('T', ' '), AValue, LIso);
end;

procedure AssignBindingFromText(const ABinding: IFieldBinding; AColumnType: TColumnType;
  const AText: string; const AFormat: TFormatSettings);
begin
  // ctBoolean 은 빈값을 NULL 이 아니라 False 로 저장(체크박스 미체크 = False).
  if AColumnType = ctBoolean then
  begin
    ABinding.SetAsBoolean(SameText(AText, 'True') or (AText = '1') or SameText(AText, 'Y'));

    Exit;
  end;

  if AText = '' then
  begin
    ABinding.Clear;

    Exit;
  end;

  case AColumnType of
    ctNumber:
    begin
      { 주의: 정수 필드는 실수를 거치지 않는다 — Double 은 2^53 을 넘는 Largeint 를 반올림하고, 「2.5」 를 조용히 2 로
        넣었다. 정수가 아니면 EConvertError 로 알린다. }
      if ABinding.FieldInfo.DataType = dtInteger then
      begin
        ABinding.SetAsInteger(StrToInt64(Trim(AText)));
      end
      else
      begin
        { Double 은 15자리까지만 담는다 — 적힌 자릿수를 그대로 준다 }
        var LDecimals: IDecimalFieldBinding;
        var LNumber: TDecimal;
        if Supports(ABinding, IDecimalFieldBinding, LDecimals) and TDecimal.TryParse(AText, LNumber, AFormat) then
        begin
          LDecimals.SetAsDecimal(LNumber);
        end
        else
        begin
          ABinding.SetAsFloat(StrToFloat(AText, AFormat));
        end;
      end;
    end;

    ctDate:
    begin
      { 주의: 날짜 편집기는 빈 칸에서 고른 날을 ISO 꼴로 돌려준다 — 로캘 서식으로만 읽으면 ko-KR 밖(en-US·de-DE)에서
        EConvertError 로 입력이 버려졌다. }
      var LValue: TDateTime;
      if not TryIsoDateTime(AText, LValue) then
      begin
        LValue := StrToDateTime(AText, AFormat);
      end;

      ABinding.SetAsDateTime(LValue);
    end;
  else
    begin
      ABinding.SetText(AText);
    end;
  end;
end;

{ 정수 필드가 담는 범위. 필드에 정한 범위는 FieldRange 가 준다 }
function StoredRange(AField: TField; out AMin, AMax: Int64): Boolean;

  procedure Take(AFrom, ATo: Int64);
  begin
    AMin := AFrom;
    AMax := ATo;
  end;

begin
  Take(0, 0);
  Result := True;
  case AField.DataType of
    ftShortint:
      Take(Low(ShortInt), High(ShortInt));
    ftByte:
      Take(Low(Byte), High(Byte));
    ftSmallint:
      Take(Low(SmallInt), High(SmallInt));
    ftWord:
      Take(Low(Word), High(Word));
    ftInteger:
      Take(Low(Integer), High(Integer));
    ftLongWord:
      Take(Low(Cardinal), High(Cardinal));
  else
    Result := False;
  end;
end;

function FieldTextError(AField: TField; AColumnType: TColumnType; const AText: string; const AFormat: TFormatSettings): string;
begin
  Result := '';

  { 미체크는 거짓이다. 앱이 글을 풀어 쓰는 필드의 규칙은 앱만 안다 }
  if (AColumnType = ctBoolean) or Assigned(AField.OnSetText) then
  begin
    Exit;
  end;

  if AText = '' then
  begin
    Exit(if AField.Required then SLangDef('input.required', '필수 입력 항목입니다.') else '');
  end;

  if AColumnType = ctDate then
  begin
    var LDate: TDateTime;
    Exit(if TryIsoDateTime(AText, LDate) or TryStrToDateTime(AText, LDate, AFormat) then ''
      else SLangDef('input.date', '날짜가 맞지 않습니다. 다시 입력하십시오.'));
  end;

  if AColumnType <> ctNumber then
  begin
    { 필드보다 긴 글은 잘려 보이고, 그 잘린 글을 고쳐 저장하면 잘린 값이 남는다 }
    var LTooLong := ((AField is TStringField) or (AField is TWideStringField)) and (AField.Size > 0) and
      (Length(AText) > AField.Size);

    Exit(if LTooLong then Format(SLangDef('input.maxlength', '%d자 이하로 입력하십시오.'), [AField.Size]) else '');
  end;

  var LNumber: TDecimal;
  var LWhole: Int64;
  var LReal: Double;
  if FieldTypeToDataType(AField.DataType) = dtInteger then
  begin
    if not TryStrToInt64(Trim(AText), LWhole) then
    begin
      Exit(SLangDef('input.whole', '정수로 입력하십시오.'));
    end;

    LNumber := LWhole;
    var LLow, LHigh: Int64;
    if StoredRange(AField, LLow, LHigh) and ((LWhole < LLow) or (LWhole > LHigh)) then
    begin
      Exit(OutsideRange(IntToStr(LLow), IntToStr(LHigh)));
    end;
  end
  else
  if not TDecimal.TryParse(AText, LNumber, AFormat) then
  begin
    { 자릿수가 십진수를 넘는 실수 }
    Exit(if TryStrToFloat(AText, LReal, AFormat) then '' else SLangDef('input.pattern', '형식이 맞지 않습니다.'));
  end;

  var LMin, LMax: TDecimal;
  if FieldRange(AField, LMin, LMax) and ((LNumber < LMin) or (LNumber > LMax)) then
  begin
    Result := OutsideRange(LMin.ToString, LMax.ToString);
  end;
end;

end.
