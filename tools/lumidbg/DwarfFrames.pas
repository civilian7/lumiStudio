unit DwarfFrames;

{ The call stack of a Linux program: a module's .eh_frame (DWARF's call frame information) - for an address in a function,
  the caller's registers from the function's own. }

interface

uses
  SysUtils, Generics.Collections, Generics.Defaults, DwarfLines, ElfFile;

type
  { in DWARF's numbering: 0 rax, 1 rdx, 2 rcx, 3 rbx, 4 rsi, 5 rdi, 6 rbp, 7 rsp, 8..15 r8..r15, 16 the address }
  TFrameRegisters = array[0..16] of UInt64;

  TReadFrameMemory = function(AAddress: UInt64; ABuffer: Pointer; ASize: Integer): Boolean;

  TFrameTable = class
  private type
    TShared = record
      CodeFactor: UInt64;
      DataFactor: Int64;
      ReturnRegister: Integer;
      Encoding: Byte;
      HasAugmentation: Boolean;
      Start, Stop: Integer;
    end;
    TFunction = record
      Low, High: UInt64;
      Shared: Integer;
      Start, Stop: Integer;
    end;
    { how a register of the caller is found: kept as it is, at the frame + Offset, the frame + Offset itself, in another
      register, at or as an expression's value (its bytes from Start to Stop) }
    TRuleKind = (rkSame, rkUndefined, rkOffset, rkValueOffset, rkRegister, rkExpression, rkValueExpression);
    TRule = record
      Kind: TRuleKind;
      Offset: Int64;
      Start, Stop: Integer;
    end;
    TRules = record
      Registers: array[0..16] of TRule;
      FrameRegister: Integer;
      FrameOffset: Int64;
      { an expression in place of the register and the offset }
      FrameStart, FrameStop: Integer;
    end;
  private
    FData: TBytes;
    FAddress: UInt64;
    FShared: TList<TShared>;
    FFunctions: TList<TFunction>;
    FRead: TReadFrameMemory;
    FLow: UInt64;
    function Encoded(var AReader: TReader; AEncoding: Byte): UInt64;
    procedure Parse;
    function Expression(AStart, AStop: Integer; const ARegisters: TFrameRegisters; AFirst: UInt64; AHasFirst: Boolean;
      out AValue: UInt64): Boolean;
    function Run(AStart, AStop: Integer; const AShared: TShared; var ALocation: UInt64; AUntil: UInt64; const AInitial: TRules;
      var ARules: TRules): Boolean;
  public
    { the file's lowest address }
    property LowAddress: UInt64 read FLow write FLow;
    { AFile: read here, not kept }
    constructor Create(AFile: TElfFile; ARead: TReadFrameMemory);
    destructor Destroy; override;
    { AAddress: in the function the registers are of, an address of the file (without the module's bias). ARegisters
      become the caller's, 16 its return address. False: no function of this table, or its frame cannot be read }
    function Unwind(AAddress: UInt64; var ARegisters: TFrameRegisters): Boolean;
  end;

implementation

constructor TFrameTable.Create(AFile: TElfFile; ARead: TReadFrameMemory);
begin
  inherited Create;
  FShared := TList<TShared>.Create;
  FFunctions := TList<TFunction>.Create;
  FRead := ARead;
  FData := AFile.Section('.eh_frame');
  FAddress := AFile.SectionAddress('.eh_frame');
  try
    Parse;
  except
    { a table that cannot be understood: what was read of it }
  end;
  FFunctions.Sort(TComparer<TFunction>.Construct(
    function(const ALeft, ARight: TFunction): Integer
    begin
      Result := if ALeft.Low < ARight.Low then -1 else if ALeft.Low > ARight.Low then 1 else 0;
    end));
end;

destructor TFrameTable.Destroy;
begin
  FFunctions.Free;
  FShared.Free;
  inherited Destroy;
end;

function TFrameTable.Encoded(var AReader: TReader; AEncoding: Byte): UInt64;
begin
  Result := 0;
  if AEncoding = $FF then
    Exit;
  var Place := FAddress + UInt64(AReader.Position);
  case AEncoding and $0F of
    $00, $04, $0C: Result := AReader.U64;
    $01: Result := AReader.ULEB;
    $02: Result := AReader.U16;
    $03: Result := AReader.U32;
    $09: Result := UInt64(AReader.SLEB);
    $0A: Result := UInt64(Int64(SmallInt(AReader.U16)));
    $0B: Result := UInt64(Int64(LongInt(AReader.U32)));
  end;
  if (AEncoding and $70 = $10) and (Result <> 0) then
    Result := Result + Place;
end;

procedure TFrameTable.Parse;
begin
  var Known := autofree TDictionary<Integer, Integer>.Create;
  var Reader: TReader;
  Reader.Data := FData;
  Reader.Position := 0;
  while Reader.Position + 8 <= Length(FData) do
  begin
    var Begins := Reader.Position;
    var Size: UInt64 := Reader.U32;
    if Size = 0 then
      { an end of one object's part; the linker may leave some between }
      Continue;
    if Size = $FFFFFFFF then
      Size := Reader.U64;
    var Body := Reader.Position;
    var Stop := Body + Integer(Size);
    if Stop > Length(FData) then
      Break;
    var Pointer_ := Reader.U32;
    if Pointer_ = 0 then
    begin
      var Shared := Default(TShared);
      Reader.U8;
      var Augmentation := Reader.CString;
      Shared.CodeFactor := Reader.ULEB;
      Shared.DataFactor := Reader.SLEB;
      Shared.ReturnRegister := Integer(Reader.ULEB);
      if Augmentation.StartsWith('z') then
      begin
        Shared.HasAugmentation := True;
        var After := Integer(Reader.ULEB);
        Inc(After, Reader.Position);
        for var I := 2 to Length(Augmentation) do
          case Augmentation[I] of
            'R': Shared.Encoding := Reader.U8;
            'L': Reader.U8;
            'P':
              begin
                var Encoding := Reader.U8;
                Encoded(Reader, Encoding);
              end;
          end;
        Reader.Position := After;
      end;
      Shared.Start := Reader.Position;
      Shared.Stop := Stop;
      Known.AddOrSetValue(Begins, FShared.Add(Shared));
    end
    else
    begin
      var Index: Integer;
      if Known.TryGetValue(Body - Integer(Pointer_), Index) then
      begin
        var Function_ := Default(TFunction);
        Function_.Shared := Index;
        Function_.Low := Encoded(Reader, FShared[Index].Encoding);
        Function_.High := Function_.Low + Encoded(Reader, FShared[Index].Encoding and $0F);
        if FShared[Index].HasAugmentation then
        begin
          var After := Integer(Reader.ULEB);
          Reader.Position := Reader.Position + After;
        end;
        Function_.Start := Reader.Position;
        Function_.Stop := Stop;
        if (Function_.Low <> 0) and (Function_.High > Function_.Low) then
          FFunctions.Add(Function_);
      end;
    end;
    Reader.Position := Stop;
  end;
end;

{ what the tables of compilers and of libc have (the PLT's, a signal's frame): constants, registers, sums, comparisons,
  what is at an address }
function TFrameTable.Expression(AStart, AStop: Integer; const ARegisters: TFrameRegisters; AFirst: UInt64; AHasFirst: Boolean;
  out AValue: UInt64): Boolean;
begin
  Result := False;
  AValue := 0;
  var Stack: array[0..63] of UInt64;
  var Count := 0;
  if AHasFirst then
  begin
    Stack[0] := AFirst;
    Count := 1;
  end;
  var Reader: TReader;
  Reader.Data := FData;
  Reader.Position := AStart;
  while Reader.Position < AStop do
  begin
    if Count > High(Stack) - 1 then
      Exit;
    var Code := Reader.U8;
    var Needs := 0;
    case Code of
      $06, $12, $13, $1F, $20, $23, $94: Needs := 1;
      $16, $1A, $1C, $1E, $21, $22, $24, $25, $26, $27, $29..$2E: Needs := 2;
    end;
    if Count < Needs then
      Exit;
    case Code of
      $03, $0E, $0F: begin Stack[Count] := Reader.U64; Inc(Count); end;
      $06: if not FRead(Stack[Count - 1], @Stack[Count - 1], 8) then Exit;
      $94:
        begin
          var Size := Reader.U8;
          var Value: UInt64 := 0;
          if (Size > 8) or not FRead(Stack[Count - 1], @Value, Size) then
            Exit;
          Stack[Count - 1] := Value;
        end;
      $08: begin Stack[Count] := Reader.U8; Inc(Count); end;
      $09: begin Stack[Count] := UInt64(Int64(ShortInt(Reader.U8))); Inc(Count); end;
      $0A: begin Stack[Count] := Reader.U16; Inc(Count); end;
      $0B: begin Stack[Count] := UInt64(Int64(SmallInt(Reader.U16))); Inc(Count); end;
      $0C: begin Stack[Count] := Reader.U32; Inc(Count); end;
      $0D: begin Stack[Count] := UInt64(Int64(LongInt(Reader.U32))); Inc(Count); end;
      $10: begin Stack[Count] := Reader.ULEB; Inc(Count); end;
      $11: begin Stack[Count] := UInt64(Reader.SLEB); Inc(Count); end;
      $12: begin Stack[Count] := Stack[Count - 1]; Inc(Count); end;
      $13: Dec(Count);
      $16:
        begin
          var Value := Stack[Count - 1];
          Stack[Count - 1] := Stack[Count - 2];
          Stack[Count - 2] := Value;
        end;
      $1F: Stack[Count - 1] := UInt64(-Int64(Stack[Count - 1]));
      $20: Stack[Count - 1] := not Stack[Count - 1];
      $23: Stack[Count - 1] := Stack[Count - 1] + Reader.ULEB;
      $1A, $1C, $1E, $21, $22, $24, $25, $26, $27, $29..$2E:
        begin
          var Right := Stack[Count - 1];
          var Left := Stack[Count - 2];
          Dec(Count);
          case Code of
            $1A: Left := Left and Right;
            $1C: Left := Left - Right;
            $1E: Left := Left * Right;
            $21: Left := Left or Right;
            $22: Left := Left + Right;
            $24: Left := Left shl (Right and 63);
            $25: Left := Left shr (Right and 63);
            $26: Left := UInt64(SarInt64(Int64(Left), Right and 63));
            $27: Left := Left xor Right;
            $29: Left := Ord(Left = Right);
            $2A: Left := Ord(Int64(Left) >= Int64(Right));
            $2B: Left := Ord(Int64(Left) > Int64(Right));
            $2C: Left := Ord(Int64(Left) <= Int64(Right));
            $2D: Left := Ord(Int64(Left) < Int64(Right));
            $2E: Left := Ord(Left <> Right);
          end;
          Stack[Count - 1] := Left;
        end;
      $30..$4F: begin Stack[Count] := Code - $30; Inc(Count); end;
      $70..$80: begin Stack[Count] := ARegisters[Code - $70] + UInt64(Reader.SLEB); Inc(Count); end;
      $96: ;
    else
      Exit;
    end;
  end;
  if Count = 0 then
    Exit;
  AValue := Stack[Count - 1];
  Result := True;
end;

function TFrameTable.Run(AStart, AStop: Integer; const AShared: TShared; var ALocation: UInt64; AUntil: UInt64;
  const AInitial: TRules; var ARules: TRules): Boolean;
begin
  Result := False;
  var Kept: TArray<TRules> := nil;
  var Reader: TReader;
  Reader.Data := FData;
  Reader.Position := AStart;
  while Reader.Position < AStop do
  begin
    var Code := Reader.U8;
    var Low := Code and $3F;
    var Rule := Default(TRule);
    var Register: UInt64 := 99;
    var Advance: UInt64 := 0;
    case Code shr 6 of
      1: Advance := Low;
      2:
        begin
          Register := Low;
          Rule.Kind := rkOffset;
          Rule.Offset := Int64(Reader.ULEB) * AShared.DataFactor;
        end;
      3:
        if Low <= 16 then
          ARules.Registers[Low] := AInitial.Registers[Low];
    else
      case Code of
        $00: ;
        $01: ALocation := Encoded(Reader, AShared.Encoding);
        $02: Advance := Reader.U8;
        $03: Advance := Reader.U16;
        $04: Advance := Reader.U32;
        $05, $11, $14, $15:
          begin
            Register := Reader.ULEB;
            Rule.Kind := if Code in [$05, $11] then rkOffset else rkValueOffset;
            Rule.Offset := (if Code in [$05, $14] then Int64(Reader.ULEB) else Reader.SLEB) * AShared.DataFactor;
          end;
        $06:
          begin
            var Restored := Reader.ULEB;
            if Restored <= 16 then
              ARules.Registers[Restored] := AInitial.Registers[Restored];
          end;
        $07:
          begin
            Register := Reader.ULEB;
            Rule.Kind := rkUndefined;
          end;
        $08: Register := Reader.ULEB;
        $09:
          begin
            Register := Reader.ULEB;
            Rule.Kind := rkRegister;
            Rule.Offset := Int64(Reader.ULEB);
          end;
        $0A: Kept := Kept + [ARules];
        $0B:
          begin
            if Kept = nil then
              Exit;
            ARules := Kept[High(Kept)];
            SetLength(Kept, High(Kept));
          end;
        $0C, $12:
          begin
            ARules.FrameRegister := Integer(Reader.ULEB);
            ARules.FrameOffset := if Code = $0C then Int64(Reader.ULEB) else Reader.SLEB * AShared.DataFactor;
          end;
        $0D: ARules.FrameRegister := Integer(Reader.ULEB);
        $0E: ARules.FrameOffset := Int64(Reader.ULEB);
        $13: ARules.FrameOffset := Reader.SLEB * AShared.DataFactor;
        $0F:
          begin
            var Size := Integer(Reader.ULEB);
            ARules.FrameRegister := -1;
            ARules.FrameStart := Reader.Position;
            Inc(Reader.Position, Size);
            ARules.FrameStop := Reader.Position;
          end;
        $10, $16:
          begin
            Register := Reader.ULEB;
            var Size := Integer(Reader.ULEB);
            Rule.Kind := if Code = $10 then rkExpression else rkValueExpression;
            Rule.Start := Reader.Position;
            Inc(Reader.Position, Size);
            Rule.Stop := Reader.Position;
          end;
        { DW_CFA_GNU_args_size }
        $2E: Reader.ULEB;
      else
        Exit;
      end;
    end;
    if Register <= 16 then
      ARules.Registers[Register] := Rule;
    if Advance > 0 then
    begin
      ALocation := ALocation + Advance * AShared.CodeFactor;
      if ALocation > AUntil then
        Exit(True);
    end;
  end;
  Result := True;
end;

function TFrameTable.Unwind(AAddress: UInt64; var ARegisters: TFrameRegisters): Boolean;
begin
  Result := False;
  { the last function that begins at or before it }
  var Low := 0;
  var High_ := FFunctions.Count - 1;
  var Found := -1;
  while Low <= High_ do
  begin
    var Middle := (Low + High_) div 2;
    if FFunctions[Middle].Low <= AAddress then
    begin
      Found := Middle;
      Low := Middle + 1;
    end
    else
      High_ := Middle - 1;
  end;
  if (Found < 0) or (AAddress >= FFunctions[Found].High) then
    Exit;
  try
    var Function_ := FFunctions[Found];
    var Shared := FShared[Function_.Shared];
    var Initial := Default(TRules);
    var Location := Function_.Low;
    if not Run(Shared.Start, Shared.Stop, Shared, Location, High(UInt64), Initial, Initial) then
      Exit;
    var Rules := Initial;
    Location := Function_.Low;
    if not Run(Function_.Start, Function_.Stop, Shared, Location, AAddress, Initial, Rules) then
      Exit;
    var Frame: UInt64;
    if Rules.FrameRegister < 0 then
    begin
      if not Expression(Rules.FrameStart, Rules.FrameStop, ARegisters, 0, False, Frame) then
        Exit;
    end
    else if Rules.FrameRegister <= 16 then
      Frame := ARegisters[Rules.FrameRegister] + UInt64(Rules.FrameOffset)
    else
      Exit;
    var Caller := ARegisters;
    { the caller's stack is where the frame begins }
    Caller[7] := Frame;
    for var I := 0 to 16 do
    begin
      var Rule := Rules.Registers[I];
      var Value: UInt64 := 0;
      case Rule.Kind of
        rkOffset: if not FRead(Frame + UInt64(Rule.Offset), @Value, 8) then Exit;
        rkValueOffset: Value := Frame + UInt64(Rule.Offset);
        rkRegister: if Rule.Offset in [0..16] then Value := ARegisters[Rule.Offset];
        rkExpression:
          if not Expression(Rule.Start, Rule.Stop, ARegisters, Frame, True, Value) or not FRead(Value, @Value, 8) then
            Exit;
        rkValueExpression: if not Expression(Rule.Start, Rule.Stop, ARegisters, Frame, True, Value) then Exit;
        rkUndefined: Value := 0;
      else
        Continue;
      end;
      Caller[I] := Value;
    end;
    if Shared.ReturnRegister <> 16 then
      Caller[16] := Caller[Shared.ReturnRegister];
    ARegisters := Caller;
    Result := True;
  except
    { damaged data: no caller }
    Result := False;
  end;
end;

end.
