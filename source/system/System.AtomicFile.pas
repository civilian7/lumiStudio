/// <summary>
///   설정·세션 등 critical 파일을 안전하게 저장하기 위한 atomic write 헬퍼.
///   쓰기 도중 크래시 / 정전 시 기존 파일이 부분 truncate 되어 다음 실행에서
///   로드 실패하는 문제를 방지한다.
///   동작: temp(.tmp) 파일에 먼저 쓰고, MoveFileEx(MOVEFILE_REPLACE_EXISTING)
///   로 원자적 교체. NTFS 에서 OS 가 단일 트랜잭션으로 처리.
/// </summary>
unit System.AtomicFile;

{$WARN SYMBOL_PLATFORM OFF}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.IOUtils,
  System.Classes;
{$ENDREGION}

type
  /// <summary>텍스트와 바이트 배열을 임시 파일에 먼저 쓴 뒤 대상 경로에 원자적으로 저장한다.</summary>
  TAtomicFile = class
  public
    /// <summary>
    ///   TStrings 를 원자적으로 저장 (UTF-8).
    /// </summary>
    class procedure SaveStrings(const APath: string; AStrings: TStrings); static;
    /// <summary>
    ///   바이트 배열을 원자적으로 저장.
    /// </summary>
    class procedure WriteAllBytes(const APath: string; const ABytes: TBytes); static;
    /// <summary>
    ///   UTF-8 텍스트를 원자적으로 저장. 실패 시 기존 파일은 보존된다.
    /// </summary>
    /// <param name="APath">
    ///   최종 경로
    /// </param>
    /// <param name="AContent">
    ///   저장할 텍스트
    /// </param>
    /// <param name="AWriteBOM">
    ///   UTF-8 BOM 포함 여부 (기본 False)
    /// </param>
    class procedure WriteAllText(const APath, AContent: string; AWriteBOM: Boolean = False); static;
    /// <summary>
    ///   큰 파일을 스스로 쓰는 쪽을 위한 임시 파일 경로(대상과 같은 폴더). 다 쓰고 닫은 뒤 ReplaceWith 로 앉힌다.
    /// </summary>
    class function NewTempPath(const APath: string): string; static;
    /// <summary>
    ///   다 쓴 임시 파일을 디스크에 내보낸 뒤 대상 자리에 한 번에 앉힌다. 실패하면 임시 파일을 지우고 예외를 내며,
    ///   기존 파일은 그대로다.
    /// </summary>
    class procedure ReplaceWith(const ATempPath, APath: string); static;
  end;

resourcestring
  SAtomicFileTempDeleteFailed = 'atomic write 실패 후 temp 삭제 실패: %s (%s: %s)';

implementation

{$REGION 'uses'}
uses
  System.Internal.OsApi,
  System.Log,
  System.Lang;
{$ENDREGION}

{ 대상 파일의 상위 디렉터리를 보장한다.
  주의: 디렉터리 부분이 비어 있으면(= 'out.svg' 처럼 현재 디렉터리 기준 상대 파일명) 호출하지
  않는다 — ForceDirectories('') 는 EInOutError('Unable to create directory') 를 던지므로,
  가드가 없으면 완전히 정상적인 상대 경로 저장이 예외로 실패한다. }
procedure EnsureParentDir(const APath: string);
begin
  var LDir := ExtractFilePath(APath);
  if LDir <> '' then
  begin
    ForceDirectories(LDir);
  end;
end;

{ 동시 writer 가 같은 .tmp 를 덮어쓰지 않도록 GUID 기반의 고유 temp 경로 생성 }
function MakeUniqueTempPath(const APath: string): string;
begin
  { 주의: 꼬리는 짧게 — GUID 통째(39자)를 붙이면 대상 경로가 220자 남짓만 돼도 임시 파일이 MAX_PATH 를 넘었다.
    같은 폴더에서만 겹치지 않으면 되므로 GUID 의 앞 8자로 충분하다. }
  Result := APath + '.~' + Copy(TPath.GetGUIDFileName(False), 1, 8) + '.tmp';
end;

{ temp 파일의 데이터를 디스크에 강제로 flush. rename 전에 호출하여 정전/크래시
  시에도 내용이 보장되도록 한다. }
procedure FlushTempFile(const APath: string);
begin
  OsFlushFile(APath);
end;

{ rename 실패 시 temp 정리. 삭제 실패는 치명적이지 않으나 누수 추적을 위해 로깅. }
procedure CleanupTempFile(const APath: string);
begin
  try
    TFile.Delete(APath);
  except
    on E: Exception do
      TLog.Instance.Warn(SRes(@SAtomicFileTempDeleteFailed, [APath, E.ClassName, E.Message]), 'IO');
  end;
end;

