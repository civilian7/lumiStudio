program RibbonApp;

{ The ribbon without a person at it: what a narrow window does to the groups, the order they shrink in, keytips
  down to an item and to a dialog launcher, the minimized height, the quick access tool bar, and where a color
  comes from (theme token, the unit's own default for a dark theme, a value a theme sets, a theme file). One line per check,
  "ok" or "FAIL"; exit code 1 when one fails. }

{$APPTYPE GUI}

uses
  SysUtils, Classes, Types, UITypes, Winapi.Windows, Winapi.Messages, Vcl.Base.Forms, Vcl.Forms, Vcl.Controls, Vcl.Themes, Vcl.UIAProvider, Vcl.Ribbon, Vcl.Ribbon.Theme;

type
  TClicks = class
    LastItem: TRibbonItem;
    LastLauncher: TRibbonGroup;
    procedure ItemClick(ASender: TObject; AItem: TRibbonItem);
    procedure LauncherClick(ASender: TObject; AGroup: TRibbonGroup);
  end;

var
  Failed: Integer;
  Report: TStringList;

procedure TClicks.ItemClick(ASender: TObject; AItem: TRibbonItem);
begin
  LastItem := AItem;
end;

procedure TClicks.LauncherClick(ASender: TObject; AGroup: TRibbonGroup);
begin
  LastLauncher := AGroup;
end;

procedure Check(const AName: string; AOk: Boolean; const ADetail: string);
begin
  if AOk then
    Report.Add('ok ' + AName)
  else
  begin
    Report.Add('FAIL ' + AName + ': ' + ADetail);
    Inc(Failed);
  end;
end;

{ a group of one large button and three medium ones }
function AddGroup(ATab: TRibbonTab; const ACaption, AKeyTip: string): TRibbonGroup;
begin
  Result := ATab.Groups.Add(ACaption);
  Result.IconName := 'search';
  Result.Items.AddButton(ACaption + ' large', 'search', risLarge).KeyTip := AKeyTip;
  for var I := 1 to 3 do
    Result.Items.AddButton(ACaption + ' medium ' + IntToStr(I), 'search', risMedium);
end;

{ on screen = has a place; a collapsed group's items have none }
function Shown(AGroup: TRibbonGroup): Boolean;
begin
  Result := not AGroup.Items[0].Bounds.IsEmpty;
end;

function States(ATab: TRibbonTab): string;
begin
  Result := '';
  for var I := 0 to ATab.Groups.Count - 1 do
    Result := Result + (if Shown(ATab.Groups[I]) then IntToStr(Ord(ATab.Groups[I].Items[0].EffectiveSize)) else 'c');
end;

procedure DoubleClick(AForm: TForm; const APoint: TPoint);
begin
  var Place := MakeLParam(Round(APoint.X * AForm.Scale), Round(APoint.Y * AForm.Scale));
  SendMessage(AForm.Handle, WM_MOUSEMOVE, 0, Place);
  SendMessage(AForm.Handle, WM_LBUTTONDOWN, MK_LBUTTON, Place);
  SendMessage(AForm.Handle, WM_LBUTTONUP, 0, Place);
  SendMessage(AForm.Handle, WM_LBUTTONDBLCLK, MK_LBUTTON, Place);
  SendMessage(AForm.Handle, WM_LBUTTONUP, 0, Place);
  Application.ProcessMessages;
end;

procedure Lay(AForm: TForm; ARibbon: TRibbon; AWidth: Integer);
begin
  AForm.ClientWidth := AWidth;
  ARibbon.InvalidateLayout;
  ARibbon.Repaint;
  Application.ProcessMessages;
end;

{ the keytips' layer comes and goes once a frame is painted, and a window nobody sees (the display off, another desktop)
  is painted slowly }
procedure AwaitOverlays(AForm: TForm; ARibbon: TRibbon; ACount: Integer);
begin
  var GivesUp := GetTickCount64 + 3000;
  repeat
    Lay(AForm, ARibbon, 1200);
    if AForm.OverlayCount = ACount then
      Exit;
    Sleep(20);
  until GetTickCount64 > GivesUp;
end;

begin
  Report := TStringList.Create;
  var Clicks := TClicks.Create;
  try
    try
      Application.Initialize;
      Application.Unattended := True;
      SetTheme(ttLight);

      var Form := TForm.Create(nil);
      try
        Form.ClientWidth := 1200;
        Form.ClientHeight := 400;

        var Ribbon := TRibbon.Create(Form);
        Ribbon.Parent := Form;
        Ribbon.Align := alTop;
        Ribbon.OnItemClick := Clicks.ItemClick;
        Ribbon.OnGroupLauncherClick := Clicks.LauncherClick;

        var Home := Ribbon.Tabs.Add('Home');
        Home.KeyTip := 'H';
        var Other := Ribbon.Tabs.Add('Other');
        Other.KeyTip := 'N';
        AddGroup(Other, 'Z', 'Z');

        var First := AddGroup(Home, 'A', 'A');
        var Second := AddGroup(Home, 'B', 'B');
        var Third := AddGroup(Home, 'C', 'C');
        Second.ShowLauncher := True;
        Second.LauncherKeyTip := 'QB';

        Form.Show;
        Application.ProcessMessages;

        { 1. wide: every group whole, the large button large }
        Lay(Form, Ribbon, 1200);
        Check('wide: all groups whole', States(Home) = '000', States(Home));
        var FullHeight := Ribbon.Height;
        Check('height is what CalcHeight says', Ribbon.Height = Ribbon.CalcHeight,
          IntToStr(Ribbon.Height) + ' <> ' + IntToStr(Ribbon.CalcHeight));

        { 2. narrowing: the right group goes first and goes all the way before the next one changes }
        var Seen := TStringList.Create;
        try
          var Width := 1200;
          while Width >= 120 do
          begin
            Lay(Form, Ribbon, Width);
            if (Seen.Count = 0) or (Seen[Seen.Count - 1] <> States(Home)) then
              Seen.Add(States(Home));
            Dec(Width, 10);
          end;

          var Ordered := True;
          for var I := 0 to Seen.Count - 1 do
          begin
            var State := Seen[I];
            { a group may leave "whole" only when the one on its right is collapsed }
            if ((State[1] <> '0') and (State[2] <> 'c')) or ((State[2] <> '0') and (State[3] <> 'c')) then
              Ordered := False;
          end;
          Check('narrowing: right to left, one group at a time', Ordered, Seen.CommaText);
          Check('narrowing: a group shrinks before it collapses', Seen.IndexOf('001') >= 0, Seen.CommaText);
          Check('narrowing: ends with every group collapsed', Seen[Seen.Count - 1] = 'ccc', Seen.CommaText);
        finally
          Seen.Free;
        end;

        { 3. a larger ShrinkPriority shrinks first, wherever the group is }
        First.ShrinkPriority := 5;
        var Width := 1200;
        Lay(Form, Ribbon, Width);
        while (Width >= 120) and (States(Home) = '000') do
        begin
          Dec(Width, 10);
          Lay(Form, Ribbon, Width);
        end;
        Check('priority: the first group shrinks first', (States(Home)[1] <> '0') and (Copy(States(Home), 2, 2) = '00'),
          States(Home));
        First.ShrinkPriority := 0;
        Lay(Form, Ribbon, 1200);
        Check('priority 0: whole again', States(Home) = '000', States(Home));

        { 4. minimized: only the tabs }
        Ribbon.Minimized := True;
        Lay(Form, Ribbon, 1200);
        Check('minimized: lower', Ribbon.Height < FullHeight, IntToStr(Ribbon.Height) + ' / ' + IntToStr(FullHeight));
        Check('minimized: no group shown', not Shown(First), '');
        Ribbon.Minimized := False;
        Lay(Form, Ribbon, 1200);
        Check('expanded again: same height', Ribbon.Height = FullHeight, IntToStr(Ribbon.Height));

        { 5. hit test }
        var Place := Third.Items[0].Bounds;
        Check('ItemAt finds the item', Ribbon.ItemAt(Place.CenterPoint.X, Place.CenterPoint.Y) = Third.Items[0], '');
        Check('TabAt: nothing over the groups', Ribbon.TabAt(Place.CenterPoint.X, Place.CenterPoint.Y) = -1, '');

        { 6. keytips: tab, then item }
        Ribbon.ActiveTabIndex := 1;
        Lay(Form, Ribbon, 1200);
        Ribbon.BeginKeyTips;
        Check('keytips: begin', Ribbon.KeyTipStage <> ktsNone, '');
        Ribbon.ProcessKeyTip('H');
        Lay(Form, Ribbon, 1200);
        Check('keytips: H chooses the tab', Ribbon.ActiveTab = Home, IntToStr(Ribbon.ActiveTabIndex));
        Ribbon.ProcessKeyTip('C');
        Check('keytips: C runs the item', Clicks.LastItem = Third.Items[0], '');
        Check('keytips: over after an item', Ribbon.KeyTipStage = ktsNone, IntToStr(Ord(Ribbon.KeyTipStage)));

        { 7. keytips: two letters to a dialog launcher }
        Ribbon.BeginKeyTips;
        Ribbon.ProcessKeyTip('H');
        Lay(Form, Ribbon, 1200);
        Ribbon.ProcessKeyTip('Q');
        Check('keytips: one letter of two runs nothing', Clicks.LastLauncher = nil, '');
        Ribbon.ProcessKeyTip('B');
        Check('keytips: QB runs the launcher', Clicks.LastLauncher = Second, '');
        Ribbon.EndKeyTips;

        { 7a. a minimized ribbon has no room under its tabs: their keytips are on the form's overlay while they show }
        Ribbon.Minimized := True;
        Ribbon.BeginKeyTips;
        AwaitOverlays(Form, Ribbon, 1);
        Check('keytips: minimized, over the form', (Form.OverlayCount = 1) and
          (Form.OverlayItem(0).Height > Ribbon.Height), IntToStr(Form.OverlayCount));
        Ribbon.EndKeyTips;
        AwaitOverlays(Form, Ribbon, 0);
        Check('keytips: minimized, gone after', Form.OverlayCount = 0, IntToStr(Form.OverlayCount));
        Ribbon.Minimized := False;
        Lay(Form, Ribbon, 1200);

        { 7b. a double click on a tab, as the window gets it: minimizes, and opens again though the first press of
              the second one has already opened the ribbon for a moment }
        var Tab := Point(0, 0);
        for var Element in Ribbon.UIAElements do
        begin
          if Element.Name = 'Home' then
          begin
            Tab := Form.ScreenToClient(Element.Bounds.CenterPoint);
            Break;
          end;
        end;
        DoubleClick(Form, Tab);
        Check('double click on a tab: minimized', Ribbon.Minimized, '');
        DoubleClick(Form, Tab);
        Lay(Form, Ribbon, 1200);
        Check('double click on a tab: open again', not Ribbon.Minimized and (Ribbon.Align = alTop), '');
        Ribbon.Minimized := False;

        { 8. quick access }
        var Quick := Ribbon.AddToQuickAccess(First.Items[0]);
        Check('quick access: added', Assigned(Quick) and (Ribbon.FindInQuickAccess(First.Items[0]) = Quick), '');
        { takes the tool bar's own item, not the one it was copied from }
        Ribbon.RemoveFromQuickAccess(Quick);
        Check('quick access: removed', Ribbon.FindInQuickAccess(First.Items[0]) = nil, '');

        { 8a. what a screen reader is told: the File button, the collapse button and a group's dialog launcher
              are there and can be invoked }
        Ribbon.ShowApplicationButton := True;
        Ribbon.ApplicationCaption := 'File';
        Lay(Form, Ribbon, 1200);

        var FileId := -1;
        var LauncherId := -1;
        var RootButtons := 0;
        for var Element in Ribbon.UIAElements do
        begin
          if (Element.Role = urButton) and (Element.Level = 0) and (upInvoke in Element.Patterns) then
            Inc(RootButtons);
          if (Element.Role = urButton) and (Element.Level = 0) and (Element.Name = 'File') then
            FileId := Element.Id;
          if (Element.Role = urButton) and (Element.Level = 2) and (Element.Name = 'B') then
            LauncherId := Element.Id;
        end;
        Check('accessibility: the File button', FileId >= 0, '');
        Check('accessibility: the File and the collapse button', RootButtons = 2, IntToStr(RootButtons));
        Check('accessibility: the dialog launcher', LauncherId >= 0, '');

        { the shortcut and the description are told as help; a tooltip that only repeats the name is not }
        First.Items[0].ShortcutText := 'Ctrl+K';
        First.Items[0].Description := 'What it does';
        var Helped := '';
        var Repeated := '';
        for var Element in Ribbon.UIAElements do
        begin
          if (Element.Level = 2) and (Pos('Ctrl+K', Element.HelpText) > 0) and (Pos('What it does', Element.HelpText) > 0) then
            Helped := Helped + Element.Name + ';'
          else if Element.HelpText <> '' then
            Repeated := Repeated + Element.Name + ';';
        end;
        Check('accessibility: shortcut and description', Helped = First.Items[0].Caption + ';', Helped);
        Check('accessibility: no help that only repeats the name', Repeated = '', Repeated);
        First.Items[0].ShortcutText := '';
        First.Items[0].Description := '';

        Clicks.LastLauncher := nil;
        if LauncherId >= 0 then
          Ribbon.UIAElementInvoke(LauncherId);
        Check('accessibility: invoking the launcher', Clicks.LastLauncher = Second, '');

        { 9. colors }
        Check('colors: 26 tokens, all ribbon.*', (Length(RibbonColorKeys) = 26) and RibbonColorKey(rcCard).StartsWith('ribbon.'),
          IntToStr(Length(RibbonColorKeys)));
        Check('colors: light card is the shared bg', RibbonColor(rcCard) = Theme('bg'), '');
        SetTheme(ttDark);
        Check('colors: dark card is the unit''s own', RibbonColor(rcCard) = WebHexToTColor('#2B2B2B'),
          TColorToWebHex(RibbonColor(rcCard)));
        Check('colors: dark card is lighter than the row of tabs',
          (RibbonColor(rcCard) and $FF) > (RibbonColor(rcBackground) and $FF), '');
        Check('colors: no default of its own follows the shared token', RibbonColor(rcItemText) = Theme('text'), '');
        SetThemeColor('ribbon.card.bg', WebHexToTColor('#102030'));
        Check('colors: a theme''s value wins', RibbonColor(rcCard) = WebHexToTColor('#102030'),
          TColorToWebHex(RibbonColor(rcCard)));

        { 10. a theme file: its ribbon.* colors are read, the ones it leaves out keep the unit's default }
        var Folder := ExtractFilePath(ParamStr(0)) + 'themes';
        ForceDirectories(Folder);
        var Lines := TStringList.Create;
        try
          Lines.Text := '{ "name": "RibbonTest", "type": "dark", "colors": { "ribbon.tab.active.line": "#ff8c00" } }';
          Lines.SaveToFile(Folder + PathDelim + 'ribbontest.json', TEncoding.UTF8);
        finally
          Lines.Free;
        end;
        ScanThemeDirectory(Folder);
        SetThemeByName('RibbonTest');
        Check('theme file: chosen', SameText(ThemeName, 'RibbonTest'), ThemeName);
        Check('theme file: its ribbon color', RibbonColor(rcTabActiveLine) = WebHexToTColor('#ff8c00'),
          TColorToWebHex(RibbonColor(rcTabActiveLine)));
        Check('theme file: the rest by the dark default', RibbonColor(rcCard) = WebHexToTColor('#2B2B2B'),
          TColorToWebHex(RibbonColor(rcCard)));
        SetTheme(ttLight);
      finally
        Form.Free;
      end;
    except
      on E: Exception do
      begin
        Report.Add('FAIL exception: ' + string(E.ClassName) + ': ' + E.Message);
        Inc(Failed);
      end;
    end;
  finally
    Clicks.Free;
  end;
  if ParamCount > 0 then
    Report.SaveToFile(ParamStr(1));
  ExitCode := if Failed > 0 then 1 else 0;
end.
