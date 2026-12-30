/// <summary>도움말 액션과 파일 내려받기 액션.</summary>
unit Vcl.AppActns;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.StdActns;
{$ENDREGION}

type
  /// <summary>도움말 명령. 폼 파일에 이름이 저장되므로 끝에만 더한다.</summary>
  THelpCommand = (hpNone, hpContents, hpTopicSearch, hpUsingHelp, hpContext);

  /// <summary>
  ///   도움말 액션. <c>Application.OnHelp</c> 에 묻고, 거기서 받지 않으면 <c>Application.HelpFile</c> 을 연다. 상황별 도움말은
  ///   커서를 물음표로 바꾸어 누른 컨트롤의 도움말을 보인다(<c>THelpMode</c>).
  /// </summary>
  THelpAction = class(TProgramAction)
  private
    FCommand: THelpCommand;
    procedure SetCommand(AValue: THelpCommand);
  protected
    function HasCommand: Boolean; override;
    function CanRun: Boolean; override;
    function Run: Boolean; override;
  public
    /// <summary>False.</summary>
    function FinishesEditFirst: Boolean; override;
    /// <summary>명령의 기본 캡션.</summary>
    class function CommandCaption(ACommand: THelpCommand): string; static;
    /// <summary>명령의 기본 아이콘.</summary>
    class function CommandIcon(ACommand: THelpCommand): string; static;
    /// <summary>액션을 만들어 버튼·메뉴 항목에 잇는다.</summary>
    class function Bind(AClient: TObject; ACommand: THelpCommand): THelpAction; static;
  published
    /// <summary>도움말 명령. 고르면 캡션·힌트·아이콘이 비어 있거나 기본값일 때 채워진다.</summary>
    property Command: THelpCommand read FCommand write SetCommand default hpNone;
  end;

  /// <summary>웹의 파일을 진행 창을 보이며 내려받는 액션. 다 받으면 <c>OnAccept</c> 가 불린다.</summary>
  TDownloadAction = class(TProgramAction)
  private
    FFileName: string;
    FSha256: string;
    FURL: string;
    FAskedName: string;
  protected
    function CanRun: Boolean; override;
    function Run: Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>받을 주소. http·https 만 받는다.</summary>
    property URL: string read FURL write FURL;
    /// <summary>저장할 파일. 비우면 저장할 곳을 묻고, 고른 파일이 여기 들어간다.</summary>
    property FileName: string read FFileName write FFileName;
    /// <summary>받은 파일의 SHA-256(16진수). 주면 다를 때 실패한다.</summary>
    property Sha256: string read FSha256 write FSha256;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.IOUtils,
  System.Lang,
  System.ShellExecute,
  Winapi.Windows,
  Vcl.WinForms,
  Vcl.Dialogs,
  Vcl.DownloadDialog,
  Vcl.Help;
{$ENDREGION}

{ ---- THelpAction ---- }

class function THelpAction.CommandCaption(ACommand: THelpCommand): string;
begin
  case ACommand of
    hpContents: Result := SLangDef('action.help.contents', '도움말 목차');
    hpTopicSearch: Result := SLangDef('action.help.topicsearch', '도움말 항목 찾기');
    hpUsingHelp: Result := SLangDef('action.help.usinghelp', '도움말 사용법');
    hpContext: Result := SLangDef('action.help.context', '상황별 도움말');
  else
    Result := '';
  end;
end;

class function THelpAction.CommandIcon(ACommand: THelpCommand): string;
const
  Icons: array[THelpCommand] of string = ('', 'book', 'search', 'info', 'help');
begin
  Result := Icons[ACommand];
end;

procedure THelpAction.SetCommand(AValue: THelpCommand);
begin
  if FCommand = AValue then
    Exit;
  var OldCaption := CommandCaption(FCommand);
  var OldIcon := CommandIcon(FCommand);
  FCommand := AValue;
  ApplyDefaultCaption(Self, OldCaption, CommandCaption(FCommand));
  ApplyDefaultIcon(Self, OldIcon, CommandIcon(FCommand));
end;

function THelpAction.HasCommand: Boolean;
begin
  Result := FCommand <> hpNone;
end;

function THelpAction.FinishesEditFirst: Boolean;
begin
  Result := False;
end;

function THelpAction.CanRun: Boolean;
begin
  case FCommand of
    hpContext: Result := True;
    { how to use help is not in the program's own file }
    hpUsingHelp: Result := Assigned(Application.OnHelp);
  else
    Result := Assigned(Application.OnHelp) or (Application.HelpFile <> '');
  end;
end;

function THelpAction.Run: Boolean;
begin
  if FCommand = hpContext then
  begin
    THelpMode.Enter;
    Exit(True);
  end;
  Result := False;
  var CallHelp := True;
  var Handler := Application.OnHelp;
  if Assigned(Handler) then
    case FCommand of
      hpContents: Result := Handler(HELP_CONTENTS, 0, CallHelp);
      hpTopicSearch: Result := Handler(HELP_PARTIALKEY, THelpEventData(PChar('')), CallHelp);
      hpUsingHelp: Result := Handler(HELP_HELPONHELP, 0, CallHelp);
    end;
  if Result or not CallHelp or (FCommand = hpUsingHelp) or (Application.HelpFile = '') then
    Exit;
  var Name := Application.HelpFile;
  if not TPath.IsPathRooted(Name) then
    Name := ExtractFilePath(ParamStr(0)) + Name;
  var Answer: TShellExecuteResult;
  Result := ShellOpen(Name, Answer);
  if not Result then
    raise EInvalidOperation.CreateFmt(SLangDef('action.help.failed', '도움말 %s 을(를) 열지 못했습니다. %s'), [Name, Answer.ToString]);
end;

class function THelpAction.Bind(AClient: TObject; ACommand: THelpCommand): THelpAction;
begin
  Result := THelpAction.Create(ActionOwner(AClient, nil));
  Result.Command := ACommand;
  LinkAction(AClient, Result);
end;

{ ---- TDownloadAction ---- }

constructor TDownloadAction.Create(AOwner: TComponent);
begin
  inherited;
  ApplyDefaultCaption(Self, '', SLangDef('action.internet.download', '파일 내려받기...'));
  ApplyDefaultIcon(Self, '', 'arrow-down');
end;

function TDownloadAction.CanRun: Boolean;
begin
  Result := FURL.StartsWith('https://', True) or FURL.StartsWith('http://', True);
end;

function TDownloadAction.Run: Boolean;
begin
  { a name the user gave is asked for again: another address would go over the first file }
  if (FFileName = '') or (FFileName = FAskedName) then
  begin
    var Dialog := autofree TSaveDialog.Create(nil);
    { the last part of the address, which may name no file }
    var Name := FURL.Split(['?', '#'])[0];
    Name := Name.Substring(Name.IndexOf('://') + 3);
    if Name.Contains('/') then
      Dialog.FileName := Name.Substring(Name.LastIndexOf('/') + 1);
    if not Dialog.Execute then
      Exit(False);
    FFileName := Dialog.FileName;
    FAskedName := FFileName;
  end;
  var Problem: string;
  Result := TDownloadDialog.Execute(Caption.TrimRight(['.']), FURL, FFileName, FSha256, Problem);
  if not Result and (Problem <> '') then
    raise EInOutError.Create(Problem);
end;

end.
