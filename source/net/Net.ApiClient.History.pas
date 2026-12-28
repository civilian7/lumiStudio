/// <summary>
///   lumi-api 보낸 기록 — 요청 스냅샷과 응답 요약을 JSON Lines 로 로컬에만 남긴다(git 에 넣지 않는다).
/// </summary>
/// <remarks>
///   <para>위치는 기본 <c>%LOCALAPPDATA%\Lumi\ApiClient\history.jsonl</c>. 줄 하나가 보낸 요청 하나다.</para>
///   <para>주의: 인증 헤더는 남기지 않고, 주소·오류·본문 속의 비밀 값은 가린다 — 기록 파일이 곧 토큰 사본이 되지 않게.
///   본문 미리 보기는 앞 4,096자만.</para>
/// </remarks>
unit Net.ApiClient.History;

interface

uses
  System.SysUtils,
  System.SyncObjs,
  Net.ApiClient.Model,
  Net.ApiClient.Env,
  Net.ApiClient.Runner;

type
  /// <summary>기록 한 줄.</summary>
  TApiHistoryEntry = record
    At: TDateTime;
    Method: string;
    Url: string;
    StatusCode: Integer;
    ElapsedMs: Int64;
    Error: string;
    TraceId: string;
    /// <summary>다시 보내기용 요청(변수가 풀리기 전 원본) JSON.</summary>
    RequestJson: string;
    /// <summary>응답 본문 앞부분.</summary>
    BodyPreview: string;
  end;

  /// <summary>기록 파일.</summary>
  TApiHistory = class
  strict private
    FFileName: string;
    FMaxEntries: Integer;
    { several requests under way end in their own threads }
    FLock: TCriticalSection;
  public
    /// <param name="AFileName">비면 기본 위치.</param>
    constructor Create(const AFileName: string = '');
    destructor Destroy; override;
    /// <summary>한 줄 덧붙인다. 원본 요청은 인증 정보를 지우고 남긴다.</summary>
    procedure Append(const AItem: TApiItem; const AResponse: TApiResponse);
    /// <summary>최근 것부터 <c>ACount</c> 개.</summary>
    function Recent(ACount: Integer = 200): TArray<TApiHistoryEntry>;
    /// <summary>기록을 비운다.</summary>
    procedure Clear;
    /// <summary>기록 파일 위치.</summary>
    property FileName: string read FFileName write FFileName;
    /// <summary>이 수를 넘으면 오래된 것부터 버린다(덧붙일 때 가끔 정리). 기본 2000.</summary>
    property MaxEntries: Integer read FMaxEntries write FMaxEntries;
  end;

/// <summary>요청 하나를 JSON 으로(컬렉션 항목과 같은 꼴). <c>AStripSecrets</c> 면 인증·Authorization 을 지운다.</summary>
function ApiItemToJson(const AItem: TApiItem; AStripSecrets: Boolean): string;

/// <summary><c>ApiItemToJson</c> 의 반대. 부르는 쪽이 해제한다.</summary>
function ApiItemFromJson(const AJson: string): TApiItem;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.DateUtils,
  System.Generics.Collections,
  System.Json;

const
  PREVIEW_CHARS = 4096;

function ApiItemToJson(const AItem: TApiItem; AStripSecrets: Boolean): string;
begin
  var LColl := TApiCollection.Create;
  try
    var LCopy := AItem.Clone;
    LCopy.IsFolder := False;
    if AStripSecrets then
    begin
      LCopy.Auth := Default(TApiAuth);
      var LKeep: TApiKeyValues := nil;
      for var LPair in LCopy.Headers do
      begin
        if not ApiIsSecretHeader(LPair.Name) then
        begin
          LKeep := LKeep + [LPair];
        end;
      end;

      LCopy.Headers := LKeep;
    end;

    LColl.Items.Add(LCopy);
    var LDoc := TJsonObject.Parse(LColl.ToJson) as TJsonObject;
    try
      Result := LDoc.A['items'].O[0].ToJSON(True);
    finally
      LDoc.Free;
    end;
  finally
    LColl.Free;
  end;
end;

function ApiItemFromJson(const AJson: string): TApiItem;
begin
  var LColl := TApiCollection.FromJson('{"format":"' + API_FORMAT_2 + '","items":[' + AJson + ']}');
  try
    if LColl.Items.Count = 0 then
    begin
      Exit(TApiItem.Create(nil));
    end;

    Result := LColl.Items[0].Clone;
  finally
    LColl.Free;
  end;
