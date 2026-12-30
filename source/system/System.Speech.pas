/// <summary>
///   Reads text aloud with the voices built into Windows.
/// </summary>
/// <remarks>
///   <code>
///   Speech1.Speak('저장했습니다.');            // stops what is being read and reads this. Does not wait
///   Speech1.Append('다음 전표로 넘어갑니다.');  // reads this after what is being read finishes
///   Speech1.SaveToFile('안내 말씀 드립니다.', 'C:\안내.wav');
///   </code>
///   <para>To call from anywhere without dropping a component:</para>
///   <code>
///   TSpeech.Instance.Speak('안녕하십니까', 'ko');
///   </code>
///   <para>There is nothing to install or deploy, and no internet is used. However, the voices are only those
///   installed in that PC's Windows and differ from PC to PC. A PC without a Korean voice cannot read Hangul:
///   check with <see cref="TSpeech.CanSpeak"/>.</para>
///   <para>On a form, use it from the main thread. To use it from another thread, create, call and free it all on
///   that thread. Events arrive through the message loop of the creating thread. A console program without a message
///   loop waits with <see cref="TSpeech.WaitFor"/>.</para>
/// </remarks>
unit System.Speech;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Win32.Media.Speech;
{$ENDREGION}

type
  /// <summary>Exception raised when reading fails. <c>ErrorCode</c> is the error code (HRESULT) of Windows
/// speech.</summary>
  ESpeech = class(Exception)
  strict private
    FErrorCode: HRESULT;
  public
    constructor Create(AErrorCode: HRESULT; const AMessage: string);

    property ErrorCode: HRESULT read FErrorCode;
  end;

  TSpeechGender = (sgUnknown, sgFemale, sgMale);

  /// <summary>One installed voice.</summary>
  TSpeechVoiceInfo = record
    /// <summary>The name within Windows. Can be assigned to <c>Voice</c>.</summary>
    Id: string;
    /// <summary>The name to show the user. Can be assigned to <c>Voice</c>.</summary>
    Name: string;
    /// <summary>Language: <c>ko-KR</c>, <c>en-US</c> ... An empty string if unknown.</summary>
    Language: string;
    Gender: TSpeechGender;
  end;

  /// <summary>One device that can output sound.</summary>
  TSpeechOutputInfo = record
    Id: string;
    Name: string;
  end;

  /// <summary>One piece of text for the engine to read.</summary>
  TSpeechRequest = record
    Text: string;
    /// <summary><c>ko</c>, <c>en-US</c> ... If empty, the engine decides from the text.</summary>
    Language: string;
    /// <summary>The engine's voice name. If empty, the engine's default voice.</summary>
    Voice: string;
    /// <summary>-10 to 10. Same as <c>TSpeech.Rate</c>.</summary>
    Rate: Integer;
    /// <summary><c>Rate</c> as a multiplier: 0 is 1.0, 10 is 3.0, -10 is about 0.33.</summary>
    function Speed: Double;
  end;

  /// <summary>The receiver of the sound an engine produces.</summary>
  ISpeechSink = interface
    ['{5E0B6E5B-0C0F-4C3B-9D0B-6B8E6B2C7A11}']
    /// <summary>The next piece of sound: 16-bit, mono, at the engine's <c>SampleRate</c>. It is played as it
/// arrives.</summary>
    procedure Write(const ASamples: TBytes);
    /// <summary>No more needs to be produced. The engine asks often while producing, and when this is True it drops
/// what it was doing and returns.</summary>
    function Cancelled: Boolean;
  end;

  /// <summary>
  ///   Something that turns text into sound. The shape is the same whether it is produced on this PC or by calling a
  ///   service. Register it with <c>TSpeech.RegisterEngine</c> and use it by putting its name in <c>TSpeech.Engine</c>.
  /// </summary>
  /// <remarks><c>TSpeech</c> handles queuing, playback, pause, volume, device and events.</remarks>
  ISpeechEngine = interface
    ['{B1C7C1B0-2E53-4B0E-8E0B-3F1D9A6C5D22}']
    /// <summary>The name to put in <c>TSpeech.Engine</c>.</summary>
    function Name: string;
    /// <summary>Sends the text to be read outside this PC.</summary>
    function Remote: Boolean;
    /// <summary>Samples per second of the produced sound. Does not change.</summary>
    function SampleRate: Integer;
    function Voices: TArray<TSpeechVoiceInfo>;
    /// <summary>Why it cannot be used now (no key or model). An empty string if it can. Must answer
/// immediately.</summary>
    function Problem: string;
    /// <summary>Produces the sound, hands it over, and returns when all of it is produced. May be called on a
/// background thread, and from several threads at once.</summary>
    /// <exception cref="Exception">It could not be produced. The message goes to <c>OnError</c>.</exception>
    procedure Synthesize(const ARequest: TSpeechRequest; const ASink: ISpeechSink);
  end;

  TSpeechEvent = procedure(Sender: TObject; const AText: string) of object;
  TSpeechErrorEvent = procedure(Sender: TObject; const AText, AMessage: string) of object;
  /// <param name="AStart">Position of the word being read now. The first character is 1.</param>
  TSpeechWordEvent = procedure(Sender: TObject; const AText: string; AStart, ALength: Integer) of object;

  /// <summary>A component that reads text, with the voices built into Windows or with the engine named in
