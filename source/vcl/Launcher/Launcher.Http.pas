unit Launcher.Http;

{ GET over WinHTTP: Windows' own TLS and proxy settings, so the launcher needs no DLL beside it. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

type
  EDownload = class(Exception);

  { AReceived of ATotal bytes (0 unknown); False stops the download }
  TDownloadProgress = reference to function(AReceived, ATotal: Int64): Boolean;

{ writes the answer's body to ATarget; raises EDownload for anything but 200, or for a body over ALimit bytes }
procedure HttpGet(const AUrl: string; ATarget: TStream; ALimit: Int64; const AProgress: TDownloadProgress = nil);

implementation

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

type
  HINTERNET = Pointer;

  TUrlComponents = record
    StructSize: DWORD;
    Scheme: PWideChar;
    SchemeLength: DWORD;
    SchemeKind: Integer;
    HostName: PWideChar;
    HostNameLength: DWORD;
    Port: Word;
    UserName: PWideChar;
    UserNameLength: DWORD;
    Password: PWideChar;
    PasswordLength: DWORD;
    UrlPath: PWideChar;
    UrlPathLength: DWORD;
    ExtraInfo: PWideChar;
    ExtraInfoLength: DWORD;
  end;

const
  WinHttpDll = 'winhttp.dll';
  AccessAutomaticProxy = 4;
  FlagSecure = $00800000;
  SchemeHttps = 2;
  QueryStatusCode = 19;
  QueryContentLength = 5;
  QueryNumber = $20000000;
  QueryNumber64 = $08000000;
  { WINHTTP_OPTION_REDIRECT_POLICY, WINHTTP_OPTION_REDIRECT_POLICY_DISALLOW_HTTPS_TO_HTTP }
  OptionRedirectPolicy = 88;
  RedirectNeverToHttp = 1;

function WinHttpOpen(AAgent: PWideChar; AAccess: DWORD; AProxy, ABypass: PWideChar; AFlags: DWORD): HINTERNET; stdcall;
  external WinHttpDll;
function WinHttpConnect(ASession: HINTERNET; AServer: PWideChar; APort: Word; AReserved: DWORD): HINTERNET; stdcall;
  external WinHttpDll;
function WinHttpOpenRequest(AConnect: HINTERNET; AVerb, AObject, AVersion, AReferrer: PWideChar; AAccept: Pointer;
  AFlags: DWORD): HINTERNET; stdcall; external WinHttpDll;
function WinHttpSendRequest(ARequest: HINTERNET; AHeaders: PWideChar; AHeadersLength: DWORD; AOptional: Pointer;
  AOptionalLength, ATotalLength: DWORD; AContext: NativeUInt): BOOL; stdcall; external WinHttpDll;
function WinHttpReceiveResponse(ARequest: HINTERNET; AReserved: Pointer): BOOL; stdcall; external WinHttpDll;
function WinHttpQueryHeaders(ARequest: HINTERNET; AInfo: DWORD; AName: PWideChar; ABuffer: Pointer; ALength: PDWORD;
  AIndex: PDWORD): BOOL; stdcall; external WinHttpDll;
function WinHttpReadData(ARequest: HINTERNET; ABuffer: Pointer; AToRead: DWORD; ARead: PDWORD): BOOL; stdcall;
  external WinHttpDll;
function WinHttpSetTimeouts(AHandle: HINTERNET; AResolve, AConnect, ASend, AReceive: Integer): BOOL; stdcall;
  external WinHttpDll;
function WinHttpCrackUrl(AUrl: PWideChar; ALength, AFlags: DWORD; var AComponents: TUrlComponents): BOOL; stdcall;
  external WinHttpDll;
function WinHttpSetOption(AHandle: HINTERNET; AOption: DWORD; ABuffer: Pointer; ALength: DWORD): BOOL; stdcall;
  external WinHttpDll;
function WinHttpCloseHandle(AHandle: HINTERNET): BOOL; stdcall; external WinHttpDll;

procedure Check(AOk: Boolean; const AStep: string);
begin
  if not AOk then
    raise EDownload.CreateFmt('%s failed (%d)', [AStep, GetLastError]);
end;

procedure HttpGet(const AUrl: string; ATarget: TStream; ALimit: Int64; const AProgress: TDownloadProgress);
begin
  var Parts := Default(TUrlComponents);
  Parts.StructSize := SizeOf(Parts);
  Parts.HostNameLength := DWORD(-1);
  Parts.UrlPathLength := DWORD(-1);
  Parts.ExtraInfoLength := DWORD(-1);
  Check(WinHttpCrackUrl(PChar(AUrl), 0, 0, Parts), 'address');
  {$IFNDEF LAUNCHER_TEST}
  if Parts.SchemeKind <> SchemeHttps then
    raise EDownload.Create('not an https address');
  {$ENDIF}
  var Host := Copy(string(Parts.HostName), 1, Parts.HostNameLength);

  var Session, Connection, Request: HINTERNET;
  Session := nil;
  Connection := nil;
  Request := nil;
  try
    Session := WinHttpOpen('lumi-launcher', AccessAutomaticProxy, nil, nil, 0);
    Check(Session <> nil, 'session');
    WinHttpSetTimeouts(Session, 10000, 10000, 15000, 30000);
    Connection := WinHttpConnect(Session, PChar(Host), Parts.Port, 0);
    Check(Connection <> nil, 'connection');
    Request := WinHttpOpenRequest(Connection, 'GET', Parts.UrlPath, nil, nil, nil,
      if Parts.SchemeKind = SchemeHttps then FlagSecure else 0);
    Check(Request <> nil, 'request');
    { redirects are followed; from https to http they are refused. That is WinHTTP's default, and said here so that
      it stays so }
    var Policy: DWORD := RedirectNeverToHttp;
    Check(WinHttpSetOption(Request, OptionRedirectPolicy, @Policy, SizeOf(Policy)), 'redirect policy');
    Check(WinHttpSendRequest(Request, nil, 0, nil, 0, 0, 0), 'send');
    Check(WinHttpReceiveResponse(Request, nil), 'answer');

    var Status: DWORD := 0;
    var Size: DWORD := SizeOf(Status);
    Check(WinHttpQueryHeaders(Request, QueryStatusCode or QueryNumber, nil, @Status, @Size, nil), 'status');
    if Status <> 200 then
      raise EDownload.CreateFmt('HTTP %d', [Status]);
    var Total: Int64 := 0;
    Size := SizeOf(Total);
    if not WinHttpQueryHeaders(Request, QueryContentLength or QueryNumber64, nil, @Total, @Size, nil) then
      Total := 0;

    var Buffer: TBytes;
    SetLength(Buffer, 65536);
    var Received: Int64 := 0;
    while True do
    begin
      var Count: DWORD := 0;
      Check(WinHttpReadData(Request, @Buffer[0], Length(Buffer), @Count), 'read');
      if Count = 0 then
        Break;
      Inc(Received, Count);
      if Received > ALimit then
        raise EDownload.Create('the answer is too long');
      ATarget.WriteBuffer(Buffer[0], Count);
      if Assigned(AProgress) and not AProgress(Received, Total) then
        raise EDownload.Create('stopped');
    end;
    if (Total > 0) and (Received <> Total) then
      raise EDownload.Create('the answer was cut off');
  finally
    if Request <> nil then
      WinHttpCloseHandle(Request);
    if Connection <> nil then
      WinHttpCloseHandle(Connection);
    if Session <> nil then
      WinHttpCloseHandle(Session);
  end;
end;

end.
