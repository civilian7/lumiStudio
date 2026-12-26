unit System.IOUtilsExt;

interface

uses
  SysUtils,
  Classes,
  RtlConsts,
  Masks,
  System.IOUtils,
  System.Internal.OsApi,

  System.DateUtilsExt,
  System.Utils;

type
  // TFastFileStream 제거: 표준 System.Classes.TBufferedFileStream 사용 (버퍼링 파일 스트림)
  TFastFileStream = TBufferedFileStream;

  /// <summary>파일을 열거나 복사하고 파일 크기와 시각 정보를 조회하거나 설정하는 기능을 제공한다.</summary>
  TFileUtils = class
  public
    /// <summary>파일을 새로 만들거나 기존 내용을 비우고 버퍼링 스트림을 반환한다.</summary>
    /// <remarks>새 파일에 필요한 상위 디렉터리를 함께 만든다.</remarks>
    class function OpenCreate(const AFileName: string): TFileStream; static;
    /// <summary>다른 읽기와 쓰기 접근을 허용하면서 파일을 읽기 전용 버퍼링 스트림으로 연다.</summary>
    class function OpenRead(const AFileName: string): TFileStream; static;
    /// <summary>기존 내용을 보존한 채 읽기·쓰기용 버퍼링 스트림으로 열거나, 파일이 없으면 상위 디렉터리와 함께 생성한다.</summary>
    /// <remarks>기존 파일을 열 때 다른 쓰기 접근을 차단한다.</remarks>
    class function OpenWrite(const AFileName: string): TFileStream; static;
    /// <summary>GUID를 이름으로 사용하는 임시 파일을 만들고 해제 시 파일 삭제를 시도하는 스트림을 반환한다.</summary>
    /// <param name="ATempPath">임시 파일을 만들 디렉터리다. 빈 문자열이면 실행 파일이 있는 디렉터리 아래의 temp를 사용한다.</param>
    class function CreateTempFile(const ATempPath: string = ''): TFileStream; static;

    /// <summary>파일 전체를 바이트 배열로 읽어 반환한다. 파일이 없으면 nil을 반환한다.</summary>
    class function ReadAllBytes(const AFileName: string): TBytes; static;
    /// <summary>파일 전체를 문자열로 읽고 사용한 인코딩의 BOM이 있으면 제거한다. 파일이 없으면 빈 문자열을 반환한다.</summary>
    /// <param name="AEncoding">읽기에 사용할 인코딩을 지정한다. nil이면 BOM과 UTF-8 여부를 확인하고 감지하지 못하면 시스템 기본 인코딩을 사용한다.</param>
    class function ReadAllText(const AFileName: string; const AEncoding: TEncoding = nil): string; static;

    /// <summary>바이트 배열 전체를 새 파일에 기록하거나 기존 파일의 내용을 교체한다.</summary>
    class procedure WriteAllBytes(const AFileName: string; const ABytes: TBytes); static;
    /// <summary>텍스트를 지정한 인코딩으로 새 파일에 쓰거나 기존 파일의 내용을 교체한다.</summary>
    /// <remarks>인코딩을 생략하면 UTF-8을 사용하며, AWriteBOM이 True이면 인코딩이 제공하는 BOM을 앞에 쓴다.</remarks>
    class procedure WriteAllText(const AFileName, AContents: string;
      const AEncoding: TEncoding = nil; const AWriteBOM: Boolean = True); static;

    /// <summary>입력 스트림의 처음부터 끝까지 새 파일에 복사하거나 기존 파일의 내용을 교체한다.</summary>
    /// <remarks>입력 스트림을 해제하지 않으며 복사 후 원래 위치로 되돌리지 않는다.</remarks>
    class procedure WriteAllStream(const AFileName: string; const AStream: TStream); static;

    /// <summary>텍스트를 파일 끝에 추가하며, 파일이 없으면 새로 만든다.</summary>
    /// <remarks>주의: 기존 파일의 인코딩을 감지하지 않고 지정한 인코딩으로 추가한다. 인코딩을 생략하면 UTF-8을 사용하며 BOM은 추가하지 않는다.</remarks>
    class procedure AppendAllText(const AFileName, AContents: string;
      const AEncoding: TEncoding = nil); static;

    /// <summary>파일을 읽기 모드로 열어 크기를 바이트 단위로 반환한다.</summary>
    class function GetSize(const AFileName: string): Int64; static;

    /// <summary>파일 또는 디렉터리의 생성, 마지막 접근 및 마지막 수정 시각을 조회한다.</summary>
    /// <returns>조회에 성공하면 True를, 실패하면 세 출력값을 0으로 설정하고 False를 반환한다.</returns>
    class function GetDateTimeInfo(const APath: string; out ACreationTime,
        ALastAccessTime, ALastWriteTime: TDateTime): Boolean; static;
    /// <summary>파일 또는 디렉터리의 생성 시각을 반환한다. 조회에 실패하면 0을 반환한다.</summary>
    class function GetCreationTime(const APath: string): TDateTime; static;
    /// <summary>파일 또는 디렉터리의 마지막 접근 시각을 반환한다. 조회에 실패하면 0을 반환한다.</summary>
    class function GetLastAccessTime(const APath: string): TDateTime; static;
    /// <summary>파일 또는 디렉터리의 마지막 수정 시각을 반환한다. 조회에 실패하면 0을 반환한다.</summary>
    class function GetLastWriteTime(const APath: string): TDateTime; static;

    /// <summary>파일 또는 디렉터리의 생성, 마지막 접근 및 마지막 수정 시각 중 nil이 아닌 포인터로 전달한 항목을 설정한다.</summary>
    /// <returns>시각을 설정했으면 True를, 대상을 열거나 시각을 설정하지 못했으면 False를 반환한다.</returns>
    class function SetDateTimeInfo(const APath: string; const ACreationTime,
        ALastAccessTime, ALastWriteTime: PDateTime): Boolean; static;
    /// <summary>파일 또는 디렉터리의 생성 시각만 설정하고 성공 여부를 반환한다.</summary>
    class function SetCreationTime(const APath: string;
        const ACreationTime: TDateTime): Boolean; inline; static;
    /// <summary>파일 또는 디렉터리의 마지막 접근 시각만 설정하고 성공 여부를 반환한다.</summary>
    class function SetLastAccessTime(const APath: string;
        const ALastAccessTime: TDateTime): Boolean; inline; static;
    /// <summary>파일 또는 디렉터리의 마지막 수정 시각만 설정하고 성공 여부를 반환한다.</summary>
    class function SetLastWriteTime(const APath: string;
        const ALastWriteTime: TDateTime): Boolean; inline; static;

    /// <summary>지정한 경로에 파일이 있으면 True를 반환한다.</summary>
    class function Exists(const AFileName: string): Boolean; static; inline;
    /// <summary>지정한 파일을 삭제하고 성공 여부를 반환한다.</summary>
    class function Delete(const AFileName: string): Boolean; static;
    /// <summary>원본 파일의 내용을 대상 파일로 복사하며, 대상 파일이 있으면 덮어쓴다.</summary>
    /// <returns>복사를 완료하면 True를, 원본 파일이 없으면 False를 반환한다.</returns>
    class function Copy(const ASrcFileName, ADstFileName: string): Boolean; static;
    /// <summary>필요한 대상 디렉터리를 만들고 파일을 다른 경로로 이동한다. 대상 파일이 있으면 덮어쓰며 다른 볼륨으로도 이동할 수 있다.</summary>
    /// <returns>이동에 성공하면 True를, 원본 파일이 없거나 운영체제의 이동 작업이 실패하면 False를 반환한다.</returns>
    class function Move(const ASrcFileName, ADstFileName: string): Boolean; static;
  end;

  /// <summary>지정한 디렉터리만 검색할지 모든 하위 디렉터리까지 검색할지 지정한다.</summary>
  TSearchOption = (soTopDirectoryOnly, soAllDirectories);

  TSearchRec = SysUtils.TSearchRec;

  TFilterPredicate = reference to function(const APath: string;
      const ASearchRec: TSearchRec): Boolean;

  TDirectoryWalkProc = reference to function (const APath: string;
      const AFileInfo: TSearchRec): Boolean;

  /// <summary>디렉터리를 생성·삭제·이동하고 내부 항목과 논리 드라이브를 열거하는 기능을 제공한다.</summary>
  TDirectoryUtils = class
  public
    /// <summary>패턴에 맞는 항목에 대해 지정된 전처리와 후처리 콜백을 호출하고, 재귀 검색 시 두 호출 사이에 하위 디렉터리를 순회한다.</summary>
    /// <remarks>패턴과 일치하지 않는 하위 디렉터리도 탐색한다. 패턴에 맞으면 .과 ..도 콜백에 전달한다. 주의: 콜백이 False를 반환하면 현재 디렉터리의 순회만 중단하며 상위 디렉터리 순회는 계속한다.</remarks>
    class procedure WalkThroughDirectory(const APath, APattern: string;
        const APreCallback, APostCallback: TDirectoryWalkProc;
        const ARecursive: Boolean); static;

    /// <summary>빈 경로는 건너뛰고, 지정한 경로에 필요한 상위 디렉터리를 함께 생성한다.</summary>
    class procedure CreateDirectory(const APath: string); static;
    /// <summary>지정한 경로에 디렉터리가 있으면 True를 반환한다.</summary>
    class function Exists(const APath: string): Boolean; inline; static;

    /// <summary>디렉터리를 삭제하며, ARecursive가 True이면 내부 항목도 삭제한다. 삭제 성공 여부를 반환한다.</summary>
    class function Delete(const APath: string; const ARecursive: Boolean = False): Boolean; static;
    /// <summary>디렉터리를 대상 경로로 이동하고 성공 여부를 반환한다.</summary>
    class function Move(const ASourceDirName, ADestDirName: string): Boolean; static;

    /// <summary>시스템의 논리 드라이브 루트 경로를 배열로 반환한다.</summary>
    class function GetLogicalDrives: TArray<string>; static;

    /// <summary>지정한 검색 범위에서 이름 패턴과 선택적 필터에 맞는 파일의 경로를 반환한다.</summary>
    class function GetFiles(const APath, ASearchPattern: string;
        const ASearchOption: TSearchOption;
        const APredicate: TFilterPredicate = nil): TArray<string>; overload; static;
    /// <summary>지정한 디렉터리 바로 아래에서 이름 패턴과 선택적 필터에 맞는 파일의 경로를 반환한다.</summary>
    class function GetFiles(const APath, ASearchPattern: string;
        const APredicate: TFilterPredicate = nil): TArray<string>; overload; static;
    /// <summary>지정한 검색 범위에서 이름에 관계없이 선택적 필터에 맞는 파일의 경로를 반환한다.</summary>
    class function GetFiles(const APath: string;
        const ASearchOption: TSearchOption;
        const APredicate: TFilterPredicate = nil): TArray<string>; overload; static;
    /// <summary>지정한 디렉터리 바로 아래에서 이름에 관계없이 선택적 필터에 맞는 파일의 경로를 반환한다.</summary>
    class function GetFiles(const APath: string;
        const APredicate: TFilterPredicate = nil): TArray<string>; overload; static;

    /// <summary>지정한 검색 범위에서 이름 패턴과 선택적 필터에 맞는 디렉터리의 경로를 반환한다.</summary>
    class function GetDirectories(const APath, ASearchPattern: string;
        const ASearchOption: TSearchOption;
        const APredicate: TFilterPredicate = nil): TArray<string>; overload; static;
    /// <summary>지정한 디렉터리 바로 아래에서 이름 패턴과 선택적 필터에 맞는 디렉터리의 경로를 반환한다.</summary>
    class function GetDirectories(const APath, ASearchPattern: string;
        const APredicate: TFilterPredicate = nil): TArray<string>; overload; static;
    /// <summary>지정한 검색 범위에서 이름에 관계없이 선택적 필터에 맞는 디렉터리의 경로를 반환한다.</summary>
    class function GetDirectories(const APath: string;
        const ASearchOption: TSearchOption;
        const APredicate: TFilterPredicate = nil): TArray<string>; overload; static;
    /// <summary>지정한 디렉터리 바로 아래에서 이름에 관계없이 선택적 필터에 맞는 디렉터리의 경로를 반환한다.</summary>
    class function GetDirectories(const APath: string;
        const APredicate: TFilterPredicate = nil): TArray<string>; overload; static;

    /// <summary>지정한 검색 범위에서 이름 패턴과 선택적 필터에 맞는 파일과 디렉터리의 경로를 반환한다.</summary>
    class function GetFileSystemEntries(const APath, ASearchPattern: string;
        const ASearchOption: TSearchOption;
        const APredicate: TFilterPredicate = nil): TArray<string>; overload; static;
    /// <summary>지정한 디렉터리 바로 아래에서 이름 패턴과 선택적 필터에 맞는 파일과 디렉터리의 경로를 반환한다.</summary>
    class function GetFileSystemEntries(const APath, ASearchPattern: string;
        const APredicate: TFilterPredicate = nil): TArray<string>; overload; static;
    /// <summary>지정한 검색 범위에서 이름에 관계없이 선택적 필터에 맞는 파일과 디렉터리의 경로를 반환한다.</summary>
    class function GetFileSystemEntries(const APath: string;
        const ASearchOption: TSearchOption;
        const APredicate: TFilterPredicate = nil): TArray<string>; overload; static;
    /// <summary>지정한 디렉터리 바로 아래에서 이름에 관계없이 선택적 필터에 맞는 파일과 디렉터리의 경로를 반환한다.</summary>
    class function GetFileSystemEntries(const APath: string;
        const APredicate: TFilterPredicate = nil): TArray<string>; overload; static;
  end;

  /// <summary>경로를 결합하거나 절대 경로로 확장하고 파일명과 확장자를 추출하는 기능을 제공한다.</summary>
  TPathUtils = class
  public const
    CURRENT_DIR: string = '.';
    PARENT_DIR: string = '..';
    EXTENDED_PREFIX: string = '\\?\';
    EXTENDED_UNC_PREFIX: string = '\\?\UNC\';
    DIRECTORY_SEPARATOR_CHAR: Char = '\';
    EXTENSION_SEPARATOR_CHAR: Char = '.';
  public
    /// <summary>경로의 확장자를 교체하거나 붙이고, 빈 확장자를 지정하면 확장자를 제거한다.</summary>
    /// <remarks>주의: 경로 전체의 마지막 점을 기준으로 삼으므로 파일명에 점이 없으면 상위 디렉터리 이름의 점부터 잘릴 수 있다.</remarks>
    class function ChangeExtension(const APath, AExtension: string): string; static;

    /// <summary>빈 경로는 건너뛰고 지정한 구분자를 기준으로 두 경로를 이어 붙인다.</summary>
    /// <remarks>주의: 첫 경로 끝과 두 번째 경로 시작에 구분자가 모두 있으면 두 번째 경로의 첫 글자만 제거하므로 여러 글자 구분자가 일부 남는다.</remarks>
    class function Combine(const APath1, APath2, APathDelim: string): string; overload; static;
    /// <summary>빈 경로는 건너뛰고 두 경로를 역슬래시로 이어 붙인다.</summary>
    class function Combine(const APath1, APath2: string): string; overload; static; inline;

    /// <summary>지정한 구분자를 기준으로 배열의 경로를 순서대로 이어 붙인다.</summary>
    /// <remarks>주의: 이어 붙이는 두 경로에 구분자가 겹치면 뒤 경로의 첫 글자만 제거하므로 여러 글자 구분자가 일부 남는다.</remarks>
    class function Combine(const APaths: array of string; const APathDelim: string): string; overload; static;
    /// <summary>배열의 경로를 순서대로 역슬래시로 이어 붙인다. 빈 배열이면 빈 문자열을 반환한다.</summary>
    class function Combine(const APaths: array of string): string; overload; static;

    /// <summary>경로 문자열 전체에서 마지막 점의 위치를 1부터 세어 반환한다. 점이 없으면 0을 반환한다.</summary>
    class function GetExtensionSeparatorPos(const AFileName: string): Integer; static;

    /// <summary>경로의 파일명에서 마지막 확장자를 구분점과 함께 반환한다. 확장자가 없으면 빈 문자열을 반환한다.</summary>
    class function GetExtension(const AFileName: string): string; static;
    /// <summary>경로에서 디렉터리 부분을 제외한 파일명을 반환한다.</summary>
    class function GetFileName(const AFileName: string): string; static;
    /// <summary>경로에서 파일명을 추출하고 마지막 점부터 끝까지 제거한다.</summary>
    class function GetFileNameWithoutExtension(const AFileName: string): string; static;

    /// <summary>상대 경로를 현재 디렉터리를 기준으로 절대 경로로 확장한다.</summary>
    class function GetFullPath(const APath: string): string; static;
    /// <summary>파일 경로에서 파일명을 제외한 디렉터리 경로를 반환한다.</summary>
    class function GetDirectoryName(const AFileName: string): string; static;

    /// <summary>파일명이 마스크와 일치하는지 검사한다. *와 *.*는 모든 이름에 일치한다.</summary>
    class function MatchesPattern(const AFileName, APattern: string): Boolean; static;
  end;

  /// <summary>GUID 이름의 임시 파일을 열고 해제할 때 해당 파일의 삭제를 시도하는 버퍼링 스트림을 제공한다.</summary>
  TTempFileStream = class(TFastFileStream)
  private
    FTempFileName: string;
  public
    constructor Create(const ATempPath: string = ''); reintroduce;
    destructor Destroy; override;
  end;

  /// <summary>TFileStream에서 버퍼링 파일 스트림을 생성하거나 여는 메서드를 직접 호출할 수 있게 한다.</summary>
  TFileStreamHelper = class helper for TFileStream
  public
    /// <summary>파일을 새로 만들거나 기존 내용을 비우고 버퍼링 스트림을 반환한다.</summary>
    /// <remarks>새 파일에 필요한 상위 디렉터리를 함께 만든다.</remarks>
    class function OpenCreate(const AFileName: string): TFileStream; static; inline;
    /// <summary>다른 읽기와 쓰기 접근을 허용하면서 파일을 읽기 전용 버퍼링 스트림으로 연다.</summary>
    class function OpenRead(const AFileName: string): TFileStream; static; inline;
    /// <summary>기존 내용을 보존한 채 읽기·쓰기용 버퍼링 스트림으로 열거나, 파일이 없으면 상위 디렉터리와 함께 생성한다.</summary>
    /// <remarks>기존 파일을 열 때 다른 쓰기 접근을 차단한다.</remarks>
    class function OpenWrite(const AFileName: string): TFileStream; static; inline;
  end;

