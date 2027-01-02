unit Testing.Checks;

{ What a test says about a value (uses LumiTests brings it):

    Check.Equal(9000, Price.Apply(10000, 10));
    Check.Raises<EPriceError>(procedure begin Price.Discount(101); end);
    Check.Equal(ToDo, Price.Apply(10000, 10));

  ToDo: what is expected is not written yet. The test ends there, neither passed nor failed, and tells the value it got.

  The expected value first, the one the code made second, a word on it last. A check that fails ends the test; in
  Check.All the others are looked at too, and all that failed are told together. In a TTestCase, which has a method
  Check of its own (DUnit's), it is written TCheck. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.TypInfo, System.Rtti, fpcunit;
{$ENDREGION}

type
  { a check that failed. (fpcunit's own: a failure, not an error) }
  ECheckFailed = class(EAssertionFailedError);

  { in the place of a value that is not known yet }
  TToDo = (ToDo);

  { Test checks. Used like Check.Equal(expected, actual), Check.IsTrue(condition), Check.Raises<Exception>(action). A
    failed check ends the test with an exception (inside Check.All all of them are checked). Unlike Delphi: it is Check,
    not DUnitX's Assert. }
  TCheck = class sealed
  public
    { the expected value comes first. Integer, string, Boolean, Currency and Double are compared as their own types }
    class procedure Equal(AExpected, AActual: Int64; const AMessage: string = ''); overload; static;
    class procedure Equal(AExpected, AActual: UInt64; const AMessage: string = ''); overload; static;
    class procedure Equal(const AExpected, AActual: string; const AMessage: string = ''); overload; static;
    class procedure Equal(AExpected, AActual: Boolean; const AMessage: string = ''); overload; static;
    { the same number, to the last bit: Near for one that was calculated }
    class procedure Equal(AExpected, AActual: Double; const AMessage: string = ''); overload; static;
    class procedure Equal(AExpected, AActual: Currency; const AMessage: string = ''); overload; static;
    { Equal(12.34, Amount): a written number is a Double }
    class procedure Equal(AExpected: Double; AActual: Currency; const AMessage: string = ''); overload; static;
    { any other type: Equal<TColor>(clRed, Shape.Color), Equal<TArray<string>>(['a', 'b'], Names). Arrays by their
      items, records by their fields, objects by being the same one }
    class procedure Equal<T>(const AExpected, AActual: T; const AMessage: string = ''); overload; static;

    class procedure Equal(AExpected: TToDo; AActual: Int64; const AMessage: string = ''); overload; static;
    class procedure Equal(AExpected: TToDo; AActual: UInt64; const AMessage: string = ''); overload; static;
    class procedure Equal(AExpected: TToDo; const AActual: string; const AMessage: string = ''); overload; static;
    class procedure Equal(AExpected: TToDo; AActual: Boolean; const AMessage: string = ''); overload; static;
    class procedure Equal(AExpected: TToDo; AActual: Double; const AMessage: string = ''); overload; static;
    class procedure Equal(AExpected: TToDo; AActual: Currency; const AMessage: string = ''); overload; static;
    class procedure Equal<T>(AExpected: TToDo; const AActual: T; const AMessage: string = ''); overload; static;

    { what Equal<T> and NotEqual<T> do }
    class procedure EqualValues(const AExpected, AActual: TValue; const AMessage: string); static;
    class procedure NotEqualValues(const AUnexpected, AActual: TValue; const AMessage: string); static;

    { fails if equal }
    class procedure NotEqual(AUnexpected, AActual: Int64; const AMessage: string = ''); overload; static;
    class procedure NotEqual(const AUnexpected, AActual: string; const AMessage: string = ''); overload; static;
    class procedure NotEqual<T>(const AUnexpected, AActual: T; const AMessage: string = ''); overload; static;

    { no further apart than ADelta }
    class procedure Near(AExpected, AActual, ADelta: Double; const AMessage: string = ''); overload; static;
    class procedure Near(AExpected: TToDo; AActual, ADelta: Double; const AMessage: string = ''); overload; static;

    { fails with AMessage if the condition is false }
    class procedure IsTrue(ACondition: Boolean; const AMessage: string = ''); static;
    { fails if the condition is true }
    class procedure IsFalse(ACondition: Boolean; const AMessage: string = ''); static;
    { fails if not nil }
    class procedure IsNil(AObject: TObject; const AMessage: string = ''); overload; static;
    class procedure IsNil(const AInterface: IInterface; const AMessage: string = ''); overload; static;
    { fails if nil }
    class procedure NotNil(AObject: TObject; const AMessage: string = ''); overload; static;
    class procedure NotNil(const AInterface: IInterface; const AMessage: string = ''); overload; static;
    { AText has APart in it, letters as they are }
    class procedure Contains(const APart, AText: string; const AMessage: string = ''); static;

    { AAction raises an E or one that comes from it, APart in its message. A check that fails in AAction is not taken
      for the exception, whatever E is }
    class procedure Raises<E: Exception>(const AAction: TProc; const APart: string = ''; const AMessage: string = ''); overload; static;
    class procedure Raises(AClass: ExceptClass; const AAction: TProc; const APart: string = ''; const AMessage: string = ''); overload; static;
    { AAction ends without an exception: says that this is what the test is about }
    class procedure NoError(const AAction: TProc; const AMessage: string = ''); static;

    { fails unconditionally }
    class procedure Fail(const AMessage: string); static;
    { every check in AAction is looked at, those after one that fails too }
    class procedure All(const AAction: TProc); static;
  end;

  Check = TCheck;

{ ---- for the runner (LumiTests) and the assertions of old ---- }

type
  TFailure = record
    Text: string;
    { the two values of an Equal; HasValues: there are two }
    Expected, Actual: string;
    HasValues: Boolean;
    { they are texts, as they are; else as a message shows them }
    IsText: Boolean;
    { an exception, not a check }
    IsError: Boolean;
    { the part of the test (Test.Run) it was in; '' the test itself }
    Step: string;
    { where; '' and 0 when the program has no line information }
    UnitName: string;
    Line: Integer;
    { the whole name of the file Line is in, when it is no unit: a script's (Testing.Scripts) }
    FileName: string;
    { an exception raised in what the test calls: there, "Prices, line 42" }
    RaisedIn: string;
  end;

  { the first check of the test whose expected value is ToDo }
  TNotWritten = record
    IsSet: Boolean;
    { '' there is none to tell }
    Actual: string;
    HasActual, IsText: Boolean;
    UnitName: string;
    Line: Integer;
  end;

  { what the test that runs now has said. Checks may be made in several threads }
  TTestNotes = class sealed
  private
    class var FFailures: TArray<TFailure>;
    class var FChecks: Integer;
  public
    { the unit whose lines are told rather than those of what it calls; the part of the test that runs }
    class var TestUnit, Step: string;
    { a test runs }
    class var IsRunning: Boolean;
    class var NotWritten: TNotWritten;
    { the row of data the test runs with has ToDo for the value that is expected: the first check tells what it got }
    class var IsOpenRow: Boolean;
    { what watches the tests (Testing.Modal): AEnds True when a test came to its end, and it may fail it then; False
      before each test, whatever became of the last one }
    class var Watch: procedure(AEnds: Boolean);
    class procedure Start(const ATestUnit: string); static;
    class procedure Add(const AFailure: TFailure); static;
    { an exception, where it was raised }
    class procedure AddException(E: Exception; AAddress: CodePointer; const AFrames: TArray<CodePointer>); static;
    class procedure CountCheck; static;
    class function Failures: TArray<TFailure>; static;
    { how many failures there are, and back to so many }
    class function Mark: Integer; static;
    class procedure Return(AMark: Integer); static;
    class property Checks: Integer read FChecks write FChecks;
  end;

{ the test ends here: it is not written to its end }
procedure EndNotWritten;

{ the frames of the exception that is being handled }
function RaisedFrames: TArray<CodePointer>;
{ where of these addresses to look: the first in AUnit, else the first that is not the tests' own code }
procedure FindPlace(const AFrames: TArray<CodePointer>; const AUnit: string; out AUnitName: string; out ALine: Integer);
{ where two texts differ, in words }
function TextDifference(const AExpected, AActual: string): string;
{ a value as a message shows it }
function ValueText(const AValue: TValue): string;
function SameValue(const A, B: TValue): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

threadvar
  { in Check.All: a check that fails does not raise }
  Collecting: Integer;

var
  NotesLock: TRTLCriticalSection;

const
  { a text this short is shown whole, on one line }
  ShortText = 60;
  { lines of a long text's difference, each side }
  DifferenceLines = 8;

{ ---- places ---- }

{ the unit and the line of a code address, from the program's line information; False: none }
function PlaceOf(AAddress: CodePointer; out AUnitName: string; out ALine: Integer): Boolean;
begin
  AUnitName := '';
  ALine := 0;
  if AAddress = nil then
    Exit(False);
  { "  $0000000100001234  TSUMS__ADDS,  line 42 of source/Sums.pas" }
  var Text := string(BackTraceStrFunc(AAddress));
  var LineAt := Pos('line ', Text);
  while (LineAt > 0) and not CharInSet(Text[LineAt + 5], ['0'..'9']) do
    LineAt := Pos('line ', Text, LineAt + 1);
  if LineAt = 0 then
    Exit(False);
  var OfAt := Pos(' of ', Text, LineAt);
  if (OfAt = 0) or not TryStrToInt(Trim(Copy(Text, LineAt + 5, OfAt - LineAt - 5)), ALine) then
    Exit(False);
  AUnitName := ChangeFileExt(ExtractFileName(Trim(Copy(Text, OfAt + 4, MaxInt)).Replace('/', '\')), '');
  Result := True;
end;

function IsOwnUnit(const AUnitName: string): Boolean;
begin
  Result := False;
  for var Name in ['Testing.Checks', 'Testing.Cases', 'LumiTests', 'fpcunit', 'TestChk', 'Testing.Modal', 'system', 'System.Rtti', 'invoke'] do
    if SameText(Name, AUnitName) then
      Exit(True);
end;

procedure FindPlace(const AFrames: TArray<CodePointer>; const AUnit: string; out AUnitName: string; out ALine: Integer);
begin
  AUnitName := '';
  ALine := 0;
  for var Frame in AFrames do
  begin
    var Name: string;
    var Line: Integer;
    if not PlaceOf(Frame, Name, Line) then
      Continue;
    if SameText(Name, AUnit) then
    begin
      AUnitName := Name;
      ALine := Line;
      Exit;
    end;
    if (ALine = 0) and not IsOwnUnit(Name) then
    begin
      AUnitName := Name;
      ALine := Line;
    end;
  end;
end;

{ a frame holds where the call returns to, which may be the next line: the call is before it }
function CallsOf(const AFrames: array of CodePointer; ACount: Integer): TArray<CodePointer>;
begin
  SetLength(Result, ACount);
  for var I := 0 to ACount - 1 do
    Result[I] := AFrames[I] - 1;
end;

function RaisedFrames: TArray<CodePointer>;
begin
  Result := nil;
  var Count := ExceptFrameCount;
  var Frames := ExceptFrames;
  if (Count <= 0) or (Frames = nil) then
    Exit;
  SetLength(Result, Count);
  for var I := 0 to Count - 1 do
    Result[I] := Frames[I] - 1;
end;

{ ---- the notes ---- }

class procedure TTestNotes.Start(const ATestUnit: string);
begin
  EnterCriticalSection(NotesLock);
  FFailures := nil;
  FChecks := 0;
  NotWritten := Default(TNotWritten);
  IsOpenRow := False;
  LeaveCriticalSection(NotesLock);
  TestUnit := ATestUnit;
  Step := '';
  Collecting := 0;
  if Assigned(Watch) then
    Watch(False);
  IsRunning := True;
end;

class procedure TTestNotes.Add(const AFailure: TFailure);
begin
  EnterCriticalSection(NotesLock);
  try
    FFailures := FFailures + [AFailure];
    FFailures[High(FFailures)].Step := Step;
  finally
    LeaveCriticalSection(NotesLock);
  end;
end;

class procedure TTestNotes.AddException(E: Exception; AAddress: CodePointer; const AFrames: TArray<CodePointer>);
begin
  { in the notes already }
  if E is ECheckFailed then
    Exit;
  var Failure := Default(TFailure);
  Failure.IsError := not (E is EAssertionFailedError);
  Failure.Text := if Failure.IsError then string(E.ClassName) + ': ' + E.Message else E.Message;
  { the raise statement's own address, not the one a call returns to }
  var RaisedAt := AAddress;
  FindPlace([RaisedAt] + AFrames, TestUnit, Failure.UnitName, Failure.Line);
  { raised in what the test calls: there too }
  var DeepUnit: string;
  var DeepLine: Integer;
  if Failure.IsError and PlaceOf(RaisedAt, DeepUnit, DeepLine) and
    ((DeepLine <> Failure.Line) or not SameText(DeepUnit, Failure.UnitName)) then
    Failure.RaisedIn := Format('%s, line %d', [DeepUnit, DeepLine]);
  Add(Failure);
end;

class procedure TTestNotes.CountCheck;
begin
  InterlockedIncrement(FChecks);
end;

class function TTestNotes.Failures: TArray<TFailure>;
begin
  EnterCriticalSection(NotesLock);
  Result := Copy(FFailures);
  LeaveCriticalSection(NotesLock);
end;

class function TTestNotes.Mark: Integer;
begin
  EnterCriticalSection(NotesLock);
  Result := Length(FFailures);
  LeaveCriticalSection(NotesLock);
end;

class procedure TTestNotes.Return(AMark: Integer);
begin
  EnterCriticalSection(NotesLock);
  if AMark < Length(FFailures) then
    SetLength(FFailures, AMark);
  LeaveCriticalSection(NotesLock);
end;

{ ---- a failure ---- }

function Around(const AText: string; AAt: Integer): string; forward;

procedure Failed(AFailure: TFailure; const AMessage: string);
begin
  if AMessage <> '' then
    AFailure.Text := AMessage + ': ' + AFailure.Text;
  var Frames: array[0..31] of CodePointer;
  var Count := CaptureBacktrace(1, Length(Frames), @Frames[0]);
  FindPlace(CallsOf(Frames, Count), TTestNotes.TestUnit, AFailure.UnitName, AFailure.Line);
  TTestNotes.Add(AFailure);
  if Collecting = 0 then
    raise ECheckFailed.Create(AFailure.Text);
end;

procedure FailedWith(const AText, AMessage: string);
begin
  var Failure := Default(TFailure);
  Failure.Text := AText;
  Failed(Failure, AMessage);
end;

procedure FailedValues(const AExpected, AActual, AMessage: string);
begin
  var Failure := Default(TFailure);
  Failure.Expected := AExpected;
  Failure.Actual := AActual;
  Failure.HasValues := True;
  Failure.Text := Format('expected %s but was %s', [AExpected, AActual]);
  Failed(Failure, AMessage);
end;

procedure FailedText(const AExpected, AActual, AMessage: string);
begin
  var Failure := Default(TFailure);
  Failure.Expected := AExpected;
  Failure.Actual := AActual;
  Failure.HasValues := True;
  Failure.IsText := True;
  Failure.Text := TextDifference(AExpected, AActual);
  Failed(Failure, AMessage);
end;

{ ---- not written yet ---- }

procedure NoteNotWritten(const AActual: string; AHasActual, AIsText: Boolean);
begin
  var Said := '';
  if not TTestNotes.NotWritten.IsSet then
  begin
    var Item := Default(TNotWritten);
    Item.IsSet := True;
    Item.Actual := AActual;
    Item.HasActual := AHasActual;
    Item.IsText := AIsText;
    var Frames: array[0..31] of CodePointer;
    var Count := CaptureBacktrace(1, Length(Frames), @Frames[0]);
    FindPlace(CallsOf(Frames, Count), TTestNotes.TestUnit, Item.UnitName, Item.Line);
    TTestNotes.NotWritten := Item;
  end;
  if AHasActual then
    Said := ': it is ' + (if AIsText then Around(AActual, 1) else AActual);
  raise EIgnoredTest.Create('not written yet' + Said);
end;

procedure EndNotWritten;
begin
  NoteNotWritten('', False, False);
end;

{ ---- values in words ---- }

{ what is not seen in a text is written as an escape }
function Quoted(const AText: string): string;
begin
  var Builder := autofree TStringBuilder.Create;
  Builder.Append('"');
  for var Character in AText do
    case Character of
      #9: Builder.Append('\t');
      #10: Builder.Append('\n');
      #13: Builder.Append('\r');
      #0..#8, #11, #12, #14..#31, #$00A0, #$200B..#$200F, #$FEFF: Builder.Append('\u' + IntToHex(Ord(Character), 4));
    else
      Builder.Append(Character);
    end;
  Builder.Append('"');
  Result := Builder.ToString;
end;

function FloatText(AValue: Double): string;
begin
  Result := FloatToStrF(AValue, ffGeneral, 15, 0, TFormatSettings.Invariant);
  { fifteen digits do not tell it from its neighbours: all of them }
  var Back: Double := 0;
  if not IsNan(AValue) and not IsInfinite(AValue) and
    (not TryStrToFloat(Result, Back, TFormatSettings.Invariant) or (Back <> AValue)) then
    Result := FloatToStrF(AValue, ffGeneral, 17, 0, TFormatSettings.Invariant);
end;

function ValueText(const AValue: TValue): string;
begin
  if AValue.TypeInfo = nil then
    Exit('nil');
  case AValue.Kind of
    tkString, tkLString, tkAString, tkWString, tkUString, tkChar, tkWChar:
      Result := Quoted(AValue.ToString);
    tkFloat:
      if (AValue.TypeInfo = TypeInfo(TDateTime)) or (AValue.TypeInfo = TypeInfo(TDate)) or (AValue.TypeInfo = TypeInfo(TTime)) then
        Result := FormatDateTime('yyyy"-"mm"-"dd hh":"nn":"ss"."zzz', TDateTime(AValue.AsExtended))
      else if AValue.TypeInfo = TypeInfo(Currency) then
        Result := CurrToStr(AValue.AsCurrency, TFormatSettings.Invariant)
      else
        Result := FloatText(AValue.AsExtended);
    tkClass:
      begin
        var Item := AValue.AsObject;
        Result := if Item = nil then 'nil' else Format('%s at %p', [string(Item.ClassName), Pointer(Item)]);
      end;
    tkDynArray, tkArray:
      begin
        var Count := AValue.GetArrayLength;
        Result := '[';
        for var I := 0 to Min(Count, 20) - 1 do
          Result := Result + (if I > 0 then ', ' else '') + ValueText(AValue.GetArrayElement(I));
        Result := Result + (if Count > 20 then Format(', ... %d items]', [Count]) else ']');
      end;
    tkRecord:
      begin
        if AValue.IsNullable then
          Exit(if AValue.NullableValue.IsEmpty then 'nil' else ValueText(AValue.NullableValue));
        var Context := TRttiContext.Create;
        var Fields := Context.GetType(AValue.TypeInfo).GetFields;
        if Length(Fields) = 0 then
          Exit(AValue.ToString);
        Result := '(';
        for var I := 0 to High(Fields) do
          Result := Result + (if I > 0 then '; ' else '') + string(Fields[I].Name) + ': ' +
            ValueText(Fields[I].GetValue(AValue.GetReferenceToRawData));
        Result := Result + ')';
      end;
  else
    Result := AValue.ToString;
  end;
end;

function SameFloat(A, B: Double): Boolean;
begin
  Result := (A = B) or (IsNan(A) and IsNan(B));
end;

function SameBytes(const A, B: TValue): Boolean;
begin
  Result := (A.DataSize = B.DataSize) and CompareMem(A.GetReferenceToRawData, B.GetReferenceToRawData, A.DataSize);
end;

function SameValue(const A, B: TValue): Boolean;
begin
  if (A.TypeInfo = nil) or (B.TypeInfo = nil) then
    Exit(A.IsEmpty and B.IsEmpty);
  if A.TypeInfo <> B.TypeInfo then
    Exit(False);
  case A.Kind of
    tkString, tkLString, tkAString, tkWString, tkUString:
      Result := A.AsString = B.AsString;
    tkFloat:
      Result := if A.TypeInfo = TypeInfo(Currency) then A.AsCurrency = B.AsCurrency else SameFloat(A.AsExtended, B.AsExtended);
    tkVariant:
      Result := A.AsVariant = B.AsVariant;
    tkDynArray, tkArray:
      begin
        var Count := A.GetArrayLength;
        if Count <> B.GetArrayLength then
          Exit(False);
        for var I := 0 to Count - 1 do
          if not SameValue(A.GetArrayElement(I), B.GetArrayElement(I)) then
            Exit(False);
        Result := True;
      end;
    tkRecord:
      begin
        if A.IsNullable then
          Exit(SameValue(A.NullableValue, B.NullableValue));
        var Context := TRttiContext.Create;
        var Fields := Context.GetType(A.TypeInfo).GetFields;
        if Length(Fields) = 0 then
          Exit(SameBytes(A, B));
        for var Field in Fields do
          if not SameValue(Field.GetValue(A.GetReferenceToRawData), Field.GetValue(B.GetReferenceToRawData)) then
            Exit(False);
        Result := True;
      end;
  else
    Result := SameBytes(A, B);
  end;
end;

{ ---- the difference of two texts ---- }

function FirstDifference(const A, B: string): Integer;
begin
  Result := 1;
  while (Result <= Length(A)) and (Result <= Length(B)) and (A[Result] = B[Result]) do
    Inc(Result);
end;

{ AText around AAt, the rest left out }
function Around(const AText: string; AAt: Integer): string;
begin
  if Length(AText) <= ShortText then
    Exit(Quoted(AText));
  var First := Max(1, AAt - ShortText div 3);
  var Part := Copy(AText, First, ShortText);
  Result := (if First > 1 then '...' else '') + Quoted(Part) + (if First + Length(Part) <= Length(AText) then '...' else '');
end;

function LinesOf(const AText: string): TArray<string>;
begin
  Result := AText.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
end;

function TextDifference(const AExpected, AActual: string): string;
begin
  var At := FirstDifference(AExpected, AActual);
  var IsOneLine := (Pos(#10, AExpected) = 0) and (Pos(#10, AActual) = 0);
  if IsOneLine then
  begin
    Result := Format('expected %s but was %s', [Around(AExpected, At), Around(AActual, At)]);
    if (Length(AExpected) > ShortText) or (Length(AActual) > ShortText) then
      Result := Result + Format(' (they differ at character %d; %d and %d characters)', [At, Length(AExpected), Length(AActual)]);
    Exit;
  end;

  var ExpectedLines := LinesOf(AExpected);
  var ActualLines := LinesOf(AActual);
  var Same := 0;
  while (Same < Length(ExpectedLines)) and (Same < Length(ActualLines)) and (ExpectedLines[Same] = ActualLines[Same]) do
    Inc(Same);
  if (Same = Length(ExpectedLines)) and (Same = Length(ActualLines)) then
    Exit('the lines are the same, their ends are not (CR LF, LF)');
  var SameAtEnd := 0;
  while (SameAtEnd < Length(ExpectedLines) - Same) and (SameAtEnd < Length(ActualLines) - Same) and
    (ExpectedLines[High(ExpectedLines) - SameAtEnd] = ActualLines[High(ActualLines) - SameAtEnd]) do
    Inc(SameAtEnd);

  { the lines before and after are the same: only what is between }
  var Said := Format('the texts differ from line %d on (- expected, + was)', [Same + 1]);
  if Same > 0 then
    Said := Said + #10'  ' + ExpectedLines[Same - 1];
  var Tell := procedure(const ALines: TArray<string>; const ASign: string)
    begin
      var Count := Length(ALines) - Same - SameAtEnd;
      for var I := 0 to Min(Count, DifferenceLines) - 1 do
        Said := Said + #10 + ASign + ' ' + ALines[Same + I];
      if Count > DifferenceLines then
        Said := Said + #10 + ASign + Format(' ... %d more lines', [Count - DifferenceLines]);
    end;
  Tell(ExpectedLines, '-');
  Tell(ActualLines, '+');
  if SameAtEnd > 0 then
    Said := Said + #10'  ' + ExpectedLines[Length(ExpectedLines) - SameAtEnd];
  Result := Said;
end;

{ ---- the checks ---- }

class procedure TCheck.Equal(AExpected, AActual: Int64; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if TTestNotes.IsOpenRow then
    NoteNotWritten(IntToStr(AActual), True, False);
  if AExpected <> AActual then
    FailedValues(IntToStr(AExpected), IntToStr(AActual), AMessage);
end;

class procedure TCheck.Equal(AExpected, AActual: UInt64; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if TTestNotes.IsOpenRow then
    NoteNotWritten(UIntToStr(AActual), True, False);
  if AExpected <> AActual then
    FailedValues(UIntToStr(AExpected), UIntToStr(AActual), AMessage);
end;

class procedure TCheck.Equal(const AExpected, AActual: string; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if TTestNotes.IsOpenRow then
    NoteNotWritten(AActual, True, True);
  if AExpected <> AActual then
    FailedText(AExpected, AActual, AMessage);
end;

class procedure TCheck.Equal(AExpected, AActual: Boolean; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if TTestNotes.IsOpenRow then
    NoteNotWritten(BoolToStr(AActual, True), True, False);
  if AExpected <> AActual then
    FailedValues(BoolToStr(AExpected, True), BoolToStr(AActual, True), AMessage);
end;

class procedure TCheck.Equal(AExpected, AActual: Double; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if TTestNotes.IsOpenRow then
    NoteNotWritten(FloatText(AActual), True, False);
  if not SameFloat(AExpected, AActual) then
    FailedValues(FloatText(AExpected), FloatText(AActual), AMessage);
end;

class procedure TCheck.Equal(AExpected: Double; AActual: Currency; const AMessage: string);
begin
  { 12.34567 is no amount of four decimals: not rounded to one }
  if Abs(AExpected * 10000 - Round(AExpected * 10000)) < 0.001 then
    Equal(Currency(AExpected), AActual, AMessage)
  else
    Equal(AExpected, Double(AActual), AMessage);
end;

class procedure TCheck.Equal(AExpected, AActual: Currency; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if TTestNotes.IsOpenRow then
    NoteNotWritten(CurrToStr(AActual, TFormatSettings.Invariant), True, False);
  if AExpected <> AActual then
    FailedValues(CurrToStr(AExpected, TFormatSettings.Invariant), CurrToStr(AActual, TFormatSettings.Invariant), AMessage);
end;

class procedure TCheck.Equal<T>(const AExpected, AActual: T; const AMessage: string);
begin
  EqualValues(TValue.From<T>(AExpected), TValue.From<T>(AActual), AMessage);
end;

class procedure TCheck.Equal(AExpected: TToDo; AActual: Int64; const AMessage: string);
begin
  NoteNotWritten(IntToStr(AActual), True, False);
end;

class procedure TCheck.Equal(AExpected: TToDo; AActual: UInt64; const AMessage: string);
begin
  NoteNotWritten(UIntToStr(AActual), True, False);
end;

class procedure TCheck.Equal(AExpected: TToDo; const AActual: string; const AMessage: string);
begin
  NoteNotWritten(AActual, True, True);
end;

class procedure TCheck.Equal(AExpected: TToDo; AActual: Boolean; const AMessage: string);
begin
  NoteNotWritten(BoolToStr(AActual, True), True, False);
end;

class procedure TCheck.Equal(AExpected: TToDo; AActual: Double; const AMessage: string);
begin
  NoteNotWritten(FloatText(AActual), True, False);
end;

class procedure TCheck.Equal(AExpected: TToDo; AActual: Currency; const AMessage: string);
begin
  NoteNotWritten(CurrToStr(AActual, TFormatSettings.Invariant), True, False);
end;

class procedure TCheck.Equal<T>(AExpected: TToDo; const AActual: T; const AMessage: string);
begin
  TTestNotes.IsOpenRow := True;
  EqualValues(TValue.Empty, TValue.From<T>(AActual), AMessage);
end;

class procedure TCheck.Near(AExpected: TToDo; AActual, ADelta: Double; const AMessage: string);
begin
  NoteNotWritten(FloatText(AActual), True, False);
end;

class procedure TCheck.EqualValues(const AExpected, AActual: TValue; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if TTestNotes.IsOpenRow then
    NoteNotWritten(ValueText(AActual), True, False);
  if not SameValue(AExpected, AActual) then
    FailedValues(ValueText(AExpected), ValueText(AActual), AMessage);
end;

class procedure TCheck.NotEqualValues(const AUnexpected, AActual: TValue; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if SameValue(AUnexpected, AActual) then
    FailedWith('expected a value other than ' + ValueText(AActual), AMessage);
end;

class procedure TCheck.NotEqual(AUnexpected, AActual: Int64; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if AUnexpected = AActual then
    FailedWith('expected a value other than ' + IntToStr(AActual), AMessage);
end;

class procedure TCheck.NotEqual(const AUnexpected, AActual: string; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if AUnexpected = AActual then
    FailedWith('expected a text other than ' + Around(AActual, 1), AMessage);
end;

class procedure TCheck.NotEqual<T>(const AUnexpected, AActual: T; const AMessage: string);
begin
  NotEqualValues(TValue.From<T>(AUnexpected), TValue.From<T>(AActual), AMessage);
end;

class procedure TCheck.Near(AExpected, AActual, ADelta: Double; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if TTestNotes.IsOpenRow then
    NoteNotWritten(FloatText(AActual), True, False);
  { written so that NaN fails }
  if (AExpected = AActual) or (Abs(AExpected - AActual) <= ADelta) then
    Exit;
  var Failure := Default(TFailure);
  Failure.Expected := FloatText(AExpected);
  Failure.Actual := FloatText(AActual);
  Failure.HasValues := True;
  Failure.Text := Format('expected %s (within %s) but was %s', [Failure.Expected, FloatText(ADelta), Failure.Actual]);
  Failed(Failure, AMessage);
end;

class procedure TCheck.IsTrue(ACondition: Boolean; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if not ACondition then
    FailedWith(if AMessage <> '' then AMessage else 'expected True but was False', '');
end;

class procedure TCheck.IsFalse(ACondition: Boolean; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if ACondition then
    FailedWith(if AMessage <> '' then AMessage else 'expected False but was True', '');
end;

class procedure TCheck.IsNil(AObject: TObject; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if AObject <> nil then
    FailedWith('expected nil but was a ' + string(AObject.ClassName), AMessage);
end;

class procedure TCheck.IsNil(const AInterface: IInterface; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if AInterface <> nil then
    FailedWith('expected nil but was an interface', AMessage);
end;

class procedure TCheck.NotNil(AObject: TObject; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if AObject = nil then
    FailedWith('expected an object but was nil', AMessage);
end;

class procedure TCheck.NotNil(const AInterface: IInterface; const AMessage: string);
begin
  TTestNotes.CountCheck;
  if AInterface = nil then
    FailedWith('expected an interface but was nil', AMessage);
end;

class procedure TCheck.Contains(const APart, AText: string; const AMessage: string);
begin
  TTestNotes.CountCheck;
  { an empty part is in every text: nothing would be checked }
  if APart = '' then
    FailedWith('Contains was asked for an empty text', AMessage)
  else if Pos(APart, AText) = 0 then
    FailedWith(Format('%s is not in %s', [Quoted(APart), if Length(AText) > 400 then Quoted(Copy(AText, 1, 400)) + '...' else Quoted(AText)]),
      AMessage);
end;

class procedure TCheck.Raises<E>(const AAction: TProc; const APart, AMessage: string);
begin
  Raises(ExceptClass(E), AAction, APart, AMessage);
end;

class procedure TCheck.Raises(AClass: ExceptClass; const AAction: TProc; const APart, AMessage: string);
begin
  TTestNotes.CountCheck;
  var IsAboutChecks := AClass.InheritsFrom(EAssertionFailedError);
  var Mark := TTestNotes.Mark;
  { a check in AAction ends it, in Check.All too }
  var WasCollecting := Collecting;
  Collecting := 0;
  var Problem := Format('expected %s but nothing was raised', [string(AClass.ClassName)]);
  try
    try
      AAction();
    except
      on Raised: Exception do
      begin
        { a check that failed is the test's failure, not the exception it waits for }
        if (Raised is EAssertionFailedError) and not IsAboutChecks then
          raise;
        if not (Raised is AClass) then
          Problem := Format('expected %s but %s was raised: %s', [string(AClass.ClassName), string(Raised.ClassName), Raised.Message])
        else if (APart <> '') and (Pos(APart, Raised.Message) = 0) then
          Problem := Format('%s was raised, but %s is not in its message: %s', [string(Raised.ClassName), Quoted(APart), Raised.Message])
        else
          Problem := '';
      end;
    end;
  finally
    Collecting := WasCollecting;
  end;
  if IsAboutChecks then
    TTestNotes.Return(Mark);
  if Problem <> '' then
    FailedWith(Problem, AMessage);
end;

class procedure TCheck.NoError(const AAction: TProc; const AMessage: string);
begin
  TTestNotes.CountCheck;
  var Problem := '';
  try
    AAction();
  except
    on Raised: Exception do
    begin
      if Raised is EAssertionFailedError then
        raise;
      Problem := Format('expected no exception but %s was raised: %s', [string(Raised.ClassName), Raised.Message]);
    end;
  end;
  if Problem <> '' then
    FailedWith(Problem, AMessage);
end;

class procedure TCheck.Fail(const AMessage: string);
begin
  TTestNotes.CountCheck;
  FailedWith(AMessage, '');
end;

class procedure TCheck.All(const AAction: TProc);
begin
  var Mark := TTestNotes.Mark;
  Inc(Collecting);
  try
    AAction();
  finally
    Dec(Collecting);
  end;
  { the outermost one ends the test }
  if (Collecting = 0) and (TTestNotes.Mark > Mark) then
    raise ECheckFailed.Create(TTestNotes.Failures[Mark].Text);
end;

initialization
  InitCriticalSection(NotesLock);

finalization
  DoneCriticalSection(NotesLock);
end.
