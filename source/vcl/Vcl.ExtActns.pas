/// <summary>
///   Window, file, tab, format and internet actions. Delphi's <c>TWindowClose</c>, <c>TFileOpen</c>,
///   <c>TNextTab</c>, <c>TRichEditBold</c>, <c>TBrowseURL</c> and so on are one class per area, selected with
///   <c>Command</c>.
/// </summary>
unit Vcl.ExtActns;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  Vcl.WinControls,
  Vcl.ActionTargets,
  Vcl.PrinterSetupDialog,
  Vcl.StdActns,
  Vcl.Forms;
{$ENDREGION}

type
  /// <summary>MDI window command. The name is saved in the form file, so only add at the end.</summary>
  TWindowCommand = (wnNone, wnClose, wnCascade, wnTileHorizontal, wnTileVertical, wnMinimizeAll, wnArrange, wnNext, wnPrior);

  /// <summary>Action that closes, arranges and moves among MDI child windows. The target is a form whose
/// <c>FormStyle</c> is <c>fsMDIForm</c>.</summary>
  TWindowAction = class(TControlAction)
  private
    FCommand: TWindowCommand;
    procedure SetCommand(AValue: TWindowCommand);
    function MdiFormOf(ATarget: TObject): TCustomForm;
  protected
    function TargetClass: TControlClass; override;
  public
    /// <summary>False - only moves windows. Closing is asked by the window itself.</summary>
    function FinishesEditFirst: Boolean; override;
    function HandlesTarget(Target: TObject): Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TWindowCommand): string; static;
    /// <summary>Default icon of the command.</summary>
    class function CommandIcon(ACommand: TWindowCommand): string; static;
    /// <summary>Creates the action and links it to a button or menu item.</summary>
    class function Bind(AClient: TObject; AForm: TCustomForm; ACommand: TWindowCommand): TWindowAction; static;
  published
    /// <summary>Window command. Choosing it fills in caption, hint and icon when they are empty or default.</summary>
    property Command: TWindowCommand read FCommand write SetCommand default wnNone;
  end;

  /// <summary>Tab command. The name is saved in the form file, so only add at the end.</summary>
  TTabCommand = (tcNone, tcPrior, tcNext);

  /// <summary>Action that moves tabs back and forth. The targets are <c>TPageControl</c> and <c>TTabControl</c>, and
/// hidden or disabled tabs are skipped.</summary>
  TTabAction = class(TControlAction)
  private
    FCommand: TTabCommand;
    FWrap: Boolean;
    procedure SetCommand(AValue: TTabCommand);
    function NextOf(ATarget: TControl): Integer;
  protected
    function TargetClass: TControlClass; override;
  public
    function HandlesTarget(Target: TObject): Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TTabCommand): string; static;
    /// <summary>Default icon of the command.</summary>
    class function CommandIcon(ACommand: TTabCommand): string; static;
    /// <summary>Creates the action and links it to a button or menu item.</summary>
    class function Bind(AClient: TObject; AControl: TControl; ACommand: TTabCommand): TTabAction; static;
  published
    /// <summary>Tab command. Choosing it fills in caption, hint and icon when they are empty or default.</summary>
    property Command: TTabCommand read FCommand write SetCommand default tcNone;
    /// <summary>Continues from one end to the other. When off (default) it grays out at the end.</summary>
    property Wrap: Boolean read FWrap write FWrap default False;
  end;

  /// <summary>Format action - bold, italic, underline, strikeout, bullets, alignment. The target is
