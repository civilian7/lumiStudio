unit Setup.Wizard;

{ Setup's window: where to, the license, the tasks, the work, the end. A program of its own (lumisetupui, or a product's)
  that the setup file unpacks and starts (Setup.Main); it installs with the same units from that file. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.Base.Forms, Vcl.Forms, Vcl.WinControls, Vcl.Controls, Vcl.Buttons, Vcl.CheckControls,
  Vcl.Edit, Vcl.Labels, Vcl.Memo, Vcl.RangeControls, Vcl.Timers, Vcl.Wizard, Setup.Payload, Setup.Install,
  Setup.Main;
{$ENDREGION}

type
  TWorkThread = class;

  TSetupWizard = class(TForm)
  published
    Steps: TWizard;
    PlacePage: TWizardPage;
    ForMe: TRadioButton;
    ForAll: TRadioButton;
    FolderLabel: TLabel;
    FolderEdit: TEdit;
    BrowseButton: TButton;
    RoomLabel: TLabel;
    InstalledLabel: TLabel;
    LicensePage: TWizardPage;
    LicenseMemo: TMemo;
    AcceptBox: TCheckBox;
    TasksPage: TWizardPage;
    WorkPage: TWizardPage;
    WorkLabel: TLabel;
    WorkBar: TProgressBar;
    DonePage: TWizardPage;
    DoneLabel: TLabel;
    StartBox: TCheckBox;
    procedure ScopeClick(ASender: TObject);
    procedure BrowseClick(ASender: TObject);
    procedure AcceptClick(ASender: TObject);
    procedure StepsPageChanging(ASender: TObject; AFromIndex, AToIndex: Integer; var AAllow: Boolean);
    procedure StepsPageChanged(ASender: TObject);
    procedure StepsFinish(ASender: TObject);
    procedure StepsCancel(ASender: TObject);
    procedure FormCloseQuery(ASender: TObject; var ACanClose: Boolean);
  strict private
    FCommandLine: TCommandLine;
    FPayload: TPayload;
    FInstaller: TInstaller;
    FBoxes: TArray<TCheckBox>;
    FTimer: TTimer;
    FThread: TWorkThread;
    { it was installed, or could not be }
    FEnded, FFinished, FFilling: Boolean;
    FAnswer: Integer;
    procedure MakeInstaller(AAllUsers: TChoice);
    procedure ShowPlace;
    procedure ShowTasks;
    procedure ShowButtons;
    procedure TakeChoices;
    procedure StartWork;
    procedure TimerTick(ASender: TObject);
    procedure WorkEnded;
  public
    procedure Prepare(const ACommandLine: TCommandLine; APayload: TPayload);
    destructor Destroy; override;
    { the program's exit code }
    property Answer: Integer read FAnswer;
  end;

  TWorkThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Installer: TInstaller;
    Done, Total: Int64;
    Cancelled, Ended: Boolean;
    Answer: Integer;
    Problem: string;
  end;

{ the wizard program: its exit code }
function RunWizardProgram: Integer;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows, Winapi.ActiveX, Vcl.SelectDirectory, {$IFDEF LUMI_SETUP_TEST}Vcl.Graphics, {$ENDIF}Setup.Common, Setup.Log,
  Setup.Texts, Setup.Dialogs;
{$ENDREGION}

{$R *.form}

procedure TWorkThread.Execute;
begin
  CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
  Answer := Installer.TryInstall(
    function(ADone, ATotal: Int64): Boolean
    begin
      Total := ATotal;
      Done := ADone;
      Result := not Cancelled;
    end, Problem);
  CoUninitialize;
  Ended := True;
end;

destructor TSetupWizard.Destroy;
begin
  FInstaller.Free;
  inherited;
end;

procedure TSetupWizard.Prepare(const ACommandLine: TCommandLine; APayload: TPayload);
begin
  FCommandLine := ACommandLine;
  FPayload := APayload;
  FAnswer := ExitCancelled;
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 100;
  FTimer.OnTimer := TimerTick;
  MakeInstaller(ACommandLine.Setup.AllUsers);

  Caption := Format(SetupText(txSetupTitle), [FInstaller.AppName]);
  Steps.BtnBack.Caption := InLanguage('< 이전(&B)', '< &Back');
  Steps.BtnCancel.Caption := InLanguage('취소(&C)', '&Cancel');
  Steps.BtnFinish.Caption := InLanguage('마침(&F)', '&Finish');
  PlacePage.Title := InLanguage('설치 위치', 'Where to install');
  PlacePage.Description := Format('%s %s', [FInstaller.AppName, FInstaller.AppVersion]);
  ForMe.Caption := InLanguage('나만 사용(&M)', 'Only for &me');
  ForAll.Caption := InLanguage('이 컴퓨터의 모든 사용자(&A) - 관리자 권한이 필요합니다', 'For &all users of this computer - needs administrator rights');
  FolderLabel.Caption := InLanguage('폴더(&D):', 'F&older:');
  BrowseButton.Caption := InLanguage('찾아보기(&R)...', 'B&rowse...');
  LicensePage.Title := InLanguage('라이선스', 'License');
  LicensePage.Description := InLanguage('설치하려면 라이선스에 동의해야 합니다.', 'Accept the license to install.');
  AcceptBox.Caption := InLanguage('라이선스에 동의합니다(&A)', 'I &accept the license');
  TasksPage.Title := InLanguage('추가 작업', 'Additional tasks');
  TasksPage.Description := InLanguage('설치하면서 함께 할 작업을 고르세요.', 'Choose what else Setup does.');
  WorkPage.Title := InLanguage('설치 중', 'Installing');
  WorkPage.Description := PlacePage.Description;
  WorkLabel.Caption := InLanguage('파일을 설치하고 있습니다.', 'Installing the files.');
  DonePage.Title := InLanguage('설치 완료', 'Installed');
  DonePage.Description := PlacePage.Description;
  DoneLabel.Caption := Format(InLanguage('%s 프로그램을 설치했습니다.', '%s was installed.'), [FInstaller.AppName]);
  StartBox.Caption := InLanguage('지금 시작(&S)', '&Start it now');

  var License := APayload.Manifest.S['license'];
  LicensePage.PageVisible := License <> '';
  LicenseMemo.Text := License.Replace(#13, '', [rfReplaceAll]).Replace(#10, #13#10, [rfReplaceAll]);
  ShowPlace;
  ShowTasks;
  ShowButtons;
end;

procedure TSetupWizard.MakeInstaller(AAllUsers: TChoice);
begin
  FreeAndNil(FInstaller);
  FCommandLine.Setup.AllUsers := AAllUsers;
  FInstaller := InstallerClass.Create(FPayload, FCommandLine.Setup);
end;

function SizeOnDisk(ASize: Int64): string;
begin
  Result := if ASize >= 1 shl 30 then Format('%.1f GB', [ASize / (1 shl 30)]) else Format('%d MB', [ASize shr 20 + 1]);
end;

procedure TSetupWizard.ShowPlace;
begin
  FFilling := True;
  ForMe.Checked := not FInstaller.AllUsers;
  ForAll.Checked := FInstaller.AllUsers;
  FFilling := False;
  FolderEdit.Text := FInstaller.AppDir;
  { an update goes where the program is }
  var Installed := FInstaller.Previous.Found;
  ForMe.Enabled := not Installed;
  ForAll.Enabled := not Installed;
  FolderEdit.Enabled := not Installed;
  BrowseButton.Enabled := not Installed;
  InstalledLabel.Visible := Installed;
  InstalledLabel.Caption := Format(InLanguage('설치된 %s 버전을 %s 버전으로 바꿉니다.', 'Version %s is installed and becomes %s.'),
    [FInstaller.Previous.Version, FInstaller.AppVersion]);
  RoomLabel.Caption := Format(InLanguage('필요한 공간: %s', 'Space needed: %s'), [SizeOnDisk(FInstaller.TotalSize)]);
end;

procedure TSetupWizard.ShowTasks;
const
  Side = 24;
begin
  for var Box in FBoxes do
    Box.Free;
  FBoxes := nil;
  for var I := TasksPage.ControlCount - 1 downto 0 do
    TasksPage.Controls[I].Free;
  var Top_ := 8;
  var Group := '';
  var Tasks := FInstaller.Tasks;
  for var Task in Tasks do
  begin
    if Task.Group <> Group then
    begin
      Group := Task.Group;
      var Title := TLabel.Create(Self);
      Title.Parent := TasksPage;
      Title.SetBounds(Side - 4, Top_ + 8, 512, 20);
      Title.Caption := Group;
      Inc(Top_, 34);
    end;
    var Box := TCheckBox.Create(Self);
    Box.Parent := TasksPage;
    Box.SetBounds(Side + 12, Top_, 500, 24);
    Box.Caption := Task.Text;
    Box.Checked := Task.Selected;
    FBoxes := FBoxes + [Box];
    Inc(Top_, 28);
  end;
  TasksPage.PageVisible := Length(Tasks) > 0;
end;

procedure TSetupWizard.ShowButtons;
begin
  var Page := Steps.ActivePage;
  var Last := if TasksPage.PageVisible then TasksPage else if LicensePage.PageVisible then LicensePage else PlacePage;
  Steps.BtnNext.Caption := if Page = Last then InLanguage('설치(&I)', '&Install') else InLanguage('다음(&N) >', '&Next >');
  if Page = WorkPage then
    Steps.Buttons := [wbCancel]
  else if Page = DonePage then
    Steps.Buttons := [wbFinish]
  else
    Steps.Buttons := [wbBack, wbNext, wbCancel];
  Steps.BtnNext.Enabled := (Page <> LicensePage) or AcceptBox.Checked;
end;

procedure TSetupWizard.ScopeClick(ASender: TObject);
begin
  if FFilling or (ForAll.Checked = FInstaller.AllUsers) then
    Exit;
  MakeInstaller(if ForAll.Checked then chYes else chNo);
  ShowPlace;
  ShowTasks;
end;

procedure TSetupWizard.BrowseClick(ASender: TObject);
begin
  var Folder := FolderEdit.Text;
  if SelectDir(string(BrowseButton.Caption).Replace('&', ''), Folder, Folder) then
    { the program's own folder in the one that was chosen }
    if SameText(ExtractFileName(RemoveBackslash(Folder)), FPayload.Manifest.S['dir']) then
      FolderEdit.Text := Folder
    else
      FolderEdit.Text := AddBackslash(Folder) + FPayload.Manifest.S['dir'];
end;

procedure TSetupWizard.AcceptClick(ASender: TObject);
begin
  ShowButtons;
end;

procedure TSetupWizard.StepsPageChanging(ASender: TObject; AFromIndex, AToIndex: Integer; var AAllow: Boolean);
begin
  if AToIndex < AFromIndex then
    Exit;
  if (Steps.Pages[AFromIndex] = PlacePage) and FInstaller.AllUsers and not IsAdmin then
  begin
    { the setup file starts itself again as administrator, and with it this window }
    AAllow := False;
    FAnswer := ExitElevate;
    FEnded := True;
    Close;
    Exit;
  end;
  if (Steps.Pages[AFromIndex] = LicensePage) and not AcceptBox.Checked then
    AAllow := False;
end;

procedure TSetupWizard.StepsPageChanged(ASender: TObject);
begin
  ShowButtons;
  if (Steps.ActivePage = WorkPage) and not Assigned(FThread) then
    StartWork;
end;

procedure TSetupWizard.TakeChoices;
begin
  FInstaller.AppDir := Trim(FolderEdit.Text);
  var Tasks := Copy(FInstaller.Tasks);
  for var I := 0 to High(Tasks) do
  begin
    Tasks[I].Selected := FBoxes[I].Checked;
    Tasks[I].NotOffered := False;
  end;
  FInstaller.Tasks := Tasks;
end;

procedure TSetupWizard.StartWork;
begin
  TakeChoices;
  WorkBar.Position := 0;
  FThread := TWorkThread.Create(True);
  FThread.Installer := FInstaller;
  FThread.Start;
  FTimer.Enabled := True;
end;

procedure TSetupWizard.TimerTick(ASender: TObject);
begin
  if not Assigned(FThread) then
    Exit;
  if FThread.Total > 0 then
    WorkBar.Position := Integer(FThread.Done * 100 div FThread.Total);
  if FThread.Ended then
    WorkEnded;
end;

procedure TSetupWizard.WorkEnded;
begin
  FTimer.Enabled := False;
  FThread.WaitFor;
  var Code := FThread.Answer;
  var Problem := FThread.Problem;
  FreeAndNil(FThread);
  FAnswer := Code;
  if Code = ExitDone then
  begin
    FEnded := True;
    Steps.GoNext;
    Exit;
  end;
  { the programs it closed come back; its user may change something and try again }
  FInstaller.Finish(False);
  if Code = ExitCancelled then
  begin
    FEnded := True;
    Close;
    Exit;
  end;
  ShowText(Caption, Problem, diError);
  Steps.GoBack;
end;

procedure TSetupWizard.StepsFinish(ASender: TObject);
begin
  FFinished := True;
  FInstaller.Finish(StartBox.Checked);
  Close;
end;

procedure TSetupWizard.StepsCancel(ASender: TObject);
begin
  Close;
end;

procedure TSetupWizard.FormCloseQuery(ASender: TObject; var ACanClose: Boolean);
begin
  if FEnded then
  begin
    { closed on the last page by its cross: the programs Setup closed come back, this one does not start }
    if (Steps.ActivePage = DonePage) and not FFinished then
      FInstaller.Finish(False);
    Exit;
  end;
  if not AskYesNo(Caption, InLanguage('설치를 그만둘까요?', 'Stop the installation?'), True) then
  begin
    ACanClose := False;
    Exit;
  end;
  if FEnded then
    { it was done before the answer }
    ACanClose := False
  else if Assigned(FThread) then
  begin
    { what it did is taken back first: WorkEnded closes }
    FThread.Cancelled := True;
    ACanClose := False;
    WorkLabel.Caption := InLanguage('설치 전 상태로 되돌리고 있습니다.', 'Taking it back.');
  end;
end;

{$IFDEF LUMI_SETUP_TEST}
type
  { LUMI_SETUP_SHOTS=folder: goes through its pages by itself and saves a picture of each }
  TWalker = class(TComponent)
  public
    Wizard: TSetupWizard;
    Folder: string;
    Page: Integer;
    procedure Tick(ASender: TObject);
  end;

procedure TWalker.Tick(ASender: TObject);
begin
  if Wizard.Steps.ActiveIndex = Page then
    Exit;
  Page := Wizard.Steps.ActiveIndex;
  var Image := Wizard.GetFormImage;
  Image.SaveToFile(Format('%s\%d.bmp', [Folder, Page]));
  Image.Free;
  if Wizard.Steps.ActivePage = Wizard.WorkPage then
    Exit;
  if Wizard.Steps.ActivePage = Wizard.LicensePage then
  begin
    Wizard.AcceptBox.Checked := True;
    Wizard.AcceptClick(nil);
  end;
  if Wizard.Steps.ActivePage = Wizard.DonePage then
  begin
    Wizard.StartBox.Checked := False;
    Wizard.Steps.BtnFinish.Click;
  end
  else
    Wizard.Steps.BtnNext.Click;
end;

procedure Walk(AWizard: TSetupWizard);
begin
  if GetEnvironmentVariable('LUMI_SETUP_SHOTS') = '' then
    Exit;
  var Walker := TWalker.Create(AWizard);
  Walker.Wizard := AWizard;
  Walker.Folder := GetEnvironmentVariable('LUMI_SETUP_SHOTS');
  Walker.Page := -1;
  var Timer := TTimer.Create(Walker);
  Timer.Interval := 700;
  Timer.OnTimer := Walker.Tick;
  Timer.Enabled := True;
end;
{$ENDIF}

function RunWizardProgram: Integer;
begin
  var CommandLine := ReadCommandLine;
  if CommandLine.Setup.Language <> '' then
    SetLanguage(CommandLine.Setup.Language);
  try
    StartLog(CommandLine);
    var Payload := autofree TPayload.Create(CommandLine.SetupFile);
    if not HoldProgram(Payload.Manifest.S['appId']) then
      raise ESetupError.CreateFmt(SetupText(txCannotHold), [Payload.Manifest.S['appName']]);
    Application.Initialize;
    var Wizard: TSetupWizard;
    Application.CreateForm(TSetupWizard, Wizard);
    Wizard.Prepare(CommandLine, Payload);
    Application.Title := Wizard.Caption;
    {$IFDEF LUMI_SETUP_TEST}
    Walk(Wizard);
    {$ENDIF}
    Application.Run;
    Result := Wizard.Answer;
    { it uses the payload }
    Wizard.Free;
  except
    on E: Exception do
    begin
      Log(E.Message);
      ShowText('Setup', E.Message, diError);
      Result := ExitNotStarted;
    end;
  end;
end;

end.
