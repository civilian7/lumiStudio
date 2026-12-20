/// <summary>
///   Excel 양방향 머지 (elmTwoWay) 의 base 스냅샷 저장/로드.
///   마지막 머지 시점의 행 집합을 PK 별 dict 로 보관하여, 다음 머지 시 3-way diff 의
///   'base' 측에 사용. 위치: %LOCALAPPDATA%\&lt;AppName&gt;\userdata\excel-snapshots\.
///   포맷: <link_id>_<sheet_name>_<ts>.json (ts=Unix sec). 마지막 N=5 보존.
///   새 base 저장 시 오래된 것은 자동 폐기.
///   gzip XLSX 스냅샷은 후속 — JSON 만으로 PK+컬럼값 보관이면 충분 (Excel 자체 보존은 사용자
///   책임). diff 가 데이터만 비교하므로 XLSX 자체 보관 불필요.
/// </summary>
unit Data.Excel.Snapshot;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Data.Excel.Merge;
{$ENDREGION}

type
  /// <summary>엑셀 동기화 스냅샷을 파일로 보관·조회·정리한다. 보통 ExcelSnapshotMgr 로 얻는다.</summary>
  TExcelSnapshotMgr = class
  strict private
    class var FInstance: TExcelSnapshotMgr;

    class constructor Create;
    class destructor Destroy;
  private
    FRoot: string;

    function SnapshotsDir: string;
    function FileFor(ALinkId: Integer; const ASheetName: string; ATs: Int64): string;
    function MakeFileName(ALinkId: Integer; const ASheetName: string; ATs: Int64): string;
  public
    /// <summary>
    ///   가장 최근 스냅샷을 로드. 없으면 nil 반환 (호출자가 빈 dict 처리).
    /// </summary>
    function LoadLatest(ALinkId: Integer; const ASheetName: string): TObjectDictionary<string, TMergeRow>;
    /// <summary>
    ///   현재 행 집합을 base 로 저장. 마지막 N=5 만 보존, 오래된 것은 폐기.
    /// </summary>
    procedure Save(ALinkId: Integer; const ASheetName, APKColumn: string; const AColumns: TArray<string>; const ARows: TObjectDictionary<string, TMergeRow>);
    /// <summary>
    ///   특정 링크의 모든 스냅샷 삭제 (링크 삭제 시 호출).
    /// </summary>
    procedure Purge(ALinkId: Integer);

    /// <summary>프로세스 공용 인스턴스다. 클래스 생성자에서 만들고 클래스 소멸자에서 해제한다.</summary>
    class property Instance: TExcelSnapshotMgr read FInstance;
  end;

/// <summary>공용 스냅샷 관리자를 돌려준다.</summary>
function ExcelSnapshotMgr: TExcelSnapshotMgr; inline;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Types,
  System.DateUtils,
  System.Generics.Defaults,
  Winapi.ShlObj,
  Winapi.Windows,
  System.Global,
  System.Json;
{$ENDREGION}

const
  CMaxKeep = 5;

function ExcelSnapshotMgr: TExcelSnapshotMgr;
begin
  Result := TExcelSnapshotMgr.Instance;
end;

{$REGION 'TExcelSnapshotMgr'}
class constructor TExcelSnapshotMgr.Create;
begin
  FInstance := TExcelSnapshotMgr.Create;
end;

class destructor TExcelSnapshotMgr.Destroy;
begin
  FreeAndNil(FInstance);
end;

function TExcelSnapshotMgr.SnapshotsDir: string;
var
  LBuf: array[0..MAX_PATH] of WideChar;
begin
  if FRoot = '' then
  begin
    if SHGetFolderPath(0, CSIDL_LOCAL_APPDATA, 0, 0, @LBuf[0]) = S_OK then
      { 주의: 앱 이름은 TGlobal.Path.AppName 에서 딴다 — 한 앱의 이름을 박으면 어느 앱이든
        그 폴더에 섞인다. }
      FRoot := IncludeTrailingPathDelimiter(LBuf) + TGlobal.Path.AppName + '\userdata\excel-snapshots'
    else
      FRoot := IncludeTrailingPathDelimiter(GetCurrentDir) + 'excel-snapshots';
  end;
  Result := FRoot;
  ForceDirectories(Result);
end;

function TExcelSnapshotMgr.MakeFileName(ALinkId: Integer; const ASheetName: string; ATs: Int64): string;
var
  LSafe: string;