/// <c>Engine</c>.</summary>
  TSpeech = class(TComponent)
  strict private
    type
      TSpokenText = record
        Text: string;
        { the sound the engine produces. nil if the text is read by a Windows voice }
        Sound: ISpeechSink;
      end;
    class var FInstance: TSpeech;
  strict private
    FAppliedOutput: string;
    FAppliedVoice: string;
    FEngine: string;
    FFallBack: Boolean;
    FOutput: string;
    FPaused: Boolean;
    { queue of text waiting for the engines to produce it. Created on first use }
    FQueue: IInterface;
    FRate: Integer;
    { texts handed over for reading. The key is the number the voice assigned }
    FTexts: TDictionary<Cardinal, TSpokenText>;
    FVoice: string;
    FVoiceObject: ISpVoice;
    FVolume: Integer;
    FWindow: HWND;

    FOnError: TSpeechErrorEvent;
    FOnFinish: TSpeechEvent;
    FOnStart: TSpeechEvent;
    FOnWord: TSpeechWordEvent;
    procedure AppendMade(const AEngine: ISpeechEngine; const AText, ALanguage: string);
    procedure AppendRead(const AText, AVoiceName, ALanguage: string);
    procedure ApplyOutput;
    procedure DropEvents;
    function  GetSpeaking: Boolean;
    procedure HandleEvents;
    procedure Prepare;
    function  RequestOf(const AText, ALanguage: string): TSpeechRequest;
    function  UsableEngine: ISpeechEngine;
    procedure SetPaused(AValue: Boolean);
    procedure SetRate(AValue: Integer);
    procedure SetVolume(AValue: Integer);
    procedure WndProc(var AMessage: TMessage);
    class function GetInstance: TSpeech; static;
  private
    class procedure FreeInstanceObject; static;
  protected
    procedure DoError(const AText, AMessage: string); virtual;
    procedure DoFinish(const AText: string); virtual;
    procedure DoStart(const AText: string); virtual;
    procedure DoWord(const AText: string; AStart, ALength: Integer); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>The one instance shared by the program. Created on the first call and freed when the program ends: do
    /// not free it yourself. Use it only on the main thread. On other threads create your own.</summary>
    /// <exception cref="ESpeech">Not the main thread.</exception>
    class property Instance: TSpeech read GetInstance;

    /// <summary>
    ///   Adds an engine. Do it once at program start and every <c>TSpeech</c> can use it. An engine with the same name
    ///   is replaced.
    /// </summary>
    class procedure RegisterEngine(const AEngine: ISpeechEngine); static;
    class procedure UnregisterEngine(const AName: string); static;
    /// <summary>The registered engines.</summary>
    class function Engines: TArray<ISpeechEngine>; static;
    /// <summary>Finds by name. nil if none.</summary>
    class function FindEngine(const AName: string): ISpeechEngine; static;

    /// <summary>The installed voices. An empty array on a PC with no voices. Given an engine name, that engine's
/// voices.</summary>
    class function Voices(const AEngine: string = ''): TArray<TSpeechVoiceInfo>; static;
    /// <summary>The devices that can output sound.</summary>
    class function Outputs: TArray<TSpeechOutputInfo>; static;
    /// <summary>Whether there is a voice for that language. The language alone, such as <c>'ko'</c>, is enough.</summary>
    class function CanSpeak(const ALanguage: string = 'ko'): Boolean; static;

    /// <summary>Stops what is being read and reads this. Does not wait for it to finish. With empty text it only
/// stops.</summary>
    /// <param name="ALanguage">Language to read in: <c>ko</c>, <c>en</c>, <c>en-US</c> ... If empty, decided from
    /// <c>Voice</c> and the text. If <c>Voice</c> is not of that language, only this text is read with a voice of that
    /// language.</param>
    /// <exception cref="ESpeech">There is no voice, no voice for that language, or no device to output sound.</exception>
    procedure Speak(const AText: string; const ALanguage: string = '');
    /// <summary>Queues the text to be read after what is being read finishes. Does not wait.</summary>
    /// <param name="ALanguage">Same as <see cref="Speak"/>. The voice of text queued earlier does not change.</param>
    /// <exception cref="ESpeech">There is no voice, no voice for that language, or no device to output sound.</exception>
    procedure Append(const AText: string; const ALanguage: string = '');
    /// <summary>Discards both what is being read and what is waiting. <c>OnFinish</c> does not arrive for discarded
/// text.</summary>
    procedure Stop;
    /// <summary>Waits until everything has been read. The screen freezes while waiting, so use it in a console program
/// or on another thread.</summary>
    /// <returns>True if everything was read, False if the time ran out.</returns>
    function  WaitFor(ATimeoutMs: Cardinal = INFINITE): Boolean;
    /// <summary>Produces a WAV file (22,050Hz, 16-bit, mono) instead of sound. Returns when the file is complete. An
/// existing file is overwritten.</summary>
    /// <param name="ALanguage">Same as <see cref="Speak"/>.</param>
    /// <exception cref="ESpeech">There is no voice, no voice for that language, or the file cannot be created.</exception>
    /// <remarks>When produced by an engine, the sample rate is that engine's <c>SampleRate</c>.</remarks>
    procedure SaveToFile(const AText, AFileName: string; const ALanguage: string = '');

    /// <summary>Reading, or there is still something to read. Also True while paused.</summary>
    property Speaking: Boolean read GetSpeaking;
    /// <summary>Pause. Setting it to False resumes reading.</summary>
    property Paused: Boolean read FPaused write SetPaused;
  published
    /// <summary>Name of the engine to read with. If empty, the voices built into Windows. Takes effect from the next
/// read.</summary>
    property Engine: string read FEngine write FEngine;
    /// <summary>If the engine cannot read, reads that text with a Windows voice. Text cut off after sound has started is
/// not read again.</summary>
    property FallBack: Boolean read FFallBack write FFallBack default False;
    /// <summary>Name, or part of the name, of the output device. If empty, or if there is no such device, the Windows
/// default device. Takes effect from the next read.</summary>
    property Output: string read FOutput write FOutput;
    /// <summary>Speed. -10 (slowest) to 10 (fastest).</summary>
    property Rate: Integer read FRate write SetRate default 0;
    /// <summary>Name, or part of the name, of the voice (<c>Heami</c>). If empty, or if there is no such voice, the
    /// Windows default voice. If the default voice is not Korean and the text contains Hangul, a Korean voice is looked
    /// up and used. Takes effect from the next read.</summary>
    property Voice: string read FVoice write FVoice;
    /// <summary>Volume. 0 to 100.</summary>
    property Volume: Integer read FVolume write SetVolume default 100;

    /// <summary>When the engine could not read the text. <c>OnFinish</c> does not arrive for that text, and reading goes
    /// on with the next waiting text. If this event is unassigned, an <c>ESpeech</c> exception is raised.</summary>
    property OnError: TSpeechErrorEvent read FOnError write FOnError;
    /// <summary>When one text has been read completely. Does not arrive for stopped text.</summary>
    property OnFinish: TSpeechEvent read FOnFinish write FOnFinish;
    /// <summary>When reading of one text starts.</summary>
    property OnStart: TSpeechEvent read FOnStart write FOnStart;
    /// <summary>Each time reading of a word starts. Use it to mark the reading position on screen. Arrives only when
/// reading with a Windows voice.</summary>
    property OnWord: TSpeechWordEvent read FOnWord write FOnWord;
  end;

resourcestring
  SSpeechMainThread = 'TSpeech.Instance 는 메인 스레드에서만 쓸 수 있습니다. 다른 스레드에서는 TSpeech 를 따로 만드십시오.';
  SSpeechNoLanguage = '이 언어의 음성이 이 PC 에 없습니다: %s';
  SSpeechFailed = '글을 읽을 수 없습니다. (%s)';
  SSpeechNoVoice = '이 PC 에 설치된 음성이 없습니다.';
  SSpeechNoEngine = '등록되지 않은 음성 엔진입니다: %s';
  SSpeechSaveFailed = '음성 파일을 만들 수 없습니다: %s (%s)';

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.StrUtils,
  System.SyncObjs,
  System.Lang,
  Winapi.ActiveX,
  Win32.Media.Audio;
{$ENDREGION}

