/// <summary>TAboutDialog: what it says by itself, its rows, Enter and Esc (2026-12-24).</summary>
unit AboutTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  fpcunit,
  testregistry,
  System.AppInfo,
  System.Lang,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.AboutDialog,
  Vcl.Buttons,
  Vcl.Forms,
  Vcl.Labels,
  Vcl.Memo;
{$ENDREGION}

type
  TOpenAbout = class(TAboutDialog)
  public
    function Shown(const ACaption: string): TControl;
    function Lowest: Integer;
  end;

  TAboutTests = class(TTestCase)
  strict private
    FAbout: TOpenAbout;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure VersionWithoutTheZerosAtItsEnd;
    procedure SaysWhatTheProgramSays;
    procedure AnEmptyTextAddsNoRow;
    procedure RowsStandUnderEachOther;
    procedure ALongTextTakesTheLinesItNeeds;
    procedure NotesComeAndGo;
    procedure EnterFollowsTheLinkThatHasTheFocus;
    procedure InEnglishAndKorean;
  end;

implementation

{ the visible label or link with that caption }
function TOpenAbout.Shown(const ACaption: string): TControl;
begin
  Result := nil;
  for var I := 0 to ComponentCount - 1 do
  begin
    var Found := if Components[I] is TLabel then TLabel(Components[I]).Caption
      else if Components[I] is TLinkLabel then TLinkLabel(Components[I]).Caption else '';
    if (Found = ACaption) and TControl(Components[I]).Visible then
      Exit(TControl(Components[I]));
  end;
end;

function TOpenAbout.Lowest: Integer;
begin
  Result := 0;
  for var I := 0 to ComponentCount - 1 do
    if ((Components[I] is TLabel) or (Components[I] is TLinkLabel) or (Components[I] is TMemo)) and TControl(Components[I]).Visible then
    begin
      var Bottom := TControl(Components[I]).Top + TControl(Components[I]).Height;
      if Bottom > Result then
        Result := Bottom;
    end;
end;

procedure TAboutTests.SetUp;
begin
  FAbout := TOpenAbout.Create(nil);
end;

procedure TAboutTests.TearDown;
begin
  FreeAndNil(FAbout);
end;

procedure TAboutTests.VersionWithoutTheZerosAtItsEnd;
begin
  CheckEquals('1.2', ShortVersion('1.2.0.0'));
  CheckEquals('1.0', ShortVersion('1.0.0.0'));
  CheckEquals('0.8.1', ShortVersion('0.8.1.0'));
  CheckEquals('1.0.0.7', ShortVersion('1.0.0.7'));
  CheckEquals('1.10', ShortVersion('1.10'));
end;

procedure TAboutTests.SaysWhatTheProgramSays;
begin
  CheckEquals(TAppInfo.Title, FAbout.ProgramName);
  CheckEquals('1.2', FAbout.Version);
  CheckTrue(Assigned(FAbout.Shown(TAppInfo.Title)), 'the name');
  FAbout.ProgramName := 'Another';
  FAbout.Version := '';
  FAbout.Company := '';
  CheckTrue(Assigned(FAbout.Shown('Another')), 'the name given');
  CheckTrue(FAbout.Shown(SLang('about.version', ['1.2'])) = nil, 'no version');
  CheckTrue(Pos('Another', FAbout.Caption) > 0, FAbout.Caption);
end;

procedure TAboutTests.AnEmptyTextAddsNoRow;
begin
  var Before := FAbout.ClientHeight;
  FAbout.AddText('Author', '');
  FAbout.AddLink('Source', '', 'https://example.org');
  FAbout.AddLink('License', '', procedure begin end);
  CheckEquals(Before, FAbout.ClientHeight);
  CheckTrue(FAbout.Shown('Author') = nil, 'no caption either');
end;

procedure TAboutTests.RowsStandUnderEachOther;
begin
  FAbout.AddText('Author', 'Jane Doe');
  FAbout.AddLink('A longer caption', 'example.org', 'https://example.org');
  var Author := FAbout.Shown('Jane Doe');
  var Link := FAbout.Shown('example.org');
  CheckEquals(Author.Left, Link.Left, 'the values in one column');
  CheckTrue(Link.Top >= Author.Top + Author.Height, 'under it');
  var Caption := FAbout.Shown('A longer caption');
  CheckTrue(Caption.Left + Caption.Width <= Link.Left, 'the caption beside it');
  CheckTrue(FAbout.Lowest < FAbout.ClientHeight, 'inside the window');
end;

procedure TAboutTests.ALongTextTakesTheLinesItNeeds;
begin
  FAbout.AddText('One', 'short');
  var OneLine := FAbout.Shown('short').Height;
  var Long := StringOfChar('w', 30) + ' ' + StringOfChar('w', 30) + ' ' + StringOfChar('w', 30);
  FAbout.AddText('Long', Long);
  CheckTrue(FAbout.Shown(Long).Height >= OneLine * 2, IntToStr(FAbout.Shown(Long).Height));
end;

procedure TAboutTests.NotesComeAndGo;
begin
  var Before := FAbout.ClientHeight;
  FAbout.Notes := 'MIT License';
  CheckTrue(FAbout.ClientHeight > Before, 'room for them');
  CheckTrue(Pos('MIT License', FAbout.Notes) = 1, FAbout.Notes);
  FAbout.Notes := '';
  CheckEquals(Before, FAbout.ClientHeight);
  CheckEquals('', FAbout.Notes);
end;

procedure TAboutTests.EnterFollowsTheLinkThatHasTheFocus;
begin
  var Followed := 0;
  FAbout.AddLink('License', 'Read it', procedure begin Inc(Followed); end);
  FAbout.Show;
  FAbout.ActiveControl := TWinControl(FAbout.Shown('Read it'));
  CheckEquals(1, FAbout.Perform(CM_DIALOGKEY, VK_RETURN, 0));
  CheckEquals(1, Followed);
  CheckEquals(0, FAbout.ModalResult, 'the window stays');
  { shown with Show: Esc presses its close button, there is no modal result to see }
  CheckTrue(FAbout.Visible, 'still there');
  PostMessage(FAbout.Handle, WM_KEYDOWN, VK_ESCAPE, 0);
  PostMessage(FAbout.Handle, WM_KEYUP, VK_ESCAPE, 0);
  Application.ProcessMessages;
  CheckFalse(FAbout.Visible, 'Esc closes it');
end;

procedure TAboutTests.InEnglishAndKorean;
begin
  var Kept := CurrentLangCode;
  try
    ChangeLanguage('en');
    FAbout.ProgramName := 'Demo';
    CheckEquals('About Demo', FAbout.Caption);
    ChangeLanguage('ko');
    FAbout.ProgramName := 'Demo';
    CheckEquals('Demo 정보', FAbout.Caption);
  finally
    ChangeLanguage(Kept);
  end;
end;

initialization
  RegisterTest(TAboutTests);

end.
