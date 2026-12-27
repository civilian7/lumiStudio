/// <summary>
///   글을 Windows 에 들어 있는 음성으로 읽습니다.
/// </summary>
/// <remarks>
///   <code>
///   Speech1.Speak('저장했습니다.');            // 읽던 것을 멈추고 읽는다. 기다리지 않는다
///   Speech1.Append('다음 전표로 넘어갑니다.');  // 읽던 것이 끝나면 이어 읽는다
///   Speech1.SaveToFile('안내 말씀 드립니다.', 'C:\안내.wav');
///   </code>
///   <para>컴포넌트를 놓지 않고 어디서나 부를 때:</para>
///   <code>
///   TSpeech.Instance.Speak('안녕하십니까', 'ko');
///   </code>
///   <para>따로 설치할 것도 함께 배포할 것도 없다. 인터넷도 쓰지 않는다. 대신 목소리는 그 PC 의 Windows 에 설치된
///   것뿐이고, PC 마다 다르다. 한국어 음성이 없는 PC 는 한글을 읽지 못한다: <see cref="TSpeech.CanSpeak"/> 로 확인한다.</para>
///   <para>폼에서는 메인 스레드에서 쓴다. 다른 스레드에서 쓸 때는 만들기, 부르기, 해제를 모두 그 스레드에서 한다.
///   이벤트는 만든 스레드의 메시지 루프로 온다. 메시지 루프가 없는 콘솔 프로그램은 <see cref="TSpeech.WaitFor"/> 로 기다린다.</para>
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
  /// <summary>읽지 못했을 때의 예외. <c>ErrorCode</c> 는 Windows 음성의 오류 코드(HRESULT).</summary>
  ESpeech = class(Exception)
  strict private
    FErrorCode: HRESULT;
  public
    constructor Create(AErrorCode: HRESULT; const AMessage: string);

    property ErrorCode: HRESULT read FErrorCode;
  end;

  TSpeechGender = (sgUnknown, sgFemale, sgMale);

  /// <summary>설치된 음성 하나.</summary>
  TSpeechVoiceInfo = record
    /// <summary>Windows 안에서의 이름. <c>Voice</c> 에 넣을 수 있다.</summary>
    Id: string;
    /// <summary>사용자에게 보일 이름. <c>Voice</c> 에 넣을 수 있다.</summary>
    Name: string;
    /// <summary>언어: <c>ko-KR</c>, <c>en-US</c> ... 알 수 없으면 빈 문자열.</summary>
    Language: string;
    Gender: TSpeechGender;
  end;

  /// <summary>소리를 낼 장치 하나.</summary>
  TSpeechOutputInfo = record
    Id: string;
    Name: string;
  end;

  TSpeechEvent = procedure(Sender: TObject; const AText: string) of object;
  /// <param name="AStart">지금 읽는 낱말의 자리. 첫 글자가 1.</param>
  TSpeechWordEvent = procedure(Sender: TObject; const AText: string; AStart, ALength: Integer) of object;

  /// <summary>글을 읽는 컴포넌트.</summary>
  TSpeech = class(TComponent)
  strict private
    class var FInstance: TSpeech;
  strict private
    FAppliedOutput: string;
    FAppliedVoice: string;
    FOutput: string;
    FPaused: Boolean;
    FRate: Integer;
    { 읽기를 맡긴 글. 열쇠는 음성이 붙인 번호 }
    FTexts: TDictionary<Cardinal, string>;
    FVoice: string;
    FVoiceObject: ISpVoice;
    FVolume: Integer;
    FWindow: HWND;

    FOnFinish: TSpeechEvent;
    FOnStart: TSpeechEvent;
    FOnWord: TSpeechWordEvent;
    procedure ApplyOutput;
    procedure DropEvents;
    function  GetSpeaking: Boolean;
    procedure HandleEvents;
    procedure Prepare;
    procedure SetPaused(AValue: Boolean);
    procedure SetRate(AValue: Integer);
    procedure SetVolume(AValue: Integer);
    procedure WndProc(var AMessage: TMessage);
    class function GetInstance: TSpeech; static;
  private
    class procedure FreeInstanceObject; static;
  protected
    procedure DoFinish(const AText: string); virtual;
    procedure DoStart(const AText: string); virtual;
    procedure DoWord(const AText: string; AStart, ALength: Integer); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>프로그램이 함께 쓰는 하나. 처음 부를 때 만들고 프로그램이 끝날 때 해제한다: 직접 해제하지 말 것.
    /// 메인 스레드에서만 쓴다. 다른 스레드에서는 따로 만들어 쓴다.</summary>
    /// <exception cref="ESpeech">메인 스레드가 아니다.</exception>
    class property Instance: TSpeech read GetInstance;

    /// <summary>설치된 음성들. 음성이 없는 PC 에서는 빈 배열.</summary>
    class function Voices: TArray<TSpeechVoiceInfo>; static;
    /// <summary>소리를 낼 장치들.</summary>
    class function Outputs: TArray<TSpeechOutputInfo>; static;
    /// <summary>그 언어의 음성이 있는지. <c>'ko'</c> 처럼 언어만 적어도 된다.</summary>
    class function CanSpeak(const ALanguage: string = 'ko'): Boolean; static;

    /// <summary>읽던 것을 멈추고 읽는다. 끝나기를 기다리지 않는다. 빈 글이면 멈추기만 한다.</summary>
    /// <param name="ALanguage">읽을 언어: <c>ko</c>, <c>en</c>, <c>en-US</c> ... 비면 <c>Voice</c> 와 글로 정한다.
    /// <c>Voice</c> 가 그 언어가 아니면 이번 글만 그 언어의 음성으로 읽는다.</param>
    /// <exception cref="ESpeech">음성이 없거나, 그 언어의 음성이 없거나, 소리를 낼 장치가 없다.</exception>
    procedure Speak(const AText: string; const ALanguage: string = '');
    /// <summary>읽던 것이 끝나면 이어 읽게 한다. 기다리지 않는다.</summary>
    /// <param name="ALanguage"><see cref="Speak"/> 와 같다. 앞에 맡긴 글의 음성은 바뀌지 않는다.</param>
    /// <exception cref="ESpeech">음성이 없거나, 그 언어의 음성이 없거나, 소리를 낼 장치가 없다.</exception>
    procedure Append(const AText: string; const ALanguage: string = '');
    /// <summary>읽던 것과 기다리는 것을 모두 버린다. 버린 글의 <c>OnFinish</c> 는 오지 않는다.</summary>
    procedure Stop;
    /// <summary>다 읽을 때까지 기다린다. 기다리는 동안 화면이 멈추므로 콘솔 프로그램이나 다른 스레드에서 쓴다.</summary>
    /// <returns>다 읽었으면 True, 시간이 다 됐으면 False.</returns>
    function  WaitFor(ATimeoutMs: Cardinal = INFINITE): Boolean;
    /// <summary>소리 대신 WAV 파일(22,050Hz, 16비트, 모노)로 만든다. 다 만들고 돌아온다. 있던 파일은 덮어쓴다.</summary>
    /// <param name="ALanguage"><see cref="Speak"/> 와 같다.</param>
    /// <exception cref="ESpeech">음성이 없거나, 그 언어의 음성이 없거나, 파일을 만들 수 없다.</exception>
    procedure SaveToFile(const AText, AFileName: string; const ALanguage: string = '');

    /// <summary>읽는 중이거나 읽을 것이 남았다. 일시 중지한 동안에도 True.</summary>
    property Speaking: Boolean read GetSpeaking;
    /// <summary>일시 중지. False 로 바꾸면 이어 읽는다.</summary>
    property Paused: Boolean read FPaused write SetPaused;
  published
    /// <summary>소리를 낼 장치의 이름이나 그 일부. 비면, 또는 그 장치가 없으면 Windows 의 기본 장치. 다음에 읽을 때부터 쓴다.</summary>
    property Output: string read FOutput write FOutput;
    /// <summary>빠르기. -10(가장 느림)부터 10(가장 빠름).</summary>
    property Rate: Integer read FRate write SetRate default 0;
    /// <summary>목소리의 이름이나 그 일부(<c>Heami</c>). 비면, 또는 그 목소리가 없으면 Windows 의 기본 음성.
    /// 기본 음성이 한국어가 아닌데 읽을 글에 한글이 있으면 한국어 음성을 찾아 쓴다. 다음에 읽을 때부터 쓴다.</summary>
    property Voice: string read FVoice write FVoice;
    /// <summary>소리 크기. 0부터 100.</summary>
    property Volume: Integer read FVolume write SetVolume default 100;

    /// <summary>글 하나를 다 읽었을 때. 멈춘 글에는 오지 않는다.</summary>
    property OnFinish: TSpeechEvent read FOnFinish write FOnFinish;
    /// <summary>글 하나를 읽기 시작할 때.</summary>
    property OnStart: TSpeechEvent read FOnStart write FOnStart;
    /// <summary>낱말을 읽기 시작할 때마다. 읽는 자리를 화면에 표시할 때 쓴다.</summary>
    property OnWord: TSpeechWordEvent read FOnWord write FOnWord;
  end;

