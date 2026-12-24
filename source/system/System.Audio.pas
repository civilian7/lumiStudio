unit System.Audio;

// Speech recorded and played: lumiaudio.dll. The microphone goes to Ogg Opus (48 kHz mono, 32 kbit/s: about 14 MB an
// hour) with the noise taken out on the way (DeepFilterNet3, in the DLL; nothing leaves the machine).
//
// Note: nothing here calls back. Ask for State from a timer (every 50 to 200 ms does for a level bar and a clock).
// Note: the noise cannot be put back: what is recorded is what is kept. For speech recognition ndMild loses less than
//   ndStrong.
// Note: one recorder or player belongs to one thread at a time; different ones may run on different threads.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

const
  AudioDll = 'lumiaudio.dll';

type
  EAudioError = class(Exception);

  TAudioDevice = record
    /// <summary>What Start and Open take.</summary>
    Id: string;
    /// <summary>The name Windows shows.</summary>
    Name: string;
    IsDefault: Boolean;
  end;

  /// <summary>How much of the noise is taken out: none, up to 18 dB, all of it.</summary>
  TNoiseReduction = (nrOff, nrMild, nrStrong);

  TAudioStatus = (asRunning, asPaused, asFailed, asAtEnd);

  TAudioState = record
    /// <summary>Recorder: the sound taken so far. Player: the position. Milliseconds.</summary>
    Position: Int64;
    /// <summary>Player: the whole length. Milliseconds.</summary>
    Length: Int64;
    /// <summary>The loudest sample since the last time it was asked for, 0 to 1.</summary>
    Peak: Single;
    Status: TAudioStatus;
    /// <summary>asFailed: why (the microphone unplugged ...).</summary>
    Error: string;
    /// <summary>Recorder: the machine is too slow, the noise is no longer taken out.</summary>
    Resting: Boolean;
  end;

  /// <summary>lumiaudio.dll's face, and what needs no device.</summary>
  TAudio = class
  public
    /// <summary>Whether the DLL is there (loaded on the first call).</summary>
    class function Available: Boolean; static;
    /// <summary>The DLL's version; empty without it.</summary>
    class function Version: string; static;
    class function Microphones: TArray<TAudioDevice>; static;
    class function Speakers: TArray<TAudioDevice>; static;
    /// <summary>48 kHz mono samples (-1 to 1) to an Ogg Opus file.</summary>
    class function Encode(const APcm: TArray<Single>; ANoise: TNoiseReduction = nrOff): TBytes; static;
    /// <summary>An Ogg Opus file to mono samples. ARate: 8000, 12000, 16000 (speech recognition), 24000 or 48000.</summary>
    class function Decode(const AFile: TBytes; ARate: Integer = 16000): TArray<Single>; static;
  end;

  /// <summary>The microphone to an Ogg Opus file.</summary>
  /// <remarks>Tell the people in the room, and have their consent, before Start.</remarks>
  TAudioRecorder = class
  private
    FHandle: Pointer;
    FBytes: TMemoryStream;
    function GetRecording: Boolean;
    procedure Keep;
  public
    constructor Create;
    /// <summary>Stops; what Finish did not give is thrown away.</summary>
    destructor Destroy; override;
    /// <summary>Starts. ADeviceId: empty for the default microphone.</summary>
    /// <exception cref="EAudioError">No microphone, or Windows does not allow it.</exception>
    procedure Start(ANoise: TNoiseReduction = nrStrong; const ADeviceId: string = '');
    procedure Pause;
    procedure Resume;
    function State: TAudioState;
    /// <summary>The file so far, playable as it is: save it now and then and a crash loses only what came after.</summary>
    function Snapshot: TBytes;
    /// <summary>Stops and gives the file. A microphone lost on the way: the file up to then.</summary>
    function Finish: TBytes;
    /// <summary>Stops and throws the sound away.</summary>
    procedure Cancel;
    /// <summary>Between Start and Finish or Cancel, paused too.</summary>
    property Recording: Boolean read GetRecording;
  end;

  /// <summary>Plays an Ogg Opus file held in memory.</summary>
  TAudioPlayer = class
  private
    FHandle: Pointer;
    function GetOpened: Boolean;
  public
    destructor Destroy; override;
    /// <summary>Opens, paused at the start. ADeviceId: empty for the default speakers.</summary>
    /// <exception cref="EAudioError">Not an Ogg Opus file, or no sound in it.</exception>
    procedure Open(const AFile: TBytes; const ADeviceId: string = '');
    /// <summary>Plays; at the end, from the start again. A device that fails shows in State.</summary>
    procedure Play;
    procedure Pause;
    /// <summary>Goes to a place, playing or paused. Milliseconds.</summary>
    procedure Seek(APosition: Int64);
    function State: TAudioState;
    procedure Close;
    property Opened: Boolean read GetOpened;
  end;

