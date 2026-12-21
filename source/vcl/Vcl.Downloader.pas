/// <summary>
///   범용 HTTP 다운로드 엔진. UI 없음. HTTP Range resume + SHA256 검증 +
///   원자적 .part→rename. GitHub 릴리스 에셋(Accept-Ranges 지원)에 최적.
///   진행률은 raw (received, total) 만 보고 — 속도/ETA 는 호출자(다이얼로그)가 계산.
/// </summary>
unit Vcl.Downloader;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

resourcestring
  SDownloadDirCreateFailed = '디렉토리 생성 실패: %s';
  SDownloadFailed = '다운로드 실패: %s';
  SDownloadSha256Mismatch = 'SHA256 불일치 — 기대 %s, 실제 %s';
  SDownloadReplaceFailed = '파일 교체 실패: %s';

type
  /// <summary>다운로드 진행률 콜백. ATotalBytes=-1 이면 길이 미상.</summary>
  TDownloadProgress = reference to procedure(ABytesReceived, ATotalBytes: Int64);

  /// <summary>다운로드 결과.</summary>
  TDownloadResult = (
    ddrCompleted,
    ddrCancelled,
    ddrFailed
  );

  /// <summary>범용 다운로드 엔진(정적 메서드).</summary>
  TDownloader = class
  public
    /// <summary>파일 SHA256 hex(소문자). 파일이 없으면 빈 문자열.</summary>
    class function FileSha256(const AFilePath: string): string; static;

    /// <summary>
    ///   AUrl 을 ADestPath 로 다운로드합니다. 받는 동안에는 목적지를 건드리지 않고
    ///   스테이징 경로에 모았다가, 검증을 통과한 것만 목적지로 옮깁니다.
    ///   AExpectedSha256='' 이면 검증을 건너뜁니다. AOnProgress 는 nil 이어도 됩니다.
    /// </summary>
    /// <param name="AUrl">다운로드 URL</param>
    /// <param name="ADestPath">
    ///   최종 저장 경로. 받는 중에는 <c>&lt;경로&gt;.dl.part</c>(+<c>.meta</c>)에 모이고
    ///   전송이 끝나면 <c>&lt;경로&gt;.dl</c> 이 되며, 검증을 통과해야 이 경로가 됩니다.
    /// </param>
    /// <param name="AExpectedSha256">기대 SHA256 hex — 빈 문자열이면 검증 skip</param>
    /// <param name="AOnProgress">진행률 콜백 — nil 가능</param>
    /// <param name="ACancel">취소 플래그 포인터 — ^ &lt;&gt; 0 이면 중단(받던 조각은 보존)</param>
    /// <param name="AError">실패 시 사유</param>
    /// <returns>ddrCompleted / ddrCancelled / ddrFailed</returns>
    /// <remarks>
    ///   주의: 취소·실패 어느 쪽이든 받던 조각을 남겨 두므로 다음 호출이 이어받습니다.
    ///   SHA256 이 어긋난 것만은 남기지 않습니다 — 남기면 다음 호출이 그것을 완성본으로
    ///   알고 이어받아 영영 고쳐지지 않습니다.
    ///   주의: HTTP 상태 코드는 더 이상 <c>AError</c> 에 실리지 않습니다(전송은 SCHttp 가 하고
    ///   성공 여부만 돌려줍니다). 사유 문자열에는 URL 이 들어갑니다.
    /// </remarks>
    class function Download(const AUrl, ADestPath, AExpectedSha256: string; AOnProgress: TDownloadProgress; ACancel: PInteger; out AError: string): TDownloadResult; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Classes,
  System.Hash,
  System.IOUtils,
  Net.HttpClient,
  Net.HttpRequest;
{$ENDREGION}

// 주의: <b>RTL 의 System.Net.HttpClient 를 쓰지 않는다</b> — 네이티브 HTTP(Net.HttpRequest)로 받는다.
//
// 그것을 uses 하면 RTL 의 Winapi.WinHTTP 가 딸려 오는데, 그 C++ 헤더가
// Winapi.WinInet(거의 모든 패키지가 문다)과 함께 실리면 URL_COMPONENTS ·
// HTTP_VERSION_INFO · INTERNET_SCHEME 이 서로 다른 타입으로 두 번 정의된다.
// Windows SDK 의 두 헤더 계열은 애초에 함께 쓰라고 만든 것이 아니라, 이 유닛 하나가
// FBControls.Widgets 패키지의 C++ 헤더 전체를 못 쓰게 만든다.
// (WinHTTP 는 단독으로도 깨진다 — RTL 이 WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_3 을 상수로
//  선언하는데 SDK 는 같은 이름을 매크로로 정의한다. #undef·include 순서 우회는 실패했다.)
//
// 이어받기 · Range · If-Range · 200 폴백 · 완료 시 rename 은 Net.HttpRequest 의
// DownloadResumable 이 한다 — 이 유닛에서 다시 짜지 않는다.

const
  { 유휴 기준 — 이만큼 아무것도 오지 않으면 끊는다. }
  DOWNLOAD_TIMEOUT_MS = 60000;

var
  GClient: IHttpClient;
  GClientLock: TObject;

/// <summary>다운로드 전용 클라이언트. 처음 받을 때 만든다(IO 스레드를 미리 띄우지 않으려고).</summary>
function DownloadClient: IHttpClient;
begin
  TMonitor.Enter(GClientLock);
  try
    if GClient = nil then
    begin
      GClient := THttpClient.Create(2);
      GClient.TimeoutMs := DOWNLOAD_TIMEOUT_MS;
    end;

    Result := GClient;
  finally
    TMonitor.Exit(GClientLock);
  end;
