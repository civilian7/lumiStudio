{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Uploader — 단일 로컬 파일을 웹 서버로 업로드                             }
{                                                                              }
{******************************************************************************}
unit Net.HttpUploader;

{
  THttpClient 위에 올린 고수준 파일 업로더.
  - Upload: multipart/form-data 로 파일 1개(+선택 폼 필드)를 POST.
  - UploadRaw: 파일 바이트를 본문 그대로 PUT(또는 임의 메서드).
  - 동기/비동기, 진행률 콜백, 추가 헤더/필드, Content-Type 자동 추론.
}

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Net.Http.Client;
{$ENDREGION}

type
  /// <summary>업로드 진행률 콜백(전송 바이트, 전체 바이트).</summary>
  TUploadProgressProc = reference to procedure(const ASent, ATotal: Int64);
  /// <summary>업로드 완료 콜백.</summary>
  TUploadCompleteProc = reference to procedure(const AResponse: TClientReply);

  /// <summary>
  ///   소스 스트림을 감싸 Read 시 진행률을 보고하는 읽기 전용 스트림.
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
    /// <summary>원본에서 읽어 ABuffer 를 채우고 진행 콜백을 호출한다.</summary>
    function Read(var ABuffer; ACount: Longint): Longint; override;
    /// <summary>읽기 전용 스트림이므로 항상 EStreamError 를 던진다.</summary>
    function Write(const ABuffer; ACount: Longint): Longint; override;
    /// <summary>원본 위치를 옮기고 전송량을 그 위치로 맞춘다.</summary>
    function Seek(const AOffset: Int64; AOrigin: TSeekOrigin): Int64; override;
  end;

  /// <summary>
  ///   단일 로컬 파일을 웹 서버에 업로드한다.
  /// </summary>
  THttpUploader = class
  private
    FClient: THttpClient;
    FOwnsClient: Boolean;
    FFieldName: string;
    FFields: TStringList;     // 추가 multipart 폼 필드(name=value)
    FHeaders: TStringList;    // 추가 요청 헤더(name=value)
    FOnProgress: TUploadProgressProc;
    function MakeRequest(const AMethod, AUrl: string): TClientRequest;
    function MakeMultipart(const AUrl, AFilePath, AMethod: string): TClientRequest;
    function MakeRaw(const AUrl, AFilePath, AMethod: string): TClientRequest;
    function OpenSource(const AFilePath: string): TStream;
  public
    /// <summary>업로더 생성.</summary>
    /// <param name="AClient">사용할 HTTP 클라이언트. nil 이면 내부 생성/소유. 준 것은 만든 쪽이 해제한다.</param>
    constructor Create(AClient: THttpClient = nil);
    /// <summary>자기 클라이언트면 진행 중인 업로드를 취소한다(콜백은 실패로 한 번 온다).</summary>
    destructor Destroy; override;

    /// <summary>multipart 폼 필드 추가.</summary>
    procedure AddField(const AName, AValue: string);
    /// <summary>요청 헤더 추가.</summary>
    procedure AddHeader(const AName, AValue: string);
    /// <summary>추가한 multipart 폼 필드를 모두 지운다.</summary>
    procedure ClearFields;
    /// <summary>추가한 요청 헤더를 모두 지운다.</summary>
    procedure ClearHeaders;

    /// <summary>동기: multipart/form-data 로 파일 업로드(기본 POST).</summary>
    function Upload(const AUrl, AFilePath: string;
      const AMethod: string = 'POST'): TClientReply;
    /// <summary>동기: 파일 바이트를 본문 그대로 업로드(기본 PUT).</summary>
    function UploadRaw(const AUrl, AFilePath: string;
      const AMethod: string = 'PUT'): TClientReply;

    /// <summary>비동기: multipart 업로드.</summary>
    procedure UploadAsync(const AUrl, AFilePath: string;
      const ACallback: TUploadCompleteProc; const AMethod: string = 'POST');
    /// <summary>비동기: 원시 본문 업로드.</summary>
    procedure UploadRawAsync(const AUrl, AFilePath: string;
      const ACallback: TUploadCompleteProc; const AMethod: string = 'PUT');

    /// <summary>내부 HTTP 클라이언트(설정 조정용).</summary>
    property Client: THttpClient read FClient;
    /// <summary>multipart 파일 필드명(기본 'file').</summary>
    property FieldName: string read FFieldName write FFieldName;
    /// <summary>진행률 콜백.</summary>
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
