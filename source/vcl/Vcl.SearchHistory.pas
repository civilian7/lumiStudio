/// <summary>
///   검색어 히스토리 저장소. <b>ID 로 공유</b>되는 프로세스 전역 싱글톤입니다.
///
///   같은 <c>Id</c> 를 쓰는 검색 컨트롤은 서로 다른 폼·모듈에 있어도 <b>같은 히스토리를
///   공유</b>합니다. 예를 들어 메인 창의 검색 상자와 팝업 대화상자의 검색 상자에 모두
///   <c>'customer'</c> 를 주면, 한쪽에서 검색한 말이 다른 쪽 자동완성에 바로 나타납니다.
///   반대로 서로 섞이면 안 되는 검색은 Id 를 다르게 주면 됩니다.
/// </summary>
/// <remarks>
///   주의: 스레드 안전합니다. 저장소 자체는 UI 전용이지만, 백그라운드 작업이 검색을 기록하는
///   경우가 흔해 내부 락으로 보호합니다.
///
///   주의: 영속화는 <b>선택</b>입니다. <see cref="TSearchHistory.FileName"/> 을 지정하면
///   변경 시마다 저장하고, 지정하지 않으면 프로세스 수명 동안만 유지됩니다.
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
  /// <summary>Id 하나당 보관할 기본 최대 개수.</summary>
  SC_SEARCH_HISTORY_MAX = 20;

type
  /// <summary>
  ///   Id 별 검색어 히스토리를 보관하는 전역 저장소. <see cref="Instance"/> 로 접근합니다.
  /// </summary>
  TSearchHistory = class
  strict private
    class var FInstance: TSearchHistory;
    class constructor Create;
    class destructor Destroy;
  private
    FLock: TCriticalSection;
    { 파일 쓰기를 한 줄로 세운다 — FLock 밖에서 쓰므로 둘이 같은 파일을 동시에 열면 하나가 실패했다. }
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

    /// <summary>전역 인스턴스. 최초 접근 시 생성되고 프로세스 종료 시 해제됩니다.</summary>
    class property Instance: TSearchHistory read FInstance;

    /// <summary>
    ///   검색어를 기록합니다. 이미 있으면 <b>맨 앞으로 올립니다</b>(최근 사용 순).
    ///   앞뒤 공백은 제거하며, 빈 문자열이나 빈 Id 는 무시합니다.
    /// </summary>
    /// <param name="AId">히스토리 그룹 Id. 같은 Id 끼리 공유됩니다.</param>
    /// <param name="AText">기록할 검색어.</param>
    procedure Add(const AId, AText: string);

    /// <summary>지정 Id 의 히스토리를 최근 순으로 반환합니다. 없으면 빈 배열.</summary>
    /// <param name="AId">히스토리 그룹 Id.</param>
    /// <returns>최근 사용 순 검색어 배열(스냅샷 복사본).</returns>
    function  Items(const AId: string): TArray<string>;

    /// <summary>
    ///   지정 Id 에서 접두어가 일치하는 항목만 최근 순으로 반환합니다(대소문자 무시).
    /// </summary>
    /// <param name="AId">히스토리 그룹 Id.</param>
    /// <param name="APrefix">접두어. 빈 문자열이면 전체를 반환합니다.</param>
    /// <param name="AMax">최대 개수(0 이하면 제한 없음).</param>
    /// <returns>일치 항목 배열.</returns>
    function  &Match(const AId, APrefix: string; AMax: Integer = 0): TArray<string>;

    /// <summary>지정 Id 의 항목 하나를 제거합니다.</summary>
    /// <param name="AId">히스토리 그룹 Id.</param>
    /// <param name="AText">제거할 검색어(대소문자 무시).</param>
    /// <returns>제거했으면 True.</returns>
    function  Remove(const AId, AText: string): Boolean;

    /// <summary>지정 Id 의 히스토리를 모두 비웁니다.</summary>
    /// <param name="AId">히스토리 그룹 Id.</param>
    procedure Clear(const AId: string);

    /// <summary>모든 Id 의 히스토리를 비웁니다.</summary>
    procedure ClearAll;

    /// <summary>
    ///   파일에서 히스토리를 읽어 옵니다. 형식은 <c>Id&lt;TAB&gt;검색어</c> 한 줄에 하나입니다.
    ///   파일이 없으면 아무 일도 하지 않습니다(첫 실행 대응).
    /// </summary>
    /// <param name="AFileName">읽을 파일 경로.</param>
    procedure LoadFromFile(const AFileName: string);

    /// <summary>현재 히스토리를 파일에 저장합니다.</summary>
    /// <param name="AFileName">저장할 파일 경로.</param>
    procedure SaveToFile(const AFileName: string);

    /// <summary>
    ///   자동 저장 파일 경로. 지정하면 즉시 그 파일을 읽어 오고, 이후 변경마다 저장합니다.
    ///   비우면(기본) 프로세스 수명 동안만 메모리에 유지됩니다.
    /// </summary>
    property FileName: string read FFileName write SetFileName;

    /// <summary>Id 하나당 보관할 최대 개수(기본 20). 1 미만이면 1 로 보정합니다.</summary>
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
  FMaxItems := SC_SEARCH_HISTORY_MAX;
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