implementation

{ TFileUtils }

{ the local time ALocal in UTC, by the rules of its date; unchanged where the system cannot convert it.
  주의: 받는 값은 현지 시각이다(GetDateTimeInfo 가 현지 시각을 돌려준다) — 파일 시각은 UTC 라 바꿔서 쓴다. 그대로 쓰면
  SetLastWriteTime(p, GetLastWriteTime(q)) 가 시차(한국 9시간)만큼 밀렸다. }
function LocalToUtc(const ALocal: TDateTime): TDateTime;
var
  LLocal: TSystemTime;
  LUtc: TSystemTime;
begin
  DateTimeToSystemTime(ALocal, LLocal);
  if OsLocalToUtc(LLocal, LUtc) then
    Result := SystemTimeToDateTime(LUtc)
  else
    Result := ALocal;
end;

class function TFileUtils.Copy(const ASrcFileName,
  ADstFileName: string): Boolean;
var
  LSrcStream, LDstStream: TStream;
begin
  if not Exists(ASrcFileName) then
  begin
    Exit(False);
  end;

  { 주의: 같은 파일이면 할 일이 없다 — 원본을 공유 모드로 연 채 대상을 새로 만들면(CREATE_ALWAYS) 원본이 0 바이트로
    잘렸다. 이름이 달라도 같은 파일(8.3 이름·하드 링크·정션)일 수 있어 디스크의 파일 번호로도 본다. }
  if SameText(ExpandFileName(ASrcFileName), ExpandFileName(ADstFileName)) or
    OsIsSameFile(ASrcFileName, ADstFileName) then
  begin
    Exit(True);
  end;

  LSrcStream := OpenRead(ASrcFileName);
  try
    LDstStream := OpenCreate(ADstFileName);
    try
      LDstStream.CopyFrom(LSrcStream, 0);
    finally
      LDstStream.Free;
    end;
  finally
    LSrcStream.Free;
  end;

  Result := True;
