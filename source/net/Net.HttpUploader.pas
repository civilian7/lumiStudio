{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Uploader: uploads a single local file to a web server                             }
{                                                                              }
{******************************************************************************}
unit Net.HttpUploader;

{
  High-level file uploader on top of THttpClient.
  - Upload: POSTs one file (+ optional form fields) as multipart/form-data.
  - UploadRaw: PUTs the file bytes as the body (or any method).
  - Synchronous/asynchronous, progress callback, extra headers/fields, automatic Content-Type inference.
}

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Net.Http.Client;
{$ENDREGION}

type
  /// <summary>Upload progress callback (bytes sent, total bytes).</summary>
  TUploadProgressProc = reference to procedure(const ASent, ATotal: Int64);
  /// <summary>Upload completion callback.</summary>
  TUploadCompleteProc = reference to procedure(const AResponse: TClientReply);

  /// <summary>
  ///   Read-only stream that wraps a source stream and reports progress on Read.
  /// </summary>
  TProgressReadStream = class(TStream)
  private
    FSource: TStream;
    FOwnsSource: Boolean;
    FTotal: Int64;
    FSent: Int64;
    FOnProgress: TUploadProgressProc;
  public
    constructor Create(const ASource: TStream; const AOwnsSource: Boolean;
      const AOnProgress: TUploadProgressProc);
    destructor Destroy; override;
    /// <summary>Reads from the source to fill ABuffer and calls the progress callback.</summary>
    function Read(var ABuffer; ACount: Longint): Longint; override;
    /// <summary>Always raises EStreamError since it is a read-only stream.</summary>
    function Write(const ABuffer; ACount: Longint): Longint; override;
    /// <summary>Moves the source position and sets the amount sent to that position.</summary>
    function Seek(const AOffset: Int64; AOrigin: TSeekOrigin): Int64; override;
  end;

  /// <summary>
  ///   Uploads a single local file to a web server.
  /// </summary>
  THttpUploader = class
  private
    FClient: THttpClient;
    FOwnsClient: Boolean;
    FFieldName: string;
    FFields: TStringList;     // Extra multipart form fields (name=value)
    FHeaders: TStringList;    // Extra request headers (name=value)
    FOnProgress: TUploadProgressProc;
    function MakeRequest(const AMethod, AUrl: string): TClientRequest;
    function MakeMultipart(const AUrl, AFilePath, AMethod: string): TClientRequest;
    function MakeRaw(const AUrl, AFilePath, AMethod: string): TClientRequest;
    function OpenSource(const AFilePath: string): TStream;
  public
    /// <summary>Creates an uploader.</summary>
    /// <param name="AClient">HTTP client to use. If nil, one is created and owned internally. One you give is freed by its creator.</param>
    constructor Create(AClient: THttpClient = nil);
    /// <summary>For its own client, cancels uploads in progress (the callback comes once as a failure).</summary>
    destructor Destroy; override;

    /// <summary>Adds a multipart form field.</summary>
    procedure AddField(const AName, AValue: string);
    /// <summary>Adds a request header.</summary>
    procedure AddHeader(const AName, AValue: string);
    /// <summary>Removes all added multipart form fields.</summary>
    procedure ClearFields;
    /// <summary>Removes all added request headers.</summary>
    procedure ClearHeaders;

    /// <summary>Synchronous: uploads a file as multipart/form-data (POST by default).</summary>
    function Upload(const AUrl, AFilePath: string;
      const AMethod: string = 'POST'): TClientReply;
    /// <summary>Synchronous: uploads the file bytes as the body (PUT by default).</summary>
    function UploadRaw(const AUrl, AFilePath: string;
      const AMethod: string = 'PUT'): TClientReply;

    /// <summary>Asynchronous: multipart upload.</summary>
    procedure UploadAsync(const AUrl, AFilePath: string;
      const ACallback: TUploadCompleteProc; const AMethod: string = 'POST');
    /// <summary>Asynchronous: raw body upload.</summary>
    procedure UploadRawAsync(const AUrl, AFilePath: string;
      const ACallback: TUploadCompleteProc; const AMethod: string = 'PUT');

    /// <summary>The internal HTTP client (for adjusting settings).</summary>
    property Client: THttpClient read FClient;
    /// <summary>Multipart file field name (default 'file').</summary>
    property FieldName: string read FFieldName write FFieldName;
    /// <summary>Progress callback.</summary>
    property OnProgress: TUploadProgressProc read FOnProgress write FOnProgress;
  end;

implementation

{$REGION 'uses'}
uses
  Net.Text,
  Net.Http.Multipart,
  Net.Http.Client.Tls;
{$ENDREGION}

{$REGION 'TProgressReadStream'}
constructor TProgressReadStream.Create(const ASource: TStream;
  const AOwnsSource: Boolean; const AOnProgress: TUploadProgressProc);
begin
  inherited Create;
  FSource := ASource;
  FOwnsSource := AOwnsSource;
  FOnProgress := AOnProgress;
  FTotal := ASource.Size;
  FSent := 0;