end;

{$REGION 'TDownloader'}
class function TDownloader.FileSha256(const AFilePath: string): string;
var
  LStream: TFileStream;
  LHash: THashSHA2;
  LBuf: TBytes;
  LRead: Integer;
begin
  Result := '';
  if not TFile.Exists(AFilePath) then
    Exit;

  LStream := TFileStream.Create(AFilePath, fmOpenRead or fmShareDenyNone);
  try
    LHash := THashSHA2.Create(THashSHA2.TSHA2Version.SHA256);
    SetLength(LBuf, 64 * 1024);
    repeat
      LRead := LStream.Read(LBuf[0], Length(LBuf));
      if LRead > 0 then
        LHash.Update(LBuf, LRead);
    until LRead <= 0;
    Result := LowerCase(LHash.HashAsString);
  finally
    LStream.Free;
  end;
end;

class function TDownloader.Download(const AUrl, ADestPath, AExpectedSha256: string;
  AOnProgress: TDownloadProgress; ACancel: PInteger;
  out AError: string): TDownloadResult;
var
  LProgress: TDownloadProgress;   // 클로저가 캡처하므로 var 블록에 둔다
begin
  Result := ddrFailed;
  AError := '';
  LProgress := AOnProgress;

  try
    ForceDirectories(ExtractFilePath(ADestPath));
  except
    on E: Exception do
    begin
      AError := SRes(@SDownloadDirCreateFailed, [E.Message]);

      Exit;
    end;
  end;

  { 주의: 받는 동안 목적지를 건드리지 않는다 — DownloadResumable 은 다 받으면 목적지로 곧장
    rename 하므로, 그것을 그대로 쓰면 SHA256 검증에 실패했을 때 <b>이미 멀쩡한 기존 파일을
    지운 뒤</b>가 된다. 스테이징 경로로 받고, 검증을 통과한 것만 목적지로 옮긴다. }
  var LStage := ADestPath + '.dl';

  var LReply: IHttpReply;
  try
    LReply := THttpRequest.New('GET', AUrl, DownloadClient)
      .UserAgent('Vcl.Downloader')
      .DownloadResumable(LStage,
        procedure (AReceived, ATotal: Int64)
        begin
          if Assigned(LProgress) then
          begin
            LProgress(AReceived, ATotal);
          end;
        end,
        ACancel);
  except
    on E: Exception do
    begin
      if (ACancel <> nil) and (ACancel^ <> 0) then
      begin
        Exit(ddrCancelled);
      end;

      AError := SRes(@SDownloadFailed, [E.Message]);

      Exit(ddrFailed);
    end;
  end;

  { 취소도 실패처럼 상태 0 으로 온다 — 플래그를 다시 봐서 가른다. 어느 쪽이든
    받다 만 조각은 남겨 두므로 다음 호출에서 이어받는다. }
  if (ACancel <> nil) and (ACancel^ <> 0) then
  begin
    Exit(ddrCancelled);
  end;

  if not LReply.IsSuccess then
  begin
    var LReason: string;
    if LReply.StatusCode = 0 then
    begin
      LReason := LReply.Error;
    end
    else
    begin
      LReason := Format('HTTP %d', [LReply.StatusCode]);
    end;

    AError := SRes(@SDownloadFailed, [Format('%s (%s)', [AUrl, LReason])]);

    Exit(ddrFailed);
  end;

  if AExpectedSha256 <> '' then
  begin
    var LActual := FileSha256(LStage);
    if not SameText(LActual, AExpectedSha256) then
    begin
      AError := SRes(@SDownloadSha256Mismatch, [AExpectedSha256, LActual]);

      { 손상된 것은 남기지 않는다 — 남기면 다음 호출이 그것을 완성본으로 알고 이어받는다. }
      try
        TFile.Delete(LStage);
      except
        // 지우지 못해도 실패 결과는 그대로다 — 사유는 이미 AError 에 있다.
      end;

      Exit(ddrFailed);
    end;
  end;

  try
    if TFile.Exists(ADestPath) then
    begin
      TFile.Delete(ADestPath);
    end;

    TFile.Move(LStage, ADestPath);
  except
    on E: Exception do
    begin
      AError := SRes(@SDownloadReplaceFailed, [E.Message]);

      Exit(ddrFailed);
    end;
  end;

  Result := ddrCompleted;
end;
{$ENDREGION}

var
  DownloaderResStrings: array[0..3] of TResStringItem;

initialization
  DownloaderResStrings[0].Res := @SDownloadDirCreateFailed; DownloaderResStrings[0].Name := 'SDownloadDirCreateFailed';
  DownloaderResStrings[1].Res := @SDownloadFailed; DownloaderResStrings[1].Name := 'SDownloadFailed';
  DownloaderResStrings[2].Res := @SDownloadSha256Mismatch; DownloaderResStrings[2].Name := 'SDownloadSha256Mismatch';
  DownloaderResStrings[3].Res := @SDownloadReplaceFailed; DownloaderResStrings[3].Name := 'SDownloadReplaceFailed';
  SCRegisterResStrings('Vcl.Downloader', DownloaderResStrings);
  GClientLock := TObject.Create;

finalization
  GClient := nil;
  GClientLock.Free;
  SCUnregisterResStrings(DownloaderResStrings);

end.