/// <c>IFormatTarget</c>.</summary>
  TFormatAction = class(TTargetAction)
  private
    FCommand: TFormatCommand;
    procedure SetCommand(AValue: TFormatCommand);
  protected
    function TargetIID: TGUID; override;
    function HasCommand: Boolean; override;
  public
    /// <summary>False - applies formatting even while typing.</summary>
    function FinishesEditFirst: Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TFormatCommand): string; static;
    /// <summary>Default icon of the command.</summary>
    class function CommandIcon(ACommand: TFormatCommand): string; static;
    /// <summary>Creates the action and links it to a button or menu item.</summary>
    class function Bind(AClient: TObject; AControl: TControl; ACommand: TFormatCommand): TFormatAction; static;
  published
    /// <summary>Format command. Choosing it fills in caption, hint and icon when they are empty or default.</summary>
    property Command: TFormatCommand read FCommand write SetCommand default fmNone;
  end;

  /// <summary>File command. The name is saved in the form file, so only add at the end.</summary>
  TFileCommand = (flNone, flOpen, flSaveAs, flOpenWith, flRun, flBrowseFolder, flPrintSetup, flPageSetup, flExit);

  /// <summary>
  ///   Action that picks a file and runs. What was picked goes into <see cref="FileName"/> and <see cref="Folder"/>
  ///   and <c>OnAccept</c> is called - opening and saving is done there.
  /// </summary>
  TFileAction = class(TProgramAction)
  private
    FCommand: TFileCommand;
    FDefaultExt: string;
    FFileName: string;
    FFiles: TArray<string>;
    FFilter: string;
    FFilterIndex: Integer;
    FFolder: string;
    FMultiSelect: Boolean;
    FPageMargins: TRect;
    FParams: string;
    FPrinterSetup: TPrinterSetupResult;
    FTitle: string;
    procedure SetCommand(AValue: TFileCommand);
    function ChooseFile(AIsSaving: Boolean): Boolean;
    function SetUpPage: Boolean;
  protected
    function HasCommand: Boolean; override;
    function Run: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>Run, exit and print setup are unrelated to what was being typed.</summary>
    function FinishesEditFirst: Boolean; override;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TFileCommand): string; static;
    /// <summary>Default icon of the command.</summary>
    class function CommandIcon(ACommand: TFileCommand): string; static;
    /// <summary>Creates the action and links it to a button or menu item.</summary>
    class function Bind(AClient: TObject; ACommand: TFileCommand): TFileAction; static;
    /// <summary>All selected files (<see cref="MultiSelect"/>).</summary>
    property Files: TArray<string> read FFiles;
    /// <summary>Margins chosen in page setup (1/100 mm). Initially 12.7mm on all sides. Paper and orientation go into
/// <c>Printer</c>.</summary>
    property PageMargins: TRect read FPageMargins write FPageMargins;
    /// <summary>What was chosen in print setup. Also goes into <c>Printer</c>.</summary>
    property PrinterSetup: TPrinterSetupResult read FPrinterSetup;
  published
    /// <summary>File command. Choosing it fills in caption, hint and icon when they are empty or default.</summary>
    property Command: TFileCommand read FCommand write SetCommand default flNone;
    /// <summary>Extension appended when none was typed.</summary>
    property DefaultExt: string read FDefaultExt write FDefaultExt;
    /// <summary>The dialog's initial file and the selected file. Run and Open With open this file, and if empty have you
/// pick one first.</summary>
    property FileName: string read FFileName write FFileName;
    /// <summary>File types - <c>Documents (*.txt)|*.txt|All files (*.*)|*.*</c>.</summary>
    property Filter: string read FFilter write FFilter;
    /// <summary>Initial and selected file type (from 1).</summary>
    property FilterIndex: Integer read FFilterIndex write FFilterIndex default 1;
    /// <summary>The dialog's initial folder. Folder selection puts the chosen folder here, and Run uses it as the working
/// folder.</summary>
    property Folder: string read FFolder write FFolder;
    /// <summary>Allows selecting several in Open.</summary>
    property MultiSelect: Boolean read FMultiSelect write FMultiSelect default False;
    /// <summary>Arguments given to the file to run.</summary>
    property Params: string read FParams write FParams;
    /// <summary>Dialog title. If empty, the one of Windows.</summary>
    property Title: string read FTitle write FTitle;
  end;

  /// <summary>Internet command. The name is saved in the form file, so only add at the end.</summary>
  TInternetCommand = (iaNone, iaBrowseURL, iaSendMail);

  /// <summary>Called before the address is opened. Set AHandled to not open it - used when the program shows it in its
