/// <summary>
///   General-purpose HTTP download engine. No UI. HTTP Range resume + SHA256 verification + atomic .part→rename.
///   Best for GitHub release assets (which support Accept-Ranges).
///   Progress reports only raw (received, total) — the caller (dialog) computes speed/ETA.
/// </summary>
unit Vcl.Downloader;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

resourcestring
  SDownloadDirCreateFailed = '폴더 생성 실패: %s';
  SDownloadFailed = '다운로드 실패: %s';
  SDownloadSha256Mismatch = 'SHA256 불일치 — 기대 %s, 실제 %s';
  SDownloadReplaceFailed = '파일 교체 실패: %s';

type
  /// <summary>Download progress callback. ATotalBytes=-1 means unknown length.</summary>
  TDownloadProgress = reference to procedure(ABytesReceived, ATotalBytes: Int64);

  /// <summary>Download result.</summary>
  TDownloadResult = (
    ddrCompleted,
    ddrCancelled,
    ddrFailed
  );

  /// <summary>General-purpose download engine (static methods).</summary>
  TDownloader = class
  public
    /// <summary>File SHA256 hex (lowercase). Empty string if the file does not exist.</summary>
    class function FileSha256(const AFilePath: string): string; static;

    /// <summary>
    ///   Downloads AUrl to ADestPath. While receiving, the destination is not touched; data is collected in a staging
    ///   path and only what passes verification is moved to the destination.
    ///   With AExpectedSha256='' verification is skipped. AOnProgress may be nil.
    /// </summary>
    /// <param name="AUrl">Download URL</param>
    /// <param name="ADestPath">
    ///   Final save path. While receiving it collects into <c>&lt;path&gt;.dl.part</c> (+<c>.meta</c>), becomes
    ///   <c>&lt;path&gt;.dl</c> when the transfer ends, and becomes this path only after passing verification.
    /// </param>
    /// <param name="AExpectedSha256">Expected SHA256 hex — verification skipped if empty</param>
    /// <param name="AOnProgress">Progress callback — may be nil</param>
    /// <param name="ACancel">Cancel flag pointer — stops if ^ &lt;&gt; 0 (the received piece is kept)</param>
    /// <param name="AError">Reason on failure</param>
    /// <returns>ddrCompleted / ddrCancelled / ddrFailed</returns>
    /// <remarks>
    ///   Warning: on cancel or failure alike, the received piece is kept so the next call resumes it. Only a SHA256
    ///   mismatch is not kept — keeping it would make the next call take it as complete and resume it, never to be
    ///   fixed.
    ///   Warning: the HTTP status code is no longer carried in <c>AError</c> (SCHttp does the transfer and returns only
    ///   success). The reason string contains the URL.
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
    LReply := THttpRequest.New('GET', AUrl)
      .UserAgent('Vcl.Downloader')
      .TimeoutMs(DOWNLOAD_TIMEOUT_MS)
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
  RegisterLangStrings('Vcl.Downloader', DownloaderResStrings);

finalization
  UnregisterLangStrings(DownloaderResStrings);

end.