end;

class function TFileUtils.CreateTempFile(const ATempPath: string): TFileStream;
begin
  Result := TTempFileStream.Create(ATempPath);
end;

class function TFileUtils.Delete(const AFileName: string): Boolean;
begin
  Result := SysUtils.DeleteFile(AFileName);
end;

class function TFileUtils.Exists(const AFileName: string): Boolean;
begin
  Result := SysUtils.FileExists(AFileName);
end;

class function TFileUtils.GetCreationTime(const APath: string): TDateTime;
var
  LTemp1, LTemp2: TDateTime;
begin
  GetDateTimeInfo(APath, Result, LTemp1, LTemp2);
end;

class function TFileUtils.GetDateTimeInfo(const APath: string;
  out ACreationTime, ALastAccessTime, ALastWriteTime: TDateTime): Boolean;
var
  LDateTime: TDateTimeInfoRec;
begin
  Result := FileGetDateTimeInfo(APath, LDateTime);
  if not Result then
  begin
    ACreationTime := 0;
    ALastAccessTime := 0;
    ALastWriteTime := 0;
    Exit;
  end;

  ACreationTime := LDateTime.CreationTime;
  ALastAccessTime := LDateTime.LastAccessTime;
  ALastWriteTime := LDateTime.TimeStamp;