resourcestring
  SAudioNotFound = '%s is not there: sound cannot be recorded or played';
  SAudioNotRecording = 'Nothing is being recorded';
  SAudioRecording = 'A recording is under way already';
  SAudioNotOpened = 'No sound is open';

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.DllLoader,
  System.Json;
{$ENDREGION}

type
  // byte for byte the DLL's structures (third_party\src\audio\src\lib.rs): change them with it
  TNativeBytes = record
    Data: PByte;
    Len: NativeUInt;
  end;

  TNativeState = record
    PositionMs: UInt64;
    LengthMs: UInt64;
    Peak: Single;
    Status: Integer;
    Resting: Integer;
  end;

const
  NOISE_LIMIT: array[TNoiseReduction] of Single = (0, 18, 100);

var
  DllHandle: HMODULE = 0;
  DllTried: Boolean = False;
  LoadLock: TObject;

  NativeVersion: function: PAnsiChar; cdecl = nil;
  NativeLastError: function: PAnsiChar; cdecl = nil;
  NativeFree: procedure(var ABytes: TNativeBytes); cdecl = nil;
  NativeDevices: function(APlayback: Integer; out ABytes: TNativeBytes): Integer; cdecl = nil;
  NativeEncode: function(APcm: PSingle; ACount: NativeUInt; ALimit: Single; out ABytes: TNativeBytes): Integer; cdecl = nil;
  NativeDecode: function(AData: PByte; ALen: NativeUInt; ARate: Integer; out ABytes: TNativeBytes): Integer; cdecl = nil;
  RecorderStart: function(ADevice: PAnsiChar; ADeviceLen: NativeUInt; ALimit: Single; out AHandle: Pointer): Integer; cdecl = nil;
  RecorderPause: function(AHandle: Pointer; APaused: Integer): Integer; cdecl = nil;
  RecorderState: function(AHandle: Pointer; out AState: TNativeState): Integer; cdecl = nil;
  RecorderTake: function(AHandle: Pointer; out ABytes: TNativeBytes): Integer; cdecl = nil;
  RecorderFinish: function(AHandle: Pointer; out ABytes: TNativeBytes): Integer; cdecl = nil;
  RecorderFree: procedure(AHandle: Pointer); cdecl = nil;
  PlayerOpen: function(AData: PByte; ALen: NativeUInt; ADevice: PAnsiChar; ADeviceLen: NativeUInt; out AHandle: Pointer): Integer; cdecl = nil;
  PlayerPlay: function(AHandle: Pointer; APlaying: Integer): Integer; cdecl = nil;
  PlayerSeek: function(AHandle: Pointer; APosition: UInt64): Integer; cdecl = nil;
  PlayerState: function(AHandle: Pointer; out AState: TNativeState): Integer; cdecl = nil;
  PlayerFree: procedure(AHandle: Pointer); cdecl = nil;

function EnsureLoaded: Boolean;
var
  Complete: Boolean;

  function Entry(const AName: string): Pointer;
  begin
    Result := GetProcAddress(DllHandle, PAnsiChar(AnsiString('lumi_audio_' + AName)));
    if Result = nil then
      Complete := False;
  end;

begin
  TMonitor.Enter(LoadLock);
  try
    if DllTried then
      Exit(DllHandle <> 0);
    DllTried := True;
    DllHandle := TDllLoader.Load(AudioDll);
    if DllHandle = 0 then
      Exit(False);
    Complete := True;
    @NativeVersion := Entry('version');
    @NativeLastError := Entry('last_error');
    @NativeFree := Entry('free');
    @NativeDevices := Entry('devices');
    @NativeEncode := Entry('encode');
    @NativeDecode := Entry('decode');
    @RecorderStart := Entry('recorder_start');
    @RecorderPause := Entry('recorder_pause');
    @RecorderState := Entry('recorder_state');
    @RecorderTake := Entry('recorder_take');
    @RecorderFinish := Entry('recorder_finish');
    @RecorderFree := Entry('recorder_free');
    @PlayerOpen := Entry('player_open');
    @PlayerPlay := Entry('player_play');
    @PlayerSeek := Entry('player_seek');
    @PlayerState := Entry('player_state');
    @PlayerFree := Entry('player_free');
    // one missing: an old DLL - not half usable
    if not Complete then
    begin
      FreeLibrary(DllHandle);
      DllHandle := 0;
    end;
    Result := Complete;
  finally
    TMonitor.Exit(LoadLock);
  end;
