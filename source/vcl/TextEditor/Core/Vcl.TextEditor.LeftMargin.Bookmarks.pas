unit Vcl.TextEditor.LeftMargin.Bookmarks;

interface

uses
  System.Classes;

type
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
    { 주의: <b><c>Images</c> 프로퍼티를 지웠다</b>(2026-09-11). 호스트가 이미지 리스트를 꽂아 북마크
      글리프를 갈아 끼우는 자리였는데, <b>거터가 그것을 한 번도 그리지 않았다</b> — 지금 북마크는
      <c>DrawShortcutText</c> 으로 그리는 <b>단축키 캡</b>이고(찍기가 Ctrl+Shift+1, 가기가 Ctrl+1 이라
      「누르는 키」와 짝을 이룬다), 색은 <c>Colors.MinimapBookmark</c> 에서 온다.
      주의: 남겨 두면 <b>꽂아도 아무 일이 없는 프로퍼티</b>가 되어, 쓰는 사람이 원인을 한참 찾는다.
      주의: <c>Scaled</c> 도 그 비트맵을 DPI 로 키우려던 값이라 이제 쓰이지 않지만, <c>.dfm</c> 에 실려
        있을 수 있어 <b>읽기는 되게</b> 남겨 둔다(없으면 EReadError 로 폼이 뜨지 않는다). }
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
