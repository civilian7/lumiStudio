{ Indy's TIdHTTP with the names Delphi's code uses, on lumi's own HTTP client (Net.HttpClient): no Indy, no OpenSSL.
  lumi migrate puts this unit into a project that uses it; from then on it is the project's own. New code: THttpRequest
  of Net.HttpRequest.

  Different from Indy's:
  - The certificate of a server is checked. Indy did not unless told to. For a server with a certificate of its own:
    TIdHTTP.VerifyCertificate := False, before the first request.
  - The version of TLS is the client's choice; SSLOptions are taken and not used, but for VerifyMode.
  - ConnectTimeout has no effect of its own: ReadTimeout is the time without an answer (without one: two minutes).
  - OnWork comes at the beginning and at the end of a body, not in between. }
unit DelphiIndy;

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections, Net.HttpClient, Net.HttpRequest;

type
  EIdException = class(Exception);
  EIdSocketError = class(EIdException);
  EIdConnectTimeout = class(EIdException);
  EIdReadTimeout = class(EIdException);
  EIdConnClosedGracefully = class(EIdException);
  EIdOpenSSLError = class(EIdException);
  EIdOSSLConnectError = class(EIdOpenSSLError);
  EIdHTTPProtocolException = class(EIdException)
  private
    FErrorCode: Integer;
    FErrorMessage: string;
  public
    constructor CreateError(ACode: Integer; const AText, ABody: string);
    property ErrorCode: Integer read FErrorCode;
    { the body of the answer }
    property ErrorMessage: string read FErrorMessage;
  end;

  TIdSSLVersion = (sslvSSLv2, sslvSSLv23, sslvSSLv3, sslvTLSv1, sslvTLSv1_1, sslvTLSv1_2, sslvTLSv1_3);
  TIdSSLVersions = set of TIdSSLVersion;
  TIdSSLMode = (sslmUnassigned, sslmClient, sslmServer, sslmBoth);
  TIdSSLVerifyMode = (sslvrfPeer, sslvrfFailIfNoPeerCert, sslvrfClientOnce);
  TIdSSLVerifyModeSet = set of TIdSSLVerifyMode;
  TIdHTTPOption = (hoInProcessAuth, hoKeepOrigProtocol, hoForceEncodeParams, hoNonSSLProxyUseConnectVerb, hoNoParseMetaHTTPEquiv,
    hoWaitForUnexpectedData, hoTreat302Like303, hoNoProtocolErrorException, hoNoReadMultipartMIME, hoNoParseXmlCharset,
    hoWantProtocolErrorContent, hoNoReadChunked);
  TIdHTTPOptions = set of TIdHTTPOption;
  TIdHTTPProtocolVersion = (pv1_0, pv1_1);
  TWorkMode = (wmRead, wmWrite);
  TWorkBeginEvent = procedure(ASender: TObject; AWorkMode: TWorkMode; AWorkCountMax: Int64) of object;
  TWorkEvent = procedure(ASender: TObject; AWorkMode: TWorkMode; AWorkCount: Int64) of object;
  TWorkEndEvent = procedure(ASender: TObject; AWorkMode: TWorkMode) of object;

  TIdSSLOptions = class(TPersistent)
  private
    FMethod: TIdSSLVersion;
    FMode: TIdSSLMode;
    FSSLVersions: TIdSSLVersions;
    FVerifyMode: TIdSSLVerifyModeSet;
    FVerifyDepth: Integer;
    FCertFile, FKeyFile, FRootCertFile: string;
  published
    property Method: TIdSSLVersion read FMethod write FMethod;
    property Mode: TIdSSLMode read FMode write FMode;
    property SSLVersions: TIdSSLVersions read FSSLVersions write FSSLVersions;
    property VerifyMode: TIdSSLVerifyModeSet read FVerifyMode write FVerifyMode;
    property VerifyDepth: Integer read FVerifyDepth write FVerifyDepth;
    property CertFile: string read FCertFile write FCertFile;
    property KeyFile: string read FKeyFile write FKeyFile;
    property RootCertFile: string read FRootCertFile write FRootCertFile;
  end;

  TIdIOHandler = class(TComponent)
  end;

  TIdSSLIOHandlerSocketOpenSSL = class(TIdIOHandler)
  private
    FSSLOptions: TIdSSLOptions;
  public
    constructor Create(AOwner: TComponent = nil); reintroduce;
    destructor Destroy; override;
  published
    property SSLOptions: TIdSSLOptions read FSSLOptions;
  end;

  { lines of 'Name: value' }
  TIdHeaderList = class(TStringList)
  private
    function GetNamed(const AName: string): string;
    procedure SetNamed(const AName, AValue: string);
    function FindNamed(const AName: string): Integer;
  public
    FoldLines: Boolean;
    procedure AddValue(const AName, AValue: string);
    property Values[const AName: string]: string read GetNamed write SetNamed;
  end;

  TIdHTTPRequest = class(TPersistent)
  private
    FAccept, FAcceptCharSet, FAcceptEncoding, FAcceptLanguage, FCacheControl, FCharSet, FConnection, FContentEncoding, FContentType, FFrom, FHost,
      FMethod, FPassword, FPragma, FRange, FReferer, FURL, FUserAgent, FUserName: string;
    FBasicAuthentication: Boolean;
    FContentLength: Int64;
    FCustomHeaders: TIdHeaderList;
    FSource: TStream;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    property CustomHeaders: TIdHeaderList read FCustomHeaders;
    property Method: string read FMethod write FMethod;
    property Source: TStream read FSource write FSource;
    property URL: string read FURL write FURL;
  published
    property Accept: string read FAccept write FAccept;
    property AcceptCharSet: string read FAcceptCharSet write FAcceptCharSet;
    property AcceptEncoding: string read FAcceptEncoding write FAcceptEncoding;
    property AcceptLanguage: string read FAcceptLanguage write FAcceptLanguage;
    property BasicAuthentication: Boolean read FBasicAuthentication write FBasicAuthentication default False;
    property CacheControl: string read FCacheControl write FCacheControl;
    property CharSet: string read FCharSet write FCharSet;
    property Connection: string read FConnection write FConnection;
    property ContentEncoding: string read FContentEncoding write FContentEncoding;
    { the body's own length is sent }
    property ContentLength: Int64 read FContentLength write FContentLength default -1;
    property ContentType: string read FContentType write FContentType;
    property From: string read FFrom write FFrom;
    property Host: string read FHost write FHost;
    property Password: string read FPassword write FPassword;
    property Pragma: string read FPragma write FPragma;
    property Range: string read FRange write FRange;
    property Referer: string read FReferer write FReferer;
    property UserAgent: string read FUserAgent write FUserAgent;
    property Username: string read FUserName write FUserName;
  end;

  TIdHTTPResponse = class(TPersistent)
  private
    FCharSet, FContentEncoding, FContentType, FLocation, FResponseText, FServer: string;
    FContentLength: Int64;
    FRawHeaders: TIdHeaderList;
    FResponseCode: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    property CharSet: string read FCharSet;
    property ContentEncoding: string read FContentEncoding;
    property ContentLength: Int64 read FContentLength;
    property ContentType: string read FContentType;
    property Location: string read FLocation;
    property RawHeaders: TIdHeaderList read FRawHeaders;
    property ResponseCode: Integer read FResponseCode;
    { HTTP/1.1 200 OK }
    property ResponseText: string read FResponseText;
    property Server: string read FServer;
  end;

  TIdProxyConnectionInfo = class(TPersistent)
  private
    FProxyServer, FProxyUsername, FProxyPassword: string;
    FProxyPort: Integer;
    FBasicAuthentication: Boolean;
  published
    property BasicAuthentication: Boolean read FBasicAuthentication write FBasicAuthentication default False;
    property ProxyPassword: string read FProxyPassword write FProxyPassword;
    property ProxyPort: Integer read FProxyPort write FProxyPort default 0;
    property ProxyServer: string read FProxyServer write FProxyServer;
    property ProxyUsername: string read FProxyUsername write FProxyUsername;
  end;

  TIdFormDataField = class
  private
    FContentType, FCharset, FContentTransfer, FFieldName, FFileName, FFieldValue: string;
    FStream: TStream;
    FOwnsStream: Boolean;
  public
    destructor Destroy; override;
    property Charset: string read FCharset write FCharset;
    property ContentTransfer: string read FContentTransfer write FContentTransfer;
    property ContentType: string read FContentType write FContentType;
    property FieldName: string read FFieldName write FFieldName;
    property FieldValue: string read FFieldValue write FFieldValue;
    property FileName: string read FFileName write FFileName;
    property FieldStream: TStream read FStream write FStream;
  end;

  { the body of a form with files; what it holds is read when it is sent }
  TIdMultiPartFormDataStream = class(TMemoryStream)
  private
    FBoundary: string;
    FFields: TObjectList<TIdFormDataField>;
    function GetRequestContentType: string;
    procedure Build;
  public
    constructor Create;
    destructor Destroy; override;
    function AddFormField(const AFieldName, AFieldValue: string; const ACharset: string = ''; const AContentType: string = '';
      const AFileName: string = ''): TIdFormDataField; overload;
    function AddFormField(const AFieldName, AContentType, ACharset: string; AFieldValue: TStream; const AFileName: string = ''): TIdFormDataField; overload;
    function AddFile(const AFieldName, AFileName: string; const AContentType: string = ''): TIdFormDataField;
    function AddObject(const AFieldName, AContentType, ACharset: string; AFileData: TObject; const AFileName: string = ''): TIdFormDataField;
    procedure Clear; reintroduce;
    property Boundary: string read FBoundary;
    property RequestContentType: string read GetRequestContentType;
  end;

  TIdHTTP = class(TComponent)
  private
    FAllowCookies: Boolean;
    FClient: IHttpClient;
    FConnectTimeout: Integer;
    FHandleRedirects: Boolean;
    FHTTPOptions: TIdHTTPOptions;
    FIOHandler: TIdIOHandler;
    FOnWork: TWorkEvent;
    FOnWorkBegin: TWorkBeginEvent;
    FOnWorkEnd: TWorkEndEvent;
    FProtocolVersion: TIdHTTPProtocolVersion;
    FProxyParams: TIdProxyConnectionInfo;
    FReadTimeout: Integer;
    FRedirectMaximum: Integer;
    FRequest: TIdHTTPRequest;
    FResponse: TIdHTTPResponse;
    FVerifyCertificate: Boolean;
    function BodyOf(AStrings: TStrings): TBytes;
    function BodyText(const ABody: TBytes): string;
    function GetResponseCode: Integer;
    function GetResponseText: string;
    function Send(const AMethod, AUrl: string; const ABody: TBytes; const AIgnored: array of SmallInt): TBytes;
    procedure Report(AMode: TWorkMode; ACount: Int64);
    procedure SetIOHandler(AValue: TIdIOHandler);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent = nil); reintroduce;
    destructor Destroy; override;
    function Get(const AUrl: string): string; overload;
    function Get(const AUrl: string; const AIgnoreReplies: array of SmallInt): string; overload;
    procedure Get(const AUrl: string; AResponseContent: TStream); overload;
    procedure Get(const AUrl: string; AResponseContent: TStream; const AIgnoreReplies: array of SmallInt); overload;
    function Post(const AUrl: string; ASource: TStrings): string; overload;
    function Post(const AUrl: string; ASource: TStream): string; overload;
    function Post(const AUrl: string; ASource: TIdMultiPartFormDataStream): string; overload;
    function Post(const AUrl, ASourceFile: string): string; overload;
    procedure Post(const AUrl: string; ASource: TStrings; AResponseContent: TStream); overload;
    procedure Post(const AUrl: string; ASource, AResponseContent: TStream); overload;
    procedure Post(const AUrl: string; ASource: TIdMultiPartFormDataStream; AResponseContent: TStream); overload;
    procedure Post(const AUrl, ASourceFile: string; AResponseContent: TStream); overload;
    function Put(const AUrl: string; ASource: TStream): string; overload;
    procedure Put(const AUrl: string; ASource, AResponseContent: TStream); overload;
    function Patch(const AUrl: string; ASource: TStream): string; overload;
    function Delete(const AUrl: string): string; overload;
    procedure Head(const AUrl: string);
    { ends the connections; the next request makes new ones }
    procedure Disconnect;
    function Connected: Boolean;
    property Response: TIdHTTPResponse read FResponse;
    property ResponseCode: Integer read GetResponseCode;
    property ResponseText: string read GetResponseText;
  published
    property AllowCookies: Boolean read FAllowCookies write FAllowCookies default True;
    property ConnectTimeout: Integer read FConnectTimeout write FConnectTimeout default 0;
    property HandleRedirects: Boolean read FHandleRedirects write FHandleRedirects default False;
    property HTTPOptions: TIdHTTPOptions read FHTTPOptions write FHTTPOptions default [hoForceEncodeParams];
    property IOHandler: TIdIOHandler read FIOHandler write SetIOHandler;
    property ProtocolVersion: TIdHTTPProtocolVersion read FProtocolVersion write FProtocolVersion default pv1_1;
    property ProxyParams: TIdProxyConnectionInfo read FProxyParams;
    property ReadTimeout: Integer read FReadTimeout write FReadTimeout default -1;
    property RedirectMaximum: Integer read FRedirectMaximum write FRedirectMaximum default 15;
    property Request: TIdHTTPRequest read FRequest;
    property VerifyCertificate: Boolean read FVerifyCertificate write FVerifyCertificate default True;
    property OnWork: TWorkEvent read FOnWork write FOnWork;
    property OnWorkBegin: TWorkBeginEvent read FOnWorkBegin write FOnWorkBegin;
    property OnWorkEnd: TWorkEndEvent read FOnWorkEnd write FOnWorkEnd;
  end;

  TIdURI = class
  public
    class function URLEncode(const AText: string): string; static;
    class function URLDecode(const AText: string): string; static;
    class function PathEncode(const AText: string): string; static;
    class function ParamsEncode(const AText: string): string; static;
  end;

