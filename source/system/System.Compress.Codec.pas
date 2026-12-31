unit System.Compress.Codec;

{ The codecs in steps, for data that does not fit in memory or is packed in blocks: deflate, inflate and CRC-32 from
  zlib-ng in lumicompress.dll, which uses the processor's vector instructions, or without the library from System.ZLib
  (both take the same z_stream); Zstandard and LZMA2, which are in the library only. The deflate streams are raw, without
  the header of zlib or gzip. Whole buffers: System.Compress. What packs on every core: System.Compress.Blocks and
  System.Compress.StreamPacker. }

interface

{$REGION 'uses'}
uses
  System.ZLib;
{$ENDREGION}

function StartInflate(out AStream: z_stream): Integer;
function StepInflate(var AStream: z_stream; AFlush: Integer): Integer; inline;
procedure ResetInflate(var AStream: z_stream);
procedure EndInflate(var AStream: z_stream);

function StartDeflate(out AStream: z_stream; ALevel: Integer): Integer;
function ResetDeflate(var AStream: z_stream): Integer;
procedure SetDeflateDictionary(var AStream: z_stream; ADictionary: PByte; ASize: Cardinal);
function DeflateLimit(var AStream: z_stream; ASize: Cardinal): Int64;
function StepDeflate(var AStream: z_stream; AFlush: Integer): Integer; inline;
procedure EndDeflate(var AStream: z_stream);

function HasZstd: Boolean;
{ a context for each thread; closed with the same AWriting }
function OpenZstd(AWriting: Boolean): Pointer;
procedure CloseZstd(AContext: Pointer; AWriting: Boolean);
function ZstdLimit(ASize: Int64): Int64;
{ one whole frame; the size of the result, -1: failed }
function CompressZstd(AContext, AOutput: Pointer; AOutputSize: Int64; AInput: Pointer; AInputSize: Int64;
  ALevel: Integer): Int64;
function DecompressZstd(AContext, AOutput: Pointer; AOutputSize: Int64; AInput: Pointer; AInputSize: Int64): Int64;
{ a piece of a stream: 0 at the end of a frame, 1 goes on, -1 failed }
function StepZstd(AContext, AOutput: Pointer; AOutputSize: Int64; out AWritten: Int64; AInput: Pointer;
  AInputSize: Int64; out ARead: Int64): Integer;

function HasLzma2: Boolean;
{ a context for each thread }
function OpenLzma2: Pointer;
procedure CloseLzma2(AContext: Pointer);
{ bytes a context takes while it packs }
function Lzma2Memory(ALevel: Integer; ADictionary: Cardinal): Int64;
{ a new stream; ABefore: what the reader has unpacked just before it. 0, -1: failed, -2: out of memory }
function StartLzma2(AContext: Pointer; ALevel: Integer; ADictionary: Cardinal; ABefore: Pointer;
  ABeforeSize: Int64): Integer;
{ ALast: nothing comes behind this input. 0 at the end of the stream, 1 goes on, -1 failed }
function StepLzma2(AContext, AOutput: Pointer; AOutputSize: Int64; out AWritten: Int64; AInput: Pointer;
  AInputSize: Int64; out ARead: Int64; ALast: Boolean): Integer;

function UpdateCrc(ACrc: Cardinal; AData: PByte; ASize: Cardinal): Cardinal;

implementation

{$REGION 'uses'}
uses
{$IFDEF MSWINDOWS}
  Winapi.Windows,
{$ENDIF}
  System.DllLoader;
{$ENDREGION}

type
  TStreamCall = function(var AStream: z_stream): Integer; stdcall;
  TNumberCall = function(var AStream: z_stream; AValue: Integer): Integer; stdcall;