end;

class function TFileUtils.GetLastAccessTime(const APath: string): TDateTime;
var
  LTemp1, LTemp2: TDateTime;
begin
  GetDateTimeInfo(APath, LTemp1, Result, LTemp2);
end;

class function TFileUtils.GetLastWriteTime(const APath: string): TDateTime;
var
  LTemp1, LTemp2: TDateTime;
begin
  GetDateTimeInfo(APath, LTemp1, LTemp2, Result);
end;

class function TFileUtils.GetSize(const AFileName: string): Int64;
var
  LTempStream: TStream;
begin
  LTempStream := OpenRead(AFileName);
  try
    Result := LTempStream.Size;
  finally
    FreeAndNil(LTempStream);
  end;
end;

class function TFileUtils.Move(const ASrcFileName,
  ADstFileName: string): Boolean;
var
  LDstDirName: string;
begin
  if not Exists(ASrcFileName) then
  begin
    Exit(False);
  end;

  LDstDirName := TPathUtils.GetDirectoryName(ADstFileName);
  if (LDstDirName <> '') then
    TDirectoryUtils.CreateDirectory(LDstDirName);

  // 대상 삭제 후 rename(실패 시 데이터 소실) 대신 한 번에 — 대상을 덮어쓰고 볼륨 간 이동도 허용
  var LError: Cardinal;
  Result := OsMoveFile(ASrcFileName, ADstFileName, True, LError);