const
  VoicesCategory = 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Speech\Voices';
  { 설정 > 시간 및 언어 > 음성 에서 받는 것들. 같은 엔진이라 함께 쓸 수 있다 }
  AddedVoicesCategory = 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Speech_OneCore\Voices';
  OutputsCategory = 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Speech\AudioOutput';

  WM_SPEECH = WM_USER + 1;

  { sapi.h: SPFEI_FLAGCHECK 는 관심 있는 이벤트에 늘 함께 켜는 두 비트 }
  FlagCheck = (UInt64(1) shl 30) or (UInt64(1) shl 33);
  Interest = FlagCheck or (UInt64(1) shl SPEI_START_INPUT_STREAM) or (UInt64(1) shl SPEI_END_INPUT_STREAM)
    or (UInt64(1) shl SPEI_WORD_BOUNDARY);

  SPDFID_WaveFormatEx: TGUID = '{C31ADBAE-527F-4FF5-A230-F62BB61FF70C}';

  { sapi.h 의 클래스들 }
  CLSID_SpVoice: TGUID = '{96749377-3391-11D2-9EE3-00C04F797396}';
  CLSID_SpObjectTokenCategory: TGUID = '{A910187F-0C7A-45AC-92CC-59EDAFB77B53}';
  CLSID_SpStream: TGUID = '{715D9C59-4442-11D2-9605-00C04F8EE628}';

  WaveRate = 22050;

type
  TTokenProc = reference to function(const AToken: ISpObjectToken): Boolean;

{$REGION '토큰'}

function ComIsOn: Boolean;
begin
  var Kind: Integer;
  var Qualifier: Integer;
  Result := CoGetApartmentType(Kind, Qualifier) <> CO_E_NOTINITIALIZED;
end;

{ COM 을 켜지 않은 스레드에서도 쓰게 한다. 폼이 있는 프로그램의 메인 스레드는 이미 켜져 있고, 그것은 그대로다. }
procedure NeedCom;
begin
  if not ComIsOn then
    CoInitializeEx(nil, COINIT_MULTITHREADED);
end;

procedure Check(ACode: HRESULT);
begin
  if Failed(ACode) then
    raise ESpeech.Create(ACode, Format(SRes(@SSpeechFailed), ['0x' + IntToHex(Cardinal(ACode), 8)]));
end;

function TakeString(var AText: PWideChar): string;
begin
  Result := AText;
  CoTaskMemFree(AText);
  AText := nil;
end;

function TokenId(const AToken: ISpObjectToken): string;
begin
  var Text: PWideChar := nil;
  Result := '';
  if (AToken <> nil) and Succeeded(AToken.GetId(Text)) then
    Result := TakeString(Text);
end;

function TokenName(const AToken: ISpObjectToken): string;
begin
  var Text: PWideChar := nil;
  Result := '';
  if Succeeded(AToken.GetStringValue(nil, Text)) then
    Result := TakeString(Text);
end;

function TokenAttribute(const AToken: ISpObjectToken; const AName: string): string;
begin
  var Attributes: ISpDataKey;
  var Text: PWideChar := nil;
  Result := '';
  if Succeeded(AToken.OpenKey('Attributes', Attributes)) and Succeeded(Attributes.GetStringValue(PWideChar(AName), Text)) then
    Result := TakeString(Text);
end;

{ '412' 나 '412;9' 처럼 적힌 언어 번호들 가운데 첫째 }
function TokenLanguage(const AToken: ISpObjectToken): string;
begin
  Result := '';
  if AToken = nil then
    Exit;

  var Number := StrToIntDef('$' + TokenAttribute(AToken, 'Language').Split([';'])[0].Trim, 0);
  if Number = 0 then
    Exit;

  var Name: array[0..LOCALE_NAME_MAX_LENGTH - 1] of WideChar;
  if LCIDToLocaleName(Number, Name, Length(Name), 0) > 0 then
    Result := PWideChar(@Name[0]);
end;

function IsLanguage(const ATokenLanguage, ALanguage: string): Boolean;
begin
  Result := SameText(ATokenLanguage, ALanguage) or StartsText(ALanguage + '-', ATokenLanguage);
end;

{ 토큰을 차례로 넘긴다. True 를 돌려주면 멈춘다. 없는 갈래는 빈 것으로 본다. }
function EachToken(const ACategory: string; const AProc: TTokenProc): Boolean;
begin
  Result := False;
  var Category: ISpObjectTokenCategory;
  if Failed(CoCreateInstance(CLSID_SpObjectTokenCategory, nil, CLSCTX_ALL, ISpObjectTokenCategory, Category)) then
    Exit;

  if Failed(Category.SetId(PWideChar(ACategory), False)) then
    Exit;

  var Tokens: IEnumSpObjectTokens;
  if Failed(Category.EnumTokens(nil, nil, Tokens)) or (Tokens = nil) then
    Exit;

  var Token: ISpObjectToken;
  while (Tokens.Next(1, Token) = S_OK) and (Token <> nil) do
  begin
    if AProc(Token) then
      Exit(True);

    Token := nil;
  end;
end;

function EachVoice(const AProc: TTokenProc): Boolean;
begin
  Result := EachToken(VoicesCategory, AProc) or EachToken(AddedVoicesCategory, AProc);
end;

{ 이름이 꼭 맞는 것을 먼저, 없으면 이름에 들어 있는 것 }
function FindToken(const AWanted: string; AVoices: Boolean): ISpObjectToken;
begin
  var Exact: ISpObjectToken := nil;
  var Partial: ISpObjectToken := nil;
  var Look: TTokenProc :=
    function(const AToken: ISpObjectToken): Boolean
    begin
      var Name := TokenName(AToken);
      Result := SameText(Name, AWanted) or SameText(TokenId(AToken), AWanted);
      if Result then
        Exact := AToken
      else if (Partial = nil) and ContainsText(Name, AWanted) then
        Partial := AToken;
    end;

  if AVoices then
    EachVoice(Look)
  else
    EachToken(OutputsCategory, Look);

  if Exact <> nil then
    Result := Exact
  else
    Result := Partial;
end;

function FindLanguage(const ALanguage: string): ISpObjectToken;
begin
  var Found: ISpObjectToken := nil;
  EachVoice(
    function(const AToken: ISpObjectToken): Boolean
    begin
      Result := IsLanguage(TokenLanguage(AToken), ALanguage);
      if Result then
        Found := AToken;
    end);
  Result := Found;
end;