resourcestring
  SSpeechMainThread = 'TSpeech.Instance 는 메인 스레드에서만 쓸 수 있습니다. 다른 스레드에서는 TSpeech 를 따로 만드십시오.';
  SSpeechNoLanguage = '이 언어의 음성이 이 PC 에 없습니다: %s';
  SSpeechFailed = '글을 읽을 수 없습니다. (%s)';
  SSpeechNoVoice = '이 PC 에 설치된 음성이 없습니다.';
  SSpeechSaveFailed = '음성 파일을 만들 수 없습니다: %s (%s)';

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.StrUtils,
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

  FTexts := TDictionary<Cardinal, string>.Create;
  FVolume := 100;
end;

destructor TSpeech.Destroy;
begin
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

class function TSpeech.Voices: TArray<TSpeechVoiceInfo>;
begin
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

procedure TSpeech.Append(const AText, ALanguage: string);
begin
  if AText.Trim = '' then
    Exit;

  Prepare;
  { 장치를 바꾸면 읽던 것이 끊긴다: 읽을 것이 없을 때만 }
  if not Speaking then
    ApplyOutput;

  ApplyVoice(FVoiceObject, FVoice, ALanguage, AText, FAppliedVoice);

  var Number: Cardinal := 0;
  Check(FVoiceObject.Speak(PWideChar(AText), SPF_ASYNC or SPF_IS_NOT_XML, @Number));
  FTexts.AddOrSetValue(Number, AText);
