// =============================================================================
// System.Manifest - 서버 파일 매니페스트(JSON) 와 로컬 디렉토리를 비교해 변경 목록 산출.
//
// 주 용도: 버전관리/배포 동기화 — 서버가 준 (상대경로, MD5, 크기, 압축크기) 목록과
//   로컬 파일을 비교해 다운로드/갱신이 필요한 파일만 추려낸다.
//
// 성능:
//   - 크기가 다르면 해시 없이 즉시 '변경'으로 판정(불필요한 해시 회피).
//   - 크기가 같은 후보만 System.HashExt 의 TMD5.HashFiles 로 '멀티코어 병렬' 해시 비교.
//   - MD5 는 비보안 변경 감지 용도(서버 매니페스트와 동일 알고리즘 가정).
// =============================================================================
unit System.Manifest;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.HashExt;
{$ENDREGION}

resourcestring
  SManifestJsonArrayFieldMismatch = '매니페스트 JSON 이 배열이 아니거나 ArrayField 가 맞지 않습니다';

type
  /// <summary>매니페스트 한 항목(서버가 알려준 파일 메타).</summary>
  TFileEntry = record
    /// <summary>파일명(베이스 네임).</summary>
    FileName: string;
    /// <summary>매니페스트 루트 기준 상대경로(비교 키).</summary>
    RelPath: string;
    /// <summary>기대 MD5(16진). 대소문자 무시 비교.</summary>
    Md5: string;
    /// <summary>원본 파일 크기(바이트).</summary>
    Size: Int64;
    /// <summary>압축 크기(바이트). 비교에는 쓰지 않고 메타로 보관.</summary>
    CompressedSize: Int64;
  end;

  /// <summary>변경 분류.</summary>
  TChangeKind = (
    ckNew,         // 매니페스트에 있으나 로컬에 없음 → 다운로드 필요
    ckModified,    // 로컬에 있으나 크기/해시 불일치 → 갱신 필요
    ckUnchanged,   // 동일
    ckDeleted      // 로컬에만 있고 매니페스트엔 없음 → 삭제 후보(옵션)
  );

  /// <summary>파일 변경 분류를 영문 문자열로 변환하는 헬퍼.</summary>
  TChangeKindHelper = record helper for TChangeKind
    /// <summary>변경 분류에 따라 New, Modified, Unchanged, Deleted 중 하나를 반환하며, 정의되지 않은 값은 '?'로 표시한다.</summary>
    function ToString: string;
  end;

  /// <summary>비교 결과 한 항목.</summary>
  TFileChange = record
    /// <summary>상대경로.</summary>
    RelPath: string;
    /// <summary>분류.</summary>
    Kind: TChangeKind;
    /// <summary>매니페스트 항목(ckDeleted 면 비어 있음).</summary>
    Remote: TFileEntry;
    /// <summary>로컬 파일 크기(없으면 -1).</summary>
    LocalSize: Int64;
    /// <summary>로컬 MD5(해시를 계산한 경우만 채워짐, 16진).</summary>
    LocalMd5: string;
  end;

  /// <summary>JSON 필드 키 매핑(서버 포맷에 맞게 조정). 기본값은 흔한 영문 키.</summary>
  TManifestKeys = record
    /// <summary>루트가 객체일 때 파일 배열이 담긴 필드명. ''(기본) 이면 루트 자체가 배열.</summary>
    ArrayField: string;
    FileNameKey: string;
    RelPathKey: string;
    Md5Key: string;
    SizeKey: string;
    CompressedSizeKey: string;
    /// <summary>기본 키: name / path / md5 / size / csize, 루트=배열.</summary>
    class function Default: TManifestKeys; static;
  end;

  /// <summary>매니페스트 파싱 + 로컬 비교(병렬).</summary>
  TManifest = class
  public
    /// <summary>기본 키로 JSON 매니페스트를 파싱한다.</summary>
    class function Parse(const AJson: string): TArray<TFileEntry>; overload; static;
    /// <summary>지정한 키 매핑으로 JSON 매니페스트를 파싱한다.</summary>
    /// <exception cref="EArgumentException">JSON 구조가 배열/객체가 아니면 발생</exception>
    class function Parse(const AJson: string; const AKeys: TManifestKeys): TArray<TFileEntry>; overload; static;

    /// <summary>
    ///   매니페스트와 로컬 디렉토리를 비교해 전체 분류 결과를 반환한다.
    ///   크기 불일치는 즉시 ckModified, 크기 일치 파일만 멀티코어로 MD5 비교한다.
    /// </summary>
    /// <param name="AManifest">서버 매니페스트 항목들</param>
    /// <param name="ALocalRoot">상대경로의 기준이 되는 로컬 디렉토리</param>
    /// <param name="ADetectDeleted">true 면 매니페스트에 없는 로컬 전용 파일도 ckDeleted 로 보고</param>
    /// <param name="AWorkers">병렬 해시 워커 수(0=코어 수)</param>
    /// <returns>모든 항목의 분류(ckUnchanged 포함). 변경만 원하면 ChangedOnly 사용</returns>
    /// <remarks>주의: 상대경로가 <paramref name="ALocalRoot"/> 밖을 가리키는 항목(<c>..</c>·드라이브·UNC·뿌리 경로)은
    ///   결과에서 뺀다. 매니페스트는 서버가 주는 값이라, 그대로 두면 받는 쪽이 루트 밖 파일을 읽고 덮어쓴다.</remarks>
    class function Compare(const AManifest: TArray<TFileEntry>; const ALocalRoot: string;
      ADetectDeleted: Boolean = False; AWorkers: Integer = 0): TArray<TFileChange>; static;

    /// <summary>JSON 매니페스트와 로컬 디렉토리를 한 번에 비교(기본 키).</summary>
    class function CompareJson(const AJson, ALocalRoot: string;
      ADetectDeleted: Boolean = False; AWorkers: Integer = 0): TArray<TFileChange>; static;

    /// <summary>변경된 항목(ckNew/ckModified/ckDeleted)만 추려서 반환한다.</summary>
    class function ChangedOnly(const AChanges: TArray<TFileChange>): TArray<TFileChange>; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Generics.Collections,
  System.Json,
  System.Lang;
{$ENDREGION}

