unit Launcher.Sponsor;

{ A link to the page where the program can be sponsored: a heart and the word, with a hint that says what a click
  does. Nothing else: no window at the start, no reminder.

    AddSponsorPanel(StatusBar, SponsorPage);       // a panel at the right end of the status bar
    Tools.SponsorUrl := SponsorPage;               // or a button in the title bar (Launcher.TitleTools)

  The address is the application's own: there is none here. Tests put their own OpenUrlProc so that no browser opens. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Winapi.Messages,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.StatusBar;
{$ENDREGION}

const
  /// <summary>#DB61A2, the colour of the heart, and of the word under the mouse.</summary>
  SponsorColor = TColor($00A261DB);
  /// <summary>The name of the status bar's panel (AddSponsorPanel).</summary>
  SponsorPanelName = 'sponsor';

type
  TOpenUrlProc = reference to procedure(const AUrl: string);

  /// <summary>A heart and the word in the language of the application: a click opens the page. It takes no focus.
  ///   Launcher.TitleTools has one in the title bar; it can stand anywhere else too (an About window).</summary>
  TSponsorButton = class(TCustomControl)
  private
    FUrl: string;
    FHot: Boolean;
    FObserver: Integer;
    procedure CMMouseEnter(var Message: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var Message: TMessage); message CM_MOUSELEAVE;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Opens the page, then OnClick: what a click of the mouse does.</summary>
    procedure Click; override;
    /// <summary>The word and the hint in the language of now, and as wide as the word. Done by itself when the
    ///   language changes.</summary>
    procedure RenewText;
    /// <summary>The page a click opens. Without one a click does nothing.</summary>
    property Url: string read FUrl write FUrl;
    /// <summary>After the page was asked for.</summary>
    property OnClick;
  end;

var
  /// <summary>What opens a page. nil: the default browser. A test puts its own here.</summary>
  OpenUrlProc: TOpenUrlProc;

/// <summary>Opens a page as the sponsor links do: with OpenUrlProc, or in the default browser. '' does nothing.</summary>
procedure OpenUrl(const AUrl: string);

/// <summary>A panel with a heart and the word at the right end of a status bar: its hint says what a click does, and
///   a click opens AUrl. The word and the hint follow the language of the application. A bar that already has a
///   panel named 'sponsor' (in its form, where the application wants it) keeps it where it is.</summary>
/// <returns>The panel: an application may move it (Index).</returns>
function AddSponsorPanel(ABar: TCustomStatusBar; const AUrl: string): TStatusPanel;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.Lang,
  Winapi.Windows,
  Winapi.ShellAPI,
  Vcl.Svg,
  Vcl.Themes,
  Launcher.Texts;
{$ENDREGION}

const
  ButtonPadding = 8;
  HeartSize = 12;
  HeartGap = 5;

procedure OpenUrl(const AUrl: string);
begin
  if AUrl = '' then
    Exit;
  if Assigned(OpenUrlProc) then
    OpenUrlProc(AUrl)
  else
    ShellExecuteW(0, 'open', PWideChar(AUrl), nil, nil, SW_SHOWNORMAL);
end;

{ ---- TSponsorButton ---- }

constructor TSponsorButton.Create(AOwner: TComponent);
begin
  inherited;
  Height := 28;
  Cursor := crHandPoint;
  { as the window's own buttons }
  TabStop := False;
  ShowHint := True;
  RenewText;
  FObserver := RegisterLanguageObserver(
    procedure
    begin
      RenewText;
    end);
end;

destructor TSponsorButton.Destroy;
begin
  UnregisterLanguageObserver(FObserver);
  inherited;
end;

procedure TSponsorButton.RenewText;
begin
  Caption := SRes(@SSponsor);
  Hint := SRes(@SSponsorHint);
  var Measured := MeasureBegin(CurrentPPI);
  try
    Measured.SetFont(Font.Name, 9, False);
    Width := Measured.TextWidth(Caption) + Sc(2 * ButtonPadding + HeartSize + HeartGap);
  finally
    MeasureEnd;
  end;
  Invalidate;
end;

{ the heart has the colour always, the word only under the mouse }
procedure TSponsorButton.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(ParentBgColor);
  var Area := ClientRect;
  if FHot then
    D2D.FillRoundRect(Area, Sc(4), BlendColor(ParentBgColor, Theme('text'), 0.08));
  TSvgIconRegistry.Draw('heart', D2D, Sc(ButtonPadding), (Area.Height - Sc(HeartSize)) div 2, Sc(HeartSize),
    SponsorColor);
  D2D.SetFont(Font.Name, 9, False);
  D2D.DrawTextRect(Rect(Sc(ButtonPadding + HeartSize + HeartGap), 0, Area.Right, Area.Bottom), Caption,
    taLeftJustify, if FHot then SponsorColor else Theme('text'), 1, 0, False);
end;

procedure TSponsorButton.Click;
begin
  OpenUrl(FUrl);
  inherited;
end;

procedure TSponsorButton.CMMouseEnter(var Message: TMessage);
begin
  inherited;
  FHot := True;
  Invalidate;
end;

procedure TSponsorButton.CMMouseLeave(var Message: TMessage);
begin
  inherited;
  FHot := False;
  Invalidate;
end;

{ ---- the status bar's panel ---- }

type
  { what the panel does, kept by its bar }
  TSponsorPanelLink = class(TComponent)
  private
    FBar: TCustomStatusBar;
    FUrl: string;
    FObserver: Integer;
    procedure PanelClick(Sender: TObject);
    procedure RenewText;
  public
    constructor Create(ABar: TCustomStatusBar); reintroduce;
    destructor Destroy; override;
  end;

constructor TSponsorPanelLink.Create(ABar: TCustomStatusBar);
begin
  inherited Create(ABar);
  FBar := ABar;
  FObserver := RegisterLanguageObserver(
    procedure
    begin
      RenewText;
    end);
end;

destructor TSponsorPanelLink.Destroy;
begin
  UnregisterLanguageObserver(FObserver);
  inherited;
end;

procedure TSponsorPanelLink.PanelClick(Sender: TObject);
begin
  OpenUrl(FUrl);
end;

{ the application may have taken the panel away since }
procedure TSponsorPanelLink.RenewText;
begin
  var Panel := FBar.Panels.Find(SponsorPanelName);
  if Panel = nil then
    Exit;
  Panel.Text := SRes(@SSponsor);
  Panel.Hint := SRes(@SSponsorHint);
end;

function AddSponsorPanel(ABar: TCustomStatusBar; const AUrl: string): TStatusPanel;
begin
  Result := ABar.Panels.Find(SponsorPanelName);
  if Result = nil then
  begin
    Result := ABar.Panels.Add(SponsorPanelName);
    Result.PanelAlign := spaRight;
  end;
  Result.IconName := 'heart';
  Result.IconColor := SponsorColor;
  Result.HotFontColor := SponsorColor;
  Result.AutoSizeToText := True;

  var Link: TSponsorPanelLink := nil;
  for var I := 0 to ABar.ComponentCount - 1 do
    if ABar.Components[I] is TSponsorPanelLink then
      Link := TSponsorPanelLink(ABar.Components[I]);
  if Link = nil then
    Link := TSponsorPanelLink.Create(ABar);
  Link.FUrl := AUrl;
  Result.OnClick := Link.PanelClick;
  Link.RenewText;
end;

end.
