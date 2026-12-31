unit RttiCallTests;

{ Rtti.Invoke and method implementations against the compiler's own calls: every kind of argument and result, first,
  in the middle and past the registers. Each check goes both ways: Invoke calls a compiled routine, and compiled code
  calls an implementation made at run time. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Classes,
  System.Variants,
  System.TypInfo,
  System.Rtti,
  fpcunit,
  testregistry;
{$ENDREGION}

type
  TRttiCallTests = class(TTestCase)
  published
    procedure Ordinals;
    procedure Pointers;
    procedure Floats;
    procedure Sets;
    procedure StringsAndArrays;
    procedure Interfaces;
    procedure Methods;
    procedure Records_Integer;
    procedure Records_Float;
    procedure Records_Mixed;
    procedure Records_Large;
    procedure Records_Packed;
    procedure Records_Nested;
    procedure Records_Managed;
    procedure Records_WithAssign;
    procedure StaticArrays;
  end;

  TRttiMemberTests = class(TTestCase)
  private
    FSeen: string;
    procedure AfterWhole(AInstance: TObject; AMethod: TRttiMethod; const AArguments: TValueArray; var AResult: TValue);
  published
    procedure ManyArguments;
    procedure MixedArguments;
    procedure Text;
    procedure OpenArray;
    procedure UntypedConst;
    procedure VarAndOut;
    procedure ClassMethods;
    procedure VirtualMethod;
    procedure Constructors;
    procedure RecordMethods;
    procedure RecordProperties;
    procedure Exceptions;
    procedure InterfaceMethod;
    procedure VirtualInterface;
    { on Windows an exception does not pass the code made at run time (an access violation in its place) }
    {$IFNDEF MSWINDOWS}
    procedure VirtualInterface_Exception;
    {$ENDIF}
    procedure MethodInterceptor;
  end;

implementation

{ untyped: @ of a variable of a method type is the method in it, not its address }
procedure Extract(const AValue: TValue; out ATarget);
begin
  AValue.ExtractRawData(@ATarget);
end;

function SameBytes(const AOne, AOther; ASize: Integer): Boolean;
begin
  Result := CompareMem(@AOne, @AOther, ASize);
end;

function BytesText(const AValue; ASize: Integer): string;
begin
  Result := '';
  for var I := 0 to ASize - 1 do
    Result := Result + IntToHex(PByte(@AValue)[I], 2);
end;

{$REGION 'values of one type, through every place an argument can have'}
type
  { AFill: bytes of a type without managed fields and floats of 80 bits; else the two values are given }
  TCalls<T> = class
  public type
    TFirst = function(AValue: T): T;
    TMiddle = function(A: Integer; AValue: T; B: Double; C: Int64): T;
    TByConst = function(A: Integer; const AValue: T; B: Single): T;
    TByVar = procedure(A: Integer; var AValue: T; out AOther: T);
    TSpilled = function(A, B, C, D, E: Int64; AValue: T; F, G, H, I, J, K, L: Double; AOther: T; M: Integer; ALast: T; N: Single): T;
    TOfObject = function(A: ShortInt; AValue: T; const AOther: T; B: Double): T of object;
    TCdecl = function(A: Integer; AValue: T; B: Double; const AOther: T): T; cdecl;
  private class var
    FTest: TTestCase;
    FName: string;
    FSize: Integer;
    FOne, FTwo: T;
  private
    class procedure Same(const AWhat: string; const AExpected, AGot: T); static;
    class procedure Arguments(const AWhat: string; ACorrect: Boolean); static;
    class function First(AValue: T): T; static;
    class function Middle(A: Integer; AValue: T; B: Double; C: Int64): T; static;
    class function ByConst(A: Integer; const AValue: T; B: Single): T; static;
    class procedure ByVar(A: Integer; var AValue: T; out AOther: T); static;
    class function Spilled(A, B, C, D, E: Int64; AValue: T; F, G, H, I, J, K, L: Double; AOther: T; M: Integer; ALast: T; N: Single): T; static;
    function OfObject(A: ShortInt; AValue: T; const AOther: T; B: Double): T;
    class function Cdecl_(A: Integer; AValue: T; B: Double; const AOther: T): T; static; cdecl;
    class function Implemented(AType: Pointer; ACallback: TMethodImplementationCallback): TMethodImplementation; static;
    class function Value(const AArguments: TValueArray; AIndex: Integer): T; static;
    class procedure Invoked; static;
    class procedure Implementations; static;
  public
    class procedure Run(ATest: TTestCase; const AOne, ATwo: T; ASize: Integer = 0); static;
    class procedure Fill(ATest: TTestCase); static;
  end;

class procedure TCalls<T>.Same(const AWhat: string; const AExpected, AGot: T);
begin
  if not SameBytes(AExpected, AGot, FSize) then
    FTest.Fail(FName + ', ' + AWhat + ': got ' + BytesText(AGot, FSize));
end;

class procedure TCalls<T>.Arguments(const AWhat: string; ACorrect: Boolean);
begin
  if not ACorrect then
    FTest.Fail(FName + ', ' + AWhat + ': the arguments beside it');
end;

class function TCalls<T>.First(AValue: T): T;
begin
  Same('first', FOne, AValue);
  Result := FTwo;
end;

class function TCalls<T>.Middle(A: Integer; AValue: T; B: Double; C: Int64): T;
begin
  Arguments('middle', (A = -7) and (B = 2.5) and (C = High(Int64) - 1));
  Same('middle', FOne, AValue);
  Result := FTwo;
end;

class function TCalls<T>.ByConst(A: Integer; const AValue: T; B: Single): T;
begin
  Arguments('const', (A = -7) and (B = 2.5));
  Same('const', FOne, AValue);
  Result := FTwo;
end;

class procedure TCalls<T>.ByVar(A: Integer; var AValue: T; out AOther: T);
begin
  Arguments('var', A = -7);
  Same('var', FOne, AValue);
  AValue := FTwo;
  AOther := FOne;
end;

class function TCalls<T>.Spilled(A, B, C, D, E: Int64; AValue: T; F, G, H, I, J, K, L: Double; AOther: T; M: Integer; ALast: T; N: Single): T;
begin
  Arguments('spilled', (A = 1) and (B = 2) and (C = 3) and (D = 4) and (E = 5) and (F = 0.5) and (G = 1.5) and (H = 2.5) and
    (I = 3.5) and (J = 4.5) and (K = 5.5) and (L = 6.5) and (M = -7) and (N = 7.5));
  Same('spilled, first', FOne, AValue);
  Same('spilled, second', FTwo, AOther);
  Same('spilled, third', FOne, ALast);
  Result := FTwo;
end;

function TCalls<T>.OfObject(A: ShortInt; AValue: T; const AOther: T; B: Double): T;
begin
  Arguments('method', (ClassType = TCalls<T>) and (A = -7) and (B = 2.5));
  Same('method', FOne, AValue);
  Same('method, const', FTwo, AOther);
  Result := FTwo;
end;

class function TCalls<T>.Cdecl_(A: Integer; AValue: T; B: Double; const AOther: T): T;
begin
  Arguments('cdecl', (A = -7) and (B = 2.5));
  Same('cdecl', FOne, AValue);
  Same('cdecl, const', FTwo, AOther);
  Result := FTwo;
end;

class procedure TCalls<T>.Invoked;
var
  Got: T;
begin
  var Context := TRttiContext.Create;
  var One := TValue.From<T>(FOne);
  var Two := TValue.From<T>(FTwo);
  var Invoke := function(AType: Pointer; const ACallable: TValue; const AArguments: TArray<TValue>): TValue
    begin
      Result := (Context.GetType(AType) as TRttiInvokableType).Invoke(ACallable, AArguments);
    end;

  var CallFirst: TFirst := First;
  Extract(Invoke(TypeInfo(TFirst), TValue.From<TFirst>(CallFirst), [One]), Got);
  Same('first, result', FTwo, Got);
  var CallMiddle: TMiddle := Middle;
  Extract(Invoke(TypeInfo(TMiddle), TValue.From<TMiddle>(CallMiddle), [-7, One, 2.5, Int64(High(Int64) - 1)]), Got);
  Same('middle, result', FTwo, Got);
  var CallConst: TByConst := ByConst;
  Extract(Invoke(TypeInfo(TByConst), TValue.From<TByConst>(CallConst), [-7, One, TValue.From<Single>(2.5)]), Got);
  Same('const, result', FTwo, Got);
  var CallSpilled: TSpilled := Spilled;
  Extract(Invoke(TypeInfo(TSpilled), TValue.From<TSpilled>(CallSpilled), [Int64(1), Int64(2), Int64(3), Int64(4), Int64(5), One, 0.5, 1.5, 2.5, 3.5,
    4.5, 5.5, 6.5, Two, -7, One, TValue.From<Single>(7.5)]), Got);
  Same('spilled, result', FTwo, Got);
  var Self_ := autofree TCalls<T>.Create;
  var CallMethod: TOfObject := Self_.OfObject;
  Extract(Invoke(TypeInfo(TOfObject), TValue.From<TOfObject>(CallMethod), [TValue.From<ShortInt>(-7), One, Two, 2.5]), Got);
  Same('method, result', FTwo, Got);
  var CallCdecl: TCdecl := Cdecl_;
  Extract(Invoke(TypeInfo(TCdecl), TValue.From<TCdecl>(CallCdecl), [-7, One, 2.5, Two]), Got);
  Same('cdecl, result', FTwo, Got);

  var CallVar: TByVar := ByVar;
  { the values of the array are the variables }
  var Arguments_: TArray<TValue> := [-7, One, Two];
  Invoke(TypeInfo(TByVar), TValue.From<TByVar>(CallVar), Arguments_);
  Extract(Arguments_[1], Got);
  Same('var, changed', FTwo, Got);
  Extract(Arguments_[2], Got);
  Same('out', FOne, Got);
end;

class function TCalls<T>.Implemented(AType: Pointer; ACallback: TMethodImplementationCallback): TMethodImplementation;
begin
  var Context := TRttiContext.Create;
  Result := (Context.GetType(AType) as TRttiInvokableType).CreateImplementation(nil, ACallback);
end;

class function TCalls<T>.Value(const AArguments: TValueArray; AIndex: Integer): T;
begin
  Extract(AArguments[AIndex], Result);
end;

class procedure TCalls<T>.Implementations;
begin
  var Two := TValue.From<T>(FTwo);
  var ForFirst := autofree Implemented(TypeInfo(TFirst), procedure(AData: Pointer; const AArguments: TValueArray; out AResult: TValue)
    begin
      Same('implementation, first', FOne, Value(AArguments, 0));
      AResult := TValue.From<T>(FTwo);
    end);
  var CallFirst: TFirst;
  PPointer(@@CallFirst)^ := ForFirst.CodeAddress;
  Same('implementation, first, result', FTwo, CallFirst(FOne));

  var ForSpilled := autofree Implemented(TypeInfo(TSpilled), procedure(AData: Pointer; const AArguments: TValueArray; out AResult: TValue)
    begin
      for var I := 0 to 4 do
        Arguments('implementation, spilled', AArguments[I].AsInt64 = I + 1);
      for var I := 0 to 6 do
        Arguments('implementation, spilled', AArguments[6 + I].AsExtended = I + 0.5);
      Arguments('implementation, spilled', (AArguments[14].AsInteger = -7) and (AArguments[16].AsExtended = 7.5));
      Same('implementation, spilled, first', FOne, Value(AArguments, 5));
      Same('implementation, spilled, second', FTwo, Value(AArguments, 13));
      Same('implementation, spilled, third', FOne, Value(AArguments, 15));
      AResult := TValue.From<T>(FTwo);
    end);
  var CallSpilled: TSpilled;
  PPointer(@@CallSpilled)^ := ForSpilled.CodeAddress;
  Same('implementation, spilled, result', FTwo,
    CallSpilled(1, 2, 3, 4, 5, FOne, 0.5, 1.5, 2.5, 3.5, 4.5, 5.5, 6.5, FTwo, -7, FOne, 7.5));

  var ForMethod := autofree Implemented(TypeInfo(TOfObject), procedure(AData: Pointer; const AArguments: TValueArray; out AResult: TValue)
    begin
      Arguments('implementation, method', (PPointer(AArguments[0].GetReferenceToRawData)^ = Pointer(FTest)) and
        (AArguments[1].AsInteger = -7) and (AArguments[4].AsExtended = 2.5));
      Same('implementation, method', FOne, Value(AArguments, 2));
      Same('implementation, method, const', FTwo, Value(AArguments, 3));
      AResult := TValue.From<T>(FTwo);
    end);
  var CallMethod: TOfObject;
  TMethod(CallMethod).Code := ForMethod.CodeAddress;
  TMethod(CallMethod).Data := FTest;
  Same('implementation, method, result', FTwo, CallMethod(-7, FOne, FTwo, 2.5));

  var ForVar := autofree Implemented(TypeInfo(TByVar), procedure(AData: Pointer; const AArguments: TValueArray; out AResult: TValue)
    begin
      Same('implementation, var', FOne, Value(AArguments, 1));
      AArguments[1] := TValue.From<T>(FTwo);
      AArguments[2] := TValue.From<T>(FOne);
    end);
  var CallVar: TByVar;
  PPointer(@@CallVar)^ := ForVar.CodeAddress;
  var Changed: T := FOne;
  var Other: T := FTwo;
  CallVar(-7, Changed, Other);
  Same('implementation, var, changed', FTwo, Changed);
  Same('implementation, out', FOne, Other);
end;

class procedure TCalls<T>.Run(ATest: TTestCase; const AOne, ATwo: T; ASize: Integer);
begin
  FTest := ATest;
  FName := Format('%s (%d bytes)', [GetTypeName(TypeInfo(T)), SizeOf(T)]);
  FSize := if ASize = 0 then SizeOf(T) else ASize;
  FOne := AOne;
  FTwo := ATwo;
  try
    Invoked;
    { on Windows an implementation takes no letter by itself }
    if {$IFDEF MSWINDOWS}not (PTypeInfo(TypeInfo(T))^.Kind in [tkChar, tkWChar]){$ELSE}True{$ENDIF} then
      Implementations;
  except
    on E: Exception do
    begin
      if not (E is EAssertionFailedError) then
        E.Message := FName + ': ' + E.Message;
      raise;
    end;
  end;
  FOne := Default(T);
  FTwo := Default(T);
end;

class procedure TCalls<T>.Fill(ATest: TTestCase);
var
  One, Two: T;
begin
  for var I := 0 to SizeOf(T) - 1 do
  begin
    PByte(@One)[I] := I + 1;
    PByte(@Two)[I] := I + 65;
  end;
  Run(ATest, One, Two);
end;
{$ENDREGION}

{$REGION 'types'}
type
  TSmall = (smOne, smTwo, smThree);
  {$MINENUMSIZE 2}
  TWide = (wiOne, wiTwo);
  {$MINENUMSIZE 1}
  TSet1 = set of 0..7;
  TSet2 = set of 0..15;
  TSet4 = set of 0..31;
  TSet8 = set of 0..63;
  TSet32 = set of Byte;

  TI1 = record A: Byte; end;
  TI2 = record A: Word; end;
  TI3 = record A, B, C: Byte; end;
  TI4 = record A: Integer; end;
  TI5 = record A: array[0..4] of Byte; end;
  TI6 = record A, B, C: Word; end;
  TI7 = record A: array[0..6] of Byte; end;
  TI8 = record A, B: Integer; end;
  TI9 = record A: array[0..8] of Byte; end;
  TI12 = record A, B, C: Integer; end;
  TI15 = record A: array[0..14] of Byte; end;
  TI16 = record A, B: Int64; end;
  TI24 = record A, B, C: Int64; end;
  TI33 = record A: array[0..32] of Byte; end;
  TI64 = record A: array[0..7] of Int64; end;
  TF4 = record X: Single; end;
  TF8 = record X, Y: Single; end;
  TF12 = record X, Y, Z: Single; end;
  TF16 = record X, Y, Z, W: Single; end;
  TF20 = record X: array[0..4] of Single; end;
  TD8 = record X: Double; end;
  TD16 = record X, Y: Double; end;
  TD24 = record X, Y, Z: Double; end;
  TD64 = record X: array[0..7] of Double; end;
  TIntDouble = record A: Int64; X: Double; end;
  TDoubleInt = record X: Double; A: Int64; end;
  TSingleInt = record X: Single; A: Integer; end;
  TSinglesInt = record X, Y: Single; A: Integer; end;
  TIntSingles = record A, B: Integer; X, Y: Single; end;
  TDoubleWord = record X: Double; A, B: Word; C: Integer; end;
  TCurrencyDouble = record A: Currency; X: Double; end;
  TUnion = record
    case Integer of
      0: (X: Double);
      1: (A, B: Integer);
  end;
  TUnionFloat = record
    case Integer of
      0: (X: Double);
      1: (Y, Z: Single);
  end;
  TPacked5 = packed record A: Byte; B: Integer; end;
  TPacked9 = packed record A: Byte; B: Int64; end;
  TPacked16 = packed record A: Integer; X: Double; B: Integer; end;
  TPacked20 = packed record A: Integer; X, Y: Double; end;
  TInner = record X: Single; end;
  TNested8 = record A: TInner; B: TInner; end;
  TNested16 = record A: TF8; B: TI8; end;
  TNested12 = record A: TI4; B: array[0..1] of TInner; end;
  TWithSet = record A: TSet4; B: TSmall; C: Boolean; end;
  TWithMethod = record A: TNotifyEvent; end;
  TWithShort = record A: string[7]; end;
  TWithExtended = record A: Extended; end;
  TExtendedInt = record A: Extended; B: Int64; end;
  TText1 = record A: string; end;
  TText2 = record A: string; B: Integer; end;
  TText3 = record A: string; X: Double; B: TArray<Integer>; end;
  TGuarded = record
    Value: Integer;
    class operator Assign(var ALeft: TGuarded; const [ref] ARight: TGuarded);
  end;
  TBytes3 = array[0..2] of Byte;
  TBytes8 = array[0..7] of Byte;
  TSingles2 = array[0..1] of Single;
  TDoubles2 = array[0..1] of Double;
  TDoubles3 = array[0..2] of Double;

class operator TGuarded.Assign(var ALeft: TGuarded; const [ref] ARight: TGuarded);
begin
  ALeft.Value := ARight.Value;
end;
{$ENDREGION}

{$REGION 'TRttiCallTests'}
procedure TRttiCallTests.Ordinals;
begin
  TCalls<Byte>.Run(Self, 200, 1);
  TCalls<ShortInt>.Run(Self, -100, 100);
  TCalls<Word>.Run(Self, 60000, 1);
  TCalls<SmallInt>.Run(Self, -30000, 3);
  TCalls<Integer>.Run(Self, Low(Integer), -1);
  TCalls<Cardinal>.Run(Self, High(Cardinal), 7);
  TCalls<Int64>.Run(Self, Low(Int64), -1);
  TCalls<UInt64>.Run(Self, High(UInt64), 1);
  TCalls<Boolean>.Run(Self, True, False);
  TCalls<LongBool>.Run(Self, True, False);
  TCalls<Char>.Run(Self, '한', 'a');
  TCalls<AnsiChar>.Run(Self, 'x', 'y');
  TCalls<TSmall>.Run(Self, smThree, smTwo);
  TCalls<TWide>.Run(Self, wiTwo, wiOne);
end;

procedure TRttiCallTests.Pointers;
begin
  TCalls<Pointer>.Run(Self, Self, nil);
  TCalls<TObject>.Run(Self, Self, nil);
  TCalls<TClass>.Run(Self, TRttiCallTests, TObject);
end;

procedure TRttiCallTests.Floats;
begin
  TCalls<Single>.Run(Self, 1.25, -3.5);
  TCalls<Double>.Run(Self, 1 / 3, -1E300);
  TCalls<Currency>.Run(Self, 922337203685477.5807, -0.0001);
  TCalls<Comp>.Run(Self, 9007199254740993, -5);
  TCalls<TDateTime>.Run(Self, 46000.5, 0);
  { the bytes behind the 10 are nobody's }
  TCalls<Extended>.Run(Self, Extended(1) / 3, -2.5, if SizeOf(Extended) > 8 then 10 else 8);
end;

procedure TRttiCallTests.Sets;
begin
  TCalls<TSet1>.Run(Self, [1, 7], [0]);
  TCalls<TSet2>.Run(Self, [1, 15], [8]);
  TCalls<TSet4>.Run(Self, [1, 31], [16]);
{$IFNDEF MSWINDOWS}
  { on Windows Invoke fails with an access violation at a set of 5 to 8 bytes, and TValue.Make has no place for a larger
    one as a result }
  TCalls<TSet8>.Run(Self, [1, 63], [40]);
  TCalls<TSet32>.Run(Self, [1, 255], [40, 128]);
{$ENDIF}
end;

procedure TRttiCallTests.StringsAndArrays;
begin
  TCalls<string>.Run(Self, StringOfChar('a', 5), StringOfChar('한', 3));
  TCalls<string>.Run(Self, '', StringOfChar('x', 3));
  TCalls<AnsiString>.Run(Self, AnsiString(StringOfChar('a', 5)), AnsiString(StringOfChar('x', 3)));
  TCalls<TArray<Integer>>.Run(Self, [1, 2, 3], [4]);
  TCalls<TArray<string>>.Run(Self, ['a', 'b'], nil);
end;

procedure TRttiCallTests.Interfaces;
begin
  var One: IInterface := TInterfacedObject.Create;
  var Two: IInterface := TInterfacedObject.Create;
  TCalls<IInterface>.Run(Self, One, Two);
  AssertEquals('references', 1, One._AddRef - 1);
  One._Release;
end;

procedure TRttiCallTests.Methods;
begin
  var One: TNotifyEvent;
  var Two: TNotifyEvent;
  TMethod(One).Code := Pointer(123);
  TMethod(One).Data := Self;
  TMethod(Two).Code := Pointer(456);
  TMethod(Two).Data := nil;
  TCalls<TNotifyEvent>.Run(Self, One, Two);
end;

procedure TRttiCallTests.Records_Integer;
begin
  TCalls<TI1>.Fill(Self);
  TCalls<TI2>.Fill(Self);
  TCalls<TI3>.Fill(Self);
  TCalls<TI4>.Fill(Self);
  TCalls<TI5>.Fill(Self);
  TCalls<TI6>.Fill(Self);
  TCalls<TI7>.Fill(Self);
  TCalls<TI8>.Fill(Self);
  TCalls<TI9>.Fill(Self);
  TCalls<TI12>.Fill(Self);
  TCalls<TI15>.Fill(Self);
  TCalls<TI16>.Fill(Self);
  TCalls<TPoint>.Fill(Self);
  TCalls<TRect>.Fill(Self);
  TCalls<TGUID>.Fill(Self);
end;

procedure TRttiCallTests.Records_Float;
begin
  TCalls<TF4>.Fill(Self);
  TCalls<TF8>.Fill(Self);
  TCalls<TF12>.Fill(Self);
  TCalls<TF16>.Fill(Self);
  TCalls<TD8>.Fill(Self);
  TCalls<TD16>.Fill(Self);
  TCalls<TPointF>.Fill(Self);
end;

procedure TRttiCallTests.Records_Mixed;
begin
  TCalls<TIntDouble>.Fill(Self);
  TCalls<TDoubleInt>.Fill(Self);
  TCalls<TSingleInt>.Fill(Self);
  TCalls<TSinglesInt>.Fill(Self);
  TCalls<TIntSingles>.Fill(Self);
  TCalls<TDoubleWord>.Fill(Self);
  TCalls<TCurrencyDouble>.Fill(Self);
  TCalls<TUnion>.Fill(Self);
  TCalls<TUnionFloat>.Fill(Self);
end;

procedure TRttiCallTests.Records_Large;
begin
  TCalls<TF20>.Fill(Self);
  TCalls<TI24>.Fill(Self);
  TCalls<TD24>.Fill(Self);
  TCalls<TI33>.Fill(Self);
  TCalls<TI64>.Fill(Self);
  TCalls<TD64>.Fill(Self);
end;

procedure TRttiCallTests.Records_Packed;
begin
  TCalls<TPacked5>.Fill(Self);
  TCalls<TPacked9>.Fill(Self);
  TCalls<TPacked16>.Fill(Self);
  TCalls<TPacked20>.Fill(Self);
end;

procedure TRttiCallTests.Records_Nested;
begin
  TCalls<TNested8>.Fill(Self);
  TCalls<TNested12>.Fill(Self);
  TCalls<TNested16>.Fill(Self);
  TCalls<TWithSet>.Fill(Self);
  TCalls<TWithMethod>.Fill(Self);
  TCalls<TWithShort>.Fill(Self);
  var One, Two: TWithExtended;
  One.A := Extended(1) / 3;
  Two.A := -2.5;
  TCalls<TWithExtended>.Run(Self, One, Two, if SizeOf(Extended) > 8 then 10 else 8);
  var Three, Four: TExtendedInt;
  FillChar(Three, SizeOf(Three), 0);
  FillChar(Four, SizeOf(Four), 0);
  Three.B := 12345;
  Four.B := -1;
  TCalls<TExtendedInt>.Run(Self, Three, Four);
end;

procedure TRttiCallTests.Records_Managed;
begin
  var A1, A2: TText1;
  A1.A := StringOfChar('1', 6);
  A2.A := StringOfChar('2', 6);
  TCalls<TText1>.Run(Self, A1, A2);
  var B1, B2: TText2;
  FillChar(B1, SizeOf(B1), 0);
  FillChar(B2, SizeOf(B2), 0);
  B1.A := A1.A;
  B1.B := 5;
  B2.A := A2.A;
  TCalls<TText2>.Run(Self, B1, B2, 12);
  var C1, C2: TText3;
  C1.A := A1.A;
  C1.X := 1.5;
  C1.B := [1, 2, 3];
  C2.A := A2.A;
  C2.X := -1.5;
  C2.B := nil;
  TCalls<TText3>.Run(Self, C1, C2);
end;

type
  TGuardedByConst = function(const AValue: TGuarded; A: Integer): Integer;
  TGuardedByValue = function(AValue: TGuarded; A: Integer): Integer;

function GuardedByConst(const AValue: TGuarded; A: Integer): Integer;
begin
  Result := AValue.Value + A;
end;

function GuardedByValue(AValue: TGuarded; A: Integer): Integer;
begin
  Result := AValue.Value + A;
end;

procedure TRttiCallTests.Records_WithAssign;
begin
  var Context := TRttiContext.Create;
  var Guarded: TGuarded;
  Guarded.Value := 40;
  var ByConst: TGuardedByConst := GuardedByConst;
{$IFNDEF MSWINDOWS}
  { on Windows the routine gets the bytes of a record of 1, 2, 4 or 8 bytes where it wants its address }
  AssertEquals(42, (Context.GetType(TypeInfo(TGuardedByConst)) as TRttiInvokableType).Invoke(TValue.From<TGuardedByConst>(ByConst),
    [TValue.From<TGuarded>(Guarded), 2]).AsInteger);
  { by value the routine takes over a copy made its own way: said, not done wrong }
  var ByValue: TGuardedByValue := GuardedByValue;
  try
    (Context.GetType(TypeInfo(TGuardedByValue)) as TRttiInvokableType).Invoke(TValue.From<TGuardedByValue>(ByValue),
      [TValue.From<TGuarded>(Guarded), 2]);
    Fail('no exception');
  except
    on E: ENotImplemented do;
  end;
{$ENDIF}
end;

procedure TRttiCallTests.StaticArrays;
begin
  TCalls<TBytes3>.Fill(Self);
  TCalls<TBytes8>.Fill(Self);
  TCalls<TSingles2>.Fill(Self);
  TCalls<TDoubles2>.Fill(Self);
  TCalls<TDoubles3>.Fill(Self);
end;
{$ENDREGION}

{$REGION 'members'}
type
  {$RTTI EXPLICIT METHODS([vcPublic, vcPublished]) PROPERTIES([vcPublic, vcPublished])}
  {$M+}
  IShop = interface
    ['{4B5C5B0E-6C0C-4B53-9E0E-0B1D6E1C2F11}']
    function Price(const AName: string; ACount: Integer; ARate: Double): Currency;
    procedure Rename(var AName: string; out ALength: Integer);
    function Corner(const AArea: TRect; AScale: Single): TPointF;
    function Names: TArray<string>;
    procedure Close;
  end;
  {$M-}

  EShop = class(Exception);

  TShop = class(TInterfacedObject, IShop)
  private
    FArea: TRect;
    FGuid: TGUID;
    FPlace: TI64;
    procedure SetArea(const AValue: TRect);
    procedure SetGuid(AValue: TGUID);
    function GetPlace: TI64;
    procedure SetPlace(AValue: TI64);
    procedure SetPlaceConst(const AValue: TI64);
  public
    Name: string;
    constructor Create(const AName: string; ACount: Integer);
    function Price(const AName: string; ACount: Integer; ARate: Double): Currency;
    procedure Rename(var AName: string; out ALength: Integer);
    function Corner(const AArea: TRect; AScale: Single): TPointF;
    function Names: TArray<string>;
    procedure Close;
    function Many(A1: Byte; A2: Integer; A3: Int64; A4: Word; A5: SmallInt; A6: Cardinal; A7: string; A8: Integer; A9: TPoint;
      A10: Boolean; A11: Double; A12: string): string;
    function Mixed(A1: Integer; B1: Double; const A2: string; B2: Single; const C1: TDoubleInt; const C2: TRect; C3: TI24;
      D1: Extended; E1: Variant; const E2: Variant; F1: ShortString; G1: Currency): string;
    function Sum(const AValues: array of Integer): Integer;
    function Joined(const AValues: array of string; const ASeparator: string): string;
    function Raw(const AValue; ASize: Integer): Integer;
    class function Kind(ALevel: Integer): string;
    class function Twice(ALevel: Integer): Integer; static;
    function Whole: string; virtual;
    procedure Fail_(const AMessage: string);
    property Area: TRect read FArea write SetArea;
    property Guid: TGUID read FGuid write SetGuid;
    property Place: TI64 read GetPlace write SetPlace;
    property PlaceConst: TI64 read FPlace write SetPlaceConst;
  end;

  TBigShop = class(TShop)
  public
    function Whole: string; override;
  end;

  TAmount = record
    Value, Scale: Integer;
    constructor Create(AValue, AScale: Integer);
    function Scaled(ABy: Double): Double;
    procedure Add(AValue: Integer);
    class function Of_(AValue: Integer): TAmount; static;
  end;

constructor TShop.Create(const AName: string; ACount: Integer);
begin
  inherited Create;
  Name := AName + ACount.ToString;
end;

procedure TShop.SetArea(const AValue: TRect);
begin
  FArea := AValue;
end;

procedure TShop.SetGuid(AValue: TGUID);
begin
  FGuid := AValue;
end;

function TShop.GetPlace: TI64;
begin
  Result := FPlace;
end;

procedure TShop.SetPlace(AValue: TI64);
begin
  FPlace := AValue;
  AValue.A[0] := 0;
end;

procedure TShop.SetPlaceConst(const AValue: TI64);
begin
  FPlace := AValue;
end;

function TShop.Price(const AName: string; ACount: Integer; ARate: Double): Currency;
begin
  Result := Length(AName) * ACount * ARate;
end;

procedure TShop.Rename(var AName: string; out ALength: Integer);
begin
  AName := Name + AName;
  ALength := Length(AName);
end;

function TShop.Corner(const AArea: TRect; AScale: Single): TPointF;
begin
  Result := TPointF.Create(AArea.Right * AScale, AArea.Bottom * AScale);
end;

function TShop.Names: TArray<string>;
begin
  Result := [Name, 'b'];
end;

procedure TShop.Close;
begin
  Name := 'closed';
end;

function TShop.Many(A1: Byte; A2: Integer; A3: Int64; A4: Word; A5: SmallInt; A6: Cardinal; A7: string; A8: Integer; A9: TPoint;
  A10: Boolean; A11: Double; A12: string): string;
begin
  Result := Format('%d %d %d %d %d %d %s %d %d %d %s %g %s %s', [A1, A2, A3, A4, A5, A6, A7, A8, A9.X, A9.Y, BoolToStr(A10, True), A11, A12, Name],
    TFormatSettings.Invariant);
end;

function TShop.Mixed(A1: Integer; B1: Double; const A2: string; B2: Single; const C1: TDoubleInt; const C2: TRect; C3: TI24;
  D1: Extended; E1: Variant; const E2: Variant; F1: ShortString; G1: Currency): string;
begin
  Result := Format('%d %g %s %g %g %d %d %d %d %d %g %s %s %s %m', [A1, B1, A2, B2, C1.X, C1.A, C2.Left, C2.Bottom, C3.A, C3.C, D1,
    VarToStr(E1), VarToStr(E2), string(F1), G1], TFormatSettings.Invariant);
end;

function TShop.Sum(const AValues: array of Integer): Integer;
begin
  Result := 0;
  for var Value in AValues do
    Inc(Result, Value);
end;

function TShop.Joined(const AValues: array of string; const ASeparator: string): string;
begin
  Result := string.Join(ASeparator, AValues);
end;

function TShop.Raw(const AValue; ASize: Integer): Integer;
begin
  Result := 0;
  for var I := 0 to ASize - 1 do
    Inc(Result, PByte(@AValue)[I]);
end;

class function TShop.Kind(ALevel: Integer): string;
begin
  Result := ClassName + ALevel.ToString;
end;

class function TShop.Twice(ALevel: Integer): Integer;
begin
  Result := ALevel * 2;
end;

function TShop.Whole: string;
begin
  Result := 'shop ' + Name;
end;

procedure TShop.Fail_(const AMessage: string);
begin
  raise EShop.Create(AMessage);
end;

function TBigShop.Whole: string;
begin
  Result := 'big ' + inherited Whole;
end;

constructor TAmount.Create(AValue, AScale: Integer);
begin
  Value := AValue;
  Scale := AScale;
end;

function TAmount.Scaled(ABy: Double): Double;
begin
  Result := Value * Scale * ABy;
end;

procedure TAmount.Add(AValue: Integer);
begin
  Inc(Value, AValue);
end;

class function TAmount.Of_(AValue: Integer): TAmount;
begin
  Result.Value := AValue;
  Result.Scale := 1;
end;

function Called(AObject: TObject; const AName: string; const AArguments: TArray<TValue>): TValue;
begin
  var Context := TRttiContext.Create;
  Result := Context.GetType(AObject.ClassType).GetMethod(AName).Invoke(AObject, AArguments);
end;

procedure TRttiMemberTests.ManyArguments;
begin
  var Shop := autofree TShop.Create('shop', 1);
  var Expected := Shop.Many(1, -2, High(Int64), 4, -5, High(Cardinal), 'seven', -8, TPoint.Create(9, -9), True, 11.5, 'twelve');
  AssertEquals(Expected, Called(Shop, 'Many', [TValue.From<Byte>(1), -2, High(Int64), TValue.From<Word>(4), TValue.From<SmallInt>(-5),
    TValue.From<Cardinal>(High(Cardinal)), 'seven', -8, TValue.From<TPoint>(TPoint.Create(9, -9)), True, 11.5, 'twelve']).AsString);
end;

procedure TRttiMemberTests.MixedArguments;
begin
  var Shop := autofree TShop.Create('shop', 1);
  var C1: TDoubleInt;
  C1.X := 0.25;
  C1.A := 77;
  var C2 := TRect.Create(1, 2, 3, 4);
  var C3: TI24;
  C3.A := 5;
  C3.B := 6;
  C3.C := 7;
  var E1: Variant := '한글';
  var E2: Variant := 12.5;
  var F1: ShortString := 'short';
  var G1: Currency := 1234.56;
  var Expected := Shop.Mixed(-1, 1.5, 'two', 2.5, C1, C2, C3, 0.125, E1, E2, F1, G1);
  AssertEquals(Expected, Called(Shop, 'Mixed', [-1, 1.5, 'two', TValue.From<Single>(2.5), TValue.From<TDoubleInt>(C1),
    TValue.From<TRect>(C2), TValue.From<TI24>(C3), TValue.From<Extended>(0.125), TValue.From(TypeInfo(Variant), @E1),
    TValue.From(TypeInfo(Variant), @E2), TValue.From<ShortString>(F1), TValue.From<Currency>(G1)]).AsString);
end;

procedure TRttiMemberTests.Text;
begin
  var Shop := autofree TShop.Create('가게', 7);
  AssertEquals('string', 'shop 가게7', Called(Shop, 'Whole', []).AsString);
  var Names := Called(Shop, 'Names', []);
  AssertEquals('array', 2, Names.GetArrayLength);
  AssertEquals('element', '가게7', Names.GetArrayElement(0).AsString);
  AssertEquals('currency', 31.5, Double(Called(Shop, 'Price', ['abc', 7, 1.5]).AsCurrency), 0);
end;

procedure TRttiMemberTests.OpenArray;
begin
  var Shop := autofree TShop.Create('shop', 1);
  AssertEquals(60, Called(Shop, 'Sum', [TValue.From<TArray<Integer>>([10, 20, 30])]).AsInteger);
  AssertEquals('a-b-c', Called(Shop, 'Joined', [TValue.From<TArray<string>>(['a', 'b', 'c']), '-']).AsString);
end;

procedure TRttiMemberTests.UntypedConst;
begin
  var Shop := autofree TShop.Create('shop', 1);
  AssertEquals(6, Called(Shop, 'Raw', [TValue.From<Integer>($00010203), 4]).AsInteger);
end;

procedure TRttiMemberTests.VarAndOut;
begin
  var Shop := autofree TShop.Create('shop', 1);
  var Arguments: TArray<TValue> := ['-new', TValue.From<Integer>(0)];
  Called(Shop, 'Rename', Arguments);
  AssertEquals('var', 'shop1-new', Arguments[0].AsString);
  AssertEquals('out', 9, Arguments[1].AsInteger);
end;

procedure TRttiMemberTests.ClassMethods;
begin
  var Context := TRttiContext.Create;
  var Shop := autofree TBigShop.Create('shop', 1);
  AssertEquals('of an object', 'TBigShop3', Context.GetType(TBigShop).GetMethod('Kind').Invoke(TBigShop, [3]).AsString);
  AssertEquals('static', 6, Context.GetType(TShop).GetMethod('Twice').Invoke(TValue.Empty, [3]).AsInteger);
end;

procedure TRttiMemberTests.VirtualMethod;
begin
  var Shop := autofree TBigShop.Create('shop', 1);
  AssertEquals('big shop shop1', Called(Shop, 'Whole', []).AsString);
end;

procedure TRttiMemberTests.Constructors;
begin
  var Context := TRttiContext.Create;
  var Made := Context.GetType(TBigShop).GetMethod('Create').Invoke(TBigShop, ['made', 5]);
  var Shop := autofree TObject(Made.AsObject);
  AssertEquals('class', 'TBigShop', Shop.ClassName);
  AssertEquals('fields', 'made5', TShop(Shop).Name);
end;

procedure TRttiMemberTests.RecordMethods;
begin
  var Context := TRttiContext.Create;
  var Kind := Context.GetType(TypeInfo(TAmount));
  var Amount := TAmount.Create(6, 7);
  AssertEquals('function', 21.0, Kind.GetMethod('Scaled').Invoke(TValue.From<TAmount>(Amount), [0.5]).AsExtended, 0);
  Kind.GetMethod('Add').Invoke(TValue.From<Pointer>(@Amount), [4]);
  AssertEquals('by its address', 10, Amount.Value);
  AssertEquals('static, a record as the result', 9, Kind.GetMethod('Of_').Invoke(TValue.Empty, [9]).AsType<TAmount>.Value);
  AssertEquals('constructor', 12, Kind.GetMethod('Create').Invoke(TValue.Empty, [12, 1]).AsType<TAmount>.Value);
end;

procedure TRttiMemberTests.RecordProperties;
begin
  var Context := TRttiContext.Create;
  var Kind := Context.GetType(TShop);
  var Shop := autofree TShop.Create('shop', 1);
  Kind.GetProperty('Area').SetValue(Shop, TValue.From<TRect>(TRect.Create(1, 2, 3, 4)));
  AssertEquals('16 bytes, const', 4, Kind.GetProperty('Area').GetValue(Shop).AsType<TRect>.Bottom);
  var Guid := TGUID.NewGuid;
  Kind.GetProperty('Guid').SetValue(Shop, TValue.From<TGUID>(Guid));
  AssertEquals('16 bytes, by value', Guid.ToString, Kind.GetProperty('Guid').GetValue(Shop).AsType<TGUID>.ToString);
  { whether the write method takes the record as const is not in the RTTI of the property }
  var Place: TI64;
  for var I := 0 to 7 do
    Place.A[I] := I + 1;
  Kind.GetProperty('Place').SetValue(Shop, TValue.From<TI64>(Place));
  AssertEquals('64 bytes, by value', 1, Kind.GetProperty('Place').GetValue(Shop).AsType<TI64>.A[0]);
  AssertEquals('64 bytes, by value: the last', 8, Shop.Place.A[7]);
  Place.A[0] := 100;
  Kind.GetProperty('PlaceConst').SetValue(Shop, TValue.From<TI64>(Place));
  AssertEquals('64 bytes, const', 100, Shop.Place.A[0]);
end;

procedure TRttiMemberTests.Exceptions;
begin
  var Shop := autofree TShop.Create('shop', 1);
  for var I := 1 to 3 do
  begin
    var Cleaned := False;
    try
      try
        Called(Shop, 'Fail_', ['number ' + I.ToString]);
      finally
        Cleaned := True;
      end;
      Fail('no exception');
    except
      on E: EShop do
        AssertEquals('number ' + I.ToString, E.Message);
    end;
    AssertTrue('finally', Cleaned);
  end;
end;

procedure TRttiMemberTests.InterfaceMethod;
begin
  var Context := TRttiContext.Create;
  var Shop: IShop := TShop.Create('shop', 1);
  var Kind := Context.GetType(TypeInfo(IShop));
  AssertEquals('currency', 31.5, Double(Kind.GetMethod('Price').Invoke(TValue.From<IShop>(Shop), ['abc', 7, 1.5]).AsCurrency), 0);
  var Corner := Kind.GetMethod('Corner').Invoke(TValue.From<IShop>(Shop), [TValue.From<TRect>(TRect.Create(1, 2, 3, 4)),
    TValue.From<Single>(0.5)]).AsType<TPointF>;
  AssertEquals('record X', 1.5, Corner.X, 0);
  AssertEquals('record Y', 2.0, Corner.Y, 0);
end;

type
  TShopStub = class(TVirtualInterface)
  private
    FCalls: string;
    procedure Answer(AMethod: TRttiMethod; const AArguments: TValueArray; out AResult: TValue);
  public
    constructor Create;
    property Calls: string read FCalls;
  end;

constructor TShopStub.Create;
begin
  inherited Create(TypeInfo(IShop), Answer);
end;

procedure TShopStub.Answer(AMethod: TRttiMethod; const AArguments: TValueArray; out AResult: TValue);
begin
  FCalls := FCalls + AMethod.Name + ' ';
  if AMethod.Name = 'Price' then
    AResult := TValue.From<Currency>(Length(AArguments[1].AsString) * AArguments[2].AsInteger * AArguments[3].AsExtended)
  else if AMethod.Name = 'Rename' then
  begin
    AArguments[1] := AArguments[1].AsString + '!';
    AArguments[2] := 77;
  end
  else if AMethod.Name = 'Corner' then
    AResult := TValue.From<TPointF>(TPointF.Create(AArguments[1].AsType<TRect>.Right, AArguments[2].AsExtended))
  else if AMethod.Name = 'Names' then
    AResult := TValue.From<TArray<string>>(['x', 'y', 'z'])
  else
    raise EShop.Create('closed already');
end;

procedure TRttiMemberTests.VirtualInterface;
begin
  var Stub := TShopStub.Create;
  var Keep: IInterface := Stub;
  var Shop: IShop;
  AssertEquals('QueryInterface', 0, Stub.QueryInterface(IShop, Shop));
  AssertEquals('currency', 31.5, Double(Shop.Price('abc', 7, 1.5)), 0);
  var Name := 'name';
  var Size := 0;
  Shop.Rename(Name, Size);
  AssertEquals('var', 'name!', Name);
  AssertEquals('out', 77, Size);
  var Corner := Shop.Corner(TRect.Create(1, 2, 3, 4), 0.5);
  AssertEquals('record X', 3.0, Corner.X, 0);
  AssertEquals('record Y', 0.5, Corner.Y, 0);
  AssertEquals('array', 'x,y,z', string.Join(',', Shop.Names));
  AssertEquals('Price Rename Corner Names ', Stub.Calls);
  Shop := nil;
end;

{$IFNDEF MSWINDOWS}
procedure TRttiMemberTests.VirtualInterface_Exception;
begin
  var Stub := TShopStub.Create;
  var Keep: IInterface := Stub;
  var Shop: IShop;
  Stub.QueryInterface(IShop, Shop);
  try
    Shop.Close;
    Fail('no exception');
  except
    on E: EShop do
      AssertEquals('closed already', E.Message);
  end;
  Shop := nil;
end;
{$ENDIF}

procedure TRttiMemberTests.AfterWhole(AInstance: TObject; AMethod: TRttiMethod; const AArguments: TValueArray; var AResult: TValue);
begin
  if AMethod.Name <> 'Whole' then
    Exit;
  FSeen := AResult.AsString;
  AResult := 'seen';
end;

procedure TRttiMemberTests.MethodInterceptor;
begin
  var Interceptor := autofree TVirtualMethodInterceptor.Create(TBigShop);
  Interceptor.OnAfter := AfterWhole;
  var Shop := autofree TBigShop.Create('shop', 1);
  Interceptor.Proxify(Shop);
  AssertEquals('changed', 'seen', Shop.Whole);
  AssertEquals('original', 'big shop shop1', FSeen);
  Interceptor.Unproxify(Shop);
  AssertEquals('after', 'big shop shop1', Shop.Whole);
end;
{$ENDREGION}

initialization
  RegisterTest(TRttiCallTests);
  RegisterTest(TRttiMemberTests);

end.
