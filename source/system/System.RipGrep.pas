unit System.RipGrep;

// Many files searched at once: lumiripgrep.dll (the platform's lumi_ripgrep: the crates ripgrep is made of - grep-searcher,
// grep-regex, ignore). The folders are walked in parallel, .gitignore is followed, binary files are left out, and
// files with no BOM that are not UTF-8 are read in the system's ANSI code page (old Delphi sources: CP949).
//
// Note: the results come on the DLL's worker threads, one at a time (the DLL serializes them): no lock is needed
//   around a list the callback fills, but the callback must not touch the UI - collect, then show.
// Note: Search does not return before the search is over. A cancel flag (any thread) stops it between two files.

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

const
  RipGrepDll = 'lumiripgrep.dll';

type
  /// <summary>One line found - already Unicode.</summary>
  TRipGrepHit = record
    /// <summary>The file's full path.</summary>
    Path: string;
    /// <summary>The line's number, from 1.</summary>
    LineNumber: Integer;
    /// <summary>The line, its line break taken off.</summary>
    Line: string;
    /// <summary>Where the match starts in the line: a character index from 1 (the DLL gives UTF-8 bytes).</summary>
    MatchStart: Integer;
    /// <summary>The character after the match: MatchEnd - MatchStart is its length.</summary>
    MatchEnd: Integer;
  end;

  /// <summary>Takes one line found; False stops the search. Called on a worker thread.</summary>
  TRipGrepHitProc = reference to function(const AHit: TRipGrepHit): Boolean;

  /// <summary>What to look for, and where. Start from <see cref="Default"/>.</summary>
  TRipGrepOptions = record
    /// <summary>The folder the walk starts in.</summary>
    Root: string;
    /// <summary>What to look for.</summary>
    Pattern: string;
    CaseSensitive: Boolean;
    /// <summary>Whole words only.</summary>
    WholeWord: Boolean;
    /// <summary>A regular expression; False: the text as it is.</summary>
    UseRegex: Boolean;
    /// <summary>File names: *.pas;*.inc - semicolons between them. Empty: every file.</summary>
    Globs: string;
    /// <summary>Stop after this many lines; 0 or less: no limit.</summary>
    MaxResults: Integer;
    /// <summary>Files larger than this (bytes) are skipped; 0 or less: no limit.</summary>
    MaxFileSize: Int64;
    FollowLinks: Boolean;
    /// <summary>Hidden files and folders too.</summary>
    IncludeHidden: Boolean;
    /// <summary>.gitignore and .ignore not followed: every file searched.</summary>
    NoIgnore: Boolean;
    /// <summary>A match may span lines (slower).</summary>
    MultiLine: Boolean;
    /// <summary>Threads walking at once; 0: as many as the processors.</summary>
    Threads: Integer;
    /// <summary>Folder levels gone down; 0 or less: no limit, 1: the root's files only.</summary>
    MaxDepth: Integer;
    /// <summary>Points at an Integer that stops the search when it is not 0 (set from any thread); nil: none. It must
    ///   live until Search returns.</summary>
    CancelFlag: PInteger;
    /// <summary>The code page of the files with no BOM that are not UTF-8 (949, 932, 1252 ...); 0: the system's.</summary>
    AnsiCodePage: Integer;

    /// <summary>Case ignored, the text as it is, at most 5000 lines, files up to 2 MB.</summary>
    class function Default: TRipGrepOptions; static;
  end;

  ERipGrepError = class(Exception);

  /// <summary>lumiripgrep.dll's face.</summary>
  TRipGrep = class
  public
    /// <summary>Whether the DLL is there (loaded on the first call).</summary>
    class function Available: Boolean; static;
    /// <summary>The engine's version; empty without the DLL.</summary>
    class function Version: string; static;
    /// <summary>Searches; returns when it is over. The number of lines found, or below 0 an error
    ///   (<see cref="LastError"/>: -1 bad arguments, -2 the pattern is no regular expression, -3 no such folder,
    ///   -4 an internal error).</summary>
    /// <exception cref="ERipGrepError">The DLL is not there.</exception>
    class function Search(const AOptions: TRipGrepOptions; const AOnHit: TRipGrepHitProc): Int64; static;
    /// <summary>The last error's text, this thread's.</summary>
    class function LastError: string; static;
  end;

