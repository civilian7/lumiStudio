unit Vcl.Base.Dialogs;

{ The common dialogs of Windows.

  - ShowMessageBox: a message with an icon and a set of buttons; the button
    pressed comes back as a modal result (IDOK, IDYES ...). Owned by the
    thread's active window. With ATimeout it closes by itself when nobody
    answers, and the result is TD_TIMEOUT.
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
    const ACaption: string; ADefault: TMessageButtons; ATimeout: Integer): Integer;

  { The time a dialog has left before it closes by itself. By the clock, not by counting timer ticks: a tick that comes
    late does not make the dialog stay longer. It begins with the first Poll, not with Start: a timer's message comes
    when nothing is left to paint, so that is when the dialog is there to be read - on a busy machine its window may
    take a while. What passes while it is paused (another modal above the dialog) is not counted. }
  TCountdown = record
  private
    FLimit: Integer;
    FCounted: UInt64;
    { from when on the time is not counted yet }
    FMark: UInt64;
    FPaused: Boolean;
    { the first Poll has been }
    FBegun: Boolean;
  public
    procedure Start(ALimit: Integer);
    procedure Pause;
    procedure Resume;
    { from the timer. ABlocked: something modal is above the dialog; the time since the last call is not counted then
      (it is not known when that began) }
    procedure Poll(ABlocked: Boolean);
    { milliseconds; 0: the time is up }
    function Remaining: Integer;
    { "Closing in 5 s", as the user reads it }
    function Text: string;
    property Paused: Boolean read FPaused;
    property Begun: Boolean read FBegun;
  end;

const
  { the result of a dialog that closed by itself: none of the buttons' (mrOk = 1 ... mrYesToAll = 14), below the task
    dialog's own (100 and up) }
  TD_TIMEOUT = 99;
  { how often the time left is looked at }
  CountdownInterval = 100;
  { ... and how soon the first time, which begins the counting }
  CountdownFirstInterval = 10;

var
  { the platform's own box, themed (Vcl.TaskDialog sets it when it is linked); nil: Windows' MessageBoxW - its look
    and no dark mode, the one box that did not follow the theme }
  MessageBoxHandler: TMessageBoxHandler = nil;

{ a message box; the result is the button's IDxxx (IDCANCEL when closed). ADefault: the button Enter takes (empty: the
  first - Yes, OK) }
function ShowMessageBox(const AText: string; AKind: TMessageKind = mkInformation;
  AButtons: TMessageButtons = [mbnOk]; const ACaption: string = ''; ADefault: TMessageButtons = []): Integer; overload;
{ the same, closed by itself after ATimeout milliseconds with TD_TIMEOUT (0: it stays). The time left is shown; a key
  or a press in the box stops the counting, for good }
function ShowMessageBox(const AText: string; AKind: TMessageKind; AButtons: TMessageButtons; const ACaption: string;
  ADefault: TMessageButtons; ATimeout: Integer): Integer; overload;

{ the text for so many milliseconds left }
function CountdownText(AMilliseconds: Integer): string;

implementation

uses
  System.Diagnostics, System.Lang, Vcl.FormFile, Vcl.Base.Controls, Vcl.Base.Forms;

const
  CLSID_FileOpenDialog: TGUID = '{DC1C5A9C-E88A-4DDE-A5A1-60F82A20AEF7}';
  CLSID_FileSaveDialog: TGUID = '{C0B4E2F3-BA21-4773-8DBA-335EC946EB8B}';

  { TFileDialogOption -> FOS_ flag }
  OptionFlags: array[TFileDialogOption] of Cardinal = ($2, $4, $8, $20, $40, $80, $100, $200, $800, $1000,
    $2000, $4000, $8000, $10000, $20000, $40000, $100000, $2000000, $10000000, $20000000, $40000000);

{ ---- the time left ---- }

function CountdownText(AMilliseconds: Integer): string;
begin
  { rounded up: with 900 ms left, "in 0 s" would read as already over }
  Result := Format(SLangDef('taskdialog.timeout', '%d초 후 닫힘'), [(Int64(Max(0, AMilliseconds)) + 999) div 1000]);
end;

