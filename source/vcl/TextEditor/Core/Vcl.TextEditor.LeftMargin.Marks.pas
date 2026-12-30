unit Vcl.TextEditor.LeftMargin.Marks;

interface

uses
  System.Classes, Vcl.ImgList;

type
  /// <summary>Editor setting: icons set on lines in the left margin, such as breakpoints.</summary>
  TTextEditorLeftMarginMarks = class(TPersistent)
  strict private
    FDefaultImageIndex: Integer;
    FImages: TImageList;
    FLeftMargin: Integer;
    FOnChange: TNotifyEvent;
    FOverlappingOffset: Integer;
    FOwner: TComponent;
    FShortCuts: Boolean;
    FVisible: Boolean;
    procedure DoChange;
    procedure SetImages(const AValue: TImageList);
    procedure SetVisible(const AValue: Boolean);
  public
    constructor Create(AOwner: TComponent);
    procedure Assign(ASource: TPersistent); override;
    procedure ChangeScale(const AMultiplier, ADivider: Integer);
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    property DefaultImageIndex: Integer read FDefaultImageIndex write FDefaultImageIndex default -1;
    property Images: TImageList read FImages write SetImages;
    property LeftMargin: Integer read FLeftMargin write FLeftMargin default 2;
    property OverlappingOffset: Integer read FOverlappingOffset write FOverlappingOffset default 4;
    property Visible: Boolean read FVisible write SetVisible default True;
  end;

implementation

uses
  Winapi.Windows;

constructor TTextEditorLeftMarginMarks.Create(AOwner: TComponent);
begin
  inherited Create;

  FOwner := AOwner;
  FDefaultImageIndex := -1;
  FLeftMargin := 2;
  FOverlappingOffset := 4;
  FShortCuts := True;
  FVisible := True;
end;

procedure TTextEditorLeftMarginMarks.Assign(ASource: TPersistent);
begin
  if Assigned(ASource) and (ASource is TTextEditorLeftMarginMarks) then
  with ASource as TTextEditorLeftMarginMarks do
  begin
    Self.FDefaultImageIndex := FDefaultImageIndex;
    Self.FImages := FImages;
    Self.FLeftMargin := FLeftMargin;
    Self.FOverlappingOffset := FOverlappingOffset;
    Self.FShortCuts := FShortCuts;
    Self.FVisible := FVisible;

    if Assigned(Self.FOnChange) then
      Self.FOnChange(Self);
  end
  else
    inherited Assign(ASource);
end;

procedure TTextEditorLeftMarginMarks.ChangeScale(const AMultiplier, ADivider: Integer);
begin
  { 주의: 배율을 그대로 쓴다 — 예전의 (AMultiplier div ADivider) * ADivider 는 정수 나눗셈이라
    125%·150% 에서 몫이 1 이 되어 배율이 1.0 으로 죽었다(그 DPI 에서 안 커졌다). }
  FLeftMargin := MulDiv(FLeftMargin, AMultiplier, ADivider);
  FOverlappingOffset := MulDiv(FOverlappingOffset, AMultiplier, ADivider);
end;

procedure TTextEditorLeftMarginMarks.DoChange;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TTextEditorLeftMarginMarks.SetImages(const AValue: TImageList);
begin
  if FImages <> AValue then
  begin
    FImages := AValue;

    if Assigned(FImages) then
      FImages.FreeNotification(FOwner);

    DoChange;
  end;
end;

procedure TTextEditorLeftMarginMarks.SetVisible(const AValue: Boolean);
begin
  if FVisible <> AValue then
  begin
    FVisible := AValue;

    DoChange;
  end;
end;

end.
