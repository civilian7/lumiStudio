unit DwarfInfo;

{ The debugger's variables: a PE file's DWARF .debug_info (versions 2 to 5) read into its entries - the
  routines with their address ranges, their parameters and locals, the units' globals, the types - and the
  value of a variable in a stopped program as text (Delphi's Local Variables and Evaluate). Names come back in
  the sources' spelling (DWARF from FPC has them in upper case). Addresses are the image's preferred ones;
  LoadOffset is added for the running module. }

interface

uses
  SysUtils, Classes, Math, TypInfo, Generics.Collections, DwarfLines;

type
  TReadMemory = function(AAddress: UInt64; ABuffer: Pointer; ASize: Integer): Boolean;
  TWriteMemory = function(AAddress: UInt64; ABuffer: Pointer; ASize: Integer): Boolean;
  { a variable's place in the stopped thread (Linux: a threadvar's is not the one the debug information has); 0 it has
    none yet }
  TThreadPlace = function(AAddress: UInt64): UInt64;

  { the registers a location reads, in DWARF's numbering: 0 rax, 1 rdx, 2 rcx, 3 rbx, 4 rsi, 5 rdi, 6 rbp,
    7 rsp, 8..15 r8..r15, 16 rip; 17 (not DWARF's 59) the gs base, the thread's block }
  TRegisters = array[0..17] of UInt64;

  TEntry = record
    Tag: Word;
    Parent, FirstChild, LastChild, NextSibling: Integer;
    Name: string;
    LowPc, HighPc: UInt64;
    HasRange: Boolean;
    Location: TBytes;
    { a threadvar's address in the thread that reads it (DW_AT_FPC_threadvar): Location is the first value's place }
    ThreadLocation: TBytes;
    TypeOffset: Cardinal;
    ByteSize: Int64;
    Encoding: Integer;
    ConstValue: Int64;
    MemberOffset: Int64;
    LowerBound, UpperBound: Int64;
    HasUpper: Boolean;
    Stride: Int64;
    Artificial: Boolean;
    { a virtual method's slot: its address at this offset of the object's VMT }
    HasVtable: Boolean;
    VtableOffset: Int64;
  end;

  TVariable = record
    Name, TypeName, Value: string;
    { Members: the member's whole expression (Box.Size.Width, List[2]) and whether it has members of its own }
    Expression: string;
    Expandable: Boolean;
    { one of the routine's parameters the caller passed (not Self, not Result): the call stack's arguments }
    IsArgument: Boolean;
  end;

  { an argument of a call into the program: a value for its register or stack slot, or a string to make there
    (its characters, 1 or 2 bytes each) }
  TCallArgument = record
    Value: UInt64;
    IsText: Boolean;
    Text: string;
    CharSize: Integer;
    { a real: Value its bits, in an XMM register (or its stack slot) }
    IsFloat: Boolean;
    { an argument passed by reference (var, const records) given as a value: these bytes made in the program, their
      address passed }
    IsBytes: Boolean;
    Bytes: TBytes;
    { Linux: a record of 9 to 16 bytes passed by value goes in two registers: its second half }
    IsPair: Boolean;
    Second: UInt64;
    SecondIsFloat: Boolean;
  end;

  { how a routine gives its result: none (a procedure), in RAX, in XMM0, through a hidden pointer (strings: after Self
    in a method, first otherwise), or (Linux) a record of up to 16 bytes in the registers of its halves }
  TResultKind = (rkNone, rkRegister, rkFloat, rkHidden, rkHalves);

  { a call an expression asks for (Box.Area(3), Query.RecordCount, Twice(4)): its routine, its arguments (Self
    first in a method) and its result }
  TCallPlan = record
    { the routine's declaration (its parameters and result) and its code's address }
    Routine: Integer;
    Address: UInt64;
    HasSelf: Boolean;
    Arguments: TArray<TCallArgument>;
    ResultType: Integer;
    ResultKind: TResultKind;
    { the result's size (the hidden result's slot) }
    ResultSize: Integer;
    { rkHalves: which half is in an XMM register }
    HalfIsFloat: array[0..1] of Boolean;
  end;

  TDebugInfo = class
  private
    FEntries: TList<TEntry>;
    FByOffset: TDictionary<Cardinal, Integer>;
    FSpelling: TDictionary<string, string>;
    FSources: TStringList;
    FLoadOffset: Int64;
    FRead: TReadMemory;
    FWrite: TWriteMemory;
    FThreadPlace: TThreadPlace;
    procedure Parse(const AInfo, AAbbrev, AStrings, ALineStrings: TBytes);
    procedure LoadSpelling;
    function Spelled(const AName: string): string;
    function TypeIndex(AEntry: Integer): Integer;
    function Resolved(AType: Integer): Integer;
    function HasMethods(AStructure: Integer): Boolean;
    function EntryWithMethods(AStructure: Integer): Integer;
    function LocationOf(const ALocation: TBytes; const ARegisters: TRegisters; out AAddress: UInt64): Boolean;
    function AddressOf(AEntry: Integer; const ARegisters: TRegisters; out AAddress: UInt64): Boolean;
    function ReadUnsigned(AAddress: UInt64; ASize: Integer; out AValue: UInt64): Boolean;
    function ReadText(AAddress: UInt64; ACharSize: Integer; ALength: Int64): string;
    function FieldsText(AType: Integer; AAddress: UInt64; ADepth: Integer): string;
    function ValueText(AType: Integer; AAddress: UInt64; ADepth: Integer): string;
    function VariablesOf(ARoutine: Integer): TArray<Integer>;
    { an array type's element stride and its bounds (no upper: a dynamic array's) }
    function ArrayShape(AArray: Integer; out AStride, ALower, AUpper: Int64): Boolean;
    function IsDynamicArray(AType: Integer): Boolean;
    function ElementsText(AElement: Integer; AStride: Int64; AAddress: UInt64; ACount: Int64; ADepth: Integer): string;
    function DisplayName(AVariable, ARoutine: Integer): string;
    function Member(AType: Integer; const AName: string; out AMember: Integer): Boolean;
    { a field of a class or a record, an inherited one too: its entry and its offset in the object }
    function FieldAt(AType: Integer; const AName: string; out AMember: Integer; out AOffset: Int64): Boolean;
    { the class or one it inherits from is AName }
    function InheritsFrom_(AClass: Integer; const AName: string): Boolean;
    { a TStringList's strings (the first 100; ACount all of them); False: not a string list }
    function StringListItems(AClass: Integer; AAddress: UInt64; out AItems: TArray<string>; out ACount: Int64): Boolean;
    { the visualizers: an object as it reads best - a string list's count and strings, a list's count, a component's
      name; '' none }
    function ObjectSummary(AClass: Integer; AAddress: UInt64): string;
    { a Variant by its kind: its value (a string quoted), Unassigned, Null }
    function VariantText(AAddress: UInt64): string;
    { a string type (by its name): its characters' size }
    function IsStringType(AType: Integer; out ACharSize: Integer): Boolean;
    { a class by its name (one with members: the declaration); -1 none }
    function ClassNamed(const AName: string): Integer;
    { a method of the class or one it inherits from, by its name: its declaration (-1 none) and its code - a
      virtual one's from the object's VMT (its override), else its own range or the routine Class.Method (the
      RTL's debug information: lines, the routines without their parameters) }
    function MethodOf(AClass: Integer; const AName: string; AObject: UInt64; out AAddress: UInt64): Integer;
    { a published property of the object's own class or of one it inherits from that is read by a routine, from the
      class's RTTI in the program: the getter's code, its result's type, and its index argument. False: none of this
      name, or one read from a field (the debug information has it). AClass is the class that declares it }
    function GetterOf(AObject: UInt64; const AName: string; out AClass: string; out AAddress: UInt64; out AType: Integer;
      out AIndexed: Boolean; out AIndex: Integer): Boolean;
    { the debug information's type for a type's RTTI at this address; -1 it has none }
    function TypeOfRtti(AInfo: UInt64): Integer;
    { a class's member that is a property read from a field: at the offset of a field before it or of an
      inherited one (the field lists show the field only) }
    function IsFieldProperty(AClass, AMember: Integer): Boolean;
    { a plan's result: its type, its size and how the routine gives it }
    procedure PlanResult(AType: Integer; var APlan: TCallPlan);
    { a routine's parameters the caller gives (not Self) }
    function ParametersOf(ARoutine: Integer): TArray<Integer>;
    { a location read through a pointer (DW_OP_deref last): a parameter passed by reference, a result through
      a hidden pointer }
    function ByReference(AEntry: Integer): Boolean;
    { a real type's size (4 or 8); 0 not a real }
    function RealSize(AType: Integer): Integer;
    { Linux' rule for a record passed or returned by value: the 8 bytes at AStart have reals only, so they go in an XMM
      register }
    function HalfOfReals(AType: Integer; AStart: Int64): Boolean;
    { the routine's result variable (result); -1 none (the RTL's routines: lines only) }
    function ResultVariable(ARoutine: Integer): Integer;

  public
    constructor Create(ALines: TLineTable; ARead: TReadMemory);
    destructor Destroy; override;
    { the innermost routine whose code holds this (running) address; -1 none }
    function RoutineAt(AAddress: UInt64): Integer;
    function RoutineStart(ARoutine: Integer): UInt64;
    function RoutineName(ARoutine: Integer): string;
    { its unit's, its class's and its own name: Unit1.TForm1.Button1Click (the call stack) }
    function QualifiedName(ARoutine: Integer): string;
    { the routine with code of this name: its qualified name (Unit.TClass.Method), or its end (Twice,
      TBox.Area); -1 none }
    function FindRoutine(const AName: string): Integer;
    { the parameters and locals of the routine at this address, Result and Self once each }
    function Locals(AAddress: UInt64; const ARegisters: TRegisters): TArray<TVariable>;
    { a name, then ".Field" and "[Index]" parts: the routine's own variables first, then the globals (this
      routine's unit first) }
    { the members of a value (the debugger's trees: Local Variables, Watches): a record's or an object's fields
      (inherited ones first, not TObject's), an array's elements (the first 100) }
    function Members(const AExpression: string; AAddress: UInt64; const ARegisters: TRegisters; out AItems: TArray<TVariable>;
      out AError: string): Boolean;
    { a value of this type has members (a record, an object that is not nil, an array that is not empty) }
    function HasMembers(AType: Integer; AAddress: UInt64): Boolean;
    function Evaluate(const AExpression: string; AAddress: UInt64; const ARegisters: TRegisters; out AVariable: TVariable;
      out AError: string): Boolean;
    function TypeName(AType: Integer): string;
    { a new value for a variable of a simple type: integers, Boolean, reals, characters, enumerations }
    function Assign(const AExpression, AValue: string; AAddress: UInt64; const ARegisters: TRegisters; out AError: string): Boolean;
    { an expression's address and type (Evaluate's first half) }
    function Locate(const AExpression: string; AAddress: UInt64; const ARegisters: TRegisters; out AAt: UInt64; out AType: Integer;
      out AError: string): Boolean;
    { a type's size in bytes (pointers and strings 8; 4 when it is not known) }
    function SizeOf_(AType: Integer): Integer;
    { the call an expression asks for, its last part a method, a property read by a getter (Get + its name: the
      getters are not in the debug information) or a routine, with arguments in parentheses or none: numbers,
      'text', True, False, nil and variables. Methods are looked for from the object's own class (its overrides) }
    function PlanCall(const AExpression: string; AAddress: UInt64; const ARegisters: TRegisters; out APlan: TCallPlan;
      out AError: string): Boolean;
    { a value of this type at this address, as Evaluate shows it }
    function ValueAt(AType: Integer; AAddress: UInt64): string;
    property Write: TWriteMemory read FWrite write FWrite;
    property ThreadPlace: TThreadPlace read FThreadPlace write FThreadPlace;
    property LoadOffset: Int64 read FLoadOffset write FLoadOffset;
    property Entries: TList<TEntry> read FEntries;
  end;

implementation

{$IFDEF LINUX}
uses
  LinuxTarget;
{$ENDIF}

const
  TagArray = $01;
  TagClass = $02;
  TagEnumeration = $04;
  TagParameter = $05;
  TagLexicalBlock = $0B;
  TagMember = $0D;
  TagPointer = $0F;
  TagReference = $10;
  TagCompileUnit = $11;
  TagStructure = $13;
  TagSubroutineType = $15;
  TagTypedef = $16;
  TagInheritance = $1C;
  TagSubrange = $21;
  TagBase = $24;
  TagConst = $26;
  TagEnumerator = $28;
  TagSet = $2A;
  TagSubprogram = $2E;
  TagVariable = $34;
  TagVolatile = $35;

type
  TAbbrevAttribute = record
    Attribute, Form: Cardinal;
    Implicit: Int64;
  end;
  TAbbrev = record
    Tag: Word;
    HasChildren: Boolean;
    Attributes: TArray<TAbbrevAttribute>;
  end;

constructor TDebugInfo.Create(ALines: TLineTable; ARead: TReadMemory);
begin
  inherited Create;
  FEntries := TList<TEntry>.Create;
  FByOffset := TDictionary<Cardinal, Integer>.Create;
  FSpelling := TDictionary<string, string>.Create;
  FSources := TStringList.Create;
  FRead := ARead;
  Parse(ALines.Section('.debug_info'), ALines.Section('.debug_abbrev'), ALines.Section('.debug_str'),
    ALines.Section('.debug_line_str'));
  LoadSpelling;
end;

destructor TDebugInfo.Destroy;
begin
  FSources.Free;
  FSpelling.Free;
  FByOffset.Free;
  FEntries.Free;
  inherited Destroy;
end;

function StringAt(const AData: TBytes; AOffset: Int64): string;
begin
  Result := '';
  if (AOffset < 0) or (AOffset >= Length(AData)) then
    Exit;
  var Stop := AOffset;
  while (Stop < Length(AData)) and (AData[Stop] <> 0) do
    Inc(Stop);
  Result := TEncoding.UTF8.GetString(AData, AOffset, Stop - AOffset);
end;

procedure TDebugInfo.Parse(const AInfo, AAbbrev, AStrings, ALineStrings: TBytes);
begin
  var Tables := TDictionary<Cardinal, TDictionary<Cardinal, TAbbrev>>.Create;
  try
    var Reader: TReader;
    Reader.Data := AInfo;
    Reader.Position := 0;
    while Reader.Position + 11 <= Length(AInfo) do
    begin
      var UnitStart := Reader.Position;
      var UnitLength := Reader.U32;
      if UnitLength >= $FFFFFFF0 then
        Break;
      var UnitEnd := Reader.Position + Integer(UnitLength);
      var Version := Reader.U16;
      var AbbrevOffset: Cardinal;
      var AddressSize: Integer;
      if Version >= 5 then
      begin
        var UnitType := Reader.U8;
        AddressSize := Reader.U8;
        AbbrevOffset := Reader.U32;
        if (UnitType <> 1) and (UnitType <> 3) then
        begin
          Reader.Position := UnitEnd;
          Continue;
        end;
      end
      else
      begin
        AbbrevOffset := Reader.U32;
        AddressSize := Reader.U8;
      end;
      { the unit's abbreviations }
      var Table: TDictionary<Cardinal, TAbbrev>;
      if not Tables.TryGetValue(AbbrevOffset, Table) then
      begin
        Table := TDictionary<Cardinal, TAbbrev>.Create;
        Tables.Add(AbbrevOffset, Table);
        var Abbrevs: TReader;
        Abbrevs.Data := AAbbrev;
        Abbrevs.Position := AbbrevOffset;
        while not Abbrevs.AtEnd do
        begin
          var Code := Abbrevs.ULEB;
          if Code = 0 then
            Break;
          var Abbrev: TAbbrev;
          Abbrev.Tag := Abbrevs.ULEB;
          Abbrev.HasChildren := Abbrevs.U8 <> 0;
          Abbrev.Attributes := nil;
          while True do
          begin
            var Item: TAbbrevAttribute;
            Item.Attribute := Abbrevs.ULEB;
            Item.Form := Abbrevs.ULEB;
            Item.Implicit := 0;
            if (Item.Attribute = 0) and (Item.Form = 0) then
              Break;
            if Item.Form = $21 then
              Item.Implicit := Abbrevs.SLEB;
            Abbrev.Attributes := Abbrev.Attributes + [Item];
          end;
          Table.AddOrSetValue(Code, Abbrev);
        end;
      end;
      { the entries, as a tree }
      var Parents: TArray<Integer> := [-1];
      var Broken := False;
      while (Reader.Position < UnitEnd) and not Broken do
      begin
        var EntryOffset := Cardinal(Reader.Position);
        var Code := Reader.ULEB;
        if Code = 0 then
        begin
          if Length(Parents) > 1 then
            SetLength(Parents, Length(Parents) - 1);
          Continue;
        end;
        var Abbrev: TAbbrev;
        if not Table.TryGetValue(Code, Abbrev) then
          Break;
        var Entry: TEntry := Default(TEntry);
        Entry.Tag := Abbrev.Tag;
        Entry.Parent := Parents[High(Parents)];
        Entry.FirstChild := -1;
        Entry.LastChild := -1;
        Entry.NextSibling := -1;
        var HighIsOffset := False;
        var CompileDirectory := '';
        var HasLow := False;
        var HasHigh := False;
        for var Item in Abbrev.Attributes do
        begin
          var Form := Item.Form;
          if Form = $16 then
            Form := Reader.ULEB;
          var Number: Int64 := 0;
          var Block: TBytes := nil;
          var Text := '';
          var IsBlock := False;
          var IsReference := False;
          case Form of
            $01: if AddressSize = 8 then Number := Int64(Reader.U64) else Number := Reader.U32;
            $03:
              begin
                SetLength(Block, Reader.U16);
                IsBlock := True;
              end;
            $04:
              begin
                SetLength(Block, Reader.U32);
                IsBlock := True;
              end;
            $09, $18:
              begin
                SetLength(Block, Reader.ULEB);
                IsBlock := True;
              end;
            $0A:
              begin
                SetLength(Block, Reader.U8);
                IsBlock := True;
              end;
            $05: Number := Reader.U16;
            $06, $17, $1C, $1D: Number := Reader.U32;
            $07, $20, $24: Number := Int64(Reader.U64);
            $0B, $0C: Number := Reader.U8;
            $0D: Number := Reader.SLEB;
            $0F, $1A, $1B, $22, $23: Number := Reader.ULEB;
            $08: Text := Reader.CString;
            $0E: Text := StringAt(AStrings, Reader.U32);
            $1F: Text := StringAt(ALineStrings, Reader.U32);
            $10:
              begin
                Number := if (Version <= 2) and (AddressSize = 8) then Int64(Reader.U64) else Reader.U32;
                IsReference := True;
              end;
            $11:
              begin
                Number := UnitStart + Reader.U8;
                IsReference := True;
              end;
            $12:
              begin
                Number := UnitStart + Reader.U16;
                IsReference := True;
              end;
            $13:
              begin
                Number := UnitStart + Int64(Reader.U32);
                IsReference := True;
              end;
            $14:
              begin
                Number := UnitStart + Int64(Reader.U64);
                IsReference := True;
              end;
            $15:
              begin
                Number := UnitStart + Int64(Reader.ULEB);
                IsReference := True;
              end;
            $19: Number := 1;
            $21: Number := Item.Implicit;
            $25, $29: Number := Reader.U8;
            $26, $2A: Number := Reader.U16;
            $27, $2B:
              begin
                Number := Reader.U16;
                Inc(Reader.Position);
              end;
            $28, $2C: Number := Reader.U32;
            $1E: Inc(Reader.Position, 16);
          else
            Broken := True;
          end;
          if Broken then
            Break;
          if IsBlock then
          begin
            if Length(Block) > 0 then
              Move(AInfo[Reader.Position], Block[0], Length(Block));
            Inc(Reader.Position, Length(Block));
          end;
          case Item.Attribute of
            $03: Entry.Name := Text;
            $02: if IsBlock then Entry.Location := Block;
            $2E00: if IsBlock then Entry.ThreadLocation := Block;
            $11:
              begin
                Entry.LowPc := UInt64(Number);
                HasLow := True;
              end;
            $12:
              begin
                Entry.HighPc := UInt64(Number);
                HasHigh := True;
                HighIsOffset := Form <> $01;
              end;
            $49: if IsReference then Entry.TypeOffset := Cardinal(Number);
            $0B: Entry.ByteSize := Number;
            $3E: Entry.Encoding := Number;
            $1C: Entry.ConstValue := Number;
            $38:
              if IsBlock then
              begin
                { DW_OP_plus_uconst n (FPC's), else a constant }
                if (Length(Block) > 1) and (Block[0] = $23) then
                begin
                  var Inner: TReader;
                  Inner.Data := Block;
                  Inner.Position := 1;
                  Entry.MemberOffset := Inner.ULEB;
                end;
              end
              else
                Entry.MemberOffset := Number;
            $22: Entry.LowerBound := Number;
            $2F:
              begin
                Entry.UpperBound := Number;
                Entry.HasUpper := True;
              end;
            $51: Entry.Stride := Number;
            $34: Entry.Artificial := Number <> 0;
            $4D:
              { DW_OP_deref, DW_OP_constu n, DW_OP_plus (FPC's) }
              if IsBlock and (Length(Block) > 2) and (Block[0] = $06) and (Block[1] = $10) then
              begin
                var Slot: TReader;
                Slot.Data := Block;
                Slot.Position := 2;
                Entry.VtableOffset := Slot.ULEB;
                Entry.HasVtable := True;
              end;
            $1B: CompileDirectory := Text;
          end;
        end;
        if Broken then
          Break;
        if HasLow and HasHigh then
        begin
          if HighIsOffset then
            Entry.HighPc := Entry.LowPc + Entry.HighPc;
          Entry.HasRange := Entry.HighPc > Entry.LowPc;
        end;
        if Entry.Tag = TagCompileUnit then
        begin
          { its source, "directory|name" (for the names' spelling) }
          FSources.Add(CompileDirectory + '|' + Entry.Name);
        end;
        var Index := FEntries.Count;
        FEntries.Add(Entry);
        FByOffset.AddOrSetValue(EntryOffset, Index);
        var Parent := Entry.Parent;
        if Parent >= 0 then
        begin
          var ParentEntry := FEntries[Parent];
          if ParentEntry.LastChild >= 0 then
          begin
            var Previous := FEntries[ParentEntry.LastChild];
            Previous.NextSibling := Index;
            FEntries[ParentEntry.LastChild] := Previous;
          end
          else
            ParentEntry.FirstChild := Index;
          ParentEntry.LastChild := Index;
          FEntries[Parent] := ParentEntry;
        end;
        if Abbrev.HasChildren then
          Parents := Parents + [Index];
      end;
      Reader.Position := UnitEnd;
    end;
  finally
    for var Table in Tables.Values do
      Table.Free;
    Tables.Free;
  end;
end;

{ the names as the sources spell them: every word of the units' own sources that exist (upper case -> as written) }
procedure TDebugInfo.LoadSpelling;
begin
  var Loaded := 0;
  for var Source in FSources do
  begin
    var Bar := Pos('|', Source);
    var Directory := Copy(Source, 1, Bar - 1);
    var Name := Copy(Source, Bar + 1, MaxInt);
    var Path := Name;
    if (Directory <> '') and not ((Length(Name) > 1) and (Name[2] = ':')) then
      Path := Directory + '/' + Name;
    Path := ExpandFileName({$IFDEF LINUX}LocalPath(Path){$ELSE}Path.Replace('/', '\'){$ENDIF});
    if not FileExists(Path) or (Loaded >= 64) then
      Continue;
    Inc(Loaded);
    var Text := '';
    var Lines := TStringList.Create;
    try
      try
        Lines.LoadFromFile(Path);
        Text := Lines.Text;
      except
        Text := '';
      end;
    finally
      Lines.Free;
    end;
    var Index := 1;
    while Index <= Length(Text) do
    begin
      if CharInSet(Text[Index], ['A'..'Z', 'a'..'z', '_']) then
      begin
        var Start := Index;
        while (Index <= Length(Text)) and CharInSet(Text[Index], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
          Inc(Index);
        var Word := Copy(Text, Start, Index - Start);
        var Key := UpperCase(Word);
        { the first spelling, but a capitalized one over all lower case (a word in a comment, a keyword-like use) }
        var Known: string;
        if not FSpelling.TryGetValue(Key, Known) then
          FSpelling.Add(Key, Word)
        else if (Known = LowerCase(Known)) and (Word <> LowerCase(Word)) then
          FSpelling[Key] := Word;
      end
      else
        Inc(Index);
    end;
  end;
end;

function TDebugInfo.Spelled(const AName: string): string;
begin
  if not FSpelling.TryGetValue(UpperCase(AName), Result) then
    Result := AName;
end;

function TDebugInfo.TypeIndex(AEntry: Integer): Integer;
begin
  Result := -1;
  if (AEntry < 0) or (FEntries[AEntry].TypeOffset = 0) then
    Exit;
  if not FByOffset.TryGetValue(FEntries[AEntry].TypeOffset, Result) then
    Result := -1;
end;

{ past typedefs, const and volatile }
function TDebugInfo.Resolved(AType: Integer): Integer;
begin
  Result := AType;
  var Guard := 0;
  while (Result >= 0) and (FEntries[Result].Tag in [TagTypedef, TagConst, TagVolatile]) and (Guard < 32) do
  begin
    Result := TypeIndex(Result);
    Inc(Guard);
  end;
end;

function TDebugInfo.TypeName(AType: Integer): string;
begin
  Result := '';
  if AType < 0 then
    Exit;
  var Entry := FEntries[AType];
  if Entry.Name <> '' then
    Exit(Spelled(Entry.Name));
  if Entry.Tag in [TagPointer, TagReference] then
  begin
    var Target := TypeIndex(AType);
    Result := if Target < 0 then 'Pointer' else '^' + TypeName(Target);
  end
  else if Entry.Tag = TagArray then
    Result := 'array of ' + TypeName(TypeIndex(AType));
end;

function TDebugInfo.ReadUnsigned(AAddress: UInt64; ASize: Integer; out AValue: UInt64): Boolean;
begin
  AValue := 0;
  Result := (ASize > 0) and (ASize <= 8) and FRead(AAddress, @AValue, ASize);
end;

function TDebugInfo.LocationOf(const ALocation: TBytes; const ARegisters: TRegisters; out AAddress: UInt64): Boolean;
begin
  AAddress := 0;
  Result := False;
  if Length(ALocation) = 0 then
    Exit;
  var Stack: TArray<UInt64> := nil;
  var Reader: TReader;
  Reader.Data := ALocation;
  Reader.Position := 0;
  while not Reader.AtEnd do
  begin
    var Op := Reader.U8;
    case Op of
      $03: Stack := Stack + [Reader.U64 + UInt64(FLoadOffset)];
      $06:
        begin
          if Length(Stack) = 0 then
            Exit;
          var Value: UInt64;
          if not ReadUnsigned(Stack[High(Stack)], 8, Value) then
            Exit;
          Stack[High(Stack)] := Value;
        end;
      $08: Stack := Stack + [UInt64(Reader.U8)];
      $0A: Stack := Stack + [UInt64(Reader.U16)];
      $0C: Stack := Stack + [UInt64(Reader.U32)];
      $0E: Stack := Stack + [Reader.U64];
      $10: Stack := Stack + [Reader.ULEB];
      $11: Stack := Stack + [UInt64(Reader.SLEB)];
      $22:
        begin
          if Length(Stack) < 2 then
            Exit;
          Stack[High(Stack) - 1] := Stack[High(Stack) - 1] + Stack[High(Stack)];
          SetLength(Stack, Length(Stack) - 1);
        end;
      $23:
        begin
          if Length(Stack) = 0 then
            Exit;
          Stack[High(Stack)] := Stack[High(Stack)] + Reader.ULEB;
        end;
      { DW_OP_mul }
      $1E:
        begin
          if Length(Stack) < 2 then
            Exit;
          Stack[High(Stack) - 1] := Stack[High(Stack) - 1] * Stack[High(Stack)];
          SetLength(Stack, Length(Stack) - 1);
        end;
      { DW_OP_bra (when the top is not 0), DW_OP_skip: forward by so many bytes (FPC's only jump forward: no loops) }
      $28, $2F:
        begin
          var Distance := Reader.U16;
          var Jump := Op = $2F;
          if not Jump then
          begin
            if Length(Stack) = 0 then
              Exit;
            Jump := Stack[High(Stack)] <> 0;
            SetLength(Stack, Length(Stack) - 1);
          end;
          if Jump then
          begin
            if (Distance > $7FFF) or (Reader.Position + Distance > Length(ALocation)) then
              Exit;
            Inc(Reader.Position, Distance);
          end;
        end;
      { DW_OP_bregx: 59 the gs base }
      $92:
        begin
          if (Reader.ULEB <> 59) or (ARegisters[17] = 0) then
            Exit;
          Stack := Stack + [UInt64(Int64(ARegisters[17]) + Reader.SLEB)];
        end;
      { DW_OP_deref_size }
      $94:
        begin
          var Size := Reader.U8;
          if Length(Stack) = 0 then
            Exit;
          var Part: UInt64;
          if not ReadUnsigned(Stack[High(Stack)], Size, Part) then
            Exit;
          Stack[High(Stack)] := Part;
        end;
      $70..$7F: Stack := Stack + [UInt64(Int64(ARegisters[Op - $70]) + Reader.SLEB)];
      $91: Stack := Stack + [UInt64(Int64(ARegisters[6]) + Reader.SLEB)];
    else
      { in a register, a computed value, a piece: not an address }
      Exit;
    end;
  end;
  if Length(Stack) = 0 then
    Exit;
  AAddress := Stack[High(Stack)];
  Result := True;
end;

{ a variable's address; a threadvar's in the thread the registers are of }
function TDebugInfo.AddressOf(AEntry: Integer; const ARegisters: TRegisters; out AAddress: UInt64): Boolean;
begin
  var Entry := FEntries[AEntry];
  var Location := if Length(Entry.ThreadLocation) > 0 then Entry.ThreadLocation else Entry.Location;
  Result := LocationOf(Location, ARegisters, AAddress);
  { DW_OP_addr alone: a global variable, or a threadvar }
  if Result and Assigned(FThreadPlace) and (Length(Location) = 9) and (Location[0] = $03) then
  begin
    AAddress := FThreadPlace(AAddress);
    Result := AAddress <> 0;
  end;
end;

function Quoted(const AText: string): string;
begin
  Result := '''' + AText.Replace('''', '''''') + '''';
end;

function TDebugInfo.ReadText(AAddress: UInt64; ACharSize: Integer; ALength: Int64): string;
begin
  var Count := Min(ALength, 512);
  if Count <= 0 then
    Exit('');
  var Bytes: TBytes;
  SetLength(Bytes, Count * ACharSize);
  if not FRead(AAddress, @Bytes[0], Length(Bytes)) then
    Exit('?');
  if ACharSize = 2 then
  begin
    var Wide: UnicodeString;
    SetLength(Wide, Count);
    Move(Bytes[0], Wide[1], Length(Bytes));
    Result := string(Wide);
  end
  else
    Result := TEncoding.UTF8.GetString(Bytes);
  if ALength > Count then
    Result := Result + '...';
end;

{ a record's or an object's fields: (Name: value; ...) - the inherited ones first, TObject's own left out }
function TDebugInfo.FieldsText(AType: Integer; AAddress: UInt64; ADepth: Integer): string;
begin
  if ADepth > 1 then
    Exit('(...)');
  var Parts: TArray<string> := nil;
  var Child := FEntries[AType].FirstChild;
  while (Child >= 0) and (Length(Parts) < 24) do
  begin
    var Entry := FEntries[Child];
    if Entry.Tag = TagInheritance then
    begin
      var Base := Resolved(TypeIndex(Child));
      if (Base >= 0) and not SameText(FEntries[Base].Name, 'TObject') then
      begin
        var Inherited_ := FieldsText(Base, AAddress + UInt64(Entry.MemberOffset), ADepth);
        if (Inherited_ <> '()') and (Inherited_ <> '(...)') then
          Parts := Parts + [Copy(Inherited_, 2, Length(Inherited_) - 2)];
      end;
    end
    else if (Entry.Tag = TagMember) and (Entry.Name <> '') and not Entry.Name.StartsWith('_') and
      not IsFieldProperty(AType, Child) then
      Parts := Parts + [Spelled(Entry.Name) + ': ' + ValueText(TypeIndex(Child), AAddress + UInt64(Entry.MemberOffset), ADepth + 1)];
    Child := Entry.NextSibling;
  end;
  Result := '(' + string.Join('; ', Parts) + ')';
end;

function TDebugInfo.ValueText(AType: Integer; AAddress: UInt64; ADepth: Integer): string;
begin
  if AType < 0 then
    Exit('?');
  { a string type by its name (typedef UnicodeString -> pointer -> WideChar): its characters }
  var Named := AType;
  while (Named >= 0) and (FEntries[Named].Tag in [TagTypedef, TagConst, TagVolatile]) do
  begin
    var Upper := UpperCase(FEntries[Named].Name);
    if (Upper = 'VARIANT') or (Upper = 'OLEVARIANT') then
      Exit(VariantText(AAddress));
    if (Upper = 'ANSISTRING') or (Upper = 'UNICODESTRING') or (Upper = 'WIDESTRING') or (Upper = 'RAWBYTESTRING') or
      (Upper = 'UTF8STRING') or (Upper = 'STRING') then
    begin
      var Data: UInt64;
      if not ReadUnsigned(AAddress, 8, Data) then
        Exit('?');
      if Data = 0 then
        Exit('''''');
      var Size: UInt64;
      if not ReadUnsigned(Data - 8, 8, Size) then
        Exit('?');
      Exit(Quoted(ReadText(Data, if (Upper = 'ANSISTRING') or (Upper = 'RAWBYTESTRING') or (Upper = 'UTF8STRING') then 1 else 2,
        Int64(Size))));
    end;
    Named := TypeIndex(Named);
  end;
  var Kind := Resolved(AType);
  if Kind < 0 then
    Exit('?');
  var Entry := FEntries[Kind];
  case Entry.Tag of
    TagBase:
      begin
        var Size := Integer(Entry.ByteSize);
        var Raw: UInt64;
        if not ReadUnsigned(AAddress, Min(Size, 8), Raw) then
          Exit('?');
        case Entry.Encoding of
          2: Result := if Raw = 0 then 'False' else if Raw = 1 then 'True' else 'True (' + IntToStr(Raw) + ')';
          4:
            if Size = 4 then
            begin
              var Single_: Single;
              Move(Raw, Single_, 4);
              Result := FloatToStr(Single_);
            end
            else if Size = 8 then
            begin
              var Double_: Double;
              Move(Raw, Double_, 8);
              Result := FloatToStr(Double_);
            end
            else
              Result := '?';
          5, 13:
            begin
              var Value := Int64(Raw);
              if Size < 8 then
              begin
                var Shift := 64 - Size * 8;
                Value := SarInt64(Value shl Shift, Shift);
              end;
              Result := IntToStr(Value);
            end;
          6, 8, 16:
            if (Raw >= 32) and (Raw < $D800) then
              Result := Quoted(string(WideChar(Raw)))
            else
              Result := '#' + IntToStr(Raw);
        else
          Result := UIntToStr(Raw);
        end;
      end;
    TagEnumeration:
      begin
        var Raw: UInt64;
        if not ReadUnsigned(AAddress, Max(1, Integer(Entry.ByteSize)), Raw) then
          Exit('?');
        Result := IntToStr(Raw);
        var Child := Entry.FirstChild;
        while Child >= 0 do
        begin
          if (FEntries[Child].Tag = TagEnumerator) and (UInt64(FEntries[Child].ConstValue) = Raw) then
            Exit(Spelled(FEntries[Child].Name));
          Child := FEntries[Child].NextSibling;
        end;
      end;
    TagPointer, TagReference:
      begin
        var Target: UInt64;
        if not ReadUnsigned(AAddress, 8, Target) then
          Exit('?');
        var Pointee := Resolved(TypeIndex(Kind));
        if Entry.Tag = TagReference then
          Exit(if Target = 0 then 'nil' else ValueText(TypeIndex(Kind), Target, ADepth));
        if IsDynamicArray(Kind) then
        begin
          { its data: "high" (length - 1) just before it }
          if Target = 0 then
            Exit('()');
          var High_: UInt64;
          if not ReadUnsigned(Target - 8, 8, High_) then
            Exit('?');
          var Stride, Lower, Upper: Int64;
          ArrayShape(Pointee, Stride, Lower, Upper);
          Exit(ElementsText(TypeIndex(Pointee), Stride, Target, Int64(High_) + 1, ADepth));
        end;
        if Target = 0 then
          Exit('nil');
        if (Pointee >= 0) and (FEntries[Pointee].Tag = TagClass) then
        begin
          { an object: its class (from its VMT: the name at vmtClassName, 3 pointers in) and its fields }
          var ClassName_ := Spelled(FEntries[Pointee].Name);
          var Vmt, NameAt: UInt64;
          var Length_: Byte := 0;
          if ReadUnsigned(Target, 8, Vmt) and ReadUnsigned(Vmt + 24, 8, NameAt) and (NameAt <> 0) and FRead(NameAt, @Length_, 1) and
            (Length_ > 0) then
            ClassName_ := ReadText(NameAt + 1, 1, Length_);
          { the visualizers: a string list, a list, a component }
          var Summary := ObjectSummary(Pointee, Target);
          if Summary <> '' then
            Exit(ClassName_ + '(' + Summary + ')');
          if ADepth > 0 then
            Exit(ClassName_ + '($' + IntToHex(Target, 8) + ')');
          Exit(ClassName_ + FieldsText(Pointee, Target, ADepth));
        end;
        if (Pointee >= 0) and (FEntries[Pointee].Tag = TagBase) and (FEntries[Pointee].Encoding in [6, 8, 16]) then
        begin
          { PChar: up to its #0 }
          var CharSize := Max(1, Integer(FEntries[Pointee].ByteSize));
          var Count := 0;
          var Code: UInt64 := 1;
          while (Count < 256) and ReadUnsigned(Target + UInt64(Count * CharSize), CharSize, Code) and (Code <> 0) do
            Inc(Count);
          Exit(Quoted(ReadText(Target, CharSize, Count)));
        end;
        Result := '$' + IntToHex(Target, 16);
      end;
    TagStructure, TagClass:
      Result := FieldsText(Kind, AAddress, ADepth);
    TagArray:
      begin
        var Stride, Lower, Upper: Int64;
        ArrayShape(Kind, Stride, Lower, Upper);
        Result := ElementsText(TypeIndex(Kind), Stride, AAddress, Upper - Lower + 1, ADepth);
      end;
    TagSet:
      begin
        var Size := Max(1, Integer(Entry.ByteSize));
        var Bytes: TBytes;
        SetLength(Bytes, Size);
        if not FRead(AAddress, @Bytes[0], Size) then
          Exit('?');
        Result := '[';
        for var Bit := 0 to Size * 8 - 1 do
          if Bytes[Bit div 8] and (1 shl (Bit mod 8)) <> 0 then
            Result := Result + (if Result = '[' then '' else ', ') + IntToStr(Bit);
        Result := Result + ']';
      end;
    TagSubroutineType:
      begin
        var Target: UInt64;
        if not ReadUnsigned(AAddress, 8, Target) then
          Exit('?');
        Result := if Target = 0 then 'nil' else '$' + IntToHex(Target, 16);
      end;
  else
    Result := '?';
  end;
end;

function TDebugInfo.ArrayShape(AArray: Integer; out AStride, ALower, AUpper: Int64): Boolean;
begin
  ALower := 0;
  AUpper := -1;
  Result := False;
  var Child := FEntries[AArray].FirstChild;
  while Child >= 0 do
  begin
    if FEntries[Child].Tag = TagSubrange then
    begin
      ALower := FEntries[Child].LowerBound;
      Result := FEntries[Child].HasUpper;
      if Result then
        AUpper := FEntries[Child].UpperBound;
      Break;
    end;
    Child := FEntries[Child].NextSibling;
  end;
  AStride := FEntries[AArray].Stride;
  if AStride <= 0 then
  begin
    var ElementKind := Resolved(TypeIndex(AArray));
    AStride := if ElementKind >= 0 then FEntries[ElementKind].ByteSize else 0;
  end;
end;

{ a pointer to an array without an upper bound (FPC's "array of T") }
function TDebugInfo.IsDynamicArray(AType: Integer): Boolean;
begin
  Result := False;
  var Kind := Resolved(AType);
  if (Kind < 0) or (FEntries[Kind].Tag <> TagPointer) then
    Exit;
  var Target := Resolved(TypeIndex(Kind));
  if (Target < 0) or (FEntries[Target].Tag <> TagArray) then
    Exit;
  var Stride, Lower, Upper: Int64;
  Result := not ArrayShape(Target, Stride, Lower, Upper);
end;

function TDebugInfo.ElementsText(AElement: Integer; AStride: Int64; AAddress: UInt64; ACount: Int64; ADepth: Integer): string;
begin
  if (AStride <= 0) or (ACount <= 0) then
    Exit('()');
  var Parts: TArray<string> := nil;
  var Index: Int64 := 0;
  while (Index < ACount) and (Length(Parts) < 32) do
  begin
    Parts := Parts + [ValueText(AElement, AAddress + UInt64(Index * AStride), ADepth + 1)];
    Inc(Index);
  end;
  Result := '(' + string.Join(', ', Parts) + if ACount > 32 then ', ...)' else ')';
end;

function TDebugInfo.RoutineAt(AAddress: UInt64): Integer;
begin
  Result := -1;
  var Address := AAddress - UInt64(FLoadOffset);
  var Best: UInt64 := High(UInt64);
  for var Index := 0 to FEntries.Count - 1 do
  begin
    var Entry := FEntries[Index];
    if (Entry.Tag = TagSubprogram) and Entry.HasRange and (Address >= Entry.LowPc) and (Address < Entry.HighPc) and
      (Entry.HighPc - Entry.LowPc < Best) then
    begin
      Best := Entry.HighPc - Entry.LowPc;
      Result := Index;
    end;
  end;
end;

function TDebugInfo.RoutineStart(ARoutine: Integer): UInt64;
begin
  Result := if ARoutine < 0 then 0 else FEntries[ARoutine].LowPc + UInt64(FLoadOffset);
end;

function TDebugInfo.RoutineName(ARoutine: Integer): string;
begin
  Result := if ARoutine < 0 then '' else Spelled(FEntries[ARoutine].Name);
end;

function TDebugInfo.FindRoutine(const AName: string): Integer;
begin
  Result := -1;
  var Tail := '.' + AName;
  for var Index := 0 to FEntries.Count - 1 do
  begin
    var Entry := FEntries[Index];
    if (Entry.Tag <> TagSubprogram) or not Entry.HasRange or (Entry.Name = '') then
      Continue;
    var Qualified := QualifiedName(Index);
    if SameText(Qualified, AName) then
      Exit(Index);
    if (Result < 0) and Qualified.EndsWith(Tail, True) then
      Result := Index;
  end;
end;

function TDebugInfo.IsStringType(AType: Integer; out ACharSize: Integer): Boolean;
begin
  Result := False;
  ACharSize := 2;
  var Named := AType;
  var Guard := 0;
  while (Named >= 0) and (FEntries[Named].Tag in [TagTypedef, TagConst, TagVolatile]) and (Guard < 32) do
  begin
    var Upper := UpperCase(FEntries[Named].Name);
    if (Upper = 'ANSISTRING') or (Upper = 'RAWBYTESTRING') or (Upper = 'UTF8STRING') then
    begin
      ACharSize := 1;
      Exit(True);
    end;
    if (Upper = 'UNICODESTRING') or (Upper = 'WIDESTRING') or (Upper = 'STRING') then
      Exit(True);
    Named := TypeIndex(Named);
    Inc(Guard);
  end;
end;

function TDebugInfo.ClassNamed(const AName: string): Integer;
begin
  Result := -1;
  for var Index := 0 to FEntries.Count - 1 do
    if (FEntries[Index].Tag = TagClass) and SameText(FEntries[Index].Name, AName) then
    begin
      Result := Index;
      if FEntries[Index].FirstChild >= 0 then
        Exit;
    end;
end;

function TDebugInfo.HasMethods(AStructure: Integer): Boolean;
begin
  Result := False;

  var Child := FEntries[AStructure].FirstChild;
  while Child >= 0 do
  begin
    if FEntries[Child].Tag = TagSubprogram then
      Exit(True);

    Child := FEntries[Child].NextSibling;
  end;
end;

function TDebugInfo.EntryWithMethods(AStructure: Integer): Integer;
begin
  // a unit writes the methods of a type of another unit only when it names the type itself; the fields are in
  // every entry, the methods in the entry of the unit that declares the type or of one that names it
  Result := AStructure;
  if HasMethods(AStructure) or (FEntries[AStructure].Name = '') then
    Exit;

  for var Index := 0 to FEntries.Count - 1 do
    if (Index <> AStructure) and (FEntries[Index].Tag = FEntries[AStructure].Tag) and
      SameText(FEntries[Index].Name, FEntries[AStructure].Name) and HasMethods(Index) then
      Exit(Index);
end;

function TDebugInfo.MethodOf(AClass: Integer; const AName: string; AObject: UInt64; out AAddress: UInt64): Integer;
begin
  Result := -1;
  AAddress := 0;
  if AClass < 0 then
    Exit;

  AClass := EntryWithMethods(AClass);

  var Child := FEntries[AClass].FirstChild;
  while Child >= 0 do
  begin
    var Entry := FEntries[Child];
    if (Entry.Tag = TagSubprogram) and SameText(Entry.Name, AName) then
    begin
      var Vmt: UInt64;
      if Entry.HasVtable and (AObject <> 0) and ReadUnsigned(AObject, 8, Vmt) and
        ReadUnsigned(Vmt + UInt64(Entry.VtableOffset), 8, AAddress) and (AAddress <> 0) then
        Exit(Child);
      if Entry.HasRange then
      begin
        AAddress := Entry.LowPc + UInt64(FLoadOffset);
        Exit(Child);
      end;
      var Body := FindRoutine(Spelled(FEntries[AClass].Name) + '.' + Spelled(Entry.Name));
      if Body >= 0 then
      begin
        AAddress := RoutineStart(Body);
        Exit(Child);
      end;
    end;
    Child := Entry.NextSibling;
  end;
  Child := FEntries[AClass].FirstChild;
  while Child >= 0 do
  begin
    if FEntries[Child].Tag = TagInheritance then
    begin
      Result := MethodOf(Resolved(TypeIndex(Child)), AName, AObject, AAddress);
      if Result >= 0 then
        Exit;
    end;
    Child := FEntries[Child].NextSibling;
  end;
end;

function TDebugInfo.TypeOfRtti(AInfo: UInt64): Integer;

  { an entry of this name that names a type }
  function Named(const AName: string): Integer;
  begin
    Result := -1;
    for var Index := 0 to FEntries.Count - 1 do
      if (FEntries[Index].Tag in [TagTypedef, TagBase, TagEnumeration]) and SameText(FEntries[Index].Name, AName) and
        { a unit that only names it may have it without a size }
        ((FEntries[Index].Tag <> TagBase) or (FEntries[Index].ByteSize > 0)) then
        Exit(Index);
  end;

begin
  Result := -1;
  var Header: array[0..1] of Byte;
  if (AInfo = 0) or not FRead(AInfo, @Header, 2) then
    Exit;

  { a string by its kind: a type of its own (type string) is a bare pointer in the debug information }
  case TTypeKind(Header[0]) of
    tkUString:
      Exit(Named('UNICODESTRING'));
    tkWString:
      Exit(Named('WIDESTRING'));
    tkAString:
      Exit(Named('ANSISTRING'));
  end;

  Result := Named(ReadText(AInfo + 2, 1, Header[1]));
  if Result >= 0 then
    Exit;

  { not in the program's debug information: a base type of the same size }
  var Detail: Byte := 0;
  if not FRead(AInfo + 2 + Header[1] + 8, @Detail, 1) then
    Exit;
  case TTypeKind(Header[0]) of
    tkInteger:
      if TOrdType(Detail) = otSLong then
        Result := Named('LONGINT');
    tkInt64:
      Result := Named('INT64');
    tkBool:
      if TOrdType(Detail) = otUByte then
        Result := Named('BOOLEAN');
    tkFloat:
      if TFloatType(Detail) = ftSingle then
        Result := Named('SINGLE')
      else if TFloatType(Detail) = ftDouble then
        Result := Named('DOUBLE');
  end;
end;

function TDebugInfo.GetterOf(AObject: UInt64; const AName: string; out AClass: string; out AAddress: UInt64; out AType: Integer;
  out AIndexed: Boolean; out AIndex: Integer): Boolean;
const
  VmtTypeInfoAt = 56;
  { TTypeData of a class: the attribute table, ClassType, ParentInfoRef, PropCount, UnitName }
  ParentAt = 16;
  UnitNameAt = 26;
  { TPropInfo: PropTypeRef, GetProc, SetProc, StoredProc, Index, Default, NameIndex, PropProcs, IsStatic, PropParams,
    AttributeTable, Name }
  GetProcAt = 8;
  IndexAt = 32;
  ProcsAt = 42;
  NameAt = 60;
begin
  Result := False;
  AClass := '';
  AAddress := 0;
  AType := -1;
  AIndexed := False;
  AIndex := 0;
  var Vmt, Info: UInt64;
  if (AObject = 0) or not ReadUnsigned(AObject, 8, Vmt) or not ReadUnsigned(Vmt + VmtTypeInfoAt, 8, Info) then
    Exit;

  var Depth := 0;
  while (Info <> 0) and (Depth < 64) do
  begin
    Inc(Depth);
    var Header: array[0..1] of Byte;
    if not FRead(Info, @Header, 2) or (TTypeKind(Header[0]) <> tkClass) then
      Exit;
    var Data := Info + 2 + Header[1];
    var UnitLength: Byte;
    var Count: Word;
    if not FRead(Data + UnitNameAt, @UnitLength, 1) then
      Exit;
    var At := Data + UnitNameAt + 1 + UnitLength;
    if not FRead(At, @Count, 2) then
      Exit;
    Inc(At, 2);
    for var Index := 1 to Count do
    begin
      var Fixed: array[0..NameAt] of Byte;
      if not FRead(At, @Fixed, SizeOf(Fixed)) then
        Exit;
      if (Fixed[NameAt] = Length(AName)) and SameText(ReadText(At + NameAt + 1, 1, Fixed[NameAt]), AName) then
      begin
        var How := Fixed[ProcsAt] and 3;
        Move(Fixed[GetProcAt], AAddress, 8);
        if not (How in [ptStatic, ptVirtual]) or
          (How = ptVirtual) and not ReadUnsigned(Vmt + AAddress, 8, AAddress) or (AAddress = 0) then
          Exit;
        AIndexed := Fixed[ProcsAt] and 64 <> 0;
        Move(Fixed[IndexAt], AIndex, 4);
        var TypeRef, TypeInfo_: UInt64;
        Move(Fixed[0], TypeRef, 8);
        if (TypeRef <> 0) and ReadUnsigned(TypeRef, 8, TypeInfo_) then
          AType := TypeOfRtti(TypeInfo_);
        AClass := ReadText(Info + 2, 1, Header[1]);
        Exit(True);
      end;
      Inc(At, NameAt + 1 + Fixed[NameAt]);
    end;
    var ParentRef: UInt64;
    if not ReadUnsigned(Data + ParentAt, 8, ParentRef) or (ParentRef = 0) or not ReadUnsigned(ParentRef, 8, Info) then
      Exit;
  end;
end;

function TDebugInfo.IsFieldProperty(AClass, AMember: Integer): Boolean;

  function HasFieldAt(AStructure: Integer; AOffset: Int64; AUntil: Integer): Boolean;
  begin
    Result := False;
    if AStructure < 0 then
      Exit;
    var Child := FEntries[AStructure].FirstChild;
    while (Child >= 0) and (Child <> AUntil) do
    begin
      var Entry := FEntries[Child];
      if (Entry.Tag = TagMember) and (Entry.MemberOffset = AOffset) then
        Exit(True);
      if (Entry.Tag = TagInheritance) and HasFieldAt(Resolved(TypeIndex(Child)), AOffset - Entry.MemberOffset, -1) then
        Exit(True);
      Child := Entry.NextSibling;
    end;
  end;

begin
  Result := (AClass >= 0) and (FEntries[AClass].Tag = TagClass) and HasFieldAt(AClass, FEntries[AMember].MemberOffset, AMember);
end;

function TDebugInfo.ParametersOf(ARoutine: Integer): TArray<Integer>;
begin
  Result := nil;
  var Child := FEntries[ARoutine].FirstChild;
  while Child >= 0 do
  begin
    if (FEntries[Child].Tag = TagParameter) and not FEntries[Child].Artificial then
      Result := Result + [Child];
    Child := FEntries[Child].NextSibling;
  end;
end;

function TDebugInfo.ByReference(AEntry: Integer): Boolean;
begin
  var Location := FEntries[AEntry].Location;
  Result := (Length(Location) > 1) and (Location[High(Location)] = $06);
end;

function TDebugInfo.RealSize(AType: Integer): Integer;
begin
  Result := 0;
  var Base := Resolved(AType);
  if (Base >= 0) and (FEntries[Base].Tag = TagBase) and (FEntries[Base].Encoding = 4) and (FEntries[Base].ByteSize in [4, 8]) then
    Result := FEntries[Base].ByteSize;
end;

function TDebugInfo.HalfOfReals(AType: Integer; AStart: Int64): Boolean;

  { what is in the half of the values at AOffset: 0 nothing, 1 reals, 2 something else too }
  function Kinds(AInner: Integer; AOffset: Int64; ADepth: Integer): Integer;
  begin
    Result := 0;
    var Base := Resolved(AInner);
    if (Base < 0) or (ADepth > 16) then
      Exit(2);
    if FEntries[Base].Tag in [TagStructure, TagClass] then
    begin
      if FEntries[Base].Tag = TagClass then
        Exit(if (AOffset < AStart + 8) and (AOffset + 8 > AStart) then 2 else 0);
      var Child := FEntries[Base].FirstChild;
      while Child >= 0 do
      begin
        if FEntries[Child].Tag in [TagMember, TagInheritance] then
          Result := Max(Result, Kinds(TypeIndex(Child), AOffset + FEntries[Child].MemberOffset, ADepth + 1));
        Child := FEntries[Child].NextSibling;
      end;
      Exit;
    end;
    var Stride, Lower, Upper: Int64;
    if (FEntries[Base].Tag = TagArray) and not IsDynamicArray(Base) and ArrayShape(Base, Stride, Lower, Upper) and
      (Upper - Lower < 16) then
    begin
      for var I := 0 to Integer(Upper - Lower) do
        Result := Max(Result, Kinds(TypeIndex(Base), AOffset + I * Stride, ADepth + 1));
      Exit;
    end;
    if (AOffset < AStart + 8) and (AOffset + Max(1, SizeOf_(AInner)) > AStart) then
      Result := if RealSize(AInner) > 0 then 1 else 2;
  end;

begin
  Result := Kinds(AType, 0, 0) = 1;
end;

function TDebugInfo.ResultVariable(ARoutine: Integer): Integer;
begin
  Result := -1;
  var Child := FEntries[ARoutine].FirstChild;
  while Child >= 0 do
  begin
    if (FEntries[Child].Tag = TagVariable) and SameText(FEntries[Child].Name, 'result') then
      Exit(Child);
    Child := FEntries[Child].NextSibling;
  end;
end;

function TDebugInfo.ValueAt(AType: Integer; AAddress: UInt64): string;
begin
  Result := ValueText(AType, AAddress, 0);
end;

function TDebugInfo.PlanCall(const AExpression: string; AAddress: UInt64; const ARegisters: TRegisters; out APlan: TCallPlan;
  out AError: string): Boolean;
begin
  Result := False;
  APlan := Default(TCallPlan);
  APlan.Routine := -1;
  APlan.ResultType := -1;
  AError := '';
  var Text := Trim(AExpression);

  { the arguments: the parentheses that close the expression }
  var Callee := Text;
  var Parts: TArray<string> := nil;
  if Text.EndsWith(')') then
  begin
    var Depth := 0;
    var Quoted_ := False;
    var Open := 0;
    for var Index := 1 to Length(Text) do
    begin
      var Letter := Text[Index];
      if Letter = '''' then
        Quoted_ := not Quoted_
      else if not Quoted_ and ((Letter = '(') or (Letter = '[')) then
      begin
        if (Depth = 0) and (Letter = '(') then
          Open := Index;
        Inc(Depth);
      end
      else if not Quoted_ and ((Letter = ')') or (Letter = ']')) then
        Dec(Depth);
    end;
    if (Open = 0) or (Depth <> 0) then
    begin
      AError := 'unbalanced parentheses';
      Exit;
    end;
    Callee := Trim(Copy(Text, 1, Open - 1));
    var Inside := Copy(Text, Open + 1, Length(Text) - Open - 1);
    var Start := 1;
    Depth := 0;
    Quoted_ := False;
    for var Index := 1 to Length(Inside) do
    begin
      var Letter := Inside[Index];
      if Letter = '''' then
        Quoted_ := not Quoted_
      else if not Quoted_ and ((Letter = '(') or (Letter = '[')) then
        Inc(Depth)
      else if not Quoted_ and ((Letter = ')') or (Letter = ']')) then
        Dec(Depth)
      else if not Quoted_ and (Depth = 0) and (Letter = ',') then
      begin
        Parts := Parts + [Trim(Copy(Inside, Start, Index - Start))];
        Start := Index + 1;
      end;
    end;
    if Trim(Inside) <> '' then
      Parts := Parts + [Trim(Copy(Inside, Start, MaxInt))];
  end;

  { the routine: a method of the object before the last dot (or a property's getter), else a routine by name }
  var Dot := 0;
  var Nesting := 0;
  for var Position := 1 to Length(Callee) do
    if Callee[Position] = '[' then
      Inc(Nesting)
    else if Callee[Position] = ']' then
      Dec(Nesting)
    else if (Callee[Position] = '.') and (Nesting = 0) then
      Dot := Position;
  var Name := Trim(Copy(Callee, Dot + 1, MaxInt));
  if Name = '' then
  begin
    AError := 'no routine';
    Exit;
  end;
  var SelfValue: UInt64 := 0;
  if Dot > 0 then
  begin
    var Head := Trim(Copy(Callee, 1, Dot - 1));
    var At: UInt64;
    var Kind: Integer;
    var HeadError: string;
    if Locate(Head, AAddress, ARegisters, At, Kind, HeadError) then
    begin
      var Pointer_ := Resolved(Kind);
      var Declared := if (Pointer_ >= 0) and (FEntries[Pointer_].Tag = TagPointer) then Resolved(TypeIndex(Pointer_)) else -1;
      if (Declared < 0) or (FEntries[Declared].Tag <> TagClass) then
      begin
        AError := Head + ' is not an object';
        Exit;
      end;
      if not ReadUnsigned(At, 8, SelfValue) or (SelfValue = 0) then
      begin
        AError := Head + ' is nil';
        Exit;
      end;
      { its own class (from its VMT), so an override is the one called }
      var Own := Declared;
      var Vmt, NameAt: UInt64;
      var Length_: Byte := 0;
      if ReadUnsigned(SelfValue, 8, Vmt) and ReadUnsigned(Vmt + 24, 8, NameAt) and (NameAt <> 0) and FRead(NameAt, @Length_, 1) and
        (Length_ > 0) then
      begin
        var Found := ClassNamed(ReadText(NameAt + 1, 1, Length_));
        if Found >= 0 then
          Own := Found;
      end;
      APlan.Routine := MethodOf(Own, Name, SelfValue, APlan.Address);
      { a published property: its getter, whatever it is called and in whatever package its class is }
      var Declarer: string;
      var Getter: UInt64;
      var GetterType, IndexValue: Integer;
      var Indexed: Boolean;
      if (APlan.Routine < 0) and (Parts = nil) and GetterOf(SelfValue, Name, Declarer, Getter, GetterType, Indexed, IndexValue) then
      begin
        if GetterType < 0 then
        begin
          AError := Format('the type of %s.%s is not in the debug information', [Declarer, Name]);
          Exit;
        end;
        APlan.Address := Getter;
        APlan.HasSelf := True;
        var Argument := Default(TCallArgument);
        Argument.Value := SelfValue;
        APlan.Arguments := [Argument];
        if Indexed then
        begin
          Argument.Value := UInt64(Int64(IndexValue));
          APlan.Arguments := APlan.Arguments + [Argument];
        end;
        PlanResult(GetterType, APlan);
        Exit(True);
      end;
      if (APlan.Routine < 0) and (Parts = nil) then
      begin
        APlan.Routine := MethodOf(Own, 'Get' + Name, SelfValue, APlan.Address);
        if (APlan.Routine >= 0) and (Length(ParametersOf(APlan.Routine)) > 0) then
          APlan.Routine := -1;
      end;
      if (APlan.Routine < 0) and (Own <> Declared) then
        APlan.Routine := MethodOf(Declared, Name, SelfValue, APlan.Address);
      if APlan.Routine < 0 then
      begin
        AError := Format('%s has no method or property %s', [TypeName(Kind), Name]);
        Exit;
      end;
      APlan.HasSelf := True;
    end;
  end;
  if not APlan.HasSelf then
  begin
    APlan.Routine := FindRoutine(Callee);
    if APlan.Routine < 0 then
    begin
      AError := 'no routine ' + Callee;
      Exit;
    end;
    APlan.Address := RoutineStart(APlan.Routine);
  end;

  { the arguments against the parameters }
  var Parameters := ParametersOf(APlan.Routine);
  if Length(Parameters) <> Length(Parts) then
  begin
    AError := Format('%s takes %d arguments', [Spelled(FEntries[APlan.Routine].Name), Length(Parameters)]);
    Exit;
  end;
  if APlan.HasSelf then
  begin
    var Self_: TCallArgument := Default(TCallArgument);
    Self_.Value := SelfValue;
    APlan.Arguments := [Self_];
  end;
  for var Index := 0 to High(Parts) do
  begin
    var Part := Parts[Index];
    var Parameter := TypeIndex(Parameters[Index]);
    var Argument := Default(TCallArgument);
    var CharSize: Integer;
    var Real := RealSize(Parameter);
    var Size := SizeOf_(Parameter);
    var ParameterBase := Resolved(Parameter);
    if (ParameterBase >= 0) and (FEntries[ParameterBase].ByteSize > 0) then
      Size := FEntries[ParameterBase].ByteSize;
    var Number: Int64;
    var Fraction: Double;
    var IsLiteral := False;
    if (Length(Part) >= 2) and (Part[1] = '''') and (Part[Length(Part)] = '''') then
    begin
      if not IsStringType(Parameter, CharSize) then
      begin
        AError := Format('argument %d is not a string', [Index + 1]);
        Exit;
      end;
      if ByReference(Parameters[Index]) then
      begin
        AError := Format('argument %d: a string variable (it is passed by reference)', [Index + 1]);
        Exit;
      end;
      Argument.IsText := True;
      Argument.Text := StringReplace(Copy(Part, 2, Length(Part) - 2), '''''', '''', [rfReplaceAll]);
      Argument.CharSize := CharSize;
      APlan.Arguments := APlan.Arguments + [Argument];
      Continue;
    end;

    { a literal's bytes as the parameter's type; a variable's address or value }
    var Value: UInt64 := 0;
    if (Real > 0) and TryStrToFloat(Part, Fraction, TFormatSettings.Invariant) then
    begin
      IsLiteral := True;
      if Real = 4 then
      begin
        var Single_: Single := Fraction;
        Move(Single_, Value, 4);
      end
      else
        Move(Fraction, Value, 8);
    end
    else if TryStrToInt64(Part, Number) then
    begin
      IsLiteral := True;
      Value := UInt64(Number);
    end
    else if SameText(Part, 'True') then
    begin
      IsLiteral := True;
      Value := 1;
    end
    else if SameText(Part, 'False') or SameText(Part, 'nil') then
      IsLiteral := True;

    { a record or an array not said to be by reference: of 1, 2, 4 or 8 bytes it goes in a register, as const too;
      a larger one is a copy the routine makes of what the address it is given points to }
    if not ByReference(Parameters[Index]) and (ParameterBase >= 0) and
      (FEntries[ParameterBase].Tag in [TagStructure, TagArray]) and
      (IsLiteral or {$IFDEF LINUX}not (FEntries[ParameterBase].ByteSize in [1..16]){$ELSE}
      not (FEntries[ParameterBase].ByteSize in [1, 2, 4, 8]){$ENDIF}) then
    begin
      AError := if IsLiteral then Format('argument %d: a variable (it is a record or an array)', [Index + 1])
        else Format('argument %d: a record of %d bytes passed by value is not supported', [Index + 1,
          FEntries[ParameterBase].ByteSize]);
      Exit;
    end;
    if ByReference(Parameters[Index]) then
    begin
      { var, out, const records: the address }
      if IsLiteral then
      begin
        if Size > 8 then
        begin
          AError := Format('argument %d: a variable (it is passed by reference)', [Index + 1]);
          Exit;
        end;
        Argument.IsBytes := True;
        SetLength(Argument.Bytes, Max(Size, 1));
        Move(Value, Argument.Bytes[0], Length(Argument.Bytes));
      end
      else
      begin
        var PartAt: UInt64;
        var PartKind: Integer;
        if not Locate(Part, AAddress, ARegisters, PartAt, PartKind, AError) then
          Exit;
        Argument.Value := PartAt;
      end;
    end
    else if IsLiteral then
    begin
      Argument.Value := Value;
      Argument.IsFloat := Real > 0;
    end
    else
    begin
      var PartAt: UInt64;
      var PartKind: Integer;
      if not Locate(Part, AAddress, ARegisters, PartAt, PartKind, AError) then
        Exit;
      var PartReal := RealSize(PartKind);
      if Real > 0 then
      begin
        { a real (or an integer) variable to the parameter's real }
        var Read_: Double := 0;
        if PartReal = 4 then
        begin
          var Single_: Single := 0;
          FRead(PartAt, @Single_, 4);
          Read_ := Single_;
        end
        else if PartReal = 8 then
          FRead(PartAt, @Read_, 8)
        else
        begin
          var Whole: UInt64;
          ReadUnsigned(PartAt, SizeOf_(PartKind), Whole);
          Read_ := Int64(Whole);
        end;
        if Real = 4 then
        begin
          var Single_: Single := Read_;
          Move(Single_, Argument.Value, 4);
        end
        else
          Move(Read_, Argument.Value, 8);
        Argument.IsFloat := True;
      end
      {$IFDEF LINUX}
      else if (ParameterBase >= 0) and (FEntries[ParameterBase].Tag in [TagStructure, TagArray]) and
        (FEntries[ParameterBase].ByteSize in [1..16]) then
      begin
        var Halves: array[0..1] of UInt64;
        FillChar(Halves, SizeOf(Halves), 0);
        if not FRead(PartAt, @Halves, FEntries[ParameterBase].ByteSize) then
        begin
          AError := 'cannot read ' + Part;
          Exit;
        end;
        Argument.Value := Halves[0];
        Argument.IsFloat := HalfOfReals(Parameter, 0);
        Argument.IsPair := FEntries[ParameterBase].ByteSize > 8;
        Argument.Second := Halves[1];
        Argument.SecondIsFloat := Argument.IsPair and HalfOfReals(Parameter, 8);
      end
      {$ENDIF}
      else
      begin
        var PartSize := if IsStringType(PartKind, CharSize) then 8 else SizeOf_(PartKind);
        if not ReadUnsigned(PartAt, PartSize, Argument.Value) then
        begin
          AError := 'cannot read ' + Part;
          Exit;
        end;
      end;
    end;
    APlan.Arguments := APlan.Arguments + [Argument];
  end;

  { the result: through a hidden pointer when the routine reads it so (strings, records over 8 bytes), a real in
    XMM0, the rest in RAX }
  PlanResult(TypeIndex(APlan.Routine), APlan);
  Result := True;
end;

procedure TDebugInfo.PlanResult(AType: Integer; var APlan: TCallPlan);
begin
  APlan.ResultType := AType;
  var ResultBase := Resolved(APlan.ResultType);
  var ResultCharSize: Integer;
  APlan.ResultSize := 8;
  if (ResultBase >= 0) and (FEntries[ResultBase].ByteSize > 8) then
    APlan.ResultSize := FEntries[ResultBase].ByteSize;
  var Variable := if APlan.Routine >= 0 then ResultVariable(APlan.Routine) else -1;
  if APlan.ResultType < 0 then
    APlan.ResultKind := rkNone
  else if (Variable >= 0) and ByReference(Variable) then
    APlan.ResultKind := rkHidden
  else if (Variable < 0) and (IsStringType(APlan.ResultType, ResultCharSize) or
    (APlan.ResultSize > {$IFDEF LINUX}16{$ELSE}8{$ENDIF}) or
    ((ResultBase >= 0) and (UpperCase(FEntries[ResultBase].Name) = 'VARIANT'))) then
    APlan.ResultKind := rkHidden
  else if RealSize(APlan.ResultType) > 0 then
    APlan.ResultKind := rkFloat
  {$IFDEF LINUX}
  else if (ResultBase >= 0) and (FEntries[ResultBase].Tag in [TagStructure, TagArray]) then
  begin
    APlan.ResultKind := rkHalves;
    APlan.HalfIsFloat[0] := HalfOfReals(AType, 0);
    APlan.HalfIsFloat[1] := (APlan.ResultSize > 8) and HalfOfReals(AType, 8);
  end
  {$ENDIF}
  else
    APlan.ResultKind := rkRegister;
end;

function TDebugInfo.QualifiedName(ARoutine: Integer): string;
begin
  Result := RoutineName(ARoutine);
  if Result = '' then
    Exit;
  var Parent := FEntries[ARoutine].Parent;
  while Parent >= 0 do
  begin
    var Entry := FEntries[Parent];
    if ((Entry.Tag = TagClass) or (Entry.Tag = TagStructure)) and (Entry.Name <> '') then
      Result := Spelled(Entry.Name) + '.' + Result
    else if (Entry.Tag = TagCompileUnit) and (Entry.Name <> '') then
      Result := ChangeFileExt(ExtractFileName(Entry.Name), '') + '.' + Result;
    Parent := Entry.Parent;
  end;
end;

{ its parameters and variables (those of its blocks too), one per location: FPC gives Result three names }
function TDebugInfo.VariablesOf(ARoutine: Integer): TArray<Integer>;
begin
  Result := nil;
  if ARoutine < 0 then
    Exit;
  var Seen := TStringList.Create;
  try
    var Pending: TArray<Integer> := [ARoutine];
    while Length(Pending) > 0 do
    begin
      var Parent := Pending[High(Pending)];
      SetLength(Pending, Length(Pending) - 1);
      var Child := FEntries[Parent].FirstChild;
      while Child >= 0 do
      begin
        var Entry := FEntries[Child];
        if Entry.Tag = TagLexicalBlock then
          Pending := Pending + [Child]
        else if (Entry.Tag in [TagParameter, TagVariable]) and (Length(Entry.Location) > 0) and (Entry.Name <> 'parentfp') then
        begin
          var Key := '';
          for var Byte_ in Entry.Location do
            Key := Key + IntToHex(Byte_, 2);
          if Seen.IndexOf(Key) < 0 then
          begin
            Seen.Add(Key);
            Result := Result + [Child];
          end;
        end;
        Child := Entry.NextSibling;
      end;
    end;
  finally
    Seen.Free;
  end;
end;

function TDebugInfo.DisplayName(AVariable, ARoutine: Integer): string;
begin
  var Name := FEntries[AVariable].Name;
  if SameText(Name, 'result') or ((ARoutine >= 0) and SameText(Name, FEntries[ARoutine].Name)) then
    Result := 'Result'
  else if SameText(Name, 'this') or SameText(Name, 'self') then
    Result := 'Self'
  else
    Result := Spelled(Name);
end;

function TDebugInfo.Locals(AAddress: UInt64; const ARegisters: TRegisters): TArray<TVariable>;
begin
  Result := nil;
  var Routine := RoutineAt(AAddress);
  for var Variable in VariablesOf(Routine) do
  begin
    var Item := Default(TVariable);
    Item.Name := DisplayName(Variable, Routine);
    Item.Expression := Item.Name;
    Item.TypeName := TypeName(TypeIndex(Variable));
    var At: UInt64;
    var Located := AddressOf(Variable, ARegisters, At);
    Item.Value := if Located then ValueText(TypeIndex(Variable), At, 0) else '?';
    Item.Expandable := Located and HasMembers(TypeIndex(Variable), At);
    Item.IsArgument := (FEntries[Variable].Tag = TagParameter) and not FEntries[Variable].Artificial and
      not SameText(FEntries[Variable].Name, 'self') and not SameText(FEntries[Variable].Name, 'result') and
      not FEntries[Variable].Name.StartsWith('$');
    Result := Result + [Item];
  end;
end;

function TDebugInfo.Member(AType: Integer; const AName: string; out AMember: Integer): Boolean;
begin
  Result := False;
  AMember := -1;
  if AType < 0 then
    Exit;
  var Child := FEntries[AType].FirstChild;
  while Child >= 0 do
  begin
    var Entry := FEntries[Child];
    if (Entry.Tag = TagMember) and SameText(Entry.Name, AName) then
    begin
      AMember := Child;
      Exit(True);
    end;
    Child := Entry.NextSibling;
  end;
end;

function TDebugInfo.Locate(const AExpression: string; AAddress: UInt64; const ARegisters: TRegisters; out AAt: UInt64;
  out AType: Integer; out AError: string): Boolean;
begin
  Result := False;
  AError := '';
  AAt := 0;
  AType := -1;
  { the parts: Name, then .Field / [Index] }
  var Text := Trim(AExpression);
  var Position := 1;
  var Head := '';
  while (Position <= Length(Text)) and CharInSet(Text[Position], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
  begin
    Head := Head + Text[Position];
    Inc(Position);
  end;
  if Head = '' then
  begin
    AError := 'not a name';
    Exit;
  end;
  { the variable: the routine's (Result and Self too), then the globals, this unit's first }
  var Routine := RoutineAt(AAddress);
  var Found := -1;
  for var Variable in VariablesOf(Routine) do
    if SameText(DisplayName(Variable, Routine), Head) or SameText(FEntries[Variable].Name, Head) then
    begin
      Found := Variable;
      Break;
    end;
  { in a method: Self's fields by their own name (Edit1.Text for Self.Edit1.Text), before the globals - Delphi's
    order }
  if (Found < 0) and not SameText(Head, 'Self') then
    for var Variable in VariablesOf(Routine) do
      if SameText(FEntries[Variable].Name, 'this') or SameText(DisplayName(Variable, Routine), 'Self') then
      begin
        var SelfError: string;
        if Locate('Self.' + Text, AAddress, ARegisters, AAt, AType, SelfError) then
          Exit(True);
        AAt := 0;
        AType := -1;
        Break;
      end;
  if Found < 0 then
  begin
    var UnitOf := Routine;
    while (UnitOf >= 0) and (FEntries[UnitOf].Tag <> TagCompileUnit) do
      UnitOf := FEntries[UnitOf].Parent;
    for var Pass := 0 to 1 do
    begin
      for var Index := 0 to FEntries.Count - 1 do
      begin
        var Entry := FEntries[Index];
        if (Entry.Tag = TagVariable) and (Length(Entry.Location) > 0) and (Entry.Location[0] = $03) and SameText(Entry.Name, Head) and
          (Entry.Parent >= 0) and (FEntries[Entry.Parent].Tag = TagCompileUnit) and ((Pass = 1) or (Entry.Parent = UnitOf)) then
        begin
          Found := Index;
          Break;
        end;
      end;
      if Found >= 0 then
        Break;
    end;
  end;
  if Found < 0 then
  begin
    AError := 'unknown name ' + Head;
    Exit;
  end;
  var At: UInt64;
  if not AddressOf(Found, ARegisters, At) then
  begin
    AError := 'no address for ' + Head;
    Exit;
  end;
  var Current := TypeIndex(Found);
  { the fields and the elements }
  while Position <= Length(Text) do
  begin
    var Ch := Text[Position];
    if Ch = '.' then
    begin
      Inc(Position);
      var Field := '';
      while (Position <= Length(Text)) and CharInSet(Text[Position], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
      begin
        Field := Field + Text[Position];
        Inc(Position);
      end;
      var Kind := Resolved(Current);
      var Object_: UInt64 := 0;
      { an object: through its pointer }
      if (Kind >= 0) and (FEntries[Kind].Tag in [TagPointer, TagReference]) then
      begin
        var Target: UInt64;
        if not ReadUnsigned(At, 8, Target) or (Target = 0) then
        begin
          AError := 'nil';
          Exit;
        end;
        At := Target;
        Kind := Resolved(TypeIndex(Kind));
        if (Kind >= 0) and (FEntries[Kind].Tag = TagClass) then
          Object_ := Target;
      end;
      { the field, in the type or its ancestors }
      var MemberIndex := -1;
      var Base := 0;
      while (Kind >= 0) and not Member(Kind, Field, MemberIndex) do
      begin
        var Child := FEntries[Kind].FirstChild;
        var Next := -1;
        while Child >= 0 do
        begin
          if FEntries[Child].Tag = TagInheritance then
          begin
            Next := Resolved(TypeIndex(Child));
            Base := FEntries[Child].MemberOffset;
          end;
          Child := FEntries[Child].NextSibling;
        end;
        At := At + UInt64(Base);
        Kind := Next;
      end;
      { a published property a routine reads, in the class of the member found or one below it: not that member, which
        is an ancestor's property of the same name (TEdit.Text above TCustomWinControl.Text) }
      var Declarer: string;
      var Getter: UInt64;
      var GetterType, IndexValue: Integer;
      var Indexed: Boolean;
      if (Object_ <> 0) and GetterOf(Object_, Field, Declarer, Getter, GetterType, Indexed, IndexValue) and
        ((MemberIndex < 0) or InheritsFrom_(ClassNamed(Declarer), FEntries[Kind].Name)) then
      begin
        AError := Field + ' is read by a function: evaluate it with calls';
        Exit;
      end;
      if MemberIndex < 0 then
      begin
        AError := 'no field ' + Field;
        Exit;
      end;
      At := At + UInt64(FEntries[MemberIndex].MemberOffset);
      Current := TypeIndex(MemberIndex);
    end
    else if Ch = '[' then
    begin
      var Close := Pos(']', Text, Position);
      if Close = 0 then
      begin
        AError := 'no ]';
        Exit;
      end;
      var Wanted := StrToInt64Def(Trim(Copy(Text, Position + 1, Close - Position - 1)), Low(Int64));
      Position := Close + 1;
      var Kind := Resolved(Current);
      if (Wanted <> Low(Int64)) and IsDynamicArray(Current) then
      begin
        { through its pointer, from 0, within its length }
        var Data, High_: UInt64;
        if not ReadUnsigned(At, 8, Data) or (Data = 0) or not ReadUnsigned(Data - 8, 8, High_) or (Wanted < 0) or
          (Wanted > Int64(High_)) then
        begin
          AError := 'index out of range';
          Exit;
        end;
        At := Data;
        Kind := Resolved(TypeIndex(Kind));
      end;
      if (Wanted = Low(Int64)) or (Kind < 0) or (FEntries[Kind].Tag <> TagArray) then
      begin
        AError := 'not an array index';
        Exit;
      end;
      var Lower: Int64 := 0;
      var Child := FEntries[Kind].FirstChild;
      while Child >= 0 do
      begin
        if FEntries[Child].Tag = TagSubrange then
          Lower := FEntries[Child].LowerBound;
        Child := FEntries[Child].NextSibling;
      end;
      var Element := TypeIndex(Kind);
      var Stride := FEntries[Kind].Stride;
      if (Stride <= 0) and (Resolved(Element) >= 0) then
        Stride := FEntries[Resolved(Element)].ByteSize;
      At := At + UInt64((Wanted - Lower) * Stride);
      Current := Element;
    end
    else if Ch = ' ' then
      Inc(Position)
    else
    begin
      AError := 'unexpected ' + Ch;
      Exit;
    end;
  end;
  AAt := At;
  AType := Current;
  Result := True;
end;

function TDebugInfo.Evaluate(const AExpression: string; AAddress: UInt64; const ARegisters: TRegisters; out AVariable: TVariable;
  out AError: string): Boolean;
begin
  AVariable := Default(TVariable);
  AVariable.Name := Trim(AExpression);
  var At: UInt64;
  var Kind: Integer;
  Result := Locate(AExpression, AAddress, ARegisters, At, Kind, AError);
  if Result then
  begin
    AVariable.TypeName := TypeName(Kind);
    AVariable.Value := ValueText(Kind, At, 0);
    AVariable.Expression := AVariable.Name;
    AVariable.Expandable := HasMembers(Kind, At);
  end;
end;

function TDebugInfo.HasMembers(AType: Integer; AAddress: UInt64): Boolean;
begin
  Result := False;
  { strings are values, not arrays }
  var Named := AType;
  while (Named >= 0) and (FEntries[Named].Tag in [TagTypedef, TagConst, TagVolatile]) do
  begin
    var Upper := UpperCase(FEntries[Named].Name);
    if (Upper = 'ANSISTRING') or (Upper = 'UNICODESTRING') or (Upper = 'WIDESTRING') or (Upper = 'RAWBYTESTRING') or
      (Upper = 'UTF8STRING') or (Upper = 'STRING') or (Upper = 'VARIANT') or (Upper = 'OLEVARIANT') then
      Exit;
    Named := TypeIndex(Named);
  end;
  var Kind := Resolved(AType);
  if Kind < 0 then
    Exit;
  case FEntries[Kind].Tag of
    TagStructure, TagClass:
      Result := FEntries[Kind].FirstChild >= 0;
    TagArray:
      begin
        var Stride, Lower, Upper: Int64;
        ArrayShape(Kind, Stride, Lower, Upper);
        Result := Upper >= Lower;
      end;
    TagPointer:
      begin
        var Target: UInt64;
        if not ReadUnsigned(AAddress, 8, Target) or (Target = 0) then
          Exit;
        var Pointee := Resolved(TypeIndex(Kind));
        Result := IsDynamicArray(Kind) or ((Pointee >= 0) and (FEntries[Pointee].Tag = TagClass));
      end;
  end;
end;

function TDebugInfo.Members(const AExpression: string; AAddress: UInt64; const ARegisters: TRegisters; out AItems: TArray<TVariable>;
  out AError: string): Boolean;
var
  Items: TArray<TVariable>;
  Expression: string;

  procedure AddMember(AType: Integer; AAt: UInt64; const AName, AExpression_: string);
  begin
    var Item := Default(TVariable);
    Item.Name := AName;
    Item.Expression := AExpression_;
    Item.TypeName := TypeName(AType);
    Item.Value := ValueText(AType, AAt, 0);
    Item.Expandable := HasMembers(AType, AAt);
    Items := Items + [Item];
  end;

  procedure AddFields(AStructure: Integer; AAt: UInt64);
  begin
    var Child := FEntries[AStructure].FirstChild;
    while Child >= 0 do
    begin
      var Entry := FEntries[Child];
      if Entry.Tag = TagInheritance then
      begin
        var Base := Resolved(TypeIndex(Child));
        if (Base >= 0) and not SameText(FEntries[Base].Name, 'TObject') then
          AddFields(Base, AAt + UInt64(Entry.MemberOffset));
      end
      else if (Entry.Tag = TagMember) and (Entry.Name <> '') and not Entry.Name.StartsWith('_') and
        not IsFieldProperty(AStructure, Child) then
        AddMember(TypeIndex(Child), AAt + UInt64(Entry.MemberOffset), Spelled(Entry.Name), Expression + '.' + Spelled(Entry.Name));
      Child := Entry.NextSibling;
    end;
  end;

  procedure AddElements(AElement: Integer; AStride, ALower, ACount: Int64; AAt: UInt64);
  begin
    if AStride <= 0 then
      Exit;
    for var Index := 0 to Min(ACount, 100) - 1 do
      AddMember(AElement, AAt + UInt64(Index * AStride), '[' + IntToStr(ALower + Index) + ']',
        Expression + '[' + IntToStr(ALower + Index) + ']');
  end;

begin
  Items := nil;
  Expression := Trim(AExpression);
  var At: UInt64;
  var Kind: Integer;
  Result := Locate(AExpression, AAddress, ARegisters, At, Kind, AError);
  AItems := nil;
  if not Result then
    Exit;
  if HasMembers(Kind, At) then
  begin
    var Resolved_ := Resolved(Kind);
    var Entry := FEntries[Resolved_];
    case Entry.Tag of
      TagStructure, TagClass:
        AddFields(Resolved_, At);
      TagArray:
        begin
          var Stride, Lower, Upper: Int64;
          ArrayShape(Resolved_, Stride, Lower, Upper);
          AddElements(TypeIndex(Resolved_), Stride, Lower, Upper - Lower + 1, At);
        end;
      TagPointer:
        begin
          var Target: UInt64;
          ReadUnsigned(At, 8, Target);
          var Pointee := Resolved(TypeIndex(Resolved_));
          if IsDynamicArray(Resolved_) then
          begin
            var High_: UInt64;
            if ReadUnsigned(Target - 8, 8, High_) then
            begin
              var Stride, Lower, Upper: Int64;
              ArrayShape(Pointee, Stride, Lower, Upper);
              AddElements(TypeIndex(Pointee), Stride, 0, Int64(High_) + 1, Target);
            end;
          end
          else
          begin
            { a string list: its strings first }
            var Strings: TArray<string>;
            var Count: Int64;
            if StringListItems(Pointee, Target, Strings, Count) then
              for var Index := 0 to High(Strings) do
              begin
                var Item := Default(TVariable);
                Item.Name := '[' + IntToStr(Index) + ']';
                Item.Expression := Expression + '[' + IntToStr(Index) + ']';
                Item.TypeName := 'string';
                Item.Value := Strings[Index];
                Items := Items + [Item];
              end;
            AddFields(Pointee, Target);
          end;
        end;
    end;
  end;
  AItems := Items;
end;

function TDebugInfo.SizeOf_(AType: Integer): Integer;
begin
  Result := 4;
  var Kind := Resolved(AType);
  if Kind < 0 then
    Exit;
  if FEntries[Kind].Tag in [TagPointer, TagReference, TagClass, TagSubroutineType] then
    Exit(8);
  if FEntries[Kind].ByteSize in [1, 2, 4, 8] then
    Result := FEntries[Kind].ByteSize;
end;

function TDebugInfo.Assign(const AExpression, AValue: string; AAddress: UInt64; const ARegisters: TRegisters; out AError: string): Boolean;
begin
  Result := False;
  var At: UInt64;
  var Kind: Integer;
  if not Locate(AExpression, AAddress, ARegisters, At, Kind, AError) then
    Exit;
  var Base := Resolved(Kind);
  if (Base < 0) or not Assigned(FWrite) then
  begin
    AError := 'cannot change this';
    Exit;
  end;
  var Entry := FEntries[Base];
  var Text := Trim(AValue);
  var Size := Integer(Entry.ByteSize);
  var Raw: UInt64 := 0;
  if Entry.Tag = TagEnumeration then
  begin
    { an enumerator's name, or its number }
    var Found := False;
    var Child := Entry.FirstChild;
    while Child >= 0 do
    begin
      if (FEntries[Child].Tag = TagEnumerator) and SameText(FEntries[Child].Name, Text) then
      begin
        Raw := UInt64(FEntries[Child].ConstValue);
        Found := True;
      end;
      Child := FEntries[Child].NextSibling;
    end;
    if not Found and not TryStrToUInt64(Text, Raw) then
    begin
      AError := 'not a value of ' + TypeName(Kind);
      Exit;
    end;
    Size := Max(1, Size);
  end
  else if Entry.Tag <> TagBase then
  begin
    AError := 'cannot change a ' + TypeName(Kind);
    Exit;
  end
  else
    case Entry.Encoding of
      2:
        if SameText(Text, 'True') then Raw := 1
        else if SameText(Text, 'False') then Raw := 0
        else
        begin
          AError := 'not a Boolean';
          Exit;
        end;
      4:
        begin
          var Number: Double;
          if not TryStrToFloat(Text, Number) then
          begin
            AError := 'not a number';
            Exit;
          end;
          if Size = 4 then
          begin
            var Single_: Single := Number;
            Move(Single_, Raw, 4);
          end
          else
            Move(Number, Raw, 8);
        end;
      6, 8, 16:
        if (Length(Text) = 3) and (Text[1] = '''') and (Text[3] = '''') then
          Raw := Ord(Text[2])
        else if (Length(Text) > 1) and (Text[1] = '#') and TryStrToUInt64(Copy(Text, 2, MaxInt), Raw) then
        else
        begin
          AError := 'not a character';
          Exit;
        end;
    else
      begin
        var Number: Int64;
        if not TryStrToInt64(Text, Number) then
        begin
          AError := 'not an integer';
          Exit;
        end;
        Raw := UInt64(Number);
      end;
    end;
  if (Size <= 0) or (Size > 8) or not FWrite(At, @Raw, Size) then
  begin
    AError := 'cannot write';
    Exit;
  end;
  Result := True;
end;

function TDebugInfo.FieldAt(AType: Integer; const AName: string; out AMember: Integer; out AOffset: Int64): Boolean;
begin
  AOffset := 0;
  AMember := -1;
  if AType < 0 then
    Exit(False);
  if Member(AType, AName, AMember) then
  begin
    AOffset := FEntries[AMember].MemberOffset;
    Exit(True);
  end;
  Result := False;
  var Child := FEntries[AType].FirstChild;
  while Child >= 0 do
  begin
    if FEntries[Child].Tag = TagInheritance then
    begin
      var Inner: Int64;
      if FieldAt(Resolved(TypeIndex(Child)), AName, AMember, Inner) then
      begin
        AOffset := FEntries[Child].MemberOffset + Inner;
        Exit(True);
      end;
    end;
    Child := FEntries[Child].NextSibling;
  end;
end;

function TDebugInfo.InheritsFrom_(AClass: Integer; const AName: string): Boolean;
begin
  if AClass < 0 then
    Exit(False);
  if SameText(FEntries[AClass].Name, AName) then
    Exit(True);
  Result := False;
  var Child := FEntries[AClass].FirstChild;
  while Child >= 0 do
  begin
    if (FEntries[Child].Tag = TagInheritance) and InheritsFrom_(Resolved(TypeIndex(Child)), AName) then
      Exit(True);
    Child := FEntries[Child].NextSibling;
  end;
end;

function TDebugInfo.StringListItems(AClass: Integer; AAddress: UInt64; out AItems: TArray<string>; out ACount: Int64): Boolean;
begin
  AItems := nil;
  ACount := 0;
  Result := False;
  var ListField, CountField: Integer;
  var ListOffset, CountOffset: Int64;
  if not InheritsFrom_(AClass, 'TStringList') or not FieldAt(AClass, 'FLIST', ListField, ListOffset) or
    not FieldAt(AClass, 'FCOUNT', CountField, CountOffset) then
    Exit;
  { FList: a pointer to an array of (FString, FObject) }
  var ListType := Resolved(TypeIndex(ListField));
  if (ListType < 0) or (FEntries[ListType].Tag <> TagPointer) then
    Exit;
  var ArrayType := Resolved(TypeIndex(ListType));
  if (ArrayType < 0) or (FEntries[ArrayType].Tag <> TagArray) then
    Exit;
  var ItemType := Resolved(TypeIndex(ArrayType));
  var StringField: Integer;
  if not Member(ItemType, 'FSTRING', StringField) then
    Exit;
  var Count: UInt64;
  var ListAt: UInt64;
  if not ReadUnsigned(AAddress + UInt64(CountOffset), Max(1, Min(8, SizeOf_(TypeIndex(CountField)))), Count) or
    not ReadUnsigned(AAddress + UInt64(ListOffset), 8, ListAt) then
    Exit;
  var Stride, Lower, Upper: Int64;
  ArrayShape(ArrayType, Stride, Lower, Upper);
  if Stride <= 0 then
    Stride := 16;
  ACount := Int64(Count);
  if (ListAt = 0) or (ACount < 0) then
    ACount := 0;
  for var Index := 0 to Min(ACount, 100) - 1 do
    AItems := AItems + [ValueText(TypeIndex(StringField), ListAt + UInt64(Index * Stride) +
      UInt64(FEntries[StringField].MemberOffset), 1)];
  Result := True;
end;

function TDebugInfo.ObjectSummary(AClass: Integer; AAddress: UInt64): string;

  { an integer field's value as text; '' none }
  function IntegerField(AType: Integer; AAt: UInt64; const AName: string): string;
  begin
    var Field: Integer;
    var Offset: Int64;
    Result := '';
    if FieldAt(AType, AName, Field, Offset) then
    begin
      var Kind := Resolved(TypeIndex(Field));
      if (Kind >= 0) and (FEntries[Kind].Tag = TagBase) and (FEntries[Kind].Encoding in [5, 7, 13]) then
        Result := ValueText(TypeIndex(Field), AAt + UInt64(Offset), 1);
    end;
  end;

begin
  Result := '';
  var Strings: TArray<string>;
  var Count: Int64;
  if StringListItems(AClass, AAddress, Strings, Count) then
  begin
    Result := 'Count: ' + IntToStr(Count);
    if Strings <> nil then
      Result := Result + '; ' + string.Join(', ', Strings) + (if Count > Length(Strings) then ', ...' else '');
    Exit;
  end;
  { TFPList: its count; TList: its TFPList's }
  if InheritsFrom_(AClass, 'TFPList') then
    Exit(if IntegerField(AClass, AAddress, 'FCOUNT') <> '' then 'Count: ' + IntegerField(AClass, AAddress, 'FCOUNT') else '');
  if InheritsFrom_(AClass, 'TList') then
  begin
    var Field: Integer;
    var Offset: Int64;
    var Inner: UInt64;
    if FieldAt(AClass, 'FLIST', Field, Offset) and ReadUnsigned(AAddress + UInt64(Offset), 8, Inner) then
    begin
      if Inner = 0 then
        Exit('Count: 0');
      var InnerType := Resolved(TypeIndex(Field));
      if (InnerType >= 0) and (FEntries[InnerType].Tag = TagPointer) then
        InnerType := Resolved(TypeIndex(InnerType));
      var Counted := IntegerField(InnerType, Inner, 'FCOUNT');
      if Counted <> '' then
        Exit('Count: ' + Counted);
    end;
  end;
  { a component: its name }
  if InheritsFrom_(AClass, 'TComponent') then
  begin
    var Field: Integer;
    var Offset: Int64;
    if FieldAt(AClass, 'FNAME', Field, Offset) then
      Exit('Name: ' + ValueText(TypeIndex(Field), AAddress + UInt64(Offset), 1));
  end;
  { another counted one (a collection, a generic list): its count }
  var Counted := IntegerField(AClass, AAddress, 'FCOUNT');
  if Counted <> '' then
    Result := 'Count: ' + Counted;
end;

function TDebugInfo.VariantText(AAddress: UInt64): string;
const
  VarEmpty = 0; VarNull = 1; VarSmallint = 2; VarInteger = 3; VarSingle = 4; VarDouble = 5; VarCurrency = 6;
  VarDate = 7; VarOleStr = 8; VarDispatch = 9; VarError = 10; VarBoolean = 11; VarUnknown = 13; VarShortInt = 16;
  VarByte = 17; VarWord = 18; VarLongWord = 19; VarInt64 = 20; VarQWord = 21; VarString = $100; VarUString = $102;
  VarArray = $2000; VarByRef = $4000;
begin
  var Kind: UInt64;
  var At := AAddress + 8;
  if not ReadUnsigned(AAddress, 2, Kind) then
    Exit('?');
  if Kind and VarArray <> 0 then
    Exit('array');
  if Kind and VarByRef <> 0 then
  begin
    { the value elsewhere: its address in the data }
    if not ReadUnsigned(AAddress + 8, 8, At) then
      Exit('?');
    Kind := Kind and not VarByRef;
  end;
  var Raw: UInt64;
  if not ReadUnsigned(At, 8, Raw) then
    Exit('?');
  case Kind of
    VarEmpty:
      Result := 'Unassigned';
    VarNull:
      Result := 'Null';
    VarSmallint:
      Result := IntToStr(SmallInt(Raw and $FFFF));
    VarInteger, VarError:
      Result := IntToStr(Integer(Raw and $FFFFFFFF));
    VarSingle:
      begin
        var Single_: Single;
        Move(Raw, Single_, 4);
        Result := FloatToStr(Single_);
      end;
    VarDouble, VarDate:
      begin
        var Double_: Double;
        Move(Raw, Double_, 8);
        Result := FloatToStr(Double_);
      end;
    VarCurrency:
      Result := FloatToStr(Int64(Raw) / 10000);
    VarBoolean:
      Result := if Raw and $FFFF <> 0 then 'True' else 'False';
    VarShortInt:
      Result := IntToStr(ShortInt(Raw and $FF));
    VarByte:
      Result := IntToStr(Raw and $FF);
    VarWord:
      Result := IntToStr(Raw and $FFFF);
    VarLongWord:
      Result := IntToStr(Raw and $FFFFFFFF);
    VarInt64:
      Result := IntToStr(Int64(Raw));
    VarQWord:
      Result := UIntToStr(Raw);
    {$IFDEF MSWINDOWS}
    VarOleStr:
      begin
        { a BSTR: its byte length just before it }
        if Raw = 0 then
          Exit('''''');
        var Bytes: UInt64;
        if not ReadUnsigned(Raw - 4, 4, Bytes) then
          Exit('?');
        Result := Quoted(ReadText(Raw, 2, Int64(Bytes div 2)));
      end;
    {$ENDIF}
    { Linux has no BSTR: a WideString is laid out as a UnicodeString }
    VarString, {$IFDEF LINUX}VarOleStr,{$ENDIF} VarUString:
      begin
        if Raw = 0 then
          Exit('''''');
        var Size: UInt64;
        if not ReadUnsigned(Raw - 8, 8, Size) then
          Exit('?');
        Result := Quoted(ReadText(Raw, if Kind = VarString then 1 else 2, Int64(Size)));
      end;
    VarDispatch, VarUnknown:
      Result := if Raw = 0 then 'nil' else '$' + IntToHex(Raw, 16);
  else
    Result := '$' + IntToHex(Raw, 16) + ' (' + IntToStr(Kind) + ')';
  end;
end;

end.
