/// <summary>
///   Search term history store: a process-wide singleton shared by ID.
///
///   Search controls using the same <c>Id</c> share the same history even on different forms or modules.
///   For example, give the main window's search box and a popup dialog's search box both <c>'customer'</c>, and a
///   term searched on one side shows at once in the other's autocomplete. Searches that must not mix get different
///   Ids.
/// </summary>
/// <remarks>
///   Warning: thread safe. The store itself is UI only, but background work often records searches, so it is
///   protected by an internal lock.
///
///   Warning: persistence is optional. If <see cref="TSearchHistory.FileName"/> is set it saves on every
///   change; if not, it is kept only for the process lifetime.
/// </remarks>
unit Vcl.SearchHistory;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections;
{$ENDREGION}

const
  /// <summary>Default maximum number kept per Id.</summary>
  SEARCH_HISTORY_MAX = 20;

type
  /// <summary>
  ///   Global store of search term histories per Id. Access through <see cref="Instance"/>.
  /// </summary>
  TSearchHistory = class
  strict private
    class var FInstance: TSearchHistory;
    class constructor Create;
    class destructor Destroy;
  private
    FLock: TCriticalSection;
    { Serializes file writes: they happen outside FLock, so two opening the same file at once made one fail. }
    FSaveLock: TCriticalSection;
    FMap: TObjectDictionary<string, TStringList>;
    FMaxItems: Integer;
    FFileName: string;

    function  EnsureList(const AId: string): TStringList;
    procedure SaveIfNeeded;
    procedure SetFileName(const AValue: string);
    procedure SetMaxItems(const AValue: Integer);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Global instance. Created on first access and freed at process exit.</summary>
    class property Instance: TSearchHistory read FInstance;

    /// <summary>
    ///   Records a search term. If it already exists it is moved to the front (most recently used order).
    ///   Leading and trailing spaces are removed; empty strings and empty Ids are ignored.
    /// </summary>
    /// <param name="AId">History group Id, shared by the same Id.</param>
    /// <param name="AText">Term to record.</param>
    procedure Add(const AId, AText: string);

    /// <summary>Returns the history of the given Id, most recent first. Empty array if none.</summary>
    /// <param name="AId">History group Id.</param>
    /// <returns>Terms in most recently used order (snapshot copy).</returns>
    function  Items(const AId: string): TArray<string>;

    /// <summary>
    ///   Returns only the entries of the given Id whose prefix matches, most recent first (case-insensitive).
    /// </summary>
    /// <param name="AId">History group Id.</param>
    /// <param name="APrefix">Prefix. Empty string returns all.</param>
    /// <param name="AMax">Maximum count (no limit if 0 or less).</param>
    /// <returns>Matching entries.</returns>
    function  &Match(const AId, APrefix: string; AMax: Integer = 0): TArray<string>;

    /// <summary>Removes one entry of the given Id.</summary>
    /// <param name="AId">History group Id.</param>
    /// <param name="AText">Term to remove (case-insensitive).</param>
    /// <returns>True if removed.</returns>
    function  Remove(const AId, AText: string): Boolean;

    /// <summary>Empties the history of the given Id.</summary>
    /// <param name="AId">History group Id.</param>
    procedure Clear(const AId: string);

    /// <summary>Empties the history of every Id.</summary>
    procedure ClearAll;

    /// <summary>
    ///   Reads history from a file. The format is one <c>Id&lt;TAB&gt;term</c> per line.
    ///   Does nothing if the file does not exist (handles first run).
    /// </summary>
    /// <param name="AFileName">File path to read.</param>
    procedure LoadFromFile(const AFileName: string);

    /// <summary>Saves the current history to a file.</summary>
    /// <param name="AFileName">File path to save to.</param>
    procedure SaveToFile(const AFileName: string);

    /// <summary>
    ///   Automatic save file path. Setting it reads that file at once and saves on every later change.
    ///   If empty (default), kept in memory only for the process lifetime.
    /// </summary>
    property FileName: string read FFileName write SetFileName;

    /// <summary>Maximum number kept per Id (default 20). Corrected to 1 if less than 1.</summary>
    property MaxItems: Integer read FMaxItems write SetMaxItems;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.AtomicFile;
{$ENDREGION}

{$REGION 'TSearchHistory'}
class constructor TSearchHistory.Create;
begin
  FInstance := TSearchHistory.Create;
end;

class destructor TSearchHistory.Destroy;
begin
  FreeAndNil(FInstance);
end;

constructor TSearchHistory.Create;
begin
  inherited Create;

  FLock := TCriticalSection.Create;
  FSaveLock := TCriticalSection.Create;
  FMap := TObjectDictionary<string, TStringList>.Create([doOwnsValues]);
  FMaxItems := SEARCH_HISTORY_MAX;
