unit IdeHelp;

{ help: the help panel (F1 on a word, the platform's documents), About, Create Bug Report - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Winapi.Windows, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms,
  Vcl.MarkdownViewer, Vcl.Panel,
  Vcl.TextEditor.CodeEditor, Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, LumiPe;
{$ENDREGION}

type
  { a package About lists: its file name, version and what it is (its version resource) }
  TLoadedPackage = record
    Name: string;
    Version: string;
    Description: string;
  end;

  TIdeHelp = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    { Help (F1): the name under the caret - its declaration and the comment over it; the viewer (a web view)
      made in its panel the first time it is needed }
    HelpHost: TPanel;
    HelpView: TMarkdownViewer;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { Help > Help (F1): the name under the caret in the help panel - its declaration, its comment, where it is;
      else the platform's help documents to choose from (help\*.md); False when there was nothing to show }
    function ShowHelp: Boolean;
    { the help documents (help\*.md) by their titles: the one chosen opens; False when none was }
    function ShowDocuments: Boolean;
    { Help > About (Delphi's): the program's icon with Acknowledgements and Version Info at the left; the name, version and
      build, the packages loaded, Windows' version and memory at the right }
    procedure AboutDialog;
    { About's Version Info: AboutText with Windows' lines, to read or copy }
    procedure VersionInfoDialog;
    { About's Acknowledgements: the work the IDE is built on (docs\acknowledgements.md, copied to data; the language's own first) }
    procedure AcknowledgementsDialog;
    { About's Open Source Licenses: what the IDE ships and under which license - licenses\open-source-licenses.md
      beside the IDE (.<language>.md for another language; tools\licenses\gen_licenses.py, with the texts) }
    procedure LicensesDialog;
    { a document of data\ in the IDE's language (data\lang\<code>\<name>), else the Korean one, in a dialog }
    procedure DocumentDialog(const ACaption, AFileName: string);
    { a Markdown file in a dialog }
    procedure MarkdownDialog(const ACaption, AFileName: string);
    { the packages About lists: the design-time packages and the IDE's own loaded from beside the IDE or the PATH, the
      installed ones, the plugins }
    function LoadedPackages: TArray<TLoadedPackage>;
    { 'Windows 11 (Version 26H2, OS Build 26300.10075, 64-bit Edition)' and the memory Windows has, as About shows }
    function WindowsLines: TArray<string>;
    { Help > Create Bug Report: the About text, Windows' version and the newest of the error windows' log
      (%LOCALAPPDATA%\Lumi\lumiStudio\errors.log, Vcl.Base.Forms) as bugreport.txt beside it, opened in the editor;
      the file's name }
    function CreateBugReport: string;
    function BugReportText: string;
    function AboutText: string;
    { F1 on a word a plugin gave a topic for (help.addTopic): its text in the help panel, or its address opened;
      False when there is none }
    function ShowTopic(const AWord: string): Boolean;
  end;

  { a plugin's help (help.addTopic): a keyword, its text (Markdown) or an address }
  THelpTopic = record
    Keyword, Text, Url: string;
  end;

var
  HelpTopics: TArray<THelpTopic>;
  { the address F1 last opened for a Windows API name (a test run opens none) }
  LastWin32Help: string;
  { lines the plugins add to Help > About (help.addAboutLine) }
  AboutLines: TArray<string>;

{ the topic for a word ('' Keyword: none) }
function HelpTopicFor(const AWord: string): THelpTopic;

{ the Microsoft documentation page of a Windows API name (data\win32-docs.txt, from win32gen: the metadata's
  DocumentationAttribute); none in the table: a search for it on Microsoft Learn }
function Win32HelpUrl(const AName: string): string;

{ a package's file name, its version and what it is, from its version resource (tools\pkginfo\gen_pkginfo.py) in
  the IDE's language (else the first it has); empty when it has none }
function PackageInfo(const AFileName: string): TLoadedPackage;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.UITypes, System.Math, System.StrUtils, Win32.UI.Shell, Vcl.Clipbrd, Vcl.IdeServices, Vcl.Memo, Vcl.Buttons, System.Lang, IdeShell,
  System.Win.Registry, Vcl.Bevel, Vcl.Labels, Vcl.ListBox, System.Json, IdeSplash, IdeStrings, IdeMenus;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeHelpShell = class helper for TIdeHelp
    function Shell: TIdeShell; inline;
  end;

function TIdeHelpShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeHelp.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

function PackageInfo(const AFileName: string): TLoadedPackage;
begin
  Result.Name := ExtractFileName(AFileName);
  Result.Version := '';
  Result.Description := '';
  var Size := GetFileVersionInfoSizeW(PChar(AFileName), nil);
  if Size = 0 then
    Exit;
  var Buffer: TBytes;
  SetLength(Buffer, Size);
  if not GetFileVersionInfoW(PChar(AFileName), 0, Size, @Buffer[0]) then
    Exit;

  { the languages it has: (language, code page) pairs }
  var Translations: PWord;
  var Length_: Cardinal;
  if not VerQueryValueW(@Buffer[0], PChar('\VarFileInfo\Translation'), Translations, Length_) or (Length_ < 4) then
    Exit;
  var Wanted: Word := if CurrentLangCode = 'ko' then $0412 else $0409;
  var Language := Translations^;
  var CodePage := PWord(PByte(Translations) + 2)^;
  for var Index := 0 to Integer(Length_ div 4) - 1 do
    if PWord(PByte(Translations) + Index * 4)^ = Wanted then
    begin
      Language := Wanted;
      CodePage := PWord(PByte(Translations) + Index * 4 + 2)^;
    end;

  var Block := Format('\StringFileInfo\%.4x%.4x\', [Language, CodePage]);
  var Value: PChar;
  var ValueLength: Cardinal;
  if VerQueryValueW(@Buffer[0], PChar(Block + 'FileVersion'), Value, ValueLength) and (ValueLength > 0) then
    Result.Version := Value;
  if VerQueryValueW(@Buffer[0], PChar(Block + 'FileDescription'), Value, ValueLength) and (ValueLength > 0) then
    Result.Description := Value;
end;

function TIdeHelp.LoadedPackages: TArray<TLoadedPackage>;
const
  { the packages of the IDE's own (not a component's design-time package) }
  IdePackages: array[0..1] of string = ('designide.fpl', 'idectrls.fpl');
begin
  Result := nil;
  { the design-time packages beside the IDE that it has loaded (each with its run-time package: not listed) and the
    IDE's own, then the installed ones and the plugins }
  var Loaded := TStringList.Create;
  try
    Loaded.Sorted := True;
    { the packages are beside the IDE or on the PATH (a test run's IDE uses bin's): each name loaded, once }
    Loaded.Duplicates := dupIgnore;
    var Folders: TArray<string> := [ExtractFilePath(ParamStr(0))];
    for var Folder in GetEnvironmentVariable('PATH').Split([';']) do
      if (Trim(Folder) <> '') and DirectoryExists(Trim(Folder)) then
        Folders := Folders + [Trim(Folder)];
    for var Folder in Folders do
      for var FileName in TDirectory.GetFiles(Folder, '*.fpl') do
      begin
        var Name := ExtractFileName(FileName);
        var Listed := Name.StartsWith('dcl', True) or MatchText(Name, IdePackages);
        if Listed and (GetModuleHandle(PChar(Name)) <> 0) and (Loaded.IndexOfName(Name) < 0) then
          Loaded.Add(Name + '=' + FileName);
      end;
    for var Index := 0 to Loaded.Count - 1 do
      Result := Result + [PackageInfo(Loaded.ValueFromIndex[Index])];
  finally
    Loaded.Free;
  end;
  for var Installed in Shell.InstalledPackages do
    if Installed.Handle <> 0 then
      Result := Result + [PackageInfo(Installed.FileName)];
  for var Plugin in LoadedIdePlugins do
    Result := Result + [PackageInfo(Plugin.FileName)];
end;

function TIdeHelp.AboutText: string;
begin
  var Built := FormatDateTime('yyyy-mm-dd hh:nn', TFile.GetLastWriteTime(ParamStr(0)));
  var Lines: TArray<string> := [ProductName + ' ' + IdeVersion + ' (' + ProductCodename + ')', Format(SRes(@SSplashBuild), [Built]),
    ParamStr(0), '', SRes(@SAboutLoadedPackages)];
  for var Package in LoadedPackages do
    Lines := Lines + [('  ' + Package.Name + ' ' + Package.Version).TrimRight +
      (if Package.Description <> '' then ' - ' + Package.Description else '')];
  if Length(AboutLines) > 0 then
    Lines := Lines + [''] + AboutLines;
  Result := string.Join(sLineBreak, Lines);
end;

function TIdeHelp.WindowsLines: TArray<string>;
type
  TVersionInfo = record
    Size, Major, Minor, Build, Platform_: Cardinal;
    ServicePack: array[0..127] of WideChar;
    Rest: array[0..7] of Byte;
  end;
  TRtlGetVersion = function(var AInfo: TVersionInfo): Integer; stdcall;
begin
  Result := nil;
  { the build from RtlGetVersion (GetVersionEx answers what the manifest claims), its name (26H2) and update number
    from the registry, as winver shows them }
  var Info := Default(TVersionInfo);
  Info.Size := SizeOf(Info);
  var GetVersion := TRtlGetVersion(GetProcAddress(GetModuleHandle('ntdll.dll'), 'RtlGetVersion'));
  if Assigned(GetVersion) and (GetVersion(Info) = 0) then
  begin
    var Named := '';
    var Update := 0;
    var Registry := TRegistry.Create(KEY_READ);
    try
      Registry.RootKey := HKEY_LOCAL_MACHINE;
      if Registry.OpenKeyReadOnly('SOFTWARE\Microsoft\Windows NT\CurrentVersion') then
      begin
        if Registry.ValueExists('DisplayVersion') then
          Named := Registry.ReadString('DisplayVersion');
        if Registry.ValueExists('UBR') then
          Update := Registry.ReadInteger('UBR');
      end;
    finally
      Registry.Free;
    end;
    { Windows 11 keeps 10.0 and is told by its build }
    var Edition := if (Info.Major = 10) and (Info.Build >= 22000) then '11' else IntToStr(Info.Major);
    Result := Result + [Format(SRes(@SAboutWindows), [Edition, Named, Info.Build, Update])];
  end;

  var Memory := Default(MEMORYSTATUSEX);
  Memory.dwLength := SizeOf(Memory);
  if GlobalMemoryStatusEx(Memory) then
    Result := Result + [Format(SRes(@SAboutMemory), [FormatFloat('#,##0', Memory.ullTotalPhys div 1024)])];
end;

function TIdeHelp.BugReportText: string;
type
  TVersionInfo = record
    Size, Major, Minor, Build, Platform_: Cardinal;
    ServicePack: array[0..127] of WideChar;
    Rest: array[0..7] of Byte;
  end;
  TRtlGetVersion = function(var AInfo: TVersionInfo): Integer; stdcall;
begin
  { Windows' own version (RtlGetVersion: GetVersionEx answers what the manifest claims) }
  var Windows_ := '';
  var GetVersion := TRtlGetVersion(GetProcAddress(GetModuleHandle('ntdll.dll'), 'RtlGetVersion'));
  if Assigned(GetVersion) then
  begin
    var Info := Default(TVersionInfo);
    Info.Size := SizeOf(Info);
    if GetVersion(Info) = 0 then
      Windows_ := Format('Windows %d.%d.%d', [Info.Major, Info.Minor, Info.Build]);
  end;
  Result := AboutText + sLineBreak + sLineBreak + Windows_ + sLineBreak;
  { the error log's newest part: it keeps the last 200 KB, a report the last 20 }
  var ErrorLog := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'Lumi\lumiStudio\errors.log';
  if FileExists(ErrorLog) then
  begin
    var Logged := TFile.ReadAllText(ErrorLog, TEncoding.UTF8);
    if Length(Logged) > 20000 then
    begin
      Logged := Copy(Logged, Length(Logged) - 20000 + 1, MaxInt);
      var Entry := Pos('---- ', Logged);
      if Entry > 0 then
        Logged := Copy(Logged, Entry, MaxInt);
    end;
    Result := Result + sLineBreak + '---- errors.log' + sLineBreak + Logged;
  end;
end;

function TIdeHelp.CreateBugReport: string;
begin
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'Lumi\lumiStudio\bugreport.txt';
  ForceDirectories(ExtractFilePath(Result));
  TFile.WriteAllText(Result, BugReportText, TEncoding.UTF8);
  { a tab that shows it already: read again }
  var Editor := Shell.OpenFile(Result);
  if Assigned(Editor) then
    Editor.LoadFromFile(Result);
end;

procedure TIdeHelp.AboutDialog;
const
  SideWidth = 200;
  Badge = 168;
begin
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdHelpAbout)), dsLarge);
  try
    { OK at the bottom right, under a line; the badge's column at the left, a line, the information }
    var Bar := Shell.DialogBar(Dialog);
    var Ok := TButton.Create(Dialog);
    Ok.Parent := Bar;
    Ok.Caption := SRes(@SDialogOk);
    Ok.ModalResult := mrOk;
    Ok.Default := True;
    Ok.Cancel := True;
    Ok.SetBounds(Dialog.ClientWidth - 96, 8, 84, 28);
    { the project's home at the bar's left }
    var Home := TLinkLabel.Create(Dialog);
    Home.Parent := Bar;
    Home.Caption := IdeHomeUrl;
    Home.URL := IdeHomeUrl;
    Home.SetBounds(16, 14, 360, 20);
    var Side := TPanel.Create(Dialog);
    Side.Parent := Dialog;
    Side.Align := alLeft;
    Side.Width := SideWidth;
    var Line := TBevel.Create(Dialog);
    Line.Parent := Dialog;
    Line.Shape := bkRightLine;
    Line.Align := alLeft;
    Line.Width := 2;
    Line.Left := SideWidth;
    var Work := TPanel.Create(Dialog);
    Work.Parent := Dialog;
    Work.Align := alClient;
    { Namsan and its tower, faint behind the information (made first: drawn under it) }
    var Backdrop := TIdeSeoulBackdrop.Create(Dialog);
    Backdrop.Parent := Work;
    Backdrop.Align := alClient;
    var BodyHeight := Dialog.ClientHeight - Bar.Height;
    var Wide := Dialog.ClientWidth - SideWidth - 2 - 48;

    { the program's icon (Blaise Pascal); Acknowledgements and Version Info at the column's foot }
    var Emblem := TIdeEmblem.Create(Dialog);
    Emblem.Parent := Side;
    Emblem.SetBounds((SideWidth - Badge) div 2, 16, Badge, Badge);

    { the project's owner, then its sponsors and contributors (data\contributors.json: "owner" and "contributors", each
      person "name" and "email"), a list that scrolls: the name, the e-mail under it }
    var Contributors := TListBox.Create(Dialog);
    Contributors.Parent := Side;
    Contributors.StyleClass := 'about-packages';
    Contributors.Border.Visible := False;
    var ListTop := 16 + Badge + 12;
    Contributors.SetBounds(8, ListTop, SideWidth - 16, BodyHeight - 16 - 3 * 28 - 2 * 8 - 12 - ListTop);
    var ContributorsFile := ExtractFilePath(ParamStr(0)) + 'data\contributors.json';
    if FileExists(ContributorsFile) then
    try
      var People := TJsonObject.Parse(TFile.ReadAllText(ContributorsFile, TEncoding.UTF8)) as TJsonObject;
      try
        if People.Contains('owner') then
        begin
          Contributors.AddGroupHeader(SRes(@SAboutOwner));
          Contributors.Add(People.O['owner'].S['name']).Description := People.O['owner'].S['email'];
        end;
        var Others := People.A['contributors'];
        if Others.Count > 0 then
          Contributors.AddGroupHeader(SRes(@SAboutContributors));
        for var Index := 0 to Others.Count - 1 do
          Contributors.Add(Others.O[Index].S['name']).Description := Others.O[Index].S['email'];
      finally
        People.Free;
      end;
    except
      on Error: Exception do
        Contributors.Add(ContributorsFile + ': ' + Error.Message);
    end;

    var ThanksButton := TButton.Create(Dialog);
    ThanksButton.Parent := Side;
    ThanksButton.Caption := SRes(@SAboutAcknowledgements);
    ThanksButton.SetBounds(16, BodyHeight - 16 - 3 * 28 - 2 * 8, SideWidth - 32, 28);
    ThanksButton.OnClick := ToolButtonHandler(procedure begin AcknowledgementsDialog; end);
    var LicensesButton := TButton.Create(Dialog);
    LicensesButton.Parent := Side;
    LicensesButton.Caption := SRes(@SAboutLicenses);
    LicensesButton.SetBounds(16, BodyHeight - 16 - 2 * 28 - 8, SideWidth - 32, 28);
    LicensesButton.OnClick := ToolButtonHandler(procedure begin LicensesDialog; end);
    var VersionButton := TButton.Create(Dialog);
    VersionButton.Parent := Side;
    VersionButton.Caption := SRes(@SAboutVersionInfo);
    VersionButton.SetBounds(16, BodyHeight - 16 - 28, SideWidth - 32, 28);
    VersionButton.OnClick := ToolButtonHandler(procedure begin VersionInfoDialog; end);

    { the name and version, the build under it }
    var Title := TLabel.Create(Dialog);
    Title.Parent := Work;
    Title.Font.Size := 13;
    Title.Caption := ProductName + ' ' + IdeVersion + ' (' + ProductCodename + ')';
    Title.SetBounds(24, 24, Wide, 28);
    var Built := TLabel.Create(Dialog);
    Built.Parent := Work;
    Built.Caption := Format(SRes(@SSplashBuild), [FormatDateTime('yyyy-mm-dd hh:nn', TFile.GetLastWriteTime(ParamStr(0)))]);
    Built.SetBounds(24, 56, Wide, 20);

    { the packages loaded, under their heading and a line beside it }
    var Heading := TLabel.Create(Dialog);
    Heading.Parent := Work;
    Heading.Font.Size := 11;
    Heading.Caption := SRes(@SAboutLoadedPackages);
    Heading.SetBounds(24, 104, 140, 24);
    var HeadingLine := TBevel.Create(Dialog);
    HeadingLine.Parent := Work;
    HeadingLine.Shape := bkTopLine;
    HeadingLine.SetBounds(24 + 148, 116, Wide - 148, 2);
    var WindowsTop := BodyHeight - 24 - 2 * 20;
    { a list that scrolls (more packages to come), over the picture: no background of its own }
    var Packages := TListBox.Create(Dialog);
    Packages.Parent := Work;
    Packages.StyleClass := 'about-packages';
    Packages.Border.Visible := False;
    Packages.SetBounds(32, 132, Wide - 8, WindowsTop - 16 - 132);
    for var Package in LoadedPackages do
    begin
      var Item := Packages.Add((Package.Name + '  ' + Package.Version).TrimRight);
      Item.Description := Package.Description;
    end;

    { Windows' version and its memory at the foot }
    var Lines := WindowsLines;
    for var Index := 0 to High(Lines) do
    begin
      var WindowsLine := TLabel.Create(Dialog);
      WindowsLine.Parent := Work;
      WindowsLine.Caption := Lines[Index];
      WindowsLine.SetBounds(24, WindowsTop + Index * 20, Wide, 20);
    end;
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

procedure TIdeHelp.VersionInfoDialog;
begin
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SAboutVersionInfo)).Replace('...', ''), dsMedium);
  try
    var Text := AboutText + sLineBreak + sLineBreak + string.Join(sLineBreak, WindowsLines);
    var Bar := Shell.DialogBar(Dialog);
    var Info := TMemo.Create(Dialog);
    Info.Parent := Dialog;
    Info.ReadOnly := True;
    Info.Text := Text;
    Info.SetBounds(16, 16, Dialog.ClientWidth - 32, Dialog.ClientHeight - Bar.Height - 32);
    { Copy at the left (the text for a report), OK at the right }
    var CopyButton := TButton.Create(Dialog);
    CopyButton.Parent := Bar;
    CopyButton.Caption := SRes(@SAboutCopy);
    CopyButton.SetBounds(16, 8, 96, 28);
    CopyButton.OnClick := ToolButtonHandler(procedure
      begin
        Vcl.Clipbrd.Clipboard.AsText := Text;
      end);
    var Ok := TButton.Create(Dialog);
    Ok.Parent := Bar;
    Ok.Caption := SRes(@SDialogOk);
    Ok.ModalResult := mrOk;
    Ok.Default := True;
    Ok.Cancel := True;
    Ok.SetBounds(Dialog.ClientWidth - 96, 8, 84, 28);
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

procedure TIdeHelp.AcknowledgementsDialog;
begin
  DocumentDialog(SRes(@SAboutAcknowledgements), 'acknowledgements.md');
end;

procedure TIdeHelp.LicensesDialog;
begin
  var Folder := ExtractFilePath(ParamStr(0)) + 'licenses\';
  var TextFile := Folder + 'open-source-licenses.' + CurrentLangCode + '.md';
  if not FileExists(TextFile) and (CurrentLangCode <> 'ko') then
    TextFile := Folder + 'open-source-licenses.en.md';
  if not FileExists(TextFile) then
    TextFile := Folder + 'open-source-licenses.md';
  MarkdownDialog(SRes(@SAboutLicenses), TextFile);
end;

procedure TIdeHelp.DocumentDialog(const ACaption, AFileName: string);
begin
  { the language's own text (data\lang\<code>\), else the Korean original (data\) }
  var Data := ExtractFilePath(ParamStr(0)) + 'data\';
  var TextFile := Data + 'lang\' + CurrentLangCode + '\' + AFileName;
  { a language without its own: the English }
  if not FileExists(TextFile) and (CurrentLangCode <> 'ko') then
    TextFile := Data + 'lang\en\' + AFileName;
  if not FileExists(TextFile) then
    TextFile := Data + AFileName;
  MarkdownDialog(ACaption, TextFile);
end;

procedure TIdeHelp.MarkdownDialog(const ACaption, AFileName: string);
begin
  var Dialog := Shell.ModalDialog(PlainCaption(ACaption).Replace('...', ''), dsLarge);
  try
    var Bar := Shell.DialogBar(Dialog);
    var Ok := TButton.Create(Dialog);
    Ok.Parent := Bar;
    Ok.Caption := SRes(@SDialogOk);
    Ok.ModalResult := mrOk;
    Ok.Default := True;
    Ok.Cancel := True;
    Ok.SetBounds(Dialog.ClientWidth - 96, 8, 84, 28);
    var Viewer := TMarkdownViewer.Create(Dialog);
    Viewer.Parent := Dialog;
    Viewer.SetBounds(16, 16, Dialog.ClientWidth - 32, Dialog.ClientHeight - Bar.Height - 32);
    if FileExists(AFileName) then
      Viewer.Markdown := TFile.ReadAllText(AFileName, TEncoding.UTF8);
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

function HelpTopicFor(const AWord: string): THelpTopic;
begin
  Result := Default(THelpTopic);
  for var Topic in HelpTopics do
    if (AWord <> '') and SameText(Topic.Keyword, AWord) then
      Result := Topic;
end;

var
  { data\win32-docs.txt: name=page, sorted (read at the first F1 on such a name) }
  Win32Docs: TStringList;

function Win32HelpUrl(const AName: string): string;
begin
  if Win32Docs = nil then
  begin
    Win32Docs := TStringList.Create;
    Win32Docs.CaseSensitive := False;
    var TableFile := ExtractFilePath(ParamStr(0)) + 'data\win32-docs.txt';
    if FileExists(TableFile) then
      for var Line in TFile.ReadAllLines(TableFile, TEncoding.UTF8) do
      begin
        var Tab := Pos(#9, Line);
        if Tab > 1 then
          Win32Docs.Add(Copy(Line, 1, Tab - 1) + '=' + Copy(Line, Tab + 1, MaxInt));
      end;
    Win32Docs.Sorted := True;
  end;
  var Page := Win32Docs.Values[AName];
  if Page = '' then
    Result := 'https://learn.microsoft.com/search/?terms=' + AName + '&category=Documentation'
  else if Page.StartsWith('https://') then
    Result := Page
  else
    Result := 'https://learn.microsoft.com/windows/win32/' + Page;
end;

function TIdeHelp.ShowTopic(const AWord: string): Boolean;
begin
  var Topic := HelpTopicFor(AWord);
  if Topic.Keyword = '' then
    Exit(False);
  if Topic.Text <> '' then
  begin
    Shell.ShowBottomPanel('help');
    if HelpView = nil then
    begin
      HelpView := TMarkdownViewer.Create(HelpHost);
      HelpView.Parent := HelpHost;
      HelpView.Align := alClient;
    end;
    HelpView.Markdown := Topic.Text;
  end
  else
    ShellExecuteW(0, 'open', PWideChar(UnicodeString(Topic.Url)), nil, nil, SW_SHOWNORMAL);
  Result := True;
end;

function TIdeHelp.ShowHelp: Boolean;
begin
  Result := False;
  var Editor := Shell.ActiveEditor;
  { a plugin's topic for the word first (Delphi's help keywords) }
  if Assigned(Editor) and ShowTopic(Editor.WordAtCursor) then
    Exit(True);
  if Assigned(Editor) then
  begin
    var Tip := Shell.CodeInsight.DeclarationTip(Editor, Editor.TextPosition);
    if Tip <> '' then
    begin
      { the tip's first line is the declaration, its last where it is; the comment between }
      var Parts := Tip.Split([sLineBreak]);
      { a Windows API name (declared in the Win32 or Winapi units): Microsoft's documentation of it }
      var Place := Parts[High(Parts)];
      if (Place.StartsWith('Win32.') or Place.StartsWith('Winapi.')) and IsValidIdent(Editor.WordAtCursor) then
      begin
        LastWin32Help := Win32HelpUrl(Editor.WordAtCursor);
        if not Vcl.Base.Forms.Application.Unattended then
          ShellExecuteW(0, 'open', PWideChar(UnicodeString(LastWin32Help)), nil, nil, SW_SHOWNORMAL);
        Exit(True);
      end;
      var Markdown := '```pascal' + sLineBreak + Parts[0] + sLineBreak + '```' + sLineBreak + sLineBreak;
      for var Index := 1 to High(Parts) - 1 do
        Markdown := Markdown + Parts[Index] + sLineBreak;
      Markdown := Markdown + sLineBreak + '*' + Parts[High(Parts)] + '*' + sLineBreak;
      Shell.ShowBottomPanel('help');
      if HelpView = nil then
      begin
        HelpView := TMarkdownViewer.Create(HelpHost);
        HelpView.Parent := HelpHost;
        HelpView.Align := alClient;
      end;
      HelpView.Markdown := Markdown;
      Exit(True);
    end;
  end;
  Result := ShowDocuments;
end;

{ a document's title: its first heading, else the file's name }
function DocumentTitle(const AFileName: string): string;
begin
  for var Line in TFile.ReadAllLines(AFileName, TEncoding.UTF8) do
    if Line.TrimLeft([#$FEFF]).StartsWith('# ') then
      Exit(Trim(Copy(Line.TrimLeft([#$FEFF]), 3, MaxInt)));
  Result := ChangeFileExt(ExtractFileName(AFileName), '');
end;

function TIdeHelp.ShowDocuments: Boolean;
begin
  Result := False;
  { from the IDE's folder up }
  var Root := ExtractFilePath(ParamStr(0));
  while (Length(Root) > 3) and not DirectoryExists(Root + 'help') do
    Root := ExtractFilePath(ExcludeTrailingPathDelimiter(Root));
  if not DirectoryExists(Root + 'help') then
    Exit;
  var Documents := TDirectory.GetFiles(Root + 'help', '*.md');
  { in the language of now (help\<code>\; a third language: the English), where there is one }
  if CurrentLangCode <> 'ko' then
    for var I := 0 to High(Documents) do
    begin
      var Name := ExtractFileName(Documents[I]);
      var Own := Root + 'help\' + CurrentLangCode + '\' + Name;
      var English := Root + 'help\en\' + Name;
      if FileExists(Own) then
        Documents[I] := Own
      else if FileExists(English) then
        Documents[I] := English;
    end;
  var Names: TArray<string> := nil;
  for var Document in Documents do
    Names := Names + [DocumentTitle(Document)];
  var Chosen := Shell.ChooseFrom(PlainCaption(SRes(@SCmdHelpDocuments)), Names);
  if (Chosen >= 0) and (Chosen <= High(Documents)) then
  begin
    Shell.OpenFile(Documents[Chosen]);
    Result := True;
  end;
end;

end.
