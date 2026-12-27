unit SpeechTests;

{ Speaking is silent (volume 0); the sound itself is looked at in the WAV files SaveToFile makes. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Diagnostics,
  Winapi.Windows,
  Winapi.ActiveX,
  Win32.Media.Audio,
  Win32.Media.Speech,
  System.Speech,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TSpeechTests = class(TTestCase)
  strict private
    FLog: TStringList;
    FSpeech: TSpeech;
    procedure Finished(Sender: TObject; const AText: string);
    procedure Pump(AMilliseconds: Integer; AUntilCount: Integer);
    procedure SpeakInFinish(Sender: TObject; const AText: string);
    procedure Started(Sender: TObject; const AText: string);
    procedure Word(Sender: TObject; const AText: string; AStart, ALength: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Voices_AllMakeSound;
    procedure Outputs_CanBeAsked;
    procedure Save_IsAWaveFile;
    procedure Save_HangulWithTheDefaultVoice;
    procedure Save_RateChangesTheLength;
    procedure Save_NoFolder_Raises;
    procedure Save_MarkupIsRead;
    procedure Speak_TellsStartWordsAndFinish;
    procedure Append_KeepsTheOrder;
    procedure Speak_DropsWhatWasRead;
    procedure Stop_WhilePaused_DoesNotBlockTheNext;
    procedure Speak_InsideFinish;
    procedure Unknown_VoiceAndOutput_FallBack;
    procedure WaitFor_Timeout;
    procedure InAThread;
    procedure Freed_WhileSpeaking;
    procedure Instance_IsOneOnTheMainThread;
    procedure Language_ChoosesTheVoice;
    procedure Append_LanguagesKeepTheirVoices;
    procedure Language_NoVoice_Raises;
  end;

implementation

const
  Long = '하나 둘 셋 넷 다섯 여섯 일곱 여덟 아홉 열. 하나 둘 셋 넷 다섯 여섯 일곱 여덟 아홉 열.';

function WavePath(const AName: string): string;
begin
  Result := TPath.Combine(TPath.GetDirectoryName(ParamStr(0)), AName + '.wav');
end;

{ the length of the sound that is not silence, in milliseconds }
function SoundOf(const AFileName: string): Integer;
begin
  var Bytes := TFile.ReadAllBytes(AFileName);
  var Loud := 0;
  var I := 44;
  while I + 1 < Length(Bytes) do
  begin
    if Abs(PSmallInt(@Bytes[I])^) > 200 then
      Inc(Loud);
    Inc(I, 2);
  end;
  Result := Loud * 1000 div 22050;
end;

procedure TSpeechTests.SetUp;
begin
  FLog := TStringList.Create;
  FSpeech := TSpeech.Create(nil);
  FSpeech.Volume := 0;
  FSpeech.Rate := 10;
  FSpeech.OnStart := Started;
  FSpeech.OnFinish := Finished;
end;

procedure TSpeechTests.TearDown;
begin
  FreeAndNil(FSpeech);
  FreeAndNil(FLog);
end;

procedure TSpeechTests.Started(Sender: TObject; const AText: string);
begin
  FLog.Add('+' + AText);
end;

procedure TSpeechTests.Finished(Sender: TObject; const AText: string);
begin
  FLog.Add('-' + AText);
end;

procedure TSpeechTests.SpeakInFinish(Sender: TObject; const AText: string);
begin
  FLog.Add('-' + AText);
  if FLog.Count < 5 then
    FSpeech.Speak('둘');
end;

procedure TSpeechTests.Word(Sender: TObject; const AText: string; AStart, ALength: Integer);
begin
  FLog.Add(Copy(AText, AStart, ALength));
end;

{ messages until the log has so many lines, or the time is over }
procedure TSpeechTests.Pump(AMilliseconds, AUntilCount: Integer);
begin
  var Watch := TStopwatch.StartNew;
  while (Watch.ElapsedMilliseconds < AMilliseconds) and (FLog.Count < AUntilCount) do
  begin
    var Message: TMsg;
    while PeekMessage(Message, 0, 0, 0, PM_REMOVE) do
      DispatchMessage(Message);
    Sleep(5);
  end;
end;

procedure TSpeechTests.Voices_AllMakeSound;
begin
  var List := TSpeech.Voices;
  Chk.IsTrue(Length(List) > 0, 'this PC has voices');
  FSpeech.Volume := 100;
  FSpeech.Rate := 0;
  for var I := 0 to High(List) do
  begin
    Writeln('  ', List[I].Language, ' ', Ord(List[I].Gender), ' ', List[I].Name);
    Chk.IsTrue(List[I].Name <> '', List[I].Id);
    Chk.IsTrue(List[I].Language <> '', List[I].Id);

    FSpeech.Voice := List[I].Id;
    var Path := WavePath('voice' + I.ToString);
    FSpeech.SaveToFile('12345', Path);
    Chk.IsTrue(SoundOf(Path) > 100, List[I].Name + ' is silent');
  end;
end;

procedure TSpeechTests.Outputs_CanBeAsked;
begin
  for var Item in TSpeech.Outputs do
  begin
    Writeln('  ', Item.Name);
    Chk.IsTrue(Item.Name <> '', Item.Id);
  end;
end;

procedure TSpeechTests.Save_IsAWaveFile;
begin
  FSpeech.Volume := 100;
  FSpeech.SaveToFile('12345', WavePath('wave'));
  var Bytes := TFile.ReadAllBytes(WavePath('wave'));
  Chk.AreEqual('RIFF', TEncoding.ASCII.GetString(Copy(Bytes, 0, 4)));
  Chk.AreEqual(Length(Bytes) - 8, PInteger(@Bytes[4])^, 'the length in the header');
  Chk.AreEqual(22050, PInteger(@Bytes[24])^, 'the rate');
end;

procedure TSpeechTests.Save_HangulWithTheDefaultVoice;
begin
  if not TSpeech.CanSpeak('ko') then
    Exit;

  FSpeech.Volume := 100;
  FSpeech.Rate := 0;
  FSpeech.SaveToFile('안녕하십니까', WavePath('hangul'));
  Chk.IsTrue(SoundOf(WavePath('hangul')) > 300);
end;

procedure TSpeechTests.Save_RateChangesTheLength;
begin
  FSpeech.Rate := -5;
  FSpeech.SaveToFile('12345', WavePath('slow'));
  FSpeech.Rate := 5;
  FSpeech.SaveToFile('12345', WavePath('fast'));
  Chk.IsTrue(TFile.GetSize(WavePath('slow')) > 2 * TFile.GetSize(WavePath('fast')));
end;

procedure TSpeechTests.Save_NoFolder_Raises;
begin
  Chk.WillRaise(
    procedure
    begin
      FSpeech.SaveToFile('12345', WavePath('no such folder\x'));
    end, ESpeech);
end;

{ text that begins like XML is text: it is neither dropped nor obeyed }
procedure TSpeechTests.Save_MarkupIsRead;
begin
  FSpeech.Volume := 100;
  FSpeech.SaveToFile('<silence msec="9000"/> 12345 & <b', WavePath('markup'));
  Chk.IsTrue(SoundOf(WavePath('markup')) > 100);
end;

procedure TSpeechTests.Speak_TellsStartWordsAndFinish;
begin
  FSpeech.OnWord := Word;
  FSpeech.Speak('사과 바나나');
  Chk.IsTrue(FSpeech.Speaking, 'begun');
  Pump(8000, 4);
  Chk.AreEqual('+사과 바나나|사과|바나나|-사과 바나나', string.Join('|', FLog.ToStringArray));
  Chk.IsFalse(FSpeech.Speaking, 'at once after OnFinish');
end;

procedure TSpeechTests.Append_KeepsTheOrder;
begin
  FSpeech.Speak('하나');
  FSpeech.Append('둘');
  FSpeech.Append('');
  FSpeech.Append('셋');
  Pump(15000, 6);
  Chk.AreEqual('+하나|-하나|+둘|-둘|+셋|-셋', string.Join('|', FLog.ToStringArray));
end;

procedure TSpeechTests.Speak_DropsWhatWasRead;
begin
  FSpeech.Rate := -10;
  FSpeech.Speak(Long);
  FSpeech.Append('버릴 글');
  Pump(8000, 1);
  FSpeech.Rate := 10;
  FSpeech.Speak('새 글');
  Pump(8000, 3);
  Pump(300, 99);
  Chk.AreEqual('+' + Long + '|+새 글|-새 글', string.Join('|', FLog.ToStringArray));
end;

procedure TSpeechTests.Stop_WhilePaused_DoesNotBlockTheNext;
begin
  FSpeech.Speak(Long);
  FSpeech.Paused := True;
  FSpeech.Paused := True;
  Chk.IsFalse(FSpeech.WaitFor(300), 'paused');
  Chk.IsTrue(FSpeech.Speaking);
  FSpeech.Stop;
  Chk.IsFalse(FSpeech.Paused);
  FLog.Clear;
  FSpeech.Speak('다음');
  Pump(8000, 2);
  Chk.AreEqual('+다음|-다음', string.Join('|', FLog.ToStringArray));
end;

procedure TSpeechTests.Speak_InsideFinish;
begin
  FSpeech.OnFinish := SpeakInFinish;
  FSpeech.Speak('하나');
  Pump(15000, 6);
  Chk.AreEqual('+하나|-하나|+둘|-둘|+둘|-둘', string.Join('|', FLog.ToStringArray));
end;

procedure TSpeechTests.Unknown_VoiceAndOutput_FallBack;
begin
  FSpeech.Voice := 'no such voice';
  FSpeech.Output := 'no such device';
  FSpeech.Speak('12345');
  Chk.IsTrue(FSpeech.WaitFor(8000));
end;

procedure TSpeechTests.WaitFor_Timeout;
begin
  Chk.IsTrue(FSpeech.WaitFor(0), 'nothing to read');
  FSpeech.Rate := -10;
  FSpeech.Speak(Long);
  Chk.IsFalse(FSpeech.WaitFor(200));
  FSpeech.Stop;
  Chk.IsTrue(FSpeech.WaitFor(2000), 'stopped');
end;

{ a thread that never turned COM on, and has no message loop }
procedure TSpeechTests.InAThread;
begin
  var Done := False;
  var Problem := '';
  var Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        var Speech := TSpeech.Create(nil);
        try
          Speech.Volume := 0;
          Speech.Rate := 10;
          Speech.Speak('12345');
          Done := Speech.WaitFor(8000);
        finally
          Speech.Free;
        end;
      except
        on E: Exception do
          Problem := E.Message;
      end;
    end);
  Worker.FreeOnTerminate := False;
  Worker.Start;
  Worker.WaitFor;
  Worker.Free;
  Chk.AreEqual('', Problem);
  Chk.IsTrue(Done);
end;

procedure TSpeechTests.Freed_WhileSpeaking;
begin
  FSpeech.Rate := -10;
  FSpeech.Speak(Long);
  Pump(8000, 1);
  var Watch := TStopwatch.StartNew;
  FreeAndNil(FSpeech);
  Chk.IsTrue(Watch.ElapsedMilliseconds < 1500, Watch.ElapsedMilliseconds.ToString);
  Pump(200, 99);
  Chk.AreEqual(1, FLog.Count);
end;

{ left speaking at the end of the program: it must end without an error }
procedure TSpeechTests.Instance_IsOneOnTheMainThread;
begin
  Chk.IsTrue(TSpeech.Instance = TSpeech.Instance);
  TSpeech.Instance.Volume := 0;
  TSpeech.Instance.Speak(Long, 'ko');
  Chk.IsTrue(TSpeech.Instance.Speaking);

  var Refused := False;
  var Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        TSpeech.Instance.Stop;
      except
        on ESpeech do
          Refused := True;
      end;
    end);
  Worker.FreeOnTerminate := False;
  Worker.Start;
  Worker.WaitFor;
  Worker.Free;
  Chk.IsTrue(Refused);
