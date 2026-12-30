/// <summary>
///   lumi-api send history — keeps request snapshots and response summaries only locally as JSON Lines (not put
///   into git).
/// </summary>
/// <remarks>
///   <para>The default location is <c>%LOCALAPPDATA%\Lumi\ApiClient\history.jsonl</c>. One line is one sent
///   request.</para>
///   <para>Warning: authentication headers are not kept, and secret values in addresses, errors and bodies are
///   hidden — so that the history file does not become a copy of tokens.
///   The body preview is only the first 4,096 characters.</para>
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
  /// <summary>One history line.</summary>
  TApiHistoryEntry = record
    At: TDateTime;
    Method: string;
    Url: string;
    StatusCode: Integer;
    ElapsedMs: Int64;
    Error: string;
    TraceId: string;
    /// <summary>Request JSON for resending (the original before variables are resolved).</summary>
    RequestJson: string;
    /// <summary>First part of the response body.</summary>
    BodyPreview: string;
  end;

  /// <summary>History file.</summary>
  TApiHistory = class
  strict private
    FFileName: string;
    FMaxEntries: Integer;
    { several requests under way end in their own threads }
    FLock: TCriticalSection;
  public
    /// <param name="AFileName">If empty, the default location.</param>
    constructor Create(const AFileName: string = '');
    destructor Destroy; override;
    /// <summary>Appends one line. The original request is kept with authentication information erased.</summary>
    procedure Append(const AItem: TApiItem; const AResponse: TApiResponse);
    /// <summary><c>ACount</c> items from the most recent.</summary>
    function Recent(ACount: Integer = 200): TArray<TApiHistoryEntry>;
    /// <summary>Empties the history.</summary>
    procedure Clear;
    /// <summary>History file location.</summary>
    property FileName: string read FFileName write FFileName;
    /// <summary>Beyond this number, the oldest are discarded first (tidied occasionally when appending). Default
/// 2000.</summary>
    property MaxEntries: Integer read FMaxEntries write FMaxEntries;
  end;

/// <summary>One request as JSON (the same form as a collection item). With <c>AStripSecrets</c>, erases
/// authentication and Authorization.</summary>
function ApiItemToJson(const AItem: TApiItem; AStripSecrets: Boolean): string;

/// <summary>The reverse of <c>ApiItemToJson</c>. The caller frees it.</summary>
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
