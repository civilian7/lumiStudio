{
    This file is part of the Free Pascal run time library.
    Copyright (c) 2008 by Peter Vreman

    Executable file reading functions

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}
{
  This unit should not be compiled in objfpc mode, since this would make it
  dependent on objpas unit.
}

{ Disable checks of pointers explicitly,
  as we are dealing here with special pointer that
  might be seen as invalid by heaptrc unit CheckPointer function }

{$checkpointer off}
{$modeswitch out}
unit System.Internal.ExeInfo;
interface

{$S-}

type
  TExeProcessAddress = ptruint;
  TExeOffset = ptruint;
  TExeFile=record
    f : file;
    // cached filesize
    size      : int64;
    isopen    : boolean;
    nsects    : longint;
    sechdrofs,
    secstrofs : TExeOffset;
    processaddress : TExeProcessAddress;
    FunctionRelative: boolean;
    // Offset of the binary image forming permanent offset to all retrieved values
    ImgOffset: TExeOffset;
    filename  : shortstring;
  end;

function OpenExeFile(var e:TExeFile;const fn:shortstring):boolean;
function FindExeSection(var e:TExeFile;const secname:shortstring;var secofs,seclen:longint):boolean;
{ Raw DWARF data location; unpacked=-1 for ordinary sections. }
function FindDebugSection(var e:TExeFile;const secname:shortstring;var secofs,seclen,unpacked:longint):boolean;

function CloseExeFile(var e:TExeFile):boolean;
function ReadDebugLink(var e:TExeFile;var dbgfn:ansistring):boolean; overload;
function ReadDebugLink(var e:TExeFile;var dbgfn:shortstring):boolean; overload;

procedure GetModuleByAddr(addr: pointer; var baseaddr: pointer; var filename: ansistring);

implementation