end;

{ the same sound as the voice of that language chosen by name }
procedure TSpeechTests.Language_ChoosesTheVoice;
begin
  if not (TSpeech.CanSpeak('ko') and TSpeech.CanSpeak('en')) then
    Exit;

  var Korean := '';
  var English := '';
  for var Item in TSpeech.Voices do
    if (Korean = '') and Item.Language.StartsWith('ko') then
      Korean := Item.Id
    else if (English = '') and Item.Language.StartsWith('en') then
      English := Item.Id;

  FSpeech.Volume := 100;
  FSpeech.Voice := Korean;
  FSpeech.SaveToFile('777', WavePath('ko'));
  FSpeech.SaveToFile('777', WavePath('koasked'), 'ko');
  FSpeech.SaveToFile('777', WavePath('enasked'), 'en-US');
  FSpeech.Voice := English;
  FSpeech.SaveToFile('777', WavePath('en'));

  Chk.AreEqual(TFile.GetSize(WavePath('ko')), TFile.GetSize(WavePath('koasked')), 'ko');
  Chk.AreEqual(TFile.GetSize(WavePath('en')), TFile.GetSize(WavePath('enasked')), 'en');
  Chk.IsTrue(TFile.GetSize(WavePath('ko')) <> TFile.GetSize(WavePath('en')), 'two voices');
