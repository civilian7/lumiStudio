unit Net.PhoneLink;

{ A phone in the same network and this PC, without the internet and without an app on the phone: the PC listens on one
  address of its own, the phone's browser opens the page there (a QR code of TPhoneLink.Url, TPhoneLinkView draws it),
  and sends photos and text, or takes what the PC hands out.

    PhoneLink1.SaveFolder := 'C:\Inbox';
    PhoneLink1.Start;                       // PhoneLink1.Url is what the phone opens

  Anybody in that network can reach the address, and it is plain HTTP. So:
  - nothing listens until Start, and only on one address of this PC (never on all of them);
  - the address has a random part (128 bits), new at each Start; without it there is no page and nothing is received -
    a body sent without it is refused before it is received (THttpServerBase.DoOnBodyBegin);
  - what is received is limited in size and count, a photo by what its bytes are (not by what it is called), and a file
    is saved under a name made here: the name on the phone is never part of a path;
  - the session ends by itself (SessionMinutes);
  - only what was handed out with OfferFile and OfferText can be read through it.

  Barcodes (plaBarcodes): the phone takes a picture, the PC reads it and says at once what it was; the picture is not
  kept. TPhoneScanner (vclphonelink) gives them to the form in front as a hand scanner's.

  What goes over the network is not encrypted: whoever can listen to that network can read it. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Barcode.Reader,
  Net.HttpServer.Base;
{$ENDREGION}

const
  { the ports tried when Port is 0 }
  PhoneLinkFirstPort = 48210;
  PhoneLinkLastPort = 48229;

type
  EPhoneLinkError = class(Exception);

  TPhoneLinkState = (plsStopped, plsListening, plsExpired);

  { what a phone may send }
  TPhoneLinkAccept = (plaPhotos, plaText, plaBarcodes);
  TPhoneLinkAccepts = set of TPhoneLinkAccept;

  { ppfHeic, ppfAvif: one kind of file (HEIF) with two codecs. Windows reads both with one decoder, given the codec from
    the Store }
  TPhonePhotoFormat = (ppfJpeg, ppfPng, ppfWebp, ppfHeic, ppfAvif);
  TPhonePhotoFormats = set of TPhonePhotoFormat;

  TPhonePhoto = record
    Content: TBytes;
    Format: TPhonePhotoFormat;
    { with the dot: .jpg, .png, .webp, .heic, .avif - by what the bytes are }
    Extension: string;
    { where it was saved (SaveFolder), '' when it was not }
    FileName: string;
    { what the phone called it, without any folder: to show, never to open }
    SentName: string;
    PeerAddress: string;
  end;

  { AAccept False: it is not kept (a saved file is deleted) and the phone is told so. AReply: what the phone shows in
    place of its own words }
  TPhonePhotoEvent = procedure(ASender: TObject; const APhoto: TPhonePhoto; var AAccept: Boolean;
    var AReply: string) of object;
  TPhoneTextEvent = procedure(ASender: TObject; const AText, APeerAddress: string; var AAccept: Boolean;
    var AReply: string) of object;
  TPhoneConnectedEvent = procedure(ASender: TObject; const APeerAddress: string) of object;

  TPhoneBarcode = record
    Text: string;
    { bkUnknown when it was typed }
    Kind: TBarcodeKind;
    { what the phone's user calls it, to tell several apart: a word of theirs, no proof of who it is. '' not given }
    PhoneName: string;
    PeerAddress: string;
    { typed on the phone: a barcode that cannot be read }
    IsTyped: Boolean;
  end;

  { AAccept False: the program does not take it (no such product), and the phone says so. AReply: what the phone shows
    below the barcode, such as the product's name }
  TPhoneBarcodeEvent = procedure(ASender: TObject; const ABarcode: TPhoneBarcode; var AAccept: Boolean;
    var AReply: string) of object;

  { pbaNobody: no screen of the program takes barcodes now }
  TPhoneBarcodeAnswer = (pbaTaken, pbaRefused, pbaNobody);
  TPhoneLink = class;
  TPhoneBarcodeTaker = function(ALink: TPhoneLink; const ABarcode: TPhoneBarcode;
    out AReply: string): TPhoneBarcodeAnswer;

  TPhoneOffer = record
    Id: Integer;
    IsFile: Boolean;
    Name: string;
    FileName: string;
    Size: Int64;
    Text: string;
  end;

  TPhoneLink = class(TComponent)
  private
    type
      TPhoneRoute = (prNone, prPage, prOffers, prFile, prPhoto, prText, prBarcode, prTyped);
  private
    FHost: string;
    FPort: Integer;
    FPreferredPort: Integer;
    FTitle: string;
    FAccepts: TPhoneLinkAccepts;
    FPhotoFormats: TPhonePhotoFormats;
    FMaxPhotoSize: Integer;
    FMaxPhotos: Integer;
    FMaxTextSize: Integer;
    FMaxTexts: Integer;
    FPhotoMaxSide: Integer;
    FSessionMinutes: Integer;
    FSaveFolder: string;
    FLocalNetworkOnly: Boolean;
    FEventsOnMainThread: Boolean;
    FKeepToken: Boolean;
    FOnPhotoReceived: TPhonePhotoEvent;
    FOnTextReceived: TPhoneTextEvent;
    FOnBarcode: TPhoneBarcodeEvent;
    FBarcodeTaker: TPhoneBarcodeTaker;
    FBarcodeKinds: TBarcodeKinds;
    FOnConnected: TPhoneConnectedEvent;
    FOnChange: TNotifyEvent;

    FState: TPhoneLinkState;
    FToken: string;
    FAddress: string;
    FActivePort: Integer;
    FUrl: string;
    FHostHeader: string;
    FExpiresAt: UInt64;
    FServer: TObject;
    FServerRef: IInterface;
    FWatch: TThread;
    { the offers, what waits for the main thread, the counts }
    FLock: TCriticalSection;
    { one event at a time when they are not on the main thread; opening and closing }
    FEventLock: TCriticalSection;
    FStateLock: TCriticalSection;
    FOffers: TArray<TPhoneOffer>;
    FLastOfferId: Integer;
    FPending: TArray<IInterface>;
    FMainWork: TArray<TProc>;
    FObservers: TArray<TNotifyEvent>;
    FStopping: Integer;
    FExpired: Integer;
    FChangePosted: Integer;
    { taken or being taken: against the limits }
    FPhotosTaken: Integer;
    FTextsTaken: Integer;
    FPhotosReceived: Integer;
    FTextsReceived: Integer;
    FBarcodesReceived: Integer;
    { pictures being read }
    FReading: Integer;
    { TAnsweredBarcode: the last ones, so that one that is sent again does not count twice }
    FAnswered: TArray<IInterface>;
    FPhoneConnected: Boolean;
    FPeerAddress: string;
    FEventDepth: Integer;
    FEventThread: TThreadID;
    FStopDeferred: Boolean;

    procedure CheckStopped;
    procedure SetHost(const AValue: string);
    procedure SetPort(AValue: Integer);
    procedure SetTitle(const AValue: string);
    procedure SetAccepts(AValue: TPhoneLinkAccepts);
    procedure SetPhotoFormats(AValue: TPhonePhotoFormats);
    procedure SetMaxPhotoSize(AValue: Integer);
    procedure SetMaxPhotos(AValue: Integer);
    procedure SetMaxTextSize(AValue: Integer);
    procedure SetMaxTexts(AValue: Integer);
    procedure SetPhotoMaxSide(AValue: Integer);
    procedure SetBarcodeKinds(AValue: TBarcodeKinds);
    procedure SetSessionMinutes(AValue: Integer);
    procedure SetSaveFolder(const AValue: string);
    procedure SetLocalNetworkOnly(AValue: Boolean);
    procedure SetEventsOnMainThread(AValue: Boolean);
    procedure SetToken(const AValue: string);
    function GetActive: Boolean;
    function GetSecondsLeft: Integer;
    function GetOffers: TArray<TPhoneOffer>;

    function Listen(const AAddress: string; APort: Integer): Boolean;
    procedure StopWatch;
    procedure CloseServer(AFromWatch: Boolean);
    procedure Expire(AFromWatch: Boolean);
    procedure ExpireOnMain;
    procedure Tick;
    procedure PostToMain(const AWork: TProc);
    procedure ProcessMain;
    procedure Changed;
    procedure DoChanged;
    procedure NotifyObservers;
    procedure NoteConnected(const APeerAddress: string);
    procedure DoConnected(const APeerAddress: string);
    function NewOffer(const AOffer: TPhoneOffer): Integer;
    function TakeOne(var ATaken: Integer; ALimit: Integer): Boolean;
    procedure GiveBack(var ATaken: Integer);
    function SaveName(const AExtension: string): string;

    { on the server's threads }
    function RouteOf(const ARequest: IHttpRequest; out ARest: string): TPhoneRoute;
    function PageBytes: TBytes;
    function OffersJson: string;
    procedure SendOffer(const AResponse: IHttpResponse; const AId: string);
    procedure ReceivePhoto(const ARequest: IHttpRequest; const AResponse: IHttpResponse; const AContent: TBytes);
    procedure ReceiveText(const ARequest: IHttpRequest; const AResponse: IHttpResponse; const AContent: TBytes);
    { the answer it has had, or that it is being worked on; False: it is new }
    function AnsweredBefore(const AId: string; const AResponse: IHttpResponse): Boolean;
    procedure ReceiveBarcode(const ARequest: IHttpRequest; const AResponse: IHttpResponse; const AContent: TBytes);
    procedure ReceiveTyped(const ARequest: IHttpRequest; const AResponse: IHttpResponse; const AContent: TBytes);
    procedure SubmitBarcode(const AResponse: IHttpResponse; const AId: string; const ABarcode: TPhoneBarcode);
    { AJob: IPhoneJob }
    procedure Submit(const AJob: IInterface);
    procedure RunJob(const AJob: IInterface);
    procedure MayReceive(const ARequest: IHttpRequest; var ADecision: THttpBodyDecision);
    procedure Handle(const ARequest: IHttpRequest; const AResponse: IHttpResponse);
  protected
    { the session that is open ends so long from now, whatever SessionMinutes says }
    procedure ShortenSession(AMilliseconds: Cardinal);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { Opens the address. EPhoneLinkError when this PC has no address in a private network, or none can be listened on.
      A new token each time, unless KeepToken }
    procedure Start;
    { Closes it; those that wait are told. In an event on the main thread it closes once that event has answered }
    procedure Stop;

    { Hands a file out to the phone, under AName ('': the file's own name). The id of the offer }
    function OfferFile(const AFileName: string; const AName: string = ''): Integer;
    function OfferText(const AText: string; const AName: string = ''): Integer;
    procedure RemoveOffer(AId: Integer);
    procedure ClearOffers;
    property Offers: TArray<TPhoneOffer> read GetOffers;

    { Called on the main thread whenever something to show changed (state, a phone came, something was received): for
      controls that show it. OnChange is the application's own }
    procedure AddObserver(const AEvent: TNotifyEvent);
    procedure RemoveObserver(const AEvent: TNotifyEvent);

    property Active: Boolean read GetActive;
    property State: TPhoneLinkState read FState;
    { what the phone opens: http://address:port/token. '' when it does not listen }
    property Url: string read FUrl;
    { the address and the port it listens on }
    property Address: string read FAddress;
    property ActivePort: Integer read FActivePort;
    { tried first when Port is 0: the port of the last time, so that the address stays. An application that wants it
      to stay between runs keeps ActivePort and puts it here }
    property PreferredPort: Integer read FPreferredPort write FPreferredPort;
    { the random part of the address. With KeepToken the same one goes on (an address that was bookmarked on the
      phone); it can be given then, 16 or more of A-Z a-z 0-9 - _ }
    property Token: string read FToken write SetToken;
    property KeepToken: Boolean read FKeepToken write FKeepToken;
    property PhotosReceived: Integer read FPhotosReceived;
    property TextsReceived: Integer read FTextsReceived;
    property BarcodesReceived: Integer read FBarcodesReceived;
    { set by TPhoneScanner: takes the barcodes in place of OnBarcode }
    property BarcodeTaker: TPhoneBarcodeTaker read FBarcodeTaker write FBarcodeTaker;
    { a phone has opened the page since Start }
    property PhoneConnected: Boolean read FPhoneConnected;
    property PeerAddress: string read FPeerAddress;
    { until the session ends; -1 when it does not end by itself, 0 when it does not listen }
    property SecondsLeft: Integer read GetSecondsLeft;
  published
    { the address of this PC to listen on; '' the first of PhoneLinkAddresses. Never all addresses }
    property Host: string read FHost write SetHost;
    { 0: the first free one of PhoneLinkFirstPort..PhoneLinkLastPort, PreferredPort before them }
    property Port: Integer read FPort write SetPort default 0;
    { the heading of the page; '' the page's own }
    property Title: string read FTitle write SetTitle;
    property Accepts: TPhoneLinkAccepts read FAccepts write SetAccepts default [plaPhotos, plaText];
    property PhotoFormats: TPhonePhotoFormats read FPhotoFormats write SetPhotoFormats
      default [ppfJpeg, ppfPng, ppfWebp, ppfHeic, ppfAvif];
    { bytes of one photo }
    property MaxPhotoSize: Integer read FMaxPhotoSize write SetMaxPhotoSize default 20 * 1024 * 1024;
    { in one session }
    property MaxPhotos: Integer read FMaxPhotos write SetMaxPhotos default 100;
    { bytes of one text (UTF-8) }
    property MaxTextSize: Integer read FMaxTextSize write SetMaxTextSize default 256 * 1024;
    property MaxTexts: Integer read FMaxTexts write SetMaxTexts default 100;
    { the phone makes a photo no longer than this (pixels) and sends it as JPEG; 0 as it is }
    property PhotoMaxSide: Integer read FPhotoMaxSide write SetPhotoMaxSide default 0;
    { of the barcodes on pictures }
    property BarcodeKinds: TBarcodeKinds read FBarcodeKinds write SetBarcodeKinds default UsualBarcodeKinds;
    { the address is closed so long after Start; 0 it stays until Stop }
    property SessionMinutes: Integer read FSessionMinutes write SetSessionMinutes default 30;
    { photos are saved here, under names made here; '' they are only given to OnPhotoReceived }
    property SaveFolder: string read FSaveFolder write SetSaveFolder;
    { only peers with an address of a private network are let in }
    property LocalNetworkOnly: Boolean read FLocalNetworkOnly write SetLocalNetworkOnly default True;
    { False: the events come on the server's threads, one at a time (a program without a message loop). Stop must not
      be called in them then }
    property EventsOnMainThread: Boolean read FEventsOnMainThread write SetEventsOnMainThread default True;
    property OnPhotoReceived: TPhonePhotoEvent read FOnPhotoReceived write FOnPhotoReceived;
    property OnTextReceived: TPhoneTextEvent read FOnTextReceived write FOnTextReceived;
    { a barcode was read on a picture, or typed on the phone. Not called while a TPhoneScanner has this link }
    property OnBarcode: TPhoneBarcodeEvent read FOnBarcode write FOnBarcode;
    { a phone opened the page }
    property OnConnected: TPhoneConnectedEvent read FOnConnected write FOnConnected;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

{ the addresses of this PC in private networks, Wi-Fi first; those of virtual adapters only when there are no others }
function PhoneLinkAddresses: TArray<string>;
{ what kind of picture the bytes are; False none that a phone may send }
function PhonePhotoFormatOf(const AContent: TBytes; out AFormat: TPhonePhotoFormat): Boolean;
{ a name a phone gave, without folders and without what a file name cannot have; to show only }
function PhoneSentName(const AName: string): string;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Crypt,
  System.ImageFiles,
  Net.Socket.Base,
  Net.Acl,
  Net.IpUtils,
  Net.NetworkInterfaces,
  Net.Server;
{$ENDREGION}

resourcestring
  SPhoneLinkNoNetwork = '이 PC에 사설 네트워크 주소가 없습니다.';
  SPhoneLinkCannotListen = '%s 주소로 휴대폰을 기다릴 수 없습니다.';
  SPhoneLinkAllAddresses = '모든 주소(%s)로는 열지 않습니다. 이 PC의 주소 하나를 지정하세요.';
  SPhoneLinkListening = '열려 있는 동안에는 %s 속성을 바꿀 수 없습니다.';
  SPhoneLinkBadToken = '토큰은 영문자, 숫자, -, _ 로 16자 이상이어야 합니다.';
  SPhoneLinkStopInEvent = 'EventsOnMainThread 가 꺼져 있으면 이벤트 안에서 Stop 을 부를 수 없습니다.';
  SPhoneLinkNoFile = '%s 파일이 없습니다.';
  SPhoneLinkNoReader = '바코드를 읽을 수 없어 휴대폰을 기다리지 않습니다: %s';

var
  PhoneLinkResStrings: array[0..7] of TResStringItem;

{ the page (res\phonelink.html), a byte a character }
{$embedstr PhoneLinkPage 'res\phonelink.html'}

const
  PageConfigMark = '{/*CONFIG*/}';
  { requests that wait for the main thread at once, and how long one waits }
  MostPending = 8;
  LongestWait = 20000;
  WatchInterval = 250;
  LongestSentName = 100;
  { a phone on slow Wi-Fi sends a large photo for a while }
  ReceiveTimeout = 120000;
  { a barcode's picture is made no longer than this by the phone (pixels): enough for a barcode that fills a third of it,
    and a tenth of what the camera gives }
  BarcodeMaxSide = 2400;
  { pictures read at once; the phones ask again }
  MostReading = 4;
  LongestTyped = 4096;
  LongestPhoneName = 40;
  MostAnswered = 256;

type
  TPhoneAnswer = record
    Status: Integer;
    Code: string;
    Text: string;
    { more of the answer, as JSON after a comma }
    More: string;
    class function Make(AStatus: Integer; const ACode: string; const AText: string = ''): TPhoneAnswer; static;
  end;

  { one barcode that a phone has sent, by the phone's number for it }
  IAnsweredBarcode = interface
    ['{0A6C6C2B-3F0B-4B63-9C55-6C2B0F3E9D41}']
    function Id: string;
    { False: it is still being worked on }
    function IsDone: Boolean;
    function Answer: TPhoneAnswer;
    procedure Done(const AAnswer: TPhoneAnswer);
  end;

  TAnsweredBarcode = class(TInterfacedObject, IAnsweredBarcode)
  private
    FId: string;
    FIsDone: Boolean;
    FAnswer: TPhoneAnswer;
  public
    constructor Create(const AId: string);
    function Id: string;
    function IsDone: Boolean;
    function Answer: TPhoneAnswer;
    procedure Done(const AAnswer: TPhoneAnswer);
  end;

  { a photo or a text between the thread of its request and the thread of the events: whoever comes first has it }
  IPhoneJob = interface
    ['{5B5B3C0A-6F0E-4B8B-9D0F-2A6E5B0C7A11}']
    { False: it was given up before }
    function Run(out AAnswer: TPhoneAnswer): Boolean;
    procedure GiveUp;
    function Overdue(ANow: UInt64): Boolean;
    function Response: IHttpResponse;
  end;

  TPhoneJob = class(TInterfacedObject, IPhoneJob)
  private
    FWork: TFunc<TPhoneAnswer>;
    FOnGiveUp: TProc;
    FResponse: IHttpResponse;
    { 0 nobody, 1 the thread of the events, 2 given up }
    FTaken: Integer;
    FDeadline: UInt64;
  public
    constructor Create(const AResponse: IHttpResponse; const AWork: TFunc<TPhoneAnswer>; const AOnGiveUp: TProc);
    function Run(out AAnswer: TPhoneAnswer): Boolean;
    procedure GiveUp;
    function Overdue(ANow: UInt64): Boolean;
    function Response: IHttpResponse;
  end;

  TPhoneHttpServer = class(THttpServerBase)
  private
    FLink: TPhoneLink;
    FClosed: Integer;
    FInFlight: Integer;
    function Enter: Boolean;
    procedure Leave;
  protected
    procedure DoOnBodyBegin(const AConnection: IHttpConnection; var ADecision: THttpBodyDecision); override;
    procedure DoOnRequest(const AConnection: IHttpConnection); override;
  public
    { peers that are not of a private network are refused when the connection is made, before anything is read }
    procedure LocalPeersOnly;
    { no more requests reach the link, and none is in it when this returns }
    procedure Close;
  end;

  TPhoneWatch = class(TThread)
  private
    FLink: TPhoneLink;
    FWake: TEvent;
  protected
    procedure Execute; override;
  public
    constructor Create(ALink: TPhoneLink);
    destructor Destroy; override;
    procedure Wake;
  end;

{$REGION 'helpers'}

function JsonText(const AText: string): string;
begin
  var Builder := TStringBuilder.Create(Length(AText) + 2);
  try
    Builder.Append('"');
    for var I := 1 to Length(AText) do
    begin
      var Letter := AText[I];
      case Letter of
        '"': Builder.Append('\"');
        '\': Builder.Append('\\');
        #8: Builder.Append('\b');
        #9: Builder.Append('\t');
        #10: Builder.Append('\n');
        #12: Builder.Append('\f');
        #13: Builder.Append('\r');
        { the text goes into a script of the page too }
        #0..#7, #11, #14..#31, '<', '>', '&', #$2028, #$2029:
          Builder.Append('\u').Append(IntToHex(Ord(Letter), 4));
      else
        Builder.Append(Letter);
      end;
    end;
    Builder.Append('"');
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

function SameSecret(const ALeft, ARight: string): Boolean;
begin
  if Length(ALeft) <> Length(ARight) then
    Exit(False);

  { all of it is compared, however early it differs }
  var Difference := 0;
  for var I := 1 to Length(ALeft) do
    Difference := Difference or (Ord(ALeft[I]) xor Ord(ARight[I]));
  Result := Difference = 0;
end;

function IsTokenText(const AText: string): Boolean;
begin
  Result := Length(AText) >= 16;
  for var I := 1 to Length(AText) do
    if not CharInSet(AText[I], ['A'..'Z', 'a'..'z', '0'..'9', '-', '_']) then
      Exit(False);
end;

function NewToken: string;
begin
  Result := LowerCase(TCrypt.HexEncode(TCrypt.RandomBytes(16)));
end;

function PhonePhotoFormatOf(const AContent: TBytes; out AFormat: TPhonePhotoFormat): Boolean;
begin
  Result := True;
  case ImageFileKindOf(AContent) of
    ikJpeg: AFormat := ppfJpeg;
    ikPng: AFormat := ppfPng;
    ikWebP: AFormat := ppfWebp;
    ikHeif: AFormat := ppfHeic;
    ikAvif: AFormat := ppfAvif;
  else
    Result := False;
  end;
end;

function PhotoExtension(AFormat: TPhonePhotoFormat): string;
const
  Kinds: array[TPhonePhotoFormat] of TImageFileKind = (ikJpeg, ikPng, ikWebP, ikHeif, ikAvif);
begin
  Result := ImageFileExtension(Kinds[AFormat]);
end;

function PhoneSentName(const AName: string): string;
begin
  Result := '';
  for var I := 1 to Length(AName) do
  begin
    var Letter := AName[I];
    { what comes after the last separator is the name }
    if CharInSet(Letter, ['/', '\', ':']) then
      Result := ''
    else if (Letter >= ' ') and not CharInSet(Letter, ['<', '>', '"', '|', '?', '*', #127]) then
      Result := Result + Letter;
  end;

  Result := Result.Trim;
  while Result.StartsWith('.') do
    Delete(Result, 1, 1);
  while Result.EndsWith('.') or Result.EndsWith(' ') do
    SetLength(Result, Length(Result) - 1);
  if Length(Result) > LongestSentName then
    SetLength(Result, LongestSentName);
end;

function PhoneLinkAddresses: TArray<string>;
var
  Ranked: array[0..2] of TArray<string>;
  Address: TIpAddress;
begin
  { under test: an address of the network would bring up the firewall's question (TSocketAPI.BindListener) }
  if System.SysUtils.GetEnvironmentVariable('LUMI_LOCAL_ONLY') = '1' then
    Exit(['127.0.0.1']);

  for var Adapter in TNetworkInterfaces.GetAll do
  begin
    if (Adapter.Status <> nsUp) or Adapter.IsLoopback then
      Continue;

    var IsVirtual := False;
    var Description := LowerCase(Adapter.Description);
    for var Mark in ['virtual', 'hyper-v', 'vmware', 'vpn', 'tap-', 'wireguard', 'wintun', 'bluetooth'] do
      if Pos(Mark, Description) > 0 then
        IsVirtual := True;

    var Rank := 1;
    if IsVirtual or not (Adapter.NicType in [ntWifi, ntEthernet]) then
      Rank := 2
    else if Adapter.NicType = ntWifi then
      Rank := 0;

    for var Unicast in Adapter.Unicast do
      if Unicast.IsIPv4 and TIpAddress.TryParse(Unicast.IpAddress, Address) and Address.IsPrivate then
        Ranked[Rank] := Ranked[Rank] + [Unicast.IpAddress];
  end;

  Result := Ranked[0] + Ranked[1];
  if Result = nil then
    Result := Ranked[2];
end;

function BodyOf(const ARequest: IHttpRequest): TBytes;
begin
  Result := nil;
  case ARequest.BodyType of
    btBinary:
      begin
        { a request without a body has no stream }
        if not (ARequest.Body is TStream) then
          Exit;

        var Body := TStream(ARequest.Body);
        SetLength(Result, Body.Size);
        Body.Position := 0;
        if Length(Result) > 0 then
          Body.ReadBuffer(Result[0], Length(Result));
      end;
    { sent without saying what it is }
    btUrlEncoded:
      Result := ARequest.RawBody;
  end;
end;

procedure SendAnswer(const AResponse: IHttpResponse; const AAnswer: TPhoneAnswer; const AOnSent: TProc = nil);
begin
  AResponse.StatusCode := AAnswer.Status;
  AResponse.ContentType := 'application/json; charset=utf-8';
  var Body := TEncoding.UTF8.GetBytes('{"code":' + JsonText(AAnswer.Code) + ',"text":' + JsonText(AAnswer.Text) +
    AAnswer.More + '}');
  if Assigned(AOnSent) then
    AResponse.Send(Body,
      procedure(const AConnection: IConnection; const ASuccess: Boolean)
      begin
        AOnSent();
      end)
  else
    AResponse.Send(Body);
end;

class function TPhoneAnswer.Make(AStatus: Integer; const ACode, AText: string): TPhoneAnswer;
begin
  Result.Status := AStatus;
  Result.Code := ACode;
  Result.Text := AText;
  Result.More := '';
end;

{ ',"barcode":"880...","kind":"EAN-13"' }
function BarcodeJson(const AText: string; AKind: TBarcodeKind): string;
begin
  Result := ',"barcode":' + JsonText(AText) + ',"kind":' + JsonText(BarcodeKindName(AKind));
end;

constructor TAnsweredBarcode.Create(const AId: string);
begin
  inherited Create;
  FId := AId;
end;

function TAnsweredBarcode.Id: string;
begin
  Result := FId;
end;

function TAnsweredBarcode.IsDone: Boolean;
begin
  Result := FIsDone;
end;

function TAnsweredBarcode.Answer: TPhoneAnswer;
begin
  Result := FAnswer;
end;

procedure TAnsweredBarcode.Done(const AAnswer: TPhoneAnswer);
begin
  FAnswer := AAnswer;
  FIsDone := True;
end;

{$ENDREGION}

{$REGION 'TPhoneJob'}

constructor TPhoneJob.Create(const AResponse: IHttpResponse; const AWork: TFunc<TPhoneAnswer>; const AOnGiveUp: TProc);
begin
  inherited Create;
  FResponse := AResponse;
  FWork := AWork;
  FOnGiveUp := AOnGiveUp;
  FDeadline := GetTickCount64 + LongestWait;
end;

function TPhoneJob.Run(out AAnswer: TPhoneAnswer): Boolean;
begin
  Result := AtomicCmpExchange(FTaken, 1, 0) = 0;
  if not Result then
    Exit;

  try
    AAnswer := FWork();
  except
    { what went wrong in the application is not the phone's to read }
    on Exception do
    begin
      AAnswer := TPhoneAnswer.Make(500, 'busy');
      if Assigned(FOnGiveUp) then
        FOnGiveUp();
    end;
  end;
end;

procedure TPhoneJob.GiveUp;
begin
  if AtomicCmpExchange(FTaken, 2, 0) <> 0 then
    Exit;

  if Assigned(FOnGiveUp) then
    FOnGiveUp();
  SendAnswer(FResponse, TPhoneAnswer.Make(503, 'busy'));
end;

function TPhoneJob.Overdue(ANow: UInt64): Boolean;
begin
  Result := ANow >= FDeadline;
end;

function TPhoneJob.Response: IHttpResponse;
begin
  Result := FResponse;
end;

{$ENDREGION}

{$REGION 'TPhoneHttpServer'}

function TPhoneHttpServer.Enter: Boolean;
begin
  AtomicIncrement(FInFlight);
  Result := AtomicCmpExchange(FClosed, 0, 0) = 0;
  if not Result then
    AtomicDecrement(FInFlight);
end;

procedure TPhoneHttpServer.Leave;
begin
  AtomicDecrement(FInFlight);
end;

procedure TPhoneHttpServer.LocalPeersOnly;
begin
  var List := GetAcl;
  List.Mode := amWhitelistOnly;
  for var Range in ['127.0.0.0/8', '10.0.0.0/8', '172.16.0.0/12', '192.168.0.0/16', '169.254.0.0/16'] do
    List.AddWhite(Range);
  List.Enabled := True;
end;

procedure TPhoneHttpServer.Close;
begin
  AtomicExchange(FClosed, 1);
  Stop;
  while AtomicCmpExchange(FInFlight, 0, 0) <> 0 do
    Sleep(1);
end;

procedure TPhoneHttpServer.DoOnBodyBegin(const AConnection: IHttpConnection; var ADecision: THttpBodyDecision);
begin
  if not Enter then
  begin
    ADecision.Reject(503, 'busy');
    Exit;
  end;

  try
    FLink.MayReceive(AConnection.Request, ADecision);
  finally
    Leave;
  end;
end;

procedure TPhoneHttpServer.DoOnRequest(const AConnection: IHttpConnection);
begin
  var Response := AConnection.Response;
  if not Enter then
  begin
    Response.SendStatus(503, 'busy');
    Exit;
  end;

  try
    try
      FLink.Handle(AConnection.Request, Response);
    except
      on Exception do
        if not Response.Sent then
          Response.SendStatus(500, 'busy');
    end;
  finally
    Leave;
  end;
end;

{$ENDREGION}

{$REGION 'TPhoneWatch'}

constructor TPhoneWatch.Create(ALink: TPhoneLink);
begin
  FLink := ALink;
  FWake := TEvent.Create(nil, True, False, '');
  inherited Create(False);
end;

destructor TPhoneWatch.Destroy;
begin
  inherited Destroy;
  FWake.Free;
end;

procedure TPhoneWatch.Wake;
begin
  Terminate;
  FWake.SetEvent;
end;

procedure TPhoneWatch.Execute;
begin
  while not Terminated do
  begin
    if FWake.WaitFor(WatchInterval) = wrSignaled then
      Break;
    if not Terminated then
      FLink.Tick;
  end;
end;

{$ENDREGION}

{$REGION 'TPhoneLink: on the server''s threads'}

{ /token, /token/offers, /token/file/3, /token/photo, /token/text, /token/barcode, /token/typed - and nothing else, for nobody else }
function TPhoneLink.RouteOf(const ARequest: IHttpRequest; out ARest: string): TPhoneLink.TPhoneRoute;
begin
  Result := prNone;
  ARest := '';

  { a page of somebody else that was told a name for this address does not get in with it }
  if not SameText(ARequest.Header['Host'], FHostHeader) then
    Exit;

  var Path := ARequest.Path;
  if (Length(Path) < 2) or (Path[1] <> '/') then
    Exit;

  var TokenEnd := Pos('/', Path, 2);
  if TokenEnd = 0 then
    TokenEnd := Length(Path) + 1;
  if not SameSecret(Copy(Path, 2, TokenEnd - 2), FToken) then
    Exit;

  var Rest := Copy(Path, TokenEnd + 1, MaxInt);
  if Rest = '' then
    Result := prPage
  else if Rest = 'offers' then
    Result := prOffers
  else if Rest = 'photo' then
    Result := prPhoto
  else if Rest = 'text' then
    Result := prText
  else if Rest = 'barcode' then
    Result := prBarcode
  else if Rest = 'typed' then
    Result := prTyped
  else if Rest.StartsWith('file/') then
  begin
    Result := prFile;
    ARest := Copy(Rest, 6, MaxInt);
  end;
end;

{ Before a body is received, by its headers alone: what is refused here is not received. }
procedure TPhoneLink.MayReceive(const ARequest: IHttpRequest; var ADecision: THttpBodyDecision);
var
  Rest: string;
begin
  var Route := RouteOf(ARequest, Rest);
  if not (Route in [prPhoto, prText, prBarcode, prTyped]) then
  begin
    ADecision.Reject(404, 'not-found');
    Exit;
  end;

  if AtomicCmpExchange(FExpired, 0, 0) <> 0 then
  begin
    ADecision.Reject(410, 'expired');
    Exit;
  end;

  if ARequest.Method <> 'POST' then
  begin
    ADecision.Reject(405, 'not-found');
    Exit;
  end;

  if ((Route = prPhoto) and not (plaPhotos in FAccepts)) or ((Route = prText) and not (plaText in FAccepts)) or
    ((Route in [prBarcode, prTyped]) and not (plaBarcodes in FAccepts)) then
  begin
    ADecision.Reject(404, 'not-found');
    Exit;
  end;

  if ARequest.BodyType = btMultiPart then
  begin
    ADecision.Reject(415, 'not-found');
    Exit;
  end;

  { a body that does not say how long it is could be any length }
  if ARequest.ContentLength < 0 then
  begin
    ADecision.Reject(411, 'too-large');
    Exit;
  end;

  var Limit := FMaxTextSize;
  if Route in [prPhoto, prBarcode] then
    Limit := FMaxPhotoSize
  else if Route = prTyped then
    Limit := LongestTyped;
  if ARequest.ContentLength > Limit then
  begin
    ADecision.Reject(413, 'too-large');
    Exit;
  end;

  FLock.Enter;
  try
    if ((Route = prPhoto) and (FPhotosTaken >= FMaxPhotos)) or ((Route = prText) and (FTextsTaken >= FMaxTexts)) then
      ADecision.Reject(429, 'limit');
  finally
    FLock.Leave;
  end;
end;

procedure TPhoneLink.Handle(const ARequest: IHttpRequest; const AResponse: IHttpResponse);
var
  Rest: string;
begin
  AResponse.Header['Cache-Control'] := 'no-store';
  AResponse.Header['X-Content-Type-Options'] := 'nosniff';
  AResponse.Header['Referrer-Policy'] := 'no-referrer';

  var Route := RouteOf(ARequest, Rest);
  if Route = prNone then
  begin
    AResponse.SendStatus(404, 'not-found');
    Exit;
  end;

  if AtomicCmpExchange(FExpired, 0, 0) <> 0 then
  begin
    SendAnswer(AResponse, TPhoneAnswer.Make(410, 'expired'));
    Exit;
  end;

  var IsPost := ARequest.Method = 'POST';
  if (Route in [prPhoto, prText, prBarcode, prTyped]) <> IsPost then
  begin
    AResponse.SendStatus(405, 'not-found');
    Exit;
  end;

  if not IsPost and (ARequest.Method <> 'GET') then
  begin
    AResponse.SendStatus(405, 'not-found');
    Exit;
  end;

  case Route of
    prPage:
      begin
        AResponse.ContentType := 'text/html; charset=utf-8';
        AResponse.Header['Content-Security-Policy'] := 'default-src ''none''; img-src blob:; connect-src ''self''; ' +
          'style-src ''unsafe-inline''; script-src ''unsafe-inline''; frame-ancestors ''none''; base-uri ''none''; ' +
          'form-action ''none''';
        AResponse.Send(PageBytes);
        NoteConnected(ARequest.Connection.PeerAddr);
      end;
    prOffers:
      begin
        AResponse.ContentType := 'application/json; charset=utf-8';
        AResponse.Send(TEncoding.UTF8.GetBytes(OffersJson));
      end;
    prFile:
      SendOffer(AResponse, Rest);
    prPhoto:
      if plaPhotos in FAccepts then
        ReceivePhoto(ARequest, AResponse, BodyOf(ARequest))
      else
        AResponse.SendStatus(404, 'not-found');
    prText:
      if plaText in FAccepts then
        ReceiveText(ARequest, AResponse, BodyOf(ARequest))
      else
        AResponse.SendStatus(404, 'not-found');
    prBarcode, prTyped:
      if not (plaBarcodes in FAccepts) then
        AResponse.SendStatus(404, 'not-found')
      else if Route = prBarcode then
        ReceiveBarcode(ARequest, AResponse, BodyOf(ARequest))
      else
        ReceiveTyped(ARequest, AResponse, BodyOf(ARequest));
  end;
end;

function TPhoneLink.PageBytes: TBytes;
begin
  var Config := '{"title":' + JsonText(FTitle)
    + ',"photos":' + LowerCase(BoolToStr(plaPhotos in FAccepts, True))
    + ',"text":' + LowerCase(BoolToStr(plaText in FAccepts, True))
    + ',"barcodes":' + LowerCase(BoolToStr(plaBarcodes in FAccepts, True))
    + ',"barcodeSide":' + IntToStr(BarcodeMaxSide)
    + ',"maxSide":' + IntToStr(FPhotoMaxSide)
    + ',"maxPhoto":' + IntToStr(FMaxPhotoSize) + '}';

  var MarkAt := Pos(PageConfigMark, PhoneLinkPage);
  var Before := Copy(PhoneLinkPage, 1, MarkAt - 1);
  var After := Copy(PhoneLinkPage, MarkAt + Length(PageConfigMark), MaxInt);
  var ConfigBytes := TEncoding.UTF8.GetBytes(Config);

  { the page is bytes already, a byte a character }
  SetLength(Result, Length(Before) + Length(ConfigBytes) + Length(After));
  for var I := 1 to Length(Before) do
    Result[I - 1] := Byte(Ord(Before[I]));
  if Length(ConfigBytes) > 0 then
    Move(ConfigBytes[0], Result[Length(Before)], Length(ConfigBytes));
  for var I := 1 to Length(After) do
    Result[Length(Before) + Length(ConfigBytes) + I - 1] := Byte(Ord(After[I]));
end;

function TPhoneLink.OffersJson: string;
begin
  var Listed := GetOffers;
  Result := '[';
  for var I := 0 to High(Listed) do
  begin
    if I > 0 then
      Result := Result + ',';
    Result := Result + '{"id":' + IntToStr(Listed[I].Id) + ',"name":' + JsonText(Listed[I].Name);
    if Listed[I].IsFile then
      Result := Result + ',"kind":"file","size":' + IntToStr(Listed[I].Size) + '}'
    else
      Result := Result + ',"kind":"text","text":' + JsonText(Listed[I].Text) + '}';
  end;
  Result := Result + ']';
end;

procedure TPhoneLink.SendOffer(const AResponse: IHttpResponse; const AId: string);
begin
  var Id := StrToIntDef(AId, 0);
  for var Offer in GetOffers do
    if (Offer.Id = Id) and Offer.IsFile then
    begin
      AResponse.ContentType := 'application/octet-stream';
      AResponse.Attachment(Offer.Name);
      AResponse.SendFile(Offer.FileName);
      Exit;
    end;

  AResponse.SendStatus(404, 'not-found');
end;

procedure TPhoneLink.ReceivePhoto(const ARequest: IHttpRequest; const AResponse: IHttpResponse;
  const AContent: TBytes);
var
  Photo: TPhonePhoto;
begin
  { a body that came around the point before the body (an empty one does) }
  if Length(AContent) > FMaxPhotoSize then
  begin
    SendAnswer(AResponse, TPhoneAnswer.Make(413, 'too-large'));
    Exit;
  end;

  if not PhonePhotoFormatOf(AContent, Photo.Format) or not (Photo.Format in FPhotoFormats) then
  begin
    { a picture is not said to be none }
    var Reason := if ImageFileKindOf(AContent) = ikUnknown then 'not-a-photo' else 'photo-format';
    SendAnswer(AResponse, TPhoneAnswer.Make(415, Reason));
    Exit;
  end;

  if not TakeOne(FPhotosTaken, FMaxPhotos) then
  begin
    SendAnswer(AResponse, TPhoneAnswer.Make(429, 'limit'));
    Exit;
  end;

  Photo.Content := AContent;
  Photo.Extension := PhotoExtension(Photo.Format);
  Photo.SentName := PhoneSentName(ARequest.Query['name']);
  Photo.PeerAddress := ARequest.Connection.PeerAddr;
  Photo.FileName := '';
  if FSaveFolder <> '' then
    try
      { the name is made here: nothing the phone said is in it }
      Photo.FileName := SaveName(Photo.Extension);
      var Saved := TFileStream.Create(Photo.FileName, fmCreate or fmShareExclusive);
      try
        Saved.WriteBuffer(AContent[0], Length(AContent));
      finally
        Saved.Free;
      end;
    except
      on Exception do
      begin
        GiveBack(FPhotosTaken);
        SendAnswer(AResponse, TPhoneAnswer.Make(500, 'busy'));
        Exit;
      end;
    end;

  var Kept := Photo;
  Submit(TPhoneJob.Create(AResponse,
    function: TPhoneAnswer
    begin
      var Accept := Assigned(FOnPhotoReceived) or (Kept.FileName <> '');
      var Reply := '';
      if Assigned(FOnPhotoReceived) then
        FOnPhotoReceived(Self, Kept, Accept, Reply);

      if Accept then
      begin
        AtomicIncrement(FPhotosReceived);
        Result := TPhoneAnswer.Make(200, 'received', Reply);
        Changed;
      end
      else
      begin
        if Kept.FileName <> '' then
          System.SysUtils.DeleteFile(Kept.FileName);
        GiveBack(FPhotosTaken);
        Result := TPhoneAnswer.Make(422, 'refused', Reply);
      end;
    end,
    procedure
    begin
      if Kept.FileName <> '' then
        System.SysUtils.DeleteFile(Kept.FileName);
      GiveBack(FPhotosTaken);
    end));
end;

procedure TPhoneLink.ReceiveText(const ARequest: IHttpRequest; const AResponse: IHttpResponse;
  const AContent: TBytes);
begin
  if Length(AContent) > FMaxTextSize then
  begin
    SendAnswer(AResponse, TPhoneAnswer.Make(413, 'too-large'));
    Exit;
  end;

  var Text := '';
  var IsText := Length(AContent) > 0;
  for var I := 0 to High(AContent) do
    if AContent[I] = 0 then
      IsText := False;
  if IsText then
    try
      Text := TEncoding.UTF8.GetString(AContent);
      IsText := Text <> '';
    except
      on Exception do
        IsText := False;
    end;

  if not IsText then
  begin
    SendAnswer(AResponse, TPhoneAnswer.Make(415, 'not-text'));
    Exit;
  end;

  if not TakeOne(FTextsTaken, FMaxTexts) then
  begin
    SendAnswer(AResponse, TPhoneAnswer.Make(429, 'limit'));
    Exit;
  end;

  var Peer := ARequest.Connection.PeerAddr;
  Submit(TPhoneJob.Create(AResponse,
    function: TPhoneAnswer
    begin
      var Accept := Assigned(FOnTextReceived);
      var Reply := '';
      if Accept then
        FOnTextReceived(Self, Text, Peer, Accept, Reply);

      if Accept then
      begin
        AtomicIncrement(FTextsReceived);
        Result := TPhoneAnswer.Make(200, 'received', Reply);
        Changed;
      end
      else
      begin
        GiveBack(FTextsTaken);
        Result := TPhoneAnswer.Make(422, 'refused', Reply);
      end;
    end,
    procedure
    begin
      GiveBack(FTextsTaken);
    end));
end;

function TPhoneLink.AnsweredBefore(const AId: string; const AResponse: IHttpResponse): Boolean;
begin
  Result := False;
  if AId = '' then
    Exit;
  var Answer := TPhoneAnswer.Make(503, 'reading');
  FLock.Enter;
  try
    for var Item in FAnswered do
    begin
      var Earlier := Item as IAnsweredBarcode;
      if Earlier.Id <> AId then
        Continue;
      Result := True;
      if Earlier.IsDone then
        Answer := Earlier.Answer;
      Break;
    end;
  finally
    FLock.Leave;
  end;
  if Result then
    SendAnswer(AResponse, Answer);
end;

{ the phone's number for what it sends: the same one when it sends it again }
function SentId(const ARequest: IHttpRequest): string;
begin
  Result := ARequest.Query['id'];
  if not IsTokenText(Result) or (Length(Result) > 64) then
    Result := '';
end;

function SentPhoneName(const ARequest: IHttpRequest): string;
begin
  Result := '';
  for var Letter in ARequest.Query['phone'] do
    if Letter >= ' ' then
      Result := Result + Letter;
  Result := Copy(Result.Trim, 1, LongestPhoneName).Trim;
end;

procedure TPhoneLink.ReceiveBarcode(const ARequest: IHttpRequest; const AResponse: IHttpResponse;
  const AContent: TBytes);
begin
  if Length(AContent) > FMaxPhotoSize then
  begin
    SendAnswer(AResponse, TPhoneAnswer.Make(413, 'too-large'));
    Exit;
  end;
  var Id := SentId(ARequest);
  if AnsweredBefore(Id, AResponse) then
    Exit;
  var Format: TPhonePhotoFormat;
  if not PhonePhotoFormatOf(AContent, Format) then
  begin
    SendAnswer(AResponse, TPhoneAnswer.Make(415, 'not-a-photo'));
    Exit;
  end;

  if AtomicIncrement(FReading) > MostReading then
  begin
    AtomicDecrement(FReading);
    SendAnswer(AResponse, TPhoneAnswer.Make(503, 'reading'));
    Exit;
  end;
  var Different: TArray<TBarcodeFound> := nil;
  try
    var Reader := TBarcodeReader.Create(nil);
    try
      try
        Reader.Kinds := FBarcodeKinds;
        for var Found in Reader.ReadImage(AContent) do
        begin
          { the same label twice on one shelf is one }
          var IsNew := Found.Text <> '';
          for var Earlier in Different do
            IsNew := IsNew and ((Earlier.Text <> Found.Text) or (Earlier.Kind <> Found.Kind));
          if IsNew then
            Different := Different + [Found];
        end;
      except
        { a picture there is no decoder for, or none at all }
        on EBarcodeReaderError do
        begin
          SendAnswer(AResponse, TPhoneAnswer.Make(415, 'photo-format'));
          Exit;
        end;
      end;
    finally
      Reader.Free;
    end;
  finally
    AtomicDecrement(FReading);
  end;

  if Different = nil then
  begin
    SendAnswer(AResponse, TPhoneAnswer.Make(422, 'not-read'));
    Exit;
  end;
  { which of them was meant is not guessed: the phone asks }
  if Length(Different) > 1 then
  begin
    var Several := TPhoneAnswer.Make(409, 'several');
    for var I := 0 to High(Different) do
      Several.More := Several.More + (if I = 0 then ',"items":[{' else ',{') +
        Copy(BarcodeJson(Different[I].Text, Different[I].Kind), 2, MaxInt) + '}';
    Several.More := Several.More + ']';
    SendAnswer(AResponse, Several);
    Exit;
  end;

  var Barcode := Default(TPhoneBarcode);
  Barcode.Text := Different[0].Text;
  Barcode.Kind := Different[0].Kind;
  Barcode.PhoneName := SentPhoneName(ARequest);
  Barcode.PeerAddress := ARequest.Connection.PeerAddr;
  SubmitBarcode(AResponse, Id, Barcode);
end;

{ typed, or chosen from several: then with its kind }
procedure TPhoneLink.ReceiveTyped(const ARequest: IHttpRequest; const AResponse: IHttpResponse;
  const AContent: TBytes);
begin
  var Id := SentId(ARequest);
  if AnsweredBefore(Id, AResponse) then
    Exit;
  var Barcode := Default(TPhoneBarcode);
  if Length(AContent) <= LongestTyped then
    try
      Barcode.Text := TEncoding.UTF8.GetString(AContent);
    except
      on Exception do
        Barcode.Text := '';
    end;

  var KindName := ARequest.Query['kind'];
  if KindName <> '' then
    for var Kind := Succ(bkUnknown) to High(TBarcodeKind) do
      if BarcodeKindName(Kind) = KindName then
        Barcode.Kind := Kind;
  Barcode.IsTyped := Barcode.Kind = bkUnknown;
  if Barcode.IsTyped then
  begin
    Barcode.Text := Barcode.Text.Trim;
    for var Letter in Barcode.Text do
      if Letter < ' ' then
      begin
        Barcode.Text := '';
        Break;
      end;
  end;
  if Barcode.Text = '' then
  begin
    SendAnswer(AResponse, TPhoneAnswer.Make(415, 'not-text'));
    Exit;
  end;

  Barcode.PhoneName := SentPhoneName(ARequest);
  Barcode.PeerAddress := ARequest.Connection.PeerAddr;
  SubmitBarcode(AResponse, Id, Barcode);
end;

procedure TPhoneLink.SubmitBarcode(const AResponse: IHttpResponse; const AId: string; const ABarcode: TPhoneBarcode);
begin
  var Barcode := ABarcode;
  var Mine: IAnsweredBarcode := TAnsweredBarcode.Create(AId);
  if AId <> '' then
  begin
    { the same one may have come on another connection meanwhile }
    var IsNew := True;
    FLock.Enter;
    try
      for var Item in FAnswered do
        IsNew := IsNew and ((Item as IAnsweredBarcode).Id <> AId);
      if IsNew then
      begin
        if Length(FAnswered) >= MostAnswered then
          Delete(FAnswered, 0, 1);
        FAnswered := FAnswered + [Mine];
      end;
    finally
      FLock.Leave;
    end;
    if not IsNew then
    begin
      AnsweredBefore(AId, AResponse);
      Exit;
    end;
  end;

  Submit(TPhoneJob.Create(AResponse,
    function: TPhoneAnswer
    begin
      var Reply := '';
      var Taken := pbaNobody;
      if Assigned(FBarcodeTaker) then
        Taken := FBarcodeTaker(Self, Barcode, Reply)
      else if Assigned(FOnBarcode) then
      begin
        var Accept := True;
        FOnBarcode(Self, Barcode, Accept, Reply);
        Taken := if Accept then pbaTaken else pbaRefused;
      end;

      case Taken of
        pbaTaken:
          begin
            AtomicIncrement(FBarcodesReceived);
            Result := TPhoneAnswer.Make(200, 'received', Reply);
            Changed;
          end;
        pbaRefused: Result := TPhoneAnswer.Make(422, 'refused', Reply);
      else
        Result := TPhoneAnswer.Make(409, 'nobody', Reply);
      end;
      Result.More := BarcodeJson(Barcode.Text, Barcode.Kind);

      FLock.Enter;
      try
        Mine.Done(Result);
      finally
        FLock.Leave;
      end;
    end,
    { nobody has had it: it may be sent again }
    procedure
    begin
      FLock.Enter;
      try
        for var I := High(FAnswered) downto 0 do
          if (FAnswered[I] as IAnsweredBarcode).Id = Mine.Id then
            Delete(FAnswered, I, 1);
      finally
        FLock.Leave;
      end;
    end));
end;

{ The server's thread does not wait for the main thread: the job is left for it, and answers when it is run - or is
  given up by the watch when the main thread does not come. }
procedure TPhoneLink.Submit(const AJob: IInterface);
begin
  if not FEventsOnMainThread then
  begin
    FEventLock.Enter;
    try
      FEventThread := TThread.CurrentThread.ThreadID;
      try
        RunJob(AJob);
      finally
        FEventThread := 0;
      end;
    finally
      FEventLock.Leave;
    end;
    Exit;
  end;

  var IsLeft := False;
  FLock.Enter;
  try
    if (AtomicCmpExchange(FStopping, 0, 0) = 0) and (Length(FPending) < MostPending) then
    begin
      FPending := FPending + [AJob];
      IsLeft := True;
    end;
  finally
    FLock.Leave;
  end;

  if IsLeft then
    TThread.Queue(nil, ProcessMain)
  else
    (AJob as IPhoneJob).GiveUp;
end;

procedure TPhoneLink.RunJob(const AJob: IInterface);
var
  Answer: TPhoneAnswer;
begin
  var Job := AJob as IPhoneJob;
  Inc(FEventDepth);
  try
    if not Job.Run(Answer) then
      Exit;
  finally
    Dec(FEventDepth);
  end;

  { Stop was called in the event: the answer goes first }
  if FStopDeferred and (FEventDepth = 0) then
  begin
    FStopDeferred := False;
    SendAnswer(Job.Response, Answer,
      procedure
      begin
        PostToMain(
          procedure
          begin
            Stop;
          end);
      end);
  end
  else
    SendAnswer(Job.Response, Answer);
end;

{$ENDREGION}

{$REGION 'TPhoneLink'}

constructor TPhoneLink.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FLock := TCriticalSection.Create;
  FEventLock := TCriticalSection.Create;
  FStateLock := TCriticalSection.Create;
  FAccepts := [plaPhotos, plaText];
  FPhotoFormats := [ppfJpeg, ppfPng, ppfWebp, ppfHeic, ppfAvif];
  FBarcodeKinds := UsualBarcodeKinds;
  FMaxPhotoSize := 20 * 1024 * 1024;
  FMaxPhotos := 100;
  FMaxTextSize := 256 * 1024;
  FMaxTexts := 100;
  FSessionMinutes := 30;
  FLocalNetworkOnly := True;
  FEventsOnMainThread := True;
end;

destructor TPhoneLink.Destroy;
begin
  FStopDeferred := False;
  FEventDepth := 0;
  Stop;
  TThread.RemoveQueuedEvents(ProcessMain);
  FObservers := nil;
  FStateLock.Free;
  FEventLock.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TPhoneLink.CheckStopped;
begin
  if GetActive and not (csLoading in ComponentState) then
    raise EPhoneLinkError.Create(SRes(@SPhoneLinkListening, [ClassName]));
end;

function TPhoneLink.GetActive: Boolean;
begin
  Result := FState = plsListening;
end;

function TPhoneLink.GetSecondsLeft: Integer;
begin
  if FState <> plsListening then
    Exit(0);
  if FExpiresAt = 0 then
    Exit(-1);

  var Now := GetTickCount64;
  if Now >= FExpiresAt then
    Result := 0
  else
    Result := Integer((FExpiresAt - Now + 999) div 1000);
end;

procedure TPhoneLink.SetHost(const AValue: string);
begin
  if AValue = FHost then
    Exit;
  CheckStopped;
  FHost := AValue.Trim;
end;

procedure TPhoneLink.SetPort(AValue: Integer);
begin
  if AValue = FPort then
    Exit;
  CheckStopped;
  if (AValue < 0) or (AValue > 65535) then
    AValue := 0;
  FPort := AValue;
end;

procedure TPhoneLink.SetTitle(const AValue: string);
begin
  if AValue = FTitle then
    Exit;
  CheckStopped;
  FTitle := AValue;
end;

procedure TPhoneLink.SetAccepts(AValue: TPhoneLinkAccepts);
begin
  if AValue = FAccepts then
    Exit;
  CheckStopped;
  FAccepts := AValue;
end;

procedure TPhoneLink.SetPhotoFormats(AValue: TPhonePhotoFormats);
begin
  if AValue = FPhotoFormats then
    Exit;
  CheckStopped;
  FPhotoFormats := AValue;
end;

procedure TPhoneLink.SetMaxPhotoSize(AValue: Integer);
begin
  if AValue = FMaxPhotoSize then
    Exit;
  CheckStopped;
  if AValue < 1 then
    AValue := 1;
  FMaxPhotoSize := AValue;
end;

procedure TPhoneLink.SetMaxPhotos(AValue: Integer);
begin
  if AValue = FMaxPhotos then
    Exit;
  CheckStopped;
  if AValue < 0 then
    AValue := 0;
  FMaxPhotos := AValue;
end;

procedure TPhoneLink.SetMaxTextSize(AValue: Integer);
begin
  if AValue = FMaxTextSize then
    Exit;
  CheckStopped;
  if AValue < 1 then
    AValue := 1;
  FMaxTextSize := AValue;
end;

procedure TPhoneLink.SetMaxTexts(AValue: Integer);
begin
  if AValue = FMaxTexts then
    Exit;
  CheckStopped;
  if AValue < 0 then
    AValue := 0;
  FMaxTexts := AValue;
end;

procedure TPhoneLink.SetPhotoMaxSide(AValue: Integer);
begin
  if AValue = FPhotoMaxSide then
    Exit;
  CheckStopped;
  if AValue < 0 then
    AValue := 0;
  FPhotoMaxSide := AValue;
end;

procedure TPhoneLink.SetBarcodeKinds(AValue: TBarcodeKinds);
begin
  AValue := AValue - [bkUnknown];
  if AValue = FBarcodeKinds then
    Exit;
  CheckStopped;
  FBarcodeKinds := AValue;
end;

procedure TPhoneLink.SetSessionMinutes(AValue: Integer);
begin
  if AValue = FSessionMinutes then
    Exit;
  CheckStopped;
  if AValue < 0 then
    AValue := 0;
  FSessionMinutes := AValue;
end;

procedure TPhoneLink.SetSaveFolder(const AValue: string);
begin
  if AValue = FSaveFolder then
    Exit;
  CheckStopped;
  FSaveFolder := AValue;
end;

procedure TPhoneLink.SetLocalNetworkOnly(AValue: Boolean);
begin
  if AValue = FLocalNetworkOnly then
    Exit;
  CheckStopped;
  FLocalNetworkOnly := AValue;
end;

procedure TPhoneLink.SetEventsOnMainThread(AValue: Boolean);
begin
  if AValue = FEventsOnMainThread then
    Exit;
  CheckStopped;
  FEventsOnMainThread := AValue;
end;

procedure TPhoneLink.SetToken(const AValue: string);
begin
  if AValue = FToken then
    Exit;
  CheckStopped;
  if (AValue <> '') and not IsTokenText(AValue) then
    raise EPhoneLinkError.Create(SRes(@SPhoneLinkBadToken));
  FToken := AValue;
end;

function TPhoneLink.Listen(const AAddress: string; APort: Integer): Boolean;
begin
  var Server := TPhoneHttpServer.Create(2, False);
  var ServerRef: IInterface := Server;
  Server.FLink := Self;
  Server.MaxPostDataSize := FMaxPhotoSize;
  if FMaxTextSize > FMaxPhotoSize then
    Server.MaxPostDataSize := FMaxTextSize;
  Server.RequestReadTimeoutMs := ReceiveTimeout;

  if FLocalNetworkOnly then
    Server.LocalPeersOnly;

  { what the routes compare is there before the first request can come }
  FAddress := AAddress;
  FActivePort := APort;
  FHostHeader := AAddress + ':' + IntToStr(APort);

  Server.Listen(AAddress, Word(APort));
  Server.Start;
  Result := Server.Active;
  if not Result then
  begin
    Server.Close;
    Exit;
  end;

  FServer := Server;
  FServerRef := ServerRef;
end;

procedure TPhoneLink.Start;
var
  Parsed: TIpAddress;
begin
  if GetActive then
    Exit;

  var Address := FHost;
  if Address = '' then
  begin
    var Found := PhoneLinkAddresses;
    if Length(Found) = 0 then
      raise EPhoneLinkError.Create(SRes(@SPhoneLinkNoNetwork));
    Address := Found[0];
  end;
  if not TIpAddress.TryParse(Address, Parsed) or Parsed.IsUnspecified then
    raise EPhoneLinkError.Create(SRes(@SPhoneLinkAllAddresses, [Address]));

  { now, not when somebody stands in front of the shelf }
  if (plaBarcodes in FAccepts) and not TBarcodeReader.IsAvailable then
    raise EPhoneLinkError.Create(SRes(@SPhoneLinkNoReader, [TBarcodeReader.UnavailableReason]));

  if FSaveFolder <> '' then
    ForceDirectories(FSaveFolder);

  if not FKeepToken or (FToken = '') then
    FToken := NewToken;

  FLock.Enter;
  try
    FPhotosTaken := 0;
    FTextsTaken := 0;
    FPending := nil;
    FAnswered := nil;
  finally
    FLock.Leave;
  end;
  FBarcodesReceived := 0;
  FPhotosReceived := 0;
  FTextsReceived := 0;
  FPhoneConnected := False;
  FPeerAddress := '';
  FStopDeferred := False;
  AtomicExchange(FStopping, 0);
  AtomicExchange(FExpired, 0);

  var Ports: TArray<Integer> := nil;
  if FPort <> 0 then
    Ports := [FPort]
  else
  begin
    if (FPreferredPort > 0) and (FPreferredPort <= 65535) then
      Ports := [FPreferredPort];
    for var I := PhoneLinkFirstPort to PhoneLinkLastPort do
      if I <> FPreferredPort then
        Ports := Ports + [I];
  end;

  var IsOpen := False;
  FStateLock.Enter;
  try
    for var I := 0 to High(Ports) do
      if Listen(Address, Ports[I]) then
      begin
        IsOpen := True;
        Break;
      end;

    if IsOpen then
    begin
      FPreferredPort := FActivePort;
      FUrl := 'http://' + FHostHeader + '/' + FToken;
      FExpiresAt := 0;
      if FSessionMinutes > 0 then
        FExpiresAt := GetTickCount64 + UInt64(FSessionMinutes) * 60000;
      FState := plsListening;
    end
    else
    begin
      FAddress := '';
      FActivePort := 0;
      FHostHeader := '';
    end;
  finally
    FStateLock.Leave;
  end;

  if not IsOpen then
    raise EPhoneLinkError.Create(SRes(@SPhoneLinkCannotListen, [Address]));

  FStateLock.Enter;
  FWatch := TPhoneWatch.Create(Self);
  FStateLock.Leave;
  Changed;
end;

procedure TPhoneLink.Stop;
begin
  if FState = plsStopped then
    Exit;

  { the event that called this answers first }
  if FEventDepth > 0 then
  begin
    if FEventsOnMainThread and (TThread.CurrentThread.ThreadID = MainThreadID) then
    begin
      FStopDeferred := True;
      Exit;
    end;
    if FEventThread = TThread.CurrentThread.ThreadID then
      raise EPhoneLinkError.Create(SRes(@SPhoneLinkStopInEvent));
  end;

  AtomicExchange(FStopping, 1);
  StopWatch;

  FStateLock.Enter;
  try
    CloseServer(False);
    FState := plsStopped;
  finally
    FStateLock.Leave;
  end;
  Changed;
end;

{ the watch is taken in the lock (it may be ending itself there), and waited for outside it }
procedure TPhoneLink.StopWatch;
begin
  FStateLock.Enter;
  var Watch := FWatch;
  FWatch := nil;
  FStateLock.Leave;

  if Watch <> nil then
  begin
    TPhoneWatch(Watch).Wake;
    Watch.WaitFor;
    Watch.Free;
  end;
end;

{ in FStateLock }
procedure TPhoneLink.CloseServer(AFromWatch: Boolean);
begin
  AtomicExchange(FStopping, 1);

  { those that wait are answered first, then no more come }
  FLock.Enter;
  var Waiting := FPending;
  FPending := nil;
  FLock.Leave;
  for var I := 0 to High(Waiting) do
    (Waiting[I] as IPhoneJob).GiveUp;

  if AFromWatch and (FWatch <> nil) then
  begin
    { this is its thread: it ends by itself }
    FWatch.FreeOnTerminate := True;
    FWatch.Terminate;
    FWatch := nil;
  end;

  if FServer <> nil then
  begin
    TPhoneHttpServer(FServer).Close;
    FServer := nil;
    FServerRef := nil;
  end;

  FUrl := '';
  FAddress := '';
  FActivePort := 0;
  FExpiresAt := 0;
end;

procedure TPhoneLink.ShortenSession(AMilliseconds: Cardinal);
begin
  if FState = plsListening then
    FExpiresAt := GetTickCount64 + AMilliseconds;
end;

procedure TPhoneLink.Expire(AFromWatch: Boolean);
begin
  FStateLock.Enter;
  try
    if FState <> plsListening then
      Exit;
    CloseServer(AFromWatch);
    FState := plsExpired;
  finally
    FStateLock.Leave;
  end;
  Changed;
end;

procedure TPhoneLink.ExpireOnMain;
begin
  if AtomicCmpExchange(FExpired, 0, 0) = 0 then
    Exit;

  StopWatch;
  Expire(False);
end;

{ on the watch's thread, a few times a second }
procedure TPhoneLink.Tick;
begin
  var Now := GetTickCount64;
  var Overdue: TArray<IInterface> := nil;
  FLock.Enter;
  try
    var Kept: TArray<IInterface> := nil;
    for var I := 0 to High(FPending) do
      if (FPending[I] as IPhoneJob).Overdue(Now) then
        Overdue := Overdue + [FPending[I]]
      else
        Kept := Kept + [FPending[I]];
    if Length(Overdue) > 0 then
      FPending := Kept;
  finally
    FLock.Leave;
  end;
  for var I := 0 to High(Overdue) do
    (Overdue[I] as IPhoneJob).GiveUp;

  if (FExpiresAt <> 0) and (Now >= FExpiresAt) and (AtomicCmpExchange(FExpired, 1, 0) = 0) then
  begin
    { from now on every request is told that it is over; the address is closed where the events are }
    if FEventsOnMainThread then
      PostToMain(
        procedure
        begin
          ExpireOnMain;
        end)
    else
      Expire(True);
  end;
end;

procedure TPhoneLink.PostToMain(const AWork: TProc);
begin
  FLock.Enter;
  try
    FMainWork := FMainWork + [AWork];
  finally
    FLock.Leave;
  end;
  TThread.Queue(nil, ProcessMain);
end;

{ on the main thread: what the other threads left for it }
procedure TPhoneLink.ProcessMain;
begin
  while True do
  begin
    var Work: TProc := nil;
    var Job: IInterface := nil;
    FLock.Enter;
    try
      if Length(FMainWork) > 0 then
      begin
        Work := FMainWork[0];
        Delete(FMainWork, 0, 1);
      end
      else if Length(FPending) > 0 then
      begin
        Job := FPending[0];
        Delete(FPending, 0, 1);
      end;
    finally
      FLock.Leave;
    end;

    if Assigned(Work) then
      Work()
    else if Job <> nil then
      RunJob(Job)
    else
      Break;
  end;
end;

procedure TPhoneLink.Changed;
begin
  if FEventsOnMainThread and (TThread.CurrentThread.ThreadID <> MainThreadID) then
  begin
    if AtomicCmpExchange(FChangePosted, 1, 0) = 0 then
      PostToMain(
        procedure
        begin
          DoChanged;
        end);
    Exit;
  end;

  if TThread.CurrentThread.ThreadID = MainThreadID then
    DoChanged
  else
  begin
    if Assigned(FOnChange) then
      FOnChange(Self);
    if AtomicCmpExchange(FChangePosted, 1, 0) = 0 then
      PostToMain(
        procedure
        begin
          NotifyObservers;
        end);
  end;
end;

procedure TPhoneLink.DoChanged;
begin
  if Assigned(FOnChange) and not (csDestroying in ComponentState) then
    FOnChange(Self);
  NotifyObservers;
end;

procedure TPhoneLink.NotifyObservers;
begin
  AtomicExchange(FChangePosted, 0);
  var Observers := Copy(FObservers);
  for var I := 0 to High(Observers) do
    Observers[I](Self);
end;

procedure TPhoneLink.NoteConnected(const APeerAddress: string);
begin
  var Peer := APeerAddress;
  if FEventsOnMainThread then
    PostToMain(
      procedure
      begin
        DoConnected(Peer);
      end)
  else
  begin
    FEventLock.Enter;
    try
      DoConnected(Peer);
    finally
      FEventLock.Leave;
    end;
  end;
end;

procedure TPhoneLink.DoConnected(const APeerAddress: string);
begin
  if FState <> plsListening then
    Exit;

  FPhoneConnected := True;
  FPeerAddress := APeerAddress;
  if Assigned(FOnConnected) then
    FOnConnected(Self, APeerAddress);
  Changed;
end;

function TPhoneLink.TakeOne(var ATaken: Integer; ALimit: Integer): Boolean;
begin
  FLock.Enter;
  try
    Result := ATaken < ALimit;
    if Result then
      Inc(ATaken);
  finally
    FLock.Leave;
  end;
end;

procedure TPhoneLink.GiveBack(var ATaken: Integer);
begin
  FLock.Enter;
  try
    if ATaken > 0 then
      Dec(ATaken);
  finally
    FLock.Leave;
  end;
end;

function TPhoneLink.SaveName(const AExtension: string): string;
begin
  repeat
    Result := IncludeTrailingPathDelimiter(FSaveFolder) + 'phone-' + FormatDateTime('yyyymmdd-hhnnss', Now) + '-'
      + LowerCase(TCrypt.HexEncode(TCrypt.RandomBytes(4))) + AExtension;
  until not FileExists(Result);
end;

function TPhoneLink.NewOffer(const AOffer: TPhoneOffer): Integer;
begin
  FLock.Enter;
  try
    Inc(FLastOfferId);
    Result := FLastOfferId;
    var Offer := AOffer;
    Offer.Id := Result;
    FOffers := FOffers + [Offer];
  finally
    FLock.Leave;
  end;
end;

function TPhoneLink.OfferFile(const AFileName, AName: string): Integer;
var
  Offer: TPhoneOffer;
begin
  if not FileExists(AFileName) then
    raise EPhoneLinkError.Create(SRes(@SPhoneLinkNoFile, [AFileName]));

  Offer := Default(TPhoneOffer);
  Offer.IsFile := True;
  Offer.FileName := ExpandFileName(AFileName);
  Offer.Name := PhoneSentName(AName);
  if Offer.Name = '' then
    Offer.Name := ExtractFileName(AFileName);
  var Opened := TFileStream.Create(Offer.FileName, fmOpenRead or fmShareDenyNone);
  try
    Offer.Size := Opened.Size;
  finally
    Opened.Free;
  end;
  Result := NewOffer(Offer);
end;

function TPhoneLink.OfferText(const AText, AName: string): Integer;
var
  Offer: TPhoneOffer;
begin
  Offer := Default(TPhoneOffer);
  Offer.Name := AName;
  Offer.Text := AText;
  Result := NewOffer(Offer);
end;

procedure TPhoneLink.RemoveOffer(AId: Integer);
begin
  FLock.Enter;
  try
    for var I := High(FOffers) downto 0 do
      if FOffers[I].Id = AId then
        Delete(FOffers, I, 1);
  finally
    FLock.Leave;
  end;
end;

procedure TPhoneLink.ClearOffers;
begin
  FLock.Enter;
  try
    FOffers := nil;
  finally
    FLock.Leave;
  end;
end;

function TPhoneLink.GetOffers: TArray<TPhoneOffer>;
begin
  FLock.Enter;
  try
    Result := Copy(FOffers);
  finally
    FLock.Leave;
  end;
end;

procedure TPhoneLink.AddObserver(const AEvent: TNotifyEvent);
begin
  RemoveObserver(AEvent);
  FObservers := FObservers + [AEvent];
end;

procedure TPhoneLink.RemoveObserver(const AEvent: TNotifyEvent);
begin
  for var I := High(FObservers) downto 0 do
    if (TMethod(FObservers[I]).Code = TMethod(AEvent).Code) and (TMethod(FObservers[I]).Data = TMethod(AEvent).Data) then
      Delete(FObservers, I, 1);
end;

{$ENDREGION}

initialization
  PhoneLinkResStrings[0].Res := @SPhoneLinkNoNetwork; PhoneLinkResStrings[0].Name := 'SPhoneLinkNoNetwork';
  PhoneLinkResStrings[1].Res := @SPhoneLinkCannotListen; PhoneLinkResStrings[1].Name := 'SPhoneLinkCannotListen';
  PhoneLinkResStrings[2].Res := @SPhoneLinkAllAddresses; PhoneLinkResStrings[2].Name := 'SPhoneLinkAllAddresses';
  PhoneLinkResStrings[3].Res := @SPhoneLinkListening; PhoneLinkResStrings[3].Name := 'SPhoneLinkListening';
  PhoneLinkResStrings[4].Res := @SPhoneLinkBadToken; PhoneLinkResStrings[4].Name := 'SPhoneLinkBadToken';
  PhoneLinkResStrings[5].Res := @SPhoneLinkStopInEvent; PhoneLinkResStrings[5].Name := 'SPhoneLinkStopInEvent';
  PhoneLinkResStrings[6].Res := @SPhoneLinkNoFile; PhoneLinkResStrings[6].Name := 'SPhoneLinkNoFile';
  PhoneLinkResStrings[7].Res := @SPhoneLinkNoReader; PhoneLinkResStrings[7].Name := 'SPhoneLinkNoReader';
  RegisterLangStrings('Net.PhoneLink', PhoneLinkResStrings);

finalization
  UnregisterLangStrings(PhoneLinkResStrings);

end.