end;

procedure NeedDll;
begin
  if not EnsureLoaded then
    raise EAudioError.CreateFmt(SAudioNotFound, [AudioDll]);
end;

procedure Check(AResult: Integer);
begin
  if AResult <> 0 then
    raise EAudioError.Create(UTF8ToString(NativeLastError));
end;

// the DLL's bytes copied, and given back to it
function Taken(var ABytes: TNativeBytes): TBytes;
begin
  try
    Result := nil;
    SetLength(Result, ABytes.Len);
    if ABytes.Len > 0 then
      Move(ABytes.Data^, Result[0], ABytes.Len);
  finally
    NativeFree(ABytes);
  end;
end;

function TakenSamples(var ABytes: TNativeBytes): TArray<Single>;
begin
  try
    Result := nil;
    SetLength(Result, ABytes.Len div SizeOf(Single));
    if Length(Result) > 0 then
      Move(ABytes.Data^, Result[0], Length(Result) * SizeOf(Single));
  finally
    NativeFree(ABytes);
  end;
end;

function Converted(const AState: TNativeState): TAudioState;
begin
  Result := Default(TAudioState);
  Result.Position := Int64(AState.PositionMs);
  Result.Length := Int64(AState.LengthMs);
  Result.Peak := AState.Peak;
  Result.Resting := AState.Resting <> 0;
  case AState.Status of
    0: Result.Status := asRunning;
    1: Result.Status := asPaused;
    3: Result.Status := asAtEnd;
  else
    Result.Status := asFailed;
    Result.Error := UTF8ToString(NativeLastError);
  end;
end;

function Devices(APlayback: Boolean): TArray<TAudioDevice>;
begin
  NeedDll;
  Result := nil;
  var Native: TNativeBytes;
  Check(NativeDevices(Ord(APlayback), Native));
  var Text := Taken(Native);
  var List := TJsonBaseObject.ParseUtf8(PAnsiChar(PByte(Text)), Length(Text)) as TJsonArray;
  try
    SetLength(Result, List.Count);
    for var I := 0 to List.Count - 1 do
    begin
      Result[I].Id := List.O[I].S['id'];
      Result[I].Name := List.O[I].S['name'];
      Result[I].IsDefault := List.O[I].B['default'];
    end;
  finally
    List.Free;
  end;
end;

{$REGION 'TAudio'}
class function TAudio.Available: Boolean;
begin
  Result := EnsureLoaded;
end;

class function TAudio.Version: string;
begin
  Result := '';
  if EnsureLoaded then
    Result := UTF8ToString(NativeVersion);
end;

class function TAudio.Microphones: TArray<TAudioDevice>;
begin
  Result := Devices(False);
end;

class function TAudio.Speakers: TArray<TAudioDevice>;
begin
  Result := Devices(True);
end;

class function TAudio.Encode(const APcm: TArray<Single>; ANoise: TNoiseReduction): TBytes;
begin
  NeedDll;
  var Native: TNativeBytes;
  Check(NativeEncode(PSingle(APcm), Length(APcm), NOISE_LIMIT[ANoise], Native));
  Result := Taken(Native);
end;

class function TAudio.Decode(const AFile: TBytes; ARate: Integer): TArray<Single>;
begin
  NeedDll;
  var Native: TNativeBytes;
  Check(NativeDecode(PByte(AFile), Length(AFile), ARate, Native));
  Result := TakenSamples(Native);
end;
{$ENDREGION}

{$REGION 'TAudioRecorder'}
constructor TAudioRecorder.Create;
begin
  inherited Create;
  FBytes := TMemoryStream.Create;
end;

destructor TAudioRecorder.Destroy;
begin
  Cancel;
  FBytes.Free;
  inherited Destroy;
end;

function TAudioRecorder.GetRecording: Boolean;
begin
  Result := FHandle <> nil;
end;