end;

class function TFileUtils.OpenCreate(const AFileName: string): TFileStream;
begin
  if not FileExists(AFileName) then
    TDirectoryUtils.CreateDirectory(ExtractFilePath(AFileName));
  Result := TFastFileStream.Create(AFileName, fmCreate or fmShareDenyWrite);
end;

class function TFileUtils.OpenRead(const AFileName: string): TFileStream;
begin
  Result := TFastFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
end;

class function TFileUtils.OpenWrite(const AFileName: string): TFileStream;
begin
  if FileExists(AFileName) then
    Result := TFastFileStream.Create(AFileName, fmOpenReadWrite or fmShareDenyWrite)
  else
  begin
    TDirectoryUtils.CreateDirectory(ExtractFilePath(AFileName));
    Result := TFastFileStream.Create(AFileName, fmCreate or fmShareDenyWrite);
  end;
end;

class function TFileUtils.ReadAllBytes(const AFileName: string): TBytes;
var
  LFileStream: TFileStream;
  LFileSize: Int64;
begin
  if not Exists(AFileName) then
  begin
    Exit(nil);
  end;

  LFileStream := nil;
  try
    LFileStream := OpenRead(AFileName);
    LFileSize := LFileStream.Size;
    SetLength(Result, LFileSize);
    LFileStream.ReadBuffer(Result, Length(Result));
  finally
    FreeAndNil(LFileStream);
  end;
end;

class function TFileUtils.ReadAllText(const AFileName: string;
  const AEncoding: TEncoding): string;
var
  LBytes: TBytes;
begin
  LBytes := ReadAllBytes(AFileName);

  Result := TUtils.GetString(LBytes, AEncoding);
end;

class function TFileUtils.SetCreationTime(const APath: string;
  const ACreationTime: TDateTime): Boolean;
begin
  Result := SetDateTimeInfo(APath, @ACreationTime, nil, nil);
end;

class function TFileUtils.SetLastAccessTime(const APath: string;
  const ALastAccessTime: TDateTime): Boolean;
begin
  Result := SetDateTimeInfo(APath, nil, @ALastAccessTime, nil);
end;

class function TFileUtils.SetLastWriteTime(const APath: string;
  const ALastWriteTime: TDateTime): Boolean;
begin
  Result := SetDateTimeInfo(APath, nil, nil, @ALastWriteTime);
end;

class function TFileUtils.SetDateTimeInfo(const APath: string;
  const ACreationTime, ALastAccessTime, ALastWriteTime: PDateTime): Boolean;
begin
  { 받는 값은 현지 시각이다 — 그 날짜의 규칙으로 UTC 로 바꿔 쓴다(LocalToUtc). 파일·폴더 모두 System.IOUtils 가 쓴다. }
  try
    if Assigned(ACreationTime) then
      TFile.SetCreationTimeUtc(APath, LocalToUtc(ACreationTime^));
    if Assigned(ALastAccessTime) then
      TFile.SetLastAccessTimeUtc(APath, LocalToUtc(ALastAccessTime^));
    if Assigned(ALastWriteTime) then
      TFile.SetLastWriteTimeUtc(APath, LocalToUtc(ALastWriteTime^));
    Result := True;
  except
    on E: EConvertError do
      raise EArgumentOutOfRangeException.Create(E.Message);
    on E: EArgumentOutOfRangeException do
      raise;
    on E: Exception do
      Result := False;
  end;
end;

class procedure TFileUtils.WriteAllBytes(const AFileName: string;
  const ABytes: TBytes);
var
  LFileStream: TFileStream;
begin
  LFileStream := nil;
  try
    LFileStream := OpenCreate(AFileName);
    LFileStream.WriteBuffer(ABytes, Length(ABytes));
  finally
    FreeAndNil(LFileStream);
  end;