function HasHangul(const AText: string): Boolean;
begin
  for var Letter in AText do
    if (Letter >= #$AC00) and (Letter <= #$D7A3) then
      Exit(True);

  Result := False;
end;

function NewVoice: ISpVoice;
begin
  NeedCom;
  var Code := CoCreateInstance(CLSID_SpVoice, nil, CLSCTX_ALL, ISpVoice, Result);
  if Failed(Code) then
    raise ESpeech.Create(Code, SRes(@SSpeechNoVoice));
end;

{ 읽을 글에 맞는 목소리를 고른다. AApplied 는 지금 골라진 목소리의 Id(기본이면 빈 문자열). }
procedure ApplyVoice(const AVoice: ISpVoice; const AWanted, ALanguage, AText: string; var AApplied: string);
begin
  var Token: ISpObjectToken := nil;
  if AWanted <> '' then
    Token := FindToken(AWanted, True);

  if (ALanguage <> '') and not IsLanguage(TokenLanguage(Token), ALanguage) then
    Token := nil;

  if Token = nil then
  begin
    { nil 은 Windows 의 기본 음성 }
    if AApplied <> '' then
    begin
      Check(AVoice.SetVoice(nil));
      AApplied := '';
    end;

    var Current: ISpObjectToken := nil;
    if Failed(AVoice.GetVoice(Current)) then
      raise ESpeech.Create(E_FAIL, SRes(@SSpeechNoVoice));

    var Needed := ALanguage;
    if (Needed = '') and HasHangul(AText) then
      Needed := 'ko';

    if (Needed <> '') and not IsLanguage(TokenLanguage(Current), Needed) then
    begin
      Token := FindLanguage(Needed);
      if (Token = nil) and (ALanguage <> '') then
        raise ESpeech.Create(E_FAIL, Format(SRes(@SSpeechNoLanguage), [ALanguage]));
    end;
  end;

  if Token = nil then
    Exit;

  var Id := TokenId(Token);
  if Id = AApplied then
    Exit;

  Check(AVoice.SetVoice(Token));
  AApplied := Id;
end;
{$ENDREGION}

{$REGION '엔진의 소리'}

type
  { 엔진이 채우고 Windows 의 음성이 제 스레드에서 읽어 가는 소리. 아직 만들지 않은 곳을 읽으면 기다리게 한다. }
  TSpeechSound = class(TInterfacedObject, ISpeechSink, IStream)
  strict private
    FCancelled: Boolean;
    FData: TBytes;
    FEnded: Boolean;
    FLock: TCriticalSection;
    FMoved: TEvent;
    FPosition: Int64;
    FProblem: string;
    FSize: Int64;
    FVolume: Integer;
    function GetProblem: string;
    function GetSize: Int64;
  public
    constructor Create(AVolume: Integer);
    destructor Destroy; override;
    { ISpeechSink }
    procedure Write(const ASamples: TBytes); overload;
    function  Cancelled: Boolean;
    { IStream: 음성이 부르는 것은 Read 와 Seek 뿐이다 }
    function  Read(ABuffer: Pointer; ACount: DWORD; ARead: PDWORD): HRESULT; stdcall;
    function  Write(ABuffer: Pointer; ACount: DWORD; AWritten: PDWORD): HRESULT; overload; stdcall;
    function  Seek(AMove: LargeInt; AOrigin: DWORD; out ANewPosition: LargeUInt): HRESULT; stdcall;
    function  SetSize(ASize: LargeUInt): HRESULT; stdcall;
    function  CopyTo(ATarget: IStream; ACount: LargeUInt; out ARead: LargeUInt; out AWritten: LargeUInt): HRESULT; stdcall;
    function  Commit(AFlags: DWORD): HRESULT; stdcall;
    function  Revert: HRESULT; stdcall;
    function  LockRegion(AOffset, ACount: LargeUInt; AKind: DWORD): HRESULT; stdcall;
    function  UnlockRegion(AOffset, ACount: LargeUInt; AKind: DWORD): HRESULT; stdcall;
    function  Stat(out AStat: TStatStg; AFlags: DWORD): HRESULT; stdcall;
    function  Clone(out AStream: IStream): HRESULT; stdcall;

    procedure Cancel;
    { 더 올 것이 없다. AProblem 은 만들지 못한 까닭 }
    procedure Finish(const AProblem: string);
    procedure ChangeVolume(AValue: Integer);
    { 음량을 맞춘 소리 전체 }
    function  AllSamples: TBytes;
    property Problem: string read GetProblem;
    property Size: Int64 read GetSize;
  end;

  TSpeechWork = record
    Engine: ISpeechEngine;
    FallBack: Boolean;
    Request: TSpeechRequest;
    Sound: ISpeechSink;
  end;

  ISpeechQueue = interface
    ['{7A1E2C7D-54A7-4C0E-9B0E-0E4F7D3B9C33}']
    procedure Add(const AWork: TSpeechWork);
    function  WaitIdle(ATimeoutMs: Cardinal): Boolean;
  end;

  { 소리를 적은 차례대로 하나씩 만든다. 앞의 것을 재생하는 동안 뒤의 것을 만들어 둔다. 스레드는 일이 있을 때만 있다. }
  TSpeechQueue = class(TInterfacedObject, ISpeechQueue)
  strict private
    FIdle: TEvent;
    FLock: TCriticalSection;
    FRunning: Boolean;
    FWorks: TArray<TSpeechWork>;
    function Take(out AWork: TSpeechWork): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const AWork: TSpeechWork);
    procedure Run;
    function  WaitIdle(ATimeoutMs: Cardinal): Boolean;
  end;

function MonoWave(ARate: Integer): WAVEFORMATEX;
begin
  Result := Default(WAVEFORMATEX);
  Result.wFormatTag := WAVE_FORMAT_PCM;
  Result.nChannels := 1;
  Result.nSamplesPerSec := ARate;
  Result.wBitsPerSample := 16;
  Result.nBlockAlign := 2;
  Result.nAvgBytesPerSec := ARate * 2;
end;

procedure ScaleSamples(ASamples: PSmallInt; ACount: NativeInt; AVolume: Integer);
begin
  if AVolume = 100 then
    Exit;

  for var I := 0 to ACount - 1 do
  begin
    ASamples^ := Integer(ASamples^) * AVolume div 100;
    Inc(ASamples);
  end;
end;

