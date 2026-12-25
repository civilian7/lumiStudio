unit LumiDfm;

{ Delphi's form files (.dfm) read into a tree: the text form and the binary one (TPF0, bare or as a resource). What the
  values mean is not known here: lumi migrate (LumiMigrate) makes the platform's form of the tree. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections;
{$ENDREGION}

type
  EDfmError = class(Exception);

  TDfmValueKind = (dvText, dvNumber, dvName, dvSet, dvList, dvCollection, dvItem, dvBinary);

  TDfmProperty = class;

  TDfmValue = class
  public
    Kind: TDfmValueKind;
    { a text, a number and a name as they are written; binary data in Data }
    Text: string;
    Data: TBytes;
    { the names of a set }
    Names: TArray<string>;
    { the values of a list, the items (dvItem) of a collection }
    Items: TObjectList<TDfmValue>;
    { an item's properties }
    Properties: TObjectList<TDfmProperty>;
    constructor Create(AKind: TDfmValueKind; const AText: string = '');
    destructor Destroy; override;
    { a name or a number is AText; a set and a list never }
    function IsWord(const AText: string): Boolean;
  end;

  TDfmProperty = class
  public
    Name: string;
    Value: TDfmValue;
    { its line in the text (0: a binary file) }
    Line: Integer;
    constructor Create(const AName: string; AValue: TDfmValue; ALine: Integer);
    destructor Destroy; override;
  end;

  TDfmObjectKind = (doObject, doInherited, doInline);

  TDfmObject = class
  public
    Kind: TDfmObjectKind;
    Name: string;
    TypeName: string;
    Line: Integer;
    Properties: TObjectList<TDfmProperty>;
    Children: TObjectList<TDfmObject>;
    constructor Create;
    destructor Destroy; override;
    { the property's value, nil: not there }
    function Find(const AName: string): TDfmValue;
    { a whole number's property, ADefault: not there, or no number }
    function Number(const AName: string; ADefault: Integer): Integer;
  end;

{ a .dfm file's form; ACodePage: of texts that are not Unicode (0: this PC's). EDfmError, with the line }
function ReadDfm(const AFileName: string; ACodePage: Integer = 0): TDfmObject;
{ the same of a text }
function ParseDfm(const AText: string): TDfmObject;
{ a source file's text: with a mark as it says, else UTF-8 when it is valid UTF-8, else ACodePage }
function ReadSourceText(const AFileName: string; ACodePage: Integer = 0): string;

implementation

constructor TDfmValue.Create(AKind: TDfmValueKind; const AText: string);
begin
  inherited Create;
  Kind := AKind;
  Text := AText;
  Items := TObjectList<TDfmValue>.Create(True);
  Properties := TObjectList<TDfmProperty>.Create(True);
end;

destructor TDfmValue.Destroy;
begin
  Items.Free;
  Properties.Free;
  inherited;
end;

function TDfmValue.IsWord(const AText: string): Boolean;
begin
  Result := (Kind in [dvText, dvNumber, dvName]) and SameText(Text, AText);
end;

constructor TDfmProperty.Create(const AName: string; AValue: TDfmValue; ALine: Integer);
begin
  inherited Create;
  Name := AName;
  Value := AValue;
  Line := ALine;
end;

destructor TDfmProperty.Destroy;
begin
  Value.Free;
  inherited;
end;

constructor TDfmObject.Create;
begin
  inherited;
  Properties := TObjectList<TDfmProperty>.Create(True);
  Children := TObjectList<TDfmObject>.Create(True);
end;

destructor TDfmObject.Destroy;
begin
  Properties.Free;
  Children.Free;
  inherited;
end;

function TDfmObject.Find(const AName: string): TDfmValue;
begin
  for var Item in Properties do
    if SameText(Item.Name, AName) then
      Exit(Item.Value);
  Result := nil;
end;

function TDfmObject.Number(const AName: string; ADefault: Integer): Integer;
begin
  var Value := Find(AName);
  Result := if Assigned(Value) and (Value.Kind = dvNumber) then StrToIntDef(Value.Text, ADefault) else ADefault;
end;

{ ---- the text form ---- }

type
  TDfmTokenKind = (dtEnd, dtName, dtNumber, dtText, dtSymbol);

  TDfmReader = class
  private
    FText: string;
    { 1-based }
    FAt: Integer;
    FLine: Integer;
    FKind: TDfmTokenKind;
    FToken: string;
    { the line the token begins on }
    FTokenLine: Integer;
    function Here: Char;
    procedure SkipBlank;
    function ReadText: string;
    procedure Next;
    procedure Fail(const AMessage: string);
    function IsName(const AName: string): Boolean;
    function IsSymbol(ASymbol: Char): Boolean;
    function ObjectBegins: Boolean;
    function ReadValue: TDfmValue;
    function ReadProperty: TDfmProperty;
    function ReadObject: TDfmObject;
  end;

{ Delphi's names may have any letter }
function IsNameLetter(ALetter: Char): Boolean;
begin
  Result := CharInSet(ALetter, ['a'..'z', 'A'..'Z', '_']) or (ALetter > #127);
end;

function TDfmReader.Here: Char;
begin
  Result := if FAt <= Length(FText) then FText[FAt] else #0;
end;

procedure TDfmReader.SkipBlank;
begin
  while (FAt <= Length(FText)) and (FText[FAt] <= ' ') do
  begin
    if FText[FAt] = #10 then
      Inc(FLine);
    Inc(FAt);
  end;
end;

procedure TDfmReader.Fail(const AMessage: string);
begin
  raise EDfmError.CreateFmt('line %d: %s', [FTokenLine, AMessage]);
end;

{ 'abc'#13#10'def' and 'a' + 'b' as one text: pieces join when they touch or across a +; a blank alone parts the
  items of a list }
function TDfmReader.ReadText: string;
begin
  Result := '';
  while True do
  begin
    if Here = '''' then
    begin
      Inc(FAt);
      while FAt <= Length(FText) do
      begin
        if FText[FAt] = '''' then
        begin
          if (FAt < Length(FText)) and (FText[FAt + 1] = '''') then
            Inc(FAt)
          else
            Break;
        end;
        Result := Result + FText[FAt];
        Inc(FAt);
      end;
      Inc(FAt);
    end
    else if Here = '#' then
    begin
      Inc(FAt);
      var Start := FAt;
      if Here = '$' then
        Inc(FAt);
      while CharInSet(Here, ['0'..'9']) or ((Start < FAt) and (FText[Start] = '$') and CharInSet(Here, ['a'..'f', 'A'..'F'])) do
        Inc(FAt);
      Result := Result + Char(StrToIntDef(Copy(FText, Start, FAt - Start), 32));
    end
    else
    begin
      var SavedAt := FAt;
      var SavedLine := FLine;
      SkipBlank;
      if Here = '+' then
      begin
        Inc(FAt);
        SkipBlank;
        if CharInSet(Here, ['''', '#']) then
          Continue;
      end;
      FAt := SavedAt;
      FLine := SavedLine;
      Exit;
    end;
  end;
end;

procedure TDfmReader.Next;
begin
  SkipBlank;
  FTokenLine := FLine;
  if FAt > Length(FText) then
  begin
    FKind := dtEnd;
    FToken := '';
    Exit;
  end;

  var Start := FAt;
  var First := Here;
  if CharInSet(First, ['''', '#']) then
  begin
    FKind := dtText;
    FToken := ReadText;
    Exit;
  end;
  if IsNameLetter(First) then
  begin
    FKind := dtName;
    while IsNameLetter(Here) or CharInSet(Here, ['0'..'9', '.']) do
      Inc(FAt);
  end
  else if CharInSet(First, ['0'..'9', '$']) or (CharInSet(First, ['-', '+']) and (FAt < Length(FText)) and
    CharInSet(FText[FAt + 1], ['0'..'9'])) then
  begin
    FKind := dtNumber;
    Inc(FAt);
    { an exponent's sign too: 1.5E-5 }
    while CharInSet(Here, ['0'..'9', 'a'..'z', 'A'..'Z', '.']) or
      (CharInSet(Here, ['-', '+']) and CharInSet(FText[FAt - 1], ['e', 'E']) and (First <> '$')) do
      Inc(FAt);
  end
  else
  begin
    FKind := dtSymbol;
    Inc(FAt);
  end;
  FToken := Copy(FText, Start, FAt - Start);
end;

function TDfmReader.IsName(const AName: string): Boolean;
begin
  Result := (FKind = dtName) and SameText(FToken, AName);
end;

function TDfmReader.IsSymbol(ASymbol: Char): Boolean;
begin
  Result := (FKind = dtSymbol) and (FToken = ASymbol);
end;

function TDfmReader.ObjectBegins: Boolean;
begin
  Result := IsName('object') or IsName('inherited') or IsName('inline');
end;

function TDfmReader.ReadValue: TDfmValue;
begin
  if FKind in [dtText, dtNumber, dtName] then
  begin
    Result := TDfmValue.Create(case FKind of dtText: dvText; dtNumber: dvNumber else dvName, FToken);
    Next;
    Exit;
  end;

  if IsSymbol('{') then
  begin
    { hexadecimal digits up to the brace }
    Result := TDfmValue.Create(dvBinary);
    try
      var Digits := '';
      while (FAt <= Length(FText)) and (Here <> '}') do
      begin
        if Here = #10 then
          Inc(FLine);
        if Here > ' ' then
          Digits := Digits + Here;
        Inc(FAt);
      end;
      if Here <> '}' then
        Fail('binary data with no end');
      Inc(FAt);
      SetLength(Result.Data, Length(Digits) div 2);
      for var I := 0 to High(Result.Data) do
      begin
        var Value := StrToIntDef('$' + Copy(Digits, I * 2 + 1, 2), -1);
        if Value < 0 then
          Fail('binary data that is not hexadecimal');
        Result.Data[I] := Value;
      end;
      Next;
    except
      Result.Free;
      raise;
    end;
    Exit;
  end;

  if not (IsSymbol('[') or IsSymbol('(') or IsSymbol('<')) then
    Fail('unexpected "' + FToken + '"');
  var Close := case FToken[1] of '[': ']'; '(': ')' else '>';
  Result := TDfmValue.Create(case FToken[1] of '[': dvSet; '(': dvList else dvCollection);
  try
    Next;
    while not IsSymbol(Close[1]) do
    begin
      if FKind = dtEnd then
        Fail('no "' + Close + '"');
      if Result.Kind = dvSet then
      begin
        if not IsSymbol(',') then
          Result.Names := Result.Names + [FToken];
        Next;
      end
      else if Result.Kind = dvList then
        Result.Items.Add(ReadValue)
      else
      begin
        if not IsName('item') then
          Fail('expected item, found "' + FToken + '"');
        Next;
        { item [2]: the number of an inherited one }
        if IsSymbol('[') then
        begin
          while not IsSymbol(']') and (FKind <> dtEnd) do
            Next;
          Next;
        end;
        var Item := TDfmValue.Create(dvItem);
        Result.Items.Add(Item);
        while not IsName('end') do
          Item.Properties.Add(ReadProperty);
        Next;
      end;
    end;
    Next;
  except
    Result.Free;
    raise;
  end;
end;

function TDfmReader.ReadProperty: TDfmProperty;
begin
  if FKind <> dtName then
    Fail(if FKind = dtEnd then 'the file ends inside an object' else 'expected a property, found "' + FToken + '"');
  var Name := FToken;
  var Line := FTokenLine;
  Next;
  if not IsSymbol('=') then
    Fail('expected "=" after ' + Name);
  Next;
  Result := TDfmProperty.Create(Name, ReadValue, Line);
end;

function TDfmReader.ReadObject: TDfmObject;
begin
  if not ObjectBegins then
    Fail('expected object, found "' + FToken + '"');
  Result := TDfmObject.Create;
  try
    Result.Kind := if IsName('inherited') then doInherited else if IsName('inline') then doInline else doObject;
    Result.Line := FTokenLine;
    Next;
    Result.Name := FToken;
    Next;
    if IsSymbol(':') then
    begin
      Next;
      Result.TypeName := FToken;
      Next;
    end
    else
    begin
      { a component without a name: its class alone }
      Result.TypeName := Result.Name;
      Result.Name := '';
    end;
    { its place among an inherited form's }
    if IsSymbol('[') then
    begin
      while not IsSymbol(']') and (FKind <> dtEnd) do
        Next;
      Next;
    end;
    while not IsName('end') do
      if ObjectBegins then
        Result.Children.Add(ReadObject)
      else
        Result.Properties.Add(ReadProperty);
    Next;
  except
    Result.Free;
    raise;
  end;
end;

function ParseDfm(const AText: string): TDfmObject;
begin
  var Reader := TDfmReader.Create;
  try
    Reader.FText := AText;
    Reader.FAt := 1;
    Reader.FLine := 1;
    Reader.Next;
    Result := Reader.ReadObject;
  finally
    Reader.Free;
  end;
end;

{ ---- the binary form ---- }

type
  TBinaryDfm = class
  private
    FData: TBytes;
    FAt: Integer;
    FEncoding: TEncoding;
    procedure Need(ACount: Integer);
    function ReadByte: Byte;
    function ReadCount: Integer;
    function ReadBytes(ACount: Integer): TBytes;
    function ReadShort: string;
    function ReadInteger(AKind: Byte): Int64;
    function ReadValue: TDfmValue;
    procedure ReadProperties(AList: TObjectList<TDfmProperty>);
    function ReadObject: TDfmObject;
  end;

const
  { TValueType }
  vaList = 1; vaInt8 = 2; vaInt16 = 3; vaInt32 = 4; vaExtended = 5; vaString = 6; vaIdent = 7; vaFalse = 8;
  vaTrue = 9; vaBinary = 10; vaSet = 11; vaLString = 12; vaNil = 13; vaCollection = 14; vaSingle = 15;
  vaCurrency = 16; vaDate = 17; vaWString = 18; vaInt64 = 19; vaUTF8String = 20; vaDouble = 21;

procedure TBinaryDfm.Need(ACount: Integer);
begin
  if (ACount < 0) or (FAt + ACount > Length(FData)) then
    raise EDfmError.CreateFmt('the binary form ends too early (byte %d)', [FAt]);
end;

function TBinaryDfm.ReadByte: Byte;
begin
  Need(1);
  Result := FData[FAt];
  Inc(FAt);
end;

function TBinaryDfm.ReadBytes(ACount: Integer): TBytes;
begin
  Need(ACount);
  Result := Copy(FData, FAt, ACount);
  Inc(FAt, ACount);
end;

function TBinaryDfm.ReadCount: Integer;
begin
  Need(4);
  Result := PInteger(@FData[FAt])^;
  Inc(FAt, 4);
  Need(Result);
end;

function TBinaryDfm.ReadShort: string;
begin
  Result := TEncoding.UTF8.GetString(ReadBytes(ReadByte));
end;

function TBinaryDfm.ReadInteger(AKind: Byte): Int64;
begin
  Result := 0;
  var Size := case AKind of vaInt8: 1; vaInt16: 2; vaInt32: 4 else 8;
  var Raw := ReadBytes(Size);
  case AKind of
    vaInt8: Result := PShortInt(@Raw[0])^;
    vaInt16: Result := PSmallInt(@Raw[0])^;
    vaInt32: Result := PInteger(@Raw[0])^;
  else
    Result := PInt64(@Raw[0])^;
  end;
end;

{ an 80-bit number (Win32's Extended) as a Double }
function ExtendedToDouble(const ARaw: TBytes): Double;
begin
  var Mantissa := PUInt64(@ARaw[0])^;
  var Exponent := PWord(@ARaw[8])^;
  Result := 0;
  if Mantissa = 0 then
    Exit;
  Result := Double(Mantissa shr 11) * 2048.0;
  var Power := Integer(Exponent and $7FFF) - 16383 - 63;
  while Power > 0 do
  begin
    Result := Result * 2.0;
    Dec(Power);
  end;
  while Power < 0 do
  begin
    Result := Result / 2.0;
    Inc(Power);
  end;
  if (Exponent and $8000) <> 0 then
    Result := -Result;
end;

function TBinaryDfm.ReadValue: TDfmValue;
begin
  var Kind := ReadByte;
  var Invariant := TFormatSettings.Invariant;
  case Kind of
    vaInt8, vaInt16, vaInt32, vaInt64: Result := TDfmValue.Create(dvNumber, IntToStr(ReadInteger(Kind)));
    vaExtended: Result := TDfmValue.Create(dvNumber, FloatToStr(ExtendedToDouble(ReadBytes(10)), Invariant));
    vaSingle: Result := TDfmValue.Create(dvNumber, FloatToStr(PSingle(@ReadBytes(4)[0])^, Invariant));
    vaDouble, vaDate: Result := TDfmValue.Create(dvNumber, FloatToStr(PDouble(@ReadBytes(8)[0])^, Invariant));
    vaCurrency: Result := TDfmValue.Create(dvNumber, FloatToStr(PInt64(@ReadBytes(8)[0])^ / 10000.0, Invariant));
    vaString: Result := TDfmValue.Create(dvText, FEncoding.GetString(ReadBytes(ReadByte)));
    vaLString: Result := TDfmValue.Create(dvText, FEncoding.GetString(ReadBytes(ReadCount)));
    vaUTF8String: Result := TDfmValue.Create(dvText, TEncoding.UTF8.GetString(ReadBytes(ReadCount)));
    vaWString: Result := TDfmValue.Create(dvText, TEncoding.Unicode.GetString(ReadBytes(ReadCount * 2)));
    vaIdent: Result := TDfmValue.Create(dvName, ReadShort);
    vaFalse: Result := TDfmValue.Create(dvName, 'False');
    vaTrue: Result := TDfmValue.Create(dvName, 'True');
    vaNil: Result := TDfmValue.Create(dvName, 'nil');
    vaBinary:
      begin
        Result := TDfmValue.Create(dvBinary);
        Result.Data := ReadBytes(ReadCount);
      end;
    vaSet:
      begin
        Result := TDfmValue.Create(dvSet);
        while True do
        begin
          var Name := ReadShort;
          if Name = '' then
            Break;
          Result.Names := Result.Names + [Name];
        end;
      end;
    vaList:
      begin
        Result := TDfmValue.Create(dvList);
        while (FAt < Length(FData)) and (FData[FAt] <> 0) do
          Result.Items.Add(ReadValue);
        ReadByte;
      end;
    vaCollection:
      begin
        Result := TDfmValue.Create(dvCollection);
        while (FAt < Length(FData)) and (FData[FAt] <> 0) do
        begin
          { the number of an inherited item }
          if FData[FAt] in [vaInt8, vaInt16, vaInt32] then
            ReadInteger(ReadByte);
          if ReadByte <> vaList then
            raise EDfmError.CreateFmt('a collection that is none (byte %d)', [FAt]);
          var Item := TDfmValue.Create(dvItem);
          Result.Items.Add(Item);
          ReadProperties(Item.Properties);
        end;
        ReadByte;
      end;
  else
    raise EDfmError.CreateFmt('a value of an unknown kind, %d (byte %d)', [Kind, FAt]);
  end;
end;

procedure TBinaryDfm.ReadProperties(AList: TObjectList<TDfmProperty>);
begin
  while True do
  begin
    var Name := ReadShort;
    if Name = '' then
      Exit;
    AList.Add(TDfmProperty.Create(Name, ReadValue, 0));
  end;
end;

function TBinaryDfm.ReadObject: TDfmObject;
begin
  Result := TDfmObject.Create;
  try
    Need(1);
    if (FData[FAt] and $F0) = $F0 then
    begin
      var Flags := ReadByte and $0F;
      Result.Kind := if (Flags and 1) <> 0 then doInherited else if (Flags and 4) <> 0 then doInline else doObject;
      if (Flags and 2) <> 0 then
        ReadInteger(ReadByte);
    end;
    Result.TypeName := ReadShort;
    Result.Name := ReadShort;
    ReadProperties(Result.Properties);
    while (FAt < Length(FData)) and (FData[FAt] <> 0) do
      Result.Children.Add(ReadObject);
    ReadByte;
  except
    Result.Free;
    raise;
  end;
end;

{ ---- files ---- }

function CodePageOf(ACodePage: Integer): Integer;
begin
  Result := if ACodePage > 0 then ACodePage else TEncoding.ANSI.CodePage;
end;

{ bytes that are not all of the code page: an e with an accent of a Western text read as Korean takes the quote behind it
  along. What is no character of the code page is a Western one, by itself }
function DecodeMixed(const AData: TBytes; AEncoding: TEncoding): string;
begin
  var Western := autofree TEncoding.GetEncoding(1252);
  var Text := autofree TStringBuilder.Create;
  var At := 0;
  while At < Length(AData) do
  begin
    var Size := 1;
    while (AData[At] >= $80) and (Size <= 2) and (At + Size <= Length(AData)) do
    begin
      var Part := Copy(AData, At, Size);
      var One := AEncoding.GetString(Part);
      var Again := AEncoding.GetBytes(One);
      if (Length(One) = 1) and (Length(Again) = Size) and CompareMem(@Again[0], @Part[0], Size) then
      begin
        Text.Append(One);
        Break;
      end;
      Inc(Size);
    end;
    if AData[At] < $80 then
      Text.Append(Char(AData[At]))
    else if (Size > 2) or (At + Size > Length(AData)) then
    begin
      Size := 1;
      Text.Append(Western.GetString(Copy(AData, At, 1)));
    end;
    Inc(At, Size);
  end;
  Result := Text.ToString;
end;

function DecodeText(const AData: TBytes; ACodePage: Integer): string;
begin
  var Count := Length(AData);
  if (Count >= 3) and (AData[0] = $EF) and (AData[1] = $BB) and (AData[2] = $BF) then
    Exit(TEncoding.UTF8.GetString(AData, 3, Count - 3));
  if (Count >= 2) and (AData[0] = $FF) and (AData[1] = $FE) then
    Exit(TEncoding.Unicode.GetString(AData, 2, Count - 2));
  { valid UTF-8 comes back as the same bytes }
  Result := TEncoding.UTF8.GetString(AData);
  var Again := TEncoding.UTF8.GetBytes(Result);
  if (Length(Again) = Count) and ((Count = 0) or CompareMem(@Again[0], @AData[0], Count)) then
    Exit;
  var Encoding := TEncoding.GetEncoding(CodePageOf(ACodePage));
  try
    Result := Encoding.GetString(AData);
    Again := Encoding.GetBytes(Result);
    if (Length(Again) <> Count) or not CompareMem(@Again[0], @AData[0], Count) then
      Result := DecodeMixed(AData, Encoding);
  finally
    Encoding.Free;
  end;
end;

function ReadFileBytes(const AFileName: string): TBytes;
begin
  var Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, Stream.Size);
    if Length(Result) > 0 then
      Stream.ReadBuffer(Result[0], Length(Result));
  finally
    Stream.Free;
  end;
end;

function ReadSourceText(const AFileName: string; ACodePage: Integer): string;
begin
  Result := DecodeText(ReadFileBytes(AFileName), ACodePage);
end;

{ where the binary form begins: 0, or after a resource's header (FF 0A 00 name 0, flags, size); -1: a text }
function BinaryStart(const AData: TBytes): Integer;

  function SignatureAt(AAt: Integer): Boolean;
  begin
    Result := (AAt + 4 <= Length(AData)) and (AData[AAt] = Ord('T')) and (AData[AAt + 1] = Ord('P')) and
      (AData[AAt + 2] = Ord('F')) and (AData[AAt + 3] = Ord('0'));
  end;

begin
  if SignatureAt(0) then
    Exit(0);
  if (Length(AData) > 16) and (AData[0] = $FF) and (AData[1] = $0A) and (AData[2] = 0) then
  begin
    var NameEnd := 3;
    while (NameEnd < Length(AData)) and (AData[NameEnd] <> 0) do
      Inc(NameEnd);
    if SignatureAt(NameEnd + 7) then
      Exit(NameEnd + 7);
  end;
  Result := -1;
end;

function ReadDfm(const AFileName: string; ACodePage: Integer): TDfmObject;
begin
  var Data := ReadFileBytes(AFileName);
  var Start := BinaryStart(Data);
  if Start < 0 then
    Exit(ParseDfm(DecodeText(Data, ACodePage)));

  var Reader := TBinaryDfm.Create;
  try
    Reader.FData := Data;
    Reader.FAt := Start + 4;
    Reader.FEncoding := TEncoding.GetEncoding(CodePageOf(ACodePage));
    Result := Reader.ReadObject;
  finally
    Reader.FEncoding.Free;
    Reader.Free;
  end;
end;

end.