/// own window.</summary>
  TOpenAddressEvent = procedure(Sender: TObject; const AAddress: string; var AHandled: Boolean) of object;

  /// <summary>Action that opens a web address in the default browser or a new mail in the mail program.</summary>
  /// <remarks>Only http and https web addresses are opened - a file path or another program's address put in the
  /// address is not executed.</remarks>
  TInternetAction = class(TProgramAction)
  private
    FBody: string;
    FCommand: TInternetCommand;
    FOnOpenAddress: TOpenAddressEvent;
    FRecipient: string;
    FSubject: string;
    FURL: string;
    procedure SetCommand(AValue: TInternetCommand);
  protected
    function HasCommand: Boolean; override;
    function CanRun: Boolean; override;
    function Run: Boolean; override;
  public
    /// <summary>The address to open - <c>https://…</c> or <c>mailto:…</c>. Empty string if the address cannot be
/// opened.</summary>
    function Address: string;
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: TInternetCommand): string; static;
    /// <summary>Default icon of the command.</summary>
    class function CommandIcon(ACommand: TInternetCommand): string; static;
    /// <summary>Creates the action and links it to a button or menu item.</summary>
    class function Bind(AClient: TObject; ACommand: TInternetCommand): TInternetAction; static;
  published
    /// <summary>Internet command. Choosing it fills in caption, hint and icon when they are empty or default.</summary>
    property Command: TInternetCommand read FCommand write SetCommand default iaNone;
    /// <summary>Web address. <c>https://</c> may be omitted.</summary>
    property URL: string read FURL write FURL;
    /// <summary>Mail recipient. Several are joined with commas.</summary>
    property Recipient: string read FRecipient write FRecipient;
    /// <summary>Mail subject.</summary>
    property Subject: string read FSubject write FSubject;
    /// <summary>Mail body.</summary>
    property Body: string read FBody write FBody;
    property OnOpenAddress: TOpenAddressEvent read FOnOpenAddress write FOnOpenAddress;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Lang,
  System.ShellExecute,
  Winapi.Windows,
  Winapi.CommDlg,
  Win32.UI.Shell,
  Vcl.Base.Forms,
  Vcl.WinForms,
  Vcl.Mdi,
  Vcl.Dialogs,
  Vcl.PageControl,
  Vcl.PrintDialog,
  Vcl.Printers,
  Vcl.SelectDirectory,
  Vcl.TabControl;
{$ENDREGION}

{ ---- TWindowAction ---- }

class function TWindowAction.CommandCaption(ACommand: TWindowCommand): string;
begin
  case ACommand of
    wnClose: Result := SLangDef('action.window.close', '창 닫기');
    wnCascade: Result := SLangDef('action.window.cascade', '계단식 배열');
    wnTileHorizontal: Result := SLangDef('action.window.tilehorizontal', '가로 바둑판식 배열');
    wnTileVertical: Result := SLangDef('action.window.tilevertical', '세로 바둑판식 배열');
    wnMinimizeAll: Result := SLangDef('action.window.minimizeall', '모두 최소화');
    wnArrange: Result := SLangDef('action.window.arrange', '아이콘 정렬');
    wnNext: Result := SLangDef('action.window.next', '다음 창');
    wnPrior: Result := SLangDef('action.window.prior', '이전 창');
  else
    Result := '';
  end;
end;

class function TWindowAction.CommandIcon(ACommand: TWindowCommand): string;
const
  Icons: array[TWindowCommand] of string = ('', 'window-close', 'window-restore', 'same-width', 'same-height',
    'window-minimize', 'align-bottom', 'next', 'prev');
begin
  Result := Icons[ACommand];
end;

function TWindowAction.TargetClass: TControlClass;
begin
  Result := TCustomForm;
