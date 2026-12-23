/// <summary>
///   폴더 선택 다이얼로그. 다국어 제목 + 초기 경로 지원.
/// </summary>
unit Vcl.SelectDirectory;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

/// <summary>
///   폴더 선택 다이얼로그를 표시합니다.
/// </summary>
/// <param name="ATitle">
///   다이얼로그 제목 (SLang 처리된 문자열)
/// </param>
/// <param name="AInitialDir">
///   초기 디렉토리 (빈 문자열이면 현재 디렉토리)
/// </param>
/// <param name="ASelectedDir">
///   선택된 디렉토리 경로 (out)
/// </param>
/// <returns>
///   사용자가 선택하면 True
/// </returns>
function SelectDir(const ATitle: string; const AInitialDir: string; out ASelectedDir: string): Boolean;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.ActiveX,
  Winapi.ShlObj,
  Vcl.WinForms,
  Vcl.Dialogs;
{$ENDREGION}

function SelectDir(const ATitle: string; const AInitialDir: string; out ASelectedDir: string): Boolean;
begin
  Result := False;
  ASelectedDir := '';

  var LDialog := TFileOpenDialog.Create(nil);
  try
    LDialog.Title := ATitle;
    LDialog.Options := [fdoPickFolders, fdoPathMustExist, fdoForceFileSystem];

    { 주의: 셸은 상대 경로를 받지 못하고(조용히 무시) 빈 값이면 마지막으로 쓴 폴더를 연다 — 문서대로 현재 폴더를
      기준으로 절대 경로로 바꿔 준다. }
    var LInitial := AInitialDir;
    if LInitial = '' then
    begin
      LInitial := GetCurrentDir;
    end;

    LDialog.DefaultFolder := ExpandFileName(LInitial);

    if LDialog.Execute then
    begin
      ASelectedDir := LDialog.FileName;
      Result := True;
    end;
  finally
    LDialog.Free;
  end;
end;

end.