implementation

uses
  System.NetEncoding;

const
  DefaultTimeout = 120000;

{ as %XX of its UTF-8, but for the letters in AKept and a %XX that is there already (AIsDone) }
function Escaped(const AText, AKept: string; AIsDone: Boolean): string;
begin
  var Into := autofree TStringBuilder.Create;
  var Bytes := TEncoding.UTF8.GetBytes(AText);
  for var I := 0 to High(Bytes) do
  begin
    var Letter := Char(Bytes[I]);
    if CharInSet(Letter, ['A'..'Z', 'a'..'z', '0'..'9']) or ((Bytes[I] < 128) and (Pos(Letter, AKept) > 0)) or
      (AIsDone and (Letter = '%') and (I + 2 <= High(Bytes)) and CharInSet(Char(Bytes[I + 1]), ['0'..'9', 'A'..'F', 'a'..'f']) and
      CharInSet(Char(Bytes[I + 2]), ['0'..'9', 'A'..'F', 'a'..'f'])) then
      Into.Append(Letter)
    else
      Into.Append('%' + IntToHex(Bytes[I], 2));
  end;
  Result := Into.ToString;
end;

{ nil: the name says nothing here. The caller frees it, but for a standard one }
function EncodingOf(const ACharset: string): TEncoding;
begin
  if (ACharset = '') or SameText(ACharset, 'utf-8') or SameText(ACharset, 'utf8') then
    Exit(TEncoding.UTF8);
  try
    Result := TEncoding.GetEncoding(ACharset);
  except
    Result := nil;
  end;