{ temp 를 대상 자리로 옮긴다. 실패하면 temp 를 지우고 OS 오류를 낸다.
  주의: <b>잠깐 잡힌 대상은 다시 시도한다.</b> 바이러스 검사기·검색 색인기는 방금 쓰인 파일을
  지우기 공유(FILE_SHARE_DELETE) 없이 연다 — 그동안 교체는 ERROR_ACCESS_DENIED(5)나
  ERROR_SHARING_VIOLATION(32)으로 실패한다. 같은 파일을 연달아 저장하면 약 600 번에 한 번
  나는 일이고, 사용자에게는 까닭 없는 「저장하지 못했습니다」로 보인다.
  기다림은 모두 1 초 남짓이다 — 진짜 권한 문제(읽기 전용 파일)는 그만큼 늦게 같은 오류를 낸다. }
procedure ReplaceTarget(const ATmp, APath: string);
const
  RETRY_DELAYS_MS: array[0..6] of Cardinal = (
    10,
    20,
    40,
    80,
    160,
    320,
    400
  );
begin
  { 주의: 대상이 이미 있으면 그 보안 설정·소유자·대체 데이터 스트림을 지키며 바꿔 끼운다(OsReplaceFile) — 임시 파일을
    그대로 앉히면 ProgramData 설정에 준 「Users: 수정」 권한이 첫 저장 뒤 없어졌다. }
  var LAttempt := 0;
  var LErr: Cardinal;

  while not OsReplaceFile(ATmp, APath, LErr) do
  begin
    if not OsIsBusyError(LErr) or (LAttempt > High(RETRY_DELAYS_MS)) then
    begin
      CleanupTempFile(ATmp);

      RaiseLastOSError(LErr);
    end;

    Sleep(RETRY_DELAYS_MS[LAttempt]);
    Inc(LAttempt);
  end;
end;

{$REGION 'TAtomicFile'}

class function TAtomicFile.NewTempPath(const APath: string): string;
begin
  Result := MakeUniqueTempPath(APath);
end;

class procedure TAtomicFile.ReplaceWith(const ATempPath, APath: string);
begin
  FlushTempFile(ATempPath);
  ReplaceTarget(ATempPath, APath);
end;

class procedure TAtomicFile.SaveStrings(const APath: string; AStrings: TStrings);
begin
  if (APath = '') or (AStrings = nil) then
    Exit;

  EnsureParentDir(APath);

  var LTmp := MakeUniqueTempPath(APath);
  try
    AStrings.SaveToFile(LTmp, TEncoding.UTF8);

    { rename 전에 디스크로 flush — 정전/크래시 시에도 내용 보장 }
    FlushTempFile(LTmp);
  except
    { write 실패 시 .tmp 누수 방지 후 원본 예외 재발생 }
    CleanupTempFile(LTmp);

    raise;
  end;

  ReplaceTarget(LTmp, APath);
end;

class procedure TAtomicFile.WriteAllBytes(const APath: string; const ABytes: TBytes);
begin
  if APath = '' then
    Exit;

  EnsureParentDir(APath);

  var LTmp := MakeUniqueTempPath(APath);
  try
    TFile.WriteAllBytes(LTmp, ABytes);

    { rename 전에 디스크로 flush — 정전/크래시 시에도 내용 보장 }
    FlushTempFile(LTmp);
  except
    { write 실패 시 .tmp 누수 방지 후 원본 예외 재발생 }
    CleanupTempFile(LTmp);

    raise;
  end;

  ReplaceTarget(LTmp, APath);
end;

class procedure TAtomicFile.WriteAllText(const APath, AContent: string; AWriteBOM: Boolean);
begin
  if APath = '' then
    Exit;

  EnsureParentDir(APath);

  var LTmp := MakeUniqueTempPath(APath);
  var LEnc: TEncoding;

  if AWriteBOM then
    LEnc := TEncoding.UTF8
  else
    LEnc := TUTF8Encoding.Create(False); { BOM 없는 UTF-8 }

  try
    try
      TFile.WriteAllText(LTmp, AContent, LEnc);
    finally
      if not AWriteBOM then
        LEnc.Free;
    end;

    { rename 전에 디스크로 flush — 정전/크래시 시에도 내용 보장 }
    FlushTempFile(LTmp);
  except
    { write 실패 시 .tmp 누수 방지 후 원본 예외 재발생 }
    CleanupTempFile(LTmp);

    raise;
  end;

  { 한 번에 바꿔 끼운다(NTFS 는 단일 트랜잭션). 실패해도 기존 파일은 손상되지 않는다. }
  ReplaceTarget(LTmp, APath);
end;

{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  AtomicFileResStrings: array[0..0] of TResStringItem;

initialization
  AtomicFileResStrings[0].Res := @SAtomicFileTempDeleteFailed; AtomicFileResStrings[0].Name := 'SAtomicFileTempDeleteFailed';
  RegisterLangStrings('System.AtomicFile', AtomicFileResStrings);

finalization
  UnregisterLangStrings(AtomicFileResStrings);

end.
