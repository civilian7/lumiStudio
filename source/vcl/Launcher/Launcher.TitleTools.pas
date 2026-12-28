unit Launcher.TitleTools;

{ The buttons of the application in the title bar of its main window, before the window's own: the language, the
  theme, and a link to the sponsors' page. Each is there only when it is asked for.

    Tools := TTitleTools.Create(Self);
    Tools.AddLanguage('ko', '한국어');
    Tools.AddLanguage('en', 'English');
    Tools.Language := Settings.Language;          // '' follows Windows
    Tools.OnLanguageChange := LanguageChosen;     // the application changes its texts and keeps the choice
    Tools.OnThemeChange := ThemeChosen;           // Application.ColorScheme is set already: only to keep it
    Tools.SponsorUrl := SponsorPage;              // '' (as it is at first): no link
    Tools.PlaceOn(TitleBar);                      // a shell's window: Tools.PlaceOn(CaptionBar)

  The bar places them and ends the window's caption before them. They take no focus, as the window's own buttons.
  In a shell's window they stand after the chip of the program (Launcher.Chip), whichever was placed first; on a
  TTitleBar the chip is at the left, after the window's icon. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Vcl.Styles,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Buttons,
  Vcl.Bar,
  Launcher.TitlePart,
  Launcher.Sponsor;
{$ENDREGION}

type
  /// <summary>A language was chosen. ACode: as given to AddLanguage; '' the language of Windows.</summary>
  TLanguageChoiceEvent = procedure(Sender: TObject; const ACode: string) of object;

  TTitleTools = class(TTitlePart)
  private
    FSponsorButton: TSponsorButton;
    FLanguageButton: TButton;
    FThemeButton: TButton;
    FCodes: TArray<string>;
    FNames: TArray<string>;
    FLanguage: string;
    FMenu: TPopupMenu;
    FObserver: Integer;
    FOnLanguageChange: TLanguageChoiceEvent;
    FOnThemeChange: TNotifyEvent;
    function GetShowTheme: Boolean;
    procedure SetShowTheme(AValue: Boolean);
    function GetSponsorUrl: string;
    procedure SetSponsorUrl(const AValue: string);
    procedure LanguageClick(Sender: TObject);
    procedure ThemeClick(Sender: TObject);
    function LanguageChoice(const ACode: string): TMenuClickEvent;
    function ThemeChoice(AScheme: TColorScheme): TMenuClickEvent;
    function EmptyMenu: TPopupMenu;
    procedure PopupUnder(AButton: TCustomControl);
    procedure ShowThemeIcon;
    procedure RenewText;
    procedure Arrange;
  protected
    function PaintedBgColor: TColor; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure ThemeChanged; override;
    function TakesMouseAt(AX, AY: Integer): Boolean; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Puts the buttons on the title bar of the window, before the window's own: a TTitleBar, or the
    ///   CaptionBar of a shell's window. The bar keeps them there and ends the caption before them.</summary>
    procedure PlaceOn(ABar: TControl);
    /// <summary>A language of the application, in the order of the menu. The button of the language is there once
    ///   there is one.</summary>
    /// <param name="ACode">What OnLanguageChange gets ('ko', 'en').</param>
    /// <param name="AName">The language in itself ('한국어', 'English'): it is not translated.</param>
    procedure AddLanguage(const ACode, AName: string);
    /// <summary>No language, and no button of the language.</summary>
    procedure ClearLanguages;
    /// <summary>The menu of the language button as it is now: "as in Windows", a line, the languages; the one
    ///   chosen is checked.</summary>
    function LanguageMenu: TPopupMenu;
    /// <summary>The menu of the theme button as it is now: "as in Windows", a line, light, dark; the one of
    ///   Application.ColorScheme is checked.</summary>
    function ThemeMenu: TPopupMenu;
    /// <summary>As the menu of the language does: Language is set and OnLanguageChange called. The application
    ///   changes its texts there.</summary>
    procedure ChooseLanguage(const ACode: string);
    /// <summary>As the menu of the theme does: Application.ColorScheme is set, then OnThemeChange called.</summary>
    procedure ChooseTheme(AScheme: TColorScheme);
    /// <summary>The language checked in the menu: a code given to AddLanguage, or '' for that of Windows. Setting
    ///   it calls no event.</summary>
    property Language: string read FLanguage write FLanguage;
    /// <summary>Whether there is the button of the theme (True at first).</summary>
    property ShowTheme: Boolean read GetShowTheme write SetShowTheme;
    /// <summary>The page of the heart's link. '' (at first): no link.</summary>
    property SponsorUrl: string read GetSponsorUrl write SetSponsorUrl;
    /// <summary>The button of the language: "가A".</summary>
    property LanguageButton: TButton read FLanguageButton;
    /// <summary>The button of the theme: a sun or a moon, as the theme is now.</summary>
    property ThemeButton: TButton read FThemeButton;
    /// <summary>The link to the sponsors' page.</summary>
    property SponsorButton: TSponsorButton read FSponsorButton;
    /// <summary>A language was chosen in the menu. The application changes its texts and keeps the choice.</summary>
    property OnLanguageChange: TLanguageChoiceEvent read FOnLanguageChange write FOnLanguageChange;
    /// <summary>A theme was chosen in the menu, and Application.ColorScheme set to it. The application keeps the
    ///   choice.</summary>
    property OnThemeChange: TNotifyEvent read FOnThemeChange write FOnThemeChange;
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.Lang,
  Winapi.Windows,
  Vcl.Base.Forms,
  Vcl.Forms,
  Vcl.ButtonTypes,
  Vcl.Themes,
  Vcl.TitleBarCtrls,
  Launcher.Texts;
{$ENDREGION}

const
  ButtonWidth = 34;
  ButtonHeight = 28;
  ButtonGap = 2;
  { among what applications put before the buttons of a window: after the chip of the program }
  ToolsOrder = 100;

constructor TTitleTools.Create(AOwner: TComponent);

  function NewButton(AOnClick: TNotifyEvent): TButton;
  begin
    Result := TButton.Create(Self);
    Result.SetBounds(0, 0, ButtonWidth, ButtonHeight);
    { as the window's own buttons }
    Result.TabStop := False;
    Result.Variant := bvGhost;
    Result.Style := 'padding: 0px; border: none';
    Result.ShowHint := True;
    Result.OnClick := AOnClick;
    Result.Parent := Self;
  end;

begin
  inherited;
  Height := ButtonHeight;
  FSponsorButton := TSponsorButton.Create(Self);
  FSponsorButton.Visible := False;
  FSponsorButton.Parent := Self;
  FLanguageButton := NewButton(LanguageClick);
  { each language in itself: it is the same in all of them }
  FLanguageButton.Caption := '가A';
  FLanguageButton.Visible := False;
  FThemeButton := NewButton(ThemeClick);
  FThemeButton.Display := bdIcon;
  ShowThemeIcon;
  RenewText;
  FObserver := RegisterLanguageObserver(
    procedure
    begin
      RenewText;
    end);
end;

destructor TTitleTools.Destroy;
begin
  UnregisterLanguageObserver(FObserver);
  inherited;
end;

procedure TTitleTools.PlaceOn(ABar: TControl);
begin
  if ABar is TCaptionBar then
    TCaptionBar(ABar).AddSideControl(Self, ToolsOrder)
  else if ABar is TTitleBar then
    TTitleBar(ABar).AddSideControl(Self, ToolsOrder)
  else
    Parent := ABar;
  Arrange;
end;

{ the sponsors' link, the language, the theme: what is used most is nearest to the window's buttons. As wide as what
  is shown }
procedure TTitleTools.Arrange;
begin
  var Next := 0;
  for var Button in [TCustomControl(FSponsorButton), TCustomControl(FLanguageButton), TCustomControl(FThemeButton)] do
    if Button.Visible then
    begin
      if Next > 0 then
        Next := Next + Sc(ButtonGap);
      Button.SetBounds(Next, (Height - Button.Height) div 2, Button.Width, Button.Height);
      Next := Next + Button.Width;
    end;
  Width := Next;
  if Parent is TCaptionBar then
    TCaptionBar(Parent).SideControlChanged
  else if Parent is TTitleBar then
    TTitleBar(Parent).SideControlChanged;
  Invalidate;
end;

procedure TTitleTools.RenewText;
begin
  FLanguageButton.Hint := SRes(@STitleLanguage);
  FThemeButton.Hint := SRes(@STitleTheme);
  { the sponsors' link has its word in the new language by now, or will have: either way as wide as it is then }
  FSponsorButton.RenewText;
  Arrange;
end;

procedure TTitleTools.AddLanguage(const ACode, AName: string);
begin
  FCodes := FCodes + [ACode];
  FNames := FNames + [AName];
  if not FLanguageButton.Visible then
  begin
    FLanguageButton.Visible := True;
    Arrange;
  end;
end;

procedure TTitleTools.ClearLanguages;
begin
  FCodes := nil;
  FNames := nil;
  if FLanguageButton.Visible then
  begin
    FLanguageButton.Visible := False;
    Arrange;
  end;
end;

function TTitleTools.GetShowTheme: Boolean;
begin
  Result := FThemeButton.Visible;
end;

procedure TTitleTools.SetShowTheme(AValue: Boolean);
begin
  if AValue = FThemeButton.Visible then
    Exit;
  FThemeButton.Visible := AValue;
  Arrange;
end;

function TTitleTools.GetSponsorUrl: string;
begin
  Result := FSponsorButton.Url;
end;

procedure TTitleTools.SetSponsorUrl(const AValue: string);
begin
  FSponsorButton.Url := AValue;
  if FSponsorButton.Visible = (AValue <> '') then
    Exit;
  FSponsorButton.Visible := AValue <> '';
  Arrange;
end;

{ ---- the menus ---- }

function TTitleTools.EmptyMenu: TPopupMenu;
begin
  if FMenu = nil then
    FMenu := TPopupMenu.Create(Self);
  FMenu.Items.Clear;
  Result := FMenu;
end;

{ each choice with its own value: what a loop declares is one for all the procedures made in it }
function TTitleTools.LanguageChoice(const ACode: string): TMenuClickEvent;
begin
  Result := procedure(Sender: TObject)
    begin
      ChooseLanguage(ACode);
    end;
end;

function TTitleTools.ThemeChoice(AScheme: TColorScheme): TMenuClickEvent;
begin
  Result := procedure(Sender: TObject)
    begin
      ChooseTheme(AScheme);
    end;
end;

function TTitleTools.LanguageMenu: TPopupMenu;
begin
  Result := EmptyMenu;
  Result.AddItem(SRes(@STitleFollowWindows), LanguageChoice('')).Checked := FLanguage = '';
  Result.AddItem('-');
  for var I := 0 to High(FCodes) do
    Result.AddItem(FNames[I], LanguageChoice(FCodes[I])).Checked := SameText(FLanguage, FCodes[I]);
end;

function TTitleTools.ThemeMenu: TPopupMenu;
begin
  var Scheme := Application.ColorScheme;
  Result := EmptyMenu;
  Result.AddItem(SRes(@STitleFollowWindows), ThemeChoice(csSystem)).Checked := Scheme = csSystem;
  Result.AddItem('-');
  Result.AddItem(SRes(@STitleThemeLight), ThemeChoice(csLight)).Checked := Scheme = csLight;
  Result.AddItem(SRes(@STitleThemeDark), ThemeChoice(csDark)).Checked := Scheme = csDark;
end;

procedure TTitleTools.PopupUnder(AButton: TCustomControl);
begin
  var Corner := AButton.ClientToScreen(Point(0, AButton.Height));
  FMenu.Popup(Corner.X, Corner.Y);
end;

procedure TTitleTools.LanguageClick(Sender: TObject);
begin
  LanguageMenu;
  PopupUnder(FLanguageButton);
end;

procedure TTitleTools.ThemeClick(Sender: TObject);
begin
  ThemeMenu;
  PopupUnder(FThemeButton);
end;

procedure TTitleTools.ChooseLanguage(const ACode: string);
begin
  FLanguage := ACode;
  if Assigned(FOnLanguageChange) then
    FOnLanguageChange(Self, ACode);
end;

procedure TTitleTools.ChooseTheme(AScheme: TColorScheme);
begin
  Application.ColorScheme := AScheme;
  ShowThemeIcon;
  if Assigned(FOnThemeChange) then
    FOnThemeChange(Self);
end;

{ the theme the window has, whoever chose it: the options of the application, or Windows }
procedure TTitleTools.ShowThemeIcon;
begin
  FThemeButton.IconName := if DarkScheme then 'theme-dark' else 'theme-light';
end;

procedure TTitleTools.ThemeChanged;
begin
  ShowThemeIcon;
  inherited;
end;

{ ---- on the bar ---- }

{ the ground of the bar under the buttons: theirs is none of their own }
function TTitleTools.PaintedBgColor: TColor;
begin
  if Parent is TTitleBar then
  begin
    { $RRGGBB }
    var Ground := TTitleBar(Parent).ComputedStyle.Background.Rgb;
    Result := TColor(RGB(Byte(Ground shr 16), Byte(Ground shr 8), Byte(Ground)));
  end
  else
    Result := ParentBgColor;
end;

procedure TTitleTools.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  HookWindow;
  D2D.Clear(PaintedBgColor);
end;

{ between the buttons the bar moves the window }
function TTitleTools.TakesMouseAt(AX, AY: Integer): Boolean;
begin
  Result := False;
  for var Button in [TCustomControl(FSponsorButton), TCustomControl(FLanguageButton), TCustomControl(FThemeButton)] do
    if Button.Visible and (AX >= Button.Left) and (AX < Button.Left + Button.Width) and (AY >= Button.Top) and
      (AY < Button.Top + Button.Height) then
      Exit(True);
end;

end.