var
  LibraryHandle: HMODULE;
  LumiInflateInit, LumiInflateReset, LumiInflateEnd, LumiDeflateReset, LumiDeflateEnd: TStreamCall;
  LumiInflate, LumiDeflateInit, LumiDeflate: TNumberCall;
  LumiDeflateDictionary: function(var AStream: z_stream; ADictionary: PByte; ASize: Cardinal): Integer; stdcall;
  LumiDeflateBound: function(var AStream: z_stream; ASize: Cardinal): Int64; stdcall;
  LumiZstdOpen: function(AWriting: Integer): Pointer; stdcall;
  LumiZstdClose: procedure(AContext: Pointer; AWriting: Integer); stdcall;
  LumiZstdBound: function(ASize: Int64): Int64; stdcall;
  LumiZstdCompress: function(AContext, AOutput: Pointer; AOutputSize: Int64; AInput: Pointer; AInputSize: Int64;
    ALevel: Integer): Int64; stdcall;
  LumiZstdDecompress: function(AContext, AOutput: Pointer; AOutputSize: Int64; AInput: Pointer;
    AInputSize: Int64): Int64; stdcall;
  LumiZstdStep: function(AContext, AOutput: Pointer; AOutputSize: Int64; out AWritten: Int64; AInput: Pointer;
    AInputSize: Int64; out ARead: Int64): Integer; stdcall;
  LumiLzma2Open: function: Pointer; stdcall;
  LumiLzma2Close: procedure(AContext: Pointer); stdcall;
  LumiLzma2Memory: function(ALevel: Integer; ADictionary: Cardinal): Int64; stdcall;
  LumiLzma2Start: function(AContext: Pointer; ALevel: Integer; ADictionary: Cardinal; ABefore: Pointer;
    ABeforeSize: Int64): Integer; stdcall;
  LumiLzma2Step: function(AContext, AOutput: Pointer; AOutputSize: Int64; out AWritten: Int64; AInput: Pointer;
    AInputSize: Int64; out ARead: Int64; ALast: Integer): Integer; stdcall;
  LumiCrc32: function(ACrc: Cardinal; AData: PByte; ASize: Cardinal): Cardinal; stdcall;

procedure LoadLibraryCodec;
begin
  LibraryHandle := TDllLoader.Load({$IFDEF MSWINDOWS}'lumicompress.dll'{$ELSE}'liblumicompress.so'{$ENDIF});
  if LibraryHandle = 0 then
    Exit;
  @LumiInflateInit := GetProcAddress(LibraryHandle, 'LumiInflateInit');
  @LumiInflate := GetProcAddress(LibraryHandle, 'LumiInflate');
  @LumiInflateReset := GetProcAddress(LibraryHandle, 'LumiInflateReset');
  @LumiInflateEnd := GetProcAddress(LibraryHandle, 'LumiInflateEnd');
  @LumiDeflateInit := GetProcAddress(LibraryHandle, 'LumiDeflateInit');
  @LumiDeflateReset := GetProcAddress(LibraryHandle, 'LumiDeflateReset');
  @LumiDeflateDictionary := GetProcAddress(LibraryHandle, 'LumiDeflateDictionary');
  @LumiDeflateBound := GetProcAddress(LibraryHandle, 'LumiDeflateBound');
  @LumiDeflate := GetProcAddress(LibraryHandle, 'LumiDeflate');
  @LumiDeflateEnd := GetProcAddress(LibraryHandle, 'LumiDeflateEnd');
  @LumiCrc32 := GetProcAddress(LibraryHandle, 'LumiCrc32');
  @LumiZstdOpen := GetProcAddress(LibraryHandle, 'LumiZstdOpen');
  @LumiZstdClose := GetProcAddress(LibraryHandle, 'LumiZstdClose');
  @LumiZstdBound := GetProcAddress(LibraryHandle, 'LumiZstdBound');
  @LumiZstdCompress := GetProcAddress(LibraryHandle, 'LumiZstdCompress');
  @LumiZstdDecompress := GetProcAddress(LibraryHandle, 'LumiZstdDecompress');
  @LumiZstdStep := GetProcAddress(LibraryHandle, 'LumiZstdStep');
  @LumiLzma2Open := GetProcAddress(LibraryHandle, 'LumiLzma2Open');
  @LumiLzma2Close := GetProcAddress(LibraryHandle, 'LumiLzma2Close');
  @LumiLzma2Memory := GetProcAddress(LibraryHandle, 'LumiLzma2Memory');
  @LumiLzma2Start := GetProcAddress(LibraryHandle, 'LumiLzma2Start');
  @LumiLzma2Step := GetProcAddress(LibraryHandle, 'LumiLzma2Step');
  { a library from before it had these }
  if not Assigned(LumiLzma2Step) then
  begin
    FreeLibrary(LibraryHandle);
    LibraryHandle := 0;
  end;
end;

function StartInflate(out AStream: z_stream): Integer;
begin
  FillChar(AStream, SizeOf(AStream), 0);
  Result := if LibraryHandle <> 0 then LumiInflateInit(AStream) else inflateInit2(AStream, -15);
end;

function StepInflate(var AStream: z_stream; AFlush: Integer): Integer;
begin
  Result := if LibraryHandle <> 0 then LumiInflate(AStream, AFlush) else inflate(AStream, AFlush);
end;

procedure ResetInflate(var AStream: z_stream);
begin
  if LibraryHandle <> 0 then
    LumiInflateReset(AStream)
  else
    inflateReset(AStream);
end;