end;

{ What Append with a language rests on: SetVoice leaves the text already queued with its voice. Two texts queued on one
  voice object, the voice changed between them, are as long as the two made apart. }
procedure TSpeechTests.Append_LanguagesKeepTheirVoices;

  function Render(const ATexts, AVoices: TArray<string>): Int64;
  const
    Voice_Class: TGUID = '{96749377-3391-11D2-9EE3-00C04F797396}';
    Stream_Class: TGUID = '{715D9C59-4442-11D2-9605-00C04F8EE628}';
    Token_Class: TGUID = '{EF411752-3736-4CB4-9C8C-8EF4CCB58EFE}';
    Wave_Format: TGUID = '{C31ADBAE-527F-4FF5-A230-F62BB61FF70C}';
  begin
    var Voice: ISpVoice;
    var Stream: ISpStream;
    Chk.IsTrue(Succeeded(CoCreateInstance(Voice_Class, nil, CLSCTX_ALL, ISpVoice, Voice)));
    Chk.IsTrue(Succeeded(CoCreateInstance(Stream_Class, nil, CLSCTX_ALL, ISpStream, Stream)));

    var Wave := Default(WAVEFORMATEX);
    Wave.wFormatTag := WAVE_FORMAT_PCM;
    Wave.nChannels := 1;
    Wave.nSamplesPerSec := 22050;
    Wave.wBitsPerSample := 16;
    Wave.nBlockAlign := 2;
    Wave.nAvgBytesPerSec := 44100;
    var Format := Wave_Format;
    var Path := WavePath('queue');
    Chk.IsTrue(Succeeded(Stream.BindToFile(PWideChar(Path), SPFM_CREATE_ALWAYS, @Format, @Wave, 0)));
    Chk.IsTrue(Succeeded(Voice.SetOutput(Stream, True)));

    { held until all is queued }
    Voice.Pause;
    for var I := 0 to High(ATexts) do
    begin
      var Token: ISpObjectToken;
      Chk.IsTrue(Succeeded(CoCreateInstance(Token_Class, nil, CLSCTX_ALL, ISpObjectToken, Token)));
      Chk.IsTrue(Succeeded(Token.SetId(nil, PWideChar(AVoices[I]), False)));
      Chk.IsTrue(Succeeded(Voice.SetVoice(Token)));
      Chk.IsTrue(Succeeded(Voice.Speak(PWideChar(ATexts[I]), SPF_ASYNC or SPF_IS_NOT_XML, nil)));
    end;
    Voice.Resume;
    Chk.IsTrue(Voice.WaitUntilDone(20000) = S_OK);
    Stream.Close;
    Result := TFile.GetSize(Path) - 44;
  end;

