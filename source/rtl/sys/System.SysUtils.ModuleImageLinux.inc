{ Linux: a module is an ELF shared library. Adapted from the toolchain's rtl/unix/sysutilspkg.inc. A package exports the
  tables a Windows package does: INITFINAL, THREADVARLIST_$<unit>, FPC_RESOURCESTRINGTABLES and FPC_RESSTRINITTABLES. }

const
  { <elf.h> }
  ELF_PT_LOAD = 1;
  ELF_DT_NULL = 0;
  ELF_DT_NEEDED = 1;
  ELF_DT_STRTAB = 5;
  ELF_DT_SYMTAB = 6;
  ELF_DT_GNU_HASH = $6ffffef5;
  MS_ASYNC = 1;

type
  TElfDyn = record
    Tag : Int64;
    Value : QWord;
  end;
  PElfDyn = ^TElfDyn;
  TElfSym = record
    Name : LongWord;
    Info, Other : Byte;
    SectionIndex : Word;
    Value, Size : QWord;
  end;
  PElfSym = ^TElfSym;
  TElfHeader = record
    Ident : array[0..15] of Byte;
    ObjType, Machine : Word;
    Version : LongWord;
    Entry, ProgramOffset, SectionOffset : QWord;
    Flags : LongWord;
    HeaderSize, ProgramEntrySize, ProgramCount : Word;
  end;
  PElfHeader = ^TElfHeader;
  TElfProgramHeader = record
    SegmentType, Flags : LongWord;
    Offset, VirtualAddress, PhysicalAddress, FileSize, MemorySize, Align : QWord;
  end;
  PElfProgramHeader = ^TElfProgramHeader;

  { what a module's dynamic section names }
  TElfTables = record
    Map : plink_map;
    Symbols : PElfSym;
    Strings : PAnsiChar;
    Hash : PLongWord;
  end;

function msync(Address: Pointer; Len: SizeUInt; Flags: LongInt): LongInt; cdecl; external 'c' name 'msync';

{ why the loader refused; it says the name of the library or the symbol that is missing }
function LoaderError: string;
  var
    text : PAnsiChar;
  begin
    text:=dlerror();
    if text=nil then
      Result:=''
    else
      Result:=string(AnsiString(text));
  end;


{ what the loader keeps of a module; 0 is the program, as for FindResource }
function LinkMapOf(Module: HMODULE): plink_map;
  var
    handle : Pointer;
  begin
    Result:=nil;
    if Module=0 then
      begin
        handle:=dlopen(nil,RTLD_NOW);
        dlinfo(handle,RTLD_DI_LINKMAP,@Result);
        dlclose(handle);
      end
    else if dlinfo(Pointer(Module),RTLD_DI_LINKMAP,@Result)<>0 then
      Result:=nil;
    if Result=nil then
      raise EPackageError.CreateFmt('%x is not the handle of a loaded library',[PtrUInt(Module)]);
  end;


{ the image of a shared library: from its base to the end of its last segment }
procedure GetModuleImage(Module: HMODULE; out Low, High: PByte);
  var
    header : PElfHeader;
    segment : PElfProgramHeader;
    i : SizeInt;
    last : QWord;
  begin
    Low:=PByte(LinkMapOf(Module)^.l_addr);
    header:=PElfHeader(Low);
    last:=0;
    for i:=0 to header^.ProgramCount-1 do
      begin
        segment:=PElfProgramHeader(Low+header^.ProgramOffset+i*header^.ProgramEntrySize);
        if (segment^.SegmentType=ELF_PT_LOAD) and (segment^.VirtualAddress+segment^.MemorySize>last) then
          last:=segment^.VirtualAddress+segment^.MemorySize;
      end;
    High:=Low+last;
  end;


{ A symbol Module itself defines, as Windows' function of this name finds: dlsym searches what the library requires
  too, and every package requires one that has the same table names. }
function GetProcAddress(Module: HMODULE; Name: PAnsiChar): Pointer;
  var
    low,high : PByte;
  begin
    Result:=dlsym(Pointer(Module),Name);
    if Result=nil then
      Exit;
    GetModuleImage(Module,low,high);
    if (PByte(Result)<low) or (PByte(Result)>=high) then
      Result:=nil;
  end;


function GetPkgInitFinalTable(Module: HMODULE): PPkgInitFinalTable;
  begin
    Result:=PPkgInitFinalTable(GetProcAddress(Module,'INITFINAL'));
    if Result=nil then
      raise EPackageError.CreateFmt('Module %s does not export INITFINAL - not a package',[GetModuleName(Module)]);
  end;


function ReadElfTables(Module: HMODULE): TElfTables;
  var
    map : plink_map;
    entry : PElfDyn;

  { the loader stores absolute addresses in most of the dynamic section, not in all }
  function Address(Value: QWord): PByte;
    begin
      if Value<PtrUInt(map^.l_addr) then
        Value:=Value+PtrUInt(map^.l_addr);
      Address:=PByte(PtrUInt(Value));
    end;

  begin
    Result:=Default(TElfTables);
    map:=LinkMapOf(Module);
    Result.Map:=map;
    entry:=PElfDyn(map^.l_ld);
    while entry^.Tag<>ELF_DT_NULL do
      begin
        case entry^.Tag of
          ELF_DT_SYMTAB: Result.Symbols:=PElfSym(Address(entry^.Value));
          ELF_DT_STRTAB: Result.Strings:=PAnsiChar(Address(entry^.Value));
          ELF_DT_GNU_HASH: Result.Hash:=PLongWord(Address(entry^.Value));
        end;
        Inc(entry);
      end;
  end;


{ The threadvars of Module's units get their place in the threads' blocks: every unit that has some exports its list as
  THREADVARLIST_$<unit>. The names are read from the library's dynamic symbol table. }
procedure RegisterModuleThreadvars(Module: HMODULE);
  const
    ListPrefix : PAnsiChar = 'THREADVARLIST_$';
    ListPrefixLength = 15;
  type
    { System's ltvInitEntry: where the variable's offset is kept, and its size }
    PThreadvarEntry = ^TThreadvarEntry;
    TThreadvarEntry = record
      Offset : PLongWord;
      Size : LongInt;
    end;
  var
    tables : TElfTables;
    name : PAnsiChar;
    buckets,chains : PLongWord;
    bucketCount,first,last,count,i : LongWord;
    table : PThreadvarEntry;
  begin
    tables:=ReadElfTables(Module);
    if (tables.Symbols=nil) or (tables.Strings=nil) or (tables.Hash=nil) then
      raise EPackageError.CreateFmt('%s has no GNU symbol hash table',[GetModuleName(Module)]);
    { the table tells the number of symbols by the end of its last chain }
    bucketCount:=tables.Hash[0];
    first:=tables.Hash[1];
    buckets:=tables.Hash+4+2*tables.Hash[2];
    chains:=buckets+bucketCount;
    last:=0;
    if bucketCount>0 then
      for i:=0 to bucketCount-1 do
        if buckets[i]>last then
          last:=buckets[i];
    if last<first then
      Exit;
    while (chains[last-first] and 1)=0 do
      Inc(last);
    count:=last+1;
    for i:=first to count-1 do
      begin
        if tables.Symbols[i].SectionIndex=0 then
          Continue;
        name:=tables.Strings+tables.Symbols[i].Name;
        if (name^<>'T') or (StrLComp(name,ListPrefix,ListPrefixLength)<>0) then
          Continue;
        table:=PThreadvarEntry(PByte(tables.Map^.l_addr)+tables.Symbols[i].Value);
        { no variable in it, or placed already }
        if (table^.Offset=nil) or (table^.Offset^<>0) then
          Continue;
        if not RegisterUnitThreadvars(table) then
          raise EPackageError.CreateFmt('No room left for the thread variables of %s (%s)',
            [ExtractFileName(GetModuleName(Module)),string(AnsiString(name+ListPrefixLength))]);
      end;
  end;


{ the exit procedures a going module added (AddExitProc) run now, as its end }
procedure RunModuleExitProcs(Module: HMODULE);
  var
    low,high : PByte;
  begin
    GetModuleImage(Module,low,high);
    RunExitProcsIn(low,high);
  end;
