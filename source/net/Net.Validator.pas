{******************************************************************************}
{                                                                              }
{       Input validator: declare record/class field rules with RTTI attributes             }
{                                                                              }
{******************************************************************************}
unit Net.Validator;

(*
  Declares validation rules on record/class fields with attributes and validates them at once.

  Supported attributes:
    [VRequired]              required (blank/empty strings forbidden)
    [VMin(n)]                integer/real minimum
    [VMax(n)]                integer/real maximum
    [VMinLength(n)]          minimum string length
    [VMaxLength(n)]          maximum string length
    [VPattern('regex')]      string regex match
    [VEmail]                 email format
    [VOneOf('a,b,c')]        list of allowed values

  Usage:
    type
      TLoginReq = record
        [VRequired] [VMinLength(3)] [VMaxLength(50)] [VPattern('^[a-zA-Z0-9_]+$')]
        username: string;
        [VRequired] [VMinLength(8)]
        password: string;
        [VEmail]
        email: string;
        [VMin(1)] [VMax(120)]
        age: Integer;
      end;

    var R: TLoginReq; ... ;
    var Res := TValidator.Validate<TLoginReq>(R);
    if not Res.Valid then
      for var E in Res.Errors do Writeln(E.Field, ': ', E.Message);

  HTTP integration:
    var R := TJsonBind.Body<TLoginReq>(AContext.Request);
    TValidator.ValidateOrRaise<TLoginReq>(R);   // raises EHttpStatus(422) on failure
*)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  System.TypInfo,
  System.RegularExpressions,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>Exception class related to validation.</summary>
  EValidation = class(Exception);

  /// <summary>Required.</summary>
  VRequiredAttribute = class(TCustomAttribute);

  /// <summary>Minimum value constraint of a numeric field.</summary>
  VMinAttribute = class(TCustomAttribute)
  private FValue: Double;
  public constructor Create(const AValue: Double);
    /// <summary>Minimum value.</summary>
    property Value: Double read FValue;
  end;

  /// <summary>Maximum value constraint of a numeric field.</summary>
  VMaxAttribute = class(TCustomAttribute)
  private FValue: Double;
  public constructor Create(const AValue: Double);
    /// <summary>Maximum value.</summary>
    property Value: Double read FValue;
  end;

  /// <summary>Minimum length constraint of a string field.</summary>
  VMinLengthAttribute = class(TCustomAttribute)
  private FValue: Integer;
  public constructor Create(const AValue: Integer);
    /// <summary>Minimum length.</summary>
    property Value: Integer read FValue;
  end;

  /// <summary>Maximum length constraint of a string field.</summary>
  VMaxLengthAttribute = class(TCustomAttribute)
  private FValue: Integer;
  public constructor Create(const AValue: Integer);
    /// <summary>Maximum length.</summary>
    property Value: Integer read FValue;
  end;

  /// <summary>Constraint that a string field must match a regex pattern.</summary>
  VPatternAttribute = class(TCustomAttribute)
  private FPattern: string;
  public constructor Create(const APattern: string);
    /// <summary>Regex pattern.</summary>
    property Pattern: string read FPattern;
  end;

  /// <summary>Email format constraint.</summary>
  VEmailAttribute = class(TCustomAttribute);

  /// <summary>Constraint that the value must be one of an allowed list.</summary>
  VOneOfAttribute = class(TCustomAttribute)
  private FValuesCsv: string;
  public constructor Create(const AValuesCsv: string);
    /// <summary>List of allowed values (comma separated).</summary>
    property ValuesCsv: string read FValuesCsv;
  end;

  /// <summary>One validation error: field name, rule name, message.</summary>
  TValidationError = record
    Field: string;
    Rule: string;
    Message: string;
  end;

  /// <summary>Validation result. Valid is True if there are no errors.</summary>
  TValidationResult = record
    Valid: Boolean;
    Errors: TArray<TValidationError>;
    /// <summary>Converts to a JSON string containing Valid and Errors.</summary>
    function ToJson: string;
  end;

  /// <summary>Validator that checks record and class fields by RTTI attributes (VMin etc.).</summary>
  TValidator = class
  strict private
    class procedure CheckField(const AField: TRttiField; const AValue: TValue;
      var AResult: TValidationResult); static;
    class procedure AddError(var AResult: TValidationResult;
      const AField, ARule, AMsg: string); static;
  public
    /// <summary>Validates a record/class instance.</summary>
    class function Validate<T>(const AInstance: T): TValidationResult; static;
    /// <summary>Raises a 422 EHttpStatus if validation fails.</summary>
    class procedure ValidateOrRaise<T>(const AInstance: T); static;
  end;