{ Windows 음성이 읽은 소리를 ARate 로 }
function ReadToMemory(const ARequest: TSpeechRequest; ARate: Integer): TBytes;
begin
  var Speaker := NewVoice;
  Check(Speaker.SetRate(ARequest.Rate));

  var Applied := '';
  ApplyVoice(Speaker, '', ARequest.Language, ARequest.Text, Applied);

  var Memory := TMemoryStream.Create;
  { 이것이 Memory 를 놓아준다 }
  var Base: IStream := TStreamAdapter.Create(Memory, soOwned);
  var Stream: ISpStream;
  Check(CoCreateInstance(CLSID_SpStream, nil, CLSCTX_ALL, ISpStream, Stream));
  Check(Stream.SetBaseStream(Base, SPDFID_WaveFormatEx, MonoWave(ARate)));
  Check(Speaker.SetOutput(Stream, True));
  Check(Speaker.Speak(PWideChar(ARequest.Text), SPF_IS_NOT_XML, nil));

  SetLength(Result, Memory.Size);
  if Memory.Size > 0 then
    Move(Memory.Memory^, Result[0], Memory.Size);
end;

procedure Produce(const AWork: TSpeechWork);
begin
  var Sound := AWork.Sound as TSpeechSound;
  var Problem := '';
  try
    AWork.Engine.Synthesize(AWork.Request, AWork.Sound);
  except
    on Error: Exception do
      Problem := if Error.Message <> '' then Error.Message else Error.ClassName;
  end;

  if (Problem <> '') and AWork.FallBack and (Sound.Size = 0) and not Sound.Cancelled then
    try
      AWork.Sound.Write(ReadToMemory(AWork.Request, AWork.Engine.SampleRate));
      Problem := '';
    except
      on Error: Exception do
        Problem := Problem + ' / ' + Error.Message;
    end;
  Sound.Finish(Problem);
end;

function TSpeechRequest.Speed: Double;
begin
  Result := Power(3, Rate / 10);
end;

constructor TSpeechSound.Create(AVolume: Integer);
begin
  inherited Create;

  FLock := TCriticalSection.Create;
  FMoved := TEvent.Create(nil, True, False, '');
  FVolume := AVolume;
end;

destructor TSpeechSound.Destroy;
begin
  FMoved.Free;
  FLock.Free;

  inherited Destroy;
end;

procedure TSpeechSound.Write(const ASamples: TBytes);
begin
  if ASamples = nil then
    Exit;

  FLock.Enter;
  try
    var Needed := FSize + Length(ASamples);
    if Needed > Length(FData) then
      SetLength(FData, Max(Needed, Length(FData) * 2));
    Move(ASamples[0], FData[FSize], Length(ASamples));
    FSize := Needed;
    FMoved.SetEvent;
  finally
    FLock.Leave;
  end;
end;

function TSpeechSound.Cancelled: Boolean;
begin
  FLock.Enter;
  Result := FCancelled;
  FLock.Leave;
end;

procedure TSpeechSound.Cancel;
begin
  FLock.Enter;
  FCancelled := True;
  FMoved.SetEvent;
  FLock.Leave;
end;

procedure TSpeechSound.Finish(const AProblem: string);
begin
  FLock.Enter;
  try
    FEnded := True;
    FProblem := AProblem;
    FMoved.SetEvent;
  finally
    FLock.Leave;
  end;
end;

procedure TSpeechSound.ChangeVolume(AValue: Integer);
begin
  FLock.Enter;
  FVolume := AValue;
  FLock.Leave;
end;

function TSpeechSound.GetProblem: string;
begin
  FLock.Enter;
  Result := FProblem;
  FLock.Leave;
end;

function TSpeechSound.GetSize: Int64;
begin
  FLock.Enter;
  Result := FSize;
  FLock.Leave;
end;

function TSpeechSound.AllSamples: TBytes;
begin
  FLock.Enter;
  try
    Result := Copy(FData, 0, FSize and not Int64(1));
    ScaleSamples(PSmallInt(Pointer(Result)), Length(Result) div 2, FVolume);
  finally
    FLock.Leave;
  end;
end;

{ 달라는 만큼 차거나 끝날 때까지 기다린다: 덜 주면 음성이 끝난 것으로 안다 }
function TSpeechSound.Read(ABuffer: Pointer; ACount: DWORD; ARead: PDWORD): HRESULT;
begin
  while True do
  begin
    FLock.Enter;
    try
      var Left := Max(0, FSize - FPosition);
      if FCancelled or FEnded or (Left >= ACount) then
      begin
        var Given: DWORD := if FCancelled then 0 else Min(Left, ACount) and not Int64(1);
        if Given > 0 then
        begin
          Move(FData[FPosition], ABuffer^, Given);
          { Windows 는 제 음성에만 음량을 맞춘다 }
          ScaleSamples(ABuffer, Given div 2, FVolume);
          Inc(FPosition, Given);
        end;
        if ARead <> nil then
          ARead^ := Given;
        Exit(S_OK);
      end;
      FMoved.ResetEvent;
    finally
      FLock.Leave;
    end;
    FMoved.WaitFor(INFINITE);
  end;
end;

function TSpeechSound.Seek(AMove: LargeInt; AOrigin: DWORD; out ANewPosition: LargeUInt): HRESULT;
begin
  FLock.Enter;
  try
    var Target := AMove;
    if AOrigin = STREAM_SEEK_CUR then
      Inc(Target, FPosition)
    else if AOrigin <> STREAM_SEEK_SET then
      { 길이는 다 만들기 전에는 모른다 }
      Exit(E_NOTIMPL);
    if Target < 0 then
      Exit(E_INVALIDARG);

    FPosition := Target;
    if @ANewPosition <> nil then
      ANewPosition := FPosition;
    Result := S_OK;
  finally
    FLock.Leave;
  end;
end;

function TSpeechSound.Write(ABuffer: Pointer; ACount: DWORD; AWritten: PDWORD): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TSpeechSound.SetSize(ASize: LargeUInt): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TSpeechSound.CopyTo(ATarget: IStream; ACount: LargeUInt; out ARead: LargeUInt; out AWritten: LargeUInt): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TSpeechSound.Commit(AFlags: DWORD): HRESULT;
begin
  Result := S_OK;
end;

function TSpeechSound.Revert: HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TSpeechSound.LockRegion(AOffset, ACount: LargeUInt; AKind: DWORD): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TSpeechSound.UnlockRegion(AOffset, ACount: LargeUInt; AKind: DWORD): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TSpeechSound.Stat(out AStat: TStatStg; AFlags: DWORD): HRESULT;
begin
  Result := E_NOTIMPL;
end;

function TSpeechSound.Clone(out AStream: IStream): HRESULT;
begin
  Result := E_NOTIMPL;
end;

constructor TSpeechQueue.Create;
begin
  inherited Create;

  FLock := TCriticalSection.Create;
  FIdle := TEvent.Create(nil, True, True, '');
end;

destructor TSpeechQueue.Destroy;
begin
  FIdle.Free;
  FLock.Free;

  inherited Destroy;
end;