resourcestring
  SRipGrepNotFound = '%s is not there: files cannot be searched with it';

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.DllLoader;
{$ENDREGION}

type
  // byte for byte the DLL's structures (lib.rs: ScRgHit, ScRgOptions): change them with it
  TNativeHit = record
    Path: PAnsiChar;
    LineNumber: UInt64;
    Line: PAnsiChar;
    MatchStart: UInt32;
    MatchEnd: UInt32;
  end;
  PNativeHit = ^TNativeHit;

  TNativeOptions = record
    StructSize: Integer;
    Root: PAnsiChar;
    Pattern: PAnsiChar;
    CaseSensitive: Integer;
    WholeWord: Integer;
    Regex: Integer;
    Globs: PAnsiChar;
    MaxResults: Integer;
    MaxFileSize: Int64;
    FollowLinks: Integer;
    Hidden: Integer;
    NoIgnore: Integer;
    MultiLine: Integer;
    Threads: Integer;
    // new fields only at the end: the DLL reads up to StructSize
    MaxDepth: Integer;
    CancelFlag: Pointer;
    AnsiCodePage: Integer;
  end;

  TNativeHitCallback = function(AHit: PNativeHit; AUserData: Pointer): Integer; cdecl;

  // what the callback gets back: an anonymous method cannot go through a raw pointer
  THitCarrier = class
  public
    OnHit: TRipGrepHitProc;
  end;

var
  DllHandle: HMODULE = 0;
  DllTried: Boolean = False;
  // the first load once: two searches starting together must not see a half-loaded DLL
  LoadLock: TObject;

  NativeVersion: function: PAnsiChar; cdecl = nil;
  NativeLastError: function: PAnsiChar; cdecl = nil;
  NativeSearch: function(AOptions: Pointer; ACallback: TNativeHitCallback; AUserData: Pointer): Int64; cdecl = nil;

function EnsureLoaded: Boolean;
begin
  TMonitor.Enter(LoadLock);
  try
    if DllTried then
      Exit(DllHandle <> 0);
    DllTried := True;
    DllHandle := TDllLoader.Load(RipGrepDll);
    if DllHandle = 0 then
      Exit(False);
    @NativeVersion := GetProcAddress(DllHandle, 'lumi_ripgrep_version');
    @NativeLastError := GetProcAddress(DllHandle, 'lumi_ripgrep_last_error');
    @NativeSearch := GetProcAddress(DllHandle, 'lumi_ripgrep_search');
    // one missing: an old DLL - not half usable
    if not Assigned(NativeVersion) or not Assigned(NativeLastError) or not Assigned(NativeSearch) then
    begin
      FreeLibrary(DllHandle);
      DllHandle := 0;
      Exit(False);
    end;
    Result := True;
  finally
    TMonitor.Exit(LoadLock);
  end;
end;

// a UTF-8 byte offset into a line -> the character index from 1 (Hangul is three bytes in UTF-8, one character here)
function Utf8OffsetToIndex(const AUtf8: PAnsiChar; AOffset: UInt32): Integer;
begin
  if (AUtf8 = nil) or (AOffset = 0) then
    Exit(1);
  var Head: RawByteString;
  SetLength(Head, AOffset);
  Move(AUtf8^, PAnsiChar(Head)^, AOffset);
  SetCodePage(Head, CP_UTF8, False);
  Result := Length(UTF8ToString(Head)) + 1;
end;