begin
  if not (TSpeech.CanSpeak('ko') and TSpeech.CanSpeak('en')) then
    Exit;

  var Korean := '';
  var English := '';
  for var Item in TSpeech.Voices do
    if (Korean = '') and Item.Language.StartsWith('ko') then
      Korean := Item.Id
    else if (English = '') and Item.Language.StartsWith('en') then
      English := Item.Id;

  var First := Render(['777777777'], [English]);
  var FirstWrong := Render(['777777777'], [Korean]);
  var Second := Render(['1'], [Korean]);
  var Both := Render(['777777777', '1'], [English, Korean]);
  Writeln('  en ', First, ' (ko ', FirstWrong, ') + ko ', Second, ' = ', Both);
  Chk.IsTrue(Abs(Both - First - Second) < Abs(Both - FirstWrong - Second), 'the first text kept its voice');
  Chk.IsTrue(Abs(Both - First - Second) < 4410, 'a tenth of a second');
end;

procedure TSpeechTests.Language_NoVoice_Raises;
begin
  Chk.IsFalse(TSpeech.CanSpeak('xx'));
  Chk.WillRaise(
    procedure
    begin
      FSpeech.Speak('12345', 'xx');
    end, ESpeech);
end;

initialization
  RegisterTest(TSpeechTests);

end.
