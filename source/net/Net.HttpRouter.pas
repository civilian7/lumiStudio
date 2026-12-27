{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.HttpRouter;

interface

uses
  Net.HttpServer.Base,
  Net.HttpServer;

type
  /// <summary>
  ///   라우터
  /// </summary>
  /// <remarks>
  ///   THttpServer.Route(), Get(), Post() 등에서 사용
  /// </remarks>
  TNetRouter = class
  public
    /// <summary>
    ///   정적 파일 라우터
    /// </summary>
    /// <param name="ALocalDir">
    ///   로컬 디렉터리
    /// </param>
    class function &Static(const ALocalDir, AFileParamName: string): THttpRouterProc; static;

    /// <summary>
    ///   파일 목록 라우터
    /// </summary>
    /// <param name="APath">
    ///   요청 경로. 이 매개변수는 디렉터리 목록 페이지에서 루트 경로를 지정하기 위한 것임
    /// </param>
    /// <param name="ALocalDir">
    ///   로컬 디렉터리
    /// </param>
    class function Dir(const APath, ALocalDir, ADirParamName: string): THttpRouterProc; static;

    /// <summary>
    ///   기본 첫 페이지 파일을 포함하는 정적 파일 라우터
    /// </summary>
    /// <param name="ALocalDir">
    ///   기본 첫 페이지 파일을 포함하는 로컬 디렉터리
    /// </param>
    /// <param name="ADefIndexFiles">
    ///   기본 첫 페이지 파일. 순서대로 선택하며, 먼저 찾은 것을 사용
    /// </param>
    class function Index(const ALocalDir, AFileParamName: string; const ADefIndexFiles: TArray<string>): THttpRouterProc; static;
  end;

implementation

uses
  System.SysUtils,
  System.StrUtils,
  System.Classes,

  Net.HttpRouterDirUtils,
  Net.HttpUtils,

  System.IOUtils;

{ TNetRouter }

/// <summary>해석된 절대 경로 AFile 이 기준 디렉터리 ABaseDir 내부에 있는지 검사합니다.</summary>
/// <param name="AFile">검사할 절대 파일 경로(이미 GetFullPath 로 정규화된 값)</param>
/// <param name="ABaseDir">허용된 기준 디렉터리(로컬 루트)</param>
/// <returns>AFile 이 ABaseDir 내부(또는 동일)이면 True, 경로 탈출이면 False</returns>
function IsPathInsideBase(const AFile, ABaseDir: string): Boolean;
var
  LBase: string;
  LFile: string;
begin
  // 빈 base / file 입력 즉시 거부 — GetFullPath('') 가 현재 작업 디렉터리를 반환해
  // 모든 파일을 그 안으로 간주하는 fail-open 차단.
  if (Trim(ABaseDir) = '') or (Trim(AFile) = '') then Exit(False);

  // 기준 디렉터리도 정규 절대 경로로 변환 후 후행 구분자를 강제하여
  // '/baseEvil' 이 '/base' 에 매칭되는 prefix 오탐을 방지합니다.
  LBase := ExpandFileName(ABaseDir);
  if (LBase = '') then Exit(False);

  LBase := IncludeTrailingPathDelimiter(LBase);
  LFile := IncludeTrailingPathDelimiter(AFile);

  // Windows 는 경로 비교가 대소문자 구분 없음
  Result := StartsText(LBase, LFile);
end;

class function TNetRouter.Index(const ALocalDir, AFileParamName: string;
  const ADefIndexFiles: TArray<string>): THttpRouterProc;
var
  LDefIndexFiles: TArray<string>;
begin
  if (ADefIndexFiles <> nil) then
    LDefIndexFiles := ADefIndexFiles
  else
    LDefIndexFiles := [
      'index.html',
      'main.html',
      'index.js',
      'main.js',
      'index.htm',
      'main.htm'
    ];

  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      LPath, LFile, LDefMainFile: string;
    begin
      LPath := ALocalDir;
      LFile := THttpUtils.GetPathWithoutParams(ARequest.Params[AFileParamName]);
      // 주의: NUL 뿐 아니라 Windows 가 같은 파일로 푸는 별칭(끝 '.'·공백, 8.3 이름, ':' 스트림,
      //   장치 이름)도 거른다 — 경로로 접근을 판정하는 앞단이 그 별칭을 보지 못한다.
      if not THttpUtils.IsSafeFileRelPath(LFile) then
      begin
        AHandled := False;
        Exit;
      end;

      if (LFile = '') then
      begin
        for LDefMainFile in LDefIndexFiles do
        begin
          LFile := ExpandFileName(THttpUtils.CombinePath(LPath, LDefMainFile));
          // 경로 탈출(디렉터리 트래버설) 차단
          if not IsPathInsideBase(LFile, LPath) then
            Continue;

          if FileExists(LFile) then
          begin
            AResponse.SendFile(LFile);
            AHandled := True;
            Exit;
          end;
        end;
      end else
      begin
        LFile := ExpandFileName(THttpUtils.CombinePath(LPath, LFile));
        // 경로 탈출(디렉터리 트래버설) 차단
        if not IsPathInsideBase(LFile, LPath) then
        begin
          AHandled := False;
          Exit;
        end;

        if FileExists(LFile) then
        begin
          AResponse.SendFile(LFile);
          AHandled := True;
          Exit;
        end;
      end;

      AHandled := False;
    end;
end;

class function TNetRouter.Static(
  const ALocalDir, AFileParamName: string): THttpRouterProc;
begin
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      LFile: string;
    begin
      AHandled := True;

      LFile := THttpUtils.GetPathWithoutParams(ARequest.Params[AFileParamName]);
      // 주의: NUL 뿐 아니라 Windows 가 같은 파일로 푸는 별칭(끝 '.'·공백, 8.3 이름, ':' 스트림,
      //   장치 이름)도 거른다 — 경로로 접근을 판정하는 앞단이 그 별칭을 보지 못한다.
      if not THttpUtils.IsSafeFileRelPath(LFile) then
      begin
        AHandled := False;
        Exit;
      end;

      LFile := THttpUtils.CombinePath(ALocalDir, LFile);
      if (LFile = '') then
      begin
        AHandled := False;
        Exit;
      end;
      LFile := ExpandFileName(LFile);

      // 경로 탈출(디렉터리 트래버설) 차단: 해석된 경로가 ALocalDir 내부에 있어야 함
      if not IsPathInsideBase(LFile, ALocalDir) then
      begin
        AHandled := False;
        Exit;
      end;

      // 파일이 없으면 폴스루(미들웨어 의미론): 다음 미들웨어/라우터가 처리하도록.
      // Index 와 동일하게 동작하며, 정적+동적 라우트를 같은 경로 프리픽스에 혼용 가능.
      if not FileExists(LFile) then
      begin
        AHandled := False;
        Exit;
      end;

      AResponse.SendFile(LFile);
    end;
end;

class function TNetRouter.Dir(
  const APath, ALocalDir, ADirParamName: string): THttpRouterProc;
begin
  Result :=
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      LFile: string;
    begin
      AHandled := True;

      LFile := THttpUtils.GetPathWithoutParams(ARequest.Params[ADirParamName]);
      // 주의: NUL 뿐 아니라 Windows 가 같은 파일로 푸는 별칭(끝 '.'·공백, 8.3 이름, ':' 스트림,
      //   장치 이름)도 거른다 — 경로로 접근을 판정하는 앞단이 그 별칭을 보지 못한다.
      if not THttpUtils.IsSafeFileRelPath(LFile) then
      begin
        AHandled := False;
        Exit;
      end;

      LFile := THttpUtils.CombinePath(ALocalDir, LFile);
      if (LFile = '') then
      begin
        AHandled := False;
        Exit;
      end;

      LFile := ExpandFileName(LFile);

      // 경로 탈출(디렉터리 트래버설) 차단: 해석된 경로가 ALocalDir 내부에 있어야 함
      if not IsPathInsideBase(LFile, ALocalDir) then
      begin
        AHandled := False;
        Exit;
      end;

      if (DirectoryExists(LFile)) then
        AResponse.Send(BuildDirList(LFile, ARequest.Path, APath))
      else if FileExists(LFile) then
        AResponse.SendFile(LFile)
      else
        AHandled := False;
    end;
end;

end.
