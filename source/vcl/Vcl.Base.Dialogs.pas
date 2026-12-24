unit Vcl.Base.Dialogs;

{ The common dialogs of Windows.

  - ShowMessageBox: a message with an icon and a set of buttons; the button
    pressed comes back as a modal result (IDOK, IDYES ...). Owned by the
    thread's active window.
  - TFileOpenDialog / TFileSaveDialog: the shell's file dialog (IFileDialog).
    Filter is "description|mask;mask|description|mask" (Delphi's syntax),
    FilterIndex counts from 1, the options are the dialog's FOS_ flags by name.
    Execute is True when the user chose; FileName / Files hold the choice. }

interface

uses
  SysUtils, Classes, Math, Win32.Foundation, Win32.Core.Shell, Win32.UI.Shell, Win32.UI.Shell.Common,
  Win32.System.Com, Win32.UI.WindowsAndMessaging, Win32.UI.Input.KeyboardAndMouse, Win32.Macros;

type
  TMessageKind = (mkNone, mkInformation, mkWarning, mkError, mkConfirmation);
  TMessageButton = (mbnOk, mbnCancel, mbnYes, mbnNo, mbnAbort, mbnRetry, mbnIgnore);
  TMessageButtons = set of TMessageButton;

  TFileDialogOption = (fdoOverWritePrompt, fdoStrictFileTypes, fdoNoChangeDir, fdoPickFolders,
    fdoForceFileSystem, fdoAllNonStorageItems, fdoNoValidate, fdoAllowMultiSelect, fdoPathMustExist,
    fdoFileMustExist, fdoCreatePrompt, fdoShareAware, fdoNoReadOnlyReturn, fdoNoTestFileCreate,
    fdoHideMRUPlaces, fdoHidePinnedPlaces, fdoNoDereferenceLinks, fdoDontAddToRecent, fdoForceShowHidden,
    fdoDefaultNoMiniMode, fdoForcePreviewPaneOn);
  TFileDialogOptions = set of TFileDialogOption;

  TFileDialog = class(TComponent)
  private
    FFiles: TStringList;
    function GetFiles: TStrings;
  protected
    FFileName: string;
    FFilter: string;
    FFilterIndex: Integer;
    FDefaultExt: string;
    FInitialDir: string;
    FTitle: string;
    FOkButtonLabel: string;
    FOptions: TFileDialogOptions;
    function CreateDialog: IFileDialog; virtual; abstract;
    procedure ReadResults(const ADialog: IFileDialog); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function Execute: Boolean; overload;
    function Execute(AOwnerWindow: HWND): Boolean; overload; virtual;
    property FileName: string read FFileName write FFileName;
    property Files: TStrings read GetFiles;
  published
    property DefaultExt: string read FDefaultExt write FDefaultExt;
    property Filter: string read FFilter write FFilter;
    property FilterIndex: Integer read FFilterIndex write FFilterIndex default 1;
    property InitialDir: string read FInitialDir write FInitialDir;
    property OkButtonLabel: string read FOkButtonLabel write FOkButtonLabel;
    property Options: TFileDialogOptions read FOptions write FOptions;
    property Title: string read FTitle write FTitle;
  end;

  TFileOpenDialog = class(TFileDialog)
  protected
    function CreateDialog: IFileDialog; override;
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TFileSaveDialog = class(TFileDialog)
  protected
    function CreateDialog: IFileDialog; override;
  public
    constructor Create(AOwner: TComponent); override;
  end;

type
  { draws ShowMessageBox's box: the result the button's IDxxx, or -1 (it cannot: Windows' box then) }
  TMessageBoxHandler = function(const AText: string; AKind: TMessageKind; AButtons: TMessageButtons;
    const ACaption: string; ADefault: TMessageButtons): Integer;

var
  { the platform's own box, themed (Vcl.TaskDialog sets it when it is linked); nil: Windows' MessageBoxW - its look
    and no dark mode, the one box that did not follow the theme }
  MessageBoxHandler: TMessageBoxHandler = nil;

{ a message box; the result is the button's IDxxx (IDCANCEL when closed). ADefault: the button Enter takes (empty: the
  first - Yes, OK) }
function ShowMessageBox(const AText: string; AKind: TMessageKind = mkInformation;
  AButtons: TMessageButtons = [mbnOk]; const ACaption: string = ''; ADefault: TMessageButtons = []): Integer;

implementation

const
  CLSID_FileOpenDialog: TGUID = '{DC1C5A9C-E88A-4DDE-A5A1-60F82A20AEF7}';
  CLSID_FileSaveDialog: TGUID = '{C0B4E2F3-BA21-4773-8DBA-335EC946EB8B}';

  { TFileDialogOption -> FOS_ flag }
  OptionFlags: array[TFileDialogOption] of Cardinal = ($2, $4, $8, $20, $40, $80, $100, $200, $800, $1000,
    $2000, $4000, $8000, $10000, $20000, $40000, $100000, $2000000, $10000000, $20000000, $40000000);

{ ---- message box ---- }

function ShowMessageBox(const AText: string; AKind: TMessageKind; AButtons: TMessageButtons;
  const ACaption: string; ADefault: TMessageButtons): Integer;
begin
  if Assigned(MessageBoxHandler) then
  begin
    Result := MessageBoxHandler(AText, AKind, AButtons, ACaption, ADefault);
    if Result >= 0 then
      Exit;
  end;
  { MessageBoxW has fixed button sets: the smallest that holds the ones asked }
  var Style: Cardinal :=
    if [mbnAbort, mbnRetry, mbnIgnore] * AButtons = [mbnAbort, mbnRetry, mbnIgnore] then MB_ABORTRETRYIGNORE
    else if (mbnYes in AButtons) and (mbnCancel in AButtons) then MB_YESNOCANCEL
    else if mbnYes in AButtons then MB_YESNO
    else if mbnRetry in AButtons then MB_RETRYCANCEL
    else if mbnCancel in AButtons then MB_OKCANCEL
    else MB_OK;
  Style := Style or (case AKind of
    mkInformation: MB_ICONINFORMATION;
    mkWarning: MB_ICONWARNING;
    mkError: MB_ICONERROR;
    mkConfirmation: MB_ICONQUESTION;
    else 0);
  { the default by its place in the set }
  var Place := 0;
  if ADefault <> [] then
    if (mbnYes in AButtons) or (Style and $F = MB_ABORTRETRYIGNORE) then
      Place := if [mbnNo, mbnRetry] * ADefault <> [] then 1
        else if [mbnCancel, mbnIgnore] * ADefault <> [] then 2 else 0
    else if mbnCancel in ADefault then
      Place := 1;
  Style := Style or Cardinal(Place shl 8);
  var Caption := ACaption;
  if Caption = '' then
    Caption := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
  Result := Integer(MessageBoxW(GetActiveWindow, PWideChar(AText), PWideChar(Caption),
    MESSAGEBOX_STYLE(Style or MB_TASKMODAL)));
end;

{ ---- TFileDialog ---- }

constructor TFileDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FFilterIndex := 1;
end;

destructor TFileDialog.Destroy;
begin
  FFiles.Free;
  inherited Destroy;
end;

function TFileDialog.GetFiles: TStrings;
begin
  if not Assigned(FFiles) then
    FFiles := TStringList.Create;
  Result := FFiles;
end;

function TFileDialog.Execute: Boolean;
begin
  Result := Execute(GetActiveWindow);
end;

function ShellItemPath(const AItem: IShellItem): string;
var
  Name: PWSTR;
begin
  Result := '';
  if Succeeded(AItem.GetDisplayName(SIGDN_FILESYSPATH, Name)) then
  begin
    Result := Name;
    CoTaskMemFree(Name);
  end;
end;

function TFileDialog.Execute(AOwnerWindow: HWND): Boolean;
var
  Specs: array of COMDLG_FILTERSPEC;
  Folder: IShellItem;
  Flags: FILEOPENDIALOGOPTIONS;
begin
  var Dialog := CreateDialog;
  if not Assigned(Dialog) then
    Exit(False);

  { "Text files|*.txt|All|*.*" -> pairs; the strings live until Show returns }
  var Parts := FFilter.Split(['|']);
  SetLength(Specs, Length(Parts) div 2);
  for var Index := 0 to High(Specs) do
  begin
    Specs[Index].pszName := PWideChar(Parts[Index * 2]);
    Specs[Index].pszSpec := PWideChar(Parts[Index * 2 + 1]);
  end;
  if Length(Specs) > 0 then
  begin
    Dialog.SetFileTypes(Length(Specs), @Specs[0]);
    Dialog.SetFileTypeIndex(Cardinal(Max(1, FFilterIndex)));
  end;

  Dialog.GetOptions(Flags);
  var Wanted := Cardinal(Flags);
  for var Option in FOptions do
    Wanted := Wanted or OptionFlags[Option];
  Dialog.SetOptions(FILEOPENDIALOGOPTIONS(Wanted));

  if FTitle <> '' then
    Dialog.SetTitle(PWideChar(FTitle));
  if FOkButtonLabel <> '' then
    Dialog.SetOkButtonLabel(PWideChar(FOkButtonLabel));
  if FDefaultExt <> '' then
    Dialog.SetDefaultExtension(PWideChar(FDefaultExt.TrimLeft(['.'])));

  { the folder: the file name's, else InitialDir; the name without its folder }
  var StartFolder := FInitialDir;
  var StartName := FFileName;
  if ExtractFilePath(StartName) <> '' then
  begin
    StartFolder := ExtractFileDir(StartName);
    StartName := ExtractFileName(StartName);
  end;
  if (StartFolder <> '') and Succeeded(SHCreateItemFromParsingName(PWideChar(StartFolder), nil, IShellItem, Folder)) then
    Dialog.SetFolder(Folder);
  if StartName <> '' then
    Dialog.SetFileName(PWideChar(StartName));

  Result := Succeeded(Dialog.Show(AOwnerWindow));
  if Result then
    ReadResults(Dialog);
end;

procedure TFileDialog.ReadResults(const ADialog: IFileDialog);
var
  Item: IShellItem;
  Items: IShellItemArray;
  OpenDialog: IFileOpenDialog;
  Count: Cardinal;
  TypeIndex: Cardinal;
begin
  Files.Clear;
  { several files: an open dialog's results; one: its result }
  if (fdoAllowMultiSelect in FOptions) and Supports(ADialog, IFileOpenDialog, OpenDialog) and
    Succeeded(OpenDialog.GetResults(Items)) and Succeeded(Items.GetCount(Count)) then
  begin
    for var Index := 0 to Integer(Count) - 1 do
      if Succeeded(Items.GetItemAt(Index, Item)) then
        Files.Add(ShellItemPath(Item));
    FFileName := if Files.Count > 0 then Files[0] else '';
  end
  else if Succeeded(ADialog.GetResult(Item)) then
  begin
    FFileName := ShellItemPath(Item);
    Files.Add(FFileName);
  end;
  if Succeeded(ADialog.GetFileTypeIndex(TypeIndex)) then
    FFilterIndex := TypeIndex;
end;

{ ---- TFileOpenDialog ---- }

constructor TFileOpenDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Options := [fdoPathMustExist, fdoFileMustExist];
end;

function TFileOpenDialog.CreateDialog: IFileDialog;
var
  Dialog: IFileOpenDialog;
begin
  Result := nil;
  if Succeeded(CoCreateInstance(CLSID_FileOpenDialog, nil, CLSCTX_INPROC_SERVER, IFileOpenDialog, Dialog)) then
    Result := Dialog;
end;

{ ---- TFileSaveDialog ---- }

constructor TFileSaveDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Options := [fdoOverWritePrompt, fdoPathMustExist, fdoNoReadOnlyReturn];
end;

function TFileSaveDialog.CreateDialog: IFileDialog;
var
  Dialog: IFileSaveDialog;
begin
  Result := nil;
  if Succeeded(CoCreateInstance(CLSID_FileSaveDialog, nil, CLSCTX_INPROC_SERVER, IFileSaveDialog, Dialog)) then
    Result := Dialog;
end;

end.
