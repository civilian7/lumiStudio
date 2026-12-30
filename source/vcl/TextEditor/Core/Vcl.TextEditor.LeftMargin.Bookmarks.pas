unit Vcl.TextEditor.LeftMargin.Bookmarks;

interface

uses
  System.Classes;

type
  /// <summary>Editor setting: bookmarks in the left margin: whether they show and their shortcuts.</summary>
  TTextEditorLeftMarginBookmarks = class(TPersistent)
  strict private
    FLeftMargin: Integer;
    FOnChange: TNotifyEvent;
    FOwner: TComponent;
    FScaled: Boolean;
    FShortCuts: Boolean;
    FVisible: Boolean;
    procedure DoChange;
    procedure SetVisible(const AValue: Boolean);
  public
    constructor Create(AOwner: TComponent);
    procedure Assign(ASource: TPersistent); override;
    procedure ChangeScale(const AMultiplier, ADivider: Integer);
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    { Warning: the <c>Images</c> property was removed. It was where the host plugged in an image list to swap the
      bookmark glyph, but the gutter never drew it: bookmarks are now shortcut caps drawn with
      <c>DrawShortcutText</c> (setting is Ctrl+Shift+1 and going is Ctrl+1, so they match "the key you press"), and
      the color comes from <c>Colors.MinimapBookmark</c>.
      Warning: left in, it would be a property that does nothing when set, and users would search long for
      the cause.
      Warning: <c>Scaled</c> was also meant to scale that bitmap by DPI and is no longer used, but it may be stored
        in a <c>.dfm</c>, so it is kept readable (without it the form fails to open with EReadError). }
    property LeftMargin: Integer read FLeftMargin write FLeftMargin default 2;
    property Scaled: Boolean read FScaled write FScaled default True;
    property ShortCuts: Boolean read FShortCuts write FShortCuts default True;
    property Visible: Boolean read FVisible write SetVisible default True;
  end;

implementation

uses
  Winapi.Windows;

constructor TTextEditorLeftMarginBookmarks.Create(AOwner: TComponent);
begin
  inherited Create;

  FOwner := AOwner;
  FLeftMargin := 2;
  FScaled := True;
  FShortCuts := True;
  FVisible := True;
end;

procedure TTextEditorLeftMarginBookmarks.Assign(ASource: TPersistent);
begin
  if Assigned(ASource) and (ASource is TTextEditorLeftMarginBookmarks) then
  with ASource as TTextEditorLeftMarginBookmarks do
  begin
    Self.FLeftMargin := FLeftMargin;
    Self.FShortCuts := FShortCuts;
    Self.FVisible := FVisible;

    if Assigned(Self.FOnChange) then
      Self.FOnChange(Self);
  end
  else
    inherited Assign(ASource);
end;

procedure TTextEditorLeftMarginBookmarks.ChangeScale(const AMultiplier, ADivider: Integer);
begin
  { 주의: 배율을 그대로 쓴다 — 예전의 (AMultiplier div ADivider) * ADivider 는 정수 나눗셈이라
    125%·150% 에서 몫이 1 이 되어 배율이 1.0 으로 죽었다(그 DPI 에서 안 커졌다). }
  FLeftMargin := MulDiv(FLeftMargin, AMultiplier, ADivider);
end;

procedure TTextEditorLeftMarginBookmarks.DoChange;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TTextEditorLeftMarginBookmarks.SetVisible(const AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;

    DoChange;
  end;
end;

end.