procedure TSpeechQueue.Add(const AWork: TSpeechWork);
begin
  FLock.Enter;
  try
    FWorks := FWorks + [AWork];
    if FRunning then
      Exit;

    FRunning := True;
    FIdle.ResetEvent;
  finally
    FLock.Leave;
  end;

  { 스레드가 이 줄을 붙들고 있다: TSpeech 가 먼저 사라져도 된다 }
  var Kept: ISpeechQueue := Self;
  TThread.CreateAnonymousThread(
    procedure
    begin
      (Kept as TSpeechQueue).Run;
    end).Start;
end;

function TSpeechQueue.Take(out AWork: TSpeechWork): Boolean;
begin
  FLock.Enter;
  try
    Result := FWorks <> nil;
    if Result then
    begin
      AWork := FWorks[0];
      Delete(FWorks, 0, 1);
    end
    else
      FRunning := False;
  finally
    FLock.Leave;
  end;
end;

procedure TSpeechQueue.Run;
begin
  var ComStarted := Succeeded(CoInitializeEx(nil, COINIT_MULTITHREADED));
  try
    var Work: TSpeechWork;
    while Take(Work) do
    begin
      if not Work.Sound.Cancelled then
        Produce(Work);
      Work := Default(TSpeechWork);
    end;
  finally
    if ComStarted then
      CoUninitialize;
  end;

  FLock.Enter;
  try
    if not FRunning then
      FIdle.SetEvent;
  finally
    FLock.Leave;
  end;
end;

function TSpeechQueue.WaitIdle(ATimeoutMs: Cardinal): Boolean;
begin
  Result := FIdle.WaitFor(ATimeoutMs) = wrSignaled;
end;
{$ENDREGION}

{$REGION '등록된 엔진'}

var
  EngineLock: TCriticalSection;
  EngineList: TArray<ISpeechEngine>;

class procedure TSpeech.RegisterEngine(const AEngine: ISpeechEngine);
begin
  EngineLock.Enter;
  try
    for var I := 0 to High(EngineList) do
      if SameText(EngineList[I].Name, AEngine.Name) then
      begin
        EngineList[I] := AEngine;
        Exit;
      end;
    EngineList := EngineList + [AEngine];
  finally
    EngineLock.Leave;
  end;
end;

class procedure TSpeech.UnregisterEngine(const AName: string);
begin
  EngineLock.Enter;
  try
    for var I := High(EngineList) downto 0 do
      if SameText(EngineList[I].Name, AName) then
        Delete(EngineList, I, 1);
  finally
    EngineLock.Leave;
  end;
end;

class function TSpeech.Engines: TArray<ISpeechEngine>;
begin
  EngineLock.Enter;
  try
    Result := Copy(EngineList);
  finally
    EngineLock.Leave;
  end;
end;

class function TSpeech.FindEngine(const AName: string): ISpeechEngine;
begin
  for var Engine in Engines do
    if SameText(Engine.Name, AName) then
      Exit(Engine);

  Result := nil;
end;

function NeedEngine(const AName: string): ISpeechEngine;
begin
  Result := TSpeech.FindEngine(AName);
  if Result = nil then
    raise ESpeech.Create(E_FAIL, Format(SRes(@SSpeechNoEngine), [AName]));
end;
{$ENDREGION}

{$REGION 'ESpeech'}

constructor ESpeech.Create(AErrorCode: HRESULT; const AMessage: string);
begin
  inherited Create(AMessage);

  FErrorCode := AErrorCode;
end;
{$ENDREGION}

{$REGION 'TSpeech'}

constructor TSpeech.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FTexts := TDictionary<Cardinal, TSpokenText>.Create;
  FVolume := 100;
end;

destructor TSpeech.Destroy;
begin
  { 만들던 것을 먼저 놓게 한다: 음성이 그 소리를 기다리고 있을 수 있다 }
  if FTexts <> nil then
    for var Item in FTexts.Values do
      if Item.Sound <> nil then
        (Item.Sound as TSpeechSound).Cancel;
  if FQueue <> nil then
    (FQueue as ISpeechQueue).WaitIdle(3000);

  { 프로그램이 끝나며 COM 이 먼저 꺼졌으면 음성은 이미 내려갔다: 부르지 않고 손만 뗀다 }
  if (FVoiceObject <> nil) and not ComIsOn then
    Pointer(FVoiceObject) := nil;

  if FVoiceObject <> nil then
  begin
    Stop;
    FVoiceObject.SetNotifySink(nil);
    FVoiceObject := nil;
  end;

  if FWindow <> 0 then
    DeallocateHWnd(FWindow);

  FTexts.Free;

  inherited Destroy;
end;

class function TSpeech.GetInstance: TSpeech;
begin
  if GetCurrentThreadId <> MainThreadID then
    raise ESpeech.Create(E_FAIL, SRes(@SSpeechMainThread));

  if FInstance = nil then
    FInstance := TSpeech.Create(nil);
  Result := FInstance;
end;

class procedure TSpeech.FreeInstanceObject;
begin
  FreeAndNil(FInstance);
end;

class function TSpeech.Voices(const AEngine: string): TArray<TSpeechVoiceInfo>;
begin
  if AEngine <> '' then
    Exit(NeedEngine(AEngine).Voices);

  NeedCom;
  var List: TArray<TSpeechVoiceInfo> := nil;
  EachVoice(
    function(const AToken: ISpObjectToken): Boolean
    begin
      Result := False;

      var Info: TSpeechVoiceInfo;
      Info.Id := TokenId(AToken);
      Info.Name := TokenName(AToken);
      Info.Language := TokenLanguage(AToken);

      var Gender := TokenAttribute(AToken, 'Gender');
      if SameText(Gender, 'Female') then
        Info.Gender := sgFemale
      else if SameText(Gender, 'Male') then
        Info.Gender := sgMale
      else
        Info.Gender := sgUnknown;

      List := List + [Info];
    end);
  Result := List;
end;

class function TSpeech.Outputs: TArray<TSpeechOutputInfo>;
begin
  NeedCom;
  var List: TArray<TSpeechOutputInfo> := nil;
  EachToken(OutputsCategory,
    function(const AToken: ISpObjectToken): Boolean
    begin
      Result := False;

      var Info: TSpeechOutputInfo;
      Info.Id := TokenId(AToken);
      Info.Name := TokenName(AToken);
      List := List + [Info];
    end);
  Result := List;
end;

class function TSpeech.CanSpeak(const ALanguage: string): Boolean;
begin
  NeedCom;
  Result := FindLanguage(ALanguage) <> nil;
end;