// called by the DLL: no exception may go back into it (Rust cannot unwind a Pascal frame)
function HitThunk(AHit: PNativeHit; AUserData: Pointer): Integer; cdecl;
begin
  Result := 1;
  if (AHit = nil) or (AUserData = nil) then
    Exit;
  try
    var Carrier := THitCarrier(AUserData);
    if not Assigned(Carrier.OnHit) then
      Exit;
    var Hit: TRipGrepHit;
    Hit.Path := UTF8ToString(AHit.Path);
    Hit.LineNumber := Integer(AHit.LineNumber);
    Hit.Line := UTF8ToString(AHit.Line);
    Hit.MatchStart := Utf8OffsetToIndex(AHit.Line, AHit.MatchStart);
    Hit.MatchEnd := Utf8OffsetToIndex(AHit.Line, AHit.MatchEnd);
    if not Carrier.OnHit(Hit) then
      Result := 0;
  except
    // swallowed: the search goes on
  end;
end;

{$REGION 'TRipGrepOptions'}
class function TRipGrepOptions.Default: TRipGrepOptions;
begin
  Result := System.Default(TRipGrepOptions);
  // a limit: C:\ searched by mistake would fill memory with hundreds of thousands of lines
  Result.MaxResults := 5000;
  // a text file over 2 MB is a log or a dump rather than a source
  Result.MaxFileSize := 2 * 1024 * 1024;
end;
{$ENDREGION}

{$REGION 'TRipGrep'}
class function TRipGrep.Available: Boolean;
begin
  Result := EnsureLoaded;
end;

class function TRipGrep.Version: string;
begin
  Result := '';
  if EnsureLoaded and (NativeVersion <> nil) then
    Result := UTF8ToString(NativeVersion);
end;

class function TRipGrep.LastError: string;
begin
  Result := '';
  if not EnsureLoaded then
    Exit;
  var Text := NativeLastError;
  if Text <> nil then
    Result := UTF8ToString(Text);
end;

class function TRipGrep.Search(const AOptions: TRipGrepOptions; const AOnHit: TRipGrepHitProc): Int64;
begin
  if not EnsureLoaded then
    raise ERipGrepError.CreateFmt(SRipGrepNotFound, [RipGrepDll]);
  // the UTF-8 copies held here: a temporary's pointer could be freed before the call is over
  var RootText := UTF8Encode(AOptions.Root);
  var PatternText := UTF8Encode(AOptions.Pattern);
  var GlobsText := UTF8Encode(AOptions.Globs);
  var Native := System.Default(TNativeOptions);
  Native.StructSize := SizeOf(TNativeOptions);
  Native.Root := PAnsiChar(RootText);
  Native.Pattern := PAnsiChar(PatternText);
  Native.CaseSensitive := Ord(AOptions.CaseSensitive);
  Native.WholeWord := Ord(AOptions.WholeWord);
  Native.Regex := Ord(AOptions.UseRegex);
  Native.Globs := PAnsiChar(GlobsText);
  Native.MaxResults := AOptions.MaxResults;
  Native.MaxFileSize := AOptions.MaxFileSize;
  Native.FollowLinks := Ord(AOptions.FollowLinks);
  Native.Hidden := Ord(AOptions.IncludeHidden);
  Native.NoIgnore := Ord(AOptions.NoIgnore);
  Native.MultiLine := Ord(AOptions.MultiLine);
  Native.Threads := AOptions.Threads;
  Native.MaxDepth := AOptions.MaxDepth;
  Native.CancelFlag := AOptions.CancelFlag;
  Native.AnsiCodePage := AOptions.AnsiCodePage;
  var Carrier := THitCarrier.Create;
  try
    Carrier.OnHit := AOnHit;
    Result := NativeSearch(@Native, HitThunk, Carrier);
  finally
    Carrier.Free;
  end;
end;
{$ENDREGION}

initialization
  // the callback comes on the DLL's own threads (not made by TThread), and it makes strings: the memory manager must
  // lock from the start
  System.IsMultiThread := True;
  LoadLock := TObject.Create;

finalization
  if DllHandle <> 0 then
  begin
    FreeLibrary(DllHandle);
    DllHandle := 0;
  end;
  LoadLock.Free;

end.