end;

class procedure TFileUtils.WriteAllText(const AFileName, AContents: string;
  const AEncoding: TEncoding; const AWriteBOM: Boolean);
var
  LFileStream: TFileStream;
  LEncoding: TEncoding;
  LBytes: TBytes;
begin
  if (AEncoding <> nil) then
    LEncoding := AEncoding
  else
    LEncoding := TEncoding.UTF8;

  LFileStream := OpenCreate(AFileName);
  try
    if AWriteBOM then
    begin
      LBytes := LEncoding.GetPreamble;
      LFileStream.WriteBuffer(LBytes, Length(LBytes));
    end;
    LBytes := LEncoding.GetBytes(AContents);
    LFileStream.WriteBuffer(LBytes, Length(LBytes));
  finally
    FreeAndNil(LFileStream);
  end;
end;

class procedure TFileUtils.WriteAllStream(const AFileName: string;
  const AStream: TStream);
var
  LFileStream: TFileStream;
begin
  LFileStream := OpenCreate(AFileName);
  try
    LFileStream.CopyFrom(AStream, 0);
  finally
    FreeAndNil(LFileStream);
  end;
end;

class procedure TFileUtils.AppendAllText(const AFileName, AContents: string;
  const AEncoding: TEncoding);
var
  LFileStream: TFileStream;
  LEncoding: TEncoding;
  LBytes: TBytes;
begin
  if (AEncoding <> nil) then
    LEncoding := AEncoding
  else
    LEncoding := TEncoding.UTF8;

  LFileStream := OpenWrite(AFileName);
  try
    LFileStream.Seek(0, soEnd);
    LBytes := LEncoding.GetBytes(AContents);
    LFileStream.WriteBuffer(LBytes, Length(LBytes));
  finally
    FreeAndNil(LFileStream);
  end;
end;

{ TFileStreamHelper }

class function TFileStreamHelper.OpenCreate(
  const AFileName: string): TFileStream;
begin
  Result := TFileUtils.OpenCreate(AFileName);
end;

class function TFileStreamHelper.OpenRead(const AFileName: string): TFileStream;
begin
  Result := TFileUtils.OpenRead(AFileName);
end;

class function TFileStreamHelper.OpenWrite(
  const AFileName: string): TFileStream;
begin
  Result := TFileUtils.OpenWrite(AFileName);
end;

{ TDirectoryUtils }

class procedure TDirectoryUtils.CreateDirectory(const APath: string);
begin
  if (APath <> '') then
    ForceDirectories(APath);
end;

class function TDirectoryUtils.Delete(const APath: string;
  const ARecursive: Boolean): Boolean;
begin
  // 표준 System.IOUtils.TDirectory 위임 (없거나 실패 시 False)
  try
    System.IOUtils.TDirectory.Delete(APath, ARecursive);
    Result := True;
  except
    Result := False;
  end;
end;

class function TDirectoryUtils.Exists(const APath: string): Boolean;
begin
  Result := DirectoryExists(APath);
end;

class function TDirectoryUtils.GetDirectories(const APath, ASearchPattern: string;
  const ASearchOption: TSearchOption;
  const APredicate: TFilterPredicate): TArray<string>;
var
  LPreCallback: TDirectoryWalkProc;
  LResultArray: TArray<string>;
  I, LCapacity: Integer;
begin
  LResultArray := nil;
  LCapacity := 0;
  I := 0;
  LPreCallback :=
    function (const APath: string; const AFileInfo: TSearchRec): Boolean
    var
      LCanAdd: Boolean;
    begin
      Result := True;

      if (AFileInfo.Attr and faDirectory <> 0) and
         (AFileInfo.Name <> TPathUtils.CURRENT_DIR) and (AFileInfo.Name <> TPathUtils.PARENT_DIR) then
      begin
        LCanAdd := (not Assigned(APredicate)) or
                  (Assigned(APredicate) and APredicate(APath, AFileInfo));

        if LCanAdd then
        begin
          if (I >= LCapacity) then
          begin
            LCapacity := GrowCollection(LCapacity, I + 1);
            SetLength(LResultArray, LCapacity);
          end;
          LResultArray[I] := TPathUtils.Combine(APath, AFileInfo.Name);
          Inc(I);
        end;
      end;
    end;

  WalkThroughDirectory(APath, ASearchPattern, LPreCallback, nil,
    ASearchOption = TSearchOption.soAllDirectories);

  SetLength(LResultArray, I);

  Result := LResultArray;
end;

class function TDirectoryUtils.GetDirectories(const APath,
  ASearchPattern: string; const APredicate: TFilterPredicate): TArray<string>;
begin
  Result := GetDirectories(APath, ASearchPattern, TSearchOption.soTopDirectoryOnly, APredicate);
end;

class function TDirectoryUtils.GetDirectories(const APath: string;
  const ASearchOption: TSearchOption;
  const APredicate: TFilterPredicate): TArray<string>;
begin
  Result := GetDirectories(APath, '*', ASearchOption, APredicate);
end;

class function TDirectoryUtils.GetDirectories(const APath: string;
  const APredicate: TFilterPredicate): TArray<string>;
begin
  Result := GetDirectories(APath, '*', TSearchOption.soTopDirectoryOnly, APredicate);
end;

class function TDirectoryUtils.GetFiles(const APath, ASearchPattern: string;
  const ASearchOption: TSearchOption;
  const APredicate: TFilterPredicate): TArray<string>;