uses
  System.Internal.Strings{$IFDEF MSWINDOWS},System.Internal.WinRtl{$ENDIF}; { the platform: winrtl, not FPC's windows unit }

function ReadDebugLink(var e:TExeFile;var dbgfn:shortstring):boolean;

var
  fn : ansistring;

begin
  ReadDebugLink:=ReadDebugLink(e,fn);
  if ReadDebugLink then
    if (length(fn)<256) then
      dbgfn:=fn
    else
      ReadDebugLink:=False;
end;



{$IFDEF MSWINDOWS}
  var
    Tmm: TMemoryBasicInformation;
    TST: array[0..Max_Path] of WideChar;
  procedure GetModuleByAddr(addr: pointer; var baseaddr: pointer; var filename: ansistring);
    begin
      baseaddr:=nil;
      if VirtualQuery(addr, @Tmm, SizeOf(Tmm))<>sizeof(Tmm) then
        filename:=ParamStr(0)
      else
        begin
          baseaddr:=Tmm.AllocationBase;
          TST[0]:= #0;
          if baseaddr <> nil then
            begin
              GetModuleFileName(THandle(Tmm.AllocationBase), TST, Length(TST));
              filename:= String(PWideChar(@TST));
            end;
        end;
    end;
{$ELSE}
type
  { Dl_info }
  TAddressInfo = record
    FileName: PAnsiChar;
    Base: Pointer;
    SymbolName: PAnsiChar;
    SymbolAddress: Pointer;
  end;

function dladdr(Address: Pointer; out Info: TAddressInfo): LongInt; cdecl; external 'dl' name 'dladdr';

  { dladdr may retain the name passed to exec/dlopen. Resolve its mapped
    image before returning a relative name to a caller that changed cwd. }
  function MappedModuleName(Addr: Pointer): AnsiString;
    var
      Maps: Text;
      Line: AnsiString;
      First, Limit: PtrUInt;
      I, J, Field, Error: SizeInt;
    begin
      MappedModuleName:='';
      {$push}{$I-}
      Assign(Maps,'/proc/self/maps');
      Reset(Maps);
      if IOResult<>0 then
        exit;
      while not EOF(Maps) do
        begin
          ReadLn(Maps,Line);
          if IOResult<>0 then
            break;
          I:=Pos('-',Line);
          J:=Pos(' ',Line);
          if (I=0) or (J<=I) then
            continue;
          Val('$'+Copy(Line,1,I-1),First,Error);
          if Error<>0 then
            continue;
          Val('$'+Copy(Line,I+1,J-I-1),Limit,Error);
          if (Error<>0) or (PtrUInt(Addr)<First) or (PtrUInt(Addr)>=Limit) then
            continue;
          I:=1;
          for Field:=1 to 5 do
            begin
              while (I<=Length(Line)) and (Line[I]<>' ') do
                inc(I);
              while (I<=Length(Line)) and (Line[I]=' ') do
                inc(I);
            end;
          if (I<=Length(Line)) and (Line[I]='/') then
            MappedModuleName:=Copy(Line,I,Length(Line)-I+1);
          break;
        end;
      Close(Maps);
      Error:=IOResult;
      {$pop}
    end;

  procedure GetModuleByAddr(addr: pointer; var baseaddr: pointer; var filename: ansistring);
    var
      Info: TAddressInfo;
    begin
      baseaddr:=nil;
      filename:=ParamStr(0);
      if dladdr(addr,Info)=0 then
        exit;
      baseaddr:=Info.Base;
      filename:=Info.FileName;
      if (filename<>'') and (filename[1]<>'/') then
        filename:=MappedModuleName(addr);
    end;
{$ENDIF}


{****************************************************************************
                             Executable Loaders
****************************************************************************}






{$IFDEF MSWINDOWS}
  {$define PE32PLUS}
{$ELSE}
  {$define ELF64}
{$ENDIF}




{****************************************************************************
                              DOS Stub
****************************************************************************}

{$if defined(EMX) or defined(PE32) or defined(PE32PLUS) or defined(GO32V2) or defined(MSDOS)}
type
  tdosheader = packed record
     e_magic : word;
     e_cblp : word;
     e_cp : word;
     e_crlc : word;
     e_cparhdr : word;
     e_minalloc : word;
     e_maxalloc : word;
     e_ss : word;
     e_sp : word;
     e_csum : word;
     e_ip : word;
     e_cs : word;
     e_lfarlc : word;
     e_ovno : word;
     e_res : array[0..3] of word;
     e_oemid : word;
     e_oeminfo : word;
     e_res2 : array[0..9] of word;
     e_lfanew : longint;
  end;
{$endif EMX or PE32 or PE32PLUS or GO32v2}


{****************************************************************************
                                  NLM
****************************************************************************}

{$ifdef netware}

function getByte(var f:file):byte;
  begin
    BlockRead (f,getByte,1);
  end;

  procedure Skip (var f:file; bytes : longint);
  var i : longint;
  begin
    for i := 1 to bytes do getbyte(f);
  end;

  function get0String (var f:file) : shortstring;
  var c : AnsiChar;
  begin
    get0String := '';
    c := AnsiChar (getbyte(f));
    while (c <> #0) do
    begin
      get0String := get0String + c;
      c := AnsiChar (getbyte(f));
    end;
  end;

  function getint32 (var f:file): longint;
  begin
    blockread (F, getint32, 4);
  end;


const SIZE_OF_NLM_INTERNAL_FIXED_HEADER = 130;
      SIZE_OF_NLM_INTERNAL_VERSION_HEADER = 32;
      SIZE_OF_NLM_INTERNAL_EXTENDED_HEADER = 124;

function openNetwareNLM(var e:TExeFile):boolean;
var valid : boolean;
    name  : shortstring;
    hdrLength,
    dataOffset,
    dataLength : longint;


  function getLString : ShortString;
  var Res:Shortstring;
  begin
    blockread (e.F, res, 1);
    if length (res) > 0 THEN
      blockread (e.F, res[1], length (res));
    getbyte(e.f);
    getLString := res;
  end;

  function getFixString (Len : byte) : shortstring;
  var i : byte;
  begin
    getFixString := '';
    for I := 1 to Len do
      getFixString := getFixString + AnsiChar (getbyte(e.f));
  end;


  function getword : word;
  begin
    blockread (e.F, getword, 2);
  end;



begin
  e.sechdrofs := 0;
  openNetwareNLM:=false;

  // read and check header
  Skip (e.f,SIZE_OF_NLM_INTERNAL_FIXED_HEADER);
  getLString;  // NLM Description
  getInt32(e.f);    // Stacksize
  getInt32(e.f);    // Reserved
  skip(e.f,5);     // old Thread Name
  getLString;  // Screen Name
  getLString;  // Thread Name
  hdrLength := -1;
  dataOffset := -1;
  dataLength := -1;
  valid := true;
  repeat
    name := getFixString (8);
    if (name = 'VeRsIoN#') then
    begin
      Skip (e.f,SIZE_OF_NLM_INTERNAL_VERSION_HEADER-8);
    end else
    if (name = 'CoPyRiGh') then
    begin
      getword;     // T=
      getLString;  // Copyright String
    end else
    if (name = 'MeSsAgEs') then
    begin
      skip (e.f,SIZE_OF_NLM_INTERNAL_EXTENDED_HEADER - 8);
    end else
    if (name = 'CuStHeAd') then
    begin
      hdrLength := getInt32(e.f);
      dataOffset := getInt32(e.f);
      dataLength := getInt32(e.f);
      Skip (e.f,8); // dateStamp
      Valid := false;
    end else
      Valid := false;
  until not valid;
  if (hdrLength = -1) or (dataOffset = -1) or (dataLength = -1) then
    exit;

  Seek (e.F, dataOffset);
  e.sechdrofs := dataOffset;
  openNetwareNLM := (e.sechdrofs > 0);
end;

function FindSectionNetwareNLM(var e:TExeFile;const asecname:shortstring;var secofs,seclen:longint):boolean;
var name : shortstring;
    alignAmount : longint;
begin
  seek(e.f,e.sechdrofs);
    (* The format of the section information is:
       null terminated section name
       zeroes to adjust to 4 byte boundary
       4 byte section data file pointer
       4 byte section size *)
  Repeat
    Name := Get0String(e.f);
    alignAmount := 4 - ((length (Name) + 1) MOD 4);
    Skip (e.f,AlignAmount);
    if (Name = asecname) then
    begin
      secOfs := getInt32(e.f);
      secLen := getInt32(e.f);
    end else
      Skip(e.f,8);
  until (Name = '') or (Name = asecname);
  FindSectionNetwareNLM := (Name=asecname);
end;

{$endif}


{****************************************************************************
                               COFF
****************************************************************************}

{$if defined(PE32) or defined(PE32PLUS) or defined(GO32V2)}
type
  tcoffsechdr=packed record
    name     : array[0..7] of ansichar;
    vsize    : longint;
    rvaofs   : longint;
    datalen  : longint;
    datapos  : longint;
    relocpos : longint;
    lineno1  : longint;
    nrelocs  : word;
    lineno2  : word;
    flags    : longint;
  end;
  coffsymbol=packed record
    name    : array[0..3] of ansichar; { real is [0..7], which overlaps the strofs ! }
    strofs  : longint;
    value   : longint;
    section : smallint;
    empty   : word;
    typ     : byte;
    aux     : byte;
  end;

function FindSectionCoff(var e:TExeFile;const asecname:shortstring;var secofs,seclen:longint):boolean;
var
  i : longint;
  sechdr     : tcoffsechdr;
  secname    : shortstring;
  secnamebuf : array[0..255] of ansichar;
  code,
  oldofs,
  bufsize    : longint;
  strofs     : cardinal;
begin
  FindSectionCoff:=false;
  { read section info }
  seek(e.f,e.sechdrofs);
  for i:=1 to e.nsects do
   begin
     blockread(e.f,sechdr,sizeof(sechdr),bufsize);
     move(sechdr.name,secnamebuf,8);
     secnamebuf[8]:=#0;
     secname:=strpas(secnamebuf);
     if secname[1]='/' then
       begin
         Val(Copy(secname,2,8),strofs,code);
         if code=0 then
           begin
             fillchar(secnamebuf,sizeof(secnamebuf),0);
             oldofs:=filepos(e.f);
             seek(e.f,e.secstrofs+strofs);
             blockread(e.f,secnamebuf,sizeof(secnamebuf),bufsize);
             seek(e.f,oldofs);
             secname:=strpas(secnamebuf);
           end
         else
           secname:='';
       end;
     if asecname=secname then
       begin
         secofs:=cardinal(sechdr.datapos) + E.ImgOffset;
         { In PECOFF, datalen includes file padding up to the next section.
           vsize is the actual payload size if it does not exceed datalen,
           otherwise it is .bss (or alike) section that we should ignore.  }
         if sechdr.vsize<=sechdr.datalen then
           seclen:=sechdr.vsize
         else
           exit;
         FindSectionCoff:=true;
         exit;
       end;
   end;
end;
{$endif PE32 or PE32PLUS or GO32V2}




{$ifdef PE32}
function OpenPeCoff(var e:TExeFile):boolean;
type
  tpeheader = packed record
     PEMagic : longint;
     Machine : word;
     NumberOfSections : word;
     TimeDateStamp : longint;
     PointerToSymbolTable : longint;
     NumberOfSymbols : longint;
     SizeOfOptionalHeader : word;
     Characteristics : word;
     Magic : word;
     MajorLinkerVersion : byte;
     MinorLinkerVersion : byte;
     SizeOfCode : longint;
     SizeOfInitializedData : longint;
     SizeOfUninitializedData : longint;
     AddressOfEntryPoint : longint;
     BaseOfCode : longint;
     BaseOfData : longint;
     ImageBase : longint;
     SectionAlignment : longint;
     FileAlignment : longint;
     MajorOperatingSystemVersion : word;
     MinorOperatingSystemVersion : word;
     MajorImageVersion : word;
     MinorImageVersion : word;
     MajorSubsystemVersion : word;
     MinorSubsystemVersion : word;
     Reserved1 : longint;
     SizeOfImage : longint;
     SizeOfHeaders : longint;
     CheckSum : longint;
     Subsystem : word;
     DllCharacteristics : word;
     SizeOfStackReserve : longint;
     SizeOfStackCommit : longint;
     SizeOfHeapReserve : longint;
     SizeOfHeapCommit : longint;
     LoaderFlags : longint;
     NumberOfRvaAndSizes : longint;
     DataDirectory : array[1..$80] of byte;
  end;
var
  dosheader  : tdosheader;
  peheader   : tpeheader;
begin
  OpenPeCoff:=false;
  { read and check header }
  if e.size<sizeof(dosheader) then
    exit;
  blockread(e.f,dosheader,sizeof(tdosheader));
  seek(e.f,dosheader.e_lfanew);
  blockread(e.f,peheader,sizeof(tpeheader));
  if peheader.pemagic<>$4550 then
    exit;
  e.sechdrofs:=filepos(e.f);
  e.nsects:=peheader.NumberOfSections;
  e.secstrofs:=peheader.PointerToSymbolTable+peheader.NumberOfSymbols*sizeof(coffsymbol);
  if e.secstrofs>e.size then
    exit;
  e.processaddress:=peheader.ImageBase;
  OpenPeCoff:=true;
end;
{$endif PE32}


{$ifdef PE32PLUS}
function OpenPePlusCoff(var e:TExeFile):boolean;
type
  tpeheader = packed record
     PEMagic : longint;
     Machine : word;
     NumberOfSections : word;
     TimeDateStamp : longint;
     PointerToSymbolTable : longint;
     NumberOfSymbols : longint;
     SizeOfOptionalHeader : word;
     Characteristics : word;
     Magic : word;
     MajorLinkerVersion : byte;
     MinorLinkerVersion : byte;
     SizeOfCode : longint;
     SizeOfInitializedData : longint;
     SizeOfUninitializedData : longint;
     AddressOfEntryPoint : longint;
     BaseOfCode : longint;
     ImageBase : qword;
     SectionAlignment : longint;
     FileAlignment : longint;
     MajorOperatingSystemVersion : word;
     MinorOperatingSystemVersion : word;
     MajorImageVersion : word;
     MinorImageVersion : word;
     MajorSubsystemVersion : word;
     MinorSubsystemVersion : word;
     Reserved1 : longint;
     SizeOfImage : longint;
     SizeOfHeaders : longint;
     CheckSum : longint;
     Subsystem : word;
     DllCharacteristics : word;
     SizeOfStackReserve : qword;
     SizeOfStackCommit : qword;
     SizeOfHeapReserve : qword;
     SizeOfHeapCommit : qword;
     LoaderFlags : longint;
     NumberOfRvaAndSizes : longint;
     DataDirectory : array[1..$80] of byte;
  end;
var
  dosheader  : tdosheader;
  peheader   : tpeheader;
begin
  OpenPePlusCoff:=false;
  { read and check header }
  if E.Size<sizeof(dosheader) then
   exit;
  blockread(E.F,dosheader,sizeof(tdosheader));
  seek(E.F,dosheader.e_lfanew);
  blockread(E.F,peheader,sizeof(tpeheader));
  if peheader.pemagic<>$4550 then
   exit;
  e.sechdrofs:=filepos(e.f);
  e.nsects:=peheader.NumberOfSections;
  e.secstrofs:=peheader.PointerToSymbolTable+peheader.NumberOfSymbols*sizeof(coffsymbol);
  { a packed program's header still tells where its symbol table was: no long section names then }
  if e.secstrofs>e.size then
    e.secstrofs:=e.size;
  e.processaddress:=peheader.ImageBase;
  OpenPePlusCoff:=true;
end;
{$endif PE32PLUS}


{****************************************************************************
                                 AOUT
****************************************************************************}

{$IFDEF EMX}
type
  TEmxHeader = packed record
     Version: array [1..16] of AnsiChar;
     Bound: word;
     AoutOfs: longint;
     Options: array [1..42] of AnsiChar;
  end;

  TAoutHeader = packed record
     Magic: word;
     Machine: byte;
     Flags: byte;
     TextSize: longint;
     DataSize: longint;
     BssSize: longint;
     SymbSize: longint;
     EntryPoint: longint;
     TextRelocSize: longint;
     DataRelocSize: longint;
  end;

const
 PageSizeFill = $FFF;

var
 DosHeader: TDosHeader;
 EmxHeader: TEmxHeader;
 AoutHeader: TAoutHeader;
 StabOfs: PtrUInt;
 S4: string [4];

function OpenEMXaout (var E: TExeFile): boolean;
begin
 OpenEMXaout := false;
{ GDB after 4.18 uses offset to function begin
  in text section but OS/2 version still uses 4.16 PM }
 E.FunctionRelative := false;
{ read and check header }
 if E.Size > SizeOf (DosHeader) then
 begin
  BlockRead (E.F, DosHeader, SizeOf (TDosHeader));
{$IFDEF DEBUG_LINEINFO}
  WriteLn (StdErr, 'DosHeader.E_CParHdr = ', DosHeader.E_cParHdr);
{$ENDIF DEBUG_LINEINFO}
  if E.Size > DosHeader.e_cparhdr shl 4 + SizeOf (TEmxHeader) then
  begin
   Seek (E.F, DosHeader.e_cparhdr shl 4);
   BlockRead (E.F, EmxHeader, SizeOf (TEmxHeader));
  S4 [0] := #4;
  Move (EmxHeader.Version, S4 [1], 4);
   if (S4 = 'emx ') and
                       (E.Size > EmxHeader.AoutOfs + SizeOf (TAoutHeader)) then
   begin
{$IFDEF DEBUG_LINEINFO}
    WriteLn (StdErr, 'EmxHeader.AoutOfs = ', EmxHeader.AoutOfs, '/', HexStr (pointer (EmxHeader.AoutOfs)));
{$ENDIF DEBUG_LINEINFO}
    Seek (E.F, EmxHeader.AoutOfs);
    BlockRead (E.F, AoutHeader, SizeOf (TAoutHeader));
{$IFDEF DEBUG_LINEINFO}
    WriteLn (StdErr, 'AoutHeader.Magic = ', AoutHeader.Magic);
{$ENDIF DEBUG_LINEINFO}
{    if AOutHeader.Magic = $10B then}
    StabOfs := (EmxHeader.AoutOfs or PageSizeFill) + 1
                 + AoutHeader.TextSize
                 + AoutHeader.DataSize
                 + AoutHeader.TextRelocSize
                 + AoutHeader.DataRelocSize;
{$IFDEF DEBUG_LINEINFO}
    WriteLn (StdErr, 'AoutHeader.TextSize = ', AoutHeader.TextSize, '/', HexStr (pointer (AoutHeader.TextSize)));
    WriteLn (StdErr, 'AoutHeader.DataSize = ', AoutHeader.DataSize, '/', HexStr (pointer (AoutHeader.DataSize)));
    WriteLn (StdErr, 'AoutHeader.TextRelocSize = ', AoutHeader.TextRelocSize, '/', HexStr (pointer (AoutHeader.TextRelocSize)));
    WriteLn (StdErr, 'AoutHeader.DataRelocSize = ', AoutHeader.DataRelocSize, '/', HexStr (pointer (AoutHeader.DataRelocSize)));
    WriteLn (StdErr, 'AoutHeader.SymbSize = ', AoutHeader.SymbSize, '/', HexStr (pointer (AoutHeader.SymbSize)));
    WriteLn (StdErr, 'StabOfs = ', StabOfs, '/', HexStr (pointer (StabOfs)));
{$ENDIF DEBUG_LINEINFO}
    if E.Size > StabOfs + AoutHeader.SymbSize then
     OpenEMXaout := true;
   end;
  end;
 end;
end;


function FindSectionEMXaout (var E: TExeFile; const ASecName: shortstring;
                                         var SecOfs, SecLen: longint): boolean;
begin
 FindSectionEMXaout := false;
 if ASecName = '.stab' then
 begin
  SecOfs := StabOfs;
  SecLen := AoutHeader.SymbSize;
  FindSectionEMXaout := true;
 end else
 if ASecName = '.stabstr' then
 begin
  SecOfs := StabOfs + AoutHeader.SymbSize;
  SecLen := E.Size - Pred (SecOfs);
  FindSectionEMXaout := true;
 end;
end;
{$ENDIF EMX}


{****************************************************************************
                                 ELF
****************************************************************************}

{$if defined(ELF32)}
type
  telfheader=packed record
      magic0123         : longint;
      file_class        : byte;
      data_encoding     : byte;
      file_version      : byte;
      padding           : array[$07..$0f] of byte;
      e_type            : word;
      e_machine         : word;
      e_version         : longword;
      e_entry           : longword;                  // entrypoint
      e_phoff           : longword;                  // program header offset
      e_shoff           : longword;                  // sections header offset
      e_flags           : longword;
      e_ehsize          : word;             // elf header size in bytes
      e_phentsize       : word;             // size of an entry in the program header array
      e_phnum           : word;             // 0..e_phnum-1 of entrys
      e_shentsize       : word;             // size of an entry in sections header array
      e_shnum           : word;             // 0..e_shnum-1 of entrys
      e_shstrndx        : word;             // index of string section header
  end;
  telfsechdr=packed record
      sh_name           : longword;
      sh_type           : longword;
      sh_flags          : longword;
      sh_addr           : longword;
      sh_offset         : longword;
      sh_size           : longword;
      sh_link           : longword;
      sh_info           : longword;
      sh_addralign      : longword;
      sh_entsize        : longword;
    end;
  telfproghdr=packed record
    p_type            : longword;
    p_offset          : longword;
    p_vaddr           : longword;
    p_paddr           : longword;
    p_filesz          : longword;
    p_memsz           : longword;
    p_flags           : longword;
    p_align           : longword;
  end;
{$endif ELF32}
{$ifdef ELF64}
type
  telfheader=packed record
      magic0123         : longint;
      file_class        : byte;
      data_encoding     : byte;
      file_version      : byte;
      padding           : array[$07..$0f] of byte;
      e_type            : word;
      e_machine         : word;
      e_version         : longword;
      e_entry           : int64;                  // entrypoint
      e_phoff           : int64;                  // program header offset
      e_shoff           : int64;                  // sections header offset
      e_flags           : longword;
      e_ehsize          : word;             // elf header size in bytes
      e_phentsize       : word;             // size of an entry in the program header array
      e_phnum           : word;             // 0..e_phnum-1 of entrys
      e_shentsize       : word;             // size of an entry in sections header array
      e_shnum           : word;             // 0..e_shnum-1 of entrys
      e_shstrndx        : word;             // index of string section header
  end;
type
  telfsechdr=packed record
      sh_name           : longword;
      sh_type           : longword;
      sh_flags          : int64;
      sh_addr           : int64;
      sh_offset         : int64;
      sh_size           : int64;
      sh_link           : longword;
      sh_info           : longword;
      sh_addralign      : int64;
      sh_entsize        : int64;
    end;

  telfproghdr=packed record
    p_type            : longword;
    p_flags           : longword;
    p_offset          : qword;
    p_vaddr           : qword;
    p_paddr           : qword;
    p_filesz          : qword;
    p_memsz           : qword;
    p_align           : qword;
  end;
{$endif ELF64}


{$if defined(ELF32) or defined(ELF64)}

{$ifdef FIND_BASEADDR_ELF}
var
  LocalJmpBuf : Jmp_Buf;
procedure LocalError;
begin
  Longjmp(LocalJmpBuf,1);
end;

procedure GetExeInMemoryBaseAddr(addr : pointer; var BaseAddr : pointer;
                                 var filename : ansistring);
type
  AT_HDR = record
    typ : ptruint;
    value : ptruint;
  end;
  P_AT_HDR = ^AT_HDR;

{ Values taken from /usr/include/linux/auxvec.h }
const
  AT_HDR_COUNT = 5;{ AT_PHNUM }
  AT_HDR_SIZE = 4; { AT_PHENT }
  AT_HDR_Addr = 3; { AT_PHDR }
  AT_HDR_PageSize = 6; {AT_PAGESZ }
  AT_EXE_FN = 31;  {AT_EXECFN }
  max_elf_attempt = 256; { limit the number of pages checked for ELF prefix }
var
  pc : PPAnsiChar;
  pat_hdr : P_AT_HDR;
  i, phdr_count, elf_attempt : ptrint;
  phdr_size : ptruint;
  phdr :  ^telfproghdr;
  found_addr, pagesize : ptruint;
  pelf : pansichar;
  is_elf_start : boolean;
  SavedExitProc : pointer;
begin
  filename:=ParamStr(0);
  SavedExitProc:=ExitProc;
  ExitProc:=@LocalError;
  pc:=envp;
  elf_attempt:=0;
  phdr_count:=-1;
  phdr_size:=0;
  phdr:=nil;
  pagesize:=ptruint(-1);
  found_addr:=ptruint(-1);
  pelf:=pansichar(-1);
  { Try, avoided in order to remove exception installation }
  if SetJmp(LocalJmpBuf)=0 then
  begin
    while (assigned(pc^)) do
      inc (pointer(pc), sizeof(ptruint));
    inc(pointer(pc), sizeof(ptruint));
    pat_hdr:=P_AT_HDR(pc);
    while assigned(pat_hdr) do
      begin
        if (pat_hdr^.typ=0) and (pat_hdr^.value=0) then
          break;
        if pat_hdr^.typ = AT_HDR_COUNT then
          phdr_count:=pat_hdr^.value;
        if pat_hdr^.typ = AT_HDR_SIZE then
          phdr_size:=pat_hdr^.value;
        if pat_hdr^.typ = AT_HDR_Addr then
          phdr := pointer(pat_hdr^.value);
        if pat_hdr^.typ = AT_HDR_PageSize then
          pagesize := ptruint(pat_hdr^.value);
        if pat_hdr^.typ = AT_EXE_FN then
          filename:=strpas(pansichar(pat_hdr^.value));
        inc (pointer(pat_hdr),sizeof(AT_HDR));
      end;
    if (phdr_count>0) and (phdr_size = sizeof (telfproghdr)) and  assigned(phdr) then
      begin
        for i:=0 to phdr_count -1 do
          begin
            if (phdr^.p_type = 1 {PT_LOAD}) and (ptruint(phdr^.p_vaddr) < ptruint(addr))
               and ((found_addr=ptruint(-1)) or (found_addr<ptruint(phdr^.p_vaddr))) then
              begin
                found_addr:=phdr^.p_vaddr;
                if pagesize=ptruint(-1) then
                  pagesize:=phdr^.p_align;
                if phdr^.p_offset < found_addr then
                  dec(found_addr,phdr^.p_offset);
              end;
            inc(pointer(phdr), phdr_size);
          end;
      end;

    if (found_addr=ptruint(-1)) or ((found_addr < ptruint(phdr)) and (ptruint(phdr)<ptruint(addr))) then
      found_addr:=ptruint(phdr);
    { Set pagesize to a default small value }
    if (pagesize=ptruint(-1)) then
      pagesize:=$100;
    pelf := pansichar(found_addr and ptruint(not (pagesize-1)));
    is_elf_start:=false;
    repeat
      if (pelf[0]=#127) and (pelf[1]='E') and
         (pelf[2]='L') and (pelf[3]='F') then
        is_elf_start:=true
      else
        pelf:=pansichar(ptruint(pelf) - pagesize);
      inc(elf_attempt);
    until is_elf_start or (elf_attempt > max_elf_attempt);
    if is_elf_start then
      found_addr:=ptruint(pelf);
    if found_addr<>ptruint(-1) then
      begin
        {$ifdef DEBUG_LINEINFO}
        Writeln(stderr,'Found memory base addr = $',hexstr(found_addr,2 * sizeof(ptruint)));
        {$endif}
        BaseAddr:=pointer(found_addr);
     end
    {$ifdef DEBUG_LINEINFO}
    else
      begin
        writeln(stderr,'Error parsing stack');
        if (phdr_count=-1) then
           writeln(stderr,'AUX entry AT_PHNUM not found');
        if (phdr_size=0) then
           writeln(stderr,'AUX entry AT_PHENT not found');
        if (phdr=nil) then
           writeln(stderr,'AUX entry AT_PHDR not found');
      end;
    {$endif DEBUG_LINEINFO}
  end
  else
  begin
  {$ifdef DEBUG_LINEINFO}
    writeln(stderr,'Exception generated while trying to find program base addr');
    writeln(stderr,'elf_attempt=',elf_attempt);
    writeln(stderr,'Found memory base addr = $',hexstr(found_addr,2 * sizeof(ptruint)));
    writeln(stderr,'pelf addr = $',hexstr(ptruint(pelf),2 * sizeof(ptruint)));
  {$endif DEBUG_LINEINFO}
  end;
  ExitProc:=SavedExitProc;
end;
{$endif FIND_BASEADDR_ELF}

function OpenElf(var e:TExeFile):boolean;
var
  elfheader : telfheader;
  elfsec    : telfsechdr;
  phdr      : telfproghdr;
  i, count  : longint;
  Available : QWord;
begin
  OpenElf:=false;
  { read and check header }
  if (e.size<0) or (QWord(e.ImgOffset)>QWord(e.size)) then exit;
  Available:=QWord(e.size)-QWord(e.ImgOffset);
  if Available<SizeOf(telfheader) then exit;
  {$I-}
  seek(e.f,e.ImgOffset);
  if IOResult<>0 then exit;
  blockread(e.f,elfheader,sizeof(telfheader),count);
  if (count<>SizeOf(telfheader)) or (IOResult<>0) then exit;
 if elfheader.magic0123<>$464c457f then
   exit;
  if (elfheader.file_class<>{$ifdef ELF64}2{$else}1{$endif}) or
    (elfheader.data_encoding<>1) or
    (elfheader.file_version<>1) or (elfheader.e_version<>1) or
    (elfheader.e_ehsize<>SizeOf(telfheader)) or
    (elfheader.e_shentsize<>SizeOf(telfsechdr)) or
    (elfheader.e_shnum=0) or (elfheader.e_shstrndx>=elfheader.e_shnum) then exit;
  if (QWord(elfheader.e_shoff)>Available) or
    (QWord(elfheader.e_shnum)>(Available-QWord(elfheader.e_shoff)) div SizeOf(telfsechdr)) then exit;
  if (elfheader.e_phnum<>0) and
    ((elfheader.e_phentsize<>SizeOf(telfproghdr)) or
     (QWord(elfheader.e_phoff)>Available) or
     (QWord(elfheader.e_phnum)>(Available-QWord(elfheader.e_phoff)) div SizeOf(telfproghdr))) then exit;
  { read section names }
  seek(e.f,e.ImgOffset+elfheader.e_shoff+elfheader.e_shstrndx*cardinal(sizeof(telfsechdr)));
  if IOResult<>0 then exit;
  blockread(e.f,elfsec,sizeof(telfsechdr),count);
  if (count<>SizeOf(telfsechdr)) or (IOResult<>0) then exit;
  if (QWord(elfsec.sh_offset)>Available) or
    (QWord(elfsec.sh_size)>Available-QWord(elfsec.sh_offset)) then exit;
  e.secstrofs:=elfsec.sh_offset;
  e.sechdrofs:=elfheader.e_shoff;
  e.nsects:=elfheader.e_shnum;

  { scan program headers to find the image base address }
  e.processaddress:=High(e.processaddress);
  seek(e.f,e.ImgOffset+elfheader.e_phoff);
  if IOResult<>0 then exit;
  for i:=1 to elfheader.e_phnum do
    begin
      blockread(e.f,phdr,sizeof(phdr),count);
      if (count<>SizeOf(phdr)) or (IOResult<>0) then exit;
      if (phdr.p_type = 1 {PT_LOAD}) and (ptruint(phdr.p_vaddr) < e.processaddress) then
        e.processaddress:=phdr.p_vaddr;
    end;

  if e.processaddress = High(e.processaddress) then
    e.processaddress:=0;

  OpenElf:=true;
  {$I+}
end;


function FindSectionElfInfo(var e:TExeFile;const asecname:shortstring;var secofs,seclen:longint;var flags:QWord):boolean;
var
  elfsec: telfsechdr;
  secnamebuf: array[0..255] of ansichar;
  oldofs: Int64;
  count,i: longint;
begin
  FindSectionElfInfo:=false;
  if (e.sechdrofs>QWord(e.size)) or (e.nsects<0) or
    (QWord(e.nsects)>QWord(e.size-e.sechdrofs) div SizeOf(elfsec)) then exit;
  for i:=0 to e.nsects-1 do
    begin
      seek(e.f,e.ImgOffset+e.sechdrofs+QWord(i)*SizeOf(elfsec));
      blockread(e.f,elfsec,SizeOf(elfsec),count);
      if count<>SizeOf(elfsec) then exit;
      oldofs:=Int64(e.ImgOffset)+e.secstrofs+elfsec.sh_name;
      if (oldofs<0) or (oldofs>=e.size) then exit;
      fillchar(secnamebuf,SizeOf(secnamebuf),0);
      seek(e.f,oldofs);
      blockread(e.f,secnamebuf,SizeOf(secnamebuf)-1,count);
      if asecname=strpas(secnamebuf) then
        begin
          if (elfsec.sh_offset>QWord(e.size)) or (elfsec.sh_size>QWord(e.size-elfsec.sh_offset)) or
            (elfsec.sh_offset>High(LongInt)) or (elfsec.sh_size>High(LongInt)) then exit;
          secofs:=e.ImgOffset+elfsec.sh_offset;
          seclen:=elfsec.sh_size;
          flags:=elfsec.sh_flags;
          FindSectionElfInfo:=true;
          exit;
        end;
    end;
end;

function FindSectionElf(var e:TExeFile;const asecname:shortstring;var secofs,seclen:longint):boolean;
var flags: QWord;
begin
  FindSectionElf:=FindSectionElfInfo(e,asecname,secofs,seclen,flags);
end;
{$endif ELF32 or ELF64}


{****************************************************************************
                                 MACHO
****************************************************************************}



{****************************************************************************
                                   CRC
****************************************************************************}

var
  Crc32Tbl : array[0..255] of cardinal;

procedure MakeCRC32Tbl;
var
  crc : cardinal;
  i,n : integer;
begin
  for i:=0 to 255 do
   begin
     crc:=i;
     for n:=1 to 8 do
      if (crc and 1)<>0 then
       crc:=(crc shr 1) xor cardinal($edb88320)
      else
       crc:=crc shr 1;
     Crc32Tbl[i]:=crc;
   end;
end;


Function UpdateCrc32(InitCrc:cardinal;const InBuf;InLen:LongInt):cardinal;
var
  i : LongInt;
  p : pansichar;
begin
  if Crc32Tbl[1]=0 then
   MakeCrc32Tbl;
  p:=@InBuf;
  UpdateCrc32:=not InitCrc;
  for i:=1 to InLen do
   begin
     UpdateCrc32:=Crc32Tbl[byte(UpdateCrc32) xor byte(p^)] xor (UpdateCrc32 shr 8);
     inc(p);
   end;
  UpdateCrc32:=not UpdateCrc32;
end;


{****************************************************************************
                         Generic Executable Open/Close
****************************************************************************}

type
  TOpenProc=function(var e:TExeFile):boolean;
  TFindSectionProc=function(var e:TExeFile;const asecname:shortstring;var secofs,seclen:longint):boolean;

  TExeProcRec=record
    openproc : TOpenProc;
    findproc : TFindSectionProc;
  end;

const
  ExeProcs : TExeProcRec = (
{$ifdef PE32}
     openproc : @OpenPeCoff;
     findproc : @FindSectionCoff;
{$endif}
{$ifdef PE32PLUS}
     openproc : @OpenPePlusCoff;
     findproc : @FindSectionCoff;
{$endif PE32PLUS}
{$if defined(ELF32) or defined(ELF64)}
     openproc : @OpenElf;
     findproc : @FindSectionElf;
{$endif ELF32 or ELF64}
{$IFDEF EMX}
     openproc : @OpenEMXaout;
     findproc : @FindSectionEMXaout;
{$ENDIF EMX}
{$ifdef netware}
     openproc : @OpenNetwareNLM;
     findproc : @FindSectionNetwareNLM;
{$endif}
   );

function OpenExeFile(var e:TExeFile;const fn:shortstring):boolean;
var
  ofm : word;
begin
  OpenExeFile:=false;
  fillchar(e,sizeof(e),0);
  e.filename:=fn;
  if fn='' then   // we don't want to read stdin
    exit;
  assign(e.f,fn);
  {$I-}
   ofm:=filemode;
   filemode:=$40;
   reset(e.f,1);
   filemode:=ofm;
  {$I+}
  if ioresult<>0 then
   exit;
  e.isopen:=true;
  // cache filesize
  e.size:=filesize(e.f);

  E.FunctionRelative := true;
  E.ImgOffset := 0;
  if ExeProcs.OpenProc<>nil then
    OpenExeFile:=ExeProcs.OpenProc(e);
end;


function CloseExeFile(var e:TExeFile):boolean;
begin
  CloseExeFile:=false;
  if not e.isopen then
    exit;
  e.isopen:=false;
  {$I-}
  close(e.f);
  CloseExeFile:=IOResult=0;
  {$I+}
end;


function FindExeSection(var e:TExeFile;const secname:shortstring;var secofs,seclen:longint):boolean;
begin
  FindExeSection:=false;
  if not e.isopen then
    exit;
  if ExeProcs.FindProc<>nil then
    FindExeSection:=ExeProcs.FindProc(e,secname,secofs,seclen);
end;


function FindDebugSection(var e:TExeFile;const secname:shortstring;var secofs,seclen,unpacked:longint):boolean;
{$if defined(ELF32) or defined(ELF64)}
var
  flags,usize,alignment: QWord;
  hdr: array[0..23] of Byte;
  count,hs,i: LongInt;
  kind: LongWord;
  gnu: Boolean;
{$else}
var
  usize: QWord;
  hdr: array[0..11] of Byte;
  count,i: LongInt;
{$endif}
begin
  FindDebugSection:=false;
  unpacked:=-1;
  if not e.isopen then exit;
{$if defined(ELF32) or defined(ELF64)}
  gnu:=false;
  if not FindSectionElfInfo(e,secname,secofs,seclen,flags) then
    begin
      if not FindSectionElfInfo(e,'.z'+Copy(secname,2,255),secofs,seclen,flags) then exit;
      gnu:=true;
    end;
  if gnu or ((flags and $800)<>0) then
    begin
      if gnu then hs:=12 else
        {$ifdef ELF64}hs:=24{$else}hs:=12{$endif};
      if seclen<hs then exit;
      seek(e.f,secofs);
      blockread(e.f,hdr,hs,count);
      if count<>hs then exit;
      if gnu then
        begin
          if (flags and $800)<>0 then exit;
          if (hdr[0]<>Ord('Z')) or (hdr[1]<>Ord('L')) or (hdr[2]<>Ord('I')) or (hdr[3]<>Ord('B')) then exit;
          usize:=0;
          for i:=4 to 11 do usize:=(usize shl 8) or hdr[i];
        end
      else
        begin
          Move(hdr[0],kind,4);
          if kind<>1 then exit; { zlib; other formats are not DWARF bytes. }
          {$ifdef ELF64}
          Move(hdr[4],kind,4);
          if kind<>0 then exit;
          Move(hdr[8],usize,8);
          Move(hdr[16],alignment,8);
          {$else}
          usize:=0; alignment:=0;
          Move(hdr[4],usize,4);
          Move(hdr[8],alignment,4);
          {$endif}
          if (alignment<>0) and ((alignment and (alignment-1))<>0) then exit;
        end;
      Inc(secofs,hs);
      Dec(seclen,hs);
      if (usize=0) or (usize>High(LongInt)) or (usize>QWord(seclen)*1032) then exit;
      unpacked:=usize;
    end;
{$else}
  if not FindExeSection(e,secname,secofs,seclen) then
    begin
      { lumi dbg slim: .zdebug_line, 'ZLIB', the size with the highest byte first, a zlib stream }
      if not FindExeSection(e,'.z'+Copy(secname,2,255),secofs,seclen) or (seclen<=12) then exit;
      seek(e.f,secofs);
      blockread(e.f,hdr,12,count);
      if (count<>12) or (hdr[0]<>Ord('Z')) or (hdr[1]<>Ord('L')) or (hdr[2]<>Ord('I')) or (hdr[3]<>Ord('B')) then exit;
      usize:=0;
      for i:=4 to 11 do usize:=(usize shl 8) or hdr[i];
      Inc(secofs,12);
      Dec(seclen,12);
      if (usize=0) or (usize>High(LongInt)) or (usize>QWord(seclen)*1032) then exit;
      unpacked:=usize;
    end;
{$endif}
  FindDebugSection:=(secofs>=0) and (seclen>0) and (Int64(secofs)+seclen<=e.size);
end;



{$ifdef NEED_SMALL_BUFFER_SIZE}
const
  CheckDbgFile_buf_size = 128;
{$else}
const
  CheckDbgFile_buf_size = 4096;
{$endif}

function CheckDbgFile(var e:TExeFile;const fn:shortstring;dbgcrc:cardinal):boolean;
var
  c      : cardinal;
  ofm    : word;
  g      : file;
  buf    : array[0..CheckDbgFile_buf_size-1] of byte;
  bufcnt : longint;
begin
  CheckDbgFile:=false;
  assign(g,fn);
  {$I-}
   ofm:=filemode;
   filemode:=$40;
   reset(g,1);
   filemode:=ofm;
  {$I+}
  if ioresult<>0 then
   exit;
  { We reuse the buffer from e here to prevent too much stack allocation }
  c:=0;
  repeat
    blockread(g,buf,sizeof(buf),bufcnt);
    c:=UpdateCrc32(c,buf,bufcnt);
  until bufcnt<sizeof(buf);
  close(g);
  CheckDbgFile:=(dbgcrc=c);
end;

{$if defined(PE32) or defined(PE32PLUS)}
{ A program packed after the link (lumi's "compressProgram") has no .gnu_debuglink section: what it held follows
  the sections, after a mark (LumiUpx.PackedDebugLinkMark) }
function FindPackedDebugLink(var e:TExeFile;var linkofs,linklen:longint):boolean;
const
  mark : array[0..11] of ansichar = 'LUMIDBGLINK:';
var
  sechdr : tcoffsechdr;
  buf    : array[0..4095] of ansichar;
  i,k,
  start,
  count  : longint;
begin
  FindPackedDebugLink:=false;
  start:=0;
  seek(e.f,e.sechdrofs);
  for i:=1 to e.nsects do
    begin
      blockread(e.f,sechdr,sizeof(sechdr),count);
      if count<>sizeof(sechdr) then
        exit;
      if (sechdr.datalen>0) and (sechdr.datapos>0) and (int64(sechdr.datapos)+sechdr.datalen<=e.size) and
         (sechdr.datapos+sechdr.datalen>start) then
        start:=sechdr.datapos+sechdr.datalen;
    end;
  if (start=0) or (start>=e.size) then
    exit;
  seek(e.f,start);
  blockread(e.f,buf,sizeof(buf),count);
  for i:=0 to count-sizeof(mark)-1 do
    begin
      k:=0;
      while (k<sizeof(mark)) and (buf[i+k]=mark[k]) do
        inc(k);
      if k=sizeof(mark) then
        begin
          linkofs:=start+i+k;
          linklen:=count-i-k;
          if linklen>255 then
            linklen:=255;
          FindPackedDebugLink:=true;
          exit;
        end;
    end;
end;
{$endif PE32 or PE32PLUS}

function ReadDebugLink(var e:TExeFile;var dbgfn:ansistring):boolean;
var
  dbglink : array[0..255] of AnsiChar;
  i,
  dbglinklen,
  dbglinkofs : longint;
  dbgcrc     : cardinal;
begin
  ReadDebugLink:=false;
  if not FindExeSection(e,'.gnu_debuglink',dbglinkofs,dbglinklen) then
{$if defined(PE32) or defined(PE32PLUS)}
    if not FindPackedDebugLink(e,dbglinkofs,dbglinklen) then
{$endif PE32 or PE32PLUS}
      exit;
  if dbglinklen>sizeof(dbglink)-1 then
    exit;
  fillchar(dbglink,sizeof(dbglink),0);
  seek(e.f,dbglinkofs);
  blockread(e.f,dbglink,dbglinklen);
  dbgfn:=strpas(dbglink);
  if length(dbgfn)=0 then
    exit;
  i:=align(length(dbgfn)+1,4);
  if (i+4)>dbglinklen then
    exit;
  move(dbglink[i],dbgcrc,4);
  { current dir }
  if CheckDbgFile(e,dbgfn,dbgcrc) then
    begin
      ReadDebugLink:=true;
      exit;
    end;
  { executable dir }
  i:=length(e.filename);
  while (i>0) and not(e.filename[i] in AllowDirectorySeparators) do
    dec(i);
  if i>0 then
    begin
      dbgfn:=copy(e.filename,1,i)+dbgfn;
      if CheckDbgFile(e,dbgfn,dbgcrc) then
        begin
          ReadDebugLink:=true;
          exit;
        end;
    end;
end;


begin
{$ifdef FIND_BASEADDR_ELF}
  if not assigned(UnixGetModuleByAddrHook) then
    UnixGetModuleByAddrHook:=@GetExeInMemoryBaseAddr;
{$endif FIND_BASEADDR_ELF}
end.