end;

destructor TSearchHistory.Destroy;
begin
  FreeAndNil(FMap);
  FreeAndNil(FSaveLock);
  FreeAndNil(FLock);

  inherited;
end;

procedure TSearchHistory.Add(const AId, AText: string);
begin
  { 주의: 줄바꿈·탭은 공백으로 바꾼다 — 파일이 「Id 탭 글」 한 줄씩이라, 여러 줄을 붙여 넣은 검색어는 다시 읽을 때
    첫 줄만 남고 나머지가 버려졌다. }
  var LText := AText;
  for var I := 1 to Length(LText) do
  begin
    if LText[I] < ' ' then
    begin
      LText[I] := ' ';
    end;
  end;

  LText := LText.Trim;
  if (AId = '') or (LText = '') then
  begin
    Exit;
  end;

  FLock.Enter;
  try
    var LList := EnsureList(AId);

    // 이미 있으면 위치만 옮긴다 — 최근 사용 순이므로 중복을 남기지 않는다.
    var LIndex := LList.IndexOf(LText);
    if LIndex >= 0 then
    begin
      LList.Delete(LIndex);
    end;

    LList.Insert(0, LText);

    while LList.Count > FMaxItems do
    begin
      LList.Delete(LList.Count - 1);
    end;
  finally
    FLock.Leave;
  end;

  SaveIfNeeded;
end;

procedure TSearchHistory.Clear(const AId: string);
begin
  FLock.Enter;
  try
    var LList: TStringList := nil;
    if FMap.TryGetValue(AId, LList) then
    begin
      LList.Clear;
    end;
  finally
    FLock.Leave;
  end;

  SaveIfNeeded;
end;

procedure TSearchHistory.ClearAll;
begin
  FLock.Enter;
  try
    FMap.Clear;
  finally
    FLock.Leave;
  end;

  SaveIfNeeded;
end;

function TSearchHistory.EnsureList(const AId: string): TStringList;
begin
  // 호출측이 락을 잡은 상태여야 한다.
  if not FMap.TryGetValue(AId, Result) then
  begin
    Result := TStringList.Create;
    Result.CaseSensitive := False;   // IndexOf 가 대소문자를 무시해 중복이 쌓이지 않게 한다
    FMap.Add(AId, Result);
  end;
end;