end;

function BytesOf(AStream: TStream): TBytes;
begin
  Result := nil;
  if not Assigned(AStream) then
    Exit;
  { from where it stands, as Indy does }
  SetLength(Result, AStream.Size - AStream.Position);
  if Length(Result) > 0 then
    AStream.ReadBuffer(Result[0], Length(Result));
end;

procedure WriteBytes(AInto: TStream; const ABytes: TBytes);
begin
  if Assigned(AInto) and (Length(ABytes) > 0) then
    AInto.WriteBuffer(ABytes[0], Length(ABytes));
end;

{ EIdHTTPProtocolException }

constructor EIdHTTPProtocolException.CreateError(ACode: Integer; const AText, ABody: string);
begin
  inherited Create(AText);
  FErrorCode := ACode;
  FErrorMessage := ABody;
end;

{ TIdSSLIOHandlerSocketOpenSSL }

constructor TIdSSLIOHandlerSocketOpenSSL.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSSLOptions := TIdSSLOptions.Create;
end;

destructor TIdSSLIOHandlerSocketOpenSSL.Destroy;
begin
  FSSLOptions.Free;
  inherited;
end;

{ TIdHeaderList }

function TIdHeaderList.FindNamed(const AName: string): Integer;
begin
  for var I := 0 to Count - 1 do
  begin
    var At := Pos(':', Strings[I]);
    if (At > 0) and SameText(Trim(Copy(Strings[I], 1, At - 1)), AName) then
      Exit(I);
  end;
  Result := -1;
