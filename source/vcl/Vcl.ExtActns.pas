/// <summary>
///   창·파일·탭·서식·인터넷 액션. 델파이의 <c>TWindowClose</c>, <c>TFileOpen</c>, <c>TNextTab</c>, <c>TRichEditBold</c>,
///   <c>TBrowseURL</c> 들을 분야마다 한 클래스로 두고 <c>Command</c> 로 고른다.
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
  /// <summary>MDI 창 명령. 폼 파일에 이름이 저장되므로 끝에만 더한다.</summary>
  TWindowCommand = (wnNone, wnClose, wnCascade, wnTileHorizontal, wnTileVertical, wnMinimizeAll, wnArrange, wnNext, wnPrior);

  /// <summary>MDI 자식 창을 닫고 늘어놓고 옮겨 다니는 액션. 대상은 <c>FormStyle</c> 이 <c>fsMDIForm</c> 인 폼이다.</summary>
  TWindowAction = class(TControlAction)
  private
    FCommand: TWindowCommand;
    procedure SetCommand(AValue: TWindowCommand);
    function MdiFormOf(ATarget: TObject): TCustomForm;
  protected
    function TargetClass: TControlClass; override;
  public
    /// <summary>False — 창만 옮긴다. 닫기는 그 창이 스스로 묻는다.</summary>
    function FinishesEditFirst: Boolean; override;
    function HandlesTarget(Target: TObject): Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>명령의 기본 캡션.</summary>
    class function CommandCaption(ACommand: TWindowCommand): string; static;
    /// <summary>명령의 기본 아이콘.</summary>
    class function CommandIcon(ACommand: TWindowCommand): string; static;
    /// <summary>액션을 만들어 버튼·메뉴 항목에 잇는다.</summary>
    class function Bind(AClient: TObject; AForm: TCustomForm; ACommand: TWindowCommand): TWindowAction; static;
  published
    /// <summary>창 명령. 고르면 캡션·힌트·아이콘이 비어 있거나 기본값일 때 채워진다.</summary>
    property Command: TWindowCommand read FCommand write SetCommand default wnNone;
  end;

  /// <summary>탭 명령. 폼 파일에 이름이 저장되므로 끝에만 더한다.</summary>
  TTabCommand = (tcNone, tcPrior, tcNext);

  /// <summary>탭을 앞뒤로 옮기는 액션. 대상은 <c>TPageControl</c> 과 <c>TTabControl</c> 이고, 숨기거나 끈 탭은 건너뛴다.</summary>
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
    /// <summary>명령의 기본 캡션.</summary>
    class function CommandCaption(ACommand: TTabCommand): string; static;
    /// <summary>명령의 기본 아이콘.</summary>
    class function CommandIcon(ACommand: TTabCommand): string; static;
    /// <summary>액션을 만들어 버튼·메뉴 항목에 잇는다.</summary>
    class function Bind(AClient: TObject; AControl: TControl; ACommand: TTabCommand): TTabAction; static;
  published
    /// <summary>탭 명령. 고르면 캡션·힌트·아이콘이 비어 있거나 기본값일 때 채워진다.</summary>
    property Command: TTabCommand read FCommand write SetCommand default tcNone;
    /// <summary>끝에서 반대편 끝으로 이어 간다. 끄면(기본) 끝에서 흐려진다.</summary>
    property Wrap: Boolean read FWrap write FWrap default False;
  end;

  /// <summary>서식 액션 — 굵게·기울임·밑줄·취소선, 글머리표, 정렬. 대상은 <c>IFormatTarget</c>.</summary>
  TFormatAction = class(TTargetAction)
  private
    FCommand: TFormatCommand;
    procedure SetCommand(AValue: TFormatCommand);
  protected
    function TargetIID: TGUID; override;
    function HasCommand: Boolean; override;
  public
    /// <summary>False — 치는 중에도 서식을 건다.</summary>
    function FinishesEditFirst: Boolean; override;
    procedure UpdateTarget(Target: TObject); override;
    procedure ExecuteTarget(Target: TObject); override;
    /// <summary>명령의 기본 캡션.</summary>
    class function CommandCaption(ACommand: TFormatCommand): string; static;
    /// <summary>명령의 기본 아이콘.</summary>
    class function CommandIcon(ACommand: TFormatCommand): string; static;
    /// <summary>액션을 만들어 버튼·메뉴 항목에 잇는다.</summary>
    class function Bind(AClient: TObject; AControl: TControl; ACommand: TFormatCommand): TFormatAction; static;
  published
    /// <summary>서식 명령. 고르면 캡션·힌트·아이콘이 비어 있거나 기본값일 때 채워진다.</summary>
    property Command: TFormatCommand read FCommand write SetCommand default fmNone;
  end;

  /// <summary>파일 명령. 폼 파일에 이름이 저장되므로 끝에만 더한다.</summary>
  TFileCommand = (flNone, flOpen, flSaveAs, flOpenWith, flRun, flBrowseFolder, flPrintSetup, flPageSetup, flExit);

  /// <summary>
  ///   파일을 고르고 실행하는 액션. 고른 것은 <see cref="FileName"/>·<see cref="Folder"/> 에 들어가고 <c>OnAccept</c> 가 불린다 —
  ///   열고 저장하는 일은 거기서 한다.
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
    /// <summary>실행·종료·인쇄 설정은 치던 것과 상관없다.</summary>
    function FinishesEditFirst: Boolean; override;
    /// <summary>명령의 기본 캡션.</summary>
    class function CommandCaption(ACommand: TFileCommand): string; static;
    /// <summary>명령의 기본 아이콘.</summary>
    class function CommandIcon(ACommand: TFileCommand): string; static;
    /// <summary>액션을 만들어 버튼·메뉴 항목에 잇는다.</summary>
    class function Bind(AClient: TObject; ACommand: TFileCommand): TFileAction; static;
    /// <summary>고른 파일 모두(<see cref="MultiSelect"/>).</summary>
    property Files: TArray<string> read FFiles;
    /// <summary>페이지 설정에서 고른 여백(1/100 mm). 처음은 사방 12.7mm. 용지와 방향은 <c>Printer</c> 에 들어간다.</summary>
    property PageMargins: TRect read FPageMargins write FPageMargins;
    /// <summary>인쇄 설정에서 고른 것. <c>Printer</c> 에도 들어간다.</summary>
    property PrinterSetup: TPrinterSetupResult read FPrinterSetup;
  published
    /// <summary>파일 명령. 고르면 캡션·힌트·아이콘이 비어 있거나 기본값일 때 채워진다.</summary>
    property Command: TFileCommand read FCommand write SetCommand default flNone;
    /// <summary>확장자를 치지 않았을 때 붙일 확장자.</summary>
    property DefaultExt: string read FDefaultExt write FDefaultExt;
    /// <summary>대화상자의 처음 파일이자 고른 파일. 실행과 연결 프로그램은 이 파일을 열고, 비어 있으면 먼저 고르게 한다.</summary>
    property FileName: string read FFileName write FFileName;
    /// <summary>파일 형식 — <c>문서 (*.txt)|*.txt|모든 파일 (*.*)|*.*</c>.</summary>
    property Filter: string read FFilter write FFilter;
    /// <summary>처음 형식이자 고른 형식(1부터).</summary>
    property FilterIndex: Integer read FFilterIndex write FFilterIndex default 1;
    /// <summary>대화상자의 처음 폴더. 폴더 선택은 고른 폴더가 여기 들어가고, 실행은 작업 폴더로 쓴다.</summary>
    property Folder: string read FFolder write FFolder;
    /// <summary>열기에서 여럿을 고를 수 있다.</summary>
    property MultiSelect: Boolean read FMultiSelect write FMultiSelect default False;
    /// <summary>실행할 파일에 줄 인자.</summary>
    property Params: string read FParams write FParams;
    /// <summary>대화상자의 제목. 비우면 윈도우의 것.</summary>
    property Title: string read FTitle write FTitle;
  end;

  /// <summary>인터넷 명령. 폼 파일에 이름이 저장되므로 끝에만 더한다.</summary>
  TInternetCommand = (iaNone, iaBrowseURL, iaSendMail);

  /// <summary>주소를 열기 전에 불린다. AHandled 를 켜면 열지 않는다 — 프로그램이 제 창에 보일 때 쓴다.</summary>
  TOpenAddressEvent = procedure(Sender: TObject; const AAddress: string; var AHandled: Boolean) of object;

  /// <summary>웹 주소를 기본 브라우저로 열거나 메일 프로그램에 새 메일을 띄우는 액션.</summary>
  /// <remarks>웹 주소는 http·https 만 연다 — 주소 자리에 들어온 파일 경로나 다른 프로그램의 주소는 실행하지 않는다.</remarks>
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
    /// <summary>열 주소 — <c>https://…</c> 나 <c>mailto:…</c>. 열 수 없는 주소면 빈 글.</summary>
    function Address: string;
    /// <summary>명령의 기본 캡션.</summary>
    class function CommandCaption(ACommand: TInternetCommand): string; static;
    /// <summary>명령의 기본 아이콘.</summary>
    class function CommandIcon(ACommand: TInternetCommand): string; static;
    /// <summary>액션을 만들어 버튼·메뉴 항목에 잇는다.</summary>
    class function Bind(AClient: TObject; ACommand: TInternetCommand): TInternetAction; static;
  published
    /// <summary>인터넷 명령. 고르면 캡션·힌트·아이콘이 비어 있거나 기본값일 때 채워진다.</summary>
    property Command: TInternetCommand read FCommand write SetCommand default iaNone;
    /// <summary>웹 주소. <c>https://</c> 는 없어도 된다.</summary>
    property URL: string read FURL write FURL;
    /// <summary>메일을 받을 사람. 여럿이면 쉼표로 잇는다.</summary>
    property Recipient: string read FRecipient write FRecipient;
    /// <summary>메일 제목.</summary>
    property Subject: string read FSubject write FSubject;
    /// <summary>메일 본문.</summary>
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