implementation

uses
  System.Json,
  Net.Http.Exchange;

{$REGION 'attribute constructors'}
constructor VMinAttribute.Create(const AValue: Double); begin inherited Create; FValue := AValue; end;
constructor VMaxAttribute.Create(const AValue: Double); begin inherited Create; FValue := AValue; end;
constructor VMinLengthAttribute.Create(const AValue: Integer); begin inherited Create; FValue := AValue; end;
constructor VMaxLengthAttribute.Create(const AValue: Integer); begin inherited Create; FValue := AValue; end;
constructor VPatternAttribute.Create(const APattern: string); begin inherited Create; FPattern := APattern; end;
constructor VOneOfAttribute.Create(const AValuesCsv: string); begin inherited Create; FValuesCsv := AValuesCsv; end;
{$ENDREGION}

{ TValidationResult }

function TValidationResult.ToJson: string;
var
  LObj: TJsonObject;
  LArr: TJsonArray;
  LErr: TJsonObject;
begin
  LObj := TJsonObject.Create;
  try
    LObj.B['valid'] := Valid;
    LArr := LObj.A['errors'];
    for var E in Errors do
    begin
      LErr := LArr.AddObject;
      LErr.S['field'] := E.Field;
      LErr.S['rule'] := E.Rule;
      LErr.S['message'] := E.Message;
    end;
    Result := LObj.ToJSON;
  finally
    LObj.Free;
  end;
end;

{ TValidator }

class procedure TValidator.AddError(var AResult: TValidationResult;
  const AField, ARule, AMsg: string);
var
  LErr: TValidationError;
begin
  LErr.Field := AField;
  LErr.Rule := ARule;
  LErr.Message := AMsg;
  SetLength(AResult.Errors, Length(AResult.Errors) + 1);
  AResult.Errors[High(AResult.Errors)] := LErr;
  AResult.Valid := False;
end;

class procedure TValidator.CheckField(const AField: TRttiField; const AValue: TValue;
  var AResult: TValidationResult);
var
  LValue: TValue;
  LKind: TTypeKind;

  function _Num: Double;
  begin
    case LKind of
      tkInteger, tkInt64: Result := LValue.AsInt64;
      tkFloat: Result := LValue.AsExtended;
    else
      Result := 0;
    end;
  end;

  function _Str: string;
  begin
    if (LKind in [tkString, tkUString, tkLString, tkWString]) then
      Result := LValue.AsString
    else
      Result := '';
  end;

var
  LName: string;
  LAttr: TCustomAttribute;
  LStr: string;
  LNum: Double;