end;

function TIdHeaderList.GetNamed(const AName: string): string;
begin
  var Which := FindNamed(AName);
  Result := if Which < 0 then '' else Trim(Copy(Strings[Which], Pos(':', Strings[Which]) + 1, MaxInt));
end;

procedure TIdHeaderList.SetNamed(const AName, AValue: string);
begin
  var Which := FindNamed(AName);
  if AValue = '' then
  begin
    if Which >= 0 then
      Delete(Which);
  end
  else if Which < 0 then
    AddValue(AName, AValue)
  else
    Strings[Which] := AName + ': ' + AValue;
end;

procedure TIdHeaderList.AddValue(const AName, AValue: string);
begin
  Add(AName + ': ' + AValue);
end;

{ TIdHTTPRequest }

constructor TIdHTTPRequest.Create;
begin
  inherited Create;
  FCustomHeaders := TIdHeaderList.Create;
  Clear;
end;

destructor TIdHTTPRequest.Destroy;
begin
  FCustomHeaders.Free;
  inherited;
end;

procedure TIdHTTPRequest.Clear;
begin
  FAccept := 'text/html, */*';
  FUserAgent := 'Mozilla/3.0 (compatible; Indy Library)';
  FContentLength := -1;
  FAcceptCharSet := '';
  FAcceptEncoding := '';
  FAcceptLanguage := '';
  FCacheControl := '';
  FCharSet := '';
  FConnection := '';
  FContentEncoding := '';
  FContentType := '';
  FFrom := '';
  FHost := '';
  FPragma := '';
  FRange := '';
  FReferer := '';
  FCustomHeaders.Clear;