end;

procedure TWindowAction.SetCommand(AValue: TWindowCommand);
begin
  if FCommand = AValue then
    Exit;
  var OldCaption := CommandCaption(FCommand);
  var OldIcon := CommandIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, OldCaption, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, OldIcon, CommandIcon(FCommand));
end;

{ the form the children are in: the fixed one, the one the focus is in, else the main form }
function TWindowAction.MdiFormOf(ATarget: TObject): TCustomForm;
begin
  Result := nil;
  var Found: TObject := ATarget;
  if Assigned(Control) then
    Found := Control
  else if Assigned(ATarget) and (ATarget = Vcl.Base.Forms.Application) then
    Found := Vcl.WinForms.Application.MainForm;
  if (Found is TCustomForm) and (TCustomForm(Found).FormStyle = fsMDIForm) and Assigned(TCustomForm(Found).MdiClient) then
    Result := TCustomForm(Found);
end;

function TWindowAction.FinishesEditFirst: Boolean;
begin
  Result := False;
end;

function TWindowAction.HandlesTarget(Target: TObject): Boolean;
begin
  Result := (FCommand <> wnNone) and Assigned(MdiFormOf(Target));
end;

procedure TWindowAction.UpdateTarget(Target: TObject);
begin
  var Form := MdiFormOf(Target);
  if (Form = nil) or (Form.MDIChildCount = 0) then
  begin
    Enabled := False;
    Exit;
  end;
  var Client := Form.MdiClient;
  case FCommand of
    wnClose: Enabled := Assigned(Client.ActiveFrame);
    wnNext, wnPrior: Enabled := Form.MDIChildCount > 1;
    wnMinimizeAll, wnArrange:
      begin
        { something is not an icon yet; something is one }
        var Found := False;
        for var I := 0 to Client.ChildCount - 1 do
          if Client.Children[I] is TMdiChildFrame then
            Found := Found or ((TMdiChildFrame(Client.Children[I]).State = wsMinimized) = (FCommand = wnArrange));
        Enabled := Found;
      end;
  else
    Enabled := True;
  end;
end;

procedure TWindowAction.ExecuteTarget(Target: TObject);
begin
  var Form := MdiFormOf(Target);
  if Form = nil then
    Exit;
  var Client := Form.MdiClient;
  case FCommand of
    wnClose:
      if Assigned(Client.ActiveFrame) then
        Client.ActiveFrame.CloseChild;
    wnCascade: Client.Cascade;
    wnTileHorizontal: Client.Tile(tbHorizontal);
    wnTileVertical: Client.Tile(tbVertical);
    wnMinimizeAll:
      begin
        { minimizing one changes the order of the frames }
        var Frames: TArray<TMdiChildFrame> := nil;
        for var I := 0 to Client.ChildCount - 1 do
          if Client.Children[I] is TMdiChildFrame then
            Frames := Frames + [TMdiChildFrame(Client.Children[I])];
        for var Frame in Frames do
          Frame.Command(mcMinimize);
      end;
    wnArrange: Client.ArrangeIcons;
    wnNext: Client.ActivateNext;
    wnPrior: Client.ActivatePrevious;
  end;
end;

class function TWindowAction.Bind(AClient: TObject; AForm: TCustomForm; ACommand: TWindowCommand): TWindowAction;
begin
  Result := TWindowAction.Create(ActionOwner(AClient, AForm));
  Result.Control := AForm;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

{ ---- TTabAction ---- }

class function TTabAction.CommandCaption(ACommand: TTabCommand): string;
begin
  case ACommand of
    tcPrior: Result := SLangDef('action.tab.prior', '이전 탭');
    tcNext: Result := SLangDef('action.tab.next', '다음 탭');
  else
    Result := '';
  end;
end;

class function TTabAction.CommandIcon(ACommand: TTabCommand): string;
const
  Icons: array[TTabCommand] of string = ('', 'tab-prev', 'tab-next');