procedure TAudioRecorder.Start(ANoise: TNoiseReduction; const ADeviceId: string);
begin
  if FHandle <> nil then
    raise EAudioError.Create(SAudioRecording);
  NeedDll;
  FBytes.Clear;
  var Id := UTF8Encode(ADeviceId);
  var Handle: Pointer := nil;
  Check(RecorderStart(PAnsiChar(Id), Length(Id), NOISE_LIMIT[ANoise], Handle));
  FHandle := Handle;
end;

procedure TAudioRecorder.Pause;
begin
  if FHandle <> nil then
    Check(RecorderPause(FHandle, 1));
end;

procedure TAudioRecorder.Resume;
begin
  if FHandle <> nil then
    Check(RecorderPause(FHandle, 0));
end;

function TAudioRecorder.State: TAudioState;
begin
  if FHandle = nil then
    raise EAudioError.Create(SAudioNotRecording);
  var Native: TNativeState;
  Check(RecorderState(FHandle, Native));
  Result := Converted(Native);
end;

procedure TAudioRecorder.Keep;
begin
  var Native: TNativeBytes;
  Check(RecorderTake(FHandle, Native));
  try
    FBytes.WriteBuffer(Native.Data^, Native.Len);
  finally
    NativeFree(Native);
  end;
end;

function TAudioRecorder.Snapshot: TBytes;
begin
  if FHandle = nil then
    raise EAudioError.Create(SAudioNotRecording);
  Keep;
  Result := nil;
  SetLength(Result, FBytes.Size);
  if FBytes.Size > 0 then
    Move(FBytes.Memory^, Result[0], FBytes.Size);
end;

function TAudioRecorder.Finish: TBytes;
begin
  if FHandle = nil then
    raise EAudioError.Create(SAudioNotRecording);
  Keep;
  // gone after the call, whatever it says
  var Handle := FHandle;
  FHandle := nil;
  var Native: TNativeBytes;
  Check(RecorderFinish(Handle, Native));
  var Last := Taken(Native);
  Result := nil;
  SetLength(Result, FBytes.Size + Length(Last));
  if FBytes.Size > 0 then
    Move(FBytes.Memory^, Result[0], FBytes.Size);
  if Length(Last) > 0 then
    Move(Last[0], Result[FBytes.Size], Length(Last));
  FBytes.Clear;
end;

procedure TAudioRecorder.Cancel;
begin
  if FHandle <> nil then
    RecorderFree(FHandle);
  FHandle := nil;
  if FBytes <> nil then
    FBytes.Clear;
end;
{$ENDREGION}

{$REGION 'TAudioPlayer'}
destructor TAudioPlayer.Destroy;
begin
  Close;
  inherited Destroy;
end;

function TAudioPlayer.GetOpened: Boolean;
begin
  Result := FHandle <> nil;
end;

procedure TAudioPlayer.Open(const AFile: TBytes; const ADeviceId: string);
begin
  Close;
  NeedDll;
  var Id := UTF8Encode(ADeviceId);
  var Handle: Pointer := nil;
  Check(PlayerOpen(PByte(AFile), Length(AFile), PAnsiChar(Id), Length(Id), Handle));
  FHandle := Handle;
end;

procedure TAudioPlayer.Play;
begin
  if FHandle = nil then
    raise EAudioError.Create(SAudioNotOpened);
  Check(PlayerPlay(FHandle, 1));
end;

procedure TAudioPlayer.Pause;
begin
  if FHandle <> nil then
    Check(PlayerPlay(FHandle, 0));
end;

procedure TAudioPlayer.Seek(APosition: Int64);
begin
  if FHandle = nil then
    raise EAudioError.Create(SAudioNotOpened);
  if APosition < 0 then
    APosition := 0;
  Check(PlayerSeek(FHandle, UInt64(APosition)));
end;

function TAudioPlayer.State: TAudioState;
begin
  if FHandle = nil then
    raise EAudioError.Create(SAudioNotOpened);
  var Native: TNativeState;
  Check(PlayerState(FHandle, Native));
  Result := Converted(Native);
end;

procedure TAudioPlayer.Close;
begin
  if FHandle <> nil then
    PlayerFree(FHandle);
  FHandle := nil;
end;
{$ENDREGION}

initialization
  LoadLock := TObject.Create;

finalization
  // Not unloaded: a recorder or player freed later than this unit would call into nothing.
  LoadLock.Free;

end.