var
  LPreCallback: TDirectoryWalkProc;
  LResultArray: TArray<string>;
  I, LCapacity: Integer;
begin
  LResultArray := nil;
  LCapacity := 0;
  I := 0;
  LPreCallback :=
    function (const APath: string; const AFileInfo: TSearchRec): Boolean
    var
      LCanAdd: Boolean;
    begin
      Result := True;

      if AFileInfo.Attr and faDirectory = 0 then
      begin
        LCanAdd := (not Assigned(APredicate)) or
                  (Assigned(APredicate) and APredicate(APath, AFileInfo));

        if LCanAdd then
        begin
          if (I >= LCapacity) then
          begin
            LCapacity := GrowCollection(LCapacity, I + 1);
            SetLength(LResultArray, LCapacity);
          end;
          LResultArray[I] := TPathUtils.Combine(APath, AFileInfo.Name);
          Inc(I);
        end;
      end;
    end;

  WalkThroughDirectory(APath, ASearchPattern, LPreCallback, nil,
    ASearchOption = TSearchOption.soAllDirectories);

  SetLength(LResultArray, I);

  Result := LResultArray;
end;

class function TDirectoryUtils.GetFiles(const APath, ASearchPattern: string;
  const APredicate: TFilterPredicate): TArray<string>;
begin
  Result := GetFiles(APath, ASearchPattern, TSearchOption.soTopDirectoryOnly, APredicate);
end;

class function TDirectoryUtils.GetFiles(const APath: string;
  const ASearchOption: TSearchOption;
  const APredicate: TFilterPredicate): TArray<string>;
begin
  Result := GetFiles(APath, '*', ASearchOption, APredicate);
end;

class function TDirectoryUtils.GetFiles(const APath: string;
  const APredicate: TFilterPredicate): TArray<string>;
begin
  Result := GetFiles(APath, '*', TSearchOption.soTopDirectoryOnly, APredicate);
end;

class function TDirectoryUtils.GetFileSystemEntries(const APath,
  ASearchPattern: string; const ASearchOption: TSearchOption;
  const APredicate: TFilterPredicate): TArray<string>;
var
  LPreCallback: TDirectoryWalkProc;
  LResultArray: TArray<string>;
  I, LCapacity: Integer;
begin
  LResultArray := nil;
  LCapacity := 0;
  I := 0;
  LPreCallback :=
    function (const APath: string; const AFileInfo: TSearchRec): Boolean
    var
      LCanAdd: Boolean;
    begin
      Result := True;

      if (AFileInfo.Name <> TPathUtils.CURRENT_DIR) and (AFileInfo.Name <> TPathUtils.PARENT_DIR) then
      begin
        LCanAdd := (not Assigned(APredicate)) or
                  (Assigned(APredicate) and APredicate(APath, AFileInfo));

        if LCanAdd then
        begin
          if (I >= LCapacity) then
          begin
            LCapacity := GrowCollection(LCapacity, I + 1);
            SetLength(LResultArray, LCapacity);
          end;
          LResultArray[I] := TPathUtils.Combine(APath, AFileInfo.Name);
          Inc(I);
        end;
      end;
    end;

  WalkThroughDirectory(APath, ASearchPattern, LPreCallback, nil,
    ASearchOption = TSearchOption.soAllDirectories);

  SetLength(LResultArray, I);

  Result := LResultArray;
end;

class function TDirectoryUtils.GetFileSystemEntries(const APath,
  ASearchPattern: string; const APredicate: TFilterPredicate): TArray<string>;
begin
  Result := GetFileSystemEntries(APath, ASearchPattern, TSearchOption.soTopDirectoryOnly, APredicate);
end;

class function TDirectoryUtils.GetFileSystemEntries(const APath: string;
  const ASearchOption: TSearchOption;
  const APredicate: TFilterPredicate): TArray<string>;
begin
  Result := GetFileSystemEntries(APath, '*', ASearchOption, APredicate);
end;

class function TDirectoryUtils.GetFileSystemEntries(const APath: string;
  const APredicate: TFilterPredicate): TArray<string>;
begin
  Result := GetFileSystemEntries(APath, '*', TSearchOption.soTopDirectoryOnly, APredicate);
end;

class function TDirectoryUtils.GetLogicalDrives: TArray<string>;
begin
  Result := System.IOUtils.TDirectory.GetLogicalDrives;
end;

class function TDirectoryUtils.Move(const ASourceDirName,
  ADestDirName: string): Boolean;
begin
  try
    System.IOUtils.TDirectory.Move(ASourceDirName, ADestDirName);
    Result := True;
  except
    Result := False;
  end;
end;

class procedure TDirectoryUtils.WalkThroughDirectory(const APath,
  APattern: string; const APreCallback, APostCallback: TDirectoryWalkProc;
  const ARecursive: Boolean);
var
  LSearchRec: TSearchRec;
  LMatch: Boolean;
  LStop: Boolean;