begin
  Result := Icons[ACommand];
end;

function TTabAction.TargetClass: TControlClass;
begin
  Result := TControl;
end;

procedure TTabAction.SetCommand(AValue: TTabCommand);
begin
  if FCommand = AValue then
    Exit;
  var OldCaption := CommandCaption(FCommand);
  var OldIcon := CommandIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, OldCaption, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, OldIcon, CommandIcon(FCommand));
end;

{ -1: there is none }
function TTabAction.NextOf(ATarget: TControl): Integer;
begin
  if ATarget is TPageControl then
    Result := TPageControl(ATarget).NextTabIndex(FCommand = tcNext, FWrap)
  else if ATarget is TCustomTabControl then
    Result := TCustomTabControl(ATarget).NextTabIndex(FCommand = tcNext, FWrap)
  else
    Result := -1;
end;

function TTabAction.HandlesTarget(Target: TObject): Boolean;
begin
  var Found := ResolveTarget(Target);
  Result := (FCommand <> tcNone) and ((Found is TPageControl) or (Found is TCustomTabControl)) and
    inherited HandlesTarget(Target);
end;

procedure TTabAction.UpdateTarget(Target: TObject);
begin
  Enabled := NextOf(ResolveTarget(Target)) >= 0;
end;

procedure TTabAction.ExecuteTarget(Target: TObject);
begin
  var Found := ResolveTarget(Target);
  var Index := NextOf(Found);
  if Index < 0 then
    Exit;
  if Found is TPageControl then
    TPageControl(Found).ChooseTab(Index)
  else
    TCustomTabControl(Found).ChooseTab(Index);
end;

class function TTabAction.Bind(AClient: TObject; AControl: TControl; ACommand: TTabCommand): TTabAction;
begin
  Result := TTabAction.Create(ActionOwner(AClient, AControl));
  Result.Control := AControl;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

{ ---- TFormatAction ---- }

class function TFormatAction.CommandCaption(ACommand: TFormatCommand): string;
begin
  case ACommand of
    fmBold: Result := SLangDef('action.format.bold', '굵게');
    fmItalic: Result := SLangDef('action.format.italic', '기울임');
    fmUnderline: Result := SLangDef('action.format.underline', '밑줄');
    fmStrikeOut: Result := SLangDef('action.format.strikeout', '취소선');
    fmBullets: Result := SLangDef('action.format.bullets', '글머리표');
    fmAlignLeft: Result := SLangDef('action.format.alignleft', '왼쪽 맞춤');
    fmAlignCenter: Result := SLangDef('action.format.aligncenter', '가운데 맞춤');
    fmAlignRight: Result := SLangDef('action.format.alignright', '오른쪽 맞춤');
  else
    Result := '';
  end;
end;

class function TFormatAction.CommandIcon(ACommand: TFormatCommand): string;
const
  Icons: array[TFormatCommand] of string = ('', 'format-bold', 'format-italic', 'format-underline', 'format-strikethrough',
    'list-bullet', 'text-align-left', 'text-align-center', 'text-align-right');
begin
  Result := Icons[ACommand];
end;

function TFormatAction.TargetIID: TGUID;
begin
  Result := IFormatTarget;
end;

function TFormatAction.HasCommand: Boolean;
begin
  Result := FCommand <> fmNone;
end;

procedure TFormatAction.SetCommand(AValue: TFormatCommand);
begin
  if FCommand = AValue then
    Exit;
  var OldCaption := CommandCaption(FCommand);
  var OldIcon := CommandIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, OldCaption, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, OldIcon, CommandIcon(FCommand));
end;

function TFormatAction.FinishesEditFirst: Boolean;
begin
  Result := False;
end;

procedure TFormatAction.UpdateTarget(Target: TObject);
begin
  var Editor: IFormatTarget;
  var Found := Supports(FindTarget(Target), IFormatTarget, Editor);
  Enabled := Found and Editor.CanFormat(FCommand);
  Checked := Found and Editor.HasFormat(FCommand);