procedure TSpeech.Prepare;
begin
  if FVoiceObject <> nil then
    Exit;

  var NewObject := NewVoice;
  if FWindow = 0 then
    FWindow := AllocateHWnd(WndProc);

  Check(NewObject.SetInterest(Interest, Interest));
  Check(NewObject.SetNotifyWindowMessage(FWindow, WM_SPEECH, 0, 0));
  Check(NewObject.SetRate(FRate));
  Check(NewObject.SetVolume(FVolume));

  FVoiceObject := NewObject;
  FAppliedOutput := '';
  FAppliedVoice := '';
end;

procedure TSpeech.ApplyOutput;
begin
  var Token: ISpObjectToken := nil;
  if FOutput <> '' then
    Token := FindToken(FOutput, False);

  var Id := TokenId(Token);
  if Id = FAppliedOutput then
    Exit;

  { nil 은 Windows 의 기본 장치 }
  Check(FVoiceObject.SetOutput(Token, True));
  FAppliedOutput := Id;
end;

procedure TSpeech.Speak(const AText, ALanguage: string);
begin
  Stop;
  Append(AText, ALanguage);
end;

{ 읽을 엔진. nil 이면 Windows 음성 }
function TSpeech.UsableEngine: ISpeechEngine;
begin
  if FEngine = '' then
    Exit(nil);

  Result := NeedEngine(FEngine);
  var Reason := Result.Problem;
  if Reason = '' then
    Exit;
  if not FFallBack then
    raise ESpeech.Create(E_FAIL, Reason);

  Result := nil;
end;

function TSpeech.RequestOf(const AText, ALanguage: string): TSpeechRequest;
begin
  Result.Text := AText;
  Result.Language := if (ALanguage = '') and HasHangul(AText) then 'ko' else ALanguage;
  Result.Voice := FVoice;
  Result.Rate := FRate;
end;

procedure TSpeech.Append(const AText, ALanguage: string);
begin
  if AText.Trim = '' then
    Exit;

  var Maker := UsableEngine;
  Prepare;
  { 장치를 바꾸면 읽던 것이 끊긴다: 읽을 것이 없을 때만 }
  if WaitFor(0) then
    ApplyOutput;

  if Maker <> nil then
    AppendMade(Maker, AText, ALanguage)
  else
    { Voice 는 엔진의 목소리 이름이다 }
    AppendRead(AText, if FEngine = '' then FVoice else '', ALanguage);
end;

procedure TSpeech.AppendRead(const AText, AVoiceName, ALanguage: string);
begin
  ApplyVoice(FVoiceObject, AVoiceName, ALanguage, AText, FAppliedVoice);

  var Number: Cardinal := 0;
  Check(FVoiceObject.Speak(PWideChar(AText), SPF_ASYNC or SPF_IS_NOT_XML, @Number));

  var Item := Default(TSpokenText);
  Item.Text := AText;
  FTexts.AddOrSetValue(Number, Item);
end;

{ 소리는 아직 없지만 재생할 줄에는 바로 선다. 그래서 순서, 일시 중지, 이벤트가 Windows 음성으로 읽을 때와 같다. }
procedure TSpeech.AppendMade(const AEngine: ISpeechEngine; const AText, ALanguage: string);
begin
  var Sound := TSpeechSound.Create(FVolume);
  var Item: TSpokenText;
  Item.Text := AText;
  Item.Sound := Sound;

  var Base: IStream := Sound;
  var Stream: ISpStream;
  Check(CoCreateInstance(CLSID_SpStream, nil, CLSCTX_ALL, ISpStream, Stream));
  Check(Stream.SetBaseStream(Base, SPDFID_WaveFormatEx, MonoWave(AEngine.SampleRate)));

  var Number: Cardinal := 0;
  Check(FVoiceObject.SpeakStream(Stream, SPF_ASYNC, @Number));
  FTexts.AddOrSetValue(Number, Item);

  if FQueue = nil then
    FQueue := TSpeechQueue.Create as ISpeechQueue;

  var Work: TSpeechWork;
  Work.Engine := AEngine;
  Work.FallBack := FFallBack;
  Work.Request := RequestOf(AText, ALanguage);
  Work.Sound := Item.Sound;
  (FQueue as ISpeechQueue).Add(Work);
end;

procedure TSpeech.Stop;
begin
  if FVoiceObject = nil then
    Exit;

  for var Item in FTexts.Values do
    if Item.Sound <> nil then
      (Item.Sound as TSpeechSound).Cancel;
  FTexts.Clear;
  FVoiceObject.Speak(nil, SPF_ASYNC or SPF_PURGEBEFORESPEAK, nil);
  { 일시 중지한 채로 버리면 다음 글도 나오지 않는다 }
  Paused := False;
  DropEvents;
end;

function TSpeech.WaitFor(ATimeoutMs: Cardinal): Boolean;
begin
  Result := (FVoiceObject = nil) or (FVoiceObject.WaitUntilDone(ATimeoutMs) = S_OK);
end;

function TSpeech.GetSpeaking: Boolean;
begin
  { OnFinish 는 음성이 손을 놓기 조금 전에 온다: 마지막 글의 OnFinish 안에서도 다 읽은 것이다 }
  Result := (FTexts.Count > 0) and not WaitFor(0);
end;

{ 엔진이 만든 소리를 WAV 로 }
procedure SaveWave(const ASamples: TBytes; ARate: Integer; const AFileName: string);
type
  TWaveHead = packed record
    Riff: array[0..3] of AnsiChar;
    RiffSize: Cardinal;
    WaveMark, FormatMark: array[0..3] of AnsiChar;
    FormatSize: Cardinal;
    Kind, Channels: Word;
    Rate, BytesPerSecond: Cardinal;
    BlockAlign, Bits: Word;
    DataMark: array[0..3] of AnsiChar;
    DataSize: Cardinal;
  end;
begin
  var Head: TWaveHead;
  Head.Riff := 'RIFF';
  Head.RiffSize := SizeOf(Head) - 8 + Length(ASamples);
  Head.WaveMark := 'WAVE';
  Head.FormatMark := 'fmt ';
  Head.FormatSize := 16;
  Head.Kind := WAVE_FORMAT_PCM;
  Head.Channels := 1;
  Head.Rate := ARate;
  Head.BytesPerSecond := ARate * 2;
  Head.BlockAlign := 2;
  Head.Bits := 16;
  Head.DataMark := 'data';
  Head.DataSize := Length(ASamples);

  try
    var Target := autofree TFileStream.Create(AFileName, fmCreate);
    Target.WriteBuffer(Head, SizeOf(Head));
    if ASamples <> nil then
      Target.WriteBuffer(ASamples[0], Length(ASamples));
  except
    on Error: EStreamError do
      raise ESpeech.Create(E_FAIL, Format(SRes(@SSpeechSaveFailed), [AFileName, Error.Message]));
  end;
end;