end;

destructor TProgressReadStream.Destroy;
begin
  if FOwnsSource then
    FreeAndNil(FSource);
  inherited;
end;

function TProgressReadStream.Read(var ABuffer; ACount: Longint): Longint;
begin
  Result := FSource.Read(ABuffer, ACount);
  if (Result > 0) then
  begin
    Inc(FSent, Result);
    if Assigned(FOnProgress) then
      FOnProgress(FSent, FTotal);
  end;
end;

function TProgressReadStream.Write(const ABuffer; ACount: Longint): Longint;
begin
  raise EStreamError.Create('TProgressReadStream is read-only');
end;

function TProgressReadStream.Seek(const AOffset: Int64; AOrigin: TSeekOrigin): Int64;
begin
  Result := FSource.Seek(AOffset, AOrigin);
  FSent := Result;   // 위치 기반 진행 추적
end;
{$ENDREGION}

{$REGION 'THttpUploader'}
constructor THttpUploader.Create(AClient: THttpClient);
begin
  inherited Create;
  if (AClient <> nil) then
  begin
    FClient := AClient;
    FOwnsClient := False;
  end
  else
  begin
    FClient := THttpClient.Create;
    FClient.TlsFactory := OpenSslTls;
    FOwnsClient := True;
  end;

  FFieldName := 'file';
  FFields := TStringList.Create;
  FHeaders := TStringList.Create;
end;

destructor THttpUploader.Destroy;
begin
  FFields.Free;
  FHeaders.Free;
  if FOwnsClient and (FClient <> nil) then
    FClient.FreeLater;   // 완료 콜백 안에서 업로더를 해제해도 된다
  inherited;
end;

procedure THttpUploader.AddField(const AName, AValue: string);
begin
  FFields.AddPair(AName, AValue);
end;

procedure THttpUploader.AddHeader(const AName, AValue: string);
begin
  FHeaders.AddPair(AName, AValue);
end;

procedure THttpUploader.ClearFields;
begin
  FFields.Clear;
end;

procedure THttpUploader.ClearHeaders;
begin
  FHeaders.Clear;
end;

function THttpUploader.MakeRequest(const AMethod, AUrl: string): TClientRequest;
begin
  Result := TClientRequest.Make(AMethod, AUrl);
  for var I := 0 to FHeaders.Count - 1 do
    Result.Headers[FHeaders.Names[I]] := FHeaders.ValueFromIndex[I];
end;

function THttpUploader.OpenSource(const AFilePath: string): TStream;
begin
  Result := TFileStream.Create(AFilePath, fmOpenRead or fmShareDenyWrite);
  if Assigned(FOnProgress) then
    Result := TProgressReadStream.Create(Result, True, FOnProgress);
end;

function THttpUploader.MakeMultipart(const AUrl, AFilePath, AMethod: string): TClientRequest;
begin
  Result := MakeRequest(AMethod, AUrl);
  var Form := TMultipartStream.Create;
  try
    for var I := 0 to FFields.Count - 1 do
      Form.AddField(FFields.Names[I], FFields.ValueFromIndex[I]);

    Form.AddStream(FFieldName, ExtractFileName(AFilePath), MediaTypeOfFile(AFilePath), OpenSource(AFilePath), True);
  except
    Form.Free;
    raise;
  end;
  Result.SetMultipart(Form);   // 요청이 폼을, 폼이 파일 스트림을 소유한다
end;

function THttpUploader.MakeRaw(const AUrl, AFilePath, AMethod: string): TClientRequest;
begin
  Result := MakeRequest(AMethod, AUrl);
  Result.SetStream(OpenSource(AFilePath), True, MediaTypeOfFile(AFilePath));
end;

function THttpUploader.Upload(const AUrl, AFilePath, AMethod: string): TClientReply;
begin
  Result := FClient.Send(MakeMultipart(AUrl, AFilePath, AMethod));
end;

function THttpUploader.UploadRaw(const AUrl, AFilePath, AMethod: string): TClientReply;
begin
  Result := FClient.Send(MakeRaw(AUrl, AFilePath, AMethod));
end;

procedure THttpUploader.UploadAsync(const AUrl, AFilePath: string;
  const ACallback: TUploadCompleteProc; const AMethod: string);
begin
  FClient.Start(MakeMultipart(AUrl, AFilePath, AMethod),
    procedure(const AReply: TClientReply)
    begin
      if Assigned(ACallback) then
        ACallback(AReply);
    end);
end;

procedure THttpUploader.UploadRawAsync(const AUrl, AFilePath: string;
  const ACallback: TUploadCompleteProc; const AMethod: string);
begin
  FClient.Start(MakeRaw(AUrl, AFilePath, AMethod),
    procedure(const AReply: TClientReply)
    begin
      if Assigned(ACallback) then
        ACallback(AReply);
    end);
end;
{$ENDREGION}

end.