end;

procedure TFormatAction.ExecuteTarget(Target: TObject);
begin
  var Editor: IFormatTarget;
  if Supports(FindTarget(Target), IFormatTarget, Editor) and Editor.CanFormat(FCommand) then
    Editor.ExecuteFormat(FCommand);
end;

class function TFormatAction.Bind(AClient: TObject; AControl: TControl; ACommand: TFormatCommand): TFormatAction;
begin
  Result := TFormatAction.Create(ActionOwner(AClient, AControl));
  Result.Control := AControl;
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

{ ---- TFileAction ---- }

const
  { half an inch, as TPrintOptions.Default }
  PlainMargin = 1270;

class function TFileAction.CommandCaption(ACommand: TFileCommand): string;
begin
  case ACommand of
    flOpen: Result := SLangDef('action.file.open', '열기...');
    flSaveAs: Result := SLangDef('action.file.saveas', '다른 이름으로 저장...');
    flOpenWith: Result := SLangDef('action.file.openwith', '연결 프로그램...');
    flRun: Result := SLangDef('action.file.run', '실행');
    flBrowseFolder: Result := SLangDef('action.file.browsefolder', '폴더 선택...');
    flPrintSetup: Result := SLangDef('action.file.printsetup', '인쇄 설정...');
    flPageSetup: Result := SLangDef('action.file.pagesetup', '페이지 설정...');
    flExit: Result := SLangDef('action.file.exit', '끝내기');
  else
    Result := '';
  end;
end;

class function TFileAction.CommandIcon(ACommand: TFileCommand): string;
const
  Icons: array[TFileCommand] of string = ('', 'file-open', 'file-saveas', 'file', 'play', 'folder-open', 'printer',
    'settings', 'window-close');
begin
  Result := Icons[ACommand];
end;

constructor TFileAction.Create(AOwner: TComponent);
begin
  inherited;
  FFilterIndex := 1;
  FPageMargins := Rect(PlainMargin, PlainMargin, PlainMargin, PlainMargin);
end;

function TFileAction.HasCommand: Boolean;
begin
  Result := FCommand <> flNone;
end;

procedure TFileAction.SetCommand(AValue: TFileCommand);
begin
  if FCommand = AValue then
    Exit;
  var OldCaption := CommandCaption(FCommand);
  var OldIcon := CommandIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, OldCaption, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, OldIcon, CommandIcon(FCommand));
end;

function TFileAction.FinishesEditFirst: Boolean;
begin
  Result := inherited FinishesEditFirst and not (FCommand in [flRun, flOpenWith, flPrintSetup, flPageSetup, flExit]);
end;

function TFileAction.ChooseFile(AIsSaving: Boolean): Boolean;
begin
  var Kind := TOpenDialog;
  if AIsSaving then
    Kind := TSaveDialog;
  var Dialog := Kind.Create(nil);
  try
    if AIsSaving then
      Dialog.Options := Dialog.Options + [ofOverwritePrompt, ofPathMustExist]
    else
      Dialog.Options := Dialog.Options + [ofFileMustExist, ofPathMustExist];
    if FMultiSelect and (FCommand = flOpen) then
      Dialog.Options := Dialog.Options + [ofAllowMultiSelect];
    Dialog.DefaultExt := FDefaultExt;
    Dialog.Filter := FFilter;
    Dialog.FilterIndex := FFilterIndex;
    Dialog.InitialDir := FFolder;
    Dialog.Title := FTitle;
    Dialog.FileName := FFileName;
    Result := Dialog.Execute;
    if not Result then
      Exit;
    FFileName := Dialog.FileName;
    FFiles := Dialog.Files.ToStringArray;
    if FFiles = nil then
      FFiles := [FFileName];
    FFilterIndex := Dialog.FilterIndex;
  finally
    Dialog.Free;
  end;
end;