end;

{ TIdHTTPResponse }

constructor TIdHTTPResponse.Create;
begin
  inherited Create;
  FRawHeaders := TIdHeaderList.Create;
end;

destructor TIdHTTPResponse.Destroy;
begin
  FRawHeaders.Free;
  inherited;
end;

{ TIdFormDataField, TIdMultiPartFormDataStream }

destructor TIdFormDataField.Destroy;
begin
  if FOwnsStream then
    FStream.Free;
  inherited;
end;

constructor TIdMultiPartFormDataStream.Create;
begin
  inherited Create;
  FFields := TObjectList<TIdFormDataField>.Create(True);
  FBoundary := '--------' + GUIDToString(TGUID.NewGuid).Replace('{', '').Replace('}', '').Replace('-', '');
end;

destructor TIdMultiPartFormDataStream.Destroy;
begin
  FFields.Free;
  inherited;
end;

function TIdMultiPartFormDataStream.GetRequestContentType: string;
begin
  Result := 'multipart/form-data; boundary=' + FBoundary;
end;

procedure TIdMultiPartFormDataStream.Clear;
begin
  FFields.Clear;
  inherited Clear;
end;

function TIdMultiPartFormDataStream.AddFormField(const AFieldName, AFieldValue, ACharset, AContentType, AFileName: string): TIdFormDataField;
begin
  Result := TIdFormDataField.Create;
  Result.FieldName := AFieldName;
  Result.FieldValue := AFieldValue;
  Result.Charset := ACharset;
  Result.ContentType := AContentType;
  Result.FileName := AFileName;
  FFields.Add(Result);
end;

function TIdMultiPartFormDataStream.AddFormField(const AFieldName, AContentType, ACharset: string; AFieldValue: TStream; const AFileName: string): TIdFormDataField;
begin
  Result := AddFormField(AFieldName, '', ACharset, AContentType, AFileName);
  Result.FieldStream := AFieldValue;
end;

function TIdMultiPartFormDataStream.AddFile(const AFieldName, AFileName, AContentType: string): TIdFormDataField;
begin
  var Source := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  Result := AddFormField(AFieldName, if AContentType = '' then 'application/octet-stream' else AContentType, '', Source, ExtractFileName(AFileName));
  Result.FOwnsStream := True;
end;

function TIdMultiPartFormDataStream.AddObject(const AFieldName, AContentType, ACharset: string; AFileData: TObject; const AFileName: string): TIdFormDataField;
begin
  if AFileData is TStream then
    Exit(AddFormField(AFieldName, AContentType, ACharset, TStream(AFileData), AFileName));
  if not (AFileData is TStrings) then
    raise EIdException.Create('a stream or strings only');
  Result := AddFormField(AFieldName, TStrings(AFileData).Text, ACharset, AContentType, AFileName);
end;

