unit Net.Http.Files;

{ Files on both sides of a request: a file as the reply (ranges, conditional requests, download name), a folder served
  as it is, and bodies on their way in - small ones in memory, large parts of a form in files that go away with the
  request.

  A path of a request becomes a file name in one place only (FileInFolder): the text is checked first, then the file
  that was opened is asked for its real path. The second check is what holds against links. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  Net.Text,
  Net.Url,
  Net.Http.Exchange,
  Net.Http.BodyFiles,
  Net.Http.Router,
  Net.Http.Multipart;
{$ENDREGION}

type
  /// <summary>Result of looking at the Range header. brWhole: ignore it and send the whole.</summary>
  TByteRangeKind = (brWhole, brPart, brOutside);

  TByteRange = record
    Kind: TByteRangeKind;
    First: Int64;
    Count: Int64;
  end;

  /// <summary>Collects in memory.</summary>
  TMemoryCollector = class(TBodyCollector)
  strict private
    FBytes: TBytes;
    FCount: Integer;
    { the length that was promised, -1 if none was }
    FPromised: Int64;
  public
    constructor Create(APromised: Int64);
    function Take(AData: PByte; ACount: Integer): Boolean; override;
    function Finish(AContext: THttpContext): Boolean; override;
  end;

  /// <summary>Splits a body going to a file into pieces. The writing is done on the notification queue. If it could be a
  /// form, up to AFormBytes is kept in memory: a form that ends within that is a form; beyond it, it is a file whatever
  /// the type says.</summary>
  TFileCollector = class(TBodyCollector)
  strict private
    const
      PieceBytes = 256 * 1024;
    var
      FBytes: TBytes;
      FCount: Integer;
      { 0: it goes to the file from the first piece on }
      FFormBytes: Integer;
  public
    constructor Create(AFormBytes: Integer);
    function Take(AData: PByte; ACount: Integer): Boolean; override;
    function Finish(AContext: THttpContext): Boolean; override;
    function TakePiece(ALast: Boolean): TBytes; override;
  end;

  /// <summary>Receives a multipart form split into parts. Large parts go to files.</summary>
  TFormCollector = class(TBodyCollector)
  strict private
    FReader: TMultipartReader;
    FFolder: string;
    FNamedFolder: string;
    FMemoryBytes: Integer;
    FParts: TArray<THttpPart>;
    FPartCount: Integer;
    FBuffer: TBytes;
    FBuffered: Integer;
    FFile: TFileStream;
    FFiles: TArray<string>;
    FStoreFailed: Boolean;
    procedure Store(AData: PByte; ACount: Integer);
    procedure OpenFile;
    procedure EndPart;
  public
    /// <param name="ANamedFolder">Folder the head check set for this request. Takes precedence over AFolder.</param>
    constructor Create(const ABoundary, ANamedFolder, AFolder: string; AMemoryBytes: Integer);
    destructor Destroy; override;
    function Take(AData: PByte; ACount: Integer): Boolean; override;
    function Finish(AContext: THttpContext): Boolean; override;
    function FailStatus: Integer; override;
  end;

/// <summary>The receiver for the body. nil if multipart with a missing or invalid boundary.</summary>
function NewBodyCollector(AContext: THttpContext): TBodyCollector;

/// <summary>Reads the value of a Range header against a file of size ASize. Only one range is understood. Several or
/// unreadable ones mean the whole.</summary>
function ReadByteRange(const AText: string; ASize: Int64): TByteRange;
/// <summary>Whether this tag is in the If-None-Match list (weak comparison).</summary>
function EntityTagListed(const AList, ATag: string): Boolean;
/// <summary>Content-Disposition value for a download name: an ASCII name and an RFC 8187 name.</summary>
function AttachmentText(const AFileName: string): string;

/// <summary>Answers with a file. If no type is set, it comes from the extension. Attaches ETag and Last-Modified (using
/// the ones written beforehand if any) and handles conditional requests and one range. 404 if missing or it cannot be
/// opened.</summary>
function ReplyFile(const AReply: THttpReply; const AFileName: string): Boolean;
/// <summary>Answers as a download. If no name is given, the file's name.</summary>
function ReplyDownload(const AReply: THttpReply; const AFileName: string; const AName: string = ''): Boolean;

/// <summary>Middleware that serves one folder. Looks up the rest of the path under APrefix in the folder. GET and HEAD
/// only. Passes on if it is not a file, the name is unsafe, or it is outside the folder (including escaping through a
/// link).</summary>
function StaticFolder(const APrefix, AFolder: string): THttpHandler;
/// <summary>Attaches StaticFolder to that prefix of the router.</summary>
procedure ServeFolder(ARouter: THttpRouter; const APrefix, AFolder: string);

implementation

{$IFNDEF MSWINDOWS}
{$REGION 'uses'}
uses
  BaseUnix;
{$ENDREGION}
{$ENDIF}

{$IFDEF MSWINDOWS}
type
  TFileFacts = record
    Attributes: Cardinal;
    Created: Int64;
    Accessed: Int64;
    Written: Int64;
  end;

  { BY_HANDLE_FILE_INFORMATION; the times are pairs of 32 bits, so nothing is aligned to eight }
  THandleFacts = packed record
    Attributes: Cardinal;
    Created: Int64;
    Accessed: Int64;
    Written: Int64;
    Volume: Cardinal;
    SizeHigh: Cardinal;
    SizeLow: Cardinal;
    Links: Cardinal;
    IndexHigh: Cardinal;
    IndexLow: Cardinal;
  end;

function f_open(AName: PWideChar; AAccess, AShare: Cardinal; ASecurity: Pointer; ACreation, AFlags: Cardinal;
  ATemplate: NativeUInt): THandle; stdcall; external 'kernel32.dll' name 'CreateFileW';
function f_close(AHandle: THandle): LongBool; stdcall; external 'kernel32.dll' name 'CloseHandle';
function f_facts(AHandle: THandle; out AFacts: THandleFacts): LongBool; stdcall;
  external 'kernel32.dll' name 'GetFileInformationByHandle';
function f_kind(AHandle: THandle): Cardinal; stdcall; external 'kernel32.dll' name 'GetFileType';
function f_path(AHandle: THandle; ABuffer: PWideChar; ACount, AFlags: Cardinal): Cardinal; stdcall;
  external 'kernel32.dll' name 'GetFinalPathNameByHandleW';

const
  NoFile = THandle(-1);
  AccessRead = $80000000;
  ShareAll = 7;
  OpenExisting = 3;
  { SEQUENTIAL_SCAN; and BACKUP_SEMANTICS, without which a folder cannot be opened }
  FlagsFile = $08000000;
  FlagsFolder = $02000000;
  KindDisk = 1;
  AttributeFolder = $10;

{ an ordinary file, opened so that others may still rename or delete it }
function OpenPlainFile(const AFileName: string; out AFacts: THandleFacts): THandle;
begin
  Result := f_open(PWideChar(AFileName), AccessRead, ShareAll, nil, OpenExisting, FlagsFile, 0);
  if Result = NoFile then
    Exit;
  if (f_kind(Result) <> KindDisk) or not f_facts(Result, AFacts) or (AFacts.Attributes and AttributeFolder <> 0) then
  begin
    f_close(Result);
    Result := NoFile;
  end;
end;

{ where a handle really is, with every link on the way resolved }
function RealPath(AHandle: THandle): string;
begin
  var Needed := f_path(AHandle, nil, 0, 0);
  if Needed = 0 then
    Exit('');
  SetLength(Result, Needed);
  var Count := f_path(AHandle, PWideChar(Result), Needed, 0);
  if (Count = 0) or (Count >= Needed) then
    Exit('');
  SetLength(Result, Count);
end;

function RealFolder(const AFolder: string): string;
begin
  var Handle := f_open(PWideChar(AFolder), 0, ShareAll, nil, OpenExisting, FlagsFolder, 0);
  if Handle = NoFile then
    Exit('');
  Result := RealPath(Handle);
  f_close(Handle);
end;
{$ELSE}
type
  { what the reply needs of a file, in the shape of the Windows side }
  THandleFacts = record
    { as a FILETIME: 100 ns since 1601 }
    Written: Int64;
    SizeHigh: Cardinal;
    SizeLow: Cardinal;
  end;

const
  NoFile = THandle(-1);
  { of the x86-64 headers }
  OpenDirectory = $10000;
  OpenCloseOnExec = $80000;
  { seconds from 1601 to 1970 }
  EpochGap = 11644473600;

function f_close(AHandle: THandle): Boolean;
begin
  Result := fpClose(cint(AHandle)) = 0;
end;

{ the system is asked directly: the rtl's own conversion of names needs a unit that a program may not have }
function OpenBytes(const AFileName: string; AFlags: cint): THandle;
begin
  var Name := UTF8Encode(AFileName);
  repeat
    Result := THandle(fpOpen(PAnsiChar(Name), AFlags or OpenCloseOnExec));
  until (Result <> NoFile) or (fpgeterrno <> ESysEINTR);
end;

{ an ordinary file. Without O_NONBLOCK a pipe in the folder would hold the thread until somebody writes to it }
function OpenPlainFile(const AFileName: string; out AFacts: THandleFacts): THandle;
var
  Info: Stat;
begin
  Result := OpenBytes(AFileName, O_RDONLY or O_NONBLOCK or O_NOCTTY);
  if Result = NoFile then
    Exit;
  if (fpFStat(cint(Result), Info) <> 0) or not fpS_ISREG(Info.st_mode) then
  begin
    f_close(Result);
    Exit(NoFile);
  end;
  AFacts.Written := (Int64(Info.st_mtime) + EpochGap) * 10000000 + Int64(Info.st_mtime_nsec) div 100;
  AFacts.SizeHigh := Cardinal(UInt64(Info.st_size) shr 32);
  AFacts.SizeLow := Cardinal(Info.st_size);
end;

{ where a descriptor really is, with every link on the way resolved }
function RealPath(AHandle: THandle): string;
var
  Buffer: array[0..4095] of AnsiChar;
  Name: AnsiString;
begin
  Name := '/proc/self/fd/' + AnsiString(IntToStr(AHandle));
  var Count := fpReadLink(PAnsiChar(Name), @Buffer[0], SizeOf(Buffer));
  { a name that fills the buffer may have been cut }
  if (Count <= 0) or (Count >= SizeOf(Buffer)) then
    Exit('');
  var Bytes: UTF8String;
  SetString(Bytes, PAnsiChar(@Buffer[0]), Count);
  Result := UTF8ToString(Bytes);
end;

function RealFolder(const AFolder: string): string;
begin
  var Handle := OpenBytes(AFolder, O_RDONLY or OpenDirectory);
  if Handle = NoFile then
    Exit('');
  Result := RealPath(Handle);
  f_close(Handle);
end;
{$ENDIF}

{ TMemoryCollector }

constructor TMemoryCollector.Create(APromised: Int64);
begin
  inherited Create;
  FPromised := APromised;
end;

function TMemoryCollector.Take(AData: PByte; ACount: Integer): Boolean;
const
  FirstRoom = 64 * 1024;
begin
  if FCount + ACount > Length(FBytes) then
  begin
    { a promise costs the peer nothing, so memory follows what really came }
    var Room: Int64 := FCount + ACount;
    if Room < FirstRoom then
      Room := FirstRoom;
    if FCount > 0 then
      Room := Room * 2;
    if (FPromised >= FCount + ACount) and (Room > FPromised) then
      Room := FPromised;
    if Room > MaxInt then
      Room := MaxInt;
    if FCount + ACount > Room then
      Exit(False);
    SetLength(FBytes, Room);
  end;
  Move(AData^, FBytes[FCount], ACount);
  Inc(FCount, ACount);
  Result := True;
end;

function TMemoryCollector.Finish(AContext: THttpContext): Boolean;
begin
  if Length(FBytes) <> FCount then
    SetLength(FBytes, FCount);
  AContext.Request.Body := FBytes;
  { a form without a single value is just bytes }
  if (AContext.Request.BodyKind = hbForm) and (AContext.Request.Form.Count = 0) then
    AContext.Request.BodyKind := hbBytes;
  Result := True;
end;

{ TFileCollector }

constructor TFileCollector.Create(AFormBytes: Integer);
begin
  inherited Create;
  FFormBytes := AFormBytes;
end;

function TFileCollector.Take(AData: PByte; ACount: Integer): Boolean;
begin
  if FCount + ACount > Length(FBytes) then
  begin
    var Room := (FCount + ACount) * 2;
    { a piece never gets larger, and it is given away soon }
    if (FFormBytes = 0) and (Room > PieceBytes + ACount) then
      Room := PieceBytes + ACount;
    SetLength(FBytes, Room);
  end;
  Move(AData^, FBytes[FCount], ACount);
  Inc(FCount, ACount);
  if FCount > FFormBytes then
    FFormBytes := 0;
  Result := True;
end;

function TFileCollector.Finish(AContext: THttpContext): Boolean;
begin
  Result := True;
  if AContext.Request.BodyKind <> hbForm then
    Exit;
  if FFormBytes > 0 then
  begin
    AContext.Request.Body := Copy(FBytes, 0, FCount);
    if AContext.Request.Form.Count > 0 then
    begin
      FCount := 0;
      Exit;
    end;
    AContext.Request.Body := nil;
  end;
  { called a form, and none: what the asker wanted is a file }
  AContext.Request.BodyKind := hbBytes;
end;

function TFileCollector.TakePiece(ALast: Boolean): TBytes;
begin
  if (FCount = 0) or (not ALast and ((FFormBytes > 0) or (FCount < PieceBytes))) then
    Exit(nil);
  Result := FBytes;
  FBytes := nil;
  SetLength(Result, FCount);
  FCount := 0;
end;

{ TFormCollector }

constructor TFormCollector.Create(const ABoundary, ANamedFolder, AFolder: string; AMemoryBytes: Integer);
begin
  inherited Create;
  FReader := TMultipartReader.Create(ABoundary);
  FNamedFolder := ANamedFolder;
  FFolder := AFolder;
  FMemoryBytes := AMemoryBytes;
end;

destructor TFormCollector.Destroy;
begin
  FFile.Free;
  { those that were not handed on }
  for var FileName in FFiles do
    System.SysUtils.DeleteFile(FileName);
  FReader.Free;
  inherited;
end;

function TFormCollector.FailStatus: Integer;
begin
  Result := if FStoreFailed then 500 else 400;
end;

procedure TFormCollector.OpenFile;
begin
  var FileName := NewBodyFileName(BodyFolder(FNamedFolder, FFolder));
  FFile := NewBodyStream(FileName);
  FFiles := FFiles + [FileName];
  FParts[FPartCount - 1].TempFile := FileName;
  if FBuffered > 0 then
    FFile.WriteBuffer(FBuffer[0], FBuffered);
  FBuffer := nil;
  FBuffered := 0;
end;

procedure TFormCollector.Store(AData: PByte; ACount: Integer);
begin
  Inc(FParts[FPartCount - 1].Size, ACount);
  if (FFile = nil) and (FBuffered + ACount > FMemoryBytes) then
    OpenFile;
  if FFile <> nil then
  begin
    FFile.WriteBuffer(AData^, ACount);
    Exit;
  end;

  if FBuffered + ACount > Length(FBuffer) then
    SetLength(FBuffer, (FBuffered + ACount) * 3 div 2 + 64);
  Move(AData^, FBuffer[FBuffered], ACount);
  Inc(FBuffered, ACount);
end;

procedure TFormCollector.EndPart;
begin
  if FFile <> nil then
    FreeAndNil(FFile)
  else
  begin
    SetLength(FBuffer, FBuffered);
    FParts[FPartCount - 1].Data := FBuffer;
  end;
  FBuffer := nil;
  FBuffered := 0;
end;

function TFormCollector.Take(AData: PByte; ACount: Integer): Boolean;
begin
  FReader.Feed(AData, ACount);
  try
    for var I := 0 to FReader.EventCount - 1 do
    begin
      var Event := FReader.Events[I];
      case Event.Kind of
        mePartBegin:
          begin
            if FPartCount = Length(FParts) then
              SetLength(FParts, FPartCount * 2 + 4);
            var Head := FReader.Parts[Event.PartNo];
            FParts[FPartCount].Name := Head.Name;
            FParts[FPartCount].FileName := Head.FileName;
            FParts[FPartCount].ContentType := Head.ContentType;
            FParts[FPartCount].IsFile := Head.IsFile;
            FParts[FPartCount].Headers := Head.Headers;
            Inc(FPartCount);
          end;
        meData:
          Store(Event.Data, Event.Count);
        mePartEnd:
          EndPart;
        meFailed:
          Exit(False);
      end;
    end;
  except
    { a full disk, a folder that cannot be written: not the peer's fault }
    on Exception do
    begin
      FStoreFailed := True;
      Exit(False);
    end;
  end;
  Result := True;
end;

function TFormCollector.Finish(AContext: THttpContext): Boolean;
begin
  Result := FReader.Complete;
  if not Result then
    Exit;
  SetLength(FParts, FPartCount);
  AContext.Request.Parts := FParts;
  AContext.TempFiles := FFiles;
  FFiles := nil;
end;

function NewBodyCollector(AContext: THttpContext): TBodyCollector;
var
  Boundary: string;
begin
  var Request: ^THttpRequest := @AContext.Request;
  var Options: PHttpServerOptions := @AContext.Connection.Rules.Options;
  if Request.BodyKind <> hbParts then
  begin
    if AContext.BodyStore = nil then
      Exit(TMemoryCollector.Create(Request.ContentLength));
    Exit(TFileCollector.Create(if Request.BodyKind = hbForm then Options.UploadMemoryBytes else 0));
  end;
  if not TryGetMultipartBoundary(Request.Headers['Content-Type'], Boundary) then
    Exit(nil);
  Result := TFormCollector.Create(Boundary, AContext.BodyFolder, Options.UploadFolder, Options.UploadMemoryBytes);
end;

{ ranges and validators }

function TryReadPosition(const AText: string; out AValue: Int64): Boolean;
begin
  AValue := 0;
  if (AText = '') or (Length(AText) > 18) then
    Exit(False);
  for var Letter in AText do
  begin
    if not (Letter in ['0'..'9']) then
      Exit(False);
    AValue := AValue * 10 + Ord(Letter) - Ord('0');
  end;
  Result := True;
end;

function ReadByteRange(const AText: string; ASize: Int64): TByteRange;
var
  First, Last: Int64;
begin
  Result.Kind := brWhole;
  Result.First := 0;
  Result.Count := ASize;
  var Mark := Pos('=', AText);
  if (Mark = 0) or not SameAsciiText(TrimBlanks(Copy(AText, 1, Mark - 1)), 'bytes') then
    Exit;
  var Ends := Copy(AText, Mark + 1).Split(['-']);
  if Length(Ends) <> 2 then
    Exit;
  var Left := TrimBlanks(Ends[0]);
  var Right := TrimBlanks(Ends[1]);

  if Left = '' then
  begin
    { the last so many bytes }
    if not TryReadPosition(Right, Last) then
      Exit;
    if (Last = 0) or (ASize = 0) then
    begin
      Result.Kind := brOutside;
      Exit;
    end;
    if Last > ASize then
      Last := ASize;
    Result.Kind := brPart;
    Result.First := ASize - Last;
    Result.Count := Last;
    Exit;
  end;

  if not TryReadPosition(Left, First) then
    Exit;
  Last := ASize - 1;
  if (Right <> '') and (not TryReadPosition(Right, Last) or (Last < First)) then
    Exit;
  if First >= ASize then
  begin
    Result.Kind := brOutside;
    Exit;
  end;
  if Last >= ASize then
    Last := ASize - 1;
  Result.Kind := brPart;
  Result.First := First;
  Result.Count := Last - First + 1;
end;

function WithoutWeakMark(const ATag: string): string;
begin
  Result := if ATag.StartsWith('W/') then ATag.Substring(2) else ATag;
end;

function EntityTagListed(const AList, ATag: string): Boolean;
begin
  if TrimBlanks(AList) = '*' then
    Exit(True);
  if ATag = '' then
    Exit(False);

  { a comma may be inside the quotes, so the tags are taken one by one }
  var Wanted := WithoutWeakMark(ATag);
  var Position := 1;
  while Position <= Length(AList) do
  begin
    var Start := Pos('"', AList, Position);
    if Start = 0 then
      Exit(False);
    var Finish := Pos('"', AList, Start + 1);
    if Finish = 0 then
      Exit(False);
    if Copy(AList, Start, Finish - Start + 1) = Wanted then
      Exit(True);
    Position := Finish + 1;
  end;
  Result := False;
end;

function AttachmentText(const AFileName: string): string;
begin
  var Plain := '';
  for var Letter in AFileName do
    if (Letter < ' ') or (Letter > '~') or (Letter in ['"', '\', '%']) then
      Plain := Plain + '_'
    else
      Plain := Plain + Letter;
  Result := 'attachment; filename="' + Plain + '"';
  if Plain <> AFileName then
    Result := Result + '; filename*=UTF-8''''' + EncodeUrlText(AFileName);
end;

{ FILETIME: 100 ns since 1601 }
function MomentOf(AFileTime: Int64): TDateTime;
const
  TicksPerSecond = 10000000;
  { 1601-01-01 in the days of TDateTime }
  FirstDay = -109205;
begin
  { whole seconds, as the header has them }
  Result := FirstDay + (AFileTime div TicksPerSecond) / SecsPerDay;
end;

{ takes the handle over }
function ReplyOpened(const AReply: THttpReply; AHandle: THandle; const AFacts: THandleFacts;
  const AFileName: string): Boolean;
var
  Since: TDateTime;
begin
  var Stream := TFileStream.Create(AHandle, AFileName);
  try
    var Size := Int64(AFacts.SizeHigh) shl 32 or AFacts.SizeLow;
    var Request := AReply.Request;
    if AReply.ContentType = '' then
      AReply.ContentType := MediaTypeOfFile(AFileName);
    var Changed := MomentOf(AFacts.Written);
    { somebody above may know better, for instance the version of what the file was made from }
    if AReply.Headers['Last-Modified'] = '' then
      AReply.Headers['Last-Modified'] := HttpDateText(Changed)
    else if not TryParseHttpDate(AReply.Headers['Last-Modified'], NowUTC, Changed) then
      Changed := 0;
    if AReply.Headers['ETag'] = '' then
      AReply.Headers['ETag'] := '"' + IntToHex(AFacts.Written, 1) + '-' + IntToHex(Size, 1) + '"';
    AReply.Headers['Accept-Ranges'] := 'bytes';

    { conditions and ranges are about reading the file, not about what a POST brought }
    var IsRead := ((Request.Method = 'GET') or (Request.Method = 'HEAD')) and (AReply.Status = 200);
    if IsRead then
    begin
      var Tag := AReply.Headers['ETag'];
      var Unchanged := False;
      { RFC 9110 13.2.2: the tag decides when it is there }
      if Request.Headers.Has('If-None-Match') then
        Unchanged := EntityTagListed(Request.Headers['If-None-Match'], Tag)
      else if TryParseHttpDate(Request.Headers['If-Modified-Since'], NowUTC, Since) then
        { half a second for what adding days and seconds loses }
        Unchanged := (Changed <> 0) and (Changed <= Since + 0.5 / SecsPerDay);
      if Unchanged then
      begin
        AReply.Status := 304;
        Exit(AReply.Bytes(nil));
      end;

      var Asked := Request.Headers['Range'];
      var Condition := Request.Headers['If-Range'];
      if (Asked <> '') and (Request.Method = 'GET') and ((Condition = '') or ((Condition = Tag) and not Tag.StartsWith('W/'))) then
      begin
        var Range := ReadByteRange(Asked, Size);
        case Range.Kind of
          brOutside:
            begin
              AReply.Status := 416;
              AReply.Headers['Content-Range'] := 'bytes */' + IntToStr(Size);
              AReply.ContentType := 'text/plain; charset=utf-8';
              Exit(AReply.Bytes(nil));
            end;
          brPart:
            begin
              AReply.Status := 206;
              AReply.Headers['Content-Range'] := Format('bytes %d-%d/%d',
                [Range.First, Range.First + Range.Count - 1, Size]);
              Stream.Position := Range.First;
              var Part := Stream;
              Stream := nil;
              Exit(AReply.Stream(Part, True, Range.Count));
            end;
        end;
      end;
    end;

    var Whole := Stream;
    Stream := nil;
    Result := AReply.Stream(Whole, True, Size);
  finally
    Stream.Free;
  end;
end;

function ReplyFile(const AReply: THttpReply; const AFileName: string): Boolean;
var
  Facts: THandleFacts;
begin
  if AReply.Sent then
    Exit(False);
  var Handle := OpenPlainFile(AFileName, Facts);
  if Handle = NoFile then
    Exit(AReply.SendStatus(404));
  Result := ReplyOpened(AReply, Handle, Facts, AFileName);
end;

function ReplyDownload(const AReply: THttpReply; const AFileName, AName: string): Boolean;
var
  Facts: THandleFacts;
begin
  if AReply.Sent then
    Exit(False);
  var Handle := OpenPlainFile(AFileName, Facts);
  if Handle = NoFile then
    Exit(AReply.SendStatus(404));
  AReply.Headers['Content-Disposition'] := AttachmentText(if AName = '' then TPath.GetFileName(AFileName) else AName);
  Result := ReplyOpened(AReply, Handle, Facts, AFileName);
end;

{ the file ARest names below AFolder, opened; NoFile if there is none that may be shown }
function FileInFolder(const AFolder, ARest: string; out AFileName: string; out AFacts: THandleFacts): THandle;
begin
  Result := NoFile;
  if (AFolder = '') or not IsSafeRelativeFilePath(ARest) then
    Exit;
  AFileName := TPath.Combine(AFolder, ARest.Replace('/', PathDelim));
  Result := OpenPlainFile(AFileName, AFacts);
  if Result = NoFile then
    Exit;

  { a link, a junction or another name of the same file may lead anywhere }
  var Root := RealFolder(AFolder);
  if (Root <> '') and not Root.EndsWith(PathDelim) then
    Root := Root + PathDelim;
  var Real := Copy(RealPath(Result), 1, Length(Root));
  { names that differ only in case are one folder on Windows and two on Linux }
  if (Root = '') or not {$IFDEF MSWINDOWS}SameText(Real, Root){$ELSE}(Real = Root){$ENDIF} then
  begin
    f_close(Result);
    Result := NoFile;
  end;
end;

function StaticFolder(const APrefix, AFolder: string): THttpHandler;
begin
  var Skipped := Length(APrefix);
  while (Skipped > 0) and (APrefix[Skipped] = '/') do
    Dec(Skipped);
  if (Skipped > 0) and (APrefix[1] <> '/') then
    Inc(Skipped);
  { '' stays '': no folder at all, not the current one }
  var Folder := if AFolder = '' then '' else ExcludeTrailingPathDelimiter(TPath.GetFullPath(AFolder));

  Result :=
    procedure(AContext: THttpContext)
    var
      FileName: string;
      Facts: THandleFacts;
    begin
      if (AContext.Request.Method <> 'GET') and (AContext.Request.Method <> 'HEAD') then
        Exit;
      { the slash after the prefix goes too }
      var Rest := Copy(AContext.Request.Path, Skipped + 2);
      if Rest.EndsWith('/') then
        Exit;
      var Handle := FileInFolder(Folder, Rest, FileName, Facts);
      if Handle <> NoFile then
        ReplyOpened(AContext.Reply, Handle, Facts, FileName);
    end;
end;

procedure ServeFolder(ARouter: THttpRouter; const APrefix, AFolder: string);
begin
  ARouter.Use(APrefix, StaticFolder(APrefix, AFolder));
end;

end.
