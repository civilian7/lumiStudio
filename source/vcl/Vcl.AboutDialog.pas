unit Vcl.AboutDialog;

{ A program's About window: its icon, name, version and company, then what the program adds - text and links under a
  caption each - and a long text such as a license.

    TAboutDialog.Execute;

    var About := TAboutDialog.Create(nil);
    try
      About.AddText('Author', 'Jane Doe');
      About.AddLink('Source', 'example.org/source', 'https://example.org/source');
      About.AddLink('License', 'Read it', procedure begin ShowLicense; end);
      About.Notes := TFile.ReadAllText('LICENSE');
      About.ShowModal;
    finally
      About.Free;
    end;

  An empty text adds no row. Enter follows the link that has the focus and closes the window elsewhere; Esc closes it. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.DialogFooter,
  Vcl.Forms,
  Vcl.Labels,
  Vcl.Memo,
  Vcl.PaintBox;
{$ENDREGION}

type
  TAboutDialog = class(TDialog)
  private type
    TRow = record
      CaptionLabel: TLabel;
      { a TLabel or a TLinkLabel }
      Value: TControl;
      OnClick: TProc;
    end;
  private
    FArrangedHeight: Integer;
    FCompany: string;
    FCompanyLabel: TLabel;
    FFooter: TDialogFooter;
    FIcon: HICON;
    FIconBox: TPaintBox;
    FNameLabel: TLabel;
    FNotesMemo: TMemo;
    FProgramName: string;
    FRows: TArray<TRow>;
    FVersion: string;
    FVersionLabel: TLabel;
    procedure AddRow(const ACaption: string; AValue: TControl; const AOnClick: TProc);
    procedure Arrange;
    procedure CMDialogKey(var AMsg: TCMDialogKey); message CM_DIALOGKEY;
    function GetNotes: string;
    procedure LinkClick(ASender: TObject);
    function NewLabel(const ACaption: string): TLabel;
    function NewLink(const AText: string): TLinkLabel;
    procedure PaintIcon(ASender: TObject; AD2D: TD2DCanvas);
    procedure SetCompany(const AValue: string);
    procedure SetNotes(const AValue: string);
    procedure SetProgramName(const AValue: string);
    procedure SetVersion(const AValue: string);
    procedure ShowIdentity;
  protected
    procedure CreateControls; override;
    procedure DoStartUp; override;
    procedure InitializeNewForm; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { the window with what the program itself says }
    class procedure Execute; static;

    procedure AddText(const ACaption, AText: string);
    { opens AUrl in the browser }
    procedure AddLink(const ACaption, AText, AUrl: string); overload;
    procedure AddLink(const ACaption, AText: string; const AOnClick: TProc); overload;

    { TAppInfo.Title }
    property ProgramName: string read FProgramName write SetProgramName;
    { the program file's, without the zeros at its end (1.2.0.0: 1.2); shown with the commit it was built from }
    property Version: string read FVersion write SetVersion;
    { TAppInfo.Company }
    property Company: string read FCompany write SetCompany;
    { a long text (a license) in a box that scrolls; '' none }
    property Notes: string read GetNotes write SetNotes;
  end;

{ 1.2.0.0: 1.2, 1.0.0.0: 1.0 }
function ShortVersion(const AVersion: string): string;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.UITypes,
  System.AppInfo,
  System.Lang,
  System.Utils,
  Vcl.ScrollController,
  Vcl.Themes;
{$ENDREGION}

const
  WINDOW_WIDTH = 460;
  MARGIN = 20;
  ICON_SIZE = 48;
  ICON_GAP = 16;
  ROW_GAP = 8;
  CAPTION_GAP = 16;
  { a caption wider than this is cut: the value needs the rest }
  CAPTION_MAX = 160;
  NOTES_HEIGHT = 160;
  { what a label keeps free around its text }
  LABEL_INSET = 12;

function ShortVersion(const AVersion: string): string;
begin
  Result := AVersion;
  while Result.EndsWith('.0') and (Result.CountChar('.') > 1) do
    SetLength(Result, Length(Result) - 2);
end;

{ the height of the label's text folded at AWidth, as it is drawn }
function FoldedHeight(ALabel: TLabel; AWidth, APpi: Integer): Integer;
begin
  var Canvas := MeasureBegin(APpi);
  try
    Canvas.SetFont(ALabel.Font.Name, ALabel.Font.Size, fsBold in ALabel.Font.Style);
    Result := Canvas.TextHeightForWidth(ALabel.Caption, AWidth);
  finally
    MeasureEnd;
  end;
end;

{$REGION 'TAboutDialog'}
constructor TAboutDialog.Create(AOwner: TComponent);
begin
  { no form file }
  inherited CreateNew(AOwner);
end;

destructor TAboutDialog.Destroy;
begin
  if FIcon <> 0 then
    DestroyIcon(FIcon);
  inherited;
end;

class procedure TAboutDialog.Execute;
begin
  var Dialog := TAboutDialog.Create(nil);
  try
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

procedure TAboutDialog.InitializeNewForm;
begin
  inherited;
  ContentPadding := 0;
end;

procedure TAboutDialog.CreateControls;
begin
  FFooter := TDialogFooter.Create(ContentPanel, [dbOK]);
  FFooter.BtnOK.Default := True;
  FFooter.BtnOK.Cancel := True;

  { the program's own icon, not this package's; none when the program has none }
  FIcon := HICON(LoadImageW(GetModuleHandle(nil), 'MAINICON', IMAGE_ICON, Sc(ICON_SIZE), Sc(ICON_SIZE), LR_DEFAULTCOLOR));
  if FIcon <> 0 then
  begin
    FIconBox := TPaintBox.Create(Self);
    FIconBox.Parent := ContentPanel;
    FIconBox.TabStop := False;
    FIconBox.OnPaint := PaintIcon;
  end;

  FNameLabel := NewLabel('');
  FNameLabel.Font.Size := 15;
  FNameLabel.Font.Style := [fsBold];
  FVersionLabel := NewLabel('');
  FCompanyLabel := NewLabel('');
  FCompanyLabel.TextColor := Theme('text.secondary');

  FProgramName := TAppInfo.Title;
  FCompany := TAppInfo.Company;
  FVersion := ShortVersion(GetAppVersion);
  { a program built without a version says none }
  if FVersion = '0.0' then
    FVersion := '';
  ShowIdentity;
end;

function TAboutDialog.NewLabel(const ACaption: string): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := ContentPanel;
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.Caption := ACaption;
end;

function TAboutDialog.NewLink(const AText: string): TLinkLabel;
begin
  Result := TLinkLabel.Create(Self);
  Result.Parent := ContentPanel;
  Result.Caption := AText;
end;

procedure TAboutDialog.AddRow(const ACaption: string; AValue: TControl; const AOnClick: TProc);
begin
  var Row: TRow;
  Row.CaptionLabel := NewLabel(ACaption);
  Row.CaptionLabel.WordWrap := False;
  Row.CaptionLabel.TextColor := Theme('text.secondary');
  Row.Value := AValue;
  Row.OnClick := AOnClick;
  FRows := FRows + [Row];
  Arrange;
end;

procedure TAboutDialog.AddText(const ACaption, AText: string);
begin
  if AText <> '' then
    AddRow(ACaption, NewLabel(AText), nil);
end;

procedure TAboutDialog.AddLink(const ACaption, AText, AUrl: string);
begin
  if AText = '' then
    Exit;
  var Link := NewLink(AText);
  Link.URL := AUrl;
  AddRow(ACaption, Link, nil);
end;

procedure TAboutDialog.AddLink(const ACaption, AText: string; const AOnClick: TProc);
begin
  if AText = '' then
    Exit;
  var Link := NewLink(AText);
  Link.OnClick := LinkClick;
  AddRow(ACaption, Link, AOnClick);
end;

procedure TAboutDialog.LinkClick(ASender: TObject);
begin
  for var Row in FRows do
    if (Row.Value = ASender) and Assigned(Row.OnClick) then
      Row.OnClick();
end;

procedure TAboutDialog.ShowIdentity;
begin
  SetTitle(SLang('about.title', [FProgramName]));
  FNameLabel.Caption := FProgramName;
  { the commit is of the program's own version, not of one set here }
  var Shown := FVersion;
  if (Shown <> '') and (Shown = ShortVersion(GetAppVersion)) and (TAppInfo.Build.Commit <> '') then
    Shown := Shown + ' (' + TAppInfo.Build.ShortCommit + ')';
  FVersionLabel.Caption := if Shown <> '' then SLang('about.version', [Shown]) else '';
  FCompanyLabel.Caption := FCompany;
  Arrange;
end;

procedure TAboutDialog.Arrange;
begin
  ClientWidth := Sc(WINDOW_WIDTH);
  var LeftEdge := Sc(MARGIN);
  var RightEdge := ContentPanel.ClientWidth - Sc(MARGIN);
  var RowTop := Sc(MARGIN);

  { AWidth: what the text may take; the height is its lines' }
  var PlaceLabel: TFunc<TLabel, Integer, Integer, Integer> := function(ALabel: TLabel; AX, AWidth: Integer): Integer
    begin
      ALabel.Visible := ALabel.Caption <> '';
      if not ALabel.Visible then
        Exit(0);
      Result := FoldedHeight(ALabel, AWidth, CurrentPPI) + Sc(2);
      ALabel.SetBounds(AX, RowTop, AWidth, Result);
    end;

  { the icon, and beside it the name, the version and the company }
  var TextLeft := LeftEdge;
  if Assigned(FIconBox) then
  begin
    FIconBox.SetBounds(LeftEdge, RowTop, Sc(ICON_SIZE), Sc(ICON_SIZE));
    TextLeft := LeftEdge + Sc(ICON_SIZE) + Sc(ICON_GAP);
  end;
  for var Item in [FNameLabel, FVersionLabel, FCompanyLabel] do
  begin
    var Used := PlaceLabel(Item, TextLeft, RightEdge - TextLeft);
    if Used > 0 then
      Inc(RowTop, Used + Sc(2));
  end;
  if Assigned(FIconBox) then
    RowTop := Max(RowTop, FIconBox.Top + FIconBox.Height);

  if Length(FRows) > 0 then
    Inc(RowTop, Sc(MARGIN) - Sc(ROW_GAP));
  { the values start behind the widest caption }
  var CaptionWidth := 0;
  for var Row in FRows do
    if Row.CaptionLabel.Caption <> '' then
      CaptionWidth := Max(CaptionWidth, Ceil(D2DMeasureTextWidth(Row.CaptionLabel.Font, Row.CaptionLabel.Caption, CurrentPPI)) + Sc(LABEL_INSET));
  CaptionWidth := Min(CaptionWidth, Sc(CAPTION_MAX));
  var ValueLeft := if CaptionWidth > 0 then LeftEdge + CaptionWidth + Sc(CAPTION_GAP) else LeftEdge;
  for var Row in FRows do
  begin
    Inc(RowTop, Sc(ROW_GAP));
    var RowHeight := PlaceLabel(Row.CaptionLabel, LeftEdge, CaptionWidth);
    if Row.Value is TLabel then
      RowHeight := Max(RowHeight, PlaceLabel(TLabel(Row.Value), ValueLeft, RightEdge - ValueLeft))
    else
    begin
      Row.Value.Left := ValueLeft;
      Row.Value.Top := RowTop;
      RowHeight := Max(RowHeight, Row.Value.Height);
    end;
    Inc(RowTop, RowHeight);
  end;

  if Assigned(FNotesMemo) then
  begin
    Inc(RowTop, Sc(MARGIN));
    FNotesMemo.SetBounds(LeftEdge, RowTop, RightEdge - LeftEdge, Sc(NOTES_HEIGHT));
    Inc(RowTop, FNotesMemo.Height);
  end;

  { only what changed is added: once the window is there its height has the title bar in it }
  var Wanted := RowTop + Sc(MARGIN) + FFooter.Height;
  if FArrangedHeight = 0 then
    ClientHeight := Wanted
  else if Wanted <> FArrangedHeight then
    Height := Height + Wanted - FArrangedHeight;
  FArrangedHeight := Wanted;
end;

procedure TAboutDialog.DoStartUp;
begin
  inherited;
  if FFooter.BtnOK.CanFocus then
    FFooter.BtnOK.SetFocus;
end;

procedure TAboutDialog.CMDialogKey(var AMsg: TCMDialogKey);
begin
  { the default button takes Enter before the control that has the focus }
  if (AMsg.CharCode = VK_RETURN) and (ActiveControl is TLinkLabel) then
  begin
    TLinkLabel(ActiveControl).UIAInvoke;
    AMsg.Result := 1;
    Exit;
  end;
  inherited;
end;

procedure TAboutDialog.PaintIcon(ASender: TObject; AD2D: TD2DCanvas);
begin
  var Picture := AD2D.CreateBitmapFromHIcon(FIcon);
  if Assigned(Picture) then
    AD2D.DrawBitmap(Picture, Rect(0, 0, FIconBox.Width, FIconBox.Height));
end;

function TAboutDialog.GetNotes: string;
begin
  Result := if Assigned(FNotesMemo) then FNotesMemo.Text else '';
end;

procedure TAboutDialog.SetNotes(const AValue: string);
begin
  if AValue = '' then
    FreeAndNil(FNotesMemo)
  else
  begin
    if FNotesMemo = nil then
    begin
      FNotesMemo := TMemo.Create(Self);
      FNotesMemo.Parent := ContentPanel;
      FNotesMemo.ReadOnly := True;
      FNotesMemo.WordWrap := True;
      FNotesMemo.ScrollBarVisible := sbvVertical;
    end;
    FNotesMemo.Text := AValue;
  end;
  Arrange;
end;

procedure TAboutDialog.SetCompany(const AValue: string);
begin
  FCompany := AValue;
  ShowIdentity;
end;

procedure TAboutDialog.SetProgramName(const AValue: string);
begin
  FProgramName := AValue;
  ShowIdentity;
end;

procedure TAboutDialog.SetVersion(const AValue: string);
begin
  FVersion := AValue;
  ShowIdentity;
end;
{$ENDREGION}

end.