procedure TSpeech.SaveToFile(const AText, AFileName, ALanguage: string);
begin
  var Maker := UsableEngine;
  if Maker <> nil then
  begin
    NeedCom;
    var Work: TSpeechWork;
    var Sound := TSpeechSound.Create(FVolume);
    Work.Sound := Sound;
    Work.Engine := Maker;
    Work.FallBack := FFallBack;
    Work.Request := RequestOf(AText, ALanguage);
    Produce(Work);
    if Sound.Problem <> '' then
      raise ESpeech.Create(E_FAIL, Sound.Problem);

    SaveWave(Sound.AllSamples, Maker.SampleRate, AFileName);
    Exit;
  end;

  var Speaker := NewVoice;
  Check(Speaker.SetRate(FRate));
  Check(Speaker.SetVolume(FVolume));

  var Applied := '';
  ApplyVoice(Speaker, if FEngine = '' then FVoice else '', ALanguage, AText, Applied);

  var Wave := MonoWave(WaveRate);

  var Stream: ISpStream;
  Check(CoCreateInstance(CLSID_SpStream, nil, CLSCTX_ALL, ISpStream, Stream));

  var FormatId := SPDFID_WaveFormatEx;
  var Code := Stream.BindToFile(PWideChar(AFileName), SPFM_CREATE_ALWAYS, @FormatId, @Wave, 0);
  if Succeeded(Code) then
    Code := Speaker.SetOutput(Stream, True);
  if Succeeded(Code) then
    Code := Speaker.Speak(PWideChar(AText), SPF_IS_NOT_XML, nil);
  { 닫을 때 머리글에 길이를 적는다 }
  var Closed := Stream.Close;
  if Succeeded(Code) then
    Code := Closed;
  if Failed(Code) then
    raise ESpeech.Create(Code, Format(SRes(@SSpeechSaveFailed), [AFileName, SysErrorMessage(Cardinal(Code))]));
end;

procedure TSpeech.SetPaused(AValue: Boolean);
begin
  if FPaused = AValue then
    Exit;

  { 음성은 일시 중지를 겹쳐 센다. 여기서는 켜고 끄는 것 하나다. }
  Prepare;
  if AValue then
    Check(FVoiceObject.Pause)
  else
    Check(FVoiceObject.Resume);
  FPaused := AValue;
end;

procedure TSpeech.SetRate(AValue: Integer);
begin
  FRate := EnsureRange(AValue, -10, 10);
  if FVoiceObject <> nil then
    FVoiceObject.SetRate(FRate);
end;

procedure TSpeech.SetVolume(AValue: Integer);
begin
  FVolume := EnsureRange(AValue, 0, 100);
  if FVoiceObject <> nil then
    FVoiceObject.SetVolume(FVolume);
  for var Item in FTexts.Values do
    if Item.Sound <> nil then
      (Item.Sound as TSpeechSound).ChangeVolume(FVolume);
end;

procedure TSpeech.WndProc(var AMessage: TMessage);
begin
  if AMessage.Msg = WM_SPEECH then
    HandleEvents
  else
    AMessage.Result := DefWindowProc(FWindow, AMessage.Msg, AMessage.WParam, AMessage.LParam);
end;

procedure TSpeech.DropEvents;
begin
  var Event := Default(SPEVENT);
  var Fetched: Cardinal := 0;
  while (FVoiceObject.GetEvents(1, Event, @Fetched) = S_OK) and (Fetched = 1) do
    Fetched := 0;
end;

procedure TSpeech.HandleEvents;
begin
  { 이벤트 안에서 이 컴포넌트를 멈추거나 다시 읽게 해도 된다: 하나씩 꺼내고, 버린 글의 것은 건너뛴다 }
  var Event := Default(SPEVENT);
  var Fetched: Cardinal := 0;
  while (FVoiceObject <> nil) and (FVoiceObject.GetEvents(1, Event, @Fetched) = S_OK) and (Fetched = 1) do
  begin
    Fetched := 0;

    var Item: TSpokenText;
    if not FTexts.TryGetValue(Event.ulStreamNum, Item) then
      Continue;

    case Event._bitfield and $FFFF of
      SPEI_START_INPUT_STREAM:
        DoStart(Item.Text);
      SPEI_END_INPUT_STREAM:
        begin
          FTexts.Remove(Event.ulStreamNum);
          var Problem := if Item.Sound = nil then '' else (Item.Sound as TSpeechSound).Problem;
          if Problem = '' then
            DoFinish(Item.Text)
          else
            DoError(Item.Text, Problem);
        end;
      SPEI_WORD_BOUNDARY:
        DoWord(Item.Text, Integer(Event.lParam) + 1, Integer(Event.wParam));
    end;
  end;
end;

procedure TSpeech.DoStart(const AText: string);
begin
  if Assigned(FOnStart) then
    FOnStart(Self, AText);
end;

procedure TSpeech.DoError(const AText, AMessage: string);
begin
  if Assigned(FOnError) then
  begin
    FOnError(Self, AText, AMessage);
    Exit;
  end;

  { 예외가 지나가도 남은 이벤트를 마저 꺼내게 }
  PostMessage(FWindow, WM_SPEECH, 0, 0);
  raise ESpeech.Create(E_FAIL, AMessage);
end;

procedure TSpeech.DoFinish(const AText: string);
begin
  if Assigned(FOnFinish) then
    FOnFinish(Self, AText);
end;

procedure TSpeech.DoWord(const AText: string; AStart, ALength: Integer);
begin
  if Assigned(FOnWord) then
    FOnWord(Self, AText, AStart, ALength);
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  SpeechResStrings: array[0..5] of TResStringItem;

initialization
  EngineLock := TCriticalSection.Create;
  SpeechResStrings[0].Res := @SSpeechFailed; SpeechResStrings[0].Name := 'SSpeechFailed';
  SpeechResStrings[1].Res := @SSpeechNoVoice; SpeechResStrings[1].Name := 'SSpeechNoVoice';
  SpeechResStrings[2].Res := @SSpeechSaveFailed; SpeechResStrings[2].Name := 'SSpeechSaveFailed';
  SpeechResStrings[3].Res := @SSpeechMainThread; SpeechResStrings[3].Name := 'SSpeechMainThread';
  SpeechResStrings[4].Res := @SSpeechNoLanguage; SpeechResStrings[4].Name := 'SSpeechNoLanguage';
  SpeechResStrings[5].Res := @SSpeechNoEngine; SpeechResStrings[5].Name := 'SSpeechNoEngine';
  RegisterLangStrings('System.Speech', SpeechResStrings);

finalization
  TSpeech.FreeInstanceObject;
  EngineList := nil;
  FreeAndNil(EngineLock);
  UnregisterLangStrings(SpeechResStrings);

end.