begin
  { 시트 이름은 파일명에 안전하지 않은 문자가 있을 수 있으니 정리. }
  LSafe := ASheetName;
  for var I := 1 to Length(LSafe) do
    if CharInSet(LSafe[I], ['<', '>', ':', '"', '/', '\', '|', '?', '*']) then
      LSafe[I] := '_';

  Result := Format('%d_%s_%d.json', [ALinkId, LSafe, ATs]);
end;

function TExcelSnapshotMgr.FileFor(ALinkId: Integer; const ASheetName: string; ATs: Int64): string;
begin
  Result := TPath.Combine(SnapshotsDir, MakeFileName(ALinkId, ASheetName, ATs));
end;

function TExcelSnapshotMgr.LoadLatest(ALinkId: Integer; const ASheetName: string): TObjectDictionary<string, TMergeRow>;
var
  LFiles: TStringDynArray;
  LLatest: string;
  LLatestTs: Int64;
  LJson: TJsonObject;
  LRowsArr: TJsonArray;
  LRow: TMergeRow;
  LRowObj: TJsonObject;
  LName: string;
  LTs: Int64;
  LParts: TArray<string>;
  LSafe: string;
begin
  Result := nil;
  LSafe := ASheetName;
  for var I := 1 to Length(LSafe) do
    if CharInSet(LSafe[I], ['<', '>', ':', '"', '/', '\', '|', '?', '*']) then
      LSafe[I] := '_';

  LFiles := TDirectory.GetFiles(SnapshotsDir, Format('%d_%s_*.json', [ALinkId, LSafe]));
  if Length(LFiles) = 0 then
    Exit;

  LLatest := '';
  LLatestTs := 0;
  for var LF in LFiles do
  begin
    LName := TPath.GetFileNameWithoutExtension(LF);
    LParts := LName.Split(['_']);
    if Length(LParts) < 3 then
      Continue;

    LTs := StrToInt64Def(LParts[High(LParts)], 0);
    if LTs > LLatestTs then
    begin
      LLatestTs := LTs;
      LLatest := LF;
    end;
  end;

  if LLatest = '' then
    Exit;

  Result := TObjectDictionary<string, TMergeRow>.Create([doOwnsValues]);
  try
    LJson := TJsonObject.Parse(TFile.ReadAllText(LLatest, TEncoding.UTF8)) as TJsonObject;
    try
      LRowsArr := LJson.A['rows'];
      if LRowsArr <> nil then
      begin
        for var I := 0 to LRowsArr.Count - 1 do
        begin
          LRowObj := LRowsArr.O[I];
          if LRowObj = nil then
            Continue;

          LRow := TMergeRow.Create;
          var LPK := LRowObj.S['__pk'];
          { __pk 외 모든 키를 컬럼값으로 보관. JsonDataObjects TJsonObject 는
            Names[i] 인덱스 접근만 지원 (iterable 아님). }
          for var LNi := 0 to LRowObj.Count - 1 do
          begin
            var LKey := LRowObj.Names[LNi];
            if LKey <> '__pk' then
              LRow.Add(LKey, LRowObj.S[LKey]);
          end;

          if LPK <> '' then
            Result.AddOrSetValue(LPK, LRow)
          else
            LRow.Free;
        end;
      end;
    finally
      LJson.Free;
    end;
  except
    FreeAndNil(Result);
  end;
end;

procedure TExcelSnapshotMgr.Save(ALinkId: Integer; const ASheetName, APKColumn: string; const AColumns: TArray<string>; const ARows: TObjectDictionary<string, TMergeRow>);
var
  LJson: TJsonObject;
  LRowsArr: TJsonArray;
  LRowObj: TJsonObject;
  LTs: Int64;
  LFile: string;
  LFiles: TStringDynArray;
  LSafe: string;
begin
  if ARows = nil then
    Exit;

  LSafe := ASheetName;
  for var I := 1 to Length(LSafe) do
    if CharInSet(LSafe[I], ['<', '>', ':', '"', '/', '\', '|', '?', '*']) then
      LSafe[I] := '_';

  LTs := DateTimeToUnix(Now);
  LFile := FileFor(ALinkId, ASheetName, LTs);

  LJson := TJsonObject.Create;
  try
    LJson.S['sheet'] := ASheetName;
    LJson.S['pkColumn'] := APKColumn;
    LJson.I['ts'] := LTs;
    var LColsArr := LJson.A['columns'];
    for var LC in AColumns do
      LColsArr.Add(LC);

    LRowsArr := LJson.A['rows'];
    for var LPK in ARows.Keys do
    begin
      LRowObj := LRowsArr.AddObject;
      LRowObj.S['__pk'] := LPK;
      for var LKey in ARows[LPK].Keys do
        LRowObj.S[LKey] := ARows[LPK].Items[LKey];
    end;

    TFile.WriteAllText(LFile, LJson.ToJSON(False), TEncoding.UTF8);
  finally
    LJson.Free;
  end;

  { 오래된 스냅샷 정리 — 최신 N=5 만 보존. }
  LFiles := TDirectory.GetFiles(SnapshotsDir, Format('%d_%s_*.json', [ALinkId, LSafe]));
  if Length(LFiles) > CMaxKeep then
  begin
    var LSorted := TList<string>.Create;
    try
      for var LF in LFiles do
      begin
        LSorted.Add(LF);
      end;

      LSorted.Sort(TComparer<string>.Construct(
        function(const A, B: string): Integer
        var
          LAName: string;
          LBName: string;
          LAParts: TArray<string>;
          LBParts: TArray<string>;
          LATs: Int64;
          LBTs: Int64;
        begin
          LAName := TPath.GetFileNameWithoutExtension(A);
          LBName := TPath.GetFileNameWithoutExtension(B);
          LAParts := LAName.Split(['_']);
          LBParts := LBName.Split(['_']);
          LATs := 0; LBTs := 0;
          if Length(LAParts) > 0 then
            LATs := StrToInt64Def(LAParts[High(LAParts)], 0);

          if Length(LBParts) > 0 then
            LBTs := StrToInt64Def(LBParts[High(LBParts)], 0);

          if LATs < LBTs then
            Result := -1
          else
          if LATs > LBTs then
            Result := 1
          else
            Result := 0;
        end)
      );

      { 가장 오래된 것부터 (Length - CMaxKeep) 개 삭제. }
      for var I := 0 to LSorted.Count - CMaxKeep - 1 do
      begin
        try
          TFile.Delete(LSorted[I]);
        except
        end;
      end;
    finally
      LSorted.Free;
    end;
  end;
end;

procedure TExcelSnapshotMgr.Purge(ALinkId: Integer);
begin
  var LFiles := TDirectory.GetFiles(SnapshotsDir, Format('%d_*.json', [ALinkId]));
  for var LF in LFiles do
  begin
    try
      TFile.Delete(LF);
    except
    end;
  end;
end;

{$ENDREGION}

end.