begin
  if SysUtils.FindFirst(TPathUtils.Combine(APath, '*'), faAnyFile, LSearchRec) = 0 then // DO NOT LOCALIZE
  try
    LStop := False;

    repeat
      LMatch := TPathUtils.MatchesPattern(LSearchRec.Name, APattern);

      // APreCallback 호출
      if LMatch and Assigned(APreCallback) then
        LStop := not APreCallback(APath, LSearchRec);

      if not LStop then
      begin
        // 하위 디렉터리를 재귀적으로 처리
        { 주의: 정션·심볼릭 링크(재분석 지점)는 따라 들어가지 않는다 — 제 조상을 가리키는 정션이면 끝없이 내려가 스택이
          넘쳤고, 아니어도 같은 내용을 두 번 셌다. }
        if ARecursive and (LSearchRec.Attr and faDirectory <> 0) and
           (LSearchRec.Attr and faSymLink = 0) and
           (LSearchRec.Name <> TPathUtils.CURRENT_DIR) and
           (LSearchRec.Name <> TPathUtils.PARENT_DIR) then
          WalkThroughDirectory(TPathUtils.Combine(APath, LSearchRec.Name),
            APattern, APreCallback, APostCallback, ARecursive);

        // APostCallback 호출
        if LMatch and Assigned(APostCallback) then
          LStop := not APostCallback(APath, LSearchRec);
      end;
    until LStop or (SysUtils.FindNext(LSearchRec) <> 0);
  finally
    SysUtils.FindClose(LSearchRec);
  end;
end;

{ TPathUtils }

class function TPathUtils.ChangeExtension(const APath,
  AExtension: string): string;
var
  LSeparatorIdx: Integer;
begin
  if (APath = '') then
  begin
    Exit('');
  end;

  LSeparatorIdx := GetExtensionSeparatorPos(APath);

  if (LSeparatorIdx <= 0) then
    Result := APath
  else
    Result := System.Copy(APath, 1, LSeparatorIdx - 1);

  if (AExtension = '') then
  begin
    Exit;
  end;

  if (AExtension[1] <> EXTENSION_SEPARATOR_CHAR) then
    Result := Result + EXTENSION_SEPARATOR_CHAR;

  Result := Result + AExtension;
end;

class function TPathUtils.Combine(const APath1, APath2, APathDelim: string): string;
var
  LPath1EndsWithDelim, LPath2StartsWithDelim: Boolean;
begin
  if (APath1 = '') then
  begin
    Exit(APath2);
  end;

  if (APath2 = '') then
  begin
    Exit(APath1);
  end;

  LPath1EndsWithDelim := APath1.EndsWith(APathDelim, True);
  LPath2StartsWithDelim := APath2.StartsWith(APathDelim, True);
  if LPath1EndsWithDelim and LPath2StartsWithDelim then
    Result := APath1 + APath2.Substring(1)
  else
  if LPath1EndsWithDelim or LPath2StartsWithDelim then
    Result := APath1 + APath2
  else
    Result := APath1 + APathDelim + APath2;
end;

class function TPathUtils.Combine(const APath1, APath2: string): string;
begin
  Result := Combine(APath1, APath2, DIRECTORY_SEPARATOR_CHAR);
end;

class function TPathUtils.Combine(const APaths: array of string;
  const APathDelim: string): string;
var
  I: Integer;
begin
  if (Length(APaths) > 0) then
  begin
    Result := APaths[0];
    for I := 1 to Length(APaths) - 1 do
      Result := Combine(Result, APaths[I], APathDelim);
  end else
    Result := '';
end;

class function TPathUtils.Combine(const APaths: array of string): string;
begin
  Result := Combine(APaths, DIRECTORY_SEPARATOR_CHAR);
end;

class function TPathUtils.GetDirectoryName(const AFileName: string): string;
begin
  Result := ExtractFileDir(AFileName);
end;

class function TPathUtils.GetExtension(const AFileName: string): string;
begin
  Result := ExtractFileExt(AFileName);
end;

class function TPathUtils.GetExtensionSeparatorPos(
  const AFileName: string): Integer;
var
  I: Integer;
begin
  for I := Length(AFileName) downto 1 do
  begin
    if (AFileName[I] = EXTENSION_SEPARATOR_CHAR) then
      Exit(I);
  end;

  Result := 0;
end;

class function TPathUtils.GetFileName(const AFileName: string): string;
begin
  Result := ExtractFileName(AFileName);
end;

class function TPathUtils.GetFileNameWithoutExtension(
  const AFileName: string): string;
var
  LFileName: string;
  LExtSepPos: Integer;
begin
  LFileName := GetFileName(AFileName);
  LExtSepPos := GetExtensionSeparatorPos(LFileName);
  if (LExtSepPos > 0) then
    Result := System.Copy(LFileName, 1, LExtSepPos - 1)
  else
    Result := LFileName;
end;

class function TPathUtils.GetFullPath(const APath: string): string;
begin
  Result := ExpandFileName(APath);
end;

class function TPathUtils.MatchesPattern(const AFileName,
  APattern: string): Boolean;
begin
  if (APattern = '*') or (APattern = '*.*') then
    Result := True
  else
    Result := MatchesMask(AFileName, APattern);
end;

{ TTempFileStream }

constructor TTempFileStream.Create(const ATempPath: string);
var
  LTempPath: string;
begin
  if (ATempPath <> '') then
    LTempPath := ATempPath
  else
    LTempPath := AppPath + 'temp';

  FTempFileName := TPathUtils.Combine(LTempPath, TUtils.GetGUID);

  if not TDirectoryUtils.Exists(LTempPath) then
    TDirectoryUtils.CreateDirectory(LTempPath);

  inherited Create(FTempFileName, fmCreate or fmShareDenyWrite);
end;

destructor TTempFileStream.Destroy;
begin
  inherited Destroy;

  if FileExists(FTempFileName) then
    TFileUtils.Delete(FTempFileName);
end;

end.
