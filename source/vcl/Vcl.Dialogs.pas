unit Vcl.Dialogs;

{ Delphi's Vcl.Dialogs names the platform uses, for MoonCompiler (FPC), on the
  platform's dialogs (Vcl.Base.Dialogs):
  - MessageDlg / ShowMessage (the result is the button's mrXxx = IDXXX);
  - TOpenDialog / TSaveDialog with the old of* options;
  - TFileOpenDialog / TFileSaveDialog with FileTypes, DefaultFolder,
    FileTypeIndex and DefaultExtension (Delphi's Vista dialogs). }

interface

uses
  Winapi.Windows, SysUtils, Classes, System.UITypes, Win32.Foundation, Win32.Core.Shell, Vcl.WinForms, export Vcl.Base.Dialogs;

type
  TMsgDlgType = System.UITypes.TMsgDlgType;
  TMsgDlgBtn = System.UITypes.TMsgDlgBtn;
  TMsgDlgButtons = System.UITypes.TMsgDlgButtons;
const
  mtWarning = System.UITypes.mtWarning;
  mtError = System.UITypes.mtError;
  mtInformation = System.UITypes.mtInformation;
  mtConfirmation = System.UITypes.mtConfirmation;
  mtCustom = System.UITypes.mtCustom;
  mbYes = System.UITypes.mbYes;
  mbNo = System.UITypes.mbNo;
  mbOK = System.UITypes.mbOK;
  mbCancel = System.UITypes.mbCancel;
  mbAbort = System.UITypes.mbAbort;
  mbRetry = System.UITypes.mbRetry;
  mbIgnore = System.UITypes.mbIgnore;
  mbAll = System.UITypes.mbAll;
  mbNoToAll = System.UITypes.mbNoToAll;
  mbYesToAll = System.UITypes.mbYesToAll;
  mbHelp = System.UITypes.mbHelp;
  mbClose = System.UITypes.mbClose;

const
  mbYesNo = [mbYes, mbNo];
  mbYesNoCancel = [mbYes, mbNo, mbCancel];
  mbYesAllNoAllCancel = [mbYes, mbYesToAll, mbNo, mbNoToAll, mbCancel];
  mbOKCancel = [mbOK, mbCancel];
  mbAbortRetryIgnore = [mbAbort, mbRetry, mbIgnore];
  mbAbortIgnore = [mbAbort, mbIgnore];

  ofReadOnly = System.UITypes.ofReadOnly;
  ofOverwritePrompt = System.UITypes.ofOverwritePrompt;
  ofHideReadOnly = System.UITypes.ofHideReadOnly;
  ofNoChangeDir = System.UITypes.ofNoChangeDir;
  ofShowHelp = System.UITypes.ofShowHelp;
  ofNoValidate = System.UITypes.ofNoValidate;
  ofAllowMultiSelect = System.UITypes.ofAllowMultiSelect;
  ofExtensionDifferent = System.UITypes.ofExtensionDifferent;
  ofPathMustExist = System.UITypes.ofPathMustExist;
  ofFileMustExist = System.UITypes.ofFileMustExist;
  ofCreatePrompt = System.UITypes.ofCreatePrompt;
  ofShareAware = System.UITypes.ofShareAware;
  ofNoReadOnlyReturn = System.UITypes.ofNoReadOnlyReturn;
  ofNoTestFileCreate = System.UITypes.ofNoTestFileCreate;
  ofNoNetworkButton = System.UITypes.ofNoNetworkButton;
  ofNoLongNames = System.UITypes.ofNoLongNames;
  ofOldStyleDialog = System.UITypes.ofOldStyleDialog;
  ofNoDereferenceLinks = System.UITypes.ofNoDereferenceLinks;
  ofEnableIncludeNotify = System.UITypes.ofEnableIncludeNotify;
  ofEnableSizing = System.UITypes.ofEnableSizing;
  ofDontAddToRecent = System.UITypes.ofDontAddToRecent;
  ofForceShowHidden = System.UITypes.ofForceShowHidden;
type
  TOpenOption = System.UITypes.TOpenOption;
  TOpenOptions = System.UITypes.TOpenOptions;

  TFileDialogOption = Vcl.Base.Dialogs.TFileDialogOption;
  TFileDialogOptions = Vcl.Base.Dialogs.TFileDialogOptions;

  { the old dialogs: of* options mapped onto the shell dialog's. As in the
    VCL, Execute is DoExecute(@GetOpenFileName or @GetSaveFileName), which
    calls the virtual TaskModalDialog; that shows the shell's open or save
    dialog, by the function it was given. }
  TOpenDialog = class(Vcl.Base.Dialogs.TFileDialog)
  private
    FOpenOptions: TOpenOptions;
    FSaving: Boolean;
    FParentWnd: Win32.Foundation.HWND;
    procedure SetOpenOptions(AValue: TOpenOptions);
  protected
    function CreateDialog: IFileDialog; override;
    function TaskModalDialog(DialogFunc: Pointer; var DialogData): Bool; virtual;
    function DoExecute(Func: Pointer; ParentWnd: Win32.Foundation.HWND): Bool; overload;
    function DoExecute(Func: Pointer): Bool; overload;
  public
    constructor Create(AOwner: TComponent); override;
    { Delphi's (the platform overrides it): Winapi.Windows' HWND is the platform's }
    function Execute(ParentWnd: HWND): Boolean; overload; override;
  published
    property Options: TOpenOptions read FOpenOptions write SetOpenOptions default [ofHideReadOnly, ofEnableSizing];
  end;

  /// <summary>The file save dialog.</summary>
  TSaveDialog = class(TOpenDialog)
  public
    constructor Create(AOwner: TComponent); override;
    function Execute(ParentWnd: Winapi.Windows.HWND): Boolean; override;
  end;

  TFileTypeItem = class(TCollectionItem)
  private
    FDisplayName: string;
    FFileMask: string;
  published
    property DisplayName: string read FDisplayName write FDisplayName;
    property FileMask: string read FFileMask write FFileMask;
  end;

  /// <summary>The file types offered in a file dialog: a display name and a mask such as <c>*.txt</c>.</summary>
  TFileTypeItems = class(TCollection)
  private
    function GetItem(AIndex: Integer): TFileTypeItem;
  public
    constructor Create;
    function Add: TFileTypeItem;
    property Items[Index: Integer]: TFileTypeItem read GetItem; default;
  end;

  { the Vista dialogs: FileTypes is the filter, DefaultFolder the start folder;
    TCustomFileDialog is the open or the save one }
  TCustomFileDialog = class(Vcl.Base.Dialogs.TFileDialog)
  private
    FFileTypes: TFileTypeItems;
    procedure SetFileTypes(AValue: TFileTypeItems);
    function GetFileTypeIndex: Integer;
    procedure SetFileTypeIndex(AValue: Integer);
  protected
    FSaving: Boolean;
    function CreateDialog: IFileDialog; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    function Execute(AOwnerWindow: Win32.Foundation.HWND): Boolean; override;
  published
    property DefaultExtension: string read FDefaultExt write FDefaultExt;
    property DefaultFolder: string read FInitialDir write FInitialDir;
    property FileTypes: TFileTypeItems read FFileTypes write SetFileTypes;
    property FileTypeIndex: Integer read GetFileTypeIndex write SetFileTypeIndex default 1;
  end;

  /// <summary>An open dialog with detailed file types and options. It picks folders too.</summary>
  TFileOpenDialog = class(TCustomFileDialog)
  public
    constructor Create(AOwner: TComponent); override;
  end;

  /// <summary>A save dialog with detailed file types and options.</summary>
  TFileSaveDialog = class(TCustomFileDialog)
  public
    constructor Create(AOwner: TComponent); override;
  end;

type
  { the form CreateMessageDialog returns: ShowModal shows the message (the
    platform's message box) and returns the button pressed }
  TMessageForm = class(TCustomWinForm)
  private
    FMessage: string;
    FDlgType: TMsgDlgType;
    FButtons: TMsgDlgButtons;
    { empty: the first button }
    FDefault: TMsgDlgButtons;
  public
    function ShowModal: Integer; override;
  end;

function CreateMessageDialog(const Msg: string; DlgType: TMsgDlgType; Buttons: TMsgDlgButtons): TWinForm; overload;
function CreateMessageDialog(const Msg: string; DlgType: TMsgDlgType; Buttons: TMsgDlgButtons;
  DefaultButton: TMsgDlgBtn): TWinForm; overload;

function MessageDlg(const Msg: string; DlgType: TMsgDlgType; Buttons: TMsgDlgButtons; HelpCtx: Longint): Integer; overload;
function MessageDlg(const Msg: string; DlgType: TMsgDlgType; Buttons: TMsgDlgButtons; HelpCtx: Longint;
  DefaultButton: TMsgDlgBtn): Integer; overload;
procedure ShowMessage(const Msg: string); overload;

const
  { the result of a box that closed by itself: no button's }
  TD_TIMEOUT = Vcl.Base.Dialogs.TD_TIMEOUT;

{ The same boxes closed by themselves after ATimeout milliseconds (0: they stay) with TD_TIMEOUT as the result - never
  a button's, the default one included. The time left is shown; a key or a press in the box stops the counting. }
function MessageDlg(const Msg: string; DlgType: TMsgDlgType; Buttons: TMsgDlgButtons; HelpCtx: Longint;
  ATimeout: Integer): Integer; overload;
function MessageDlg(const Msg: string; DlgType: TMsgDlgType; Buttons: TMsgDlgButtons; HelpCtx: Longint;
  DefaultButton: TMsgDlgBtn; ATimeout: Integer): Integer; overload;
{ mrOk, or TD_TIMEOUT when nobody closed it }
function ShowMessage(const Msg: string; ATimeout: Integer): Integer; overload;

implementation

uses
  Winapi.CommDlg, Win32.System.Com, Win32.Macros, Vcl.CommonDialogs;

function ToMessageButtons(AButtons: TMsgDlgButtons): TMessageButtons;
begin
  Result := [];
  if [mbOK, mbClose, mbHelp] * AButtons <> [] then Include(Result, mbnOk);
  if mbCancel in AButtons then Include(Result, mbnCancel);
  if [mbYes, mbYesToAll, mbAll] * AButtons <> [] then Include(Result, mbnYes);
  if [mbNo, mbNoToAll] * AButtons <> [] then Include(Result, mbnNo);
  if mbAbort in AButtons then Include(Result, mbnAbort);
  if mbRetry in AButtons then Include(Result, mbnRetry);
  if mbIgnore in AButtons then Include(Result, mbnIgnore);
end;

function AskMessage(const AText: string; ADlgType: TMsgDlgType; AButtons, ADefault: TMsgDlgButtons;
  ATimeout: Integer = 0): Integer;
begin
  var Kind := case ADlgType of
    mtWarning: mkWarning;
    mtError: mkError;
    mtInformation: mkInformation;
    mtConfirmation: mkConfirmation;
    else mkNone;
  var Wanted := ToMessageButtons(AButtons);
  if Wanted = [] then
    Wanted := [mbnOk];
  Result := ShowMessageBox(AText, Kind, Wanted, '', ToMessageButtons(ADefault * AButtons), ATimeout);
end;

function MessageDlg(const Msg: string; DlgType: TMsgDlgType; Buttons: TMsgDlgButtons; HelpCtx: Longint): Integer;
begin
  Result := AskMessage(Msg, DlgType, Buttons, []);
end;

function MessageDlg(const Msg: string; DlgType: TMsgDlgType; Buttons: TMsgDlgButtons; HelpCtx: Longint;
  DefaultButton: TMsgDlgBtn): Integer;
begin
  Result := AskMessage(Msg, DlgType, Buttons, [DefaultButton]);
end;

function MessageDlg(const Msg: string; DlgType: TMsgDlgType; Buttons: TMsgDlgButtons; HelpCtx: Longint;
  ATimeout: Integer): Integer;
begin
  Result := AskMessage(Msg, DlgType, Buttons, [], ATimeout);
end;

function MessageDlg(const Msg: string; DlgType: TMsgDlgType; Buttons: TMsgDlgButtons; HelpCtx: Longint;
  DefaultButton: TMsgDlgBtn; ATimeout: Integer): Integer;
begin
  Result := AskMessage(Msg, DlgType, Buttons, [DefaultButton], ATimeout);
end;

function TMessageForm.ShowModal: Integer;
begin
  Result := AskMessage(FMessage, FDlgType, FButtons, FDefault);
  ModalResult := Result;
end;

function CreateMessageDialog(const Msg: string; DlgType: TMsgDlgType; Buttons: TMsgDlgButtons): TWinForm;
begin
  var Form := TMessageForm.CreateNew(nil);
  Form.FMessage := Msg;
  Form.FDlgType := DlgType;
  Form.FButtons := Buttons;
  { the caller treats it as a TWinForm (Delphi's TMessageForm is one): same layout }
  Result := TWinForm(Form);
end;

function CreateMessageDialog(const Msg: string; DlgType: TMsgDlgType; Buttons: TMsgDlgButtons;
  DefaultButton: TMsgDlgBtn): TWinForm;
begin
  Result := CreateMessageDialog(Msg, DlgType, Buttons);
  TMessageForm(Result).FDefault := [DefaultButton];
end;

procedure ShowMessage(const Msg: string);
begin
  ShowMessageBox(Msg, mkNone, [mbnOk]);
end;

function ShowMessage(const Msg: string; ATimeout: Integer): Integer;
begin
  Result := ShowMessageBox(Msg, mkNone, [mbnOk], '', [], ATimeout);
end;

function ToDialogOptions(AOptions: TOpenOptions): TFileDialogOptions;
begin
  Result := [];
  if ofOverwritePrompt in AOptions then Include(Result, fdoOverWritePrompt);
  if ofNoChangeDir in AOptions then Include(Result, fdoNoChangeDir);
  if ofNoValidate in AOptions then Include(Result, fdoNoValidate);
  if ofAllowMultiSelect in AOptions then Include(Result, fdoAllowMultiSelect);
  if ofPathMustExist in AOptions then Include(Result, fdoPathMustExist);
  if ofFileMustExist in AOptions then Include(Result, fdoFileMustExist);
  if ofCreatePrompt in AOptions then Include(Result, fdoCreatePrompt);
  if ofShareAware in AOptions then Include(Result, fdoShareAware);
  if ofNoReadOnlyReturn in AOptions then Include(Result, fdoNoReadOnlyReturn);
  if ofNoTestFileCreate in AOptions then Include(Result, fdoNoTestFileCreate);
  if ofNoDereferenceLinks in AOptions then Include(Result, fdoNoDereferenceLinks);
  if ofDontAddToRecent in AOptions then Include(Result, fdoDontAddToRecent);
  if ofForceShowHidden in AOptions then Include(Result, fdoForceShowHidden);
end;

{ "Text|*.txt|All|*.*" from the file types }
function FilterOf(ATypes: TFileTypeItems): string;
begin
  Result := '';
  for var Index := 0 to ATypes.Count - 1 do
  begin
    if Result <> '' then
      Result := Result + '|';
    Result := Result + ATypes[Index].DisplayName + '|' + ATypes[Index].FileMask;
  end;
end;

{ ---- TOpenDialog / TSaveDialog ---- }

const
  CLSID_FileOpenDialog: TGUID = '{DC1C5A9C-E88A-4DDE-A5A1-60F82A20AEF7}';
  CLSID_FileSaveDialog: TGUID = '{C0B4E2F3-BA21-4773-8DBA-335EC946EB8B}';

constructor TOpenDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  SetOpenOptions([ofHideReadOnly, ofEnableSizing]);
end;

procedure TOpenDialog.SetOpenOptions(AValue: TOpenOptions);
begin
  FOpenOptions := AValue;
  inherited Options := ToDialogOptions(AValue);
end;

function TOpenDialog.CreateDialog: IFileDialog;
var
  OpenDialog: IFileOpenDialog;
  SaveDialog: IFileSaveDialog;
begin
  Result := nil;
  if FSaving then
  begin
    if Succeeded(CoCreateInstance(CLSID_FileSaveDialog, nil, CLSCTX_INPROC_SERVER, IFileSaveDialog, SaveDialog)) then
      Result := SaveDialog;
  end
  else if Succeeded(CoCreateInstance(CLSID_FileOpenDialog, nil, CLSCTX_INPROC_SERVER, IFileOpenDialog, OpenDialog)) then
    Result := OpenDialog;
end;

function TOpenDialog.TaskModalDialog(DialogFunc: Pointer; var DialogData): Bool;
begin
  ApplyAppMode;
  Result := inherited Execute(FParentWnd);
end;

function TOpenDialog.DoExecute(Func: Pointer; ParentWnd: Win32.Foundation.HWND): Bool;
var
  NoData: Integer;
begin
  FSaving := (Func = @Winapi.CommDlg.GetSaveFileNameW) or (Func = @Winapi.CommDlg.GetSaveFileName);
  FParentWnd := ParentWnd;
  NoData := 0;
  Result := TaskModalDialog(Func, NoData);
end;

function TOpenDialog.DoExecute(Func: Pointer): Bool;
begin
  Result := DoExecute(Func, Win32.Foundation.HWND(DialogOwnerWindow));
end;

function TOpenDialog.Execute(ParentWnd: HWND): Boolean;
begin
  Result := RunThemedFileDialog(Self, False);
end;

constructor TSaveDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  SetOpenOptions([ofHideReadOnly, ofEnableSizing, ofOverwritePrompt]);
end;

function TSaveDialog.Execute(ParentWnd: Winapi.Windows.HWND): Boolean;
begin
  Result := RunThemedFileDialog(Self, True);
end;

{ ---- TFileTypeItems ---- }

constructor TFileTypeItems.Create;
begin
  inherited Create(TFileTypeItem);
end;

function TFileTypeItems.Add: TFileTypeItem;
begin
  Result := TFileTypeItem(inherited Add);
end;

function TFileTypeItems.GetItem(AIndex: Integer): TFileTypeItem;
begin
  Result := TFileTypeItem(inherited Items[AIndex]);
end;

{ ---- TCustomFileDialog ---- }

constructor TCustomFileDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FFileTypes := TFileTypeItems.Create;
end;

destructor TCustomFileDialog.Destroy;
begin
  FFileTypes.Free;
  inherited Destroy;
end;

procedure TCustomFileDialog.SetFileTypes(AValue: TFileTypeItems);
begin
  FFileTypes.Assign(AValue);
end;

function TCustomFileDialog.GetFileTypeIndex: Integer;
begin
  Result := FilterIndex;
end;

procedure TCustomFileDialog.SetFileTypeIndex(AValue: Integer);
begin
  FilterIndex := AValue;
end;

function TCustomFileDialog.CreateDialog: IFileDialog;
var
  OpenDialog: IFileOpenDialog;
  SaveDialog: IFileSaveDialog;
begin
  Result := nil;
  if FSaving then
  begin
    if Succeeded(CoCreateInstance(CLSID_FileSaveDialog, nil, CLSCTX_INPROC_SERVER, IFileSaveDialog, SaveDialog)) then
      Result := SaveDialog;
  end
  else if Succeeded(CoCreateInstance(CLSID_FileOpenDialog, nil, CLSCTX_INPROC_SERVER, IFileOpenDialog, OpenDialog)) then
    Result := OpenDialog;
end;

function TCustomFileDialog.Execute(AOwnerWindow: Win32.Foundation.HWND): Boolean;
begin
  if FFileTypes.Count > 0 then
    Filter := FilterOf(FFileTypes);
  Result := inherited Execute(AOwnerWindow);
end;

constructor TFileOpenDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Options := [fdoPathMustExist, fdoFileMustExist];
end;

constructor TFileSaveDialog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FSaving := True;
  Options := [fdoOverWritePrompt, fdoPathMustExist, fdoNoReadOnlyReturn];
end;

end.
