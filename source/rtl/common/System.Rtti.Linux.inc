{
    The platform's addition to the run time library (not an FPC unit).

    Function call manager for x86_64-linux: Invoke, method implementations (System.Rtti
    includes it where the Windows call manager is).

    A routine takes its arguments as the compiler passes them (compiler/x86_64/cpupara.pas):
    the System V ABI, with Pascal's own rules on top of it for what goes by address. A record
    is taken apart into eight-byte pieces after its RTTI, which lists every field whatever its
    visibility. Not seen in the RTTI, and so not supported: the bits of a bitpacked record and
    an alignment above the fields' own (record ... end align 16) of an argument on the stack.
 **********************************************************************}

resourcestring
  SErrFailedToConvertArg = 'Failed to convert argument %d of type %s';
  SErrCallNotSupported = 'A call with %s';

{$define SYSTEM_HAS_INVOKE}

const
  SysVIntRegs = 6;
  SysVSseRegs = 8;

type
  { What an eight-byte piece of a value is. scMemory is of the whole value: it has no pieces. }
  TSysVClass = (scNone, scInteger, scSse, scX87, scX87Up, scMemory);
  TSysVClasses = array[0..1] of TSysVClass;

  { InvokeSysV has the offsets of the fields as numbers }
  TSysVCall = record
    IntRegs: array[0..SysVIntRegs - 1] of QWord;    { 0 }
    SseRegs: array[0..SysVSseRegs - 1] of QWord;    { 48 }
    Stack: Pointer;                                 { 112 }
    StackCount: QWord;                              { 120: eight-byte words, an even number }
    Code: CodePointer;                              { 128 }
    FloatInX87: QWord;                              { 136 }
    IntResult: array[0..1] of QWord;                { 144 }
    SseResult: array[0..1] of QWord;                { 160 }
    X87Result: array[0..1] of QWord;                { 176 }
  end;
  PSysVCall = ^TSysVCall;

  { where an argument is }
  TSysVPlace = record
    ByAddress: Boolean;   { the piece is the value's address }
    OnStack: Boolean;
    Count: Integer;       { registers }
    Classes: TSysVClasses;
    Regs: array[0..1] of Integer;
    Offset, Size: SizeInt; { on the stack }
  end;

  { gives out the registers and the stack, argument by argument }
  TSysVPlaces = record
    IntUsed, SseUsed: Integer;
    StackSize: SizeInt;
    procedure Take(out aPlace: TSysVPlace; const aClasses: TSysVClasses; aSize, aAlign: SizeInt);
    procedure TakeAddress(out aPlace: TSysVPlace);
    procedure TakeArgument(out aPlace: TSysVPlace; const aInfo: TFunctionCallParameterInfo; aCallConv: TCallConv; aIndex: SizeInt);
  end;

procedure RaiseCallNotSupported(const aWhat: String);
begin
  raise ENotImplemented.CreateResFmt(@SNotOnThisSystem, [Format(SErrCallNotSupported, [aWhat])]);
end;

function SysVTypeSize(aType: PTypeInfo): SizeInt;
var
  td: PTypeData;
begin
  td := GetTypeData(aType);
  case aType^.Kind of
    tkInteger, tkEnumeration, tkBool:
      case td^.OrdType of
        otSByte, otUByte: Result := 1;
        otSWord, otUWord: Result := 2;
        otSLong, otULong: Result := 4;
      else
        Result := 8;
      end;
    tkChar:
      Result := 1;
    tkWChar:
      Result := 2;
    tkSet:
      Result := td^.SetSize;
    tkFloat:
      case td^.FloatType of
        ftSingle: Result := 4;
        ftExtended: Result := SizeOf(Extended);
      else
        Result := 8;
      end;
    tkMethod:
      Result := SizeOf(TMethod);
    tkRecord, tkObject:
      Result := td^.RecSize;
    tkArray:
      Result := td^.ArrayData.Size;
    tkVariant:
      Result := SizeOf(Variant);
    tkSString:
      Result := td^.MaxLength + 1;
  else
    Result := SizeOf(Pointer);
  end;
end;

{ the alignment a value has on its own, as far as its RTTI tells }
function SysVTypeAlign(aType: PTypeInfo): SizeInt;
var
  td: PTypeData;
  field: PManagedField;
  i: SizeInt;
begin
  td := GetTypeData(aType);
  Result := 8;
  case aType^.Kind of
    tkFloat:
      if td^.FloatType = ftExtended then
        Result := 16;
    tkArray:
      Result := SysVTypeAlign(td^.ArrayData.ElType);
    tkRecord: begin
      field := PManagedField(PByte(@td^.TotalFieldCount) + SizeOf(td^.TotalFieldCount));
      for i := 1 to td^.TotalFieldCount do begin
        { packed: the field may stand anywhere, the record with it }
        if (SysVTypeAlign(field^.TypeRef) > Result) and (td^.RecSize mod 16 = 0) and (field^.FldOffset mod 16 = 0) then
          Result := 16;
        Inc(field);
      end;
    end;
  end;
end;

function MergeSysVClass(aOne, aOther: TSysVClass): TSysVClass;
begin
  if (aOne = aOther) or (aOther = scNone) then
    Result := aOne
  else if aOne = scNone then
    Result := aOther
  else if (aOne = scMemory) or (aOther = scMemory) then
    Result := scMemory
  else if (aOne = scInteger) or (aOther = scInteger) then
    Result := scInteger
  else
    Result := scMemory; { a float of 80 bits with something else in its place }
end;

{ adds the pieces of a value that starts at aOffset to those of the one it is a part of; False: that goes by memory }
function AddSysVClasses(aType: PTypeInfo; aOffset: SizeInt; var aClasses: TSysVClasses): Boolean;

  function Add(aClass: TSysVClass; aSize: SizeInt): Boolean;
  begin
    { a value that is not at a place of its own size makes the whole go by memory }
    Result := (aOffset mod aSize = 0) and (aOffset + aSize <= 16);
    if Result then
      aClasses[aOffset div 8] := MergeSysVClass(aClasses[aOffset div 8], aClass);
  end;

var
  td: PTypeData;
  field: PManagedField;
  i, size: SizeInt;
begin
  td := GetTypeData(aType);
  Result := False;
  case aType^.Kind of
    tkSString, tkObject, tkVariant:
      ;
    tkSet:
      if td^.SetSize in [1, 2, 4] then
        Result := Add(scInteger, td^.SetSize);
    tkFloat:
      case td^.FloatType of
        ftSingle: Result := Add(scSse, 4);
        ftDouble: Result := Add(scSse, 8);
        ftExtended:
          if aOffset = 0 then begin
            aClasses[0] := MergeSysVClass(aClasses[0], scX87);
            aClasses[1] := MergeSysVClass(aClasses[1], scX87Up);
            Result := True;
          end;
      else
        Result := Add(scInteger, 8);
      end;
    tkMethod:
      if aOffset = 0 then begin
        aClasses[0] := MergeSysVClass(aClasses[0], scInteger);
        aClasses[1] := MergeSysVClass(aClasses[1], scInteger);
        Result := True;
      end;
    tkRecord: begin
      if td^.RecSize + aOffset > 16 then
        Exit;
      field := PManagedField(PByte(@td^.TotalFieldCount) + SizeOf(td^.TotalFieldCount));
      for i := 1 to td^.TotalFieldCount do begin
        if (field^.FldOffset >= td^.RecSize) and (SysVTypeSize(field^.TypeRef) > 0) then
          RaiseCallNotSupported('the bitpacked record ' + aType^.Name);
        if not AddSysVClasses(field^.TypeRef, aOffset + field^.FldOffset, aClasses) then
          Exit;
        Inc(field);
      end;
      Result := True;
    end;
    tkArray: begin
      if td^.ArrayData.Size + aOffset > 16 then
        Exit;
      if td^.ArrayData.ElCount > 0 then begin
        size := td^.ArrayData.Size div td^.ArrayData.ElCount;
        for i := 0 to td^.ArrayData.ElCount - 1 do
          if not AddSysVClasses(td^.ArrayData.ElType, aOffset + i * size, aClasses) then
            Exit;
      end;
      Result := True;
    end;
  else
    Result := Add(scInteger, SysVTypeSize(aType));
  end;
end;

{ the pieces of a value; scMemory in the first: it goes by memory }
procedure GetSysVClasses(aType: PTypeInfo; out aClasses: TSysVClasses);
begin
  aClasses[0] := scNone;
  aClasses[1] := scNone;
  if not AddSysVClasses(aType, 0, aClasses) or (aClasses[0] = scMemory) or (aClasses[1] = scMemory)
     or ((aClasses[0] = scX87) <> (aClasses[1] = scX87Up)) then begin
    aClasses[0] := scMemory;
    aClasses[1] := scNone;
  end;
end;

{ whether values of the record are copied by its operator Assign (the compiler's is_delphi_assign_record) }
function HasAssignOperator(aType: PTypeInfo): Boolean;
type
  TOperators = array[0..3] of CodePointer; { Initialize, Finalize, AddRef, Copy }
var
  td: PTypeData;
  ops: ^TOperators;
  field: PManagedField;
  i: SizeInt;
begin
  Result := False;
  td := GetTypeData(aType);
  if aType^.Kind = tkArray then
    Result := HasAssignOperator(td^.ArrayData.ElType)
  else if (aType^.Kind = tkRecord) and Assigned(td^.RecInitInfo) then begin
    ops := td^.RecInitData^.ManagementOp;
    if Assigned(ops) and Assigned(ops^[3]) and not Assigned(ops^[2]) then
      Exit(True);
    field := PManagedField(PByte(@td^.TotalFieldCount) + SizeOf(td^.TotalFieldCount));
    for i := 1 to td^.TotalFieldCount do begin
      if HasAssignOperator(field^.TypeRef) then
        Exit(True);
      Inc(field);
    end;
  end;
end;

function SysVResultInParam(aType: PTypeInfo): Boolean;
var
  classes: TSysVClasses;
begin
  Result := False;
  if Assigned(aType) then
    case aType^.Kind of
      tkSString, tkObject, tkVariant, tkAString, tkUString, tkWString, tkInterface, tkDynArray:
        Result := True;
      tkSet:
        Result := not (GetTypeData(aType)^.SetSize in [1, 2, 4]);
      tkRecord, tkArray: begin
        Result := IsManaged(aType);
        if not Result then begin
          GetSysVClasses(aType, classes);
          Result := classes[0] = scMemory;
        end;
      end;
    end;
end;

procedure TSysVPlaces.Take(out aPlace: TSysVPlace; const aClasses: TSysVClasses; aSize, aAlign: SizeInt);
var
  i, ints, sses: Integer;
begin
  aPlace := Default(TSysVPlace);
  aPlace.Classes := aClasses;
  aPlace.Size := aSize;
  if aSize = 0 then
    Exit;
  ints := 0;
  sses := 0;
  for i := 0 to High(aClasses) do
    case aClasses[i] of
      scInteger: Inc(ints);
      scSse: Inc(sses);
      scNone: ;
    else
      aPlace.OnStack := True;
    end;
  { a value is not split between registers and the stack }
  if aPlace.OnStack or (ints + sses = 0) or (IntUsed + ints > SysVIntRegs) or (SseUsed + sses > SysVSseRegs) then begin
    aPlace.OnStack := True;
    aPlace.Offset := Align(StackSize, aAlign);
    StackSize := Align(aPlace.Offset + aSize, 8);
    Exit;
  end;
  for i := 0 to High(aClasses) do
    case aClasses[i] of
      scInteger: begin
        aPlace.Regs[i] := IntUsed;
        Inc(IntUsed);
        aPlace.Count := i + 1;
      end;
      scSse: begin
        aPlace.Regs[i] := SseUsed;
        Inc(SseUsed);
        aPlace.Count := i + 1;
      end;
    end;
end;

procedure TSysVPlaces.TakeAddress(out aPlace: TSysVPlace);
const
  Address: TSysVClasses = (scInteger, scNone);
begin
  Take(aPlace, Address, SizeOf(Pointer), 8);
  aPlace.ByAddress := True;
end;

{ compiler: tcpuparamanager.push_addr_param and create_paraloc_info_intern }
procedure TSysVPlaces.TakeArgument(out aPlace: TSysVPlace; const aInfo: TFunctionCallParameterInfo; aCallConv: TCallConv; aIndex: SizeInt);
var
  classes: TSysVClasses;
  byaddress: Boolean;
begin
  byaddress := aInfo.ParamFlags * [pfArray, pfVar, pfOut, pfConstRef, pfResult] <> [];
  if not byaddress then begin
    if not Assigned(aInfo.ParamType) then begin
      if not (pfConst in aInfo.ParamFlags) then
        raise EInvocationError.CreateFmt(SErrFailedToConvertArg, [aIndex, '']);
      byaddress := True;
    end else
      case aInfo.ParamType^.Kind of
        tkArray, tkSString, tkObject, tkVariant:
          byaddress := True;
        tkSet:
          byaddress := not (GetTypeData(aInfo.ParamType)^.SetSize in [1, 2, 4]);
        tkRecord: begin
          GetSysVClasses(aInfo.ParamType, classes);
          byaddress := HasAssignOperator(aInfo.ParamType);
          if byaddress then begin
            { the routine takes over a copy that is made with a word behind it }
            if not (pfConst in aInfo.ParamFlags) then
              RaiseCallNotSupported('a record with an operator Assign by value (' + aInfo.ParamType^.Name + ')');
          end else if ((pfConst in aInfo.ParamFlags) and (aCallConv <> ccCdecl)) or (GetTypeData(aInfo.ParamType)^.RecSize = 16) then
            byaddress := classes[0] = scMemory;
        end;
      end;
  end;
  if byaddress then
    TakeAddress(aPlace)
  else begin
    GetSysVClasses(aInfo.ParamType, classes);
    Take(aPlace, classes, SysVTypeSize(aInfo.ParamType), SysVTypeAlign(aInfo.ParamType));
  end;
end;

{ a value as the eight-byte pieces of registers: an ordinal extended to 64 bits }
procedure LoadSysVPieces(aType: PTypeInfo; aValue: Pointer; aSize: SizeInt; out aPieces: array of QWord);
begin
  aPieces[0] := 0;
  aPieces[1] := 0;
  if aType^.Kind in [tkInteger, tkEnumeration] then
    case GetTypeData(aType)^.OrdType of
      otSByte: begin aPieces[0] := QWord(Int64(PShortInt(aValue)^)); Exit; end;
      otSWord: begin aPieces[0] := QWord(Int64(PSmallInt(aValue)^)); Exit; end;
      otSLong: begin aPieces[0] := QWord(Int64(PLongInt(aValue)^)); Exit; end;
    end;
  Move(aValue^, aPieces[0], aSize);
end;

{ The frame is the compiler's: with it goes the unwind information an exception needs to pass through. }
procedure InvokeSysV(aCall: PSysVCall); assembler;
var
  call, sp: Pointer;
asm
  movq %rdi, call
  movq %rsp, sp
  andq $-16, %rsp

  { the arguments on the stack }
  movq 120(%rdi), %rcx
  leaq (,%rcx,8), %rax
  subq %rax, %rsp
  movq 112(%rdi), %rsi
  movq %rdi, %r11
  movq %rsp, %rdi
  cld
  rep movsq

  movsd 48(%r11), %xmm0
  movsd 56(%r11), %xmm1
  movsd 64(%r11), %xmm2
  movsd 72(%r11), %xmm3
  movsd 80(%r11), %xmm4
  movsd 88(%r11), %xmm5
  movsd 96(%r11), %xmm6
  movsd 104(%r11), %xmm7
  movq (%r11), %rdi
  movq 8(%r11), %rsi
  movq 16(%r11), %rdx
  movq 24(%r11), %rcx
  movq 32(%r11), %r8
  movq 40(%r11), %r9
  { the number of SSE registers in use, for a C function with a variable number of arguments }
  movl $8, %eax
  call *128(%r11)

  movq call, %r11
  movq %rax, 144(%r11)
  movq %rdx, 152(%r11)
  movsd %xmm0, 160(%r11)
  movsd %xmm1, 168(%r11)
  cmpq $0, 136(%r11)
  je .LNoFloat
  fstpt 176(%r11)
.LNoFloat:
  movq sp, %rsp
end;

{ the registers of a result, as InvokeSysV leaves them }
procedure StoreSysVResult(aType: PTypeInfo; aResult: Pointer; const aCall: TSysVCall);
var
  classes: TSysVClasses;
  pieces: array[0..1] of QWord;
  i, ints, sses: Integer;
begin
  if (aType^.Kind = tkFloat) and (GetTypeData(aType)^.FloatType in [ftCurr, ftComp]) then begin
    { its 64 bits as a number }
    PInt64(aResult)^ := Trunc(PExtended(@aCall.X87Result)^);
    Exit;
  end;
  GetSysVClasses(aType, classes);
  if classes[0] = scX87 then begin
    Move(aCall.X87Result, aResult^, 10);
    Exit;
  end;
  ints := 0;
  sses := 0;
  pieces[0] := 0;
  pieces[1] := 0;
  for i := 0 to High(classes) do
    case classes[i] of
      scInteger: begin
        pieces[i] := aCall.IntResult[ints];
        Inc(ints);
      end;
      scSse: begin
        pieces[i] := aCall.SseResult[sses];
        Inc(sses);
      end;
    end;
  Move(pieces, aResult^, SysVTypeSize(aType));
end;

function IsX87Result(aType: PTypeInfo): Boolean;
var
  classes: TSysVClasses;
begin
  Result := False;
  if not Assigned(aType) then
    Exit;
  if aType^.Kind = tkFloat then
    Result := GetTypeData(aType)^.FloatType in [ftCurr, ftComp, ftExtended]
  else if aType^.Kind in [tkRecord, tkArray] then begin
    GetSysVClasses(aType, classes);
    Result := classes[0] = scX87;
  end;
end;

procedure SystemInvoke(aCodeAddress: CodePointer; const aArgs: TFunctionCallParameterArray; aCallConv: TCallConv;
            aResultType: PTypeInfo; aResultValue: Pointer; aFlags: TFunctionCallFlags);
var
  call: TSysVCall;
  stackarea: array of QWord;
  places: TSysVPlaces;
  place: TSysVPlace;
  pieces: array[0..1] of QWord;
  retinparam: Boolean;
  resindex, i, j, last: SizeInt;

  procedure PutOnStack(aOffset: SizeInt; aValue: Pointer; aSize: SizeInt);
  begin
    if (aOffset + aSize + 7) div 8 > Length(stackarea) then
      SetLength(stackarea, (aOffset + aSize + 7) div 8);
    Move(aValue^, (PByte(@stackarea[0]) + aOffset)^, aSize);
  end;

  procedure PutAddress(aAddress: Pointer);
  begin
    if place.OnStack then
      PutOnStack(place.Offset, @aAddress, SizeOf(aAddress))
    else
      call.IntRegs[place.Regs[0]] := PtrUInt(aAddress);
  end;

  procedure PutResult;
  begin
    places.TakeAddress(place);
    PutAddress(aResultValue);
  end;

begin
  if Assigned(aResultType) and not Assigned(aResultValue) then
    raise EInvocationError.Create(SErrInvokeResultTypeNoValue);
  retinparam := SysVResultInParam(aResultType);
  if not retinparam then
    resindex := -1
  else if (fcfStatic in aFlags) or (Length(aArgs) = 0) then
    resindex := 0
  else
    resindex := 1;

  call := Default(TSysVCall);
  places := Default(TSysVPlaces);
  stackarea := nil;
  last := High(aArgs);
  for i := 0 to last do begin
    if i = resindex then
      PutResult;
    places.TakeArgument(place, aArgs[i].Info, aCallConv, i);
    if place.ByAddress then
      PutAddress(aArgs[i].ValueRef)
    else if place.OnStack then begin
      if aArgs[i].Info.ParamType^.Kind in [tkRecord, tkFloat, tkMethod] then
        PutOnStack(place.Offset, aArgs[i].ValueRef, place.Size)
      else begin
        LoadSysVPieces(aArgs[i].Info.ParamType, aArgs[i].ValueRef, place.Size, pieces);
        PutOnStack(place.Offset, @pieces, 8);
      end;
      { The write method of a property: whether it takes the record as const - the address in a register - or by
        value - a copy on the stack - is not known. Both are there, and nothing comes after it. }
      if (i = last) and (aArgs[i].Info.ParamType^.Kind = tkRecord) and (aArgs[i].Info.ParamFlags = [])
         and (places.IntUsed < SysVIntRegs) then
        call.IntRegs[places.IntUsed] := PtrUInt(aArgs[i].ValueRef);
    end else if place.Count > 0 then begin
      LoadSysVPieces(aArgs[i].Info.ParamType, aArgs[i].ValueRef, place.Size, pieces);
      for j := 0 to place.Count - 1 do
        case place.Classes[j] of
          scInteger: call.IntRegs[place.Regs[j]] := pieces[j];
          scSse: call.SseRegs[place.Regs[j]] := pieces[j];
        end;
    end;
  end;
  if resindex = last + 1 then
    PutResult;

  if Length(stackarea) > 0 then begin
    SetLength(stackarea, (Length(stackarea) + 1) and not SizeInt(1));
    call.Stack := @stackarea[0];
    call.StackCount := Length(stackarea);
  end;
  call.Code := aCodeAddress;
  call.FloatInX87 := Ord(not retinparam and IsX87Result(aResultType));
  InvokeSysV(@call);

  if Assigned(aResultType) and not retinparam then
    StoreSysVResult(aResultType, aResultValue, call);
end;

{ --- method implementations --- }

type
  { SysVCallbackEntry has the offsets of the fields as numbers }
  TSysVFrame = record
    IntRegs: array[0..SysVIntRegs - 1] of QWord;    { 0 }
    SseRegs: array[0..SysVSseRegs - 1] of QWord;    { 48 }
    IntResult: array[0..1] of QWord;                { 112 }
    SseResult: array[0..1] of QWord;                { 128 }
    X87Result: array[0..1] of QWord;                { 144 }
    FloatInX87: QWord;                              { 160 }
  end;
  PSysVFrame = ^TSysVFrame;

  { The code made at run time only loads a register and jumps to SysVCallbackEntry: it is in no call chain, so an
    exception finds unwind information all the way. }
  TSysVThunk = packed record
    LoadContext: Word;         { movabs r10 }
    Context: Pointer;
    LoadCode: Word;            { movabs r11 }
    Code: CodePointer;
    Jump: array[0..2] of Byte; { jmp r11 }
  end;
  PSysVThunk = ^TSysVThunk;

  TSystemFunctionCallback = class(TFunctionCallCallback)
  private type
    TContext = record
      Handler: CodePointer;    { SysVCallbackEntry calls it }
      Callback: TSystemFunctionCallback;
    end;
  private
    fThunk: PSysVThunk;
    fSelf: TContext;
    fContext: Pointer;
    fArgs: specialize TArray<TFunctionCallParameterInfo>;
    fPlaces: array of TSysVPlace;
    fResultPlace: TSysVPlace;
    fResultType: PTypeInfo;
    fResultInParam: Boolean;
    procedure Handle(aFrame: PSysVFrame; aStack: PByte);
  protected
    function GetCodeAddress: CodePointer; override;
    procedure CallHandler(constref aArgs: specialize TArray<Pointer>; aResult: Pointer; aContext: Pointer); virtual; abstract;
  public
    constructor Create(aContext: Pointer; aCallConv: TCallConv; constref aArgs: array of TFunctionCallParameterInfo; aResultType: PTypeInfo; aFlags: TFunctionCallFlags);
    destructor Destroy; override;
  end;

  TSystemFunctionCallbackMethod = class(TSystemFunctionCallback)
  private
    fHandler: TFunctionCallMethod;
  protected
    procedure CallHandler(constref aArgs: specialize TArray<Pointer>; aResult: Pointer; aContext: Pointer); override;
  public
    constructor Create(aHandler: TFunctionCallMethod; aContext: Pointer; aCallConv: TCallConv; constref aArgs: array of TFunctionCallParameterInfo; aResultType: PTypeInfo; aFlags: TFunctionCallFlags);
  end;

  TSystemFunctionCallbackProc = class(TSystemFunctionCallback)
  private
    fHandler: TFunctionCallProc;
  protected
    procedure CallHandler(constref aArgs: specialize TArray<Pointer>; aResult: Pointer; aContext: Pointer); override;
  public
    constructor Create(aHandler: TFunctionCallProc; aContext: Pointer; aCallConv: TCallConv; constref aArgs: array of TFunctionCallParameterInfo; aResultType: PTypeInfo; aFlags: TFunctionCallFlags);
  end;

{ r10: a TSystemFunctionCallback.TContext }
procedure SysVCallbackEntry; assembler;
var
  frame: TSysVFrame;
asm
  leaq frame, %rax
  movq %rdi, (%rax)
  movq %rsi, 8(%rax)
  movq %rdx, 16(%rax)
  movq %rcx, 24(%rax)
  movq %r8, 32(%rax)
  movq %r9, 40(%rax)
  movsd %xmm0, 48(%rax)
  movsd %xmm1, 56(%rax)
  movsd %xmm2, 64(%rax)
  movsd %xmm3, 72(%rax)
  movsd %xmm4, 80(%rax)
  movsd %xmm5, 88(%rax)
  movsd %xmm6, 96(%rax)
  movsd %xmm7, 104(%rax)
  movq 8(%r10), %rdi
  movq %rax, %rsi
  leaq 16(%rbp), %rdx
  movq %rsp, %rcx
  andq $-16, %rsp
  subq $16, %rsp
  movq %rcx, (%rsp)
  call *(%r10)
  movq (%rsp), %rsp

  leaq frame, %rcx
  cmpq $0, 160(%rcx)
  je .LNoFloat
  fldt 144(%rcx)
.LNoFloat:
  movq 112(%rcx), %rax
  movq 120(%rcx), %rdx
  movsd 128(%rcx), %xmm0
  movsd 136(%rcx), %xmm1
end;

procedure HandleSysVCallback(aCallback: TSystemFunctionCallback; aFrame: PSysVFrame; aStack: PByte);
begin
  aCallback.Handle(aFrame, aStack);
end;

procedure TSystemFunctionCallback.Handle(aFrame: PSysVFrame; aStack: PByte);
type
  TPieces = array[0..1] of QWord;

  function Reg(const aPlace: TSysVPlace; aIndex: Integer): PQWord;
  begin
    if aPlace.Classes[aIndex] = scSse then
      Result := @aFrame^.SseRegs[aPlace.Regs[aIndex]]
    else
      Result := @aFrame^.IntRegs[aPlace.Regs[aIndex]];
  end;

  function AddressAt(const aPlace: TSysVPlace): Pointer;
  begin
    if aPlace.OnStack then
      Result := PPointer(aStack + aPlace.Offset)^
    else
      Result := PPointer(Reg(aPlace, 0))^;
  end;

var
  args: specialize TArray<Pointer>;
  pieces: array of TPieces;
  value: TPieces;
  classes: TSysVClasses;
  i, count, ints, sses: SizeInt;
  resptr: Pointer;
begin
  aFrame^.FloatInX87 := 0;
  args := nil;
  SetLength(args, Length(fPlaces));
  pieces := nil;
  SetLength(pieces, Length(fPlaces));
  resptr := @value;
  count := 0;
  for i := 0 to High(fPlaces) do begin
    if pfResult in fArgs[i].ParamFlags then begin
      resptr := AddressAt(fPlaces[i]);
      Continue;
    end;
    if fPlaces[i].ByAddress then
      args[count] := AddressAt(fPlaces[i])
    else if fPlaces[i].OnStack then
      args[count] := aStack + fPlaces[i].Offset
    else if fPlaces[i].Count = 2 then begin
      pieces[i][0] := Reg(fPlaces[i], 0)^;
      pieces[i][1] := Reg(fPlaces[i], 1)^;
      args[count] := @pieces[i];
    end else if fPlaces[i].Count = 1 then
      args[count] := Reg(fPlaces[i], 0)
    else
      args[count] := @pieces[i]; { an empty record }
    Inc(count);
  end;
  SetLength(args, count);
  if fResultInParam then
    resptr := AddressAt(fResultPlace);
  value[0] := 0;
  value[1] := 0;

  CallHandler(args, resptr, fContext);

  if not Assigned(fResultType) or fResultInParam then
    Exit;
  if IsX87Result(fResultType) then begin
    aFrame^.FloatInX87 := 1;
    if (fResultType^.Kind = tkFloat) and (GetTypeData(fResultType)^.FloatType <> ftExtended) then
      PExtended(@aFrame^.X87Result)^ := PInt64(@value)^
    else
      Move(value, aFrame^.X87Result, 10);
    Exit;
  end;
  GetSysVClasses(fResultType, classes);
  ints := 0;
  sses := 0;
  for i := 0 to High(classes) do
    case classes[i] of
      scInteger: begin
        aFrame^.IntResult[ints] := value[i];
        Inc(ints);
      end;
      scSse: begin
        aFrame^.SseResult[sses] := value[i];
        Inc(sses);
      end;
    end;
end;

function TSystemFunctionCallback.GetCodeAddress: CodePointer;
begin
  Result := fThunk;
end;

constructor TSystemFunctionCallback.Create(aContext: Pointer; aCallConv: TCallConv; constref aArgs: array of TFunctionCallParameterInfo; aResultType: PTypeInfo; aFlags: TFunctionCallFlags);
var
  i, resindex: SizeInt;
  places: TSysVPlaces;
begin
  fContext := aContext;
  fResultType := aResultType;
  fResultInParam := SysVResultInParam(aResultType);
  if not fResultInParam then
    resindex := -1
  else if (fcfStatic in aFlags) or (Length(aArgs) = 0) then
    resindex := 0
  else
    resindex := 1;
  places := Default(TSysVPlaces);
  SetLength(fArgs, Length(aArgs));
  SetLength(fPlaces, Length(aArgs));
  for i := 0 to High(aArgs) do begin
    if i = resindex then
      places.TakeAddress(fResultPlace);
    fArgs[i] := aArgs[i];
    places.TakeArgument(fPlaces[i], aArgs[i], aCallConv, i);
  end;
  if resindex = Length(aArgs) then
    places.TakeAddress(fResultPlace);

  fSelf.Handler := @HandleSysVCallback;
  fSelf.Callback := Self;
  fThunk := AllocateMemory(SizeOf(TSysVThunk));
  fThunk^.LoadContext := $BA49;
  fThunk^.Context := @fSelf;
  fThunk^.LoadCode := $BB49;
  fThunk^.Code := @SysVCallbackEntry;
  fThunk^.Jump[0] := $41;
  fThunk^.Jump[1] := $FF;
  fThunk^.Jump[2] := $E3;
  ProtectMemory(fThunk, SizeOf(TSysVThunk), True);
end;

destructor TSystemFunctionCallback.Destroy;
begin
  if Assigned(fThunk) then
    FreeMemory(fThunk, SizeOf(TSysVThunk));
  inherited Destroy;
end;

constructor TSystemFunctionCallbackProc.Create(aHandler: TFunctionCallProc; aContext: Pointer; aCallConv: TCallConv; constref aArgs: array of TFunctionCallParameterInfo; aResultType: PTypeInfo; aFlags: TFunctionCallFlags);
begin
  inherited Create(aContext, aCallConv, aArgs, aResultType, aFlags);
  fHandler := aHandler;
end;

procedure TSystemFunctionCallbackProc.CallHandler(constref aArgs: specialize TArray<Pointer>; aResult: Pointer; aContext: Pointer);
begin
  fHandler(aArgs, aResult, aContext);
end;

constructor TSystemFunctionCallbackMethod.Create(aHandler: TFunctionCallMethod; aContext: Pointer; aCallConv: TCallConv; constref aArgs: array of TFunctionCallParameterInfo; aResultType: PTypeInfo; aFlags: TFunctionCallFlags);
begin
  inherited Create(aContext, aCallConv, aArgs, aResultType, aFlags);
  fHandler := aHandler;
end;

procedure TSystemFunctionCallbackMethod.CallHandler(constref aArgs: specialize TArray<Pointer>; aResult: Pointer; aContext: Pointer);
begin
  fHandler(aArgs, aResult, aContext);
end;

function SystemCreateCallbackProc(aHandler: TFunctionCallProc; aCallConv: TCallConv; aArgs: array of TFunctionCallParameterInfo; aResultType: PTypeInfo; aFlags: TFunctionCallFlags; aContext: Pointer): TFunctionCallCallback;
begin
  Result := TSystemFunctionCallbackProc.Create(aHandler, aContext, aCallConv, aArgs, aResultType, aFlags);
end;

function SystemCreateCallbackMethod(aHandler: TFunctionCallMethod; aCallConv: TCallConv; aArgs: array of TFunctionCallParameterInfo; aResultType: PTypeInfo; aFlags: TFunctionCallFlags; aContext: Pointer): TFunctionCallCallback;
begin
  Result := TSystemFunctionCallbackMethod.Create(aHandler, aContext, aCallConv, aArgs, aResultType, aFlags);
end;

const
  SystemFunctionCallManager: TFunctionCallManager = (
    Invoke: @SystemInvoke;
    CreateCallbackProc: @SystemCreateCallbackProc;
    CreateCallbackMethod: @SystemCreateCallbackMethod;
  );

procedure InitSystemFunctionCallManager;
begin
  SetFunctionCallManager([ccReg, ccCdecl, ccPascal, ccStdCall], SystemFunctionCallManager);
end;