function TSearchHistory.Items(const AId: string): TArray<string>;
begin
  FLock.Enter;
  try
    var LList: TStringList := nil;
    if not FMap.TryGetValue(AId, LList) then
    begin
      Exit(nil);
    end;

    SetLength(Result, LList.Count);
    for var I := 0 to LList.Count - 1 do
    begin
      Result[I] := LList[I];
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TSearchHistory.LoadFromFile(const AFileName: string);
begin
  if not TFile.Exists(AFileName) then
  begin
    Exit;   // 첫 실행 — 비어 있는 것이 정상이다
  end;

  var LLines := TStringList.Create;
  try
    LLines.LoadFromFile(AFileName, TEncoding.UTF8);

    FLock.Enter;
    try
      FMap.Clear;

      // 파일은 최근 순으로 저장돼 있으므로 읽은 순서를 그대로 유지한다(Add 로 넣으면 뒤집힌다).
      for var LLine in LLines do
      begin
        var LTab := LLine.IndexOf(#9);
        if LTab <= 0 then
        begin
          Continue;   // Id 가 없는 줄은 버린다(구버전·손상 파일 방어)
        end;

        var LId := LLine.Substring(0, LTab);
        var LText := LLine.Substring(LTab + 1).Trim;
        if (LId = '') or (LText = '') then
        begin
          Continue;
        end;

        var LList := EnsureList(LId);
        if (LList.Count < FMaxItems) and (LList.IndexOf(LText) < 0) then
        begin
          LList.Add(LText);
        end;
      end;
    finally
      FLock.Leave;
    end;
  finally
    LLines.Free;
  end;
end;

function TSearchHistory.Match(const AId, APrefix: string; AMax: Integer): TArray<string>;
begin
  Result := nil;

  var LAll := Items(AId);
  if Length(LAll) = 0 then
  begin
    Exit;
  end;

  var LPrefix := APrefix.Trim;
  for var LText in LAll do
  begin
    // 접두어가 비면 전체. 자기 자신과 똑같은 항목은 제안할 이유가 없어 제외한다.
    if (LPrefix <> '') and (not LText.ToLower.StartsWith(LPrefix.ToLower) or SameText(LText, LPrefix)) then
    begin
      Continue;
    end;

    Result := Result + [LText];
    if (AMax > 0) and (Length(Result) >= AMax) then
    begin
      Exit;
    end;
  end;
end;

function TSearchHistory.Remove(const AId, AText: string): Boolean;
begin
  Result := False;

  FLock.Enter;
  try
    var LList: TStringList := nil;
    if not FMap.TryGetValue(AId, LList) then
    begin
      Exit;
    end;

    var LIndex := LList.IndexOf(AText);
    if LIndex < 0 then
    begin
      Exit;
    end;

    LList.Delete(LIndex);
    Result := True;
  finally
    FLock.Leave;
  end;

  if Result then
  begin
    SaveIfNeeded;
  end;
end;

procedure TSearchHistory.SaveIfNeeded;
begin
  { 주의: 쓰기는 FSaveLock 안에서 한다 — Add 는 작업 스레드에서도 불리는데, 둘이 같은 파일을 동시에 쓰면 하나가
    「파일 사용 중」으로 실패해 아래 처리로 저장이 세션 내내 꺼졌고, 늦게 끝난 옛 스냅숏이 새 항목을 덮었다. }
  FSaveLock.Enter;
  try
    var LFileName := FFileName;
    if LFileName = '' then
    begin
      Exit;
    end;

    // 저장 실패로 앱을 죽이지 않는다 — 히스토리는 편의 기능이다. 다만 조용히 삼키지는 않는다.
    try
      SaveToFile(LFileName);
    except
      on E: Exception do
      begin
        // 로거를 끌어오면 System.Log 의존이 생기므로 여기서는 파일명을 끄고 재시도를 막는다.
        // (권한 없는 경로를 지정한 경우 매 입력마다 예외가 나는 것을 방지)
        FFileName := '';
      end;
    end;
  finally
    FSaveLock.Leave;
  end;
end;

procedure TSearchHistory.SaveToFile(const AFileName: string);
begin
  var LLines := TStringList.Create;
  try
    FLock.Enter;
    try
      for var LPair in FMap do
      begin
        for var LText in LPair.Value do
        begin
          LLines.Add(LPair.Key + #9 + LText);
        end;
      end;
    finally
      FLock.Leave;
    end;

    // 임시 파일에 쓰고 바꿔 끼운다 — 쓰는 도중 꺼져도 옛 기록이 남는다(폴더도 만든다).
    TAtomicFile.SaveStrings(AFileName, LLines);
  finally
    LLines.Free;
  end;
end;

procedure TSearchHistory.SetFileName(const AValue: string);
begin
  if FFileName = AValue then
  begin
    Exit;
  end;

  FFileName := AValue;

  if FFileName = '' then
  begin
    Exit;
  end;

  { 주의: 파일을 정하기 전에 쌓인 기록은 잃지 않는다 — LoadFromFile 은 메모리를 갈아 끼우므로, 로그인 뒤 사용자별
    경로를 정하는 앱에서는 그 전 검색이 사라졌다. 지금 기록을 최근 쪽에 다시 얹는다.
    주의: 읽기 실패(다른 인스턴스가 쓰는 중 등)는 속성 대입 밖으로 내보내지 않는다 — FormCreate 가 죽는다. }
  var LCurrent := TDictionary<string, TArray<string>>.Create;
  try
    FLock.Enter;
    try
      for var LPair in FMap do
      begin
        LCurrent.Add(LPair.Key, LPair.Value.ToStringArray);
      end;
    finally
      FLock.Leave;
    end;

    try
      LoadFromFile(FFileName);
    except
      on E: Exception do
      begin
        Exit;
      end;
    end;

    if LCurrent.Count = 0 then
    begin
      Exit;
    end;

    FLock.Enter;
    try
      for var LPair in LCurrent do
      begin
        var LList := EnsureList(LPair.Key);
        for var I := High(LPair.Value) downto 0 do
        begin
          var LIndex := LList.IndexOf(LPair.Value[I]);
          if LIndex >= 0 then
          begin
            LList.Delete(LIndex);
          end;

          LList.Insert(0, LPair.Value[I]);
        end;

        while LList.Count > FMaxItems do
        begin
          LList.Delete(LList.Count - 1);
        end;
      end;
    finally
      FLock.Leave;
    end;
  finally
    LCurrent.Free;
  end;

  SaveIfNeeded;
end;

procedure TSearchHistory.SetMaxItems(const AValue: Integer);
begin
  var LValue := AValue;
  if LValue < 1 then
  begin
    LValue := 1;   // 0 이면 무한 삭제 루프가 되므로 반드시 보정한다
  end;

  if FMaxItems = LValue then
  begin
    Exit;
  end;

  FMaxItems := LValue;

  FLock.Enter;
  try
    for var LPair in FMap do
    begin
      while LPair.Value.Count > FMaxItems do
      begin
        LPair.Value.Delete(LPair.Value.Count - 1);
      end;
    end;
  finally
    FLock.Leave;
  end;

  SaveIfNeeded;
end;
{$ENDREGION}

end.