end;

procedure TSpeech.Stop;
begin
  if FVoiceObject = nil then
    Exit;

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

procedure TSpeech.SaveToFile(const AText, AFileName, ALanguage: string);
begin
  var Speaker := NewVoice;
  Check(Speaker.SetRate(FRate));
  Check(Speaker.SetVolume(FVolume));

  var Applied := '';
  ApplyVoice(Speaker, FVoice, ALanguage, AText, Applied);

  var Wave := Default(WAVEFORMATEX);
  Wave.wFormatTag := WAVE_FORMAT_PCM;
  Wave.nChannels := 1;
  Wave.nSamplesPerSec := WaveRate;
  Wave.wBitsPerSample := 16;
  Wave.nBlockAlign := 2;
  Wave.nAvgBytesPerSec := WaveRate * 2;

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

    var Text: string;
    if not FTexts.TryGetValue(Event.ulStreamNum, Text) then
      Continue;

    case Event._bitfield and $FFFF of
      SPEI_START_INPUT_STREAM:
        DoStart(Text);
      SPEI_END_INPUT_STREAM:
        begin
          FTexts.Remove(Event.ulStreamNum);
          DoFinish(Text);
        end;
      SPEI_WORD_BOUNDARY:
        DoWord(Text, Integer(Event.lParam) + 1, Integer(Event.wParam));
    end;
  end;
end;

procedure TSpeech.DoStart(const AText: string);
begin
  if Assigned(FOnStart) then
    FOnStart(Self, AText);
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
  SpeechResStrings: array[0..4] of TResStringItem;

initialization
  SpeechResStrings[0].Res := @SSpeechFailed; SpeechResStrings[0].Name := 'SSpeechFailed';
  SpeechResStrings[1].Res := @SSpeechNoVoice; SpeechResStrings[1].Name := 'SSpeechNoVoice';
  SpeechResStrings[2].Res := @SSpeechSaveFailed; SpeechResStrings[2].Name := 'SSpeechSaveFailed';
  SpeechResStrings[3].Res := @SSpeechMainThread; SpeechResStrings[3].Name := 'SSpeechMainThread';
  SpeechResStrings[4].Res := @SSpeechNoLanguage; SpeechResStrings[4].Name := 'SSpeechNoLanguage';
  RegisterLangStrings('System.Speech', SpeechResStrings);

finalization
  TSpeech.FreeInstanceObject;
  UnregisterLangStrings(SpeechResStrings);

end.