{ the system's dialog: the platform's own has no margins }
function TFileAction.SetUpPage: Boolean;
begin
  var Tester := Vcl.Base.Forms.CurrentModalTester;
  if Assigned(Tester) then
  begin
    var Request := Default(Vcl.Base.Forms.TModalRequest);
    Request.Kind := 'PageSetup';
    Request.Result := IDCANCEL;
    Tester.Ask(Request);
    Exit(Request.Result = IDOK);
  end;
  var Info := Default(PAGESETUPDLGW_);
  Info.lStructSize := SizeOf(Info);
  Info.hwndOwner := GetActiveWindow;
  Info.Flags := PSD_INHUNDREDTHSOFMILLIMETERS or PSD_MARGINS;
  Info.rtMargin := FPageMargins;
  if Printer.Printers.Count > 0 then
  begin
    var Device, Driver, Port: array[0..MAX_PATH] of Char;
    var Mode: THandle := 0;
    Printer.GetPrinter(Device, Driver, Port, Mode);
    { a copy: the dialog may move it or give it back freed }
    if Mode <> 0 then
    begin
      var Size := GlobalSize(Mode);
      Info.hDevMode := GlobalAlloc(GHND, Size);
      Move(GlobalLock(Mode)^, GlobalLock(Info.hDevMode)^, Size);
      GlobalUnlock(Info.hDevMode);
      GlobalUnlock(Mode);
    end;
  end;
  Vcl.Base.Forms.Application.ModalStarted;
  try
    Result := PageSetupDlg(Info);
  finally
    Vcl.Base.Forms.Application.ModalFinished;
  end;
  if Result then
  begin
    FPageMargins := Info.rtMargin;
    if (Info.hDevMode <> 0) and (Info.hDevNames <> 0) then
    begin
      var Names := PDevNames(GlobalLock(Info.hDevNames));
      var Name := string(PChar(Names) + Names^.wDeviceOffset);
      GlobalUnlock(Info.hDevNames);
      { the printer keeps the mode }
      Printer.SetPrinter(PChar(Name), nil, nil, Info.hDevMode);
      Info.hDevMode := 0;
    end;
  end;
  if Info.hDevMode <> 0 then
    GlobalFree(Info.hDevMode);
  if Info.hDevNames <> 0 then
    GlobalFree(Info.hDevNames);
end;

function TFileAction.Run: Boolean;
begin
  Result := False;
  case FCommand of
    flOpen: Result := ChooseFile(False);
    flSaveAs: Result := ChooseFile(True);
    flOpenWith:
      if (FFileName <> '') or ChooseFile(False) then
      begin
        var Info := Default(OPENASINFO);
        Info.pcszFile := PChar(FFileName);
        Info.oaifInFlags := OAIF_ALLOW_REGISTRATION or OAIF_EXEC;
        Result := Succeeded(SHOpenWithDialog(GetActiveWindow, Info));
      end;
    flRun:
      if (FFileName <> '') or ChooseFile(False) then
      begin
        var Answer: TShellExecuteResult;
        Result := ShellOpen(FFileName, Answer, FParams, FFolder);
        if not Result then
          raise EInvalidOperation.CreateFmt(SLangDef('action.file.run.failed', '%s 을(를) 실행하지 못했습니다. %s'),
            [FFileName, Answer.ToString]);
      end;
    flBrowseFolder:
      begin
        var Chosen: string;
        Result := SelectDir(FTitle, FFolder, Chosen);
        if Result then
          FFolder := Chosen;
      end;
    flPrintSetup:
      begin
        var Setup := TPrinterSetupDialog.Execute;
        Result := Setup.Confirmed;
        if Result then
        begin
          FPrinterSetup := Setup;
          ApplyPrinterSetup(Setup);
        end;
      end;
    flPageSetup: Result := SetUpPage;
    flExit:
      if Assigned(Vcl.WinForms.Application.MainForm) then
      begin
        { OnCloseQuery is asked }
        Vcl.WinForms.Application.MainForm.Close;
        Result := True;
      end;
  end;
