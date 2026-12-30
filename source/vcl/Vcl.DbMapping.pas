/// <summary>
///   Shared conversion rules between dataset fields and grid-family controls.
/// </summary>
/// <remarks>
///   Warning: split out so that the horizontal and vertical grids use the same rules. If only one had them, the same
///   field would open with different editors or the same input be saved differently, and the difference would show
///   only when the user looks at the two screens in turn.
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
///   Decides the column type and editor kind suited to the field type.
/// </summary>
/// <param name="AField">Target field.</param>
/// <param name="AColumnType">Logical type used for display and sorting.</param>
/// <param name="AEditorKind">In-place editor kind.</param>
procedure MapFieldToEditor(const AField: TField; out AColumnType: TColumnType;
  out AEditorKind: TEditorKind);

/// <summary>The same mapping from the field type alone — for datasets without field objects (FieldDefs only).</summary>
procedure MapFieldTypeToEditor(AFieldType: TFieldType; out AColumnType: TColumnType;
  out AEditorKind: TEditorKind);

/// <summary>Fills the side of the range that the column (row) did not set from the field. Left as is if the field is nil.</summary>
procedure AddFieldLimits(AField: TField; var AContext: TInplaceEditContext);

/// <summary>
///   Writes a string received from the screen to a binding using the typed accessor matching the column type.
/// </summary>
/// <remarks>
///   Passing everything as strings would make the source parse again, and numbers and dates would break on the round
///   trip depending on locale. An empty string is treated as clearing the value (<c>Clear</c>), except for
///   <c>ctBoolean</c>, which is stored as False — a check box's "unchecked" is false, not no value.
/// </remarks>
/// <param name="ABinding">Target binding to write. The caller opens the edit state beforehand.</param>
/// <param name="AColumnType">Logical type of the column (row).</param>
/// <param name="AText">String received from the screen.</param>
/// <param name="AFormat">Format settings used to parse numbers and dates.</param>
/// <exception cref="EConvertError">Raised if the string cannot be converted to a number or date.</exception>
procedure AssignBindingFromText(const ABinding: IFieldBinding; AColumnType: TColumnType;
  const AText: string; const AFormat: TFormatSettings);

/// <summary>
///   Errors that can be known without writing, before writing to this field with
///   <see cref="AssignBindingFromText"/>: length, format, range, fields that cannot be empty.
/// </summary>
/// <remarks>The field's <c>OnValidate</c> and database constraints cannot be known here. They show at save time.</remarks>
/// <returns>Reason it cannot be accepted. Empty text if there is no error.</returns>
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