end;

constructor TApiHistory.Create(const AFileName: string);
begin
  inherited Create;
  FFileName := AFileName;
  if FFileName = '' then
  begin
    FFileName := TPath.Combine(TPath.Combine(TPath.Combine(GetEnvironmentVariable('LOCALAPPDATA'), 'Lumi'),
      'ApiClient'), 'history.jsonl');
  end;

  FMaxEntries := 2000;
  FLock := TCriticalSection.Create;
end;

destructor TApiHistory.Destroy;
begin
  FLock.Free;
  inherited;
end;

procedure TApiHistory.Append(const AItem: TApiItem; const AResponse: TApiResponse);
begin
  FLock.Enter;
  var LObj := TJsonObject.Create;
  try
    LObj.S['at'] := DateToISO8601(Now, False);
    LObj.S['method'] := AResponse.Method;
    LObj.S['url'] := ApiMask(AResponse.Url, AResponse.Secrets);
    LObj.I['status'] := AResponse.StatusCode;
    LObj.L['ms'] := AResponse.ElapsedMs;
    if AResponse.Error <> '' then
    begin
      LObj.S['error'] := ApiMask(AResponse.Error, AResponse.Secrets);
    end;

    LObj.S['traceId'] := AResponse.TraceId;
    LObj.S['request'] := ApiMask(ApiItemToJson(AItem, True), AResponse.Secrets);
    if AResponse.IsText then
    begin
      { hidden before it is cut: half a secret at the edge would not be found }
      LObj.S['body'] := Copy(ApiMask(Copy(AResponse.BodyText, 1, PREVIEW_CHARS * 2), AResponse.Secrets), 1,
        PREVIEW_CHARS);
    end;

    ForceDirectories(ExtractFilePath(FFileName));
    TFile.AppendAllText(FFileName, LObj.ToJSON(True) + #10, TUTF8Encoding.Create(False));

    // 가끔 정리 — 덧붙일 때마다 파일 전체를 읽지 않도록 1/50 확률로만.
    if Random(50) = 0 then
    begin
      var LLines := TFile.ReadAllLines(FFileName, TEncoding.UTF8);
      if Length(LLines) > FMaxEntries then
      begin
        TFile.WriteAllLines(FFileName, Copy(LLines, Length(LLines) - FMaxEntries, FMaxEntries),
          TUTF8Encoding.Create(False));
      end;
    end;
  finally
    LObj.Free;
    FLock.Leave;
  end;
end;

function TApiHistory.Recent(ACount: Integer): TArray<TApiHistoryEntry>;
begin
  Result := nil;
  if not TFile.Exists(FFileName) then
  begin
    Exit;
  end;

  var LLines := TFile.ReadAllLines(FFileName, TEncoding.UTF8);
  for var I := High(LLines) downto 0 do
  begin
    if Length(Result) >= ACount then
    begin
      Break;
    end;

    if Trim(LLines[I]) = '' then
    begin
      Continue;
    end;

    try
      var LValue := TJsonObject.Parse(LLines[I]);
      try
        if not (LValue is TJsonObject) then
        begin
          Continue;
        end;

        var LObj := TJsonObject(LValue);
        var LEntry: TApiHistoryEntry;
        LEntry.At := ISO8601ToDate(LObj.S['at'], False);
        LEntry.Method := LObj.S['method'];
        LEntry.Url := LObj.S['url'];
        LEntry.StatusCode := LObj.I['status'];
        LEntry.ElapsedMs := LObj.L['ms'];
        LEntry.Error := LObj.S['error'];
        LEntry.TraceId := LObj.S['traceId'];
        LEntry.RequestJson := LObj.S['request'];
        LEntry.BodyPreview := LObj.S['body'];
        Result := Result + [LEntry];
      finally
        LValue.Free;
      end;
    except
      // 주의: 깨진 줄 하나 때문에 기록 전체를 못 보면 안 된다(쓰다가 끊긴 마지막 줄 등).
      on E: Exception do
      begin
        Continue;
      end;
    end;
  end;
end;

procedure TApiHistory.Clear;
begin
  if TFile.Exists(FFileName) then
  begin
    TFile.Delete(FFileName);
  end;
end;

end.
