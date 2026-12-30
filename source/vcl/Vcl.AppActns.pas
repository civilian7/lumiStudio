/// <summary>Help actions and file download actions.</summary>
unit Vcl.AppActns;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.StdActns;
{$ENDREGION}

type
  /// <summary>Help commands. The names are stored in form files, so only add at the end.</summary>
  THelpCommand = (hpNone, hpContents, hpTopicSearch, hpUsingHelp, hpContext);

  /// <summary>
  ///   Help action. Asks <c>Application.OnHelp</c>, and if not taken there, opens <c>Application.HelpFile</c>.
  ///   Context help changes the cursor to a question mark and shows the help of the clicked control
  ///   (<c>THelpMode</c>).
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
    /// <summary>Default caption of the command.</summary>
    class function CommandCaption(ACommand: THelpCommand): string; static;
    /// <summary>Default icon of the command.</summary>
    class function CommandIcon(ACommand: THelpCommand): string; static;
    /// <summary>Creates the action and links it to a button or menu item.</summary>
    class function Bind(AClient: TObject; ACommand: THelpCommand): THelpAction; static;
  published
    /// <summary>Help command. When chosen, the caption, hint and icon are filled if empty or default.</summary>
    property Command: THelpCommand read FCommand write SetCommand default hpNone;
  end;

  /// <summary>Action that downloads a file from the web, showing a progress window. <c>OnAccept</c> is called when all
///   is received.</summary>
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
    /// <summary>Address to download. Only http and https are accepted.</summary>
    property URL: string read FURL write FURL;
    /// <summary>File to save. If empty, asks where to save and the chosen file goes here.</summary>
    property FileName: string read FFileName write FFileName;
    /// <summary>SHA-256 (hexadecimal) of the received file. If given, fails when it differs.</summary>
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
