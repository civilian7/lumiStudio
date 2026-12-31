// =============================================================================
// System.Manifest - compares a server file manifest (JSON) with a local directory and produces the change list.
//
// Main use: version control and deployment sync: compares the list of (relative path, MD5, size, compressed size)
//   given by the server with local files and picks out only the files needing download or update.
//
// Performance:
//   - A different size is judged 'changed' at once without hashing (avoids unneeded hashing).
//   - Only candidates with equal size are compared by hash, 'multicore parallel' with TMD5.HashFiles of
//     System.HashExt.
//   - MD5 is for non-security change detection (assumes the same algorithm as the server manifest).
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
  /// <summary>One manifest item (file metadata reported by the server).</summary>
  TFileEntry = record
    /// <summary>File name (base name).</summary>
    FileName: string;
    /// <summary>Path relative to the manifest root (comparison key).</summary>
    RelPath: string;
    /// <summary>Expected MD5 (hex). Compared case-insensitively.</summary>
    Md5: string;
    /// <summary>Original file size (bytes).</summary>
    Size: Int64;
    /// <summary>Compressed size (bytes). Not used in comparison; kept as metadata.</summary>
    CompressedSize: Int64;
  end;

  /// <summary>Change classification.</summary>
  TChangeKind = (
    ckNew,         // In the manifest but not local → download needed
    ckModified,    // Local but size or hash differs → update needed
    ckUnchanged,   // Same
    ckDeleted      // Only local, not in the manifest → deletion candidate (option)
  );

  /// <summary>Helper converting a file change classification to an English string.</summary>
  TChangeKindHelper = record helper for TChangeKind
    /// <summary>Returns New, Modified, Unchanged or Deleted by classification; undefined values show as '?'.</summary>
    function ToString: string;
  end;

  /// <summary>One comparison result item.</summary>
  TFileChange = record
    /// <summary>Relative path.</summary>
    RelPath: string;
    /// <summary>Classification.</summary>
    Kind: TChangeKind;
    /// <summary>Manifest item (empty for ckDeleted).</summary>
    Remote: TFileEntry;
    /// <summary>Local file size (-1 if absent).</summary>
    LocalSize: Int64;
    /// <summary>Local MD5 (filled only if the hash was computed, hex).</summary>
    LocalMd5: string;
  end;

  /// <summary>JSON field key mapping (adjust to the server format). Defaults are common English keys.</summary>
  TManifestKeys = record
    /// <summary>Field holding the file array when the root is an object. If '' (default), the root itself is the array.</summary>
    ArrayField: string;
    FileNameKey: string;
    RelPathKey: string;
    Md5Key: string;
    SizeKey: string;
    CompressedSizeKey: string;
    /// <summary>Default keys: name / path / md5 / size / csize, root = array.</summary>
    class function Default: TManifestKeys; static;
  end;

  /// <summary>Manifest parsing + local comparison (parallel).</summary>
  TManifest = class
  public
    /// <summary>Parses a JSON manifest with the default keys.</summary>
    class function Parse(const AJson: string): TArray<TFileEntry>; overload; static;
    /// <summary>Parses a JSON manifest with the given key mapping.</summary>
    /// <exception cref="EArgumentException">Raised if the JSON structure is not an array or object</exception>
    class function Parse(const AJson: string; const AKeys: TManifestKeys): TArray<TFileEntry>; overload; static;

    /// <summary>
    ///   Compares a manifest with a local directory and returns the full classification result.
    ///   A size mismatch is ckModified at once; only files of equal size are MD5-compared on multiple cores.
    /// </summary>
    /// <param name="AManifest">Server manifest items</param>
    /// <param name="ALocalRoot">Local directory that relative paths are based on</param>
    /// <param name="ADetectDeleted">If true, local-only files not in the manifest are also reported as ckDeleted</param>
    /// <param name="AWorkers">Number of parallel hash workers (0 = core count)</param>
    /// <returns>Classification of all items (including ckUnchanged). Use ChangedOnly for changes only</returns>
    /// <remarks>Warning: items whose relative path points outside <paramref name="ALocalRoot"/> (<c>..</c>, drive, UNC,
    ///   root paths) are left out of the result. The manifest is a value given by the server, and left as is, the
    ///   receiver would read and overwrite files outside the root.</remarks>
    class function Compare(const AManifest: TArray<TFileEntry>; const ALocalRoot: string;
      ADetectDeleted: Boolean = False; AWorkers: Integer = 0): TArray<TFileChange>; static;

    /// <summary>Compares a JSON manifest with a local directory in one call (default keys).</summary>
    class function CompareJson(const AJson, ALocalRoot: string;
      ADetectDeleted: Boolean = False; AWorkers: Integer = 0): TArray<TFileChange>; static;

    /// <summary>Returns only changed items (ckNew/ckModified/ckDeleted).</summary>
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