{$REGION 'TChangeKindHelper'}

function TChangeKindHelper.ToString: string;
begin
  case Self of
    ckNew:
      begin
        Result := 'New';
      end;
    ckModified:
      begin
        Result := 'Modified';
      end;
    ckUnchanged:
      begin
        Result := 'Unchanged';
      end;
    ckDeleted:
      begin
        Result := 'Deleted';
      end;
  else
    begin
      Result := '?';
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TManifestKeys'}

class function TManifestKeys.Default: TManifestKeys;
begin
  Result.ArrayField := '';
  Result.FileNameKey := 'name';
  Result.RelPathKey := 'path';
  Result.Md5Key := 'md5';
  Result.SizeKey := 'size';
  Result.CompressedSizeKey := 'csize';
end;

{$ENDREGION}

{$REGION 'TManifest'}

// 상대경로를 로컬 구분자로 정규화(슬래시/역슬래시 혼용 흡수, 선행 구분자 제거).
function NormalizeRel(const ARel: string): string;
begin
  Result := ARel.Replace('/', PathDelim).Replace('\', PathDelim);
  while (Result <> '') and (Result[1] = PathDelim) do
  begin
    Delete(Result, 1, 1);
  end;
end;

class function TManifest.Parse(const AJson: string): TArray<TFileEntry>;
begin
  Result := Parse(AJson, TManifestKeys.Default);
end;

class function TManifest.Parse(const AJson: string; const AKeys: TManifestKeys): TArray<TFileEntry>;
begin
  var LRoot := TJsonObject.Parse(AJson);
  try
    var LArr: TJsonArray := nil;
    if LRoot is TJsonArray then
    begin
      LArr := TJsonArray(LRoot);
    end
    else
    if (LRoot is TJsonObject) and (AKeys.ArrayField <> '') then
    begin
      // 주의: A[] 는 없는 키를 만들어 빈 배열을 돌려준다 — 그대로 쓰면 오류 응답(error 키만 든 객체)이 「파일 없음」
      //   매니페스트가 되어 삭제 감지가 로컬 파일을 전부 지울 것으로 보고했다. 키가 배열로 있을 때만 받는다.
      if TJsonObject(LRoot).Contains(AKeys.ArrayField) and
         (TJsonObject(LRoot).Types[AKeys.ArrayField] = jdtArray) then
      begin
        LArr := TJsonObject(LRoot).A[AKeys.ArrayField];
      end;
    end;

    if LArr = nil then
    begin
      raise EArgumentException.Create(SRes(@SManifestJsonArrayFieldMismatch));
    end;

    SetLength(Result, LArr.Count);
    var LCount := 0;
    for var I := 0 to LArr.Count - 1 do
    begin
      { 주의: null·비객체 원소는 건너뛰고 <b>자리도 남기지 않는다</b> — 빈 항목(RelPath '')이 남으면 비교가 그것을
        뿌리 폴더를 가리키는 새 파일로 보았다. }
      if LArr.Types[I] <> jdtObject then
      begin
        Continue;
      end;

      var LObj := LArr.O[I];
      if not Assigned(LObj) then
      begin
        Continue;
      end;

      Result[I].FileName := LObj.S[AKeys.FileNameKey];
      Result[I].RelPath := LObj.S[AKeys.RelPathKey];
      Result[I].Md5 := LObj.S[AKeys.Md5Key];
      Result[I].Size := LObj.L[AKeys.SizeKey];
      Result[I].CompressedSize := LObj.L[AKeys.CompressedSizeKey];

      // 상대경로가 비어 있으면 파일명으로 대체
      if Result[I].RelPath = '' then
      begin
        Result[I].RelPath := Result[I].FileName;
      end;

      if Result[I].RelPath = '' then
      begin
        Continue;
      end;

      Result[LCount] := Result[I];
      Inc(LCount);
    end;

    SetLength(Result, LCount);
  finally
    LRoot.Free;
  end;
end;

{ ARel 이 ARoot(전체 경로) 아래의 상대 경로면 그 전체 경로. 밖을 가리키면 빈 문자열. }
function PathUnderRoot(const ARoot, ARel: string): string;
begin
  { ':' 는 드라이브(C:x)이거나 파일에 딸린 스트림(a.txt:b)이다. }
  if (ARel = '') or (ARel.IndexOf(':') >= 0) or CharInSet(ARel[1], ['\', '/']) then
  begin
    Exit('');
  end;

  var LRoot := IncludeTrailingPathDelimiter(ARoot);
  Result := ExpandFileName(LRoot + ARel);
  if not Result.StartsWith(LRoot, True) then
  begin
    Result := '';
  end;
end;

class function TManifest.Compare(const AManifest: TArray<TFileEntry>; const ALocalRoot: string;
  ADetectDeleted: Boolean; AWorkers: Integer): TArray<TFileChange>;
begin
  var LRootFull := GetCurrentDir;
  if ALocalRoot <> '' then
  begin
    LRootFull := ExpandFileName(ALocalRoot);
  end;

  var LChanges := TList<TFileChange>.Create;
  try
    // 매니페스트 상대경로 집합(삭제 감지 + 빠른 조회용, Windows 대소문자 무시)
    var LSeen := TDictionary<string, Boolean>.Create;
    try
      // 해시가 필요한 후보(크기 일치) 수집
      var LHashPaths := TList<string>.Create;
      var LHashChangeIdx := TList<Integer>.Create;   // LChanges 내 해당 항목 인덱스
      try
        for var I := 0 to High(AManifest) do
        begin
          var LRel := NormalizeRel(AManifest[I].RelPath);
          LSeen.AddOrSetValue(LRel.ToLower, True);

          { 다듬기 전의 경로로 본다 — 결과에 실리는 것도 그것이다. }
          var LLocal := PathUnderRoot(LRootFull, AManifest[I].RelPath);
          if LLocal = '' then
          begin
            Continue;
          end;

          var LChange: TFileChange;
          LChange.RelPath := AManifest[I].RelPath;
          LChange.Remote := AManifest[I];
          LChange.LocalSize := -1;
          LChange.LocalMd5 := '';

          if not TFile.Exists(LLocal) then
          begin
            LChange.Kind := ckNew;
            LChanges.Add(LChange);
            Continue;
          end;

          var LSize := TFile.GetSize(LLocal);
          LChange.LocalSize := LSize;

          if LSize <> AManifest[I].Size then
          begin
            // 크기부터 다르면 해시 없이 변경 확정
            LChange.Kind := ckModified;
            LChanges.Add(LChange);
            Continue;
          end;

          // 크기 동일 → 해시 비교 후보로 등록(분류는 병렬 해시 후 확정)
          LChange.Kind := ckUnchanged;   // 잠정
          LChanges.Add(LChange);
          LHashPaths.Add(LLocal);
          LHashChangeIdx.Add(LChanges.Count - 1);
        end;

        // 크기 일치 후보들을 멀티코어로 한 번에 해시
        if LHashPaths.Count > 0 then
        begin
          var LHexes := TMD5.HashFilesHex(LHashPaths.ToArray, AWorkers);
          for var J := 0 to LHashChangeIdx.Count - 1 do
          begin
            var LIdx := LHashChangeIdx[J];
            var LChg := LChanges[LIdx];
            LChg.LocalMd5 := LHexes[J];
            if SameText(LHexes[J], LChg.Remote.Md5) then
            begin
              LChg.Kind := ckUnchanged;
            end
            else
            begin
              LChg.Kind := ckModified;
            end;

            LChanges[LIdx] := LChg;
          end;
        end;
      finally
        LHashChangeIdx.Free;
        LHashPaths.Free;
      end;

      // 로컬 전용(매니페스트에 없는) 파일 = 삭제 후보
      if ADetectDeleted and TDirectory.Exists(ALocalRoot) then
      begin
        var LFull := TPath.GetFullPath(ALocalRoot);
        for var LFile in TDirectory.GetFiles(ALocalRoot, '*', TSearchOption.soAllDirectories) do
        begin
          var LRel := ExtractRelativePath(IncludeTrailingPathDelimiter(LFull), TPath.GetFullPath(LFile));
          if not LSeen.ContainsKey(NormalizeRel(LRel).ToLower) then
          begin
            var LChange: TFileChange;
            LChange.RelPath := LRel;
            LChange.Kind := ckDeleted;
            LChange.LocalSize := TFile.GetSize(LFile);
            LChange.LocalMd5 := '';
            LChanges.Add(LChange);
          end;
        end;
      end;

      Result := LChanges.ToArray;
    finally
      LSeen.Free;
    end;
  finally
    LChanges.Free;
  end;
end;

class function TManifest.CompareJson(const AJson, ALocalRoot: string;
  ADetectDeleted: Boolean; AWorkers: Integer): TArray<TFileChange>;
begin
  Result := Compare(Parse(AJson), ALocalRoot, ADetectDeleted, AWorkers);
end;

class function TManifest.ChangedOnly(const AChanges: TArray<TFileChange>): TArray<TFileChange>;
begin
  var LList := TList<TFileChange>.Create;
  try
    for var LChg in AChanges do
    begin
      if LChg.Kind <> ckUnchanged then
      begin
        LList.Add(LChg);
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  ManifestResStrings: array[0..0] of TResStringItem;

initialization
  ManifestResStrings[0].Res := @SManifestJsonArrayFieldMismatch; ManifestResStrings[0].Name := 'SManifestJsonArrayFieldMismatch';
  RegisterLangStrings('System.Manifest', ManifestResStrings);

finalization
  UnregisterLangStrings(ManifestResStrings);

end.