{ milliseconds; GetTickCount64 goes on in steps of 16, and a dialog closed up to that much too early }
function ClockTime: UInt64;
begin
  var Frequency := TStopwatch.Frequency;
  var Count := TStopwatch.GetTimeStamp;
  Result := UInt64(Count div Frequency) * 1000 + UInt64((Count mod Frequency) * 1000 div Frequency);
end;

procedure TCountdown.Start(ALimit: Integer);
begin
  FLimit := ALimit;
  FCounted := 0;
  FMark := 0;
  FPaused := False;
  FBegun := False;
end;

procedure TCountdown.Pause;
begin
  if FPaused then
    Exit;
  if FBegun then
    FCounted := FCounted + (ClockTime - FMark);
  FPaused := True;
end;

procedure TCountdown.Resume;
begin
  if not FPaused then
    Exit;
  FMark := ClockTime;
  FPaused := False;
end;

procedure TCountdown.Poll(ABlocked: Boolean);
begin
  if ABlocked then
    FPaused := True
  else if FPaused then
    Resume
  else if not FBegun then
  begin
    FBegun := True;
    FMark := ClockTime;
  end
  else
  begin
    var Now := ClockTime;
    FCounted := FCounted + (Now - FMark);
    FMark := Now;
  end;
end;

function TCountdown.Remaining: Integer;
begin
  Result := if FCounted >= UInt64(FLimit) then 0 else FLimit - Integer(FCounted);
end;

function TCountdown.Text: string;
begin
  Result := CountdownText(Remaining);
end;