end;

class function TFileAction.Bind(AClient: TObject; ACommand: TFileCommand): TFileAction;
begin
  Result := TFileAction.Create(ActionOwner(AClient, nil));
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

{ ---- TInternetAction ---- }

class function TInternetAction.CommandCaption(ACommand: TInternetCommand): string;
begin
  case ACommand of
    iaBrowseURL: Result := SLangDef('action.internet.browse', '웹 주소 열기');
    iaSendMail: Result := SLangDef('action.internet.mail', '메일 보내기...');
  else
    Result := '';
  end;
end;

class function TInternetAction.CommandIcon(ACommand: TInternetCommand): string;
const
  Icons: array[TInternetCommand] of string = ('', 'globe', 'message');
begin
  Result := Icons[ACommand];
end;

procedure TInternetAction.SetCommand(AValue: TInternetCommand);
begin
  if FCommand = AValue then
    Exit;
  var OldCaption := CommandCaption(FCommand);
  var OldIcon := CommandIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, OldCaption, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, OldIcon, CommandIcon(FCommand));
end;

function TInternetAction.HasCommand: Boolean;
begin
  Result := FCommand <> iaNone;
end;

{ of a mailto address: a blank is %20 there, not + }
function MailPart(const AText: string; const AKept: TSysCharSet = []): string;
begin
  Result := '';
  for var Item in TEncoding.UTF8.GetBytes(AText) do
    if CharInSet(Char(Item), ['A'..'Z', 'a'..'z', '0'..'9', '-', '.', '_', '~'] + AKept) then
      Result := Result + Char(Item)
    else
      Result := Result + '%' + IntToHex(Item, 2);
end;

function TInternetAction.Address: string;
begin
  Result := '';
  case FCommand of
    iaBrowseURL:
      begin
        var Text := Trim(FURL);
        if Text = '' then
          Exit;
        if Text.StartsWith('http://', True) or Text.StartsWith('https://', True) then
          Exit(Text);
        { host:port has a colon too, a path or another scheme has no host before it }
        var Host := Text.Split(['/', '?', '#'])[0];
        var IsHost := Host <> '';
        for var Letter in Host do
          IsHost := IsHost and ((Ord(Letter) > 127) or CharInSet(Letter, ['0'..'9', 'A'..'Z', 'a'..'z', '-', '.', ':']));
        var Colon := Host.IndexOf(':');
        var Port: Integer;
        if IsHost and ((Colon < 0) or ((Colon > 0) and TryStrToInt(Host.Substring(Colon + 1), Port))) and
          (Host.Contains('.') or (Colon > 0) or SameText(Host, 'localhost')) then
          Result := 'https://' + Text;
      end;
    iaSendMail:
      begin
        Result := 'mailto:' + MailPart(FRecipient, ['@', ',']);
        var Mark := '?';
        if FSubject <> '' then
        begin
          Result := Result + Mark + 'subject=' + MailPart(FSubject);
          Mark := '&';
        end;
        if FBody <> '' then
          Result := Result + Mark + 'body=' + MailPart(AdjustLineBreaks(FBody, tlbsCRLF));
      end;
  end;
end;

function TInternetAction.CanRun: Boolean;
begin
  Result := Address <> '';
end;

function TInternetAction.Run: Boolean;
begin
  Result := False;
  if Assigned(FOnOpenAddress) then
    FOnOpenAddress(Self, Address, Result);
  if Result then
    Exit;
  var Answer: TShellExecuteResult;
  Result := ShellOpen(Address, Answer);
  if not Result then
    raise EInvalidOperation.CreateFmt(SLangDef('action.internet.failed', '주소를 열지 못했습니다. %s'), [Answer.ToString]);
end;

class function TInternetAction.Bind(AClient: TObject; ACommand: TInternetCommand): TInternetAction;
begin
  Result := TInternetAction.Create(ActionOwner(AClient, nil));
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

end.
