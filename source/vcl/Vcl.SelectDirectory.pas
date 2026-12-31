/// <summary>
///   Folder selection dialog. Supports multilingual title and initial path.
/// </summary>
unit Vcl.SelectDirectory;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

/// <summary>
///   Shows the folder selection dialog.
/// </summary>
/// <param name="ATitle">
///   Dialog title (SLang processed string)
/// </param>
/// <param name="AInitialDir">
///   Initial directory (current directory if empty)
/// </param>
/// <param name="ASelectedDir">
///   Selected directory path (out)
/// </param>
/// <returns>
///   True if the user selects one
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
