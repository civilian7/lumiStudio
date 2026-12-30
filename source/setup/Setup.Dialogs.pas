unit Setup.Dialogs;

{ Setup's windows without the wizard: Windows' own task dialogs (they follow the screen's scale and the keyboard by
  themselves), for messages, the uninstaller and a /SILENT installation's progress. }

interface

type
  TDialogIcon = (diNone, diInformation, diWarning, diError);

  { work that a progress dialog shows: ADone of ATotal, told from the work's thread }
  TProgressReport = reference to procedure(ADone, ATotal: Int64);
  TProgressWork = reference to procedure(const AReport: TProgressReport);

procedure ShowText(const ATitle, AText: string; AIcon: TDialogIcon);
{ Yes or No; No is the one Enter takes when ADefaultNo }
function AskYesNo(const ATitle, AText: string; ADefaultNo: Boolean): Boolean;
{ AWork in a thread of its own while the dialog is there; what it raises is raised here }
procedure ShowProgress(const ATitle, AText: string; const AWork: TProgressWork);

implementation

{$REGION 'uses'}
uses
  Winapi.Windows, Winapi.ActiveX, System.SysUtils, System.Classes, Setup.Common;
{$ENDREGION}

type
  { commctrl.h packs it to a byte }
  TTaskDialogConfig = packed record
    Size: UINT;
    Parent: HWND;
    Instance: HMODULE;
    Flags: Integer;
    CommonButtons: Integer;
    Title: PWideChar;
    MainIcon: Pointer;
    MainInstruction: PWideChar;
    Content: PWideChar;
    ButtonCount: UINT;
    Buttons: Pointer;
    DefaultButton: Integer;
    RadioButtonCount: UINT;
    RadioButtons: Pointer;
    DefaultRadioButton: Integer;
    VerificationText: PWideChar;
    ExpandedInformation: PWideChar;
    ExpandedControlText: PWideChar;
    CollapsedControlText: PWideChar;
    FooterIcon: Pointer;
    Footer: PWideChar;
    Callback: Pointer;
    CallbackData: NativeInt;
    Width: UINT;
  end;
  TTaskDialogIndirect = function(const AConfig: TTaskDialogConfig; AButton, ARadioButton: PInteger;
    AVerification: Pointer): HRESULT; stdcall;

const
  comctl32 = 'comctl32.dll';
  { flags, buttons, messages and notifications of commctrl.h }
  AllowCancellation = $0008;
  ShowProgressBar = $0200;
  CallbackTimer = $0800;
  SizeToContent = $01000000;
  ButtonOk = $0001;
  ButtonYes = $0002;
  ButtonNo = $0004;
  ButtonClose = $0020;
  MessageClickButton = $0400 + 102;
  MessageSetProgress = $0400 + 106;
  MessageEnableButton = $0400 + 111;
  NotifyCreated = 0;
  NotifyButton = 2;
  NotifyTimer = 4;

type
  TProgressState = class
  public
    Done, Total: Int64;
    Finished: Boolean;
    Error: string;
    Work: TProgressWork;
  end;
  TProgressThread = class(TThread)
  protected
    procedure Execute; override;
  public
    State: TProgressState;
  end;

procedure TProgressThread.Execute;
begin
  CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
  try
    State.Work(
      procedure(ADone, ATotal: Int64)
      begin
        State.Total := ATotal;
        State.Done := ADone;
      end);
  except
    on E: Exception do
      State.Error := if E.Message = '' then string(E.ClassName) else E.Message;
  end;
  CoUninitialize;
  State.Finished := True;
end;

function ProgressCallback(AWindow: HWND; AMessage: UINT; AWParam: WPARAM; ALParam: LPARAM; AData: NativeInt): HRESULT; stdcall;
begin
  Result := S_OK;
  var State := TProgressState(Pointer(AData));
  case AMessage of
    NotifyCreated: SendMessage(AWindow, MessageEnableButton, IDCLOSE, 0);
    NotifyTimer:
      if State.Finished then
      begin
        SendMessage(AWindow, MessageEnableButton, IDCLOSE, 1);
        SendMessage(AWindow, MessageClickButton, IDCLOSE, 0);
      end
      else if State.Total > 0 then
        SendMessage(AWindow, MessageSetProgress, WPARAM(State.Done * 100 div State.Total), 0);
    { Esc and Alt+F4 while it works }
    NotifyButton:
      if not State.Finished then
        Result := S_FALSE;
  end;
end;

{ the dialog, or a plain message box when there is no task dialog: Setup speaks in any case }
function Run(var AConfig: TTaskDialogConfig; AIcon: TDialogIcon): Integer;
begin
  AConfig.Size := SizeOf(AConfig);
  AConfig.Flags := AConfig.Flags or SizeToContent;
  case AIcon of
    diNone: AConfig.MainIcon := nil;
    { TD_WARNING_ICON, TD_ERROR_ICON, TD_INFORMATION_ICON }
    diWarning: AConfig.MainIcon := Pointer(NativeUInt($FFFF));
    diError: AConfig.MainIcon := Pointer(NativeUInt($FFFE));
    diInformation: AConfig.MainIcon := Pointer(NativeUInt($FFFD));
  end;
  Result := 0;
  { by name: the manifest names version 6, which is not in System32 but in WinSxS }
  var Module := LoadLibrary(comctl32);
  var Routine: Pointer := nil;
  if Module <> 0 then
    Routine := GetProcAddress(Module, 'TaskDialogIndirect');
  if (Routine <> nil) and (TTaskDialogIndirect(Routine)(AConfig, @Result, nil, nil) = S_OK) then
    Exit;
  if AConfig.Callback <> nil then
    Exit;
  Result := MessageBox(0, AConfig.Content, AConfig.Title,
    (if AConfig.CommonButtons and ButtonYes <> 0 then MB_YESNO else MB_OK) or MB_SETFOREGROUND);
end;

procedure ShowText(const ATitle, AText: string; AIcon: TDialogIcon);
begin
  var Config := Default(TTaskDialogConfig);
  Config.Title := PChar(ATitle);
  Config.Content := PChar(AText);
  Config.CommonButtons := ButtonOk;
  Config.Flags := AllowCancellation;
  Run(Config, AIcon);
end;

function AskYesNo(const ATitle, AText: string; ADefaultNo: Boolean): Boolean;
begin
  var Config := Default(TTaskDialogConfig);
  Config.Title := PChar(ATitle);
  Config.Content := PChar(AText);
  Config.CommonButtons := ButtonYes or ButtonNo;
  Config.DefaultButton := if ADefaultNo then IDNO else IDYES;
  Config.Flags := AllowCancellation;
  Result := Run(Config, diNone) = IDYES;
end;

procedure ShowProgress(const ATitle, AText: string; const AWork: TProgressWork);
begin
  var State := autofree TProgressState.Create;
  State.Work := AWork;
  var Thread := autofree TProgressThread.Create(True);
  Thread.State := State;
  Thread.Start;
  var Config := Default(TTaskDialogConfig);
  Config.Title := PChar(ATitle);
  Config.Content := PChar(AText);
  Config.CommonButtons := ButtonClose;
  Config.Flags := ShowProgressBar or CallbackTimer;
  Config.Callback := @ProgressCallback;
  Config.CallbackData := NativeInt(Pointer(State));
  Run(Config, diNone);
  Thread.WaitFor;
  if State.Error <> '' then
    raise ESetupError.Create(State.Error);
end;

end.