begin
  LName := AField.Name;
  { the rules are about the value of an Integer?; nil has none, and only breaks [VRequired] }
  LValue := AValue.NullableValue;
  LKind := if LValue.IsEmpty then AField.FieldType.TypeKind else LValue.Kind;
  if AValue.IsNullable and LValue.IsEmpty then
  begin
    if AField.GetAttribute<VRequiredAttribute> <> nil then
      AddError(AResult, LName, 'required', LName + ' is required');
    Exit;
  end;

  for LAttr in AField.GetAttributes do
  begin
    if (LAttr is VRequiredAttribute) then
    begin
      LStr := _Str;
      if (LKind in [tkString, tkUString, tkLString, tkWString])
         and (Trim(LStr) = '') then
        AddError(AResult, LName, 'required', LName + ' is required')
      { a 0 in an Integer? is a value that was given }
      else if not AValue.IsNullable and (LKind in [tkInteger, tkInt64]) and (LValue.AsInt64 = 0) then
        AddError(AResult, LName, 'required', LName + ' is required');
    end
    else if (LAttr is VMinAttribute) then
    begin
      LNum := _Num;
      if (LNum < (LAttr as VMinAttribute).Value) then
        AddError(AResult, LName, 'min',
          Format('%s must be >= %g', [LName, (LAttr as VMinAttribute).Value]));
    end
    else if (LAttr is VMaxAttribute) then
    begin
      LNum := _Num;
      if (LNum > (LAttr as VMaxAttribute).Value) then
        AddError(AResult, LName, 'max',
          Format('%s must be <= %g', [LName, (LAttr as VMaxAttribute).Value]));
    end
    else if (LAttr is VMinLengthAttribute) then
    begin
      LStr := _Str;
      if (Length(LStr) < (LAttr as VMinLengthAttribute).Value) then
        AddError(AResult, LName, 'minLength',
          Format('%s must be at least %d chars', [LName, (LAttr as VMinLengthAttribute).Value]));
    end
    else if (LAttr is VMaxLengthAttribute) then
    begin
      LStr := _Str;
      if (Length(LStr) > (LAttr as VMaxLengthAttribute).Value) then
        AddError(AResult, LName, 'maxLength',
          Format('%s must be at most %d chars', [LName, (LAttr as VMaxLengthAttribute).Value]));
    end
    else if (LAttr is VPatternAttribute) then
    begin
      LStr := _Str;
      if (LStr <> '') and not TRegEx.IsMatch(LStr, (LAttr as VPatternAttribute).Pattern) then
        AddError(AResult, LName, 'pattern', LName + ' format invalid');
    end
    else if (LAttr is VEmailAttribute) then
    begin
      LStr := _Str;
      if (LStr <> '') and not TRegEx.IsMatch(LStr,
           '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$') then
        AddError(AResult, LName, 'email', LName + ' must be a valid email');
    end
    else if (LAttr is VOneOfAttribute) then
    begin
      LStr := _Str;
      if (LStr <> '') then
      begin
        var LOk := False;
        for var LV in (LAttr as VOneOfAttribute).ValuesCsv.Split([',']) do
          if SameText(Trim(LV), LStr) then begin LOk := True; Break; end;
        if not LOk then
          AddError(AResult, LName, 'oneOf',
            LName + ' must be one of ' + (LAttr as VOneOfAttribute).ValuesCsv);
      end;
    end;
  end;
end;

class function TValidator.Validate<T>(const AInstance: T): TValidationResult;
var
  LCtx: TRttiContext;
  LType: TRttiType;
  LField: TRttiField;
  LValue: TValue;
  LPtr: Pointer;
begin
  Result := Default(TValidationResult);
  Result.Valid := True;

  LCtx := TRttiContext.Create;
  try
    LType := LCtx.GetType(TypeInfo(T));
    if (LType = nil) then
      raise EValidation.Create('No RTTI for T');

    if (LType.TypeKind = tkRecord) then
      LPtr := @AInstance
    else if (LType.TypeKind = tkClass) then
      LPtr := PPointer(@AInstance)^
    else
      raise EValidation.Create('Validate<T>: T must be record or class');

    for LField in LType.GetFields do
    begin
      LValue := LField.GetValue(LPtr);
      CheckField(LField, LValue, Result);
    end;
  finally
    LCtx.Free;
  end;
end;

class procedure TValidator.ValidateOrRaise<T>(const AInstance: T);
var
  LRes: TValidationResult;
  LExc: EHttpStatus;
begin
  LRes := Validate<T>(AInstance);
  if LRes.Valid then Exit;
  LExc := EHttpStatus.Create(LRes.ToJson, 422);
  raise LExc;
end;

end.
