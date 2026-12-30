unit Vcl.Shell.DragFiles;

{ Files and folders dragged out of a program, to Windows Explorer, the desktop or any program that takes dropped
  files: the shell's own data object for them (CF_HDROP and the shell's formats, as Explorer's drag has) and OLE's
  drag loop. Files that are not on the disk: Vcl.Shell.VirtualFiles. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.ActiveX,
  Winapi.ShlObj,
  SysUtils;
{$ENDREGION}

type
  { the drag goes on while the left button is down; Esc cancels; the shell's cursors }
  TFileDropSource = class(TInterfacedObject, IDropSource)
  public
    function QueryContinueDrag(fEscapePressed: BOOL; grfKeyState: Longint): HRESULT; stdcall;
    function GiveFeedback(dwEffect: Longint): HRESULT; stdcall;
  end;

{ the shell's data object of these files and folders (absolute paths, all existing): nil when one is not there }
function ShellDataObject(const AFiles: TArray<string>): IDataObject;

{ drags the files out with OLE until the button is let go: the effect the target took (DROPEFFECT_COPY, _MOVE,
  _LINK) or DROPEFFECT_NONE. Called while the left button is down (a control's drag start).
  Note: a target that moved the files has taken them away - a caller that lists them looks again. }
function DragFilesOut(const AFiles: TArray<string>): DWORD;

implementation

function TFileDropSource.QueryContinueDrag(fEscapePressed: BOOL; grfKeyState: Longint): HRESULT;
begin
  if fEscapePressed then
    Result := DRAGDROP_S_CANCEL
  else if (Cardinal(grfKeyState) and Cardinal(MK_LBUTTON)) = 0 then
    Result := DRAGDROP_S_DROP
  else
    Result := S_OK;
end;

function TFileDropSource.GiveFeedback(dwEffect: Longint): HRESULT;
begin
  Result := DRAGDROP_S_USEDEFAULTCURSORS;
end;

function ShellDataObject(const AFiles: TArray<string>): IDataObject;
begin
  Result := nil;
  if Length(AFiles) = 0 then
    Exit;

  var Lists: TArray<PITEMIDLIST> := nil;
  SetLength(Lists, Length(AFiles));
  try
    for var Index := 0 to High(AFiles) do
    begin
      var Path := ExcludeTrailingPathDelimiter(AFiles[Index]);
      if not FileExists(Path) and not DirectoryExists(Path) then
        Exit;
      if Failed(SHParseDisplayName(PWideChar(Path), nil, Lists[Index], 0, nil)) then
        Exit;
    end;

    var Items: IShellItemArray;
    if Failed(SHCreateShellItemArrayFromIDLists(Length(Lists), @Lists[0], Items)) then
      Exit;
    var Data: IDataObject;
    if Succeeded(Items.BindToHandler(nil, BHID_DataObject, IDataObject, Data)) then
      Result := Data;
  finally
    for var List in Lists do
      if List <> nil then
        CoTaskMemFree(List);
  end;
end;

function DragFilesOut(const AFiles: TArray<string>): DWORD;
begin
  Result := DROPEFFECT_NONE;
  var Data := ShellDataObject(AFiles);
  if Data = nil then
    Exit;

  { OLE's drag needs OLE, not only COM, on this thread (once more is counted and harmless) }
  OleInitialize(nil);
  var Effect: DROPEFFECT := DROPEFFECT_NONE;
  if DoDragDrop(Data, TFileDropSource.Create, DROPEFFECT_COPY or DROPEFFECT_MOVE or DROPEFFECT_LINK, Effect) = DRAGDROP_S_DROP then
    Result := Effect;
end;

end.
