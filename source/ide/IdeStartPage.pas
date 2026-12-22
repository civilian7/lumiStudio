unit IdeStartPage;

{ the welcome page: its tab shown, its items filled from the specification and the user's own file, customized - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms, Vcl.PageControl, Vcl.TextEditor.CodeEditor,
  Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, LumiPe,
  IdeWelcomePage;
{$ENDREGION}

type
  TIdeStartPage = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    Welcome: TIdeWelcomePage;
    WelcomeTab: TPageTabSheet;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { Delphi's Welcome Page: a tab of links - new, open, the recent projects }
    procedure ShowWelcome;
    { the Welcome Page's tab closed, when it is open (Delphi's Close Welcome screen when opening a new project) }
    procedure CloseWelcome;
    procedure FillWelcome;
    procedure WelcomeItem(ASender: TObject; const AItem: TIdeWelcomeItem);
    { the welcome page is a file the user changes (not closed like Delphi's): welcome.json }
    function WelcomeUserFile: string;
    function WelcomeSpecFile: string;
    procedure CustomizeWelcome;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Math, Win32.UI.Shell, Win32.UI.WindowsAndMessaging, Vcl.Commands, System.Lang, System.Json,
  IdeShell, IdeStrings, IdeMenus;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeStartPageShell = class helper for TIdeStartPage
    function Shell: TIdeShell; inline;
  end;

function TIdeStartPageShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeStartPage.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

{ the welcome page's file: the user's (%LOCALAPPDATA%\Lumi\lumiStudio\welcome.json) when there is one,
  else the one beside the IDE (data\welcome.json) }
function TIdeStartPage.WelcomeUserFile: string;
begin
  Result := ExtractFilePath(Shell.RecentFile) + 'welcome.json';
end;

function TIdeStartPage.WelcomeSpecFile: string;
begin
  Result := WelcomeUserFile;
  if not FileExists(Result) then
    Result := ExtractFilePath(ParamStr(0)) + 'data\welcome.json';
end;

procedure TIdeStartPage.FillWelcome;

  { "@SName": the IDE's screen text of that name, in its language; anything else: as written }
  function Text(const AValue: string): string;
  begin
    Result := AValue;
    if AValue.StartsWith('@') and (IdeText(Copy(AValue, 2, MaxInt)) <> '') then
      Result := IdeText(Copy(AValue, 2, MaxInt));
  end;

  function Heading(const ACaption: string): TIdeWelcomeItem;
  begin
    Result := Default(TIdeWelcomeItem);
    Result.IsHeading := True;
    Result.Caption := Text(ACaption);
  end;

begin
  if Welcome = nil then
    Exit;
  Welcome.Title := ProductName;
  var Items: TArray<TIdeWelcomeItem> := nil;
  var SpecText := '';
  if FileExists(WelcomeSpecFile) then
    SpecText := TFile.ReadAllText(WelcomeSpecFile, TEncoding.UTF8);
  var Root := ParseJsonObject(SpecText);
  if Root = nil then
    Root := TJsonObject.Create;
  try
  if Root.Contains('title') then
    Welcome.Title := Text(Root.S['title']);
  if Root.Contains('sections') and (Root.Types['sections'] = jdtArray) then
    for var SectionIndex := 0 to Root.A['sections'].Count - 1 do
    begin
      if Root.A['sections'].Types[SectionIndex] <> jdtObject then
        Continue;
      var Section := Root.A['sections'].O[SectionIndex];
      var Caption := Section.S['heading'];
      { the recent projects, as many as asked for (a heading only when there are some) }
      if Section.Contains('recent') then
      begin
        var Recent := Shell.ProjectArea.RecentProjects;
        var Limit := Section.I['recent'];
        if Length(Recent) = 0 then
          Continue;
        if Caption <> '' then
          Items := Items + [Heading(Caption)];
        for var Index := 0 to Min(High(Recent), Limit - 1) do
        begin
          var Item := Default(TIdeWelcomeItem);
          Item.Caption := ExtractFileName(ExcludeTrailingPathDelimiter(Recent[Index]));
          Item.Path := Recent[Index];
          Items := Items + [Item];
        end;
        Continue;
      end;
      if Caption <> '' then
        Items := Items + [Heading(Caption)];
      if Section.Contains('items') and (Section.Types['items'] = jdtArray) then
        for var LinkIndex := 0 to Section.A['items'].Count - 1 do
        begin
          if Section.A['items'].Types[LinkIndex] <> jdtObject then
            Continue;
          var Link := Section.A['items'].O[LinkIndex];
          var Item := Default(TIdeWelcomeItem);
          Item.CommandId := Link.S['command'];
          Item.Path := Link.S['folder'];
          Item.FileName := Link.S['file'];
          Item.Url := Link.S['url'];
          Item.Caption := Text(Link.S['caption']);
          { a command's own title when none is given }
          if (Item.Caption = '') and (Item.CommandId <> '') then
          begin
            var Command := FindCommand(Item.CommandId);
            Item.Caption := if Assigned(Command) then PlainCaption(Command.Caption) else Item.CommandId;
          end;
          if Item.Caption = '' then
            Item.Caption := ExtractFileName(ExcludeTrailingPathDelimiter(Item.Path + Item.FileName + Item.Url));
          Items := Items + [Item];
        end;
    end;
  finally
    Root.Free;
  end;
  Welcome.SetItems(Items);
end;

{ the welcome page's file in the editor: the user's copy (made from the IDE's on first use); saved,
  the page shows it }
procedure TIdeStartPage.CustomizeWelcome;
begin
  if not FileExists(WelcomeUserFile) then
  begin
    ForceDirectories(ExtractFilePath(WelcomeUserFile));
    var Default := ExtractFilePath(ParamStr(0)) + 'data\welcome.json';
    if FileExists(Default) then
      TFile.Copy(Default, WelcomeUserFile)
    else
      TFile.WriteAllText(WelcomeUserFile, '{ "sections": [] }', TEncoding.UTF8);
  end;
  Shell.OpenFile(WelcomeUserFile);
end;

procedure TIdeStartPage.ShowWelcome;
begin
  if Assigned(WelcomeTab) then
  begin
    Shell.Tabs.ActivePage := WelcomeTab;
    FillWelcome;
    Shell.FormDesigner.PlaceDesigns;
    Shell.UpdateChrome;
    Exit;
  end;
  WelcomeTab := Shell.Tabs.AddTab(SRes(@SWelcomeTab));
  { the workspace's first tab, kept there (pinned: no other tab goes before it, no close button) }
  Shell.Tabs.PinTab(Shell.Tabs.IndexOfTab(WelcomeTab), True);
  Welcome := TIdeWelcomePage.Create(Shell);
  Welcome.Parent := WelcomeTab;
  Welcome.Align := alClient;
  Welcome.OnItem := WelcomeItem;
  FillWelcome;
  Shell.Tabs.ActivePage := WelcomeTab;
  Shell.FormDesigner.PlaceDesigns;
  Shell.UpdateChrome;
end;

procedure TIdeStartPage.CloseWelcome;
begin
  if not Assigned(WelcomeTab) then
    Exit;
  Shell.Tabs.ActivePage := WelcomeTab;
  Shell.CloseActive;
end;

procedure TIdeStartPage.WelcomeItem(ASender: TObject; const AItem: TIdeWelcomeItem);
begin
  if AItem.CommandId <> '' then
    ExecuteCommand(AItem.CommandId)
  else if AItem.Path <> '' then
    Shell.OpenProject(AItem.Path)
  else if AItem.FileName <> '' then
    Shell.OpenFile(AItem.FileName)
  else if AItem.Url <> '' then
    ShellExecuteW(Shell.Handle, 'open', PWideChar(UnicodeString(AItem.Url)), nil, nil, SW_SHOWNORMAL);
end;

end.