procedure EndInflate(var AStream: z_stream);
begin
  if LibraryHandle <> 0 then
    LumiInflateEnd(AStream)
  else
    inflateEnd(AStream);
end;

function StartDeflate(out AStream: z_stream; ALevel: Integer): Integer;
begin
  FillChar(AStream, SizeOf(AStream), 0);
  Result := if LibraryHandle <> 0 then LumiDeflateInit(AStream, ALevel)
    else deflateInit2(AStream, ALevel, Z_DEFLATED, -15, 9, Z_DEFAULT_STRATEGY);
end;

function ResetDeflate(var AStream: z_stream): Integer;
begin
  Result := if LibraryHandle <> 0 then LumiDeflateReset(AStream) else deflateReset(AStream);
end;

procedure SetDeflateDictionary(var AStream: z_stream; ADictionary: PByte; ASize: Cardinal);
begin
  if LibraryHandle <> 0 then
    LumiDeflateDictionary(AStream, ADictionary, ASize)
  else
    deflateSetDictionary(AStream, ADictionary, ASize);
end;

function DeflateLimit(var AStream: z_stream; ASize: Cardinal): Int64;
begin
  Result := if LibraryHandle <> 0 then LumiDeflateBound(AStream, ASize) else Int64(deflateBound(AStream, ASize));
end;

function StepDeflate(var AStream: z_stream; AFlush: Integer): Integer;
begin
  Result := if LibraryHandle <> 0 then LumiDeflate(AStream, AFlush) else deflate(AStream, AFlush);
end;

procedure EndDeflate(var AStream: z_stream);
begin
  if LibraryHandle <> 0 then
    LumiDeflateEnd(AStream)
  else
    deflateEnd(AStream);
end;

function HasZstd: Boolean;
begin
  Result := LibraryHandle <> 0;
end;

function OpenZstd(AWriting: Boolean): Pointer;
begin
  Result := if HasZstd then LumiZstdOpen(Ord(AWriting)) else nil;
end;

procedure CloseZstd(AContext: Pointer; AWriting: Boolean);
begin
  if AContext <> nil then
    LumiZstdClose(AContext, Ord(AWriting));
end;

function ZstdLimit(ASize: Int64): Int64;
begin
  Result := LumiZstdBound(ASize);
end;

function CompressZstd(AContext, AOutput: Pointer; AOutputSize: Int64; AInput: Pointer; AInputSize: Int64;
  ALevel: Integer): Int64;
begin
  Result := LumiZstdCompress(AContext, AOutput, AOutputSize, AInput, AInputSize, ALevel);
end;

function DecompressZstd(AContext, AOutput: Pointer; AOutputSize: Int64; AInput: Pointer; AInputSize: Int64): Int64;
begin
  Result := LumiZstdDecompress(AContext, AOutput, AOutputSize, AInput, AInputSize);
end;

function StepZstd(AContext, AOutput: Pointer; AOutputSize: Int64; out AWritten: Int64; AInput: Pointer;
  AInputSize: Int64; out ARead: Int64): Integer;
begin
  Result := LumiZstdStep(AContext, AOutput, AOutputSize, AWritten, AInput, AInputSize, ARead);
end;

function HasLzma2: Boolean;
begin
  Result := LibraryHandle <> 0;
end;

function OpenLzma2: Pointer;
begin
  Result := if HasLzma2 then LumiLzma2Open() else nil;
end;

procedure CloseLzma2(AContext: Pointer);
begin
  if AContext <> nil then
    LumiLzma2Close(AContext);
end;

function Lzma2Memory(ALevel: Integer; ADictionary: Cardinal): Int64;
begin
  Result := LumiLzma2Memory(ALevel, ADictionary);
end;

function StartLzma2(AContext: Pointer; ALevel: Integer; ADictionary: Cardinal; ABefore: Pointer;
  ABeforeSize: Int64): Integer;
begin
  Result := LumiLzma2Start(AContext, ALevel, ADictionary, ABefore, ABeforeSize);
end;

function StepLzma2(AContext, AOutput: Pointer; AOutputSize: Int64; out AWritten: Int64; AInput: Pointer;
  AInputSize: Int64; out ARead: Int64; ALast: Boolean): Integer;
begin
  Result := LumiLzma2Step(AContext, AOutput, AOutputSize, AWritten, AInput, AInputSize, ARead, Ord(ALast));
end;

function UpdateCrc(ACrc: Cardinal; AData: PByte; ASize: Cardinal): Cardinal;
begin
  Result := if LibraryHandle <> 0 then LumiCrc32(ACrc, AData, ASize) else crc32(ACrc, AData, ASize);
end;

initialization
  LoadLibraryCodec;

end.
