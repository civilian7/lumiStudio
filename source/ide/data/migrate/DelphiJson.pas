{ Delphi's JSON classes (DBXJSON, System.JSON) with the names and the ownership Delphi's code expects: a tree of values
  that each belong to what holds them. lumi migrate puts this unit into a project that uses them; from then on it is the
  project's own. New code: TJsonObject of System.Json.

  Different from Delphi's: no TJSONReader and TJSONWriter, no FormatSettings of its own (numbers are always with a point). }
unit DelphiJson;

interface

uses
  System.SysUtils, System.Classes, System.TypInfo, System.Rtti, System.Generics.Collections;

type
  EJSONException = class(Exception);
  EJSONParseException = class(EJSONException);

  TJSONAncestor = class(TObject)
  private
    FOwned: Boolean;
  protected
    { AIsAscii: letters beyond ASCII as \uXXXX }
    procedure Write(AInto: TStringBuilder; AIsAscii: Boolean; AIndentation, ADepth: Integer); virtual; abstract;
    function IsNull: Boolean; virtual;
  public
    constructor Create;
    { the text of a value without quotes; an object and an array have none }
    function Value: string; virtual;
    function ToString: string; override;
    function ToJSON: string;
    function Format(AIndentation: Integer = 4): string;
    function Clone: TJSONAncestor; virtual; abstract;
    property Null: Boolean read IsNull;
    { False: what holds it does not free it }
    property Owned: Boolean read FOwned write FOwned;
  end;

  TJSONValue = class(TJSONAncestor)
  private
    function Converted(AType: PTypeInfo; out AResult: TValue): Boolean;
  public
    { APath: name.name[0].name }
    function FindValue(const APath: string): TJSONValue;
    function GetValue<T>(const APath: string = ''): T; overload;
    function GetValue<T>(const APath: string; const ADefault: T): T; overload;
    function TryGetValue<T>(out AValue: T): Boolean; overload;
    function TryGetValue<T>(const APath: string; out AValue: T): Boolean; overload;
    function AsType<T>: T;
  end;

  TJSONString = class(TJSONValue)
  private
    FText: string;
  protected
    procedure Write(AInto: TStringBuilder; AIsAscii: Boolean; AIndentation, ADepth: Integer); override;
  public
    constructor Create; overload;
    constructor Create(const AValue: string); overload;
    function Value: string; override;
    function Clone: TJSONAncestor; override;
  end;

  TJSONNumber = class(TJSONString)
  private
    function GetAsDouble: Double;
    function GetAsInt: Integer;
    function GetAsInt64: Int64;
  protected
    procedure Write(AInto: TStringBuilder; AIsAscii: Boolean; AIndentation, ADepth: Integer); override;
  public
    constructor Create(const AValue: Double); overload;
    constructor Create(const AValue: Integer); overload;
    constructor Create(const AValue: Int64); overload;
    constructor Create(const AValue: string); overload;
    function Clone: TJSONAncestor; override;
    property AsDouble: Double read GetAsDouble;
    property AsInt: Integer read GetAsInt;
    property AsInt64: Int64 read GetAsInt64;
  end;

  TJSONBool = class(TJSONValue)
  private
    FIsTrue: Boolean;
  protected
    procedure Write(AInto: TStringBuilder; AIsAscii: Boolean; AIndentation, ADepth: Integer); override;
  public
    constructor Create(AValue: Boolean);
    function Value: string; override;
    function Clone: TJSONAncestor; override;
    property AsBoolean: Boolean read FIsTrue;
  end;

  TJSONTrue = class(TJSONBool)
  public
    constructor Create;
    function Clone: TJSONAncestor; override;
  end;

  TJSONFalse = class(TJSONBool)
  public
    constructor Create;
    function Clone: TJSONAncestor; override;
  end;

  TJSONNull = class(TJSONValue)
  protected
    procedure Write(AInto: TStringBuilder; AIsAscii: Boolean; AIndentation, ADepth: Integer); override;
    function IsNull: Boolean; override;
  public
    function Value: string; override;
    function Clone: TJSONAncestor; override;
  end;

  TJSONPair = class(TJSONAncestor)
  private
    FName: TJSONString;
    FValue: TJSONValue;
    procedure SetName(AValue: TJSONString);
    procedure SetValue(AValue: TJSONValue);
  protected
    procedure Write(AInto: TStringBuilder; AIsAscii: Boolean; AIndentation, ADepth: Integer); override;
  public
    constructor Create(AName: TJSONString; AValue: TJSONValue); overload;
    constructor Create(const AName: string; AValue: TJSONValue); overload;
    constructor Create(const AName, AValue: string); overload;
    destructor Destroy; override;
    function Clone: TJSONAncestor; override;
    property JsonString: TJSONString read FName write SetName;
    property JsonValue: TJSONValue read FValue write SetValue;
  end;

  TJSONObject = class(TJSONValue)
  private
    FPairs: TList<TJSONPair>;
    function GetCount: Integer;
    function GetPair(AIndex: Integer): TJSONPair;
    function GetNamed(const AName: string): TJSONValue;
  protected
    procedure Write(AInto: TStringBuilder; AIsAscii: Boolean; AIndentation, ADepth: Integer); override;
  public
    constructor Create; overload;
    constructor Create(APair: TJSONPair); overload;
    destructor Destroy; override;
    { nil: the text is no JSON }
    class function ParseJSONValue(const AData: string; AUseBool: Boolean = False; ARaiseExc: Boolean = False): TJSONValue; overload; static;
    class function ParseJSONValue(const AData: TBytes; AOffset: Integer; AIsUtf8: Boolean = True): TJSONValue; overload; static;
    class function ParseJSONValue(const AData: TBytes; AOffset, ALength: Integer; AIsUtf8: Boolean = True): TJSONValue; overload; static;
    { the pairs of a text into this one: how far it read; below 0 it is no JSON object }
    function Parse(const AData: TBytes; APos: Integer; AUseBool: Boolean = False): Integer;
    function Size: Integer;
    function Get(AIndex: Integer): TJSONPair; overload;
    function Get(const AName: string): TJSONPair; overload;
    function GetValue(const AName: string): TJSONValue; overload;
    function AddPair(APair: TJSONPair): TJSONObject; overload;
    function AddPair(AName: TJSONString; AValue: TJSONValue): TJSONObject; overload;
    function AddPair(const AName: string; AValue: TJSONValue): TJSONObject; overload;
    function AddPair(const AName, AValue: string): TJSONObject; overload;
    function AddPair(const AName: string; const AValue: Integer): TJSONObject; overload;
    function AddPair(const AName: string; const AValue: Int64): TJSONObject; overload;
    function AddPair(const AName: string; const AValue: Double): TJSONObject; overload;
    function AddPair(const AName: string; const AValue: Boolean): TJSONObject; overload;
    { the pair is the caller's then }
    function RemovePair(const AName: string): TJSONPair;
    function Clone: TJSONAncestor; override;
    function GetEnumerator: TList<TJSONPair>.TEnumerator;
    property Count: Integer read GetCount;
    property Pairs[AIndex: Integer]: TJSONPair read GetPair;
    property Values[const AName: string]: TJSONValue read GetNamed;
  end;

  TJSONArray = class(TJSONValue)
  private
    FItems: TList<TJSONValue>;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TJSONValue;
  protected
    procedure Write(AInto: TStringBuilder; AIsAscii: Boolean; AIndentation, ADepth: Integer); override;
  public
    constructor Create; overload;
    constructor Create(AFirst: TJSONValue); overload;
    constructor Create(const AFirst, ASecond: string); overload;
    destructor Destroy; override;
    function Size: Integer;
    function Get(AIndex: Integer): TJSONValue;
    procedure AddElement(AValue: TJSONValue);
    function Add(const AValue: string): TJSONArray; overload;
    function Add(const AValue: Integer): TJSONArray; overload;
    function Add(const AValue: Double): TJSONArray; overload;
    function Add(const AValue: Boolean): TJSONArray; overload;
    function Add(AValue: TJSONObject): TJSONArray; overload;
    function Add(AValue: TJSONArray): TJSONArray; overload;
    { the value is the caller's then }
    function Remove(AIndex: Integer): TJSONValue;
    function Clone: TJSONAncestor; override;
    function GetEnumerator: TList<TJSONValue>.TEnumerator;
    property Count: Integer read GetCount;
    property Items[AIndex: Integer]: TJSONValue read GetItem;
  end;

implementation

uses
  System.Math;

const
  { deeper than any real data; a text made to be deep would use up the stack }
  DeepestLevel = 1000;

type
  { reads one text. Fails with EJSONParseException }
  TJSONText = record
  private
    Text: string;
    At: Integer;
    IsBool: Boolean;
    procedure Fail(const AWhat: string);
    procedure SkipSpace;
    function Look: Char;
    function ReadString: string;
    function ReadNumber: string;
    function ReadWord(const AWord: string): Boolean;
    function ReadValue(ADepth: Integer): TJSONValue;
    procedure ReadPairs(AInto: TJSONObject; ADepth: Integer);
  end;

procedure WriteText(AInto: TStringBuilder; const AText: string; AIsAscii: Boolean);
begin
  AInto.Append('"');
  for var Letter in AText do
    case Letter of
      '"': AInto.Append('\"');
      '\': AInto.Append('\\');
      #8: AInto.Append('\b');
      #9: AInto.Append('\t');
      #10: AInto.Append('\n');
      #12: AInto.Append('\f');
      #13: AInto.Append('\r');
    else
      if (Letter < ' ') or (AIsAscii and (Letter > #126)) then
        AInto.Append('\u' + IntToHex(Ord(Letter), 4))
      else
        AInto.Append(Letter);
    end;
  AInto.Append('"');
end;

procedure NewLine(AInto: TStringBuilder; AIndentation, ADepth: Integer);
begin
  if AIndentation > 0 then
    AInto.Append(sLineBreak + StringOfChar(' ', AIndentation * ADepth));
end;

procedure Release(AValue: TJSONAncestor);
begin
  if Assigned(AValue) and AValue.Owned then
    AValue.Free;
end;

{ TJSONText }

procedure TJSONText.Fail(const AWhat: string);
begin
  raise EJSONParseException.CreateFmt('%s at %d', [AWhat, At]);
end;

procedure TJSONText.SkipSpace;
begin
  while (At <= Length(Text)) and CharInSet(Text[At], [' ', #9, #10, #13]) do
    Inc(At);
end;

function TJSONText.Look: Char;
begin
  SkipSpace;
  Result := if At <= Length(Text) then Text[At] else #0;
end;

function TJSONText.ReadString: string;
begin
  if Look <> '"' then
    Fail('a string expected');
  Inc(At);
  var Into := autofree TStringBuilder.Create;
  while True do
  begin
    if At > Length(Text) then
      Fail('a string without an end');
    var Letter := Text[At];
    Inc(At);
    if Letter = '"' then
      Break;
    if Letter <> '\' then
    begin
      Into.Append(Letter);
      Continue;
    end;
    if At > Length(Text) then
      Fail('a string without an end');
    Letter := Text[At];
    Inc(At);
    case Letter of
      'b': Into.Append(#8);
      't': Into.Append(#9);
      'n': Into.Append(#10);
      'f': Into.Append(#12);
      'r': Into.Append(#13);
      'u':
        begin
          var Code := 0;
          for var I := At to At + 3 do
          begin
            if (I > Length(Text)) or not CharInSet(Text[I], ['0'..'9', 'a'..'f', 'A'..'F']) then
              Fail('four digits expected');
            Code := Code * 16 + StrToInt('$' + Text[I]);
          end;
          Into.Append(Char(Code));
          Inc(At, 4);
        end;
      '"', '\', '/': Into.Append(Letter);
    else
      Fail('an unknown escape');
    end;
  end;
  Result := Into.ToString;
end;

function TJSONText.ReadNumber: string;

  procedure Digits;
  begin
    var First := At;
    while (At <= Length(Text)) and CharInSet(Text[At], ['0'..'9']) do
      Inc(At);
    if At = First then
      Fail('a digit expected');
  end;

begin
  var First := At;
  if Text[At] = '-' then
    Inc(At);
  Digits;
  if (At <= Length(Text)) and (Text[At] = '.') then
  begin
    Inc(At);
    Digits;
  end;
  if (At <= Length(Text)) and CharInSet(Text[At], ['e', 'E']) then
  begin
    Inc(At);
    if (At <= Length(Text)) and CharInSet(Text[At], ['+', '-']) then
      Inc(At);
    Digits;
  end;
  Result := Copy(Text, First, At - First);
end;

function TJSONText.ReadWord(const AWord: string): Boolean;
begin
  Result := Copy(Text, At, Length(AWord)) = AWord;
  if Result then
    Inc(At, Length(AWord));
end;

procedure TJSONText.ReadPairs(AInto: TJSONObject; ADepth: Integer);
begin
  if Look <> '{' then
    Fail('an object expected');
  Inc(At);
  if Look = '}' then
  begin
    Inc(At);
    Exit;
  end;
  while True do
  begin
    var Name := ReadString;
    if Look <> ':' then
      Fail('a colon expected');
    Inc(At);
    AInto.AddPair(Name, ReadValue(ADepth + 1));
    var Letter := Look;
    Inc(At);
    if Letter = '}' then
      Exit;
    if Letter <> ',' then
      Fail('a comma expected');
  end;
end;

function TJSONText.ReadValue(ADepth: Integer): TJSONValue;
begin
  Result := nil;
  if ADepth > DeepestLevel then
    Fail('too deep');
  case Look of
    '{':
      begin
        var Made := TJSONObject.Create;
        try
          ReadPairs(Made, ADepth);
        except
          Made.Free;
          raise;
        end;
        Result := Made;
      end;
    '[':
      begin
        Inc(At);
        var Made := TJSONArray.Create;
        try
          if Look = ']' then
            Inc(At)
          else
            while True do
            begin
              Made.AddElement(ReadValue(ADepth + 1));
              var Letter := Look;
              Inc(At);
              if Letter = ']' then
                Break;
              if Letter <> ',' then
                Fail('a comma expected');
            end;
        except
          Made.Free;
          raise;
        end;
        Result := Made;
      end;
    '"': Result := TJSONString.Create(ReadString);
    '-', '0'..'9': Result := TJSONNumber.Create(ReadNumber);
  else
    if ReadWord('true') then
      Result := if IsBool then TJSONBool.Create(True) else TJSONTrue.Create
    else if ReadWord('false') then
      Result := if IsBool then TJSONBool.Create(False) else TJSONFalse.Create
    else if ReadWord('null') then
      Result := TJSONNull.Create
    else
      Fail('a value expected');
  end;
end;

{ TJSONAncestor }

constructor TJSONAncestor.Create;
begin
  inherited Create;
  FOwned := True;
end;

function TJSONAncestor.IsNull: Boolean;
begin
  Result := False;
end;

function TJSONAncestor.Value: string;
begin
  Result := '';
end;

function TJSONAncestor.ToString: string;
begin
  var Into := autofree TStringBuilder.Create;
  Write(Into, False, 0, 0);
  Result := Into.ToString;
end;

function TJSONAncestor.ToJSON: string;
begin
  var Into := autofree TStringBuilder.Create;
  Write(Into, True, 0, 0);
  Result := Into.ToString;
end;

function TJSONAncestor.Format(AIndentation: Integer): string;
begin
  var Into := autofree TStringBuilder.Create;
  Write(Into, False, AIndentation, 0);
  Result := Into.ToString;
end;

{ TJSONValue }

function TJSONValue.FindValue(const APath: string): TJSONValue;
begin
  Result := Self;
  var At := 1;
  while Assigned(Result) and (At <= Length(APath)) do
  begin
    if APath[At] = '[' then
    begin
      var Last := Pos(']', APath, At);
      var Which: Integer;
      if (Last = 0) or not TryStrToInt(Copy(APath, At + 1, Last - At - 1), Which) or not (Result is TJSONArray) or (Which < 0) or
        (Which >= TJSONArray(Result).Count) then
        Exit(nil);
      Result := TJSONArray(Result).Items[Which];
      At := Last + 1;
      Continue;
    end;
    if APath[At] = '.' then
    begin
      Inc(At);
      Continue;
    end;
    var First := At;
    while (At <= Length(APath)) and not CharInSet(APath[At], ['.', '[']) do
      Inc(At);
    if not (Result is TJSONObject) then
      Exit(nil);
    Result := TJSONObject(Result).GetValue(Copy(APath, First, At - First));
  end;
end;

function TJSONValue.Converted(AType: PTypeInfo; out AResult: TValue): Boolean;
begin
  Result := True;
  if AType.Kind = tkClass then
  begin
    AResult := TValue.From<TObject>(Self);
    Exit(InheritsFrom(GetTypeData(AType).ClassType));
  end;
  var IsText := (Self is TJSONString) or (Self is TJSONBool);
  if AType.Kind in [tkUString, tkString, tkLString, tkWString] then
  begin
    AResult := TValue.From<string>(Value);
    Exit(IsText or (Self is TJSONNull));
  end;
  if not IsText then
    Exit(False);
  if AType = TypeInfo(Boolean) then
  begin
    AResult := TValue.From<Boolean>(SameText(Value, 'true'));
    Exit(SameText(Value, 'true') or SameText(Value, 'false'));
  end;
  var Number: Double;
  var Whole: Int64;
  case AType.Kind of
    tkInteger:
      begin
        Result := TryStrToInt64(Value, Whole) and (Whole >= Low(Integer)) and (Whole <= High(Integer));
        if Result then
          AResult := TValue.From<Integer>(Integer(Whole));
      end;
    tkInt64:
      begin
        Result := TryStrToInt64(Value, Whole);
        AResult := TValue.From<Int64>(Whole);
      end;
    tkFloat:
      begin
        Result := TryStrToFloat(Value, Number, TFormatSettings.Invariant);
        AResult := TValue.From<Double>(Number);
      end;
  else
    Result := False;
  end;
end;

function TJSONValue.TryGetValue<T>(const APath: string; out AValue: T): Boolean;
begin
  AValue := Default(T);
  var Found := FindValue(APath);
  var Made: TValue;
  Result := Assigned(Found) and Found.Converted(TypeInfo(T), Made) and Made.TryAsType<T>(AValue);
end;

function TJSONValue.TryGetValue<T>(out AValue: T): Boolean;
begin
  Result := TryGetValue<T>('', AValue);
end;

function TJSONValue.GetValue<T>(const APath: string): T;
begin
  if not TryGetValue<T>(APath, Result) then
    raise EJSONException.CreateFmt('no value of that type: "%s"', [APath]);
end;

function TJSONValue.GetValue<T>(const APath: string; const ADefault: T): T;
begin
  if not TryGetValue<T>(APath, Result) then
    Result := ADefault;
end;

function TJSONValue.AsType<T>: T;
begin
  Result := GetValue<T>('');
end;

{ TJSONString }

constructor TJSONString.Create;
begin
  inherited Create;
end;

constructor TJSONString.Create(const AValue: string);
begin
  inherited Create;
  FText := AValue;
end;

function TJSONString.Value: string;
begin
  Result := FText;
end;

procedure TJSONString.Write(AInto: TStringBuilder; AIsAscii: Boolean; AIndentation, ADepth: Integer);
begin
  WriteText(AInto, FText, AIsAscii);
end;

function TJSONString.Clone: TJSONAncestor;
begin
  Result := TJSONString.Create(FText);
end;

{ TJSONNumber }

constructor TJSONNumber.Create(const AValue: Double);
begin
  inherited Create(FloatToStr(AValue, TFormatSettings.Invariant));
end;

constructor TJSONNumber.Create(const AValue: Integer);
begin
  inherited Create(IntToStr(AValue));
end;

constructor TJSONNumber.Create(const AValue: Int64);
begin
  inherited Create(IntToStr(AValue));
end;

constructor TJSONNumber.Create(const AValue: string);
begin
  inherited Create(AValue);
end;

function TJSONNumber.GetAsDouble: Double;
begin
  Result := StrToFloat(FText, TFormatSettings.Invariant);
end;

function TJSONNumber.GetAsInt: Integer;
begin
  Result := StrToInt(FText);
end;

function TJSONNumber.GetAsInt64: Int64;
begin
  Result := StrToInt64(FText);
end;

procedure TJSONNumber.Write(AInto: TStringBuilder; AIsAscii: Boolean; AIndentation, ADepth: Integer);
begin
  AInto.Append(FText);
end;

function TJSONNumber.Clone: TJSONAncestor;
begin
  Result := TJSONNumber.Create(FText);
end;

{ TJSONBool, TJSONTrue, TJSONFalse, TJSONNull }

constructor TJSONBool.Create(AValue: Boolean);
begin
  inherited Create;
  FIsTrue := AValue;
end;

function TJSONBool.Value: string;
begin
  Result := if FIsTrue then 'true' else 'false';
end;

procedure TJSONBool.Write(AInto: TStringBuilder; AIsAscii: Boolean; AIndentation, ADepth: Integer);
begin
  AInto.Append(Value);
end;

function TJSONBool.Clone: TJSONAncestor;
begin
  Result := TJSONBool.Create(FIsTrue);
end;

constructor TJSONTrue.Create;
begin
  inherited Create(True);
end;

function TJSONTrue.Clone: TJSONAncestor;
begin
  Result := TJSONTrue.Create;
end;

constructor TJSONFalse.Create;
begin
  inherited Create(False);
end;

function TJSONFalse.Clone: TJSONAncestor;
begin
  Result := TJSONFalse.Create;
end;

function TJSONNull.IsNull: Boolean;
begin
  Result := True;
end;

function TJSONNull.Value: string;
begin
  Result := 'null';
end;

procedure TJSONNull.Write(AInto: TStringBuilder; AIsAscii: Boolean; AIndentation, ADepth: Integer);
begin
  AInto.Append('null');
end;

function TJSONNull.Clone: TJSONAncestor;
begin
  Result := TJSONNull.Create;
end;

{ TJSONPair }

constructor TJSONPair.Create(AName: TJSONString; AValue: TJSONValue);
begin
  inherited Create;
  FName := AName;
  FValue := AValue;
end;

constructor TJSONPair.Create(const AName: string; AValue: TJSONValue);
begin
  Create(TJSONString.Create(AName), AValue);
end;

constructor TJSONPair.Create(const AName, AValue: string);
begin
  Create(TJSONString.Create(AName), TJSONString.Create(AValue));
end;

destructor TJSONPair.Destroy;
begin
  Release(FName);
  Release(FValue);
  inherited;
end;

procedure TJSONPair.SetName(AValue: TJSONString);
begin
  if AValue = FName then
    Exit;
  Release(FName);
  FName := AValue;
end;

procedure TJSONPair.SetValue(AValue: TJSONValue);
begin
  if AValue = FValue then
    Exit;
  Release(FValue);
  FValue := AValue;
end;

procedure TJSONPair.Write(AInto: TStringBuilder; AIsAscii: Boolean; AIndentation, ADepth: Integer);
begin
  FName.Write(AInto, AIsAscii, AIndentation, ADepth);
  AInto.Append(if AIndentation > 0 then ': ' else ':');
  if Assigned(FValue) then
    FValue.Write(AInto, AIsAscii, AIndentation, ADepth)
  else
    AInto.Append('null');
end;

function TJSONPair.Clone: TJSONAncestor;
begin
  Result := TJSONPair.Create(FName.Value, if Assigned(FValue) then TJSONValue(FValue.Clone) else nil);
end;

{ TJSONObject }

constructor TJSONObject.Create;
begin
  inherited Create;
  FPairs := TList<TJSONPair>.Create;
end;

constructor TJSONObject.Create(APair: TJSONPair);
begin
  Create;
  AddPair(APair);
end;

destructor TJSONObject.Destroy;
begin
  if Assigned(FPairs) then
    for var Pair in FPairs do
      Release(Pair);
  FPairs.Free;
  inherited;
end;

class function TJSONObject.ParseJSONValue(const AData: string; AUseBool, ARaiseExc: Boolean): TJSONValue;
begin
  Result := nil;
  var Reader := Default(TJSONText);
  Reader.Text := AData;
  Reader.At := 1;
  Reader.IsBool := AUseBool;
  { a byte order mark }
  if AData.StartsWith(#$FEFF) then
    Reader.At := 2;
  try
    Result := Reader.ReadValue(0);
    Reader.SkipSpace;
    if Reader.At <= Length(AData) then
      Reader.Fail('more than one value');
  except
    on Error: EJSONParseException do
    begin
      FreeAndNil(Result);
      if ARaiseExc then
        raise;
    end;
  end;
end;

class function TJSONObject.ParseJSONValue(const AData: TBytes; AOffset: Integer; AIsUtf8: Boolean): TJSONValue;
begin
  Result := ParseJSONValue(AData, AOffset, Length(AData) - AOffset, AIsUtf8);
end;

class function TJSONObject.ParseJSONValue(const AData: TBytes; AOffset, ALength: Integer; AIsUtf8: Boolean): TJSONValue;
begin
  { what follows the last value of a buffer that is too long: zeros }
  while (ALength > 0) and (AData[AOffset + ALength - 1] = 0) do
    Dec(ALength);
  Result := ParseJSONValue((if AIsUtf8 then TEncoding.UTF8 else TEncoding.ANSI).GetString(AData, AOffset, ALength));
end;

function TJSONObject.Parse(const AData: TBytes; APos: Integer; AUseBool: Boolean): Integer;
begin
  var Reader := Default(TJSONText);
  Reader.Text := TEncoding.UTF8.GetString(AData, APos, Length(AData) - APos);
  Reader.At := 1;
  Reader.IsBool := AUseBool;
  try
    Reader.ReadPairs(Self, 0);
    Result := APos + TEncoding.UTF8.GetByteCount(Copy(Reader.Text, 1, Reader.At - 1));
  except
    on Error: EJSONParseException do
      Result := -Reader.At;
  end;
end;

function TJSONObject.GetCount: Integer;
begin
  Result := FPairs.Count;
end;

function TJSONObject.Size: Integer;
begin
  Result := FPairs.Count;
end;

function TJSONObject.GetPair(AIndex: Integer): TJSONPair;
begin
  Result := FPairs[AIndex];
end;

function TJSONObject.Get(AIndex: Integer): TJSONPair;
begin
  Result := if (AIndex >= 0) and (AIndex < FPairs.Count) then FPairs[AIndex] else nil;
end;

function TJSONObject.Get(const AName: string): TJSONPair;
begin
  for var Pair in FPairs do
    if Pair.JsonString.Value = AName then
      Exit(Pair);
  Result := nil;
end;

function TJSONObject.GetValue(const AName: string): TJSONValue;
begin
  var Pair := Get(AName);
  Result := if Assigned(Pair) then Pair.JsonValue else nil;
end;

function TJSONObject.GetNamed(const AName: string): TJSONValue;
begin
  Result := GetValue(AName);
end;

function TJSONObject.AddPair(APair: TJSONPair): TJSONObject;
begin
  if Assigned(APair) then
    FPairs.Add(APair);
  Result := Self;
end;

function TJSONObject.AddPair(AName: TJSONString; AValue: TJSONValue): TJSONObject;
begin
  Result := AddPair(TJSONPair.Create(AName, AValue));
end;

function TJSONObject.AddPair(const AName: string; AValue: TJSONValue): TJSONObject;
begin
  Result := AddPair(TJSONPair.Create(AName, AValue));
end;

function TJSONObject.AddPair(const AName, AValue: string): TJSONObject;
begin
  Result := AddPair(TJSONPair.Create(AName, AValue));
end;

function TJSONObject.AddPair(const AName: string; const AValue: Integer): TJSONObject;
begin
  Result := AddPair(AName, TJSONNumber.Create(AValue));
end;

function TJSONObject.AddPair(const AName: string; const AValue: Int64): TJSONObject;
begin
  Result := AddPair(AName, TJSONNumber.Create(AValue));
end;

function TJSONObject.AddPair(const AName: string; const AValue: Double): TJSONObject;
begin
  Result := AddPair(AName, TJSONNumber.Create(AValue));
end;

function TJSONObject.AddPair(const AName: string; const AValue: Boolean): TJSONObject;
begin
  Result := AddPair(AName, TJSONBool.Create(AValue));
end;

function TJSONObject.RemovePair(const AName: string): TJSONPair;
begin
  Result := Get(AName);
  if Assigned(Result) then
    FPairs.Remove(Result);
end;

function TJSONObject.GetEnumerator: TList<TJSONPair>.TEnumerator;
begin
  Result := FPairs.GetEnumerator;
end;

procedure TJSONObject.Write(AInto: TStringBuilder; AIsAscii: Boolean; AIndentation, ADepth: Integer);
begin
  AInto.Append('{');
  for var I := 0 to FPairs.Count - 1 do
  begin
    if I > 0 then
      AInto.Append(',');
    NewLine(AInto, AIndentation, ADepth + 1);
    FPairs[I].Write(AInto, AIsAscii, AIndentation, ADepth + 1);
  end;
  if FPairs.Count > 0 then
    NewLine(AInto, AIndentation, ADepth);
  AInto.Append('}');
end;

function TJSONObject.Clone: TJSONAncestor;
begin
  var Made := TJSONObject.Create;
  for var Pair in FPairs do
    Made.AddPair(TJSONPair(Pair.Clone));
  Result := Made;
end;

{ TJSONArray }

constructor TJSONArray.Create;
begin
  inherited Create;
  FItems := TList<TJSONValue>.Create;
end;

constructor TJSONArray.Create(AFirst: TJSONValue);
begin
  Create;
  AddElement(AFirst);
end;

constructor TJSONArray.Create(const AFirst, ASecond: string);
begin
  Create;
  Add(AFirst);
  Add(ASecond);
end;

destructor TJSONArray.Destroy;
begin
  if Assigned(FItems) then
    for var Item in FItems do
      Release(Item);
  FItems.Free;
  inherited;
end;

function TJSONArray.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TJSONArray.Size: Integer;
begin
  Result := FItems.Count;
end;

function TJSONArray.GetItem(AIndex: Integer): TJSONValue;
begin
  Result := FItems[AIndex];
end;

function TJSONArray.Get(AIndex: Integer): TJSONValue;
begin
  Result := if (AIndex >= 0) and (AIndex < FItems.Count) then FItems[AIndex] else nil;
end;

procedure TJSONArray.AddElement(AValue: TJSONValue);
begin
  if Assigned(AValue) then
    FItems.Add(AValue);
end;

function TJSONArray.Add(const AValue: string): TJSONArray;
begin
  AddElement(TJSONString.Create(AValue));
  Result := Self;
end;

function TJSONArray.Add(const AValue: Integer): TJSONArray;
begin
  AddElement(TJSONNumber.Create(AValue));
  Result := Self;
end;

function TJSONArray.Add(const AValue: Double): TJSONArray;
begin
  AddElement(TJSONNumber.Create(AValue));
  Result := Self;
end;

function TJSONArray.Add(const AValue: Boolean): TJSONArray;
begin
  AddElement(TJSONBool.Create(AValue));
  Result := Self;
end;

function TJSONArray.Add(AValue: TJSONObject): TJSONArray;
begin
  AddElement(AValue);
  Result := Self;
end;

function TJSONArray.Add(AValue: TJSONArray): TJSONArray;
begin
  AddElement(AValue);
  Result := Self;
end;

function TJSONArray.Remove(AIndex: Integer): TJSONValue;
begin
  Result := Get(AIndex);
  if Assigned(Result) then
    FItems.Delete(AIndex);
end;

function TJSONArray.GetEnumerator: TList<TJSONValue>.TEnumerator;
begin
  Result := FItems.GetEnumerator;
end;

procedure TJSONArray.Write(AInto: TStringBuilder; AIsAscii: Boolean; AIndentation, ADepth: Integer);
begin
  AInto.Append('[');
  for var I := 0 to FItems.Count - 1 do
  begin
    if I > 0 then
      AInto.Append(',');
    NewLine(AInto, AIndentation, ADepth + 1);
    FItems[I].Write(AInto, AIsAscii, AIndentation, ADepth + 1);
  end;
  if FItems.Count > 0 then
    NewLine(AInto, AIndentation, ADepth);
  AInto.Append(']');
end;

function TJSONArray.Clone: TJSONAncestor;
begin
  var Made := TJSONArray.Create;
  for var Item in FItems do
    Made.AddElement(TJSONValue(Item.Clone));
  Result := Made;
end;

end.