procedure TIdMultiPartFormDataStream.Build;

  procedure Line(const AText: string);
  begin
    WriteBytes(Self, TEncoding.UTF8.GetBytes(AText + #13#10));
  end;

  { a name within quotes: no quote and no end of the line in it }
  function Quoted(const AText: string): string;
  begin
    Result := '"' + AText.Replace('"', '%22').Replace(#13, '%0D').Replace(#10, '%0A') + '"';
  end;

begin
  inherited Clear;
  for var Field in FFields do
  begin
    Line('--' + FBoundary);
    Line('Content-Disposition: form-data; name=' + Quoted(Field.FieldName) + (if Field.FileName <> '' then '; filename=' + Quoted(Field.FileName) else ''));
    var Kind := Field.ContentType;
    if (Kind = '') and not Assigned(Field.FieldStream) then
      Kind := 'text/plain';
    if (Field.Charset <> '') or not Assigned(Field.FieldStream) then
      Kind := Kind + '; charset=' + (if Field.Charset = '' then 'utf-8' else Field.Charset);
    if Kind <> '' then
      Line('Content-Type: ' + Kind);
    Line('');
    if Assigned(Field.FieldStream) then
    begin
      Field.FieldStream.Position := 0;
      WriteBytes(Self, BytesOf(Field.FieldStream));
    end
    else
    begin
      var Encoding := EncodingOf(Field.Charset);
      if Encoding = nil then
        raise EIdException.Create('an unknown character set: ' + Field.Charset);
      try
        WriteBytes(Self, Encoding.GetBytes(Field.FieldValue));
      finally
        if not TEncoding.IsStandardEncoding(Encoding) then
          Encoding.Free;
      end;
    end;
    Line('');
  end;
  Line('--' + FBoundary + '--');
  Position := 0;
end;

{ TIdHTTP }

constructor TIdHTTP.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FRequest := TIdHTTPRequest.Create;
  FResponse := TIdHTTPResponse.Create;
  FProxyParams := TIdProxyConnectionInfo.Create;
  FAllowCookies := True;
  FHTTPOptions := [hoForceEncodeParams];
  FProtocolVersion := pv1_1;
  FReadTimeout := -1;
  FRedirectMaximum := 15;
  FVerifyCertificate := True;
end;

destructor TIdHTTP.Destroy;
begin
  FClient := nil;
  FProxyParams.Free;
  FResponse.Free;
  FRequest.Free;
  inherited;
end;

procedure TIdHTTP.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and (AComponent = FIOHandler) then
    FIOHandler := nil;
end;

procedure TIdHTTP.SetIOHandler(AValue: TIdIOHandler);
begin
  if Assigned(FIOHandler) then
    FIOHandler.RemoveFreeNotification(Self);
  FIOHandler := AValue;
  if Assigned(FIOHandler) then
    FIOHandler.FreeNotification(Self);
end;

function TIdHTTP.GetResponseCode: Integer;
begin
  Result := FResponse.ResponseCode;
end;

function TIdHTTP.GetResponseText: string;
begin
  Result := FResponse.ResponseText;
end;

procedure TIdHTTP.Report(AMode: TWorkMode; ACount: Int64);
begin
  if Assigned(FOnWorkBegin) then
    FOnWorkBegin(Self, AMode, ACount);
  if Assigned(FOnWork) then
    FOnWork(Self, AMode, ACount);
  if Assigned(FOnWorkEnd) then
    FOnWorkEnd(Self, AMode);
end;

function TIdHTTP.Send(const AMethod, AUrl: string; const ABody: TBytes; const AIgnored: array of SmallInt): TBytes;
begin
  if FClient = nil then
    FClient := THttpClient.Create(1);
  FClient.TimeoutMs := if FReadTimeout > 0 then FReadTimeout else DefaultTimeout;
  FClient.VerifyCert := FVerifyCertificate;
  FClient.UseCookies := FAllowCookies;
  FClient.FollowRedirects := FHandleRedirects;
  FClient.MaxRedirects := FRedirectMaximum;
  FClient.ProxyHost := FProxyParams.ProxyServer;
  FClient.ProxyPort := FProxyParams.ProxyPort;

  FRequest.Method := AMethod;
  FRequest.URL := AUrl;
  var Asked := THttpRequest.New(AMethod, TIdURI.URLEncode(AUrl), FClient);
  var Names: TArray<string> := ['Accept', 'Accept-Charset', 'Accept-Encoding', 'Accept-Language', 'Cache-Control', 'Connection', 'Content-Encoding', 'From',
    'Host', 'Pragma', 'Range', 'Referer', 'User-Agent'];
  var Values: TArray<string> := [FRequest.Accept, FRequest.AcceptCharSet, FRequest.AcceptEncoding, FRequest.AcceptLanguage, FRequest.CacheControl,
    FRequest.Connection, FRequest.ContentEncoding, FRequest.From, FRequest.Host, FRequest.Pragma, FRequest.Range, FRequest.Referer, FRequest.UserAgent];
  for var I := 0 to High(Names) do
    if Values[I] <> '' then
      Asked.Header(Names[I], Values[I]);
  if (FRequest.ContentType <> '') and (Length(ABody) > 0) then
    Asked.ContentType(FRequest.ContentType + (if (FRequest.CharSet <> '') and (Pos('charset=', LowerCase(FRequest.ContentType)) = 0) then
      '; charset=' + FRequest.CharSet else ''));
  if FRequest.BasicAuthentication then
    Asked.BasicAuth(FRequest.Username, FRequest.Password);
  if FProxyParams.BasicAuthentication then
    Asked.Header('Proxy-Authorization', 'Basic ' + TNetEncoding.Base64String.EncodeBytesToString(TEncoding.UTF8.GetBytes(FProxyParams.ProxyUsername + ':' + FProxyParams.ProxyPassword)));
  { their own ones last: they win }
  for var Line in FRequest.CustomHeaders do
    if Pos(':', Line) > 0 then
      Asked.Header(Trim(Copy(Line, 1, Pos(':', Line) - 1)), Trim(Copy(Line, Pos(':', Line) + 1, MaxInt)));
  if Length(ABody) > 0 then
  begin
    Asked.BodyBytes(ABody);
    Report(wmWrite, Length(ABody));
  end;

  FResponse.FResponseCode := 0;
  FResponse.FResponseText := '';
  FResponse.RawHeaders.Clear;
  var Reply := Asked.Send;
  if Reply.StatusCode = 0 then
  begin
    if Pos('time', LowerCase(Reply.Error)) > 0 then
      raise EIdReadTimeout.Create(Reply.Error);
    raise EIdSocketError.Create(Reply.Error);
  end;

  Result := Reply.BodyBytes;
  FResponse.FResponseCode := Reply.StatusCode;
  FResponse.FResponseText := Trim(Format('HTTP/1.1 %d %s', [Reply.StatusCode, Reply.StatusText]));
  for var Header in Reply.Headers do
    FResponse.RawHeaders.AddValue(Header.Name, Header.Value);
  var Kind := Reply.ContentType;
  FResponse.FCharSet := '';
  for var Part in Kind.Split([';']) do
    if Trim(Part).StartsWith('charset=', True) then
      FResponse.FCharSet := Trim(Copy(Trim(Part), 9, MaxInt)).DeQuotedString('"');
  FResponse.FContentType := Trim(Kind.Split([';'])[0]);
  FResponse.FContentEncoding := Reply.GetHeader('Content-Encoding');
  FResponse.FContentLength := StrToInt64Def(Reply.GetHeader('Content-Length'), Length(Result));
  FResponse.FLocation := Reply.GetHeader('Location');
  FResponse.FServer := Reply.GetHeader('Server');
  if Length(Result) > 0 then
    Report(wmRead, Length(Result));

  { a redirection that is not followed is an error of Indy's, too }
  if (Reply.StatusCode >= 300) and (Reply.StatusCode <> 304) and not (hoNoProtocolErrorException in FHTTPOptions) then
  begin
    for var Ignored in AIgnored do
      if Ignored = Reply.StatusCode then
        Exit;
    raise EIdHTTPProtocolException.CreateError(Reply.StatusCode, FResponse.ResponseText, BodyText(Result));
  end;
end;

{ name=value lines as a form's body }
function TIdHTTP.BodyOf(AStrings: TStrings): TBytes;
begin
  if (FRequest.ContentType = '') or SameText(FRequest.ContentType, 'text/html') then
    FRequest.ContentType := 'application/x-www-form-urlencoded';
  if not Assigned(AStrings) then
    Exit(nil);
  if not (hoForceEncodeParams in FHTTPOptions) then
    Exit(TEncoding.UTF8.GetBytes(string.Join('&', AStrings.ToStringArray)));
  var Made := '';
  for var Line in AStrings do
  begin
    var At := Pos('=', Line);
    var Name := if At > 0 then Copy(Line, 1, At - 1) else Line;
    Made := Made + (if Made <> '' then '&' else '') + Escaped(Name, '-_.~', False);
    if At > 0 then
      Made := Made + '=' + Escaped(Copy(Line, At + 1, MaxInt), '-_.~', False);
  end;
  Result := TEncoding.UTF8.GetBytes(Made);
end;

{ by its character set; without one JSON and XML are UTF-8, anything else is a letter for each byte, as with Indy }
function TIdHTTP.BodyText(const ABody: TBytes): string;
begin
  var Kind := LowerCase(FResponse.ContentType);
  if (FResponse.CharSet = '') and (Pos('json', Kind) = 0) and (Pos('xml', Kind) = 0) then
  begin
    SetLength(Result, Length(ABody));
    for var I := 0 to High(ABody) do
      Result[I + 1] := Char(ABody[I]);
    Exit;
  end;
  var Encoding := EncodingOf(FResponse.CharSet);
  if Encoding = nil then
    Exit(TEncoding.UTF8.GetString(ABody));
  try
    Result := Encoding.GetString(ABody);
  finally
    if not TEncoding.IsStandardEncoding(Encoding) then
      Encoding.Free;
  end;
end;

function TIdHTTP.Get(const AUrl: string): string;
begin
  Result := BodyText(Send('GET', AUrl, nil, []));
end;

function TIdHTTP.Get(const AUrl: string; const AIgnoreReplies: array of SmallInt): string;
begin
  Result := BodyText(Send('GET', AUrl, nil, AIgnoreReplies));
end;

procedure TIdHTTP.Get(const AUrl: string; AResponseContent: TStream);
begin
  WriteBytes(AResponseContent, Send('GET', AUrl, nil, []));
end;

procedure TIdHTTP.Get(const AUrl: string; AResponseContent: TStream; const AIgnoreReplies: array of SmallInt);
begin
  WriteBytes(AResponseContent, Send('GET', AUrl, nil, AIgnoreReplies));
end;

function TIdHTTP.Post(const AUrl: string; ASource: TStrings): string;
begin
  Result := BodyText(Send('POST', AUrl, BodyOf(ASource), []));
end;

function TIdHTTP.Post(const AUrl: string; ASource: TStream): string;
begin
  if ASource is TIdMultiPartFormDataStream then
    Exit(Post(AUrl, TIdMultiPartFormDataStream(ASource)));
  Result := BodyText(Send('POST', AUrl, BytesOf(ASource), []));
end;

function TIdHTTP.Post(const AUrl: string; ASource: TIdMultiPartFormDataStream): string;
begin
  ASource.Build;
  FRequest.ContentType := ASource.RequestContentType;
  Result := BodyText(Send('POST', AUrl, BytesOf(ASource), []));
end;

function TIdHTTP.Post(const AUrl, ASourceFile: string): string;
begin
  var Source := autofree TFileStream.Create(ASourceFile, fmOpenRead or fmShareDenyWrite);
  Result := Post(AUrl, Source);
end;

procedure TIdHTTP.Post(const AUrl: string; ASource: TStrings; AResponseContent: TStream);
begin
  WriteBytes(AResponseContent, Send('POST', AUrl, BodyOf(ASource), []));
end;

procedure TIdHTTP.Post(const AUrl: string; ASource, AResponseContent: TStream);
begin
  if ASource is TIdMultiPartFormDataStream then
    Post(AUrl, TIdMultiPartFormDataStream(ASource), AResponseContent)
  else
    WriteBytes(AResponseContent, Send('POST', AUrl, BytesOf(ASource), []));
end;

procedure TIdHTTP.Post(const AUrl: string; ASource: TIdMultiPartFormDataStream; AResponseContent: TStream);
begin
  ASource.Build;
  FRequest.ContentType := ASource.RequestContentType;
  WriteBytes(AResponseContent, Send('POST', AUrl, BytesOf(ASource), []));
end;

procedure TIdHTTP.Post(const AUrl, ASourceFile: string; AResponseContent: TStream);
begin
  var Source := autofree TFileStream.Create(ASourceFile, fmOpenRead or fmShareDenyWrite);
  Post(AUrl, Source, AResponseContent);
end;

function TIdHTTP.Put(const AUrl: string; ASource: TStream): string;
begin
  Result := BodyText(Send('PUT', AUrl, BytesOf(ASource), []));
end;

procedure TIdHTTP.Put(const AUrl: string; ASource, AResponseContent: TStream);
begin
  WriteBytes(AResponseContent, Send('PUT', AUrl, BytesOf(ASource), []));
end;

function TIdHTTP.Patch(const AUrl: string; ASource: TStream): string;
begin
  Result := BodyText(Send('PATCH', AUrl, BytesOf(ASource), []));
end;

function TIdHTTP.Delete(const AUrl: string): string;
begin
  Result := BodyText(Send('DELETE', AUrl, nil, []));
end;

procedure TIdHTTP.Head(const AUrl: string);
begin
  Send('HEAD', AUrl, nil, []);
end;

procedure TIdHTTP.Disconnect;
begin
  if Assigned(FClient) then
    FClient.CancelAll;
end;

function TIdHTTP.Connected: Boolean;
begin
  Result := Assigned(FClient);
end;

{ TIdURI }

{ an address as it is sent: what is escaped already stays }
class function TIdURI.URLEncode(const AText: string): string;
begin
  Result := Escaped(AText, '-_.~:/?#[]@!$&''()*+,;=', True);
end;

class function TIdURI.URLDecode(const AText: string): string;
begin
  Result := TNetEncoding.URL.Decode(AText.Replace('+', '%2B'));
end;

class function TIdURI.PathEncode(const AText: string): string;
begin
  Result := Escaped(AText, '-_.~/:@!$&''()*,;=', False);
end;

class function TIdURI.ParamsEncode(const AText: string): string;
begin
  Result := Escaped(AText, '-_.~=&', False);
end;

initialization
  RegisterClasses([TIdHTTP, TIdSSLIOHandlerSocketOpenSSL]);

end.