{ ---- Windows' own message box with a time ---- }

{ MessageBoxW runs its loop itself and knows no time: a timer of the thread (the box's loop dispatches it) writes the
  time left after the title and ends the box, and a hook on the thread's queue sees the user at work in it. }
type
  PTimedBox = ^TTimedBox;
  TTimedBox = record
    Window: HWND;
    Countdown: TCountdown;
    Title: UnicodeString;
    Shown: UnicodeString;
    Timer: UIntPtr;
    Hook: HHOOK;
    { ended by the timer: a box with only OK says IDOK for whatever ends it }
    TimedOut: Boolean;
    { the box this one opened over (a timer's or a message's code asked) }
    Outer: PTimedBox;
  end;

threadvar
  InnermostBox: PTimedBox;

{ the box's window: the message box takes every window of the thread out of use but its own }
function FindBoxWindow(AWindow: HWND; AParam: LPARAM): BOOL; stdcall;
begin
  var ClassName: array[0..15] of WideChar;
  Result := True;
  if IsWindowVisible(AWindow) and IsWindowEnabled(AWindow) and
    (GetClassNameW(AWindow, @ClassName[0], Length(ClassName)) > 0) and
    (UnicodeString(PWideChar(@ClassName[0])) = '#32770') then
  begin
    PTimedBox(AParam)^.Window := AWindow;
    Result := False;
  end;
end;

{ no more counting: the title as it was }
procedure EndBoxCountdown(ABox: PTimedBox);
begin
  if ABox^.Timer = 0 then
    Exit;
  KillTimer(0, ABox^.Timer);
  ABox^.Timer := 0;
  if (ABox^.Shown <> '') and IsWindow(ABox^.Window) then
    SetWindowTextW(ABox^.Window, PWideChar(ABox^.Title));
end;

procedure BoxTimerProc(AWindow: HWND; AMsg: Cardinal; AId: UIntPtr; ATime: Cardinal); stdcall;
begin
  var Box := InnermostBox;
  while Assigned(Box) and (Box^.Timer <> AId) do
    Box := Box^.Outer;
  if not Assigned(Box) then
    Exit;
  if Box^.Window = 0 then
    EnumThreadWindows(GetCurrentThreadId, @FindBoxWindow, LPARAM(Box));
  if Box^.Window = 0 then
    Exit;
  if not Box^.Countdown.Begun then
    Box^.Timer := SetTimer(0, Box^.Timer, CountdownInterval, @BoxTimerProc);
  Box^.Countdown.Poll(not IsWindowEnabled(Box^.Window));
  if Box^.Countdown.Paused then
    Exit;
  if Box^.Countdown.Remaining = 0 then
  begin
    EndBoxCountdown(Box);
    Box^.TimedOut := EndDialog(Box^.Window, TD_TIMEOUT);
    Exit;
  end;
  var Text := UnicodeString(string(Box^.Title) + ' - ' + Box^.Countdown.Text);
  if Text <> Box^.Shown then
  begin
    Box^.Shown := Text;
    SetWindowTextW(Box^.Window, PWideChar(Text));
  end;
end;

function BoxMessageHook(ACode: Integer; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  var Box := InnermostBox;
  if (ACode = HC_ACTION) and (AWParam = PM_REMOVE) and Assigned(Box) and (Box^.Window <> 0) and
    IsUserPress(PMSG(ALParam)^) and (GetAncestor(PMSG(ALParam)^.hwnd, GA_ROOT) = Box^.Window) then
    EndBoxCountdown(Box);
  Result := CallNextHookEx(0, ACode, AWParam, ALParam);
end;

function TimedMessageBox(const AText, ACaption: UnicodeString; AStyle: MESSAGEBOX_STYLE; ATimeout: Integer): Integer;
begin
  var Box := Default(TTimedBox);
  Box.Title := ACaption;
  Box.Countdown.Start(ATimeout);
  Box.Outer := InnermostBox;
  InnermostBox := @Box;
  Box.Timer := SetTimer(0, 0, CountdownFirstInterval, @BoxTimerProc);
  Box.Hook := SetWindowsHookExW(WH_GETMESSAGE, @BoxMessageHook, 0, GetCurrentThreadId);
  try
    Result := Integer(MessageBoxW(DialogOwnerWindow, PWideChar(AText), PWideChar(ACaption), AStyle));
    if Box.TimedOut then
      Result := TD_TIMEOUT;
  finally
    if Box.Hook <> 0 then
      UnhookWindowsHookEx(Box.Hook);
    if Box.Timer <> 0 then
      KillTimer(0, Box.Timer);
    InnermostBox := Box.Outer;
  end;
end;

{ ---- message box ---- }

function ShowMessageBox(const AText: string; AKind: TMessageKind; AButtons: TMessageButtons;
  const ACaption: string; ADefault: TMessageButtons): Integer;
begin
  Result := ShowMessageBox(AText, AKind, AButtons, ACaption, ADefault, 0);
end;

{ MessageBoxW, or the one that closes by itself, told as a modal window (Application.OnModalBegin) }
function ModalMessageBox(const AText, ACaption: UnicodeString; AStyle: MESSAGEBOX_STYLE; ATimeout: Integer): Integer;
begin
  { lumi build's form check: nobody is there to answer }
  AnswerFormCheck;
  if TesterAnswersBox(AText, ACaption, Cardinal(AStyle), Result) then
    Exit;
  if Assigned(Application) then
    Application.ModalStarted;
  try
    Result := if ATimeout > 0 then TimedMessageBox(AText, ACaption, AStyle, ATimeout)
      else Integer(MessageBoxW(DialogOwnerWindow, PWideChar(AText), PWideChar(ACaption), AStyle));
  finally
    if Assigned(Application) then
      Application.ModalFinished;
  end;
end;

function ShowMessageBox(const AText: string; AKind: TMessageKind; AButtons: TMessageButtons;
  const ACaption: string; ADefault: TMessageButtons; ATimeout: Integer): Integer;
begin
  if Assigned(MessageBoxHandler) then
  begin
    Result := MessageBoxHandler(AText, AKind, AButtons, ACaption, ADefault, ATimeout);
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
  Style := Style or MB_TASKMODAL;
  Result := ModalMessageBox(AText, Caption, MESSAGEBOX_STYLE(Style), ATimeout);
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
  Result := Execute(DialogOwnerWindow);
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
  var Tester := CurrentModalTester;
  if Assigned(Tester) then
  begin
    var Request := Default(TModalRequest);
    Request.Kind := 'a file dialog';
    Request.Caption := FTitle;
    Request.WantsFile := True;
    Request.Result := IDCANCEL;
    Tester.Ask(Request);
    Result := (Request.Result <> IDCANCEL) and (Request.FileNames <> nil);
    if not Result then
      Exit;
    Files.Clear;
    for var Name in Request.FileNames do
      Files.Add(Name);
    FFileName := Files[0];
    Exit;
  end;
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

  if Assigned(Application) then
    Application.ModalStarted;
  try
    Result := Succeeded(Dialog.Show(AOwnerWindow));
  finally
    if Assigned(Application) then
      Application.ModalFinished;
  end;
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
